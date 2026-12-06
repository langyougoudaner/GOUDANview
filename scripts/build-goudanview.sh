#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
DIST_DIR="${PROJECT_DIR}/dist"
APP_NAME="GOUDANview"
APP_BUNDLE="${DIST_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
HELPERS_DIR="${CONTENTS_DIR}/Helpers"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"
REF_ZIP="${GOUDANVIEW_REFERENCE_ZIP:-${HOME}/Downloads/QuotaView-v0.9.9-build.4.zip}"

cd "$PROJECT_DIR"

echo "▶ Building GOUDANview (SwiftPM release, no Xcode required)…"
swift build -c release --product QuotaView
swift build -c release --product QuotaViewActivityHook

BIN_DIR="$(swift build -c release --show-bin-path)"
MAIN_BIN="${BIN_DIR}/QuotaView"
HELPER_BIN="${BIN_DIR}/QuotaViewActivityHook"
RESOURCE_BUNDLE="${BIN_DIR}/QuotaView_QuotaView.bundle"

if [[ ! -x "$MAIN_BIN" ]]; then
    echo "Missing built binary: $MAIN_BIN" >&2
    exit 1
fi

echo "▶ Assembling ${APP_BUNDLE}…"
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$HELPERS_DIR" "$RESOURCES_DIR"

cp "$MAIN_BIN" "${MACOS_DIR}/${APP_NAME}"
chmod +x "${MACOS_DIR}/${APP_NAME}"

if [[ -x "$HELPER_BIN" ]]; then
    cp "$HELPER_BIN" "${HELPERS_DIR}/QuotaViewActivityHook"
    chmod +x "${HELPERS_DIR}/QuotaViewActivityHook"
fi

if [[ -d "$RESOURCE_BUNDLE" ]]; then
    cp -R "$RESOURCE_BUNDLE" "${RESOURCES_DIR}/QuotaView_QuotaView.bundle"
fi

# Reuse pre-compiled Assets.car from the reference release zip when available so
# provider marks and settings previews render natively without Xcode actool.
if [[ -f "$REF_ZIP" ]]; then
    TMP_ASSETS="$(mktemp -d)"
    trap 'rm -rf "$TMP_ASSETS"' EXIT
    unzip -q -o "$REF_ZIP" \
        "QuotaView.app/Contents/Resources/Assets.car" \
        -d "$TMP_ASSETS" || true
    if [[ -f "${TMP_ASSETS}/QuotaView.app/Contents/Resources/Assets.car" ]]; then
        cp "${TMP_ASSETS}/QuotaView.app/Contents/Resources/Assets.car" "${RESOURCES_DIR}/Assets.car"
    fi
fi

# Install GOUDANview's custom AppIcon.icns
if [[ -f "${PROJECT_DIR}/Resources/AppIcon.icns" ]]; then
    cp "${PROJECT_DIR}/Resources/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"
fi

# Copy bundled fonts if present in Resources
if [[ -d "${PROJECT_DIR}/Resources" ]]; then
    find "${PROJECT_DIR}/Resources" -maxdepth 2 \( -name "*.ttf" -o -name "*.otf" \) -exec cp {} "${RESOURCES_DIR}/" \;
fi

cat > "${CONTENTS_DIR}/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>GOUDANview</string>
    <key>CFBundleExecutable</key>
    <string>GOUDANview</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.goudanview.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>zh-Hans</string>
        <string>en</string>
    </array>
    <key>CFBundleName</key>
    <string>GOUDANview</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleSupportedPlatforms</key>
    <array>
        <string>MacOSX</string>
    </array>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>DTPlatformName</key>
    <string>macosx</string>
    <key>DTPlatformVersion</key>
    <string>26.5</string>
    <key>DTSDKName</key>
    <string>macosx26.5</string>
    <key>DesktopSentryWorkbenchGeneration</key>
    <string>V5</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.productivity</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSAccentColorName</key>
    <string>AccentColor</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>GOUDANview 需要切换到运行 AI Agent 的终端或应用窗口。</string>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>QuotaViewDisplayBuildNumber</key>
    <string>1</string>
    <key>UTExportedTypeDeclarations</key>
    <array>
        <dict>
            <key>UTTypeIdentifier</key>
            <string>com.quotaview.agent-settings-item</string>
            <key>UTTypeConformsTo</key>
            <array>
                <string>public.data</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
PLIST

printf 'APPL????' > "${CONTENTS_DIR}/PkgInfo"

echo "▶ Ad-hoc signing ${APP_BUNDLE}…"
if [[ -x "${HELPERS_DIR}/QuotaViewActivityHook" ]]; then
    codesign --force --sign - "${HELPERS_DIR}/QuotaViewActivityHook"
fi
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

echo "✅ GOUDANview build complete!"
echo "   ${APP_BUNDLE}"
du -sh "$APP_BUNDLE"
