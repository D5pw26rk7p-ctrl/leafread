import Foundation

/// 段落内的行内样式片段：加粗、斜体或脚注引用。
/// 所有 run 的 `text` 拼接后必须与所属块的 `text` 完全一致，保证字符偏移不变。
struct InlineRun: Codable, Hashable, Sendable {
    let text: String
    let bold: Bool
    let italic: Bool
    /// 非空表示这是一处脚注引用，值为注释正文；此时 `text` 是正文里显示的上标标记（如 "1"、"[注]"）。
    let footnote: String?

    init(text: String, bold: Bool = false, italic: Bool = false, footnote: String? = nil) {
        self.text = text
        self.bold = bold
        self.italic = italic
        self.footnote = footnote
    }
}

/// 章节内的一个内容块：正文段落 / 标题 / 引用 / 图片。
struct ChapterBlock: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable {
        case paragraph
        case heading1
        case heading2
        case heading3
        case quote
        case image
    }

    let kind: Kind
    /// 文本块存正文；图片块存图片文件名
    let text: String
    /// 行内样式片段；nil 表示整块按纯文本排版（TXT 或旧数据）
    let runs: [InlineRun]?

    init(kind: Kind, text: String, runs: [InlineRun]? = nil) {
        self.kind = kind
        self.text = text
        self.runs = runs
    }

    var isImage: Bool { kind == .image }
    var isHeading: Bool { kind == .heading1 || kind == .heading2 || kind == .heading3 }
    /// 在章节纯文本中占用的字符：图片用 U+FFFC 占位，保证字符偏移与富文本一一对应
    var plainText: String { isImage ? "\u{FFFC}" : text }
}

struct Chapter: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    let title: String
    /// 章节纯文本（图片为 U+FFFC 占位），书签/划线/进度都基于它计算偏移
    let text: String
    /// 富文本块；TXT 或旧数据为 nil，按纯文本排版
    let blocks: [ChapterBlock]?

    init(id: UUID = UUID(), title: String, text: String, blocks: [ChapterBlock]? = nil) {
        self.id = id
        self.title = title
        self.text = text
        self.blocks = blocks
    }
}

struct BookContent: Codable, Sendable {
    let chapters: [Chapter]
}

/// 书籍正文存储：每本书一个文件夹，正文序列化为 content.json，EPUB 图片放在 images/ 下。
final class BookContentStore {
    static let shared = BookContentStore()

    private let fm = FileManager.default

    var documentsURL: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var booksURL: URL {
        documentsURL.appendingPathComponent("Books", isDirectory: true)
    }

    func folderURL(for name: String) -> URL {
        booksURL.appendingPathComponent(name, isDirectory: true)
    }

    func imageURL(folderName: String, name: String) -> URL {
        folderURL(for: folderName)
            .appendingPathComponent("images", isDirectory: true)
            .appendingPathComponent(name)
    }

    private func ensureBooksDirectory() throws {
        if !fm.fileExists(atPath: booksURL.path) {
            try fm.createDirectory(at: booksURL, withIntermediateDirectories: true)
        }
    }

    func save(content: BookContent, images: [String: Data] = [:], folderName: String) throws {
        try ensureBooksDirectory()
        let folder = folderURL(for: folderName)
        if !fm.fileExists(atPath: folder.path) {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let data = try JSONEncoder().encode(content)
        try data.write(to: folder.appendingPathComponent("content.json"), options: .atomic)

        if !images.isEmpty {
            let imagesDir = folder.appendingPathComponent("images", isDirectory: true)
            if !fm.fileExists(atPath: imagesDir.path) {
                try fm.createDirectory(at: imagesDir, withIntermediateDirectories: true)
            }
            for (name, imageData) in images {
                try imageData.write(to: imagesDir.appendingPathComponent(name), options: .atomic)
            }
        }
    }

    func loadContent(folderName: String) throws -> BookContent {
        let url = folderURL(for: folderName).appendingPathComponent("content.json")
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(BookContent.self, from: data)
    }

    func delete(folderName: String) {
        try? fm.removeItem(at: folderURL(for: folderName))
    }
}
