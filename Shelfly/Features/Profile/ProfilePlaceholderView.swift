import SwiftUI

struct ProfilePlaceholderView: View {
    var body: some View {
        List {
            Section("书库") {
                Label("藏书管理", systemImage: "books.vertical")
                Label("阅读历史", systemImage: "clock.arrow.circlepath")
                Label("阅读统计", systemImage: "chart.bar")
            }

            Section("数据") {
                Label("备份与恢复", systemImage: "externaldrive")
            }
        }
        .navigationTitle("我的")
    }
}

