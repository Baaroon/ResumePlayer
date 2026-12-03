import SwiftUI

struct ScrubberView: View {
    let currentTime: TimeInterval
    let duration: TimeInterval
    let onSeek: (TimeInterval) -> Void
    @State private var isScrubbing = false
    @State private var scrubPosition: TimeInterval = 0

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { proxy in
                let width = proxy.size.width
                let fraction = displayedTime.playbackProgress(ofDuration: duration)
                let thumbSize: CGFloat = isScrubbing ? 16 : 12
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.25))
                        .frame(height: 4)
                    Capsule()
                        .fill(isScrubbing ? Color.accentColor : .white)
                        .frame(width: width * fraction, height: 4)
                    Circle()
                        .fill(.white)
                        .frame(width: thumbSize, height: thumbSize)
                        .offset(x: width * fraction - thumbSize / 2)
                }
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard duration > 0, width > 0 else { return }
                            scrubPosition = min(max(value.location.x / width, 0), 1) * duration
                            isScrubbing = true
                        }
                        .onEnded { _ in
                            guard isScrubbing else { return }
                            onSeek(scrubPosition)
                            isScrubbing = false
                        }
                )
                .animation(.easeOut(duration: 0.15), value: isScrubbing)
            }
            .frame(height: 20)

            HStack {
                Text(displayedTime.playbackTimestamp)
                Spacer()
                Text("-\((duration - displayedTime).playbackTimestamp)")
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.white.opacity(0.7))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Playback position")
        .accessibilityValue("\(displayedTime.playbackTimestamp) of \(duration.playbackTimestamp)")
        .accessibilityAdjustableAction { direction in
            let step = duration * 0.05
            switch direction {
            case .increment: onSeek(currentTime + step)
            case .decrement: onSeek(currentTime - step)
            @unknown default: break
            }
        }
    }

    private var displayedTime: TimeInterval {
        isScrubbing ? scrubPosition : currentTime
    }
}
