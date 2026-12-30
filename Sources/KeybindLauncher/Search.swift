import Foundation

enum Search {
  // Favor contiguous runs, word starts and earlier matches.
  static func match(_ query: String, in text: String) -> (score: Int, indices: [Int])? {
    let needle = Array(query.lowercased().filter { !$0.isWhitespace })
    guard !needle.isEmpty else { return (0, []) }
    var indices = [Int]()
    var last = -2
    var score = 0
    var boundary = true
    for (i, char) in text.lowercased().enumerated() {
      if char == needle[indices.count] {
        score += (boundary ? 12 : 0) + (i == last + 1 ? 8 : 0)
        if indices.isEmpty { score -= min(i, 10) }
        indices.append(i)
        if indices.count == needle.count { return (score, indices) }
        last = i
      }
      boundary = !char.isLetter && !char.isNumber
    }
    return nil
  }

  static func shortcutScore(_ query: String, _ shortcut: Shortcut) -> Int? {
    var input = query.lowercased()
    for (name, glyph, _) in Shortcut.modifiers {
      input = input.replacingOccurrences(of: glyph, with: " \(name) ")
    }
    let tokens = input.split { $0 == "+" || $0.isWhitespace }.map { Shortcut.normalize(String($0)) }
    guard !tokens.isEmpty else { return 0 }
    let parts = shortcut.parts
    if Set(tokens) == Set(parts) { return 100 }
    guard
      tokens.allSatisfy({ token in
        if token.count == 1 { return token == shortcut.key }
        return parts.contains { $0.hasPrefix(token) }
      })
    else { return nil }
    return (tokens.contains(shortcut.key) ? 50 : 10) - parts.count
  }

  static func results(_ entries: [Entry], query: String, byKey: Bool) -> [Entry] {
    let ranked: [(Entry, Int)] = entries.compactMap { entry in
      let rank: Int?
      if byKey {
        rank = entry.binding.flatMap { shortcutScore(query, $0.shortcut) }
      } else {
        rank = [entry.title, entry.app?.name, entry.binding?.group].compactMap { $0 }
          .compactMap { match(query, in: $0)?.score }.max()
      }
      return rank.map { (entry, $0) }
    }
    return ranked.sorted { $0.1 > $1.1 }.map { $0.0 }
  }
}
