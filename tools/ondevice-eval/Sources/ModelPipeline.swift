import CryptoKit
import Foundation

// MARK: - Remote manifest

struct RemoteFile: Codable, Equatable {
    var name: String
    var size: Int64
    /// Present for files stored through Git LFS; small files only get a size check.
    var sha256: String?
    var url: URL
}

protocol ModelSource {
    func files(repoID: String, revision: String) async throws -> [RemoteFile]
    /// Writes one file to `destination`, replacing whatever is there.
    func download(_ file: RemoteFile, to destination: URL) async throws
}

struct HFModelSource: ModelSource {
    var baseURL = URL(string: "https://huggingface.co")!

    private struct Manifest: Decodable {
        struct Sibling: Decodable {
            struct LFS: Decodable {
                var sha256: String?
                var size: Int64?
            }

            var rfilename: String
            var size: Int64?
            var lfs: LFS?
        }

        var siblings: [Sibling]
    }

    func files(repoID: String, revision: String) async throws -> [RemoteFile] {
        // `?blobs=true` adds the LFS sha256 and the byte size of each file.
        let url = baseURL
            .appendingPathComponent("api/models")
            .appendingPathComponent(repoID)
            .appendingPathComponent("revision")
            .appendingPathComponent(revision)
            .appending(queryItems: [URLQueryItem(name: "blobs", value: "true")])
        var request = URLRequest(url: url)
        request.timeoutInterval = 60
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw PipelineError.manifestFailed("\(url.absoluteString) → \((response as? HTTPURLResponse)?.statusCode ?? -1)")
        }
        let manifest = try JSONDecoder().decode(Manifest.self, from: data)
        return manifest.siblings
            .filter { !$0.rfilename.hasPrefix(".") && $0.rfilename != "README.md" }
            .compactMap { sibling in
                guard let size = sibling.lfs?.size ?? sibling.size else { return nil }
                return RemoteFile(name: sibling.rfilename,
                                  size: size,
                                  sha256: sibling.lfs?.sha256,
                                  url: baseURL
                                    .appendingPathComponent(repoID)
                                    .appendingPathComponent("resolve")
                                    .appendingPathComponent(revision)
                                    .appendingPathComponent(sibling.rfilename))
            }
    }

    func download(_ file: RemoteFile, to destination: URL) async throws {
        var lastError: Error?
        for attempt in 0..<3 {
            do {
                var request = URLRequest(url: file.url)
                request.timeoutInterval = 300
                let (temporary, response) = try await URLSession.shared.download(for: request)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    throw PipelineError.downloadFailed("\(file.name) → \((response as? HTTPURLResponse)?.statusCode ?? -1)")
                }
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                try FileManager.default.moveItem(at: temporary, to: destination)
                return
            } catch {
                lastError = error
                if attempt < 2 { try? await Task.sleep(nanoseconds: 2_000_000_000) }
            }
        }
        throw lastError ?? PipelineError.downloadFailed(file.name)
    }
}

// MARK: - Disk space

enum DiskSpace {
    /// Raw `df -h /` line, kept so the report can quote the same command the spec asks for.
    static func dfLine(mountPoint: String = "/") -> String {
        #if os(macOS)
        let output = run("/bin/df", ["-h", mountPoint])
        return output.split(separator: "\n").last.map(String.init) ?? "df 无输出"
        #else
        return "df 不可用（iOS）"
        #endif
    }

    /// Available bytes from `df -k /`; falls back to FileManager on iOS or if the tool fails.
    static func availableBytes(mountPoint: String = "/") -> Int64 {
        #if os(macOS)
        let output = run("/bin/df", ["-k", mountPoint])
        let lines = output.split(separator: "\n")
        if lines.count >= 2 {
            let columns = lines[1].split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            if columns.count >= 4, let kilobytes = Int64(columns[3]) {
                return kilobytes * 1024
            }
        }
        #endif
        let url = URL(fileURLWithPath: mountPoint)
        if let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let bytes = values.volumeAvailableCapacityForImportantUsage {
            return Int64(bytes)
        }
        return 0
    }

    static func availableGigabytes(mountPoint: String = "/") -> Double {
        Double(availableBytes(mountPoint: mountPoint)) / 1_000_000_000
    }

    /// `du -sh` output for a directory, quoted verbatim in the report.
    static func duLine(_ url: URL) -> String {
        #if os(macOS)
        let output = run("/usr/bin/du", ["-sh", url.path]).trimmingCharacters(in: .whitespacesAndNewlines)
        return output.isEmpty ? "du 无输出" : output
        #else
        return "du 不可用（iOS）"
        #endif
    }

    private static func run(_ executable: String, _ arguments: [String]) -> String {
        #if os(macOS)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return String(decoding: data, as: UTF8.self)
        } catch {
            return ""
        }
        #else
        return ""
        #endif
    }
}

// MARK: - Errors

enum PipelineError: LocalizedError {
    case missingWeights(String)
    case manifestFailed(String)
    case downloadFailed(String)
    case checkFailed(String)
    case notEnoughSpace(requiredGigabytes: Double, availableGigabytes: Double)
    case tooManyModelDirectories([String])
    case outsideModelsDirectory(String)

    var errorDescription: String? {
        switch self {
        case .missingWeights(let path): return "模型目录不存在：\(path)"
        case .manifestFailed(let detail): return "文件清单获取失败：\(detail)"
        case .downloadFailed(let detail): return "下载失败：\(detail)"
        case .checkFailed(let detail): return "校验失败：\(detail)"
        case .notEnoughSpace(let required, let available):
            return "剩余空间不足：需要 ≥ \(required) GB，实际 \(String(format: "%.1f", available)) GB"
        case .tooManyModelDirectories(let names):
            return "models/ 下超过 2 个模型目录：\(names.joined(separator: ", "))"
        case .outsideModelsDirectory(let path):
            return "拒绝删除 models/ 之外的路径：\(path)"
        }
    }
}

enum SHA256File {
    static func hex(ofData data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func hex(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 8 * 1024 * 1024) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
