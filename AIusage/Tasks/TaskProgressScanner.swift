import Foundation

actor TaskProgressScanner {
    func scan(now: Date = .now) -> [TaskProgress] {
        let files = FileManager.default
        let root: URL
        if let override = ProcessInfo.processInfo.environment["AIUSAGE_DEV_TASKS_DIR"], !override.isEmpty {
            root = URL(fileURLWithPath: override, isDirectory: true)
        } else {
            root = files.homeDirectoryForCurrentUser.appendingPathComponent(".claude/dev-tasks", isDirectory: true)
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let timestamp = try decoder.singleValueContainer().decode(String.self)
            if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(timestamp) {
                return date
            }
            return try Date.ISO8601FormatStyle().parse(timestamp)
        }

        var tasks: [TaskProgress] = []
        for projectDirectory in subdirectories(of: root, using: files) {
            guard !Task.isCancelled else { return [] }
            for taskDirectory in subdirectories(of: projectDirectory, using: files) {
                guard !Task.isCancelled else { return [] }
                let progressFile = taskDirectory.appendingPathComponent("progress.json")
                guard (try? progressFile.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
                      let data = try? Data(contentsOf: progressFile),
                      let task = try? decoder.decode(TaskProgress.self, from: data),
                      task.version == 1,
                      task.status != .done,
                      now.timeIntervalSince(task.updatedAt) <= task.status.retention else { continue }
                // The dispatcher omits current when it initializes a planning task.
                guard task.current != nil || task.status == .planning else { continue }
                tasks.append(task)
            }
        }

        return tasks.sorted { first, second in
            if first.status.isActive != second.status.isActive {
                return first.status.isActive
            }
            if first.status.isActive, first.startedAt != second.startedAt {
                return first.startedAt < second.startedAt
            }
            if !first.status.isActive, first.updatedAt != second.updatedAt {
                return first.updatedAt > second.updatedAt
            }
            return first.id < second.id
        }
    }

    private func subdirectories(of directory: URL, using files: FileManager) -> [URL] {
        let children = try? files.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        return (children ?? []).filter {
            (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
        }
    }
}
