import AppKit
import CoreText
import Foundation

struct LinkHitTarget {
    let rect: CGRect
    let url: String
}

struct SearchMatchLocation {
    let blockIndex: Int
    let range: NSRange
    let rect: CGRect
}

final class TextBlockBox {
    let storage: NSTextStorage
    let layoutManager: NSLayoutManager
    let container: NSTextContainer
    let frame: CGRect

    init(attributedString: NSAttributedString, width: CGFloat, origin: CGPoint) {
        self.storage = NSTextStorage(attributedString: attributedString)
        self.layoutManager = NSLayoutManager()
        self.container = NSTextContainer(size: NSSize(width: max(40, width), height: CGFloat.greatestFiniteMagnitude))
        self.container.lineFragmentPadding = 0
        self.layoutManager.addTextContainer(self.container)
        self.storage.addLayoutManager(self.layoutManager)
        self.layoutManager.ensureLayout(for: self.container)
        let used = self.layoutManager.usedRect(for: self.container)
        self.frame = CGRect(x: origin.x, y: origin.y, width: max(40, width), height: ceil(used.height))
    }

    func draw(in cg: CGContext, selectedRange: NSRange?, selectionColor: NSColor, searchMatches: [(NSRange, Bool)], theme: TintaTheme) {
        let glyphRange = layoutManager.glyphRange(for: container)

        // 1. Draw inline backgrounds first so selection & search highlights remain visible above inline code pills
        layoutManager.drawBackground(forGlyphRange: glyphRange, at: frame.origin)

        // 2. Draw search match highlights
        for (matchRange, isCurrent) in searchMatches {
            let gRange = layoutManager.glyphRange(forCharacterRange: matchRange, actualCharacterRange: nil)
            layoutManager.enumerateEnclosingRects(forGlyphRange: gRange, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: container) { rect, _ in
                let r = rect.offsetBy(dx: self.frame.minX, dy: self.frame.minY)
                cg.setFillColor((isCurrent ? theme.accent : theme.highlightBackground).withAlphaComponent(isCurrent ? 0.45 : 0.75).cgColor)
                cg.fill(r.insetBy(dx: -1, dy: 0))
            }
        }

        // 3. Draw text selection
        if let sel = selectedRange, sel.length > 0 {
            let gRange = layoutManager.glyphRange(forCharacterRange: sel, actualCharacterRange: nil)
            layoutManager.enumerateEnclosingRects(forGlyphRange: gRange, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: container) { rect, _ in
                let r = rect.offsetBy(dx: self.frame.minX, dy: self.frame.minY)
                cg.setFillColor(selectionColor.cgColor)
                cg.fill(r)
            }
        }

        // 4. Draw glyphs on top
        layoutManager.drawGlyphs(forGlyphRange: glyphRange, at: frame.origin)
    }

    func linkURL(at point: CGPoint) -> String? {
        guard frame.contains(point) else { return nil }
        let local = CGPoint(x: point.x - frame.minX, y: point.y - frame.minY)
        var fraction: CGFloat = 0
        let charIdx = layoutManager.characterIndex(for: local, in: container, fractionOfDistanceBetweenInsertionPoints: &fraction)
        guard charIdx < storage.length else { return nil }
        return storage.attribute(.tintaLinkURL, at: charIdx, effectiveRange: nil) as? String
    }

    func characterIndex(at point: CGPoint) -> Int {
        let rawY = point.y - frame.minY
        if rawY < 0 { return 0 }
        if rawY > frame.height { return storage.length }

        let local = CGPoint(
            x: max(0, min(frame.width, point.x - frame.minX)),
            y: max(0, min(frame.height, rawY))
        )
        var fraction: CGFloat = 0
        var idx = layoutManager.characterIndex(for: local, in: container, fractionOfDistanceBetweenInsertionPoints: &fraction)
        if fraction >= 0.5 && idx < storage.length {
            idx += 1
        }
        return min(storage.length, idx)
    }

    func wordRange(at charIndex: Int) -> NSRange {
        let len = storage.length
        guard len > 0 else { return NSRange(location: 0, length: 0) }
        let clamped = min(max(0, charIndex), len - 1)
        let ns = storage.string as NSString
        let isWordChar: (unichar) -> Bool = { ch in
            guard let scalar = UnicodeScalar(ch) else { return false }
            return CharacterSet.alphanumerics.contains(scalar) || ch == 95 // '_'
        }
        if !isWordChar(ns.character(at: clamped)) {
            return NSRange(location: clamped, length: 1)
        }
        var start = clamped
        while start > 0 && isWordChar(ns.character(at: start - 1)) {
            start -= 1
        }
        var end = clamped + 1
        while end < len && isWordChar(ns.character(at: end)) {
            end += 1
        }
        return NSRange(location: start, length: end - start)
    }

    func rect(for charRange: NSRange) -> CGRect {
        let gRange = layoutManager.glyphRange(forCharacterRange: charRange, actualCharacterRange: nil)
        let r = layoutManager.boundingRect(forGlyphRange: gRange, in: container)
        return r.offsetBy(dx: frame.minX, dy: frame.minY)
    }
}

extension NSAttributedString.Key {
    static let tintaLinkURL = NSAttributedString.Key("TintaLinkURL")
}

enum LaidOutItem {
    case text(TextBlockBox, separatorY: CGFloat?, accentBar: (rect: CGRect, color: NSColor, bgRect: CGRect?, bgColor: NSColor?)?, listMarker: (text: String, point: CGPoint, font: NSFont, color: NSColor)?, checkbox: (rect: CGRect, checked: Bool)?)
    case codeBlock(frame: CGRect, language: String, textBox: TextBlockBox)
    case boxDiagram(frame: CGRect, layout: BoxDiagramLayout, rawSource: String)
    case mermaid(frame: CGRect, layout: MermaidDiagramLayout, fitScale: CGFloat, rawSource: String)
    case table(frame: CGRect, colWidths: [CGFloat], rowHeights: [CGFloat], cells: [(box: TextBlockBox, isHeader: Bool, bgRect: CGRect)])
    case horizontalRule(y: CGFloat, x: CGFloat, width: CGFloat)
    case image(frame: CGRect, image: NSImage, caption: TextBlockBox?)
    case propertiesCard(frame: CGRect, rows: [(key: TextBlockBox, value: TextBlockBox)])
    case mathDisplay(frame: CGRect, box: MathBox)

    var boundingRect: CGRect {
        switch self {
        case .text(let box, _, let bar, _, _):
            if let bg = bar?.bgRect { return box.frame.union(bg) }
            return box.frame
        case .codeBlock(let frame, _, _): return frame
        case .boxDiagram(let frame, _, _): return frame
        case .mermaid(let frame, _, _, _): return frame
        case .table(let frame, _, _, _): return frame
        case .horizontalRule(let y, let x, let w): return CGRect(x: x, y: y - 4, width: w, height: 8)
        case .image(let frame, _, _): return frame
        case .propertiesCard(let frame, _): return frame
        case .mathDisplay(let frame, _): return frame
        }
    }

    var textBox: TextBlockBox? {
        switch self {
        case .text(let box, _, _, _, _): return box
        case .codeBlock(_, _, let box): return box
        default: return nil
        }
    }
}

struct LayoutDocument {
    let items: [LaidOutItem]
    let totalHeight: CGFloat
    let contentWidth: CGFloat
    let headings: [TOCHeading]
    let anchorOffsets: [String: CGFloat]
    let searchableBlocks: [(index: Int, box: TextBlockBox)]
    let fullPlainText: String
}

private final class ScaledImageAttachmentCell: NSTextAttachmentCell {
    private let drawSize: CGSize

    init(image: NSImage, size: CGSize) {
        self.drawSize = size
        super.init(imageCell: image)
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func cellSize() -> NSSize {
        drawSize
    }

    override func cellBaselineOffset() -> NSPoint {
        .zero
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView?) {
        guard let image else { return }
        image.draw(
            in: cellFrame,
            from: .zero,
            operation: .sourceOver,
            fraction: 1.0,
            respectFlipped: true,
            hints: [.interpolation: NSImageInterpolation.high]
        )
    }
}

private final class ImageCache {
    var storage: [String: NSImage?] = [:]
}

final class MarkdownLayoutEngine {
    static func layout(
        document: ParsedMarkdownDocument,
        baseURL: URL?,
        viewportWidth: CGFloat,
        zoom: CGFloat,
        theme: TintaTheme,
        readingWidth: ReadingWidth = .compact,
        horizontalMarginOverride: CGFloat? = nil,
        fontFamily: String = ""
    ) -> LayoutDocument {
        let horizontalMargin: CGFloat
        if let horizontalMarginOverride {
            horizontalMargin = max(0, horizontalMarginOverride)
        } else {
            switch readingWidth {
            case .compact:
                horizontalMargin = max(32, (viewportWidth - min(820 * zoom, viewportWidth - 64)) * 0.5)
            case .medium:
                horizontalMargin = max(32, (viewportWidth - min(1080 * zoom, viewportWidth - 64)) * 0.5)
            case .full:
                horizontalMargin = 36
            }
        }
        let columnWidth = max(280, viewportWidth - horizontalMargin * 2)

        var builder = Builder(
            baseURL: baseURL,
            columnX: horizontalMargin,
            columnWidth: columnWidth,
            zoom: zoom,
            theme: theme,
            fontFamily: fontFamily
        )
        builder.build(root: document.root)
        return builder.finish(originalHeadings: document.headings)
    }

    private struct Builder {
        let baseURL: URL?
        let columnX: CGFloat
        let columnWidth: CGFloat
        let zoom: CGFloat
        let theme: TintaTheme
        let fontFamily: String

        var y: CGFloat = 36
        var items: [LaidOutItem] = []
        var anchorOffsets: [String: CGFloat] = [:]
        var headingOffsets: [CGFloat] = []
        var searchableBlocks: [(Int, TextBlockBox)] = []
        var plainParts: [String] = []
        private let imageCache = ImageCache()

        var bodySize: CGFloat { 15.5 * zoom }
        var bodyFont: NSFont { readingFont(size: bodySize, weight: .regular) }
        var boldFont: NSFont { readingFont(size: bodySize, weight: .semibold) }
        var monoFont: NSFont { NSFont.monospacedSystemFont(ofSize: 13.5 * zoom, weight: .regular) }

        func readingFont(size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
            let trimmed = fontFamily.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                return NSFont.systemFont(ofSize: size, weight: weight)
            }
            if weight.rawValue >= NSFont.Weight.semibold.rawValue {
                let targetWeight = (weight == .bold) ? 9 : 8
                if let f = NSFontManager.shared.font(withFamily: trimmed, traits: .boldFontMask, weight: targetWeight, size: size) {
                    return f
                }
            } else if weight == .medium {
                if let f = NSFontManager.shared.font(withFamily: trimmed, traits: [], weight: 6, size: size) {
                    return f
                }
            }
            if let base = NSFontManager.shared.font(withFamily: trimmed, traits: [], weight: 5, size: size) {
                if weight.rawValue >= NSFont.Weight.semibold.rawValue {
                    return NSFontManager.shared.convert(base, toHaveTrait: .boldFontMask)
                }
                return base
            }
            let desc = NSFontDescriptor(fontAttributes: [.family: trimmed])
            if let f = NSFont(descriptor: desc, size: size) {
                if weight.rawValue >= NSFont.Weight.semibold.rawValue {
                    return NSFontManager.shared.convert(f, toHaveTrait: .boldFontMask)
                }
                return f
            }
            return NSFont.systemFont(ofSize: size, weight: weight)
        }

        mutating func build(root: ASTNode) {
            for child in root.children {
                layoutBlock(child, indent: 0, quoteDepth: 0, alertKind: 0)
            }
            y += 60
        }

        mutating func finish(originalHeadings: [TOCHeading]) -> LayoutDocument {
            var updatedHeadings = originalHeadings
            for i in 0..<min(updatedHeadings.count, headingOffsets.count) {
                updatedHeadings[i].yOffset = headingOffsets[i]
            }
            return LayoutDocument(
                items: items,
                totalHeight: max(400, y),
                contentWidth: columnWidth,
                headings: updatedHeadings,
                anchorOffsets: anchorOffsets,
                searchableBlocks: searchableBlocks,
                fullPlainText: plainParts.joined(separator: "\n\n")
            )
        }

        mutating func layoutBlock(_ node: ASTNode, indent: CGFloat, quoteDepth: Int, alertKind: Int) {
            let x = columnX + indent
            let w = max(120, columnWidth - indent)

            switch node.type {
            case .properties:
                layoutProperties(node, x: x, width: w)

            case .heading:
                let sizes: [CGFloat] = [30, 23, 19, 16.5, 15, 13.5]
                let lvl = max(1, min(6, node.level))
                let fontSize = sizes[lvl - 1] * zoom
                let font = readingFont(size: fontSize, weight: lvl == 1 ? .bold : .semibold)
                if !items.isEmpty {
                    y += (lvl == 1 ? 22 : (lvl == 2 ? 18 : 14)) * zoom
                }
                let headingY = y
                headingOffsets.append(headingY)
                let slug = node.title.isEmpty ? ParsedMarkdownDocument.slugify(node.plainText) : node.title
                if !slug.isEmpty { anchorOffsets[slug] = headingY }

                let attr = renderInlines(node.children, baseFont: font, color: theme.inkStrong, maxImageWidth: w)
                let box = TextBlockBox(attributedString: attr, width: w, origin: CGPoint(x: x, y: y))
                let sepY: CGFloat? = (lvl <= 2) ? (box.frame.maxY + 7 * zoom) : nil
                appendTextItem(box, separatorY: sepY)
                y = (sepY ?? box.frame.maxY) + 10 * zoom

            case .paragraph:
                // Single standalone image paragraph
                if node.children.count == 1 && node.children[0].type == .image {
                    layoutImage(node.children[0], x: x, width: w)
                    return
                }
                // Paragraph containing display math (md4c puts MathDisplay inside Paragraph)
                let nonSpace = node.children.filter {
                    if $0.type == .softBreak || $0.type == .hardBreak { return false }
                    if $0.type == .text && $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return false }
                    return true
                }
                if !nonSpace.isEmpty && nonSpace.allSatisfy({ $0.type == .mathDisplay }) {
                    for mathNode in nonSpace {
                        layoutMathDisplay(mathNode.resolvedText, x: x, width: w)
                    }
                    return
                }
                let attr = renderInlines(node.children, baseFont: bodyFont, color: quoteDepth > 0 && alertKind == 0 ? theme.inkSoft : theme.ink, maxImageWidth: w)
                let box = TextBlockBox(attributedString: attr, width: w, origin: CGPoint(x: x, y: y))
                appendTextItem(box)
                y = box.frame.maxY + 12 * zoom

            case .blockQuote:
                let startY = y
                let barIndent = indent + 18 * zoom
                if node.alertKind > 0 {
                    let (label, color) = alertStyle(node.alertKind)
                    let titleAttr = NSAttributedString(string: label, attributes: [
                        .font: readingFont(size: 13.5 * zoom, weight: .bold),
                        .foregroundColor: color
                    ])
                    y += 8 * zoom
                    let titleBox = TextBlockBox(attributedString: titleAttr, width: max(100, columnWidth - barIndent - 12), origin: CGPoint(x: columnX + barIndent, y: y))
                    appendTextItem(titleBox)
                    y = titleBox.frame.maxY + 6 * zoom
                    for child in node.children {
                        layoutBlock(child, indent: barIndent, quoteDepth: quoteDepth + 1, alertKind: node.alertKind)
                    }
                    let bgRect = CGRect(x: x, y: startY, width: w, height: max(24, y - startY))
                    let barRect = CGRect(x: x, y: startY, width: 3.5 * zoom, height: bgRect.height)
                    // Attach alert bar & tint to first item inside alert by inserting a background marker or attaching to titleBox
                    if let firstIdx = items.indices.reversed().first(where: {
                        if case .text(let b, _, _, _, _) = items[$0], b === titleBox { return true }
                        return false
                    }) {
                        items[firstIdx] = .text(titleBox, separatorY: nil, accentBar: (barRect, color, bgRect, color.withAlphaComponent(0.08)), listMarker: nil, checkbox: nil)
                    }
                    y += 10 * zoom
                } else {
                    for child in node.children {
                        layoutBlock(child, indent: barIndent, quoteDepth: quoteDepth + 1, alertKind: 0)
                    }
                    let barHeight = max(18, y - startY - 8 * zoom)
                    let barRect = CGRect(x: x + 2, y: startY + 2, width: 3 * zoom, height: barHeight)
                    let empty = TextBlockBox(attributedString: NSAttributedString(string: ""), width: 1, origin: CGPoint(x: x, y: startY))
                    items.append(.text(empty, separatorY: nil, accentBar: (barRect, theme.quote, nil, nil), listMarker: nil, checkbox: nil))
                }

            case .list:
                var index = node.start
                for item in node.children where item.type == .listItem {
                    layoutListItem(item, ordered: node.ordered, number: index, indent: indent, quoteDepth: quoteDepth, alertKind: alertKind)
                    index += 1
                }
                y += 6 * zoom

            case .codeBlock:
                let lang = node.language.lowercased()
                if lang == "mermaid" {
                    layoutMermaid(node.resolvedText, x: x, width: w)
                    return
                }
                let codeStr = node.resolvedText
                if (lang.isEmpty || lang == "text" || lang == "ascii" || lang == "diagram") &&
                    BoxDiagramRenderer.containsBoxDrawing(codeStr) {
                    let pad: CGFloat = 14 * zoom
                    let availW = max(120, w - pad * 2)
                    let bLayout = BoxDiagramRenderer.buildLayout(source: codeStr, availWidth: availW, zoom: zoom)
                    let frame = CGRect(x: x, y: y, width: w, height: bLayout.size.height + pad * 2)
                    items.append(.boxDiagram(frame: frame, layout: bLayout, rawSource: codeStr))
                    plainParts.append(codeStr)
                    y = frame.maxY + 14 * zoom
                    return
                }
                let pad: CGFloat = 14 * zoom
                let headerH: CGFloat = node.language.isEmpty ? 0 : 20 * zoom
                let highlighted = highlightCode(codeStr, language: node.language)
                let box = TextBlockBox(attributedString: highlighted, width: max(80, w - pad * 2), origin: CGPoint(x: x + pad, y: y + pad + headerH))
                let boxH = max(24 * zoom, box.frame.height)
                let frame = CGRect(x: x, y: y, width: w, height: boxH + pad * 2 + headerH)
                let idx = items.count
                items.append(.codeBlock(frame: frame, language: node.language, textBox: box))
                searchableBlocks.append((idx, box))
                plainParts.append(codeStr)
                y = frame.maxY + 14 * zoom

            case .mermaidDiagram:
                layoutMermaid(node.resolvedText, x: x, width: w)

            case .table:
                layoutTable(node, x: x, width: w)

            case .horizontalRule:
                y += 10 * zoom
                items.append(.horizontalRule(y: y, x: x, width: w))
                y += 16 * zoom

            case .mathDisplay:
                layoutMathDisplay(node.resolvedText, x: x, width: w)

            case .htmlBlock:
                let html = node.resolvedText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !html.isEmpty && !(html.hasPrefix("<!--") && html.hasSuffix("-->")) {
                    let attr = NSAttributedString(string: html, attributes: [.font: monoFont, .foregroundColor: theme.inkSoft])
                    let box = TextBlockBox(attributedString: attr, width: w, origin: CGPoint(x: x, y: y))
                    appendTextItem(box)
                    y = box.frame.maxY + 10 * zoom
                }

            case .footnotes, .footnoteDefinition, .figure, .bibliography, .bibEntry:
                for child in node.children {
                    layoutBlock(child, indent: indent, quoteDepth: quoteDepth, alertKind: alertKind)
                }

            default:
                if !node.children.isEmpty {
                    for child in node.children {
                        layoutBlock(child, indent: indent, quoteDepth: quoteDepth, alertKind: alertKind)
                    }
                } else if !node.resolvedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let attr = renderInlines([node], baseFont: bodyFont, color: quoteDepth > 0 && alertKind == 0 ? theme.inkSoft : theme.ink, maxImageWidth: w)
                    let box = TextBlockBox(attributedString: attr, width: w, origin: CGPoint(x: x, y: y))
                    appendTextItem(box)
                    y = box.frame.maxY + 8 * zoom
                }
            }
        }

        private func isBlockType(_ type: ASTElementType) -> Bool {
            switch type {
            case .paragraph, .heading, .codeBlock, .mermaidDiagram, .blockQuote,
                 .list, .listItem, .horizontalRule, .table, .htmlBlock, .properties,
                 .footnotes, .footnoteDefinition, .mathDisplay, .figure, .bibliography, .bibEntry:
                return true
            default:
                return false
            }
        }

        private mutating func makeListMarker(item: ASTNode, ordered: Bool, number: Int, markerIndent: CGFloat) -> (
            marker: (String, CGPoint, NSFont, NSColor)?,
            checkbox: (CGRect, Bool)?
        ) {
            if item.isTask {
                let cbSize = 13 * zoom
                let cbRect = CGRect(x: columnX + markerIndent, y: y + 3 * zoom, width: cbSize, height: cbSize)
                return (nil, (cbRect, item.taskChecked))
            } else {
                let marker = ordered ? "\(number)." : "•"
                let mFont = readingFont(size: bodySize, weight: ordered ? .medium : .bold)
                let mPt = CGPoint(x: columnX + markerIndent, y: y)
                return ((marker, mPt, mFont, theme.inkSoft), nil)
            }
        }

        private mutating func flushListInlineRun(
            _ inlineRun: inout [ASTNode],
            item: ASTNode,
            ordered: Bool,
            number: Int,
            markerIndent: CGFloat,
            contentIndent: CGFloat,
            width w: CGFloat,
            textColor: NSColor,
            placedMarker: inout Bool
        ) {
            guard !inlineRun.isEmpty else { return }
            let attr = renderInlines(inlineRun, baseFont: bodyFont, color: textColor, maxImageWidth: w)
            inlineRun.removeAll()
            let box = TextBlockBox(attributedString: attr, width: w, origin: CGPoint(x: columnX + contentIndent, y: y))
            let idx = items.count
            if !placedMarker {
                placedMarker = true
                let payload = makeListMarker(item: item, ordered: ordered, number: number, markerIndent: markerIndent)
                items.append(.text(box, separatorY: nil, accentBar: nil, listMarker: payload.marker, checkbox: payload.checkbox))
            } else {
                items.append(.text(box, separatorY: nil, accentBar: nil, listMarker: nil, checkbox: nil))
            }
            searchableBlocks.append((idx, box))
            plainParts.append(box.storage.string)
            y = box.frame.maxY + 6 * zoom
        }

        mutating func layoutListItem(_ item: ASTNode, ordered: Bool, number: Int, indent: CGFloat, quoteDepth: Int, alertKind: Int) {
            let markerIndent = indent + 8 * zoom
            let contentIndent = indent + 26 * zoom
            let w = max(100, columnWidth - contentIndent)
            let textColor = (quoteDepth > 0 && alertKind == 0) ? theme.inkSoft : theme.ink
            let startY = y
            var placedMarker = false
            var inlineRun: [ASTNode] = []

            for child in item.children {
                if !isBlockType(child.type) {
                    inlineRun.append(child)
                } else {
                    flushListInlineRun(&inlineRun, item: item, ordered: ordered, number: number, markerIndent: markerIndent, contentIndent: contentIndent, width: w, textColor: textColor, placedMarker: &placedMarker)
                    if child.type == .paragraph {
                        let attr = renderInlines(child.children, baseFont: bodyFont, color: textColor, maxImageWidth: w)
                        let box = TextBlockBox(attributedString: attr, width: w, origin: CGPoint(x: columnX + contentIndent, y: y))
                        let idx = items.count
                        if !placedMarker {
                            placedMarker = true
                            let payload = makeListMarker(item: item, ordered: ordered, number: number, markerIndent: markerIndent)
                            items.append(.text(box, separatorY: nil, accentBar: nil, listMarker: payload.marker, checkbox: payload.checkbox))
                        } else {
                            items.append(.text(box, separatorY: nil, accentBar: nil, listMarker: nil, checkbox: nil))
                        }
                        searchableBlocks.append((idx, box))
                        plainParts.append(box.storage.string)
                        y = box.frame.maxY + 6 * zoom
                    } else {
                        if !placedMarker {
                            placedMarker = true
                            let payload = makeListMarker(item: item, ordered: ordered, number: number, markerIndent: markerIndent)
                            let emptyBox = TextBlockBox(attributedString: NSAttributedString(string: ""), width: 1, origin: CGPoint(x: columnX + contentIndent, y: y))
                            items.append(.text(emptyBox, separatorY: nil, accentBar: nil, listMarker: payload.marker, checkbox: payload.checkbox))
                        }
                        layoutBlock(child, indent: contentIndent, quoteDepth: quoteDepth, alertKind: alertKind)
                    }
                }
            }
            flushListInlineRun(&inlineRun, item: item, ordered: ordered, number: number, markerIndent: markerIndent, contentIndent: contentIndent, width: w, textColor: textColor, placedMarker: &placedMarker)

            if !placedMarker && y == startY {
                y += 18 * zoom
            }
        }

        mutating func layoutTable(_ table: ASTNode, x: CGFloat, width: CGFloat) {
            let rows = table.children.filter { $0.type == .tableRow }
            guard !rows.isEmpty else { return }
            let cols = max(1, table.colCount > 0 ? table.colCount : (rows.map { $0.children.count }.max() ?? 1))
            let padX: CGFloat = 10 * zoom
            let padY: CGFloat = 7 * zoom

            // Measure intrinsic single-line width per column for proportional sizing
            let minColW = min(width / CGFloat(cols), 56 * zoom)
            var intrinsic = Array(repeating: minColW, count: cols)
            for (rIdx, row) in rows.enumerated() {
                let isHeaderRow = row.isHeader || rIdx == 0
                let cells = row.children.filter { $0.type == .tableCell }
                for cIdx in 0..<min(cols, cells.count) {
                    let cell = cells[cIdx]
                    let font = (isHeaderRow || cell.isHeader) ? boldFont : bodyFont
                    let attr = renderInlines(cell.children, baseFont: font, color: theme.ink, maxImageWidth: width * 0.65)
                    let singleLineW = ceil(attr.size().width) + padX * 2 + 4
                    intrinsic[cIdx] = max(intrinsic[cIdx], min(width * 0.65, singleLineW))
                }
            }

            var colWidths = intrinsic
            let totalIntrinsic = intrinsic.reduce(0, +)
            if totalIntrinsic > 0 {
                if totalIntrinsic <= width {
                    let extra = width - totalIntrinsic
                    for i in 0..<cols {
                        colWidths[i] += extra * (intrinsic[i] / totalIntrinsic)
                    }
                } else {
                    let baseSum = minColW * CGFloat(cols)
                    let avail = max(1, width - baseSum)
                    let excessSum = max(1, intrinsic.map { max(0, $0 - minColW) }.reduce(0, +))
                    for i in 0..<cols {
                        colWidths[i] = minColW + avail * (max(0, intrinsic[i] - minColW) / excessSum)
                    }
                }
            } else {
                colWidths = Array(repeating: width / CGFloat(cols), count: cols)
            }

            let startY = y
            var curY = y
            var rowHeights: [CGFloat] = []
            var cellEntries: [(box: TextBlockBox, isHeader: Bool, bgRect: CGRect)] = []

            for (rIdx, row) in rows.enumerated() {
                let isHeaderRow = row.isHeader || rIdx == 0
                let cells = row.children.filter { $0.type == .tableCell }
                var rowBoxes: [(TextBlockBox, Bool, CGFloat, CGFloat)] = []
                var maxH: CGFloat = 20 * zoom
                var cellX = x

                for cIdx in 0..<cols {
                    let cw = colWidths[cIdx]
                    if cIdx < cells.count {
                        let cell = cells[cIdx]
                        let isHeader = isHeaderRow || cell.isHeader
                        let font = isHeader ? boldFont : bodyFont
                        let color = isHeader ? theme.inkStrong : theme.ink
                        let align: NSTextAlignment = cell.align == 2 ? .center : (cell.align == 3 ? .right : .left)
                        let attr = renderInlines(cell.children, baseFont: font, color: color, alignment: align, maxImageWidth: max(30, cw - padX * 2))
                        let box = TextBlockBox(attributedString: attr, width: max(30, cw - padX * 2), origin: CGPoint(x: cellX + padX, y: curY + padY))
                        maxH = max(maxH, box.frame.height)
                        rowBoxes.append((box, isHeader, cellX, cw))
                        plainParts.append(box.storage.string)
                    }
                    cellX += cw
                }

                let totalRowH = maxH + padY * 2
                rowHeights.append(totalRowH)
                for (box, isHeader, cx, cw) in rowBoxes {
                    let bg = CGRect(x: cx, y: curY, width: cw, height: totalRowH)
                    let idx = items.count
                    searchableBlocks.append((idx, box))
                    cellEntries.append((box, isHeader, bg))
                }
                curY += totalRowH
            }

            let tableFrame = CGRect(x: x, y: startY, width: width, height: curY - startY)
            items.append(.table(frame: tableFrame, colWidths: colWidths, rowHeights: rowHeights, cells: cellEntries))
            y = tableFrame.maxY + 14 * zoom
        }

        func loadLocalImage(urlString: String) -> NSImage? {
            let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            let lower = trimmed.lowercased()
            if lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("data:") {
                return nil
            }
            if let cached = imageCache.storage[trimmed] {
                return cached
            }

            let decoded = trimmed.removingPercentEncoding ?? trimmed
            var candidates: [URL] = []

            if lower.hasPrefix("file://"), let fileURL = URL(string: trimmed) {
                candidates.append(fileURL)
            } else if trimmed.hasPrefix("/") {
                candidates.append(URL(fileURLWithPath: trimmed))
                if decoded != trimmed {
                    candidates.append(URL(fileURLWithPath: decoded))
                }
            } else if let baseDir = baseURL?.deletingLastPathComponent() {
                candidates.append(baseDir.appendingPathComponent(trimmed))
                if decoded != trimmed {
                    candidates.append(baseDir.appendingPathComponent(decoded))
                }
            }

            var loaded: NSImage?
            for url in candidates {
                if let img = NSImage(contentsOf: url), img.size.width > 0, img.size.height > 0 {
                    loaded = img
                    break
                }
            }
            imageCache.storage[trimmed] = loaded
            return loaded
        }

        mutating func layoutImage(_ node: ASTNode, x: CGFloat, width: CGFloat) {
            guard !node.url.isEmpty else { return }
            if let img = loadLocalImage(urlString: node.url) {
                let scale = min(1.0, width / img.size.width)
                let drawSize = CGSize(width: img.size.width * scale, height: img.size.height * scale)
                let frame = CGRect(x: x, y: y, width: drawSize.width, height: drawSize.height)
                items.append(.image(frame: frame, image: img, caption: nil))
                y = frame.maxY + 14 * zoom
            } else {
                let label = "🖼 \(node.plainText.isEmpty ? node.url : node.plainText)"
                let attr = NSAttributedString(string: label, attributes: [.font: bodyFont, .foregroundColor: theme.inkSoft])
                let box = TextBlockBox(attributedString: attr, width: width, origin: CGPoint(x: x, y: y))
                appendTextItem(box)
                y = box.frame.maxY + 12 * zoom
            }
        }

        mutating func layoutProperties(_ node: ASTNode, x: CGFloat, width: CGFloat) {
            guard !node.properties.isEmpty else { return }
            let pad: CGFloat = 12 * zoom
            let startY = y
            var curY = y + pad
            var rows: [(TextBlockBox, TextBlockBox)] = []
            let keyW = min(130 * zoom, width * 0.3)

            for prop in node.properties {
                let kAttr = NSAttributedString(string: prop.key, attributes: [
                    .font: readingFont(size: 12.5 * zoom, weight: .semibold),
                    .foregroundColor: theme.inkSoft
                ])
                let vAttr = NSAttributedString(string: prop.value, attributes: [
                    .font: readingFont(size: 12.5 * zoom, weight: .regular),
                    .foregroundColor: theme.ink
                ])
                let kBox = TextBlockBox(attributedString: kAttr, width: keyW, origin: CGPoint(x: x + pad, y: curY))
                let vBox = TextBlockBox(attributedString: vAttr, width: max(80, width - keyW - pad * 3), origin: CGPoint(x: x + pad * 2 + keyW, y: curY))
                rows.append((kBox, vBox))
                curY += max(kBox.frame.height, vBox.frame.height) + 6 * zoom
            }
            let frame = CGRect(x: x, y: startY, width: width, height: curY - startY + pad - 6 * zoom)
            items.append(.propertiesCard(frame: frame, rows: rows))
            y = frame.maxY + 16 * zoom
        }

        mutating func layoutMermaid(_ raw: String, x: CGFloat, width: CGFloat) {
            let mermaidSrc = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if let mLayout = MermaidRenderer.buildLayout(source: mermaidSrc, scale: zoom) {
                let pad: CGFloat = 14 * zoom
                let availW = max(120, width - pad * 2)
                let fitScale = min(1.0, availW / max(1, mLayout.size.width))
                let drawH = mLayout.size.height * fitScale
                let frame = CGRect(x: x, y: y, width: width, height: drawH + pad * 2)
                items.append(.mermaid(frame: frame, layout: mLayout, fitScale: fitScale, rawSource: mermaidSrc))
                plainParts.append("[Mermaid Diagram]")
                y = frame.maxY + 14 * zoom
            } else {
                let pad: CGFloat = 14 * zoom
                let attr = NSAttributedString(string: mermaidSrc, attributes: [.font: monoFont, .foregroundColor: theme.code])
                let box = TextBlockBox(attributedString: attr, width: max(80, width - pad * 2), origin: CGPoint(x: x + pad, y: y + pad))
                let frame = CGRect(x: x, y: y, width: width, height: box.frame.height + pad * 2)
                items.append(.codeBlock(frame: frame, language: "mermaid", textBox: box))
                y = frame.maxY + 14 * zoom
            }
        }

        mutating func layoutMathDisplay(_ latex: String, x: CGFloat, width: CGFloat) {
            let trimmed = latex.trimmingCharacters(in: .whitespacesAndNewlines)
            let pad: CGFloat = 14 * zoom
            if let mBox = MathRenderer.layout(latex: trimmed, fontSize: 18 * zoom, displayStyle: true) {
                let frame = CGRect(x: x, y: y, width: width, height: mBox.height + pad * 2)
                items.append(.mathDisplay(frame: frame, box: mBox))
                plainParts.append(trimmed)
                y = frame.maxY + 14 * zoom
            } else {
                let attr = NSAttributedString(string: trimmed, attributes: [
                    .font: monoFont,
                    .foregroundColor: theme.inkStrong
                ])
                let box = TextBlockBox(attributedString: attr, width: max(80, width - pad * 2), origin: CGPoint(x: x + pad, y: y + pad))
                let frame = CGRect(x: x, y: y, width: width, height: box.frame.height + pad * 2)
                items.append(.codeBlock(frame: frame, language: "math", textBox: box))
                y = frame.maxY + 14 * zoom
            }
        }

        mutating func appendTextItem(_ box: TextBlockBox, separatorY: CGFloat? = nil) {
            let idx = items.count
            items.append(.text(box, separatorY: separatorY, accentBar: nil, listMarker: nil, checkbox: nil))
            searchableBlocks.append((idx, box))
            plainParts.append(box.storage.string)
        }

        func renderInlines(_ nodes: [ASTNode], baseFont: NSFont, color: NSColor, alignment: NSTextAlignment = .left, maxImageWidth: CGFloat? = nil) -> NSAttributedString {
            let result = NSMutableAttributedString()
            let para = NSMutableParagraphStyle()
            para.lineSpacing = 4.5 * zoom
            para.alignment = alignment
            let baseAttrs: [NSAttributedString.Key: Any] = [
                .font: baseFont,
                .foregroundColor: color,
                .paragraphStyle: para
            ]
            let imgMaxW = maxImageWidth ?? columnWidth
            for child in nodes {
                appendInline(child, to: result, attrs: baseAttrs, baseFont: baseFont, maxImageWidth: imgMaxW)
            }
            return result
        }

        func appendInline(_ node: ASTNode, to out: NSMutableAttributedString, attrs: [NSAttributedString.Key: Any], baseFont: NSFont, maxImageWidth: CGFloat) {
            let currentFont = (attrs[.font] as? NSFont) ?? baseFont
            switch node.type {
            case .text:
                out.append(NSAttributedString(string: node.text, attributes: attrs))
            case .softBreak:
                out.append(NSAttributedString(string: " ", attributes: attrs))
            case .hardBreak:
                out.append(NSAttributedString(string: "\n", attributes: attrs))
            case .code:
                let codeText = node.resolvedText
                var a = attrs
                a[.font] = NSFont.monospacedSystemFont(ofSize: max(11, currentFont.pointSize * 0.88), weight: .regular)
                a[.foregroundColor] = theme.code
                a[.backgroundColor] = theme.surface
                out.append(NSAttributedString(string: " \(codeText) ", attributes: a))
            case .mathInline, .mathDisplay:
                let mathText = node.resolvedText
                let color = (attrs[.foregroundColor] as? NSColor) ?? theme.ink
                if let (img, descent) = MathRenderer.renderInlineImage(latex: mathText, fontSize: currentFont.pointSize * 1.05, color: color) {
                    let att = NSTextAttachment()
                    att.image = img
                    att.bounds = CGRect(x: 0, y: -descent, width: img.size.width, height: img.size.height)
                    out.append(NSAttributedString(attachment: att))
                } else {
                    var a = attrs
                    a[.font] = NSFont.monospacedSystemFont(ofSize: max(11, currentFont.pointSize * 0.9), weight: .regular)
                    a[.foregroundColor] = theme.accent
                    out.append(NSAttributedString(string: mathText, attributes: a))
                }
            case .image:
                if let img = loadLocalImage(urlString: node.url) {
                    let availW = max(24, maxImageWidth)
                    let scale = min(1.0, availW / img.size.width)
                    let drawSize = CGSize(width: floor(img.size.width * scale), height: floor(img.size.height * scale))
                    let att = NSTextAttachment()
                    att.attachmentCell = ScaledImageAttachmentCell(image: img, size: drawSize)
                    let attStr = NSMutableAttributedString(attachment: att)
                    var imgAttrs = attrs
                    imgAttrs.removeValue(forKey: .underlineStyle)
                    imgAttrs.removeValue(forKey: .strikethroughStyle)
                    imgAttrs.removeValue(forKey: .backgroundColor)
                    attStr.addAttributes(imgAttrs, range: NSRange(location: 0, length: attStr.length))
                    out.append(attStr)
                } else {
                    var a = attrs
                    a[.foregroundColor] = theme.inkSoft
                    let label = "🖼 \(node.plainText.isEmpty ? node.url : node.plainText)"
                    out.append(NSAttributedString(string: label, attributes: a))
                }
            case .strong:
                var a = attrs
                let converted = NSFontManager.shared.convert(currentFont, toHaveTrait: .boldFontMask)
                if converted == currentFont {
                    a[.font] = readingFont(size: currentFont.pointSize, weight: .semibold)
                } else {
                    a[.font] = converted
                }
                for c in node.children { appendInline(c, to: out, attrs: a, baseFont: baseFont, maxImageWidth: maxImageWidth) }
            case .emphasis:
                var a = attrs
                a[.font] = NSFontManager.shared.convert(currentFont, toHaveTrait: .italicFontMask)
                for c in node.children { appendInline(c, to: out, attrs: a, baseFont: baseFont, maxImageWidth: maxImageWidth) }
            case .strikethrough:
                var a = attrs
                a[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                for c in node.children { appendInline(c, to: out, attrs: a, baseFont: baseFont, maxImageWidth: maxImageWidth) }
            case .underline:
                var a = attrs
                a[.underlineStyle] = NSUnderlineStyle.single.rawValue
                for c in node.children { appendInline(c, to: out, attrs: a, baseFont: baseFont, maxImageWidth: maxImageWidth) }
            case .highlight:
                var a = attrs
                a[.backgroundColor] = theme.highlightBackground
                for c in node.children { appendInline(c, to: out, attrs: a, baseFont: baseFont, maxImageWidth: maxImageWidth) }
            case .superscript:
                var a = attrs
                a[.font] = readingFont(size: currentFont.pointSize * 0.72)
                a[.baselineOffset] = currentFont.pointSize * 0.35
                for c in node.children { appendInline(c, to: out, attrs: a, baseFont: baseFont, maxImageWidth: maxImageWidth) }
            case .subscript:
                var a = attrs
                a[.font] = readingFont(size: currentFont.pointSize * 0.72)
                a[.baselineOffset] = -currentFont.pointSize * 0.2
                for c in node.children { appendInline(c, to: out, attrs: a, baseFont: baseFont, maxImageWidth: maxImageWidth) }
            case .link:
                var a = attrs
                a[.foregroundColor] = theme.link
                a[.underlineStyle] = NSUnderlineStyle.single.rawValue
                a[.underlineColor] = theme.link.withAlphaComponent(0.45)
                a[.tintaLinkURL] = node.url
                for c in node.children { appendInline(c, to: out, attrs: a, baseFont: baseFont, maxImageWidth: maxImageWidth) }
            case .footnoteReference:
                var a = attrs
                a[.font] = readingFont(size: currentFont.pointSize * 0.75, weight: .semibold)
                a[.foregroundColor] = theme.link
                a[.baselineOffset] = currentFont.pointSize * 0.3
                out.append(NSAttributedString(string: "[\(node.text)]", attributes: a))
            default:
                if node.children.isEmpty && !node.text.isEmpty {
                    out.append(NSAttributedString(string: node.text, attributes: attrs))
                } else {
                    for c in node.children { appendInline(c, to: out, attrs: attrs, baseFont: baseFont, maxImageWidth: maxImageWidth) }
                }
            }
        }

        func highlightCode(_ code: String, language: String) -> NSAttributedString {
            let para = NSMutableParagraphStyle()
            para.lineSpacing = 3.5 * zoom
            let attr = NSMutableAttributedString(string: code, attributes: [
                .font: monoFont,
                .foregroundColor: theme.code,
                .paragraphStyle: para
            ])
            let ns = code as NSString
            let full = NSRange(location: 0, length: ns.length)

            let rules: [(String, NSColor)] = [
                (#"\b(func|fn|def|class|struct|enum|protocol|let|var|const|if|else|for|while|return|import|export|from|public|private|static|async|await|try|catch|switch|case|break|continue|true|false|nil|null|None)\b"#, theme.tokenKeyword),
                (#""[^"\n]*"|'[^'\n]*'"#, theme.tokenString),
                (#"//[^\n]*|#[^\n]*"#, theme.tokenComment),
                (#"\b\d+(\.\d+)?\b"#, theme.tokenNumber)
            ]
            for (pattern, color) in rules {
                if let rx = try? NSRegularExpression(pattern: pattern) {
                    for m in rx.matches(in: code, range: full) {
                        attr.addAttribute(.foregroundColor, value: color, range: m.range)
                    }
                }
            }
            return attr
        }

        func alertStyle(_ kind: Int) -> (String, NSColor) {
            switch kind {
            case 1: return ("NOTE", NSColor(hex: 0x0969da))
            case 2: return ("TIP", NSColor(hex: 0x1a7f37))
            case 3: return ("IMPORTANT", NSColor(hex: 0x8250df))
            case 4: return ("WARNING", NSColor(hex: 0x9a6700))
            case 5: return ("CAUTION", NSColor(hex: 0xcf222e))
            default: return ("NOTE", theme.accent)
            }
        }
    }
}
