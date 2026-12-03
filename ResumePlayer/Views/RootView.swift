import SwiftUI

struct RootView: View {
    @ObservedObject var library: AudioLibrary
    @ObservedObject var coverArtStore: CoverArtStore
    @ObservedObject var playerViewModel: AudioPlayerViewModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var isPlayerPresented = false
    @State private var isImporterPresented = false
    @State private var importErrorMessage = ""
    @State private var isImportErrorPresented = false

    var body: some View {
        TabView {
            libraryTab(.listening)
            libraryTab(.finished)
        }
        .sheet(isPresented: $isPlayerPresented) {
            PlayerView(
                library: library,
                coverArtStore: coverArtStore,
                playerViewModel: playerViewModel
            )
        }
        .environmentObject(coverArtStore)
        .task(id: library.items.map(\.id)) {
            coverArtStore.primeCache(for: library.items)
        }
        .fileImporter(isPresented: $isImporterPresented, allowedContentTypes: [.audio]) { result in
            switch result {
            case .success(let url):
                openAudio(at: url)
            case .failure(let error):
                showImportError(error)
            }
        }
        .onOpenURL(perform: openAudio)
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active {
                playerViewModel.persistProgress()
            }
        }
        .alert("Couldn't Open Audio", isPresented: $isImportErrorPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importErrorMessage)
        }
    }

    private func libraryTab(_ tab: LibraryTab) -> some View {
        NavigationStack {
            LibraryView(
                tab: tab,
                library: library,
                coverArtStore: coverArtStore,
                playerViewModel: playerViewModel,
                onSelect: open,
                onDelete: delete,
                onAdd: presentImporter
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.appBackground)
            .navigationTitle(tab.title)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Image(.logo)
                        .resizable()
                        .frame(width: 32, height: 32)
                        .clipShape(.circle)
                        .accessibilityHidden(true)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add Audio", systemImage: "plus", action: presentImporter)
                        .tint(.primary)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let currentItem = playerViewModel.currentItem {
                MiniPlayerView(item: currentItem, playerViewModel: playerViewModel) {
                    isPlayerPresented = true
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: playerViewModel.currentItem?.id)
        .tabItem {
            Label(tab.title, systemImage: tab.systemImage)
        }
    }

    private func presentImporter() {
        isImporterPresented = true
    }

    private func openAudio(at url: URL) {
        do {
            let item = try library.importAudio(from: url)
            coverArtStore.primeCache(for: [item])
            play(item)
        } catch {
            showImportError(error)
        }
    }

    private func open(_ item: AudioItem) {
        playerViewModel.prepare(item)
        isPlayerPresented = true
    }

    private func play(_ item: AudioItem) {
        playerViewModel.play(item)
        isPlayerPresented = true
    }

    private func delete(_ item: AudioItem) {
        if playerViewModel.currentItem?.id == item.id {
            playerViewModel.stop()
        }
        library.delete(item)
    }

    private func showImportError(_ error: Error) {
        importErrorMessage = error.localizedDescription
        isImportErrorPresented = true
    }
}
