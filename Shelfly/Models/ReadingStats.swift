import Foundation
import SwiftData

@Model
final class ReadingStats {
    @Attribute(.unique) var dayKey: String
    var durationSeconds: Int = 0
    var updatedAt: Date = Date.now

    init(dayKey: String, durationSeconds: Int = 0, updatedAt: Date = .now) {
        self.dayKey = dayKey
        self.durationSeconds = durationSeconds
        self.updatedAt = updatedAt
    }
}
