#!/usr/bin/env bash
# Runs on a Mac at GitHub: the App Store archive of the iPhone app, as far as it can be made without the owner's keys.
# Used by .github/workflows/appstore.yml, which signs it afterwards. BUILD=<whole number> replaces the build number.
# Xcode cannot sign the archive itself here: that asks for a development profile, and an account without a registered phone has none.
# So it is built unsigned, and signed for the store when it is exported.
set -euo pipefail
cd "$(dirname "$0")/.."
group=group.app.waqti.thameen out=Waqti.xcarchive; app=$out/Products/Applications/Waqti.app
case "${BUILD:-}" in *[!0-9]*) echo "::error::the build number must be a whole number"; exit 1;; esac
say() { echo "$(date -u +%T) $*"; }
say building; xcodebuild archive -project ios/Waqti.xcodeproj -scheme Waqti -configuration Release -destination 'generic/platform=iOS' -archivePath $out -derivedDataPath dd \
  CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO WAQTI_APP_GROUP=$group ${BUILD:+CURRENT_PROJECT_VERSION=$BUILD} > archive.txt 2>&1 || { grep -E "error:" archive.txt | sort -u | head -40; exit 1; }
say built

# The widget shows today's reading through a group shared with the app. Export reads that wish from the signature, so an unsigned archive would lose it.
sed "s/\$(WAQTI_APP_GROUP)/$group/" ios/Configuration/Sharing.entitlements > sharing.entitlements; plutil -convert xml1 sharing.entitlements
for part in "$app"/PlugIns/*.appex; do codesign --force --sign - --entitlements sharing.entitlements "$part"; done
cp sharing.entitlements app.entitlements
/usr/libexec/PlistBuddy -c 'Add :aps-environment string production' app.entitlements
plutil -convert xml1 app.entitlements
codesign --force --sign - --entitlements app.entitlements "$app"
say signed; python3 scripts/archive.py "$app"
