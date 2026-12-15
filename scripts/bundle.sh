#!/bin/bash
# Build AgentMeter and wrap it in build/AgentMeter.app.
#   scripts/bundle.sh [release|debug]
# A release build runs on Apple silicon and Intel. SIGN_IDENTITY selects the signature:
# "-" (the default) signs ad hoc. A "Developer ID Application: …" identity signs for
# notarization.
set -euo pipefail
cd "$(dirname "$0")/.."

config=${1:-release}
identity=${SIGN_IDENTITY:--}

arch=()
if [[ $config == release ]]; then
  arch=(--arch arm64 --arch x86_64)
fi
# Bash 3.2 treats an empty array as unbound under `set -u`, hence the `+` form.
swift build -c "$config" ${arch[@]+"${arch[@]}"} --product AgentMeter
bin=$(swift build -c "$config" ${arch[@]+"${arch[@]}"} --show-bin-path)

app=build/AgentMeter.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Marks"
cp "$bin/AgentMeter" "$app/Contents/MacOS/AgentMeter"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cp Resources/Marks/*.svg "$app/Contents/Resources/Marks/"

# Hardened runtime always, so an ad hoc build behaves like a notarized one.
sign=(--force --options runtime --sign "$identity")
if [[ $identity != - ]]; then
  sign+=(--timestamp)
fi
codesign "${sign[@]}" "$app"
echo "$app"
