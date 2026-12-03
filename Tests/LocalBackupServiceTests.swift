import Foundation
import XCTest
@testable import Shelfly

final class LocalBackupServiceTests: XCTestCase {
    func testWritesAndReadsAValidLocalBackupArchive() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let archive = directory.appendingPathComponent("backup.shelflybackup")
        let staging = directory.appendingPathComponent("staging", isDirectory: true)
        let manifest = LocalBackupManifest(
            version: 1,
            createdAt: .now,
            books: [],
            chapters: [],
            progresses: [],
            stats: [],
            settings: ["reader.theme": "paper"]
        )

        try LocalBackupService().makeBackup(manifest: manifest, to: archive)
        let restored = try LocalBackupService().extractBackup(from: archive, to: staging)

        XCTAssertEqual(restored.version, 1)
        XCTAssertTrue(restored.books.isEmpty)
        XCTAssertEqual(restored.settings["reader.theme"], "paper")
    }
}
