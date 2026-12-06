# Contributing to Folio

Thank you for your interest in contributing to Folio!

## Prerequisites

- macOS 13.0 (Ventura) or later
- Swift 5.9 or later (Xcode 15+ or Command Line Tools)

## Building Locally

```bash
swift build -c release
./scripts/build_app.sh
```

## Guidelines

1. **Keep changes focused**: Open an issue or describe the motivation clearly in your pull request.
2. **Respect third-party attribution**: Folio's `Sources/CTintaCore/vendor/` and `Resources/themes/` originate from [Tinta](https://github.com/oipoistar/tinta) and [MD4C](https://github.com/mity/md4c). Do not remove copyright headers or attribution notices.
3. **Verify builds**: Ensure `swift build -c release` and `./scripts/build_app.sh` succeed before submitting a pull request.
