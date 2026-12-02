import SwiftUI

@MainActor
@Observable
final class TaskProgressStore {
    enum Presentation {
        case menu
        case window
    }

    private(set) var tasks: [TaskProgress] = []
    private let scanner = TaskProgressScanner()
    @ObservationIgnored private var visiblePresentations: Set<Presentation> = []
    @ObservationIgnored private var refreshTask: Task<Void, Never>?

    func setVisible(_ visible: Bool, in presentation: Presentation) {
        if visible {
            visiblePresentations.insert(presentation)
        } else {
            visiblePresentations.remove(presentation)
        }

        if visiblePresentations.isEmpty {
            stop()
        } else if refreshTask == nil {
            start()
        }
    }

    private func start() {
        refreshTask = Task(priority: .utility) { [weak self, scanner] in
            while !Task.isCancelled {
                let scanned = await scanner.scan()
                guard !Task.isCancelled, let self else { return }
                if tasks != scanned {
                    tasks = scanned
                }
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    private func stop() {
        refreshTask?.cancel()
        refreshTask = nil
        tasks = []
    }
}

struct TaskProgressSection: View {
    let tasks: [TaskProgress]
    private let visibleLimit = 10

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(tasks.prefix(visibleLimit)) { task in
                TaskProgressRow(task: task)
            }

            if tasks.count > visibleLimit {
                Text("还有 \(tasks.count - visibleLimit) 个任务")
                    .font(.system(size: 10))
                    .foregroundStyle(PetPalette.muted)
            }
        }
        // Let the enclosing menu grid or sidebar set the width.
        .frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading)
    }
}

private struct TaskProgressRow: View {
    let task: TaskProgress

    private var accent: Color {
        task.agent == .codex ? PetKind.codex.accent : PetKind.gemini.accent
    }

    private var barColor: Color {
        switch task.status {
        case .done: return PetKind.codex.accent
        case .failed: return Color(red: 0.95, green: 0.38, blue: 0.42)
        case .planning, .running: return accent
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(task.agent == .codex ? "劳工A" : "劳工B")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(accent.opacity(0.15), in: Capsule())
                    .fixedSize(horizontal: true, vertical: false)

                Text(task.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(PetPalette.text)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .help(task.title)

                Text(task.summary)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(PetPalette.muted)
                    .fixedSize(horizontal: true, vertical: false)
            }

            GeometryReader { geometry in
                Capsule()
                    .fill(PetPalette.muted.opacity(0.2))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(barColor)
                            .frame(width: geometry.size.width * task.barFraction)
                    }
            }
            .frame(height: 5)
            .accessibilityHidden(true)

            if let current = task.current, !current.isEmpty {
                Text(current)
                    .font(.system(size: 10))
                    .foregroundStyle(PetPalette.muted)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(current)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
