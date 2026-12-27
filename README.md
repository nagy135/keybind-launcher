# keybind-launcher

A native macOS background app for switching apps, running commands and finding forgotten shortcuts. Press an app shortcut once to open or focus the app. Press it while the app is frontmost to return to the previous running app. Switching manually also updates the history.

## Install

Requires macOS 14 or newer and Xcode with Swift 6 or newer to build.

```sh
git clone https://github.com/nagy135/keybind-launcher.git
cd keybind-launcher
./scripts/install.sh
```

This installs `~/.local/bin/keybind-launcher`, creates the example config if missing, and starts a per-user launchd agent at login. Run the same script to update. Open **keybind-launcher** from Raycast, Spotlight or Finder to show the picker. The installer places the app in `/Applications` (or `~/Applications` if needed). The agent has no Dock icon. It registers specific shortcuts with macOS and requires no global keystroke monitor.

On upgrade the installer copies `~/.config/keybind/config.toml` if the new config is missing. It preserves an existing config, including a Home Manager symlink. Add `~/.local/bin` to your shell's `PATH` to run `keybind-launcher` directly.

The **⌘** icon in the menu bar indicates that keybind-launcher is running. Click it for **Show Picker** or **Quit keybind-launcher**. Quitting releases the shortcuts until you reopen the app from Raycast, Spotlight or Finder, or log in again. The login agent automatically restarts after a crash.

| Starter shortcut | Action |
| --- | --- |
| ⌃⌥⌘K | Toggle the picker |
| ⌃⌥⌘C | Calculator |
| ⌃⌥⌘F | Finder |

In the picker, type part of a name or description. Use **Tab** to switch to shortcut search. Type modifiers and keys in any order, such as `opt c`, or press a configured shortcut to look it up. The picker shortcut itself closes the panel. Use **↑ / ↓**, **Ctrl+K / Ctrl+J** or **Ctrl+P / Ctrl+N** to select, **Return** to run, and **Escape** to dismiss.

## Configuration

Edit `~/.config/keybind-launcher/config.toml`. Saves reload automatically. The launcher keeps its previous bindings when parsing, resolving an action, or registering a shortcut fails. Use `~/.local/bin/keybind-launcher status` to see the last error. On first startup, fix any conflicts in the file to activate the set.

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
- Set `register = false` on a `[[bind]]` to show a shortcut owned by another app. Search by name or type the shortcut in Tab mode, then press Return to run the configured action. Pressing the physical shortcut still goes to its owner.
- Each `[[bind]]` takes exactly one of `app`, `command` or `script`. Commands run in `/bin/zsh -lc`. Scripts must be executable and receive literal arguments. Both start in your home directory. Use absolute paths for tools missing from launchd's environment. Only use config files you trust.
- Modifier names include `ctrl`, `alt` / `option`, `shift` and `cmd` / `command`. Key names follow physical US ANSI positions. Letters, digits, punctuation, arrows, navigation keys, Space, Tab, Return, Escape and F1–F20 are supported. Include Command, Control or Option unless binding a function key.
- Omitting `settings.picker` uses ⌥⌘K. Global registrations can override shortcuts inside individual apps. macOS cannot detect all app-specific conflicts.

## CLI

```sh
~/.local/bin/keybind-launcher status    # Check the running agent
~/.local/bin/keybind-launcher validate  # Parse the file and resolve apps and scripts
~/.local/bin/keybind-launcher list      # Show configured shortcuts
~/.local/bin/keybind-launcher reload    # Apply changes immediately
~/.local/bin/keybind-launcher picker    # Show the picker
~/.local/bin/keybind-launcher quit      # Quit the agent and release its shortcuts
```

For development use `swift test` and `swift run keybind-launcher run` with the installed agent stopped. Runtime errors go to `~/Library/Logs/keybind-launcher.log` under launchd.

## Remove

Move **keybind-launcher** from Applications to the Trash, then remove the agent and CLI. This keeps the config and log.

```sh
launchctl bootout "gui/$(id -u)/io.github.nagy135.keybind-launcher"
rm ~/Library/LaunchAgents/io.github.nagy135.keybind-launcher.plist ~/.local/bin/keybind-launcher
```

## Nix

Use `pkgs.callPackage ./default.nix {}` with a recent Darwin nixpkgs and Swift 6. The derivation provides `bin/keybind-launcher` and `share/keybind-launcher/config.example.toml`. When managing startup yourself, set the user agent's program arguments to the packaged executable and `run`. Only one launcher should run per login session.

Home Manager can generate the config independently of the app installation. Edit the Nix source and switch your home profile to apply changes.

```nix
{ pkgs, ... }: {
  home.file.".config/keybind-launcher/config.toml".source =
    (pkgs.formats.toml {}).generate "keybind-launcher.toml" {
      settings.picker = "alt+shift+k";
      apps."alt+8" = "Safari";
    };
}
```
