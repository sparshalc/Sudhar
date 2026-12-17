# Sourced by the other scripts. Picks a toolchain that works on this Mac.
#
# Xcode is used when it is ready. If it is missing, or its license has not been
# accepted yet, fall back to the standalone Command Line Tools.
if ! xcrun swift --version >/dev/null 2>&1; then
    export DEVELOPER_DIR=/Library/Developer/CommandLineTools
fi

# From the macOS 27 SDK on, SwiftUI needs a compiler plug-in that only Xcode includes.
# With the Command Line Tools, build against the macOS 26 SDK instead.
if [[ "${DEVELOPER_DIR:-$(xcode-select -p)}" == *CommandLineTools* && -z "${SDKROOT:-}" ]]; then
    sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk
    sdk_version="$(xcrun --show-sdk-version)"
    if [[ -d "$sdk" ]]; then
        export SDKROOT="$sdk"
    elif [[ "${sdk_version%%.*}" -ge 27 ]]; then
        echo "Building needs Xcode on this Mac: these Command Line Tools only have the macOS $sdk_version SDK." >&2
        echo "Install Xcode from the App Store, open it once, then run this script again." >&2
        return 1
    fi
fi
