import Foundation
import SwiftData

enum BookFormat: String, Codable, Sendable {
    case epub
    case txt
}

@Model
final class Book {
    @Attribute(.unique) var id: UUID
    var title: String
    var author: String
    /// 书籍内容所在文件夹名（Documents/Books/<folderName>/content.json）
    var folderName: String
    var formatRaw: String
    @Attribute(.externalStorage) var coverData: Data?
    var addedAt: Date
    var lastOpenedAt: Date?
    var chapterCount: Int
    var totalCharacters: Int
    /// 每章在全书中起始字符偏移，用于计算阅读进度
    var chapterStarts: [Int]
    var currentChapterIndex: Int
    var currentCharacterOffset: Int
    var finished: Bool

    init(
        id: UUID = UUID(),
        title: String,
        author: String,
        folderName: String,
        format: BookFormat,
        coverData: Data? = nil,
        chapterCount: Int,
        totalCharacters: Int,
        chapterStarts: [Int]
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.folderName = folderName
        self.formatRaw = format.rawValue
        self.coverData = coverData
        self.addedAt = .now
        self.lastOpenedAt = nil
        self.chapterCount = chapterCount
        self.totalCharacters = totalCharacters
        self.chapterStarts = chapterStarts
        self.currentChapterIndex = 0
        self.currentCharacterOffset = 0
        self.finished = false
    }

    var format: BookFormat { BookFormat(rawValue: formatRaw) ?? .txt }

    /// 0...1 的全书阅读进度
    var progress: Double {
        guard totalCharacters > 0 else { return 0 }
        let base = chapterStarts.indices.contains(currentChapterIndex) ? chapterStarts[currentChapterIndex] : 0
        return min(1, max(0, Double(base + currentCharacterOffset) / Double(totalCharacters)))
    }
}
