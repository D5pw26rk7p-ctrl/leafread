import SwiftUI

/// 液态玻璃兼容层：
/// - iOS 26 及以上且使用 Xcode 26（Swift 6.2）编译：使用系统 Liquid Glass 材质（`glassEffect`）。
/// - iOS 17 – 25：回退到 `.ultraThinMaterial` + 细描边。
/// - 用 Xcode 16 及更早版本编译时，`glassEffect` 尚不存在，通过 `#if compiler(>=6.2)` 自动走回退分支，无需手动改代码。
extension View {
    @ViewBuilder
    func glassSurface(cornerRadius: CGFloat = 24) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            fallbackSurface(cornerRadius: cornerRadius)
        }
        #else
        fallbackSurface(cornerRadius: cornerRadius)
        #endif
    }

    @ViewBuilder
    func glassCircle() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: Circle())
        } else {
            fallbackCircle()
        }
        #else
        fallbackCircle()
        #endif
    }

    /// iOS 17 – 25 或旧版 Xcode 的毛玻璃回退：半透明材质 + 极细描边。
    private func fallbackSurface(cornerRadius: CGFloat) -> some View {
        self
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
            )
    }

    private func fallbackCircle() -> some View {
        self
            .background(.ultraThinMaterial, in: Circle())
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
    }
}
