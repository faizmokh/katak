#!/bin/bash
# Builds, signs, notarizes, and packages a Katak release, then updates docs/appcast.xml.
# Usage: scripts/release.sh <version> <build>      e.g. scripts/release.sh 0.2.0 2
#
# One-time setup (see AGENTS.md, "Release"):
#   TEAM_ID         Apple Developer team with a Developer ID Application certificate
#   GITHUB_REPO     repository hosting the releases (default: faizmokh/katak)
#   NOTARY_PROFILE  notarytool keychain profile (default: katak-notary)
# Only Apple receives the notarization upload. GitHub publishing is manual.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:?usage: scripts/release.sh <version> <build>}"
BUILD="${2:?usage: scripts/release.sh <version> <build>}"
: "${TEAM_ID:?set TEAM_ID to your Apple Developer team ID}"
GITHUB_REPO="${GITHUB_REPO:-faizmokh/katak}"
NOTARY_PROFILE="${NOTARY_PROFILE:-katak-notary}"

PROJECT=Katak.xcodeproj/project.pbxproj
OUT=.build/release
ARCHIVE="$OUT/Katak.xcarchive"
EXPORT="$OUT/export"
APP="$EXPORT/Katak.app"
UPDATES="$OUT/updates"
ZIP="$UPDATES/Katak-$VERSION.zip"
SPARKLE=.build/SourcePackages/artifacts/sparkle/Sparkle/bin

fail() { echo "error: $*" >&2; exit 1; }
[[ "$VERSION" =~ ^[0-9]+(\.[0-9]+){1,2}$ ]] || fail "Expected a version such as 0.1.0."
[[ "$BUILD" =~ ^[1-9][0-9]*$ ]] || fail "Expected a positive integer build number."
FEED=docs/appcast.xml
if [ -f "$FEED" ]; then
  conflicts=$(xmllint --xpath "count(/rss/channel/item[*[local-name()='version'] >= $BUILD or *[local-name()='shortVersionString'] = '$VERSION'])" "$FEED")
  [ "$conflicts" = 0 ] || fail "Use a new version and a build above all previous appcast entries."
fi
if [ ! -x "$SPARKLE/generate_keys" ]; then
  xcodebuild -project Katak.xcodeproj -scheme Katak -derivedDataPath .build -resolvePackageDependencies
fi
KEY=$("$SPARKLE/generate_keys" -p) || fail "Restore the Sparkle signing key in Keychain."
grep -Fq "SPARKLE_PUBLIC_ED_KEY = \"$KEY\";" "$PROJECT" || fail "Sparkle key mismatch. Check your key backup."
security find-identity -v -p codesigning | grep -F 'Developer ID Application:' | grep -F "($TEAM_ID)" >/dev/null ||
  fail "Install a Developer ID Application identity for $TEAM_ID."
xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null

# Sparkle compares CFBundleVersion, so the build number must increase with every release.
sed -i '' -E "s/MARKETING_VERSION = [^;]+;/MARKETING_VERSION = $VERSION;/g; s/CURRENT_PROJECT_VERSION = [^;]+;/CURRENT_PROJECT_VERSION = $BUILD;/g" "$PROJECT"

rm -rf "$ARCHIVE" "$UPDATES"; mkdir -p "$UPDATES"
xcodebuild -project Katak.xcodeproj -scheme Katak -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath .build -archivePath "$ARCHIVE" archive \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Developer ID Application" DEVELOPMENT_TEAM="$TEAM_ID" \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO OTHER_CODE_SIGN_FLAGS="--timestamp" ONLY_ACTIVE_ARCH=NO

# Export signs embedded Sparkle helpers that can remain ad hoc in the archive.
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$EXPORT" \
  -exportOptionsPlist scripts/ExportOptions.plist
codesign --verify --deep --strict --verbose=2 "$APP"
[ "$(plutil -extract SUPublicEDKey raw "$APP/Contents/Info.plist")" = "$KEY" ] || fail "Archive has the wrong Sparkle key."

# Notarize, staple the ticket to the app, then zip the stapled app for distribution.
ditto -c -k --keepParent "$APP" "$OUT/notarize.zip"
RESULT="$OUT/notarization.json"
xcrun notarytool submit "$OUT/notarize.zip" --keychain-profile "$NOTARY_PROFILE" \
  --wait --output-format json > "$RESULT" || {
    cat "$RESULT" >&2
    fail "Notarization request failed."
  }
cat "$RESULT"
if [ "$(plutil -extract status raw "$RESULT")" != Accepted ]; then
  ID=$(plutil -extract id raw "$RESULT")
  xcrun notarytool log "$ID" --keychain-profile "$NOTARY_PROFILE" >&2
  fail "Apple did not accept submission $ID. Skipping stapling."
fi
xcrun stapler staple "$APP"
spctl --assess --type execute --verbose=2 "$APP"
rm "$OUT/notarize.zip"
ditto -c -k --keepParent "$APP" "$ZIP"

# Extend the existing feed. The private key comes from the login keychain.
mkdir -p docs
[ -f docs/appcast.xml ] && cp docs/appcast.xml "$UPDATES/appcast.xml"
PREFIX="https://github.com/$GITHUB_REPO/releases/download/v$VERSION/"
"$SPARKLE/generate_appcast" --download-url-prefix "$PREFIX" "$UPDATES"
SIGNATURE=$(xmllint --xpath "string(/rss/channel/item[*[local-name()='version'] = '$BUILD']/enclosure[@url='${PREFIX}Katak-$VERSION.zip']/@*[local-name()='edSignature'])" "$UPDATES/appcast.xml")
[ -n "$SIGNATURE" ] || fail "Missing signed enclosure for build $BUILD."
"$SPARKLE/sign_update" --verify "$ZIP" "$SIGNATURE"
cp "$UPDATES/appcast.xml" docs/appcast.xml

cat <<DONE

Built $ZIP and updated docs/appcast.xml. To publish:

  git add "$PROJECT" docs/appcast.xml
  git commit -m "Release $VERSION"
  git tag v$VERSION
  git push origin refs/tags/v$VERSION
  gh release create v$VERSION "$ZIP" --repo $GITHUB_REPO --verify-tag --title "Katak - Eat the Frog $VERSION" --generate-notes
  git push origin main

Push main only after the release zip is available.
DONE
