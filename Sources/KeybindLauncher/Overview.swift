import SwiftUI

struct OverviewLayout {
  struct Section {
    let name: String
    var entries: [Entry]
  }

  static let columnWidth: CGFloat = 390
  static let rowHeight: CGFloat = 30
  static let headingHeight: CGFloat = 42
  static let headerHeight: CGFloat = 56
  static let bottomPadding: CGFloat = 12

  let columns: [[Section]]
  let size: CGSize
  let scale: CGFloat

  init(entries: [Entry], available: CGSize) {
    var sections = [Section]()
    var indices = [String: Int]()
    for entry in entries {
      guard let name = entry.binding?.group else { continue }
      if let index = indices[name] {
        sections[index].entries.append(entry)
      } else {
        indices[name] = sections.count
        sections.append(Section(name: name, entries: [entry]))
      }
    }

    // Try whole groups first. Also allow a group to continue in another column
    // when it would otherwise force substantially smaller text.
    var best = [sections]
    var bestScore: CGFloat = 0
    var bestSize = CGSize.zero
    var bestScale: CGFloat = 1
    for split in [false, true] {
      for count in 1...4 {
        let candidate = Self.pack(sections, count: count, split: split)
        let height =
          candidate.map { column in
            column.reduce(CGFloat.zero) {
              $0 + Self.headingHeight + CGFloat($1.entries.count) * Self.rowHeight
            }
          }.max() ?? 0
        let size = CGSize(
          width: Self.columnWidth * CGFloat(candidate.count),
          height: height + Self.headerHeight + Self.bottomPadding)
        let scale = min(1, available.width / size.width, available.height / size.height)
        let score = scale * (split ? 0.9 : 1)
        if score > bestScore {
          best = candidate
          bestSize = size
          bestScale = scale
          bestScore = score
        }
      }
    }
    columns = best
    size = bestSize
    scale = bestScale
  }

  // Find the smallest height that fits the ordered sections in at most count columns.
  private static func pack(_ sections: [Section], count: Int, split: Bool) -> [[Section]] {
    func fill(_ limit: CGFloat) -> [[Section]] {
      var columns: [[Section]] = [[]]
      var remaining = limit
      for section in sections {
        var rows = section.entries[...]
        while !rows.isEmpty {
          let capacity = Int((remaining - headingHeight) / rowHeight)
          if capacity < 1 || (!split && capacity < rows.count) {
            columns.append([])
            remaining = limit
            continue
          }
          let chunk = rows.prefix(capacity)
          columns[columns.count - 1].append(Section(name: section.name, entries: Array(chunk)))
          rows = rows.dropFirst(chunk.count)
          remaining -= headingHeight + CGFloat(chunk.count) * rowHeight
        }
      }
      return columns
    }
    let heights = sections.map { headingHeight + CGFloat($0.entries.count) * rowHeight }
    var low = split ? headingHeight + rowHeight : heights.max() ?? 0
    var high = heights.reduce(0, +)
    while low < high {
      let mid = floor((low + high) / 2)
      if fill(mid).count <= count { high = mid } else { low = mid + 1 }
    }
    return fill(high)
  }
}

struct KeyCaps: View {
  let shortcut: Shortcut
  var size: CGFloat = 24

  var body: some View {
    HStack(spacing: 4) {
      ForEach(shortcut.caps, id: \.self) { key in
        Text(key).font(.system(size: 13, weight: .medium))
          .padding(.horizontal, 5).frame(minWidth: size, minHeight: size)
          .background(.primary.opacity(0.09), in: RoundedRectangle(cornerRadius: 5))
      }
    }.fixedSize()
  }
}

struct OverviewView: View {
  let layout: OverviewLayout
  let dismiss: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        Image(systemName: "keyboard").foregroundStyle(Color.accentColor)
        Text("All shortcuts")
        Spacer()
        Button(action: dismiss) {
          HStack {
            Text("esc").font(.callout)
            Image(systemName: "xmark")
          }.foregroundStyle(.secondary)
        }
      }.font(.system(size: 20, weight: .semibold)).padding(.horizontal, 22).frame(
        height: OverviewLayout.headerHeight
      )
      .overlay(alignment: .bottom) { Divider() }

      HStack(alignment: .top, spacing: 0) {
        ForEach(layout.columns.indices, id: \.self) { i in
          VStack(spacing: 0) {
            ForEach(layout.columns[i], id: \.name) { section in
              HStack {
                Text(section.name).font(.system(size: 16, weight: .semibold))
                  .lineLimit(1).minimumScaleFactor(0.5)
                Spacer()
                Text(String(section.entries.count)).foregroundStyle(.secondary)
              }.frame(height: OverviewLayout.headingHeight)
              ForEach(section.entries) { entry in
                row(entry).frame(maxHeight: .infinity)
              }
            }
          }
          .padding(.horizontal, 20)
          .frame(width: OverviewLayout.columnWidth)
          .frame(maxHeight: .infinity, alignment: .top)
          .overlay(alignment: .leading) {
            if i > 0 { Rectangle().fill(.primary.opacity(0.10)).frame(width: 1) }
          }
        }
      }.padding(.bottom, OverviewLayout.bottomPadding)
    }
    .buttonStyle(.plain)
    .frame(width: layout.size.width, height: layout.size.height)
    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.primary.opacity(0.13)))
    .scaleEffect(layout.scale)
    .frame(width: layout.size.width * layout.scale, height: layout.size.height * layout.scale)
  }

  private func row(_ entry: Entry) -> some View {
    HStack(spacing: 8) {
      if let icon = entry.icon {
        Image(nsImage: icon).resizable().scaledToFit()
          .padding(entry.app == nil ? 4 : 0).frame(width: 24, height: 24)
          .foregroundStyle(Color.accentColor)
      } else {
        Image(systemName: "terminal").foregroundStyle(.secondary).frame(width: 24)
      }
      Text(entry.title).font(.system(size: 15, weight: .medium))
        .lineLimit(1).minimumScaleFactor(0.5).help(entry.title)
      Spacer(minLength: 0)
      if let binding = entry.binding { KeyCaps(shortcut: binding.shortcut, size: 21) }
    }.frame(height: OverviewLayout.rowHeight)
  }
}
