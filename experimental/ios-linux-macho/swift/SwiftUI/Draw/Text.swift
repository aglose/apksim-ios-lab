// Text: runs of characters that resolve with the environment.
import Foundation
#if canImport(UIKit)
import CoreGraphics
import UIKit
#endif

@frozen public struct Text: Equatable {                                          // LAYOUT: probed
  @usableFromInline @frozen enum Storage { case verbatim(String), other(_ApxTextStorage) }
  @usableFromInline enum Change: Equatable { case font(Font?), weight(Font.Weight?), style(AnyShapeStyle), bold(Bool), italic(Bool), underline(Bool, Color?), strikethrough(Bool, Color?), kerning(CGFloat), baseline(CGFloat), monospacedDigits
    @usableFromInline static func == (a: Change, b: Change) -> Bool {
      switch (a, b) {
      case (.font(let x), .font(let y)): return x == y
      case (.weight(let x), .weight(let y)): return x == y
      case (.style(let x), .style(let y)): return AnyShapeStyle.same(x, y)
      case (.bold(let x), .bold(let y)), (.italic(let x), .italic(let y)): return x == y
      case (.underline(let x, let c), .underline(let y, let d)), (.strikethrough(let x, let c), .strikethrough(let y, let d)): return x == y && c == d
      case (.kerning(let x), .kerning(let y)), (.baseline(let x), .baseline(let y)): return x == y
      case (.monospacedDigits, .monospacedDigits): return true
      default: return false
      }
    }
  }
  var storage: Storage
  var changes: [Change] = []

  @inlinable public init(verbatim content: String) { self.init(_apx: content) }
  @usableFromInline init(_apx s: String) { storage = .verbatim(s) }
  @_disfavoredOverload public init<S: StringProtocol>(_ content: S) { storage = .verbatim(String(content)) }
  public init(_ key: LocalizedStringKey, tableName: String? = nil, bundle: Bundle? = nil, comment: StaticString? = nil) { storage = .other(_ApxKeyStorage(key, tableName, bundle)) }
  public static func + (lhs: Text, rhs: Text) -> Text { var t = Text(_apx: ""); t.storage = .other(_ApxPairStorage(lhs, rhs)); return t }
  public static func == (a: Text, b: Text) -> Bool {
    if a.changes != b.changes { return false }
    switch (a.storage, b.storage) {
    case (.verbatim(let x), .verbatim(let y)): return x == y
    case (.other(let x), .other(let y)): return x === y || x.isSame(y)
    default: return false
    }
  }
  private func with(_ c: Change) -> Text { var t = self; t.changes.append(c); return t }
  public func font(_ font: Font?) -> Text { with(.font(font)) }
  public func fontWeight(_ weight: Font.Weight?) -> Text { with(.weight(weight)) }
  public func foregroundColor(_ color: Color?) -> Text { with(.style(color.map { AnyShapeStyle($0) } ?? AnyShapeStyle(ForegroundStyle()))) }
  public func foregroundStyle<S: ShapeStyle>(_ style: S) -> Text { with(.style(AnyShapeStyle(style))) }
  public func bold() -> Text { with(.bold(true)) }
  public func bold(_ isActive: Bool) -> Text { with(.bold(isActive)) }
  public func italic() -> Text { with(.italic(true)) }
  public func italic(_ isActive: Bool) -> Text { with(.italic(isActive)) }
  public func underline(_ isActive: Bool = true, color: Color? = nil) -> Text { with(.underline(isActive, color)) }
  public func strikethrough(_ isActive: Bool = true, color: Color? = nil) -> Text { with(.strikethrough(isActive, color)) }
  public func kerning(_ kerning: CGFloat) -> Text { with(.kerning(kerning)) }
  public func tracking(_ tracking: CGFloat) -> Text { with(.kerning(tracking)) }
  public func baselineOffset(_ baselineOffset: CGFloat) -> Text { with(.baseline(baselineOffset)) }
  public func monospacedDigit() -> Text { with(.monospacedDigits) }

  func runs(_ e: EnvironmentValues, _ outer: _ApxTextLook) -> [_ApxTextRun] {
    var l = outer
    // The change nearest to the text counts: `Text(..).font(a).font(b)` is in a.
    for c in changes.reversed() {
      switch c {
      case .font(let f): if let f { l.font = f.look } else { l.font = Font.body.look }
      case .weight(let w): if let w { l.font.weight = w }
      case .style(let s): l.fill = s.box.fill(e, 0)
      case .bold(let b): l.font.weight = b ? .bold : .regular
      case .italic(let i): l.font.italic = i
      case .underline(let u, let c): l.underline = u; l.lineColor = c
      case .strikethrough(let s, let c): l.strikethrough = s; l.lineColor = c
      case .kerning(let k): l.kerning = k
      case .baseline(let b): l.baseline = b
      case .monospacedDigits: l.font.monospacedDigits = true
      }
    }
    switch storage {
    case .verbatim(let s): return [_ApxTextRun(string: s, look: l)]
    case .other(let o): return o.runs(e, l)
    }
  }
  /// The characters alone, for a title of a bar, an alert, a menu.
  func string(_ e: EnvironmentValues) -> String { shown(e).map(\.string).joined() }
}
struct _ApxTextLook {
  var font: Font.Look, fill: _ApxFill, background: _ApxFill? = nil, underline = false, strikethrough = false, lineColor: Color? = nil, kerning: CGFloat = 0, baseline: CGFloat = 0
  init(_ e: EnvironmentValues) { font = (e.font ?? .body).look; fill = ForegroundStyle._apxFill(ForegroundStyle(), e, level: 0) }
}
struct _ApxTextRun { var string: String, look: _ApxTextLook }

/// Everything but a plain string.
@usableFromInline class _ApxTextStorage {
  func runs(_ e: EnvironmentValues, _ l: _ApxTextLook) -> [_ApxTextRun] { [] }
  func isSame(_ o: _ApxTextStorage) -> Bool { false }
}
final class _ApxPairStorage: _ApxTextStorage {
  let a: Text, b: Text
  init(_ a: Text, _ b: Text) { self.a = a; self.b = b }
  override func runs(_ e: EnvironmentValues, _ l: _ApxTextLook) -> [_ApxTextRun] { a.runs(e, l) + b.runs(e, l) }
  override func isSame(_ o: _ApxTextStorage) -> Bool { (o as? _ApxPairStorage).map { $0.a == a && $0.b == b } ?? false }
}
final class _ApxKeyStorage: _ApxTextStorage {
  let key: LocalizedStringKey, table: String?, bundle: Bundle?
  init(_ k: LocalizedStringKey, _ t: String?, _ b: Bundle?) { key = k; table = t; bundle = b }
  override func runs(_ e: EnvironmentValues, _ l: _ApxTextLook) -> [_ApxTextRun] { key.runs(table, bundle, e, l) }
  override func isSame(_ o: _ApxTextStorage) -> Bool { (o as? _ApxKeyStorage).map { $0.key == key && $0.table == table && $0.bundle == bundle } ?? false }
}

extension Text: View {
  public typealias Body = Never
  public static func _apxNode(_ v: Self, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    let n = old as? _ApxTextNode ?? _ApxTextNode(cx)
    if n === old, n.context.same(cx), n.text == v { return n }
    n.context = cx; n.text = v
    n.label.setUp(cx.environment)
    n.label.show(v.shown(cx.environment))
    return n
  }
}
final class _ApxTextNode: _ApxNode {
  var text: Text?
  let label: _ApxLabel
  override init(_ cx: _ApxContext) { label = _ApxLabel(cx); super.init(cx); children = [label] }
}

#if canImport(UIKit)
extension _ApxLabel {
  func show(_ runs: [_ApxTextRun]) {
    // UILabel measures and draws a plain string in one font faster than runs.
    let spacing = (ui as! _ApxTextLabel).lineSpacing
    if runs.count == 1, spacing == 0, let r = runs.first, r.look.isPlain {
      ui.attributedText = nil
      ui.font = r.look.font.uiFont; ui.textColor = r.look.fill.uiColor; ui.text = r.string
    } else {
      let all = NSMutableAttributedString()
      for r in runs { all.append(r.attributed) }
      if spacing != 0 {
        let p = NSMutableParagraphStyle()
        p.lineSpacing = spacing; p.alignment = ui.textAlignment; p.lineBreakMode = ui.lineBreakMode
        all.addAttribute(.paragraphStyle, value: p, range: NSRange(location: 0, length: all.length))
      }
      ui.attributedText = all
    }
    changed()
  }
}
extension _ApxTextLook { var isPlain: Bool { !underline && !strikethrough && kerning == 0 && baseline == 0 && background == nil } }
extension _ApxTextRun {
  var attributed: NSAttributedString {
    let s = NSMutableAttributedString(string: string), all = NSRange(location: 0, length: s.length)
    s.addAttribute(.font, value: look.font.uiFont, range: all)
    s.addAttribute(.foregroundColor, value: look.fill.uiColor, range: all)
    if let b = look.background { s.addAttribute(.backgroundColor, value: b.uiColor, range: all) }
    let line = look.lineColor.map { $0.box.kind.fill(EnvironmentValues()).uiColor }
    if look.underline {
      s.addAttribute(.underlineStyle, value: NSNumber(value: 1), range: all)
      if let line { s.addAttribute(.underlineColor, value: line, range: all) }
    }
    if look.strikethrough {
      s.addAttribute(.strikethroughStyle, value: NSNumber(value: 1), range: all)
      if let line { s.addAttribute(.strikethroughColor, value: line, range: all) }
    }
    if look.kerning != 0 { s.addAttribute(.kern, value: NSNumber(value: Double(look.kerning)), range: all) }
    if look.baseline != 0 { s.addAttribute(.baselineOffset, value: NSNumber(value: Double(look.baseline)), range: all) }
    return s
  }
}
#else
extension _ApxLabel { func show(_ runs: [_ApxTextRun]) { show(runs.map(\.string).joined()) } }
#endif
