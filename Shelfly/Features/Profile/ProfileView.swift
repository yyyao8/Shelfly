import SwiftData
import SwiftUI

struct ProfileView: View {
    @Query private var books: [Book]
    @Query private var stats: [ReadingStats]

    private var readDays: Int { stats.filter { $0.durationSeconds > 0 }.count }
    private var readSeconds: Int { stats.reduce(0) { $0 + $1.durationSeconds } }

    var body: some View {
        List {
            Section {
                HStack(spacing: 24) {
                    metric(value: "\(books.count)", label: "藏书")
                    metric(value: "\(readDays)", label: "阅读天数")
                    metric(value: durationLabel(readSeconds), label: "累计阅读")
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }

            Section("书库") {
                NavigationLink { BookManagementView() } label: { Label("藏书管理", systemImage: "books.vertical") }
                NavigationLink { ReadingHistoryView() } label: { Label("阅读历史", systemImage: "clock.arrow.circlepath") }
                NavigationLink { ReadingStatisticsView() } label: { Label("阅读统计", systemImage: "chart.bar") }
            }

            Section("偏好") {
                NavigationLink { ReaderPreferencesView() } label: { Label("阅读设置", systemImage: "textformat") }
            }

            Section("数据") {
                NavigationLink { BackupRestoreView() } label: { Label("本地备份与恢复", systemImage: "externaldrive") }
                Text("所有书籍和阅读数据仅保存在本机。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("我的")
    }

    private func metric(value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.headline.monospacedDigit())
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func durationLabel(_ seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        return hours > 0 ? "\(hours)时\(minutes)分" : "\(minutes)分"
    }
}

private struct BookManagementView: View {
    @Query(sort: \Book.importedAt, order: .reverse) private var books: [Book]
    @Query private var chapters: [Chapter]
    @Query private var progress: [ReadingProgress]
    @Environment(\.modelContext) private var context
    @State private var editingBook: Book?
    @State private var deletingBook: Book?

    var body: some View {
        List {
            ForEach(books) { book in
                HStack {
                    BookCoverThumbnail(book: book)
                    VStack(alignment: .leading) {
                        Text(book.title).font(.headline)
                        Text("\(book.category) · \(book.wordCount) 字")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { editingBook = book } label: { Image(systemName: "pencil") }
                        .buttonStyle(.borderless)
                    Button(role: .destructive) { deletingBook = book } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                }
            }
        }
        .navigationTitle("藏书管理")
        .sheet(item: $editingBook) { EditBookSheet(book: $0) }
        .confirmationDialog("删除书籍？", isPresented: Binding(
            get: { deletingBook != nil },
            set: { if !$0 { deletingBook = nil } }
        ), titleVisibility: .visible) {
            if let book = deletingBook {
                Button("删除书籍和本地文件", role: .destructive) { delete(book); deletingBook = nil }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将删除所选书籍和对应的阅读进度。")
        }
    }

    private func delete(_ book: Book) {
        for chapter in chapters where chapter.bookID == book.id { context.delete(chapter) }
        for item in progress where item.bookID == book.id { context.delete(item) }
        try? FileManager.default.removeItem(at: BookFileStore().fileURL(for: book.id))
        if let cover = book.coverPath { try? FileManager.default.removeItem(at: CoverImageService().absoluteURL(for: cover)) }
        context.delete(book)
        try? context.save()
    }
}

private struct ReadingHistoryView: View {
    @Query private var allBooks: [Book]
    private var books: [Book] { allBooks.filter { $0.lastReadAt != nil }.sorted { ($0.lastReadAt ?? .distantPast) > ($1.lastReadAt ?? .distantPast) } }

    var body: some View {
        List {
            if books.isEmpty {
                ContentUnavailableView("还没有阅读记录", systemImage: "clock", description: Text("打开一本书开始阅读后，记录会显示在这里。"))
            } else {
                ForEach(books) { book in
                    HStack {
                        BookCoverThumbnail(book: book)
                        VStack(alignment: .leading) {
                            Text(book.title)
                            Text(book.lastReadAt?.formatted(date: .abbreviated, time: .shortened) ?? "")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("阅读历史")
    }
}

private struct ReadingStatisticsView: View {
    @Query(sort: \ReadingStats.dayKey, order: .reverse) private var stats: [ReadingStats]
    private var total: Int { stats.reduce(0) { $0 + $1.durationSeconds } }
    private var readDays: Int { stats.filter { $0.durationSeconds > 0 }.count }

    var body: some View {
        List {
            Section("累计") {
                LabeledContent("阅读时长", value: duration(total))
                LabeledContent("阅读天数", value: "\(readDays) 天")
            }
            Section("每日记录") {
                if stats.isEmpty { Text("开始阅读后会记录每日时长。") .foregroundStyle(.secondary) }
                ForEach(stats) { stat in
                    LabeledContent(stat.dayKey, value: duration(stat.durationSeconds))
                }
            }
        }
        .navigationTitle("阅读统计")
    }

    private func duration(_ seconds: Int) -> String {
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        return hours > 0 ? "\(hours) 小时 \(minutes) 分钟" : "\(minutes) 分钟"
    }
}
