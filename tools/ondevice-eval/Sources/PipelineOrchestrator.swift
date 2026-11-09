import Foundation

/// 3.2 pipeline: download one candidate, test it, delete it, prefetch the next.
///
/// The steps are injected so `runPipeline` and the orchestration tests share one implementation.
/// The invariants this type owns:
/// - the current candidate is downloaded and verified *before* its prefetch starts;
/// - at most one download runs at a time (`ModelStore.beginDownload` refuses a second one);
/// - at most two model directories exist at any moment (current + prefetch);
/// - a candidate is deleted right after it is tested;
/// - the directory of a candidate whose own download failed is deleted as well;
/// - `notEnoughSpace` stops the whole run and reports where it stopped.
@MainActor
enum PipelineOrchestrator {
    struct Step {
        var download: (Candidate) async throws -> DownloadReport
        var test: (Candidate, @escaping () async -> Bool) async -> CandidateRun
        var delete: (Candidate) async throws -> DeletionReport
        /// Only used to put candidates that are already on disk first.
        var isPresent: (Candidate) -> Bool
        /// Asks the downloader itself; a prefetch slot that was already harvested is not a download.
        var isDownloading: () async -> Bool
        var freeGigabytes: () -> Double
        var dfLine: () -> String
    }

    struct Stopped: Codable {
        var candidate: String
        var reason: String
        var dfLine: String
    }

    struct Result: Codable {
        var order: [String]
        var downloads: [DownloadReport]
        var stageA: [StageAPolicy.Decision]
        var ranking: [StageCScore]
        var deletions: [DeletionReport]
        var stopped: Stopped?
        /// Non-fatal problems (a download that failed, a deletion that failed).
        var errors: [String]
        /// Every candidate that was tested, for the stage C variant pass.
        var testedCandidates: [String]
        var evaluateSamples: [String: [EvaluateSample]]
    }

    static func run(candidates: [Candidate], step: Step) async -> Result {
        // Candidates already on disk (Qwen3.5 4B) are tested first; the rest keep the 3.2 order.
        let existing = candidates.filter { step.isPresent($0) }
        let missing = candidates.filter { !step.isPresent($0) }
        let order = existing + missing

        var result = Result(order: order.map(\.id),
                            downloads: [],
                            stageA: [],
                            ranking: [],
                            deletions: [],
                            stopped: nil,
                            errors: [],
                            testedCandidates: [],
                            evaluateSamples: [:])
        var pending: (candidate: Candidate, task: Task<DownloadReport, Error>)?

        for (index, candidate) in order.enumerated() {
            // 1. Current candidate first: download (or re-verify) before anything else happens.
            do {
                let download = try await step.download(candidate)
                result.downloads.append(download)
            } catch {
                if isNotEnoughSpace(error) {
                    result.stopped = Stopped(candidate: candidate.id,
                                             reason: "剩余空间不足，流水线在这里停下",
                                             dfLine: step.dfLine())
                    break
                }
                result.errors.append("\(candidate.id) 下载失败：\(error)")
                // The downloader only removes the file that failed, so the half-filled directory
                // would keep one of the two slots and make every later prefetch fail.
                await removeDirectory(of: candidate, step: step, into: &result)
                await finish(&pending, step: step, into: &result)
                if result.stopped != nil { break }
                continue
            }

            // 2. Only now start the next download, so it overlaps the test and never the download.
            if index + 1 < order.count, pending == nil {
                let next = order[index + 1]
                pending = (next, Task { try await step.download(next) })
            }

            // 3. Test the current candidate while the next one downloads.
            let inFlight: () async -> Bool = { await step.isDownloading() }
            let run = await step.test(candidate, inFlight)
            if let error = run.loadError {
                result.errors.append("\(candidate.id) 测试失败：\(error)")
            }
            if let decision = run.stageADecision { result.stageA.append(decision) }
            if let samples = run.evaluateRun?.samples, let summary = run.evaluateRun?.summary {
                result.evaluateSamples[candidate.id] = samples
                result.ranking.append(StageCScore(candidate: candidate.id,
                                                  jsonParseRate: summary.checkPassRates["解析"] ?? summary.parsePassRate ?? 0,
                                                  strongVsWeakOrdering: summary.pairing["strong>weak"]?.rate ?? 0,
                                                  approxGigabytes: candidate.approxGigabytes))
            }
            result.testedCandidates.append(candidate.id)

            // 4. Delete the candidate that was just tested.
            do {
                result.deletions.append(try await step.delete(candidate))
            } catch {
                result.errors.append("\(candidate.id) 删除失败：\(error)")
            }

            // 5. Collect the prefetch; the next iteration re-downloads (and re-verifies) anyway.
            await finish(&pending, step: step, into: &result)
            // A prefetch that ran out of space ends the whole run, even if deleting the candidate
            // just tested freed enough space again.
            if result.stopped != nil { break }
        }

        await finish(&pending, step: step, into: &result)
        result.ranking = StageCRanking.rank(result.ranking)
        return result
    }

    static func isNotEnoughSpace(_ error: Error) -> Bool {
        if case PipelineError.notEnoughSpace = error { return true }
        return false
    }

    private static func finish(_ pending: inout (candidate: Candidate, task: Task<DownloadReport, Error>)?,
                               step: Step,
                               into result: inout Result) async {
        guard let current = pending else { return }
        pending = nil
        do {
            let report = try await current.task.value
            result.downloads.append(report)
        } catch {
            if isNotEnoughSpace(error) {
                result.stopped = Stopped(candidate: current.candidate.id,
                                         reason: "预下载时剩余空间不足",
                                         dfLine: step.dfLine())
            } else {
                result.errors.append("\(current.candidate.id) 预下载失败：\(error)")
            }
        }
    }

    /// 3.2 deletion rules for a candidate whose own download failed: print the literal path and
    /// `du -sh` (the delete step does that), then remove the whole directory.
    private static func removeDirectory(of candidate: Candidate,
                                        step: Step,
                                        into result: inout Result) async {
        do {
            result.deletions.append(try await step.delete(candidate))
        } catch {
            result.errors.append("\(candidate.id) 删除下载失败的目录失败：\(error)")
        }
    }
}
