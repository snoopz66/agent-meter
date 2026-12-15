#!/bin/bash
# Build build/AgentMeter-<version>.dmg and its SHA-256 file. The version comes from
# Resources/Info.plist.
#   scripts/release.sh
#
# Ad hoc by default: users must allow the app once in Privacy & Security.
# For a DMG that opens without a warning, set both:
#   SIGN_IDENTITY="Developer ID Application: <name> (<team id>)"
#   NOTARY_PROFILE=<profile>   # made once with `xcrun notarytool store-credentials`
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)
identity=${SIGN_IDENTITY:--}
profile=${NOTARY_PROFILE:-}

if [[ -n $profile && $identity == - ]]; then
  echo "NOTARY_PROFILE needs a Developer ID identity in SIGN_IDENTITY." >&2
  exit 1
fi

app=$(scripts/bundle.sh release | tail -n 1)
dmg=build/AgentMeter-$version.dmg

# The DMG window shows the app beside a link to /Applications.
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
cp -R "$app" "$stage/"
ln -s /Applications "$stage/Applications"
hdiutil create -volname "Agent Meter $version" -srcfolder "$stage" -format UDZO -ov -quiet "$dmg"

if [[ $identity != - ]]; then
  codesign --force --timestamp --sign "$identity" "$dmg"
fi

# One submission covers the DMG and the app in it. The ticket is stapled to the DMG.
# A copied app finds its ticket online.
if [[ -n $profile ]]; then
  xcrun notarytool submit "$dmg" --keychain-profile "$profile" --wait
  xcrun stapler staple "$dmg"
fi

(cd build && shasum -a 256 "${dmg##*/}" >"${dmg##*/}.sha256")
echo "$dmg"
