import Foundation
import TOMLDecoder

enum Action: Equatable {
  case app(String)
  case command(String)
  case script(String, [String])
}

struct Binding: Equatable {
  let shortcut: Shortcut
  let title: String
  let action: Action
}

struct Config {
  static let file = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent(".config/keybind/config.toml")
  let picker: Shortcut
  let bindings: [Binding]

  init(_ text: String) throws {
    let root = try TOMLTable(source: text)
    try root.checkKeys(["settings", "apps", "bind"])
    let settings = try root.contains(key: "settings") ? root.table(forKey: "settings") : nil
    try settings?.checkKeys(["picker"])
    picker = try Shortcut(settings?.optionalString("picker") ?? "cmd+alt+k")
    var used = Set([picker])
    var result: [Binding] = []
    func add(_ key: String, _ description: String?, _ action: Action, _ value: String) throws {
      let shortcut = try Shortcut(key)
      guard used.insert(shortcut).inserted else { throw Failure("Duplicate shortcut: \(key)") }
      guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        throw Failure("Empty action for \(key)")
      }
      let title = description ?? value
      result.append(Binding(shortcut: shortcut, title: title, action: action))
    }
    if root.contains(key: "apps") {
      let apps = try root.table(forKey: "apps")
      for key in apps.keys.sorted() {
        let app = try apps.string(forKey: key)
        try add(key, nil, .app(app), app)
      }
    }
    if root.contains(key: "bind") {
      let bindings = try root.array(forKey: "bind")
      for index in 0..<bindings.count {
        let item = try bindings.table(atIndex: index)
        try item.checkKeys(["key", "description", "app", "command", "script", "args"])
        let key = try item.string(forKey: "key")
        let description = try item.optionalString("description")
        let actions = ["app", "command", "script"].filter { item.contains(key: $0) }
        guard actions.count == 1, actions[0] == "script" || !item.contains(key: "args") else {
          throw Failure("\(key) requires one of app, command or script. Only scripts take args.")
        }
        let value = try item.string(forKey: actions[0])
        switch actions[0] {
        case "app": try add(key, description, .app(value), value)
        case "command": try add(key, description, .command(value), value)
        default:
          var args: [String] = []
          if item.contains(key: "args") {
            let array = try item.array(forKey: "args")
            args = try (0..<array.count).map { try array.string(atIndex: $0) }
          }
          try add(key, description, .script(value, args), value)
        }
      }
    }
    guard !result.isEmpty else { throw Failure("No bindings found") }
    bindings = result
  }

  static func load() throws -> Self { try Config(String(contentsOf: file, encoding: .utf8)) }
}

extension TOMLTable {
  fileprivate func checkKeys(_ allowed: Set<String>) throws {
    if let key = keys.first(where: { !allowed.contains($0) }) {
      throw Failure("Unknown configuration key: \(key)")
    }
  }

  fileprivate func optionalString(_ key: String) throws -> String? {
    try contains(key: key) ? string(forKey: key) : nil
  }
}
