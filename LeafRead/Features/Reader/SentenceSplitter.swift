import Foundation

/// 中文/英文断句：把触点所在字符扩展成一句完整的句子，作为划线的初始选区。
enum SentenceSplitter {
    private static let terminators: Set<unichar> = Set("。！？!?；;…\n".utf16)
    private static let closers: Set<unichar> = Set("”’」』）)】》\"'".utf16)
    private static let whitespace: Set<unichar> = [32, 9, 10, 13, 0x3000]

    static func sentenceRange(around index: Int, in text: NSString, limitedTo limit: NSRange) -> NSRange {
        let length = text.length
        guard length > 0 else { return NSRange(location: 0, length: 0) }

        let limitStart = min(max(limit.location, 0), length)
        let limitEnd = min(max(limit.location + limit.length, limitStart), length)
        guard limitStart < limitEnd else { return NSRange(location: limitStart, length: 0) }

        var idx = min(max(index, limitStart), limitEnd - 1)
        // 跳过空白与换行，落在真正的文字上
        while idx < limitEnd, whitespace.contains(text.character(at: idx)) {
            idx += 1
        }
        if idx >= limitEnd { idx = limitEnd - 1 }

        // 向前找句子起点
        var start = idx
        while start > limitStart {
            let previous = text.character(at: start - 1)
            if terminators.contains(previous) { break }
            start -= 1
        }
        while start < idx, whitespace.contains(text.character(at: start)) {
            start += 1
        }

        // 向后找句子终点（含终止符与其后的右引号）
        var end = idx
        while end < limitEnd {
            let current = text.character(at: end)
            end += 1
            if terminators.contains(current) { break }
        }
        while end < limitEnd, closers.contains(text.character(at: end)) {
            end += 1
        }

        if end <= start { end = min(start + 1, limitEnd) }
        return NSRange(location: start, length: end - start)
    }
}
