import AppKit
import Foundation

struct TintaTheme: Equatable {
    let id: String
    let displayName: String
    let isDark: Bool

    let pageBackground: NSColor
    let ink: NSColor
    let inkStrong: NSColor
    let inkSoft: NSColor
    let accent: NSColor
    let link: NSColor
    let line: NSColor
    let lineFirm: NSColor
    let surface: NSColor
    let surfaceEdge: NSColor
    let code: NSColor
    let quote: NSColor

    // Syntax token colors
    let tokenKeyword: NSColor
    let tokenString: NSColor
    let tokenComment: NSColor
    let tokenNumber: NSColor
    let tokenFunction: NSColor

    var appearance: NSAppearance? {
        NSAppearance(named: isDark ? .darkAqua : .aqua)
    }

    var highlightBackground: NSColor {
        isDark
            ? NSColor(calibratedRed: 0.95, green: 0.81, blue: 0.42, alpha: 0.26)
            : NSColor(calibratedRed: 1.0, green: 0.88, blue: 0.40, alpha: 0.45)
    }

    static let paperFallback = TintaTheme(
        id: "paper",
        displayName: "Paper",
        isDark: false,
        pageBackground: NSColor(hex: 0xf5f1e8),
        ink: NSColor(hex: 0x3d3329),
        inkStrong: NSColor(hex: 0x2a1f16),
        inkSoft: NSColor(hex: 0x6d645b),
        accent: NSColor(hex: 0xb85a3c),
        link: NSColor(hex: 0xaa5337),
        line: NSColor(hex: 0xdfdad1),
        lineFirm: NSColor(hex: 0xc1bcb3),
        surface: NSColor(hex: 0xece5d8),
        surfaceEdge: NSColor(hex: 0xded7ca),
        code: NSColor(hex: 0x5f4a3c),
        quote: NSColor(hex: 0xc9b8a0),
        tokenKeyword: NSColor(hex: 0x8b4513),
        tokenString: NSColor(hex: 0x376f50),
        tokenComment: NSColor(hex: 0x7a6f61),
        tokenNumber: NSColor(hex: 0x825f08),
        tokenFunction: NSColor(hex: 0x3b5ba5)
    )

    static let midnightFallback = TintaTheme(
        id: "midnight",
        displayName: "Midnight",
        isDark: true,
        pageBackground: NSColor(hex: 0x0d1b2a),
        ink: NSColor(hex: 0xdfe3e8),
        inkStrong: NSColor(hex: 0xf0f4f8),
        inkSoft: NSColor(hex: 0xa8afb7),
        accent: NSColor(hex: 0x38c6e4),
        link: NSColor(hex: 0x38c6e4),
        line: NSColor(hex: 0x2f3b48),
        lineFirm: NSColor(hex: 0x545f6b),
        surface: NSColor(hex: 0x16263a),
        surfaceEdge: NSColor(hex: 0x2e3d4f),
        code: NSColor(hex: 0x90e0ef),
        quote: NSColor(hex: 0x415a77),
        tokenKeyword: NSColor(hex: 0x38c6e4),
        tokenString: NSColor(hex: 0x9adba4),
        tokenComment: NSColor(hex: 0x758392),
        tokenNumber: NSColor(hex: 0xf2ce6b),
        tokenFunction: NSColor(hex: 0x90e0ef)
    )
}

final class ThemeRegistry {
    static let shared = ThemeRegistry()

    private(set) var themes: [TintaTheme] = []

    private init() {
        loadThemes()
    }

    func theme(named id: String) -> TintaTheme {
        themes.first { $0.id.caseInsensitiveCompare(id) == .orderedSame }
            ?? themes.first
            ?? .paperFallback
    }

    private func loadThemes() {
        var searchDirs: [URL] = []
        if let resURL = Bundle.main.resourceURL {
            searchDirs.append(resURL.appendingPathComponent("themes"))
        }
        let execDir = URL(fileURLWithPath: CommandLine.arguments.first ?? "").deletingLastPathComponent()
        searchDirs.append(execDir.appendingPathComponent("themes"))
        searchDirs.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/themes"))

        var loaded: [TintaTheme] = []
        var seen = Set<String>()

        for dir in searchDirs {
            guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
                continue
            }
            let cssFiles = files.filter { $0.pathExtension.lowercased() == "css" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            for file in cssFiles {
                let id = file.deletingPathExtension().lastPathComponent.lowercased()
                if seen.contains(id) { continue }
                if let content = try? String(contentsOf: file, encoding: .utf8),
                   let parsed = parseCSSTheme(id: id, css: content) {
                    loaded.append(parsed)
                    seen.insert(id)
                }
            }
            if !loaded.isEmpty { break }
        }

        if loaded.isEmpty {
            loaded = [.paperFallback, .midnightFallback]
        } else {
            // Put paper and midnight near the top, light themes then dark themes
            loaded.sort { a, b in
                if a.isDark != b.isDark { return !a.isDark }
                if a.id == "paper" { return true }
                if b.id == "paper" { return false }
                if a.id == "midnight" { return true }
                if b.id == "midnight" { return false }
                return a.displayName < b.displayName
            }
        }
        themes = loaded
    }

    private func parseCSSTheme(id: String, css: String) -> TintaTheme? {
        var vars: [String: String] = [:]
        let isDark = css.contains("color-scheme: dark")
        let base = isDark ? TintaTheme.midnightFallback : TintaTheme.paperFallback

        let lines = css.components(separatedBy: .newlines)
        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("--"), let colon = line.firstIndex(of: ":") {
                let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
                var val = String(line[line.index(after: colon)...])
                if let comment = val.range(of: "/*") {
                    val = String(val[..<comment.lowerBound])
                }
                val = val.replacingOccurrences(of: ";", with: "").trimmingCharacters(in: .whitespaces)
                vars[key] = val
            }
        }

        func colorVar(_ key: String, fallback: NSColor) -> NSColor {
            guard let hexStr = vars[key], let c = NSColor(cssHex: hexStr) else { return fallback }
            return c
        }

        func regexColor(_ pattern: String, fallback: NSColor) -> NSColor {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: css, range: NSRange(css.startIndex..., in: css)),
                  let range = Range(match.range(at: 1), in: css),
                  let c = NSColor(cssHex: String(css[range])) else {
                return fallback
            }
            return c
        }

        return TintaTheme(
            id: id,
            displayName: id.prefix(1).uppercased() + id.dropFirst(),
            isDark: isDark,
            pageBackground: colorVar("--page", fallback: base.pageBackground),
            ink: colorVar("--ink", fallback: base.ink),
            inkStrong: colorVar("--ink-strong", fallback: base.inkStrong),
            inkSoft: colorVar("--ink-soft", fallback: base.inkSoft),
            accent: regexColor(#"accent-color:\s*(#[0-9a-fA-F]{6})"#, fallback: base.accent),
            link: colorVar("--link", fallback: base.link),
            line: colorVar("--line", fallback: base.line),
            lineFirm: colorVar("--line-firm", fallback: base.lineFirm),
            surface: colorVar("--surface", fallback: base.surface),
            surfaceEdge: colorVar("--surface-edge", fallback: base.surfaceEdge),
            code: colorVar("--code", fallback: base.code),
            quote: colorVar("--quote", fallback: base.quote),
            tokenKeyword: regexColor(#"\.token\.keyword\s*\{\s*color:\s*(#[0-9a-fA-F]{6})"#, fallback: base.tokenKeyword),
            tokenString: regexColor(#"\.token\.string\s*\{\s*color:\s*(#[0-9a-fA-F]{6})"#, fallback: base.tokenString),
            tokenComment: regexColor(#"\.token\.comment\s*\{\s*color:\s*(#[0-9a-fA-F]{6})"#, fallback: base.tokenComment),
            tokenNumber: regexColor(#"\.token\.number\s*\{\s*color:\s*(#[0-9a-fA-F]{6})"#, fallback: base.tokenNumber),
            tokenFunction: regexColor(#"\.token\.function\s*\{\s*color:\s*(#[0-9a-fA-F]{6})"#, fallback: base.tokenFunction)
        )
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1.0) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        self.init(srgbRed: r, green: g, blue: b, alpha: alpha)
    }

    convenience init?(cssHex: String) {
        let trimmed = cssHex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("#") else { return nil }
        let hexStr = String(trimmed.dropFirst())
        guard hexStr.count == 6, let val = UInt32(hexStr, radix: 16) else { return nil }
        self.init(hex: val)
    }
}
