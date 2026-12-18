import Foundation
import SwiftData
import UIKit

enum HighlightColor: String, CaseIterable, Codable, Identifiable {
    case amber, green, blue, pink

    var id: String { rawValue }

    var name: String {
        switch self {
        case .amber: return "暖黄"
        case .green: return "青绿"
        case .blue: return "雾蓝"
        case .pink: return "藕粉"
        }
    }

    var uiColor: UIColor {
        switch self {
        case .amber: return UIColor(red: 0.95, green: 0.72, blue: 0.22, alpha: 1)
        case .green: return UIColor(red: 0.42, green: 0.72, blue: 0.52, alpha: 1)
        case .blue: return UIColor(red: 0.42, green: 0.62, blue: 0.88, alpha: 1)
        case .pink: return UIColor(red: 0.90, green: 0.52, blue: 0.62, alpha: 1)
        }
    }
}

/// 划线：记录章节内的字符区间，字号/行距变化后仍能准确重绘。
@Model
final class Highlight {
    @Attribute(.unique) var id: UUID
    var bookID: UUID
    var chapterIndex: Int
    var startOffset: Int
    var length: Int
    var text: String
    var note: String
    var colorRaw: String
    var createdAt: Date

    init(
        id: UUID = UUID(),
        bookID: UUID,
        chapterIndex: Int,
        startOffset: Int,
        length: Int,
        text: String,
        note: String = "",
        color: HighlightColor = .amber
    ) {
        self.id = id
        self.bookID = bookID
        self.chapterIndex = chapterIndex
        self.startOffset = startOffset
        self.length = length
        self.text = text
        self.note = note
        self.colorRaw = color.rawValue
        self.createdAt = .now
    }

    var color: HighlightColor { HighlightColor(rawValue: colorRaw) ?? .amber }
    var range: NSRange { NSRange(location: startOffset, length: length) }
}
