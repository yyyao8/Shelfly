import Foundation
import XCTest
@testable import Shelfly

final class LocalBackupServiceTests: XCTestCase {
    func testWritesAndRestoresTXTAndCoverFiles() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let archive = directory.appendingPathComponent("backup.shelflybackup")
        let staging = directory.appendingPathComponent("staging", isDirectory: true)
        let booksDirectory = directory.appendingPathComponent("Books", isDirectory: true)
        let coversDirectory = directory.appendingPathComponent("Shelfly/Covers", isDirectory: true)
        try FileManager.default.createDirectory(at: booksDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: coversDirectory, withIntermediateDirectories: true)
        let id = UUID()
        let txt = Data("第一章\n本地书籍正文".utf8)
        let cover = Data([0xFF, 0xD8, 0xFF, 0xD9])
        try txt.write(to: booksDirectory.appendingPathComponent("\(id.uuidString).txt"))
        try cover.write(to: coversDirectory.appendingPathComponent("\(id.uuidString).jpg"))
        let book = Book(id: id, title: "本地书", relativeFilePath: "\(id.uuidString).txt", coverPath: "Covers/\(id.uuidString).jpg")
        let manifest = LocalBackupManifest(
            version: 1,
            createdAt: .now,
            books: [BookBackupRecord(book)],
            chapters: [],
            progresses: [],
            stats: [],
            settings: ["reader.theme": "paper"]
        )

        let service = LocalBackupService(booksDirectory: booksDirectory, coversDirectory: coversDirectory)
        try service.makeBackup(manifest: manifest, to: archive)
        let restored = try service.extractBackup(from: archive, to: staging)

        XCTAssertEqual(restored.version, 1)
        XCTAssertEqual(restored.books.map(\.id), [id])
        XCTAssertEqual(restored.settings["reader.theme"], "paper")
        XCTAssertEqual(try Data(contentsOf: staging.appendingPathComponent("Books/\(id.uuidString).txt")), txt)
        XCTAssertEqual(try Data(contentsOf: staging.appendingPathComponent("Covers/\(id.uuidString).jpg")), cover)
    }
}
