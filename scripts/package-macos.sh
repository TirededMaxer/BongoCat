#!/bin/bash
# Package a single-architecture Release build. Usage: package-macos.sh BUILD_DIR OUTPUT_DIR
set -euo pipefail
if [[ $# != 2 ]]; then echo "Usage: $0 BUILD_DIR OUTPUT_DIR" >&2; exit 2; fi
build=$(cd "$1" && pwd)
mkdir -p "$2"
output=$(cd "$2" && pwd)
work=$(mktemp -d "${TMPDIR:-/tmp}/bongocat-dmg.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
cmake --install "$build" --config Release --component Runtime --prefix "$work/install"
if [[ -f "$work/install/DiagnosticBuildNotice.txt" ]]; then
    echo "A Cubism-enabled build is required." >&2
    exit 1
fi

mkdir "$work/image"
app="$work/image/BongoCat.app"
mv "$work/install/BongoCat.app" "$app"
resources="$app/Contents/Resources"
cp "$work/install/LICENSE" "$resources/LICENSE"
exe="$app/Contents/MacOS/BongoCat"
arch=$(lipo -archs "$exe")
case "$arch" in arm64|x86_64) ;; *) echo "Expected a single macOS architecture, got $arch" >&2; exit 1 ;; esac

iconset="$work/BongoCat.iconset"
mkdir "$iconset"
for points in 16 32 128 256 512; do
    for scale in 1 2; do
        suffix=""
        if [[ $scale == 2 ]]; then suffix="@2x"; fi
        pixels=$((points * scale))
        sips -z "$pixels" "$pixels" "$resources/assets/bongocat.png" \
            --out "$iconset/icon_${points}x${points}$suffix.png" >/dev/null
    done
done
iconutil -c icns "$iconset" -o "$resources/icon.icns"
plutil -replace CFBundleIconFile -string icon.icns "$app/Contents/Info.plist"

mkdir -p "$work/swift" "$app/Contents/Frameworks"
xcrun swift-stdlib-tool --copy --platform macosx --scan-executable "$exe" --destination "$work/swift"
shopt -s nullglob
for library in "$work/swift"/*.dylib; do
    slices=$(lipo -archs "$library")
    if [[ " $slices " != *" $arch "* ]]; then
        # The toolchain also supplies an Intel-only fallback for the system Swift core.
        if [[ ${library##*/} == libswiftCore.dylib && $arch == arm64 ]]; then continue; fi
        echo "Missing $arch slice in $library" >&2
        exit 1
    fi
    dest="$app/Contents/Frameworks/${library##*/}"
    if [[ $slices == "$arch" ]]; then cp "$library" "$dest"
    else lipo "$library" -thin "$arch" -output "$dest"; fi
    codesign --force --sign - "$dest"
done
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
ln -s /Applications "$work/image/Applications"
name="BongoCat-macos-$arch.dmg"
hdiutil create -quiet -fs HFS+ -format UDZO -volname "BongoCat ($arch)" \
    -srcfolder "$work/image" "$work/$name"
hdiutil verify -quiet "$work/$name"
mv -f "$work/$name" "$output/$name"
