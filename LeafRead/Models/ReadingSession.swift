import Foundation
import SwiftData

/// 一次阅读时长记录（阅读器在前台停留时累计，按 15 秒以上落库）。
@Model
final class ReadingSession {
    @Attribute(.unique) var id: UUID
    var bookID: UUID
    var startedAt: Date
    var seconds: Int

    init(id: UUID = UUID(), bookID: UUID, startedAt: Date = .now, seconds: Int) {
        self.id = id
        self.bookID = bookID
        self.startedAt = startedAt
        self.seconds = seconds
    }
}
