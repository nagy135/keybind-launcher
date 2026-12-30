import AppKit
import Carbon.HIToolbox
import XCTest

@testable import KeybindLauncher

final class KeybindLauncherTests: XCTestCase {
  @MainActor
  func testStatusMenu() throws {
    _ = NSApplication.shared
    var actions = [String]()
    let status = StatusMenu(
      onShow: { actions.append("show") }, onOverview: { actions.append("overview") },
      onQuit: { actions.append("quit") })
    let menu = try XCTUnwrap(status.item.menu)
    XCTAssertNotNil(status.item.button?.image)
    status.update(shortcut: nil)
    let show = try XCTUnwrap(menu.item(withTitle: "Show Picker"))
    XCTAssertFalse(show.isEnabled)
    status.update(shortcut: try Shortcut("ctrl+alt+cmd+k"))
    let overview = try XCTUnwrap(menu.item(withTitle: "All Shortcuts"))
    menu.performActionForItem(at: menu.index(of: overview))
    XCTAssertTrue(show.isEnabled)
    XCTAssertTrue(show.title.contains("⌃⌥⌘K"))
    menu.performActionForItem(at: menu.index(of: show))
    let quit = try XCTUnwrap(menu.item(withTitle: "Quit keybind-launcher"))
    menu.performActionForItem(at: menu.index(of: quit))
    XCTAssertEqual(actions, ["overview", "show", "quit"])
  }

  func testNormalization() throws {
    let key = try Shortcut(" Cmd + Option + K ")
    XCTAssertEqual(key, try Shortcut("alt+command+k"))
    XCTAssertEqual(key.code, 40)
    XCTAssertEqual(key.caps, ["⌥", "⌘", "K"])
    XCTAssertEqual(Shortcut.codes.count, Set(Shortcut.codes.values).count)
    for name in Shortcut.codes.keys {
      XCTAssertEqual(try Shortcut("ctrl+" + name).key, name)
    }
    for bad in ["cmd+k+k", "cmd+cmd+k", "k", "shift+k", "cmd+", "unknown+f"] {
      XCTAssertThrowsError(try Shortcut(bad))
    }
  }

  func testBindings() throws {
    let config = try Config(
      """
      [apps]
      "cmd+alt+c" = "Calculator"
      [[bind]]
      key = "ctrl+4"
      command = "echo hello"
      description = "Greeting"
      [[bind]]
      key = "ctrl+3"
      script = "/bin/echo"
      args = ["a b", "$HOME"]
      """)
    XCTAssertEqual(config.picker, try Shortcut("cmd+alt+k"))
    XCTAssertEqual(
      config.bindings.map(\.action),
      [
        .app("Calculator"), .command("echo hello"),
        .script("/bin/echo", ["a b", "$HOME"]),
      ])
    XCTAssertEqual(config.bindings[1].title, "Greeting")
  }

  func testPickerOnlyShortcut() throws {
    let config = try Config(
      """
      [apps]
      "cmd+f" = "Finder"
      [[bind]]
      key = "opt+f"
      description = "Maximize (Raycast)"
      register = false
      script = "/bin/echo"
      args = ["test"]
      """)
    XCTAssertEqual(config.globalShortcuts, [config.picker, try Shortcut("cmd+f")])
    let entries = try config.bindings.map(Entry.init)
    let result = Search.results(entries, query: "max", byKey: false)
    XCTAssertEqual(result.map(\.title), ["Maximize (Raycast)"])
    XCTAssertEqual(result.first?.binding?.action, .script("/bin/echo", ["test"]))
    XCTAssertEqual(
      Search.results(entries, query: "opt f", byKey: true).map(\.title), result.map(\.title))
  }

  func testInvalidConfig() {
    for text in [
      "", "[apps]\n'cmd+option+k'='Finder'",
      "[apps]\n'cmd+f'='Finder'\n'command+f'='Notes'",
      "[[bind]]\nkey='cmd+f'\napp='Finder'\nscript='abc'",
      "[[bind]]\nkey='cmd+f'\ncommand='date'\nargs=[]",
      "[[bind]]\nkey='cmd+f'\ncommand='date'\narg=[]",
      "[[bind]]\nkey='cmd+f'\ncommand='date'\nregister='false'",
      "[settings]\npick='ctrl+f'\n[apps]\n'cmd+c'='Calculator'",
      "[apps]\n'cmd+f'='  '", "[apps]\n'cmd+f'=17",
    ] { XCTAssertThrowsError(try Config(text), text) }
  }

  func testHistorySkipsExitedAppsAndDuplicates() {
    var history = FocusHistory<String>()
    for app in ["A", "B", "C", "A", "A"] { history.record(app) }
    XCTAssertEqual(history.recent, ["A", "C", "B"])
    XCTAssertEqual(history.previous(before: "A", isAlive: { $0 != "C" }), "B")
    XCTAssertNil(history.previous(before: "A", isAlive: { _ in false }))
  }

  func testSearch() throws {
    XCTAssertEqual(Search.match("clc", in: "Calculator")?.indices, [0, 2, 3])
    XCTAssertNil(Search.match("clc", in: "Finder"))
    let key = try Shortcut("cmd+alt+c")
    for query in ["⌘⌥C", "c", "command option", "alt cmd c", "opt+c"] {
      XCTAssertNotNil(Search.shortcutScore(query, key))
    }
    XCTAssertNil(Search.shortcutScore("cmd+alt+c", try Shortcut("cmd+alt+f")))
    let config = try Config(
      "[[bind]]\nkey='ctrl+1'\napp='com.apple.finder'\ndescription='Browse files'")
    let entries = try config.bindings.map(Entry.init)
    for query in ["fnd", "brws"] {
      XCTAssertEqual(Search.results(entries, query: query, byKey: false).count, 1)
    }
  }

  @MainActor
  func testPickerControlNavigationInBothModes() throws {
    _ = NSApplication.shared
    let picker = Picker()
    let config = try Config("[apps]\n'cmd+c'='Calculator'\n'cmd+f'='Finder'\n'cmd+s'='Safari'")
    picker.state.entries = try config.bindings.map(Entry.init)
    picker.state.filter()
    for byKey in [false, true] {
      picker.state.byKey = byKey
      for (key, expected) in [(kVK_ANSI_J, 1), (kVK_ANSI_K, 0), (kVK_ANSI_P, 2), (kVK_ANSI_N, 0)] {
        let event = try XCTUnwrap(
          NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .control, timestamp: 0,
            windowNumber: picker.windowNumber, context: nil, characters: "",
            charactersIgnoringModifiers: "", isARepeat: false, keyCode: UInt16(key)))
        picker.sendEvent(event)
        XCTAssertEqual(picker.state.selection, expected)
        XCTAssertEqual(picker.state.query, "")
      }
    }
  }

  func testPickerModeAndSelection() throws {
    let state = PickerState()
    let config = try Config("[apps]\n'cmd+c'='Calculator'\n'cmd+f'='Finder'")
    state.entries = try config.bindings.map(Entry.init)
    state.filter()
    state.move(-1)
    XCTAssertEqual(state.selection, 1)
    state.query = "clc"
    XCTAssertEqual(state.selection, 0)
    XCTAssertEqual(state.matches.map(\.title), ["Calculator"])
    state.toggleMode()
    XCTAssertEqual(state.query, "")
    state.query = "cmd+f"
    XCTAssertEqual(state.matches.map(\.title), ["Finder"])
    state.query = "cmd+z"
    state.move(1)
    XCTAssertTrue(state.matches.isEmpty)
  }

  private func makeApp(_ path: String, id: String, in root: URL) throws {
    let contents = root.appendingPathComponent(path + "/Contents")
    try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
    let info = ["CFBundleIdentifier": id, "CFBundlePackageType": "APPL"]
    try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
      .write(to: contents.appendingPathComponent("Info.plist"))
  }

  private func scan(_ apps: InstalledApps) -> [Entry] {
    let done = expectation(description: "scan")
    var result = [Entry]()
    apps.refresh {
      result = $0
      done.fulfill()
    }
    wait(for: [done], timeout: 10)
    return result
  }

  func testInstalledAppsScan() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    try makeApp("One/Sample.app", id: "test.sample", in: root)
    try makeApp("Two/Sample.app", id: "test.sample", in: root)
    try makeApp("One/Sample Beta.app", id: "test.sample", in: root)
    try makeApp("One/Sample.app/Contents/Helper.app", id: "test.helper", in: root)
    try FileManager.default.createDirectory(
      at: root.appendingPathComponent("Broken.app"), withIntermediateDirectories: true)
    // Home Manager links a whole folder of apps.
    try makeApp("Store/Linked.app", id: "test.linked", in: root)
    try FileManager.default.createSymbolicLink(
      at: root.appendingPathComponent("One/Links"),
      withDestinationURL: root.appendingPathComponent("Store"))

    let apps = InstalledApps(folders: ["One", "Two", "Broken.app", "Missing"].map {
      root.appendingPathComponent($0).path
    })
    XCTAssertEqual(scan(apps).map(\.title), ["Linked", "Sample", "Sample Beta"])
    try makeApp("Two/Added.app", id: "test.added", in: root)
    try FileManager.default.removeItem(at: root.appendingPathComponent("One/Sample Beta.app"))
    XCTAssertEqual(scan(apps).map(\.title), ["Added", "Linked", "Sample"])
  }

  func testInstalledAppsFollowConfiguredEntries() throws {
    let state = PickerState()
    // A weak match on a configured entry still beats an exact installed name.
    let config = try Config(
      "[apps]\n'cmd+f'='Finder'\n[[bind]]\nkey='cmd+c'\ncommand='date'\ndescription='Chat less'")
    state.entries = try config.bindings.map(Entry.init)
    state.filter()
    let installed = try ["Chess", "Calculator"].map {
      try Entry(installedAt: "/System/Applications/\($0).app")
    } + [Entry(installedAt: "/System/Library/CoreServices/Finder.app")]
    state.update(installed: installed)
    XCTAssertEqual(state.matches.map(\.title), ["Finder", "Chat less"])
    state.query = "chess"
    XCTAssertEqual(state.matches.map(\.title), ["Chat less", "Chess"])
    state.query = "finder"
    XCTAssertEqual(state.matches.count, 1)
    XCTAssertNotNil(state.matches.first?.binding)
    state.query = "c"
    state.move(-1)
    let selected = state.matches[state.selection].title
    state.update(installed: installed.reversed())
    XCTAssertEqual(state.matches[state.selection].title, selected)
    state.toggleMode()
    state.query = "c"
    XCTAssertEqual(state.matches.map(\.title), ["Chat less"])
  }

  func testCommandAndLiteralScriptArguments() throws {
    for (action, expected) in [
      (Action.command("printf %s 'hello world'"), "hello world"),
      (.script("/bin/echo", ["$HOME", "a b", ";"]), "$HOME a b ;\n"),
    ] {
      let process = try Actions.process(for: action)
      let pipe = Pipe()
      process.standardOutput = pipe
      try process.run()
      let output = pipe.fileHandleForReading.readDataToEndOfFile()
      process.waitUntilExit()
      XCTAssertEqual(process.terminationStatus, 0)
      XCTAssertTrue(String(decoding: output, as: UTF8.self).hasSuffix(expected))
    }
  }
}
