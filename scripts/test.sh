#!/bin/bash
# Runs the unit tests.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/env.sh

# With the Command Line Tools, SwiftPM does not reliably find the Swift Testing macros.
plugins=/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
if [[ "${DEVELOPER_DIR:-$(xcode-select -p)}" == *CommandLineTools* && -d "$plugins" ]]; then
    set -- -Xswiftc -plugin-path -Xswiftc "$plugins" "$@"
fi
swift test "$@"
