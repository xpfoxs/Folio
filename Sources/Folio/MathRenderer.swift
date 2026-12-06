import AppKit
import CoreGraphics
import CoreText
import CTintaCore

final class MathBox {
    let width: CGFloat
    let ascent: CGFloat
    let descent: CGFloat
    var height: CGFloat { ascent + descent }

    fileprivate let drawBlock: (CGContext, CGPoint, NSColor) -> Void

    init(width: CGFloat, ascent: CGFloat, descent: CGFloat, drawBlock: @escaping (CGContext, CGPoint, NSColor) -> Void) {
        self.width = width
        self.ascent = ascent
        self.descent = descent
        self.drawBlock = drawBlock
    }

    func draw(in cg: CGContext, at baselineOrigin: CGPoint, color: NSColor) {
        drawBlock(cg, baselineOrigin, color)
    }
}

enum MathRenderer {
    static func layout(latex: String, fontSize: CGFloat, displayStyle: Bool) -> MathBox? {
        let utf8 = Array(latex.utf8)
        let doc: OpaquePointer? = utf8.withUnsafeBytes { buf in
            let ptr = buf.baseAddress?.assumingMemoryBound(to: CChar.self)
            return tinta_math_parse(ptr, utf8.count)
        }
        guard let doc else { return nil }
        defer { tinta_math_free(doc) }
        guard let root = tinta_math_root(doc) else { return nil }
        return buildBox(node: root, fontSize: fontSize, displayStyle: displayStyle)
    }

    static func renderInlineImage(latex: String, fontSize: CGFloat, color: NSColor) -> (NSImage, CGFloat)? {
        guard let box = layout(latex: latex, fontSize: fontSize, displayStyle: false) else { return nil }
        let padX: CGFloat = 2
        let padY: CGFloat = 2
        let w = max(4, ceil(box.width + padX * 2))
        let h = max(8, ceil(box.height + padY * 2))

        let img = NSImage(size: NSSize(width: w, height: h), flipped: true) { _ in
            guard let cg = NSGraphicsContext.current?.cgContext else { return false }
            box.draw(in: cg, at: CGPoint(x: padX, y: padY + box.ascent), color: color)
            return true
        }
        return (img, box.descent + padY)
    }

    private static func mathFont(size: CGFloat, italic: Bool, bold: Bool) -> NSFont {
        let baseName = "Times New Roman"
        var traits: NSFontTraitMask = []
        if italic { traits.insert(.italicFontMask) }
        if bold { traits.insert(.boldFontMask) }
        if let f = NSFont(name: baseName, size: size) {
            let converted = NSFontManager.shared.convert(f, toHaveTrait: traits)
            return converted
        }
        var sys = NSFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
        if italic {
            sys = NSFontManager.shared.convert(sys, toHaveTrait: .italicFontMask)
        }
        return sys
    }

    private static func buildBox(node: OpaquePointer, fontSize: CGFloat, displayStyle: Bool) -> MathBox {
        let kind = tinta_math_node_kind(node)

        switch kind {
        case TINTA_MATH_ROW:
            let count = tinta_math_node_kid_count(node)
            var items: [(box: MathBox, x: CGFloat)] = []
            var curX: CGFloat = 0
            var maxAsc: CGFloat = fontSize * 0.7
            var maxDesc: CGFloat = fontSize * 0.25
            for i in 0..<count {
                guard let kid = tinta_math_node_kid_at(node, i) else { continue }
                let b = buildBox(node: kid, fontSize: fontSize, displayStyle: displayStyle)
                items.append((b, curX))
                curX += b.width + (i + 1 < count ? fontSize * 0.08 : 0)
                maxAsc = max(maxAsc, b.ascent)
                maxDesc = max(maxDesc, b.descent)
            }
            return MathBox(width: curX, ascent: maxAsc, descent: maxDesc) { cg, origin, color in
                for (b, dx) in items {
                    b.draw(in: cg, at: CGPoint(x: origin.x + dx, y: origin.y), color: color)
                }
            }

        case TINTA_MATH_SYM:
            let text = tinta_math_node_text(node).map { String(cString: $0) } ?? ""
            let roman = tinta_math_node_roman(node)
            let bold = tinta_math_node_bold(node)
            let largeOp = tinta_math_node_large_op(node)
            let sz = largeOp ? fontSize * (displayStyle ? 1.55 : 1.18) : fontSize
            let isAsciiLetter = text.count == 1 && text.first!.isLetter && text.first!.isASCII
            let italic = !roman && !bold && !largeOp && isAsciiLetter
            let font = mathFont(size: sz, italic: italic, bold: bold)

            let attr = NSAttributedString(string: text, attributes: [.font: font])
            let ctLine = CTLineCreateWithAttributedString(attr)
            var asc: CGFloat = 0, desc: CGFloat = 0, lead: CGFloat = 0
            let w = CGFloat(CTLineGetTypographicBounds(ctLine, &asc, &desc, &lead))
            let yShift: CGFloat = largeOp ? (asc - desc) * 0.16 : 0

            return MathBox(width: max(2, w), ascent: asc - yShift, descent: desc + yShift) { cg, origin, color in
                cg.saveGState()
                cg.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
                let colored = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
                let line = CTLineCreateWithAttributedString(colored)
                cg.textPosition = CGPoint(x: origin.x, y: origin.y + yShift)
                CTLineDraw(line, cg)
                cg.restoreGState()
            }

        case TINTA_MATH_FRAC:
            let numNode = tinta_math_node_kid_at(node, 0)
            let denNode = tinta_math_node_kid_at(node, 1)
            let childSize = displayStyle ? fontSize * 0.85 : fontSize * 0.72
            let numBox = numNode.map { buildBox(node: $0, fontSize: childSize, displayStyle: false) }
                ?? MathBox(width: 4, ascent: 6, descent: 2) { _, _, _ in }
            let denBox = denNode.map { buildBox(node: $0, fontSize: childSize, displayStyle: false) }
                ?? MathBox(width: 4, ascent: 6, descent: 2) { _, _, _ in }
            let noBar = tinta_math_node_no_bar(node)
            let w = max(numBox.width, denBox.width) + fontSize * 0.25
            let axisY = fontSize * 0.28
            let gap: CGFloat = fontSize * 0.16
            let asc = axisY + gap + numBox.height
            let desc = max(0, denBox.height + gap - axisY)

            return MathBox(width: w, ascent: asc, descent: desc) { cg, origin, color in
                let numX = origin.x + (w - numBox.width) * 0.5
                let numBaseY = origin.y - axisY - gap - numBox.descent
                numBox.draw(in: cg, at: CGPoint(x: numX, y: numBaseY), color: color)

                if !noBar {
                    cg.setFillColor(color.cgColor)
                    cg.fill(CGRect(x: origin.x + 1, y: origin.y - axisY, width: w - 2, height: max(0.8, fontSize * 0.055)))
                }

                let denX = origin.x + (w - denBox.width) * 0.5
                let denBaseY = origin.y - axisY + gap + denBox.ascent
                denBox.draw(in: cg, at: CGPoint(x: denX, y: denBaseY), color: color)
            }

        case TINTA_MATH_SCRIPT:
            let baseNode = tinta_math_node_kid_at(node, 0)
            let subNode = tinta_math_node_kid_at(node, 1)
            let supNode = tinta_math_node_kid_at(node, 2)
            let baseBox = baseNode.map { buildBox(node: $0, fontSize: fontSize, displayStyle: displayStyle) }
                ?? MathBox(width: 4, ascent: fontSize * 0.7, descent: fontSize * 0.2) { _, _, _ in }
            let scriptSize = max(9, fontSize * 0.68)
            let subBox = subNode.map { buildBox(node: $0, fontSize: scriptSize, displayStyle: false) }
            let supBox = supNode.map { buildBox(node: $0, fontSize: scriptSize, displayStyle: false) }

            let isLimitOp = baseNode.map { tinta_math_node_limit_op($0) } ?? false
            if isLimitOp && displayStyle {
                let w = max(baseBox.width, max(subBox?.width ?? 0, supBox?.width ?? 0))
                let gap: CGFloat = fontSize * 0.14
                let asc = baseBox.ascent + (supBox.map { $0.height + gap } ?? 0)
                let desc = baseBox.descent + (subBox.map { $0.height + gap } ?? 0)
                return MathBox(width: w, ascent: asc, descent: desc) { cg, origin, color in
                    baseBox.draw(in: cg, at: CGPoint(x: origin.x + (w - baseBox.width) * 0.5, y: origin.y), color: color)
                    if let sup = supBox {
                        let y = origin.y - baseBox.ascent - gap - sup.descent
                        sup.draw(in: cg, at: CGPoint(x: origin.x + (w - sup.width) * 0.5, y: y), color: color)
                    }
                    if let sub = subBox {
                        let y = origin.y + baseBox.descent + gap + sub.ascent
                        sub.draw(in: cg, at: CGPoint(x: origin.x + (w - sub.width) * 0.5, y: y), color: color)
                    }
                }
            } else {
                let extraW = max(subBox?.width ?? 0, supBox?.width ?? 0)
                let supShift = baseBox.ascent * 0.58
                let subShift = max(baseBox.descent * 0.65, fontSize * 0.22)
                let asc = max(baseBox.ascent, supBox.map { supShift + $0.ascent } ?? 0)
                let desc = max(baseBox.descent, subBox.map { subShift + $0.descent } ?? 0)
                return MathBox(width: baseBox.width + extraW + 1, ascent: asc, descent: desc) { cg, origin, color in
                    baseBox.draw(in: cg, at: origin, color: color)
                    let sx = origin.x + baseBox.width + 1
                    if let sup = supBox {
                        sup.draw(in: cg, at: CGPoint(x: sx, y: origin.y - supShift), color: color)
                    }
                    if let sub = subBox {
                        sub.draw(in: cg, at: CGPoint(x: sx, y: origin.y + subShift), color: color)
                    }
                }
            }

        case TINTA_MATH_DECO:
            let decoKind = tinta_math_node_deco_kind(node)
            let kid = tinta_math_node_kid_at(node, 0).map { buildBox(node: $0, fontSize: fontSize, displayStyle: displayStyle) }
                ?? MathBox(width: 8, ascent: fontSize * 0.7, descent: fontSize * 0.2) { _, _, _ in }

            if decoKind == 3 {
                // \sqrt
                let radW = fontSize * 0.55
                let padTop = fontSize * 0.22
                let w = radW + kid.width + 3
                let asc = kid.ascent + padTop
                return MathBox(width: w, ascent: asc, descent: kid.descent) { cg, origin, color in
                    let topY = origin.y - kid.ascent - padTop * 0.65
                    let botY = origin.y + kid.descent * 0.85
                    let midY = origin.y - kid.ascent * 0.1
                    cg.setStrokeColor(color.cgColor)
                    cg.setLineWidth(max(1.0, fontSize * 0.065))
                    cg.setLineJoin(.miter)
                    cg.move(to: CGPoint(x: origin.x + 1, y: midY))
                    cg.addLine(to: CGPoint(x: origin.x + radW * 0.42, y: botY))
                    cg.addLine(to: CGPoint(x: origin.x + radW, y: topY))
                    cg.addLine(to: CGPoint(x: origin.x + w - 1, y: topY))
                    cg.strokePath()
                    kid.draw(in: cg, at: CGPoint(x: origin.x + radW + 1, y: origin.y), color: color)
                }
            } else {
                // overline / vec / hat
                let extraTop = fontSize * 0.25
                return MathBox(width: kid.width, ascent: kid.ascent + extraTop, descent: kid.descent) { cg, origin, color in
                    kid.draw(in: cg, at: origin, color: color)
                    let barY = origin.y - kid.ascent - extraTop * 0.45
                    cg.setStrokeColor(color.cgColor)
                    cg.setLineWidth(max(0.9, fontSize * 0.055))
                    if decoKind == 4 {
                        // hat
                        cg.move(to: CGPoint(x: origin.x + 1, y: barY + 3))
                        cg.addLine(to: CGPoint(x: origin.x + kid.width * 0.5, y: barY - 2))
                        cg.addLine(to: CGPoint(x: origin.x + kid.width - 1, y: barY + 3))
                        cg.strokePath()
                    } else {
                        cg.move(to: CGPoint(x: origin.x + 1, y: barY))
                        cg.addLine(to: CGPoint(x: origin.x + kid.width - 1, y: barY))
                        cg.strokePath()
                    }
                }
            }

        case TINTA_MATH_DELIM:
            let inner = tinta_math_node_kid_at(node, 0).map { buildBox(node: $0, fontSize: fontSize, displayStyle: displayStyle) }
                ?? MathBox(width: 4, ascent: fontSize * 0.7, descent: fontSize * 0.2) { _, _, _ in }
            let openScalar = UnicodeScalar(tinta_math_node_open_delim(node))
            let closeScalar = UnicodeScalar(tinta_math_node_close_delim(node))
            let openStr = openScalar.map { $0.value > 0 ? String($0) : "" } ?? ""
            let closeStr = closeScalar.map { $0.value > 0 ? String($0) : "" } ?? ""
            let delimSize = max(fontSize, inner.height * 0.92)
            let dFont = mathFont(size: delimSize, italic: false, bold: false)

            func measureDelim(_ s: String) -> CGFloat {
                guard !s.isEmpty else { return 0 }
                let attr = NSAttributedString(string: s, attributes: [.font: dFont])
                return CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(attr), nil, nil, nil))
            }
            let openW = measureDelim(openStr)
            let closeW = measureDelim(closeStr)
            let w = openW + inner.width + closeW

            return MathBox(width: w, ascent: inner.ascent + 2, descent: inner.descent + 2) { cg, origin, color in
                let midY = origin.y - (inner.ascent - inner.descent) * 0.5
                let delimBaseY = midY + (dFont.ascender + dFont.descender) * 0.5
                cg.saveGState()
                cg.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
                if !openStr.isEmpty {
                    let l = CTLineCreateWithAttributedString(NSAttributedString(string: openStr, attributes: [.font: dFont, .foregroundColor: color]))
                    cg.textPosition = CGPoint(x: origin.x, y: delimBaseY)
                    CTLineDraw(l, cg)
                }
                if !closeStr.isEmpty {
                    let l = CTLineCreateWithAttributedString(NSAttributedString(string: closeStr, attributes: [.font: dFont, .foregroundColor: color]))
                    cg.textPosition = CGPoint(x: origin.x + openW + inner.width, y: delimBaseY)
                    CTLineDraw(l, cg)
                }
                cg.restoreGState()
                inner.draw(in: cg, at: CGPoint(x: origin.x + openW, y: origin.y), color: color)
            }

        case TINTA_MATH_GRID:
            let rowCount = tinta_math_node_grid_row_count(node)
            var grid: [[MathBox]] = []
            var maxCols = 0
            for r in 0..<rowCount {
                let colCount = tinta_math_node_grid_col_count(node, r)
                maxCols = max(maxCols, colCount)
                var rowBoxes: [MathBox] = []
                for c in 0..<colCount {
                    if let cell = tinta_math_node_grid_cell(node, r, c) {
                        rowBoxes.append(buildBox(node: cell, fontSize: fontSize * 0.92, displayStyle: false))
                    }
                }
                grid.append(rowBoxes)
            }
            var colWidths = Array(repeating: CGFloat(0), count: maxCols)
            var rowAscents = Array(repeating: CGFloat(0), count: rowCount)
            var rowDescents = Array(repeating: CGFloat(0), count: rowCount)
            for r in 0..<rowCount {
                for c in 0..<grid[r].count {
                    colWidths[c] = max(colWidths[c], grid[r][c].width)
                    rowAscents[r] = max(rowAscents[r], grid[r][c].ascent)
                    rowDescents[r] = max(rowDescents[r], grid[r][c].descent)
                }
            }
            let colGap = fontSize * 0.7
            let rowGap = fontSize * 0.35
            let totalW = colWidths.reduce(0, +) + CGFloat(max(0, maxCols - 1)) * colGap
            let totalH = zip(rowAscents, rowDescents).map(+).reduce(0, +) + CGFloat(max(0, rowCount - 1)) * rowGap
            let asc = totalH * 0.5 + fontSize * 0.28
            let desc = totalH - asc

            return MathBox(width: max(8, totalW), ascent: asc, descent: desc) { cg, origin, color in
                var curY = origin.y - asc
                for r in 0..<rowCount {
                    let baseY = curY + rowAscents[r]
                    var curX = origin.x
                    for c in 0..<grid[r].count {
                        let b = grid[r][c]
                        b.draw(in: cg, at: CGPoint(x: curX + (colWidths[c] - b.width) * 0.5, y: baseY), color: color)
                        curX += colWidths[c] + colGap
                    }
                    curY += rowAscents[r] + rowDescents[r] + rowGap
                }
            }

        case TINTA_MATH_SPACE:
            let em = CGFloat(tinta_math_node_space(node))
            return MathBox(width: max(0, em * fontSize), ascent: fontSize * 0.5, descent: 0) { _, _, _ in }

        default:
            let count = tinta_math_node_kid_count(node)
            if count > 0, let first = tinta_math_node_kid_at(node, 0) {
                return buildBox(node: first, fontSize: fontSize, displayStyle: displayStyle)
            }
            return MathBox(width: 4, ascent: fontSize * 0.6, descent: fontSize * 0.2) { _, _, _ in }
        }
    }
}
