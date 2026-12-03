import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct BackupRestoreView: View {
    @Query private var books: [Book]
    @Query private var chapters: [Chapter]
    @Query private var progress: [ReadingProgress]
    @Query private var stats: [ReadingStats]
    @Environment(\.modelContext) private var modelContext
    @State private var backupURL: URL?
    @State private var importURL: URL?
    @State private var showingImporter = false
    @State private var confirmingRestore = false
    @State private var isWorking = false
    @State private var message: String?
    @State private var showMessage = false

    var body: some View {
        List {
            Section("本地备份") {
                Text("备份包含 TXT 原文、封面、书籍信息、章节目录、阅读进度、阅读统计和阅读设置。文件只会保存到你选择的位置。")
                    .font(.footnote).foregroundStyle(.secondary)
                if let backupURL {
                    ShareLink(item: LocalBackupTransfer(url: backupURL)) {
                        Label("保存或分享备份文件", systemImage: "square.and.arrow.up")
                    }
                } else {
                    Button { Task { await createBackup() } } label: {
                        Label("创建备份", systemImage: "archivebox")
                    }
                    .disabled(isWorking)
                }
            }
            Section("恢复") {
                Button { showingImporter = true } label: {
                    Label("从备份恢复", systemImage: "arrow.clockwise.icloud")
                }
                .disabled(isWorking)
                Text("恢复会覆盖本机现有书库。确认后再继续。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if isWorking { Section { ProgressView("正在处理本地数据…") } }
        }
        .navigationTitle("备份与恢复")
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.item], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first {
                importURL = url
                confirmingRestore = true
            } else if case .failure(let error) = result, (error as? CocoaError)?.code != .userCancelled {
                show(error.localizedDescription)
            }
        }
        .confirmationDialog("覆盖当前书库？", isPresented: $confirmingRestore, titleVisibility: .visible) {
            Button("恢复并覆盖当前数据", role: .destructive) { Task { await restoreBackup() } }
            Button("取消", role: .cancel) { importURL = nil }
        } message: {
            Text("恢复将替换当前 TXT、封面、书籍信息、阅读进度和统计。")
        }
        .alert("备份与恢复", isPresented: $showMessage) {
            Button("好", role: .cancel) {}
        } message: { Text(message ?? "") }
    }

    @MainActor
    private func createBackup() async {
        isWorking = true
        defer { isWorking = false }
        let manifest = makeManifest()
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("Shelfly-\(UUID().uuidString).shelflybackup")
        do {
            try await Task.detached(priority: .utility) {
                try LocalBackupService().makeBackup(manifest: manifest, to: destination)
            }.value
            backupURL = destination
        } catch { show(error.localizedDescription) }
    }

    @MainActor
    private func restoreBackup() async {
        guard let importURL else { return }
        isWorking = true
        defer { isWorking = false; self.importURL = nil }
        let service = LocalBackupService()
        let staging = FileManager.default.temporaryDirectory.appendingPathComponent("Shelfly-Restore-\(UUID().uuidString)", isDirectory: true)
        do {
            let manifest = try await Task.detached(priority: .utility) {
                try service.extractBackup(from: importURL, to: staging)
            }.value
            try install(manifest: manifest, from: staging)
            show("恢复完成。书籍和阅读进度已载入。")
            backupURL = nil
        } catch { show(error.localizedDescription) }
        try? FileManager.default.removeItem(at: staging)
    }

    private func makeManifest() -> LocalBackupManifest {
        let defaults = UserDefaults.standard
        let settings = [
            "reader.fontSize": String(defaults.double(forKey: "reader.fontSize") == 0 ? 20 : defaults.double(forKey: "reader.fontSize")),
            "reader.lineSpacing": String(defaults.double(forKey: "reader.lineSpacing") == 0 ? 8 : defaults.double(forKey: "reader.lineSpacing")),
            "reader.theme": defaults.string(forKey: "reader.theme") ?? "paper",
            "reader.pageMode": defaults.string(forKey: "reader.pageMode") ?? "scroll",
            "reader.serifFont": String(defaults.bool(forKey: "reader.serifFont"))
        ]
        return LocalBackupManifest(
            version: 1,
            createdAt: .now,
            books: books.map(BookBackupRecord.init),
            chapters: chapters.map(ChapterBackupRecord.init),
            progresses: progress.map(ProgressBackupRecord.init),
            stats: stats.map(StatsBackupRecord.init),
            settings: settings
        )
    }

    private func install(manifest: LocalBackupManifest, from staging: URL) throws {
        let fileManager = FileManager.default
        let bookStore = BookFileStore()
        let coverService = CoverImageService()
        let bookDestination = bookStore.booksDirectory
        let coverDestination = coverService.absoluteURL(for: "Covers")
        let incomingBooks = staging.appendingPathComponent("Books", isDirectory: true)
        let incomingCovers = staging.appendingPathComponent("Covers", isDirectory: true)
        let previousBooks = staging.appendingPathComponent(".previousBooks", isDirectory: true)
        let previousCovers = staging.appendingPathComponent(".previousCovers", isDirectory: true)
        try fileManager.createDirectory(at: incomingBooks, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: incomingCovers, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: bookDestination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fileManager.createDirectory(at: coverDestination.deletingLastPathComponent(), withIntermediateDirectories: true)

        var movedPreviousBooks = false
        var movedPreviousCovers = false
        var installedBooks = false
        var installedCovers = false
        do {
            if fileManager.fileExists(atPath: bookDestination.path) {
                try fileManager.moveItem(at: bookDestination, to: previousBooks)
                movedPreviousBooks = true
            }
            if fileManager.fileExists(atPath: coverDestination.path) {
                try fileManager.moveItem(at: coverDestination, to: previousCovers)
                movedPreviousCovers = true
            }
            try fileManager.moveItem(at: incomingBooks, to: bookDestination)
            installedBooks = true
            try fileManager.moveItem(at: incomingCovers, to: coverDestination)
            installedCovers = true

            try modelContext.transaction {
                for value in books { modelContext.delete(value) }
                for value in chapters { modelContext.delete(value) }
                for value in progress { modelContext.delete(value) }
                for value in stats { modelContext.delete(value) }
                manifest.books.forEach { modelContext.insert($0.makeBook()) }
                manifest.chapters.forEach { modelContext.insert($0.makeChapter()) }
                manifest.progresses.forEach { modelContext.insert($0.makeProgress()) }
                manifest.stats.forEach { modelContext.insert($0.makeStats()) }
            }
            applySettings(manifest.settings)
        } catch {
            if installedBooks { try? fileManager.removeItem(at: bookDestination) }
            if installedCovers { try? fileManager.removeItem(at: coverDestination) }
            if movedPreviousBooks { try? fileManager.moveItem(at: previousBooks, to: bookDestination) }
            if movedPreviousCovers { try? fileManager.moveItem(at: previousCovers, to: coverDestination) }
            throw error
        }
        try? fileManager.removeItem(at: previousBooks)
        try? fileManager.removeItem(at: previousCovers)
    }

    private func applySettings(_ settings: [String: String]) {
        let defaults = UserDefaults.standard
        if let value = settings["reader.fontSize"].flatMap(Double.init) { defaults.set(value, forKey: "reader.fontSize") }
        if let value = settings["reader.lineSpacing"].flatMap(Double.init) { defaults.set(value, forKey: "reader.lineSpacing") }
        for key in ["reader.theme", "reader.pageMode"] { if let value = settings[key] { defaults.set(value, forKey: key) } }
        if let value = settings["reader.serifFont"] { defaults.set(value == "true", forKey: "reader.serifFont") }
    }

    private func show(_ text: String) {
        message = text
        showMessage = true
    }
}

private struct LocalBackupTransfer: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .data) { backup in
            SentTransferredFile(backup.url)
        }
    }
}
