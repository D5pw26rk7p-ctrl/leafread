import Foundation

/// 书内搜索的一条命中结果。所有字段都是值类型，可跨线程传递。
struct BookSearchResult: Identifiable, Hashable, Sendable {
    let id: Int
    let chapterIndex: Int
    let chapterTitle: String
    /// 命中位置在章节纯文本中的 UTF-16 偏移与长度（与分页、划线的偏移体系一致）
    let offset: Int
    let length: Int
    let snippet: String
    /// 关键词在 snippet 中的位置与长度（UTF-16）；定位失败时为 0
    let matchLocation: Int
    let matchLength: Int
}

/// 全文搜索：在当前书籍的章节纯文本里做不区分大小写的子串匹配，返回带上下文的片段。
enum BookSearcher {
    /// 单次搜索最多返回的结果数，避免超大书一次性生成过多行
    static let maxResults = 200

    static func search(chapters: [Chapter], query: String, limit: Int = BookSearcher.maxResults) -> [BookSearchResult] {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty, limit > 0 else { return [] }

        var results: [BookSearchResult] = []
        var nextID = 0

        for (chapterIndex, chapter) in chapters.enumerated() {
            let text = chapter.text as NSString
            guard text.length > 0 else { continue }
            var searchStart = 0
            while searchStart < text.length {
                let found = text.range(
                    of: keyword,
                    options: [.caseInsensitive],
                    range: NSRange(location: searchStart, length: text.length - searchStart)
                )
                guard found.location != NSNotFound, found.length > 0 else { break }

                nextID += 1
                let snippet = makeSnippet(text: text, match: found, keyword: keyword)
                results.append(BookSearchResult(
                    id: nextID,
                    chapterIndex: chapterIndex,
                    chapterTitle: chapter.title,
                    offset: found.location,
                    length: found.length,
                    snippet: snippet.text,
                    matchLocation: snippet.matchLocation,
                    matchLength: snippet.matchLength
                ))
                if results.count >= limit { return results }
                searchStart = found.location + found.length
            }
        }
        return results
    }

    /// 截取命中位置前后的上下文：去掉图片占位符、把换行与连续空白压成单个空格，
    /// 首尾补省略号，并重新计算关键词在片段中的位置用于高亮。
    private static func makeSnippet(text: NSString, match: NSRange, keyword: String) -> (text: String, matchLocation: Int, matchLength: Int) {
        let before = 26
        let after = 60
        let start = max(0, match.location - before)
        let end = min(text.length, match.location + match.length + after)

        var raw = text.substring(with: NSRange(location: start, length: end - start))
        raw = raw.replacingOccurrences(of: "\u{FFFC}", with: "")
        raw = raw.replacingOccurrences(of: "[\\s\u{00A0}\u{3000}]+", with: " ", options: .regularExpression)
        raw = raw.trimmingCharacters(in: .whitespaces)

        let found = (raw as NSString).range(of: keyword, options: [.caseInsensitive])
        let prefix = start > 0 ? "…" : ""
        let suffix = end < text.length ? "…" : ""
        let snippet = prefix + raw + suffix

        guard found.location != NSNotFound else {
            return (snippet, 0, 0)
        }
        return (snippet, found.location + (prefix as NSString).length, found.length)
    }
}
