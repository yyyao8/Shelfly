import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @Query(sort: \Book.importedAt, order: .reverse) private var books: [Book]
    @Query private var chapters: [Chapter]
    @Query private var progresses: [ReadingProgress]
    @Environment(\.modelContext) private var modelContext
    @State private var importService = BookImportService()
    @State private var isShowingImporter = false
    @State private var isImporting = false
    @State private var importErrorMessage: String?
    @State private var isShowingImportError = false
    @State private var failedEncodingURL: URL?
    @State private var isShowingEncodingChoice = false
    @State private var searchText = ""
    @State private var selectedCategory = "全部"
    @State private var sortOrder: LibrarySortOrder = .recentlyAdded
    @State private var selectedBook: Book?

    var selectedBookID: Binding<UUID?>
    var selectedTab: Binding<Int>

    private var categories: [String] { ["全部"] + Array(Set(books.map(\.category))).sorted() }
    private var visibleBooks: [Book] {
        let filtered = books.filter { book in
            (selectedCategory == "全部" || book.category == selectedCategory)
                && (searchText.isEmpty || book.title.localizedCaseInsensitiveContains(searchText))
        }
        switch sortOrder {
        case .recentlyAdded: return filtered.sorted { $0.importedAt > $1.importedAt }
        case .recentlyRead: return filtered.sorted { ($0.lastReadAt ?? .distantPast) > ($1.lastReadAt ?? .distantPast) }
        case .title: return filtered.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        }
    }

    var body: some View {
        Group {
            if books.isEmpty {
                ContentUnavailableView {
                    Label("书架还是空的", systemImage: "books.vertical")
                } description: {
                    Text("导入 TXT 小说后，你的藏书会显示在这里。")
                } actions: {
                    Button { isShowingImporter = true } label: {
                        Label("导入 TXT", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isImporting)
                }
            } else {
                VStack(spacing: 0) {
                    ShelfSceneView(books: visibleBooks) { bookID in
                        selectedBook = books.first { $0.id == bookID }
                    }
                    .frame(height: 245)

                    HStack {
                        Picker("分类", selection: $selectedCategory) {
                            ForEach(categories, id: \.self) { Text($0).tag($0) }
                        }
                        .pickerStyle(.menu)
                        Spacer()
                        Menu {
                            ForEach(LibrarySortOrder.allCases, id: \.self) { order in
                                Button(order.title) { sortOrder = order }
                            }
                        } label: {
                            Label(sortOrder.title, systemImage: "arrow.up.arrow.down")
                        }
                    }
                    .padding(.horizontal)

                    List(visibleBooks) { book in
                        Button { selectedBook = book } label: {
                            HStack(spacing: 12) {
                                BookCoverThumbnail(book: book)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(book.title).font(.headline).foregroundStyle(.primary)
                                    Text(book.author ?? "作者未知").font(.subheadline).foregroundStyle(.secondary)
                                    Text("\(book.wordCount) 字 · \(book.chapterCount) 章 · \(book.category)")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }
                        }
                        .swipeActions {
                            Button("删除", systemImage: "trash", role: .destructive) { deleteBook(book) }
                        }
                    }
                    .listStyle(.plain)
                }
            }
        }
        .navigationTitle("Shelfly")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { isShowingImporter = true } label: { Label("导入 TXT", systemImage: "plus") }
                    .disabled(isImporting)
            }
        }
        .searchable(text: $searchText, prompt: "搜索书名")
        .fileImporter(isPresented: $isShowingImporter, allowedContentTypes: [.plainText], allowsMultipleSelection: false, onCompletion: handleFileSelection)
        .confirmationDialog("选择 TXT 编码", isPresented: $isShowingEncodingChoice) {
            Button("按 UTF-8 导入") { retryImport(using: .utf8) }
            Button("按 GB18030 / GBK 导入") { retryImport(using: .gb18030) }
            Button("取消", role: .cancel) { failedEncodingURL = nil }
        } message: {
            Text("自动识别失败时，可手动指定编码重新解析。")
        }
        .alert("导入失败", isPresented: $isShowingImportError) {
            Button("好", role: .cancel) {}
        } message: {
            Text(importErrorMessage ?? "请重试。")
        }
        .sheet(item: $selectedBook) { book in
            BookDetailSheet(
                book: book,
                onRead: {
                    selectedBookID.wrappedValue = book.id
                    selectedTab.wrappedValue = 1
                    selectedBook = nil
                },
                onDelete: { deleteBook(book) },
                onCoverPicked: { url in
                    do {
                        let previousPath = book.coverPath
                        book.coverPath = try CoverImageService().replaceCover(from: url, bookID: book.id)
                        if let previousPath, previousPath != book.coverPath {
                            try? FileManager.default.removeItem(at: CoverImageService().absoluteURL(for: previousPath))
                        }
                    }
                    catch { showImportError(error.localizedDescription) }
                }
            )
            .presentationDetents([.medium, .large])
        }
        .overlay {
            if isImporting {
                ProgressView("正在导入…")
                    .padding()
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private func handleFileSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            Task { await importBook(from: url) }
        case .failure(let error):
            if (error as? CocoaError)?.code == .userCancelled { return }
            showImportError(error.localizedDescription)
        }
    }

    @MainActor
    private func importBook(from url: URL, encodingOverride: TXTTextEncoding? = nil) async {
        isImporting = true
        defer { isImporting = false }
        var importedBookID: UUID?
        var coverPath: String?
        do {
            let imported = try await importService.importTXT(from: url, encodingOverride: encodingOverride)
            importedBookID = imported.id
            let book = Book(
                id: imported.id,
                title: imported.title,
                relativeFilePath: imported.relativeFilePath,
                wordCount: imported.wordCount,
                chapterCount: imported.chapters.count,
                textEncoding: imported.encoding.rawValue
            )
            coverPath = try CoverImageService().makeCover(title: imported.title, bookID: imported.id)
            book.coverPath = coverPath
            let importContext = ModelContext(modelContext.container)
            try importContext.transaction {
                importContext.insert(book)
                for chapter in imported.chapters {
                    importContext.insert(Chapter(bookID: imported.id, index: chapter.index, title: chapter.title, byteOffset: chapter.byteOffset))
                }
            }
        } catch {
            if let error = error as? TXTImportError, error == .unsupportedEncoding, encodingOverride == nil {
                failedEncodingURL = url
                isShowingEncodingChoice = true
                return
            }
            if let importedBookID { try? await importService.removeTXT(for: importedBookID) }
            if let coverPath { try? FileManager.default.removeItem(at: CoverImageService().absoluteURL(for: coverPath)) }
            showImportError(error.localizedDescription)
        }
    }

    private func retryImport(using encoding: TXTTextEncoding) {
        guard let url = failedEncodingURL else { return }
        failedEncodingURL = nil
        Task { await importBook(from: url, encodingOverride: encoding) }
    }

    private func deleteBook(_ book: Book) {
        if selectedBook?.id == book.id { selectedBook = nil }
        for chapter in chapters where chapter.bookID == book.id { modelContext.delete(chapter) }
        for progress in progresses where progress.bookID == book.id { modelContext.delete(progress) }
        try? FileManager.default.removeItem(at: BookFileStore().fileURL(for: book.id))
        if let coverPath = book.coverPath {
            try? FileManager.default.removeItem(at: CoverImageService().absoluteURL(for: coverPath))
        }
        modelContext.delete(book)
        try? modelContext.save()
    }

    private func showImportError(_ message: String) {
        importErrorMessage = message
        isShowingImportError = true
    }
}

private enum LibrarySortOrder: CaseIterable {
    case recentlyAdded, recentlyRead, title
    var title: String {
        switch self {
        case .recentlyAdded: "最近导入"
        case .recentlyRead: "最近阅读"
        case .title: "书名"
        }
    }
}
