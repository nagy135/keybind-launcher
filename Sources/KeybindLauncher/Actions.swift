import AppKit

func report(_ message: String) {
  FileHandle.standardError.write(Data("keybind-launcher: \(message)\n".utf8))
}

struct AppInfo {
  let url: URL
  let bundleID: String
  let name: String
  // Copies in several folders are one app. Release channels can share a bundle ID.
  var identity: [String] { [bundleID, name] }

  init(_ target: String) throws {
    let path = (target as NSString).expandingTildeInPath
    let workspace = NSWorkspace.shared
    let resolved: URL?
    if path.hasPrefix("/") {
      resolved = URL(fileURLWithPath: path)
    } else if let url = workspace.urlForApplication(withBundleIdentifier: target) {
      resolved = url
    } else {
      let name = target.hasSuffix(".app") ? target : target + ".app"
      let roots = [
        "~/Applications", "/Applications", "/System/Applications",
        "/System/Applications/Utilities", "/System/Library/CoreServices",
        "/Applications/Utilities",
      ]
      resolved = roots.lazy.map {
        URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath).appendingPathComponent(name)
      }.first { FileManager.default.fileExists(atPath: $0.path) }
    }
    guard let url = resolved, let id = Bundle(url: url)?.bundleIdentifier else {
      throw Failure("Cannot find app '\(target)'")
    }
    self.url = url
    bundleID = id
    name = url.deletingPathExtension().lastPathComponent
  }
}

struct Entry: Identifiable {
  /// Missing for installed apps without a configured shortcut.
  let binding: Binding?
  let app: AppInfo?
  let icon: NSImage?
  let title: String
  let id: String

  init(installedAt path: String) throws {
    let info = try AppInfo(path)
    let name = FileManager.default.displayName(atPath: path)
    binding = nil
    app = info
    icon = NSWorkspace.shared.icon(forFile: path)
    title = name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    id = path
  }

  init(_ binding: Binding) throws {
    self.binding = binding
    id = binding.shortcut.name
    let symbol = binding.symbol.flatMap {
      NSImage(systemSymbolName: $0, accessibilityDescription: nil)
    }
    switch binding.action {
    case .app(let target):
      let info = try AppInfo(target)
      app = info
      icon = NSWorkspace.shared.icon(forFile: info.url.path)
      title = binding.title == target ? info.name : binding.title
    case .script(let path, _):
      let expanded = (path as NSString).expandingTildeInPath
      guard expanded.hasPrefix("/"), FileManager.default.isExecutableFile(atPath: expanded),
        (try? URL(fileURLWithPath: expanded).resourceValues(forKeys: [.isRegularFileKey])
          .isRegularFile) == true
      else { throw Failure("Expected an executable script at \(path)") }
      app = nil
      icon = symbol
      title = binding.title
    case .command:
      app = nil
      icon = symbol
      title = binding.title
    }
  }
}

struct FocusHistory<T: Equatable> {
  private(set) var recent: [T] = []

  mutating func record(_ item: T) {
    recent.removeAll { $0 == item }
    recent.insert(item, at: 0)
    recent = Array(recent.prefix(32))
  }

  func previous(before item: T, isAlive: (T) -> Bool) -> T? {
    recent.first { $0 != item && isAlive($0) }
  }
}

final class Actions: NSObject {
  private var history = FocusHistory<NSRunningApplication>()
  private let workspace = NSWorkspace.shared
  private var opening = Set<String>()

  override init() {
    super.init()
    workspace.notificationCenter.addObserver(
      self, selector: #selector(activated),
      name: NSWorkspace.didActivateApplicationNotification, object: nil)
    remember(workspace.frontmostApplication)
  }

  @objc private func activated(_ note: Notification) {
    remember(note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
  }

  private func remember(_ app: NSRunningApplication?) {
    guard let app, app.activationPolicy == .regular, app != .current else { return }
    history.record(app)
  }

  func run(_ entry: Entry, from current: NSRunningApplication?) {
    if let app = entry.app {
      remember(current)
      // Only shortcuts toggle. Choosing an installed app by name always opens it.
      if entry.binding != nil, let current, current.bundleIdentifier == app.bundleID {
        guard let previous = history.previous(before: current, isAlive: { !$0.isTerminated }) else {
          return
        }
        if !previous.activate() { report("Could not activate previous application") }
      } else if opening.insert(app.bundleID).inserted {
        let options = NSWorkspace.OpenConfiguration()
        options.activates = true
        workspace.openApplication(at: app.url, configuration: options) { [weak self] _, error in
          DispatchQueue.main.async {
            self?.opening.remove(app.bundleID)
            if let error { report(error.localizedDescription) }
          }
        }
      }
    } else if let binding = entry.binding {
      do {
        let process = try Self.process(for: binding.action)
        process.terminationHandler = { process in
          if process.terminationStatus != 0 {
            report("\(binding.shortcut.name) exited with status \(process.terminationStatus)")
          }
        }
        try process.run()
      } catch { report(error.localizedDescription) }
    }
  }

  static func process(for action: Action) throws -> Process {
    let process = Process()
    process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
    process.standardInput = FileHandle.nullDevice
    switch action {
    case .command(let command):
      process.executableURL = URL(fileURLWithPath: "/bin/zsh")
      process.arguments = ["-lc", command]
    case .script(let path, let args):
      process.executableURL = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
      process.arguments = args
    case .app: throw Failure("Expected a script or command")
    }
    return process
  }
}
