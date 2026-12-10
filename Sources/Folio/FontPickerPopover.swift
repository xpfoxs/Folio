import AppKit
import CoreText

struct FontEntry {
    let family: String
    let displayName: String
    let supportsChinese: Bool

    var hasDistinctLocalizedName: Bool {
        displayName.caseInsensitiveCompare(family) != .orderedSame
    }

    var bilingualName: String {
        hasDistinctLocalizedName ? "\(displayName) (\(family))" : displayName
    }
}

enum FontCatalog {
    private static var cachedRawCount: Int = -1
    private static var cachedEntries: [FontEntry] = []

    private static let sampleCJKChars: [UniChar] = [0x4E2D, 0x6587, 0x7684] // "中", "文", "的"

    static func allEntries() -> [FontEntry] {
        let rawFamilies = NSFontManager.shared.availableFontFamilies
        if rawFamilies.count == cachedRawCount && !cachedEntries.isEmpty {
            return cachedEntries
        }

        let filtered = rawFamilies.filter { family in
            let trimmed = family.trimmingCharacters(in: .whitespacesAndNewlines)
            return !trimmed.isEmpty && !trimmed.hasPrefix(".")
        }

        var entries: [FontEntry] = []
        entries.reserveCapacity(filtered.count)

        for family in filtered {
            let ctFont = CTFontCreateWithName(family as CFString, 14.0, nil)
            let localized = (CTFontCopyLocalizedName(ctFont, kCTFontFamilyNameKey, nil) as String?)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let displayName = (localized?.isEmpty == false) ? localized! : family

            var glyphs = [CGGlyph](repeating: 0, count: sampleCJKChars.count)
            let hasCJK = CTFontGetGlyphsForCharacters(ctFont, sampleCJKChars, &glyphs, sampleCJKChars.count)
                && glyphs.allSatisfy { $0 != 0 }

            entries.append(FontEntry(family: family, displayName: displayName, supportsChinese: hasCJK))
        }

        entries.sort { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
        cachedRawCount = rawFamilies.count
        cachedEntries = entries
        return entries
    }

    static func chineseEntries() -> [FontEntry] {
        allEntries().filter { $0.supportsChinese }
    }

    static func entry(for family: String) -> FontEntry? {
        let trimmed = family.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return allEntries().first { $0.family == trimmed }
    }

    static func displayName(for family: String) -> String {
        let trimmed = family.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return L10n.fontSystemDefault }
        return entry(for: trimmed)?.bilingualName ?? trimmed
    }

    static func attributedLabel(for entry: FontEntry, fontSize: CGFloat = 13.5) -> NSAttributedString {
        let result = NSMutableAttributedString(
            string: entry.displayName,
            attributes: [
                .font: previewFont(for: entry.family, size: fontSize),
                .foregroundColor: NSColor.labelColor
            ]
        )
        if entry.hasDistinctLocalizedName {
            result.append(NSAttributedString(
                string: "  \(entry.family)",
                attributes: [
                    .font: NSFont.systemFont(ofSize: max(11, fontSize - 2)),
                    .foregroundColor: NSColor.secondaryLabelColor
                ]
            ))
        }
        return result
    }

    /// 读取本机已安装的字体家族，过滤内部隐藏字体并按本地化名称排序
    static func installedFamilies() -> [String] {
        allEntries().map { $0.family }
    }

    static func previewFont(for family: String, size: CGFloat = 13.5) -> NSFont {
        let trimmed = family.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return NSFont.systemFont(ofSize: size, weight: .regular)
        }
        if let f = NSFontManager.shared.font(withFamily: trimmed, traits: [], weight: 5, size: size) {
            return f
        }
        let desc = NSFontDescriptor(fontAttributes: [.family: trimmed])
        return NSFont(descriptor: desc, size: size) ?? NSFont.systemFont(ofSize: size, weight: .regular)
    }
}

final class FontPickerPopover: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    var onSelectFont: ((String) -> Void)?
    var onFavoritesChanged: (() -> Void)?

    private enum FilterTab: Int {
        case chinese = 0
        case favorites = 1
        case all = 2
    }

    private enum PickerRow {
        case sectionHeader(String)
        case fontItem(family: String, displayName: String)
    }

    private let popover = NSPopover()
    private let containerVC = NSViewController()
    private let searchField = NSSearchField()
    private let tabControl = NSSegmentedControl()
    private let scrollView = NSScrollView()
    private let tableView = NSTableView()
    private let emptyLabel = NSTextField(labelWithString: "")
    private let previewSeparator = NSView()
    private let previewLabel = NSTextField(labelWithString: "")

    private var currentTab: FilterTab = .all
    private var rows: [PickerRow] = []
    private var selectedFamily: String = ""
    private var isUpdatingSelection = false

    private static let cellID = NSUserInterfaceItemIdentifier("FontPickerCell")
    private static let headerID = NSUserInterfaceItemIdentifier("FontPickerHeader")

    override init() {
        super.init()
        setupPopoverUI()
    }

    private func setupPopoverUI() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 420, height: 460))

        searchField.translatesAutoresizingMaskIntoConstraints = false
        searchField.delegate = self
        searchField.sendsSearchStringImmediately = true
        searchField.focusRingType = .none
        root.addSubview(searchField)

        tabControl.translatesAutoresizingMaskIntoConstraints = false
        tabControl.segmentCount = 3
        tabControl.segmentStyle = .rounded
        tabControl.trackingMode = .selectOne
        tabControl.target = self
        tabControl.action = #selector(tabChanged(_:))
        root.addSubview(tabControl)

        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("font"))
        col.resizingMask = .autoresizingMask
        col.minWidth = 360
        col.width = 404
        tableView.addTableColumn(col)
        tableView.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        tableView.headerView = nil
        tableView.intercellSpacing = NSSize(width: 0, height: 1)
        tableView.selectionHighlightStyle = .regular
        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.action = #selector(handleTableClick(_:))

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.documentView = tableView
        root.addSubview(scrollView)

        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        emptyLabel.font = .systemFont(ofSize: 12.5)
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.alignment = .center
        emptyLabel.maximumNumberOfLines = 3
        emptyLabel.isHidden = true
        root.addSubview(emptyLabel)

        previewSeparator.translatesAutoresizingMaskIntoConstraints = false
        previewSeparator.wantsLayer = true
        previewSeparator.layer?.backgroundColor = NSColor.separatorColor.cgColor
        root.addSubview(previewSeparator)

        previewLabel.translatesAutoresizingMaskIntoConstraints = false
        previewLabel.alignment = .center
        previewLabel.lineBreakMode = .byTruncatingTail
        previewLabel.maximumNumberOfLines = 1
        previewLabel.textColor = .labelColor
        root.addSubview(previewLabel)

        NSLayoutConstraint.activate([
            searchField.topAnchor.constraint(equalTo: root.topAnchor, constant: 10),
            searchField.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 10),
            searchField.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -10),

            tabControl.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 8),
            tabControl.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 10),
            tabControl.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -10),

            scrollView.topAnchor.constraint(equalTo: tabControl.bottomAnchor, constant: 6),
            scrollView.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 4),
            scrollView.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -4),
            scrollView.bottomAnchor.constraint(equalTo: previewSeparator.topAnchor, constant: -4),

            emptyLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
            emptyLabel.leadingAnchor.constraint(greaterThanOrEqualTo: root.leadingAnchor, constant: 16),
            emptyLabel.trailingAnchor.constraint(lessThanOrEqualTo: root.trailingAnchor, constant: -16),

            previewSeparator.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            previewSeparator.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            previewSeparator.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -46),
            previewSeparator.heightAnchor.constraint(equalToConstant: 1),

            previewLabel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            previewLabel.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            previewLabel.topAnchor.constraint(equalTo: previewSeparator.bottomAnchor, constant: 4),
            previewLabel.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -4)
        ])

        containerVC.view = root
        popover.contentViewController = containerVC
        popover.contentSize = NSSize(width: 420, height: 460)
        popover.behavior = .transient
        popover.animates = true
    }

    func toggle(relativeTo positioningView: NSView, theme: TintaTheme, selectedFamily: String) {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        self.selectedFamily = selectedFamily
        popover.appearance = theme.appearance
        previewSeparator.layer?.backgroundColor = theme.line.cgColor
        searchField.placeholderString = L10n.filterFonts
        searchField.stringValue = ""

        tabControl.setLabel(L10n.fontTabChinese, forSegment: FilterTab.chinese.rawValue)
        tabControl.setLabel(L10n.fontTabFavorites, forSegment: FilterTab.favorites.rawValue)
        tabControl.setLabel(L10n.fontTabAll, forSegment: FilterTab.all.rawValue)

        let chineseCount = FontCatalog.chineseEntries().count
        let defaultTab: FilterTab = (L10n.isChinese && chineseCount > 0) ? .chinese : .all
        if !selectedFamily.isEmpty, let entry = FontCatalog.entry(for: selectedFamily) {
            if AppSettings.shared.isFavoriteFont(selectedFamily) {
                currentTab = .favorites
            } else if entry.supportsChinese {
                currentTab = .chinese
            } else {
                currentTab = .all
            }
        } else {
            currentTab = defaultTab
        }
        tabControl.selectedSegment = currentTab.rawValue

        rebuildRows()
        updatePreview()

        popover.show(relativeTo: positioningView.bounds, of: positioningView, preferredEdge: .maxY)
        scrollToSelectedRow()
        popover.contentViewController?.view.window?.makeFirstResponder(searchField)
    }

    func close() {
        if popover.isShown {
            popover.performClose(nil)
        }
    }

    @objc private func tabChanged(_ sender: NSSegmentedControl) {
        guard let tab = FilterTab(rawValue: sender.selectedSegment) else { return }
        currentTab = tab
        rebuildRows()
        scrollToSelectedRow()
    }

    private func rebuildRows() {
        let query = searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let allEntries = FontCatalog.allEntries()
        let entryMap = Dictionary(uniqueKeysWithValues: allEntries.map { ($0.family, $0) })

        var built: [PickerRow] = []

        if !query.isEmpty {
            if L10n.fontSystemDefault.localizedCaseInsensitiveContains(query)
                || "System Default".localizedCaseInsensitiveContains(query)
                || "系统默认".localizedCaseInsensitiveContains(query) {
                built.append(.fontItem(family: "", displayName: L10n.fontSystemDefault))
            }
            for entry in allEntries {
                if entry.displayName.localizedCaseInsensitiveContains(query)
                    || entry.family.localizedCaseInsensitiveContains(query) {
                    built.append(.fontItem(family: entry.family, displayName: entry.displayName))
                }
            }
            emptyLabel.stringValue = L10n.noMatchingFonts
        } else {
            switch currentTab {
            case .chinese:
                built.append(.fontItem(family: "", displayName: L10n.fontSystemDefault))
                let recent = AppSettings.shared.recentFonts.compactMap { entryMap[$0] }
                if !recent.isEmpty {
                    built.append(.sectionHeader(L10n.fontSectionRecent))
                    for e in recent {
                        built.append(.fontItem(family: e.family, displayName: e.displayName))
                    }
                }
                let cjk = allEntries.filter { $0.supportsChinese }
                built.append(.sectionHeader("\(L10n.fontSectionChinese) (\(cjk.count))"))
                for e in cjk {
                    built.append(.fontItem(family: e.family, displayName: e.displayName))
                }

            case .favorites:
                let favs = AppSettings.shared.favoriteFonts.compactMap { entryMap[$0] }
                for e in favs {
                    built.append(.fontItem(family: e.family, displayName: e.displayName))
                }
                emptyLabel.stringValue = L10n.fontNoFavorites

            case .all:
                built.append(.fontItem(family: "", displayName: L10n.fontSystemDefault))
                let recent = AppSettings.shared.recentFonts.compactMap { entryMap[$0] }
                if !recent.isEmpty {
                    built.append(.sectionHeader(L10n.fontSectionRecent))
                    for e in recent {
                        built.append(.fontItem(family: e.family, displayName: e.displayName))
                    }
                }
                built.append(.sectionHeader("\(L10n.fontSectionAll) (\(allEntries.count))"))
                for e in allEntries {
                    built.append(.fontItem(family: e.family, displayName: e.displayName))
                }
            }
        }

        rows = built
        let hasFontRows = built.contains {
            if case .fontItem = $0 { return true }
            return false
        }
        emptyLabel.isHidden = hasFontRows
        scrollView.isHidden = !hasFontRows
        tableView.reloadData()
        syncTableSelection()
    }

    private func syncTableSelection() {
        isUpdatingSelection = true
        if let idx = rows.firstIndex(where: {
            if case .fontItem(let family, _) = $0 { return family == selectedFamily }
            return false
        }) {
            tableView.selectRowIndexes(IndexSet(integer: idx), byExtendingSelection: false)
        } else {
            tableView.deselectAll(nil)
        }
        isUpdatingSelection = false
    }

    private func scrollToSelectedRow() {
        if let idx = rows.firstIndex(where: {
            if case .fontItem(let family, _) = $0 { return family == selectedFamily }
            return false
        }) {
            tableView.scrollRowToVisible(idx)
        } else if !rows.isEmpty {
            tableView.scrollRowToVisible(0)
        }
    }

    private func updatePreview() {
        previewLabel.stringValue = L10n.fontPreviewSample
        previewLabel.font = FontCatalog.previewFont(for: selectedFamily, size: 15)
    }

    private func selectAdjacentFont(step: Int) {
        let selectableIndices = rows.enumerated().compactMap { idx, row -> Int? in
            if case .fontItem = row { return idx }
            return nil
        }
        guard !selectableIndices.isEmpty else { return }

        let currentRow = tableView.selectedRow
        let targetRow: Int
        if let pos = selectableIndices.firstIndex(of: currentRow) {
            let nextPos = max(0, min(selectableIndices.count - 1, pos + step))
            targetRow = selectableIndices[nextPos]
        } else {
            targetRow = step > 0 ? selectableIndices.first! : selectableIndices.last!
        }

        isUpdatingSelection = true
        tableView.selectRowIndexes(IndexSet(integer: targetRow), byExtendingSelection: false)
        isUpdatingSelection = false
        tableView.scrollRowToVisible(targetRow)
        commitRow(at: targetRow)
    }

    // MARK: - NSSearchFieldDelegate

    func controlTextDidChange(_ obj: Notification) {
        rebuildRows()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.moveDown(_:)) {
            selectAdjacentFont(step: 1)
            return true
        }
        if commandSelector == #selector(NSResponder.moveUp(_:)) {
            selectAdjacentFont(step: -1)
            return true
        }
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            close()
            return true
        }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            close()
            return true
        }
        return false
    }

    // MARK: - NSTableViewDataSource & NSTableViewDelegate

    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        guard row < rows.count else { return 30 }
        switch rows[row] {
        case .sectionHeader: return 24
        case .fontItem: return 30
        }
    }

    func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
        guard row < rows.count else { return false }
        if case .sectionHeader = rows[row] { return true }
        return false
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        guard row < rows.count else { return false }
        if case .sectionHeader = rows[row] { return false }
        return true
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard row < rows.count else { return nil }
        switch rows[row] {
        case .sectionHeader(let title):
            let header: FontPickerHeaderView
            if let reused = tableView.makeView(withIdentifier: Self.headerID, owner: self) as? FontPickerHeaderView {
                header = reused
            } else {
                header = FontPickerHeaderView()
                header.identifier = Self.headerID
            }
            header.configure(title: title)
            return header

        case .fontItem(let family, let displayName):
            let cell: FontPickerRowView
            if let reused = tableView.makeView(withIdentifier: Self.cellID, owner: self) as? FontPickerRowView {
                cell = reused
            } else {
                cell = FontPickerRowView()
                cell.identifier = Self.cellID
            }
            let isSelected = (family == selectedFamily)
            let isFav = !family.isEmpty && AppSettings.shared.isFavoriteFont(family)
            let attributedTitle: NSAttributedString
            let tooltipText: String?
            if family.isEmpty {
                attributedTitle = NSAttributedString(
                    string: displayName,
                    attributes: [
                        .font: FontCatalog.previewFont(for: "", size: 13.5),
                        .foregroundColor: NSColor.labelColor
                    ]
                )
                tooltipText = nil
            } else if let entry = FontCatalog.entry(for: family) {
                attributedTitle = FontCatalog.attributedLabel(for: entry, fontSize: 13.5)
                tooltipText = entry.bilingualName
            } else {
                attributedTitle = NSAttributedString(
                    string: displayName,
                    attributes: [
                        .font: FontCatalog.previewFont(for: family, size: 13.5),
                        .foregroundColor: NSColor.labelColor
                    ]
                )
                tooltipText = family
            }
            cell.configure(
                family: family,
                attributedTitle: attributedTitle,
                tooltip: tooltipText,
                isSelected: isSelected,
                isFavorite: isFav,
                showStar: !family.isEmpty
            )
            cell.onToggleFavorite = { [weak self] targetFamily in
                guard let self else { return }
                AppSettings.shared.toggleFavoriteFont(targetFamily)
                self.onFavoritesChanged?()
                if self.currentTab == .favorites && self.searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.rebuildRows()
                } else {
                    self.tableView.reloadData(forRowIndexes: IndexSet(integersIn: 0..<self.rows.count), columnIndexes: IndexSet(integer: 0))
                    self.syncTableSelection()
                }
            }
            return cell
        }
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !isUpdatingSelection else { return }
        commitRow(at: tableView.selectedRow)
    }

    @objc private func handleTableClick(_ sender: Any?) {
        commitRow(at: tableView.selectedRow)
    }

    private func commitRow(at row: Int) {
        guard row >= 0, row < rows.count else { return }
        guard case .fontItem(let chosen, _) = rows[row] else { return }
        guard chosen != selectedFamily else { return }
        selectedFamily = chosen
        updatePreview()
        tableView.reloadData(forRowIndexes: IndexSet(integersIn: 0..<rows.count), columnIndexes: IndexSet(integer: 0))
        syncTableSelection()
        onSelectFont?(chosen)
    }
}

private final class FontPickerHeaderView: NSTableCellView {
    private let label = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            label.centerYAnchor.constraint(equalTo: centerYAnchor, constant: 1)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(title: String) {
        label.stringValue = title
    }
}

private final class FontPickerRowView: NSTableCellView {
    var onToggleFavorite: ((String) -> Void)?

    private let checkImageView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let starButton = NSButton()
    private var family: String = ""

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        checkImageView.translatesAutoresizingMaskIntoConstraints = false
        checkImageView.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)
        checkImageView.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        checkImageView.contentTintColor = .controlAccentColor
        addSubview(checkImageView)

        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        addSubview(titleLabel)

        starButton.translatesAutoresizingMaskIntoConstraints = false
        starButton.bezelStyle = .inline
        starButton.isBordered = false
        starButton.imagePosition = .imageOnly
        starButton.target = self
        starButton.action = #selector(starClicked(_:))
        addSubview(starButton)

        NSLayoutConstraint.activate([
            checkImageView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            checkImageView.centerYAnchor.constraint(equalTo: centerYAnchor),
            checkImageView.widthAnchor.constraint(equalToConstant: 14),
            checkImageView.heightAnchor.constraint(equalToConstant: 14),

            starButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            starButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            starButton.widthAnchor.constraint(equalToConstant: 20),
            starButton.heightAnchor.constraint(equalToConstant: 20),

            titleLabel.leadingAnchor.constraint(equalTo: checkImageView.trailingAnchor, constant: 6),
            titleLabel.trailingAnchor.constraint(equalTo: starButton.leadingAnchor, constant: -4),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    @objc private func starClicked(_ sender: Any?) {
        guard !family.isEmpty else { return }
        onToggleFavorite?(family)
    }

    func configure(family: String, attributedTitle: NSAttributedString, tooltip: String?, isSelected: Bool, isFavorite: Bool, showStar: Bool) {
        self.family = family
        self.toolTip = tooltip
        checkImageView.isHidden = !isSelected
        titleLabel.attributedStringValue = attributedTitle

        starButton.isHidden = !showStar
        if showStar {
            let symbolName = isFavorite ? "star.fill" : "star"
            starButton.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
            starButton.contentTintColor = isFavorite ? .systemOrange : .tertiaryLabelColor
        }
    }
}
