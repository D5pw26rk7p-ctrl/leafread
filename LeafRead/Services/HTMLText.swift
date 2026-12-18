import Foundation

/// 轻量 HTML → 纯文本 / 行内样式片段转换：只依赖 Foundation 正则，避免 WebKit 带来的性能与线程问题。
enum HTMLText {
    static func plainText(from html: String) -> String {
        var s = html
        s = s.replacingOccurrences(of: "(?is)<(script|style|head)[^>]*>.*?</\\1>", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?i)<br\\s*/?>", with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?i)</(p|div|h[1-6]|li|tr|blockquote|section|article)>", with: "\n\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?s)<[^>]+>", with: "", options: .regularExpression)
        s = decodeEntities(s)

        let lines = s.components(separatedBy: "\n").map { line -> String in
            let collapsed = line.replacingOccurrences(of: "[\\t \u{00A0}]+", with: " ", options: .regularExpression)
            return collapsed.trimmingCharacters(in: .whitespaces)
        }
        var result = lines.joined(separator: "\n")
        result = result.replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression)
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func decodeEntities(_ input: String) -> String {
        var s = input
        let named: [(String, String)] = [
            ("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"),
            ("&#39;", "'"), ("&mdash;", "—"), ("&ndash;", "–"), ("&hellip;", "…"),
            ("&ldquo;", "“"), ("&rdquo;", "”"), ("&lsquo;", "‘"), ("&rsquo;", "’"),
            ("&copy;", "©"), ("&middot;", "·")
        ]
        for (key, value) in named {
            s = s.replacingOccurrences(of: key, with: value)
        }
        if let regex = try? NSRegularExpression(pattern: "&#(x?)([0-9A-Fa-f]+);") {
            let ns = s as NSString
            var output = ""
            var last = 0
            for match in regex.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
                output += ns.substring(with: NSRange(location: last, length: match.range.location - last))
                let isHex = ns.substring(with: match.range(at: 1)) == "x"
                let digits = ns.substring(with: match.range(at: 2))
                if let value = UInt32(digits, radix: isHex ? 16 : 10), let scalar = UnicodeScalar(value) {
                    output += String(scalar)
                }
                last = match.range.location + match.range.length
            }
            output += ns.substring(from: last)
            s = output
        }
        // &amp; 最后解码，避免 "&amp;lt;" 被二次解码
        s = s.replacingOccurrences(of: "&amp;", with: "&")
        return s
    }

    static func firstHeading(in html: String) -> String? {
        let patterns = [
            "(?is)<h1[^>]*>(.*?)</h1>",
            "(?is)<h2[^>]*>(.*?)</h2>",
            "(?is)<h3[^>]*>(.*?)</h3>",
            "(?is)<title[^>]*>(.*?)</title>"
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: html, range: NSRange(location: 0, length: (html as NSString).length)),
                  match.numberOfRanges > 1 else { continue }
            let inner = (html as NSString).substring(with: match.range(at: 1))
            let title = plainText(from: inner)
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !title.isEmpty, title.count <= 40 {
                return title
            }
        }
        return nil
    }

    // MARK: - 属性与脚注提取

    /// 读取标签片段里的属性值，如 `href="#fn1"`。
    static func attributeValue(_ name: String, in tag: String) -> String? {
        // 属性名前面必须是空白或开头，避免 data-src 命中 src、data-id 命中 id
        let pattern = "(?i)(?:^|\\s)\(name)\\s*=\\s*[\"']([^\"']*)[\"']"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = tag as NSString
        guard let match = regex.firstMatch(in: tag, range: NSRange(location: 0, length: ns.length)), match.numberOfRanges > 1 else { return nil }
        return ns.substring(with: match.range(at: 1))
    }

    /// 从一章 XHTML 中收集注释：`id -> 注释正文`。
    /// 识别三类写法：EPUB3 `epub:type="footnote/endnote/rearnote"`、`role="doc-footnote/doc-endnote"`，
    /// 以及常见的 `id="fn1" / "note1" / "footnote1"` 等命名。
    static func footnoteMap(in html: String) -> [String: String] {
        var map: [String: String] = [:]
        let ns = html as NSString
        for element in footnoteElements(in: html) where map[element.id] == nil {
            var text = plainText(from: ns.substring(with: element.innerRange))
            // 去掉末尾的返回箭头（↩ / ↵ / ↑）
            text = text.replacingOccurrences(of: "[\\s]*[↩↵↑]\\s*$", with: "", options: .regularExpression)
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                map[element.id] = text
            }
        }
        return map
    }

    /// 移除脚注 / 尾注元素本身，避免注释正文被当作普通段落重复排进正文。
    static func removingFootnoteBlocks(from html: String) -> String {
        let elements = footnoteElements(in: html)
        guard !elements.isEmpty else { return html }

        // 合并重叠区间（嵌套元素只删最外层）
        var merged: [NSRange] = []
        for element in elements.sorted(by: { $0.fullRange.location < $1.fullRange.location }) {
            if let last = merged.last, NSMaxRange(element.fullRange) <= NSMaxRange(last) {
                continue
            }
            if let last = merged.last, element.fullRange.location < NSMaxRange(last) {
                merged[merged.count - 1] = NSUnionRange(last, element.fullRange)
            } else {
                merged.append(element.fullRange)
            }
        }

        let output = NSMutableString(string: html)
        for range in merged.reversed() {
            output.deleteCharacters(in: range)
        }
        return String(output)
    }

    private struct FootnoteElement {
        let id: String
        /// 开标签之后、闭标签之前的注释内容
        let innerRange: NSRange
        /// 整个元素（含开闭标签）
        let fullRange: NSRange
    }

    /// 扫描所有带注释语义的元素，返回 id、内容区间与整体区间。
    private static func footnoteElements(in html: String) -> [FootnoteElement] {
        var result: [FootnoteElement] = []
        let ns = html as NSString
        let full = NSRange(location: 0, length: ns.length)
        guard let openRegex = try? NSRegularExpression(pattern: "(?is)<([a-z][a-z0-9]*)\\b([^>]*)>") else { return result }
        let allowedTags: Set<String> = ["aside", "section", "div", "li", "p", "blockquote", "dd"]

        for match in openRegex.matches(in: html, range: full) {
            let tagName = ns.substring(with: match.range(at: 1)).lowercased()
            guard allowedTags.contains(tagName) else { continue }
            let attrs = ns.substring(with: match.range(at: 2))
            guard let id = attributeValue("id", in: attrs) else { continue }

            let type = (attributeValue("epub:type", in: attrs) ?? "").lowercased()
            let role = (attributeValue("role", in: attrs) ?? "").lowercased()
            let cls = (attributeValue("class", in: attrs) ?? "").lowercased()
            let idLower = id.lowercased()
            let idIsNote = idLower.hasPrefix("fn") || idLower.hasPrefix("footnote") || idLower.hasPrefix("note") || idLower.hasPrefix("endnote")
            let isNote = type.contains("footnote") || type.contains("endnote") || type.contains("rearnote") || type.contains("note")
                || role.contains("doc-footnote") || role.contains("doc-endnote")
                || idIsNote
                || ((cls.contains("footnote") || cls.contains("endnote") || cls.contains("note")) && idLower.count <= 12)
            guard isNote else { continue }

            let contentStart = match.range.location + match.range.length
            let closePattern = "(?is)</\(tagName)\\s*>"
            guard let closeRegex = try? NSRegularExpression(pattern: closePattern),
                  let closeMatch = closeRegex.firstMatch(in: html, range: NSRange(location: contentStart, length: ns.length - contentStart)) else { continue }

            let innerRange = NSRange(location: contentStart, length: closeMatch.range.location - contentStart)
            let fullRange = NSRange(location: match.range.location, length: closeMatch.range.location + closeMatch.range.length - match.range.location)
            result.append(FootnoteElement(id: id, innerRange: innerRange, fullRange: fullRange))
        }
        return result
    }

    // MARK: - 行内样式解析

    /// 把一段 HTML 片段转成行内样式片段：`<b>/<strong>` 加粗，`<i>/<em>/<cite>` 斜体，
    /// `style="font-weight:bold"` 与 `style="font-style:italic"` 也识别；
    /// 指向本章注释的 `<a href="#fn1">1</a>`（带 noteref 语义或标记形如数字/符号）转成脚注引用。
    /// 所有片段的 `text` 拼接后即为该块的纯文本。
    static func inlineRuns(from fragment: String, footnotes: [String: String]) -> [InlineRun] {
        let ns = fragment as NSString
        let full = NSRange(location: 0, length: ns.length)
        guard let tagRegex = try? NSRegularExpression(pattern: "(?s)<[^>]*>") else {
            let text = normalizeInline(fragment)
            return text.isEmpty ? [] : [InlineRun(text: text)]
        }
        let tags = tagRegex.matches(in: fragment, range: full)
        let closeAnchorRegex = try? NSRegularExpression(pattern: "(?is)</a\\s*>")

        var runs: [InlineRun] = []
        var stack: [(name: String, bold: Int, italic: Int)] = []
        var cursor = 0

        func isBold() -> Bool { stack.reduce(0) { $0 + $1.bold } > 0 }
        func isItalic() -> Bool { stack.reduce(0) { $0 + $1.italic } > 0 }

        func appendText(_ raw: String) {
            let text = normalizeInline(raw)
            guard !text.isEmpty else { return }
            let bold = isBold()
            let italic = isItalic()
            if let last = runs.last, last.footnote == nil, last.bold == bold, last.italic == italic {
                runs[runs.count - 1] = InlineRun(text: last.text + text, bold: bold, italic: italic)
            } else {
                runs.append(InlineRun(text: text, bold: bold, italic: italic))
            }
        }

        var tagIndex = 0
        while tagIndex < tags.count {
            let tagRange = tags[tagIndex].range
            if tagRange.location > cursor {
                appendText(ns.substring(with: NSRange(location: cursor, length: tagRange.location - cursor)))
            }
            let tag = ns.substring(with: tagRange)
            let parsed = parseTag(tag)
            cursor = tagRange.location + tagRange.length

            if parsed.name == "br", !parsed.closing {
                appendText(" ")
                tagIndex += 1
                continue
            }

            // 脚注引用：<a ... href="#id">标记</a>，或跨文件 <a ... href="notes.xhtml#id">标记</a>
            if parsed.name == "a", !parsed.closing, !parsed.selfClosing,
               let href = attributeValue("href", in: tag),
               let hashIndex = href.firstIndex(of: "#") {
                let pathPart = String(href[..<hashIndex])
                let fragmentID = String(href[href.index(after: hashIndex)...])
                if !fragmentID.isEmpty,
                   let note = resolveFootnote(href: href, pathPart: pathPart, fragmentID: fragmentID, footnotes: footnotes),
                   !note.isEmpty,
                   let closeRange = closeAnchorRegex?.rangeOfFirstMatch(in: fragment, range: NSRange(location: cursor, length: ns.length - cursor)),
                   closeRange.location != NSNotFound {
                    let innerHTML = ns.substring(with: NSRange(location: cursor, length: closeRange.location - cursor))
                    let marker = normalizeInline(stripTags(innerHTML)).trimmingCharacters(in: .whitespacesAndNewlines)
                    let lowerTag = tag.lowercased()
                    let hasNoteSemantics = lowerTag.contains("noteref") || lowerTag.contains("doc-noteref")
                        || lowerTag.contains("footnote") || lowerTag.contains("endnote") || lowerTag.contains("note-ref")
                    if hasNoteSemantics || looksLikeFootnoteMarker(marker) {
                        let display = marker.isEmpty ? "*" : marker
                        runs.append(InlineRun(text: display, footnote: note))
                        cursor = closeRange.location + closeRange.length
                        while tagIndex < tags.count, tags[tagIndex].range.location < cursor {
                            tagIndex += 1
                        }
                        continue
                    }
                }
            }

            applyTag(parsed, tag: tag, to: &stack)
            tagIndex += 1
        }

        if cursor < ns.length {
            appendText(ns.substring(with: NSRange(location: cursor, length: ns.length - cursor)))
        }
        return trimmedRuns(runs)
    }

    // MARK: - 行内解析辅助

    /// 解析脚注引用指向的注释正文：
    /// - `href="#fn1"`：按 id 查找（同文件注释优先，其次是全书唯一的注释 id）；
    /// - `href="notes.xhtml#fn1"`：按「文件路径#id」查跨文件注释，查不到时返回 nil（按普通链接文字排版），
    ///   不会兜底到同 id 的本文件注释，避免张冠李戴。
    private static func resolveFootnote(href: String, pathPart: String, fragmentID: String, footnotes: [String: String]) -> String? {
        guard !pathPart.isEmpty else {
            return footnotes[fragmentID]
        }
        if let direct = footnotes[href] { return direct }
        var candidates: [String] = [pathPart]
        if let decoded = pathPart.removingPercentEncoding, decoded != pathPart {
            candidates.append(decoded)
        }
        for candidate in candidates {
            var normalized = candidate
            while normalized.hasPrefix("./") {
                normalized.removeFirst(2)
            }
            if let byPath = footnotes["\(normalized)#\(fragmentID)"] { return byPath }
            if let last = normalized.split(separator: "/").last, let byName = footnotes["\(last)#\(fragmentID)"] {
                return byName
            }
        }
        return nil
    }

    private static func parseTag(_ raw: String) -> (name: String, closing: Bool, selfClosing: Bool) {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.hasPrefix("<"), s.hasSuffix(">") else { return ("", false, false) }
        s.removeFirst()
        s.removeLast()
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("!") || s.hasPrefix("?") { return ("", false, false) }
        var closing = false
        if s.hasPrefix("/") {
            closing = true
            s.removeFirst()
            s = s.trimmingCharacters(in: .whitespaces)
        }
        var selfClosing = false
        if s.hasSuffix("/") {
            selfClosing = true
            s.removeLast()
        }
        let name = s.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" || $0 == "\r" || $0 == "/" })
            .first.map(String.init)?.lowercased() ?? ""
        return (name, closing, selfClosing)
    }

    private static func applyTag(
        _ parsed: (name: String, closing: Bool, selfClosing: Bool),
        tag: String,
        to stack: inout [(name: String, bold: Int, italic: Int)]
    ) {
        let name = parsed.name
        guard !name.isEmpty else { return }
        if parsed.closing {
            if let index = stack.lastIndex(where: { $0.name == name }) {
                stack.remove(at: index)
            }
            return
        }
        guard !parsed.selfClosing else { return }

        var bold = 0
        var italic = 0
        switch name {
        case "b", "strong":
            bold = 1
        case "i", "em", "cite", "dfn", "var":
            italic = 1
        case "span", "p", "div", "font", "a", "small", "sup", "sub":
            let style = attributeValue("style", in: tag)?.lowercased() ?? ""
            if style.contains("font-weight:bold") || style.contains("font-weight: bold")
                || style.range(of: "font-weight:\\s*[6-9]00", options: .regularExpression) != nil {
                bold = 1
            }
            if style.contains("font-style:italic") || style.contains("font-style: italic") {
                italic = 1
            }
        default:
            break
        }
        guard bold != 0 || italic != 0 else { return }
        stack.append((name, bold, italic))
    }

    private static func normalizeInline(_ raw: String) -> String {
        var s = decodeEntities(raw)
        s = s.replacingOccurrences(of: "[\\s\u{00A0}\u{3000}]+", with: " ", options: .regularExpression)
        return s
    }

    private static func stripTags(_ html: String) -> String {
        html.replacingOccurrences(of: "(?s)<[^>]+>", with: "", options: .regularExpression)
    }

    /// 去掉整块首尾空白（不动中间的空格），并丢弃空片段。
    private static func trimmedRuns(_ input: [InlineRun]) -> [InlineRun] {
        var runs = input.filter { !$0.text.isEmpty }
        while let first = runs.first {
            let text = String(first.text.drop(while: { $0.isWhitespace }))
            if text.isEmpty {
                runs.removeFirst()
            } else {
                runs[0] = InlineRun(text: text, bold: first.bold, italic: first.italic, footnote: first.footnote)
                break
            }
        }
        while let last = runs.last {
            let text = String(last.text.reversed().drop(while: { $0.isWhitespace }).reversed())
            if text.isEmpty {
                runs.removeLast()
            } else {
                runs[runs.count - 1] = InlineRun(text: text, bold: last.bold, italic: last.italic, footnote: last.footnote)
                break
            }
        }
        return runs
    }

    /// 链接文字是否像脚注标记：数字（可带括号）、* † ‡、①–⑳、小写罗马数字。
    private static func looksLikeFootnoteMarker(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, t.count <= 6 else { return false }
        let patterns = [
            "^[\\[\\(（【]?[0-9０-９]{1,3}[\\]\\)）】]?$",
            "^[*＊†‡§]+$",
            "^[①-⑳]$",
            "^[ivxlcdm]{1,5}\\.?$"
        ]
        return patterns.contains { t.range(of: $0, options: .regularExpression) != nil }
    }
}
