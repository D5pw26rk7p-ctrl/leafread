import Foundation

enum TXTParser {
    static func parse(url: URL, fileName: String) throws -> ParsedBook {
        let data = try Data(contentsOf: url)
        let text = decode(data)
        let chapters = splitChapters(text)
        var title = fileName
        if let dot = title.lastIndex(of: ".") { title = String(title[..<dot]) }
        title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return ParsedBook(
            title: title.isEmpty ? "未命名" : title,
            author: "未知作者",
            chapters: chapters,
            cover: nil,
            format: .txt,
            images: [:]
        )
    }

    static func decode(_ data: Data) -> String {
        if data.count >= 2 {
            let bom = [UInt8](data.prefix(2))
            if bom == [0xFF, 0xFE] || bom == [0xFE, 0xFF] {
                if let s = String(data: data, encoding: .utf16) { return s }
            }
        }
        if let s = String(data: data, encoding: .utf8) { return s }
        let gb = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
        if let s = String(data: data, encoding: gb) { return s }
        return String(decoding: data, as: UTF8.self)
    }

    static func splitChapters(_ text: String) -> [Chapter] {
        let normalized = normalize(text)
        let pattern = "^[ \\t]*(第[0-9零一二三四五六七八九十百千万两〇]+[章节卷回部集篇][^\\n]{0,30}|(?:序章|楔子|前言|引子|尾声|后记|番外)[^\\n]{0,20}|Chapter\\s+\\d+[^\\n]{0,30})[ \\t]*$"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) else {
            return [Chapter(title: "正文", text: normalized)]
        }
        let ns = normalized as NSString
        let matches = regex.matches(in: normalized, range: NSRange(location: 0, length: ns.length))
        guard matches.count >= 2 else {
            return [Chapter(title: "正文", text: normalized)]
        }

        var chapters: [Chapter] = []
        let firstLocation = matches[0].range.location
        if firstLocation > 0 {
            let head = normalize(ns.substring(with: NSRange(location: 0, length: firstLocation)))
            if head.count > 30 {
                chapters.append(Chapter(title: "前言", text: head))
            }
        }
        for (index, match) in matches.enumerated() {
            let title = ns.substring(with: match.range).trimmingCharacters(in: .whitespacesAndNewlines)
            let start = match.range.location + match.range.length
            let end = index + 1 < matches.count ? matches[index + 1].range.location : ns.length
            let body = normalize(ns.substring(with: NSRange(location: start, length: end - start)))
            chapters.append(Chapter(title: title, text: body))
        }
        return chapters
    }

    private static func normalize(_ text: String) -> String {
        var s = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        s = s.replacingOccurrences(of: "[\\t \u{00A0}]+", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
