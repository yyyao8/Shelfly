import Foundation

struct BookFileStore {
    let booksDirectory: URL
    private let fileManager: FileManager

    init(
        booksDirectory: URL? = nil,
        fileManager: FileManager = .default
    ) {
        self.fileManager = fileManager
        self.booksDirectory = booksDirectory
            ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Books", isDirectory: true)
    }

    func storeTXT(from sourceURL: URL, bookID: UUID) throws -> URL {
        try fileManager.createDirectory(
            at: booksDirectory,
            withIntermediateDirectories: true
        )

        let destination = fileURL(for: bookID)
        let temporary = booksDirectory.appendingPathComponent(".\(bookID.uuidString).importing")

        do {
            try fileManager.copyItem(at: sourceURL, to: temporary)
            try fileManager.moveItem(at: temporary, to: destination)
            return destination
        } catch {
            try? fileManager.removeItem(at: temporary)
            throw error
        }
    }

    func fileURL(for bookID: UUID) -> URL {
        booksDirectory.appendingPathComponent("\(bookID.uuidString).txt")
    }

    func removeTXT(for bookID: UUID) throws {
        let url = fileURL(for: bookID)
        guard fileManager.fileExists(atPath: url.path) else { return }
        try fileManager.removeItem(at: url)
    }
}

