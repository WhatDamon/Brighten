#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="Brighten"
BUNDLE_ID="dev.brighten.app"
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_BUNDLE="$PROJECT_ROOT/dist/$APP_NAME.app"
CONTENTS="$APP_BUNDLE/Contents"
ICON_INFO="$PROJECT_ROOT/.build/app-icon-info.plist"

case "$MODE" in
    run|--debug|--logs|--telemetry|--verify) ;;
    *) echo "usage: $0 [run|--debug|--logs|--telemetry|--verify]" >&2; exit 2 ;;
esac

cd "$PROJECT_ROOT"
pkill -x "$APP_NAME" >/dev/null 2>&1 || true
for attempt in {1..40}; do
    pgrep -x "$APP_NAME" >/dev/null || break
    sleep 0.2
done
if pgrep -x "$APP_NAME" >/dev/null; then
    echo "$APP_NAME is still restoring display settings; retry after it exits." >&2
    exit 1
fi
swift build
BUILD_DIRECTORY="$(swift build --show-bin-path)"
mkdir -p "$CONTENTS/MacOS"
cp "$BUILD_DIRECTORY/$APP_NAME" "$CONTENTS/MacOS/$APP_NAME"
mkdir -p "$CONTENTS/Resources"
cp "$PROJECT_ROOT/LICENSE" "$CONTENTS/Resources/LICENSE"
cp "$PROJECT_ROOT/LICENSE-THIRD-PARTY" "$CONTENTS/Resources/LICENSE-THIRD-PARTY"

cat > "$CONTENTS/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>$APP_NAME</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleName</key><string>$APP_NAME</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST

# Compile the editable Icon Composer source, preserving layered appearances and
# generating the .icns fallback. Use actool's metadata rather than guessing keys.
xcrun actool "$PROJECT_ROOT/Resources/Brighten.icon" \
    --compile "$CONTENTS/Resources" \
    --platform macosx \
    --minimum-deployment-target 26.0 \
    --target-device mac \
    --app-icon Brighten \
    --output-partial-info-plist "$ICON_INFO" \
    --output-format human-readable-text \
    --warnings --notices
/usr/libexec/PlistBuddy -c "Merge '$ICON_INFO'" "$CONTENTS/Info.plist"

codesign --force --sign - "$APP_BUNDLE"

case "$MODE" in
    --debug)
        lldb -- "$CONTENTS/MacOS/$APP_NAME"
        ;;
    --logs|--telemetry)
        /usr/bin/open -n "$APP_BUNDLE"
        /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
        ;;
    --verify)
        /usr/bin/open -n "$APP_BUNDLE"
        for attempt in 1 2 3 4 5; do
            if pgrep -x "$APP_NAME" >/dev/null; then
                echo "$APP_BUNDLE is running"
                exit 0
            fi
            sleep 1
        done
        echo "$APP_NAME did not start" >&2
        exit 1
        ;;
    run)
        /usr/bin/open -n "$APP_BUNDLE"
        ;;
esac
