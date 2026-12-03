import SwiftUI

@main
struct ResumePlayerApp: App {
    @StateObject private var library: AudioLibrary
    @StateObject private var coverArtStore: CoverArtStore
    @StateObject private var playerViewModel: AudioPlayerViewModel

    init() {
        let library = AudioLibrary(
            rootDirectory: .applicationSupportDirectory,
            inboxDirectory: .documentsDirectory.appending(path: "Inbox", directoryHint: .isDirectory)
        )
        let coverArtStore = CoverArtStore(rootDirectory: .applicationSupportDirectory)
        _library = StateObject(wrappedValue: library)
        _coverArtStore = StateObject(wrappedValue: coverArtStore)
        _playerViewModel = StateObject(wrappedValue: AudioPlayerViewModel(library: library, coverArtStore: coverArtStore))
    }

    var body: some Scene {
        WindowGroup {
            RootView(library: library, coverArtStore: coverArtStore, playerViewModel: playerViewModel)
        }
    }
}
