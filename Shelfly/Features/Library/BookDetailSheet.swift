import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct BookDetailSheet: View {
    let book: Book
    let onRead: () -> Void
    let onDelete: () -> Void
    let onCoverPicked: (URL) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showingEditor = false
    @State private var showingCoverPicker = false
    @State private var showingDeleteConfirmation = false
    @Query private var allProgress: [ReadingProgress]

    private var progress: ReadingProgress? { allProgress.first { $0.bookID == book.id } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                BookCoverThumbnail(book: book, width: 110)
                Text(book.title).font(.title2.bold()).multilineTextAlignment(.center)
                Text(book.author ?? "作者未知").foregroundStyle(.secondary)
                Text("\(book.wordCount) 字 · \(book.chapterCount) 章 · \(book.category)")
                    .font(.subheadline).foregroundStyle(.secondary)
                if let progress, book.chapterCount > 0 {
                    ProgressView(value: Double(progress.chapterIndex + 1), total: Double(book.chapterCount))
                    Text("读到第 \(progress.chapterIndex + 1) / \(book.chapterCount) 章")
                        .font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Button("更换封面", systemImage: "photo") { showingCoverPicker = true }
                        .buttonStyle(.bordered)
                    Button("编辑", systemImage: "pencil") { showingEditor = true }
                        .buttonStyle(.bordered)
                }
                Button { onRead() } label: {
                    Label(progress == nil ? "开始阅读" : "继续阅读", systemImage: "book")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                Button("删除这本书", role: .destructive) { showingDeleteConfirmation = true }
                    .font(.footnote)
                Spacer(minLength: 0)
            }
            .padding(24)
            .navigationTitle("书籍详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } } }
            .sheet(isPresented: $showingEditor) { EditBookSheet(book: book) }
            .fileImporter(isPresented: $showingCoverPicker, allowedContentTypes: [.image], allowsMultipleSelection: false) { result in
                if case .success(let urls) = result, let url = urls.first { onCoverPicked(url) }
            }
            .confirmationDialog("删除书籍？", isPresented: $showingDeleteConfirmation, titleVisibility: .visible) {
                Button("删除书籍和本地 TXT", role: .destructive) { onDelete(); dismiss() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("这会同时删除该书的阅读进度、章节索引和本地 TXT 文件。")
            }
        }
    }
}

struct EditBookSheet: View {
    let book: Book
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var author = ""
    @State private var category = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("书名", text: $title)
                TextField("作者", text: $author)
                TextField("分类", text: $category)
            }
            .navigationTitle("编辑书籍")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        book.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        book.author = author.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : author
                        book.category = category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未分类" : category.trimmingCharacters(in: .whitespacesAndNewlines)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                title = book.title
                author = book.author ?? ""
                category = book.category
            }
        }
    }
}
