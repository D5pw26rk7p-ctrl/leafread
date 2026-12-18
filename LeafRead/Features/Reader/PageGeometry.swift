import CoreGraphics
import CoreText
import UIKit

/// 把 CoreText 的排版结果换算成 UIKit 坐标（原点左上、y 向下），供绘制与手势命中共用。
enum PageGeometry {
    static func textRect(bounds: CGSize, insets: UIEdgeInsets) -> CGRect {
        CGRect(
            x: insets.left,
            y: insets.top,
            width: max(bounds.width - insets.left - insets.right, 1),
            height: max(bounds.height - insets.top - insets.bottom, 1)
        )
    }

    static func makeFrame(framesetter: CTFramesetter, range: NSRange, bounds: CGSize, insets: UIEdgeInsets) -> CTFrame {
        let path = CGPath(rect: textRect(bounds: bounds, insets: insets), transform: nil)
        return CTFramesetterCreateFrame(framesetter, CFRange(location: range.location, length: 0), path, nil)
    }

    private static func lineOrigins(of frame: CTFrame) -> ([CTLine], [CGPoint]) {
        guard let lines = CTFrameGetLines(frame) as? [CTLine], !lines.isEmpty else { return ([], []) }
        var origins = [CGPoint](repeating: .zero, count: lines.count)
        CTFrameGetLineOrigins(frame, CFRange(location: 0, length: 0), &origins)
        return (lines, origins)
    }

    /// 计算某个字符区间在页面上的若干高亮矩形（每行一个）。
    static func rects(for range: NSRange, frame: CTFrame, bounds: CGSize, insets: UIEdgeInsets) -> [CGRect] {
        guard range.length > 0 else { return [] }
        let (lines, origins) = lineOrigins(of: frame)
        guard !lines.isEmpty else { return [] }

        let textHeight = bounds.height - insets.top - insets.bottom
        let rangeEnd = range.location + range.length
        var result: [CGRect] = []

        for (index, line) in lines.enumerated() {
            let lineRange = CTLineGetStringRange(line)
            let lineStart = lineRange.location
            let lineEnd = lineRange.location + lineRange.length
            let start = max(range.location, lineStart)
            let end = min(rangeEnd, lineEnd)
            guard start < end else { continue }

            let x1 = CTLineGetOffsetForStringIndex(line, start, nil)
            let x2 = CTLineGetOffsetForStringIndex(line, end, nil)
            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            let lineWidth = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
            let origin = origins[index]

            let left = min(x1, x2)
            let right = max(min(max(x1, x2), lineWidth), left + 1)
            let baselineY = insets.top + textHeight - origin.y
            let rect = CGRect(
                x: insets.left + origin.x + left,
                y: baselineY - ascent,
                width: max(right - left, 1),
                height: max(ascent + descent, 1)
            )
            result.append(rect)
        }
        return result
    }

    /// 触点命中的字符索引（绝对索引），被 clamp 限制在页面范围内。
    static func characterIndex(at point: CGPoint, frame: CTFrame, bounds: CGSize, insets: UIEdgeInsets, clamp: NSRange) -> Int {
        let (lines, origins) = lineOrigins(of: frame)
        guard !lines.isEmpty else { return clamp.location }

        let textHeight = bounds.height - insets.top - insets.bottom
        let localX = point.x - insets.left
        let localY = insets.top + textHeight - point.y

        var bestIndex = 0
        var bestDistance = CGFloat.greatestFiniteMagnitude

        for (index, line) in lines.enumerated() {
            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
            let origin = origins[index]

            let top = origin.y + ascent
            let bottom = origin.y - descent
            let distance: CGFloat
            if localY > top {
                distance = localY - top
            } else if localY < bottom {
                distance = bottom - localY
            } else {
                distance = 0
            }
            if distance < bestDistance {
                bestDistance = distance
                bestIndex = index
            }
        }

        let line = lines[bestIndex]
        let origin = origins[bestIndex]
        var index = CTLineGetStringIndexForPosition(line, CGPoint(x: localX - origin.x, y: 0))
        if index == kCFNotFound {
            index = clamp.location
        }
        let upper = clamp.location + clamp.length
        return min(max(index, clamp.location), upper)
    }
}
