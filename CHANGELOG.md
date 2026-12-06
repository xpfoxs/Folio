# Changelog

All notable changes to Folio will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.0] - 2026-12-06

### Added
- Native macOS Markdown, Mermaid, and LaTeX reader/editor built with AppKit, CoreText, and CoreGraphics.
- Integrated `CTintaCore` bridging to Tinta's C++ core (`md4c`, `markdown.cpp`, `mermaid*.cpp`, `math_parser.cpp`) for AST parsing, diagram layout, and math parsing.
- Split-pane source editor (`⌘E`) with live preview and syntax highlighting.
- Table of Contents sidebar (`⌘⇧O`) with heading filter, multi-tab strip, start page with recent files, and in-document find (`⌘F`).
- 10 themes from Tinta (`paper`, `arctic`, `meadow`, `sakura`, `dusk`, `midnight`, `dracula`, `forest`, `ember`, `abyss`).
- Vector PDF export (`⌘⇧P`), HTML export, native printing (`⌘P`), drag-and-drop file opening, and default `.md`/`.markdown`/`.mmd` viewer registration.
- Bilingual UI (Simplified Chinese and English) and configurable reading width & zoom.
- App bundle packaging script (`scripts/build_app.sh`).
