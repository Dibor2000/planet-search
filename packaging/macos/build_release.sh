#!/usr/bin/env bash
set -euo pipefail

VERSION="1.0.0"
SKIP_CI="false"
BIGSUR="false"
DOWNLOAD_BASE_URL="https://github.com/Dibor2000/planet-search/releases/download"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --skip-ci)
      SKIP_CI="true"
      shift
      ;;
    --bigsur)
      BIGSUR="true"
      shift
      ;;
    --download-base-url)
      if [[ $# -lt 2 ]]; then
        echo "ERROR: --download-base-url requires a value" >&2
        exit 1
      fi
      DOWNLOAD_BASE_URL="${2%/}"
      shift 2
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
CORE_DIR="$REPO_ROOT/packages/core"
DESKTOP_DIR="$REPO_ROOT/apps/desktop"
OUT_DIR="$SCRIPT_DIR/output"
APP_BUNDLE="$DESKTOP_DIR/build/macos/Build/Products/Release/Patent Search.app"
PBXPROJ="$DESKTOP_DIR/macos/Runner.xcodeproj/project.pbxproj"
PODFILE="$DESKTOP_DIR/macos/Podfile"

if [[ "$BIGSUR" == "true" ]]; then
  TARGET_DEPLOYMENT="11.0"
  DMG_FILENAME="PatentSearch-${VERSION}-macOS-BigSur.dmg"
  MANIFEST_FILENAME="update_manifest_macos_bigsur.json"
  DMG_VOLNAME="Patent Search (Big Sur)"
  CHANGELOG_RU="Релиз Patent Search Desktop для macOS 11 Big Sur (Universal: Intel + Apple Silicon)."
  CHANGELOG_EN="Patent Search Desktop release for macOS 11 Big Sur (Universal: Intel + Apple Silicon)."
else
  TARGET_DEPLOYMENT="12.0"
  DMG_FILENAME="PatentSearch-${VERSION}-macOS.dmg"
  MANIFEST_FILENAME="update_manifest_macos.json"
  DMG_VOLNAME="Patent Search"
  CHANGELOG_RU="Релиз Patent Search Desktop для macOS 12+."
  CHANGELOG_EN="Patent Search Desktop release for macOS 12+."
fi

OUT_DMG="$OUT_DIR/$DMG_FILENAME"
MANIFEST="$OUT_DIR/$MANIFEST_FILENAME"

STAGING=""
PBXPROJ_BACKUP=""
PODFILE_BACKUP=""

cleanup() {
  if [[ -n "$PBXPROJ_BACKUP" && -f "$PBXPROJ_BACKUP" ]]; then
    cp "$PBXPROJ_BACKUP" "$PBXPROJ"
    rm -f "$PBXPROJ_BACKUP"
  fi
  if [[ -n "$PODFILE_BACKUP" && -f "$PODFILE_BACKUP" ]]; then
    cp "$PODFILE_BACKUP" "$PODFILE"
    rm -f "$PODFILE_BACKUP"
  fi
  if [[ -n "$STAGING" && -d "$STAGING" ]]; then
    rm -rf "$STAGING"
  fi
}
trap cleanup EXIT

if [[ "$BIGSUR" == "true" ]]; then
  echo "==> Configuring macOS ${TARGET_DEPLOYMENT} (Big Sur) deployment target"
  PBXPROJ_BACKUP="$(mktemp)"
  cp "$PBXPROJ" "$PBXPROJ_BACKUP"
  sed -i '' 's/MACOSX_DEPLOYMENT_TARGET = 12\.0;/MACOSX_DEPLOYMENT_TARGET = 11.0;/g' "$PBXPROJ"

  if [[ -f "$PODFILE" ]]; then
    PODFILE_BACKUP="$(mktemp)"
    cp "$PODFILE" "$PODFILE_BACKUP"
    sed -i '' "s/platform :osx, '12\.0'/platform :osx, '11.0'/g" "$PODFILE"
  fi

  export MACOSX_DEPLOYMENT_TARGET="11.0"
  rm -f "$CORE_DIR/pubspec.lock" "$DESKTOP_DIR/pubspec.lock"
fi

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
elif [[ "$BIGSUR" == "true" ]]; then
  echo "==> Big Sur: resolving packages & generating l10n"
  (
    cd "$CORE_DIR"
    dart pub get
  )
  (
    cd "$DESKTOP_DIR"
    flutter pub get
    flutter gen-l10n
  )
fi

echo "==> Building Flutter macOS Release (target: ${TARGET_DEPLOYMENT})"
(
  cd "$DESKTOP_DIR"
  flutter config --enable-macos-desktop
  flutter build macos --release
)

if [[ ! -d "$APP_BUNDLE" ]]; then
  echo "ERROR: Expected app bundle not found at: $APP_BUNDLE" >&2
  exit 1
fi

echo "==> Verifying built bundle metadata"
echo "    LSMinimumSystemVersion: $(defaults read "$APP_BUNDLE/Contents/Info.plist" LSMinimumSystemVersion)"
lipo -info "$APP_BUNDLE/Contents/MacOS/Patent Search" || true
echo "    FLTEnableImpeller: $(defaults read "$APP_BUNDLE/Contents/Info.plist" FLTEnableImpeller || echo 'unset')"
find "$APP_BUNDLE/Contents/Frameworks" -name '*.dylib' -exec lipo -info {} + 2>/dev/null || true

ENTITLEMENTS="$DESKTOP_DIR/macos/Runner/Release.entitlements"
echo "==> Signing app bundle with Hardened Runtime"
if [[ -n "${APPLE_SIGN_IDENTITY:-}" ]]; then
  echo "    Using Developer ID identity: $APPLE_SIGN_IDENTITY"
  codesign --force --deep --timestamp --options runtime \
    --entitlements "$ENTITLEMENTS" \
    --sign "$APPLE_SIGN_IDENTITY" \
    "$APP_BUNDLE"
else
  echo "    Using ad-hoc signature with Hardened Runtime (no APPLE_SIGN_IDENTITY set)"
  codesign --force --deep --options runtime \
    --entitlements "$ENTITLEMENTS" \
    --sign - \
    "$APP_BUNDLE"
fi
codesign -dv --verbose=2 "$APP_BUNDLE" 2>&1 || true

echo "==> Packaging DMG: $OUT_DMG"
mkdir -p "$OUT_DIR"
rm -f "$OUT_DMG"

STAGING="$(mktemp -d)"
cp -R "$APP_BUNDLE" "$STAGING/Patent Search.app"
ln -s /Applications "$STAGING/Applications"

cat > "$STAGING/КАК_ОТКРЫТЬ.txt" <<'GUIDE'
Patent Search Desktop — как открыть приложение на macOS

1. Перетащите «Patent Search.app» в папку «Applications» (Программы).
   Не запускайте приложение прямо из открытого образа диска (.dmg).

2. Так как тестовая сборка не подписана платным сертификатом Apple Developer,
   при первом запуске macOS покажет предупреждение Gatekeeper.
   Чтобы открыть приложение один раз:
   - Откройте папку «Программы» (Applications).
   - Нажмите ПРАВОЙ кнопкой мыши (или Control + клик) по «Patent Search».
   - Выберите «Открыть», затем снова нажмите «Открыть» в появившемся окне.

   Если macOS всё ещё блокирует запуск:
   - Откройте «Системные настройки» → «Защита и безопасность» → «Основные».
   - Нажмите «Всё равно открыть» напротив сообщения про «Patent Search».

   Либо выполните одну команду в Терминале (если перенесли в /Applications):
   xattr -dr com.apple.quarantine "/Applications/Patent Search.app"
GUIDE

hdiutil create \
  -volname "$DMG_VOLNAME" \
  -srcfolder "$STAGING" \
  -ov \
  -format UDZO \
  "$OUT_DMG"

if [[ -n "${APPLE_SIGN_IDENTITY:-}" ]]; then
  codesign --force --timestamp --sign "$APPLE_SIGN_IDENTITY" "$OUT_DMG"
  if [[ -n "${APPLE_ID:-}" && -n "${APPLE_TEAM_ID:-}" && -n "${APPLE_APP_PASSWORD:-}" ]]; then
    echo "==> Submitting DMG for Apple notarization"
    xcrun notarytool submit "$OUT_DMG" \
      --apple-id "$APPLE_ID" \
      --team-id "$APPLE_TEAM_ID" \
      --password "$APPLE_APP_PASSWORD" \
      --wait
    xcrun stapler staple "$OUT_DMG"
  fi
fi

SHA256="$(shasum -a 256 "$OUT_DMG" | awk '{print $1}')"
SIZE_BYTES="$(stat -f%z "$OUT_DMG")"
RELEASE_DATE="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

cat > "$MANIFEST" <<EOF
{
  "version": "${VERSION}",
  "platform": "macos",
  "minOsVersion": "${TARGET_DEPLOYMENT}",
  "releaseDate": "${RELEASE_DATE}",
  "changelogRu": "${CHANGELOG_RU}",
  "changelogEn": "${CHANGELOG_EN}",
  "downloadUrl": "${DOWNLOAD_BASE_URL}/v${VERSION}/${DMG_FILENAME}",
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
