#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
args=(--disable-xctest)
# The standalone Command Line Tools keep TestingMacros outside the default plugin path.
plugins="$(xcode-select --print-path)/usr/lib/swift/host/plugins/testing"
if [[ -f "$plugins/libTestingMacros.dylib" ]]; then
    args+=(-Xswiftc -plugin-path -Xswiftc "$plugins")
fi
swift test "${args[@]}" "$@"
