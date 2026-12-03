import Foundation

struct ImportedBookInfo: Sendable {
    let id: UUID
    let title: String
    let relativeFilePath: String
    let wordCount: Int
    let chapters: [TXTChapterIndex]
    let encoding: TXTTextEncoding
}

actor BookImportService {
    private let fileStore: BookFileStore

    init(booksDirectory: URL? = nil) {
        fileStore = BookFileStore(booksDirectory: booksDirectory)
    }

    func importTXT(from sourceURL: URL, encodingOverride: TXTTextEncoding? = nil) async throws -> ImportedBookInfo {
        guard sourceURL.pathExtension.lowercased() == "txt" else {
            throw TXTImportError.unsupportedFileType
        }

        let hasSecurityScopedAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if hasSecurityScopedAccess {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        let parsed = try TXTBookParser.parse(fileURL: sourceURL, encodingOverride: encodingOverride)
        let id = UUID()
        _ = try fileStore.storeTXT(from: sourceURL, bookID: id)

        let fileName = sourceURL.deletingPathExtension().lastPathComponent
        let title = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        return ImportedBookInfo(
            id: id,
            title: title.isEmpty ? "未命名书籍" : title,
            relativeFilePath: "\(id.uuidString).txt",
            wordCount: parsed.wordCount,
            chapters: parsed.chapters,
            encoding: parsed.encoding
        )
    }

    func removeTXT(for bookID: UUID) throws {
        try fileStore.removeTXT(for: bookID)
    }
}
