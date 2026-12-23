#!/bin/bash
# For the maintainer: tests, builds, signs and publishes a release.
#
#   tools/release.sh 1.1 "What changed, in a sentence or two."
#
# Needs the GitHub CLI, and the signing key in this Mac's Keychain. People installing updates see
# the notes, so write them plainly. If local.env sets FEEDBACK_EMAIL, this also makes a private
# disk image with that address in it, which is never uploaded.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${1:?usage: tools/release.sh VERSION NOTES}"
NOTES="${2:?usage: tools/release.sh VERSION NOTES}"
REPO="andrewengland19/sonder"
OUT="$PWD/dist/release-$VERSION"

fail() { echo "error: $1" >&2; exit 1; }
[[ "$VERSION" =~ ^[0-9]+(\.[0-9]+)+$ ]] || fail "the version should look like 1.2"
[ -z "$(git status --porcelain)" ] || fail "commit your changes first"
[ "$(git branch --show-current)" = main ] || fail "switch to main first"
gh release view "v$VERSION" --repo "$REPO" >/dev/null 2>&1 && fail "version $VERSION is already published"
tools/check-private.sh
swift test 2>&1 | grep -E "error:|Executed" | tail -1

signing_key() { security find-generic-password -s "Sonder update signing key" -w; }
grep -qF "$(signing_key | swift tools/sign-update.swift public)" build.sh || fail "the Keychain key doesn't match build.sh"

disk_image() { # app, image
  local stage; stage="$(mktemp -d)"
  ditto "$1" "$stage/Sonder.app"
  ln -s /Applications "$stage/Applications"
  cp "docs/Start Here.pdf" "$stage/"
  hdiutil create -quiet -ov -volname Sonder -fs HFS+ -format UDZO -srcfolder "$stage" "$2"
  rm -rf "$stage"
}

rm -rf "$OUT"
PUBLIC=1 VERSION="$VERSION" OUT="$OUT" ./build.sh | tail -1
disk_image "$OUT/Sonder.app" "$OUT/Sonder.dmg"
ditto -c -k --keepParent "$OUT/Sonder.app" "$OUT/Sonder.zip"
signing_key | swift tools/sign-update.swift release "$VERSION" "$NOTES" \
  "https://github.com/$REPO/releases/download/v$VERSION/Sonder.zip" "$OUT/Sonder.zip" > "$OUT/update.json"

if [ -f local.env ]; then
  VERSION="$VERSION" OUT="$OUT/private" ./build.sh | tail -1
  disk_image "$OUT/private/Sonder.app" "$OUT/private/Sonder.dmg"
fi

git push -q origin main
gh release create "v$VERSION" --repo "$REPO" --target main --title "Sonder $VERSION" \
  --notes "$NOTES

**To install:** download \`Sonder.dmg\` and follow the **Start Here** guide inside it. The other files are for the app's own updates." \
  "$OUT/Sonder.dmg" "$OUT/Sonder.zip" "$OUT/update.json"
