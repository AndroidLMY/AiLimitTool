#!/bin/bash
# Build a universal app, then package only that app and the installation link.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$root"
./Scripts/build-app.sh --universal
app="$root/dist/AiLimitTool.app"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 1
name="AiLimitTool-$version-universal.dmg"
for arch in arm64 x86_64; do
    xcrun lipo "$app/Contents/MacOS/AiLimitTool" -verify_arch "$arch"
done

stage="$(mktemp -d "$root/dist/.dmg.XXXXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
mkdir "$stage/volume"
ditto --noextattr --noacl --norsrc "$app" "$stage/volume/AiLimitTool.app"
codesign --verify --strict --all-architectures "$stage/volume/AiLimitTool.app"
ln -s /Applications "$stage/volume/Applications"
hdiutil create -fs HFS+ -format UDZO -volname "AiLimitTool $version" \
    -nospotlight -noanyowners -srcfolder "$stage/volume" "$stage/$name"
hdiutil verify "$stage/$name"
(cd "$stage" && shasum -a 256 "$name" > "$name.sha256")
mv -f "$stage/$name" "$stage/$name.sha256" "$root/dist/"
echo "$root/dist/$name"
