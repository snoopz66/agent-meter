#!/bin/bash
# Build a release bundle, copy it to ~/Applications and start it.
set -euo pipefail
cd "$(dirname "$0")/.."

app=$(scripts/bundle.sh release | tail -n 1)
target="$HOME/Applications/AgentMeter.app"

pkill -x AgentMeter 2>/dev/null || true
mkdir -p "$HOME/Applications"
rm -rf "$target"
cp -R "$app" "$target"
open "$target"
echo "$target"
