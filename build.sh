#!/bin/sh
# Builds "build/Mental Menubar.app", a universal app for Apple Silicon and Intel.
#
#   ./build.sh               build and sign
#   ./build.sh --install     also copy it to /Applications
#   ./build.sh --release     also notarize, staple and zip it into dist/
#
# Signing: MACOS_SIGN_IDENTITY picks the identity. Without it, the first
# Developer ID Application identity in the keychain is used, and without one
# of those the app is signed ad hoc. A Developer ID build keeps its
# Accessibility grant across rebuilds; an ad hoc build asks again every time.
#
# Notarizing (--release) needs an App Store Connect API key:
#   MACOS_NOTARY_KEY_PATH   path to the AuthKey_<id>.p8 file
#   MACOS_NOTARY_KEY_ID     its key id
#   MACOS_NOTARY_ISSUER     its issuer id
set -e
cd "$(dirname "$0")"

NAME="Mental Menubar"
EXE=MentalMenubar
BUNDLE_ID=com.ampliflare.mentalmenubar
VERSION=$(cat VERSION)
APP="build/$NAME.app"
MIN_MACOS=14.0

INSTALL=false
RELEASE=false
for arg in "$@"; do
  case "$arg" in
    --install) INSTALL=true ;;
    --release) RELEASE=true ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/obj

for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "$arch-apple-macos$MIN_MACOS" Sources/main.swift -o "build/obj/$EXE-$arch"
done
lipo -create "build/obj/$EXE-arm64" "build/obj/$EXE-x86_64" -output "$APP/Contents/MacOS/$EXE"

if [ -d Resources ]; then
  cp -R Resources/. "$APP/Contents/Resources/"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundleDisplayName</key><string>$NAME</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>$EXE</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>$MIN_MACOS</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>© 2026 Ampliflare. MIT License.</string>
</dict>
</plist>
PLIST

IDENTITY="${MACOS_SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/Developer ID Application/ { print $2; exit }')}"
if [ -n "$IDENTITY" ]; then
  # Hardened runtime and a secure timestamp are what notarizing asks for.
  codesign --force --options runtime --timestamp -s "$IDENTITY" "$APP"
else
  echo "No Developer ID found, signing ad hoc" >&2
  codesign --force -s - "$APP"
fi
codesign --verify --strict "$APP"
echo "Built $APP ($VERSION)"

if $RELEASE; then
  : "${MACOS_NOTARY_KEY_PATH:?set MACOS_NOTARY_KEY_PATH, see the top of build.sh}"
  : "${MACOS_NOTARY_KEY_ID:?}" "${MACOS_NOTARY_ISSUER:?}"
  [ -n "$IDENTITY" ] || { echo "A release needs a Developer ID identity" >&2; exit 1; }
  mkdir -p dist
  ZIP="dist/Mental-Menubar-$VERSION.zip"
  rm -f "$ZIP" "$ZIP.sha256"
  ditto -c -k --keepParent "$APP" build/notarize.zip
  xcrun notarytool submit build/notarize.zip --wait \
    --key "$MACOS_NOTARY_KEY_PATH" --key-id "$MACOS_NOTARY_KEY_ID" --issuer "$MACOS_NOTARY_ISSUER"
  xcrun stapler staple "$APP"
  spctl --assess --type execute --verbose "$APP"
  # Zip again so the download carries the stapled ticket and opens offline.
  ditto -c -k --keepParent "$APP" "$ZIP"
  (cd dist && shasum -a 256 "$(basename "$ZIP")" > "$(basename "$ZIP").sha256")
  echo "Released $ZIP"
fi

if $INSTALL; then
  rm -rf "/Applications/$NAME.app"
  cp -R "$APP" /Applications/
  echo "Installed /Applications/$NAME.app"
fi
