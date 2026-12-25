// Texts that the app draws itself, and lines that are further apart.
import SwiftUI

struct Mark: TextAttribute {}
/// A red box behind each run that has the mark, and each letter one point lower than the one before.
struct Marked: TextRenderer {
  var displayPadding: EdgeInsets { EdgeInsets(top: 0, leading: 0, bottom: 20, trailing: 0) }
  func draw(layout: Text.Layout, in context: inout GraphicsContext) {
    print("lines \(layout.count), runs \(layout.map(\.count)), letters \(layout.flatMap { $0 }.map(\.count))")
    for line in layout {
      for run in line {
        if run[Mark.self] != nil { context.fill(Path(run.typographicBounds.rect), with: .color(.red)) }
        for (i, letter) in run.enumerated() {
          var c = context
          c.translateBy(x: 0, y: run[Mark.self] == nil ? 0 : CGFloat(i))
          c.draw(letter)
        }
      }
    }
  }
}
struct Texts: View {
  @State private var start = Date()
  @State private var origin = "none"
  @Environment(\.fontResolutionContext) private var fonts
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      (Text("ab ") + Text("cde").customAttribute(Mark()) + Text(" f")).font(.system(size: 30)).textRenderer(Marked()).accessibilityIdentifier("drawn")
      Text("one\ntwo").accessibilityIdentifier("usual")
      Text("one\ntwo").lineHeight(.exact(points: 40)).accessibilityIdentifier("exact")
      Text("one\ntwo").lineHeight(.multiple(factor: 3)).accessibilityIdentifier("triple")
      HStack { Text(.currentDate, format: .timer(countingDownIn: start ..< start.addingTimeInterval(2))); Text(.currentDate, format: .offset(to: start.addingTimeInterval(-7200), maxFieldCount: 1)) }
      Text("where").onPreferenceChange(Text.LayoutKey.self) { l in Task { @MainActor in origin = "layouts \(l.count) of \(l.first?.layout.first?.first?.count ?? 0)" } }
      Text(origin)
      Text("font " + describe(.title.bold().pointSize(31)) + describe(.system(size: 10).italic().scaled(by: 2)))
    }
  }
  private func describe(_ f: Font) -> String { let r = f.resolve(in: fonts); return "\(Int(r.pointSize)) \(r.isBold) \(r.isItalic) " }
}
