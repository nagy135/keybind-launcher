import AppKit

let usage =
  "Usage: keybind-launcher run | validate | list | reload | picker | overview | status | quit"
do {
  switch Array(CommandLine.arguments.dropFirst()) {
  case ["run"]:
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let launcher = try Launcher()
    try launcher.start()
    withExtendedLifetime(launcher) { app.run() }
  case ["validate"]:
    let config = try Config.load()
    _ = try config.bindings.map(Entry.init)
    print("Valid configuration: \(config.bindings.count) actions")
  case ["list"]:
    let config = try Config.load()
    print("\(config.picker.name)\tPicker")
    for binding in config.bindings { print("\(binding.shortcut.name)\t\(binding.title)") }
  case ["reload"]: print(try Request.reload.send())
  case ["picker"]: print(try Request.picker.send())
  case ["quit"]: print(try Request.quit.send())
  case ["overview"]: print(try Request.overview.send())
  case ["status"]: print(try Request.status.send())
  case [] where Bundle.main.bundleURL.pathExtension == "app":
    // Finder and Raycast open a short-lived client. Only launchd owns hotkeys.
    do {
      try Request.openFromApplication()
    } catch {
      let app = NSApplication.shared
      app.activate()
      let alert = NSAlert()
      alert.messageText = "Couldn’t open keybind-launcher"
      alert.informativeText = String(describing: error)
      alert.runModal()
      exit(1)
    }
  case [], ["--help"], ["-h"]: print(usage)
  default: throw Failure(usage)
  }
} catch {
  report(String(describing: error))
  exit(1)
}
