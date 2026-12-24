#!/bin/bash
# Builds, signs, notarizes, and packages a Katak release, then updates docs/appcast.xml.
# Usage: scripts/release.sh <version> <build>      e.g. scripts/release.sh 0.2.0 2
#
# One-time setup (see README, "Release"):
#   TEAM_ID         Apple Developer team with a Developer ID Application certificate
#   GITHUB_REPO     repository hosting the releases (default: faizmokh/katak)
#   NOTARY_PROFILE  notarytool keychain profile (default: katak-notary)
# Nothing is uploaded. The script prints the publishing commands at the end.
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
APP="$ARCHIVE/Products/Applications/Katak.app"
UPDATES="$OUT/updates"
ZIP="$UPDATES/Katak-$VERSION.zip"
SPARKLE=.build/SourcePackages/artifacts/sparkle/Sparkle/bin

if grep -q 'SPARKLE_PUBLIC_ED_KEY = "";' "$PROJECT"; then
  echo "error: SPARKLE_PUBLIC_ED_KEY is empty in $PROJECT. Run scripts/sparkle-key.sh first." >&2; exit 1
fi

# Sparkle compares CFBundleVersion, so the build number must increase with every release.
sed -i '' -E "s/MARKETING_VERSION = [^;]+;/MARKETING_VERSION = $VERSION;/g; s/CURRENT_PROJECT_VERSION = [^;]+;/CURRENT_PROJECT_VERSION = $BUILD;/g" "$PROJECT"

rm -rf "$ARCHIVE" "$UPDATES"; mkdir -p "$UPDATES"
xcodebuild -project Katak.xcodeproj -scheme Katak -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath .build -archivePath "$ARCHIVE" archive \
  CODE_SIGN_IDENTITY="Developer ID Application" DEVELOPMENT_TEAM="$TEAM_ID" \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO OTHER_CODE_SIGN_FLAGS="--timestamp" ONLY_ACTIVE_ARCH=NO

codesign --verify --deep --strict --verbose=2 "$APP"

# Notarize, staple the ticket to the app, then zip the stapled app for distribution.
ditto -c -k --keepParent "$APP" "$OUT/notarize.zip"
xcrun notarytool submit "$OUT/notarize.zip" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$APP"
spctl --assess --type execute --verbose=2 "$APP"
rm "$OUT/notarize.zip"
ditto -c -k --keepParent "$APP" "$ZIP"

# Extend the existing feed. The private key comes from the login keychain.
mkdir -p docs
[ -f docs/appcast.xml ] && cp docs/appcast.xml "$UPDATES/appcast.xml"
"$SPARKLE/generate_appcast" \
  --download-url-prefix "https://github.com/$GITHUB_REPO/releases/download/v$VERSION/" "$UPDATES"
cp "$UPDATES/appcast.xml" docs/appcast.xml

cat <<DONE

Built $ZIP and updated docs/appcast.xml. To publish:

  git commit -am "Release $VERSION" && git tag v$VERSION && git push --follow-tags
  gh release create v$VERSION "$ZIP" --repo $GITHUB_REPO --title "Katak - Eat the Frog $VERSION" --generate-notes

Upload the zip before pushing the appcast, or push both together.
DONE
