import Foundation

struct BookBackupRecord: Codable, Sendable {
    let id: UUID
    let title: String
    let author: String?
    let relativeFilePath: String
    let coverPath: String?
    let wordCount: Int
    let chapterCount: Int
    let importedAt: Date
    let lastReadAt: Date?
    let category: String
    let sortOrder: Int
    let textEncoding: String

    init(_ book: Book) {
        id = book.id; title = book.title; author = book.author
        relativeFilePath = book.relativeFilePath; coverPath = book.coverPath
        wordCount = book.wordCount; chapterCount = book.chapterCount
        importedAt = book.importedAt; lastReadAt = book.lastReadAt
        category = book.category; sortOrder = book.sortOrder; textEncoding = book.textEncoding
    }

    func makeBook() -> Book {
        Book(id: id, title: title, author: author, relativeFilePath: relativeFilePath,
             coverPath: coverPath, wordCount: wordCount, chapterCount: chapterCount,
             importedAt: importedAt, lastReadAt: lastReadAt, category: category,
             sortOrder: sortOrder, textEncoding: textEncoding)
    }
}

struct ChapterBackupRecord: Codable, Sendable {
    let id: UUID
    let bookID: UUID
    let index: Int
    let title: String
    let byteOffset: Int
    init(_ value: Chapter) { id = value.id; bookID = value.bookID; index = value.index; title = value.title; byteOffset = value.byteOffset }
    func makeChapter() -> Chapter { Chapter(id: id, bookID: bookID, index: index, title: title, byteOffset: byteOffset) }
}

struct ProgressBackupRecord: Codable, Sendable {
    let bookID: UUID
    let chapterIndex: Int
    let characterOffset: Int
    let updatedAt: Date
    init(_ value: ReadingProgress) { bookID = value.bookID; chapterIndex = value.chapterIndex; characterOffset = value.characterOffset; updatedAt = value.updatedAt }
    func makeProgress() -> ReadingProgress { ReadingProgress(bookID: bookID, chapterIndex: chapterIndex, characterOffset: characterOffset, updatedAt: updatedAt) }
}

struct StatsBackupRecord: Codable, Sendable {
    let dayKey: String
    let durationSeconds: Int
    let updatedAt: Date
    init(_ value: ReadingStats) { dayKey = value.dayKey; durationSeconds = value.durationSeconds; updatedAt = value.updatedAt }
    func makeStats() -> ReadingStats { ReadingStats(dayKey: dayKey, durationSeconds: durationSeconds, updatedAt: updatedAt) }
}

struct LocalBackupManifest: Codable, Sendable {
    let version: Int
    let createdAt: Date
    let books: [BookBackupRecord]
    let chapters: [ChapterBackupRecord]
    let progresses: [ProgressBackupRecord]
    let stats: [StatsBackupRecord]
    let settings: [String: String]
}

enum LocalBackupError: LocalizedError {
    case invalidArchive
    case unsupportedVersion
    case unsafePath
    case missingBookFile(String)
    case missingCover(String)

    var errorDescription: String? {
        switch self {
        case .invalidArchive: "备份文件格式无效或已损坏。"
        case .unsupportedVersion: "该备份版本不受当前 Shelfly 支持。"
        case .unsafePath: "备份中包含不安全的文件路径，已停止恢复。"
        case .missingBookFile(let name): "备份缺少书籍文件：\(name)"
        case .missingCover(let name): "备份缺少封面文件：\(name)"
        }
    }
}

struct LocalBackupService {
    private let fileManager: FileManager
    private let booksDirectory: URL?
    private let coversDirectory: URL?

    init(
        booksDirectory: URL? = nil,
        coversDirectory: URL? = nil,
        fileManager: FileManager = .default
    ) {
        self.booksDirectory = booksDirectory
        self.coversDirectory = coversDirectory
        self.fileManager = fileManager
    }

    func makeBackup(manifest: LocalBackupManifest, to destination: URL) throws {
        let access = destination.startAccessingSecurityScopedResource()
        defer { if access { destination.stopAccessingSecurityScopedResource() } }
        fileManager.createFile(atPath: destination.path, contents: nil)
        let output = try FileHandle(forWritingTo: destination)
        defer { try? output.close() }
        let manifestData = try JSONEncoder().encode(manifest)
        try writeEntry(name: "manifest.json", data: manifestData, to: output)

        let bookStore = BookFileStore(booksDirectory: booksDirectory, fileManager: fileManager)
        let coverStore = CoverImageService(root: coversDirectory)
        for book in manifest.books {
            try Self.validateFilename(book.relativeFilePath)
            let bookURL = try bookStore.url(forRelativePath: book.relativeFilePath)
            guard fileManager.fileExists(atPath: bookURL.path) else {
                throw LocalBackupError.missingBookFile(book.title)
            }
            try writeEntry(name: "Books/\(book.relativeFilePath)", fileURL: bookURL, to: output)
            if let coverPath = book.coverPath {
                guard coverPath.hasPrefix("Covers/") else { throw LocalBackupError.unsafePath }
                let filename = String(coverPath.dropFirst("Covers/".count))
                try Self.validateFilename(filename)
                let coverURL = coverStore.absoluteURL(for: coverPath)
                guard fileManager.fileExists(atPath: coverURL.path) else { throw LocalBackupError.missingCover(book.title) }
                try writeEntry(name: coverPath, fileURL: coverURL, to: output)
            }
        }
        try output.write(contentsOf: Data(repeating: 0, count: 1024))
    }

    func extractBackup(from archiveURL: URL, to stagingDirectory: URL) throws -> LocalBackupManifest {
        let access = archiveURL.startAccessingSecurityScopedResource()
        defer { if access { archiveURL.stopAccessingSecurityScopedResource() } }
        try fileManager.createDirectory(at: stagingDirectory, withIntermediateDirectories: true)
        let input = try FileHandle(forReadingFrom: archiveURL)
        defer { try? input.close() }
        var foundManifest: LocalBackupManifest?
        var seenNames = Set<String>()

        while let header = try readExactly(512, from: input) {
            if header.allSatisfy({ $0 == 0 }) { break }
            guard header.count == 512, Self.hasValidChecksum(header) else { throw LocalBackupError.invalidArchive }
            let name = Self.nullTerminatedString(header, range: 0..<100)
            let size = Self.parseOctal(header, range: 124..<136)
            guard size >= 0, seenNames.insert(name).inserted else { throw LocalBackupError.invalidArchive }
            let allowed = name == "manifest.json" || name.hasPrefix("Books/") || name.hasPrefix("Covers/")
            guard allowed, !name.hasPrefix("/"), !name.split(separator: "/").contains("..") else {
                throw LocalBackupError.unsafePath
            }
            if name.hasPrefix("Books/") { try Self.validateFilename(String(name.dropFirst("Books/".count))) }
            if name.hasPrefix("Covers/") { try Self.validateFilename(String(name.dropFirst("Covers/".count))) }
            if name == "manifest.json", size > 16 * 1024 * 1024 { throw LocalBackupError.invalidArchive }
            let destination = stagingDirectory.appendingPathComponent(name)
            try fileManager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            fileManager.createFile(atPath: destination.path, contents: nil)
            let output = try FileHandle(forWritingTo: destination)
            do {
                try copyExactly(size, from: input, to: output)
                try output.close()
            } catch {
                try? output.close()
                throw error
            }
            let padding = (512 - (size % 512)) % 512
            if padding > 0 {
                guard let paddingData = try readExactly(padding, from: input), paddingData.count == padding else {
                    throw LocalBackupError.invalidArchive
                }
            }

            if name == "manifest.json" {
                let data = try Data(contentsOf: destination)
                foundManifest = try JSONDecoder().decode(LocalBackupManifest.self, from: data)
            }
        }

        guard let manifest = foundManifest else { throw LocalBackupError.invalidArchive }
        guard manifest.version == 1 else { throw LocalBackupError.unsupportedVersion }
        let bookIDs = Set(manifest.books.map(\.id))
        guard bookIDs.count == manifest.books.count,
              manifest.chapters.allSatisfy({ bookIDs.contains($0.bookID) && $0.index >= 0 && $0.byteOffset >= 0 }),
              manifest.progresses.allSatisfy({ bookIDs.contains($0.bookID) && $0.chapterIndex >= 0 && $0.characterOffset >= 0 }) else {
            throw LocalBackupError.invalidArchive
        }
        for book in manifest.books {
            try Self.validateFilename(book.relativeFilePath)
            let path = stagingDirectory.appendingPathComponent("Books/\(book.relativeFilePath)")
            guard fileManager.fileExists(atPath: path.path) else { throw LocalBackupError.missingBookFile(book.title) }
            if let cover = book.coverPath {
                guard cover.hasPrefix("Covers/"), !cover.split(separator: "/").contains("..") else { throw LocalBackupError.unsafePath }
                let coverURL = stagingDirectory.appendingPathComponent(cover)
                guard fileManager.fileExists(atPath: coverURL.path) else { throw LocalBackupError.missingCover(book.title) }
            }
        }
        return manifest
    }

    private func writeEntry(name: String, data: Data, to output: FileHandle) throws {
        try output.write(contentsOf: Self.makeHeader(name: name, size: data.count))
        try output.write(contentsOf: data)
        let padding = (512 - (data.count % 512)) % 512
        if padding > 0 { try output.write(contentsOf: Data(repeating: 0, count: padding)) }
    }

    private func writeEntry(name: String, fileURL: URL, to output: FileHandle) throws {
        let attributes = try fileManager.attributesOfItem(atPath: fileURL.path)
        let size = (attributes[.size] as? NSNumber)?.intValue ?? 0
        try output.write(contentsOf: Self.makeHeader(name: name, size: size))
        let input = try FileHandle(forReadingFrom: fileURL)
        defer { try? input.close() }
        var remaining = size
        while remaining > 0 {
            let chunk = try input.read(upToCount: min(64 * 1024, remaining)) ?? Data()
            guard !chunk.isEmpty else { throw LocalBackupError.invalidArchive }
            try output.write(contentsOf: chunk)
            remaining -= chunk.count
        }
        let padding = (512 - (size % 512)) % 512
        if padding > 0 { try output.write(contentsOf: Data(repeating: 0, count: padding)) }
    }

    private func copyExactly(_ count: Int, from input: FileHandle, to output: FileHandle) throws {
        var remaining = count
        while remaining > 0 {
            let chunk = try input.read(upToCount: min(64 * 1024, remaining)) ?? Data()
            guard !chunk.isEmpty else { throw LocalBackupError.invalidArchive }
            try output.write(contentsOf: chunk)
            remaining -= chunk.count
        }
    }

    private func readExactly(_ count: Int, from input: FileHandle) throws -> Data? {
        var data = Data()
        while data.count < count {
            let chunk = try input.read(upToCount: count - data.count) ?? Data()
            if chunk.isEmpty { return data.isEmpty ? nil : data }
            data.append(chunk)
        }
        return data
    }

    private static func validateFilename(_ filename: String) throws {
        guard !filename.isEmpty, filename == URL(fileURLWithPath: filename).lastPathComponent,
              !filename.contains(".."), !filename.contains(":"), !filename.contains("\\") else {
            throw LocalBackupError.unsafePath
        }
    }

    private static func makeHeader(name: String, size: Int) -> Data {
        var header = Data(repeating: 0, count: 512)
        put(name, into: &header, range: 0..<100)
        put(octal(0o600, width: 8), into: &header, range: 100..<108)
        put(octal(0, width: 8), into: &header, range: 108..<116)
        put(octal(0, width: 8), into: &header, range: 116..<124)
        put(octal(size, width: 12), into: &header, range: 124..<136)
        put(octal(Int(Date.now.timeIntervalSince1970), width: 12), into: &header, range: 136..<148)
        put(String(repeating: " ", count: 8), into: &header, range: 148..<156)
        header[156] = 48
        put("ustar\0", into: &header, range: 257..<263)
        put("00", into: &header, range: 263..<265)
        let checksum = header.reduce(0) { $0 + Int($1) }
        put(String(format: "%06o\0 ", checksum), into: &header, range: 148..<156)
        return header
    }

    private static func put(_ text: String, into data: inout Data, range: Range<Int>) {
        let bytes = Array(text.utf8.prefix(range.count))
        for (index, byte) in bytes.enumerated() { data[range.lowerBound + index] = byte }
    }

    private static func octal(_ value: Int, width: Int) -> String {
        let digits = String(max(0, value), radix: 8)
        return String(repeating: "0", count: max(0, width - digits.count - 1)) + digits + "\0"
    }

    private static func nullTerminatedString(_ data: Data, range: Range<Int>) -> String {
        let bytes = data[range].prefix { $0 != 0 }
        return String(decoding: bytes, as: UTF8.self)
    }

    private static func parseOctal(_ data: Data, range: Range<Int>) -> Int {
        let text = String(decoding: data[range].prefix { $0 != 0 && $0 != 32 }, as: UTF8.self)
            .trimmingCharacters(in: .whitespaces)
        return Int(text, radix: 8) ?? -1
    }

    private static func hasValidChecksum(_ header: Data) -> Bool {
        let expected = parseOctal(header, range: 148..<156)
        guard expected >= 0 else { return false }
        var checksum = 0
        for index in header.indices {
            checksum += (148..<156).contains(index) ? 32 : Int(header[index])
        }
        return checksum == expected
    }
}
