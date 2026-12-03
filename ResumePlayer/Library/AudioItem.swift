import Foundation

struct AudioItem: Codable, Identifiable, Equatable {
    let id: UUID
    var title: String
    let storedFileName: String
    let sourceFileName: String
    let fileSize: Int
    let addedAt: Date
    var position: TimeInterval
    var duration: TimeInterval
    var lastPlayedAt: Date?
    var startedAt: Date?
    var finishedAt: Date?
    var coverFileName: String?
    var isManuallyFinished: Bool

    init(
        id: UUID,
        title: String,
        storedFileName: String,
        sourceFileName: String,
        fileSize: Int,
        addedAt: Date,
        position: TimeInterval,
        duration: TimeInterval,
        lastPlayedAt: Date?,
        startedAt: Date? = nil,
        finishedAt: Date? = nil,
        coverFileName: String? = nil,
        isManuallyFinished: Bool = false
    ) {
        self.id = id
        self.title = title
        self.storedFileName = storedFileName
        self.sourceFileName = sourceFileName
        self.fileSize = fileSize
        self.addedAt = addedAt
        self.position = position
        self.duration = duration
        self.lastPlayedAt = lastPlayedAt
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.coverFileName = coverFileName
        self.isManuallyFinished = isManuallyFinished
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        storedFileName = try container.decode(String.self, forKey: .storedFileName)
        sourceFileName = try container.decode(String.self, forKey: .sourceFileName)
        fileSize = try container.decode(Int.self, forKey: .fileSize)
        addedAt = try container.decode(Date.self, forKey: .addedAt)
        position = try container.decode(TimeInterval.self, forKey: .position)
        duration = try container.decode(TimeInterval.self, forKey: .duration)
        lastPlayedAt = try container.decodeIfPresent(Date.self, forKey: .lastPlayedAt)
        coverFileName = try container.decodeIfPresent(String.self, forKey: .coverFileName)
        isManuallyFinished = try container.decodeIfPresent(Bool.self, forKey: .isManuallyFinished) ?? false
        startedAt = try container.decodeIfPresent(Date.self, forKey: .startedAt)
        finishedAt = try container.decodeIfPresent(Date.self, forKey: .finishedAt)
        if finishedAt == nil, isFinished {
            finishedAt = lastPlayedAt
        }
    }

    var isFinished: Bool {
        isManuallyFinished || position.isAtEnd(ofDuration: duration)
    }

    var resumePosition: TimeInterval {
        isFinished ? 0 : position
    }

    var progress: Double {
        position.playbackProgress(ofDuration: duration)
    }

    var listenedPercentage: Int? {
        guard duration > 0 else { return nil }
        return Int((progress * 100).rounded())
    }
}

extension Sequence<AudioItem> {
    var totalDuration: TimeInterval {
        reduce(0) { $0 + $1.duration }
    }
}
