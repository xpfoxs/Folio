import AppKit

final class ThemedSearchInput: NSView, NSTextFieldDelegate {
    var onTextChange: ((String) -> Void)?
    var onSubmit: ((Bool) -> Void)?
    var onCancel: (() -> Void)?

    private let iconView = NSImageView()
    private let textField = NSTextField()
    private let clearBtn = NSButton()
    private var theme: TintaTheme = .paperFallback
    private var isFocused = false

    var stringValue: String {
        get { textField.stringValue }
        set {
            textField.stringValue = newValue
            clearBtn.isHidden = newValue.isEmpty
        }
    }

    var placeholder: String = "" {
        didSet { updatePlaceholder() }
    }

    var font: NSFont = .systemFont(ofSize: 13) {
        didSet { textField.font = font }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.borderWidth = 1

        iconView.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)
        iconView.imageScaling = .scaleProportionallyDown
        iconView.translatesAutoresizingMaskIntoConstraints = false

        textField.isBordered = false
        textField.drawsBackground = false
        textField.focusRingType = .none
        textField.font = font
        textField.lineBreakMode = .byTruncatingTail
        textField.delegate = self
        textField.translatesAutoresizingMaskIntoConstraints = false

        clearBtn.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "Clear")
        clearBtn.bezelStyle = .inline
        clearBtn.isBordered = false
        clearBtn.isHidden = true
        clearBtn.target = self
        clearBtn.action = #selector(clearClicked)
        clearBtn.translatesAutoresizingMaskIntoConstraints = false

        addSubview(iconView)
        addSubview(textField)
        addSubview(clearBtn)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: 28),

            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 13),
            iconView.heightAnchor.constraint(equalToConstant: 13),

            textField.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 6),
            textField.trailingAnchor.constraint(equalTo: clearBtn.leadingAnchor, constant: -4),
            textField.centerYAnchor.constraint(equalTo: centerYAnchor),

            clearBtn.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
            clearBtn.centerYAnchor.constraint(equalTo: centerYAnchor),
            clearBtn.widthAnchor.constraint(equalToConstant: 14),
            clearBtn.heightAnchor.constraint(equalToConstant: 14)
        ])

        applyTheme(theme)
    }

    func applyTheme(_ theme: TintaTheme) {
        self.theme = theme
        layer?.backgroundColor = theme.pageBackground.withAlphaComponent(theme.isDark ? 0.85 : 0.92).cgColor
        layer?.borderColor = (isFocused ? theme.accent.withAlphaComponent(0.7) : theme.surfaceEdge).cgColor
        iconView.contentTintColor = isFocused ? theme.accent : theme.inkSoft
        textField.textColor = theme.inkStrong
        clearBtn.contentTintColor = theme.inkSoft.withAlphaComponent(0.75)
        updatePlaceholder()
    }

    private func updatePlaceholder() {
        textField.placeholderAttributedString = NSAttributedString(
            string: placeholder,
            attributes: [
                .font: font,
                .foregroundColor: theme.inkSoft.withAlphaComponent(0.65)
            ]
        )
    }

    func focus() {
        window?.makeFirstResponder(textField)
        textField.selectText(nil)
        isFocused = true
        applyTheme(theme)
    }

    func controlTextDidBeginEditing(_ obj: Notification) {
        isFocused = true
        applyTheme(theme)
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        isFocused = false
        applyTheme(theme)
    }

    func controlTextDidChange(_ obj: Notification) {
        clearBtn.isHidden = textField.stringValue.isEmpty
        onTextChange?(textField.stringValue)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            let shift = NSApp.currentEvent?.modifierFlags.contains(.shift) ?? false
            onSubmit?(shift)
            return true
        }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            onCancel?()
            return true
        }
        return false
    }

    @objc private func clearClicked() {
        textField.stringValue = ""
        clearBtn.isHidden = true
        onTextChange?("")
        window?.makeFirstResponder(textField)
    }
}

protocol FindBarDelegate: AnyObject {
    func findBarQueryChanged(_ query: String)
    func findBarStep(_ delta: Int)
    func findBarCloseRequested()
}

final class FindBarView: NSView {
    weak var delegate: FindBarDelegate?

    private let searchInput = ThemedSearchInput()
    private let countLabel = NSTextField(labelWithString: "")
    private let prevBtn = NSButton()
    private let nextBtn = NSButton()
    private let closeBtn = NSButton()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        wantsLayer = true
        layer?.cornerRadius = 11
        layer?.borderWidth = 1
        layer?.shadowOpacity = 0.14
        layer?.shadowRadius = 10
        layer?.shadowOffset = NSSize(width: 0, height: -2)

        searchInput.placeholder = L10n.findPlaceholder
        searchInput.font = .systemFont(ofSize: 12.5)
        searchInput.translatesAutoresizingMaskIntoConstraints = false
        searchInput.onTextChange = { [weak self] q in
            self?.delegate?.findBarQueryChanged(q)
        }
        searchInput.onSubmit = { [weak self] shift in
            self?.delegate?.findBarStep(shift ? -1 : 1)
        }
        searchInput.onCancel = { [weak self] in
            self?.delegate?.findBarCloseRequested()
        }

        countLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        countLabel.alignment = .right
        countLabel.translatesAutoresizingMaskIntoConstraints = false

        let cfg = NSImage.SymbolConfiguration(pointSize: 11.5, weight: .semibold)
        prevBtn.image = NSImage(systemSymbolName: "chevron.up", accessibilityDescription: "Previous")?.withSymbolConfiguration(cfg)
        nextBtn.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: "Next")?.withSymbolConfiguration(cfg)
        closeBtn.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close")?.withSymbolConfiguration(cfg)

        for btn in [prevBtn, nextBtn, closeBtn] {
            btn.bezelStyle = .inline
            btn.isBordered = false
            btn.translatesAutoresizingMaskIntoConstraints = false
            btn.target = self
        }
        prevBtn.action = #selector(prevClicked)
        nextBtn.action = #selector(nextClicked)
        closeBtn.action = #selector(closeClicked)

        addSubview(searchInput)
        addSubview(countLabel)
        addSubview(prevBtn)
        addSubview(nextBtn)
        addSubview(closeBtn)

        NSLayoutConstraint.activate([
            searchInput.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
            searchInput.centerYAnchor.constraint(equalTo: centerYAnchor),
            searchInput.widthAnchor.constraint(equalToConstant: 205),
            searchInput.heightAnchor.constraint(equalToConstant: 28),

            countLabel.leadingAnchor.constraint(equalTo: searchInput.trailingAnchor, constant: 8),
            countLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            countLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 38),

            prevBtn.leadingAnchor.constraint(equalTo: countLabel.trailingAnchor, constant: 6),
            prevBtn.centerYAnchor.constraint(equalTo: centerYAnchor),
            prevBtn.widthAnchor.constraint(equalToConstant: 22),
            prevBtn.heightAnchor.constraint(equalToConstant: 22),

            nextBtn.leadingAnchor.constraint(equalTo: prevBtn.trailingAnchor, constant: 2),
            nextBtn.centerYAnchor.constraint(equalTo: centerYAnchor),
            nextBtn.widthAnchor.constraint(equalToConstant: 22),
            nextBtn.heightAnchor.constraint(equalToConstant: 22),

            closeBtn.leadingAnchor.constraint(equalTo: nextBtn.trailingAnchor, constant: 4),
            closeBtn.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            closeBtn.centerYAnchor.constraint(equalTo: centerYAnchor),
            closeBtn.widthAnchor.constraint(equalToConstant: 22),
            closeBtn.heightAnchor.constraint(equalToConstant: 22)
        ])
    }

    func updateLocalization() {
        searchInput.placeholder = L10n.findPlaceholder
    }

    func applyTheme(_ theme: TintaTheme) {
        layer?.backgroundColor = theme.surface.cgColor
        layer?.borderColor = theme.surfaceEdge.cgColor
        searchInput.applyTheme(theme)
        countLabel.textColor = theme.inkSoft
        prevBtn.contentTintColor = theme.ink
        nextBtn.contentTintColor = theme.ink
        closeBtn.contentTintColor = theme.inkSoft
    }

    func focus() {
        searchInput.focus()
    }

    func setQuery(_ text: String) {
        searchInput.stringValue = text
        delegate?.findBarQueryChanged(text)
    }

    func updateCount(current: Int, total: Int) {
        if searchInput.stringValue.isEmpty {
            countLabel.stringValue = ""
        } else if total == 0 {
            countLabel.stringValue = "0 / 0"
        } else {
            countLabel.stringValue = "\(current + 1) / \(total)"
        }
    }

    @objc private func prevClicked() { delegate?.findBarStep(-1) }
    @objc private func nextClicked() { delegate?.findBarStep(1) }
    @objc private func closeClicked() { delegate?.findBarCloseRequested() }
}
