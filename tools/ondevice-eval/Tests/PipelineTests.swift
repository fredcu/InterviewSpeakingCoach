import XCTest
@testable import OnDeviceEval

final class PipelineTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("isc-pipeline-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let root { try? FileManager.default.removeItem(at: root) }
    }

    // MARK: - A local directory pretending to be Hugging Face

    final class LocalStubSource: ModelSource, @unchecked Sendable {
        struct Entry {
            var name: String
            var contents: String
        }

        let entries: [String: [Entry]]
        private(set) var manifestRequests = 0
        private(set) var fileDownloads = 0
        private(set) var maxConcurrentDownloads = 0
        private var activeDownloads = 0
        private var manifestCounts: [String: Int] = [:]
        private var pending: [URL: Entry] = [:]
        private let lock = NSLock()
        /// Delay per file, so the pipeline tests really overlap a download with a test.
        let delayNanoseconds: UInt64
        /// Repos whose *first* manifest advertises a sha256 that the delivered bytes do not match.
        var corruptFirstVerification: Set<String> = []
        /// Repos whose *every* manifest advertises a bad sha256, so the download never succeeds.
        var corruptAlways: Set<String> = []

        init(entries: [String: [Entry]], delayNanoseconds: UInt64 = 0) {
            self.entries = entries
            self.delayNanoseconds = delayNanoseconds
        }

        func manifestRequests(for repoID: String) -> Int {
            lock.lock(); defer { lock.unlock() }
            return manifestCounts[repoID] ?? 0
        }

        func files(repoID: String, revision: String) async throws -> [RemoteFile] {
            lock.lock()
            manifestRequests += 1
            let call = (manifestCounts[repoID] ?? 0) + 1
            manifestCounts[repoID] = call
            let corrupt = corruptAlways.contains(repoID)
                || (call == 1 && corruptFirstVerification.contains(repoID))
            lock.unlock()
            guard let list = entries[repoID] else { throw PipelineError.manifestFailed("stub 没有 \(repoID)") }
            return list.map { entry in
                let data = Data(entry.contents.utf8)
                let url = URL(fileURLWithPath: "/stub/\(repoID)/\(entry.name)")
                lock.lock(); pending[url] = entry; lock.unlock()
                let hash = corrupt
                    ? SHA256File.hex(ofData: Data("tampered".utf8))
                    : SHA256File.hex(ofData: data)
                return RemoteFile(name: entry.name,
                                  size: Int64(data.count),
                                  sha256: hash,
                                  url: url)
            }
        }

        func download(_ file: RemoteFile, to destination: URL) async throws {
            lock.lock()
            fileDownloads += 1
            activeDownloads += 1
            maxConcurrentDownloads = max(maxConcurrentDownloads, activeDownloads)
            let entry = pending[file.url]
            lock.unlock()
            defer {
                lock.lock(); activeDownloads -= 1; lock.unlock()
            }
            if delayNanoseconds > 0 {
                try? await Task.sleep(nanoseconds: delayNanoseconds)
            }
            guard let entry else { throw PipelineError.downloadFailed(file.name) }
            try Data(entry.contents.utf8).write(to: destination)
        }
    }

    // MARK: - Helpers

    private func makeCandidate(_ id: String, directory: String) -> Candidate {
        Candidate(id: id,
                  displayName: id,
                  kind: .mlx,
                  repoID: "stub/\(id)",
                  revision: "rev1",
                  directoryName: directory,
                  approxGigabytes: 0.001,
                  license: "test",
                  thinking: .none,
                  alwaysEntersStageB: false)
    }

    // MARK: - Download, verify, reuse, delete

    func testDownloadVerifiesFilesAndReusesVerifiedDirectory() async throws {
        let source = LocalStubSource(entries: ["stub/model-a": [.init(name: "config.json", contents: "{}"),
                                                              .init(name: "weights.safetensors", contents: String(repeating: "a", count: 4096))]])
        let store = ModelStore(root: root, requiredFreeGigabytes: 0)
        let downloader = ModelDownloader(source: source, store: store)
        let candidate = makeCandidate("model-a", directory: "model-a")

        let first = try await downloader.download(candidate: candidate)
        XCTAssertEqual(first.fileCount, 2)
        XCTAssertEqual(first.sha256Checked.count, 2)
        XCTAssertEqual(first.downloadedFiles, 2)
        XCTAssertEqual(source.manifestRequests, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("model-a/.verified.json").path))

        let second = try await downloader.download(candidate: candidate)
        XCTAssertTrue(second.reusedExistingDirectory)
        XCTAssertEqual(second.skippedFiles, 2)
        XCTAssertEqual(second.downloadedFiles, 0)
        XCTAssertEqual(source.fileDownloads, 2, "已校验的目录不应再下载")
    }

    func testCorruptFileFailsTheDownloadAndLeavesNoMarker() async throws {
        let source = LocalStubSource(entries: ["stub/model-a": [.init(name: "weights.safetensors", contents: "short")]])
        let store = ModelStore(root: root, requiredFreeGigabytes: 0)
        let downloader = ModelDownloader(source: source, store: store)
        // Claim a different size than the stub delivers.
        let candidate = makeCandidate("model-a", directory: "model-a")
        let brokenSource = SizeLyingSource(inner: source)
        let brokenDownloader = ModelDownloader(source: brokenSource, store: store)

        do {
            _ = try await brokenDownloader.download(candidate: candidate)
            XCTFail("大小不符时必须失败")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("大小") || error.localizedDescription.contains("sha256"), error.localizedDescription)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("model-a/.verified.json").path))
        let leftover = (try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("model-a").path)) ?? []
        XCTAssertTrue(leftover.isEmpty, "校验失败的模型文件不应留在目标目录：\(leftover)")
    }

    func testDeleteRemovesDirectoryAndRefusesPathsOutsideModelsRoot() async throws {
        let store = ModelStore(root: root, requiredFreeGigabytes: 0)
        let inside = makeCandidate("model-a", directory: "model-a")
        try FileManager.default.createDirectory(at: root.appendingPathComponent("model-a"), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: root.appendingPathComponent("model-a/file.txt"))

        let deletion = try await store.remove(candidate: inside)
        XCTAssertEqual(deletion.path, root.appendingPathComponent("model-a").path)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("model-a").path))

        let outside = makeCandidate("model-b", directory: "../escape")
        do {
            _ = try await store.remove(candidate: outside)
            XCTFail("models/ 之外的路径必须被拒绝")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("拒绝删除"))
        }
    }

    final class SizeLyingSource: ModelSource, @unchecked Sendable {
        let inner: ModelSource

        init(inner: ModelSource) { self.inner = inner }

        func files(repoID: String, revision: String) async throws -> [RemoteFile] {
            try await inner.files(repoID: repoID, revision: revision).map { file in
                var file = file
                file.size += 10
                return file
            }
        }

        func download(_ file: RemoteFile, to destination: URL) async throws {
            try await inner.download(file, to: destination)
        }
    }

    // MARK: - At most two directories, and space checks

    func testThirdModelDirectoryIsRejected() async throws {
        let store = ModelStore(root: root, requiredFreeGigabytes: 0)
        for name in ["model-a", "model-b"] {
            let url = root.appendingPathComponent(name, isDirectory: true)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            try Data("x".utf8).write(to: url.appendingPathComponent("weights.bin"))
        }
        let second = makeCandidate("model-b", directory: "model-b")
        _ = try await store.beginDownload(candidate: second)
        // 3.2: only one download at a time; a second one must be refused, not overwrite the slot.
        do {
            _ = try await store.beginDownload(candidate: makeCandidate("model-b2", directory: "model-b2"))
            XCTFail("已有下载进行中时不应开始第二个下载")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("已有下载在进行"), error.localizedDescription)
        }
        await store.endDownload(candidate: second)
        do {
            _ = try await store.beginDownload(candidate: makeCandidate("model-c", directory: "model-c"))
            XCTFail("已有两个目录时不应开始第三个下载")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("超过 2 个"), error.localizedDescription)
        }
    }

    func testInsufficientSpaceStopsTheDownloadBeforeAnyFileIsFetched() async throws {
        let source = LocalStubSource(entries: ["stub/model-a": [.init(name: "weights.bin", contents: "data")]])
        let store = ModelStore(root: root, requiredFreeGigabytes: 1_000_000_000)
        let downloader = ModelDownloader(source: source, store: store)
        do {
            _ = try await downloader.download(candidate: makeCandidate("model-a", directory: "model-a"))
            XCTFail("空间不足时必须停下")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("剩余空间不足"), "\(error)")
        }
        XCTAssertEqual(source.manifestRequests, 0)
        XCTAssertEqual(source.fileDownloads, 0)
        XCTAssertNil(try? FileManager.default.contentsOfDirectory(atPath: root.path).first)
    }

    func testTestThenDeleteNeverHoldsMoreThanTwoDirectories() async throws {
        let source = LocalStubSource(entries: ["stub/one": [.init(name: "w.bin", contents: "1")],
                                              "stub/two": [.init(name: "w.bin", contents: "2")],
                                              "stub/three": [.init(name: "w.bin", contents: "3")]])
        let store = ModelStore(root: root, requiredFreeGigabytes: 0)
        let downloader = ModelDownloader(source: source, store: store)
        let ids = ["one", "two", "three"]
        var counts: [Int] = []

        for id in ids {
            let candidate = makeCandidate(id, directory: id)
            _ = try await downloader.download(candidate: candidate)
            counts.append(try FileManager.default.contentsOfDirectory(atPath: root.path).count)
            _ = try await store.remove(candidate: candidate)
        }
        XCTAssertTrue(counts.allSatisfy { $0 <= 2 }, "任何时刻最多 2 个目录，实际 \(counts)")
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty, "测完即删")
    }

    // MARK: - Stage rules

    func testStageAGateIsMechanicalAndHonoursTheThreeForcedCandidates() {
        let plain = makeCandidate("plain", directory: "plain")
        let high = StageAPolicy.decide(candidate: plain,
                                       wordCardFirstPassRate: 0.97,
                                       textCheckPassRates: [.pronunciationFeedback: 0.93, .wordDrillFeedback: 0.91])
        XCTAssertTrue(high.entersStageB)
        XCTAssertFalse(high.forced)

        let lowCard = StageAPolicy.decide(candidate: plain,
                                         wordCardFirstPassRate: 0.93,
                                         textCheckPassRates: [.pronunciationFeedback: 1.0, .wordDrillFeedback: 1.0])
        XCTAssertFalse(lowCard.entersStageB)

        let lowText = StageAPolicy.decide(candidate: plain,
                                          wordCardFirstPassRate: 1.0,
                                          textCheckPassRates: [.pronunciationFeedback: 1.0, .wordDrillFeedback: 0.89])
        XCTAssertFalse(lowText.entersStageB)

        let forcedCandidate = Candidate(id: "forced", displayName: "forced", kind: .mlx,
                                        repoID: "stub/forced", revision: "r", directoryName: "forced",
                                        approxGigabytes: 1, license: "test", thinking: .none,
                                        alwaysEntersStageB: true)
        let forced = StageAPolicy.decide(candidate: forcedCandidate,
                                         wordCardFirstPassRate: 0.5,
                                         textCheckPassRates: [:])
        XCTAssertTrue(forced.entersStageB)
        XCTAssertTrue(forced.forced)
    }

    func testStageCRankingUsesParseRateThenPairingThenSize() {
        let scores = [StageCScore(candidate: "b", jsonParseRate: 0.9, strongVsWeakOrdering: 0.8, approxGigabytes: 2.0),
                      StageCScore(candidate: "a", jsonParseRate: 0.9, strongVsWeakOrdering: 0.8, approxGigabytes: 1.0),
                      StageCScore(candidate: "c", jsonParseRate: 0.95, strongVsWeakOrdering: 0.5, approxGigabytes: 3.0),
                      StageCScore(candidate: "d", jsonParseRate: 0.9, strongVsWeakOrdering: 0.9, approxGigabytes: 3.0)]
        let ranking = StageCRanking.rank(scores).map(\.candidate)
        XCTAssertEqual(ranking, ["c", "d", "a", "b"])
    }

    // MARK: - Fixtures and prompt surgery

    private func fixtureURL(_ name: String) throws -> URL {
        for bundle in [Bundle(for: type(of: self)), Bundle.main] {
            if let url = bundle.url(forResource: name, withExtension: "json") { return url }
        }
        let path = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("fixtures/\(name).json")
        guard FileManager.default.fileExists(atPath: path.path) else {
            throw XCTSkip("fixtures/\(name).json 未找到")
        }
        return path
    }

    func testEvaluateFixturesHaveTheRequiredShape() throws {
        let data = try Data(contentsOf: try fixtureURL("evaluate"))
        let fixtures = try JSONDecoder().decode(EvaluateFixtures.self, from: data)

        XCTAssertEqual(fixtures.pairs.count, 2)
        XCTAssertEqual(fixtures.items.count, 30)
        XCTAssertEqual(Set(fixtures.items.map(\.tier)), ["strong", "mid", "weak"])
        for tier in ["strong", "mid", "weak"] {
            XCTAssertEqual(fixtures.items.filter { $0.tier == tier }.count, 10, tier)
        }
        XCTAssertEqual(fixtures.items.filter { $0.length == "ordinary" }.count, 20)
        XCTAssertEqual(fixtures.items.filter { $0.length == "longest" }.count, 10)
        XCTAssertEqual(fixtures.items.filter { $0.metrics != nil }.count, 20)
        XCTAssertEqual(fixtures.items.filter { !$0.hasNext }.count, 15)
        XCTAssertEqual(fixtures.items.filter { $0.costStudy == true }.count, 15)
        XCTAssertTrue(fixtures.items.filter { $0.length == "longest" }.allSatisfy { $0.costStudy == true })

        let earlierCounts = fixtures.items.map { $0.earlier.count }
        XCTAssertEqual(earlierCounts.filter { $0 == 0 }.count, 10)
        XCTAssertEqual(earlierCounts.filter { $0 == 2 }.count, 10)
        XCTAssertEqual(earlierCounts.filter { $0 == 5 }.count, 10)

        for pair in fixtures.pairs {
            let ordinaryLengths = [pair.ordinary.jobDescription.count, pair.ordinary.resumeNotes.count]
            XCTAssertTrue(ordinaryLengths.allSatisfy { (2000...3200).contains($0) }, "\(pair.id) ordinary \(ordinaryLengths)")
            let longestLengths = [pair.longest.jobDescription.count, pair.longest.resumeNotes.count]
            XCTAssertTrue(longestLengths.allSatisfy { (8300...9600).contains($0) }, "\(pair.id) longest \(longestLengths)")
        }

        for item in fixtures.items {
            XCTAssertNotNil(fixtures.pairs.first { $0.id == item.pair }, "item \(item.id)")
            XCTAssertTrue(["ordinary", "longest"].contains(item.length))
            if item.metrics == nil {
                XCTAssertNotEqual(item.tier, "__none__")
            }
        }
    }

    func testInventedNumbersAndTrimmedPrompt() {
        let allowed = Numbers.allowed(in: "We cut stockouts by 12% across 3 sites in 2024.")
        XCTAssertEqual(Numbers.invented(in: "I cut stockouts by 12 percent across 3 sites.", allowed: allowed), [])
        XCTAssertEqual(Numbers.invented(in: "I cut stockouts by 45% in 2025.", allowed: allowed), ["45", "2025"])

        let product = LLMClient.evaluatePrompt(question: "Q",
                                               transcript: "I go there yesterday.",
                                               earlier: [],
                                               hasNext: true,
                                               metrics: nil)
        let trimmed = VariantPrompts.trimmedEvaluatePrompt(product)
        XCTAssertFalse(trimmed.contains("\"suggestedAnswer\""))
        XCTAssertFalse(trimmed.contains("\"nextQuestion\""))
        XCTAssertFalse(trimmed.contains("\"isFollowUp\""))
        XCTAssertTrue(trimmed.contains("\"relevance\""))
        XCTAssertTrue(trimmed.contains("\"notes\""))
        XCTAssertTrue(trimmed.contains("Types must be past_tense, agreement, article, preposition, or other."))
        XCTAssertGreaterThan(product.count, trimmed.count)
    }
    // MARK: - Pipeline orchestration (rework item 4)

    /// Records what the pipeline did, and checks the directory count at the moment of each test.
    final class PipelineRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private let modelsDirectory: URL
        private(set) var tested: [String] = []
        private(set) var directoryCounts: [Int] = []
        private(set) var verifiedAtTest: [String: Bool] = [:]
        /// R1: what `inFlight` reported during the test (prefetch running) and that it went idle
        /// again once the prefetch had finished.
        private(set) var inFlightObservation: [String: (during: Bool, idleAfter: Bool)] = [:]

        init(modelsDirectory: URL) {
            self.modelsDirectory = modelsDirectory
        }

        var maxDirectories: Int {
            lock.lock(); defer { lock.unlock() }
            return directoryCounts.max() ?? 0
        }

        func recordTest(_ id: String) {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: modelsDirectory.path)) ?? []
            let verified = FileManager.default.fileExists(
                atPath: modelsDirectory.appendingPathComponent("\(id)/.verified.json").path)
            lock.lock()
            tested.append(id)
            directoryCounts.append(names.count)
            verifiedAtTest[id] = verified
            lock.unlock()
        }

        func recordDirectoryCount() {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: modelsDirectory.path)) ?? []
            lock.lock()
            directoryCounts.append(names.count)
            lock.unlock()
        }

        func recordInFlight(_ id: String, during: Bool, idleAfter: Bool) {
            lock.lock()
            inFlightObservation[id] = (during: during, idleAfter: idleAfter)
            lock.unlock()
        }
    }

    /// Counts download attempts per candidate so a test can fail only the prefetch of one candidate.
    final class AttemptCounter: @unchecked Sendable {
        private let lock = NSLock()
        private var counts: [String: Int] = [:]

        func next(_ id: String) -> Int {
            lock.lock(); defer { lock.unlock() }
            let value = (counts[id] ?? 0) + 1
            counts[id] = value
            return value
        }
    }

    private func waitUntil(_ predicate: @escaping () async -> Bool, seconds: Double = 4) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if await predicate() { return true }
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        return await predicate()
    }

    private func makeStep(downloader: ModelDownloader,
                          store: ModelStore,
                          recorder: PipelineRecorder,
                          failSpaceFor: Set<String> = [],
                          failSpaceOnFirstAttemptFor: Set<String> = [],
                          probeInFlightFor: Set<String> = []) -> PipelineOrchestrator.Step {
        let attempts = AttemptCounter()
        return PipelineOrchestrator.Step(
            download: { candidate in
                recorder.recordDirectoryCount()
                if failSpaceFor.contains(candidate.id) {
                    throw PipelineError.notEnoughSpace(requiredGigabytes: 15, availableGigabytes: 1)
                }
                if failSpaceOnFirstAttemptFor.contains(candidate.id), attempts.next(candidate.id) == 1 {
                    throw PipelineError.notEnoughSpace(requiredGigabytes: 15, availableGigabytes: 1)
                }
                return try await downloader.download(candidate: candidate)
            },
            test: { candidate, inFlight in
                recorder.recordTest(candidate.id)
                if probeInFlightFor.contains(candidate.id) {
                    let during = await self.waitUntil { await inFlight() }
                    let idleAfter = await self.waitUntil { await !(inFlight()) }
                    recorder.recordInFlight(candidate.id, during: during, idleAfter: idleAfter)
                } else {
                    recorder.recordInFlight(candidate.id, during: false, idleAfter: await !(inFlight()))
                }
                var run = CandidateRun(candidate: candidate)
                run.stageADecision = StageAPolicy.decide(candidate: candidate,
                                                         wordCardFirstPassRate: 1,
                                                         textCheckPassRates: [.pronunciationFeedback: 1,
                                                                              .wordDrillFeedback: 1])
                return run
            },
            delete: { candidate in
                try await store.remove(candidate: candidate)
            },
            isPresent: { candidate in
                let url = self.root.appendingPathComponent(candidate.directoryName ?? "", isDirectory: true)
                let contents = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
                return !contents.isEmpty
            },
            isDownloading: { await store.isDownloading },
            freeGigabytes: { 100 },
            dfLine: { "df stub" })
    }

    private func stubEntries(_ names: [String]) -> [String: [LocalStubSource.Entry]] {
        var entries: [String: [LocalStubSource.Entry]] = [:]
        for name in names {
            entries["stub/\(name)"] = [.init(name: "config.json", contents: "{\"\(name)\":1}"),
                                       .init(name: "weights.bin", contents: String(repeating: name, count: 2048))]
        }
        return entries
    }

    private func seedOnDisk(_ candidate: Candidate) throws {
        let directory = root.appendingPathComponent(candidate.directoryName ?? "", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = candidate.id
        try Data("{\"\(name)\":1}".utf8).write(to: directory.appendingPathComponent("config.json"))
        try Data(String(repeating: name, count: 2048).utf8)
            .write(to: directory.appendingPathComponent("weights.bin"))
    }

    func testOrchestrationDownloadsSeriallyKeepsTwoDirectoriesAndDeletesAfterEachTest() async throws {
        let names = ["one", "two", "three"]
        let candidates = names.map { makeCandidate($0, directory: $0) }
        // "one" is already on disk, standing in for the pre-downloaded Qwen3.5 4B.
        try seedOnDisk(candidates[0])

        let source = LocalStubSource(entries: stubEntries(names), delayNanoseconds: 30_000_000)
        let store = ModelStore(root: root, requiredFreeGigabytes: 0)
        let downloader = ModelDownloader(source: source, store: store)
        let recorder = PipelineRecorder(modelsDirectory: root)

        let result = await PipelineOrchestrator.run(
            candidates: candidates,
            step: makeStep(downloader: downloader, store: store, recorder: recorder))

        XCTAssertEqual(source.maxConcurrentDownloads, 1, "同一时间只能有一个下载")
        XCTAssertLessThanOrEqual(recorder.maxDirectories, 2, "任何时刻 models/ 下最多 2 个目录")
        XCTAssertEqual(recorder.tested.first, "one", "已在磁盘上的候选先测")
        XCTAssertEqual(result.order.first, "one")
        XCTAssertEqual(Set(recorder.tested), Set(names), "每个候选都测到")
        XCTAssertEqual(recorder.verifiedAtTest.filter { $0.value == false }.count, 0,
                       "测试时目录必须已通过校验")
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty,
                      "每个候选测完即删，结束时 models/ 为空")
        XCTAssertNil(result.stopped)
    }

    func testOrchestrationRedownloadsAfterAFailedPrefetch() async throws {
        let names = ["fresh", "flaky", "tail"]
        let candidates = names.map { makeCandidate($0, directory: $0) }
        let source = LocalStubSource(entries: stubEntries(names), delayNanoseconds: 5_000_000)
        // The first manifest for "flaky" advertises a sha256 the delivered bytes do not match.
        source.corruptFirstVerification = ["stub/flaky"]
        let store = ModelStore(root: root, requiredFreeGigabytes: 0)
        let downloader = ModelDownloader(source: source, store: store)
        let recorder = PipelineRecorder(modelsDirectory: root)

        let result = await PipelineOrchestrator.run(
            candidates: candidates,
            step: makeStep(downloader: downloader, store: store, recorder: recorder))

        XCTAssertEqual(recorder.tested, names, "失败的预下载不让下一轮跳过校验")
        XCTAssertEqual(recorder.verifiedAtTest["flaky"], true, "测试前必须重新下载并校验")
        XCTAssertEqual(source.manifestRequests(for: "stub/flaky"), 2,
                       "flaky 被下载两次：失败的预下载 + 下一轮重下")
        XCTAssertEqual(result.downloads.filter { $0.candidate == "flaky" }.count, 1,
                       "只有成功的那一次写进 downloads")
        XCTAssertTrue(result.errors.contains { $0.contains("flaky") }, "失败的预下载要记下来") 
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }

    func testOrchestrationStopsEntireRunWhenDiskSpaceIsLow() async throws {
        let names = ["first", "second", "third", "fourth"]
        let candidates = names.map { makeCandidate($0, directory: $0) }
        let source = LocalStubSource(entries: stubEntries(names), delayNanoseconds: 1_000_000)
        let store = ModelStore(root: root, requiredFreeGigabytes: 0)
        let downloader = ModelDownloader(source: source, store: store)
        let recorder = PipelineRecorder(modelsDirectory: root)

        let result = await PipelineOrchestrator.run(
            candidates: candidates,
            step: makeStep(downloader: downloader, store: store, recorder: recorder,
                           failSpaceFor: ["second"]))

        XCTAssertEqual(result.stopped?.candidate, "second")
        XCTAssertEqual(result.stopped?.dfLine, "df stub", "停止时要带 df -h / 原文")
        XCTAssertEqual(recorder.tested, ["first"], "空间不足后不再测试")
        XCTAssertEqual(source.manifestRequests(for: "stub/third"), 0, "后面的候选不再下载")
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        XCTAssertFalse(leftovers.contains("third"), "没有为后面的候选创建目录")
    }


    // MARK: - Rework 2: download flag, prefetch stop, failed-download cleanup

    func testOrchestrationReportsTheDownloaderFlagNotThePrefetchSlot() async throws {
        let names = ["one", "two", "three"]
        let candidates = names.map { makeCandidate($0, directory: $0) }
        // Slow enough that the prefetch of the next candidate really overlaps the test.
        let source = LocalStubSource(entries: stubEntries(names), delayNanoseconds: 300_000_000)
        let store = ModelStore(root: root, requiredFreeGigabytes: 0)
        let downloader = ModelDownloader(source: source, store: store)
        let recorder = PipelineRecorder(modelsDirectory: root)

        let result = await PipelineOrchestrator.run(
            candidates: candidates,
            step: makeStep(downloader: downloader, store: store, recorder: recorder,
                           probeInFlightFor: ["one", "two"]))

        XCTAssertEqual(recorder.inFlightObservation["one"]?.during, true,
                       "预下载进行中，inFlight 应为 true")
        XCTAssertEqual(recorder.inFlightObservation["one"]?.idleAfter, true,
                       "预下载结束后、本条样本测完前必须读到 false")
        XCTAssertEqual(recorder.inFlightObservation["two"]?.during, true)
        XCTAssertEqual(recorder.inFlightObservation["two"]?.idleAfter, true)
        XCTAssertEqual(recorder.inFlightObservation["three"]?.idleAfter, true,
                       "没有预下载时读到 false")
        XCTAssertEqual(recorder.tested, names)
        XCTAssertNil(result.stopped)
    }

    func testOrchestrationStopsWhenThePrefetchRunsOutOfSpace() async throws {
        let names = ["one", "two", "three"]
        let candidates = names.map { makeCandidate($0, directory: $0) }
        let source = LocalStubSource(entries: stubEntries(names), delayNanoseconds: 1_000_000)
        let store = ModelStore(root: root, requiredFreeGigabytes: 0)
        let downloader = ModelDownloader(source: source, store: store)
        let recorder = PipelineRecorder(modelsDirectory: root)

        // Only the prefetch of "two" runs out of space; its own download would have worked.
        let result = await PipelineOrchestrator.run(
            candidates: candidates,
            step: makeStep(downloader: downloader, store: store, recorder: recorder,
                           failSpaceOnFirstAttemptFor: ["two"]))

        XCTAssertEqual(result.stopped?.candidate, "two")
        XCTAssertEqual(result.stopped?.reason, "预下载时剩余空间不足")
        XCTAssertEqual(result.stopped?.dfLine, "df stub")
        XCTAssertEqual(recorder.tested, ["one"], "预下载空间不足后不再测任何候选")
        XCTAssertEqual(source.manifestRequests(for: "stub/two"), 0, "停止后不再下载 two")
        XCTAssertEqual(source.manifestRequests(for: "stub/three"), 0, "停止后不再下载 three")
        let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
        XCTAssertEqual(leftovers, [], "停止时不留目录")
    }

    func testOrchestrationDeletesTheDirectoryOfAFailedDownload() async throws {
        let names = ["one", "two", "three", "four"]
        let candidates = names.map { makeCandidate($0, directory: $0) }
        let source = LocalStubSource(entries: stubEntries(names), delayNanoseconds: 1_000_000)
        // "two" never verifies, so its own download fails and leaves a half-filled directory.
        source.corruptAlways = ["stub/two"]
        let store = ModelStore(root: root, requiredFreeGigabytes: 0)
        let downloader = ModelDownloader(source: source, store: store)
        let recorder = PipelineRecorder(modelsDirectory: root)

        let result = await PipelineOrchestrator.run(
            candidates: candidates,
            step: makeStep(downloader: downloader, store: store, recorder: recorder))

        XCTAssertEqual(recorder.tested, ["one", "three", "four"], "two 下载失败后跳过，其余照常")
        XCTAssertTrue(result.errors.contains { $0.contains("two 下载失败") }, "\(result.errors)")
        // "two" is corrupt on every attempt, so its own prefetch fails too; no *other* candidate
        // may hit the directory cap afterwards, which is what a leftover directory would cause.
        let prefetchFailures = result.errors.filter { $0.contains("预下载失败") }
        XCTAssertTrue(prefetchFailures.allSatisfy { $0.hasPrefix("two ") },
                      "失败的目录要清掉，后面的预下载不该撞上目录上限：\(prefetchFailures)")
        XCTAssertTrue(result.deletions.contains { $0.candidate == "two" },
                      "当前候选下载失败后要按删除规则删掉它的目录")
        XCTAssertFalse(result.downloads.contains { $0.candidate == "two" })
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty,
                      "结束时 models/ 为空")
    }

    // MARK: - V3 prompt and fixtures (rework items 6, 7, 8)

    func testTrimmedEvaluatePromptIsAValidJSONTemplate() throws {
        let product = LLMClient.evaluatePrompt(question: "Q",
                                               transcript: "I go there yesterday.",
                                               earlier: [],
                                               hasNext: true,
                                               metrics: nil)
        let trimmed = VariantPrompts.trimmedEvaluatePrompt(product)
        let notesLine = trimmed.split(separator: "\n", omittingEmptySubsequences: false)
            .first { $0.contains("\"notes\":") }
        XCTAssertNotNil(notesLine)
        XCTAssertFalse(notesLine?.hasSuffix(",") ?? true, "notes 行不能以逗号结尾")

        guard let start = trimmed.firstIndex(of: "{"), let end = trimmed.lastIndex(of: "}") else {
            return XCTFail("精简提示里没有 JSON 模板")
        }
        let template = String(trimmed[start...end])
        XCTAssertNoThrow(try JSONSerialization.jsonObject(with: Data(template.utf8)),
                         "精简后的 JSON 模板必须能被解析：\(template)")
    }

    func testSummaryDoesNotCountChecksThatDoNotApply() {
        let detail = EvaluateCheckDetail(parse: true,
                                         scoresValid: true,
                                         grammarIssuesValid: true,
                                         nextQuestionValid: false,
                                         noInventedNumbers: false,
                                         notesClean: true,
                                         notTruncated: true,
                                         failures: [],
                                         parseError: nil,
                                         inventedNumbers: [],
                                         invalidGrammarQuotes: [],
                                         review: nil,
                                         notApplicable: ["下一个问题", "建议回答数字"])
        let sample = EvaluateSample(fixtureID: 1, pair: "pair-a", length: "longest", tier: "strong",
                                    run: 1, hasNext: true, hasMetrics: true,
                                    jobDescriptionCharacters: 1, resumeCharacters: 1,
                                    transcriptCharacters: 1, earlierTurns: 0,
                                    systemPrompt: "", userPrompt: "", output: "", error: nil,
                                    ttftSeconds: 1, totalSeconds: 1, promptTokens: 1, completionTokens: 1,
                                    physFootprintBytes: 1, downloadInProgress: false, checks: detail)
        let summary = EvaluateSummaryBuilder.build([sample])
        XCTAssertNil(summary.checkPassRates["下一个问题"], "V3 不适用的检查不计入通过率")
        XCTAssertNil(summary.checkPassRates["建议回答数字"])
        XCTAssertEqual(summary.checkPassRates["解析"], 1)
    }

    func testFixturesContainNoHanCharacters() throws {
        for name in ["word-card", "pronunciation-feedback", "word-drill-feedback", "evaluate"] {
            let url = try fixtureURL(name)
            let text = try String(contentsOf: url, encoding: .utf8)
            XCTAssertFalse(TextChecks.containsChinese(text), "\(name).json 仍含汉字")
        }
    }

}
