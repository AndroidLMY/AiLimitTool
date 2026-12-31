#!/bin/bash
# Build the local, ad-hoc signed menu bar app. Launching it is a separate step.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$root"
app="$root/dist/AiLimitTool.app"
bundleID="$(plutil -extract CFBundleIdentifier raw "$root/Resources/Info.plist")"
scratch="${SWIFT_BUILD_PATH:-$root/.build}"
export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$scratch/ModuleCache}"

# Only update a signed bundle created by this packager. Never merge into or
# remove unrelated files, a modified build or a user-supplied symlink.
if [[ -L dist || -L "$app" ]]; then
    echo "dist 或 AiLimitTool.app 是符号链接，已停止打包。" >&2
    exit 1
fi
if [[ -e "$app" ]]; then
    oldID="$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist" 2>/dev/null || true)"
    if [[ "$oldID" != "$bundleID" || ! -f "$app/Contents/Resources/.ailimit-build" ]] ||
        ! codesign --verify --strict "$app"; then
        echo "无法确认已有应用的来源或签名。请先将其移出 dist 目录。" >&2
        exit 1
    fi
fi

build_args=(--scratch-path "$scratch" -c release)
if [[ ${1:-} == --universal && $# == 1 ]]; then
    build_args+=(--arch arm64 --arch x86_64)
elif [[ $# != 0 ]]; then
    echo "Usage: $0 [--universal]" >&2
    exit 2
fi
swift build "${build_args[@]}" --product AiLimitTool
bin="$(swift build "${build_args[@]}" --show-bin-path)"
mkdir -p "$root/dist"
stage="$(mktemp -d "$root/dist/.packaging.XXXXXXXX")"
next="$stage/AiLimitTool.app"
mkdir -p "$next/Contents/MacOS" "$next/Contents/Resources"
install -m 755 "$bin/AiLimitTool" "$next/Contents/MacOS/AiLimitTool"
# The SwiftPM debug map can include absolute source and object paths even in
# a release build. Strip it from the packaged copy before the final signature.
executable="$next/Contents/MacOS/AiLimitTool"
if codesign -d "$executable" &>/dev/null; then
    codesign --remove-signature "$executable"
fi
xcrun strip -S "$executable"
install -m 644 Resources/Info.plist "$next/Contents/"
install -m 644 Resources/AppIcon.icns "$next/Contents/Resources/"
touch "$next/Contents/Resources/.ailimit-build"
codesign --force --sign - --timestamp=none "$next"
codesign --verify --strict "$next"

# Keep the previous bundle intact until a complete signed replacement exists.
if [[ -e "$app" ]]; then
    swift -e '
        import Foundation
        let old = URL(fileURLWithPath: CommandLine.arguments[1])
        let new = URL(fileURLWithPath: CommandLine.arguments[2])
        _ = try FileManager.default.replaceItemAt(old, withItemAt: new, options: .usingNewMetadataOnly)
    ' "$app" "$next"
else
    mv "$next" "$app"
fi
rmdir "$stage"
codesign --verify --strict "$app"
echo "$app"
