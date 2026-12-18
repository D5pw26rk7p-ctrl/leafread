import CoreText
import CoreGraphics
import Foundation

/// 基于 CoreText 的同步分页器：把一章的富文本切成若干页的字符范围。
enum TextPaginator {
    static func paginate(framesetter: CTFramesetter, length: Int, pageSize: CGSize) -> [NSRange] {
        guard length > 0, pageSize.width > 1, pageSize.height > 1 else {
            return [NSRange(location: 0, length: max(length, 0))]
        }
        let path = CGPath(rect: CGRect(origin: .zero, size: pageSize), transform: nil)
        var pages: [NSRange] = []
        var location = 0
        var safety = 0

        while location < length && safety < 20000 {
            // length 传 0 表示一直排到字符串末尾，只取当前页能容纳的部分
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: location, length: 0), path, nil)
            let visible = CTFrameGetVisibleStringRange(frame)
            guard visible.length > 0 else { break }
            pages.append(NSRange(location: visible.location, length: visible.length))
            location = visible.location + visible.length
            safety += 1
        }

        if pages.isEmpty {
            pages.append(NSRange(location: 0, length: length))
        }
        return pages
    }
}
