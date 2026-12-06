import AppKit
import CoreGraphics

protocol MarkdownCanvasDelegate: AnyObject {
    func canvasDidClickLink(_ url: String)
    func canvasDidRequestFind(initialQuery: String?)
    func canvasDidRequestToggleEditor()
    func canvasDidRequestToggleTOC()
    func canvasDidRequestReload()
    func canvasDidRequestExportPDF()
    func canvasDidRequestExportHTML()
    func canvasDidRequestPrint()
    func canvasDidRequestRevealInFinder()
    func canvasCurrentFileURL() -> URL?
}

final class MarkdownCanvasView: NSView {
    weak var delegate: MarkdownCanvasDelegate?

    var theme: TintaTheme = .paperFallback {
        didSet { needsDisplay = true }
    }

    var layoutDocument: LayoutDocument? {
        didSet {
            selectedLocation = nil
            updateFrameHeight()
            needsDisplay = true
        }
    }

    var searchQuery: String = "" {
        didSet { recomputeSearchMatches() }
    }

    private(set) var searchMatches: [SearchMatchLocation] = []
    var currentSearchIndex: Int = 0 {
        didSet { needsDisplay = true }
    }

    private var selectedLocation: (startBlock: Int, startChar: Int, endBlock: Int, endChar: Int)?
    private var dragAnchor: (block: Int, char: Int)?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas { removeTrackingArea(area) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.activeInKeyWindow, .mouseMoved, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    func updateFrameHeight() {
        guard let doc = layoutDocument else { return }
        let targetW = enclosingScrollView?.contentSize.width ?? max(320, doc.contentWidth + 64)
        let targetH = max(doc.totalHeight, enclosingScrollView?.contentSize.height ?? 600)
        setFrameSize(NSSize(width: targetW, height: targetH))
    }

    private func recomputeSearchMatches() {
        searchMatches = []
        currentSearchIndex = 0
        guard let doc = layoutDocument, !searchQuery.isEmpty else {
            needsDisplay = true
            return
        }
        let needle = searchQuery
        for (blockIdx, box) in doc.searchableBlocks {
            let text = box.storage.string as NSString
            var searchRange = NSRange(location: 0, length: text.length)
            while searchRange.location < text.length {
                let found = text.range(of: needle, options: [.caseInsensitive], range: searchRange)
                if found.location == NSNotFound { break }
                let rect = box.rect(for: found)
                searchMatches.append(SearchMatchLocation(blockIndex: blockIdx, range: found, rect: rect))
                let nextLoc = found.location + max(1, found.length)
                searchRange = NSRange(location: nextLoc, length: text.length - nextLoc)
            }
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let cg = NSGraphicsContext.current?.cgContext else { return }
        cg.setFillColor(theme.pageBackground.cgColor)
        cg.fill(dirtyRect)

        guard let doc = layoutDocument else { return }
        render(doc: doc, in: cg, dirtyRect: dirtyRect)
    }

    func render(doc: LayoutDocument, in cg: CGContext, dirtyRect: CGRect) {
        let selColor = theme.accent.withAlphaComponent(theme.isDark ? 0.34 : 0.24)

        for (idx, item) in doc.items.enumerated() {
            let itemBounds = item.boundingRect.insetBy(dx: -40, dy: -20)
            if !itemBounds.intersects(dirtyRect) { continue }

            switch item {
            case .text(let box, let sepY, let bar, let listMarker, let checkbox):
                if let bar {
                    if let bg = bar.bgRect, let bgCol = bar.bgColor {
                        let path = CGPath(roundedRect: bg, cornerWidth: 6, cornerHeight: 6, transform: nil)
                        cg.setFillColor(bgCol.cgColor)
                        cg.addPath(path)
                        cg.fillPath()
                    }
                    cg.setFillColor(bar.color.cgColor)
                    cg.fill(bar.rect)
                }
                if let m = listMarker {
                    (m.text as NSString).draw(at: m.point, withAttributes: [.font: m.font, .foregroundColor: m.color])
                }
                if let cb = checkbox {
                    let path = CGPath(roundedRect: cb.rect, cornerWidth: 3, cornerHeight: 3, transform: nil)
                    if cb.checked {
                        cg.setFillColor(theme.accent.cgColor)
                        cg.addPath(path)
                        cg.fillPath()
                        cg.setStrokeColor(NSColor.white.cgColor)
                        cg.setLineWidth(1.6)
                        cg.move(to: CGPoint(x: cb.rect.minX + 3, y: cb.rect.midY))
                        cg.addLine(to: CGPoint(x: cb.rect.midX - 0.5, y: cb.rect.maxY - 3))
                        cg.addLine(to: CGPoint(x: cb.rect.maxX - 2.5, y: cb.rect.minY + 3))
                        cg.strokePath()
                    } else {
                        cg.setStrokeColor(theme.lineFirm.cgColor)
                        cg.setLineWidth(1.4)
                        cg.addPath(path)
                        cg.strokePath()
                    }
                }
                let matchesForBox = searchMatches.enumerated()
                    .filter { $0.element.blockIndex == idx }
                    .map { ($0.element.range, $0.offset == currentSearchIndex) }
                box.draw(in: cg, selectedRange: selectedRange(forBlock: idx, length: box.storage.length), selectionColor: selColor, searchMatches: matchesForBox, theme: theme)
                if let sepY {
                    cg.setFillColor(theme.line.cgColor)
                    cg.fill(CGRect(x: box.frame.minX, y: sepY, width: box.frame.width, height: 1))
                }

            case .codeBlock(let frame, let lang, let box):
                let path = CGPath(roundedRect: frame, cornerWidth: 8, cornerHeight: 8, transform: nil)
                cg.setFillColor(theme.surface.cgColor)
                cg.addPath(path)
                cg.fillPath()
                cg.setStrokeColor(theme.surfaceEdge.cgColor)
                cg.setLineWidth(1)
                cg.addPath(path)
                cg.strokePath()
                if !lang.isEmpty {
                    let badgeFont = NSFont.monospacedSystemFont(ofSize: 10.5, weight: .semibold)
                    (lang.uppercased() as NSString).draw(
                        at: CGPoint(x: frame.minX + 12, y: frame.minY + 7),
                        withAttributes: [.font: badgeFont, .foregroundColor: theme.inkSoft]
                    )
                }
                let matchesForBox = searchMatches.enumerated()
                    .filter { $0.element.blockIndex == idx }
                    .map { ($0.element.range, $0.offset == currentSearchIndex) }
                box.draw(in: cg, selectedRange: selectedRange(forBlock: idx, length: box.storage.length), selectionColor: selColor, searchMatches: matchesForBox, theme: theme)

            case .boxDiagram(let frame, let bLayout, _):
                let path = CGPath(roundedRect: frame, cornerWidth: 8, cornerHeight: 8, transform: nil)
                cg.setFillColor(theme.surface.cgColor)
                cg.addPath(path)
                cg.fillPath()
                cg.setStrokeColor(theme.surfaceEdge.cgColor)
                cg.setLineWidth(1)
                cg.addPath(path)
                cg.strokePath()

                let originX = frame.minX + max(14, (frame.width - bLayout.size.width) * 0.5)
                let originY = frame.minY + (frame.height - bLayout.size.height) * 0.5
                BoxDiagramRenderer.draw(bLayout, in: cg, origin: CGPoint(x: originX, y: originY), theme: theme)

            case .mermaid(let frame, let mLayout, let fitScale, _):
                let path = CGPath(roundedRect: frame, cornerWidth: 10, cornerHeight: 10, transform: nil)
                cg.setFillColor(theme.surface.withAlphaComponent(0.55).cgColor)
                cg.addPath(path)
                cg.fillPath()
                cg.setStrokeColor(theme.surfaceEdge.cgColor)
                cg.setLineWidth(1)
                cg.addPath(path)
                cg.strokePath()

                let drawW = mLayout.size.width * fitScale
                let originX = frame.minX + (frame.width - drawW) * 0.5
                let originY = frame.minY + (frame.height - mLayout.size.height * fitScale) * 0.5
                MermaidRenderer.draw(mLayout, in: cg, origin: CGPoint(x: originX, y: originY), fitScale: fitScale, theme: theme)

            case .table(let frame, _, _, let cells):
                let path = CGPath(roundedRect: frame, cornerWidth: 6, cornerHeight: 6, transform: nil)
                cg.setStrokeColor(theme.line.cgColor)
                cg.setLineWidth(1)
                cg.addPath(path)
                cg.strokePath()

                for cell in cells {
                    if cell.isHeader {
                        cg.setFillColor(theme.surface.withAlphaComponent(0.7).cgColor)
                        cg.fill(cell.bgRect)
                    }
                    cg.setFillColor((cell.isHeader ? theme.lineFirm : theme.line).cgColor)
                    cg.fill(CGRect(x: cell.bgRect.minX, y: cell.bgRect.maxY - (cell.isHeader ? 1.5 : 0.75), width: cell.bgRect.width, height: cell.isHeader ? 1.5 : 0.75))
                    cell.box.draw(in: cg, selectedRange: nil, selectionColor: selColor, searchMatches: [], theme: theme)
                }

            case .horizontalRule(let y, let x, let w):
                cg.setFillColor(theme.line.cgColor)
                cg.fill(CGRect(x: x, y: y, width: w, height: 1))

            case .image(let frame, let img, _):
                img.draw(in: frame)

            case .propertiesCard(let frame, let rows):
                let path = CGPath(roundedRect: frame, cornerWidth: 8, cornerHeight: 8, transform: nil)
                cg.setFillColor(theme.surface.withAlphaComponent(0.6).cgColor)
                cg.addPath(path)
                cg.fillPath()
                cg.setStrokeColor(theme.surfaceEdge.cgColor)
                cg.setLineWidth(1)
                cg.addPath(path)
                cg.strokePath()
                for (k, v) in rows {
                    k.draw(in: cg, selectedRange: nil, selectionColor: selColor, searchMatches: [], theme: theme)
                    v.draw(in: cg, selectedRange: nil, selectionColor: selColor, searchMatches: [], theme: theme)
                }

            case .mathDisplay(let frame, let box):
                let originX = frame.minX + max(8, (frame.width - box.width) * 0.5)
                let baselineY = frame.midY - (box.ascent + box.descent) * 0.5 + box.ascent
                box.draw(in: cg, at: CGPoint(x: originX, y: baselineY), color: theme.inkStrong)
            }
        }
    }

    private func selectedRange(forBlock blockIdx: Int, length: Int) -> NSRange? {
        guard let sel = selectedLocation else { return nil }
        let (b1, c1, b2, c2) = normalizedSelection(sel)
        if blockIdx < b1 || blockIdx > b2 { return nil }
        let start = (blockIdx == b1) ? c1 : 0
        let end = (blockIdx == b2) ? c2 : length
        guard end > start else { return nil }
        return NSRange(location: start, length: end - start)
    }

    private func normalizedSelection(_ sel: (Int, Int, Int, Int)) -> (Int, Int, Int, Int) {
        if sel.0 < sel.2 || (sel.0 == sel.2 && sel.1 <= sel.3) {
            return sel
        }
        return (sel.2, sel.3, sel.0, sel.1)
    }

    override func mouseMoved(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if linkAt(pt) != nil {
            NSCursor.pointingHand.set()
        } else {
            NSCursor.iBeam.set()
        }
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let pt = convert(event.locationInWindow, from: nil)
        if let hit = hitTestTextBox(at: pt), let box = layoutDocument?.items[hit.blockIndex].textBox {
            if event.clickCount >= 3 {
                dragAnchor = nil
                selectedLocation = (hit.blockIndex, 0, hit.blockIndex, box.storage.length)
            } else if event.clickCount == 2 {
                dragAnchor = nil
                let wr = box.wordRange(at: hit.charIndex)
                selectedLocation = (hit.blockIndex, wr.location, hit.blockIndex, NSMaxRange(wr))
            } else {
                dragAnchor = (hit.blockIndex, hit.charIndex)
                selectedLocation = (hit.blockIndex, hit.charIndex, hit.blockIndex, hit.charIndex)
            }
        } else {
            dragAnchor = nil
            selectedLocation = nil
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let anchor = dragAnchor else { return }
        let pt = convert(event.locationInWindow, from: nil)
        if let hit = hitTestTextBox(at: pt) {
            selectedLocation = (anchor.block, anchor.char, hit.blockIndex, hit.charIndex)
            needsDisplay = true
        }
        autoscroll(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        let hasSelection: Bool = {
            guard let sel = selectedLocation else { return false }
            return sel.0 != sel.2 || sel.1 != sel.3
        }()
        if !hasSelection, let url = linkAt(pt) {
            delegate?.canvasDidClickLink(url)
        }
    }

    func selectedText() -> String? {
        guard let doc = layoutDocument, let sel = selectedLocation else { return nil }
        let (b1, c1, b2, c2) = normalizedSelection(sel)
        guard b1 != b2 || c1 != c2 else { return nil }
        var pieces: [String] = []
        for idx in b1...b2 where idx >= 0 && idx < doc.items.count {
            let item = doc.items[idx]
            if let box = item.textBox {
                let str = box.storage.string as NSString
                let start = (idx == b1) ? min(c1, str.length) : 0
                let end = (idx == b2) ? min(c2, str.length) : str.length
                if end > start {
                    pieces.append(str.substring(with: NSRange(location: start, length: end - start)))
                }
            } else if b1 < b2 || (idx == b1 && idx == b2) {
                switch item {
                case .boxDiagram(_, _, let raw):
                    pieces.append(raw)
                case .mermaid(_, _, _, let raw):
                    pieces.append(raw)
                case .table(_, let colWidths, _, let cells):
                    pieces.append(formatTableAsTSV(cols: colWidths.count, cells: cells))
                default:
                    break
                }
            }
        }
        let text = pieces.joined(separator: "\n")
        return text.isEmpty ? nil : text
    }

    @objc func copy(_ sender: Any?) {
        guard let text = selectedText() else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    override func selectAll(_ sender: Any?) {
        guard let doc = layoutDocument, !doc.items.isEmpty else { return }
        let lastIdx = doc.items.count - 1
        let lastLen = doc.items[lastIdx].textBox?.storage.length ?? 0
        selectedLocation = (0, 0, lastIdx, lastLen)
        needsDisplay = true
    }

    // MARK: - Right-Click Context Menu

    private var contextMenuPoint: CGPoint = .zero
    private var contextLinkURL: String?
    private var contextCodeText: String?
    private var contextTableTSV: String?

    override func menu(for event: NSEvent) -> NSMenu? {
        window?.makeFirstResponder(self)
        let pt = convert(event.locationInWindow, from: nil)
        contextMenuPoint = pt
        contextLinkURL = linkAt(pt)
        contextCodeText = codeTextAt(pt)
        contextTableTSV = tableTSVAt(pt)

        let menu = NSMenu()
        let selText = selectedText()

        if selText != nil {
            let copyItem = NSMenuItem(title: L10n.t("拷贝", "Copy"), action: #selector(copy(_:)), keyEquivalent: "c")
            copyItem.target = self
            menu.addItem(copyItem)
        }

        if contextLinkURL != nil {
            let linkItem = NSMenuItem(title: L10n.t("拷贝链接", "Copy Link"), action: #selector(ctxCopyLink), keyEquivalent: "")
            linkItem.target = self
            menu.addItem(linkItem)
        }

        if contextCodeText != nil {
            let codeItem = NSMenuItem(title: L10n.t("拷贝代码块", "Copy Code Block"), action: #selector(ctxCopyCode), keyEquivalent: "")
            codeItem.target = self
            menu.addItem(codeItem)
        }

        if contextTableTSV != nil {
            let tblItem = NSMenuItem(title: L10n.t("拷贝表格 (TSV)", "Copy Table (TSV)"), action: #selector(ctxCopyTable), keyEquivalent: "")
            tblItem.target = self
            menu.addItem(tblItem)
        }

        let selectAllItem = NSMenuItem(title: L10n.selectAll, action: #selector(selectAll(_:)), keyEquivalent: "a")
        selectAllItem.target = self
        menu.addItem(selectAllItem)

        menu.addItem(.separator())

        let findTitle = selText != nil ? L10n.t("查找所选内容", "Find Selection") : L10n.find
        let findItem = NSMenuItem(title: findTitle, action: #selector(ctxFind), keyEquivalent: "")
        findItem.target = self
        menu.addItem(findItem)

        let editItem = NSMenuItem(title: L10n.toggleEditor, action: #selector(ctxToggleEditor), keyEquivalent: "")
        editItem.target = self
        menu.addItem(editItem)

        let tocItem = NSMenuItem(title: L10n.toggleTOC, action: #selector(ctxToggleTOC), keyEquivalent: "")
        tocItem.target = self
        menu.addItem(tocItem)

        if delegate?.canvasCurrentFileURL() != nil {
            let reloadItem = NSMenuItem(title: L10n.reload, action: #selector(ctxReload), keyEquivalent: "r")
            reloadItem.target = self
            menu.addItem(reloadItem)
        }

        menu.addItem(.separator())

        let shareItem = NSMenuItem(title: L10n.t("分享…", "Share…"), action: #selector(ctxShare), keyEquivalent: "")
        shareItem.target = self
        menu.addItem(shareItem)

        let exportItem = NSMenuItem(title: L10n.t("导出", "Export"), action: nil, keyEquivalent: "")
        let exportSub = NSMenu()
        let pdfItem = NSMenuItem(title: L10n.exportPDF, action: #selector(ctxExportPDF), keyEquivalent: "")
        pdfItem.target = self
        exportSub.addItem(pdfItem)
        let htmlItem = NSMenuItem(title: L10n.exportHTML, action: #selector(ctxExportHTML), keyEquivalent: "")
        htmlItem.target = self
        exportSub.addItem(htmlItem)
        let printItem = NSMenuItem(title: L10n.printDoc, action: #selector(ctxPrint), keyEquivalent: "")
        printItem.target = self
        exportSub.addItem(printItem)
        if delegate?.canvasCurrentFileURL() != nil {
            exportSub.addItem(.separator())
            let revealItem = NSMenuItem(title: L10n.t("在 Finder 中显示", "Reveal in Finder"), action: #selector(ctxRevealInFinder), keyEquivalent: "")
            revealItem.target = self
            exportSub.addItem(revealItem)
        }
        exportItem.submenu = exportSub
        menu.addItem(exportItem)

        let widthItem = NSMenuItem(title: L10n.readingWidth, action: nil, keyEquivalent: "")
        let widthSub = NSMenu()
        let currentW = AppSettings.shared.readingWidth
        for mode in ReadingWidth.allCases {
            let item = NSMenuItem(title: mode.displayName, action: #selector(ctxSelectWidth(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            item.state = (mode == currentW) ? .on : .off
            widthSub.addItem(item)
        }
        widthItem.submenu = widthSub
        menu.addItem(widthItem)

        let themeItem = NSMenuItem(title: L10n.theme, action: nil, keyEquivalent: "")
        let themeSub = NSMenu()
        for t in ThemeRegistry.shared.themes {
            let suffix = t.isDark ? (L10n.isChinese ? " (深色)" : " (Dark)") : ""
            let item = NSMenuItem(title: t.displayName + suffix, action: #selector(ctxSelectTheme(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = t.id
            item.state = (t.id == theme.id) ? .on : .off
            themeSub.addItem(item)
        }
        themeItem.submenu = themeSub
        menu.addItem(themeItem)

        return menu
    }

    @objc private func ctxCopyLink() {
        guard let url = contextLinkURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url, forType: .string)
    }

    @objc private func ctxCopyCode() {
        guard let code = contextCodeText else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
    }

    @objc private func ctxCopyTable() {
        guard let tsv = contextTableTSV else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(tsv, forType: .string)
    }

    @objc private func ctxFind() {
        let initial = selectedText()?.components(separatedBy: .newlines).first?.trimmingCharacters(in: .whitespaces)
        delegate?.canvasDidRequestFind(initialQuery: initial)
    }

    @objc private func ctxToggleEditor() { delegate?.canvasDidRequestToggleEditor() }
    @objc private func ctxToggleTOC() { delegate?.canvasDidRequestToggleTOC() }
    @objc private func ctxReload() { delegate?.canvasDidRequestReload() }
    @objc private func ctxExportPDF() { delegate?.canvasDidRequestExportPDF() }
    @objc private func ctxExportHTML() { delegate?.canvasDidRequestExportHTML() }
    @objc private func ctxPrint() { delegate?.canvasDidRequestPrint() }
    @objc private func ctxRevealInFinder() { delegate?.canvasDidRequestRevealInFinder() }

    @objc private func ctxSelectWidth(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let mode = ReadingWidth(rawValue: raw) else { return }
        AppDelegate.shared?.applyReadingWidth(mode)
    }

    @objc private func ctxSelectTheme(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        AppDelegate.shared?.applyThemeById(id)
    }

    @objc private func ctxShare() {
        var items: [Any] = []
        if let sel = selectedText() {
            items = [sel]
        } else if let url = delegate?.canvasCurrentFileURL() {
            items = [url]
        } else if let all = layoutDocument?.fullPlainText, !all.isEmpty {
            items = [all]
        }
        guard !items.isEmpty else { return }
        let picker = NSSharingServicePicker(items: items)
        let anchor = NSRect(x: contextMenuPoint.x, y: contextMenuPoint.y, width: 1, height: 1)
        picker.show(relativeTo: anchor, of: self, preferredEdge: .minY)
    }

    private func codeTextAt(_ point: CGPoint) -> String? {
        guard let doc = layoutDocument else { return nil }
        for item in doc.items {
            switch item {
            case .codeBlock(let frame, _, let box) where frame.contains(point):
                return box.storage.string
            case .boxDiagram(let frame, _, let raw) where frame.contains(point):
                return raw
            case .mermaid(let frame, _, _, let raw) where frame.contains(point):
                return raw
            default:
                break
            }
        }
        return nil
    }

    private func tableTSVAt(_ point: CGPoint) -> String? {
        guard let doc = layoutDocument else { return nil }
        for item in doc.items {
            if case .table(let frame, let colWidths, _, let cells) = item, frame.contains(point) {
                return formatTableAsTSV(cols: colWidths.count, cells: cells)
            }
        }
        return nil
    }

    private func formatTableAsTSV(cols: Int, cells: [(box: TextBlockBox, isHeader: Bool, bgRect: CGRect)]) -> String {
        guard cols > 0 else { return "" }
        var rows: [String] = []
        var i = 0
        while i < cells.count {
            let end = min(i + cols, cells.count)
            let row = cells[i..<end].map {
                $0.box.storage.string.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
            }.joined(separator: "\t")
            rows.append(row)
            i += cols
        }
        return rows.joined(separator: "\n")
    }

    private func linkAt(_ point: CGPoint) -> String? {
        guard let doc = layoutDocument else { return nil }
        for item in doc.items {
            if let box = item.textBox, let url = box.linkURL(at: point) {
                return url
            }
            if case .table(_, _, _, let cells) = item {
                for cell in cells {
                    if let url = cell.box.linkURL(at: point) { return url }
                }
            }
        }
        return nil
    }

    private func hitTestTextBox(at point: CGPoint) -> (blockIndex: Int, charIndex: Int)? {
        guard let doc = layoutDocument else { return nil }
        var bestIdx: Int?
        var bestDist = CGFloat.greatestFiniteMagnitude
        for (idx, item) in doc.items.enumerated() {
            guard let box = item.textBox else { continue }
            if box.frame.contains(point) {
                return (idx, box.characterIndex(at: point))
            }
            let dy = point.y < box.frame.minY ? box.frame.minY - point.y : (point.y > box.frame.maxY ? point.y - box.frame.maxY : 0)
            if dy < bestDist {
                bestDist = dy
                bestIdx = idx
            }
        }
        if let idx = bestIdx, let box = doc.items[idx].textBox {
            return (idx, box.characterIndex(at: point))
        }
        return nil
    }
}
