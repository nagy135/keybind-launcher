#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
label=io.github.nagy135.keybind-launcher
domain="gui/$(id -u)"
agent="$HOME/Library/LaunchAgents/$label.plist"
binary="$HOME/.local/bin/keybind-launcher"
config="$HOME/.config/keybind-launcher/config.toml"
log="$HOME/Library/Logs/keybind-launcher.log"
old_binary="$HOME/.local/bin/keybind"
old_config="$HOME/.config/keybind/config.toml"
old_program="$(plutil -extract ProgramArguments.0 raw "$agent" 2>/dev/null || true)"

swift build -c release
built="$(swift build -c release --show-bin-path)/keybind-launcher"
mkdir -p "$(dirname "$binary")" "$(dirname "$config")" "$(dirname "$agent")" "$(dirname "$log")"
if [[ ! -e "$config" && ! -L "$config" ]]; then
    if [[ -f "$old_config" ]]; then
        install -m 600 "$old_config" "$config"
    else
        install -m 600 config.example.toml "$config"
    fi
fi
"$built" validate
temp="$(mktemp -d)"
trap 'rm -f "$temp/agent.plist"; rmdir "$temp"' EXIT
plist="$temp/agent.plist"
plutil -create xml1 "$plist"
plutil -insert Label -string "$label" "$plist"
plutil -insert ProgramArguments -xml '<array/>' "$plist"
plutil -insert ProgramArguments.0 -string "$binary" "$plist"
plutil -insert ProgramArguments.1 -string run "$plist"
plutil -insert RunAtLoad -bool true "$plist"
plutil -insert KeepAlive -xml '<dict/>' "$plist"
plutil -insert KeepAlive.SuccessfulExit -bool false "$plist"
plutil -insert ThrottleInterval -integer 2 "$plist"
plutil -insert StandardErrorPath -string "$log" "$plist"
plutil -lint "$plist"
if launchctl print "$domain/$label" >/dev/null 2>&1; then
    launchctl bootout "$domain/$label"
fi
install -m 755 "$built" "$binary"
install -m 644 "$plist" "$agent"
launchctl bootstrap "$domain" "$agent"
for i in {1..30}; do
    if "$binary" status 2>/dev/null; then
        ./scripts/install-app.sh "$binary"
        if [[ "$old_program" == "$old_binary" ]]; then
            rm -f "$old_binary"
        fi
        echo "Running $binary with $config"
        exit 0
    fi
    sleep 0.1
done
"$binary" status
