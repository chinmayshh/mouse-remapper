#!/bin/zsh
# Builds MouseRemapper.app from the SwiftPM release binary and ad-hoc signs it.
# Usage:
#   ./Scripts/build-app.sh             -> build/MouseRemapper.app
#   INSTALL=1 ./Scripts/build-app.sh   -> also copies to /Applications
#   CODE_SIGN_IDENTITY="Apple Development: you@example.com" ./Scripts/build-app.sh
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="MouseRemapper"
BUILD_DIR="build"
APP_PATH="$BUILD_DIR/$APP_NAME.app"
# Default: ad-hoc ("-"). A stable identity (your Apple certificate, or the local
# self-signed cert from Scripts/make-local-signing-cert.sh) keeps TCC grants
# across rebuilds — pass it explicitly, e.g.
# CODE_SIGN_IDENTITY="Mouse Remapper Local" ./Scripts/build-app.sh
SIGN_IDENTITY="${CODE_SIGN_IDENTITY:--}"

# Prefer a Homebrew Swift toolchain if present (some CLT-only setups have a broken
# system SwiftPM); otherwise use the default `swift` (Xcode / CLT).
if [[ -x /opt/homebrew/opt/swift/bin/swift ]]; then
  SWIFT_BIN=/opt/homebrew/opt/swift/bin/swift
  export SDKROOT="${SDKROOT:-$(xcrun --show-sdk-path 2>/dev/null)}"
else
  SWIFT_BIN=swift
fi
echo "==> $SWIFT_BIN build -c release"
"$SWIFT_BIN" build -c release
BIN_PATH="$("$SWIFT_BIN" build -c release --show-bin-path)/$APP_NAME"

echo "==> Assembling $APP_PATH"
rm -rf "$APP_PATH"
mkdir -p "$APP_PATH/Contents/MacOS" "$APP_PATH/Contents/Resources"
cp "$BIN_PATH" "$APP_PATH/Contents/MacOS/$APP_NAME"
cp "Resources/Info.plist" "$APP_PATH/Contents/Info.plist"
printf 'APPL????' > "$APP_PATH/Contents/PkgInfo"

echo "==> Signing (identity: $SIGN_IDENTITY)"
# TCC (Accessibility/Input Monitoring) permissions are keyed to the code-signature
# identity. Ad-hoc signing produces a new identity hash on every rebuild, resetting
# grants each time. The persistent local identity (or your Apple certificate) avoids that.
xattr -cr "$APP_PATH" 2>/dev/null || true
codesign --force --deep --timestamp=none --sign "$SIGN_IDENTITY" "$APP_PATH"
codesign --verify --verbose "$APP_PATH" || true

if [[ "${INSTALL:-0}" == "1" ]]; then
  echo "==> Installing to /Applications"
  rm -rf "/Applications/$APP_NAME.app"
  cp -R "$APP_PATH" "/Applications/$APP_NAME.app"
  echo "Installed. Launch it from /Applications (required for launch-at-login and stable TCC grants)."
else
  echo "Built: $APP_PATH"
  echo "Run it with:  open \"$APP_PATH\""
  echo "Or install:   INSTALL=1 ./Scripts/build-app.sh"
fi
