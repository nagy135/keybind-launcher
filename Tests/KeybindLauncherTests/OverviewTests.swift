import AppKit
import Carbon.HIToolbox
import XCTest

@testable import KeybindLauncher

final class OverviewTests: XCTestCase {
  func testGroupsAndShortcutOrder() throws {
    let config = try Config(
      """
      [settings]
      picker = "alt+shift+k"
      [apps]
      "cmd+z" = "Mail"
      "cmd+a" = "Finder"
      [[bind]]
      key = "alt+4"
      group = " Utilities "
      app = "Calculator"
      [[bind]]
      key = "alt+3"
      command = "date"
      symbol = "calendar"
      [[bind]]
      key = "alt+2"
      group = "Utilities"
      register = false
      command = "echo hello"
      """)
    XCTAssertEqual(
      config.globalShortcuts.map(\.name),
      ["alt+shift+k", "cmd+z", "cmd+a", "alt+4", "alt+3"])
    let entries = try config.bindings.map(Entry.init)
    let layout = OverviewLayout(entries: entries, available: CGSize(width: 1280, height: 720))
    XCTAssertNotNil(entries[3].icon)
    XCTAssertEqual(layout.columns.count, 1)
    XCTAssertEqual(layout.columns[0].map(\.name), ["Apps", "Utilities", "Actions"])
    XCTAssertEqual(layout.columns[0][1].entries.map(\.title), ["Calculator", "echo hello"])
    XCTAssertEqual(Search.results(entries, query: "utilities", byKey: false).count, 2)
  }

  func testInvalidGroup() {
    for line in ["group = '  '", "group = 1"] {
      XCTAssertThrowsError(try Config("[[bind]]\nkey='cmd+f'\napp='Finder'\n" + line))
    }
  }

  func testOnlyPickerIsRegisteredForLauncherControls() throws {
    let config = try Config(
      """
      [settings]
      picker = "alt+shift+k"
      [[bind]]
      key = "alt+f"
      command = "date"
      register = false
      """)
    XCTAssertEqual(config.globalShortcuts.map(\.name), ["alt+shift+k"])
  }

  func testColumnFit() throws {
    for (counts, expected) in [([5], 1), ([15, 16], 2), ([20, 7, 12, 12, 11], 3), ([160], 4)] {
      var entries: [Entry] = []
      for (index, count) in counts.enumerated() {
        for _ in 0..<count {
          entries.append(
            try Entry(
              Binding(
                shortcut: Shortcut("cmd+a"), title: String(entries.count),
                action: .command("date"), register: false, group: "Group \(index)", symbol: nil)))
        }
      }
      let available = CGSize(width: 1472, height: 910)
      let layout = OverviewLayout(entries: entries, available: available)
      XCTAssertEqual(layout.columns.count, expected)
      XCTAssertLessThanOrEqual(layout.size.width * layout.scale, available.width + 0.01)
      XCTAssertLessThanOrEqual(layout.size.height * layout.scale, available.height + 0.01)
      let sections = layout.columns.flatMap { $0 }
      XCTAssertEqual(sections.flatMap(\.entries).map(\.title), entries.map(\.title))
      if counts.count > 1 { XCTAssertEqual(sections.map { $0.entries.count }, counts) }
    }
  }

  @MainActor
  func testOverviewRestoresPickerAndDismissesStandalone() throws {
    _ = NSApplication.shared
    let picker = Picker()
    defer { picker.orderOut(nil) }
    let config = try Config("[apps]\n'cmd+f'='Finder'\n'cmd+m'='Mail'")
    picker.configure(try config.bindings.map(Entry.init))
    func send(_ code: Int, _ modifiers: NSEvent.ModifierFlags = []) throws {
      picker.sendEvent(
        try XCTUnwrap(
          NSEvent.keyEvent(
            with: .keyDown, location: .zero,
            modifierFlags: modifiers, timestamp: 0, windowNumber: picker.windowNumber,
            context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
            keyCode: UInt16(code))))
    }
    picker.showPicker()
    picker.state.toggleMode()
    picker.state.query = "cmd"
    picker.state.move(1)
    XCTAssertEqual(picker.state.selection, 1)
    try send(kVK_ANSI_Comma, .command)
    XCTAssertTrue(picker.showingOverview)
    XCTAssertEqual(picker.state.selection, 1)
    try send(kVK_DownArrow)
    try send(kVK_ANSI_Comma, .command)
    XCTAssertTrue(picker.isVisible)
    XCTAssertFalse(picker.showingOverview)
    XCTAssertTrue(picker.state.byKey)
    XCTAssertEqual(picker.state.query, "cmd")
    XCTAssertEqual(picker.state.selection, 1)
    try send(kVK_ANSI_Comma, .command)
    XCTAssertTrue(picker.showingOverview)
    try send(kVK_Escape)
    XCTAssertTrue(picker.isVisible)
    XCTAssertFalse(picker.showingOverview)
    XCTAssertTrue(picker.state.byKey)
    XCTAssertEqual(picker.state.query, "cmd")
    XCTAssertEqual(picker.state.selection, 1)
    try send(kVK_Escape)
    XCTAssertFalse(picker.isVisible)
    picker.toggleOverview()
    XCTAssertTrue(picker.isVisible)
    try send(kVK_Escape)
    XCTAssertFalse(picker.isVisible)
  }
}
