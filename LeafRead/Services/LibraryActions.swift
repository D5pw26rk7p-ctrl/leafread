import Foundation
import SwiftData

@MainActor
enum LibraryActions {
    /// 删除书籍及其划线、书签、阅读记录与本地正文/图片文件。
    static func delete(_ book: Book, context: ModelContext) {
        let bookID = book.id
        let folder = book.folderName

        if let highlights = try? context.fetch(FetchDescriptor<Highlight>(predicate: #Predicate { $0.bookID == bookID })) {
            highlights.forEach { context.delete($0) }
        }
        if let bookmarks = try? context.fetch(FetchDescriptor<Bookmark>(predicate: #Predicate { $0.bookID == bookID })) {
            bookmarks.forEach { context.delete($0) }
        }
        if let sessions = try? context.fetch(FetchDescriptor<ReadingSession>(predicate: #Predicate { $0.bookID == bookID })) {
            sessions.forEach { context.delete($0) }
        }
        context.delete(book)
        try? context.save()
        BookContentStore.shared.delete(folderName: folder)
    }
}
