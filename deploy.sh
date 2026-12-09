#!/usr/bin/env bash
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
DERIVED_DATA="$REPO_DIR/build/DerivedData"
APP_DST="/Applications/Hermes.app"
SIGN_IDENTITY="${HERMES_SIGN_IDENTITY:-62255425B61AD0487E66C097CA4DE1299C330B92}"

cd "$REPO_DIR"

if command -v xcodegen >/dev/null 2>&1 && { [[ ! -d "$REPO_DIR/Hermes.xcodeproj" ]] || [[ "$REPO_DIR/project.yml" -nt "$REPO_DIR/Hermes.xcodeproj/project.pbxproj" ]]; }; then
  echo "==> Regenerating Hermes.xcodeproj via xcodegen..."
  xcodegen generate
fi

echo "==> Building Hermes (Release arm64)..."
xcodebuild \
  -project Hermes.xcodeproj \
  -scheme Hermes \
  -destination 'platform=macOS,arch=arm64' \
  -configuration Release \
  -derivedDataPath "$DERIVED_DATA" \
  CODE_SIGNING_ALLOWED=NO \
  build

APP_SRC="$DERIVED_DATA/Build/Products/Release/Hermes.app"
if [[ ! -d "$APP_SRC" ]]; then
  echo "ERROR: Built app not found at $APP_SRC" >&2
  exit 1
fi

echo "==> Stopping running Hermes..."
pkill -x Hermes 2>/dev/null || true
sleep 0.5

echo "==> Staging new bundle to ${APP_DST}.new..."
APP_NEW="${APP_DST}.new"
APP_OLD="${APP_DST}.old"
rm -rf "$APP_NEW" "$APP_OLD"
ditto "$APP_SRC" "$APP_NEW"

echo "==> Signing $APP_NEW with stable identity ($SIGN_IDENTITY)..."
codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_NEW"

echo "==> Verifying signature..."
codesign --verify --deep --strict "$APP_NEW"
codesign -d -r - "$APP_NEW" 2>&1 | sed 's/^/    /'

echo "==> Swapping into $APP_DST..."
if [[ -d "$APP_DST" ]]; then
  mv "$APP_DST" "$APP_OLD"
fi
mv "$APP_NEW" "$APP_DST"
rm -rf "$APP_OLD"

# Remove the build-tree .app copy and hide build/ from Spotlight so macOS never shows two Hermes apps.
touch "$REPO_DIR/build/.metadata_never_index"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$APP_SRC" 2>/dev/null || true
rm -rf "$APP_SRC"

echo "==> Launching $APP_DST..."
open -a "$APP_DST"
echo "==> Done."
