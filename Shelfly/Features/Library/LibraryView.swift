import SwiftData
import SwiftUI

struct LibraryView: View {
    @Query(sort: \Book.importedAt, order: .reverse) private var books: [Book]

    var body: some View {
        Group {
            if books.isEmpty {
                ContentUnavailableView(
                    "书架还是空的",
                    systemImage: "books.vertical",
                    description: Text("导入 TXT 小说后，你的藏书会显示在这里。")
                )
            } else {
                List(books) { book in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(book.title)
                            .font(.headline)
                        Text(book.author ?? "作者未知")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("Shelfly")
    }
}

