import Foundation
import Testing
@testable import ResumePlayer

@MainActor
final class AudioLibraryTests {
    private let baseDirectory: URL
    private let rootDirectory: URL
    private let inboxDirectory: URL
    private let externalDirectory: URL
    private let fixedDate = Date(timeIntervalSince1970: 1_800_000_000)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    init() throws {
        baseDirectory = FileManager.default.temporaryDirectory.appending(path: "AudioLibraryTests-\(UUID().uuidString)")
        rootDirectory = baseDirectory.appending(path: "Root", directoryHint: .isDirectory)
        inboxDirectory = baseDirectory.appending(path: "Inbox", directoryHint: .isDirectory)
        externalDirectory = baseDirectory.appending(path: "External", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: inboxDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: externalDirectory, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: baseDirectory)
    }

    @Test func importCopiesFileIntoLibraryAndPersistsIt() throws {
        let sourceURL = try makeAudioFile(named: "Episode 1.mp3", in: externalDirectory)
        let library = makeLibrary()

        let item = try library.importAudio(from: sourceURL)

        #expect(item.title == "Episode 1")
        #expect(item.position == 0)
        #expect(FileManager.default.contents(atPath: library.fileURL(for: item).path(percentEncoded: false)) == audioData)
        #expect(FileManager.default.fileExists(atPath: sourceURL.path(percentEncoded: false)))
        #expect(makeLibrary().items == [item])
    }

    @Test func importRemovesTheInboxCopy() throws {
        let sourceURL = try makeAudioFile(named: "Episode 1.mp3", in: inboxDirectory)

        _ = try makeLibrary().importAudio(from: sourceURL)

        #expect(!FileManager.default.fileExists(atPath: sourceURL.path(percentEncoded: false)))
    }

    @Test func reimportingTheSameFileKeepsItsProgress() throws {
        let library = makeLibrary()
        let firstItem = try library.importAudio(from: makeAudioFile(named: "Episode 1.mp3", in: inboxDirectory))
        library.saveProgress(for: firstItem.id, position: 42, duration: 600)

        let reopenedItem = try library.importAudio(from: makeAudioFile(named: "Episode 1.mp3", in: inboxDirectory))

        #expect(reopenedItem.id == firstItem.id)
        #expect(reopenedItem.resumePosition == 42)
        #expect(library.items.count == 1)
    }

    @Test func savedProgressSurvivesRelaunch() throws {
        let library = makeLibrary()
        let item = try library.importAudio(from: makeAudioFile(named: "Episode 1.mp3", in: externalDirectory))

        library.saveProgress(for: item.id, position: 125.5, duration: 600)

        let relaunchedItem = try #require(makeLibrary().items.first)
        #expect(relaunchedItem.position == 125.5)
        #expect(relaunchedItem.duration == 600)
        #expect(relaunchedItem.lastPlayedAt == fixedDate)
    }

    @Test func finishedItemMovesToFinishedTabAndResumesFromTheBeginning() throws {
        let library = makeLibrary()
        let item = try library.importAudio(from: makeAudioFile(named: "Episode 1.mp3", in: externalDirectory))
        #expect(LibraryTab.listening.includes(item))
        #expect(!LibraryTab.finished.includes(item))

        library.saveProgress(for: item.id, position: 599.5, duration: 600)

        let finishedItem = try #require(library.items.first)
        #expect(finishedItem.isFinished)
        #expect(finishedItem.resumePosition == 0)
        #expect(LibraryTab.finished.includes(finishedItem))
        #expect(!LibraryTab.listening.includes(finishedItem))
    }

    @Test func markAsFinishedMovesItemToFinishedTabEvenWithoutDuration() throws {
        let library = makeLibrary()
        let item = try library.importAudio(from: makeAudioFile(named: "Episode 1.mp3", in: externalDirectory))

        library.markAsFinished(item.id)

        let finishedItem = try #require(library.items.first)
        #expect(finishedItem.isFinished)
        #expect(LibraryTab.finished.includes(finishedItem))
    }

    @Test func totalFinishedDurationSumsOnlyFinishedItems() throws {
        let library = makeLibrary()
        let firstItem = try library.importAudio(from: makeAudioFile(named: "Episode 1.mp3", in: externalDirectory))
        let secondItem = try library.importAudio(from: makeAudioFile(named: "Episode 2.mp3", in: externalDirectory))
        let inProgressItem = try library.importAudio(from: makeAudioFile(named: "Episode 3.mp3", in: externalDirectory))

        library.saveProgress(for: firstItem.id, position: 600, duration: 600)
        library.saveProgress(for: secondItem.id, position: 100, duration: 1800)
        library.markAsFinished(secondItem.id)
        library.saveProgress(for: inProgressItem.id, position: 300, duration: 3600)

        #expect(library.totalFinishedDuration == 2400)
    }

    @Test func finishedMonthsGroupFinishedItemsByFinishMonthNewestFirst() throws {
        let decemberDate = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 23)))
        let januaryEarlyDate = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 1)))
        let januaryLateDate = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 20)))
        let library = makeLibrary()
        let decemberItem = try library.importAudio(from: makeAudioFile(named: "Episode 1.mp3", in: externalDirectory))
        let januaryEarlyItem = try library.importAudio(from: makeAudioFile(named: "Episode 2.mp3", in: externalDirectory))
        let januaryLateItem = try library.importAudio(from: makeAudioFile(named: "Episode 3.mp3", in: externalDirectory))
        let inProgressItem = try library.importAudio(from: makeAudioFile(named: "Episode 4.mp3", in: externalDirectory))
        makeLibrary(now: decemberDate).saveProgress(for: decemberItem.id, position: 600, duration: 600)
        makeLibrary(now: januaryEarlyDate).saveProgress(for: januaryEarlyItem.id, position: 1200, duration: 1200)
        let januaryLateLibrary = makeLibrary(now: januaryLateDate)
        januaryLateLibrary.saveProgress(for: januaryLateItem.id, position: 100, duration: 1800)
        januaryLateLibrary.markAsFinished(januaryLateItem.id)
        januaryLateLibrary.saveProgress(for: inProgressItem.id, position: 300, duration: 3600)

        let finishedMonths = makeLibrary().finishedMonths

        #expect(finishedMonths.map(\.month) == [
            try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 1))),
            try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 1))),
        ])
        #expect(finishedMonths.map { $0.items.map(\.id) } == [
            [januaryLateItem.id, januaryEarlyItem.id],
            [decemberItem.id],
        ])
        #expect(finishedMonths.map(\.totalDuration) == [3000, 600])
    }

    @Test func startedAndFinishedDatesAreRecordedAndSurviveRelaunch() throws {
        let startDate = fixedDate.addingTimeInterval(3600)
        let finishDate = fixedDate.addingTimeInterval(86_400)
        let item = try makeLibrary().importAudio(from: makeAudioFile(named: "Episode 1.mp3", in: externalDirectory))
        makeLibrary(now: startDate).saveProgress(for: item.id, position: 10, duration: 600)
        makeLibrary(now: finishDate.addingTimeInterval(-60)).saveProgress(for: item.id, position: 540, duration: 600)

        makeLibrary(now: finishDate).saveProgress(for: item.id, position: 600, duration: 600)

        let relaunchedItem = try #require(makeLibrary().items.first)
        #expect(relaunchedItem.startedAt == startDate)
        #expect(relaunchedItem.finishedAt == finishDate)
    }

    @Test func markAsFinishedRecordsTheFinishedDate() throws {
        let finishDate = fixedDate.addingTimeInterval(86_400)
        let item = try makeLibrary().importAudio(from: makeAudioFile(named: "Episode 1.mp3", in: externalDirectory))

        makeLibrary(now: finishDate).markAsFinished(item.id)

        let finishedItem = try #require(makeLibrary().items.first)
        #expect(finishedItem.finishedAt == finishDate)
        #expect(finishedItem.startedAt == nil)
    }

    @Test func replayingAFinishedItemRestartsItsDates() throws {
        let replayDate = fixedDate.addingTimeInterval(7 * 86_400)
        let library = makeLibrary()
        let item = try library.importAudio(from: makeAudioFile(named: "Episode 1.mp3", in: externalDirectory))
        library.saveProgress(for: item.id, position: 600, duration: 600)

        let replayLibrary = makeLibrary(now: replayDate)
        replayLibrary.saveProgress(for: item.id, position: 0, duration: 600)
        replayLibrary.saveProgress(for: item.id, position: 30, duration: 600)

        let replayedItem = try #require(replayLibrary.items.first)
        #expect(replayedItem.startedAt == replayDate)
        #expect(replayedItem.finishedAt == nil)
    }

    @Test func itemsFinishedBeforeDatesWereTrackedUseTheirLastPlayedDate() throws {
        let library = makeLibrary()
        let item = try library.importAudio(from: makeAudioFile(named: "Episode 1.mp3", in: externalDirectory))
        library.saveProgress(for: item.id, position: 600, duration: 600)
        let indexURL = rootDirectory.appending(path: "library.json")
        var entries = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: indexURL)) as? [[String: Any]])
        entries[0]["startedAt"] = nil
        entries[0]["finishedAt"] = nil
        try JSONSerialization.data(withJSONObject: entries).write(to: indexURL)

        let legacyItem = try #require(makeLibrary().items.first)

        #expect(legacyItem.startedAt == nil)
        #expect(legacyItem.finishedAt == fixedDate)
    }

    @Test func markAsNotStartedResetsProgress() throws {
        let library = makeLibrary()
        let item = try library.importAudio(from: makeAudioFile(named: "Episode 1.mp3", in: externalDirectory))
        library.saveProgress(for: item.id, position: 250, duration: 600)
        library.markAsFinished(item.id)

        library.markAsNotStarted(item.id)

        let resetItem = try #require(library.items.first)
        #expect(resetItem.position == 0)
        #expect(!resetItem.isFinished)
        #expect(resetItem.lastPlayedAt == nil)
        #expect(resetItem.startedAt == nil)
        #expect(resetItem.finishedAt == nil)
        #expect(LibraryTab.listening.includes(resetItem))
    }

    @Test func renameTitlePersistsAcrossRelaunch() throws {
        let library = makeLibrary()
        let item = try library.importAudio(from: makeAudioFile(named: "Episode 1.mp3", in: externalDirectory))

        library.renameTitle("My Audiobook", for: item.id)

        let relaunchedItem = try #require(makeLibrary().items.first)
        #expect(relaunchedItem.title == "My Audiobook")
    }

    @Test func setCoverPersistsAcrossRelaunch() throws {
        let library = makeLibrary()
        let item = try library.importAudio(from: makeAudioFile(named: "Episode 1.mp3", in: externalDirectory))

        library.setCover(fileName: "\(item.id.uuidString).jpg", for: item.id)

        let relaunchedItem = try #require(makeLibrary().items.first)
        #expect(relaunchedItem.coverFileName == "\(item.id.uuidString).jpg")
    }

    @Test func deleteRemovesItemAndFile() throws {
        let library = makeLibrary()
        let item = try library.importAudio(from: makeAudioFile(named: "Episode 1.mp3", in: externalDirectory))

        library.delete(item)

        #expect(library.items.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: library.fileURL(for: item).path(percentEncoded: false)))
        #expect(makeLibrary().items.isEmpty)
    }

    private let audioData = Data([0x49, 0x44, 0x33, 0x04, 0x00])

    private func makeLibrary(now: Date? = nil) -> AudioLibrary {
        let date = now ?? fixedDate
        return AudioLibrary(rootDirectory: rootDirectory, inboxDirectory: inboxDirectory, now: { date }, calendar: calendar)
    }

    private func makeAudioFile(named name: String, in directory: URL) throws -> URL {
        let url = directory.appending(path: name, directoryHint: .notDirectory)
        try audioData.write(to: url)
        return url
    }
}
