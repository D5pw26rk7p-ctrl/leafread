import Foundation
import SwiftUI
import UIKit
import CoreText
import Observation

@Observable
final class ReaderViewModel {
    let bookID: UUID
    let folderName: String

    private(set) var chapters: [Chapter] = []
    private(set) var chapterIndex = 0
    private(set) var pages: [NSRange] = []
    private(set) var pageIndex = 0
    private(set) var attributed: NSAttributedString?
    private(set) var framesetter: CTFramesetter?
    private(set) var isLoading = true
    private(set) var errorMessage: String?

    private var pageSize: CGSize = .zero
    private var style = ReaderStyle()

    init(bookID: UUID, folderName: String) {
        self.bookID = bookID
        self.folderName = folderName
    }

    var currentChapter: Chapter? {
        chapters.indices.contains(chapterIndex) ? chapters[chapterIndex] : nil
    }

    var currentPageStartOffset: Int {
        pages.indices.contains(pageIndex) ? pages[pageIndex].location : 0
    }

    var canGoNext: Bool { pageIndex < pages.count - 1 || chapterIndex < chapters.count - 1 }
    var canGoPrev: Bool { pageIndex > 0 || chapterIndex > 0 }

    func load() {
        guard chapters.isEmpty, errorMessage == nil else { return }
        do {
            let content = try BookContentStore.shared.loadContent(folderName: folderName)
            chapters = content.chapters
            isLoading = false
        } catch {
            errorMessage = "书籍内容读取失败，请重新导入。"
            isLoading = false
        }
    }

    /// 页面尺寸或排版样式变化时重新分页，并尽量停留在原来的字符位置。
    func updateLayout(size: CGSize, style: ReaderStyle, initialChapter: Int, initialOffset: Int) {
        guard !chapters.isEmpty, size.width > 60, size.height > 60 else { return }
        let firstTime = pageSize == .zero
        guard firstTime || size != pageSize || style != self.style else { return }

        let targetChapter = firstTime ? min(max(initialChapter, 0), chapters.count - 1) : chapterIndex
        let targetOffset = firstTime ? initialOffset : currentPageStartOffset
        pageSize = size
        self.style = style
        paginate(chapter: targetChapter, keepingOffset: targetOffset)
    }

    func paginate(chapter index: Int, keepingOffset offset: Int) {
        guard chapters.indices.contains(index), pageSize.width > 1, pageSize.height > 1 else { return }
        chapterIndex = index
        let chapter = chapters[index]
        let images = loadImages(for: chapter)
        let attr = ReaderTextBuilder.attributedString(
            for: chapter,
            style: style,
            maxWidth: pageSize.width,
            maxImageHeight: pageSize.height * 0.62,
            images: images
        )
        let fs = CTFramesetterCreateWithAttributedString(attr)
        let ranges = TextPaginator.paginate(framesetter: fs, length: attr.length, pageSize: pageSize)
        attributed = attr
        framesetter = fs
        pages = ranges
        if let idx = ranges.lastIndex(where: { $0.location <= offset }) {
            pageIndex = idx
        } else {
            pageIndex = 0
        }
    }

    func nextPage() {
        if pageIndex < pages.count - 1 {
            pageIndex += 1
        } else if chapterIndex < chapters.count - 1 {
            paginate(chapter: chapterIndex + 1, keepingOffset: 0)
        }
    }

    func prevPage() {
        if pageIndex > 0 {
            pageIndex -= 1
        } else if chapterIndex > 0 {
            paginate(chapter: chapterIndex - 1, keepingOffset: .max)
        }
    }

    /// 跳转到指定章节的指定字符位置（会定位到包含该位置的那一页）。
    func jump(toChapter index: Int, offset: Int = 0) {
        paginate(chapter: index, keepingOffset: offset)
    }

    /// 当前页开头的一段原文摘录（用于书签）。
    func snippet(atOffset offset: Int, length: Int = 56) -> String {
        guard let chapter = currentChapter else { return "" }
        let ns = chapter.text as NSString
        guard offset >= 0, offset < ns.length else { return "" }
        let end = min(ns.length, offset + length)
        return plainText(in: NSRange(location: offset, length: end - offset), chapterText: chapter.text)
            .replacingOccurrences(of: "\n", with: " ")
    }

    /// 查询某个字符位置是否是脚注引用，是则返回注释正文。
    func footnote(at index: Int) -> String? {
        guard let attributed, index >= 0, index < attributed.length else { return nil }
        return attributed.attribute(.leafFootnote, at: index, effectiveRange: nil) as? String
    }

    /// 把章节纯文本中的区间转成可读文字：去掉图片占位符并压缩空白。
    func plainText(in range: NSRange, chapterText: String) -> String {
        let ns = chapterText as NSString
        let start = min(max(range.location, 0), ns.length)
        let end = min(max(range.location + range.length, start), ns.length)
        let raw = ns.substring(with: NSRange(location: start, length: end - start))
        return raw
            .replacingOccurrences(of: "\u{FFFC}", with: "")
            .replacingOccurrences(of: "[\\t \u{00A0}]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\n{2,}", with: "\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func loadImages(for chapter: Chapter) -> [String: UIImage] {
        guard let blocks = chapter.blocks else { return [:] }
        var result: [String: UIImage] = [:]
        for block in blocks where block.isImage {
            let url = BookContentStore.shared.imageURL(folderName: folderName, name: block.text)
            if let image = UIImage(contentsOfFile: url.path) {
                result[block.text] = image
            }
        }
        return result
    }
}
