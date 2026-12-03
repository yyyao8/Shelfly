import Foundation
import XCTest
@testable import Shelfly

final class TXTBookParserTests: XCTestCase {
    func testParsesUTF8ChapterHeadingsAndByteOffsets() throws {
        let content = "序章\n第一章 开始\n你好，世界\nChapter 2: Next\n结束"
        let data = try XCTUnwrap(content.data(using: .utf8))
        let (fileURL, directory) = try makeTXTFile(data)
        defer { try? FileManager.default.removeItem(at: directory) }

        let parsed = try TXTBookParser.parse(fileURL: fileURL)

        XCTAssertEqual(parsed.wordCount, 27)
        XCTAssertEqual(parsed.chapters.map(\.title), ["第一章 开始", "Chapter 2: Next"])
        XCTAssertEqual(parsed.chapters[0].byteOffset, Data("序章\n".utf8).count)
        XCTAssertEqual(
            parsed.chapters[1].byteOffset,
            Data("序章\n第一章 开始\n你好，世界\n".utf8).count
        )
    }

    func testParsesGB18030AndCreatesFallbackChapter() throws {
        let content = "只有正文，没有章节标题"
        let data = try XCTUnwrap(content.data(using: TXTStringEncoding.gb18030))
        let (fileURL, directory) = try makeTXTFile(data)
        defer { try? FileManager.default.removeItem(at: directory) }

        let parsed = try TXTBookParser.parse(fileURL: fileURL)

        XCTAssertEqual(parsed.wordCount, content.count)
        XCTAssertEqual(parsed.chapters.count, 1)
        XCTAssertEqual(parsed.chapters[0].title, "正文")
        XCTAssertEqual(parsed.chapters[0].byteOffset, 0)
    }

    func testFindsGB18030AfterAnASCIIOnlyPrefix() throws {
        let content = "第一章 正文\n潮起潮落"
        let gb18030 = try XCTUnwrap(content.data(using: TXTStringEncoding.gb18030))
        var data = Data(String(repeating: "x", count: 64 * 1024).utf8)
        data.append(0x0A)
        data.append(gb18030)
        let (fileURL, directory) = try makeTXTFile(data)
        defer { try? FileManager.default.removeItem(at: directory) }

        let parsed = try TXTBookParser.parse(fileURL: fileURL)

        let expectedWordCount = 64 * 1024 + content.unicodeScalars.filter {
            !CharacterSet.whitespacesAndNewlines.contains($0)
        }.count
        XCTAssertEqual(parsed.wordCount, expectedWordCount)
        XCTAssertEqual(parsed.chapters.first?.title, "第一章 正文")
        XCTAssertEqual(parsed.chapters.first?.byteOffset, 64 * 1024 + 1)
    }

    func testRejectsEmptyTXT() throws {
        let (fileURL, directory) = try makeTXTFile(Data())
        defer { try? FileManager.default.removeItem(at: directory) }

        XCTAssertThrowsError(try TXTBookParser.parse(fileURL: fileURL)) { error in
            XCTAssertEqual(error as? TXTImportError, .emptyFile)
        }
    }

    func testManualEncodingOverrideIsPersistedForASCIIOnlyFile() throws {
        let (fileURL, directory) = try makeTXTFile(Data("Plain ASCII text".utf8))
        defer { try? FileManager.default.removeItem(at: directory) }

        let parsed = try TXTBookParser.parse(fileURL: fileURL, encodingOverride: .gb18030)

        XCTAssertEqual(parsed.encoding, .gb18030)
        XCTAssertEqual(parsed.wordCount, 14)
    }

    func testRejectsUnsupportedUTF16TextFile() throws {
        let (fileURL, directory) = try makeTXTFile(Data([0xFF, 0xFE, 0x41, 0x00]))
        defer { try? FileManager.default.removeItem(at: directory) }

        XCTAssertThrowsError(try TXTBookParser.parse(fileURL: fileURL)) { error in
            XCTAssertEqual(error as? TXTImportError, .unsupportedEncoding)
        }
    }

    private func makeTXTFile(_ contents: Data) throws -> (URL, URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let fileURL = directory.appendingPathComponent("Test.txt")
        try contents.write(to: fileURL)
        return (fileURL, directory)
    }
}
