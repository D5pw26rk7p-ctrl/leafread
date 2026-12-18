import Foundation
import ZIPFoundation

struct ParsedBook: Sendable {
    let title: String
    let author: String
    let chapters: [Chapter]
    let cover: Data?
    let format: BookFormat
    let images: [String: Data]
}

enum EPUBParserError: LocalizedError {
    case invalidArchive
    case missingContainer
    case missingOPF
    case emptyContent

    var errorDescription: String? {
        switch self {
        case .invalidArchive: return "无法解压 EPUB 文件"
        case .missingContainer: return "EPUB 缺少 container.xml"
        case .missingOPF: return "EPUB 缺少 OPF 描述文件"
        case .emptyContent: return "EPUB 中没有可读的正文"
        }
    }
}

enum EPUBParser {
    static func parse(url: URL) throws -> ParsedBook {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("epub-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempDir) }

        do {
            try fm.unzipItem(at: url, to: tempDir)
        } catch {
            throw EPUBParserError.invalidArchive
        }

        let containerURL = tempDir.appendingPathComponent("META-INF/container.xml")
        guard let containerData = try? Data(contentsOf: containerURL) else {
            throw EPUBParserError.missingContainer
        }
        guard let opfRelativePath = rootfilePath(from: containerData) else {
            throw EPUBParserError.missingOPF
        }

        let opfURL = tempDir.appendingPathComponent(opfRelativePath).standardizedFileURL
        guard let opfData = try? Data(contentsOf: opfURL) else {
            throw EPUBParserError.missingOPF
        }
        let opf = try OPFParser.parse(data: opfData)
        let baseDir = opfURL.deletingLastPathComponent()

        // 第一遍：读出全部 spine 文档与各自文件内的注释，建立跨文件注释索引
        var documents: [SpineDocument] = []
        for idref in opf.spine {
            guard let item = opf.manifest[idref] else { continue }
            let fileURL = resolve(href: item.href, base: baseDir)
            guard let raw = try? Data(contentsOf: fileURL) else { continue }
            let html = String(data: raw, encoding: .utf8) ?? String(decoding: raw, as: UTF8.self)
            documents.append(SpineDocument(
                fileURL: fileURL,
                html: html,
                localNotes: HTMLText.footnoteMap(in: html)
            ))
        }

        // 统计每个注释 id 在全书出现几次：只有全书唯一时才做「同 id 跨文件」兜底，避免各章都有 fn1 时串台
        var idCounts: [String: Int] = [:]
        for document in documents {
            for id in document.localNotes.keys {
                idCounts[id, default: 0] += 1
            }
        }
        var uniqueNotes: [String: String] = [:]
        for document in documents {
            for (id, note) in document.localNotes where idCounts[id] == 1 {
                uniqueNotes[id] = note
            }
        }

        var chapters: [Chapter] = []
        var images: [String: Data] = [:]
        var imageCounter = 0

        // 第二遍：逐章解析正文块，注释查找表包含本文件注释与跨文件尾注
        for document in documents {
            let html = document.html
            let footnotes = footnoteLookup(for: document, all: documents, uniqueNotes: uniqueNotes)
            // 注释元素本身从正文中剥离，避免注释正文重复出现在章节末尾
            let bodyHTML = HTMLText.removingFootnoteBlocks(from: html)

            var blocks = buildBlocks(
                html: bodyHTML,
                baseDir: document.fileURL.deletingLastPathComponent(),
                footnotes: footnotes,
                images: &images,
                counter: &imageCounter
            )
            guard !blocks.isEmpty else { continue }

            let title = HTMLText.firstHeading(in: html) ?? "第 \(chapters.count + 1) 章"
            // 首块标题与章节标题重复时去掉，避免页首出现两遍
            if let first = blocks.first, first.isHeading, first.text == title {
                blocks.removeFirst()
            }
            let plainText = blocks.map(\.plainText).joined(separator: "\n")
            guard plainText.count > 20 else { continue }
            chapters.append(Chapter(title: title, text: plainText, blocks: blocks.isEmpty ? nil : blocks))
        }

        guard !chapters.isEmpty else { throw EPUBParserError.emptyContent }

        let cover = loadCover(opf: opf, baseDir: baseDir)
        let title = opf.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let author = opf.author.trimmingCharacters(in: .whitespacesAndNewlines)
        return ParsedBook(
            title: title.isEmpty ? "未命名" : title,
            author: author.isEmpty ? "未知作者" : author,
            chapters: chapters,
            cover: cover,
            format: .epub,
            images: images
        )
    }

    // MARK: - 注释索引（同文件 + 跨文件尾注）

    private struct SpineDocument {
        let fileURL: URL
        let html: String
        let localNotes: [String: String]
    }

    /// 组装当前章节可用的注释查找表：
    /// - 本文件注释：`id -> 正文`；
    /// - 全书唯一的注释 id：`id -> 正文`（本文件已有同 id 时不覆盖，本地优先）；
    /// - 跨文件注释：`相对路径#id`、`文件名#id` -> 正文，供 `href="notes.xhtml#fn1"` 这类引用使用。
    private static func footnoteLookup(for document: SpineDocument, all: [SpineDocument], uniqueNotes: [String: String]) -> [String: String] {
        var lookup: [String: String] = [:]
        for (id, note) in uniqueNotes where document.localNotes[id] == nil {
            lookup[id] = note
        }
        for (id, note) in document.localNotes {
            lookup[id] = note
        }
        let directory = document.fileURL.deletingLastPathComponent()
        for other in all {
            let relative = relativePath(from: directory, to: other.fileURL)
            let name = other.fileURL.lastPathComponent
            for (id, note) in other.localNotes {
                lookup["\(relative)#\(id)"] = note
                lookup["\(name)#\(id)"] = note
            }
        }
        return lookup
    }

    /// 计算从某个目录到目标文件的相对路径，如 `notes.xhtml`、`../notes.xhtml`。
    private static func relativePath(from directory: URL, to file: URL) -> String {
        let dirComponents = directory.standardizedFileURL.pathComponents
        let fileComponents = file.standardizedFileURL.pathComponents
        var common = 0
        while common < dirComponents.count,
              common < fileComponents.count - 1,
              dirComponents[common] == fileComponents[common] {
            common += 1
        }
        let ups = Array(repeating: "..", count: max(dirComponents.count - common, 0))
        let rest = Array(fileComponents[common...])
        return (ups + rest).joined(separator: "/")
    }

    // MARK: - 章节内容块解析

    private static func buildBlocks(html: String, baseDir: URL, footnotes: [String: String], images: inout [String: Data], counter: inout Int) -> [ChapterBlock] {
        var blocks: [ChapterBlock] = []
        let pattern = "(?is)(<h[1-3][^>]*>.*?</h[1-3]>|<p[^>]*>.*?</p>|<blockquote[^>]*>.*?</blockquote>|<div[^>]*>.*?</div>|<img[^>]*?/?>)"
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            let text = HTMLText.plainText(from: html)
            return text.isEmpty ? [] : [ChapterBlock(kind: .paragraph, text: text)]
        }

        let ns = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: ns.length))
        var cursor = 0

        for match in matches {
            if match.range.location > cursor {
                let gap = ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
                appendTextBlocks(from: gap, kind: .paragraph, baseDir: baseDir, footnotes: footnotes, images: &images, counter: &counter, into: &blocks)
            }
            let fragment = ns.substring(with: match.range)
            let lower = fragment.lowercased()
            if lower.hasPrefix("<img") {
                appendImageTag(fragment, baseDir: baseDir, images: &images, counter: &counter, into: &blocks)
            } else if lower.hasPrefix("<h1") {
                appendTextBlocks(from: fragment, kind: .heading1, baseDir: baseDir, footnotes: footnotes, images: &images, counter: &counter, into: &blocks)
            } else if lower.hasPrefix("<h2") {
                appendTextBlocks(from: fragment, kind: .heading2, baseDir: baseDir, footnotes: footnotes, images: &images, counter: &counter, into: &blocks)
            } else if lower.hasPrefix("<h3") {
                appendTextBlocks(from: fragment, kind: .heading3, baseDir: baseDir, footnotes: footnotes, images: &images, counter: &counter, into: &blocks)
            } else if lower.hasPrefix("<blockquote") {
                appendTextBlocks(from: fragment, kind: .quote, baseDir: baseDir, footnotes: footnotes, images: &images, counter: &counter, into: &blocks)
            } else {
                appendTextBlocks(from: fragment, kind: .paragraph, baseDir: baseDir, footnotes: footnotes, images: &images, counter: &counter, into: &blocks)
            }
            cursor = match.range.location + match.range.length
        }

        if cursor < ns.length {
            let tail = ns.substring(with: NSRange(location: cursor, length: ns.length - cursor))
            appendTextBlocks(from: tail, kind: .paragraph, baseDir: baseDir, footnotes: footnotes, images: &images, counter: &counter, into: &blocks)
        }
        return blocks
    }

    /// 把一个文本片段里的 <img> 替换成占位符，按占位符拆成「文本块 + 图片块」交替序列；
    /// 文本块同时解析行内加粗、斜体与脚注引用。
    private static func appendTextBlocks(from fragment: String, kind: ChapterBlock.Kind, baseDir: URL, footnotes: [String: String], images: inout [String: Data], counter: inout Int, into blocks: inout [ChapterBlock]) {
        let ns = fragment as NSString
        var srcs: [String] = []
        var marked = fragment

        if let regex = try? NSRegularExpression(pattern: "(?is)<img[^>]*>") {
            let matches = regex.matches(in: fragment, range: NSRange(location: 0, length: ns.length))
            for match in matches.reversed() {
                let tag = ns.substring(with: match.range)
                if let src = attributeValue("src", in: tag) {
                    srcs.insert(src, at: 0)
                }
                if let range = Range(match.range, in: marked) {
                    marked.replaceSubrange(range, with: "\u{FFFC}")
                }
            }
        }

        let parts = marked.components(separatedBy: "\u{FFFC}")
        for (index, part) in parts.enumerated() {
            let runs = HTMLText.inlineRuns(from: part, footnotes: footnotes)
            let plain = runs.map(\.text).joined()
            if !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let hasFormatting = runs.contains { $0.bold || $0.italic || $0.footnote != nil }
                blocks.append(ChapterBlock(kind: kind, text: plain, runs: hasFormatting ? runs : nil))
            }
            if index < srcs.count, let data = loadImage(src: srcs[index], baseDir: baseDir) {
                counter += 1
                let name = imageName(index: counter, src: srcs[index])
                images[name] = data
                blocks.append(ChapterBlock(kind: .image, text: name))
            }
        }
    }

    private static func appendImageTag(_ tag: String, baseDir: URL, images: inout [String: Data], counter: inout Int, into blocks: inout [ChapterBlock]) {
        guard let src = attributeValue("src", in: tag), let data = loadImage(src: src, baseDir: baseDir) else { return }
        counter += 1
        let name = imageName(index: counter, src: src)
        images[name] = data
        blocks.append(ChapterBlock(kind: .image, text: name))
    }

    private static func attributeValue(_ name: String, in tag: String) -> String? {
        HTMLText.attributeValue(name, in: tag)
    }

    private static func loadImage(src: String, baseDir: URL) -> Data? {
        let withoutFragment = src.components(separatedBy: "#").first ?? src
        let decoded = withoutFragment.removingPercentEncoding ?? withoutFragment
        let lower = decoded.lowercased()
        if lower.hasPrefix("http") || lower.hasPrefix("data:") || lower.hasSuffix(".svg") { return nil }
        let url = baseDir.appendingPathComponent(decoded).standardizedFileURL
        guard let data = try? Data(contentsOf: url), !data.isEmpty else { return nil }
        return data
    }

    private static func imageName(index: Int, src: String) -> String {
        let ext = (src as NSString).pathExtension.lowercased()
        let allowed = ["jpg", "jpeg", "png", "gif", "webp"]
        return "img\(index).\(allowed.contains(ext) ? ext : "png")"
    }

    // MARK: - 容器与封面

    private static func rootfilePath(from data: Data) -> String? {
        final class Delegate: NSObject, XMLParserDelegate {
            var path: String?
            func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
                if elementName.split(separator: ":").last == "rootfile", path == nil {
                    path = attributeDict["full-path"]
                }
            }
        }
        let delegate = Delegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.path
    }

    private static func loadCover(opf: OPFMetadata, baseDir: URL) -> Data? {
        var coverItem: OPFManifestItem?
        if let coverID = opf.coverID {
            coverItem = opf.manifest[coverID]
        }
        if coverItem == nil {
            coverItem = opf.manifest.values.first { $0.properties.contains("cover-image") }
        }
        guard let item = coverItem else { return nil }
        let url = resolve(href: item.href, base: baseDir)
        return try? Data(contentsOf: url)
    }

    private static func resolve(href: String, base: URL) -> URL {
        let withoutFragment = href.components(separatedBy: "#").first ?? href
        let decoded = withoutFragment.removingPercentEncoding ?? withoutFragment
        return base.appendingPathComponent(decoded).standardizedFileURL
    }
}

struct OPFManifestItem {
    let id: String
    let href: String
    let mediaType: String
    let properties: String
}

struct OPFMetadata {
    var title = ""
    var author = ""
    var coverID: String?
    var manifest: [String: OPFManifestItem] = [:]
    var spine: [String] = []
}

enum OPFParser {
    static func parse(data: Data) throws -> OPFMetadata {
        final class Delegate: NSObject, XMLParserDelegate {
            var meta = OPFMetadata()
            private var buffer = ""

            func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
                let name = String(elementName.split(separator: ":").last ?? "")
                buffer = ""
                switch name {
                case "item":
                    if let id = attributeDict["id"], let href = attributeDict["href"] {
                        let item = OPFManifestItem(
                            id: id,
                            href: href,
                            mediaType: attributeDict["media-type"] ?? "",
                            properties: attributeDict["properties"] ?? ""
                        )
                        meta.manifest[id] = item
                    }
                case "itemref":
                    if let idref = attributeDict["idref"] {
                        meta.spine.append(idref)
                    }
                case "meta":
                    if attributeDict["name"] == "cover", let content = attributeDict["content"] {
                        meta.coverID = content
                    }
                default:
                    break
                }
            }

            func parser(_ parser: XMLParser, foundCharacters string: String) {
                buffer += string
            }

            func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
                let name = String(elementName.split(separator: ":").last ?? "")
                let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                if name == "title", meta.title.isEmpty {
                    meta.title = text
                } else if name == "creator", meta.author.isEmpty {
                    meta.author = text
                }
                buffer = ""
            }
        }

        let delegate = Delegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse() || !delegate.meta.manifest.isEmpty else {
            throw EPUBParserError.missingOPF
        }
        return delegate.meta
    }
}
