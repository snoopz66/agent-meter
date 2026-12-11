#!/bin/bash
# Run the tests. Arguments go to `swift test`, for example `--filter Claude`.
#
# Without Xcode, the default build engine often drops the Swift Testing macro plugin
# ("plugin for module 'TestingMacros' not found"). The native engine, with the
# Command Line Tools' Testing framework named explicitly, works every time.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ "$(xcode-select -p)" == *CommandLineTools* ]]; then
  frameworks=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
  plugins=/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
  exec swift test --build-system native \
    -Xswiftc -F -Xswiftc "$frameworks" \
    -Xswiftc -plugin-path -Xswiftc "$plugins" \
    -Xlinker -F -Xlinker "$frameworks" \
    -Xlinker -rpath -Xlinker "$frameworks" \
    "$@"
fi
exec swift test "$@"
