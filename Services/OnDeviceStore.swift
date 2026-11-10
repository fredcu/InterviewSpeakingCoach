import Foundation
import CryptoKit
import Network

enum OnDeviceStoreError: LocalizedError, Equatable {
    case notEnoughStorage(requiredBytes: Int64, availableBytes: Int64)
    case downloadInProgress
    case outsideModelsDirectory(String)
    case insecureURL(String)
    case manifestFailed(String)
    case emptyManifest
    case sizeMismatch(file: String, expected: Int64, actual: Int64)
    case checksumMismatch(String)
    case httpStatus(Int)

    var errorDescription: String? {
        switch self {
        case .notEnoughStorage:
            return L("存储不足")
        case .downloadInProgress:
            return L("已有下载在进行")
        case .outsideModelsDirectory(let path):
            return L("拒绝删除模型目录之外的路径：\(path)")
        case .insecureURL(let url):
            return L("拒绝非 https 的下载地址：\(url)")
        case .manifestFailed(let reason):
            return L("无法获取模型文件清单：\(reason)")
        case .emptyManifest:
            return L("模型文件清单为空")
        case .sizeMismatch(let file, let expected, let actual):
            return L("\(file) 大小不符：应为 \(expected)，实际 \(actual)")
        case .checksumMismatch(let file):
            return L("\(file) 校验失败")
        case .httpStatus(let code):
            return L("下载请求失败：HTTP \(code)")
        }
    }
}

/// One file of a model revision, as advertised by the Hugging Face API.
struct OnDeviceManifestFile: Equatable, Sendable {
    var name: String
    var size: Int64
    var sha256: String?
}

struct OnDeviceDownloadReport: Equatable, Sendable {
    var bytes: Int64
    var seconds: Double
    var megabytesPerSecond: Double
    var filesDownloaded: Int
    var filesSkipped: Int
    var sha256Verified: Bool
    /// `wifi` / `cellular` / `wired` / `other`.
    var network: String
}

/// Streams one https file to a temporary file and reports bytes as they arrive.
final class OnDeviceFileDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private struct Pending {
        var continuation: CheckedContinuation<(URL, HTTPURLResponse), Error>
        var progress: @Sendable (Int64) -> Void
    }

    private let lock = NSLock()
    private var pending: [Int: Pending] = [:]
    private let configuration: URLSessionConfiguration
    private var session: URLSession!

    init(configuration: URLSessionConfiguration = .default) {
        self.configuration = configuration
        super.init()
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }

    /// Downloads `request` to a temporary file and reports the running byte count.
    /// Cancelling the calling task cancels the transfer.
    func download(_ request: URLRequest,
                  progress: @escaping @Sendable (Int64) -> Void) async throws -> (URL, HTTPURLResponse) {
        let task = session.downloadTask(with: request)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                lock.lock()
                pending[task.taskIdentifier] = Pending(continuation: continuation, progress: progress)
                lock.unlock()
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    /// Small JSON requests (the file manifest) share the same stub-friendly session.
    func data(_ request: URLRequest) async throws -> (Data, HTTPURLResponse?) {
        let (data, response) = try await session.data(for: request)
        return (data, response as? HTTPURLResponse)
    }

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        lock.lock()
        let progress = pending[downloadTask.taskIdentifier]?.progress
        lock.unlock()
        progress?(totalBytesWritten)
    }

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        lock.lock()
        let entry = pending[downloadTask.taskIdentifier]
        pending[downloadTask.taskIdentifier] = nil
        lock.unlock()
        guard let entry else { return }

        // The delegate must move the file before returning, or it is deleted.
        guard let response = downloadTask.response as? HTTPURLResponse else {
            entry.continuation.resume(throwing: URLError(.badServerResponse))
            return
        }
        let kept = FileManager.default.temporaryDirectory
            .appendingPathComponent("ondevice-\(UUID().uuidString).part")
        do {
            try FileManager.default.moveItem(at: location, to: kept)
            entry.continuation.resume(returning: (kept, response))
        } catch {
            entry.continuation.resume(throwing: error)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        lock.lock()
        let entry = pending[task.taskIdentifier]
        pending[task.taskIdentifier] = nil
        lock.unlock()
        entry?.continuation.resume(throwing: error)
    }
}

enum OnDeviceHash {
    /// Streams the file through SHA-256 in 1 MiB chunks so a 3 GB weight file never sits in memory.
    static func sha256Hex(of url: URL) throws -> String {
        var hasher = SHA256()
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

enum OnDeviceDisk {
    static func fileSize(_ url: URL) -> Int64? {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? nil
    }

    /// What the system thinks can still be written for this app, including purgeable space.
    static func availableCapacity(for directory: URL) -> Int64 {
        let values = try? directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage ?? 0
    }

    /// Downloads need 10% headroom on top of the advertised size.
    static func requiredBytes(forDownloadBytes bytes: Int64) -> Int64 {
        Int64((Double(bytes) * 1.1).rounded(.up))
    }

    static func hasEnoughStorage(available: Int64, required: Int64) -> Bool {
        available >= required
    }

    /// Directory of the containing volume, so capacity checks work before `Models/` exists.
    static func volumeDirectory(for url: URL) -> URL {
        let existing = FileManager.default.fileExists(atPath: url.path) ? url : url.deletingLastPathComponent()
        return existing
    }
}
/// Tracks the current network path so a cellular or low-data download can be confirmed first.
final class OnDeviceNetworkMonitor: @unchecked Sendable {
    static let shared = OnDeviceNetworkMonitor()

    private let lock = NSLock()
    private var path: NWPath?

    init() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            self.lock.lock()
            self.path = path
            self.lock.unlock()
        }
        monitor.start(queue: DispatchQueue(label: "net.icuai.interviewspeakingcoach.network"))
    }

    /// iOS asks before using a metered or low-data link.
    var isExpensiveOrConstrained: Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let path else { return false }
        return path.isExpensive || path.isConstrained
    }

    /// The `network` field of the download log entry.
    var kind: String {
        lock.lock()
        defer { lock.unlock() }
        guard let path else { return "other" }
        if path.usesInterfaceType(.wifi) { return "wifi" }
        if path.usesInterfaceType(.cellular) { return "cellular" }
        if path.usesInterfaceType(.wiredEthernet) { return "wired" }
        return "other"
    }
}

/// Owns `Application Support/InterviewSpeakingCoach/Models/`: manifests, verified downloads and deletion.
/// Nothing here imports MLX, so the store can be exercised without weights.
actor OnDeviceStore {
    static let completeMarkerName = ".complete"

    let modelsDirectory: URL
    private let downloader: OnDeviceFileDownloader
    private let network: OnDeviceNetworkMonitor
    private var downloadingID: String?

    init(modelsDirectory: URL = OnDeviceStore.defaultModelsDirectory(),
         configuration: URLSessionConfiguration = .default,
         network: OnDeviceNetworkMonitor = .shared) {
        self.modelsDirectory = modelsDirectory
        self.downloader = OnDeviceFileDownloader(configuration: configuration)
        self.network = network
    }

    static func defaultModelsDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("InterviewSpeakingCoach", isDirectory: true)
            .appendingPathComponent("Models", isDirectory: true)
    }

    static func logFileURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("InterviewSpeakingCoach", isDirectory: true)
            .appendingPathComponent(OnDeviceLog.fileName)
    }

    var isDownloading: Bool { downloadingID != nil }
    var downloadingModelID: String? { downloadingID }
    /// Cellular or low-data mode: confirm before a large download (iOS).
    nonisolated var isOnMeteredNetwork: Bool { network.isExpensiveOrConstrained }

    func modelDirectory(_ model: OnDeviceModel) -> URL {
        modelsDirectory.appendingPathComponent(model.directoryName, isDirectory: true)
    }

    /// Creates `Models/` and keeps it out of iCloud backups: the weights can be fetched again.
    @discardableResult
    func prepareModelsDirectory() throws -> URL {
        try FileManager.default.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var directory = modelsDirectory
        try? directory.setResourceValues(values)
        return modelsDirectory
    }

    /// `.complete` containing the pinned revision is the only sign of a finished download.
    func isDownloaded(_ model: OnDeviceModel) -> Bool {
        let marker = modelDirectory(model).appendingPathComponent(Self.completeMarkerName)
        guard let text = try? String(contentsOf: marker, encoding: .utf8) else { return false }
        return text.trimmingCharacters(in: .whitespacesAndNewlines) == model.revision
    }

    func downloadedModelIDs() -> [String] {
        OnDeviceCatalog.all.filter { isDownloaded($0) }.map(\.id)
    }

    func downloadedBytes(_ model: OnDeviceModel) -> Int64 {
        Self.directoryBytes(modelDirectory(model))
    }

    func availableCapacity() -> Int64 {
        OnDeviceDisk.availableCapacity(for: OnDeviceDisk.volumeDirectory(for: modelsDirectory))
    }

    /// Storage gate used before a download starts and by the row that shows 「存储不足」.
    func hasEnoughStorage(for model: OnDeviceModel) -> Bool {
        OnDeviceDisk.hasEnoughStorage(available: availableCapacity(),
                                      required: OnDeviceDisk.requiredBytes(forDownloadBytes: model.downloadBytes))
    }

    // MARK: - Manifest

    static func manifestURL(for model: OnDeviceModel) -> URL? {
        URL(string: "\(OnDeviceCatalog.baseURL)/api/models/\(model.repoID)/revision/\(model.revision)?blobs=true")
    }

    /// The files a download fetches: everything except hidden files, `.gitattributes` and `README.md`.
    nonisolated static func parseManifest(_ data: Data) throws -> [OnDeviceManifestFile] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let siblings = object["siblings"] as? [[String: Any]] else {
            throw OnDeviceStoreError.manifestFailed("unexpected JSON")
        }
        return siblings.compactMap { sibling in
            guard let name = sibling["rfilename"] as? String,
                  OnDeviceCatalog.isDownloadable(fileName: name) else { return nil }
            let lfs = sibling["lfs"] as? [String: Any]
            let size = (lfs?["size"] as? NSNumber)?.int64Value
                ?? (sibling["size"] as? NSNumber)?.int64Value
                ?? 0
            return OnDeviceManifestFile(name: name, size: size, sha256: lfs?["sha256"] as? String)
        }
    }

    func files(for model: OnDeviceModel) async throws -> [OnDeviceManifestFile] {
        guard let url = Self.manifestURL(for: model) else {
            throw OnDeviceStoreError.manifestFailed(model.repoID)
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 60
        let (data, response) = try await downloader.data(request)
        if let response, !(200...299).contains(response.statusCode) {
            throw OnDeviceStoreError.httpStatus(response.statusCode)
        }
        return try Self.parseManifest(data)
    }

    /// `https://huggingface.co/<repoID>/resolve/<revision>/<file>`; nothing else is fetched.
    nonisolated static func fileURL(for model: OnDeviceModel, fileName: String) throws -> URL {
        let characters = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~/")
        guard let encoded = fileName.addingPercentEncoding(withAllowedCharacters: characters),
              let url = URL(string: "\(OnDeviceCatalog.baseURL)/\(model.repoID)/resolve/\(model.revision)/\(encoded)"),
              isAllowed(url: url) else {
            throw OnDeviceStoreError.insecureURL(fileName)
        }
        return url
    }

    /// Only `https://huggingface.co/…` is fetched: no http, no other host, no token.
    nonisolated static func isAllowed(url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && url.host?.lowercased() == "huggingface.co"
    }

    // MARK: - Download

    /// Downloads and verifies one model. `.complete` is written only after every file passed its
    /// size and SHA-256 check, so an interrupted download never looks finished.
    func download(_ model: OnDeviceModel,
                  progress: @escaping @Sendable (Int64) -> Void) async throws -> OnDeviceDownloadReport {
        guard downloadingID == nil else { throw OnDeviceStoreError.downloadInProgress }
        downloadingID = model.id
        defer { downloadingID = nil }

        let start = Date()
        let networkKind = network.kind
        try prepareModelsDirectory()

        let manifest = try await files(for: model)
        guard !manifest.isEmpty else { throw OnDeviceStoreError.emptyManifest }

        let required = OnDeviceDisk.requiredBytes(forDownloadBytes: model.downloadBytes)
        let available = OnDeviceDisk.availableCapacity(for: OnDeviceDisk.volumeDirectory(for: modelsDirectory))
        guard OnDeviceDisk.hasEnoughStorage(available: available, required: required) else {
            throw OnDeviceStoreError.notEnoughStorage(requiredBytes: required, availableBytes: available)
        }

        let directory = modelDirectory(model)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        var verifiedBytes: Int64 = 0
        var filesDownloaded = 0
        var filesSkipped = 0
        var checkedSHA = false

        for file in manifest {
            try Task.checkCancellation()
            let destination = directory.appendingPathComponent(file.name)
            guard destination.standardizedFileURL.path.hasPrefix(directory.standardizedFileURL.path + "/") else {
                throw OnDeviceStoreError.outsideModelsDirectory(destination.path)
            }

            if Self.isAlreadyVerified(destination, file: file) {
                verifiedBytes += file.size
                filesSkipped += 1
                progress(verifiedBytes)
                continue
            }

            let url = try Self.fileURL(for: model, fileName: file.name)
            let request = URLRequest(url: url, timeoutInterval: 3600)
            let (temporary, response) = try await downloader.download(request) { written in
                progress(verifiedBytes + written)
            }
            defer { try? FileManager.default.removeItem(at: temporary) }

            if !(200...299).contains(response.statusCode) {
                throw OnDeviceStoreError.httpStatus(response.statusCode)
            }
            let actual = OnDeviceDisk.fileSize(temporary) ?? 0
            guard actual == file.size else {
                throw OnDeviceStoreError.sizeMismatch(file: file.name, expected: file.size, actual: actual)
            }
            if let hash = file.sha256 {
                checkedSHA = true
                guard try OnDeviceHash.sha256Hex(of: temporary) == hash else {
                    throw OnDeviceStoreError.checksumMismatch(file.name)
                }
            }
            try? FileManager.default.removeItem(at: destination)
            // Some repos put files in subfolders (`eval/summary.json`); the check above already
            // proved the path stays inside the model directory, so creating the parent is safe.
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: temporary, to: destination)
            verifiedBytes += file.size
            filesDownloaded += 1
            progress(verifiedBytes)
        }

        try Data(model.revision.utf8)
            .write(to: directory.appendingPathComponent(Self.completeMarkerName), options: .atomic)

        let seconds = Date().timeIntervalSince(start)
        return OnDeviceDownloadReport(bytes: model.downloadBytes,
                                      seconds: seconds,
                                      megabytesPerSecond: seconds > 0 ? Double(model.downloadBytes) / 1_000_000 / seconds : 0,
                                      filesDownloaded: filesDownloaded,
                                      filesSkipped: filesSkipped,
                                      sha256Verified: checkedSHA,
                                      network: networkKind)
    }

    /// A file left by an earlier, interrupted attempt is only trusted after re-checking it.
    nonisolated static func isAlreadyVerified(_ url: URL, file: OnDeviceManifestFile) -> Bool {
        guard let size = OnDeviceDisk.fileSize(url), size == file.size else { return false }
        guard let hash = file.sha256 else { return true }
        return (try? OnDeviceHash.sha256Hex(of: url)) == hash
    }

    // MARK: - Delete

    func delete(_ model: OnDeviceModel) throws -> Int64 {
        try removeDirectory(at: modelDirectory(model))
    }

    /// Only paths inside `Models/` can be removed; the path is always built from a catalog entry.
    func removeDirectory(at directory: URL) throws -> Int64 {
        let path = directory.standardizedFileURL.path
        let root = modelsDirectory.standardizedFileURL.path
        guard path != root, path.hasPrefix(root + "/") else {
            throw OnDeviceStoreError.outsideModelsDirectory(path)
        }
        let bytes = Self.directoryBytes(directory)
        if FileManager.default.fileExists(atPath: path) {
            try FileManager.default.removeItem(at: directory)
        }
        return bytes
    }

    nonisolated static func directoryBytes(_ directory: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(at: directory,
                                                              includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey])
        else { return 0 }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            if values?.isRegularFile == true { total += Int64(values?.fileSize ?? 0) }
        }
        return total
    }

}

