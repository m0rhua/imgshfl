#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode=release
buildargs=(--product imgshfl)
if [[ $# -eq 1 && "${1:-}" == "--debug" ]]; then
    mode=debug
elif [[ "${1:-}" == "--test-app" && ( $# -eq 1 || ( $# -eq 2 && "${2:-}" == "--layouts" ) ) ]]; then
    mode=debug
    buildargs+=(-Xswiftc -DAPP_INTEGRATION_TEST)
elif [[ $# -ne 0 ]]; then
    echo "Usage: $0 [--debug|--test-app [--layouts]]" >&2
    exit 2
fi
if [[ "$(uname -m)" != arm64 ]]; then
    echo "Bitte nativ auf Apple Silicon ausführen." >&2
    exit 1
fi
if [[ $mode == release ]]; then bash Scripts/test.sh; fi
swift build -c "$mode" "${buildargs[@]}"
bin="$(swift build -c "$mode" --show-bin-path)/imgshfl"
stage="$(mktemp -d "$PWD/.build/package.XXXXXX")"
app="$stage/imgshfl.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp -X "$bin" "$app/Contents/MacOS/imgshfl"
if [[ $mode == release ]]; then
    executable="$app/Contents/MacOS/imgshfl"
    # Strip build paths from the distributed copy while keeping the local build debuggable.
    if codesign -d "$executable" 2>/dev/null; then codesign --remove-signature "$executable"; fi
    xcrun strip -S -x "$executable"
    # All bundled Swift dependencies are system libraries. Drop unused toolchain paths.
    otool -l "$executable" | awk '
        /cmd LC_RPATH$/ { getline; getline; sub(/^ *path /, ""); sub(/ \(offset [0-9]+\)$/, ""); print }
    ' | while IFS= read -r path; do
        case "$path" in
            */Developer/*/lib/swift*) xcrun install_name_tool -delete_rpath "$path" "$executable" ;;
        esac
    done
fi
cp -X Resources/Info.plist "$app/Contents/"
cp -X Resources/Credits.html "$app/Contents/Resources/"
for lang in de en fr es; do
    plutil -lint "Resources/$lang.lproj/Localizable.strings"
    cp -RX "Resources/$lang.lproj" "$app/Contents/Resources/"
done
{
    printf 'imgshfl · MIT\n\n'
    cat LICENSE
    printf '\n\nlibwebp 1.6.0 · BSD-3-Clause\n\n'
    cat Vendor/libwebp/COPYING
    printf '\n'
    cat Vendor/libwebp/PATENTS
    printf '\n\nstb_image_write 1.19 · MIT\n\n'
    cat Vendor/stb-LICENSE.txt
    printf '\n\nzlib · macOS\n\n'
    cat Vendor/zlib-LICENSE.txt
} > "$app/Contents/Resources/Licenses.txt"
if [[ "${1:-}" == "--test-app" ]]; then
    plutil -replace CFBundleIdentifier -string local.m0rhua.imgshfl.IntegrationTest "$app/Contents/Info.plist"
fi
swift Scripts/GenerateArtwork.swift "$stage/AppIcon.iconset" --about "$app/Contents/Resources"
iconutil --convert icns --output "$app/Contents/Resources/AppIcon.icns" "$stage/AppIcon.iconset"
plutil -lint "$app/Contents/Info.plist" Resources/imgshfl.entitlements
lipo "$app/Contents/MacOS/imgshfl" -verify_arch arm64
codesign --force --sign - --timestamp=none --options runtime --entitlements Resources/imgshfl.entitlements "$app"
codesign --verify --strict --verbose=2 "$app"
if [[ "${1:-}" == "--test-app" ]]; then
    shift
    open -n -W --stdout "$stage/check.log" --stderr "$stage/errors.log" "$app" --args -AppleLanguages '(en)' "$@"
    cat "$stage/check.log"
    grep -q '^PASS:' "$stage/check.log"
    exit 0
fi
if [[ $mode == release ]]; then
    mkdir -p dist
    output="$PWD/dist"
    if [[ -e "$output/imgshfl.app" || -L "$output/imgshfl.app" ]]; then
        output="$(mktemp -d "$output/Build-XXXXXX")"
    fi
    mv -n "$app" "$output/imgshfl.app"
    test ! -e "$app"
    app="$output/imgshfl.app"
fi
echo "$app"
