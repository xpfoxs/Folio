import AppKit

final class LineNumberRulerView: NSRulerView {
    var theme: TintaTheme = .paperFallback {
        didSet { needsDisplay = true }
    }
    var fontSize: CGFloat = 13 {
        didSet { needsDisplay = true }
    }

    init(scrollView: NSScrollView) {
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        ruleThickness = 42
        clientView = scrollView.documentView
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let textView = clientView as? NSTextView,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer else { return }

        theme.surface.withAlphaComponent(0.65).setFill()
        rect.fill()

        theme.line.setFill()
        NSRect(x: bounds.width - 1, y: rect.minY, width: 1, height: rect.height).fill()

        let visibleRect = scrollView?.contentView.bounds ?? textView.bounds
        let glyphRange = layoutManager.glyphRange(forBoundingRect: visibleRect, in: textContainer)
        let charRange = layoutManager.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)

        let ns = textView.string as NSString
        var lineNum = 1
        ns.enumerateSubstrings(in: NSRange(location: 0, length: charRange.location), options: [.byLines, .substringNotRequired]) { _, _, _, _ in
            lineNum += 1
        }

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: max(10, fontSize - 2), weight: .regular),
            .foregroundColor: theme.inkSoft.withAlphaComponent(0.7)
        ]

        var idx = charRange.location
        let end = NSMaxRange(charRange)
        let insetY = textView.textContainerInset.height
        let scrollOffsetY = visibleRect.minY

        while idx <= end && idx < ns.length {
            let lineRange = ns.lineRange(for: NSRange(location: idx, length: 0))
            let gRange = layoutManager.glyphRange(forCharacterRange: NSRange(location: lineRange.location, length: 0), actualCharacterRange: nil)
            let lineRect = layoutManager.lineFragmentRect(forGlyphAt: gRange.location, effectiveRange: nil, withoutAdditionalLayout: true)
            let y = lineRect.minY + insetY - scrollOffsetY + 2
            let str = "\(lineNum)" as NSString
            let sz = str.size(withAttributes: attrs)
            str.draw(at: NSPoint(x: bounds.width - sz.width - 8, y: y), withAttributes: attrs)
            lineNum += 1
            idx = NSMaxRange(lineRange)
            if idx == lineRange.location { break }
        }
    }
}

final class SourceEditorView: NSView, NSTextViewDelegate {
    var onTextChanged: ((String) -> Void)?

    private let scrollView = NSScrollView()
    private let textView = NSTextView()
    private var ruler: LineNumberRulerView!
    private var theme: TintaTheme = .paperFallback
    private var zoom: CGFloat = 1.0
    private var isProgrammaticUpdate = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.textContainerInset = NSSize(width: 12, height: 18)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.delegate = self

        scrollView.documentView = textView

        ruler = LineNumberRulerView(scrollView: scrollView)
        scrollView.verticalRulerView = ruler
        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = true

        addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    var text: String {
        get { textView.string }
        set {
            isProgrammaticUpdate = true
            textView.string = newValue
            applyHighlighting()
            ruler.needsDisplay = true
            isProgrammaticUpdate = false
        }
    }

    func focusEditor() {
        window?.makeFirstResponder(textView)
    }

    func applyTheme(_ theme: TintaTheme, zoom: CGFloat) {
        self.theme = theme
        self.zoom = zoom
        textView.backgroundColor = theme.pageBackground
        textView.insertionPointColor = theme.accent
        textView.selectedTextAttributes = [
            .backgroundColor: theme.accent.withAlphaComponent(0.25)
        ]
        ruler.theme = theme
        ruler.fontSize = 13.5 * zoom
        applyHighlighting()
    }

    func textDidChange(_ notification: Notification) {
        guard !isProgrammaticUpdate else { return }
        applyHighlighting()
        ruler.needsDisplay = true
        onTextChanged?(textView.string)
    }

    private func applyHighlighting() {
        guard let storage = textView.textStorage else { return }
        let selected = textView.selectedRange()
        let font = NSFont.monospacedSystemFont(ofSize: 13.5 * zoom, weight: .regular)
        let boldFont = NSFont.monospacedSystemFont(ofSize: 13.5 * zoom, weight: .bold)

        let full = NSRange(location: 0, length: storage.length)
        storage.beginEditing()
        storage.setAttributes([
            .font: font,
            .foregroundColor: theme.ink
        ], range: full)

        let str = storage.string
        let patterns: [(String, [NSAttributedString.Key: Any])] = [
            (#"^#{1,6}\s+.*$"#, [.font: boldFont, .foregroundColor: theme.inkStrong]),
            (#"(?m)^>\s.*$"#, [.foregroundColor: theme.inkSoft]),
            (#"`[^`\n]+`"#, [.foregroundColor: theme.code, .backgroundColor: theme.surface]),
            (#"\[[^\]]+\]\([^)]+\)"#, [.foregroundColor: theme.link]),
            (#"\*\*[^*\n]+\*\*"#, [.font: boldFont, .foregroundColor: theme.inkStrong]),
            (#"```[\s\S]*?```"#, [.foregroundColor: theme.tokenString])
        ]

        for (pattern, attrs) in patterns {
            if let rx = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) {
                for m in rx.matches(in: str, range: full) {
                    storage.addAttributes(attrs, range: m.range)
                }
            }
        }
        storage.endEditing()
        textView.setSelectedRange(selected)
    }
}
