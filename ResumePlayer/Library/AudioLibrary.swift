import Foundation
import OSLog

@MainActor
final class AudioLibrary: ObservableObject {
    @Published private(set) var items: [AudioItem] = []

    var totalFinishedDuration: TimeInterval {
        items.filter(\.isFinished).totalDuration
    }

    var finishedMonths: [FinishedMonth] {
        Dictionary(grouping: items.filter(\.isFinished), by: finishMonth)
            .map { month, items in
                FinishedMonth(month: month, items: items.sorted { finishDate(of: $0) > finishDate(of: $1) })
            }
            .sorted { $0.month > $1.month }
    }

    private let audioDirectory: URL
    private let coversDirectory: URL
    private let indexURL: URL
    private let inboxDirectory: URL
    private let fileManager: FileManager
    private let now: () -> Date
    private let calendar: Calendar
    private let logger: Logger

    init(
        rootDirectory: URL,
        inboxDirectory: URL,
        fileManager: FileManager = .default,
        now: @escaping () -> Date = Date.init,
        calendar: Calendar = .autoupdatingCurrent,
        logger: Logger = Logger(subsystem: "com.zaghajani.ResumePlayer", category: "AudioLibrary")
    ) {
        audioDirectory = rootDirectory.appending(path: "Audio", directoryHint: .isDirectory)
        coversDirectory = rootDirectory.appending(path: "Covers", directoryHint: .isDirectory)
        indexURL = rootDirectory.appending(path: "library.json", directoryHint: .notDirectory)
        self.inboxDirectory = inboxDirectory
        self.fileManager = fileManager
        self.now = now
        self.calendar = calendar
        self.logger = logger
        items = loadItems()
    }

    func importAudio(from sourceURL: URL) throws -> AudioItem {
        let isAccessingSecurityScopedResource = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if isAccessingSecurityScopedResource {
                sourceURL.stopAccessingSecurityScopedResource()
            }
            removeIfInInbox(sourceURL)
        }

        let sourceFileName = sourceURL.lastPathComponent
        let fileSize = try sourceURL.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        if let existingItem = items.first(where: { $0.sourceFileName == sourceFileName && $0.fileSize == fileSize }) {
            return existingItem
        }

        let id = UUID()
        let fileExtension = sourceURL.pathExtension
        let storedFileName = fileExtension.isEmpty ? id.uuidString : "\(id.uuidString).\(fileExtension)"
        try fileManager.createDirectory(at: audioDirectory, withIntermediateDirectories: true)
        try fileManager.copyItem(at: sourceURL, to: audioDirectory.appending(path: storedFileName))

        let item = AudioItem(
            id: id,
            title: sourceURL.deletingPathExtension().lastPathComponent,
            storedFileName: storedFileName,
            sourceFileName: sourceFileName,
            fileSize: fileSize,
            addedAt: now(),
            position: 0,
            duration: 0,
            lastPlayedAt: nil
        )
        items.append(item)
        persistItems()
        return item
    }

    func saveProgress(for id: AudioItem.ID, position: TimeInterval, duration: TimeInterval) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let wasFinished = items[index].isFinished
        let date = now()
        items[index].position = position
        items[index].duration = duration
        items[index].lastPlayedAt = date
        if position.isAtEnd(ofDuration: duration) {
            if !wasFinished {
                items[index].finishedAt = date
            }
        } else {
            items[index].isManuallyFinished = false
            if wasFinished {
                items[index].startedAt = nil
                items[index].finishedAt = nil
            }
        }
        if position > 0, items[index].startedAt == nil {
            items[index].startedAt = date
        }
        persistItems()
    }

    func markAsFinished(_ id: AudioItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let date = now()
        if !items[index].isFinished {
            items[index].finishedAt = date
        }
        if items[index].duration > 0 {
            items[index].position = items[index].duration
        }
        items[index].isManuallyFinished = true
        items[index].lastPlayedAt = date
        persistItems()
    }

    func markAsNotStarted(_ id: AudioItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].position = 0
        items[index].isManuallyFinished = false
        items[index].lastPlayedAt = nil
        items[index].startedAt = nil
        items[index].finishedAt = nil
        persistItems()
    }

    func setCover(fileName: String, for id: AudioItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].coverFileName = fileName
        persistItems()
    }

    func renameTitle(_ title: String, for id: AudioItem.ID) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].title = trimmed
        persistItems()
    }

    func item(withID id: AudioItem.ID) -> AudioItem? {
        items.first { $0.id == id }
    }

    func delete(_ item: AudioItem) {
        items.removeAll { $0.id == item.id }
        persistItems()
        do {
            try fileManager.removeItem(at: fileURL(for: item))
        } catch {
            logger.error("Failed to delete audio file: \(error.localizedDescription, privacy: .public)")
        }
        if let coverFileName = item.coverFileName {
            try? fileManager.removeItem(at: coversDirectory.appending(path: coverFileName))
        }
    }

    func fileURL(for item: AudioItem) -> URL {
        audioDirectory.appending(path: item.storedFileName, directoryHint: .notDirectory)
    }

    private func finishDate(of item: AudioItem) -> Date {
        item.finishedAt ?? item.addedAt
    }

    private func finishMonth(of item: AudioItem) -> Date {
        let date = finishDate(of: item)
        return calendar.dateInterval(of: .month, for: date)?.start ?? date
    }

    private func loadItems() -> [AudioItem] {
        guard fileManager.fileExists(atPath: indexURL.path(percentEncoded: false)) else { return [] }
        do {
            return try JSONDecoder().decode([AudioItem].self, from: Data(contentsOf: indexURL))
        } catch {
            logger.error("Unreadable library index, moving it aside: \(error.localizedDescription, privacy: .public)")
            let backupURL = indexURL.deletingPathExtension().appendingPathExtension("corrupt.json")
            try? fileManager.removeItem(at: backupURL)
            try? fileManager.moveItem(at: indexURL, to: backupURL)
            return []
        }
    }

    private func persistItems() {
        do {
            try fileManager.createDirectory(at: indexURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(items).write(to: indexURL, options: .atomic)
        } catch {
            logger.error("Failed to save library: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func removeIfInInbox(_ url: URL) {
        guard normalizedPath(of: url.deletingLastPathComponent()) == normalizedPath(of: inboxDirectory) else { return }
        do {
            try fileManager.removeItem(at: url)
        } catch {
            logger.error("Failed to clean up inbox file: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func normalizedPath(of url: URL) -> String {
        let path = url.standardizedFileURL.resolvingSymlinksInPath().path(percentEncoded: false)
        return path.hasSuffix("/") ? String(path.dropLast()) : path
    }
}
