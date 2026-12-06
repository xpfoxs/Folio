import AppKit
import CoreGraphics
import CoreText

struct BoxDiagramLayout {
    let lines: [String]
    let maxCols: Int
    let cellW: CGFloat
    let cellH: CGFloat
    let fitScale: CGFloat
    let fontSize: CGFloat

    var size: CGSize {
        CGSize(
            width: CGFloat(maxCols) * cellW * fitScale,
            height: CGFloat(lines.count) * cellH * fitScale
        )
    }
}

enum BoxDiagramRenderer {
    static func containsBoxDrawing(_ text: String) -> Bool {
        var count = 0
        for scalar in text.unicodeScalars {
            if scalar.value >= 0x2500 && scalar.value <= 0x257F {
                count += 1
                if count >= 2 { return true }
            }
        }
        return false
    }

    static func cellWidth(for ch: Character) -> Int {
        guard let scalar = ch.unicodeScalars.first else { return 1 }
        let v = scalar.value
        if v < 0x1100 { return 1 }
        if (v >= 0x2500 && v <= 0x25A0) || v == 0x25B2 || v == 0x25BC || v == 0x25C0 || v == 0x25B6 {
            return 1
        }
        if (v >= 0x1100 && v <= 0x115F) ||
           (v >= 0x2E80 && v <= 0x303E) ||
           (v >= 0x3041 && v <= 0x33FF) ||
           (v >= 0x3400 && v <= 0x4DBF) ||
           (v >= 0x4E00 && v <= 0x9FFF) ||
           (v >= 0xAC00 && v <= 0xD7A3) ||
           (v >= 0xF900 && v <= 0xFAFF) ||
           (v >= 0xFE10 && v <= 0xFE6F) ||
           (v >= 0xFF01 && v <= 0xFF60) ||
           (v >= 0xFFE0 && v <= 0xFFE6) ||
           (v >= 0x20000 && v <= 0x2FFFD) {
            return 2
        }
        return 1
    }

    static func buildLayout(source: String, availWidth: CGFloat, zoom: CGFloat) -> BoxDiagramLayout {
        var rawLines = source.components(separatedBy: .newlines)
        while let last = rawLines.last, last.trimmingCharacters(in: .whitespaces).isEmpty {
            rawLines.removeLast()
        }
        if rawLines.isEmpty { rawLines = [""] }

        rawLines = normalizeBoxRightBorders(rawLines)

        var maxCols = 1
        for line in rawLines {
            var cols = 0
            for ch in line {
                cols += cellWidth(for: ch)
            }
            maxCols = max(maxCols, cols)
        }

        let cellW: CGFloat = 8.0 * zoom
        let cellH: CGFloat = ceil(16.5 * zoom)
        let naturalW = CGFloat(maxCols) * cellW
        let fitScale = min(1.0, max(0.35, availWidth / max(1, naturalW)))

        return BoxDiagramLayout(
            lines: rawLines,
            maxCols: maxCols,
            cellW: cellW,
            cellH: cellH,
            fitScale: fitScale,
            fontSize: 13.0 * zoom
        )
    }

    /// Aligns closing `┐`, `│`, `┘` of hand-drawn boxes so slight CJK spacing drift in raw Markdown still renders as closed rectangles.
    private static func normalizeBoxRightBorders(_ lines: [String]) -> [String] {
        struct BoxSpan {
            let startRow: Int
            let endRow: Int
            let leftCol: Int
            let targetRightCol: Int
        }

        func colPositions(in line: String) -> [(char: Character, col: Int, strIdx: String.Index)] {
            var res: [(Character, Int, String.Index)] = []
            var c = 0
            for idx in line.indices {
                let ch = line[idx]
                res.append((ch, c, idx))
                c += cellWidth(for: ch)
            }
            return res
        }

        let parsed = lines.map { colPositions(in: $0) }
        var spans: [BoxSpan] = []

        var r = 0
        while r < parsed.count {
            if let open = parsed[r].first(where: { $0.char == "┌" || $0.char == "╭" }),
               let closeTop = parsed[r].last(where: { $0.char == "┐" || $0.char == "╮" }),
               closeTop.col > open.col {
                let leftCol = open.col
                var maxR = closeTop.col
                var endR = -1
                var k = r + 1
                while k < parsed.count {
                    let rowItems = parsed[k]
                    if let endBot = rowItems.last(where: { $0.char == "┘" || $0.char == "╯" }),
                       rowItems.contains(where: { ($0.char == "└" || $0.char == "╰") && abs($0.col - leftCol) <= 3 }) {
                        maxR = max(maxR, endBot.col)
                        endR = k
                        break
                    }
                    if let leftBar = rowItems.first(where: { ($0.char == "│" || $0.char == "├") && abs($0.col - leftCol) <= 3 }),
                       let rightBar = rowItems.last(where: { $0.char == "│" || $0.char == "┤" }),
                       rightBar.col > leftBar.col {
                        maxR = max(maxR, rightBar.col)
                        k += 1
                        continue
                    }
                    break
                }
                if endR > r {
                    spans.append(BoxSpan(startRow: r, endRow: endR, leftCol: leftCol, targetRightCol: maxR))
                    r = endR + 1
                    continue
                }
            }
            r += 1
        }

        guard !spans.isEmpty else { return lines }
        var out = lines
        for span in spans {
            for row in span.startRow...span.endRow {
                let items = colPositions(in: out[row])
                guard let lastItem = items.last,
                      ["┐", "╮", "│", "┤", "┘", "╯"].contains(lastItem.char),
                      lastItem.col < span.targetRightCol else { continue }
                let diff = span.targetRightCol - lastItem.col
                let padChar: Character = (row == span.startRow || row == span.endRow) ? "─" : " "
                let prefix = String(out[row][..<lastItem.strIdx])
                let suffix = String(out[row][lastItem.strIdx...])
                out[row] = prefix + String(repeating: padChar, count: diff) + suffix
            }
        }
        return out
    }

    static func draw(_ layout: BoxDiagramLayout, in cg: CGContext, origin: CGPoint, theme: TintaTheme) {
        cg.saveGState()
        cg.translateBy(x: origin.x, y: origin.y)
        cg.scaleBy(x: layout.fitScale, y: layout.fitScale)

        let font = NSFont.monospacedSystemFont(ofSize: layout.fontSize, weight: .regular)
        let strokeColor = theme.inkSoft.cgColor
        let textColor = theme.code
        let cw = layout.cellW
        let ch = layout.cellH
        let lineW: CGFloat = 1.25

        for (rowIdx, line) in layout.lines.enumerated() {
            let y = CGFloat(rowIdx) * ch
            var col = 0
            for char in line {
                let span = cellWidth(for: char)
                let x = CGFloat(col) * cw
                let slotW = CGFloat(span) * cw
                let rect = CGRect(x: x, y: y, width: slotW, height: ch)

                if drawBoxGlyphIfKnown(char, in: rect, color: strokeColor, lineWidth: lineW, cg: cg) {
                    // Drawn as continuous vector stroke
                } else if char != " " && char != "\t" {
                    drawChar(String(char), in: rect, font: font, color: textColor, cg: cg)
                }
                col += span
            }
        }

        cg.restoreGState()
    }

    private static func drawChar(_ s: String, in rect: CGRect, font: NSFont, color: NSColor, cg: CGContext) {
        let attr = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color])
        let ctLine = CTLineCreateWithAttributedString(attr)
        let w = CGFloat(CTLineGetTypographicBounds(ctLine, nil, nil, nil))
        let baselineY = rect.minY + (rect.height - (font.ascender - font.descender)) * 0.5 + font.ascender
        let drawX = rect.midX - w * 0.5

        cg.saveGState()
        cg.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        cg.textPosition = CGPoint(x: drawX, y: baselineY)
        CTLineDraw(ctLine, cg)
        cg.restoreGState()
    }

    private static func drawBoxGlyphIfKnown(_ ch: Character, in r: CGRect, color: CGColor, lineWidth: CGFloat, cg: CGContext) -> Bool {
        let mx = r.midX
        let my = r.midY

        func stroke(_ segs: [(CGPoint, CGPoint)]) {
            cg.setStrokeColor(color)
            cg.setLineWidth(lineWidth)
            cg.setLineCap(.square)
            for (a, b) in segs {
                cg.move(to: a)
                cg.addLine(to: b)
            }
            cg.strokePath()
        }

        let left = CGPoint(x: r.minX, y: my)
        let right = CGPoint(x: r.maxX, y: my)
        let top = CGPoint(x: mx, y: r.minY)
        let bottom = CGPoint(x: mx, y: r.maxY)
        let center = CGPoint(x: mx, y: my)

        switch ch {
        case "─", "━":
            stroke([(left, right)])
            return true
        case "│", "┃":
            stroke([(top, bottom)])
            return true
        case "┌", "┏", "╭":
            stroke([(center, right), (center, bottom)])
            return true
        case "┐", "┓", "╮":
            stroke([(left, center), (center, bottom)])
            return true
        case "└", "┗", "╰":
            stroke([(top, center), (center, right)])
            return true
        case "┘", "┛", "╯":
            stroke([(top, center), (left, center)])
            return true
        case "├", "┣":
            stroke([(top, bottom), (center, right)])
            return true
        case "┤", "┫":
            stroke([(top, bottom), (left, center)])
            return true
        case "┬", "┳":
            stroke([(left, right), (center, bottom)])
            return true
        case "┴", "┻":
            stroke([(left, right), (top, center)])
            return true
        case "┼", "╋":
            stroke([(left, right), (top, bottom)])
            return true
        case "▶", "▸":
            cg.setFillColor(color)
            cg.move(to: CGPoint(x: r.minX + 1, y: my - 3.8))
            cg.addLine(to: CGPoint(x: r.maxX - 0.5, y: my))
            cg.addLine(to: CGPoint(x: r.minX + 1, y: my + 3.8))
            cg.closePath()
            cg.fillPath()
            return true
        case "◀", "◂":
            cg.setFillColor(color)
            cg.move(to: CGPoint(x: r.maxX - 1, y: my - 3.8))
            cg.addLine(to: CGPoint(x: r.minX + 0.5, y: my))
            cg.addLine(to: CGPoint(x: r.maxX - 1, y: my + 3.8))
            cg.closePath()
            cg.fillPath()
            return true
        case "▼", "▾":
            cg.setFillColor(color)
            cg.move(to: CGPoint(x: mx - 3.6, y: my - 3))
            cg.addLine(to: CGPoint(x: mx + 3.6, y: my - 3))
            cg.addLine(to: CGPoint(x: mx, y: my + 4))
            cg.closePath()
            cg.fillPath()
            return true
        case "▲", "▴":
            cg.setFillColor(color)
            cg.move(to: CGPoint(x: mx - 3.6, y: my + 3))
            cg.addLine(to: CGPoint(x: mx + 3.6, y: my + 3))
            cg.addLine(to: CGPoint(x: mx, y: my - 4))
            cg.closePath()
            cg.fillPath()
            return true
        default:
            return false
        }
    }
}
