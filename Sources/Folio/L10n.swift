import Foundation

enum AppLanguage: String {
    case auto
    case zhHans = "zh-Hans"
    case en
}

enum L10n {
    static var isChinese: Bool {
        let pref = AppSettings.shared.language
        if pref == "zh-Hans" { return true }
        if pref == "en" { return false }
        let sys = Locale.preferredLanguages.first ?? "en"
        return sys.hasPrefix("zh")
    }

    static func t(_ zh: String, _ en: String) -> String {
        isChinese ? zh : en
    }

    static var aboutApp: String { t("关于 Folio", "About Folio") }
    static var quitApp: String { t("退出 Folio", "Quit Folio") }

    static var menuFile: String { t("文件", "File") }
    static var newNote: String { t("新建笔记", "New Note") }
    static var newTab: String { t("新建标签页", "New Tab") }
    static var openFile: String { t("打开…", "Open…") }
    static var save: String { t("保存", "Save") }
    static var saveAs: String { t("另存为…", "Save As…") }
    static var reload: String { t("重新加载", "Reload") }
    static var exportPDF: String { t("导出为 PDF…", "Export as PDF…") }
    static var exportHTML: String { t("导出为 HTML…", "Export as HTML…") }
    static var printDoc: String { t("打印…", "Print…") }
    static var closeTab: String { t("关闭标签页", "Close Tab") }

    static var menuEdit: String { t("编辑", "Edit") }
    static var undo: String { t("撤销", "Undo") }
    static var redo: String { t("重做", "Redo") }
    static var cut: String { t("剪切", "Cut") }
    static var copy: String { t("拷贝", "Copy") }
    static var paste: String { t("粘贴", "Paste") }
    static var selectAll: String { t("全选", "Select All") }
    static var find: String { t("查找…", "Find…") }

    static var menuView: String { t("视图", "View") }
    static var toggleEditor: String { t("切换分屏编辑器", "Toggle Split Editor") }
    static var toggleTOC: String { t("显示 / 隐藏目录大纲", "Toggle Table of Contents") }
    static var zoomIn: String { t("放大", "Zoom In") }
    static var zoomOut: String { t("缩小", "Zoom Out") }
    static var actualSize: String { t("实际大小", "Actual Size") }
    static var readingWidth: String { t("阅读宽度", "Reading Width") }
    static var readingFont: String { t("字体", "Font") }
    static var fontSystemDefault: String { t("系统默认", "System Default") }
    static var filterFonts: String { t("搜索字体…", "Search fonts…") }
    static var noMatchingFonts: String { t("无匹配字体", "No matching fonts") }
    static var fontTabChinese: String { t("中文", "CJK") }
    static var fontTabFavorites: String { t("收藏", "Favorites") }
    static var fontTabAll: String { t("全部", "All") }
    static var fontSectionRecent: String { t("最近使用", "Recent") }
    static var fontSectionChinese: String { t("中文字体", "CJK Fonts") }
    static var fontSectionAll: String { t("全部字体", "All Fonts") }
    static var fontNoFavorites: String { t("暂无收藏字体\n点击字体右侧星标即可收藏", "No favorite fonts yet\nClick the star next to a font to pin it") }
    static var fontChooseMenu: String { t("选择字体…", "Choose Font…") }
    static var fontPreviewSample: String { t("天地玄黄 · Quick Brown Fox 123", "Quick Brown Fox · 天地玄黄 123") }
    static var widthCompact: String { t("紧凑", "Compact") }
    static var widthMedium: String { t("适中", "Medium") }
    static var widthFull: String { t("铺满", "Full Width") }
    static var theme: String { t("主题", "Theme") }
    static var language: String { t("语言 / Language", "Language") }
    static var langAuto: String { t("跟随系统", "System Default") }
    static var langZh: String { "简体中文" }
    static var langEn: String { "English" }

    static var filterHeadings: String { t("筛选标题…", "Filter headings…") }
    static var findPlaceholder: String { t("在文档中查找…", "Find in document…") }
    static var welcomeTitle: String { t("Folio — 欢迎", "Folio — Welcome") }
    static var untitledTitle: String { t("未命名.md", "Untitled.md") }

    static var openRecentMenu: String { t("最近打开", "Open Recent") }
    static var clearRecent: String { t("清空列表", "Clear") }
    static var noRecentFiles: String { t("暂无最近打开的文件，拖放 .md / .mmd 到此处或按 ⌘O 打开", "No recent files yet — drop a .md / .mmd file here or press ⌘O") }
    static var startSubtitle: String { t("原生极速 Markdown · Mermaid · LaTeX 阅读与编辑", "Native Markdown · Mermaid · LaTeX Reader & Editor") }
    static var quickActionsHeading: String { t("快速开始", "Quick Actions") }
    static var recentFilesHeading: String { t("最近打开", "Recent Files") }
    static var themesHeading: String { t("外观主题", "Themes") }
    static var actionOpenFile: String { t("打开文件", "Open File") }
    static var actionOpenFileDesc: String { t("浏览本地 Markdown / Mermaid", "Browse .md or .mmd files") }
    static var actionNewNote: String { t("新建笔记", "New Note") }
    static var actionNewNoteDesc: String { t("进入分屏源码实时编辑", "Write in split-pane editor") }
    static var actionGuide: String { t("功能指南", "Feature Guide") }
    static var actionGuideDesc: String { t("查看公式、Mermaid 与快捷键示例", "Explore Math, Mermaid & shortcuts") }
    static var shortcutsFooter: String { t("⌘O 打开  ·  ⌘E 分屏编辑  ·  ⌘⇧O 目录大纲  ·  ⌘F 查找  ·  ⌘⇧P 导出 PDF", "⌘O Open  ·  ⌘E Split Editor  ·  ⌘⇧O Outline  ·  ⌘F Find  ·  ⌘⇧P Export PDF") }

    static var welcomeMarkdown: String {
        if isChinese {
            return """
            ---
            title: Folio
            author: 原生极速 Markdown 阅读与编辑工具
            ---

            # Folio

            专为 macOS 打造的原生极速 Markdown、Mermaid 与 LaTeX 阅读/编辑器。底层直接复用 **Tinta C++ 核心**（`md4c` + `markdown.cpp` + `mermaid*.cpp` + `math_parser.cpp`），上层采用 **AppKit + CoreText + CoreGraphics** 原生渲染——零 WebView、零 Electron。

            > [!TIP]
            > 按 `⌘E` 打开分屏源码编辑器，按 `⌘⇧P` 导出**矢量 PDF**，或直接将任意 `.md` / `.mmd` 文件拖进窗口即可阅读。侧边栏、编辑器、主题与窗口位置均会自动记忆。

            ## 原生 LaTeX 数学公式

            行内公式如 $E = mc^2$ 与 $\\alpha + \\beta = \\gamma$ 可直接对齐文本基线，块级公式支持矢量排版：

            $$\\int_0^\\infty e^{-x^2}\\,dx = \\frac{\\sqrt{\\pi}}{2}$$

            $$A = \\begin{pmatrix} \\cos\\theta & -\\sin\\theta \\\\ \\sin\\theta & \\cos\\theta \\end{pmatrix}$$

            ## 核心架构

            ```mermaid
            flowchart LR
                A["Markdown UTF-8"] --> B["Tinta C++ 核心"]
                B --> C["AST + 数学 + Mermaid"]
                C --> D["CoreText + CGContext"]
                D --> E["原生屏幕 & 矢量 PDF"]
            ```

            ## 常用快捷键

            | 快捷键 | 功能说明 |
            | --- | --- |
            | `⌘O` / `⌘N` | 打开文件 / 新建笔记 |
            | `⌘E` | 切换分屏源码编辑器 |
            | `⌘S` / `⌘⇧S` | 保存 / 另存为 |
            | `⌘⇧P` / `⌘P` | 导出矢量 PDF / 打印 |
            | `⌘⇧O` | 显示 / 隐藏目录大纲侧边栏 |
            | `⌘F` | 页内查找 |
            | `⌘+` / `⌘-` / `⌘0` | 放大 / 缩小 / 恢复默认 |
            """
        } else {
            return """
            ---
            title: Folio
            author: Native Markdown Reader & Editor
            ---

            # Folio

            A native macOS Markdown, Mermaid & LaTeX reader/editor powered by **Tinta's C++ core** (`md4c` + `markdown.cpp` + `mermaid*.cpp` + `math_parser.cpp`) and rendered directly with **AppKit + CoreText + CoreGraphics** — zero WebView, zero Electron.

            > [!TIP]
            > Press `⌘E` to open the live Split-Pane Source Editor, `⌘⇧P` to export a **Vector PDF**, or drag and drop any `.md` / `.mmd` file onto this window.

            ## Native LaTeX Math

            Inline math like $E = mc^2$ and $\\alpha + \\beta = \\gamma$ align directly on the text baseline, and display equations render as crisp vectors:

            $$\\int_0^\\infty e^{-x^2}\\,dx = \\frac{\\sqrt{\\pi}}{2}$$

            $$A = \\begin{pmatrix} \\cos\\theta & -\\sin\\theta \\\\ \\sin\\theta & \\cos\\theta \\end{pmatrix}$$

            ## Architecture

            ```mermaid
            flowchart LR
                A["Markdown UTF-8"] --> B["Tinta C++ Core"]
                B --> C["AST + Math + Mermaid"]
                C --> D["CoreText + CGContext"]
                D --> E["Screen & Vector PDF"]
            ```

            ## Shortcuts

            | Shortcut | Action |
            | --- | --- |
            | `⌘O` / `⌘N` | Open file / New note |
            | `⌘E` | Toggle Split-Pane Source Editor |
            | `⌘S` / `⌘⇧S` | Save / Save As |
            | `⌘⇧P` / `⌘P` | Export Vector PDF / Print |
            | `⌘⇧O` | Toggle Table of Contents sidebar |
            | `⌘F` | Find in document |
            | `⌘+` / `⌘-` / `⌘0` | Zoom in / out / reset |
            """
        }
    }
}
