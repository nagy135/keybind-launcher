import AppKit
import Carbon.HIToolbox
import SwiftUI

final class PickerState: ObservableObject {
  @Published var query = "" { didSet { if query != oldValue { filter() } } }
  @Published var byKey = false
  @Published var selection = 0
  @Published private(set) var matches: [Entry] = []
  var entries: [Entry] = []
  private var installed: [Entry] = []
  var choose: ((Entry) -> Void)?

  var selectedID: String? {
    matches.indices.contains(selection) ? matches[selection].id : nil
  }

  func toggleMode() {
    byKey.toggle()
    resetSearch()
  }

  func resetSearch() {
    if query.isEmpty { filter() } else { query = "" }
  }

  func move(_ step: Int) {
    guard !matches.isEmpty else { return }
    selection = (selection + step + matches.count) % matches.count
  }

  func filter() {
    matches = Search.results(entries, query: query, byKey: byKey)
    // Installed apps always follow the configured entries, and only once you type.
    if !byKey, !query.allSatisfy(\.isWhitespace) {
      let configured = Set(entries.compactMap { $0.app?.identity })
      let others = installed.filter { $0.app.map { !configured.contains($0.identity) } ?? false }
      matches += Search.results(others, query: query, byKey: false)
    }
    selection = 0
  }

  /// Keeps the selected row when a scan finishes while the picker is in use.
  func update(installed apps: [Entry]) {
    guard apps.map(\.id) != installed.map(\.id) else { return }
    let selected = selectedID
    installed = apps
    filter()
    selection = matches.firstIndex { $0.id == selected } ?? 0
  }
}

private struct PickerView: View {
  @ObservedObject var state: PickerState
  let overview: () -> Void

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
        Text(state.byKey ? "Shortcuts" : "Actions")
          .font(.callout.weight(.medium)).foregroundStyle(.secondary)
      }
      .font(.system(size: 19)).padding(.horizontal, 20).frame(height: 62)
      Divider()
      if state.matches.isEmpty {
        Text(state.byKey ? "No matching shortcuts" : "No matching apps or actions")
          .foregroundStyle(.secondary).frame(height: 112)
      } else {
        ScrollViewReader { reader in
          ScrollView {
            LazyVStack(spacing: 0) {
              // Lazy rows go stale if their identity is an index instead of the entry.
              ForEach(state.matches) { entry in
                row(entry, selected: entry.id == state.selectedID)
              }
            }
          }
          .frame(height: CGFloat(min(8, state.matches.count)) * 48)
          .padding(8)
          .onAppear { showSelection(reader) }
          .onChange(of: state.selectedID) { _, _ in showSelection(reader) }
          .onChange(of: state.query) { _, _ in showSelection(reader) }
        }
      }
      Divider()
      HStack(spacing: 16) {
        Text(state.byKey ? "⇥  Search actions" : "⇥  Search shortcuts")
        Spacer()
        Button("⌘,  All shortcuts", action: overview).buttonStyle(.plain)
        Text("↑ ↓  or  ⌃J ⌃K  Select")
        Text("↩  Run")
      }
      .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
      .padding(.horizontal, 18).frame(height: 36)
    }
    .frame(width: 590).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.primary.opacity(0.13)))
  }

  // An optional ID never matches a row, so unwrap it first.
  private func showSelection(_ reader: ScrollViewProxy) {
    if let id = state.selectedID { reader.scrollTo(id) }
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
        Image(nsImage: icon).resizable().scaledToFit()
          .padding(entry.app == nil ? 5 : 0).frame(width: 30, height: 30)
      } else {
        Image(systemName: "terminal").font(.title2).frame(width: 30)
      }
      highlighted(entry.title).font(.system(size: 15, weight: .medium)).lineLimit(1)
      if let app = entry.app, app.name != entry.title {
        highlighted(app.name).font(.callout).foregroundStyle(.secondary).lineLimit(1)
      }
      Spacer()
      if let binding = entry.binding { KeyCaps(shortcut: binding.shortcut) }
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
  private(set) var showingOverview = false
  private var returnToPicker = false
  var opening: (() -> Void)?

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

  func configure(_ entries: [Entry]) {
    state.entries = entries
    state.filter()
    if isVisible && showingOverview { presentOverview() }
  }

  private func begin() {
    origin = NSWorkspace.shared.frontmostApplication
    state.byKey = false
    state.resetSearch()
    opening?()
  }

  func showPicker() {
    if !isVisible { begin() }
    showingOverview = false
    let view = PickerView(state: state) { [weak self] in self?.toggleOverview() }
    present(view)
    // SwiftUI can defer creating the field on reopen. Finish layout before
    // assigning the first responder so even the first keystroke reaches it.
    contentView?.layoutSubtreeIfNeeded()
    if let field = contentView?.searchField, makeFirstResponder(field) {
      field.currentEditor()?.moveToEndOfDocument(nil)
    }
  }

  func toggleOverview() {
    if isVisible && showingOverview {
      dismissOverview()
    } else {
      returnToPicker = isVisible
      if !isVisible { begin() }
      presentOverview()
    }
  }

  private var display: NSRect {
    if isVisible, let screen { return screen.visibleFrame }
    return
      (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
      ?? NSScreen.main)?.visibleFrame ?? .zero
  }

  private func presentOverview() {
    guard !state.entries.isEmpty else { return }
    showingOverview = true
    let layout = OverviewLayout(
      entries: state.entries, available: display.insetBy(dx: 20, dy: 20).size)
    present(OverviewView(layout: layout) { [weak self] in self?.dismissOverview() })
  }

  private func dismissOverview() {
    if returnToPicker { showPicker() } else { orderOut(nil) }
  }

  private func present<Content: View>(_ view: Content) {
    let frame = display
    let host = NSHostingView(rootView: view)
    contentView = host
    setContentSize(host.fittingSize)
    setFrameTopLeftPoint(
      NSPoint(
        x: frame.midX - self.frame.width / 2,
        y: frame.midY + self.frame.height / 2 + (showingOverview ? 0 : frame.height * 0.1)))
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
    if Int(event.keyCode) == kVK_ANSI_Comma && mods == .command {
      guard !event.isARepeat else { return }
      if showingOverview { showPicker() } else { toggleOverview() }
      return
    }
    if showingOverview {
      if Int(event.keyCode) == kVK_Escape && mods.isEmpty { dismissOverview() }
      return
    }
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

private extension NSView {
  var searchField: NSTextField? {
    if let field = self as? NSTextField, field.isEditable { return field }
    return subviews.lazy.compactMap(\.searchField).first
  }
}
