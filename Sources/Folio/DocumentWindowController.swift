import AppKit

final class DocumentScrollView: NSScrollView {
    var onDropFiles: (([URL]) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [
            .urlReadingFileURLsOnly: true
        ]) as? [URL], !urls.isEmpty else { return false }
        onDropFiles?(urls)
        return true
    }
}

struct DocumentTabState {
    let id: UUID
    var fileURL: URL?
    var title: String
    var rawMarkdown: String
    var parsedDoc: ParsedMarkdownDocument?
    var isDirty: Bool
    var isShowingStartPage: Bool
    var isWelcomeDocument: Bool
    var scrollY: CGFloat
}

final class DocumentWindowController: NSWindowController, NSWindowDelegate, NSSplitViewDelegate, NSToolbarDelegate, MarkdownCanvasDelegate, SidebarTOCDelegate, FindBarDelegate {
    private let splitVC = NSSplitViewController()
    private var sidebarItem: NSSplitViewItem!
    private var mainItem: NSSplitViewItem!
    private let tocSidebar = SidebarTOCView()
    private let tabStripView = TabStripView()
    private var tabStripHeightConstraint: NSLayoutConstraint!
    private let editorPreviewSplit = NSSplitView()
    private let sourceEditor = SourceEditorView()
    private let contentContainer = NSView()
    private let scrollView = DocumentScrollView()
    private let canvasView = MarkdownCanvasView()
    private let startPageView = StartPageView()
    private let findBar = FindBarView()
    private let statusBar = NSTextField(labelWithString: "")
    private let mainToolbarBg = NSView()
    private let mainToolbarBottomLine = NSView()

    private var tabs: [DocumentTabState] = []
    private var activeTabID: UUID = UUID()

    private var fileURL: URL?
    private var isWelcomeDocument: Bool = false
    private(set) var isShowingStartPage: Bool = false
    private var rawMarkdown: String = ""
    private var parsedDoc: ParsedMarkdownDocument?
    private var theme: TintaTheme
    private var zoom: CGFloat = AppSettings.shared.zoom
    private var tocVisible: Bool = AppSettings.shared.tocVisible
    private var editorVisible: Bool = AppSettings.shared.editorVisible
    private var isDirty: Bool = false
    private var fileWatcher: DispatchSourceFileSystemObject?
    private var suppressWatcherUntil: Date = .distantPast
    private var lastViewportWidth: CGFloat = 0
    private var editDebounceItem: DispatchWorkItem?
    private var isRestoringSplit: Bool = true
    private var isInitialized: Bool = false

    // Toolbar controls
    private let toolbarTitleLabel = NSTextField(labelWithString: "Folio")
    private let toolbarFontSizeLabel = NSTextField(labelWithString: "16")
    private var toolbarEditItem: NSToolbarItem?
    private var toolbarFontItem: NSToolbarItem?
    private var toolbarFontButton: NSButton?
    private var toolbarWidthItem: NSMenuToolbarItem?
    private var toolbarThemeItem: NSMenuToolbarItem?
    private var toolbarExportItem: NSMenuToolbarItem?
    private let fontPicker = FontPickerPopover()

    init(fileURL: URL?, theme: TintaTheme, startInEditMode: Bool = false) {
        self.fileURL = fileURL
        self.theme = theme
        if startInEditMode {
            self.editorVisible = true
        }

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1080, height: 760),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.minSize = NSSize(width: 560, height: 420)
        win.titlebarAppearsTransparent = true
        win.toolbarStyle = .unified
        win.titleVisibility = .hidden
        win.tabbingMode = .disallowed
        super.init(window: win)
        win.delegate = self

        let initialTab = DocumentTabState(
            id: activeTabID,
            fileURL: fileURL,
            title: fileURL?.lastPathComponent ?? "TintaMac",
            rawMarkdown: "",
            parsedDoc: nil,
            isDirty: false,
            isShowingStartPage: (fileURL == nil && !startInEditMode),
            isWelcomeDocument: false,
            scrollY: 0
        )
        tabs = [initialTab]

        setupUI(for: win)
        setupToolbar(for: win)
        fontPicker.onSelectFont = { family in
            AppDelegate.shared?.applyFontFamily(family)
        }
        fontPicker.onFavoritesChanged = {
            AppDelegate.shared?.refreshFontMenu()
        }

        // Restore window size/position AFTER setting contentViewController so AppKit doesn't override it
        if let savedFrame = AppSettings.shared.windowFrameString {
            win.setFrame(from: savedFrame)
        } else {
            win.center()
        }
        win.setFrameAutosaveName("FolioMainWindow")
        isInitialized = true

        applyTheme(theme)

        if let url = fileURL {
            loadFile(url, preserveScroll: false)
        } else if startInEditMode {
            loadNewNote()
        } else {
            showStartPage()
        }

        restoreSplitStates()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        stopWatcher()
        NotificationCenter.default.removeObserver(self)
    }

    private func setupUI(for win: NSWindow) {
        let tocVC = NSViewController()
        tocSidebar.delegate = self
        tocVC.view = tocSidebar

        let mainVC = NSViewController()
        let mainHost = NSView()
        mainHost.wantsLayer = true
        mainVC.view = mainHost

        mainToolbarBg.wantsLayer = true
        mainToolbarBg.translatesAutoresizingMaskIntoConstraints = false
        mainHost.addSubview(mainToolbarBg)

        mainToolbarBottomLine.wantsLayer = true
        mainToolbarBottomLine.translatesAutoresizingMaskIntoConstraints = false
        mainHost.addSubview(mainToolbarBottomLine)

        tabStripView.translatesAutoresizingMaskIntoConstraints = false
        tabStripView.isHidden = true
        tabStripView.onSelectTab = { [weak self] id in self?.activateTab(id: id) }
        tabStripView.onCloseTab = { [weak self] id in self?.closeTab(id: id) }
        tabStripView.onCloseOtherTabs = { [weak self] id in self?.closeOtherTabs(keeping: id) }
        tabStripView.onNewTab = { [weak self] in self?.openNewStartPageTab() }
        tabStripView.onRevealTab = { url in NSWorkspace.shared.activateFileViewerSelecting([url]) }
        mainHost.addSubview(tabStripView)

        editorPreviewSplit.isVertical = true
        editorPreviewSplit.dividerStyle = .thin
        editorPreviewSplit.delegate = self
        editorPreviewSplit.translatesAutoresizingMaskIntoConstraints = false
        mainHost.addSubview(editorPreviewSplit)

        sourceEditor.isHidden = !editorVisible
        sourceEditor.onTextChanged = { [weak self] newText in
            self?.handleEditorTextChanged(newText)
        }

        contentContainer.wantsLayer = true
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.documentView = canvasView
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.onDropFiles = { urls in
            for u in urls {
                AppDelegate.shared?.openFileURL(u)
            }
        }
        canvasView.delegate = self

        contentContainer.addSubview(scrollView)

        startPageView.translatesAutoresizingMaskIntoConstraints = false
        startPageView.isHidden = true
        startPageView.onOpenFileDialog = { [weak self] in
            AppDelegate.shared?.openDocument(for: self)
        }
        startPageView.onNewNote = { [weak self] in
            self?.openNewNoteTab()
        }
        startPageView.onOpenGuide = { [weak self] in
            self?.loadWelcomeDocument()
        }
        startPageView.onSelectRecentFile = { [weak self] url in
            self?.loadFile(url, preserveScroll: false)
        }
        startPageView.onSelectTheme = { id in
            AppDelegate.shared?.applyThemeById(id)
        }
        startPageView.onClearRecent = {
            AppSettings.shared.clearRecentFiles()
            AppDelegate.shared?.refreshRecentFiles()
        }
        startPageView.onDropFiles = { [weak self] urls in
            for u in urls {
                self?.openFileInTab(u)
            }
        }
        contentContainer.addSubview(startPageView)

        findBar.delegate = self
        findBar.isHidden = true
        findBar.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(findBar)

        statusBar.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        statusBar.alignment = .right
        statusBar.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(statusBar)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: contentContainer.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),

            startPageView.topAnchor.constraint(equalTo: contentContainer.topAnchor),
            startPageView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor),
            startPageView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor),
            startPageView.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor),

            findBar.topAnchor.constraint(equalTo: contentContainer.topAnchor, constant: 12),
            findBar.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor, constant: -20),
            findBar.heightAnchor.constraint(equalToConstant: 40),

            statusBar.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor, constant: -16),
            statusBar.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor, constant: -6),

            mainToolbarBg.topAnchor.constraint(equalTo: mainHost.topAnchor),
            mainToolbarBg.leadingAnchor.constraint(equalTo: mainHost.leadingAnchor),
            mainToolbarBg.trailingAnchor.constraint(equalTo: mainHost.trailingAnchor),
            mainToolbarBg.bottomAnchor.constraint(equalTo: mainHost.safeAreaLayoutGuide.topAnchor),

            mainToolbarBottomLine.leadingAnchor.constraint(equalTo: mainHost.leadingAnchor),
            mainToolbarBottomLine.trailingAnchor.constraint(equalTo: mainHost.trailingAnchor),
            mainToolbarBottomLine.bottomAnchor.constraint(equalTo: mainHost.safeAreaLayoutGuide.topAnchor),
            mainToolbarBottomLine.heightAnchor.constraint(equalToConstant: 1),

            tabStripView.topAnchor.constraint(equalTo: mainHost.safeAreaLayoutGuide.topAnchor),
            tabStripView.leadingAnchor.constraint(equalTo: mainHost.leadingAnchor),
            tabStripView.trailingAnchor.constraint(equalTo: mainHost.trailingAnchor),

            editorPreviewSplit.topAnchor.constraint(equalTo: tabStripView.bottomAnchor),
            editorPreviewSplit.leadingAnchor.constraint(equalTo: mainHost.leadingAnchor),
            editorPreviewSplit.trailingAnchor.constraint(equalTo: mainHost.trailingAnchor),
            editorPreviewSplit.bottomAnchor.constraint(equalTo: mainHost.bottomAnchor)
        ])

        tabStripHeightConstraint = tabStripView.heightAnchor.constraint(equalToConstant: 0)
        tabStripHeightConstraint.isActive = true

        editorPreviewSplit.addArrangedSubview(sourceEditor)
        editorPreviewSplit.addArrangedSubview(contentContainer)
        sourceEditor.widthAnchor.constraint(greaterThanOrEqualToConstant: 260).isActive = true

        sidebarItem = NSSplitViewItem(sidebarWithViewController: tocVC)
        sidebarItem.allowsFullHeightLayout = true
        sidebarItem.canCollapse = true
        sidebarItem.titlebarSeparatorStyle = .none
        sidebarItem.minimumThickness = 200
        sidebarItem.maximumThickness = 560
        sidebarItem.isCollapsed = isShowingStartPage || !tocVisible

        mainItem = NSSplitViewItem(viewController: mainVC)
        mainItem.allowsFullHeightLayout = true
        mainItem.minimumThickness = 360
        mainItem.titlebarSeparatorStyle = .none

        splitVC.addSplitViewItem(sidebarItem)
        splitVC.addSplitViewItem(mainItem)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleSidebarSplitResize(_:)),
            name: NSSplitView.didResizeSubviewsNotification,
            object: splitVC.splitView
        )
        win.contentViewController = splitVC
    }

    @objc private func handleSidebarSplitResize(_ notification: Notification) {
        splitViewDidResizeSubviews(notification)
    }

    func windowDidResize(_ notification: Notification) {
        saveWindowFrame()
        let w = scrollView.contentSize.width
        if abs(w - lastViewportWidth) > 4 {
            relayout(preserveScroll: true)
        }
    }

    func windowDidMove(_ notification: Notification) {
        saveWindowFrame()
    }

    func windowWillClose(_ notification: Notification) {
        saveWindowFrame()
    }

    func splitViewDidResizeSubviews(_ notification: Notification) {
        guard !isRestoringSplit, isInitialized else { return }
        if (notification.object as? NSSplitView) === splitVC.splitView,
           !sidebarItem.isCollapsed,
           !isShowingStartPage {
            let w = tocSidebar.frame.width
            if w >= 160 && w <= 560 {
                AppSettings.shared.tocWidth = w
            }
        }
        if (notification.object as? NSSplitView) === editorPreviewSplit,
           editorVisible && !sourceEditor.isHidden {
            let totalW = editorPreviewSplit.bounds.width
            if totalW > 200 {
                AppSettings.shared.editorRatio = sourceEditor.frame.width / totalW
            }
        }
        let w = scrollView.contentSize.width
        if abs(w - lastViewportWidth) > 4 {
            relayout(preserveScroll: true)
        }
    }

    func saveWindowFrame() {
        guard isInitialized, let desc = window?.frameDescriptor else { return }
        AppSettings.shared.windowFrameString = desc
        if !isRestoringSplit && !sidebarItem.isCollapsed && !isShowingStartPage {
            let w = tocSidebar.frame.width
            if w >= 160 && w <= 560 {
                AppSettings.shared.tocWidth = w
            }
        }
    }

    private func restoreSplitStates() {
        isRestoringSplit = true
        sidebarItem.isCollapsed = isShowingStartPage || !tocVisible
        sourceEditor.isHidden = isShowingStartPage || !editorVisible
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.splitVC.splitView.layoutSubtreeIfNeeded()
            if self.tocVisible && !self.isShowingStartPage {
                self.splitVC.splitView.setPosition(AppSettings.shared.tocWidth, ofDividerAt: 0)
            }
            if self.editorVisible && !self.isShowingStartPage {
                let totalW = max(600, self.editorPreviewSplit.bounds.width)
                self.editorPreviewSplit.setPosition(totalW * AppSettings.shared.editorRatio, ofDividerAt: 0)
            }
            self.isRestoringSplit = false
            self.relayout(preserveScroll: false)
        }
    }

    func updateLocalization() {
        tocSidebar.updateLocalization()
        findBar.updateLocalization()
        if isShowingStartPage {
            window?.title = "Folio"
            startPageView.reload(theme: theme, recentFiles: AppSettings.shared.existingRecentFiles())
        } else if isWelcomeDocument {
            loadWelcomeDocument()
        }
        updateToolbarState()
    }

    func refreshRecentFiles() {
        if isShowingStartPage {
            startPageView.reload(theme: theme, recentFiles: AppSettings.shared.existingRecentFiles())
        }
    }

    func applyReadingWidth() {
        relayout(preserveScroll: true)
        updateToolbarState()
    }

    func applyFontFamily() {
        relayout(preserveScroll: true)
        updateToolbarState()
    }

    func applyTheme(_ newTheme: TintaTheme) {
        self.theme = newTheme
        window?.appearance = newTheme.appearance
        window?.backgroundColor = newTheme.pageBackground
        mainToolbarBg.layer?.backgroundColor = newTheme.pageBackground.cgColor
        mainToolbarBottomLine.layer?.backgroundColor = newTheme.line.cgColor
        scrollView.backgroundColor = newTheme.pageBackground
        canvasView.theme = newTheme
        sourceEditor.applyTheme(newTheme, zoom: zoom)
        findBar.applyTheme(newTheme)
        statusBar.textColor = newTheme.inkSoft.withAlphaComponent(0.75)
        if isShowingStartPage {
            startPageView.reload(theme: newTheme, recentFiles: AppSettings.shared.existingRecentFiles())
        }
        if let doc = parsedDoc {
            tocSidebar.update(headings: doc.headings, theme: newTheme, zoom: zoom)
        }
        refreshTabStrip()
        relayout(preserveScroll: true)
        updateToolbarState()
    }

    // MARK: - Multi-Tab Management

    private func refreshTabStrip() {
        let showStrip = tabs.count >= 2
        tabStripView.isHidden = !showStrip
        tabStripHeightConstraint.constant = showStrip ? 34 : 0
        let infos = tabs.map { t in
            TabItemInfo(
                id: t.id,
                title: t.id == activeTabID ? (window?.title ?? t.title) : t.title,
                fileURL: t.fileURL,
                isDirty: t.id == activeTabID ? isDirty : t.isDirty,
                isActive: t.id == activeTabID
            )
        }
        tabStripView.reload(tabs: infos, theme: theme)
    }

    private func saveActiveTabSnapshot() {
        guard let idx = tabs.firstIndex(where: { $0.id == activeTabID }) else { return }
        tabs[idx].fileURL = fileURL
        tabs[idx].title = window?.title ?? (fileURL?.lastPathComponent ?? "TintaMac")
        tabs[idx].rawMarkdown = rawMarkdown
        tabs[idx].parsedDoc = parsedDoc
        tabs[idx].isDirty = isDirty
        tabs[idx].isShowingStartPage = isShowingStartPage
        tabs[idx].isWelcomeDocument = isWelcomeDocument
        tabs[idx].scrollY = scrollView.contentView.bounds.origin.y
    }

    func activateTab(id: UUID) {
        guard id != activeTabID, let target = tabs.first(where: { $0.id == id }) else { return }
        saveActiveTabSnapshot()
        activeTabID = id
        stopWatcher()

        fileURL = target.fileURL
        rawMarkdown = target.rawMarkdown
        parsedDoc = target.parsedDoc
        isDirty = target.isDirty
        isWelcomeDocument = target.isWelcomeDocument
        window?.isDocumentEdited = isDirty
        window?.representedURL = fileURL
        window?.title = target.title

        if target.isShowingStartPage {
            showStartPage()
        } else {
            isShowingStartPage = false
            startPageView.isHidden = true
            scrollView.isHidden = false
            statusBar.isHidden = false
            sidebarItem.isCollapsed = !tocVisible
            sourceEditor.isHidden = !editorVisible
            sourceEditor.text = rawMarkdown
            if let doc = parsedDoc {
                self.parsedDoc = doc
                relayout(preserveScroll: false)
                let ms = Double(doc.parseTimeUs) / 1000.0
                statusBar.stringValue = String(format: "%.2f ms · %@ · %d%%", ms, theme.displayName, Int(zoom * 100))
            } else {
                parseAndRender(preserveScroll: false)
            }
            scrollView.contentView.scroll(to: NSPoint(x: 0, y: target.scrollY))
            scrollView.reflectScrolledClipView(scrollView.contentView)
            if let url = fileURL {
                startWatcher(for: url)
            }
        }
        restoreSplitStates()
        refreshTabStrip()
        updateToolbarState()
    }

    func openFileInTab(_ url: URL) {
        let std = url.standardizedFileURL
        if let existing = tabs.first(where: { $0.fileURL?.standardizedFileURL == std }) {
            activateTab(id: existing.id)
            return
        }
        if isShowingStartPage {
            loadFile(std, preserveScroll: false)
            return
        }
        saveActiveTabSnapshot()
        let newID = UUID()
        tabs.append(DocumentTabState(
            id: newID,
            fileURL: std,
            title: std.lastPathComponent,
            rawMarkdown: "",
            parsedDoc: nil,
            isDirty: false,
            isShowingStartPage: false,
            isWelcomeDocument: false,
            scrollY: 0
        ))
        activeTabID = newID
        loadFile(std, preserveScroll: false)
    }

    func openNewStartPageTab() {
        saveActiveTabSnapshot()
        let newID = UUID()
        tabs.append(DocumentTabState(
            id: newID,
            fileURL: nil,
            title: "Folio",
            rawMarkdown: "",
            parsedDoc: nil,
            isDirty: false,
            isShowingStartPage: true,
            isWelcomeDocument: false,
            scrollY: 0
        ))
        activeTabID = newID
        showStartPage()
    }

    func openNewNoteTab() {
        if isShowingStartPage {
            loadNewNote()
            setEditorVisible(true)
            return
        }
        saveActiveTabSnapshot()
        let newID = UUID()
        tabs.append(DocumentTabState(
            id: newID,
            fileURL: nil,
            title: L10n.untitledTitle,
            rawMarkdown: "# Untitled\n\n",
            parsedDoc: nil,
            isDirty: false,
            isShowingStartPage: false,
            isWelcomeDocument: false,
            scrollY: 0
        ))
        activeTabID = newID
        loadNewNote()
        setEditorVisible(true)
    }

    func closeTab(id: UUID) {
        guard tabs.count > 1 else {
            window?.performClose(nil)
            return
        }
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        tabs.remove(at: idx)
        if id == activeTabID {
            let nextIdx = min(idx, tabs.count - 1)
            let nextID = tabs[nextIdx].id
            // Reset activeTabID temporarily so activateTab performs full restore
            activeTabID = UUID()
            activateTab(id: nextID)
        } else {
            refreshTabStrip()
        }
    }

    func closeOtherTabs(keeping id: UUID) {
        if id != activeTabID {
            activateTab(id: id)
        }
        tabs.removeAll { $0.id != id }
        refreshTabStrip()
    }

    @objc func closeCurrentTab(_ sender: Any?) {
        closeTab(id: activeTabID)
    }

    @objc func selectNextTab(_ sender: Any?) {
        guard tabs.count > 1, let idx = tabs.firstIndex(where: { $0.id == activeTabID }) else { return }
        let next = tabs[(idx + 1) % tabs.count].id
        activateTab(id: next)
    }

    @objc func selectPreviousTab(_ sender: Any?) {
        guard tabs.count > 1, let idx = tabs.firstIndex(where: { $0.id == activeTabID }) else { return }
        let prev = tabs[(idx - 1 + tabs.count) % tabs.count].id
        activateTab(id: prev)
    }

    func showStartPage() {
        isShowingStartPage = true
        isWelcomeDocument = false
        fileURL = nil
        window?.representedURL = nil
        window?.title = "Folio"
        startPageView.isHidden = false
        scrollView.isHidden = true
        statusBar.isHidden = true
        sidebarItem.isCollapsed = true
        sourceEditor.isHidden = true
        startPageView.reload(theme: theme, recentFiles: AppSettings.shared.existingRecentFiles())
        refreshTabStrip()
        updateToolbarState()
    }

    private func exitStartPage() {
        guard isShowingStartPage else { return }
        isShowingStartPage = false
        startPageView.isHidden = true
        scrollView.isHidden = false
        statusBar.isHidden = false
        sidebarItem.isCollapsed = !tocVisible
        sourceEditor.isHidden = !editorVisible
        restoreSplitStates()
    }

    func loadFile(_ url: URL, preserveScroll: Bool) {
        exitStartPage()
        self.isWelcomeDocument = false
        self.fileURL = url
        window?.representedURL = url
        window?.title = url.lastPathComponent
        setDirty(false)
        AppSettings.shared.addRecentFile(url)
        AppDelegate.shared?.refreshRecentFiles()
        refreshTabStrip()
        updateToolbarState()

        let prevScrollY = scrollView.contentView.bounds.origin.y
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            rawMarkdown = "# Unable to read file\n\n`\(url.path)` could not be decoded as UTF-8."
            sourceEditor.text = rawMarkdown
            parseAndRender(preserveScroll: false)
            return
        }
        if url.pathExtension.lowercased() == "mmd" {
            rawMarkdown = "```mermaid\n\(text)\n```"
        } else {
            rawMarkdown = text
        }
        sourceEditor.text = rawMarkdown
        parseAndRender(preserveScroll: preserveScroll)
        if preserveScroll {
            scrollView.contentView.scroll(to: NSPoint(x: 0, y: prevScrollY))
            scrollView.reflectScrolledClipView(scrollView.contentView)
        }
        startWatcher(for: url)
    }

    private func loadNewNote() {
        exitStartPage()
        isWelcomeDocument = false
        window?.title = L10n.untitledTitle
        rawMarkdown = "# Untitled\n\n"
        sourceEditor.text = rawMarkdown
        setDirty(false)
        parseAndRender(preserveScroll: false)
        refreshTabStrip()
    }

    func loadWelcomeDocument() {
        exitStartPage()
        isWelcomeDocument = true
        window?.title = L10n.welcomeTitle
        rawMarkdown = L10n.welcomeMarkdown
        sourceEditor.text = rawMarkdown
        parseAndRender(preserveScroll: false)
        refreshTabStrip()
    }

    private func handleEditorTextChanged(_ newText: String) {
        rawMarkdown = newText
        setDirty(true)
        editDebounceItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.parseAndRender(preserveScroll: true)
        }
        editDebounceItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: item)
    }

    private func setDirty(_ dirty: Bool) {
        isDirty = dirty
        window?.isDocumentEdited = dirty
        refreshTabStrip()
        updateToolbarState()
    }

    private func setEditorVisible(_ visible: Bool) {
        editorVisible = visible
        AppSettings.shared.editorVisible = visible
        isRestoringSplit = true
        sourceEditor.isHidden = !visible
        if visible {
            let totalW = max(600, editorPreviewSplit.bounds.width)
            editorPreviewSplit.setPosition(totalW * AppSettings.shared.editorRatio, ofDividerAt: 0)
            sourceEditor.focusEditor()
        } else {
            window?.makeFirstResponder(canvasView)
        }
        updateToolbarState()
        DispatchQueue.main.async { [weak self] in
            self?.isRestoringSplit = false
            self?.relayout(preserveScroll: true)
        }
    }

    private func parseAndRender(preserveScroll: Bool) {
        let doc = ParsedMarkdownDocument.parse(rawMarkdown)
        self.parsedDoc = doc
        relayout(preserveScroll: preserveScroll)
        let ms = Double(doc.parseTimeUs) / 1000.0
        statusBar.stringValue = String(format: "%.2f ms · %@ · %d%%", ms, theme.displayName, Int(zoom * 100))
    }

    private func relayout(preserveScroll: Bool) {
        guard let doc = parsedDoc else { return }
        let prevY = scrollView.contentView.bounds.origin.y
        let w = max(320, scrollView.contentSize.width)
        lastViewportWidth = w
        let laid = MarkdownLayoutEngine.layout(
            document: doc,
            baseURL: fileURL,
            viewportWidth: w,
            zoom: zoom,
            theme: theme,
            readingWidth: AppSettings.shared.readingWidth,
            fontFamily: AppSettings.shared.fontFamily
        )
        canvasView.layoutDocument = laid
        tocSidebar.update(headings: laid.headings, theme: theme, zoom: zoom)
        if !findBar.isHidden, !canvasView.searchQuery.isEmpty {
            let q = canvasView.searchQuery
            canvasView.searchQuery = q
            findBar.updateCount(current: canvasView.currentSearchIndex, total: canvasView.searchMatches.count)
        }
        if preserveScroll {
            scrollView.contentView.scroll(to: NSPoint(x: 0, y: min(prevY, max(0, laid.totalHeight - scrollView.contentSize.height))))
            scrollView.reflectScrolledClipView(scrollView.contentView)
        }
    }

    // MARK: - Actions

    @objc func toggleSplitEditor(_ sender: Any?) {
        setEditorVisible(!editorVisible)
    }

    @objc func saveDocument(_ sender: Any?) {
        if let url = fileURL {
            writeMarkdown(to: url)
        } else {
            saveDocumentAs(sender)
        }
    }

    @objc func saveDocumentAs(_ sender: Any?) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = fileURL?.lastPathComponent ?? "Untitled.md"
        panel.allowedContentTypes = [.init(filenameExtension: "md") ?? .plainText]
        if panel.runModal() == .OK, let url = panel.url {
            writeMarkdown(to: url)
            self.fileURL = url
            window?.representedURL = url
            window?.title = url.lastPathComponent
            startWatcher(for: url)
        }
    }

    private func writeMarkdown(to url: URL) {
        suppressWatcherUntil = Date().addingTimeInterval(0.3)
        do {
            try rawMarkdown.write(to: url, atomically: true, encoding: .utf8)
            setDirty(false)
            AppSettings.shared.addRecentFile(url)
            AppDelegate.shared?.refreshRecentFiles()
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    @objc func exportPDF(_ sender: Any?) {
        guard let doc = parsedDoc else { return }
        let panel = NSSavePanel()
        let baseName = fileURL?.deletingPathExtension().lastPathComponent ?? "Document"
        panel.nameFieldStringValue = "\(baseName).pdf"
        panel.allowedContentTypes = [.pdf]
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try DocumentExporter.exportPDF(
                    document: doc,
                    baseURL: fileURL,
                    theme: theme,
                    readingWidth: AppSettings.shared.readingWidth,
                    fontFamily: AppSettings.shared.fontFamily,
                    to: url
                )
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }

    @objc func exportHTML(_ sender: Any?) {
        guard let doc = parsedDoc else { return }
        let panel = NSSavePanel()
        let baseName = fileURL?.deletingPathExtension().lastPathComponent ?? "Document"
        panel.nameFieldStringValue = "\(baseName).html"
        panel.allowedContentTypes = [.html]
        if panel.runModal() == .OK, let url = panel.url {
            let html = DocumentExporter.exportHTML(
                document: doc,
                theme: theme,
                title: baseName,
                fontFamily: AppSettings.shared.fontFamily
            )
            do {
                try html.write(to: url, atomically: true, encoding: .utf8)
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }

    @objc func printDocument(_ sender: Any?) {
        let op = NSPrintOperation(view: canvasView)
        op.showsPrintPanel = true
        op.showsProgressPanel = true
        if let win = window {
            op.runModal(for: win, delegate: nil, didRun: nil, contextInfo: nil)
        }
    }

    @objc func toggleTOC(_ sender: Any?) {
        tocVisible.toggle()
        AppSettings.shared.tocVisible = tocVisible
        isRestoringSplit = true
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.18
            sidebarItem.animator().isCollapsed = !tocVisible
        }, completionHandler: { [weak self] in
            guard let self else { return }
            if self.tocVisible {
                self.splitVC.splitView.setPosition(AppSettings.shared.tocWidth, ofDividerAt: 0)
            }
            self.isRestoringSplit = false
            self.relayout(preserveScroll: true)
        })
    }

    @objc func showFindBar(_ sender: Any?) {
        findBar.isHidden = false
        findBar.focus()
    }

    @objc func reloadDocument(_ sender: Any?) {
        if let url = fileURL {
            loadFile(url, preserveScroll: true)
        } else {
            parseAndRender(preserveScroll: true)
        }
    }

    @objc func zoomIn(_ sender: Any?) {
        zoom = min(2.2, zoom + 0.1)
        AppSettings.shared.zoom = zoom
        sourceEditor.applyTheme(theme, zoom: zoom)
        parseAndRender(preserveScroll: true)
        updateToolbarState()
    }

    @objc func zoomOut(_ sender: Any?) {
        zoom = max(0.7, zoom - 0.1)
        AppSettings.shared.zoom = zoom
        sourceEditor.applyTheme(theme, zoom: zoom)
        parseAndRender(preserveScroll: true)
        updateToolbarState()
    }

    @objc func resetZoom(_ sender: Any?) {
        zoom = 1.0
        AppSettings.shared.zoom = zoom
        sourceEditor.applyTheme(theme, zoom: zoom)
        parseAndRender(preserveScroll: true)
        updateToolbarState()
    }

    // MARK: - Delegates

    func tocDidSelectHeading(_ heading: TOCHeading) {
        scrollToY(heading.yOffset - 16)
    }

    func canvasDidClickLink(_ url: String) {
        if url.hasPrefix("#") {
            let slug = String(url.dropFirst())
            if let y = canvasView.layoutDocument?.anchorOffsets[slug] {
                scrollToY(y - 16)
            }
            return
        }
        if let parsed = URL(string: url), parsed.scheme == "http" || parsed.scheme == "https" {
            NSWorkspace.shared.open(parsed)
            return
        }
        if let base = fileURL?.deletingLastPathComponent() {
            let target = base.appendingPathComponent(url).standardizedFileURL
            if FileManager.default.fileExists(atPath: target.path) {
                let ext = target.pathExtension.lowercased()
                if ["md", "markdown", "mmd"].contains(ext) {
                    AppDelegate.shared?.openFileURL(target)
                } else {
                    NSWorkspace.shared.open(target)
                }
            }
        }
    }

    func canvasDidRequestFind(initialQuery: String?) {
        findBar.isHidden = false
        if let q = initialQuery, !q.isEmpty {
            findBar.setQuery(q)
        }
        findBar.focus()
    }

    func canvasDidRequestToggleEditor() {
        toggleSplitEditor(nil)
    }

    func canvasDidRequestToggleTOC() {
        toggleTOC(nil)
    }

    func canvasDidRequestReload() {
        reloadDocument(nil)
    }

    func canvasDidRequestExportPDF() {
        exportPDF(nil)
    }

    func canvasDidRequestExportHTML() {
        exportHTML(nil)
    }

    func canvasDidRequestPrint() {
        printDocument(nil)
    }

    func canvasDidRequestRevealInFinder() {
        revealInFinder(nil)
    }

    func canvasCurrentFileURL() -> URL? {
        fileURL
    }

    func findBarQueryChanged(_ query: String) {
        canvasView.searchQuery = query
        findBar.updateCount(current: canvasView.currentSearchIndex, total: canvasView.searchMatches.count)
        scrollToCurrentMatch()
    }

    func findBarStep(_ delta: Int) {
        let total = canvasView.searchMatches.count
        guard total > 0 else { return }
        canvasView.currentSearchIndex = (canvasView.currentSearchIndex + delta + total) % total
        findBar.updateCount(current: canvasView.currentSearchIndex, total: total)
        scrollToCurrentMatch()
    }

    func findBarCloseRequested() {
        findBar.isHidden = true
        canvasView.searchQuery = ""
        window?.makeFirstResponder(canvasView)
    }

    private func scrollToCurrentMatch() {
        guard canvasView.currentSearchIndex < canvasView.searchMatches.count else { return }
        let r = canvasView.searchMatches[canvasView.currentSearchIndex].rect
        scrollToY(r.minY - scrollView.contentSize.height * 0.35)
    }

    private func scrollToY(_ targetY: CGFloat) {
        let maxY = max(0, canvasView.frame.height - scrollView.contentSize.height)
        let clamped = max(0, min(maxY, targetY))
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            scrollView.contentView.animator().setBoundsOrigin(NSPoint(x: 0, y: clamped))
        }
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    // MARK: - Live File Watcher

    private func startWatcher(for url: URL) {
        stopWatcher()
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete], queue: .main)
        src.setEventHandler { [weak self, weak src] in
            guard let self, let src else { return }
            if Date() < self.suppressWatcherUntil { return }
            let flags = src.data
            if flags.contains(.rename) || flags.contains(.delete) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    guard !self.isDirty else { return }
                    if FileManager.default.fileExists(atPath: url.path) {
                        self.loadFile(url, preserveScroll: true)
                    } else {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            if !self.isDirty && FileManager.default.fileExists(atPath: url.path) {
                                self.loadFile(url, preserveScroll: true)
                            }
                        }
                    }
                }
            } else if !self.isDirty {
                self.loadFile(url, preserveScroll: true)
            }
        }
        src.setCancelHandler { Darwin.close(fd) }
        src.resume()
        fileWatcher = src
    }

    private func stopWatcher() {
        fileWatcher?.cancel()
        fileWatcher = nil
    }

    // MARK: - Unified NSToolbar

    private enum ToolbarID {
        static let sidebar = NSToolbarItem.Identifier("tinta.sidebar")
        static let newNote = NSToolbarItem.Identifier("tinta.newNote")
        static let openFile = NSToolbarItem.Identifier("tinta.openFile")
        static let title = NSToolbarItem.Identifier("tinta.title")
        static let editMode = NSToolbarItem.Identifier("tinta.editMode")
        static let saveDoc = NSToolbarItem.Identifier("tinta.saveDoc")
        static let reload = NSToolbarItem.Identifier("tinta.reload")
        static let fontSize = NSToolbarItem.Identifier("tinta.fontSize")
        static let fontFamily = NSToolbarItem.Identifier("tinta.fontFamily")
        static let width = NSToolbarItem.Identifier("tinta.width")
        static let theme = NSToolbarItem.Identifier("tinta.theme")
        static let export = NSToolbarItem.Identifier("tinta.export")
    }

    private func setupToolbar(for win: NSWindow) {
        let toolbar = NSToolbar(identifier: "FolioMainToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        toolbar.autosavesConfiguration = false
        win.toolbar = toolbar
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [
            .flexibleSpace,
            ToolbarID.sidebar,
            .sidebarTrackingSeparator,
            ToolbarID.newNote,
            ToolbarID.openFile,
            ToolbarID.title,
            .flexibleSpace,
            ToolbarID.editMode,
            ToolbarID.saveDoc,
            ToolbarID.reload,
            ToolbarID.fontSize,
            ToolbarID.fontFamily,
            ToolbarID.width,
            ToolbarID.theme,
            ToolbarID.export
        ]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        switch itemIdentifier {
        case .sidebarTrackingSeparator:
            return NSTrackingSeparatorToolbarItem(
                identifier: itemIdentifier,
                splitView: splitVC.splitView,
                dividerIndex: 0
            )

        case ToolbarID.sidebar:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.isBordered = true
            item.label = L10n.toggleTOC
            item.toolTip = L10n.toggleTOC
            item.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: L10n.toggleTOC)
            item.target = self
            item.action = #selector(toggleTOC(_:))
            return item

        case ToolbarID.newNote:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.isBordered = true
            item.label = L10n.newNote
            item.toolTip = L10n.newNote
            item.image = NSImage(systemSymbolName: "doc.badge.plus", accessibilityDescription: L10n.newNote)
            item.target = self
            item.action = #selector(toolbarNewNote(_:))
            return item

        case ToolbarID.openFile:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.isBordered = true
            item.label = L10n.openFile
            item.toolTip = L10n.openFile
            item.image = NSImage(systemSymbolName: "folder", accessibilityDescription: L10n.openFile)
            item.target = self
            item.action = #selector(toolbarOpenFile(_:))
            return item

        case ToolbarID.title:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.isBordered = false
            toolbarTitleLabel.font = .systemFont(ofSize: 13.5, weight: .semibold)
            toolbarTitleLabel.lineBreakMode = .byTruncatingMiddle
            toolbarTitleLabel.alignment = .left
            toolbarTitleLabel.maximumNumberOfLines = 1
            toolbarTitleLabel.drawsBackground = false
            toolbarTitleLabel.isBezeled = false
            toolbarTitleLabel.translatesAutoresizingMaskIntoConstraints = false
            let box = NSView(frame: NSRect(x: 0, y: 0, width: 220, height: 28))
            box.addSubview(toolbarTitleLabel)
            NSLayoutConstraint.activate([
                box.heightAnchor.constraint(equalToConstant: 28),
                toolbarTitleLabel.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 4),
                toolbarTitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: box.trailingAnchor, constant: -4),
                toolbarTitleLabel.centerYAnchor.constraint(equalTo: box.centerYAnchor)
            ])
            item.view = box
            return item

        case ToolbarID.editMode:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.isBordered = true
            item.label = L10n.toggleEditor
            item.toolTip = L10n.toggleEditor
            item.image = NSImage(systemSymbolName: editorVisible ? "pencil.circle.fill" : "pencil", accessibilityDescription: L10n.toggleEditor)
            item.target = self
            item.action = #selector(toggleSplitEditor(_:))
            toolbarEditItem = item
            return item

        case ToolbarID.saveDoc:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.isBordered = true
            item.label = L10n.save
            item.toolTip = L10n.save
            item.image = NSImage(systemSymbolName: "externaldrive", accessibilityDescription: L10n.save)
            item.target = self
            item.action = #selector(saveDocument(_:))
            return item

        case ToolbarID.reload:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.isBordered = true
            item.label = L10n.reload
            item.toolTip = L10n.reload
            item.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: L10n.reload)
            item.target = self
            item.action = #selector(reloadDocument(_:))
            return item

        case ToolbarID.fontSize:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.isBordered = true
            let stack = NSStackView()
            stack.orientation = .horizontal
            stack.alignment = .centerY
            stack.spacing = 2
            stack.edgeInsets = NSEdgeInsets(top: 0, left: 4, bottom: 0, right: 4)
            stack.translatesAutoresizingMaskIntoConstraints = false
            stack.heightAnchor.constraint(equalToConstant: 28).isActive = true

            let decBtn = NSButton(title: "A", target: self, action: #selector(zoomOut(_:)))
            decBtn.bezelStyle = .inline
            decBtn.isBordered = false
            decBtn.font = .systemFont(ofSize: 11.5, weight: .medium)
            decBtn.toolTip = L10n.zoomOut
            decBtn.translatesAutoresizingMaskIntoConstraints = false
            decBtn.widthAnchor.constraint(equalToConstant: 18).isActive = true

            toolbarFontSizeLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            toolbarFontSizeLabel.alignment = .center
            toolbarFontSizeLabel.translatesAutoresizingMaskIntoConstraints = false
            toolbarFontSizeLabel.widthAnchor.constraint(equalToConstant: 22).isActive = true

            let incBtn = NSButton(title: "A", target: self, action: #selector(zoomIn(_:)))
            incBtn.bezelStyle = .inline
            incBtn.isBordered = false
            incBtn.font = .systemFont(ofSize: 15, weight: .medium)
            incBtn.toolTip = L10n.zoomIn
            incBtn.translatesAutoresizingMaskIntoConstraints = false
            incBtn.widthAnchor.constraint(equalToConstant: 20).isActive = true

            stack.addArrangedSubview(decBtn)
            stack.addArrangedSubview(toolbarFontSizeLabel)
            stack.addArrangedSubview(incBtn)

            item.view = stack
            item.label = L10n.actualSize
            return item

        case ToolbarID.fontFamily:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.isBordered = true
            let btn = NSButton(
                image: NSImage(systemSymbolName: "textformat", accessibilityDescription: L10n.readingFont) ?? NSImage(),
                target: self,
                action: #selector(toggleFontPicker(_:))
            )
            btn.bezelStyle = .texturedRounded
            btn.imagePosition = .imageOnly
            btn.isBordered = false
            btn.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                btn.widthAnchor.constraint(equalToConstant: 28),
                btn.heightAnchor.constraint(equalToConstant: 28)
            ])
            toolbarFontButton = btn
            toolbarFontItem = item
            item.view = btn
            item.label = L10n.readingFont
            return item

        case ToolbarID.width:
            let item = NSMenuToolbarItem(itemIdentifier: itemIdentifier)
            item.isBordered = true
            item.image = NSImage(systemSymbolName: "arrow.left.and.right", accessibilityDescription: L10n.readingWidth)
            item.label = L10n.readingWidth
            item.toolTip = L10n.readingWidth
            item.showsIndicator = true
            item.menu = buildToolbarWidthMenu()
            toolbarWidthItem = item
            return item

        case ToolbarID.theme:
            let item = NSMenuToolbarItem(itemIdentifier: itemIdentifier)
            item.isBordered = true
            item.image = NSImage(systemSymbolName: "paintpalette", accessibilityDescription: L10n.theme)
            item.label = L10n.theme
            item.toolTip = L10n.theme
            item.showsIndicator = true
            item.menu = buildToolbarThemeMenu()
            toolbarThemeItem = item
            return item

        case ToolbarID.export:
            let item = NSMenuToolbarItem(itemIdentifier: itemIdentifier)
            item.image = NSImage(systemSymbolName: "square.and.arrow.up", accessibilityDescription: L10n.exportPDF)
            item.label = L10n.exportPDF
            item.toolTip = L10n.exportPDF
            item.showsIndicator = true
            item.menu = buildToolbarExportMenu()
            toolbarExportItem = item
            return item

        default:
            return nil
        }
    }

    private func buildToolbarWidthMenu() -> NSMenu {
        let menu = NSMenu()
        let current = AppSettings.shared.readingWidth
        for mode in ReadingWidth.allCases {
            let item = NSMenuItem(title: mode.displayName, action: #selector(toolbarSelectWidth(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            item.state = (mode == current) ? .on : .off
            menu.addItem(item)
        }
        return menu
    }

    private func buildToolbarThemeMenu() -> NSMenu {
        let menu = NSMenu()
        for t in ThemeRegistry.shared.themes {
            let suffix = t.isDark ? (L10n.isChinese ? " (深色)" : " (Dark)") : ""
            let item = NSMenuItem(title: t.displayName + suffix, action: #selector(toolbarSelectTheme(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = t.id
            item.state = (t.id == theme.id) ? .on : .off
            menu.addItem(item)
        }
        return menu
    }

    private func buildToolbarExportMenu() -> NSMenu {
        let menu = NSMenu()
        let pdfItem = NSMenuItem(title: L10n.exportPDF, action: #selector(exportPDF(_:)), keyEquivalent: "")
        pdfItem.target = self
        menu.addItem(pdfItem)

        let htmlItem = NSMenuItem(title: L10n.exportHTML, action: #selector(exportHTML(_:)), keyEquivalent: "")
        htmlItem.target = self
        menu.addItem(htmlItem)

        let printItem = NSMenuItem(title: L10n.printDoc, action: #selector(printDocument(_:)), keyEquivalent: "")
        printItem.target = self
        menu.addItem(printItem)

        menu.addItem(.separator())
        let revealItem = NSMenuItem(
            title: L10n.t("在 Finder 中显示", "Reveal in Finder"),
            action: #selector(revealInFinder(_:)),
            keyEquivalent: ""
        )
        revealItem.target = self
        revealItem.isEnabled = (fileURL != nil)
        menu.addItem(revealItem)
        return menu
    }

    private func updateToolbarState() {
        let titleText = window?.title ?? "TintaMac"
        toolbarTitleLabel.stringValue = isDirty ? "\(titleText) •" : titleText
        toolbarTitleLabel.textColor = .labelColor
        toolbarFontSizeLabel.stringValue = "\(Int(round(15.5 * zoom)))"
        toolbarEditItem?.image = NSImage(
            systemSymbolName: editorVisible ? "pencil.circle.fill" : "pencil",
            accessibilityDescription: L10n.toggleEditor
        )
        let currentFont = AppSettings.shared.fontFamily
        let fontDisplay = FontCatalog.displayName(for: currentFont)
        let fontDesc = "\(L10n.readingFont): \(fontDisplay)"
        toolbarFontItem?.label = fontDesc
        toolbarFontButton?.toolTip = fontDesc
        toolbarWidthItem?.menu = buildToolbarWidthMenu()
        toolbarThemeItem?.menu = buildToolbarThemeMenu()
        toolbarExportItem?.menu = buildToolbarExportMenu()
        window?.toolbar?.validateVisibleItems()
    }

    @objc func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        switch item.itemIdentifier {
        case ToolbarID.saveDoc:
            return isDirty && !isShowingStartPage
        case ToolbarID.reload:
            return fileURL != nil && !isShowingStartPage
        case ToolbarID.editMode:
            return !isShowingStartPage
        default:
            return true
        }
    }

    @objc private func toolbarNewNote(_ sender: Any?) {
        openNewNoteTab()
    }

    @objc private func toolbarOpenFile(_ sender: Any?) {
        AppDelegate.shared?.openDocument(for: self)
    }

    @objc private func toolbarSelectWidth(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = ReadingWidth(rawValue: raw) else { return }
        AppDelegate.shared?.applyReadingWidth(mode)
    }

    @objc private func toolbarSelectTheme(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        AppDelegate.shared?.applyThemeById(id)
    }

    @objc func showFontPicker(_ sender: Any?) {
        toggleFontPicker(sender)
    }

    @objc private func toggleFontPicker(_ sender: Any?) {
        if let btn = toolbarFontButton, btn.window != nil {
            fontPicker.toggle(relativeTo: btn, theme: theme, selectedFamily: AppSettings.shared.fontFamily)
        } else if let anchor = window?.contentView {
            fontPicker.toggle(relativeTo: anchor, theme: theme, selectedFamily: AppSettings.shared.fontFamily)
        }
    }

    @objc private func revealInFinder(_ sender: Any?) {
        guard let url = fileURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
