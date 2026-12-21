#!/usr/bin/env bash
set -euo pipefail

VERSION="1.0.0"
SKIP_CI="false"
for arg in "$@"; do
  case "$arg" in
    --skip-ci) SKIP_CI="true" ;;
    *) echo "Unknown argument: $arg" >&2; exit 1 ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
CORE_DIR="$REPO_ROOT/packages/core"
DESKTOP_DIR="$REPO_ROOT/apps/desktop"
OUT_DIR="$SCRIPT_DIR/output"
APP_BUNDLE="$DESKTOP_DIR/build/macos/Build/Products/Release/Patent Search.app"
OUT_DMG="$OUT_DIR/PatentSearch-${VERSION}-macOS.dmg"
MANIFEST="$OUT_DIR/update_manifest_macos.json"

if [[ "$SKIP_CI" != "true" ]]; then
  echo "==> core: dart pub get / analyze / test"
  (
    cd "$CORE_DIR"
    dart pub get
    dart analyze
    dart test
  )

  echo "==> desktop: flutter pub get / gen-l10n / analyze / test"
  (
    cd "$DESKTOP_DIR"
    flutter pub get
    flutter gen-l10n
    flutter analyze
    flutter test -r expanded
  )
fi

echo "==> Building Flutter macOS Release"
(
  cd "$DESKTOP_DIR"
  flutter config --enable-macos-desktop
  flutter build macos --release
)

if [[ ! -d "$APP_BUNDLE" ]]; then
  echo "ERROR: Expected app bundle not found at: $APP_BUNDLE" >&2
  exit 1
fi

echo "==> Packaging DMG: $OUT_DMG"
mkdir -p "$OUT_DIR"
rm -f "$OUT_DMG"

STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT

cp -R "$APP_BUNDLE" "$STAGING/Patent Search.app"
ln -s /Applications "$STAGING/Applications"

hdiutil create \
  -volname "Patent Search" \
  -srcfolder "$STAGING" \
  -ov \
  -format UDZO \
  "$OUT_DMG"

SHA256="$(shasum -a 256 "$OUT_DMG" | awk '{print $1}')"
SIZE_BYTES="$(stat -f%z "$OUT_DMG")"
RELEASE_DATE="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

cat > "$MANIFEST" <<EOF
{
  "version": "${VERSION}",
  "platform": "macos",
  "releaseDate": "${RELEASE_DATE}",
  "changelogRu": "Релиз Patent Search Desktop для macOS.",
  "changelogEn": "Patent Search Desktop release for macOS.",
  "downloadUrl": "https://releases.example.com/patent-search/v${VERSION}/PatentSearch-${VERSION}-macOS.dmg",
  "sha256": "${SHA256}",
  "sizeBytes": ${SIZE_BYTES},
  "mandatory": false,
  "minSupportedVersion": "${VERSION}"
}
EOF

echo "==> Release artifact: $OUT_DMG"
echo "==> Size (bytes):     $SIZE_BYTES"
echo "==> SHA-256:          $SHA256"
echo "==> Update manifest:  $MANIFEST"
