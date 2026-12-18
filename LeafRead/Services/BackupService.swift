import Foundation
import SwiftData
import ZIPFoundation

// MARK: - 备份清单结构

/// 书库备份清单（zip 内的 `backup.json`）：全部元数据、进度、划线、书签与阅读记录。
/// 正文与图片随 zip 的 `books/<folderName>/` 目录一起打包。
struct LibraryBackup: Codable, Sendable {
    static let currentVersion = 1

    var version: Int = LibraryBackup.currentVersion
    var exportedAt: Date
    var books: [BackupBook]
    var highlights: [BackupHighlight]
    var bookmarks: [BackupBookmark]
    var sessions: [BackupSession]
}

struct BackupBook: Codable, Sendable {
    let id: UUID
    let title: String
    let author: String
    let folderName: String
    let format: BookFormat
    let coverData: Data?
    let addedAt: Date
    let lastOpenedAt: Date?
    let chapterCount: Int
    let totalCharacters: Int
    let chapterStarts: [Int]
    let currentChapterIndex: Int
    let currentCharacterOffset: Int
    let finished: Bool
}

struct BackupHighlight: Codable, Sendable {
    let id: UUID
    let bookID: UUID
    let chapterIndex: Int
    let startOffset: Int
    let length: Int
    let text: String
    let note: String
    let colorRaw: String
    let createdAt: Date
}

struct BackupBookmark: Codable, Sendable {
    let id: UUID
    let bookID: UUID
    let chapterIndex: Int
    let characterOffset: Int
    let snippet: String
    let note: String
    let createdAt: Date
}

struct BackupSession: Codable, Sendable {
    let id: UUID
    let bookID: UUID
    let startedAt: Date
    let seconds: Int
}

struct BackupSummary: Sendable {
    let url: URL
    let bookCount: Int
    let highlightCount: Int
    let bookmarkCount: Int
    let sessionCount: Int
}

struct RestoreSummary: Sendable {
    let booksAdded: Int
    let booksSkipped: Int
    let highlightsAdded: Int
    let bookmarksAdded: Int
    let sessionsAdded: Int
}

enum BackupError: LocalizedError {
    case emptyLibrary
    case invalidBackup
    case unsupportedVersion

    var errorDescription: String? {
        switch self {
        case .emptyLibrary: return "书库是空的，没有可备份的内容"
        case .invalidBackup: return "这不是有效的叶读书库备份文件"
        case .unsupportedVersion: return "备份文件来自更高版本的 App，当前版本无法恢复"
        }
    }
}

// MARK: - 备份与恢复

enum BackupService {
    // MARK: 备份

    /// 生成备份 zip 并返回文件信息。读取 SwiftData 在主线程完成，写盘与压缩在后台线程执行。
    @MainActor
    static func makeBackup(context: ModelContext) async throws -> BackupSummary {
        let books = try context.fetch(FetchDescriptor<Book>())
        guard !books.isEmpty else { throw BackupError.emptyLibrary }
        let highlights = try context.fetch(FetchDescriptor<Highlight>())
        let bookmarks = try context.fetch(FetchDescriptor<Bookmark>())
        let sessions = try context.fetch(FetchDescriptor<ReadingSession>())

        let backup = LibraryBackup(
            exportedAt: .now,
            books: books.map { book in
                BackupBook(
                    id: book.id,
                    title: book.title,
                    author: book.author,
                    folderName: book.folderName,
                    format: book.format,
                    coverData: book.coverData,
                    addedAt: book.addedAt,
                    lastOpenedAt: book.lastOpenedAt,
                    chapterCount: book.chapterCount,
                    totalCharacters: book.totalCharacters,
                    chapterStarts: book.chapterStarts,
                    currentChapterIndex: book.currentChapterIndex,
                    currentCharacterOffset: book.currentCharacterOffset,
                    finished: book.finished
                )
            },
            highlights: highlights.map { item in
                BackupHighlight(
                    id: item.id,
                    bookID: item.bookID,
                    chapterIndex: item.chapterIndex,
                    startOffset: item.startOffset,
                    length: item.length,
                    text: item.text,
                    note: item.note,
                    colorRaw: item.colorRaw,
                    createdAt: item.createdAt
                )
            },
            bookmarks: bookmarks.map { item in
                BackupBookmark(
                    id: item.id,
                    bookID: item.bookID,
                    chapterIndex: item.chapterIndex,
                    characterOffset: item.characterOffset,
                    snippet: item.snippet,
                    note: item.note,
                    createdAt: item.createdAt
                )
            },
            sessions: sessions.map { item in
                BackupSession(
                    id: item.id,
                    bookID: item.bookID,
                    startedAt: item.startedAt,
                    seconds: item.seconds
                )
            }
        )
        let folderNames = books.map(\.folderName)

        return try await Task.detached(priority: .userInitiated) {
            try writeArchive(backup: backup, folderNames: folderNames)
        }.value
    }

    private static func writeArchive(backup: LibraryBackup, folderNames: [String]) throws -> BackupSummary {
        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appendingPathComponent("leafread-backup-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }

        // 1) 写入清单
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        let manifestData = try encoder.encode(backup)
        try manifestData.write(to: staging.appendingPathComponent("backup.json"), options: .atomic)

        // 2) 复制每本书的正文与图片目录
        let store = BookContentStore.shared
        let stagingBooks = staging.appendingPathComponent("books", isDirectory: true)
        try fm.createDirectory(at: stagingBooks, withIntermediateDirectories: true)
        for folder in folderNames {
            let source = store.folderURL(for: folder)
            guard fm.fileExists(atPath: source.path) else { continue }
            try fm.copyItem(at: source, to: stagingBooks.appendingPathComponent(folder, isDirectory: true))
        }

        // 3) 压缩为 zip
        let stamp = timestamp()
        let zipName = "叶读-书库备份-\(stamp).zip"
        let zipURL = fm.temporaryDirectory.appendingPathComponent(zipName)
        if fm.fileExists(atPath: zipURL.path) {
            try fm.removeItem(at: zipURL)
        }
        let archive = try Archive(url: zipURL, accessMode: .create)
        let files = try fm.subpathsOfDirectory(atPath: staging.path).sorted()
        for relative in files {
            let fullURL = staging.appendingPathComponent(relative)
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: fullURL.path, isDirectory: &isDirectory), !isDirectory.boolValue else { continue }
            try archive.addEntry(with: relative, relativeTo: staging, compressionMethod: .deflate)
        }

        return BackupSummary(
            url: zipURL,
            bookCount: backup.books.count,
            highlightCount: backup.highlights.count,
            bookmarkCount: backup.bookmarks.count,
            sessionCount: backup.sessions.count
        )
    }

    private static func timestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmm"
        return formatter.string(from: Date())
    }

    // MARK: 恢复

    /// 从备份 zip 恢复：解压与校验在后台线程完成，合并进书库在主线程完成。
    /// 已存在的书（同 id）跳过，不覆盖本机进度；标注与统计只恢复属于本机已有或刚恢复书籍的记录。
    @MainActor
    static func restore(from zipURL: URL, context: ModelContext) async throws -> RestoreSummary {
        let scoped = zipURL.startAccessingSecurityScopedResource()
        defer { if scoped { zipURL.stopAccessingSecurityScopedResource() } }

        let payload = try await Task.detached(priority: .userInitiated) {
            try unarchive(zipURL: zipURL)
        }.value
        defer { try? FileManager.default.removeItem(at: payload.stagingURL) }

        let fm = FileManager.default
        let store = BookContentStore.shared
        try fm.createDirectory(at: store.booksURL, withIntermediateDirectories: true)

        let existingBookIDs = Set(try context.fetch(FetchDescriptor<Book>()).map(\.id))
        let existingHighlightIDs = Set(try context.fetch(FetchDescriptor<Highlight>()).map(\.id))
        let existingBookmarkIDs = Set(try context.fetch(FetchDescriptor<Bookmark>()).map(\.id))
        let existingSessionIDs = Set(try context.fetch(FetchDescriptor<ReadingSession>()).map(\.id))

        var restoredBookIDs = Set<UUID>()
        var addedBooks = 0
        var skippedBooks = 0
        let stagingBooks = payload.stagingURL.appendingPathComponent("books", isDirectory: true)

        for item in payload.backup.books {
            if existingBookIDs.contains(item.id) {
                skippedBooks += 1
                continue
            }
            let source = stagingBooks.appendingPathComponent(item.folderName, isDirectory: true)
            guard fm.fileExists(atPath: source.path) else {
                // 缺少正文目录的书无法阅读，跳过
                skippedBooks += 1
                continue
            }
            // 目标目录已存在（孤儿目录）时换一个新目录名，避免覆盖本机文件
            var folderName = item.folderName
            if fm.fileExists(atPath: store.folderURL(for: folderName).path) {
                folderName = UUID().uuidString
            }
            try fm.copyItem(at: source, to: store.folderURL(for: folderName))

            let book = Book(
                id: item.id,
                title: item.title,
                author: item.author,
                folderName: folderName,
                format: item.format,
                coverData: item.coverData,
                chapterCount: item.chapterCount,
                totalCharacters: item.totalCharacters,
                chapterStarts: item.chapterStarts
            )
            book.addedAt = item.addedAt
            book.lastOpenedAt = item.lastOpenedAt
            book.currentChapterIndex = item.currentChapterIndex
            book.currentCharacterOffset = item.currentCharacterOffset
            book.finished = item.finished
            context.insert(book)
            restoredBookIDs.insert(item.id)
            addedBooks += 1
        }

        let availableBookIDs = existingBookIDs.union(restoredBookIDs)

        var addedHighlights = 0
        for item in payload.backup.highlights where availableBookIDs.contains(item.bookID) && !existingHighlightIDs.contains(item.id) {
            let highlight = Highlight(
                id: item.id,
                bookID: item.bookID,
                chapterIndex: item.chapterIndex,
                startOffset: item.startOffset,
                length: item.length,
                text: item.text,
                note: item.note,
                color: HighlightColor(rawValue: item.colorRaw) ?? .amber
            )
            highlight.createdAt = item.createdAt
            context.insert(highlight)
            addedHighlights += 1
        }

        var addedBookmarks = 0
        for item in payload.backup.bookmarks where availableBookIDs.contains(item.bookID) && !existingBookmarkIDs.contains(item.id) {
            let bookmark = Bookmark(
                id: item.id,
                bookID: item.bookID,
                chapterIndex: item.chapterIndex,
                characterOffset: item.characterOffset,
                snippet: item.snippet,
                note: item.note
            )
            bookmark.createdAt = item.createdAt
            context.insert(bookmark)
            addedBookmarks += 1
        }

        var addedSessions = 0
        for item in payload.backup.sessions where availableBookIDs.contains(item.bookID) && !existingSessionIDs.contains(item.id) {
            let session = ReadingSession(id: item.id, bookID: item.bookID, startedAt: item.startedAt, seconds: item.seconds)
            context.insert(session)
            addedSessions += 1
        }

        try context.save()

        return RestoreSummary(
            booksAdded: addedBooks,
            booksSkipped: skippedBooks,
            highlightsAdded: addedHighlights,
            bookmarksAdded: addedBookmarks,
            sessionsAdded: addedSessions
        )
    }

    private struct RestorePayload: Sendable {
        let backup: LibraryBackup
        let stagingURL: URL
    }

    /// 解压到临时目录并解析清单；失败时清理临时目录。
    private static func unarchive(zipURL: URL) throws -> RestorePayload {
        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appendingPathComponent("leafread-restore-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        do {
            try fm.unzipItem(at: zipURL, to: staging)
            let manifestURL = staging.appendingPathComponent("backup.json")
            guard fm.fileExists(atPath: manifestURL.path) else {
                throw BackupError.invalidBackup
            }
            let data = try Data(contentsOf: manifestURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let backup = try decoder.decode(LibraryBackup.self, from: data)
            guard backup.version <= LibraryBackup.currentVersion else {
                throw BackupError.unsupportedVersion
            }
            return RestorePayload(backup: backup, stagingURL: staging)
        } catch {
            try? fm.removeItem(at: staging)
            if let backupError = error as? BackupError {
                throw backupError
            }
            throw BackupError.invalidBackup
        }
    }
}
