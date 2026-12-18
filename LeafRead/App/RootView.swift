import SwiftUI

struct RootView: View {
    @AppStorage("appearanceMode") private var appearanceMode = 0

    var body: some View {
        TabView {
            LibraryView()
                .tabItem { Label("书架", systemImage: "books.vertical") }
            StatsView()
                .tabItem { Label("统计", systemImage: "chart.bar.xaxis") }
            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape") }
        }
        .tint(DS.accent)
        .preferredColorScheme(preferredScheme)
    }

    private var preferredScheme: ColorScheme? {
        switch appearanceMode {
        case 1: return .light
        case 2: return .dark
        default: return nil
        }
    }
}
