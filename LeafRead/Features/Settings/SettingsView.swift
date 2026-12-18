import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Query private var books: [Book]
    @Query(sort: \Bookmark.createdAt, order: .reverse) private var bookmarks: [Bookmark]
    @Query(sort: \Highlight.createdAt, order: .reverse) private var highlights: [Highlight]

    @AppStorage("appearanceMode") private var appearanceMode = 0
    @AppStorage("readerFontSize") private var fontSize = 20.0
    @AppStorage("readerLineHeight") private var lineHeight = 1.7
    @AppStorage("readerTheme") private var themeRaw = 0
    @AppStorage("readerFont") private var fontRaw = 0

    @State private var exportURL: URL?
    @State private var showClearConfirm = false

    // 书库备份与恢复
    @State private var backupURL: URL?
    @State private var backupDetail: String?
    @State private var isBackingUp = false
    @State private var isRestoring = false
    @State private var showRestoreImporter = false
    @State private var alertTitle = ""
    @State private var alertMessage = ""
    @State private var showAlert = false

    var body: some View {
        NavigationStack {
            Form {
                Section("外观") {
                    Picker("主题模式", selection: $appearanceMode) {
                        Text("跟随系统").tag(0)
                        Text("浅色").tag(1)
                        Text("深色").tag(2)
                    }
                    .pickerStyle(.segmented)
                }

                Section("默认阅读设置") {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("字号")
                            Spacer()
                            Text("\(Int(fontSize)) pt").foregroundStyle(.secondary)
                        }
                        Slider(value: $fontSize, in: 14...32, step: 1)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("行距")
                            Spacer()
                            Text(String(format: "%.1f", lineHeight)).foregroundStyle(.secondary)
                        }
                        Slider(value: $lineHeight, in: 1.2...2.4, step: 0.05)
                    }
                    Picker("阅读主题", selection: $themeRaw) {
                        ForEach(ReadingTheme.allCases) { theme in
                            Text(theme.name).tag(theme.rawValue)
                        }
                    }
                    Picker("字体", selection: $fontRaw) {
                        ForEach(ReaderFont.allCases) { font in
                            Text(font.displayName).tag(font.rawValue)
                        }
                    }
                }

                Section("数据") {
                    if let exportURL {
                        ShareLink(item: exportURL) {
                            Label("导出划线、书签与笔记", systemImage: "square.and.arrow.up")
                        }
                    }
                    Button("清空阅读统计", role: .destructive) {
                        showClearConfirm = true
                    }
                    Text("书籍文件、书签与阅读记录只保存在本机，不会上传。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("书库备份") {
                    Button {
                        makeBackup()
                    } label: {
                        HStack {
                            Label("生成书库备份", systemImage: "externaldrive.badge.plus")
                            Spacer()
                            if isBackingUp { ProgressView() }
                        }
                    }
                    .disabled(isBackingUp || isRestoring)

                    if let backupURL {
                        ShareLink(item: backupURL) {
                            Label("分享备份文件", systemImage: "square.and.arrow.up")
                        }
                        if let backupDetail {
                            Text(backupDetail)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Button {
                        showRestoreImporter = true
                    } label: {
                        HStack {
                            Label("从备份恢复", systemImage: "arrow.counterclockwise")
                            Spacer()
                            if isRestoring { ProgressView() }
                        }
                    }
                    .disabled(isBackingUp || isRestoring)

                    Text("备份会把全部书籍正文、封面、阅读进度、划线、书签与阅读统计打包成一个 zip，只保存在你选择的位置。恢复时本机已有的同一本书会跳过，不会覆盖当前进度。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("关于") {
                    LabeledContent("版本", value: appVersion)
                    LabeledContent("书籍数量", value: "\(books.count)")
                    LabeledContent("书签数量", value: "\(bookmarks.count)")
                    LabeledContent("划线数量", value: "\(highlights.count)")
                }
            }
            .navigationTitle("设置")
            .task(id: bookmarks.count + highlights.count) {
                exportURL = ExportService.writeNotes(books: books, bookmarks: bookmarks, highlights: highlights)
            }
            .confirmationDialog("确定清空全部阅读时长记录吗？", isPresented: $showClearConfirm, titleVisibility: .visible) {
                Button("清空", role: .destructive) { clearStats() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("书籍、书签与笔记不受影响。")
            }
            .fileImporter(isPresented: $showRestoreImporter, allowedContentTypes: [.zip], allowsMultipleSelection: true) { result in
                handleRestore(result)
            }
            .alert(alertTitle, isPresented: $showAlert) {
                Button("好", role: .cancel) {}
            } message: {
                Text(alertMessage)
            }
        }
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(version) (\(build))"
    }

    private func clearStats() {
        try? context.delete(model: ReadingSession.self)
        try? context.save()
    }

    // MARK: - 备份与恢复

    private func makeBackup() {
        guard !isBackingUp, !isRestoring else { return }
        isBackingUp = true
        Task { @MainActor in
            defer { isBackingUp = false }
            do {
                let summary = try await BackupService.makeBackup(context: context)
                backupURL = summary.url
                backupDetail = "共 \(summary.bookCount) 本书 · \(summary.highlightCount) 条划线 · \(summary.bookmarkCount) 个书签 · \(summary.sessionCount) 条阅读记录"
            } catch {
                presentAlert(title: "备份失败", message: error.localizedDescription)
            }
        }
    }

    private func handleRestore(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            presentAlert(title: "恢复失败", message: error.localizedDescription)
        case .success(let urls):
            guard let url = urls.first else { return }
            guard !isBackingUp, !isRestoring else { return }
            isRestoring = true
            Task { @MainActor in
                defer { isRestoring = false }
                do {
                    let summary = try await BackupService.restore(from: url, context: context)
                    var message = "新增 \(summary.booksAdded) 本书、\(summary.highlightsAdded) 条划线、\(summary.bookmarksAdded) 个书签、\(summary.sessionsAdded) 条阅读记录。"
                    if summary.booksSkipped > 0 {
                        message += "\n已跳过 \(summary.booksSkipped) 本本机已有的书。"
                    }
                    presentAlert(title: "恢复完成", message: message)
                } catch {
                    presentAlert(title: "恢复失败", message: error.localizedDescription)
                }
            }
        }
    }

    private func presentAlert(title: String, message: String) {
        alertTitle = title
        alertMessage = message
        showAlert = true
    }
}
