import Foundation
import XCTest
@testable import Shelfly

final class BookFileStoreTests: XCTestCase {
    func testStoreTXTInBooksDirectory() throws {
        let testDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: testDirectory) }

        let source = testDirectory.appendingPathComponent("novel.txt")
        let expected = Data("第一章\n故事开始".utf8)
        try FileManager.default.createDirectory(
            at: testDirectory,
            withIntermediateDirectories: true
        )
        try expected.write(to: source)

        let bookID = UUID()
        let store = BookFileStore(
            booksDirectory: testDirectory.appendingPathComponent("Books", isDirectory: true)
        )

        let storedURL = try store.storeTXT(from: source, bookID: bookID)

        XCTAssertEqual(storedURL, store.fileURL(for: bookID))
        XCTAssertEqual(try Data(contentsOf: storedURL), expected)
    }

    func testRemoveTXTDeletesOnlyStoredBook() throws {
        let booksDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: booksDirectory) }
        try FileManager.default.createDirectory(
            at: booksDirectory,
            withIntermediateDirectories: true
        )

        let bookID = UUID()
        let storedFile = booksDirectory.appendingPathComponent("\(bookID.uuidString).txt")
        try Data("book".utf8).write(to: storedFile)
        let store = BookFileStore(booksDirectory: booksDirectory)

        try store.removeTXT(for: bookID)

        XCTAssertFalse(FileManager.default.fileExists(atPath: storedFile.path))
    }
}

