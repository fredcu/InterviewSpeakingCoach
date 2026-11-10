import XCTest
import CryptoKit
@testable import InterviewSpeakingCoach

// MARK: - Stub server

/// Answers the Hugging Face manifest, the file downloads and the Chat Completions calls, and
/// records every request so a test can prove that no network request was made.
final class OnDeviceStubProtocol: URLProtocol {
    struct ManifestFile {
        var name: String
        var data: Data
        var sha256: String?
        var declaredSize: Int64?
    }

    static let defaultChatContent = #"{"ipa":"/rɪˈplenɪʃmənt/","syllables":["re","plen","ish","ment"],"stressIndex":1,"tip":"Stress the second syllable.","pitfall":null,"examples":["Stock replenishment starts on Monday."]}"#

    static var manifestFiles: [ManifestFile] = []
    static var requests: [URL] = []
    static var responseDelayMicroseconds: UInt32 = 0
    static var chatContent = defaultChatContent

    static func reset() {
        manifestFiles = []
        requests = []
        responseDelayMicroseconds = 0
        chatContent = defaultChatContent
    }

    static var fileRequests: [URL] {
        requests.filter { $0.path.contains("/resolve/") }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url else { return }
        Self.requests.append(url)
        if Self.responseDelayMicroseconds > 0 { usleep(Self.responseDelayMicroseconds) }

        if url.path.contains("/api/models/") {
            let siblings: [[String: Any]] = Self.manifestFiles.map { file in
                let size = Int(file.declaredSize ?? Int64(file.data.count))
                var entry: [String: Any] = ["rfilename": file.name, "size": size]
                if let sha = file.sha256 {
                    entry["lfs"] = ["sha256": sha, "size": size]
                }
                return entry
            }
            send((try? JSONSerialization.data(withJSONObject: ["siblings": siblings])) ?? Data())
        } else if url.path.hasSuffix("/chat/completions") {
            let payload: [String: Any] = [
                "choices": [["message": ["content": Self.chatContent], "finish_reason": "stop"]],
                "usage": ["prompt_tokens": 11, "completion_tokens": 7]
            ]
            send((try? JSONSerialization.data(withJSONObject: payload)) ?? Data())
        } else if url.path.hasSuffix("/models") {
            send((try? JSONSerialization.data(withJSONObject: ["data": [["id": "stub-model"]]])) ?? Data())
        } else {
            // Manifest names may contain a folder (`eval/summary.json`), so match on the path suffix.
            let data = Self.manifestFiles.first { file in
                url.path.hasSuffix("/" + file.name)
            }?.data ?? Data()
            send(data)
        }
    }

    private func send(_ data: Data) {
        guard let url = request.url,
              let response = HTTPURLResponse(url: url,
                                             statusCode: 200,
                                             httpVersion: "HTTP/1.1",
                                             headerFields: ["Content-Length": "\(data.count)"]) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if !data.isEmpty { client?.urlProtocol(self, didLoad: data) }
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// Records the calls the `LLMClient` on-device hook receives.
final class OnDeviceGeneratorRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var _tasks: [LLMTask] = []
    private var _modelIDs: [String] = []
    var failure: Error?

    var tasks: [LLMTask] { lock.lock(); defer { lock.unlock() }; return _tasks }
    var modelIDs: [String] { lock.lock(); defer { lock.unlock() }; return _modelIDs }

    func generate(modelID: String, task: LLMTask, system: String, user: String) throws -> String {
        lock.lock()
        _tasks.append(task)
        _modelIDs.append(modelID)
        lock.unlock()
        if let failure { throw failure }
        switch task {
        case .wordCard:
            return OnDeviceStubProtocol.defaultChatContent
        case .evaluate:
            return #"{"relevance":4,"specificity":3,"structure":4,"grammar":4,"notes":"ok","nextQuestion":"","isFollowUp":false}"#
        default:
            return "Stub answer for \(task.rawValue)."
        }
    }
}

/// Collects the progress values a download reports, which arrive on arbitrary threads.
final class OnDeviceProgressRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var _values: [Int64] = []
    var values: [Int64] { lock.lock(); defer { lock.unlock() }; return _values }
    func record(_ value: Int64) { lock.lock(); _values.append(value); lock.unlock() }
}

/// A stub generation path, so a test can "load" a model without any weights.
final class OnDeviceStubRunner: OnDeviceModelRunner, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls = 0
    var calls: Int { lock.lock(); defer { lock.unlock() }; return _calls }

    func generate(system: String, user: String, maxTokens: Int) async throws -> OnDeviceRawOutput {
        lock.lock()
        _calls += 1
        lock.unlock()
        return OnDeviceRawOutput(text: "stub", promptTokens: 1, completionTokens: 1,
                                 ttftSeconds: 0, totalSeconds: 0)
    }
}

/// Holds the stub loader until the test opens it, so "loading" can be interrupted on purpose.
final class OnDeviceGate: @unchecked Sendable {
    private let semaphore = DispatchSemaphore(value: 0)

    func wait() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                self.semaphore.wait()
                continuation.resume()
            }
        }
    }

    func open() { semaphore.signal() }
}

/// Shared fixtures: stub session, temporary directories and a tiny synthetic model.
enum OnDeviceTestSupport {
    static func configuration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [OnDeviceStubProtocol.self]
        return configuration
    }

    static func session() -> URLSession {
        URLSession(configuration: configuration())
    }

    static func temporaryDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ondevice-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func temporaryFileURL(_ name: String) -> URL {
        temporaryDirectory().appendingPathComponent(name)
    }

    /// A tiny stand-in model: its bytes come from the stub manifest, not from Hugging Face.
    static func syntheticModel(thinking: OnDeviceThinking = .none) -> OnDeviceModel {
        OnDeviceModel(id: "test-model",
                      displayName: "Test Model",
                      repoID: "test-org/test-model",
                      revision: String(repeating: "a", count: 40),
                      directoryName: "test-model",
                      thinking: thinking,
                      downloadBytes: 64)
    }

    static func sha256(_ data: Data) -> String {
        var hasher = SHA256()
        hasher.update(data: data)
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func defaultFiles() -> [OnDeviceStubProtocol.ManifestFile] {
        let config = Data(#"{"model_type":"test"}"#.utf8)
        let weights = Data("safetensors-weights".utf8)
        return [
            OnDeviceStubProtocol.ManifestFile(name: "config.json",
                                              data: config,
                                              sha256: nil,
                                              declaredSize: nil),
            OnDeviceStubProtocol.ManifestFile(name: "model.safetensors",
                                              data: weights,
                                              sha256: sha256(weights),
                                              declaredSize: nil)
        ]
    }

    @MainActor static func settings() -> AppSettings {
        let defaults = UserDefaults(suiteName: "OD-1-\(UUID().uuidString)")!
        return AppSettings(defaults: defaults)
    }
}


// MARK: - Tests

@MainActor
final class OnDeviceTests: XCTestCase {
    private var originalLanguage: Any?

    override func setUp() {
        super.setUp()
        originalLanguage = UserDefaults.standard.object(forKey: "appLanguage")
        UserDefaults.standard.set("zh-Hans", forKey: "appLanguage")
        OnDeviceStubProtocol.reset()
    }

    override func tearDown() {
        OnDeviceStubProtocol.reset()
        if let originalLanguage {
            UserDefaults.standard.set(originalLanguage, forKey: "appLanguage")
        } else {
            UserDefaults.standard.removeObject(forKey: "appLanguage")
        }
        super.tearDown()
    }

    // MARK: 1. Catalog

    func testCatalogHasAllFifteenModels() {
        let expected: [(id: String, repoID: String, revision: String, directory: String)] = [
            ("gemma-4-e2b-it-4bit", "mlx-community/gemma-4-e2b-it-4bit", "238767527555cb75a05732a84dff5d6ba0dd6809", "gemma-4-e2b-it-4bit"),
            ("gemma-4-e4b-text-mixed-3.4bpw", "maglun/Gemma-4-E4B-it-Text-MLX-Mixed-3.40bpw", "420d07cf551b6334f1f8b2cd2333d5c283add30b", "Gemma-4-E4B-it-Text-MLX-Mixed-3.40bpw"),
            ("gemma-4-e4b-qat-oq3e-text", "RepublicOfKorokke/gemma-4-E4B-it-qat-q4_0-unquantized-oQ3e-text-fp16", "9e155f30dcd1d948d0981a419be4a60d9e3b021a", "gemma-4-E4B-it-qat-q4_0-unquantized-oQ3e-text-fp16"),
            ("gemma-4-e4b-it-3bit", "salohcin714/gemma-4-E4B-it-3bit-mlx", "4e36ab66c9ef31a66c1a60af891354ca074bebfe", "gemma-4-E4B-it-3bit-mlx"),
            ("gemma-4-e2b-qat-phone", "roman220220/gemma-4-E2B-it-qat-phone-mlx", "d7cdd65ea09c97c55856b8fcc238ef99e130ba19", "gemma-4-E2B-it-qat-phone-mlx"),
            ("qwen3.5-4b-4bit", "mlx-community/Qwen3.5-4B-4bit", "0e7ffd5c629ef7719d4cbc04069232580bfa9d9c", "Qwen3.5-4B-4bit"),
            ("qwen3-4b-2507-4bit", "mlx-community/Qwen3-4B-Instruct-2507-4bit", "50d427756c6b1b2fe0c0a10f67fbda1fc8e82c1b", "Qwen3-4B-Instruct-2507-4bit"),
            ("qwen3.5-2b-4bit", "mlx-community/Qwen3.5-2B-4bit", "674aaa7240b91e8012fcad5d791b7dfe5ba90207", "Qwen3.5-2B-4bit"),
            ("lfm2.5-2.6b-4bit", "mlx-community/LFM2.5-2.6B-4bit", "72a08228cf703cd7dc0187abf4edbbd8e935f864", "LFM2.5-2.6B-4bit"),
            ("ministral-3-3b-4bit", "mlx-community/Ministral-3-3B-Instruct-2512-4bit", "a962dcb09eee4169c890e544c9eb938f1113fdee", "Ministral-3-3B-Instruct-2512-4bit"),
            ("phi-4-mini-4bit", "mlx-community/Phi-4-mini-instruct-4bit", "ac1c269cb4222a4e136a3d09edad301056c1f36a", "Phi-4-mini-instruct-4bit"),
            ("granite-4.1-3b-4bit", "mlx-community/granite-4.1-3b-4bit", "b1b476b5a17c46b7d6cd663b4a8ed44b66720aef", "granite-4.1-3b-4bit"),
            ("smollm3-3b-4bit", "mlx-community/SmolLM3-3B-4bit", "d3a7e0594d6642dbcfb7d149bed8b0bdf49f95ce", "SmolLM3-3B-4bit"),
            ("ternary-bonsai-8b-2bit", "prism-ml/Ternary-Bonsai-8B-mlx-2bit", "9260b24298e4211e804663e9f519962cf59f34be", "Ternary-Bonsai-8B-mlx-2bit"),
            ("ternary-bonsai-4b-2bit", "prism-ml/Ternary-Bonsai-4B-mlx-2bit", "e1374ad6bf9b1b56afd743936b8faa33c409a75f", "Ternary-Bonsai-4B-mlx-2bit")
        ]

        XCTAssertEqual(OnDeviceCatalog.all.count, 15)
        XCTAssertEqual(OnDeviceCatalog.all.map(\.id), expected.map(\.id))
        for (model, item) in zip(OnDeviceCatalog.all, expected) {
            XCTAssertEqual(model.repoID, item.repoID)
            XCTAssertEqual(model.revision, item.revision)
            XCTAssertEqual(model.directoryName, item.directory)
            XCTAssertEqual(model.revision.count, 40, "\(model.id) revision must be a commit hash")
            XCTAssertTrue(model.revision.allSatisfy(\.isHexDigit))
            XCTAssertFalse(model.directoryName.contains("/"))
            XCTAssertFalse(model.directoryName.contains(".."))
            XCTAssertGreaterThan(model.downloadBytes, 0)
            XCTAssertFalse(model.displayName.contains("(MLX"), "display names stay short")
        }
        XCTAssertEqual(Set(OnDeviceCatalog.all.map(\.id)).count, 15, "ids must be unique")
        XCTAssertTrue(OnDeviceCatalog.all.allSatisfy { !$0.id.contains("qat-mobile") },
                      "the qat-mobile builds do not load with mlx-swift-lm 3.32.3")

        // The four small Gemma builds sit right after Gemma 4 E2B, in this order.
        let expectedBytes: [String: Int64] = [
            "gemma-4-e4b-text-mixed-3.4bpw": 3_204_936_947,
            "gemma-4-e4b-qat-oq3e-text": 3_484_881_934,
            "gemma-4-e4b-it-3bit": 3_298_445_510,
            "gemma-4-e2b-qat-phone": 3_246_488_896
        ]
        for (id, bytes) in expectedBytes {
            XCTAssertEqual(OnDeviceCatalog.model(id: id)?.downloadBytes, bytes, "\(id) file sizes come from the pinned revision")
        }
        let ids = OnDeviceCatalog.all.map(\.id)
        let anchor = ids.firstIndex(of: "gemma-4-e2b-it-4bit")
        XCTAssertNotNil(anchor)
        if let anchor, anchor + 4 < ids.count {
            XCTAssertEqual(Array(ids[(anchor + 1)...(anchor + 4)]),
                           ["gemma-4-e4b-text-mixed-3.4bpw",
                            "gemma-4-e4b-qat-oq3e-text",
                            "gemma-4-e4b-it-3bit",
                            "gemma-4-e2b-qat-phone"])
        } else {
            XCTFail("the four Gemma builds must follow gemma-4-e2b-it-4bit")
        }
    }

    func testCatalogAuthorsComeFromRepositoryOwners() throws {
        for model in OnDeviceCatalog.all {
            XCTAssertFalse(model.author.isEmpty, model.id)
            XCTAssertFalse(model.author.contains("/"), model.id)
            XCTAssertTrue(model.repoID.hasPrefix("\(model.author)/"), model.id)
        }

        let gemma = try XCTUnwrap(OnDeviceCatalog.model(id: "gemma-4-e4b-text-mixed-3.4bpw"))
        XCTAssertEqual(gemma.author, "maglun")
    }

    // MARK: 2. Storage gate

    func testStorageGateNeedsTenPercentHeadroom() {
        XCTAssertEqual(OnDeviceDisk.requiredBytes(forDownloadBytes: 1_000), 1_100)
        XCTAssertTrue(OnDeviceDisk.hasEnoughStorage(available: 1_100, required: 1_100))
        XCTAssertFalse(OnDeviceDisk.hasEnoughStorage(available: 1_099, required: 1_100))
    }

    // MARK: 3. Download

    func testDownloadWritesCompleteMarkerAndReusesVerifiedFiles() async throws {
        let root = OnDeviceTestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        OnDeviceStubProtocol.manifestFiles = OnDeviceTestSupport.defaultFiles()
        let model = OnDeviceTestSupport.syntheticModel()
        let store = OnDeviceStore(modelsDirectory: root, configuration: OnDeviceTestSupport.configuration())

        let progress = OnDeviceProgressRecorder()
        let report = try await store.download(model) { progress.record($0) }
        XCTAssertEqual(report.filesDownloaded, 2)
        XCTAssertEqual(report.filesSkipped, 0)
        XCTAssertTrue(report.sha256Verified)
        XCTAssertFalse(progress.values.isEmpty)

        let directory = root.appendingPathComponent(model.directoryName)
        let marker = directory.appendingPathComponent(OnDeviceStore.completeMarkerName)
        XCTAssertEqual(try String(contentsOf: marker, encoding: .utf8), model.revision)
        let downloaded = await store.isDownloaded(model)
        XCTAssertTrue(downloaded)

        // Without the marker a second run re-checks the local files instead of fetching them again.
        try FileManager.default.removeItem(at: marker)
        let before = OnDeviceStubProtocol.fileRequests.count
        let second = try await store.download(model) { _ in }
        XCTAssertEqual(second.filesDownloaded, 0)
        XCTAssertEqual(second.filesSkipped, 2)
        XCTAssertEqual(OnDeviceStubProtocol.fileRequests.count, before)
    }

    func testDownloadCreatesSubdirectoriesAndSkipsThemOnSecondRun() async throws {
        let root = OnDeviceTestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let config = Data(#"{"model_type":"test"}"#.utf8)
        let summary = Data(#"{"score":1}"#.utf8)
        OnDeviceStubProtocol.manifestFiles = [
            OnDeviceStubProtocol.ManifestFile(name: "config.json", data: config, sha256: nil, declaredSize: nil),
            OnDeviceStubProtocol.ManifestFile(name: "eval/summary.json", data: summary,
                                              sha256: OnDeviceTestSupport.sha256(summary), declaredSize: nil)
        ]
        let model = OnDeviceTestSupport.syntheticModel()
        let store = OnDeviceStore(modelsDirectory: root, configuration: OnDeviceTestSupport.configuration())

        let report = try await store.download(model) { _ in }
        XCTAssertEqual(report.filesDownloaded, 2)
        XCTAssertEqual(report.filesSkipped, 0)

        let directory = root.appendingPathComponent(model.directoryName)
        let nested = directory.appendingPathComponent("eval").appendingPathComponent("summary.json")
        XCTAssertEqual(try Data(contentsOf: nested), summary)
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: directory.appendingPathComponent(OnDeviceStore.completeMarkerName).path))

        // The second run re-verifies both files locally and downloads neither.
        let before = OnDeviceStubProtocol.fileRequests.count
        let second = try await store.download(model) { _ in }
        XCTAssertEqual(second.filesDownloaded, 0)
        XCTAssertEqual(second.filesSkipped, 2)
        XCTAssertEqual(OnDeviceStubProtocol.fileRequests.count, before, "no file request on the second run")
    }

    func testManifestPathsCannotEscapeTheModelDirectory() async throws {
        let root = OnDeviceTestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = OnDeviceTestSupport.syntheticModel()
        let store = OnDeviceStore(modelsDirectory: root, configuration: OnDeviceTestSupport.configuration())
        let directory = root.appendingPathComponent(model.directoryName)

        // A dot-prefixed name is dropped as a hidden file, so the manifest is empty and nothing runs.
        OnDeviceStubProtocol.manifestFiles = [
            OnDeviceStubProtocol.ManifestFile(name: "../x.json", data: Data("x".utf8),
                                              sha256: nil, declaredSize: nil)
        ]
        do {
            _ = try await store.download(model) { _ in }
            XCTFail("a manifest with only ../x.json must fail")
        } catch let error as OnDeviceStoreError {
            XCTAssertEqual(error, .emptyManifest)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("x.json").path))

        // A nested path that resolves above the model directory is refused before anything is moved.
        OnDeviceStubProtocol.manifestFiles = [
            OnDeviceStubProtocol.ManifestFile(name: "config.json", data: Data(#"{"model_type":"test"}"#.utf8),
                                              sha256: nil, declaredSize: nil),
            OnDeviceStubProtocol.ManifestFile(name: "a/../../x.json", data: Data("x".utf8),
                                              sha256: nil, declaredSize: nil)
        ]
        do {
            _ = try await store.download(model) { _ in }
            XCTFail("a manifest path outside the model directory must be refused")
        } catch let error as OnDeviceStoreError {
            guard case .outsideModelsDirectory = error else {
                return XCTFail("unexpected error \(error)")
            }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("x.json").path))
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: directory.appendingPathComponent(OnDeviceStore.completeMarkerName).path))
    }

    func testChecksumMismatchFailsWithoutMarkerOrLeftoverFile() async throws {
        let root = OnDeviceTestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let weights = Data("safetensors-weights".utf8)
        OnDeviceStubProtocol.manifestFiles = [
            OnDeviceStubProtocol.ManifestFile(name: "model.safetensors",
                                              data: weights,
                                              sha256: OnDeviceTestSupport.sha256(Data("something else".utf8)),
                                              declaredSize: nil)
        ]
        let model = OnDeviceTestSupport.syntheticModel()
        let store = OnDeviceStore(modelsDirectory: root, configuration: OnDeviceTestSupport.configuration())

        do {
            _ = try await store.download(model) { _ in }
            XCTFail("a bad checksum must fail the download")
        } catch let error as OnDeviceStoreError {
            XCTAssertEqual(error, .checksumMismatch("model.safetensors"))
        }

        let directory = root.appendingPathComponent(model.directoryName)
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: directory.appendingPathComponent(OnDeviceStore.completeMarkerName).path))
        XCTAssertFalse(FileManager.default.fileExists(
            atPath: directory.appendingPathComponent("model.safetensors").path))
        let downloaded = await store.isDownloaded(model)
        XCTAssertFalse(downloaded)
    }

    func testSizeMismatchFailsWithoutMarker() async throws {
        let root = OnDeviceTestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        OnDeviceStubProtocol.manifestFiles = [
            OnDeviceStubProtocol.ManifestFile(name: "config.json",
                                              data: Data("{}".utf8),
                                              sha256: nil,
                                              declaredSize: 999)
        ]
        let model = OnDeviceTestSupport.syntheticModel()
        let store = OnDeviceStore(modelsDirectory: root, configuration: OnDeviceTestSupport.configuration())

        do {
            _ = try await store.download(model) { _ in }
            XCTFail("a wrong size must fail the download")
        } catch let error as OnDeviceStoreError {
            XCTAssertEqual(error, .sizeMismatch(file: "config.json", expected: 999, actual: 2))
        }
        let downloaded = await store.isDownloaded(model)
        XCTAssertFalse(downloaded)
    }

    func testSecondDownloadIsRefusedWhileOneRuns() async throws {
        let root = OnDeviceTestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        OnDeviceStubProtocol.manifestFiles = OnDeviceTestSupport.defaultFiles()
        OnDeviceStubProtocol.responseDelayMicroseconds = 150_000
        let model = OnDeviceTestSupport.syntheticModel()
        let store = OnDeviceStore(modelsDirectory: root, configuration: OnDeviceTestSupport.configuration())

        let first = Task { try await store.download(model) { _ in } }
        try await Task.sleep(nanoseconds: 60_000_000)
        do {
            _ = try await store.download(model) { _ in }
            XCTFail("only one download may run at a time")
        } catch let error as OnDeviceStoreError {
            XCTAssertEqual(error, .downloadInProgress)
        }
        let report = try await first.value
        XCTAssertEqual(report.filesDownloaded, 2)
    }

    func testDeleteRemovesTheFolderAndRefusesPathsOutsideModels() async throws {
        let root = OnDeviceTestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        OnDeviceStubProtocol.manifestFiles = OnDeviceTestSupport.defaultFiles()
        let model = OnDeviceTestSupport.syntheticModel()
        let store = OnDeviceStore(modelsDirectory: root, configuration: OnDeviceTestSupport.configuration())
        _ = try await store.download(model) { _ in }

        let directory = root.appendingPathComponent(model.directoryName)
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.path))
        let bytes = try await store.delete(model)
        XCTAssertGreaterThan(bytes, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))

        let outside = OnDeviceTestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: outside) }
        do {
            _ = try await store.removeDirectory(at: outside)
            XCTFail("paths outside Models/ must be refused")
        } catch let error as OnDeviceStoreError {
            XCTAssertEqual(error, .outsideModelsDirectory(outside.standardizedFileURL.path))
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: outside.path))
    }

    func testOnlyHTTPSHuggingFaceURLsAreAllowed() throws {
        let model = OnDeviceTestSupport.syntheticModel()
        XCTAssertFalse(OnDeviceStore.isAllowed(url: URL(string: "http://huggingface.co/a/b")!))
        XCTAssertFalse(OnDeviceStore.isAllowed(url: URL(string: "https://example.com/a/b")!))
        XCTAssertTrue(OnDeviceStore.isAllowed(url: try OnDeviceStore.fileURL(for: model, fileName: "config.json")))
    }


    // MARK: 4. Routing

    func testOnDeviceProviderServesAllSixTasksWithoutNetwork() async throws {
        let usageURL = OnDeviceTestSupport.temporaryFileURL("usage.jsonl")
        let recorder = OnDeviceGeneratorRecorder()
        let configuration = LLMConfiguration(provider: .onDevice,
                                             serverURL: "",
                                             modelID: "qwen3.5-2b-4bit")
        let client = LLMClient(configuration: configuration,
                               session: OnDeviceTestSupport.session(),
                               usageLogURL: usageURL) { modelID, task, system, user in
            try recorder.generate(modelID: modelID, task: task, system: system, user: user)
        }

        _ = try await client.firstQuestion()
        _ = try await client.modelAnswer(question: "Tell me about yourself.")
        _ = try await client.evaluate(question: "Q", transcript: "A", earlier: [], hasNext: false, metrics: nil)
        let card = try await client.wordCard(word: "replenishment", context: nil)
        _ = try await client.pronunciationFeedback(target: "T", transcript: "T", mismatchedWords: [], metrics: nil)
        _ = try await client.wordDrillFeedback(word: "replenishment",
                                               card: card,
                                               targetText: "T",
                                               transcript: "T",
                                               result: .unclear,
                                               heardAs: nil,
                                               confidence: nil,
                                               alternatives: [],
                                               recentResults: [])

        XCTAssertEqual(recorder.tasks,
                       [.firstQuestion, .modelAnswer, .evaluate, .wordCard, .pronunciationFeedback, .wordDrillFeedback])
        XCTAssertEqual(Set(recorder.modelIDs), ["qwen3.5-2b-4bit"])
        XCTAssertTrue(OnDeviceStubProtocol.requests.isEmpty, "the on-device path must not touch the network")
        XCTAssertEqual(UsageLog.entries(at: usageURL), [])
    }

    func testOnDeviceWithoutSelectionFailsBeforeAnyWork() async throws {
        let recorder = OnDeviceGeneratorRecorder()
        let configuration = LLMConfiguration(provider: .onDevice, serverURL: "", modelID: "")
        let client = LLMClient(configuration: configuration,
                               session: OnDeviceTestSupport.session()) { modelID, task, system, user in
            try recorder.generate(modelID: modelID, task: task, system: system, user: user)
        }

        do {
            _ = try await client.firstQuestion()
            XCTFail("an empty selection must throw")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("请先在设置里选择一个本机模型"),
                          error.localizedDescription)
        }
        XCTAssertTrue(recorder.tasks.isEmpty)
        XCTAssertTrue(OnDeviceStubProtocol.requests.isEmpty)
    }

    func testOnDeviceFailureIsReportedWithoutFallingBack() async throws {
        struct StubFailure: LocalizedError { var errorDescription: String? { "boom" } }
        let configuration = LLMConfiguration(provider: .onDevice,
                                             serverURL: "",
                                             modelID: "qwen3.5-2b-4bit")
        let client = LLMClient(configuration: configuration,
                               session: OnDeviceTestSupport.session()) { _, _, _, _ in
            throw StubFailure()
        }

        do {
            _ = try await client.firstQuestion()
            XCTFail("an engine error must surface")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("端侧模型不可用：boom"),
                          error.localizedDescription)
        }
        XCTAssertTrue(OnDeviceStubProtocol.requests.isEmpty, "no silent fallback to a server")
    }

    func testLocalAndOpenAIProvidersStillUseTheNetwork() async throws {
        let recorder = OnDeviceGeneratorRecorder()
        let local = LLMClient(configuration: LLMConfiguration(provider: .local,
                                                              serverURL: "https://lmstudio.invalid/v1",
                                                              modelID: "stub-model"),
                              session: OnDeviceTestSupport.session()) { modelID, task, system, user in
            try recorder.generate(modelID: modelID, task: task, system: system, user: user)
        }
        let localAnswer = try await local.firstQuestion()
        XCTAssertEqual(localAnswer, OnDeviceStubProtocol.defaultChatContent)

        let openAI = LLMClient(configuration: LLMConfiguration(provider: .openAI,
                                                               serverURL: LLMConfiguration.openAIBaseURL,
                                                               modelID: "gpt-test"),
                               session: OnDeviceTestSupport.session()) { modelID, task, system, user in
            try recorder.generate(modelID: modelID, task: task, system: system, user: user)
        }
        _ = try await openAI.firstQuestion()

        XCTAssertTrue(recorder.tasks.isEmpty, "the on-device hook must not run for server providers")
        XCTAssertEqual(OnDeviceStubProtocol.requests.filter { $0.path.hasSuffix("/chat/completions") }.count, 2)
    }


    // MARK: 5. Selection in Settings

    func testLaunchClearsASelectionThatIsNotDownloaded() async throws {
        let root = OnDeviceTestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = OnDeviceTestSupport.settings()
        let store = OnDeviceStore(modelsDirectory: root, configuration: OnDeviceTestSupport.configuration())
        let models = OnDeviceModels(settings: settings, store: store,
                                    logURL: root.appendingPathComponent(OnDeviceLog.fileName))

        settings.onDeviceModelID = "qwen3.5-2b-4bit"
        await models.load()
        XCTAssertEqual(settings.onDeviceModelID, "", "a model without .complete is not selectable")

        settings.onDeviceModelID = "not-in-the-catalog"
        await models.load()
        XCTAssertEqual(settings.onDeviceModelID, "")
    }

    func testFirstDownloadIsSelectedAndAnExistingPickIsKept() async throws {
        let root = OnDeviceTestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        OnDeviceStubProtocol.manifestFiles = OnDeviceTestSupport.defaultFiles()
        let settings = OnDeviceTestSupport.settings()
        let store = OnDeviceStore(modelsDirectory: root, configuration: OnDeviceTestSupport.configuration())
        let models = OnDeviceModels(settings: settings, store: store,
                                    logURL: root.appendingPathComponent(OnDeviceLog.fileName))
        let model = OnDeviceTestSupport.syntheticModel()

        models.download(model)
        try await waitUntil { models.downloadedIDs.contains(model.id) }
        XCTAssertEqual(settings.onDeviceModelID, model.id, "the first finished download becomes the selection")

        // A different, already chosen model stays chosen.
        settings.onDeviceModelID = "qwen3.5-2b-4bit"
        models.download(model)
        try await waitUntil { models.downloadingID == nil }
        XCTAssertEqual(settings.onDeviceModelID, "qwen3.5-2b-4bit")
    }

    func testDeletingTheSelectedModelClearsTheSelection() async throws {
        let root = OnDeviceTestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = OnDeviceTestSupport.settings()
        let store = OnDeviceStore(modelsDirectory: root, configuration: OnDeviceTestSupport.configuration())
        let models = OnDeviceModels(settings: settings, store: store,
                                    logURL: root.appendingPathComponent(OnDeviceLog.fileName))
        let model = try XCTUnwrap(OnDeviceCatalog.model(id: "qwen3.5-2b-4bit"))

        let directory = root.appendingPathComponent(model.directoryName)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(model.revision.utf8).write(to: directory.appendingPathComponent(OnDeviceStore.completeMarkerName))
        await models.load()
        XCTAssertTrue(models.downloadedIDs.contains(model.id))

        models.select(model)
        XCTAssertEqual(settings.onDeviceModelID, model.id)
        models.delete(model)
        try await waitUntil { settings.onDeviceModelID.isEmpty }
        XCTAssertFalse(models.downloadedIDs.contains(model.id))
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path))
    }

    // MARK: 5a. State ownership

    func testDownloadKeepsRunningWhenTheSettingsViewIsRebuilt() async throws {
        let root = OnDeviceTestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        OnDeviceStubProtocol.manifestFiles = OnDeviceTestSupport.defaultFiles()
        OnDeviceStubProtocol.responseDelayMicroseconds = 150_000
        let settings = OnDeviceTestSupport.settings()
        let store = OnDeviceStore(modelsDirectory: root, configuration: OnDeviceTestSupport.configuration())
        let models = OnDeviceModels(settings: settings, store: store,
                                    logURL: root.appendingPathComponent(OnDeviceLog.fileName))
        let model = OnDeviceTestSupport.syntheticModel()

        models.download(model)
        try await waitUntil { models.downloadingID == model.id }

        // Views are values; a freshly built page must not own or reset the download.
        _ = OnDeviceModelsView()
        _ = OnDeviceModelsView()

        XCTAssertEqual(models.downloadingID, model.id)
        XCTAssertTrue(models.isDownloading)
        try await waitUntil { models.downloadedIDs.contains(model.id) }
        XCTAssertNil(models.downloadingID)
    }


    // MARK: 6. On-device log

    func testGenerateEventHasEveryFieldAndNoSystemPromptText() throws {
        let logURL = OnDeviceTestSupport.temporaryFileURL(OnDeviceLog.fileName)
        let model = OnDeviceTestSupport.syntheticModel()
        let secret = "SECRET-JD-AND-RESUME-\(UUID().uuidString)"
        let system = String(repeating: "x", count: 40) + secret

        let record = OnDeviceGenerateRecord(model: model,
                                           task: .evaluate,
                                           outcome: "ok",
                                           error: nil,
                                           systemPromptCharacters: system.count,
                                           userPrompt: "user prompt text",
                                           output: "raw output",
                                           hadThinkTags: true,
                                           promptTokens: 120,
                                           completionTokens: 80,
                                           maxTokens: 1200,
                                           hitMaxTokens: false,
                                           ttftSeconds: 0.4,
                                           totalSeconds: 3.2,
                                           tokensPerSecond: 25,
                                           physFootprintPeakBytes: 1_000,
                                           availableMemoryStartBytes: nil,
                                           availableMemoryEndBytes: nil,
                                           thermalStateStart: "nominal",
                                           thermalStateEnd: "fair",
                                           coldLoad: true)
        OnDeviceLog.generate(record, to: logURL)

        let events = OnDeviceLog.events(at: logURL)
        XCTAssertEqual(events.count, 1)
        let event = try XCTUnwrap(events.first)
        for key in ["time", "event", "modelID", "revision", "appVersion", "device", "physicalMemoryBytes",
                    "task", "outcome", "error", "systemPromptCharacters", "userPrompt", "output",
                    "hadThinkTags", "promptTokens", "completionTokens", "maxTokens", "hitMaxTokens",
                    "ttftSeconds", "totalSeconds", "tokensPerSecond", "physFootprintPeakBytes",
                    "availableMemoryStartBytes", "availableMemoryEndBytes", "thermalStateStart",
                    "thermalStateEnd", "coldLoad"] {
            XCTAssertNotNil(event[key], "generate event is missing \(key)")
        }
        XCTAssertEqual(event["event"] as? String, "generate")
        XCTAssertEqual(event["modelID"] as? String, model.id)
        XCTAssertEqual(event["revision"] as? String, model.revision)
        XCTAssertEqual(event["systemPromptCharacters"] as? Int, system.count)
        XCTAssertEqual(event["userPrompt"] as? String, "user prompt text")
        XCTAssertTrue(event["availableMemoryStartBytes"] is NSNull, "missing values are written as null")

        let text = try String(contentsOf: logURL, encoding: .utf8)
        XCTAssertFalse(text.contains(secret), "the system prompt itself is never logged")
    }

    func testInflightMarkerBecomesATerminatedEventAndIsRemovedAfterNormalWork() throws {
        let logURL = OnDeviceTestSupport.temporaryFileURL(OnDeviceLog.fileName)
        let markerURL = OnDeviceLog.inflightFileURL(for: logURL)

        OnDeviceLog.beginInflight(.init(modelID: "qwen3.5-2b-4bit",
                                        task: "evaluate",
                                        phase: "generate",
                                        startedAt: OnDeviceLog.isoTimestamp(),
                                        systemPromptCharacters: 1234,
                                        availableMemoryBytes: 5_000),
                                  at: logURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: markerURL.path))

        // Next launch: the marker only exists when the previous run was killed.
        let recovered = OnDeviceLog.recoverInflight(at: logURL)
        XCTAssertEqual(recovered?.modelID, "qwen3.5-2b-4bit")
        XCTAssertFalse(FileManager.default.fileExists(atPath: markerURL.path))

        let events = OnDeviceLog.events(at: logURL)
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?["event"] as? String, "terminated")
        XCTAssertEqual(events.first?["phase"] as? String, "generate")
        XCTAssertEqual(events.first?["task"] as? String, "evaluate")
        XCTAssertEqual(events.first?["systemPromptCharacters"] as? Int, 1234)
        XCTAssertEqual(events.first?["availableMemoryBytes"] as? Int, 5_000)

        // A normal run clears its marker, so the next launch adds nothing.
        OnDeviceLog.beginInflight(.init(modelID: "qwen3.5-2b-4bit",
                                        task: "evaluate",
                                        phase: "generate",
                                        startedAt: OnDeviceLog.isoTimestamp(),
                                        systemPromptCharacters: 10,
                                        availableMemoryBytes: nil),
                                  at: logURL)
        OnDeviceLog.endInflight(at: logURL)
        XCTAssertNil(OnDeviceLog.inflight(at: logURL))
        XCTAssertNil(OnDeviceLog.recoverInflight(at: logURL))
        XCTAssertEqual(OnDeviceLog.events(at: logURL).count, 1)
    }


    func testCorruptLogLinesAreSkipped() throws {
        let logURL = OnDeviceTestSupport.temporaryFileURL(OnDeviceLog.fileName)
        try FileManager.default.createDirectory(at: logURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try """
        {"event":"delete"}
        not json at all
        {"event":"download","bytes":12}

        """.write(to: logURL, atomically: true, encoding: .utf8)

        let events = OnDeviceLog.events(at: logURL)
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(events.map { $0["event"] as? String }, ["delete", "download"])
    }

    // MARK: 7. Think tags

    func testThinkTagsAreStrippedAndReported() {
        let complete = OnDeviceThinkStripper.strip("<thinkreasoning</think>{\"a\":1}")
        XCTAssertEqual(complete.text, "{\"a\":1}")
        XCTAssertTrue(complete.hadThinkTags)

        let multiLine = OnDeviceThinkStripper.strip("pre\n<think\na\nb\n</think>\n{\"a\":1}")
        XCTAssertEqual(multiLine.text, "pre\n\n{\"a\":1}")
        XCTAssertTrue(multiLine.hadThinkTags)

        // Cut off by the token limit: the reasoning tail must not reach the parser.
        let truncated = OnDeviceThinkStripper.strip("answer<thinknever closed")
        XCTAssertEqual(truncated.text, "answer")
        XCTAssertTrue(truncated.hadThinkTags)

        let plain = OnDeviceThinkStripper.strip("  just text  ")
        XCTAssertEqual(plain.text, "just text")
        XCTAssertFalse(plain.hadThinkTags)
    }

    // MARK: 2b. Screen stays awake while either side runs

    func testScreenAwakeCounterSurvivesOneSideFinishing() {
        let baseline = OnDeviceScreenAwake.activeCount
        OnDeviceScreenAwake.begin()   // a download starts
        OnDeviceScreenAwake.begin()   // a generation starts
        OnDeviceScreenAwake.end()     // the generation ends
        XCTAssertEqual(OnDeviceScreenAwake.activeCount, baseline + 1,
                       "the download still needs the screen on")
        OnDeviceScreenAwake.end()     // the download ends
        XCTAssertEqual(OnDeviceScreenAwake.activeCount, baseline)

        // Extra ends never go below zero, and the counter is restored for the other tests.
        OnDeviceScreenAwake.end()
        XCTAssertEqual(OnDeviceScreenAwake.activeCount, max(0, baseline - 1))
        OnDeviceScreenAwake.begin()
        XCTAssertEqual(OnDeviceScreenAwake.activeCount, max(0, baseline - 1) + 1)
        if OnDeviceScreenAwake.activeCount > baseline {
            OnDeviceScreenAwake.end()
        }
    }

    // MARK: 3b. A failed delete keeps the row

    func testFailedDeleteKeepsTheModelAndReportsTheError() async throws {
        let root = OnDeviceTestSupport.temporaryDirectory()
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.path) }
        defer { try? FileManager.default.removeItem(at: root) }
        // The log must not live inside `root`: the test makes that directory read-only.
        let logRoot = OnDeviceTestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: logRoot) }
        let logURL = logRoot.appendingPathComponent(OnDeviceLog.fileName)
        let settings = OnDeviceTestSupport.settings()
        let store = OnDeviceStore(modelsDirectory: root, configuration: OnDeviceTestSupport.configuration())
        let models = OnDeviceModels(settings: settings, store: store, logURL: logURL)
        let model = try XCTUnwrap(OnDeviceCatalog.model(id: "qwen3.5-2b-4bit"))

        let directory = root.appendingPathComponent(model.directoryName)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(model.revision.utf8).write(to: directory.appendingPathComponent(OnDeviceStore.completeMarkerName))
        await models.load()
        models.select(model)
        XCTAssertTrue(models.downloadedIDs.contains(model.id))

        // Removing a child directory needs write permission on `Models/`; take it away.
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: root.path)

        models.delete(model)
        try await waitUntil { models.error(for: model) != nil }

        XCTAssertTrue(models.downloadedIDs.contains(model.id), "the row must stay in Downloaded")
        XCTAssertEqual(settings.onDeviceModelID, model.id, "the selection survives a failed delete")
        XCTAssertTrue(FileManager.default.fileExists(atPath: directory.path), "the files are still there")

        let event = OnDeviceLog.events(at: logURL).first { $0["event"] as? String == "delete" }
        XCTAssertEqual(event?["bytes"] as? Int, nil as Int?)
        XCTAssertTrue(event?["bytes"] is NSNull, "a failed delete logs bytes null")
        XCTAssertEqual(event?["error"] as? String, models.error(for: model))
    }

    // MARK: 4b. Background during loading

    func testBackgroundDuringLoadStopsBeforeGenerating() async throws {
        let root = OnDeviceTestSupport.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let logURL = root.appendingPathComponent(OnDeviceLog.fileName)
        let model = try XCTUnwrap(OnDeviceCatalog.model(id: "qwen3.5-2b-4bit"))
        let directory = root.appendingPathComponent(model.directoryName)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(model.revision.utf8).write(to: directory.appendingPathComponent(OnDeviceStore.completeMarkerName))

        let gate = OnDeviceGate()
        let runner = OnDeviceStubRunner()
        let store = OnDeviceStore(modelsDirectory: root, configuration: OnDeviceTestSupport.configuration())
        let engine = OnDeviceEngine(store: store, logURL: logURL, loader: { _, _ in
            await gate.wait()
            return runner
        })

        let work = Task {
            try await engine.generate(modelID: model.id, task: .wordCard, system: "system", user: "user")
        }

        var waited = 0.0
        while true {
            if await engine.isWorking { break }
            if waited > 5 {
                XCTFail("the engine never started")
                gate.open()
                return
            }
            try await Task.sleep(nanoseconds: 20_000_000)
            waited += 0.02
        }

        // The app goes to the background while the weights are still loading.
        await engine.handleBackground()
        gate.open()

        do {
            _ = try await work.value
            XCTFail("a background event during loading must cancel the request")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("端侧生成被中断"),
                          error.localizedDescription)
        }

        XCTAssertEqual(runner.calls, 0, "no generation may start after the app went to the background")
        let event = OnDeviceLog.events(at: logURL).first { $0["event"] as? String == "generate" }
        XCTAssertEqual(event?["outcome"] as? String, "cancelled")
        let loaded = await engine.isModelLoaded
        XCTAssertFalse(loaded, "the freshly loaded weights are dropped again")
    }

    // MARK: Helpers

    private func waitUntil(timeout: TimeInterval = 8,
                           _ condition: @escaping @MainActor () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            guard Date() < deadline else {
                XCTFail("condition not met within \(timeout)s")
                return
            }
            try await Task.sleep(nanoseconds: 20_000_000)
        }
    }
}

// MARK: - Real-model smoke test

/// Runs only when both variables point at a model directory, so the default test run stays offline.
/// It downloads the weights with the product's own downloader when they are not there yet.
final class OnDeviceSmokeTests: XCTestCase {
    func testRealModelDownloadsAWordCardAndAnEvaluate() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let directory = environment["ISC_ONDEVICE_SMOKE_DIR"], !directory.isEmpty,
              let modelID = environment["ISC_ONDEVICE_SMOKE_ID"], !modelID.isEmpty else {
            throw XCTSkip("set ISC_ONDEVICE_SMOKE_DIR and ISC_ONDEVICE_SMOKE_ID to run the smoke test")
        }
        let root = URL(fileURLWithPath: directory, isDirectory: true)
        let logURL = root.deletingLastPathComponent().appendingPathComponent(OnDeviceLog.fileName)
        let store = OnDeviceStore(modelsDirectory: root)
        let model = try XCTUnwrap(OnDeviceCatalog.model(id: modelID))

        if await !store.isDownloaded(model) {
            print("SMOKE download \(model.repoID)@\(model.revision) expecting \(model.downloadBytes) bytes")
            let progress = OnDeviceSmokeProgress()
            let start = Date()
            let report = try await store.download(model) { bytes in
                progress.record(bytes, total: model.downloadBytes)
            }
            print("SMOKE download seconds=\(report.seconds) MB/s=\(report.megabytesPerSecond) "
                  + "sha256Verified=\(report.sha256Verified) files=\(report.filesDownloaded) "
                  + "skipped=\(report.filesSkipped) network=\(report.network) "
                  + "wall=\(Date().timeIntervalSince(start)) progressCallbacks=\(progress.calls)")
        }
        let downloaded = await store.isDownloaded(model)
        XCTAssertTrue(downloaded, "\(modelID) has no .complete marker in \(root.path)")

        let engine = OnDeviceEngine(store: store, logURL: logURL)
        let client = LLMClient(configuration: LLMConfiguration(provider: .onDevice,
                                                               serverURL: "",
                                                               modelID: modelID),
                               session: OnDeviceTestSupport.session()) { modelID, task, system, user in
            try await engine.generate(modelID: modelID, task: task, system: system, user: user)
        }

        let card = try await client.wordCard(word: "replenishment", context: nil)
        print("SMOKE wordCard ipa=\(card.ipa) syllables=\(card.syllables) tip=\(card.tip)")

        let review = try await client.evaluate(question: "How do you keep stock accurate?",
                                               transcript: "I check the counts every morning and fix the differences before the store opens.",
                                               earlier: [],
                                               hasNext: false,
                                               metrics: nil)
        print("SMOKE evaluate relevance=\(String(describing: review.relevance)) "
              + "specificity=\(String(describing: review.specificity)) notes=\(review.notes ?? "")")

        XCTAssertTrue(OnDeviceStubProtocol.requests.isEmpty, "no request may reach the network")

        let log = (try? String(contentsOf: logURL, encoding: .utf8)) ?? ""
        for line in log.split(separator: "\n") where line.contains("\"event\":\"generate\"")
            || line.contains("\"event\":\"load\"")
            || line.contains("\"event\":\"download\"") {
            print("SMOKE log \(line)")
        }
    }
}

final class OnDeviceSmokeProgress: @unchecked Sendable {
    private let lock = NSLock()
    private var last = Date()
    private var _calls = 0
    var calls: Int { lock.lock(); defer { lock.unlock() }; return _calls }

    func record(_ bytes: Int64, total: Int64) {
        lock.lock()
        _calls += 1
        let now = Date()
        let due = now.timeIntervalSince(last) >= 10
        if due { last = now }
        lock.unlock()
        if due { print("SMOKE progress \(bytes)/\(total) (\(Int(Double(bytes) / Double(total) * 100))%)") }
    }
}



