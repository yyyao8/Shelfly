import SwiftUI

struct RootTabView: View {
    @State private var selectedTab = 0
    @State private var selectedBookID: UUID?

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                LibraryView(selectedBookID: $selectedBookID, selectedTab: $selectedTab)
            }
            .tabItem { Label("书架", systemImage: "books.vertical") }
            .tag(0)

            NavigationStack {
                ReaderView(selectedBookID: $selectedBookID)
            }
            .tabItem { Label("阅读", systemImage: "book") }
            .tag(1)

            NavigationStack {
                ProfileView()
            }
            .tabItem { Label("我的", systemImage: "person.crop.circle") }
            .tag(2)
        }
        .tint(.brown)
    }
}
