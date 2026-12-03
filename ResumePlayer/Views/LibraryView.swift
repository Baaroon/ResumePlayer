import SwiftUI

struct LibraryView: View {
    let tab: LibraryTab
  @ObservedObject var library: AudioLibrary
  @ObservedObject var coverArtStore: CoverArtStore
  @ObservedObject var playerViewModel: AudioPlayerViewModel
  let onSelect: (AudioItem) -> Void
  let onDelete: (AudioItem) -> Void
  let onAdd: () -> Void

  @State private var isCoverImporterPresented = false
  @State private var isPhotoPickerPresented = false
  @State private var isRenamePresented = false
  @State private var actionItem: AudioItem?
  @State private var renameTitle = ""

  private var actions: AudiobookItemActions {
    AudiobookItemActions(library: library, coverArtStore: coverArtStore, playerViewModel: playerViewModel)
  }

    var body: some View {
        let visibleItems = library.items
            .filter(tab.includes)
            .sorted { lhs, rhs in
                let lhsRank = playbackStateRank(of: lhs)
                let rhsRank = playbackStateRank(of: rhs)
                if lhsRank != rhsRank {
                    return lhsRank < rhsRank
                }
                return (lhs.lastPlayedAt ?? lhs.addedAt) > (rhs.lastPlayedAt ?? rhs.addedAt)
            }

        Group {
            if visibleItems.isEmpty {
                emptyState
            } else {
                list(of: visibleItems)
            }
        }
        .animation(.snappy, value: visibleItems.map(\.id))
        .coverImport(
            isPhotoPickerPresented: $isPhotoPickerPresented,
            isFileImporterPresented: $isCoverImporterPresented,
            item: actionItem,
            actions: actions
        )
        .alert("Rename", isPresented: $isRenamePresented) {
            TextField("Title", text: $renameTitle)
            Button("Save") {
                guard let actionItem else { return }
                actions.rename(actionItem, to: renameTitle)
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func list(of visibleItems: [AudioItem]) -> some View {
        List {
            switch tab {
            case .listening:
                rows(for: visibleItems)
            case .finished:
                FinishedSummaryRow(
                    totalDuration: library.totalFinishedDuration,
                    finishedCount: visibleItems.count
                )
                .listRowBackground(Color.appBackground)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                ForEach(library.finishedMonths) { finishedMonth in
                    Section {
                        rows(for: finishedMonth.items)
                    } header: {
                        FinishedMonthHeader(finishedMonth: finishedMonth)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private func rows(for items: [AudioItem]) -> some View {
        let currentItemID = playerViewModel.currentItem?.id
        let isPlaying = playerViewModel.isPlaying

        return ForEach(items) { item in
            AudioItemRow(
                item: item,
                isCurrent: item.id == currentItemID,
                isPlaying: isPlaying,
                showsDivider: item.id != items.last?.id
            )
            .contentShape(.rect)
            .onTapGesture {
                onSelect(item)
            }
            .contextMenu {
                AudiobookItemOptionsMenu(
                    item: item,
                    onMarkFinished: { actions.markAsFinished(item) },
                    onMarkNotStarted: { actions.markAsNotStarted(item) },
                    onRename: { beginRename(item) },
                    onChooseCoverPhoto: { beginCoverPhotoImport(for: item) },
                    onImportCoverFromFiles: { beginCoverFileImport(for: item) }
                )
            }
            .listRowBackground(Color.appBackground)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
            .swipeActions(allowsFullSwipe: false) {
                Button("Delete", systemImage: "trash", role: .destructive) {
                    onDelete(item)
                }
            }
        }
    }

    private func playbackStateRank(of item: AudioItem) -> Int {
        if item.id == playerViewModel.currentItem?.id {
            return playerViewModel.isPlaying ? 0 : 1
        }
        if item.isFinished {
            return 4
        }
        return item.position > 0 ? 2 : 3
    }

    private func beginRename(_ item: AudioItem) {
        actionItem = item
        renameTitle = item.title
        isRenamePresented = true
    }

    private func beginCoverPhotoImport(for item: AudioItem) {
        actionItem = item
        isPhotoPickerPresented = true
    }

    private func beginCoverFileImport(for item: AudioItem) {
        actionItem = item
        isCoverImporterPresented = true
    }

    @ViewBuilder
    private var emptyState: some View {
        switch tab {
        case .listening:
            VStack(spacing: 16) {
                Image(.logo)
                    .resizable()
                    .frame(width: 120, height: 120)
                    .clipShape(.rect(cornerRadius: 28))
                    .shadow(color: Color.accentColor.opacity(0.4), radius: 24)
                Text("Nothing to listen to")
                    .font(.title3.bold())
                Text("Share an audio file from Files, Mail or Messages and pick Resume Player. It remembers where you stopped.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button(action: onAdd) {
                    Text("Add Audio")
                        .font(.headline)
                        .foregroundStyle(.black)
                        .padding(.horizontal, 32)
                        .padding(.vertical, 14)
                        .background(Color.accentColor, in: .capsule)
                }
                .padding(.top, 8)
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .finished:
            ContentUnavailableView(
                "Nothing Finished Yet",
                systemImage: "checkmark.circle",
                description: Text("Audio you listen to the end moves here.")
            )
        }
    }
}

private struct FinishedSummaryRow: View {
    let totalDuration: TimeInterval
    let finishedCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Total Listened")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            Text(totalDuration.listeningTotal)
                .font(.title2.bold())
                .monospacedDigit()
            Text("^[\(finishedCount) audiobook](inflect: true) finished")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

private struct FinishedMonthHeader: View {
    let finishedMonth: FinishedMonth

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(finishedMonth.month.formatted(.dateTime.month(.wide).year()))
                .font(.headline)
                .foregroundStyle(.primary)
            Spacer()
            Text("\(finishedMonth.totalDuration.listeningTotal) · ^[\(finishedMonth.items.count) audiobook](inflect: true)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .textCase(nil)
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
    }
}

private struct AudioItemRow: View {
    let item: AudioItem
    let isCurrent: Bool
    let isPlaying: Bool
    var showsDivider = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                ArtworkView(item: item, cornerRadius: 4)
                    .frame(height: 56)

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(isCurrent ? Color.accentColor : .primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    HStack(spacing: 6) {
                        if isCurrent {
                            Image(systemName: "waveform")
                                .symbolEffect(.variableColor.iterative, isActive: isPlaying)
                                .foregroundStyle(.tint)
                        } else if item.isFinished {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.tint)
                        }
                        Text(status)
                            .foregroundStyle(.secondary)
                        if item.position > 0, !item.isFinished, let percentage = item.listenedPercentage {
                            Text("· \(percentage)%")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                    .font(.caption)

                    if let listeningDates {
                        Text(listeningDates)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if item.position > 0, !item.isFinished {
                        ProgressView(value: item.progress)
                            .tint(.accentColor)
                            .frame(width: 96)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)

            if showsDivider {
                Rectangle()
                    .fill(Color.white.opacity(0.12))
                    .frame(maxWidth: .infinity, maxHeight: 0.5)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }

    private var status: String {
        if item.isFinished {
            "Played"
        } else if item.position > 0 {
            "\((item.duration - item.position).playbackTimestamp) left"
        } else if item.duration > 0 {
            item.duration.playbackTimestamp
        } else {
            "Not started"
        }
    }

    private var listeningDates: String? {
        guard item.isFinished else { return nil }
        let dates = [
            item.startedAt.map { "Started \($0.formatted(date: .abbreviated, time: .omitted))" },
            item.finishedAt.map { "Finished \($0.formatted(date: .abbreviated, time: .omitted))" },
        ].compactMap(\.self)
        return dates.isEmpty ? nil : dates.joined(separator: " · ")
    }
}
