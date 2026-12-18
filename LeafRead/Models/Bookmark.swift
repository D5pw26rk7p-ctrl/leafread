import Foundation
import SwiftData

/// 书签 / 页内笔记：记录到章节内的字符偏移，字号变化后仍能定位。
@Model
final class Bookmark {
    @Attribute(.unique) var id: UUID
    var bookID: UUID
    var chapterIndex: Int
    var characterOffset: Int
    /// 当前页开头的一段原文摘录
    var snippet: String
    var note: String
    var createdAt: Date

    init(
        id: UUID = UUID(),
        bookID: UUID,
        chapterIndex: Int,
        characterOffset: Int,
        snippet: String,
        note: String = ""
    ) {
        self.id = id
        self.bookID = bookID
        self.chapterIndex = chapterIndex
        self.characterOffset = characterOffset
        self.snippet = snippet
        self.note = note
        self.createdAt = .now
    }
}
