import Foundation
import CoreFoundation

enum TXTStringEncoding {
    static let gb18030 = String.Encoding(
        rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        )
    )
}

enum TXTTextEncoding: String, CaseIterable, Codable, Sendable {
    case utf8
    case gb18030

    var stringEncoding: String.Encoding {
        switch self {
        case .utf8: .utf8
        case .gb18030: TXTStringEncoding.gb18030
        }
    }

    var displayName: String {
        switch self {
        case .utf8: "UTF-8"
        case .gb18030: "GB18030 / GBK"
        }
    }
}

struct TXTChapterIndex: Sendable {
    let index: Int
    let title: String
    let byteOffset: Int
}

struct ParsedTXTBook: Sendable {
    let wordCount: Int
    let chapters: [TXTChapterIndex]
    let encoding: TXTTextEncoding
}

enum TXTBookParser {
    private static let chunkSize = 64 * 1024
    private static let chineseChapterPattern = try! NSRegularExpression(
        pattern: #"^第[0-9０-９〇零一二三四五六七八九十百千万两]+[章节卷回集部篇].*$"#
    )
    private static let englishChapterPattern = try! NSRegularExpression(
        pattern: #"^chapter\s+\d+.*$"#,
        options: [.caseInsensitive]
    )

    static func parse(fileURL: URL, encodingOverride: TXTTextEncoding? = nil) throws -> ParsedTXTBook {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }

        let sample = try handle.read(upToCount: chunkSize) ?? Data()
        if hasUTF16ByteOrderMark(sample), encodingOverride == nil {
            throw TXTImportError.unsupportedEncoding
        }
        var encoding = encodingOverride ?? (try detectEncoding(in: sample))
        try handle.seek(toOffset: 0)

        var pending = Data()
        var byteOffset = 0
        var wordCount = 0
        var chapters: [TXTChapterIndex] = []

        func processLine(_ bytes: Data, offset: Int) throws {
            var content = bytes
            if content.last == 0x0D {
                content.removeLast()
            }
            let hasNonASCII = content.contains { $0 > 0x7F }
            let decodedLine: String
            if let encoding,
               let decoded = String(data: content, encoding: encoding.stringEncoding) {
                decodedLine = decoded
            } else if encodingOverride != nil {
                throw TXTImportError.unsupportedEncoding
            } else if !hasNonASCII,
                      let decoded = String(data: content, encoding: .utf8) {
                decodedLine = decoded
            } else if let detected = try detectEncoding(in: content),
                      let decoded = String(data: content, encoding: detected.stringEncoding) {
                encoding = detected
                decodedLine = decoded
            } else {
                throw TXTImportError.unsupportedEncoding
            }
            var line = decodedLine
            if line.hasPrefix("\u{FEFF}") {
                line.removeFirst()
            }

            wordCount += line.unicodeScalars.reduce(into: 0) { count, scalar in
                if !CharacterSet.whitespacesAndNewlines.contains(scalar), scalar.value != 0xFEFF {
                    count += 1
                }
            }

            let title = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, isChapterTitle(title) else { return }
            chapters.append(
                TXTChapterIndex(index: chapters.count, title: title, byteOffset: offset)
            )
        }

        while let chunk = try handle.read(upToCount: chunkSize), !chunk.isEmpty {
            pending.append(chunk)
            while let newline = pending.firstIndex(of: 0x0A) {
                let consumed = pending.distance(from: pending.startIndex, to: newline) + 1
                let line = Data(pending[..<newline])
                try processLine(line, offset: byteOffset)
                let afterNewline = pending.index(after: newline)
                pending.removeSubrange(pending.startIndex..<afterNewline)
                byteOffset += consumed
            }
        }

        if !pending.isEmpty {
            try processLine(pending, offset: byteOffset)
        }

        guard wordCount > 0 else {
            throw TXTImportError.emptyFile
        }
        if chapters.isEmpty {
            chapters = [TXTChapterIndex(index: 0, title: "正文", byteOffset: 0)]
        }
        return ParsedTXTBook(
            wordCount: wordCount,
            chapters: chapters,
            encoding: encoding ?? .utf8
        )
    }

    private static func detectEncoding(in sample: Data) throws -> TXTTextEncoding? {
        guard sample.contains(where: { $0 > 0x7F }) else {
            return nil
        }
        if canDecode(sample, using: TXTTextEncoding.utf8.stringEncoding) {
            return .utf8
        }
        if canDecode(sample, using: TXTTextEncoding.gb18030.stringEncoding) {
            return .gb18030
        }
        throw TXTImportError.unsupportedEncoding
    }

    private static func canDecode(_ data: Data, using encoding: String.Encoding) -> Bool {
        let maxTrailingBytes = min(4, data.count)
        for trailingBytes in 0...maxTrailingBytes {
            let prefix = data.prefix(data.count - trailingBytes)
            if String(data: Data(prefix), encoding: encoding) != nil {
                return true
            }
        }
        return false
    }

    private static func hasUTF16ByteOrderMark(_ data: Data) -> Bool {
        data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF])
    }

    private static func isChapterTitle(_ title: String) -> Bool {
        let range = NSRange(title.startIndex..<title.endIndex, in: title)
        return chineseChapterPattern.firstMatch(in: title, range: range) != nil
            || englishChapterPattern.firstMatch(in: title, range: range) != nil
    }
}

enum TXTImportError: LocalizedError, Equatable {
    case unsupportedFileType
    case unsupportedEncoding
    case emptyFile

    var errorDescription: String? {
        switch self {
        case .unsupportedFileType:
            "请选择 TXT 文件。"
        case .unsupportedEncoding:
            "无法识别该文件的编码，请将 TXT 保存为 UTF-8 或 GB18030 后重试。"
        case .emptyFile:
            "文件没有可导入的正文内容。"
        }
    }
}
