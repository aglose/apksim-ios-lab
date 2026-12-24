// What of the environment a text and a symbol look at. Xcode writes most of these modifiers into the app as `environment(\.lineLimit, 1)`, so
// it is the key that counts, not the modifier.
import Foundation
#if canImport(UIKit)
import CoreGraphics
import UIKit
#endif

@frozen public enum TextAlignment: Hashable, CaseIterable, Sendable { case leading, center, trailing }
extension Text {
  public enum Case: Hashable { case uppercase, lowercase }
  public enum TruncationMode: Hashable { case head, tail, middle }
}
extension Image { public enum Scale: Hashable { case small, medium, large } }
public enum ColorScheme: Hashable, CaseIterable, Sendable { case light, dark }

extension EnvironmentValues {
  private enum Limit {}
  private enum Alignment {}
  private enum Truncation {}
  private enum Spacing {}
  private enum Factor {}
  private enum Case {}
  private enum Scale {}
  private enum Locale_ {}
  private enum Accent {}
  private enum Scheme {}
  private enum OwnScheme {}
  public var lineLimit: Int? { get { self[_ApxKey(Limit.self, nil)] } set { self[_ApxKey(Limit.self, nil)] = newValue } }
  public var multilineTextAlignment: TextAlignment { get { self[_ApxKey(Alignment.self, .leading)] } set { self[_ApxKey(Alignment.self, .leading)] = newValue } }
  public var truncationMode: Text.TruncationMode { get { self[_ApxKey(Truncation.self, .tail)] } set { self[_ApxKey(Truncation.self, .tail)] = newValue } }
  public var lineSpacing: CGFloat { get { self[_ApxKey(Spacing.self, 0)] } set { self[_ApxKey(Spacing.self, 0)] = newValue } }
  public var minimumScaleFactor: CGFloat { get { self[_ApxKey(Factor.self, 1)] } set { self[_ApxKey(Factor.self, 1)] = newValue } }
  public var textCase: Text.Case? { get { self[_ApxKey(Case.self, nil)] } set { self[_ApxKey(Case.self, nil)] = newValue } }
  public var imageScale: Image.Scale { get { self[_ApxKey(Scale.self, .medium)] } set { self[_ApxKey(Scale.self, .medium)] = newValue } }
  public var locale: Locale { get { ownLocale ?? .current } set { self[_ApxKey(Locale_.self, nil)] = newValue as Locale? } }
  /// nil: the program's.
  var ownLocale: Locale? { self[_ApxKey(Locale_.self, nil)] }

  /// What `Color.accentColor` is below here; nil: the app's.
  public var accentColor: Color? { get { self[_ApxKey(Accent.self, nil)] } set { self[_ApxKey(Accent.self, nil)] = newValue } }
  /// `tint(_:)` with a color, as Xcode writes it. The same place as `tint`: the nearer of the two counts.
  public var tintColor: Color? { get { tint?.box.color } set { tint = newValue.map { AnyShapeStyle($0) } } }
  var tintStyle: AnyShapeStyle { tint ?? AnyShapeStyle(Color.accentColor) }

  /// What the screen has, or what the app set for the views below. UIKit's colors go by the view that they are shown in; for those below a
  /// scheme of the app's `Color` looks at `ownScheme`.
  public var colorScheme: ColorScheme { get { ownScheme ?? screenScheme } set { self[_ApxKey(OwnScheme.self, nil)] = newValue as ColorScheme? } }
  var ownScheme: ColorScheme? { self[_ApxKey(OwnScheme.self, nil)] }
  var screenScheme: ColorScheme { get { self[_ApxKey(Scheme.self, .light)] } set { self[_ApxKey(Scheme.self, .light)] = newValue } }
}

/// A key that an app can write and that nothing here looks at. The app's own `@Environment` reads it; SwiftUI's views go on as if it were not
/// there, and that has to be said.
func _apxUnread<V>(_ name: String, _ new: V, _ standard: V) { if !_apxSame(new, standard) { _apxGap("the environment's \(name): nothing here looks at it") } }

extension View {
  @inlinable nonisolated public func lineLimit(_ number: Int?) -> some View { environment(\.lineLimit, number) }
  @inlinable nonisolated public func multilineTextAlignment(_ alignment: TextAlignment) -> some View { environment(\.multilineTextAlignment, alignment) }
  @inlinable nonisolated public func truncationMode(_ mode: Text.TruncationMode) -> some View { environment(\.truncationMode, mode) }
  @inlinable nonisolated public func lineSpacing(_ lineSpacing: CGFloat) -> some View { environment(\.lineSpacing, lineSpacing) }
  @inlinable nonisolated public func minimumScaleFactor(_ factor: CGFloat) -> some View { environment(\.minimumScaleFactor, factor) }
  @inlinable nonisolated public func textCase(_ textCase: Text.Case?) -> some View { environment(\.textCase, textCase) }
  @inlinable nonisolated public func imageScale(_ scale: Image.Scale) -> some View { environment(\.imageScale, scale) }
  @inlinable nonisolated public func accentColor(_ accentColor: Color?) -> some View { environment(\.accentColor, accentColor) }
  @inlinable nonisolated public func colorScheme(_ colorScheme: ColorScheme) -> some View { environment(\.colorScheme, colorScheme) }
  @inlinable nonisolated public func tint(_ tint: Color?) -> some View { environment(\.tintColor, tint) }
  @_disfavoredOverload nonisolated public func tint<S: ShapeStyle>(_ tint: S?) -> some View { environment(\.tint, tint.map { AnyShapeStyle($0) }) }
}

extension Text {
  /// Its runs as they are shown.
  func shown(_ e: EnvironmentValues) -> [_ApxTextRun] {
    var r = runs(e, _ApxTextLook(e))
    guard let c = e.textCase else { return r }
    for i in r.indices { r[i].string = c == .uppercase ? r[i].string.uppercased(with: e.locale) : r[i].string.lowercased(with: e.locale) }
    return r
  }
}
#if canImport(UIKit)
extension _ApxLabel {
  func setUp(_ e: EnvironmentValues) {
    ui.numberOfLines = e.lineLimit.map { max(1, $0) } ?? 0                       // UNDOCUMENTED: a limit below one is one
    ui.lineBreakMode = switch e.truncationMode { case .tail: .byTruncatingTail; case .head: .byTruncatingHead; case .middle: .byTruncatingMiddle }
    let rtl = e.layoutDirection == .rightToLeft
    ui.textAlignment = switch e.multilineTextAlignment { case .center: .center; case .leading: rtl ? .right : .left; case .trailing: rtl ? .left : .right }
    ui.adjustsFontSizeToFitWidth = e.minimumScaleFactor < 1
    ui.minimumScaleFactor = e.minimumScaleFactor
    (ui as! _ApxTextLabel).lineSpacing = e.lineSpacing
  }
}
final class _ApxTextLabel: UILabel {
  /// Goes into the paragraph style of the text that is set next.
  var lineSpacing: CGFloat = 0
}
extension Image.Scale { var symbolScale: UIImage.SymbolScale { switch self { case .small: .small; case .medium: .medium; case .large: .large } } }
extension _ApxFill {
  /// In a scheme that the app chose, whatever the screen has.
  func inScheme(_ s: ColorScheme?) -> _ApxFill {
    guard let s, case .native(let c) = self else { return self }
    return .native((c as! UIColor).resolvedColor(with: UITraitCollection(userInterfaceStyle: s == .dark ? .dark : .light)))
  }
}
#endif
