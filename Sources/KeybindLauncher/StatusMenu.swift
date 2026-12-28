import AppKit

final class StatusMenu: NSObject {
  let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  private let show = NSMenuItem(
    title: "Show Picker", action: #selector(showPicker), keyEquivalent: "")
  private let overviewItem = NSMenuItem(
    title: "All Shortcuts", action: #selector(toggleOverview), keyEquivalent: "")
  private let onOverview: () -> Void
  private let onShow: () -> Void
  private let onQuit: () -> Void

  init(onShow: @escaping () -> Void, onOverview: @escaping () -> Void, onQuit: @escaping () -> Void)
  {
    self.onShow = onShow
    self.onOverview = onOverview
    self.onQuit = onQuit
    super.init()
    let name = "keybind-launcher"
    let image = NSImage(systemSymbolName: "command", accessibilityDescription: name)
    image?.isTemplate = true
    item.button?.image = image
    item.button?.toolTip = name
    item.button?.setAccessibilityLabel(name)

    let menu = NSMenu(title: name)
    menu.autoenablesItems = false
    menu.addItem(withTitle: name, action: nil, keyEquivalent: "").isEnabled = false
    show.target = self
    menu.addItem(show)
    overviewItem.target = self
    menu.addItem(overviewItem)
    menu.addItem(.separator())
    let quit = menu.addItem(
      withTitle: "Quit keybind-launcher", action: #selector(quitLauncher),
      keyEquivalent: "q")
    quit.target = self
    item.menu = menu
  }

  func update(shortcut: Shortcut?) {
    overviewItem.isEnabled = shortcut != nil
    show.isEnabled = shortcut != nil
    show.title = shortcut.map { "Show Picker   " + $0.caps.joined() } ?? "Show Picker"
  }

  @objc private func showPicker() { onShow() }
  @objc private func toggleOverview() { onOverview() }
  @objc private func quitLauncher() { onQuit() }

  deinit { NSStatusBar.system.removeStatusItem(item) }
}
