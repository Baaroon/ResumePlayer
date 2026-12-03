import AVFoundation
import Combine
import MediaPlayer
import OSLog
import UIKit

@MainActor
final class AudioPlayerViewModel: ObservableObject {
    @Published private(set) var currentItem: AudioItem?
    @Published private(set) var isPlaying = false
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0
    @Published private(set) var playbackRate: Float = 1

    var progress: Double {
        currentTime.playbackProgress(ofDuration: duration)
    }

    private let skipBackwardInterval: TimeInterval = 15
    private let skipForwardInterval: TimeInterval = 30
    private let periodicSaveInterval: TimeInterval = 5
    private let playbackRates: [Float] = [1, 1.25, 1.5]

    private let library: AudioLibrary
    private let coverArtStore: CoverArtStore
    private let audioSession: AVAudioSession
    private let remoteCommandCenter: MPRemoteCommandCenter
    private let nowPlayingInfoCenter: MPNowPlayingInfoCenter
    private let makePlayer: @MainActor (URL) -> AVPlayer
    private let logger: Logger
    private var playbackSession: PlaybackSession?
    private var lastPersistedTime: TimeInterval = 0
    private var cancellables: Set<AnyCancellable> = []

    init(
        library: AudioLibrary,
        coverArtStore: CoverArtStore,
        audioSession: AVAudioSession = .sharedInstance(),
        notificationCenter: NotificationCenter = .default,
        remoteCommandCenter: MPRemoteCommandCenter = .shared(),
        nowPlayingInfoCenter: MPNowPlayingInfoCenter = .default(),
        makePlayer: @escaping @MainActor (URL) -> AVPlayer = { AVPlayer(url: $0) },
        logger: Logger = Logger(subsystem: "com.zaghajani.ResumePlayer", category: "AudioPlayer")
    ) {
        self.library = library
        self.coverArtStore = coverArtStore
        self.audioSession = audioSession
        self.remoteCommandCenter = remoteCommandCenter
        self.nowPlayingInfoCenter = nowPlayingInfoCenter
        self.makePlayer = makePlayer
        self.logger = logger
        configureAudioSession()
        observeInterruptions(on: notificationCenter)
        configureRemoteCommands()
    }

    func play(_ item: AudioItem) {
        if playbackSession?.itemID == item.id {
            resume()
            return
        }
        prepare(item)
        resume()
    }

    func prepare(_ item: AudioItem) {
        if playbackSession?.itemID == item.id {
            syncCurrentItem(from: library)
            return
        }
        persistProgress()

        let libraryItem = library.item(withID: item.id) ?? item
        let player = makePlayer(library.fileURL(for: libraryItem))
        player.defaultRate = playbackRate
        let resumePosition = libraryItem.resumePosition
        isPlaying = false
        currentItem = libraryItem
        currentTime = resumePosition
        duration = libraryItem.duration
        lastPersistedTime = resumePosition
        playbackSession = PlaybackSession(
            itemID: libraryItem.id,
            player: player,
            onTimeChange: { [weak self] in self?.handleTimeChange($0) },
            onDurationChange: { [weak self] in self?.handleDurationChange($0) },
            onPlayingChange: { [weak self] in self?.handlePlayingChange($0) }
        )
        updateNowPlayingInfo()

        Task {
            await player.seek(to: CMTime(seconds: resumePosition, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        }
    }

    func togglePlayPause() {
        isPlaying ? pause() : resume()
    }

    func skipBackward() {
        seek(to: currentTime - skipBackwardInterval)
    }

    func skipForward() {
        seek(to: currentTime + skipForwardInterval)
    }

    func cyclePlaybackRate() {
        let nextIndex = ((playbackRates.firstIndex(of: playbackRate) ?? 0) + 1) % playbackRates.count
        playbackRate = playbackRates[nextIndex]
        if let player = playbackSession?.player {
            player.defaultRate = playbackRate
            if isPlaying {
                player.rate = playbackRate
            }
        }
        updateNowPlayingInfo()
    }

    func seek(to time: TimeInterval) {
        guard let playbackSession, duration > 0 else { return }
        let target = min(max(time, 0), duration)
        currentTime = target
        playbackSession.player.seek(to: CMTime(seconds: target, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        persist(position: target, for: playbackSession.itemID)
        updateNowPlayingInfo()
    }

    func stop() {
        persistProgress()
        playbackSession = nil
        currentItem = nil
        isPlaying = false
        currentTime = 0
        duration = 0
        updateNowPlayingInfo()
    }

    func persistProgress() {
        guard isPlaying else { return }
        persistPlayerPosition()
    }

    private func persistPlayerPosition() {
        guard let playbackSession else { return }
        let position = playbackSession.player.currentTime().seconds
        guard position.isFinite else { return }
        persist(position: position, for: playbackSession.itemID)
    }

    func syncCurrentItem(from library: AudioLibrary) {
        guard let currentItem, let updatedItem = library.item(withID: currentItem.id) else { return }
        self.currentItem = updatedItem
        updateNowPlayingInfo()
    }

    private func resume() {
        guard let player = playbackSession?.player else { return }
        do {
            try audioSession.setActive(true)
        } catch {
            logger.error("Failed to activate audio session: \(error.localizedDescription, privacy: .public)")
        }
        if currentTime.isAtEnd(ofDuration: duration) {
            seek(to: 0)
        }
        player.play()
    }

    private func pause() {
        playbackSession?.player.pause()
    }

    private func persist(position: TimeInterval, for itemID: AudioItem.ID) {
        library.saveProgress(for: itemID, position: position, duration: duration)
        lastPersistedTime = position
    }

    private func handleTimeChange(_ time: TimeInterval) {
        guard time.isFinite else { return }
        currentTime = time
        if isPlaying, abs(time - lastPersistedTime) >= periodicSaveInterval {
            persistPlayerPosition()
        }
    }

    private func handleDurationChange(_ newDuration: TimeInterval) {
        duration = newDuration
        updateNowPlayingInfo()
    }

    private func handlePlayingChange(_ newIsPlaying: Bool) {
        let wasPlaying = isPlaying
        isPlaying = newIsPlaying
        if wasPlaying, !newIsPlaying {
            persistPlayerPosition()
        }
        updateNowPlayingInfo()
    }

    private func configureAudioSession() {
        do {
            try audioSession.setCategory(.playback, mode: .spokenAudio)
        } catch {
            logger.error("Failed to configure audio session: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func observeInterruptions(on notificationCenter: NotificationCenter) {
        notificationCenter.publisher(for: AVAudioSession.interruptionNotification, object: audioSession)
            .compactMap { notification -> Bool? in
                guard
                    let typeValue = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                    AVAudioSession.InterruptionType(rawValue: typeValue) == .ended,
                    let optionsValue = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
                else { return nil }
                return AVAudioSession.InterruptionOptions(rawValue: optionsValue).contains(.shouldResume)
            }
            .filter { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.resume() }
            }
            .store(in: &cancellables)
    }

    private func configureRemoteCommands() {
        remoteCommandCenter.playCommand.addTarget(handler: remoteCommandHandler { $0.resume() })
        remoteCommandCenter.pauseCommand.addTarget(handler: remoteCommandHandler { $0.pause() })
        remoteCommandCenter.togglePlayPauseCommand.addTarget(handler: remoteCommandHandler { $0.togglePlayPause() })

        remoteCommandCenter.skipBackwardCommand.preferredIntervals = [NSNumber(value: skipBackwardInterval)]
        remoteCommandCenter.skipBackwardCommand.addTarget(handler: remoteCommandHandler { $0.skipBackward() })
        remoteCommandCenter.skipForwardCommand.preferredIntervals = [NSNumber(value: skipForwardInterval)]
        remoteCommandCenter.skipForwardCommand.addTarget(handler: remoteCommandHandler { $0.skipForward() })

        remoteCommandCenter.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let positionTime = positionEvent.positionTime
            return MainActor.assumeIsolated {
                guard let self, self.playbackSession != nil else { return .noActionableNowPlayingItem }
                self.seek(to: positionTime)
                return .success
            }
        }
    }

    private func remoteCommandHandler(
        _ action: @escaping @MainActor (AudioPlayerViewModel) -> Void
    ) -> (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus {
        { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.playbackSession != nil else { return .noActionableNowPlayingItem }
                action(self)
                return .success
            }
        }
    }

    private func updateNowPlayingInfo() {
        guard let currentItem else {
            nowPlayingInfoCenter.nowPlayingInfo = nil
            return
        }
        var nowPlayingInfo: [String: Any] = [
            MPMediaItemPropertyTitle: currentItem.title,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? playbackRate : 0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: playbackRate,
        ]
        if let coverImage = coverArtStore.image(for: currentItem) {
            nowPlayingInfo[MPMediaItemPropertyArtwork] = makeArtwork(from: coverImage)
        }
        nowPlayingInfoCenter.nowPlayingInfo = nowPlayingInfo
    }

    private nonisolated func makeArtwork(from image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }
}
