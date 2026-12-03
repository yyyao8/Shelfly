import Foundation
import XCTest
@testable import Shelfly

final class BookImportServiceTests: XCTestCase {
    func testImportCopiesTXTAndUsesFilenameAsTitle() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )

        let sourceURL = directory.appendingPathComponent("海边的故事.txt")
        let sourceData = Data("第一章 海边\n潮起潮落".utf8)
        try sourceData.write(to: sourceURL)
        let booksDirectory = directory.appendingPathComponent("Books", isDirectory: true)
        let service = BookImportService(booksDirectory: booksDirectory)

        let imported = try await service.importTXT(from: sourceURL)

        XCTAssertEqual(imported.title, "海边的故事")
        XCTAssertEqual(imported.chapters.count, 1)
        XCTAssertEqual(imported.chapters[0].title, "第一章 海边")
        let storedFile = booksDirectory.appendingPathComponent(imported.relativeFilePath)
        XCTAssertEqual(try Data(contentsOf: storedFile), sourceData)
    }
}

