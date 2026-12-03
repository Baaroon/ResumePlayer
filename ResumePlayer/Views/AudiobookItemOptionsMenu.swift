import PhotosUI
import SwiftUI

struct AudiobookItemOptionsMenu: View {
    let item: AudioItem
    let onMarkFinished: () -> Void
    let onMarkNotStarted: () -> Void
    let onRename: () -> Void
    let onChooseCoverPhoto: () -> Void
    let onImportCoverFromFiles: () -> Void

    var body: some View {
        Group {
            if !item.isFinished {
                Button("Mark as Finished", systemImage: "checkmark.circle", action: onMarkFinished)
            }
            if item.isFinished || item.position > 0 || item.lastPlayedAt != nil {
                Button("Mark as Not Started", systemImage: "arrow.counterclockwise", action: onMarkNotStarted)
            }
            Button("Rename", systemImage: "pencil", action: onRename)
            Button("Choose Cover Photo", systemImage: "photo", action: onChooseCoverPhoto)
            Button("Import Cover from Files", systemImage: "folder", action: onImportCoverFromFiles)
        }
    }
}

@MainActor
struct AudiobookItemActions {
    let library: AudioLibrary
    let coverArtStore: CoverArtStore
    let playerViewModel: AudioPlayerViewModel

    func markAsFinished(_ item: AudioItem) {
        library.markAsFinished(item.id)
        if playerViewModel.currentItem?.id == item.id, playerViewModel.duration > 0 {
            playerViewModel.seek(to: playerViewModel.duration)
        }
        playerViewModel.syncCurrentItem(from: library)
    }

    func markAsNotStarted(_ item: AudioItem) {
        library.markAsNotStarted(item.id)
        if playerViewModel.currentItem?.id == item.id {
            playerViewModel.seek(to: 0)
        }
        playerViewModel.syncCurrentItem(from: library)
    }

    func rename(_ item: AudioItem, to title: String) {
        library.renameTitle(title, for: item.id)
        playerViewModel.syncCurrentItem(from: library)
    }

    func importCover(from url: URL, for item: AudioItem) throws {
        let isAccessingSecurityScopedResource = url.startAccessingSecurityScopedResource()
        defer {
            if isAccessingSecurityScopedResource {
                url.stopAccessingSecurityScopedResource()
            }
        }
        try importCover(Data(contentsOf: url), for: item)
    }

    func importCover(_ data: Data, for item: AudioItem) throws {
        try coverArtStore.importCover(data, for: item, library: library)
        playerViewModel.syncCurrentItem(from: library)
    }
}

private struct CoverImportModifier: ViewModifier {
    @Binding var isPhotoPickerPresented: Bool
    @Binding var isFileImporterPresented: Bool
    let item: AudioItem?
    let actions: AudiobookItemActions

    @State private var selectedPhoto: PhotosPickerItem?
    @State private var isErrorPresented = false

    func body(content: Content) -> some View {
        content
            .photosPicker(
                isPresented: $isPhotoPickerPresented,
                selection: $selectedPhoto,
                matching: .images
            )
            .fileImporter(
                isPresented: $isFileImporterPresented,
                allowedContentTypes: [.image],
                allowsMultipleSelection: false
            ) { result in
                guard let item else { return }
                do {
                    guard let url = try result.get().first else { return }
                    try actions.importCover(from: url, for: item)
                } catch {
                    isErrorPresented = true
                }
            }
            .onChange(of: selectedPhoto) { _, newValue in
                guard let newValue, let item else { return }
                selectedPhoto = nil
                Task {
                    do {
                        guard let data = try await newValue.loadTransferable(type: Data.self) else {
                            throw CoverArtStoreError.invalidImageData
                        }
                        try actions.importCover(data, for: item)
                    } catch {
                        isErrorPresented = true
                    }
                }
            }
            .alert("Couldn't Save Cover", isPresented: $isErrorPresented) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The image couldn't be saved. If it's stored in iCloud, check your connection and try again, or pick a different image.")
            }
    }
}

extension View {
    func coverImport(
        isPhotoPickerPresented: Binding<Bool>,
        isFileImporterPresented: Binding<Bool>,
        item: AudioItem?,
        actions: AudiobookItemActions
    ) -> some View {
        modifier(
            CoverImportModifier(
                isPhotoPickerPresented: isPhotoPickerPresented,
                isFileImporterPresented: isFileImporterPresented,
                item: item,
                actions: actions
            )
        )
    }
}
