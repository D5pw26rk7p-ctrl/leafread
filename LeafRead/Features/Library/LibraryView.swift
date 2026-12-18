import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// 书架筛选：全部 / 在读（打开过且未读完）/ 已读完
enum LibraryFilter: String, CaseIterable, Identifiable {
    case all
    case reading
    case finished

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .reading: return "在读"
        case .finished: return "已读完"
        }
    }
}

/// 书架排序方式
enum LibrarySort: String, CaseIterable, Identifiable {
    case recent
    case added
    case title
    case progress

    var id: String { rawValue }

    var title: String {
        switch self {
        case .recent: return "最近阅读"
        case .added: return "最近添加"
        case .title: return "书名"
        case .progress: return "阅读进度"
        }
    }

    var icon: String {
        switch self {
        case .recent: return "clock"
        case .added: return "calendar"
        case .title: return "textformat"
        case .progress: return "chart.bar"
        }
    }
}

struct LibraryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Book.lastOpenedAt, order: .reverse) private var books: [Book]

    @State private var showImporter = false
    @State private var readingBook: Book?
    @State private var pendingDelete: Book?
    @State private var errorMessage: String?
    @State private var importStatus: ImportStatus?
    @State private var searchText = ""
    @AppStorage("libraryFilterRaw") private var filterRaw = LibraryFilter.all.rawValue
    @AppStorage("librarySortRaw") private var sortRaw = LibrarySort.recent.rawValue

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 16)]

    private var activeFilter: LibraryFilter { LibraryFilter(rawValue: filterRaw) ?? .all }
    private var activeSort: LibrarySort { LibrarySort(rawValue: sortRaw) ?? .recent }

    /// 按筛选、搜索词与排序方式得到的展示列表
    private var displayedBooks: [Book] {
        let keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = books.filter { book in
            let matchesFilter: Bool
            switch activeFilter {
            case .all:
                matchesFilter = true
            case .reading:
                matchesFilter = !book.finished && book.lastOpenedAt != nil
            case .finished:
                matchesFilter = book.finished
            }
            guard matchesFilter else { return false }
            guard !keyword.isEmpty else { return true }
            return book.title.lowercased().contains(keyword) || book.author.lowercased().contains(keyword)
        }

        switch activeSort {
        case .recent:
            return filtered.sorted { ($0.lastOpenedAt ?? .distantPast) > ($1.lastOpenedAt ?? .distantPast) }
        case .added:
            return filtered.sorted { $0.addedAt > $1.addedAt }
        case .title:
            return filtered.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .progress:
            return filtered.sorted { $0.progress > $1.progress }
        }
    }

    private func count(for filter: LibraryFilter) -> Int {
        switch filter {
        case .all:
            return books.count
        case .reading:
            return books.filter { !$0.finished && $0.lastOpenedAt != nil }.count
        case .finished:
            return books.filter { $0.finished }.count
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if books.isEmpty {
                    emptyState
                } else {
                    VStack(spacing: 0) {
                        headerBar
                        if displayedBooks.isEmpty {
                            noResultState
                        } else {
                            LazyVGrid(columns: columns, alignment: .leading, spacing: 22) {
                                ForEach(displayedBooks) { book in
                                    Button {
                                        readingBook = book
                                    } label: {
                                        BookCell(book: book)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button {
                                            book.finished.toggle()
                                            try? context.save()
                                        } label: {
                                            Label(book.finished ? "标记为未读完" : "标记为已读完", systemImage: "checkmark.circle")
                                        }
                                        Button(role: .destructive) {
                                            pendingDelete = book
                                        } label: {
                                            Label("删除", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.top, 14)
                            .padding(.bottom, 24)
                        }
                    }
                }
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("书架")
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索书名或作者")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showImporter = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .disabled(importStatus != nil)
                    .accessibilityLabel("导入书籍")
                }
            }
            .overlay {
                if let status = importStatus {
                    importingOverlay(status)
                }
            }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: importTypes, allowsMultipleSelection: true) { result in
                handleImport(result)
            }
            .fullScreenCover(item: $readingBook) { book in
                ReaderView(book: book)
            }
            .confirmationDialog(
                "删除《\(pendingDelete?.title ?? "")》？",
                isPresented: Binding(
                    get: { pendingDelete != nil },
                    set: { if !$0 { pendingDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("删除", role: .destructive) {
                    if let book = pendingDelete {
                        LibraryActions.delete(book, context: context)
                    }
                    pendingDelete = nil
                }
                Button("取消", role: .cancel) { pendingDelete = nil }
            } message: {
                Text("书籍文件、书签与阅读记录会一并移除，无法恢复。")
            }
            .alert(
                "导入失败",
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button("好", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    // MARK: - 筛选与排序栏

    private var headerBar: some View {
        HStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(LibraryFilter.allCases) { item in
                        let selected = activeFilter == item
                        Button {
                            withAnimation(.easeOut(duration: 0.18)) {
                                filterRaw = item.rawValue
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(item.title)
                                Text("\(count(for: item))")
                                    .font(.caption2)
                                    .opacity(0.75)
                            }
                            .font(.footnote.weight(selected ? .semibold : .regular))
                            .foregroundStyle(selected ? Color.white : Color.primary.opacity(0.8))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(
                                Capsule().fill(selected ? DS.accent : Color.primary.opacity(0.06))
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(item.title)，\(count(for: item)) 本")
                    }
                }
                .padding(.vertical, 2)
            }

            Menu {
                Picker("排序方式", selection: $sortRaw) {
                    ForEach(LibrarySort.allCases) { item in
                        Label(item.title, systemImage: item.icon).tag(item.rawValue)
                    }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.primary.opacity(0.8))
                    .frame(width: 34, height: 34)
                    .glassCircle()
            }
            .accessibilityLabel("排序方式：\(activeSort.title)")
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
    }

    private var noResultState: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.secondary)
            Text(searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "这个分组里还没有书" : "没有找到匹配的书")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if activeFilter != .all || !searchText.isEmpty {
                Button("清除筛选") {
                    filterRaw = LibraryFilter.all.rawValue
                    searchText = ""
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(DS.accent)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 90)
    }

    private var importTypes: [UTType] {
        var types: [UTType] = [.plainText]
        if let epub = UTType(filenameExtension: "epub") {
            types.insert(epub, at: 0)
        }
        return types
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            Image(systemName: "books.vertical")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(DS.accent.opacity(0.8))
            Text("书架还是空的")
                .font(.headline)
            Text("从「文件」里选择 EPUB 或 TXT 导入。\n书籍与阅读记录只保存在本机。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                showImporter = true
            } label: {
                Label("导入书籍", systemImage: "plus")
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.plain)
            .glassSurface(cornerRadius: 24)
            .padding(.top, 4)
        }
        .padding(.horizontal, 32)
        .padding(.top, 110)
    }

    private func importingOverlay(_ status: ImportStatus) -> some View {
        ZStack {
            Color.black.opacity(0.18).ignoresSafeArea()
            VStack(spacing: 10) {
                ProgressView()
                Text("正在导入 \(status.current)/\(status.total)")
                    .font(.footnote.weight(.medium))
                Text(status.fileName)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: 200)
            .padding(22)
            .glassSurface(cornerRadius: 20)
        }
        .transition(.opacity)
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            errorMessage = error.localizedDescription
        case .success(let urls):
            guard !urls.isEmpty else { return }
            let total = urls.count
            importStatus = ImportStatus(current: 1, total: total, fileName: urls[0].lastPathComponent)
            Task { @MainActor in
                var failed: [String] = []
                for (offset, url) in urls.enumerated() {
                    importStatus = ImportStatus(current: offset + 1, total: total, fileName: url.lastPathComponent)
                    do {
                        // 解析与写盘在后台线程执行，主线程只负责登记书库
                        _ = try await BookImporter.importBook(from: url, context: context)
                    } catch {
                        failed.append("\(url.lastPathComponent)：\(error.localizedDescription)")
                    }
                }
                importStatus = nil
                if !failed.isEmpty {
                    errorMessage = failed.joined(separator: "\n")
                }
            }
        }
    }
}

/// 多文件导入时的进度信息
struct ImportStatus: Equatable {
    let current: Int
    let total: Int
    let fileName: String
}

struct BookCell: View {
    let book: Book

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomLeading) {
                BookCoverView(book: book)
                    .aspectRatio(2.0 / 3.0, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
            }
            .overlay(alignment: .bottom) {
                if book.progress > 0.005 {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.35))
                            Capsule().fill(DS.accent)
                                .frame(width: max(geo.size.width * book.progress, 3))
                        }
                    }
                    .frame(height: 3)
                    .padding(.horizontal, 6)
                    .padding(.bottom, 6)
                }
            }
            Text(book.title)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(book.finished ? "已读完" : book.author)
                .font(.caption2)
                .foregroundStyle(book.finished ? DS.accent : .secondary)
                .lineLimit(1)
        }
    }
}
