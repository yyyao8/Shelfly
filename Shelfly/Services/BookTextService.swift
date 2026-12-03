import Foundation

struct BookTextService {
    private let fileStore: BookFileStore

    init(booksDirectory: URL? = nil) {
        fileStore = BookFileStore(booksDirectory: booksDirectory)
    }

    func loadChapter(
        relativePath: String,
        chapterOffsets: [Int],
        chapterIndex: Int,
        encoding: TXTTextEncoding
    ) throws -> String {
        guard chapterOffsets.indices.contains(chapterIndex) else { return "" }
        let url = try fileStore.url(forRelativePath: relativePath)
        let start = chapterOffsets[chapterIndex]
        let fileSize = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber
        let end = chapterIndex + 1 < chapterOffsets.count
            ? chapterOffsets[chapterIndex + 1]
            : fileSize?.intValue ?? start
        guard end >= start else { throw CocoaError(.fileReadCorruptFile) }

        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        try handle.seek(toOffset: UInt64(start))
        let data = try handle.read(upToCount: end - start) ?? Data()
        guard let text = String(data: data, encoding: encoding.stringEncoding) else {
            throw TXTImportError.unsupportedEncoding
        }
        return text.replacingOccurrences(of: "\u{FEFF}", with: "")
    }
}
