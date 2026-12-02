import Foundation

struct TaskProgress: Decodable, Equatable, Identifiable, Sendable {
    enum Agent: String, Decodable, Sendable {
        case codex
        case agy
    }

    enum Status: String, Decodable, Sendable {
        case planning
        case running
        case done
        case failed

        var isActive: Bool { self == .planning || self == .running }

        /// How long after `updatedAt` a task stays in the menu. Done tasks vanish at once;
        /// failed ones linger so an interrupted run is still noticed.
        var retention: TimeInterval {
            switch self {
            case .planning, .running: return 12 * 60 * 60
            case .failed: return 30 * 60
            case .done: return -1
            }
        }
    }

    struct Chunk: Decodable, Equatable, Sendable {
        let title: String
        let done: Bool
    }

    let version: Int
    let agent: Agent
    let project: String
    let task: String
    let title: String
    let status: Status
    let chunks: [Chunk]
    let current: String?
    let startedAt: Date
    let updatedAt: Date

    var id: String { "\(project)/\(task)" }

    var completedCount: Int { chunks.lazy.filter(\.done).count }

    var fractionCompleted: Double {
        chunks.isEmpty ? 0 : Double(completedCount) / Double(chunks.count)
    }

    var barFraction: Double {
        switch status {
        case .planning: return 0
        case .done: return 1
        case .running, .failed: return fractionCompleted
        }
    }

    var summary: String {
        switch status {
        case .planning:
            return "切分中"
        case .running:
            let percent = Int((fractionCompleted * 100).rounded())
            return "\(completedCount)/\(chunks.count) · \(percent)%"
        case .done:
            return "完成"
        case .failed:
            return "中断 \(completedCount)/\(chunks.count)"
        }
    }
}
