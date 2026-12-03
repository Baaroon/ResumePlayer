import Foundation

struct FinishedMonth: Identifiable, Equatable {
    let month: Date
    let items: [AudioItem]

    var id: Date { month }

    var totalDuration: TimeInterval {
        items.totalDuration
    }
}
