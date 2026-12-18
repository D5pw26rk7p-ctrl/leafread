import Foundation
import SwiftData

enum ImportError: LocalizedError {
    case unsupportedFormat
    case emptyContent

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat: return "只支持 EPUB 与 TXT 格式"
        case .emptyContent: return "没有解析到正文内容"
        }
    }
}

/// 后台解析并落盘后的结果，只包含可跨线程传递的值类型。
struct StoredBook: Sendable {
    let title: String
    let author: String
    let folderName: String
    let format: BookFormat
    let coverData: Data?
    let chapterCount: Int
    let totalCharacters: Int
    let chapterStarts: [Int]
}

enum BookImporter {
    /// 解析文件并把正文、图片写入沙盒。耗时操作，不触碰 SwiftData，可在任意线程执行。
    static func prepare(url: URL) throws -> StoredBook {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let ext = url.pathExtension.lowercased()
        let parsed: ParsedBook
        switch ext {
        case "epub":
            parsed = try EPUBParser.parse(url: url)
        case "txt":
            parsed = try TXTParser.parse(url: url, fileName: url.lastPathComponent)
        default:
            throw ImportError.unsupportedFormat
        }

        guard !parsed.chapters.isEmpty else { throw ImportError.emptyContent }

        let folderName = UUID().uuidString
        do {
            try BookContentStore.shared.save(
                content: BookContent(chapters: parsed.chapters),
                images: parsed.images,
                folderName: folderName
            )
        } catch {
            // 写入失败时清掉半成品目录，避免残留占用空间
            BookContentStore.shared.delete(folderName: folderName)
            throw error
        }

        // 用 UTF-16 长度统计，与 CoreText / NSString 的字符偏移保持一致
        var starts: [Int] = []
        var total = 0
        for chapter in parsed.chapters {
            starts.append(total)
            total += (chapter.text as NSString).length
        }

        return StoredBook(
            title: parsed.title,
            author: parsed.author,
            folderName: folderName,
            format: parsed.format,
            coverData: parsed.cover,
            chapterCount: parsed.chapters.count,
            totalCharacters: total,
            chapterStarts: starts
        )
    }

    /// 在后台线程解析并落盘，回到主线程写入 SwiftData。
    @MainActor
    static func importBook(from url: URL, context: ModelContext) async throws -> Book {
        let stored = try await Task.detached(priority: .userInitiated) {
            try prepare(url: url)
        }.value
        return insert(stored, context: context)
    }

    /// 在主线程把已落盘的书籍登记进书库。
    @MainActor
    static func insert(_ stored: StoredBook, context: ModelContext) -> Book {
        let book = Book(
            title: stored.title,
            author: stored.author,
            folderName: stored.folderName,
            format: stored.format,
            coverData: stored.coverData,
            chapterCount: stored.chapterCount,
            totalCharacters: stored.totalCharacters,
            chapterStarts: stored.chapterStarts
        )
        context.insert(book)
        try? context.save()
        return book
    }
}
