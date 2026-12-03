import SwiftUI

struct ReaderPlaceholderView: View {
    var body: some View {
        ContentUnavailableView(
            "阅读器",
            systemImage: "book",
            description: Text("从书架打开一本书后，就可以在这里继续阅读。")
        )
        .navigationTitle("阅读")
    }
}

