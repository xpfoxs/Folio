import AppKit
import CoreGraphics
import Foundation

if CommandLine.arguments.contains("--set-default") {
    let res = DefaultAppRegistrar.setAsDefaultMarkdownViewer()
    print("SET_DEFAULT ok=\(res.ok) utis=\(res.utis.joined(separator: ","))")
    exit(res.ok ? 0 : 1)
}

// Headless self-test mode for automated verification:
//   TintaMac --self-test [path/to/file.md]
if let idx = CommandLine.arguments.firstIndex(of: "--self-test") {
    let targetPath: String? = (idx + 1 < CommandLine.arguments.count && !CommandLine.arguments[idx + 1].hasPrefix("--"))
        ? CommandLine.arguments[idx + 1] : nil
    let sectionQuery: String? = (idx + 2 < CommandLine.arguments.count && !CommandLine.arguments[idx + 2].hasPrefix("--"))
        ? CommandLine.arguments[idx + 2] : nil
    let markdown: String
    let baseURL: URL?
    if let path = targetPath, let content = try? String(contentsOfFile: path, encoding: .utf8) {
        markdown = content
        baseURL = URL(fileURLWithPath: path)
    } else {
        markdown = L10n.welcomeMarkdown
        baseURL = nil
    }

    let parsed = ParsedMarkdownDocument.parse(markdown)
    let theme = ThemeRegistry.shared.theme(named: "paper")
    let laid = MarkdownLayoutEngine.layout(
        document: parsed,
        baseURL: baseURL,
        viewportWidth: 960,
        zoom: 1.0,
        theme: theme
    )

    func stripWS(_ s: String) -> String {
        String(s.unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.contains($0) })
    }
    let astChars = stripWS(parsed.root.plainText).count
    let laidChars = stripWS(laid.fullPlainText).count
    let coverage = astChars > 0 ? (Double(laidChars) / Double(astChars) * 100.0) : 100.0

    let mermaidCheck = MermaidRenderer.buildLayout(source: """
    flowchart TD
        Start[Open .md] --> Parse[Tinta C++ AST]
        Parse --> Layout[CoreText + Mermaid]
        Layout --> Draw[CGContext Retina]
    """, scale: 1.0)

    let mathCheck = MathRenderer.layout(
        latex: #"\int_0^\infty e^{-x^2}\,dx = \frac{\sqrt{\pi}}{2} + \begin{pmatrix} a & b \\ c & d \end{pmatrix}"#,
        fontSize: 18,
        displayStyle: true
    )

    func renderSlice(yStart: CGFloat, to outPath: String) {
        let width = 960
        let height = 1200
        if let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let rawCtx = NSGraphicsContext(bitmapImageRep: rep) {
            let nsCtx = NSGraphicsContext(cgContext: rawCtx.cgContext, flipped: true)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = nsCtx
            let cg = nsCtx.cgContext
            cg.translateBy(x: 0, y: CGFloat(height))
            cg.scaleBy(x: 1, y: -1)
            cg.setFillColor(theme.pageBackground.cgColor)
            cg.fill(CGRect(x: 0, y: 0, width: width, height: height))

            cg.translateBy(x: 0, y: -yStart)
            let canvas = MarkdownCanvasView(frame: CGRect(x: 0, y: 0, width: CGFloat(width), height: laid.totalHeight))
            canvas.theme = theme
            canvas.render(doc: laid, in: cg, dirtyRect: CGRect(x: 0, y: yStart, width: CGFloat(width), height: CGFloat(height)))
            NSGraphicsContext.restoreGraphicsState()

            if let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: outPath))
            }
        }
    }

    renderSlice(yStart: 0, to: "/tmp/tintamac_selftest.png")

    if let q = sectionQuery,
       let heading = laid.headings.first(where: { $0.title.localizedCaseInsensitiveContains(q) }) {
        renderSlice(yStart: max(0, heading.yOffset - 24), to: "/tmp/tintamac_section.png")
    }

    // Export vector PDF & HTML self-test
    let pdfURL = URL(fileURLWithPath: "/tmp/tintamac_selftest.pdf")
    try? DocumentExporter.exportPDF(
        document: parsed,
        baseURL: baseURL,
        theme: theme,
        readingWidth: AppSettings.shared.readingWidth,
        to: pdfURL
    )

    let html = DocumentExporter.exportHTML(document: parsed, theme: theme, title: "SelfTest")
    try? html.write(to: URL(fileURLWithPath: "/tmp/tintamac_selftest.html"), atomically: true, encoding: .utf8)

    // Render StartPageView snapshot (1000x760)
    let startPage = StartPageView(frame: CGRect(x: 0, y: 0, width: 1000, height: 760))
    let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let sampleRecents = [
        cwd.appendingPathComponent("README.md"),
        cwd.appendingPathComponent("CHANGELOG.md")
    ].filter { FileManager.default.fileExists(atPath: $0.path) }
    startPage.reload(theme: theme, recentFiles: sampleRecents)
    startPage.layoutSubtreeIfNeeded()
    if let spRep = startPage.bitmapImageRepForCachingDisplay(in: startPage.bounds) {
        startPage.cacheDisplay(in: startPage.bounds, to: spRep)
        if let png = spRep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: "/tmp/tintamac_startpage.png"))
        }
    }

    // Also render real NSWindow chrome (including titlebar, toolbar & sidebar divider) to verify 0px alignment
    let prevTOC = AppSettings.shared.tocVisible
    AppSettings.shared.tocVisible = true
    let testFile = targetPath.map { URL(fileURLWithPath: $0) }
    let wc = DocumentWindowController(fileURL: testFile, theme: theme, startInEditMode: false)
    let secondDoc = cwd.appendingPathComponent("README.md")
    if FileManager.default.fileExists(atPath: secondDoc.path), secondDoc.standardizedFileURL != testFile?.standardizedFileURL {
        wc.openFileInTab(secondDoc)
        if let first = testFile {
            wc.openFileInTab(first)
        }
    }
    if let win = wc.window {
        win.displayIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        win.displayIfNeeded()
        if let frameView = win.contentView?.superview,
           let winRep = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds) {
            frameView.cacheDisplay(in: frameView.bounds, to: winRep)
            if let png = winRep.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: "/tmp/tintamac_window_chrome.png"))
            }
        }
        win.orderOut(nil)
    }
    AppSettings.shared.tocVisible = prevTOC

    print(String(format: "SELFTEST OK: parse=%.2fms headings=%d items=%d totalHeight=%.1fpx coverage=%.1f%% (%d/%d) themes=%d mermaidNodes=%d mathW=%.1f mathH=%.1f",
                 Double(parsed.parseTimeUs) / 1000.0,
                 laid.headings.count,
                 laid.items.count,
                 laid.totalHeight,
                 coverage,
                 laidChars,
                 astChars,
                 ThemeRegistry.shared.themes.count,
                 mermaidCheck?.nodes.count ?? 0,
                 mathCheck?.width ?? 0,
                 mathCheck?.height ?? 0))
    exit(0)
}

if let idx = CommandLine.arguments.firstIndex(of: "--capture-screenshots") {
    let outPath = (idx + 1 < CommandLine.arguments.count && !CommandLine.arguments[idx + 1].hasPrefix("--"))
        ? CommandLine.arguments[idx + 1]
        : "docs/screenshots"
    let outDir = URL(fileURLWithPath: outPath)
    let themesDir = outDir.appendingPathComponent("themes")
    let fm = FileManager.default
    try? fm.createDirectory(at: outDir, withIntermediateDirectories: true)
    try? fm.createDirectory(at: themesDir, withIntermediateDirectories: true)

    _ = NSApplication.shared
    NSApp.setActivationPolicy(.accessory)
    let iconURL = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/AppIcon.icns")
    if let img = NSImage(contentsOf: iconURL) {
        NSApp.applicationIconImage = img
    }

    let settings = AppSettings.shared
    let prevTOC = settings.tocVisible
    let prevEditor = settings.editorVisible
    let prevLang = settings.language
    let prevThemeId = settings.themeId
    let prevZoom = settings.zoom
    let prevWidth = settings.readingWidth

    defer {
        settings.tocVisible = prevTOC
        settings.editorVisible = prevEditor
        settings.language = prevLang
        settings.themeId = prevThemeId
        settings.zoom = prevZoom
        settings.readingWidth = prevWidth
    }

    settings.language = "zh-Hans"
    settings.zoom = 1.0
    settings.readingWidth = .medium

    func captureWindow(_ wc: DocumentWindowController, size: NSSize, to url: URL) {
        guard let win = wc.window else { return }
        win.setContentSize(size)
        win.layoutIfNeeded()
        win.displayIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        win.displayIfNeeded()
        if let frameView = win.contentView?.superview,
           let rep = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds) {
            frameView.cacheDisplay(in: frameView.bounds, to: rep)
            if let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: url)
            }
        }
        win.orderOut(nil)
    }

    let paper = ThemeRegistry.shared.theme(named: "paper")
    let midnight = ThemeRegistry.shared.theme(named: "midnight")
    let cwd = URL(fileURLWithPath: fm.currentDirectoryPath)

    // 1. Start Page
    settings.tocVisible = false
    settings.editorVisible = false
    let startWC = DocumentWindowController(fileURL: nil, theme: paper, startInEditMode: false)
    captureWindow(startWC, size: NSSize(width: 1120, height: 740), to: outDir.appendingPathComponent("start-page.png"))

    // 2. Reader Overview (multi-tab + TOC sidebar + Welcome Guide with Math & Mermaid)
    settings.tocVisible = true
    settings.editorVisible = false
    let readerWC = DocumentWindowController(fileURL: nil, theme: paper, startInEditMode: false)
    readerWC.loadWelcomeDocument()
    let changelogURL = cwd.appendingPathComponent("CHANGELOG.md")
    if fm.fileExists(atPath: changelogURL.path) {
        readerWC.openFileInTab(changelogURL)
        readerWC.selectPreviousTab(nil)
    }
    captureWindow(readerWC, size: NSSize(width: 1120, height: 740), to: outDir.appendingPathComponent("reader-overview.png"))

    // 3. Split-Pane Source Editor (Midnight dark theme)
    settings.tocVisible = false
    settings.editorVisible = true
    let editorWC = DocumentWindowController(fileURL: nil, theme: midnight, startInEditMode: true)
    editorWC.loadWelcomeDocument()
    captureWindow(editorWC, size: NSSize(width: 1120, height: 740), to: outDir.appendingPathComponent("split-editor.png"))

    // 4. In-Document Find Bar
    settings.tocVisible = true
    settings.editorVisible = false
    let findWC = DocumentWindowController(fileURL: nil, theme: paper, startInEditMode: false)
    findWC.loadWelcomeDocument()
    findWC.showFindBar(nil)
    findWC.findBarQueryChanged("Mermaid")
    captureWindow(findWC, size: NSSize(width: 1120, height: 740), to: outDir.appendingPathComponent("find-bar.png"))

    // 5. All 10 Themes
    let themeIds = ["paper", "arctic", "meadow", "sakura", "dusk", "midnight", "dracula", "forest", "ember", "abyss"]
    for id in themeIds {
        let t = ThemeRegistry.shared.theme(named: id)
        settings.tocVisible = true
        settings.editorVisible = false
        let twc = DocumentWindowController(fileURL: nil, theme: t, startInEditMode: false)
        twc.loadWelcomeDocument()
        captureWindow(twc, size: NSSize(width: 1040, height: 680), to: themesDir.appendingPathComponent("\(id).png"))
    }

    print("CAPTURED SCREENSHOTS to \(outDir.path)")
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
