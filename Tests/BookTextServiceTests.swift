import Foundation
import XCTest
@testable import Shelfly

final class BookTextServiceTests: XCTestCase {
    func testLoadsOnlyTheRequestedChapterByteRange() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let contents = "第一章\n第一段正文\n第二章\n第二段正文"
        let data = Data(contents.utf8)
        try data.write(to: directory.appendingPathComponent("book.txt"))
        let secondChapterOffset = Data("第一章\n第一段正文\n".utf8).count

        let text = try BookTextService(booksDirectory: directory).loadChapter(
            relativePath: "book.txt",
            chapterOffsets: [0, secondChapterOffset],
            chapterIndex: 1,
            encoding: .utf8
        )

        XCTAssertEqual(text, "第二章\n第二段正文")
    }
}
