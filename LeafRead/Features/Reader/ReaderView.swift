import SwiftUI
import SwiftData
import UIKit

struct ReaderView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    let book: Book
    @Query private var bookmarks: [Bookmark]
    @Query private var highlights: [Highlight]
    @State private var vm: ReaderViewModel
    @State private var tracker = ReadingTracker()

    @State private var showChrome = true
    @State private var direction: Edge = .trailing
    /// 阅读器内所有弹层统一由一个状态驱动，避免同一视图挂多个 .sheet 时只生效最后一个
    @State private var activeSheet: ReaderSheet?

    // 书内搜索命中的位置（仅高亮显示，不带选区手柄）
    @State private var searchHit: NSRange?

    // 文本选区
    @State private var selection: NSRange?
    @State private var selectionAnchorRange: NSRange?
    @State private var selectionRects: [CGRect] = []
    @State private var activeHandle: SelectionHandle?

    // 点击已有划线
    @State private var activeHighlight: Highlight?
    @State private var activeHighlightRect: CGRect?

    @AppStorage("readerFontSize") private var fontSize = 20.0
    @AppStorage("readerLineHeight") private var lineHeight = 1.7
    @AppStorage("readerTheme") private var themeRaw = 0
    @AppStorage("readerFont") private var fontRaw = 0

    init(book: Book) {
        self.book = book
        let bookID = book.id
        _bookmarks = Query(filter: #Predicate<Bookmark> { $0.bookID == bookID }, sort: \Bookmark.createdAt, order: .reverse)
        _highlights = Query(filter: #Predicate<Highlight> { $0.bookID == bookID }, sort: \Highlight.createdAt, order: .reverse)
        _vm = State(initialValue: ReaderViewModel(bookID: bookID, folderName: book.folderName))
    }

    private var style: ReaderStyle {
        ReaderStyle(
            fontSize: CGFloat(fontSize),
            lineSpacingFactor: CGFloat(lineHeight),
            theme: ReadingTheme(rawValue: themeRaw) ?? .paper,
            fontFamily: ReaderFont(rawValue: fontRaw) ?? .songti
        )
    }

    private var spans: [HighlightSpan] {
        highlights
            .filter { $0.chapterIndex == vm.chapterIndex }
            .map { HighlightSpan(range: $0.range, color: $0.color.uiColor) }
    }

    private var isBookmarked: Bool {
        bookmarks.contains {
            $0.chapterIndex == vm.chapterIndex && abs($0.characterOffset - vm.currentPageStartOffset) < 5
        }
    }

    var body: some View {
        ZStack {
            style.theme.background.ignoresSafeArea()

            GeometryReader { geo in
                let topInset = geo.safeAreaInsets.top + 56
                let bottomInset = geo.safeAreaInsets.bottom + 88
                let horizontal: CGFloat = 24
                let pageSize = CGSize(
                    width: max(geo.size.width - horizontal * 2, 80),
                    height: max(geo.size.height - topInset - bottomInset, 80)
                )
                let layoutKey = "\(Int(pageSize.width))x\(Int(pageSize.height))-\(fontSize)-\(lineHeight)-\(fontRaw)-\(themeRaw)"

                ZStack {
                    pageLayer(
                        pageSize: pageSize,
                        bounds: geo.size,
                        insets: UIEdgeInsets(top: topInset, left: horizontal, bottom: bottomInset, right: horizontal)
                    )

                    if !showChrome {
                        headerOverlay(safeTop: geo.safeAreaInsets.top)
                        footerOverlay(safeBottom: geo.safeAreaInsets.bottom)
                    }
                }
                .task(id: layoutKey) {
                    // 版式变化后旧的选区矩形已失效，先清掉选区与划线浮层
                    clearSelection()
                    activeHighlight = nil
                    activeHighlightRect = nil
                    searchHit = nil
                    vm.load()
                    vm.updateLayout(
                        size: pageSize,
                        style: style,
                        initialChapter: book.currentChapterIndex,
                        initialOffset: book.currentCharacterOffset
                    )
                }
            }
            .ignoresSafeArea()

            if showChrome {
                chrome
            }
        }
        .statusBarHidden(!showChrome)
        .onAppear { tracker.resume() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                tracker.resume()
            } else if phase == .background {
                tracker.pause(bookID: book.id, context: context)
            }
        }
        .onDisappear {
            saveProgress()
            tracker.pause(bookID: book.id, context: context)
        }
        .onChange(of: vm.pageIndex) { _, _ in
            saveProgress()
            clearSelection()
            activeHighlight = nil
            activeHighlightRect = nil
        }
        .onChange(of: vm.chapterIndex) { _, _ in
            saveProgress()
            clearSelection()
            activeHighlight = nil
            activeHighlightRect = nil
        }
        .sheet(item: $activeSheet) { sheet in
            sheetContent(sheet)
        }
    }

    /// 统一弹层入口：设置、目录、笔记、搜索、脚注、划线笔记。
    @ViewBuilder
    private func sheetContent(_ sheet: ReaderSheet) -> some View {
        switch sheet {
        case .settings:
            ReaderSettingsSheet().presentationBackground(.ultraThinMaterial)
        case .toc:
            TOCSheet(chapters: vm.chapters, currentIndex: vm.chapterIndex) { index in
                clearSelection()
                activeHighlight = nil
                activeHighlightRect = nil
                searchHit = nil
                withAnimation(.easeOut(duration: 0.2)) { vm.jump(toChapter: index) }
            }
        case .notes:
            NotesSheet(highlights: highlights, bookmarks: bookmarks, chapterTitles: vm.chapters.map(\.title))
        case .search:
            SearchSheet(chapters: vm.chapters) { result in
                jump(to: result)
            }
        case .footnote(let item):
            FootnoteSheet(text: item.text)
        case .highlightNote(let highlight):
            HighlightNoteSheet(highlight: highlight).presentationBackground(.ultraThinMaterial)
        }
    }

    // MARK: - 页面与浮层菜单

    @ViewBuilder
    private func pageLayer(pageSize: CGSize, bounds: CGSize, insets: UIEdgeInsets) -> some View {
        if let framesetter = vm.framesetter, vm.pages.indices.contains(vm.pageIndex) {
            ZStack {
                PageCanvas(
                    range: vm.pages[vm.pageIndex],
                    framesetter: framesetter,
                    insets: insets,
                    spans: spans,
                    selection: selection ?? searchHit
                )
                .id(vm.pageIndex)
                .transition(pageTransition)

                if selection != nil, let first = selectionRects.first, let last = selectionRects.last {
                    // 左右手柄：上端手柄挂在首行左上角，下端手柄挂在末行右下角
                    handleView(isStart: true)
                        .position(x: first.minX, y: first.minY - 12)
                        .gesture(handleDrag(isStart: true, bounds: bounds, insets: insets))
                        .accessibilityLabel("调整选区起点")
                    handleView(isStart: false)
                        .position(x: last.maxX, y: last.maxY + 12)
                        .gesture(handleDrag(isStart: false, bounds: bounds, insets: insets))
                        .accessibilityLabel("调整选区终点")

                    if activeHandle == nil, let box = selectionBounds {
                        selectionMenu
                            .position(menuPosition(anchor: box, bounds: bounds))
                            .transition(.opacity)
                    }
                } else if activeHighlight != nil, let rect = activeHighlightRect {
                    highlightMenu
                        .position(menuPosition(anchor: rect, bounds: bounds))
                        .transition(.opacity)
                }
            }
            .coordinateSpace(.named("page"))
            .contentShape(Rectangle())
            .gesture(selectionGesture(bounds: bounds, insets: insets))
            .simultaneousGesture(swipeGesture)
            .onTapGesture(coordinateSpace: .local) { location in
                handleTap(at: location, bounds: bounds, insets: insets)
            }
        } else if vm.isLoading {
            ProgressView().tint(style.theme.secondaryText)
        } else if let message = vm.errorMessage {
            VStack(spacing: 16) {
                Text(message).font(.subheadline).foregroundStyle(style.theme.secondaryText)
                Button("返回书架") { dismiss() }.buttonStyle(.bordered)
            }
        }
    }

    private var selectionMenu: some View {
        HStack(spacing: 2) {
            menuButton("划线", icon: "highlighter") { highlightSelection(note: false) }
            menuButton("笔记", icon: "square.and.pencil") { highlightSelection(note: true) }
            menuButton("复制", icon: "doc.on.doc") { copySelection() }
        }
        .padding(4)
        .glassSurface(cornerRadius: 22)
    }

    private var highlightMenu: some View {
        HStack(spacing: 2) {
            menuButton("笔记", icon: "square.and.pencil") {
                if let highlight = activeHighlight {
                    activeSheet = .highlightNote(highlight)
                }
                activeHighlight = nil
                activeHighlightRect = nil
            }
            menuButton("复制", icon: "doc.on.doc") {
                if let highlight = activeHighlight {
                    UIPasteboard.general.string = highlight.text
                }
                activeHighlight = nil
                activeHighlightRect = nil
            }
            menuButton("删除", icon: "trash") {
                if let highlight = activeHighlight {
                    context.delete(highlight)
                    try? context.save()
                }
                activeHighlight = nil
                activeHighlightRect = nil
            }
        }
        .padding(4)
        .glassSurface(cornerRadius: 22)
    }

    private func menuButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 12, weight: .medium))
                Text(title).font(.caption.weight(.medium))
            }
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func menuPosition(anchor: CGRect, bounds: CGSize) -> CGPoint {
        let x = min(max(anchor.midX, 140), max(bounds.width - 140, 140))
        var y = anchor.minY - 48
        if y < 100 { y = anchor.maxY + 48 }
        return CGPoint(x: x, y: y)
    }

    private var pageTransition: AnyTransition {
        .asymmetric(
            insertion: .move(edge: direction).combined(with: .opacity),
            removal: .move(edge: direction == .trailing ? .leading : .trailing).combined(with: .opacity)
        )
    }

    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 24)
            .onEnded { value in
                guard selection == nil, activeHighlight == nil else { return }
                let dx = value.translation.width
                guard abs(dx) > 50, abs(dx) > abs(value.translation.height) else { return }
                turn(forward: dx < 0)
            }
    }

    private func headerOverlay(safeTop: CGFloat) -> some View {
        VStack {
            HStack {
                Text(vm.currentChapter?.title ?? book.title)
                    .font(.caption)
                    .foregroundStyle(style.theme.secondaryText)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.top, safeTop + 16)
            Spacer()
        }
        .allowsHitTesting(false)
    }

    private func footerOverlay(safeBottom: CGFloat) -> some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                Text("\(vm.pageIndex + 1) / \(max(vm.pages.count, 1))")
                    .font(.caption2)
                    .foregroundStyle(style.theme.secondaryText)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, safeBottom + 14)
        }
        .allowsHitTesting(false)
    }

    // MARK: - 顶部 / 底部工具栏

    private var chrome: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                circleButton("chevron.left") { closeReader() }
                Spacer()
                Text(vm.currentChapter?.title ?? book.title)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(style.theme.isDark ? Color.white.opacity(0.88) : Color.primary.opacity(0.85))
                    .lineLimit(1)
                Spacer()
                circleButton("list.bullet") { activeSheet = .toc }
                circleButton(isBookmarked ? "bookmark.fill" : "bookmark") { addBookmark() }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)

            Spacer()

            HStack(spacing: 14) {
                Button { turn(forward: false) } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 34, height: 34)
                }
                .disabled(!vm.canGoPrev)

                Spacer()

                VStack(spacing: 2) {
                    Text("\(vm.pageIndex + 1) / \(max(vm.pages.count, 1))")
                        .font(.caption.weight(.medium))
                    Text("全书 \(Int((book.progress * 100).rounded()))%")
                        .font(.caption2)
                        .foregroundStyle(style.theme.isDark ? Color.white.opacity(0.55) : Color.primary.opacity(0.5))
                }

                Spacer()

                Button { activeSheet = .search } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 15, weight: .medium))
                        .frame(width: 34, height: 34)
                }
                .accessibilityLabel("书内搜索")
                Button { activeSheet = .notes } label: {
                    Image(systemName: "text.bubble")
                        .font(.system(size: 15, weight: .medium))
                        .frame(width: 34, height: 34)
                }
                Button { activeSheet = .settings } label: {
                    Image(systemName: "textformat.size")
                        .font(.system(size: 15, weight: .medium))
                        .frame(width: 34, height: 34)
                }
            }
            .foregroundStyle(style.theme.isDark ? Color.white.opacity(0.9) : Color.primary.opacity(0.85))
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .glassSurface(cornerRadius: 28)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .transition(.opacity)
    }

    private func circleButton(_ systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(style.theme.isDark ? Color.white.opacity(0.9) : Color.primary.opacity(0.85))
                .frame(width: 38, height: 38)
                .glassCircle()
        }
        .buttonStyle(.plain)
    }

    // MARK: - 翻页与进度

    private func turn(forward: Bool) {
        clearSelection()
        activeHighlight = nil
        activeHighlightRect = nil
        searchHit = nil
        direction = forward ? .trailing : .leading
        withAnimation(.easeOut(duration: 0.2)) {
            if forward {
                vm.nextPage()
            } else {
                vm.prevPage()
            }
        }
    }

    private func saveProgress() {
        guard !vm.pages.isEmpty else { return }
        book.currentChapterIndex = vm.chapterIndex
        book.currentCharacterOffset = vm.currentPageStartOffset
        book.lastOpenedAt = .now
        if book.progress >= 0.995 { book.finished = true }
        try? context.save()
    }

    private func closeReader() {
        saveProgress()
        tracker.pause(bookID: book.id, context: context)
        dismiss()
    }

    private func addBookmark() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        guard !isBookmarked else { return }
        let offset = vm.currentPageStartOffset
        let bookmark = Bookmark(
            bookID: book.id,
            chapterIndex: vm.chapterIndex,
            characterOffset: offset,
            snippet: vm.snippet(atOffset: offset)
        )
        context.insert(bookmark)
        try? context.save()
    }

    // MARK: - 文本选区与划线

    /// 选区所有行矩形的并集，用于给浮层菜单定位。
    private var selectionBounds: CGRect? {
        guard let first = selectionRects.first else { return nil }
        return selectionRects.dropFirst().reduce(first) { $0.union($1) }
    }

    /// 选区手柄：圆点 + 细杆，36×36 的命中区域。`isStart` 为真时圆点在上、杆向下，
    /// 否则杆在上、圆点在下；`position` 按「杆尖对准选区边缘」计算。
    private func handleView(isStart: Bool) -> some View {
        let knob = Circle()
            .fill(DS.accent)
            .frame(width: 12, height: 12)
            .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 1.5))
            .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
        let stem = Capsule()
            .fill(DS.accent)
            .frame(width: 2.5, height: 18)
        return VStack(spacing: 0) {
            if isStart {
                knob
                stem
            } else {
                stem
                knob
            }
        }
        .frame(width: 36, height: 36, alignment: isStart ? .top : .bottom)
        .contentShape(Rectangle())
    }

    private func handleDrag(isStart: Bool, bounds: CGSize, insets: UIEdgeInsets) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("page"))
            .onChanged { value in
                if activeHandle == nil {
                    activeHandle = isStart ? .start : .end
                    UISelectionFeedbackGenerator().selectionChanged()
                }
                moveSelectionHandle(isStart: isStart, to: value.location, bounds: bounds, insets: insets)
            }
            .onEnded { _ in
                activeHandle = nil
            }
    }

    /// 逐字移动选区起点或终点：把触点换算成字符索引后收窄/扩展选区。
    private func moveSelectionHandle(isStart: Bool, to point: CGPoint, bounds: CGSize, insets: UIEdgeInsets) {
        guard let current = selection,
              let frame = currentFrame(bounds: bounds, insets: insets) else { return }
        let pageRange = vm.pages[vm.pageIndex]
        let pageStart = pageRange.location
        let pageEnd = pageRange.location + pageRange.length
        let raw = PageGeometry.characterIndex(at: point, frame: frame, bounds: bounds, insets: insets, clamp: pageRange)
        let currentEnd = current.location + current.length
        let newRange: NSRange

        if isStart {
            let upper = currentEnd - 1
            guard upper >= pageStart else { return }
            let start = min(max(raw, pageStart), upper)
            newRange = NSRange(location: start, length: currentEnd - start)
        } else {
            let lower = current.location + 1
            guard lower <= pageEnd else { return }
            let end = min(max(raw, lower), pageEnd)
            newRange = NSRange(location: current.location, length: end - current.location)
        }
        guard newRange != current, newRange.length > 0 else { return }
        selection = newRange
        selectionRects = PageGeometry.rects(for: newRange, frame: frame, bounds: bounds, insets: insets)
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func selectionGesture(bounds: CGSize, insets: UIEdgeInsets) -> some Gesture {
        LongPressGesture(minimumDuration: 0.35, maximumDistance: 16)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .local))
            .onChanged { value in
                switch value {
                case .second(true, let drag?):
                    if selectionAnchorRange == nil {
                        beginSelection(at: drag.startLocation, bounds: bounds, insets: insets)
                    }
                    extendSelection(to: drag.location, bounds: bounds, insets: insets)
                default:
                    break
                }
            }
            .onEnded { _ in
                selectionAnchorRange = nil
            }
    }

    private func currentFrame(bounds: CGSize, insets: UIEdgeInsets) -> CTFrame? {
        guard let framesetter = vm.framesetter, vm.pages.indices.contains(vm.pageIndex) else { return nil }
        return PageGeometry.makeFrame(framesetter: framesetter, range: vm.pages[vm.pageIndex], bounds: bounds, insets: insets)
    }

    private func beginSelection(at point: CGPoint, bounds: CGSize, insets: UIEdgeInsets) {
        guard let frame = currentFrame(bounds: bounds, insets: insets), let chapter = vm.currentChapter else { return }
        let pageRange = vm.pages[vm.pageIndex]
        let index = PageGeometry.characterIndex(at: point, frame: frame, bounds: bounds, insets: insets, clamp: pageRange)
        let sentence = SentenceSplitter.sentenceRange(around: index, in: chapter.text as NSString, limitedTo: pageRange)
        selectionAnchorRange = sentence
        selection = sentence
        selectionRects = PageGeometry.rects(for: sentence, frame: frame, bounds: bounds, insets: insets)
        activeHighlight = nil
        activeHighlightRect = nil
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func extendSelection(to point: CGPoint, bounds: CGSize, insets: UIEdgeInsets) {
        guard let anchor = selectionAnchorRange,
              let frame = currentFrame(bounds: bounds, insets: insets),
              let chapter = vm.currentChapter else { return }
        let pageRange = vm.pages[vm.pageIndex]
        let index = PageGeometry.characterIndex(at: point, frame: frame, bounds: bounds, insets: insets, clamp: pageRange)
        let sentence = SentenceSplitter.sentenceRange(around: index, in: chapter.text as NSString, limitedTo: pageRange)
        let start = max(min(anchor.location, sentence.location), pageRange.location)
        let end = min(max(anchor.location + anchor.length, sentence.location + sentence.length), pageRange.location + pageRange.length)
        let range = NSRange(location: start, length: max(end - start, 0))
        guard range.length > 0 else { return }
        selection = range
        selectionRects = PageGeometry.rects(for: range, frame: frame, bounds: bounds, insets: insets)
    }

    private func clearSelection() {
        selection = nil
        selectionAnchorRange = nil
        selectionRects = []
        activeHandle = nil
    }

    /// 跳到搜索结果所在章节与位置，并把命中片段高亮在当前页上。
    private func jump(to result: BookSearchResult) {
        activeSheet = nil
        clearSelection()
        activeHighlight = nil
        activeHighlightRect = nil
        withAnimation(.easeOut(duration: 0.2)) {
            vm.jump(toChapter: result.chapterIndex, offset: result.offset)
        }
        searchHit = NSRange(location: result.offset, length: result.length)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func handleTap(at location: CGPoint, bounds: CGSize, insets: UIEdgeInsets) {
        searchHit = nil
        if selection != nil {
            clearSelection()
            return
        }
        if activeHighlight != nil {
            activeHighlight = nil
            activeHighlightRect = nil
            return
        }
        if let note = footnote(at: location, bounds: bounds, insets: insets) {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            activeSheet = .footnote(FootnoteItem(text: note))
            return
        }
        if let hit = hitTestHighlight(at: location, bounds: bounds, insets: insets) {
            activeHighlight = hit.highlight
            activeHighlightRect = hit.rect
            return
        }
        if location.x < 72 {
            turn(forward: false)
        } else if location.x > bounds.width - 72 {
            turn(forward: true)
        } else {
            withAnimation(.easeInOut(duration: 0.18)) { showChrome.toggle() }
        }
    }

    /// 触点落在脚注上标上时返回注释正文（字符索引按插入点取整，前后各检查一个字符）。
    private func footnote(at point: CGPoint, bounds: CGSize, insets: UIEdgeInsets) -> String? {
        guard let frame = currentFrame(bounds: bounds, insets: insets),
              vm.pages.indices.contains(vm.pageIndex) else { return nil }
        let pageRange = vm.pages[vm.pageIndex]
        let pageEnd = pageRange.location + pageRange.length
        let index = PageGeometry.characterIndex(at: point, frame: frame, bounds: bounds, insets: insets, clamp: pageRange)
        for candidate in [index, index - 1] where candidate >= pageRange.location && candidate < pageEnd {
            if let note = vm.footnote(at: candidate), !note.isEmpty {
                return note
            }
        }
        return nil
    }

    private func hitTestHighlight(at point: CGPoint, bounds: CGSize, insets: UIEdgeInsets) -> (highlight: Highlight, rect: CGRect)? {
        guard let frame = currentFrame(bounds: bounds, insets: insets) else { return nil }
        for highlight in highlights where highlight.chapterIndex == vm.chapterIndex {
            let rects = PageGeometry.rects(for: highlight.range, frame: frame, bounds: bounds, insets: insets)
            for rect in rects where rect.insetBy(dx: -4, dy: -6).contains(point) {
                return (highlight, rects.first ?? rect)
            }
        }
        return nil
    }

    private func highlightSelection(note: Bool) {
        guard let range = selection, let chapter = vm.currentChapter else { return }
        let text = vm.plainText(in: range, chapterText: chapter.text)
        guard !text.isEmpty else {
            clearSelection()
            return
        }
        let highlight = Highlight(
            bookID: book.id,
            chapterIndex: vm.chapterIndex,
            startOffset: range.location,
            length: range.length,
            text: text,
            color: nextColor()
        )
        context.insert(highlight)
        try? context.save()
        clearSelection()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if note {
            activeSheet = .highlightNote(highlight)
        }
    }

    private func nextColor() -> HighlightColor {
        let all = HighlightColor.allCases
        let used = highlights.filter { $0.chapterIndex == vm.chapterIndex }.count
        return all[used % all.count]
    }

    private func copySelection() {
        guard let range = selection, let chapter = vm.currentChapter else { return }
        UIPasteboard.general.string = vm.plainText(in: range, chapterText: chapter.text)
        clearSelection()
    }
}

/// 当前正在拖动的手柄
private enum SelectionHandle {
    case start
    case end
}

/// 阅读器内可展示的弹层
private enum ReaderSheet: Identifiable {
    case settings
    case toc
    case notes
    case search
    case footnote(FootnoteItem)
    case highlightNote(Highlight)

    var id: String {
        switch self {
        case .settings: return "settings"
        case .toc: return "toc"
        case .notes: return "notes"
        case .search: return "search"
        case .footnote(let item): return "footnote-\(item.id.uuidString)"
        case .highlightNote(let highlight): return "highlight-\(highlight.id.uuidString)"
        }
    }
}
