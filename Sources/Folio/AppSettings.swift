import Foundation
import CoreGraphics

enum ReadingWidth: String, CaseIterable {
    case compact
    case medium
    case full

    var displayName: String {
        switch self {
        case .compact: return L10n.widthCompact
        case .medium: return L10n.widthMedium
        case .full: return L10n.widthFull
        }
    }
}

final class AppSettings {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    private enum Keys {
        static let tocVisible = "tinta.tocVisible"
        static let tocWidth = "tinta.tocWidth"
        static let editorVisible = "tinta.editorVisible"
        static let editorRatio = "tinta.editorRatio"
        static let themeId = "tinta.themeId"
        static let zoom = "tinta.zoom"
        static let language = "tinta.language"
        static let windowFrame = "tinta.windowFrame"
        static let recentFiles = "tinta.recentFiles"
        static let readingWidth = "tinta.readingWidth"
        static let fontFamily = "tinta.fontFamily"
        static let recentFonts = "tinta.recentFonts"
        static let favoriteFonts = "tinta.favoriteFonts"
    }

    private init() {}

    var tocVisible: Bool {
        get { defaults.bool(forKey: Keys.tocVisible) }
        set { defaults.set(newValue, forKey: Keys.tocVisible) }
    }

    var tocWidth: CGFloat {
        get {
            let v = defaults.double(forKey: Keys.tocWidth)
            return v >= 160 && v <= 560 ? CGFloat(v) : 240
        }
        set { defaults.set(Double(newValue), forKey: Keys.tocWidth) }
    }

    var editorVisible: Bool {
        get { defaults.bool(forKey: Keys.editorVisible) }
        set { defaults.set(newValue, forKey: Keys.editorVisible) }
    }

    var editorRatio: CGFloat {
        get {
            let v = defaults.double(forKey: Keys.editorRatio)
            return v >= 0.2 && v <= 0.8 ? CGFloat(v) : 0.45
        }
        set { defaults.set(Double(newValue), forKey: Keys.editorRatio) }
    }

    var themeId: String {
        get { defaults.string(forKey: Keys.themeId) ?? "paper" }
        set { defaults.set(newValue, forKey: Keys.themeId) }
    }

    var zoom: CGFloat {
        get {
            let v = defaults.double(forKey: Keys.zoom)
            return v >= 0.5 && v <= 2.5 ? CGFloat(v) : 1.0
        }
        set { defaults.set(Double(newValue), forKey: Keys.zoom) }
    }

    var language: String {
        get { defaults.string(forKey: Keys.language) ?? "auto" }
        set { defaults.set(newValue, forKey: Keys.language) }
    }

    var windowFrameString: String? {
        get { defaults.string(forKey: Keys.windowFrame) }
        set { defaults.set(newValue, forKey: Keys.windowFrame) }
    }

    var recentFiles: [String] {
        get { defaults.stringArray(forKey: Keys.recentFiles) ?? [] }
        set { defaults.set(newValue, forKey: Keys.recentFiles) }
    }

    func addRecentFile(_ url: URL) {
        let path = url.standardizedFileURL.path
        var list = recentFiles.filter { $0 != path }
        list.insert(path, at: 0)
        if list.count > 15 {
            list = Array(list.prefix(15))
        }
        recentFiles = list
    }

    func existingRecentFiles() -> [URL] {
        recentFiles
            .filter { FileManager.default.fileExists(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }

    func clearRecentFiles() {
        recentFiles = []
    }

    var readingWidth: ReadingWidth {
        get {
            if let raw = defaults.string(forKey: Keys.readingWidth),
               let val = ReadingWidth(rawValue: raw) {
                return val
            }
            return .compact
        }
        set { defaults.set(newValue.rawValue, forKey: Keys.readingWidth) }
    }

    var fontFamily: String {
        get { defaults.string(forKey: Keys.fontFamily) ?? "" }
        set { defaults.set(newValue, forKey: Keys.fontFamily) }
    }

    var recentFonts: [String] {
        get { defaults.stringArray(forKey: Keys.recentFonts) ?? [] }
        set { defaults.set(newValue, forKey: Keys.recentFonts) }
    }

    var favoriteFonts: [String] {
        get { defaults.stringArray(forKey: Keys.favoriteFonts) ?? [] }
        set { defaults.set(newValue, forKey: Keys.favoriteFonts) }
    }

    func addRecentFont(_ family: String) {
        let trimmed = family.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var list = recentFonts.filter { $0 != trimmed }
        list.insert(trimmed, at: 0)
        if list.count > 6 {
            list = Array(list.prefix(6))
        }
        recentFonts = list
    }

    func isFavoriteFont(_ family: String) -> Bool {
        favoriteFonts.contains(family)
    }

    @discardableResult
    func toggleFavoriteFont(_ family: String) -> Bool {
        let trimmed = family.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        var list = favoriteFonts
        if let idx = list.firstIndex(of: trimmed) {
            list.remove(at: idx)
            favoriteFonts = list
            return false
        } else {
            list.insert(trimmed, at: 0)
            favoriteFonts = list
            return true
        }
    }
}
