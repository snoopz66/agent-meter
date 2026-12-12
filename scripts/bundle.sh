#!/bin/bash
# Build AgentMeter and wrap it in build/AgentMeter.app, signed ad hoc.
#   scripts/bundle.sh [release|debug]
set -euo pipefail
cd "$(dirname "$0")/.."

config=${1:-release}
swift build -c "$config" --product AgentMeter
bin=$(swift build -c "$config" --show-bin-path)

app=build/AgentMeter.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/AgentMeter" "$app/Contents/MacOS/AgentMeter"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
mkdir -p "$app/Contents/Resources/Marks"
cp Resources/Marks/*.svg "$app/Contents/Resources/Marks/"

codesign --force --sign - "$app"
echo "$app"
