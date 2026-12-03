import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct LibraryView: View {
    @Query(sort: \Book.importedAt, order: .reverse) private var books: [Book]
    @Environment(\.modelContext) private var modelContext
    @State private var importService = BookImportService()
    @State private var isShowingImporter = false
    @State private var isImporting = false
    @State private var importErrorMessage: String?
    @State private var isShowingImportError = false

    var body: some View {
        Group {
            if books.isEmpty {
                ContentUnavailableView {
                    Label("书架还是空的", systemImage: "books.vertical")
                } description: {
                    Text("导入 TXT 小说后，你的藏书会显示在这里。")
                } actions: {
                    Button {
                        isShowingImporter = true
                    } label: {
                        Label("导入 TXT", systemImage: "plus")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isImporting)
                }
            } else {
                List(books) { book in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(book.title)
                            .font(.headline)
                        Text(book.author ?? "作者未知")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("\(book.wordCount) 字 · \(book.chapterCount) 章")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("Shelfly")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isShowingImporter = true
                } label: {
                    Label("导入 TXT", systemImage: "plus")
                }
                .disabled(isImporting)
            }
        }
        .fileImporter(
            isPresented: $isShowingImporter,
            allowedContentTypes: [.plainText],
            allowsMultipleSelection: false,
            onCompletion: handleFileSelection
        )
        .alert("导入失败", isPresented: $isShowingImportError) {
            Button("好", role: .cancel) {}
        } message: {
            Text(importErrorMessage ?? "请重试。")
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
            Task {
                await importBook(from: url)
            }
        case .failure(let error):
            if (error as? CocoaError)?.code == .userCancelled {
                return
            }
            showImportError(error.localizedDescription)
        }
    }

    @MainActor
    private func importBook(from url: URL) async {
        isImporting = true
        defer { isImporting = false }

        var importedBookID: UUID?
        do {
            let imported = try await importService.importTXT(from: url)
            importedBookID = imported.id

            let book = Book(
                id: imported.id,
                title: imported.title,
                relativeFilePath: imported.relativeFilePath,
                wordCount: imported.wordCount,
                chapterCount: imported.chapters.count
            )
            let importContext = ModelContext(modelContext.container)
            try importContext.transaction {
                importContext.insert(book)
                for chapterIndex in imported.chapters {
                    importContext.insert(
                        Chapter(
                            bookID: imported.id,
                            index: chapterIndex.index,
                            title: chapterIndex.title,
                            byteOffset: chapterIndex.byteOffset
                        )
                    )
                }
            }
        } catch {
            if let importedBookID {
                try? await importService.removeTXT(for: importedBookID)
            }
            showImportError(error.localizedDescription)
        }
    }

    private func showImportError(_ message: String) {
        importErrorMessage = message
        isShowingImportError = true
    }
}

