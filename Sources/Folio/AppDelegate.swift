import AppKit
import CoreServices
import UniformTypeIdentifiers

enum DefaultAppRegistrar {
    @discardableResult
    static func setAsDefaultMarkdownViewer() -> (ok: Bool, utis: [String]) {
        let bundleID = (Bundle.main.bundleIdentifier ?? "com.folio.reader") as CFString
        var utis = ["net.daringfireball.markdown", "public.markdown"]
        for ext in ["md", "markdown", "mmd"] {
            if let ut = UTType(filenameExtension: ext)?.identifier, !utis.contains(ut) {
                utis.append(ut)
            }
        }
        var primaryOK = false
        for uti in utis {
            let status = LSSetDefaultRoleHandlerForContentType(uti as CFString, .all, bundleID)
            if status == noErr && uti == "net.daringfireball.markdown" {
                primaryOK = true
            }
        }
        return (primaryOK, utis)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    static weak var shared: AppDelegate?

    private var controllers: [DocumentWindowController] = []
    private var didFinishLaunching = false
    private var pendingOpenURLs: [URL] = []
    private var currentTheme: TintaTheme = ThemeRegistry.shared.theme(named: AppSettings.shared.themeId)
    private var themeMenuItems: [NSMenuItem] = []
    private var widthMenuItems: [NSMenuItem] = []
    private var fontMenu: NSMenu?
    private var langMenuItems: [NSMenuItem] = []
    private var recentMenu: NSMenu?

    override init() {
        super.init()
        AppDelegate.shared = self
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        didFinishLaunching = true
        NSWindow.allowsAutomaticWindowTabbing = false
        loadAppIcon()
        setupMainMenu()

        let args = Array(CommandLine.arguments.dropFirst())
        let fileArgs = args.filter { !$0.hasPrefix("--") }.map { URL(fileURLWithPath: $0) }
        let allToOpen = pendingOpenURLs + fileArgs
        pendingOpenURLs.removeAll()

        if allToOpen.isEmpty {
            openNewWindow(url: nil, editMode: false)
        } else {
            for url in allToOpen {
                openFileURL(url)
            }
        }

        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func loadAppIcon() {
        let candidates: [URL?] = [
            Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/AppIcon.icns")
        ]
        for url in candidates.compactMap({ $0 }) {
            if let img = NSImage(contentsOf: url) {
                NSApp.applicationIconImage = img
                break
            }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if !didFinishLaunching {
            pendingOpenURLs.append(contentsOf: urls)
            return
        }
        for url in urls {
            openFileURL(url)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        let urls = filenames.map { URL(fileURLWithPath: $0) }
        if !didFinishLaunching {
            pendingOpenURLs.append(contentsOf: urls)
        } else {
            for url in urls {
                openFileURL(url)
            }
        }
        sender.reply(toOpenOrPrint: .success)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        for wc in controllers {
            wc.saveWindowFrame()
        }
        UserDefaults.standard.synchronize()
    }

    func openFileURL(_ url: URL) {
        let std = url.standardizedFileURL
        if let active = (NSApp.keyWindow?.windowController as? DocumentWindowController) ?? controllers.first {
            active.openFileInTab(std)
            active.window?.makeKeyAndOrderFront(nil)
            return
        }
        openNewWindow(url: std, editMode: false)
    }

    func applyThemeById(_ id: String) {
        currentTheme = ThemeRegistry.shared.theme(named: id)
        AppSettings.shared.themeId = currentTheme.id
        for item in themeMenuItems {
            item.state = (item.representedObject as? String) == currentTheme.id ? .on : .off
        }
        for wc in controllers {
            wc.applyTheme(currentTheme)
        }
    }

    func applyReadingWidth(_ mode: ReadingWidth) {
        AppSettings.shared.readingWidth = mode
        for item in widthMenuItems {
            item.state = (item.representedObject as? String) == mode.rawValue ? .on : .off
        }
        for wc in controllers {
            wc.applyReadingWidth()
        }
    }

    func applyFontFamily(_ family: String) {
        AppSettings.shared.fontFamily = family
        if !family.isEmpty {
            AppSettings.shared.addRecentFont(family)
        }
        rebuildFontMenu()
        for wc in controllers {
            wc.applyFontFamily()
        }
    }

    func refreshFontMenu() {
        rebuildFontMenu()
    }

    func refreshRecentFiles() {
        rebuildRecentMenu()
        for wc in controllers {
            wc.refreshRecentFiles()
        }
    }

    private func openNewWindow(url: URL?, editMode: Bool) {
        let wc = DocumentWindowController(fileURL: url, theme: currentTheme, startInEditMode: editMode)
        if let active = NSApp.keyWindow, active !== wc.window {
            active.addTabbedWindow(wc.window!, ordered: .above)
        }
        wc.showWindow(nil)
        wc.window?.makeKeyAndOrderFront(nil)
        controllers.append(wc)
    }

    // MARK: - Menu Actions

    func openDocument(for targetWindow: DocumentWindowController?) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK, !panel.urls.isEmpty {
            let target = targetWindow ?? controllers.first
            if let target {
                for url in panel.urls {
                    target.openFileInTab(url.standardizedFileURL)
                }
                target.window?.makeKeyAndOrderFront(nil)
            } else {
                for url in panel.urls {
                    openFileURL(url)
                }
            }
        }
    }

    @objc private func openDocument(_ sender: Any?) {
        openDocument(for: NSApp.keyWindow?.windowController as? DocumentWindowController)
    }

    @objc private func newNote(_ sender: Any?) {
        if let active = (NSApp.keyWindow?.windowController as? DocumentWindowController) ?? controllers.first {
            active.openNewNoteTab()
            active.window?.makeKeyAndOrderFront(nil)
        } else {
            openNewWindow(url: nil, editMode: true)
        }
    }

    @objc private func newTab(_ sender: Any?) {
        if let active = (NSApp.keyWindow?.windowController as? DocumentWindowController) ?? controllers.first {
            active.openNewStartPageTab()
            active.window?.makeKeyAndOrderFront(nil)
        } else {
            openNewWindow(url: nil, editMode: false)
        }
    }

    @objc private func selectWidth(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = ReadingWidth(rawValue: raw) else { return }
        applyReadingWidth(mode)
    }

    @objc private func selectFont(_ sender: NSMenuItem) {
        guard let family = sender.representedObject as? String else { return }
        applyFontFamily(family)
    }

    private func rebuildFontMenu() {
        guard let menu = fontMenu else { return }
        menu.removeAllItems()
        let currentFont = AppSettings.shared.fontFamily

        let chooseItem = NSMenuItem(
            title: L10n.fontChooseMenu,
            action: #selector(DocumentWindowController.showFontPicker(_:)),
            keyEquivalent: ""
        )
        menu.addItem(chooseItem)
        menu.addItem(.separator())

        let defaultItem = NSMenuItem(title: L10n.fontSystemDefault, action: #selector(selectFont(_:)), keyEquivalent: "")
        defaultItem.representedObject = ""
        defaultItem.state = currentFont.isEmpty ? .on : .off
        menu.addItem(defaultItem)

        let entryMap = Dictionary(uniqueKeysWithValues: FontCatalog.allEntries().map { ($0.family, $0) })
        var quickFamilies: [String] = []
        for f in AppSettings.shared.favoriteFonts + AppSettings.shared.recentFonts {
            if entryMap[f] != nil && !quickFamilies.contains(f) {
                quickFamilies.append(f)
            }
            if quickFamilies.count >= 8 { break }
        }
        if !currentFont.isEmpty && entryMap[currentFont] != nil && !quickFamilies.contains(currentFont) {
            quickFamilies.insert(currentFont, at: 0)
        }

        for family in quickFamilies {
            guard let entry = entryMap[family] else { continue }
            let item = NSMenuItem(title: entry.bilingualName, action: #selector(selectFont(_:)), keyEquivalent: "")
            item.representedObject = family
            item.state = (family == currentFont) ? .on : .off
            item.attributedTitle = FontCatalog.attributedLabel(for: entry, fontSize: 13)
            menu.addItem(item)
        }

        let chineseList = FontCatalog.chineseEntries()
        if !chineseList.isEmpty {
            menu.addItem(.separator())
            let cjkRoot = NSMenuItem(title: L10n.fontSectionChinese, action: nil, keyEquivalent: "")
            let cjkMenu = NSMenu(title: L10n.fontSectionChinese)
            for entry in chineseList {
                let item = NSMenuItem(title: entry.bilingualName, action: #selector(selectFont(_:)), keyEquivalent: "")
                item.representedObject = entry.family
                item.state = (entry.family == currentFont) ? .on : .off
                item.attributedTitle = FontCatalog.attributedLabel(for: entry, fontSize: 13)
                cjkMenu.addItem(item)
            }
            cjkRoot.submenu = cjkMenu
            menu.addItem(cjkRoot)
        }
    }

    @objc private func selectTheme(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        applyThemeById(id)
    }

    @objc private func openRecentItem(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        openFileURL(url)
    }

    @objc private func clearRecentMenu(_ sender: Any?) {
        AppSettings.shared.clearRecentFiles()
        refreshRecentFiles()
    }

    private func rebuildRecentMenu() {
        guard let menu = recentMenu else { return }
        menu.removeAllItems()
        let files = AppSettings.shared.existingRecentFiles()
        if files.isEmpty {
            let empty = NSMenuItem(title: L10n.isChinese ? "无最近文件" : "No Recent Items", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        } else {
            for url in files.prefix(12) {
                let item = NSMenuItem(title: url.lastPathComponent, action: #selector(openRecentItem(_:)), keyEquivalent: "")
                item.representedObject = url
                item.toolTip = url.path
                menu.addItem(item)
            }
            menu.addItem(.separator())
            menu.addItem(withTitle: L10n.clearRecent, action: #selector(clearRecentMenu(_:)), keyEquivalent: "")
        }
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let lang = sender.representedObject as? String else { return }
        AppSettings.shared.language = lang
        setupMainMenu()
        for wc in controllers {
            wc.updateLocalization()
        }
    }

    @objc private func setAsDefaultApp(_ sender: Any?) {
        let res = DefaultAppRegistrar.setAsDefaultMarkdownViewer()
        let alert = NSAlert()
        alert.alertStyle = res.ok ? .informational : .warning
        alert.messageText = res.ok
            ? L10n.t("已设为默认 Markdown 阅读器", "Set as Default Markdown Viewer")
            : L10n.t("设置默认应用时遇到问题", "Could Not Set Default App")
        alert.informativeText = res.ok
            ? L10n.t("现在在访达中双击 .md、.markdown 和 .mmd 文件将默认用 Folio 打开。", "Double-clicking .md, .markdown, and .mmd files in Finder will now open in Folio.")
            : L10n.t("请尝试右键任意 .md 文件 → 显示简介 → 打开方式 → 选择 Folio → 全部更改。", "You can set Folio via Finder → Get Info → Open with → Change All.")
        alert.runModal()
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App Menu
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L10n.aboutApp, action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L10n.t("设为默认 Markdown 阅读器", "Set as Default Markdown Viewer"), action: #selector(setAsDefaultApp(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L10n.quitApp, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        // File Menu
        let fileItem = NSMenuItem()
        let fileMenu = NSMenu(title: L10n.menuFile)
        fileMenu.addItem(withTitle: L10n.newNote, action: #selector(newNote(_:)), keyEquivalent: "n")
        fileMenu.addItem(withTitle: L10n.newTab, action: #selector(newTab(_:)), keyEquivalent: "t")
        fileMenu.addItem(withTitle: L10n.openFile, action: #selector(openDocument(_:)), keyEquivalent: "o")
        let recentItem = NSMenuItem(title: L10n.openRecentMenu, action: nil, keyEquivalent: "")
        let rMenu = NSMenu(title: L10n.openRecentMenu)
        recentMenu = rMenu
        rebuildRecentMenu()
        recentItem.submenu = rMenu
        fileMenu.addItem(recentItem)
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: L10n.save, action: #selector(DocumentWindowController.saveDocument(_:)), keyEquivalent: "s")
        let saveAsItem = NSMenuItem(title: L10n.saveAs, action: #selector(DocumentWindowController.saveDocumentAs(_:)), keyEquivalent: "S")
        saveAsItem.keyEquivalentModifierMask = [.command, .shift]
        fileMenu.addItem(saveAsItem)
        fileMenu.addItem(withTitle: L10n.reload, action: #selector(DocumentWindowController.reloadDocument(_:)), keyEquivalent: "r")
        fileMenu.addItem(.separator())
        let exportPDFItem = NSMenuItem(title: L10n.exportPDF, action: #selector(DocumentWindowController.exportPDF(_:)), keyEquivalent: "P")
        exportPDFItem.keyEquivalentModifierMask = [.command, .shift]
        fileMenu.addItem(exportPDFItem)
        fileMenu.addItem(withTitle: L10n.exportHTML, action: #selector(DocumentWindowController.exportHTML(_:)), keyEquivalent: "")
        fileMenu.addItem(withTitle: L10n.printDoc, action: #selector(DocumentWindowController.printDocument(_:)), keyEquivalent: "p")
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: L10n.closeTab, action: #selector(DocumentWindowController.closeCurrentTab(_:)), keyEquivalent: "w")
        fileItem.submenu = fileMenu
        mainMenu.addItem(fileItem)

        // Edit Menu
        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: L10n.menuEdit)
        editMenu.addItem(withTitle: L10n.undo, action: Selector(("undo:")), keyEquivalent: "z")
        let redoItem = NSMenuItem(title: L10n.redo, action: Selector(("redo:")), keyEquivalent: "Z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redoItem)
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: L10n.cut, action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: L10n.copy, action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: L10n.paste, action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: L10n.selectAll, action: #selector(NSResponder.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: L10n.find, action: #selector(DocumentWindowController.showFindBar(_:)), keyEquivalent: "f")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        // View Menu
        let viewItem = NSMenuItem()
        let viewMenu = NSMenu(title: L10n.menuView)
        viewMenu.addItem(withTitle: L10n.toggleEditor, action: #selector(DocumentWindowController.toggleSplitEditor(_:)), keyEquivalent: "e")
        let tocItem = NSMenuItem(title: L10n.toggleTOC, action: #selector(DocumentWindowController.toggleTOC(_:)), keyEquivalent: "O")
        tocItem.keyEquivalentModifierMask = [.command, .shift]
        viewMenu.addItem(tocItem)
        let prevTabItem = NSMenuItem(title: L10n.t("上一个标签页", "Previous Tab"), action: #selector(DocumentWindowController.selectPreviousTab(_:)), keyEquivalent: "[")
        prevTabItem.keyEquivalentModifierMask = [.command, .shift]
        viewMenu.addItem(prevTabItem)
        let nextTabItem = NSMenuItem(title: L10n.t("下一个标签页", "Next Tab"), action: #selector(DocumentWindowController.selectNextTab(_:)), keyEquivalent: "]")
        nextTabItem.keyEquivalentModifierMask = [.command, .shift]
        viewMenu.addItem(nextTabItem)
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: L10n.zoomIn, action: #selector(DocumentWindowController.zoomIn(_:)), keyEquivalent: "+")
        viewMenu.addItem(withTitle: L10n.zoomOut, action: #selector(DocumentWindowController.zoomOut(_:)), keyEquivalent: "-")
        viewMenu.addItem(withTitle: L10n.actualSize, action: #selector(DocumentWindowController.resetZoom(_:)), keyEquivalent: "0")
        viewMenu.addItem(.separator())

        let widthItem = NSMenuItem(title: L10n.readingWidth, action: nil, keyEquivalent: "")
        let widthMenu = NSMenu(title: L10n.readingWidth)
        widthMenuItems = []
        let currentW = AppSettings.shared.readingWidth
        for mode in ReadingWidth.allCases {
            let item = NSMenuItem(title: mode.displayName, action: #selector(selectWidth(_:)), keyEquivalent: "")
            item.representedObject = mode.rawValue
            item.state = (mode == currentW) ? .on : .off
            widthMenu.addItem(item)
            widthMenuItems.append(item)
        }
        widthItem.submenu = widthMenu
        viewMenu.addItem(widthItem)

        let fontItem = NSMenuItem(title: L10n.readingFont, action: nil, keyEquivalent: "")
        let fMenu = NSMenu(title: L10n.readingFont)
        fontMenu = fMenu
        rebuildFontMenu()
        fontItem.submenu = fMenu
        viewMenu.addItem(fontItem)

        let themeItem = NSMenuItem(title: L10n.theme, action: nil, keyEquivalent: "")
        let themeMenu = NSMenu(title: L10n.theme)
        themeMenuItems = []
        for t in ThemeRegistry.shared.themes {
            let suffix = t.isDark ? (L10n.isChinese ? " (深色)" : " (Dark)") : ""
            let item = NSMenuItem(title: t.displayName + suffix, action: #selector(selectTheme(_:)), keyEquivalent: "")
            item.representedObject = t.id
            item.state = t.id == currentTheme.id ? .on : .off
            themeMenu.addItem(item)
            themeMenuItems.append(item)
        }
        themeItem.submenu = themeMenu
        viewMenu.addItem(themeItem)

        let langItem = NSMenuItem(title: L10n.language, action: nil, keyEquivalent: "")
        let langMenu = NSMenu(title: L10n.language)
        langMenuItems = []
        for (title, code) in [(L10n.langAuto, "auto"), (L10n.langZh, "zh-Hans"), (L10n.langEn, "en")] {
            let item = NSMenuItem(title: title, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            item.representedObject = code
            item.state = AppSettings.shared.language == code ? .on : .off
            langMenu.addItem(item)
            langMenuItems.append(item)
        }
        langItem.submenu = langMenu
        viewMenu.addItem(langItem)

        viewItem.submenu = viewMenu
        mainMenu.addItem(viewItem)

        NSApp.mainMenu = mainMenu
    }
}
