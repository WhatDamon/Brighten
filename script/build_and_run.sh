#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="Brighten"
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_CONFIGURATION="${CONFIGURATION:-Debug}"
BUILD_ROOT="$PROJECT_ROOT/DerivedData"
APP_BUNDLE="$PROJECT_ROOT/dist/$APP_NAME.app"

case "$MODE" in
    run|--build-only|--debug|--logs|--telemetry|--verify) ;;
    *) echo "usage: $0 [run|--build-only|--debug|--logs|--telemetry|--verify]" >&2; exit 2 ;;
esac

cd "$PROJECT_ROOT"
if [[ "$MODE" != "--build-only" ]]; then
    pkill -x "$APP_NAME" >/dev/null 2>&1 || true
    for attempt in {1..40}; do
        pgrep -x "$APP_NAME" >/dev/null || break
        sleep 0.2
    done
    if pgrep -x "$APP_NAME" >/dev/null; then
        echo "$APP_NAME is still restoring display settings; retry after it exits." >&2
        exit 1
    fi
fi

xcodebuild build -quiet \
    -project "$PROJECT_ROOT/Brighten.xcodeproj" \
    -scheme "$APP_NAME" \
    -configuration "$BUILD_CONFIGURATION" \
    -destination 'platform=macOS' \
    -derivedDataPath "$BUILD_ROOT"

# Publish the complete Xcode-built bundle; Xcode owns icons, plist, embedded
# frameworks and signing. Replacing it removes stale prototype build resources.
mkdir -p "$PROJECT_ROOT/dist"
STAGED_BUNDLE="$(mktemp -d "$PROJECT_ROOT/dist/.brighten-stage.XXXXXX")"
trap 'rm -rf "$STAGED_BUNDLE"' EXIT
/usr/bin/ditto "$BUILD_ROOT/Build/Products/$BUILD_CONFIGURATION/$APP_NAME.app" "$STAGED_BUNDLE/$APP_NAME.app"
rm -rf "$APP_BUNDLE"
mv "$STAGED_BUNDLE/$APP_NAME.app" "$APP_BUNDLE"

case "$MODE" in
    --build-only)
        echo "Built $APP_BUNDLE"
        ;;
    --debug)
        lldb -- "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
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
