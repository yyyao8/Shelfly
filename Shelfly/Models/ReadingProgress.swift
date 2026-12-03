import Foundation
import SwiftData

@Model
final class ReadingProgress {
    @Attribute(.unique) var bookID: UUID
    var chapterIndex: Int = 0
    var characterOffset: Int = 0
    var updatedAt: Date = Date.now

    init(bookID: UUID, chapterIndex: Int = 0, characterOffset: Int = 0, updatedAt: Date = .now) {
        self.bookID = bookID
        self.chapterIndex = chapterIndex
        self.characterOffset = characterOffset
        self.updatedAt = updatedAt
    }
}
