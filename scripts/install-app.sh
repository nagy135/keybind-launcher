#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
binary="${1:-$HOME/.local/bin/keybind}"
applications=/Applications
if [[ ! -w "$applications" ]]; then
    applications="$HOME/Applications"
    mkdir -p "$applications"
fi
app="$applications/Keybind Launcher.app"
identifier=io.github.nagy135.keybind-launcher.picker
if [[ -e "$app" ]] && [[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" != "$identifier" ]]; then
    echo "Refusing to overwrite an unrelated app at $app" >&2
    exit 1
fi

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
contents="$stage/Keybind Launcher.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
install -m 755 "$binary" "$contents/MacOS/KeybindLauncher"
plist="$contents/Info.plist"
plutil -create xml1 "$plist"
plutil -insert CFBundleIdentifier -string "$identifier" "$plist"
plutil -insert CFBundleName -string "Keybind Launcher" "$plist"
plutil -insert CFBundleExecutable -string KeybindLauncher "$plist"
plutil -insert CFBundlePackageType -string APPL "$plist"
plutil -insert CFBundleShortVersionString -string 0.1.0 "$plist"
plutil -insert CFBundleVersion -string 1 "$plist"
plutil -insert LSMinimumSystemVersion -string 14.0 "$plist"
plutil -insert CFBundleIconFile -string Keybind.icns "$plist"
swift scripts/icon.swift "$stage/Keybind.iconset"
iconutil -c icns "$stage/Keybind.iconset" -o "$contents/Resources/Keybind.icns"
codesign --force --sign - "$stage/Keybind Launcher.app"
ditto "$stage/Keybind Launcher.app" "$app"
codesign --verify --strict "$app"
echo "Installed $app"
