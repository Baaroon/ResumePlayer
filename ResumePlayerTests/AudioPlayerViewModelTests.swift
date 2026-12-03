import AVFoundation
import Foundation
import Testing
@testable import ResumePlayer

@MainActor
final class AudioPlayerViewModelTests {
    private let rootDirectory: URL
    private let player = AVPlayer()

    init() {
        rootDirectory = FileManager.default.temporaryDirectory.appending(path: "AudioPlayerViewModelTests-\(UUID().uuidString)")
    }

    deinit {
        try? FileManager.default.removeItem(at: rootDirectory)
    }

    @Test func cyclePlaybackRateStepsThroughSpeedsAndWrapsToNormal() {
        let playerViewModel = makePlayerViewModel()

        var rates = [playerViewModel.playbackRate]
        for _ in 0..<3 {
            playerViewModel.cyclePlaybackRate()
            rates.append(playerViewModel.playbackRate)
        }

        #expect(rates == [1, 1.25, 1.5, 1])
    }

    @Test func cyclePlaybackRateAppliesToTheCurrentPlayer() {
        let playerViewModel = makePlayerViewModel()
        playerViewModel.prepare(makeItem())

        playerViewModel.cyclePlaybackRate()

        #expect(player.defaultRate == 1.25)
    }

    @Test func selectedPlaybackRateCarriesOverToTheNextItem() {
        let playerViewModel = makePlayerViewModel()
        playerViewModel.cyclePlaybackRate()
        playerViewModel.cyclePlaybackRate()

        playerViewModel.prepare(makeItem())

        #expect(player.defaultRate == 1.5)
    }

    @Test func openingAFinishedItemWithoutPlayingKeepsItFinished() throws {
        let library = makeLibrary()
        let sourceURL = rootDirectory.appending(path: "Episode 1.mp3")
        try FileManager.default.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        try Data([0x49, 0x44, 0x33, 0x04, 0x00]).write(to: sourceURL)
        let item = try library.importAudio(from: sourceURL)
        library.saveProgress(for: item.id, position: 600, duration: 600)
        let finishedItem = try #require(library.item(withID: item.id))
        let playerViewModel = AudioPlayerViewModel(
            library: library,
            coverArtStore: CoverArtStore(rootDirectory: rootDirectory)
        )

        playerViewModel.prepare(finishedItem)
        playerViewModel.persistProgress()

        #expect(library.item(withID: item.id) == finishedItem)
    }

    private func makeLibrary() -> AudioLibrary {
        AudioLibrary(rootDirectory: rootDirectory, inboxDirectory: rootDirectory.appending(path: "Inbox"))
    }

    private func makePlayerViewModel() -> AudioPlayerViewModel {
        AudioPlayerViewModel(
            library: makeLibrary(),
            coverArtStore: CoverArtStore(rootDirectory: rootDirectory),
            makePlayer: { [player] _ in player }
        )
    }

    private func makeItem() -> AudioItem {
        AudioItem(
            id: UUID(),
            title: "Episode 1",
            storedFileName: "Episode 1.mp3",
            sourceFileName: "Episode 1.mp3",
            fileSize: 0,
            addedAt: Date(timeIntervalSince1970: 1_800_000_000),
            position: 0,
            duration: 600,
            lastPlayedAt: nil
        )
    }
}
