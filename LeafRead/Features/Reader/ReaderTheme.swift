import SwiftUI
import UIKit

/// 阅读配色主题（原创配色）。
enum ReadingTheme: Int, CaseIterable, Identifiable {
    case paper = 0
    case sepia
    case dark
    case night

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .paper: return "纸白"
        case .sepia: return "护眼"
        case .dark: return "深灰"
        case .night: return "夜间"
        }
    }

    var background: Color {
        switch self {
        case .paper: return Color(red: 0.96, green: 0.95, blue: 0.91)
        case .sepia: return Color(red: 0.93, green: 0.88, blue: 0.78)
        case .dark: return Color(red: 0.11, green: 0.11, blue: 0.12)
        case .night: return .black
        }
    }

    var textColor: UIColor {
        switch self {
        case .paper: return UIColor(red: 0.17, green: 0.16, blue: 0.14, alpha: 1)
        case .sepia: return UIColor(red: 0.28, green: 0.21, blue: 0.14, alpha: 1)
        case .dark: return UIColor(red: 0.78, green: 0.78, blue: 0.80, alpha: 1)
        case .night: return UIColor(red: 0.66, green: 0.66, blue: 0.68, alpha: 1)
        }
    }

    var secondaryText: Color {
        switch self {
        case .paper: return Color.black.opacity(0.42)
        case .sepia: return Color(red: 0.28, green: 0.21, blue: 0.14).opacity(0.55)
        case .dark: return Color.white.opacity(0.45)
        case .night: return Color.white.opacity(0.38)
        }
    }

    var isDark: Bool { self == .dark || self == .night }
}
