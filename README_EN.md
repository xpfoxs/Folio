# Folio

English | [简体中文](README.md)

A fast, native macOS Markdown, Mermaid, and LaTeX reader & editor built directly on **AppKit + CoreText + CoreGraphics** — zero WebView, zero Electron.

![Folio Reader Overview](docs/screenshots/reader-overview.png)

> [!IMPORTANT]
> **Attribution & Credits**
>
> Folio's core parsing, Mermaid diagram layout, LaTeX math parsing, and theme definitions **heavily reference and reuse the C++ core of [Tinta](https://github.com/oipoistar/tinta)** (MIT License).
> - **Tinta C++ Core** (`Sources/CTintaCore/vendor/src/`, `Sources/CTintaCore/vendor/include/`): Provides Markdown AST construction, extended syntax parsing (YAML frontmatter, footnotes, highlights, superscript/subscript, strikethrough, etc.), native Mermaid diagram layout engines, and LaTeX math parsing.
> - **Tinta Themes** (`Resources/themes/*.css`): Reuses Tinta's 10 handcrafted light and dark themes.
> - **MD4C** (`Sources/CTintaCore/vendor/md4c/`): [mity/md4c](https://github.com/mity/md4c) (MIT License), a high-performance CommonMark / GFM parser in C.
>
> See [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) for full license texts and attribution details.

---

## Screenshots

| Start Page (Quick Actions & Themes) | Multi-Tab Reader & TOC Outline |
| :---: | :---: |
| ![Start Page](docs/screenshots/start-page.png) | ![Reader Overview](docs/screenshots/reader-overview.png) |

| Split-Pane Source Editor (Midnight Theme) | In-Document Find & Highlight |
| :---: | :---: |
| ![Split Editor](docs/screenshots/split-editor.png) | ![Find Bar](docs/screenshots/find-bar.png) |

---

## Themes Gallery

### Light Themes

| Paper | Arctic |
| :---: | :---: |
| ![Paper](docs/screenshots/themes/paper.png) | ![Arctic](docs/screenshots/themes/arctic.png) |

| Meadow | Sakura |
| :---: | :---: |
| ![Meadow](docs/screenshots/themes/meadow.png) | ![Sakura](docs/screenshots/themes/sakura.png) |

| Dusk | |
| :---: | :---: |
| ![Dusk](docs/screenshots/themes/dusk.png) | |

### Dark Themes

| Midnight | Dracula |
| :---: | :---: |
| ![Midnight](docs/screenshots/themes/midnight.png) | ![Dracula](docs/screenshots/themes/dracula.png) |

| Forest | Ember |
| :---: | :---: |
| ![Forest](docs/screenshots/themes/forest.png) | ![Ember](docs/screenshots/themes/ember.png) |

| Abyss | |
| :---: | :---: |
| ![Abyss](docs/screenshots/themes/abyss.png) | |

---

## Features

- **Native macOS Rendering**: Built with Swift, AppKit, CoreText, and CoreGraphics for fast startup, crisp text, and low memory usage without an embedded browser.
- **Rich Markdown & Extensions**: Supports CommonMark, GitHub Flavored Markdown (tables, task lists, strikethrough), YAML frontmatter, footnotes, GitHub Alerts, plus `==highlight==`, `^superscript^`, and `~subscript~`.
- **Native LaTeX Math**: Vector rendering for inline (`$...$`) and display (`$$...$$`) equations with proper baseline alignment.
- **Native Mermaid Diagrams**: Layout computed natively by Tinta's C++ engines and drawn directly via CoreGraphics.
- **Split-Pane Source Editor**: Toggle with `⌘E` for live side-by-side editing with syntax highlighting.
- **Reading & Navigation**:
  - Table of Contents sidebar (`⌘⇧O`) with heading filtering
  - Multi-tab browsing and drag-and-drop support for `.md`, `.markdown`, and `.mmd` files
  - In-document find (`⌘F`)
  - Configurable reading width (Compact / Medium / Full Width) and zoom (`⌘+` / `⌘-` / `⌘0`)
  - One-click registration as the default macOS Markdown viewer
- **10 Handcrafted Themes**:
  - Light: `Paper`, `Arctic`, `Meadow`, `Sakura`, `Dusk`
  - Dark: `Midnight`, `Dracula`, `Forest`, `Ember`, `Abyss`
- **Export & Print**: Export **Vector PDF** (`⌘⇧P`), export HTML, or print natively (`⌘P`).
- **Bilingual UI**: Supports English and Simplified Chinese (System Default or manual switch).

---

## Requirements & Build

### Prerequisites

- macOS 13.0 (Ventura) or later
- Swift 5.9 or later (Xcode 15+ or Xcode Command Line Tools)

### Build & Bundle

```bash
# 1. Build the release binary
swift build -c release

# 2. Bundle Folio.app (version 0.2.0)
./scripts/build_app.sh
```

Once bundled, drag `Folio.app` into `/Applications` to install.

---

## Keyboard Shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘O` / `⌘N` | Open file / New note |
| `⌘E` | Toggle Split-Pane Source Editor |
| `⌘S` / `⌘⇧S` | Save / Save As |
| `⌘⇧P` / `⌘P` | Export Vector PDF / Print |
| `⌘⇧O` | Toggle Table of Contents sidebar |
| `⌘F` | Find in document |
| `⌘+` / `⌘-` / `⌘0` | Zoom in / out / reset |

---

## Project Structure

```text
Folio/
├── Package.swift                 # Swift Package Manager manifest
├── Resources/
│   ├── AppIcon.icns              # Application icon
│   └── themes/                   # 10 CSS themes (from Tinta)
├── Sources/
│   ├── CTintaCore/               # C/C++ bridge & vendored core
│   │   ├── include/              # Swift bridging header (tinta_bridge.h)
│   │   ├── tinta_bridge.cpp      # C++ -> C ABI bridge
│   │   ├── compat/               # Platform compatibility shims
│   │   └── vendor/               # Tinta C++ core & MD4C parser
│   └── Folio/                    # Native macOS UI, layout engine & renderer (Swift)
├── docs/
│   └── screenshots/              # Feature & theme screenshots
└── scripts/
    └── build_app.sh              # Folio.app packaging script
```

---

## License

This project is licensed under the [MIT License](LICENSE). Third-party components and their licenses are listed in [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).
