#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

NO_BUMP=0
while (($# > 0)); do
    case "$1" in
        --no-bump)
            NO_BUMP=1
            shift
            ;;
        -h|--help)
            echo "Usage: $0 [--no-bump]"
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            echo "Usage: $0 [--no-bump]" >&2
            exit 2
            ;;
    esac
done

VERSION_FILE="$ROOT_DIR/VERSION"
SEMVER_RE='^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z]+([.-][0-9A-Za-z]+)*)?$'
PURE_SEMVER_RE='^[0-9]+\.[0-9]+\.[0-9]+$'

if [[ -n "${APP_VERSION:-}" ]]; then
    APP_VERSION="${APP_VERSION#v}"
    if [[ ! "$APP_VERSION" =~ $SEMVER_RE ]]; then
        echo "Invalid APP_VERSION: '$APP_VERSION' (expected semver such as 1.0.0)" >&2
        exit 1
    fi
else
    if [[ ! -f "$VERSION_FILE" ]]; then
        echo "Missing VERSION file: $VERSION_FILE" >&2
        exit 1
    fi
    RAW_VERSION="$(tr -d '[:space:]' < "$VERSION_FILE")"
    RAW_VERSION="${RAW_VERSION#v}"
    if [[ -z "$RAW_VERSION" || ! "$RAW_VERSION" =~ $SEMVER_RE ]]; then
        echo "Invalid VERSION file content: '$RAW_VERSION'" >&2
        exit 1
    fi

    if [[ "$NO_BUMP" -eq 0 && "${CI:-}" != "true" ]]; then
        if [[ ! "$RAW_VERSION" =~ $PURE_SEMVER_RE ]]; then
            echo "Cannot auto-bump prerelease version '$RAW_VERSION'; pass --no-bump or APP_VERSION." >&2
            exit 1
        fi
        IFS='.' read -r MAJOR MINOR PATCH <<< "$RAW_VERSION"
        PATCH=$((PATCH + 1))
        APP_VERSION="${MAJOR}.${MINOR}.${PATCH}"
        printf '%s\n' "$APP_VERSION" > "$VERSION_FILE"
    else
        APP_VERSION="$RAW_VERSION"
    fi
fi

echo "Building Folio v${APP_VERSION}..."

swift build -c release
BIN_PATH="$(swift build -c release --show-bin-path)/Folio"

APP_DIR="$ROOT_DIR/Folio.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources/themes"

cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/Folio"
cp "$ROOT_DIR/Resources/themes/"*.css "$APP_DIR/Contents/Resources/themes/"
cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"

cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>Folio</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.folio.reader</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Folio</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${APP_VERSION}</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key>
            <string>Markdown Document</string>
            <key>CFBundleTypeRole</key>
            <string>Editor</string>
            <key>LSHandlerRank</key>
            <string>Default</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>net.daringfireball.markdown</string>
                <string>public.markdown</string>
            </array>
            <key>CFBundleTypeExtensions</key>
            <array>
                <string>md</string>
                <string>markdown</string>
                <string>mmd</string>
            </array>
        </dict>
    </array>
    <key>UTImportedTypeDeclarations</key>
    <array>
        <dict>
            <key>UTTypeIdentifier</key>
            <string>net.daringfireball.markdown</string>
            <key>UTTypeDescription</key>
            <string>Markdown Document</string>
            <key>UTTypeConformsTo</key>
            <array>
                <string>public.plain-text</string>
            </array>
            <key>UTTypeTagSpecification</key>
            <dict>
                <key>public.filename-extension</key>
                <array>
                    <string>md</string>
                    <string>markdown</string>
                </array>
            </dict>
        </dict>
    </array>
</dict>
</plist>
PLIST

echo "Bundled: $APP_DIR (v${APP_VERSION})"
ls -lh "$APP_DIR/Contents/MacOS/Folio"
