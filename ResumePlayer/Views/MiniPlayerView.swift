import SwiftUI

struct MiniPlayerView: View {
    let item: AudioItem
    @ObservedObject var playerViewModel: AudioPlayerViewModel
    let onExpand: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ArtworkView(item: item, cornerRadius: 4)
                .frame(height: 40)

            VStack(alignment: .leading, spacing: 2) {
                MarqueeText(
                    text: item.title,
                    font: .subheadline.weight(.semibold),
                    isScrolling: playerViewModel.isPlaying
                )
                Text("\((playerViewModel.duration - playerViewModel.currentTime).playbackTimestamp) left")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.7))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: playerViewModel.togglePlayPause) {
                Image(systemName: playerViewModel.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title2)
                    .frame(width: 44, height: 44)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(playerViewModel.isPlaying ? "Pause" : "Play")
        }
        .padding(8)
        .foregroundStyle(.white)
        .background(ArtworkStyle(itemID: item.id).secondary, in: .rect(cornerRadius: 8))
        .overlay(alignment: .bottom) {
            GeometryReader { proxy in
                Capsule()
                    .fill(.white.opacity(0.25))
                    .overlay(alignment: .leading) {
                        Capsule()
                            .fill(.white)
                            .frame(width: proxy.size.width * playerViewModel.progress)
                    }
            }
            .frame(height: 2)
            .padding(.horizontal, 8)
        }
        .contentShape(.rect)
        .onTapGesture(perform: onExpand)
        .accessibilityAddTraits(.isButton)
        .padding(.horizontal, 8)
        .padding(.bottom, 4)
    }
}
