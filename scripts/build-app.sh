#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

if [ -z "${DEVELOPER_DIR:-}" ] && [ -d "/Applications/Xcode.app/Contents/Developer" ]; then
    CURRENT_DEV_DIR="$(xcode-select -p 2>/dev/null || true)"
    if [[ "$CURRENT_DEV_DIR" == "/Library/Developer/CommandLineTools"* ]]; then
        export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
    fi
fi

echo "Building ScoreFinder (release)..."
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/ScoreFinder"
if [ ! -f "$BIN_PATH" ]; then
    echo "Error: compiled binary not found at $BIN_PATH" >&2
    exit 1
fi

APP_DIR="$ROOT_DIR/build/ScoreFinder.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/ScoreFinder"
chmod +x "$MACOS_DIR/ScoreFinder"

ICON_SRC="$ROOT_DIR/Sources/ScoreFinderApp/Resources/AppIcon.icns"
if [ ! -f "$ICON_SRC" ]; then
    echo "Generating app icon..."
    swift "$ROOT_DIR/scripts/generate-icon.swift"
fi
if [ -f "$ICON_SRC" ]; then
    cp "$ICON_SRC" "$RESOURCES_DIR/AppIcon.icns"
fi

cat > "$CONTENTS_DIR/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleAllowMixedLocalizations</key>
    <true/>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>ru</string>
        <string>uk</string>
    </array>
    <key>CFBundleExecutable</key>
    <string>ScoreFinder</string>
    <key>CFBundleIdentifier</key>
    <string>com.user.ScoreFinder</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>ScoreFinder</string>
    <key>CFBundleDisplayName</key>
    <string>ScoreFinder</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSDocumentsFolderUsageDescription</key>
    <string>ScoreFinder нужен доступ к выбранным папкам с нотами, PDF и изображениями для индексации и поиска.</string>
    <key>NSDesktopFolderUsageDescription</key>
    <string>ScoreFinder нужен доступ к выбранным папкам на Рабочем столе для индексации и поиска.</string>
</dict>
</plist>
EOF

if command -v codesign >/dev/null 2>&1; then
    codesign --force --deep --sign - "$APP_DIR" || true
fi

ROOT_APP="$ROOT_DIR/ScoreFinder.app"
rm -rf "$ROOT_APP"
cp -R "$APP_DIR" "$ROOT_APP"

echo "Done: $APP_DIR"
echo "Root App: $ROOT_APP"
