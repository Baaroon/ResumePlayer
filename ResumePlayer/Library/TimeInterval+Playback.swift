import Foundation

extension TimeInterval {
    func isAtEnd(ofDuration duration: TimeInterval) -> Bool {
        duration > 0 && self >= duration - 1
    }

    func playbackProgress(ofDuration duration: TimeInterval) -> Double {
        guard duration > 0 else { return 0 }
        return Swift.min(Swift.max(self / duration, 0), 1)
    }

    var playbackTimestamp: String {
        let wholeSeconds = Swift.max(self, 0).rounded(.down)
        return Duration.seconds(wholeSeconds).formatted(
            .time(pattern: wholeSeconds >= 3600 ? .hourMinuteSecond : .minuteSecond)
        )
    }

    var listeningTotal: String {
        Duration.seconds(Swift.max(self, 0)).formatted(
            .units(allowed: [.hours, .minutes], width: .abbreviated)
        )
    }
}
