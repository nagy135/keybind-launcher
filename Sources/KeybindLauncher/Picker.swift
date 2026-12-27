import AppKit
import Carbon.HIToolbox
import SwiftUI

final class PickerState: ObservableObject {
  @Published var query = "" { didSet { filter() } }
  @Published var byKey = false
  @Published var selection = 0
  @Published private(set) var matches: [Entry] = []
  var entries: [Entry] = []
  var choose: ((Entry) -> Void)?

  func toggleMode() {
    byKey.toggle()
    query = ""
  }

  func move(_ step: Int) {
    guard !matches.isEmpty else { return }
    selection = (selection + step + matches.count) % matches.count
  }

  func filter() {
    matches = Search.results(entries, query: query, byKey: byKey)
    selection = 0
  }
}

private struct PickerView: View {
  @ObservedObject var state: PickerState
  @FocusState private var focused: Bool

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Image(systemName: state.byKey ? "keyboard" : "magnifyingglass")
          .foregroundStyle(.secondary)
        TextField(
          state.byKey ? "Type or press a shortcut" : "Search apps and actions",
          text: $state.query
        )
        .textFieldStyle(.plain)
        .focused($focused)
        .onAppear { focused = true }
        Text(state.byKey ? "Shortcuts" : "Actions")
          .font(.callout.weight(.medium)).foregroundStyle(.secondary)
      }
      .font(.system(size: 19)).padding(.horizontal, 20).frame(height: 62)
      Divider()
      if state.matches.isEmpty {
        Text("No matching shortcuts").foregroundStyle(.secondary).frame(height: 112)
      } else {
        ScrollViewReader { reader in
          ScrollView {
            VStack(spacing: 0) {
              ForEach(Array(state.matches.enumerated()), id: \.element.binding.shortcut) {
                i, entry in
                row(entry, selected: i == state.selection)
                  .id(i)
              }
            }
          }
          .frame(height: CGFloat(min(8, state.matches.count)) * 48)
          .padding(8)
          .onChange(of: state.selection) { _, i in reader.scrollTo(i) }
          .onChange(of: state.query) { _, _ in reader.scrollTo(0) }
        }
      }
      Divider()
      HStack(spacing: 16) {
        Text(state.byKey ? "⇥  Search actions" : "⇥  Search shortcuts")
        Spacer()
        Text("↑ ↓  or  ⌃J ⌃K  Select")
        Text("↩  Run")
      }
      .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
      .padding(.horizontal, 18).frame(height: 36)
    }
    .frame(width: 590).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.primary.opacity(0.13)))
  }

  private func highlighted(_ title: String) -> Text {
    guard !state.byKey, !state.query.isEmpty,
      let match = Search.match(state.query, in: title)
    else { return Text(title) }
    var result = AttributedString(title)
    let positions = Array(result.characters.indices)
    for i in match.indices where i < positions.count {
      let start = positions[i]
      let end = result.characters.index(after: start)
      result[start..<end].foregroundColor = .accentColor
      result[start..<end].font = .system(size: 15, weight: .bold)
    }
    return Text(result)
  }

  private func row(_ entry: Entry, selected: Bool) -> some View {
    HStack(spacing: 11) {
      if let icon = entry.icon {
        Image(nsImage: icon).resizable().frame(width: 30, height: 30)
      } else {
        Image(systemName: "terminal").font(.title2).frame(width: 30)
      }
      highlighted(entry.title).font(.system(size: 15, weight: .medium)).lineLimit(1)
      if let app = entry.app, app.name != entry.title {
        highlighted(app.name).font(.callout).foregroundStyle(.secondary).lineLimit(1)
      }
      Spacer()
      HStack(spacing: 4) {
        ForEach(entry.binding.shortcut.caps, id: \.self) { key in
          Text(key).font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 5).frame(minWidth: 24, minHeight: 24)
            .background(.primary.opacity(0.09), in: RoundedRectangle(cornerRadius: 5))
        }
      }
    }
    .padding(.horizontal, 12).frame(height: 48)
    .background(
      selected ? Color.accentColor.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 10)
    )
    .contentShape(Rectangle()).onTapGesture { state.choose?(entry) }
  }
}

final class Picker: NSPanel {
  let state = PickerState()
  override var canBecomeKey: Bool { true }
  private(set) var origin: NSRunningApplication?

  init() {
    super.init(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    level = .floating
    isReleasedWhenClosed = false
    hidesOnDeactivate = false
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
  }

  func show(_ entries: [Entry]) {
    origin = NSWorkspace.shared.frontmostApplication
    state.entries = entries
    state.byKey = false
    state.query = ""
    let host = NSHostingView(rootView: PickerView(state: state))
    contentView = host
    setContentSize(host.fittingSize)
    if let frame =
      (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
      ?? NSScreen.main)?.visibleFrame
    {
      setFrameTopLeftPoint(
        NSPoint(
          x: frame.midX - self.frame.width / 2,
          y: frame.midY + self.frame.height / 2 + frame.height * 0.1))
    }
    makeKeyAndOrderFront(nil)
  }

  override func resignKey() {
    super.resignKey()
    if isVisible { orderOut(nil) }
  }

  override func sendEvent(_ event: NSEvent) {
    guard event.type == .keyDown else {
      super.sendEvent(event)
      return
    }
    let mods = event.modifierFlags.intersection([.command, .option, .control, .shift])
    switch (Int(event.keyCode), mods) {
    case (kVK_Escape, []): orderOut(nil)
    case (kVK_Tab, []): state.toggleMode()
    case (kVK_Return, []), (kVK_ANSI_KeypadEnter, []):
      if state.matches.indices.contains(state.selection) {
        state.choose?(state.matches[state.selection])
      }
    case (kVK_DownArrow, []), (kVK_ANSI_N, .control), (kVK_ANSI_J, .control): state.move(1)
    case (kVK_UpArrow, []), (kVK_ANSI_P, .control), (kVK_ANSI_K, .control): state.move(-1)
    default:
      if state.byKey && !mods.subtracting(.shift).isEmpty {
        var flags: UInt32 = 0
        if mods.contains(.command) { flags |= UInt32(cmdKey) }
        if mods.contains(.option) { flags |= UInt32(optionKey) }
        if mods.contains(.control) { flags |= UInt32(controlKey) }
        if mods.contains(.shift) { flags |= UInt32(shiftKey) }
        if let key = Shortcut(code: UInt32(event.keyCode), flags: flags) {
          state.query = key.name
        }
      } else {
        super.sendEvent(event)
      }
    }
  }
}
