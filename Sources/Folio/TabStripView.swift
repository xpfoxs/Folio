import AppKit

struct TabItemInfo {
    let id: UUID
    let title: String
    let fileURL: URL?
    let isDirty: Bool
    let isActive: Bool
}

final class TabStripView: NSView {
    var onSelectTab: ((UUID) -> Void)?
    var onCloseTab: ((UUID) -> Void)?
    var onCloseOtherTabs: ((UUID) -> Void)?
    var onNewTab: (() -> Void)?
    var onRevealTab: ((URL) -> Void)?

    private let scrollView = NSScrollView()
    private let stack = NSStackView()
    private let addButton = NSButton()
    private let bottomLine = NSView()
    private var theme: TintaTheme = .paperFallback

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        scrollView.hasHorizontalScroller = false
        scrollView.hasVerticalScroller = false
        scrollView.drawsBackground = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        let doc = FlippedTabHost()
        doc.translatesAutoresizingMaskIntoConstraints = false
        scrollView.documentView = doc

        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        doc.addSubview(stack)

        addButton.bezelStyle = .inline
        addButton.isBordered = false
        let cfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        addButton.image = NSImage(systemSymbolName: "plus", accessibilityDescription: L10n.newTab)?.withSymbolConfiguration(cfg)
        addButton.toolTip = L10n.newTab
        addButton.target = self
        addButton.action = #selector(newTabClicked)
        addButton.translatesAutoresizingMaskIntoConstraints = false

        bottomLine.wantsLayer = true
        bottomLine.translatesAutoresizingMaskIntoConstraints = false

        addSubview(scrollView)
        addSubview(addButton)
        addSubview(bottomLine)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -1),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            scrollView.trailingAnchor.constraint(equalTo: addButton.leadingAnchor, constant: -6),

            doc.heightAnchor.constraint(equalTo: scrollView.heightAnchor),
            stack.topAnchor.constraint(equalTo: doc.topAnchor),
            stack.bottomAnchor.constraint(equalTo: doc.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: doc.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: doc.trailingAnchor),

            addButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            addButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            addButton.widthAnchor.constraint(equalToConstant: 24),
            addButton.heightAnchor.constraint(equalToConstant: 24),

            bottomLine.leadingAnchor.constraint(equalTo: leadingAnchor),
            bottomLine.trailingAnchor.constraint(equalTo: trailingAnchor),
            bottomLine.bottomAnchor.constraint(equalTo: bottomAnchor),
            bottomLine.heightAnchor.constraint(equalToConstant: 1)
        ])
    }

    func reload(tabs: [TabItemInfo], theme: TintaTheme) {
        self.theme = theme
        layer?.backgroundColor = theme.surface.withAlphaComponent(0.6).cgColor
        bottomLine.layer?.backgroundColor = theme.line.cgColor
        addButton.contentTintColor = theme.inkSoft
        addButton.toolTip = L10n.newTab

        for v in stack.arrangedSubviews {
            stack.removeArrangedSubview(v)
            v.removeFromSuperview()
        }

        for tab in tabs {
            let pill = TabPillView(
                info: tab,
                theme: theme,
                onSelect: { [weak self] in self?.onSelectTab?(tab.id) },
                onClose: { [weak self] in self?.onCloseTab?(tab.id) },
                onCloseOthers: { [weak self] in self?.onCloseOtherTabs?(tab.id) },
                onReveal: { [weak self] url in self?.onRevealTab?(url) }
            )
            stack.addArrangedSubview(pill)
        }
    }

    @objc private func newTabClicked() {
        onNewTab?()
    }
}

private final class FlippedTabHost: NSView {
    override var isFlipped: Bool { true }
}

private final class TabPillView: NSView {
    private let info: TabItemInfo
    private let theme: TintaTheme
    private let onSelect: () -> Void
    private let onClose: () -> Void
    private let onCloseOthers: () -> Void
    private let onReveal: (URL) -> Void

    private let closeBtn = NSButton()
    private let accentBar = NSView()
    private var hovered = false

    init(
        info: TabItemInfo,
        theme: TintaTheme,
        onSelect: @escaping () -> Void,
        onClose: @escaping () -> Void,
        onCloseOthers: @escaping () -> Void,
        onReveal: @escaping (URL) -> Void
    ) {
        self.info = info
        self.theme = theme
        self.onSelect = onSelect
        self.onClose = onClose
        self.onCloseOthers = onCloseOthers
        self.onReveal = onReveal
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 7
        layer?.borderWidth = info.isActive ? 1 : 0
        setupUI()
        updateColors()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func setupUI() {
        let dot = NSView()
        dot.wantsLayer = true
        dot.layer?.cornerRadius = 3
        dot.layer?.backgroundColor = theme.accent.cgColor
        dot.isHidden = !info.isDirty
        dot.translatesAutoresizingMaskIntoConstraints = false

        let label = NSTextField(labelWithString: info.title)
        label.font = .systemFont(ofSize: 12, weight: info.isActive ? .semibold : .regular)
        label.textColor = info.isActive ? theme.inkStrong : theme.inkSoft
        label.lineBreakMode = .byTruncatingMiddle
        label.translatesAutoresizingMaskIntoConstraints = false

        closeBtn.bezelStyle = .inline
        closeBtn.isBordered = false
        let cfg = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .semibold)
        closeBtn.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: L10n.closeTab)?.withSymbolConfiguration(cfg)
        closeBtn.contentTintColor = theme.inkSoft
        closeBtn.target = self
        closeBtn.action = #selector(closeClicked)
        closeBtn.isHidden = !info.isActive
        closeBtn.translatesAutoresizingMaskIntoConstraints = false

        accentBar.wantsLayer = true
        accentBar.layer?.cornerRadius = 1
        accentBar.layer?.backgroundColor = theme.accent.cgColor
        accentBar.isHidden = !info.isActive
        accentBar.translatesAutoresizingMaskIntoConstraints = false

        addSubview(dot)
        addSubview(label)
        addSubview(closeBtn)
        addSubview(accentBar)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 26),
            widthAnchor.constraint(greaterThanOrEqualToConstant: 105),
            widthAnchor.constraint(lessThanOrEqualToConstant: 210),

            dot.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            dot.centerYAnchor.constraint(equalTo: centerYAnchor),
            dot.widthAnchor.constraint(equalToConstant: info.isDirty ? 6 : 0),
            dot.heightAnchor.constraint(equalToConstant: 6),

            label.leadingAnchor.constraint(equalTo: dot.trailingAnchor, constant: info.isDirty ? 6 : 2),
            label.trailingAnchor.constraint(equalTo: closeBtn.leadingAnchor, constant: -4),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),

            closeBtn.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
            closeBtn.centerYAnchor.constraint(equalTo: centerYAnchor),
            closeBtn.widthAnchor.constraint(equalToConstant: 16),
            closeBtn.heightAnchor.constraint(equalToConstant: 16),

            accentBar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            accentBar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            accentBar.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -1),
            accentBar.heightAnchor.constraint(equalToConstant: 2)
        ])

        toolTip = info.fileURL?.path ?? info.title
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for a in trackingAreas { removeTrackingArea(a) }
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.activeInKeyWindow, .mouseEnteredAndExited, .inVisibleRect], owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) {
        hovered = true
        closeBtn.isHidden = false
        updateColors()
    }

    override func mouseExited(with event: NSEvent) {
        hovered = false
        closeBtn.isHidden = !info.isActive
        updateColors()
    }

    override func mouseUp(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if bounds.contains(pt) && !closeBtn.frame.contains(pt) {
            onSelect()
        }
    }

    override func otherMouseUp(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if bounds.contains(pt) {
            onClose()
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        let closeItem = NSMenuItem(title: L10n.closeTab, action: #selector(closeClicked), keyEquivalent: "")
        closeItem.target = self
        menu.addItem(closeItem)

        let closeOthersItem = NSMenuItem(title: L10n.t("关闭其他标签页", "Close Other Tabs"), action: #selector(closeOthersClicked), keyEquivalent: "")
        closeOthersItem.target = self
        menu.addItem(closeOthersItem)

        if let url = info.fileURL {
            menu.addItem(.separator())
            let copyPath = NSMenuItem(title: L10n.t("拷贝路径", "Copy Path"), action: #selector(copyPathClicked), keyEquivalent: "")
            copyPath.target = self
            menu.addItem(copyPath)

            let revealItem = NSMenuItem(title: L10n.t("在 Finder 中显示", "Reveal in Finder"), action: #selector(revealClicked), keyEquivalent: "")
            revealItem.target = self
            menu.addItem(revealItem)
            _ = url
        }
        return menu
    }

    @objc private func closeClicked() { onClose() }
    @objc private func closeOthersClicked() { onCloseOthers() }
    @objc private func copyPathClicked() {
        guard let path = info.fileURL?.path else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path, forType: .string)
    }
    @objc private func revealClicked() {
        guard let url = info.fileURL else { return }
        onReveal(url)
    }

    private func updateColors() {
        if info.isActive {
            layer?.backgroundColor = theme.pageBackground.cgColor
            layer?.borderColor = theme.surfaceEdge.cgColor
        } else if hovered {
            layer?.backgroundColor = theme.pageBackground.withAlphaComponent(0.5).cgColor
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
        }
    }
}
