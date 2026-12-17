#!/bin/bash
# Builds Sudhar. Needs only Apple's Command Line Tools, not Xcode.
#
#   ./build.sh           build dist/Sudhar.app
#   ./build.sh run       build, then open it
#   ./build.sh install   build, copy to /Applications, then open it
#   ./build.sh test      run the unit tests
#   ./build.sh icon      redraw Resources/AppIcon.icns
#
# Set CODESIGN_IDENTITY to the name of a signing certificate to sign with it.
# Without one the app is signed ad hoc, which is fine for use on this Mac.
set -euo pipefail
cd "$(dirname "$0")"

app=dist/Sudhar.app
installed=/Applications/Sudhar.app
clt=/Library/Developer/CommandLineTools

# Xcode can be selected but unusable, for example before its license is accepted.
# Fall back to the Command Line Tools for this build only.
if ! xcrun swift --version >/dev/null 2>&1; then
    if [[ ! -d "$clt" ]]; then
        echo "Install Apple's Command Line Tools first: xcode-select --install" >&2
        exit 1
    fi
    export DEVELOPER_DIR="$clt"
fi

uses_clt=false
if [[ "${DEVELOPER_DIR:-$(xcode-select -p)}" == "$clt" ]]; then
    uses_clt=true
    # From the macOS 27 SDK on, SwiftUI needs a compiler plug-in that only Xcode includes.
    # The Command Line Tools also come with the macOS 26 SDK, which does not need it.
    if [[ -z "${SDKROOT:-}" && -d "$clt/SDKs/MacOSX26.sdk" ]]; then
        export SDKROOT="$clt/SDKs/MacOSX26.sdk"
    fi
fi

build() {
    swift build -c release --product Sudhar
    local products
    products="$(swift build -c release --show-bin-path)"
    rm -rf "$app"
    mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
    cp "$products/Sudhar" "$app/Contents/MacOS/"
    cp Resources/Info.plist "$app/Contents/"
    cp Resources/AppIcon.icns "$app/Contents/Resources/"
    codesign --force --options runtime --sign "${CODESIGN_IDENTITY:--}" "$app"
    codesign --verify --strict "$app"
    echo "Built $app"
}

quit_running() {
    if pkill -x Sudhar; then sleep 1; fi
}

case "${1:-build}" in
    build)
        build
        ;;
    run)
        build
        quit_running
        open "$app"
        ;;
    install)
        build
        quit_running
        rm -rf "$installed"
        cp -R "$app" "$installed"
        open "$installed"
        echo "Installed $installed"
        ;;
    test)
        shift
        # SwiftPM does not reliably find the Swift Testing macros in the Command Line Tools.
        if $uses_clt; then
            set -- -Xswiftc -plugin-path -Xswiftc "$clt/usr/lib/swift/host/plugins/testing" "$@"
        fi
        swift test "$@"
        ;;
    icon)
        swift scripts/make-icon.swift
        ;;
    *)
        sed -n '4,8p' "$0"
        exit 1
        ;;
esac
