import AppKit

final class StartPageView: NSView {
    var onOpenFileDialog: (() -> Void)?
    var onNewNote: (() -> Void)?
    var onOpenGuide: (() -> Void)?
    var onSelectRecentFile: ((URL) -> Void)?
    var onSelectTheme: ((String) -> Void)?
    var onClearRecent: (() -> Void)?
    var onDropFiles: (([URL]) -> Void)?

    private let scrollView = NSScrollView()
    private let contentHost = FlippedStartContainer()
    private let stack = NSStackView()

    private var theme: TintaTheme = .paperFallback
    private var recentFiles: [URL] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        registerForDraggedTypes([.fileURL])
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [
            .urlReadingFileURLsOnly: true
        ]) as? [URL], !urls.isEmpty else { return false }
        onDropFiles?(urls)
        return true
    }

    private func setupUI() {
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scrollView)

        contentHost.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = contentHost

        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 22
        stack.translatesAutoresizingMaskIntoConstraints = false
        contentHost.addSubview(stack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),

            contentHost.widthAnchor.constraint(equalTo: scrollView.widthAnchor),

            stack.topAnchor.constraint(equalTo: contentHost.topAnchor, constant: 44),
            stack.bottomAnchor.constraint(equalTo: contentHost.bottomAnchor, constant: -40),
            stack.centerXAnchor.constraint(equalTo: contentHost.centerXAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualToConstant: 780),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: contentHost.leadingAnchor, constant: 36),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: contentHost.trailingAnchor, constant: -36)
        ])

        let prefWidth = stack.widthAnchor.constraint(equalToConstant: 760)
        prefWidth.priority = .defaultHigh
        prefWidth.isActive = true
    }

    func reload(theme: TintaTheme, recentFiles: [URL]) {
        self.theme = theme
        self.recentFiles = recentFiles
        layer?.backgroundColor = theme.pageBackground.cgColor

        for view in stack.arrangedSubviews {
            stack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        stack.addArrangedSubview(buildHeader())
        stack.addArrangedSubview(buildSectionLabel(L10n.quickActionsHeading))
        stack.addArrangedSubview(buildQuickActions())
        stack.addArrangedSubview(buildRecentHeader())
        stack.addArrangedSubview(buildRecentList())
        stack.addArrangedSubview(buildSectionLabel(L10n.themesHeading))
        stack.addArrangedSubview(buildThemeSwatches())
        stack.addArrangedSubview(buildFooter())

        for view in stack.arrangedSubviews {
            view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
    }

    // MARK: - Header

    private func buildHeader() -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 16

        let iconView = NSImageView()
        iconView.image = loadAppIconImage()
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.widthAnchor.constraint(equalToConstant: 56).isActive = true
        iconView.heightAnchor.constraint(equalToConstant: 56).isActive = true
        row.addArrangedSubview(iconView)

        let titleCol = NSStackView()
        titleCol.orientation = .vertical
        titleCol.alignment = .leading
        titleCol.spacing = 4

        let titleRow = NSStackView()
        titleRow.orientation = .horizontal
        titleRow.alignment = .firstBaseline
        titleRow.spacing = 10

        let titleLbl = NSTextField(labelWithString: "Folio")
        titleLbl.font = .systemFont(ofSize: 28, weight: .bold)
        titleLbl.textColor = theme.inkStrong
        titleRow.addArrangedSubview(titleLbl)

        let badge = PillLabel(text: Self.currentAppVersionText(), bg: theme.surface, fg: theme.inkSoft, border: theme.surfaceEdge)
        titleRow.addArrangedSubview(badge)
        titleCol.addArrangedSubview(titleRow)

        let subLbl = NSTextField(labelWithString: L10n.startSubtitle)
        subLbl.font = .systemFont(ofSize: 13.5, weight: .regular)
        subLbl.textColor = theme.inkSoft
        titleCol.addArrangedSubview(subLbl)

        row.addArrangedSubview(titleCol)
        return row
    }

    private static func currentAppVersionText() -> String {
        if let bundleVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            let trimmed = bundleVersion.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed.hasPrefix("v") ? trimmed : "v\(trimmed)"
            }
        }
        let versionFile = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("VERSION")
        if let raw = try? String(contentsOf: versionFile, encoding: .utf8) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed.hasPrefix("v") ? trimmed : "v\(trimmed)"
            }
        }
        return "dev"
    }

    // MARK: - Quick Actions

    private func buildQuickActions() -> NSView {
        let grid = NSStackView()
        grid.orientation = .horizontal
        grid.distribution = .fillEqually
        grid.spacing = 12

        let c1 = ActionCard(
            symbol: "doc.text",
            title: L10n.actionOpenFile,
            subtitle: L10n.actionOpenFileDesc,
            shortcut: "⌘O",
            theme: theme
        ) { [weak self] in self?.onOpenFileDialog?() }

        let c2 = ActionCard(
            symbol: "square.and.pencil",
            title: L10n.actionNewNote,
            subtitle: L10n.actionNewNoteDesc,
            shortcut: "⌘N",
            theme: theme
        ) { [weak self] in self?.onNewNote?() }

        let c3 = ActionCard(
            symbol: "sparkles",
            title: L10n.actionGuide,
            subtitle: L10n.actionGuideDesc,
            shortcut: "",
            theme: theme
        ) { [weak self] in self?.onOpenGuide?() }

        grid.addArrangedSubview(c1)
        grid.addArrangedSubview(c2)
        grid.addArrangedSubview(c3)
        return grid
    }

    // MARK: - Recent Files

    private func buildRecentHeader() -> NSView {
        let row = NSView()
        row.translatesAutoresizingMaskIntoConstraints = false

        let lbl = buildSectionLabel(L10n.recentFilesHeading)
        lbl.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(lbl)

        NSLayoutConstraint.activate([
            lbl.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            lbl.centerYAnchor.constraint(equalTo: row.centerYAnchor),
            row.heightAnchor.constraint(equalToConstant: 22)
        ])

        if !recentFiles.isEmpty {
            let clearBtn = NSButton(title: L10n.clearRecent, target: self, action: #selector(clearRecentClicked))
            clearBtn.bezelStyle = .inline
            clearBtn.isBordered = false
            clearBtn.font = .systemFont(ofSize: 12, weight: .medium)
            clearBtn.contentTintColor = theme.inkSoft
            clearBtn.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(clearBtn)
            NSLayoutConstraint.activate([
                clearBtn.trailingAnchor.constraint(equalTo: row.trailingAnchor),
                clearBtn.centerYAnchor.constraint(equalTo: row.centerYAnchor)
            ])
        }
        return row
    }

    private func buildRecentList() -> NSView {
        let card = NSView()
        card.wantsLayer = true
        card.layer?.backgroundColor = theme.surface.withAlphaComponent(0.65).cgColor
        card.layer?.cornerRadius = 10
        card.layer?.borderWidth = 1
        card.layer?.borderColor = theme.surfaceEdge.cgColor

        let listStack = NSStackView()
        listStack.orientation = .vertical
        listStack.alignment = .leading
        listStack.spacing = 0
        listStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(listStack)

        NSLayoutConstraint.activate([
            listStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 4),
            listStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -4),
            listStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 4),
            listStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -4)
        ])

        if recentFiles.isEmpty {
            let emptyLbl = NSTextField(labelWithString: L10n.noRecentFiles)
            emptyLbl.font = .systemFont(ofSize: 13)
            emptyLbl.textColor = theme.inkSoft
            emptyLbl.alignment = .center
            emptyLbl.translatesAutoresizingMaskIntoConstraints = false
            let holder = NSView()
            holder.addSubview(emptyLbl)
            NSLayoutConstraint.activate([
                emptyLbl.centerXAnchor.constraint(equalTo: holder.centerXAnchor),
                emptyLbl.centerYAnchor.constraint(equalTo: holder.centerYAnchor),
                holder.heightAnchor.constraint(equalToConstant: 72)
            ])
            listStack.addArrangedSubview(holder)
            holder.widthAnchor.constraint(equalTo: listStack.widthAnchor).isActive = true
        } else {
            let formatter = RelativeDateTimeFormatter()
            formatter.unitsStyle = .short
            formatter.locale = Locale(identifier: L10n.isChinese ? "zh_CN" : "en_US")
            let now = Date()

            let shown = Array(recentFiles.prefix(10))
            for (idx, url) in shown.enumerated() {
                let modDate = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                let relTime = modDate.map { formatter.localizedString(for: $0, relativeTo: now) } ?? ""
                let row = RecentFileRow(url: url, relativeTime: relTime, theme: theme) { [weak self] in
                    self?.onSelectRecentFile?(url)
                }
                listStack.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: listStack.widthAnchor).isActive = true

                if idx + 1 < shown.count {
                    let sep = NSView()
                    sep.wantsLayer = true
                    sep.layer?.backgroundColor = theme.line.withAlphaComponent(0.6).cgColor
                    sep.translatesAutoresizingMaskIntoConstraints = false
                    sep.heightAnchor.constraint(equalToConstant: 1).isActive = true
                    listStack.addArrangedSubview(sep)
                    sep.widthAnchor.constraint(equalTo: listStack.widthAnchor, constant: -16).isActive = true
                }
            }
        }

        return card
    }

    // MARK: - Theme Swatches

    private func buildThemeSwatches() -> NSView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8
        row.distribution = .fillEqually

        for t in ThemeRegistry.shared.themes {
            let isSelected = (t.id == theme.id)
            let swatch = ThemeSwatchButton(targetTheme: t, activeTheme: theme, selected: isSelected) { [weak self] in
                self?.onSelectTheme?(t.id)
            }
            row.addArrangedSubview(swatch)
        }
        return row
    }

    private func buildFooter() -> NSView {
        let lbl = NSTextField(labelWithString: L10n.shortcutsFooter)
        lbl.font = .systemFont(ofSize: 11.5)
        lbl.textColor = theme.inkSoft.withAlphaComponent(0.8)
        lbl.alignment = .center
        return lbl
    }

    private func buildSectionLabel(_ text: String) -> NSTextField {
        let lbl = NSTextField(labelWithString: text)
        lbl.font = .systemFont(ofSize: 12.5, weight: .semibold)
        lbl.textColor = theme.inkSoft
        return lbl
    }

    @objc private func clearRecentClicked() {
        onClearRecent?()
    }

    private func loadAppIconImage() -> NSImage? {
        if let img = NSApp?.applicationIconImage { return img }
        let candidates: [URL?] = [
            Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/AppIcon.icns")
        ]
        for url in candidates.compactMap({ $0 }) {
            if let img = NSImage(contentsOf: url) { return img }
        }
        return nil
    }
}

private final class FlippedStartContainer: NSView {
    override var isFlipped: Bool { true }
}

private final class PillLabel: NSView {
    init(text: String, bg: NSColor, fg: NSColor, border: NSColor) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = bg.cgColor
        layer?.cornerRadius = 5
        layer?.borderWidth = 1
        layer?.borderColor = border.cgColor

        let lbl = NSTextField(labelWithString: text)
        lbl.font = .monospacedSystemFont(ofSize: 11, weight: .medium)
        lbl.textColor = fg
        lbl.translatesAutoresizingMaskIntoConstraints = false
        addSubview(lbl)
        NSLayoutConstraint.activate([
            lbl.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            lbl.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
            lbl.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
            lbl.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }
}

private final class ActionCard: NSView {
    private let theme: TintaTheme
    private let onClick: () -> Void
    private var hovered = false

    init(symbol: String, title: String, subtitle: String, shortcut: String, theme: TintaTheme, onClick: @escaping () -> Void) {
        self.theme = theme
        self.onClick = onClick
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.borderWidth = 1
        updateColors()

        let vStack = NSStackView()
        vStack.orientation = .vertical
        vStack.alignment = .leading
        vStack.spacing = 6
        vStack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(vStack)

        let topRow = NSView()
        topRow.translatesAutoresizingMaskIntoConstraints = false

        let icon = NSImageView()
        if let sf = NSImage(systemSymbolName: symbol, accessibilityDescription: title) {
            icon.image = sf
        }
        icon.contentTintColor = theme.accent
        icon.translatesAutoresizingMaskIntoConstraints = false
        topRow.addSubview(icon)

        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: topRow.leadingAnchor),
            icon.centerYAnchor.constraint(equalTo: topRow.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 18),
            icon.heightAnchor.constraint(equalToConstant: 18),
            topRow.heightAnchor.constraint(equalToConstant: 20)
        ])

        if !shortcut.isEmpty {
            let pill = PillLabel(text: shortcut, bg: theme.pageBackground, fg: theme.inkSoft, border: theme.line)
            pill.translatesAutoresizingMaskIntoConstraints = false
            topRow.addSubview(pill)
            NSLayoutConstraint.activate([
                pill.trailingAnchor.constraint(equalTo: topRow.trailingAnchor),
                pill.centerYAnchor.constraint(equalTo: topRow.centerYAnchor)
            ])
        }

        vStack.addArrangedSubview(topRow)
        topRow.widthAnchor.constraint(equalTo: vStack.widthAnchor).isActive = true

        let titleLbl = NSTextField(labelWithString: title)
        titleLbl.font = .systemFont(ofSize: 14, weight: .semibold)
        titleLbl.textColor = theme.inkStrong
        vStack.addArrangedSubview(titleLbl)

        let subLbl = NSTextField(labelWithString: subtitle)
        subLbl.font = .systemFont(ofSize: 11.5)
        subLbl.textColor = theme.inkSoft
        subLbl.lineBreakMode = .byTruncatingTail
        vStack.addArrangedSubview(subLbl)

        NSLayoutConstraint.activate([
            vStack.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            vStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14),
            vStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            vStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for a in trackingAreas { removeTrackingArea(a) }
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.activeInKeyWindow, .mouseEnteredAndExited, .inVisibleRect], owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        NSCursor.pointingHand.set()
        updateColors()
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        NSCursor.arrow.set()
        updateColors()
    }

    override func mouseUp(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if bounds.contains(pt) { onClick() }
    }

    private func updateColors() {
        layer?.backgroundColor = (hovered ? theme.surface : theme.surface.withAlphaComponent(0.65)).cgColor
        layer?.borderColor = (hovered ? theme.accent.withAlphaComponent(0.6) : theme.surfaceEdge).cgColor
    }
}

private final class RecentFileRow: NSView {
    private let theme: TintaTheme
    private let onClick: () -> Void
    private var hovered = false

    init(url: URL, relativeTime: String, theme: TintaTheme, onClick: @escaping () -> Void) {
        self.theme = theme
        self.onClick = onClick
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 6

        let ext = url.pathExtension.isEmpty ? "MD" : url.pathExtension.uppercased()
        let badge = PillLabel(text: ext, bg: theme.pageBackground, fg: theme.accent, border: theme.line)
        badge.translatesAutoresizingMaskIntoConstraints = false

        let nameLbl = NSTextField(labelWithString: url.lastPathComponent)
        nameLbl.font = .systemFont(ofSize: 13.5, weight: .medium)
        nameLbl.textColor = theme.inkStrong
        nameLbl.lineBreakMode = .byTruncatingTail
        nameLbl.translatesAutoresizingMaskIntoConstraints = false

        let rawDir = url.deletingLastPathComponent().path
        let home = NSHomeDirectory()
        let shortDir = rawDir.hasPrefix(home) ? "~" + rawDir.dropFirst(home.count) : rawDir
        let pathLbl = NSTextField(labelWithString: shortDir)
        pathLbl.font = .systemFont(ofSize: 11.5)
        pathLbl.textColor = theme.inkSoft
        pathLbl.lineBreakMode = .byTruncatingMiddle
        pathLbl.translatesAutoresizingMaskIntoConstraints = false

        let timeLbl = NSTextField(labelWithString: relativeTime)
        timeLbl.font = .systemFont(ofSize: 11.5)
        timeLbl.textColor = theme.inkSoft.withAlphaComponent(0.8)
        timeLbl.alignment = .right
        timeLbl.setContentCompressionResistancePriority(.required, for: .horizontal)
        timeLbl.translatesAutoresizingMaskIntoConstraints = false

        addSubview(badge)
        addSubview(nameLbl)
        addSubview(pathLbl)
        addSubview(timeLbl)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 42),

            badge.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            badge.centerYAnchor.constraint(equalTo: centerYAnchor),

            nameLbl.leadingAnchor.constraint(equalTo: badge.trailingAnchor, constant: 10),
            nameLbl.centerYAnchor.constraint(equalTo: centerYAnchor),
            nameLbl.widthAnchor.constraint(lessThanOrEqualToConstant: 260),

            pathLbl.leadingAnchor.constraint(equalTo: nameLbl.trailingAnchor, constant: 10),
            pathLbl.centerYAnchor.constraint(equalTo: centerYAnchor),
            pathLbl.trailingAnchor.constraint(lessThanOrEqualTo: timeLbl.leadingAnchor, constant: -12),

            timeLbl.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            timeLbl.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for a in trackingAreas { removeTrackingArea(a) }
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.activeInKeyWindow, .mouseEnteredAndExited, .inVisibleRect], owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        NSCursor.pointingHand.set()
        layer?.backgroundColor = theme.pageBackground.withAlphaComponent(0.75).cgColor
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        NSCursor.arrow.set()
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    override func mouseUp(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if bounds.contains(pt) { onClick() }
    }
}

private final class ThemeSwatchButton: NSView {
    private let onClick: () -> Void

    init(targetTheme: TintaTheme, activeTheme: TintaTheme, selected: Bool, onClick: @escaping () -> Void) {
        self.onClick = onClick
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.backgroundColor = targetTheme.pageBackground.cgColor
        layer?.borderWidth = selected ? 2 : 1
        layer?.borderColor = (selected ? activeTheme.accent : activeTheme.surfaceEdge).cgColor

        let dot = NSView()
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 5
        dot.layer?.backgroundColor = targetTheme.accent.cgColor
        dot.translatesAutoresizingMaskIntoConstraints = false

        let lbl = NSTextField(labelWithString: targetTheme.displayName)
        lbl.font = .systemFont(ofSize: 11, weight: selected ? .semibold : .regular)
        lbl.textColor = targetTheme.inkStrong
        lbl.lineBreakMode = .byTruncatingTail
        lbl.translatesAutoresizingMaskIntoConstraints = false

        addSubview(dot)
        addSubview(lbl)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 30),
            dot.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            dot.centerYAnchor.constraint(equalTo: centerYAnchor),
            dot.widthAnchor.constraint(equalToConstant: 10),
            dot.heightAnchor.constraint(equalToConstant: 10),

            lbl.leadingAnchor.constraint(equalTo: dot.trailingAnchor, constant: 5),
            lbl.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -6),
            lbl.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    override func mouseUp(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if bounds.contains(pt) { onClick() }
    }
}
