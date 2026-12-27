#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
binary="${1:-$HOME/.local/bin/keybind-launcher}"
applications=/Applications
if [[ ! -w "$applications" ]]; then
    applications="$HOME/Applications"
    mkdir -p "$applications"
fi
app="$applications/keybind-launcher.app"
identifier=io.github.nagy135.keybind-launcher.picker
if [[ -e "$app" ]] && [[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" != "$identifier" ]]; then
    echo "Refusing to overwrite an unrelated app at $app" >&2
    exit 1
fi

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
contents="$stage/keybind-launcher.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
install -m 755 "$binary" "$contents/MacOS/keybind-launcher"
plist="$contents/Info.plist"
plutil -create xml1 "$plist"
plutil -insert CFBundleIdentifier -string "$identifier" "$plist"
plutil -insert CFBundleName -string "keybind-launcher" "$plist"
plutil -insert CFBundleExecutable -string keybind-launcher "$plist"
plutil -insert CFBundlePackageType -string APPL "$plist"
plutil -insert CFBundleShortVersionString -string 0.1.0 "$plist"
plutil -insert CFBundleVersion -string 1 "$plist"
plutil -insert LSMinimumSystemVersion -string 14.0 "$plist"
plutil -insert CFBundleIconFile -string keybind-launcher.icns "$plist"
swift scripts/icon.swift "$stage/keybind-launcher.iconset"
iconutil -c icns "$stage/keybind-launcher.iconset" -o "$contents/Resources/keybind-launcher.icns"
codesign --force --sign - "$stage/keybind-launcher.app"
ditto "$stage/keybind-launcher.app" "$app"
codesign --verify --strict "$app"
previous="$applications/Keybind Launcher.app"
if [[ -d "$previous" && ! -L "$previous" ]] &&
    [[ "$(plutil -extract CFBundleIdentifier raw "$previous/Contents/Info.plist")" == "$identifier" ]]; then
    mv "$previous" "$stage/previous.app"
fi
echo "Installed $app"
