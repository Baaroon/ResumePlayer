enum LibraryTab {
    case listening
    case finished

    var title: String {
        switch self {
        case .listening: "Listening"
        case .finished: "Finished"
        }
    }

    var systemImage: String {
        switch self {
        case .listening: "headphones"
        case .finished: "checkmark.circle.fill"
        }
    }

    func includes(_ item: AudioItem) -> Bool {
        switch self {
        case .listening: !item.isFinished
        case .finished: item.isFinished
        }
    }
}
