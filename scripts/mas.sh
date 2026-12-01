#!/bin/bash
# Build the Mac App Store edition: generate the Xcode project, archive, export a signed .pkg, and
# with --upload send it to App Store Connect, where it shows in TestFlight once processed.
#
#   ./scripts/mas.sh            → dist/mas/Landfall-<version>-<build>.pkg
#   ./scripts/mas.sh --upload   → …and upload it
#
# Signing and upload use an App Store Connect API key when there is one, so no keychain certificate
# or Xcode sign-in is needed:
#   ASC_KEY      the .p8 key      default: the one AuthKey_<id>.p8 in .appstore/ (git-ignored)
#   ASC_KEY_ID   its key ID       default: from that file name
#   ASC_ISSUER   its issuer ID    default: the first line of .appstore/issuer
# With a key, xcodebuild signs but its own upload is refused (401), so the .pkg is exported and
# altool uploads it with the same key (the approach worked out for Throttlecast).
# Without a key, the account signed in to Xcode signs and uploads.
set -euo pipefail
cd "$(dirname "$0")/.."

TEAM=4J2T5H73JM
UPLOAD=0
[ "${1:-}" = "--upload" ] && UPLOAD=1
export LANDFALL_VERSION="$(tr -d '[:space:]' < VERSION)"
export LANDFALL_BUILD="${LANDFALL_BUILD:-$(date +%Y%m%d%H%M)}"
OUT=dist/mas
ARCHIVE="$OUT/Landfall.xcarchive"
PKG="$OUT/Landfall-$LANDFALL_VERSION-$LANDFALL_BUILD.pkg"
fail() { echo "✗ $*" >&2; exit 1; }

# ── App Store Connect API key ───────────────────────────────────────────────
if [ -z "${ASC_KEY:-}" ]; then
  keys=(.appstore/AuthKey_*.p8)
  [ -e "${keys[0]}" ] && [ ${#keys[@]} -eq 1 ] && ASC_KEY="$PWD/${keys[0]}"
fi
auth=(-allowProvisioningUpdates)
if [ -n "${ASC_KEY:-}" ]; then
  ASC_KEY_ID="${ASC_KEY_ID:-$(basename "$ASC_KEY" .p8 | sed 's/^AuthKey_//')}"
  [ -z "${ASC_ISSUER:-}" ] && [ -f .appstore/issuer ] && ASC_ISSUER="$(head -1 .appstore/issuer | tr -d '[:space:]')"
  [ -n "${ASC_ISSUER:-}" ] || fail "found the API key $ASC_KEY_ID but no issuer ID: set ASC_ISSUER or put it in .appstore/issuer (App Store Connect › Users and Access › Integrations › App Store Connect API)"
  auth+=(-authenticationKeyPath "$ASC_KEY" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER")
  echo "▸ Signing with App Store Connect API key $ASC_KEY_ID"
else
  echo "▸ No API key in .appstore/: signing with the account signed in to Xcode"
fi

echo "▸ Generating Landfall.xcodeproj ($LANDFALL_VERSION, build $LANDFALL_BUILD)"
xcodegen generate --quiet
rm -rf "$OUT" && mkdir -p "$OUT"

echo "▸ Archiving (Mac App Store, sandboxed)"
xcodebuild -project Landfall.xcodeproj -scheme Landfall -configuration Release \
  -destination 'generic/platform=macOS' -archivePath "$ARCHIVE" "${auth[@]}" archive -quiet

APP="$ARCHIVE/Products/Applications/Landfall.app"
codesign -d --entitlements - --xml "$APP" 2>/dev/null | grep -q "com.apple.security.app-sandbox" \
  || fail "the archived app is not sandboxed"
[ -d "$APP/Contents/Frameworks/Sparkle.framework" ] && fail "Sparkle must not ship in the App Store build"

# xcodebuild uploads itself only with the Xcode account; with a key it exports and altool uploads.
DEST=export
[ $UPLOAD = 1 ] && [ -z "${ASC_KEY:-}" ] && DEST=upload
echo "▸ Exporting for App Store Connect ($DEST)"
cat > "$OUT/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>$DEST</string>
  <key>teamID</key><string>$TEAM</string>
  <key>signingStyle</key><string>automatic</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>uploadSymbols</key><true/>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$OUT/export" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" "${auth[@]}" -quiet

if [ "$DEST" = upload ]; then
  echo "✓ Uploaded $LANDFALL_VERSION ($LANDFALL_BUILD); it shows in TestFlight once App Store Connect has processed it"
  exit 0
fi
mv "$OUT"/export/*.pkg "$PKG"
echo "✓ $PKG"
if [ $UPLOAD = 1 ]; then
  echo "▸ Uploading with altool"
  # altool looks keys up by name in a folder: give it a private copy, removed afterwards.
  KEYDIR="$(mktemp -d)"
  trap 'rm -rf "$KEYDIR"' EXIT
  cp "$ASC_KEY" "$KEYDIR/AuthKey_$ASC_KEY_ID.p8" && chmod 600 "$KEYDIR/AuthKey_$ASC_KEY_ID.p8"
  API_PRIVATE_KEYS_DIR="$KEYDIR" xcrun altool --upload-app -f "$PKG" -t macos --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER"
  echo "✓ Uploaded $LANDFALL_VERSION ($LANDFALL_BUILD); it shows in TestFlight once App Store Connect has processed it"
fi
