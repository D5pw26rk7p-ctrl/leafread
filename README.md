# 叶读 LeafRead

一款 **纯本地、免登录、无内购** 的 iPhone 阅读器：书架（分组筛选、排序、按书名/作者搜索）、EPUB/TXT 导入、自研分页阅读器（支持图文混排、行内加粗斜体与脚注、书内全文搜索跳转）、长按选句划线并可用左右手柄逐字调整、书签与笔记、阅读时长统计，界面与交互为原创设计，适配 iOS 26+ 的 Liquid Glass 材质并向下兼容到 iOS 17。

> 合规说明：本工程为从零编写的原创实现，不包含、不复制任何第三方 App 的代码、界面素材或书籍内容。书籍来源仅限用户自行导入的 EPUB / TXT 文件或公版书。

---

## 1. 功能清单

| 模块 | 内容 |
|---|---|
| 书架 | 网格书架、封面（内嵌封面或原创生成封面）、阅读进度条、长按菜单（标记已读完 / 删除）、空状态引导；**分组筛选**（全部 / 在读 / 已读完，胶囊标签带数量，选择会记住）、**排序**（最近阅读 / 最近添加 / 书名 / 阅读进度，菜单选择）、**按书名或作者搜索**（导航栏搜索框）、无结果时可一键清除筛选 |
| 导入 | 系统「文件」选择器，多选导入 EPUB / TXT；**解析与写盘在后台线程执行**（`Task.detached`），主线程只登记书库，导入浮层显示「第几本 / 共几本 + 文件名」；TXT 自动识别 UTF-8 / UTF-16 / GB18030 编码并按章节标题分章；EPUB 解析 OPF/spine/封面，并把章节拆成「段落 / 标题 / 引用 / 图片」内容块 |
| 阅读器 | CoreText 分页、左右点击/滑动翻页、跨章节连续翻页、目录跳转、字号 14–32、行距 1.2–2.4、4 种字体、4 套配色、章节标题与页码页脚、**EPUB 内嵌图片按版心宽度自适应缩放并居中排版**、**行内加粗 / 斜体**（`<b>/<strong>/<i>/<em>/<cite>` 与 `style` 写法，字体缺字重时自动合成）、**脚注上标**（点击弹出液态玻璃注释卡片；支持同文件脚注与跨文件尾注，如 `href="notes.xhtml#fn1"`）、**书内全文搜索**（底部工具栏放大镜 → 输入关键词停顿 220ms 后在后台线程扫描全书，结果按章节分组显示带关键词高亮的上下文片段，点击即跳到对应页并把命中处高亮在页面上，单次最多显示 200 条） |
| 划线笔记 | **长按选句（自动扩到整句）、拖动按句扩展选区**；松手后选区两端出现**左右手柄，可逐字拖动微调起止点**；浮层菜单：划线 / 笔记 / 复制；点击已有划线可改笔记、复制或删除；划线以半透明色块重绘在文字下方，改字号/行距后仍按字符区间对齐 |
| 书签 | 一键书签当前页、补充想法、左滑删除 |
| 笔记面板 | 「划线 / 书签」分组列表，可编辑笔记、左滑删除，一键导出为 txt 分享 |
| 统计 | 今日阅读时长、连续阅读天数、累计时长、已读完本数、最近 7 天柱状图、最近 12 周阅读热力日历 |
| 设置 | 跟随系统/浅色/深色、默认阅读排版、清空统计、版本信息、书库备份与恢复 |
| 书库备份 | 一键生成备份 zip（`backup.json` 清单 + `books/` 下全部正文与图片，含封面、阅读进度、划线、书签、阅读统计），生成后可直接分享保存；从备份恢复时解压与校验在后台线程完成，已存在的同一本书跳过不覆盖本机进度，标注按 id 去重，孤儿目录自动换名 |
| 隐私 | 无账号、无网络请求、无第三方 SDK，数据全部保存在 App 沙盒 |

---

## 2. 环境要求

- macOS + **Xcode 16 及以上**（使用 `glassEffect` 液态玻璃 API 需要 **Xcode 26+ / iOS 26 SDK**；在旧版 Xcode 下 `GlassCompat.swift` 会通过 `#if compiler(>=6.2)` 自动降级为毛玻璃回退方案，无需改代码）
- [XcodeGen](https://github.com/yonaskolb/XcodeGen)：`brew install xcodegen`
- 首次打开工程时 Xcode 会通过 Swift Package Manager 拉取唯一依赖 **ZIPFoundation**（用于解压 EPUB 与读写备份 zip），需要联网
- 真机运行需要 Apple ID（免费账号可签 7 天，付费开发者账号可签 1 年）

---

## 3. 构建步骤

**方式一：Xcode 图形界面**

```bash
cd LeafRead
xcodegen generate
open LeafRead.xcodeproj
```

在 Xcode 中：

1. 选中 `LeafRead` target → Signing & Capabilities → 勾选 **Automatically manage signing**，选择你的 Team；
2. 把 Bundle Identifier 改成你自己的（例如 `com.yourname.leafread`，免费账号不能与别人重复）；
3. 连接 iPhone，选择真机运行（⌘R）。

**方式二：一条命令打包（推荐）**

```bash
cd LeafRead
chmod +x scripts/build.sh

# 用你的开发者证书签名，直接产出可安装的 ipa
./scripts/build.sh --team ABCDE12345 --bundle com.yourname.leafread

# 或者产出未签名 ipa，交给 Sideloadly / AltStore / Feather 用 Apple ID 自签
./scripts/build.sh --unsigned
```

脚本会自动执行：`xcodegen generate` → `xcodebuild archive`（Release，真机架构）→ 导出或打包 ipa，产物在 `build/` 目录下。`--method` 可选 `development`（默认）、`ad-hoc`、`app-store-connect`。

> 如果 Xcode 低于 26，无需任何改动：`GlassCompat.swift` 会自动走 `.ultraThinMaterial` 回退分支，只是没有 iOS 26 的液态玻璃效果。

---

## 4. 打包 ipa 与侧载安装

**方式一：Xcode 直接导出**

1. 菜单 Product → Archive；
2. Organizer 中选中归档 → Distribute App → **Release Testing / Ad Hoc**（或 Development）→ 导出得到 `.ipa`；
3. 用 [Sideloadly](https://sideloadly.io/) 或 AltStore 把 ipa 安装到 iPhone，输入 Apple ID 完成签名。

**方式二：Mac 命令行脚本**

见上一节 `./scripts/build.sh`：带 `--team` 时用 Xcode 自动签名导出 ipa；带 `--unsigned` 时产出未签名 ipa（`build/LeafRead-unsigned.ipa`），用 Sideloadly / AltStore / Feather 自签安装。

**方式三：没有 Mac —— GitHub Actions 云端构建**

工程已内置 `.github/workflows/ios-build.yml`：

1. 把本 `LeafRead` 目录作为仓库根目录推送到 GitHub（`.github` 必须在仓库根目录）；
2. 打开仓库 **Actions → Build unsigned IPA → Run workflow**（推送到 `main` 也会自动触发）；
3. 等待约几分钟，构建成功后会自动创建 Release，在仓库首页右侧 **Releases** 里下载 `LeafRead-unsigned.ipa`（也可在 Actions 产物的 Artifacts 中下载）；
4. 用 Sideloadly / AltStore / Feather 选择该 ipa，输入你的 Apple ID 完成自签安装。

> 云端构建会用 `scripts/make_icon.py` 自动生成一张原创叶形图标，因此仓库里不需要提交二进制图标；本地工程仍保留 `AppIcon-1024.png`，两者视觉风格一致。构建状态会写回仓库根目录的 `BUILD_STATUS.md`，失败时里面会附带编译日志末尾，便于快速定位问题。

工作流默认使用 `macos-26`（自带 Xcode 26，可启用液态玻璃）；如果账号下没有该 runner，把 `runs-on` 改为 `macos-15` 即可，代码会自动降级编译。云端构建不需要配置任何 Secret。

**免费账号注意**：签名有效期 7 天，到期需重新侧载；设备上需先在「设置 → 通用 → VPN与设备管理」中信任开发者证书。付费开发者账号有效期为 1 年。

---

## 5. 120Hz 与流畅度

- `Info.plist` 已开启 `CADisableMinimumFrameDurationOnPhone`，允许 ProMotion 设备突破 60fps 限制；
- 翻页、工具栏、弹层动画全部由 SwiftUI / Core Animation 驱动，不使用 `UIView.animate` 或定时器驱动动画；
- 分页在后台一次完成，翻页时只做视图替换，不在手势过程中重排文本；
- 请在 ProMotion 真机上用 Xcode 的 Animation Hitches / Core Animation 工具确认实际帧率。

---

## 6. 已知限制与后续可做

- **选区范围**：选区限定在当前页内，不能跨页拖选；手柄逐字调整的是字符索引（英文按字符，不做单词吸附）。
- **EPUB 排版**：支持段落、h1–h3 标题、引用块、内嵌图片、行内加粗/斜体、同文件脚注与跨文件尾注（`href="notes.xhtml#fn1"` 按文件路径匹配，全书唯一的注释 id 可直接用 `href="#id"`）；暂不解析表格、SVG 图片，EPUB 内嵌字体不保留；注释识别依赖 `epub:type` / `role` 或常见 id 命名（`fn` / `note` / `footnote` / `endnote` 开头），不符合这些特征的尾注会按普通段落留在正文里；上标 `<sup>`/下标 `<sub>` 仅在脚注标记上体现，正文中的上下标按普通文字排版。
- **书库备份**：备份只包含书库数据（书籍、正文图片、进度、划线、书签、统计），不含字号/主题等界面偏好（`@AppStorage`）与已导出的笔记 txt；恢复采用「只增不覆盖」策略，同名书以书 id 判断，本机已有的书不会用备份里的进度覆盖；备份文件没有加密，请自行妥善保管。
- **导入进度**：按「文件」计数并显示当前文件名，单个超大 EPUB 内部没有更细的进度回调，也没有取消按钮；解析在后台线程，不会卡住界面。
- **书内搜索**：纯子串匹配（不区分大小写），不做分词、同义词或正则；单次最多返回并显示前 200 条；结果只定位到当前书籍正文，不含书名、笔记与划线内容。
- **旧书数据**：行内样式、脚注是新增的 `ChapterBlock.runs` 字段，此前导入的书没有该字段，需要重新导入 EPUB 才能看到效果；图片、标题同样需要重新导入。
- **App 图标**：已内置原创图标 `AppIcon-1024.png`（1024×1024，无透明通道，符合 App Store 要求），想换成自己的图标直接替换同名文件即可。
- **iPad**：按要求只做 iPhone 竖屏。

---

## 7. 目录结构

```
LeafRead/
├── project.yml                      # XcodeGen 工程定义（含 LeafRead scheme）
├── README.md
├── scripts/
│   └── build.sh                     # macOS 一键归档 / 签名导出 / 未签名打包 ipa
├── .github/
│   └── workflows/ios-build.yml      # GitHub Actions 云端构建未签名 ipa
└── LeafRead/
    ├── App/                         # 入口、根 TabView
    ├── DesignSystem/                # 设计令牌、液态玻璃兼容层
    ├── Models/                      # Book / Bookmark / Highlight / ReadingSession（SwiftData）
    ├── Services/                    # 导入（后台解析）、EPUB/TXT 解析（图片/行内样式/脚注与跨文件尾注）、HTML 转文本与行内片段、导出、书库备份与恢复（BackupService）、删除
    ├── Features/
    │   ├── Library/                 # 书架（筛选/排序/搜索）、封面、导入进度浮层
    │   ├── Reader/                  # 分页器、几何换算、断句、渲染（行内样式与脚注）、书内搜索（BookSearch）、阅读器（选区手柄/脚注弹窗/搜索跳转）、设置/目录/笔记面板、计时
    │   ├── Stats/                   # 统计页（Swift Charts + 热力图）
    │   └── Settings/                # 设置页
    └── Resources/                   # Info.plist、Assets.xcassets（含 1024×1024 App 图标）
```
