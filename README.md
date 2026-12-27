# Keybind Launcher

A native macOS background app for switching apps, running commands and finding forgotten shortcuts. Press an app shortcut once to open or focus the app. Press it while the app is frontmost to return to the previous running app. Switching manually also updates the history.

## Install

Requires macOS 14 or newer and Xcode with Swift 6 or newer to build.

```sh
git clone https://github.com/nagy135/keybind-launcher.git
cd keybind-launcher
./scripts/install.sh
```

This installs `~/.local/bin/keybind`, creates the example config if missing, and starts a per-user launchd agent at login. Run the same script to update. Open **Keybind Launcher** from Raycast, Spotlight or Finder to show the picker. The installer places the app in `/Applications` (or `~/Applications` if needed). The agent has no Dock icon. It registers specific shortcuts with macOS and requires no global keystroke monitor.

The **⌘** icon in the menu bar indicates that Keybind Launcher is running. Click it for **Show Picker** or **Quit Keybind Launcher**. Quitting releases the shortcuts until you reopen the app from Raycast, Spotlight or Finder, or log in again. The login agent automatically restarts after a crash.

| Starter shortcut | Action |
| --- | --- |
| ⌃⌥⌘K | Toggle the picker |
| ⌃⌥⌘C | Calculator |
| ⌃⌥⌘F | Finder |

In the picker, type part of a name or description. Use **Tab** to switch to shortcut search. Type modifiers and keys in any order, such as `opt c`, or press a configured shortcut to look it up. The picker shortcut itself closes the panel. Use **↑ / ↓** or **Ctrl+P / Ctrl+N** to select, **Return** to run, and **Escape** to dismiss.

## Configuration

Edit `~/.config/keybind/config.toml`. Saves reload automatically. The launcher keeps its previous bindings when parsing, resolving an action, or registering a shortcut fails. Use `~/.local/bin/keybind status` to see the last error. On first startup, fix any conflicts in the file to activate the set.

```toml
[settings]
picker = "ctrl+alt+cmd+k"

[apps]
"ctrl+alt+cmd+c" = "Calculator"
"ctrl+alt+cmd+f" = "Finder"

[[bind]]
key = "ctrl+alt+cmd+s"
description = "Web browser"
app = "com.apple.Safari"

[[bind]]
key = "ctrl+alt+cmd+d"
description = "Open Downloads"
command = 'open "$HOME/Downloads"'

[[bind]]
key = "ctrl+alt+cmd+r"
description = "Run a report"
script = "~/.local/bin/report"
args = ["--today"]
```

- Use an installed app name in a standard Applications directory, a bundle identifier or an absolute path to a .app bundle.
- Each `[[bind]]` takes exactly one of `app`, `command` or `script`. Commands run in `/bin/zsh -lc`. Scripts must be executable and receive literal arguments. Both start in your home directory. Use absolute paths for tools missing from launchd's environment. Only use config files you trust.
- Modifier names include `ctrl`, `alt` / `option`, `shift` and `cmd` / `command`. Key names follow physical US ANSI positions. Letters, digits, punctuation, arrows, navigation keys, Space, Tab, Return, Escape and F1–F20 are supported. Include Command, Control or Option unless binding a function key.
- Omitting `settings.picker` uses ⌥⌘K. Global registrations can override shortcuts inside individual apps. macOS cannot detect all app-specific conflicts.

## CLI

```sh
~/.local/bin/keybind status    # Check the running agent
~/.local/bin/keybind validate  # Parse the file and resolve apps and scripts
~/.local/bin/keybind list      # Show configured shortcuts
~/.local/bin/keybind reload    # Apply changes immediately
~/.local/bin/keybind picker    # Show the picker
~/.local/bin/keybind quit      # Quit the agent and release its shortcuts
```

For development use `swift test` and `swift run keybind run` with the installed agent stopped. Runtime errors go to `~/Library/Logs/keybind.log` under launchd.

## Remove

Move **Keybind Launcher** from Applications to the Trash, then remove the agent and CLI. This keeps the config and log.

```sh
launchctl bootout "gui/$(id -u)/io.github.nagy135.keybind-launcher"
rm ~/Library/LaunchAgents/io.github.nagy135.keybind-launcher.plist ~/.local/bin/keybind
```

## Nix

Use `pkgs.callPackage ./default.nix {}` with a recent Darwin nixpkgs and Swift 6. The derivation provides `bin/keybind` and `share/keybind/config.example.toml`. When managing startup yourself, set the user agent's program arguments to the packaged executable and `run`. Only one launcher should run per login session.
