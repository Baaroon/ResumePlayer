import AVFoundation
import Combine

final class PlaybackSession {
    let itemID: AudioItem.ID
    let player: AVPlayer
    private let timeObserver: Any
    private var cancellables: Set<AnyCancellable> = []

    init(
        itemID: AudioItem.ID,
        player: AVPlayer,
        onTimeChange: @escaping @MainActor (TimeInterval) -> Void,
        onDurationChange: @escaping @MainActor (TimeInterval) -> Void,
        onPlayingChange: @escaping @MainActor (Bool) -> Void
    ) {
        self.itemID = itemID
        self.player = player
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { time in
            MainActor.assumeIsolated { onTimeChange(time.seconds) }
        }

        player.publisher(for: \.timeControlStatus)
            .map { $0 != .paused }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { isPlaying in
                MainActor.assumeIsolated { onPlayingChange(isPlaying) }
            }
            .store(in: &cancellables)

        player.currentItem?.publisher(for: \.duration)
            .map(\.seconds)
            .filter { $0.isFinite && $0 > 0 }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { duration in
                MainActor.assumeIsolated { onDurationChange(duration) }
            }
            .store(in: &cancellables)
    }

    deinit {
        player.pause()
        player.removeTimeObserver(timeObserver)
    }
}
