import AppKit
import Carbon.HIToolbox
import XCTest

@testable import KeybindLauncher

final class PickerFocusTests: XCTestCase {
  @MainActor
  func testTypingImmediatelyFiltersAfterOpeningAndReturningFromOverview() throws {
    _ = NSApplication.shared
    let picker = Picker()
    defer { picker.orderOut(nil) }
    // Include enough rows to exercise the scrollable results list.
    let extraRows = (0...9).map { "[[bind]]\nkey='ctrl+\($0)'\ncommand='date'" }
    let config = try Config(
      "[apps]\n'cmd+f'='Finder'\n'cmd+m'='Mail'\n" + extraRows.joined(separator: "\n"))
    picker.configure(try config.bindings.map(Entry.init))

    func typeKey(_ key: Int, _ text: String) throws {
      picker.sendEvent(
        try XCTUnwrap(
          NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: picker.windowNumber, context: nil, characters: text,
            charactersIgnoringModifiers: text, isARepeat: false, keyCode: UInt16(key))))
    }

    picker.showPicker()
    try typeKey(kVK_ANSI_F, "f")
    XCTAssertEqual(picker.state.query, "f")
    XCTAssertEqual(picker.state.matches.map(\.title), ["Finder"])
    picker.toggleOverview()
    picker.toggleOverview()
    try typeKey(kVK_ANSI_I, "i")
    XCTAssertEqual(picker.state.query, "fi")
    picker.orderOut(nil)
    picker.showPicker()
    try typeKey(kVK_ANSI_M, "m")
    XCTAssertEqual(picker.state.query, "m")
    XCTAssertEqual(picker.state.matches.map(\.title), ["Mail"])
  }
}
