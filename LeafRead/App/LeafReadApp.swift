import SwiftUI
import SwiftData

@main
struct LeafReadApp: App {
    private let container: ModelContainer

    init() {
        let schema = Schema([Book.self, Bookmark.self, Highlight.self, ReadingSession.self])
        let configuration = ModelConfiguration("LeafRead", schema: schema)
        do {
            container = try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("无法初始化本地数据库: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}
