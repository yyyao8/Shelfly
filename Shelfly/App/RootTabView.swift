import SwiftUI

struct RootTabView: View {
    var body: some View {
        TabView {
            NavigationStack {
                LibraryView()
            }
            .tabItem {
                Label("书架", systemImage: "books.vertical")
            }

            NavigationStack {
                ReaderPlaceholderView()
            }
            .tabItem {
                Label("阅读", systemImage: "book")
            }

            NavigationStack {
                ProfilePlaceholderView()
            }
            .tabItem {
                Label("我的", systemImage: "person.crop.circle")
            }
        }
        .tint(.brown)
    }
}

