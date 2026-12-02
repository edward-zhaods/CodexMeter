import Foundation

enum AgyTokenComponent: String, CaseIterable, CodingKey, Sendable {
    case input = "input_tokens"
    case output = "output_tokens"
    case cacheRead = "cache_read_tokens"
    case cacheWrite = "cache_write_tokens"
    case thinking = "thinking_tokens"

    var label: String {
        switch self {
        case .input: return "输入"
        case .output: return "输出"
        case .cacheRead: return "缓存读"
        case .cacheWrite: return "缓存写"
        case .thinking: return "思考"
        }
    }
}

struct AgyTokenUsage: Equatable, Sendable {
    let counts: [AgyTokenComponent: Int64]
    let completeComponents: Set<AgyTokenComponent>

    var total: Int64 { counts.values.reduce(0, Self.add) }

    fileprivate static func add(_ left: Int64, _ right: Int64) -> Int64 {
        let (sum, overflow) = left.addingReportingOverflow(right)
        return overflow ? Int64.max : sum
    }

    var coverageNote: String? {
        if counts.count == 1, counts[.output] != nil { return "仅输出" }
        let missing = AgyTokenComponent.allCases.filter { !completeComponents.contains($0) }
        if missing.isEmpty { return nil }
        if missing.count > 2 { return "部分字段" }
        return "缺" + missing.map(\.label).joined(separator: "/")
    }
}

/// Counts per-step usage from the local Antigravity CLI session transcripts.
actor AgyTokenScanner {
    static var defaultBrainDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/antigravity-cli/brain", isDirectory: true)
    }

    private struct Step: Decodable {
        enum Keys: String, CodingKey {
            case index = "step_index"
            case type, source, status, usage
            case reasoning = "reasoning_tokens"
        }

        let index: Int
        let done: Bool
        let counts: [AgyTokenComponent: Int64]

        init(from decoder: Decoder) throws {
            let row = try decoder.container(keyedBy: Keys.self)
            index = try row.decode(Int.self, forKey: .index)
            done = try row.decodeIfPresent(String.self, forKey: .status) == "DONE"

            let type = try row.decode(String.self, forKey: .type)
            let source = try row.decodeIfPresent(String.self, forKey: .source)
            guard source == "MODEL" || type == "PLANNER_RESPONSE" || type == "CHECKPOINT" else {
                counts = [:]
                return
            }

            let flat = try decoder.container(keyedBy: AgyTokenComponent.self)
            let nested = try? row.nestedContainer(keyedBy: AgyTokenComponent.self, forKey: .usage)
            let nestedKeys = try? row.nestedContainer(keyedBy: Keys.self, forKey: .usage)
            var counts: [AgyTokenComponent: Int64] = [:]
            for key in AgyTokenComponent.allCases {
                let value = (try? nested?.decode(Int64.self, forKey: key))
                    ?? (try? flat.decode(Int64.self, forKey: key))
                if let value, value >= 0 { counts[key] = value }
            }
            if counts[.thinking] == nil,
               let reasoning = (try? nestedKeys?.decode(Int64.self, forKey: .reasoning))
                   ?? (try? row.decode(Int64.self, forKey: .reasoning)),
               reasoning >= 0 {
                counts[.thinking] = reasoning
            }
            self.counts = counts
        }

        func preferred(to other: Step) -> Bool {
            if done != other.done { return done }
            return counts.count >= other.counts.count
        }
    }

    private struct Transcript {
        let size: Int
        let modifiedAt: Date
        let steps: [Int: Step]
    }

    private let brainDirectory: URL
    private let decoder = JSONDecoder()
    private var cache: [URL: Transcript] = [:]

    init(brainDirectory: URL = AgyTokenScanner.defaultBrainDirectory) {
        self.brainDirectory = brainDirectory
    }

    func scan() throws -> AgyTokenUsage? {
        let sessions: [URL]
        do {
            sessions = try FileManager.default.contentsOfDirectory(
                at: brainDirectory, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
            )
        } catch let error as NSError where error.domain == NSCocoaErrorDomain
            && error.code == NSFileReadNoSuchFileError {
            cache.removeAll()
            return nil
        }

        var scanned: [URL: Transcript] = [:]
        var counts: [AgyTokenComponent: Int64] = [:]
        var complete = Set(AgyTokenComponent.allCases)
        for session in sessions {
            try Task.checkCancellation()
            guard (try? session.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
            let logs = session.appendingPathComponent(".system_generated/logs", isDirectory: true)
            var copies: [Transcript] = []
            for name in ["transcript.jsonl", "transcript_full.jsonl"] {
                let url = logs.appendingPathComponent(name)
                if let transcript = try readTranscript(url) {
                    scanned[url] = transcript
                    copies.append(transcript)
                }
            }

            // The two transcripts can share the same steps. Prefer a finished or more complete record,
            // then the newer file (the full transcript wins a tie). Checkpoints have their own step index.
            var steps: [Int: Step] = [:]
            for transcript in copies.sorted(by: { $0.modifiedAt < $1.modifiedAt }) {
                for (index, step) in transcript.steps {
                    if let previous = steps[index], !step.preferred(to: previous) { continue }
                    steps[index] = step
                }
            }
            for step in steps.values {
                complete.formIntersection(step.counts.keys)
                for (key, value) in step.counts {
                    counts[key] = AgyTokenUsage.add(counts[key, default: 0], value)
                }
            }
        }

        cache = scanned
        guard !counts.isEmpty else { return nil }
        return AgyTokenUsage(counts: counts, completeComponents: complete)
    }

    private func readTranscript(_ url: URL) throws -> Transcript? {
        let metadata: URLResourceValues
        do {
            metadata = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey])
        } catch let error as NSError where error.domain == NSCocoaErrorDomain
            && error.code == NSFileReadNoSuchFileError {
            return nil
        }
        guard metadata.isRegularFile == true,
              let size = metadata.fileSize, let modifiedAt = metadata.contentModificationDate else { return nil }
        if let cached = cache[url], cached.size == size, cached.modifiedAt == modifiedAt { return cached }

        let contents = try Data(contentsOf: url)
        var steps: [Int: Step] = [:]
        for line in contents.split(separator: 0x0A) {
            if let step = try? decoder.decode(Step.self, from: line), !step.counts.isEmpty {
                if let previous = steps[step.index], !step.preferred(to: previous) { continue }
                steps[step.index] = step
            }
        }
        return Transcript(size: size, modifiedAt: modifiedAt, steps: steps)
    }
}
