import Foundation
import SwiftData

@Model
final class Book {
    @Attribute(.unique) var id: UUID
    var title: String
    var author: String?
    var relativeFilePath: String
    var coverPath: String?
    var wordCount: Int
    var chapterCount: Int
    var importedAt: Date
    var lastReadAt: Date?
    var category: String
    var sortOrder: Int
    var textEncoding: String = "utf8"

    init(
        id: UUID = UUID(),
        title: String,
        author: String? = nil,
        relativeFilePath: String,
        coverPath: String? = nil,
        wordCount: Int = 0,
        chapterCount: Int = 0,
        importedAt: Date = .now,
        lastReadAt: Date? = nil,
        category: String = "未分类",
        sortOrder: Int = 0,
        textEncoding: String = TXTTextEncoding.utf8.rawValue
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.relativeFilePath = relativeFilePath
        self.coverPath = coverPath
        self.wordCount = wordCount
        self.chapterCount = chapterCount
        self.importedAt = importedAt
        self.lastReadAt = lastReadAt
        self.category = category
        self.sortOrder = sortOrder
        self.textEncoding = textEncoding
    }
}
