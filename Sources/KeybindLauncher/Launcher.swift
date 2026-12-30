import AppKit

enum Request: Int32 {
  case reload = 1
  case picker, status, quit, overview
  static let portName = "io.github.nagy135.keybind-launcher" as CFString

  // Only an explicit launch from Applications should restart a stopped agent.
  static func openFromApplication() throws {
    if CFMessagePortCreateRemote(nil, portName) == nil {
      let start = Process()
      start.executableURL = URL(fileURLWithPath: "/bin/launchctl")
      start.arguments = ["kickstart", "gui/\(getuid())/\(portName)"]
      try start.run()
      start.waitUntilExit()
      guard start.terminationStatus == 0 else {
        throw Failure("Could not start the login agent. Run scripts/install.sh to reinstall it.")
      }
      for _ in 0..<60 {
        if CFMessagePortCreateRemote(nil, portName) != nil { break }
        Thread.sleep(forTimeInterval: 0.05)
      }
    }
    _ = try Request.picker.send()
  }

  func send() throws -> String {
    guard let remote = CFMessagePortCreateRemote(nil, Self.portName) else {
      throw Failure("Launcher is not running. Start it with keybind-launcher run.")
    }
    var result: Unmanaged<CFData>?
    let status = CFMessagePortSendRequest(
      remote, rawValue, nil, 2, 5,
      CFRunLoopMode.defaultMode.rawValue, &result)
    guard status == kCFMessagePortSuccess, let result else {
      throw Failure("Launcher did not respond (\(status))")
    }
    let reply = String(decoding: result.takeRetainedValue() as Data, as: UTF8.self)
    if reply.hasPrefix("Error: ") { throw Failure(reply) }
    return reply
  }
}

final class Launcher {
  private let keys: HotKeys
  private let actions = Actions()
  private let picker = Picker()
  private let installedApps = InstalledApps()
  private var pickerShortcut: Shortcut?
  private var entries: [Entry] = []
  private var directoryWatch: DispatchSourceFileSystemObject?
  private var fileWatch: DispatchSourceFileSystemObject?
  private var pending: DispatchWorkItem?
  private var lastError: String?
  private var port: CFMessagePort?
  private lazy var statusMenu = StatusMenu(
    onShow: { [weak self] in self?.showPicker() },
    onOverview: { [weak self] in self?.picker.toggleOverview() },
    onQuit: { [weak self] in self?.quit() })

  private func quit() {
    // Let AppKit finish menu tracking or send the IPC reply before exiting.
    DispatchQueue.main.async { NSApp.terminate(nil) }
  }

  private func showPicker() {
    guard !entries.isEmpty, !picker.isVisible || picker.showingOverview else { return }
    picker.showPicker()
  }

  init() throws {
    keys = try HotKeys()
    keys.pressed = { [weak self] key in self?.press(key) }
    picker.state.choose = { [weak self] entry in self?.run(entry) }
    picker.opening = { [weak self] in self?.refreshApps() }
  }

  private func refreshApps() {
    installedApps.refresh { [weak self] apps in self?.picker.state.update(installed: apps) }
  }

  private func run(_ entry: Entry) {
    let app = picker.isVisible ? picker.origin : NSWorkspace.shared.frontmostApplication
    picker.orderOut(nil)
    // A picker-only script can send keys to the window behind the panel.
    if entry.binding?.register == false, entry.app == nil, let app, NSApp.isActive {
      guard app.activate() else {
        report("Could not restore focus for \(entry.title)")
        return
      }
    }
    actions.run(entry, from: app)
  }

  func press(_ key: Shortcut) {
    if key == pickerShortcut {
      if picker.isVisible { picker.orderOut(nil) } else { showPicker() }
    } else if picker.isVisible && !picker.showingOverview && picker.state.byKey {
      picker.state.query = key.name
    } else if let entry = entries.first(where: { $0.binding?.shortcut == key }) {
      run(entry)
    }
  }

  @discardableResult
  func reload() -> String {
    defer { statusMenu.update(shortcut: pickerShortcut) }
    fileWatch?.cancel()
    fileWatch = watch(Config.file)
    do {
      let config = try Config.load()
      let next = try config.bindings.map(Entry.init)
      try keys.replace(with: config.globalShortcuts)
      pickerShortcut = config.picker
      entries = next
      picker.configure(next)
      lastError = nil
      return status
    } catch {
      lastError = "Error: \(error)"
      report(lastError!)
      return lastError!
    }
  }

  private var status: String {
    let summary = "\(entries.count) actions, picker: \(pickerShortcut?.name ?? "unavailable")"
    if let lastError { return "\(lastError)\nActive: \(summary)" }
    if !picker.isVisible { return summary }
    return summary + (picker.showingOverview ? " (overview open)" : " (picker open)")
  }

  private func handle(_ id: Int32) -> String {
    switch Request(rawValue: id) {
    case .reload: return reload()
    case .status:
      let visible = statusMenu.item.isVisible && statusMenu.item.button?.window?.isVisible == true
      return status + "\nMenu bar: " + (visible ? "visible" : "hidden")
    case .quit:
      quit()
      return "Quitting keybind-launcher"
    case .picker:
      guard !entries.isEmpty else { return status }
      showPicker()
      return "Picker opened"
    case .overview:
      guard !entries.isEmpty else { return status }
      picker.toggleOverview()
      return status
    case nil: return "Error: Unknown request"
    }
  }

  func start() throws {
    var context = CFMessagePortContext(
      version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
      retain: nil, release: nil, copyDescription: nil)
    guard
      let port = CFMessagePortCreateLocal(
        nil, Request.portName,
        { _, id, _, info in
          guard let info else { return nil }
          let launcher = Unmanaged<Launcher>.fromOpaque(info).takeUnretainedValue()
          let reply = launcher.handle(id)
          return Unmanaged.passRetained(Data(reply.utf8) as CFData)
        }, &context, nil)
    else { throw Failure("Another launcher may already be running") }
    self.port = port
    CFMessagePortSetDispatchQueue(port, .main)

    // Watch the directory so atomic editor saves keep working.
    let directory = Config.file.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    directoryWatch = watch(directory)
    guard directoryWatch != nil else { throw Failure("Cannot watch \(directory.path)") }
    reload()
    refreshApps()
  }

  private func watch(_ url: URL) -> DispatchSourceFileSystemObject? {
    let fd = open(url.path, O_EVTONLY)
    guard fd >= 0 else { return nil }
    let source = DispatchSource.makeFileSystemObjectSource(
      fileDescriptor: fd,
      eventMask: [.write, .rename, .delete], queue: .main)
    source.setCancelHandler { close(fd) }
    source.setEventHandler { [weak self] in
      self?.pending?.cancel()
      let work = DispatchWorkItem { [weak self] in _ = self?.reload() }
      self?.pending = work
      DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(200), execute: work)
    }
    source.resume()
    return source
  }
}
