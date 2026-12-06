import AppKit

protocol SidebarTOCDelegate: AnyObject {
    func tocDidSelectHeading(_ heading: TOCHeading)
}

final class SidebarTOCView: NSView, NSTableViewDataSource, NSTableViewDelegate {
    weak var delegate: SidebarTOCDelegate?

    private let searchInput = ThemedSearchInput()
    private let scrollView = NSScrollView()
    private let tableView = NSTableView()
    private var allHeadings: [TOCHeading] = []
    private var filteredHeadings: [TOCHeading] = []
    private var theme: TintaTheme = .paperFallback
    private var zoom: CGFloat = 1.0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        wantsLayer = true

        searchInput.placeholder = L10n.filterHeadings
        searchInput.font = .systemFont(ofSize: 13)
        searchInput.translatesAutoresizingMaskIntoConstraints = false
        searchInput.onTextChange = { [weak self] _ in
            self?.applyFilter()
        }
        addSubview(searchInput)

        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Heading"))
        col.resizingMask = .autoresizingMask
        tableView.addTableColumn(col)
        tableView.headerView = nil
        tableView.style = .plain
        tableView.selectionHighlightStyle = .none
        tableView.backgroundColor = .clear
        tableView.rowHeight = 28
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.action = #selector(rowClicked)

        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scrollView)

        NSLayoutConstraint.activate([
            searchInput.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 8),
            searchInput.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            searchInput.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            searchInput.heightAnchor.constraint(equalToConstant: 30),

            scrollView.topAnchor.constraint(equalTo: searchInput.bottomAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    func updateLocalization() {
        searchInput.placeholder = L10n.filterHeadings
    }

    func update(headings: [TOCHeading], theme: TintaTheme, zoom: CGFloat = 1.0) {
        self.allHeadings = headings
        self.theme = theme
        self.zoom = zoom
        self.tableView.rowHeight = ceil(15.5 * zoom + 14)
        searchInput.font = .systemFont(ofSize: min(15, 13 * zoom))
        searchInput.applyTheme(theme)
        layer?.backgroundColor = theme.surface.withAlphaComponent(0.75).cgColor
        applyFilter()
    }

    func focusFilter() {
        searchInput.focus()
    }

    private func applyFilter() {
        let q = searchInput.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty {
            filteredHeadings = allHeadings
        } else {
            filteredHeadings = allHeadings.filter { $0.title.localizedCaseInsensitiveContains(q) }
        }
        tableView.reloadData()
    }

    @objc private func rowClicked() {
        let row = tableView.selectedRow
        guard row >= 0 && row < filteredHeadings.count else { return }
        delegate?.tocDidSelectHeading(filteredHeadings[row])
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        filteredHeadings.count
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        TOCRowView(theme: theme)
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        updateRowTextColors()
    }

    private func updateRowTextColors() {
        let sel = tableView.selectedRow
        for row in 0..<filteredHeadings.count {
            guard let container = tableView.view(atColumn: 0, row: row, makeIfNecessary: false),
                  let label = container.subviews.first as? NSTextField else { continue }
            let h = filteredHeadings[row]
            let isSel = (row == sel)
            label.font = NSFont.systemFont(ofSize: 15.5 * zoom, weight: (isSel || h.level <= 2) ? .semibold : .regular)
            label.textColor = isSel ? theme.accent : (h.level <= 2 ? theme.inkStrong : theme.inkSoft)
        }
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let h = filteredHeadings[row]
        let isSel = (row == tableView.selectedRow)
        let cell = NSTextField(labelWithString: h.title)
        cell.lineBreakMode = .byTruncatingTail
        cell.font = NSFont.systemFont(ofSize: 15.5 * zoom, weight: (isSel || h.level <= 2) ? .semibold : .regular)
        cell.textColor = isSel ? theme.accent : (h.level <= 2 ? theme.inkStrong : theme.inkSoft)

        let container = NSView()
        cell.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(cell)
        let indent = CGFloat(max(0, h.level - 1)) * 12 + 16
        NSLayoutConstraint.activate([
            cell.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: indent),
            cell.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -12),
            cell.centerYAnchor.constraint(equalTo: container.centerYAnchor)
        ])
        return container
    }
}

private final class TOCRowView: NSTableRowView {
    private let theme: TintaTheme

    init(theme: TintaTheme) {
        self.theme = theme
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var interiorBackgroundStyle: NSView.BackgroundStyle {
        .normal
    }

    override var isSelected: Bool {
        didSet { needsDisplay = true }
    }

    override func drawSelection(in dirtyRect: NSRect) {}

    override func draw(_ dirtyRect: NSRect) {
        if isSelected {
            let pillRect = bounds.insetBy(dx: 8, dy: 2)
            let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: 6, yRadius: 6)
            theme.accent.withAlphaComponent(theme.isDark ? 0.18 : 0.12).setFill()
            pillPath.fill()

            let barRect = NSRect(x: pillRect.minX, y: pillRect.minY + 4, width: 2.5, height: max(4, pillRect.height - 8))
            let barPath = NSBezierPath(roundedRect: barRect, xRadius: 1.25, yRadius: 1.25)
            theme.accent.setFill()
            barPath.fill()
        }
    }
}
