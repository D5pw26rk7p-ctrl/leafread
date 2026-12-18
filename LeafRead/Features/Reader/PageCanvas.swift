import SwiftUI
import UIKit
import CoreText

/// 页面上的一个高亮片段（已划线的区间）。
struct HighlightSpan: Equatable {
    let range: NSRange
    let color: UIColor
}

/// 把 CoreText 绘制的一页文本（含高亮、选区、内嵌图片）包装成 SwiftUI 视图。
struct PageCanvas: UIViewRepresentable {
    let range: NSRange
    let framesetter: CTFramesetter
    let insets: UIEdgeInsets
    let spans: [HighlightSpan]
    let selection: NSRange?

    func makeUIView(context: Context) -> PageTextView {
        let view = PageTextView()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.contentMode = .redraw
        return view
    }

    func updateUIView(_ uiView: PageTextView, context: Context) {
        uiView.configure(range: range, framesetter: framesetter, insets: insets, spans: spans, selection: selection)
    }
}

final class PageTextView: UIView {
    private var framesetter: CTFramesetter?
    private var range = NSRange(location: 0, length: 0)
    private var insets: UIEdgeInsets = .zero
    private var spans: [HighlightSpan] = []
    private var selection: NSRange?
    private var lastConfiguredSize: CGSize = .zero

    func configure(range: NSRange, framesetter: CTFramesetter, insets: UIEdgeInsets, spans: [HighlightSpan], selection: NSRange?) {
        let same = self.range == range
            && self.insets == insets
            && self.spans == spans
            && self.selection == selection
            && self.framesetter.map { CFEqual($0, framesetter) } == true
            && bounds.size == lastConfiguredSize
        guard !same else { return }
        self.range = range
        self.framesetter = framesetter
        self.insets = insets
        self.spans = spans
        self.selection = selection
        self.lastConfiguredSize = bounds.size
        setNeedsDisplay()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != lastConfiguredSize {
            lastConfiguredSize = bounds.size
            setNeedsDisplay()
        }
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext(),
              let framesetter,
              bounds.width > 1, bounds.height > 1 else { return }

        let textRect = PageGeometry.textRect(bounds: bounds.size, insets: insets)
        guard textRect.width > 1, textRect.height > 1 else { return }

        let path = CGPath(rect: textRect, transform: nil)
        let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: range.location, length: 0), path, nil)

        // 1) 高亮与选区底色：画在文字下面（此时坐标系还是 UIKit 的 y 向下，直接按矩形绘制）
        for span in spans {
            let rects = PageGeometry.rects(for: span.range, frame: frame, bounds: bounds.size, insets: insets)
            ctx.setFillColor(span.color.withAlphaComponent(0.32).cgColor)
            for r in rects {
                let rounded = r.insetBy(dx: 0, dy: -1)
                ctx.addPath(UIBezierPath(roundedRect: rounded, cornerRadius: 3).cgPath)
                ctx.fillPath()
            }
        }
        if let selection {
            let rects = PageGeometry.rects(for: selection, frame: frame, bounds: bounds.size, insets: insets)
            ctx.setFillColor(UIColor.label.withAlphaComponent(0.18).cgColor)
            for r in rects {
                let rounded = r.insetBy(dx: 0, dy: -1)
                ctx.addPath(UIBezierPath(roundedRect: rounded, cornerRadius: 3).cgPath)
                ctx.fillPath()
            }
        }

        // 2) 翻转坐标系后交给 CoreText 画文字
        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.translateBy(x: 0, y: bounds.height)
        ctx.scaleBy(x: 1, y: -1)

        CTFrameDraw(frame, ctx)
        drawAttachments(in: frame, context: ctx)

        ctx.restoreGState()
    }

    /// 遍历排版结果里的图片 run，按 run 位置把图片画出来。
    private func drawAttachments(in frame: CTFrame, context: CGContext) {
        guard let lines = CTFrameGetLines(frame) as? [CTLine] else { return }
        for line in lines {
            guard let runs = CTLineGetGlyphRuns(line) as? [CTRun] else { continue }
            for run in runs {
                let attributes = CTRunGetAttributes(run) as NSDictionary
                guard let attachment = attributes[NSAttributedString.Key.leafImageAttachment.rawValue] as? ImageAttachment else { continue }

                var position = CGPoint.zero
                CTRunGetPositions(run, CFRange(location: 0, length: 1), &position)

                let size = attachment.displaySize
                context.saveGState()
                // 当前坐标系 y 向上，图片 run 的基线在 insets.top + position.y，图片画在基线之上
                context.translateBy(x: insets.left + position.x, y: insets.top + position.y + size.height)
                context.scaleBy(x: 1, y: -1)
                attachment.image.draw(in: CGRect(origin: .zero, size: size))
                context.restoreGState()
            }
        }
    }
}
