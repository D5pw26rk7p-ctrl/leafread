import SwiftUI
import SwiftData

// MARK: - 阅读设置

struct ReaderSettingsSheet: View {
    @AppStorage("readerFontSize") private var fontSize = 20.0
    @AppStorage("readerLineHeight") private var lineHeight = 1.7
    @AppStorage("readerTheme") private var themeRaw = 0
    @AppStorage("readerFont") private var fontRaw = 0
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("阅读设置").font(.headline)
                Spacer()
                Button("完成") { dismiss() }
                    .font(.subheadline.weight(.medium))
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("字号").font(.subheadline)
                    Spacer()
                    Text("\(Int(fontSize)) pt").font(.caption).foregroundStyle(.secondary)
                }
                Slider(value: $fontSize, in: 14...32, step: 1)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("行距").font(.subheadline)
                    Spacer()
                    Text(String(format: "%.1f", lineHeight)).font(.caption).foregroundStyle(.secondary)
                }
                Slider(value: $lineHeight, in: 1.2...2.4, step: 0.05)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("字体").font(.subheadline)
                HStack(spacing: 8) {
                    ForEach(ReaderFont.allCases) { font in
                        Button {
                            fontRaw = font.rawValue
                        } label: {
                            Text(font.displayName)
                                .font(.footnote.weight(fontRaw == font.rawValue ? .semibold : .regular))
                                .foregroundStyle(fontRaw == font.rawValue ? Color.accentColor : Color.primary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(fontRaw == font.rawValue ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.05))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("背景").font(.subheadline)
                HStack(spacing: 10) {
                    ForEach(ReadingTheme.allCases) { theme in
                        Button {
                            themeRaw = theme.rawValue
                        } label: {
                            VStack(spacing: 6) {
                                Circle()
                                    .fill(theme.background)
                                    .frame(width: 34, height: 34)
                                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.5))
                                    .overlay(
                                        Circle()
                                            .strokeBorder(Color.accentColor, lineWidth: 2)
                                            .padding(-4)
                                            .opacity(themeRaw == theme.rawValue ? 1 : 0)
                                    )
                                Text(theme.name)
                                    .font(.caption2)
                                    .foregroundStyle(themeRaw == theme.rawValue ? Color.accentColor : Color.secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(20)
        .presentationDetents([.height(400)])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - 目录

struct TOCSheet: View {
    let chapters: [Chapter]
    let currentIndex: Int
    let onSelect: (Int) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(chapters.indices, id: \.self) { index in
                Button {
                    onSelect(index)
                    dismiss()
                } label: {
                    HStack(spacing: 10) {
                        Text(chapters[index].title)
                            .font(.subheadline)
                            .foregroundStyle(index == currentIndex ? Color.accentColor : Color.primary)
                            .lineLimit(1)
                        Spacer()
                        if index == currentIndex {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .listStyle(.plain)
            .navigationTitle("目录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - 书内搜索

struct SearchSheet: View {
    let chapters: [Chapter]
    let onSelect: (BookSearchResult) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [BookSearchResult] = []
    @State private var searchedQuery = ""
    @State private var isSearching = false
    @State private var searchTask: Task<Void, Never>?

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Group {
                if chapters.isEmpty {
                    ContentUnavailableView(
                        "正文尚未加载",
                        systemImage: "book",
                        description: Text("等书籍内容加载完成后再试。")
                    )
                } else if trimmedQuery.isEmpty {
                    ContentUnavailableView(
                        "搜索全书",
                        systemImage: "magnifyingglass",
                        description: Text("输入关键词，查找当前书籍正文中的所有匹配位置，点击结果即可跳转。")
                    )
                } else if results.isEmpty && isSearching {
                    ProgressView("正在搜索…")
                } else if results.isEmpty {
                    ContentUnavailableView.search(text: searchedQuery.isEmpty ? trimmedQuery : searchedQuery)
                } else {
                    List {
                        Section {
                            ForEach(results) { result in
                                Button {
                                    onSelect(result)
                                } label: {
                                    resultRow(result)
                                }
                                .buttonStyle(.plain)
                            }
                        } header: {
                            Text(resultHeader)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("书内搜索")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "输入关键词")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        .onChange(of: query) { _, _ in
            scheduleSearch()
        }
        .onDisappear {
            searchTask?.cancel()
        }
    }

    private var resultHeader: String {
        if results.count >= BookSearcher.maxResults {
            return "找到超过 \(BookSearcher.maxResults) 处，仅显示前 \(BookSearcher.maxResults) 处"
        }
        return "找到 \(results.count) 处"
    }

    private func resultRow(_ result: BookSearchResult) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(result.chapterTitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            snippetText(result)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// 把片段拆成「前文 + 高亮关键词 + 后文」三段拼接，避免富文本下标换算。
    private func snippetText(_ result: BookSearchResult) -> Text {
        let ns = result.snippet as NSString
        guard result.matchLength > 0,
              result.matchLocation >= 0,
              result.matchLocation + result.matchLength <= ns.length else {
            return Text(result.snippet)
        }
        let prefix = ns.substring(to: result.matchLocation)
        let hit = ns.substring(with: NSRange(location: result.matchLocation, length: result.matchLength))
        let suffix = ns.substring(from: result.matchLocation + result.matchLength)
        return Text(prefix) + Text(hit).foregroundColor(DS.accent).bold() + Text(suffix)
    }

    /// 输入停顿 220ms 后在后台线程搜索，避免每敲一个字都全量扫描。
    private func scheduleSearch() {
        searchTask?.cancel()
        let keyword = trimmedQuery
        guard !keyword.isEmpty else {
            results = []
            searchedQuery = ""
            isSearching = false
            return
        }
        isSearching = true
        let chapters = self.chapters
        searchTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            let found = await Task.detached(priority: .userInitiated) {
                BookSearcher.search(chapters: chapters, query: keyword)
            }.value
            guard !Task.isCancelled else { return }
            results = found
            searchedQuery = keyword
            isSearching = false
        }
    }
}

// MARK: - 划线、书签与笔记

struct NotesSheet: View {
    let highlights: [Highlight]
    let bookmarks: [Bookmark]
    let chapterTitles: [String]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if highlights.isEmpty && bookmarks.isEmpty {
                    ContentUnavailableView(
                        "还没有划线或书签",
                        systemImage: "highlighter",
                        description: Text("长按正文选中句子即可划线、写笔记；点击右上角书签按钮可记录当前页。")
                    )
                } else {
                    List {
                        if !highlights.isEmpty {
                            Section("划线") {
                                ForEach(highlights) { highlight in
                                    HighlightRow(highlight: highlight, chapterTitle: chapterTitle(for: highlight.chapterIndex))
                                }
                                .onDelete { indexSet in
                                    for index in indexSet {
                                        context.delete(highlights[index])
                                    }
                                    try? context.save()
                                }
                            }
                        }
                        if !bookmarks.isEmpty {
                            Section("书签") {
                                ForEach(bookmarks) { bookmark in
                                    BookmarkRow(bookmark: bookmark, chapterTitle: chapterTitle(for: bookmark.chapterIndex))
                                }
                                .onDelete { indexSet in
                                    for index in indexSet {
                                        context.delete(bookmarks[index])
                                    }
                                    try? context.save()
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("划线 · 书签 · 笔记")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        try? context.save()
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func chapterTitle(for index: Int) -> String {
        chapterTitles.indices.contains(index) ? chapterTitles[index] : "第 \(index + 1) 章"
    }
}

struct HighlightRow: View {
    @Bindable var highlight: Highlight
    let chapterTitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(chapterTitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(highlight.text)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .lineLimit(6)
            TextField("写下想法…", text: $highlight.note, axis: .vertical)
                .font(.footnote)
                .lineLimit(1...4)
            Text(highlight.createdAt.formatted(date: .abbreviated, time: .shortened))
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.leading, 14)
        .padding(.vertical, 4)
        .background(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(Color(uiColor: highlight.color.uiColor))
                .frame(width: 4)
        }
    }
}

struct BookmarkRow: View {
    @Bindable var bookmark: Bookmark
    let chapterTitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(chapterTitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if !bookmark.snippet.isEmpty {
                Text("「\(bookmark.snippet)」")
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }
            TextField("写下想法…", text: $bookmark.note, axis: .vertical)
                .font(.footnote)
                .lineLimit(1...4)
            Text(bookmark.createdAt.formatted(date: .abbreviated, time: .shortened))
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - 脚注弹窗

/// 当前打开的脚注（`sheet(item:)` 需要 Identifiable）。
struct FootnoteItem: Identifiable, Equatable {
    let id = UUID()
    let text: String
}

struct FootnoteSheet: View {
    let text: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("注释", systemImage: "text.book.closed")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Button("完成") { dismiss() }
                    .font(.subheadline.weight(.medium))
            }

            ScrollView {
                Text(text)
                    .font(.callout)
                    .lineSpacing(5)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        }
        .padding(20)
        .presentationDetents([.height(240), .medium])
        .presentationDragIndicator(.visible)
        .presentationBackground(.ultraThinMaterial)
    }
}

// MARK: - 划线笔记编辑

struct HighlightNoteSheet: View {
    @Bindable var highlight: Highlight
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("「\(highlight.text)」")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(5)
                    .padding(.leading, 14)
                    .background(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(Color(uiColor: highlight.color.uiColor))
                            .frame(width: 4)
                    }
                TextField("写下想法…", text: $highlight.note, axis: .vertical)
                    .lineLimit(4...8)
                    .focused($focused)
                    .padding(12)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Spacer(minLength: 0)
            }
            .padding(20)
            .navigationTitle("划线笔记")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        try? context.save()
                        dismiss()
                    }
                    .font(.subheadline.weight(.medium))
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .onAppear { focused = true }
    }
}
