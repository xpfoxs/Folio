import Foundation
import CTintaCore

enum ASTElementType: Int32 {
    case document = 0
    case paragraph
    case heading
    case codeBlock
    case mermaidDiagram
    case blockQuote
    case list
    case listItem
    case horizontalRule
    case table
    case tableRow
    case tableCell
    case htmlBlock
    case text
    case code
    case emphasis
    case strong
    case link
    case image
    case softBreak
    case hardBreak
    case ruby
    case rubyText
    case anchor
    case properties
    case footnotes
    case footnoteDefinition
    case footnoteReference
    case footnoteBacklink
    case highlight
    case superscript
    case `subscript`
    case strikethrough
    case underline
    case mathInline
    case mathDisplay
    case figure
    case caption
    case citation
    case crossReference
    case bibliography
    case bibEntry
}

struct FrontmatterProperty {
    let key: String
    let value: String
}

final class ASTNode {
    let type: ASTElementType
    let text: String
    let url: String
    let title: String
    let language: String
    let level: Int
    let ordered: Bool
    let start: Int
    let isTask: Bool
    let taskChecked: Bool
    let isHeader: Bool
    let colSpan: Int
    let rowSpan: Int
    let align: Int
    let colCount: Int
    let alertKind: Int
    let sourceOffset: Int
    let properties: [FrontmatterProperty]
    let children: [ASTNode]

    init(cNode: OpaquePointer) {
        let rawType = tinta_node_type(cNode).rawValue
        self.type = ASTElementType(rawValue: Int32(rawType)) ?? .document
        self.text = tinta_node_text(cNode).map { String(cString: $0) } ?? ""
        self.url = tinta_node_url(cNode).map { String(cString: $0) } ?? ""
        self.title = tinta_node_title(cNode).map { String(cString: $0) } ?? ""
        self.language = tinta_node_language(cNode).map { String(cString: $0) } ?? ""
        self.level = Int(tinta_node_level(cNode))
        self.ordered = tinta_node_ordered(cNode)
        self.start = Int(tinta_node_start(cNode))
        self.isTask = tinta_node_is_task(cNode)
        self.taskChecked = tinta_node_task_checked(cNode)
        self.isHeader = tinta_node_is_header(cNode)
        self.colSpan = max(1, Int(tinta_node_col_span(cNode)))
        self.rowSpan = max(1, Int(tinta_node_row_span(cNode)))
        self.align = Int(tinta_node_align(cNode))
        self.colCount = Int(tinta_node_col_count(cNode))
        self.alertKind = Int(tinta_node_alert_kind(cNode))
        self.sourceOffset = Int(tinta_node_source_offset(cNode))

        let propCount = tinta_node_property_count(cNode)
        var props: [FrontmatterProperty] = []
        props.reserveCapacity(propCount)
        for i in 0..<propCount {
            let k = tinta_node_property_key(cNode, i).map { String(cString: $0) } ?? ""
            let v = tinta_node_property_text(cNode, i).map { String(cString: $0) } ?? ""
            props.append(FrontmatterProperty(key: k, value: v))
        }
        self.properties = props

        let childCount = tinta_node_child_count(cNode)
        var kids: [ASTNode] = []
        kids.reserveCapacity(childCount)
        for i in 0..<childCount {
            if let childPtr = tinta_node_child_at(cNode, i) {
                kids.append(ASTNode(cNode: childPtr))
            }
        }
        self.children = kids
    }

    var resolvedText: String {
        text.isEmpty ? plainText : text
    }

    var plainText: String {
        switch type {
        case .text:
            return text
        case .code, .mathInline, .mathDisplay, .codeBlock, .mermaidDiagram, .htmlBlock:
            return text.isEmpty ? children.map(\.plainText).joined() : text
        case .softBreak:
            return " "
        case .hardBreak:
            return "\n"
        default:
            if children.isEmpty { return text }
            return children.map(\.plainText).joined()
        }
    }
}

struct TOCHeading {
    let level: Int
    let title: String
    let anchor: String
    var yOffset: CGFloat = 0
}

struct ParsedMarkdownDocument {
    let root: ASTNode
    let parseTimeUs: UInt64
    let headings: [TOCHeading]

    static func parse(_ markdown: String) -> ParsedMarkdownDocument {
        let utf8 = Array(markdown.utf8)
        let docPtr: OpaquePointer? = utf8.withUnsafeBytes { buf in
            let ptr = buf.baseAddress?.assumingMemoryBound(to: CChar.self)
            return tinta_doc_parse(ptr, utf8.count)
        }
        guard let docPtr else {
            fatalError("Failed to allocate TintaDoc")
        }
        defer { tinta_doc_free(docPtr) }

        let parseUs = tinta_doc_parse_time_us(docPtr)
        let rootNode: ASTNode
        if let rootPtr = tinta_doc_root(docPtr) {
            rootNode = ASTNode(cNode: rootPtr)
        } else {
            // Empty fallback
            let emptyDoc = tinta_doc_parse("", 0)!
            defer { tinta_doc_free(emptyDoc) }
            rootNode = ASTNode(cNode: tinta_doc_root(emptyDoc)!)
        }

        var headings: [TOCHeading] = []
        collectHeadings(from: rootNode, into: &headings)
        return ParsedMarkdownDocument(root: rootNode, parseTimeUs: parseUs, headings: headings)
    }

    private static func collectHeadings(from node: ASTNode, into headings: inout [TOCHeading]) {
        if node.type == .heading {
            let text = node.plainText.trimmingCharacters(in: .whitespacesAndNewlines)
            let anchor = node.title.isEmpty ? slugify(text) : node.title
            headings.append(TOCHeading(level: node.level, title: text, anchor: anchor))
        }
        for child in node.children {
            collectHeadings(from: child, into: &headings)
        }
    }

    static func slugify(_ text: String) -> String {
        let lowered = text.lowercased()
        var out = ""
        var prevDash = false
        for ch in lowered {
            if ch.isLetter || ch.isNumber {
                out.append(ch)
                prevDash = false
            } else if ch == " " || ch == "-" || ch == "_" {
                if !prevDash && !out.isEmpty {
                    out.append("-")
                    prevDash = true
                }
            }
        }
        while out.last == "-" { out.removeLast() }
        return out
    }
}
