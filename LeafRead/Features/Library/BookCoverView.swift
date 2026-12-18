import SwiftUI
import UIKit

/// 封面视图：有内嵌封面则显示，否则用标题生成一张原创的纯色书封。
struct BookCoverView: View {
    let book: Book

    private static let palette: [Color] = [
        Color(red: 0.22, green: 0.40, blue: 0.35),
        Color(red: 0.46, green: 0.32, blue: 0.26),
        Color(red: 0.25, green: 0.32, blue: 0.47),
        Color(red: 0.42, green: 0.28, blue: 0.38),
        Color(red: 0.34, green: 0.36, blue: 0.24)
    ]

    var body: some View {
        ZStack {
            if let data = book.coverData, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholder
            }
        }
        .clipped()
    }

    private var placeholder: some View {
        let seed = book.title.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        let color = Self.palette[seed % Self.palette.count]
        return ZStack {
            LinearGradient(colors: [color, color.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 6) {
                Text(String(book.title.prefix(1)))
                    .font(.system(size: 34, weight: .semibold, design: .serif))
                    .foregroundStyle(.white.opacity(0.92))
                Text(book.title)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.78))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
            }
        }
    }
}
