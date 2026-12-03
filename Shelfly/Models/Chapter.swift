import Foundation
import SwiftData

@Model
final class Chapter {
    @Attribute(.unique) var id: UUID
    var bookID: UUID
    var index: Int
    var title: String
    var byteOffset: Int

    init(
        id: UUID = UUID(),
        bookID: UUID,
        index: Int,
        title: String,
        byteOffset: Int
    ) {
        self.id = id
        self.bookID = bookID
        self.index = index
        self.title = title
        self.byteOffset = byteOffset
    }
}

