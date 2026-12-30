import AppKit

/// Finds the apps on this Mac. Listing the folders takes a few milliseconds, so
/// every refresh does it again. Names and icons are slow to read, so they are
/// kept in memory for as long as the app stays at the same path.
final class InstalledApps {
  static let folders = [
    "~/Applications", "/Applications", "/System/Applications",
    "/System/Library/CoreServices/Applications", "/System/Library/CoreServices/Finder.app",
  ].map { ($0 as NSString).expandingTildeInPath }

  private let folders: [String]
  private let queue = DispatchQueue(label: "installed-apps", qos: .userInitiated)
  private var known: [String: Entry] = [:]

  init(folders: [String] = InstalledApps.folders) { self.folders = folders }

  /// Scans in the background and calls back on the main queue.
  func refresh(_ done: @escaping ([Entry]) -> Void) {
    queue.async {
      let apps = self.scan()
      DispatchQueue.main.async { done(apps) }
    }
  }

  private func scan() -> [Entry] {
    var found: [String: Entry] = [:]
    var seen = Set<[String]>()
    var result: [Entry] = []
    for path in folders.flatMap({ Self.paths(in: $0) }) {
      guard let entry = known[path] ?? (try? Entry(installedAt: path)), let app = entry.app
      else { continue }
      found[path] = entry
      if seen.insert(app.identity).inserted { result.append(entry) }
    }
    known = found
    return result.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
  }

  // Vendors and Nix nest apps in subfolders. Apps inside an app bundle are helpers.
  static func paths(in path: String, depth: Int = 2) -> [String] {
    if path.hasSuffix(".app") { return [path] }
    guard depth >= 0, let names = try? FileManager.default.contentsOfDirectory(atPath: path)
    else { return [] }
    return names.filter { !$0.hasPrefix(".") }
      .flatMap { paths(in: path + "/" + $0, depth: depth - 1) }
  }
}
