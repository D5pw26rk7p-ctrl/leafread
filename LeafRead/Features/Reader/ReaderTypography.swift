import UIKit
import CoreText

// MARK: - 字体与样式

enum ReaderFont: Int, CaseIterable, Identifiable {
    case songti = 0
    case system
    case kaiti
    case pingfang

    var id: Int { rawValue }

    var displayName: String {
        switch self {
        case .songti: return "宋体"
        case .system: return "系统"
        case .kaiti: return "楷体"
        case .pingfang: return "黑体"
        }
    }

    func uiFont(size: CGFloat) -> UIFont {
        let candidates: [String]
        switch self {
        case .songti: candidates = ["STSongti-SC-Regular", "Songti SC", "STSong"]
        case .system: candidates = []
        case .kaiti: candidates = ["STKaitiSC-Regular", "Kaiti SC", "STKaiti"]
        case .pingfang: candidates = ["PingFangSC-Regular", "PingFang SC"]
        }
        for name in candidates {
            if let font = UIFont(name: name, size: size) { return font }
        }
        return .systemFont(ofSize: size)
    }
}

struct ReaderStyle: Equatable {
    var fontSize: CGFloat = 20
    /// 行高倍数
    var lineSpacingFactor: CGFloat = 1.7
    var theme: ReadingTheme = .paper
    var fontFamily: ReaderFont = .songti
}

// MARK: - 图片附件（CoreText run delegate）

/// 挂在富文本上的图片附件：CTRunDelegate 通过 refCon 读取它的尺寸来占位，
/// 绘制阶段再按名字从属性里取回图片画出来。
final class ImageAttachment: NSObject {
    let image: UIImage
    let displaySize: CGSize
    let name: String

    init(image: UIImage, displaySize: CGSize, name: String) {
        self.image = image
        self.displaySize = displaySize
        self.name = name
    }
}

extension NSAttributedString.Key {
    static let leafImageAttachment = NSAttributedString.Key("LeafRead.ImageAttachment")
    /// 脚注引用标记上挂的注释正文
    static let leafFootnote = NSAttributedString.Key("LeafRead.Footnote")
}

// MARK: - 富文本构造

enum ReaderTextBuilder {
    private static let runDelegateCallbacks = CTRunDelegateCallbacks(
        version: kCTRunDelegateVersion1,
        dealloc: { _ in },
        getAscent: { ref in
            Unmanaged<ImageAttachment>.fromOpaque(ref).takeUnretainedValue().displaySize.height
        },
        getDescent: { _ in 0 },
        getWidth: { ref in
            Unmanaged<ImageAttachment>.fromOpaque(ref).takeUnretainedValue().displaySize.width
        }
    )

    // MARK: 段落属性

    private static func paragraphStyle(
        style: ReaderStyle,
        lineHeight: CGFloat? = nil,
        spacing: CGFloat? = nil,
        spacingBefore: CGFloat = 0,
        firstLineIndent: CGFloat? = nil,
        headIndent: CGFloat = 0,
        tailIndent: CGFloat = 0,
        alignment: NSTextAlignment = .natural
    ) -> NSParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.lineHeightMultiple = lineHeight ?? style.lineSpacingFactor
        p.paragraphSpacing = spacing ?? style.fontSize * 0.55
        p.paragraphSpacingBefore = spacingBefore
        p.firstLineHeadIndent = firstLineIndent ?? style.fontSize * 2
        p.headIndent = headIndent
        p.tailIndent = tailIndent
        p.lineBreakMode = .byWordWrapping
        p.alignment = alignment
        return p
    }

    static func bodyAttributes(_ style: ReaderStyle) -> [NSAttributedString.Key: Any] {
        [
            .font: style.fontFamily.uiFont(size: style.fontSize),
            .paragraphStyle: paragraphStyle(style: style),
            .foregroundColor: style.theme.textColor,
            .kern: 0.3
        ]
    }

    private static func headingFont(_ style: ReaderStyle, level: Int) -> UIFont {
        let scale: CGFloat = level == 1 ? 1.40 : (level == 2 ? 1.24 : 1.12)
        let size = max((style.fontSize * scale).rounded(), style.fontSize + 2)
        return UIFont.systemFont(ofSize: size, weight: .semibold)
    }

    private static func headingAttributes(_ style: ReaderStyle, level: Int) -> [NSAttributedString.Key: Any] {
        let font = headingFont(style, level: level)
        let p = paragraphStyle(
            style: style,
            lineHeight: min(style.lineSpacingFactor, 1.35),
            spacing: style.fontSize * 0.5,
            spacingBefore: style.fontSize * 0.7,
            firstLineIndent: 0
        )
        return [.font: font, .paragraphStyle: p, .foregroundColor: style.theme.textColor]
    }

    private static func quoteAttributes(_ style: ReaderStyle) -> [NSAttributedString.Key: Any] {
        let p = paragraphStyle(
            style: style,
            firstLineIndent: style.fontSize * 1.2,
            headIndent: style.fontSize * 1.2,
            tailIndent: -style.fontSize * 0.8
        )
        return [
            .font: style.fontFamily.uiFont(size: style.fontSize * 0.95),
            .paragraphStyle: p,
            .foregroundColor: style.theme.textColor.withAlphaComponent(0.82),
            .kern: 0.3
        ]
    }

    // MARK: 入口

    /// 纯文本章节（TXT 或旧数据）。
    static func attributedString(for text: String, style: ReaderStyle) -> NSAttributedString {
        NSAttributedString(string: text, attributes: bodyAttributes(style))
    }

    /// 富文本章节：按块排版，支持标题、引用与内嵌图片。
    static func attributedString(
        for chapter: Chapter,
        style: ReaderStyle,
        maxWidth: CGFloat,
        maxImageHeight: CGFloat,
        images: [String: UIImage]
    ) -> NSAttributedString {
        guard let blocks = chapter.blocks, !blocks.isEmpty else {
            return attributedString(for: chapter.text, style: style)
        }

        let result = NSMutableAttributedString()
        for (index, block) in blocks.enumerated() {
            let piece = attributedPiece(for: block, style: style, maxWidth: maxWidth, maxImageHeight: maxImageHeight, images: images)
            result.append(piece)
            if index < blocks.count - 1 {
                // 分隔换行使用该块的基础段落属性：不带图片占位、脚注上标等行内属性
                result.append(NSAttributedString(string: "\n", attributes: separatorAttributes(for: block, style: style)))
            }
        }
        return result
    }

    /// 块与块之间换行符的段落属性。
    private static func separatorAttributes(for block: ChapterBlock, style: ReaderStyle) -> [NSAttributedString.Key: Any] {
        switch block.kind {
        case .heading1: return headingAttributes(style, level: 1)
        case .heading2: return headingAttributes(style, level: 2)
        case .heading3: return headingAttributes(style, level: 3)
        case .quote: return quoteAttributes(style)
        default: return bodyAttributes(style)
        }
    }

    private static func attributedPiece(
        for block: ChapterBlock,
        style: ReaderStyle,
        maxWidth: CGFloat,
        maxImageHeight: CGFloat,
        images: [String: UIImage]
    ) -> NSAttributedString {
        switch block.kind {
        case .paragraph:
            return textPiece(
                for: block,
                base: bodyAttributes(style),
                baseFont: style.fontFamily.uiFont(size: style.fontSize),
                style: style
            )
        case .heading1:
            return textPiece(for: block, base: headingAttributes(style, level: 1), baseFont: headingFont(style, level: 1), style: style)
        case .heading2:
            return textPiece(for: block, base: headingAttributes(style, level: 2), baseFont: headingFont(style, level: 2), style: style)
        case .heading3:
            return textPiece(for: block, base: headingAttributes(style, level: 3), baseFont: headingFont(style, level: 3), style: style)
        case .quote:
            return textPiece(
                for: block,
                base: quoteAttributes(style),
                baseFont: style.fontFamily.uiFont(size: style.fontSize * 0.95),
                style: style
            )
        case .image:
            if let piece = imageAttributedString(name: block.text, style: style, maxWidth: maxWidth, maxImageHeight: maxImageHeight, images: images) {
                return piece
            }
            return NSAttributedString(string: "［图片］", attributes: bodyAttributes(style))
        }
    }

    // MARK: - 行内样式（加粗 / 斜体 / 脚注）

    /// 按 `block.runs` 生成带行内样式的富文本；没有 runs 时退回纯文本。
    private static func textPiece(
        for block: ChapterBlock,
        base: [NSAttributedString.Key: Any],
        baseFont: UIFont,
        style: ReaderStyle
    ) -> NSAttributedString {
        guard let runs = block.runs, !runs.isEmpty else {
            return NSAttributedString(string: block.text, attributes: base)
        }
        let result = NSMutableAttributedString()
        let markerColor = footnoteColor(style.theme)

        for run in runs {
            if let note = run.footnote {
                var attrs = base
                attrs[.font] = baseFont.withSize(max((baseFont.pointSize * 0.66).rounded(), 9))
                attrs[.baselineOffset] = baseFont.pointSize * 0.40
                attrs[.foregroundColor] = markerColor
                attrs[.kern] = 0
                attrs[.leafFootnote] = note
                result.append(NSAttributedString(string: run.text, attributes: attrs))
            } else if run.bold || run.italic {
                var attrs = base
                let resolved = adjustedFont(baseFont, bold: run.bold, italic: run.italic)
                attrs[.font] = resolved.font
                // 字体族缺少粗体/斜体字重时用合成方式兜底
                if resolved.syntheticBold { attrs[.strokeWidth] = -2.5 }
                if resolved.syntheticItalic { attrs[.obliqueness] = 0.18 }
                result.append(NSAttributedString(string: run.text, attributes: attrs))
            } else {
                result.append(NSAttributedString(string: run.text, attributes: base))
            }
        }
        return result
    }

    /// 在基础字体上叠加粗体 / 斜体；返回实际拿到的字体以及是否需要合成兜底。
    private static func adjustedFont(_ base: UIFont, bold: Bool, italic: Bool) -> (font: UIFont, syntheticBold: Bool, syntheticItalic: Bool) {
        var traits = base.fontDescriptor.symbolicTraits
        if bold { traits.insert(.traitBold) }
        if italic { traits.insert(.traitItalic) }
        let candidate = base.fontDescriptor.withSymbolicTraits(traits)
            .map { UIFont(descriptor: $0, size: base.pointSize) } ?? base
        let got = candidate.fontDescriptor.symbolicTraits
        let syntheticBold = bold && !got.contains(.traitBold)
        let syntheticItalic = italic && !got.contains(.traitItalic)
        return (candidate, syntheticBold, syntheticItalic)
    }

    private static func footnoteColor(_ theme: ReadingTheme) -> UIColor {
        if theme.isDark {
            return UIColor(red: 0.56, green: 0.78, blue: 1.0, alpha: 1)
        }
        return UIColor(red: 0.16, green: 0.45, blue: 0.72, alpha: 1)
    }

    private static func imageAttributedString(
        name: String,
        style: ReaderStyle,
        maxWidth: CGFloat,
        maxImageHeight: CGFloat,
        images: [String: UIImage]
    ) -> NSAttributedString? {
        guard let image = images[name], image.size.width > 0, image.size.height > 0 else { return nil }
        let natural = image.size
        let safeMaxWidth = max(maxWidth, 40)
        let safeMaxHeight = max(maxImageHeight, 60)
        let scale = min(safeMaxWidth / natural.width, safeMaxHeight / natural.height, 1)
        let display = CGSize(
            width: max((natural.width * scale).rounded(), 1),
            height: max((natural.height * scale).rounded(), 1)
        )

        let attachment = ImageAttachment(image: image, displaySize: display, name: name)
        let p = NSMutableParagraphStyle()
        p.alignment = .center
        p.lineHeightMultiple = 1.0
        p.paragraphSpacingBefore = style.fontSize * 0.4
        p.paragraphSpacing = style.fontSize * 0.5
        p.firstLineHeadIndent = 0
        p.headIndent = 0
        p.lineBreakMode = .byWordWrapping

        let attrs: [NSAttributedString.Key: Any] = [
            .paragraphStyle: p,
            .font: UIFont.systemFont(ofSize: 4),
            .foregroundColor: style.theme.textColor
        ]
        var callbacks = runDelegateCallbacks
        let delegate: CTRunDelegate? = withUnsafePointer(to: &callbacks) { pointer in
            CTRunDelegateCreate(pointer, Unmanaged.passUnretained(attachment).toOpaque())
        }
        guard let delegate else { return nil }

        let piece = NSMutableAttributedString(string: "\u{FFFC}", attributes: attrs)
        piece.addAttribute(
            NSAttributedString.Key(kCTRunDelegateAttributeName as String),
            value: delegate,
            range: NSRange(location: 0, length: 1)
        )
        piece.addAttribute(.leafImageAttachment, value: attachment, range: NSRange(location: 0, length: 1))
        return piece
    }
}
