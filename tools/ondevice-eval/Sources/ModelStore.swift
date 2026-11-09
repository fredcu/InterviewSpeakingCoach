import Foundation

// MARK: - Model store

struct DeletionReport: Codable {
    var candidate: String
    var path: String
    var duLine: String
}

struct DownloadReport: Codable {
    var candidate: String
    var repoID: String
    var revision: String
    var directory: String
    var seconds: Double
    var megabytesPerSecond: Double
    var bytes: Int64
    var fileCount: Int
    var downloadedFiles: Int
    var skippedFiles: Int
    var sha256Checked: [String]
    var sha256Skipped: [String]
    var freeGigabytesBefore: Double
    var dfLineBefore: String
    var reusedExistingDirectory: Bool
}

/// Owns `models/`: at most two candidate directories (the one being tested and the one being
/// downloaded), free-space checks before each download, and deletion after testing.
actor ModelStore {
    let root: URL
    let requiredFreeGigabytes: Double
    private var downloadingCandidate: String?

    init(root: URL, requiredFreeGigabytes: Double = 15) {
        self.root = root
        self.requiredFreeGigabytes = requiredFreeGigabytes
    }

    var isDownloading: Bool { downloadingCandidate != nil }

    func directory(for candidate: Candidate) -> URL? {
        guard let name = candidate.directoryName else { return nil }
        return root.appendingPathComponent(name, isDirectory: true)
    }

    /// Directory names that actually contain files; empty leftovers do not count against the cap.
    func installedDirectoryNames() -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        return names.sorted().filter { name in
            let url = root.appendingPathComponent(name, isDirectory: true)
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
                  isDirectory.boolValue else { return false }
            let contents = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
            return !contents.isEmpty
        }
    }

    func freeGigabytes() -> Double {
        DiskSpace.availableGigabytes()
    }

    func checkFreeSpace() throws {
        let available = DiskSpace.availableGigabytes()
        guard available >= requiredFreeGigabytes else {
            throw PipelineError.notEnoughSpace(requiredGigabytes: requiredFreeGigabytes,
                                               availableGigabytes: available)
        }
    }

    /// Marks a download as in flight. Only one download may run at a time (3.2), so a second one
    /// is refused instead of overwriting the slot, and a third directory is refused as well.
    func beginDownload(candidate: Candidate) throws {
        if let downloadingCandidate {
            throw PipelineError.downloadFailed("已有下载在进行：\(downloadingCandidate)")
        }
        guard let directory = directory(for: candidate) else {
            throw PipelineError.downloadFailed("\(candidate.id) 没有目录名")
        }
        let alreadyThere = installedDirectoryNames().contains(directory.lastPathComponent)
        if !alreadyThere {
            let names = installedDirectoryNames()
            guard names.count < 2 else {
                throw PipelineError.tooManyModelDirectories(names)
            }
        }
        downloadingCandidate = candidate.id
    }

    func endDownload(candidate: Candidate) {
        if downloadingCandidate == candidate.id { downloadingCandidate = nil }
    }

    func remove(candidate: Candidate) throws -> DeletionReport {
        guard let directory = directory(for: candidate) else {
            throw PipelineError.missingWeights(candidate.id)
        }
        let path = directory.standardizedFileURL.path
        let rootPath = root.standardizedFileURL.path
        guard path == rootPath || path.hasPrefix(rootPath + "/") else {
            throw PipelineError.outsideModelsDirectory(path)
        }
        let duLine = DiskSpace.duLine(directory)
        print("删除模型目录：\(path)")
        print("  du -sh: \(duLine)")
        if FileManager.default.fileExists(atPath: path) {
            try FileManager.default.removeItem(at: directory)
        }
        return DeletionReport(candidate: candidate.id, path: path, duLine: duLine)
    }
}

// MARK: - Downloader

struct ModelDownloader {
    let source: ModelSource
    let store: ModelStore

    private struct VerifiedMarker: Codable {
        var revision: String
        var files: [String: Int64]
    }

    func download(candidate: Candidate) async throws -> DownloadReport {
        guard let repoID = candidate.repoID, let revision = candidate.revision,
              let directory = await store.directory(for: candidate) else {
            throw PipelineError.downloadFailed("\(candidate.id) 缺少 repo / revision / 目录名")
        }
        let freeBefore = await store.freeGigabytes()
        let dfLine = DiskSpace.dfLine()
        try await store.checkFreeSpace()
        try await store.beginDownload(candidate: candidate)

        do {
            let manifest = try await source.files(repoID: repoID, revision: revision)
            guard !manifest.isEmpty else {
                throw PipelineError.manifestFailed("\(repoID) 在 \(revision) 没有文件")
            }
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

            let markerURL = directory.appendingPathComponent(".verified.json")
            let existing = (try? Data(contentsOf: markerURL))
                .flatMap { try? JSONDecoder().decode(VerifiedMarker.self, from: $0) }
            let reuse = existing?.revision == revision && existing?.files.count == manifest.count
            let alreadyPresent = reuse && manifest.allSatisfy { file in
                let url = directory.appendingPathComponent(file.name)
                let size = fileSize(url)
                return size == file.size
            }

            let start = Date()
            var downloaded = 0
            var skipped = 0
            var shaChecked: [String] = []
            var shaSkipped: [String] = []

            if alreadyPresent {
                skipped = manifest.count
                shaSkipped = manifest.compactMap(\.sha256)
            } else {
                for file in manifest {
                    let destination = directory.appendingPathComponent(file.name)
                    let size = fileSize(destination)
                    if size == file.size, let hash = file.sha256,
                       (try? SHA256File.hex(of: destination)) == hash {
                        skipped += 1
                        shaSkipped.append(file.name)
                        continue
                    }
                    if size == file.size, file.sha256 == nil {
                        skipped += 1
                        continue
                    }
                    try await source.download(file, to: destination)
                    downloaded += 1
                }
                // Verify everything that was just downloaded, plus the whole manifest by size.
                for file in manifest {
                    let destination = directory.appendingPathComponent(file.name)
                    let size = fileSize(destination)
                    guard size == file.size else {
                        try? FileManager.default.removeItem(at: destination)
                        throw PipelineError.checkFailed("\(file.name) 大小 \(size) ≠ \(file.size)")
                    }
                    if let hash = file.sha256 {
                        guard try SHA256File.hex(of: destination) == hash else {
                            try? FileManager.default.removeItem(at: destination)
                            throw PipelineError.checkFailed("\(file.name) sha256 不符")
                        }
                        shaChecked.append(file.name)
                    } else {
                        shaSkipped.append(file.name)
                    }
                }
                let marker = VerifiedMarker(revision: revision,
                                            files: Dictionary(uniqueKeysWithValues: manifest.map { ($0.name, $0.size) }))
                try JSONEncoder().encode(marker).write(to: markerURL)
            }

            let seconds = Date().timeIntervalSince(start)
            let bytes = manifest.reduce(Int64(0)) { $0 + $1.size }
            await store.endDownload(candidate: candidate)
            return DownloadReport(candidate: candidate.id,
                                  repoID: repoID,
                                  revision: revision,
                                  directory: directory.path,
                                  seconds: seconds,
                                  megabytesPerSecond: seconds > 0 ? Double(bytes) / 1_000_000 / seconds : 0,
                                  bytes: bytes,
                                  fileCount: manifest.count,
                                  downloadedFiles: downloaded,
                                  skippedFiles: skipped,
                                  sha256Checked: shaChecked,
                                  sha256Skipped: shaSkipped,
                                  freeGigabytesBefore: freeBefore,
                                  dfLineBefore: dfLine,
                                  reusedExistingDirectory: alreadyPresent)
        } catch {
            await store.endDownload(candidate: candidate)
            throw error
        }
    }

    /// Report for a directory that was already on disk (the pre-downloaded Qwen weights).
    func describeExisting(candidate: Candidate) async throws -> DownloadReport? {
        guard let repoID = candidate.repoID, let revision = candidate.revision,
              let directory = await store.directory(for: candidate) else { return nil }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        guard !names.isEmpty else { return nil }
        let bytes = names.reduce(Int64(0)) { total, name in
            total + (fileSize(directory.appendingPathComponent(name)) ?? 0)
        }
        return DownloadReport(candidate: candidate.id,
                              repoID: repoID,
                              revision: revision,
                              directory: directory.path,
                              seconds: 0,
                              megabytesPerSecond: 0,
                              bytes: bytes,
                              fileCount: names.count,
                              downloadedFiles: 0,
                              skippedFiles: names.count,
                              sha256Checked: [],
                              sha256Skipped: [],
                              freeGigabytesBefore: await store.freeGigabytes(),
                              dfLineBefore: DiskSpace.dfLine(),
                              reusedExistingDirectory: true)
    }

    private func fileSize(_ url: URL) -> Int64? {
        (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? nil
    }
}
