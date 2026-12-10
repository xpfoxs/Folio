import AppKit
import CoreGraphics
import Foundation

enum DocumentExporter {
    static func exportPDF(
        document: ParsedMarkdownDocument,
        baseURL: URL?,
        theme: TintaTheme,
        readingWidth: ReadingWidth = .compact,
        fontFamily: String = "",
        to url: URL
    ) throws {
        let pageW: CGFloat = 595.0 // A4 width in pt
        let pageH: CGFloat = 842.0 // A4 height in pt
        var mediaBox = CGRect(x: 0, y: 0, width: pageW, height: pageH)

        let sideMargin: CGFloat
        let verticalMargin: CGFloat
        let pdfZoom: CGFloat
        switch readingWidth {
        case .compact:
            sideMargin = 64
            verticalMargin = 40
            pdfZoom = 0.84
        case .medium:
            sideMargin = 36
            verticalMargin = 32
            pdfZoom = 0.78
        case .full:
            sideMargin = 16
            verticalMargin = 20
            pdfZoom = 0.72
        }

        let laid = MarkdownLayoutEngine.layout(
            document: document,
            baseURL: baseURL,
            viewportWidth: pageW,
            zoom: pdfZoom,
            theme: theme,
            readingWidth: readingWidth,
            horizontalMarginOverride: sideMargin,
            fontFamily: fontFamily
        )

        guard let consumer = CGDataConsumer(url: url as CFURL),
              let cg = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw NSError(domain: "Folio", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not create PDF context"])
        }

        let canvas = MarkdownCanvasView(frame: CGRect(x: 0, y: 0, width: pageW, height: laid.totalHeight))
        canvas.theme = theme

        let topMargin: CGFloat = verticalMargin
        let bottomMargin: CGFloat = verticalMargin
        let usableH = pageH - topMargin - bottomMargin

        var yOffset: CGFloat = 0
        let totalH = max(usableH, laid.totalHeight)

        while yOffset < totalH {
            cg.beginPDFPage(nil)
            cg.saveGState()

            // Fill page background
            cg.setFillColor(theme.pageBackground.cgColor)
            cg.fill(mediaBox)

            // Flip into top-left coordinate system for MarkdownCanvasView
            let nsCtx = NSGraphicsContext(cgContext: cg, flipped: true)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = nsCtx

            cg.translateBy(x: 0, y: pageH - topMargin)
            cg.scaleBy(x: 1, y: -1)

            let sliceRect = CGRect(x: 0, y: yOffset, width: pageW, height: usableH)
            cg.clip(to: CGRect(x: 0, y: 0, width: pageW, height: usableH))
            cg.translateBy(x: 0, y: -yOffset)

            canvas.render(doc: laid, in: cg, dirtyRect: sliceRect)

            NSGraphicsContext.restoreGraphicsState()
            cg.restoreGState()
            cg.endPDFPage()

            yOffset += usableH
        }

        cg.closePDF()
    }

    static func exportHTML(document: ParsedMarkdownDocument, theme: TintaTheme, title: String, fontFamily: String = "") -> String {
        let bodyHTML = renderNodeHTML(document.root)
        let bg = theme.pageBackground.hexString
        let fg = theme.ink.hexString
        let strong = theme.inkStrong.hexString
        let soft = theme.inkSoft.hexString
        let link = theme.link.hexString
        let surface = theme.surface.hexString
        let border = theme.line.hexString
        let code = theme.code.hexString
        let trimmedFont = fontFamily.trimmingCharacters(in: .whitespacesAndNewlines)
        let fontStack: String
        if trimmedFont.isEmpty {
            fontStack = #"-apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif"#
        } else {
            let escapedFont = trimmedFont.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            fontStack = "\"\(escapedFont)\", -apple-system, BlinkMacSystemFont, \"Segoe UI\", sans-serif"
        }

        return """
        <!DOCTYPE html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\(escapeHTML(title))</title>
        <style>
          body { background: \(bg); color: \(fg); font-family: \(fontStack); line-height: 1.65; max-width: 820px; margin: 40px auto; padding: 0 24px; }
          h1, h2, h3, h4, h5, h6 { color: \(strong); }
          h1, h2 { border-bottom: 1px solid \(border); padding-bottom: 8px; }
          a { color: \(link); }
          pre, code { font-family: ui-monospace, SFMono-Regular, Menlo, monospace; background: \(surface); color: \(code); }
          code { padding: 2px 5px; border-radius: 4px; }
          pre { padding: 14px; border-radius: 8px; overflow-x: auto; }
          pre code { padding: 0; background: none; }
          blockquote { border-left: 3px solid \(border); margin-left: 0; padding-left: 16px; color: \(soft); }
          table { border-collapse: collapse; width: 100%; margin: 16px 0; }
          th, td { border-bottom: 1px solid \(border); padding: 8px 12px; text-align: left; }
          th { color: \(strong); border-bottom-width: 2px; }
          hr { border: none; border-top: 1px solid \(border); margin: 24px 0; }
        </style>
        </head>
        <body>
        \(bodyHTML)
        </body>
        </html>
        """
    }

    private static func renderNodeHTML(_ node: ASTNode) -> String {
        switch node.type {
        case .document:
            return node.children.map(renderNodeHTML).joined(separator: "\n")
        case .heading:
            let lvl = max(1, min(6, node.level))
            return "<h\(lvl)>\(node.children.map(renderNodeHTML).joined())</h\(lvl)>"
        case .paragraph:
            return "<p>\(node.children.map(renderNodeHTML).joined())</p>"
        case .text:
            return escapeHTML(node.text)
        case .softBreak:
            return " "
        case .hardBreak:
            return "<br>"
        case .strong:
            return "<strong>\(node.children.map(renderNodeHTML).joined())</strong>"
        case .emphasis:
            return "<em>\(node.children.map(renderNodeHTML).joined())</em>"
        case .strikethrough:
            return "<del>\(node.children.map(renderNodeHTML).joined())</del>"
        case .highlight:
            return "<mark>\(node.children.map(renderNodeHTML).joined())</mark>"
        case .code:
            return "<code>\(escapeHTML(node.resolvedText))</code>"
        case .codeBlock, .mermaidDiagram:
            let cls = node.type == .mermaidDiagram ? "language-mermaid" : "language-\(escapeHTML(node.language))"
            return "<pre><code class=\"\(cls)\">\(escapeHTML(node.resolvedText))</code></pre>"
        case .mathInline:
            return "<span class=\"math-inline\">$\(escapeHTML(node.resolvedText))$</span>"
        case .mathDisplay:
            return "<div class=\"math-display\">$$\n\(escapeHTML(node.resolvedText))\n$$</div>"
        case .link:
            return "<a href=\"\(escapeHTML(node.url))\">\(node.children.map(renderNodeHTML).joined())</a>"
        case .image:
            return "<img src=\"\(escapeHTML(node.url))\" alt=\"\(escapeHTML(node.plainText))\">"
        case .blockQuote:
            return "<blockquote>\(node.children.map(renderNodeHTML).joined(separator: "\n"))</blockquote>"
        case .list:
            let tag = node.ordered ? "ol" : "ul"
            return "<\(tag)>\n\(node.children.map(renderNodeHTML).joined(separator: "\n"))\n</\(tag)>"
        case .listItem:
            let prefix = node.isTask ? (node.taskChecked ? "☑ " : "☐ ") : ""
            return "<li>\(prefix)\(node.children.map(renderNodeHTML).joined())</li>"
        case .horizontalRule:
            return "<hr>"
        case .table:
            return "<table>\n\(node.children.map(renderNodeHTML).joined(separator: "\n"))\n</table>"
        case .tableRow:
            return "<tr>\(node.children.map(renderNodeHTML).joined())</tr>"
        case .tableCell:
            let tag = node.isHeader ? "th" : "td"
            return "<\(tag)>\(node.children.map(renderNodeHTML).joined())</\(tag)>"
        default:
            return node.children.map(renderNodeHTML).joined()
        }
    }

    private static func escapeHTML(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
         .replacingOccurrences(of: "<", with: "&lt;")
         .replacingOccurrences(of: ">", with: "&gt;")
         .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

private extension NSColor {
    var hexString: String {
        let c = usingColorSpace(.sRGB) ?? self
        let r = Int(round(c.redComponent * 255))
        let g = Int(round(c.greenComponent * 255))
        let b = Int(round(c.blueComponent * 255))
        return String(format: "#%02x%02x%02x", r, g, b)
    }
}
