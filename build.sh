#!/bin/bash
# Builds "Sonder.app" for Intel and Apple silicon Macs, macOS 13 or later.
#
#   ./build.sh            private copy, using the settings in local.env if there is one
#   PUBLIC=1 ./build.sh   copy for publishing, with no feedback address in it
#
# local.env is ignored by git. It can set FEEDBACK_EMAIL.
set -euo pipefail
cd "$(dirname "$0")"
VERSION="${VERSION:-1.0}"
OUT="${OUT:-dist}"
PROJECT_PAGE="https://github.com/andrewengland19/sonder"
UPDATE_FEED="${UPDATE_FEED:-$PROJECT_PAGE/releases/latest/download/update.json}"
UPDATE_PUBLIC_KEY="${UPDATE_PUBLIC_KEY:-Sq/icBsdUuxmCKjauU9HqUlOYEpFQpm9vdVbgZEDjls=}"
FEEDBACK_EMAIL=""
if [ -z "${PUBLIC:-}" ] && [ -f local.env ]; then source ./local.env; fi

swift build -c release --arch arm64 --scratch-path .build/arm &
ARM=$!
swift build -c release --arch x86_64 --scratch-path .build/intel
wait $ARM

APP="$OUT/Sonder.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create -output "$APP/Contents/MacOS/Sonder" \
  .build/arm/arm64-apple-macosx/release/Sonder \
  .build/intel/x86_64-apple-macosx/release/Sonder
# Leaves out debug symbols, which record the builder's home folder.
strip -S -x "$APP/Contents/MacOS/Sonder" 2>/dev/null
cp Resources/questions.md Resources/AppIcon.icns "$APP/Contents/Resources/"

PLIST="$APP/Contents/Info.plist"
set_key() { plutil -insert "$1" "-${3:-string}" "$2" "$PLIST"; }
plutil -create xml1 "$PLIST"
set_key CFBundleIdentifier io.github.andrewengland19.sonder
set_key CFBundleName "Sonder"
set_key CFBundleExecutable Sonder
set_key CFBundleIconFile AppIcon
set_key CFBundlePackageType APPL
set_key CFBundleShortVersionString "$VERSION"
set_key CFBundleVersion "$VERSION"
set_key LSMinimumSystemVersion 13.0
set_key LSApplicationCategoryType public.app-category.lifestyle
set_key NSHighResolutionCapable YES bool
set_key NSMicrophoneUsageDescription "Used only while you are dictating an answer."
set_key NSSpeechRecognitionUsageDescription "Turns your spoken answers into text. On some Macs, Apple does this online."
set_key NSDocumentsFolderUsageDescription "Your journal entries are saved here."
set_key ProjectPage "$PROJECT_PAGE"
set_key UpdateFeed "$UPDATE_FEED"
set_key UpdatePublicKey "$UPDATE_PUBLIC_KEY"
set_key FeedbackEmail "$FEEDBACK_EMAIL"

# The hardened runtime stops other programs loading code into this one to use its microphone access.
codesign --force --sign - --options runtime --entitlements Resources/Sonder.entitlements "$APP" 2>/dev/null
if [ -n "${PUBLIC:-}" ] && find "$APP" -type f -exec strings -a {} + | grep -qE '/Users/[a-z]|[A-Za-z0-9._-]+@[A-Za-z0-9-]+\.(com|net|org)'; then
  rm -rf "$APP"
  echo "error: the public build contained an email address or home folder, so it was removed" >&2
  exit 1
fi
echo "Built $APP $VERSION"
