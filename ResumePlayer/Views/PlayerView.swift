import SwiftUI

struct PlayerView: View {
  @ObservedObject var library: AudioLibrary
  @ObservedObject var coverArtStore: CoverArtStore
  @ObservedObject var playerViewModel: AudioPlayerViewModel
  @Environment(\.dismiss) private var dismiss
  @State private var isCoverImporterPresented = false
  @State private var isPhotoPickerPresented = false
  @State private var isRenamePresented = false
  @State private var renameTitle = ""

  private var actions: AudiobookItemActions {
    AudiobookItemActions(library: library, coverArtStore: coverArtStore, playerViewModel: playerViewModel)
  }

  private var item: AudioItem? {
    playerViewModel.currentItem
  }

  var body: some View {
    if let item {
      content(for: item)
    }
  }

  private func content(for item: AudioItem) -> some View {
    VStack(spacing: 0) {
      header(for: item)

      Spacer(minLength: 24)

      ArtworkView(item: item, cornerRadius: 8)
        .containerRelativeFrame(.horizontal) { length, _ in length * 0.8 }
        .layoutPriority(1)
        .shadow(color: .black.opacity(0.5), radius: 24, y: 12)

      Spacer(minLength: 24)

      VStack(alignment: .leading, spacing: 4) {
        Text(item.title)
          .font(.title2.bold())
          .lineLimit(2)
          .multilineTextAlignment(.leading)
        if let percentage = listenedPercentage(for: item) {
          Text("\(percentage)% listened")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.white.opacity(0.85))
            .monospacedDigit()
        }
        Text("Your Library")
          .foregroundStyle(.white.opacity(0.7))
      }
      .frame(maxWidth: .infinity, alignment: .leading)

      ScrubberView(
        currentTime: playerViewModel.currentTime,
        duration: playerViewModel.duration,
        onSeek: playerViewModel.seek
      )
      .padding(.top, 20)

      controls
        .padding(.top, 16)

      playbackRateButton
        .padding(.top, 20)

      Spacer(minLength: 32)
    }
    .padding(.horizontal, 24)
    .foregroundStyle(.white)
    .background {
      LinearGradient(
        colors: [
          coverArtStore.backgroundColor(for: item).map(Color.init(uiColor:)) ?? ArtworkStyle(itemID: item.id).primary,
          .appBackground,
        ],
        startPoint: .top,
        endPoint: .center
      )
      .ignoresSafeArea()
    }
    .coverImport(
      isPhotoPickerPresented: $isPhotoPickerPresented,
      isFileImporterPresented: $isCoverImporterPresented,
      item: item,
      actions: actions
    )
    .alert("Rename", isPresented: $isRenamePresented) {
      TextField("Title", text: $renameTitle)
      Button("Save") {
        actions.rename(item, to: renameTitle)
      }
      Button("Cancel", role: .cancel) {}
    }
  }

  private func header(for item: AudioItem) -> some View {
    HStack {
      Button("Close", systemImage: "chevron.down") {
        dismiss()
      }
      .font(.title3.weight(.semibold))
      .frame(width: 44, height: 44)

      Spacer()

      VStack(spacing: 2) {
        Text("PLAYING FROM")
          .font(.caption2.weight(.medium))
          .foregroundStyle(.white.opacity(0.7))
        Text("Your Library")
          .font(.caption.bold())
      }

      Spacer()

      Menu {
        AudiobookItemOptionsMenu(
          item: item,
          onMarkFinished: { actions.markAsFinished(item) },
          onMarkNotStarted: { actions.markAsNotStarted(item) },
          onRename: {
            renameTitle = item.title
            isRenamePresented = true
          },
          onChooseCoverPhoto: { isPhotoPickerPresented = true },
          onImportCoverFromFiles: { isCoverImporterPresented = true }
        )
      } label: {
        Image(systemName: "ellipsis")
          .font(.title3.weight(.semibold))
          .frame(width: 44, height: 44)
      }
      .accessibilityLabel("Audiobook Options")
    }
    .labelStyle(.iconOnly)
    .buttonStyle(.plain)
    .padding(.top, 8)
  }

  private var controls: some View {
    HStack {
      Button("Back 15 Seconds", systemImage: "gobackward.15", action: playerViewModel.skipBackward)
        .font(.system(size: 30))

      Spacer()

      Button(action: playerViewModel.togglePlayPause) {
        Image(systemName: playerViewModel.isPlaying ? "pause.fill" : "play.fill")
          .font(.system(size: 30))
          .foregroundStyle(.black)
          .frame(width: 72, height: 72)
          .background(.white, in: .circle)
          .contentTransition(.symbolEffect(.replace))
      }
      .accessibilityLabel(playerViewModel.isPlaying ? "Pause" : "Play")

      Spacer()

      Button("Forward 30 Seconds", systemImage: "goforward.30", action: playerViewModel.skipForward)
        .font(.system(size: 30))
    }
    .labelStyle(.iconOnly)
    .buttonStyle(.plain)
    .padding(.horizontal, 24)
  }

  private var playbackRateButton: some View {
    Button(action: playerViewModel.cyclePlaybackRate) {
      Text("\(playerViewModel.playbackRate, format: .number.precision(.fractionLength(0...2)))×")
        .font(.subheadline.bold())
        .monospacedDigit()
        .contentTransition(.numericText(value: Double(playerViewModel.playbackRate)))
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(.white.opacity(0.15), in: .capsule)
    }
    .buttonStyle(.plain)
    .animation(.snappy, value: playerViewModel.playbackRate)
    .accessibilityLabel("Playback Speed")
    .accessibilityValue("\(playerViewModel.playbackRate, format: .number.precision(.fractionLength(0...2))) times")
  }

  private func listenedPercentage(for item: AudioItem) -> Int? {
    if playerViewModel.duration > 0 {
      return Int((playerViewModel.progress * 100).rounded())
    }
    return item.listenedPercentage
  }

}
