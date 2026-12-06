import AppKit
import CoreText
import CoreGraphics
import CTintaCore

struct MermaidNodeDraw {
    let rect: CGRect
    let label: String
    let shape: TintaMermaidShape
    let fillHex: UInt32?
    let strokeHex: UInt32?
}

struct MermaidGroupDraw {
    let rect: CGRect
    let label: String
}

struct MermaidEdgeDraw {
    let points: [CGPoint]
    let directed: Bool
    let dashed: Bool
    let label: String?
    let labelRect: CGRect?
}

struct MermaidDiagramLayout {
    let size: CGSize
    let nodes: [MermaidNodeDraw]
    let groups: [MermaidGroupDraw]
    let edges: [MermaidEdgeDraw]
}

enum MermaidRenderer {
    private final class MeasureContext {
        let nodeFont: NSFont
        let edgeFont: NSFont
        init(scale: CGFloat) {
            nodeFont = NSFont.systemFont(ofSize: 13.0 * scale, weight: .medium)
            edgeFont = NSFont.systemFont(ofSize: 11.5 * scale, weight: .regular)
        }
    }

    static func buildLayout(source: String, scale: CGFloat = 1.0) -> MermaidDiagramLayout? {
        let ctx = MeasureContext(scale: scale)
        let ctxPtr = Unmanaged.passUnretained(ctx).toOpaque()

        let callback: TintaMeasureCallback = { textPtr, isEdgeLabel, outW, outH, userCtx in
            guard let userCtx, let outW, let outH else { return }
            let mc = Unmanaged<MeasureContext>.fromOpaque(userCtx).takeUnretainedValue()
            let text = textPtr.map { String(cString: $0) } ?? ""
            let font = isEdgeLabel ? mc.edgeFont : mc.nodeFont
            let lines = text.replacingOccurrences(of: "<br/>", with: "\n")
                .replacingOccurrences(of: "<br>", with: "\n")
                .components(separatedBy: .newlines)
            var maxW: CGFloat = 0
            var totalH: CGFloat = 0
            for line in lines {
                let attr = NSAttributedString(string: line.isEmpty ? " " : line, attributes: [.font: font])
                let ctLine = CTLineCreateWithAttributedString(attr)
                var ascent: CGFloat = 0
                var descent: CGFloat = 0
                var leading: CGFloat = 0
                let w = CGFloat(CTLineGetTypographicBounds(ctLine, &ascent, &descent, &leading))
                maxW = max(maxW, w)
                totalH += ceil(ascent + descent + leading + 2)
            }
            outW.pointee = Float(max(12.0, maxW))
            outH.pointee = Float(max(16.0, totalH))
        }

        let utf8 = Array(source.utf8)
        let layoutPtr: OpaquePointer? = utf8.withUnsafeBytes { buf in
            let ptr = buf.baseAddress?.assumingMemoryBound(to: CChar.self)
            return tinta_mermaid_layout(ptr, utf8.count, Float(scale), callback, ctxPtr)
        }
        guard let layoutPtr else { return nil }
        defer { tinta_mermaid_free(layoutPtr) }

        guard tinta_mermaid_success(layoutPtr) else { return nil }

        let totalW = CGFloat(tinta_mermaid_width(layoutPtr))
        let totalH = CGFloat(tinta_mermaid_height(layoutPtr))

        var groups: [MermaidGroupDraw] = []
        let groupCount = tinta_mermaid_group_count(layoutPtr)
        for i in 0..<groupCount {
            var x: Float = 0, y: Float = 0, w: Float = 0, h: Float = 0
            if tinta_mermaid_group_rect(layoutPtr, i, &x, &y, &w, &h) {
                let lbl = tinta_mermaid_group_label(layoutPtr, i).map { String(cString: $0) } ?? ""
                groups.append(MermaidGroupDraw(
                    rect: CGRect(x: CGFloat(x), y: CGFloat(y), width: CGFloat(w), height: CGFloat(h)),
                    label: lbl
                ))
            }
        }

        var nodes: [MermaidNodeDraw] = []
        let nodeCount = tinta_mermaid_node_count(layoutPtr)
        for i in 0..<nodeCount {
            var x: Float = 0, y: Float = 0, w: Float = 0, h: Float = 0
            tinta_mermaid_node_rect(layoutPtr, i, &x, &y, &w, &h)
            let lbl = tinta_mermaid_node_label(layoutPtr, i).map { String(cString: $0) } ?? ""
            let shape = tinta_mermaid_node_shape(layoutPtr, i)
            var fillRgb: UInt32 = 0
            var strokeRgb: UInt32 = 0
            let hasFill = tinta_mermaid_node_has_fill(layoutPtr, i, &fillRgb)
            let hasStroke = tinta_mermaid_node_has_stroke(layoutPtr, i, &strokeRgb)
            nodes.append(MermaidNodeDraw(
                rect: CGRect(x: CGFloat(x), y: CGFloat(y), width: CGFloat(w), height: CGFloat(h)),
                label: lbl,
                shape: shape,
                fillHex: hasFill ? fillRgb : nil,
                strokeHex: hasStroke ? strokeRgb : nil
            ))
        }

        var edges: [MermaidEdgeDraw] = []
        let edgeCount = tinta_mermaid_edge_count(layoutPtr)
        for i in 0..<edgeCount {
            let ptCount = tinta_mermaid_edge_point_count(layoutPtr, i)
            var pts: [CGPoint] = []
            pts.reserveCapacity(ptCount)
            for j in 0..<ptCount {
                let p = tinta_mermaid_edge_point(layoutPtr, i, j)
                pts.append(CGPoint(x: CGFloat(p.x), y: CGFloat(p.y)))
            }
            var lx: Float = 0, ly: Float = 0, lw: Float = 0, lh: Float = 0
            let hasLabel = tinta_mermaid_edge_has_label(layoutPtr, i, &lx, &ly, &lw, &lh)
            let labelStr = hasLabel ? tinta_mermaid_edge_label(layoutPtr, i).map { String(cString: $0) } : nil
            let labelRect = hasLabel ? CGRect(x: CGFloat(lx), y: CGFloat(ly), width: CGFloat(lw), height: CGFloat(lh)) : nil

            edges.append(MermaidEdgeDraw(
                points: pts,
                directed: tinta_mermaid_edge_directed(layoutPtr, i),
                dashed: tinta_mermaid_edge_dashed(layoutPtr, i),
                label: labelStr,
                labelRect: labelRect
            ))
        }

        return MermaidDiagramLayout(size: CGSize(width: totalW, height: totalH), nodes: nodes, groups: groups, edges: edges)
    }

    static func draw(_ layout: MermaidDiagramLayout, in cg: CGContext, origin: CGPoint, fitScale: CGFloat, theme: TintaTheme) {
        cg.saveGState()
        cg.translateBy(x: origin.x, y: origin.y)
        cg.scaleBy(x: fitScale, y: fitScale)

        let groupFill = theme.surface.withAlphaComponent(theme.isDark ? 0.45 : 0.65).cgColor
        let groupStroke = theme.lineFirm.cgColor
        let nodeFill = theme.isDark ? theme.surface.cgColor : theme.pageBackground.cgColor
        let nodeStroke = theme.accent.cgColor
        let edgeStroke = theme.inkSoft.cgColor

        // 1. Subgraph groups
        let groupFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
        for group in layout.groups {
            let path = CGPath(roundedRect: group.rect, cornerWidth: 8, cornerHeight: 8, transform: nil)
            cg.setFillColor(groupFill)
            cg.addPath(path)
            cg.fillPath()
            cg.setStrokeColor(groupStroke)
            cg.setLineWidth(1.2)
            cg.addPath(path)
            cg.strokePath()

            if !group.label.isEmpty {
                drawCenteredText(
                    group.label,
                    in: CGRect(x: group.rect.minX + 8, y: group.rect.minY + 4, width: group.rect.width - 16, height: 20),
                    font: groupFont,
                    color: theme.inkStrong,
                    cg: cg
                )
            }
        }

        // 2. Edges
        let edgeFont = NSFont.systemFont(ofSize: 11.5, weight: .regular)
        for edge in layout.edges where edge.points.count >= 2 {
            cg.saveGState()
            cg.setStrokeColor(edgeStroke)
            cg.setLineWidth(1.5)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            if edge.dashed {
                cg.setLineDash(phase: 0, lengths: [5, 4])
            }
            cg.move(to: edge.points[0])
            for p in edge.points.dropFirst() {
                cg.addLine(to: p)
            }
            cg.strokePath()
            cg.restoreGState()

            if edge.directed, let p1 = edge.points.dropLast().last, let p2 = edge.points.last {
                drawArrowhead(from: p1, to: p2, color: edgeStroke, cg: cg)
            }

            if let label = edge.label, let lRect = edge.labelRect {
                let pill = CGPath(roundedRect: lRect, cornerWidth: 4, cornerHeight: 4, transform: nil)
                cg.setFillColor(theme.pageBackground.withAlphaComponent(0.92).cgColor)
                cg.addPath(pill)
                cg.fillPath()
                drawCenteredText(label, in: lRect, font: edgeFont, color: theme.ink, cg: cg)
            }
        }

        // 3. Nodes
        let nodeFont = NSFont.systemFont(ofSize: 13, weight: .medium)
        for node in layout.nodes {
            let path = shapePath(node.shape, rect: node.rect)
            let fill = node.fillHex.map { NSColor(hex: $0).cgColor } ?? nodeFill
            let stroke = node.strokeHex.map { NSColor(hex: $0).cgColor } ?? nodeStroke

            cg.setFillColor(fill)
            cg.addPath(path)
            cg.fillPath()

            cg.setStrokeColor(stroke)
            cg.setLineWidth(1.5)
            cg.addPath(path)
            cg.strokePath()

            var textRect = node.rect
            if node.shape == TINTA_SHAPE_ASYMMETRIC {
                let notch = node.rect.height * 0.5
                textRect = CGRect(x: node.rect.minX + notch, y: node.rect.minY, width: node.rect.width - notch, height: node.rect.height)
            }
            drawCenteredText(
                node.label.replacingOccurrences(of: "<br/>", with: "\n").replacingOccurrences(of: "<br>", with: "\n"),
                in: textRect,
                font: nodeFont,
                color: theme.inkStrong,
                cg: cg
            )
        }

        cg.restoreGState()
    }

    private static func shapePath(_ shape: TintaMermaidShape, rect r: CGRect) -> CGPath {
        switch shape {
        case TINTA_SHAPE_ROUNDED_RECTANGLE:
            return CGPath(roundedRect: r, cornerWidth: 8, cornerHeight: 8, transform: nil)
        case TINTA_SHAPE_STADIUM:
            let cr = min(r.width, r.height) * 0.5
            return CGPath(roundedRect: r, cornerWidth: cr, cornerHeight: cr, transform: nil)
        case TINTA_SHAPE_CIRCLE:
            return CGPath(ellipseIn: r, transform: nil)
        case TINTA_SHAPE_DIAMOND:
            let p = CGMutablePath()
            p.move(to: CGPoint(x: r.midX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
            p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.midY))
            p.closeSubpath()
            return p
        case TINTA_SHAPE_HEXAGON:
            let dx = min(14, r.width * 0.2)
            let p = CGMutablePath()
            p.move(to: CGPoint(x: r.minX + dx, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - dx, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
            p.addLine(to: CGPoint(x: r.maxX - dx, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + dx, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.midY))
            p.closeSubpath()
            return p
        case TINTA_SHAPE_ASYMMETRIC:
            let notch = r.height * 0.5
            let p = CGMutablePath()
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + notch, y: r.midY))
            p.closeSubpath()
            return p
        default:
            return CGPath(roundedRect: r, cornerWidth: 2, cornerHeight: 2, transform: nil)
        }
    }

    private static func drawArrowhead(from p1: CGPoint, to p2: CGPoint, color: CGColor, cg: CGContext) {
        let dx = p2.x - p1.x
        let dy = p2.y - p1.y
        let len = hypot(dx, dy)
        guard len > 0.5 else { return }
        let ux = dx / len
        let uy = dy / len
        let size: CGFloat = 8.0
        let halfW: CGFloat = 4.2
        let base = CGPoint(x: p2.x - ux * size, y: p2.y - uy * size)
        let left = CGPoint(x: base.x - uy * halfW, y: base.y + ux * halfW)
        let right = CGPoint(x: base.x + uy * halfW, y: base.y - ux * halfW)

        cg.setFillColor(color)
        cg.move(to: p2)
        cg.addLine(to: left)
        cg.addLine(to: right)
        cg.closePath()
        cg.fillPath()
    }

    private static func drawCenteredText(_ text: String, in rect: CGRect, font: NSFont, color: NSColor, cg: CGContext) {
        let lines = text.components(separatedBy: .newlines)
        let lineHeight = font.ascender - font.descender + 2
        let totalH = CGFloat(lines.count) * lineHeight
        var y = rect.midY - totalH * 0.5 + font.ascender

        cg.saveGState()
        // CoreText draws upright in unflipped coordinates; our NSView is flipped, so flip text matrix locally
        cg.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        for line in lines {
            let attr = NSAttributedString(string: line, attributes: [
                .font: font,
                .foregroundColor: color
            ])
            let ctLine = CTLineCreateWithAttributedString(attr)
            let w = CGFloat(CTLineGetTypographicBounds(ctLine, nil, nil, nil))
            let x = rect.midX - w * 0.5
            cg.textPosition = CGPoint(x: x, y: y)
            CTLineDraw(ctLine, cg)
            y += lineHeight
        }
        cg.restoreGState()
    }
}
