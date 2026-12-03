import SwiftData
import SwiftUI

struct ReaderView: View {
    @Binding var selectedBookID: UUID?
    @Query private var books: [Book]
    @Query private var chapters: [Chapter]
    @Query private var progresses: [ReadingProgress]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("reader.fontSize") private var fontSize = 20.0
    @AppStorage("reader.lineSpacing") private var lineSpacing = 8.0
    @AppStorage("reader.theme") private var themeName = ReaderTheme.paper.rawValue
    @AppStorage("reader.pageMode") private var pageMode = ReaderPageMode.scroll.rawValue

    @State private var currentChapterIndex = 0
    @State private var currentPageIndex = 0
    @State private var chapterText = ""
    @State private var isLoading = false
    @State private var loadError: String?
    @State private var showingDirectory = false
    @State private var showingSettings = false
    @State private var showingControls = true
    @State private var sessionStartedAt: Date?
    @State private var activeBookID: UUID?
    @AppStorage("reader.serifFont") private var serifFont = false

    private var book: Book? { books.first { $0.id == selectedBookID } }
    private var bookChapters: [Chapter] {
        guard let selectedBookID else { return [] }
        return chapters.filter { $0.bookID == selectedBookID }.sorted { $0.index < $1.index }
    }
    private var currentProgress: ReadingProgress? { progresses.first { $0.bookID == selectedBookID } }
    private var pages: [String] { Self.splitIntoPages(chapterText, limit: 1000) }
    private var pageOffsets: [Int] {
        var offsets = [0]
        for page in pages.dropLast() { offsets.append(offsets.last! + page.count) }
        return offsets
    }
    private var theme: ReaderTheme { ReaderTheme(rawValue: themeName) ?? .paper }
    private var mode: ReaderPageMode { ReaderPageMode(rawValue: pageMode) ?? .scroll }

    var body: some View {
        Group {
            if let book {
                reader(for: book)
            } else {
                bookPicker
            }
        }
        .navigationTitle(book?.title ?? "阅读")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showingDirectory) { chapterDirectory }
        .sheet(isPresented: $showingSettings) { ReaderPreferencesView() }
        .task(id: selectedBookID) {
            if sessionStartedAt != nil {
                saveProgress()
                recordSession()
            }
            guard let book else {
                activeBookID = nil
                chapterText = ""
                return
            }
            activeBookID = book.id
            currentChapterIndex = min(currentProgress?.chapterIndex ?? 0, max(0, bookChapters.count - 1))
            currentPageIndex = max(0, (currentProgress?.characterOffset ?? 0) / 1000)
            chapterText = ""
            await loadChapter(for: book)
            if !chapterText.isEmpty {
                sessionStartedAt = .now
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60))
                    guard !Task.isCancelled else { break }
                    if scenePhase == .active {
                        saveProgress()
                        recordSession()
                        sessionStartedAt = .now
                    }
                }
            }
        }
        .task(id: "\(selectedBookID?.uuidString ?? "none")-\(currentChapterIndex)-\(currentPageIndex)") {
            guard selectedBookID != nil, !chapterText.isEmpty else { return }
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            saveProgress()
        }
        .onDisappear {
            saveProgress()
            recordSession()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                saveProgress()
                recordSession()
            } else if selectedBookID != nil, !chapterText.isEmpty {
                sessionStartedAt = .now
            }
        }
    }

    private var bookPicker: some View {
        List {
            if books.isEmpty {
                ContentUnavailableView("还没有可读的书", systemImage: "book", description: Text("先从书架导入 TXT 小说。"))
            } else {
                Section("最近阅读") {
                    ForEach(books) { book in
                        Button { selectedBookID = book.id } label: {
                            HStack {
                                BookCoverThumbnail(book: book)
                                VStack(alignment: .leading) {
                                    Text(book.title).foregroundStyle(.primary)
                                    Text(book.lastReadAt?.formatted(date: .abbreviated, time: .shortened) ?? "尚未阅读")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("阅读")
    }

    private func reader(for book: Book) -> some View {
        VStack(spacing: 0) {
            if showingControls {
                HStack {
                    Button { selectedBookID = nil } label: { Image(systemName: "chevron.left") }
                    Spacer()
                    Text(bookChapters[safe: currentChapterIndex]?.title ?? "正文")
                        .lineLimit(1).font(.subheadline)
                    Spacer()
                    Button { showingDirectory = true } label: { Image(systemName: "list.bullet") }
                    Button { showingSettings = true } label: { Image(systemName: "textformat") }
                }
                .padding(.horizontal, 18).padding(.vertical, 12)
            }

            Group {
                if isLoading {
                    ProgressView("正在打开章节…")
                } else if let loadError {
                    ContentUnavailableView("无法读取此章节", systemImage: "exclamationmark.triangle", description: Text(loadError))
                } else if chapterText.isEmpty {
                    ContentUnavailableView("章节内容为空", systemImage: "text.page")
                } else if mode == .scroll {
                    scrollReader
                } else {
                    pageReader
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if showingControls {
                HStack {
                    Button { movePage(by: -1) } label: { Image(systemName: "chevron.left") }
                        .disabled(currentPageIndex == 0 && currentChapterIndex == 0)
                    Spacer()
                    Text("第 \(currentChapterIndex + 1) 章 · \(max(1, currentPageIndex + 1))/\(max(1, pages.count))")
                        .font(.caption).monospacedDigit()
                    Spacer()
                    Button { movePage(by: 1) } label: { Image(systemName: "chevron.right") }
                        .disabled(currentPageIndex >= pages.count - 1 && currentChapterIndex >= bookChapters.count - 1)
                }
                .padding(.horizontal, 22).padding(.vertical, 12)
            }
        }
        .background(theme.background.ignoresSafeArea())
        .foregroundStyle(theme.foreground)
        .onTapGesture(count: 2) { showingControls.toggle() }
    }

    private var scrollReader: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: lineSpacing + 12) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { index, page in
                        Text(page)
                            .font(readerFont)
                            .lineSpacing(lineSpacing)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(index)
                            .background {
                                GeometryReader { geometry in
                                    Color.clear.preference(
                                        key: ReaderPagePositionKey.self,
                                        value: [index: geometry.frame(in: .named("readerScroll")).minY]
                                    )
                                }
                            }
                    }
                }
                .padding(.horizontal, 24).padding(.vertical, 22)
            }
            .coordinateSpace(name: "readerScroll")
            .onChange(of: chapterText) { _, _ in
                DispatchQueue.main.async { proxy.scrollTo(currentPageIndex, anchor: .top) }
            }
            .onPreferenceChange(ReaderPagePositionKey.self) { positions in
                guard let nearest = positions.min(by: { abs($0.value) < abs($1.value) })?.key else { return }
                currentPageIndex = nearest
            }
        }
    }

    private var pageReader: some View {
        TabView(selection: $currentPageIndex) {
            ForEach(Array(pages.enumerated()), id: \.offset) { index, page in
                Text(page)
                    .font(readerFont)
                    .lineSpacing(lineSpacing)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(24)
                    .tag(index)
                    .contentShape(Rectangle())
                    .onTapGesture { showingControls.toggle() }
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
    }

    private var chapterDirectory: some View {
        NavigationStack {
            List {
                ForEach(bookChapters) { chapter in
                    Button {
                        chapterText = ""
                        currentChapterIndex = chapter.index
                        currentPageIndex = 0
                        showingDirectory = false
                        if let book { Task { await loadChapter(for: book) } }
                    } label: {
                        HStack {
                            Text(chapter.title).foregroundStyle(.primary)
                            Spacer()
                            if chapter.index == currentChapterIndex { Image(systemName: "checkmark").foregroundStyle(.brown) }
                        }
                    }
                }
            }
            .navigationTitle("章节目录")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("完成") { showingDirectory = false } } }
        }
    }

    private var readerFont: Font {
        .system(size: fontSize, weight: .regular, design: serifFont ? .serif : .default)
    }

    @MainActor
    private func loadChapter(for book: Book) async {
        isLoading = true
        loadError = nil
        let offsets = bookChapters.map(\.byteOffset)
        let safeOffsets = offsets.isEmpty ? [0] : offsets
        let index = min(currentChapterIndex, safeOffsets.count - 1)
        let encoding = TXTTextEncoding(rawValue: book.textEncoding) ?? .utf8
        let relativePath = book.relativeFilePath
        let savedOffset = currentProgress?.chapterIndex == index ? currentProgress?.characterOffset ?? 0 : 0
        do {
            let text = try await Task.detached(priority: .userInitiated) {
                try BookTextService().loadChapter(
                    relativePath: relativePath,
                    chapterOffsets: safeOffsets,
                    chapterIndex: index,
                    encoding: encoding
                )
            }.value
            chapterText = text
            if currentPageIndex == Int.max {
                currentPageIndex = max(0, Self.splitIntoPages(text, limit: 1000).count - 1)
            } else {
                currentPageIndex = Self.pageIndex(for: savedOffset, text: text, limit: 1000)
            }
        } catch {
            loadError = error.localizedDescription
        }
        isLoading = false
    }

    private func movePage(by delta: Int) {
        let target = currentPageIndex + delta
        if pages.indices.contains(target) {
            currentPageIndex = target
        } else if delta > 0, currentChapterIndex + 1 < bookChapters.count, let book {
            chapterText = ""
            currentChapterIndex += 1
            currentPageIndex = 0
            Task { await loadChapter(for: book) }
        } else if delta < 0, currentChapterIndex > 0, let book {
            chapterText = ""
            currentChapterIndex -= 1
            currentPageIndex = Int.max
            Task { await loadChapter(for: book) }
        }
    }

    private func saveProgress() {
        guard let activeBookID,
              let book = books.first(where: { $0.id == activeBookID }),
              !chapterText.isEmpty else { return }
        let offset = pageOffsets[safe: currentPageIndex] ?? 0
        if let progress = progresses.first(where: { $0.bookID == book.id }) {
            progress.chapterIndex = currentChapterIndex
            progress.characterOffset = offset
            progress.updatedAt = .now
        } else {
            modelContext.insert(ReadingProgress(bookID: book.id, chapterIndex: currentChapterIndex, characterOffset: offset))
        }
        book.lastReadAt = .now
        try? modelContext.save()
    }

    private func recordSession() {
        guard let start = sessionStartedAt else { return }
        sessionStartedAt = nil
        var cursor = start
        let end = Date.now
        while cursor < end {
            guard let nextDay = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: cursor)) else { break }
            let segmentEnd = min(end, nextDay)
            let seconds = Int(segmentEnd.timeIntervalSince(cursor))
            if seconds > 0 {
                let key = Self.dayKey(for: cursor)
                if let stat = stat(for: key) { stat.durationSeconds += seconds; stat.updatedAt = .now }
                else { modelContext.insert(ReadingStats(dayKey: key, durationSeconds: seconds)) }
            }
            cursor = segmentEnd
        }
        try? modelContext.save()
    }

    @Query private var dailyStats: [ReadingStats]
    private func stat(for key: String) -> ReadingStats? { dailyStats.first { $0.dayKey == key } }

    private static func dayKey(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private static func pageIndex(for offset: Int, text: String, limit: Int) -> Int {
        let pages = splitIntoPages(text, limit: limit)
        var consumed = 0
        for (index, page) in pages.enumerated() {
            if consumed + page.count > offset { return index }
            consumed += page.count
        }
        return max(0, pages.count - 1)
    }

    private static func splitIntoPages(_ text: String, limit: Int) -> [String] {
        guard !text.isEmpty else { return [] }
        var result: [String] = []
        var start = text.startIndex
        while start < text.endIndex {
            let hardEnd = text.index(start, offsetBy: limit, limitedBy: text.endIndex) ?? text.endIndex
            var end = hardEnd
            if hardEnd < text.endIndex,
               let newline = text[start..<hardEnd].lastIndex(of: "\n"), newline > start {
                end = text.index(after: newline)
            }
            result.append(String(text[start..<end]))
            start = end
        }
        return result
    }
}

private struct ReaderPagePositionKey: PreferenceKey {
    static var defaultValue: [Int: CGFloat] = [:]
    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private enum ReaderTheme: String, CaseIterable {
    case paper, green, night
    var title: String {
        switch self { case .paper: "日间"; case .green: "护眼"; case .night: "夜间" }
    }
    var background: Color {
        switch self { case .paper: Color(red: 0.97, green: 0.95, blue: 0.89); case .green: Color(red: 0.88, green: 0.92, blue: 0.82); case .night: Color(red: 0.10, green: 0.11, blue: 0.12) }
    }
    var foreground: Color { self == .night ? .white.opacity(0.9) : Color(red: 0.20, green: 0.19, blue: 0.17) }
}

private enum ReaderPageMode: String, CaseIterable {
    case scroll, page
    var title: String { self == .scroll ? "上下滚动" : "仿真翻页" }
}

struct ReaderPreferencesView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("reader.fontSize") private var fontSize = 20.0
    @AppStorage("reader.lineSpacing") private var lineSpacing = 8.0
    @AppStorage("reader.theme") private var theme = "paper"
    @AppStorage("reader.pageMode") private var pageMode = "scroll"
    @AppStorage("reader.serifFont") private var serifFont = false

    var body: some View {
        NavigationStack {
            Form {
                Section("文字") {
                    HStack { Text("字号"); Slider(value: $fontSize, in: 14...32, step: 1); Text("\(Int(fontSize))") }
                    HStack { Text("行间距"); Slider(value: $lineSpacing, in: 2...18, step: 1); Text("\(Int(lineSpacing))") }
                    Toggle("衬线字体", isOn: $serifFont)
                }
                Section("阅读") {
                    Picker("背景主题", selection: $theme) {
                        Text("日间").tag("paper"); Text("护眼").tag("green"); Text("夜间").tag("night")
                    }
                    Picker("翻页方式", selection: $pageMode) {
                        Text("上下滚动").tag("scroll"); Text("仿真翻页").tag("page")
                    }
                }
            }
            .navigationTitle("阅读设置")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } } }
        }
    }
}

private extension Collection {
    subscript(safe index: Index) -> Element? { indices.contains(index) ? self[index] : nil }
}
