import Foundation

enum ExportService {
    /// 把全部划线、书签与笔记导出为纯文本文件，返回文件 URL 供分享。
    static func writeNotes(books: [Book], bookmarks: [Bookmark], highlights: [Highlight]) -> URL? {
        var titleByID: [UUID: String] = [:]
        for book in books { titleByID[book.id] = book.title }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"

        var lines: [String] = ["叶读 · 划线、书签与笔记导出", ""]

        if !highlights.isEmpty {
            lines.append("【划线】")
            for hl in highlights {
                let bookTitle = titleByID[hl.bookID] ?? "未知书籍"
                lines.append("《\(bookTitle)》 第 \(hl.chapterIndex + 1) 章 · \(formatter.string(from: hl.createdAt))")
                lines.append("  「\(hl.text)」")
                if !hl.note.isEmpty { lines.append("  笔记：\(hl.note)") }
                lines.append("")
            }
        }

        if !bookmarks.isEmpty {
            lines.append("【书签】")
            for bm in bookmarks {
                let bookTitle = titleByID[bm.bookID] ?? "未知书籍"
                lines.append("《\(bookTitle)》 第 \(bm.chapterIndex + 1) 章 · \(formatter.string(from: bm.createdAt))")
                if !bm.snippet.isEmpty { lines.append("  「\(bm.snippet)」") }
                if !bm.note.isEmpty { lines.append("  笔记：\(bm.note)") }
                lines.append("")
            }
        }

        if highlights.isEmpty && bookmarks.isEmpty {
            lines.append("（暂无划线、书签与笔记）")
        }

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("叶读-读书笔记.txt")
        do {
            try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}
