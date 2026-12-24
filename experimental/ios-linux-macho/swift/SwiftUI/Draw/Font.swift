// Fonts: what was asked for, and the UIFont it becomes in an environment.
import Foundation
#if canImport(UIKit)
import CoreGraphics
import UIKit
#endif

@frozen public struct Font: Hashable, @unchecked Sendable {                      // LAYOUT: probed
  /// What is known of a font when it is shown.
  struct Look: Hashable { var size: CGFloat, weight: Weight = .regular, italic = false, design = Design.default, name: String? = nil, monospacedDigits = false, style: TextStyle? = nil, native: NSObject? = nil }
  indirect enum Kind: Hashable {
    case style(TextStyle, Design?, Weight?), system(CGFloat, Weight?, Design?), custom(String, CGFloat), native(NSObject)
    case weight(Kind, Weight), italic(Kind), monospacedDigits(Kind), monospaced(Kind)
  }
  @usableFromInline final class Box { let kind: Kind; init(_ k: Kind) { kind = k } }
  let box: Box
  init(_ k: Kind) { box = Box(k) }
  public static func == (a: Font, b: Font) -> Bool { a.box === b.box || a.box.kind == b.box.kind }
  public func hash(into hasher: inout Hasher) { hasher.combine(box.kind) }

  public enum TextStyle: CaseIterable, Sendable { case largeTitle, title, title2, title3, headline, subheadline, body, callout, footnote, caption, caption2 }
  public enum Design: Hashable, Sendable { case `default`, serif, rounded, monospaced }
  @frozen public struct Weight: Hashable, Sendable {                             // LAYOUT: probed
    var value: CGFloat
    // The numbers of UIFont.Weight.
    public static let ultraLight = Weight(value: -0.8)
    public static let thin = Weight(value: -0.6)
    public static let light = Weight(value: -0.4)
    public static let regular = Weight(value: 0)
    public static let medium = Weight(value: 0.23)
    public static let semibold = Weight(value: 0.3)
    public static let bold = Weight(value: 0.4)
    public static let heavy = Weight(value: 0.56)
    public static let black = Weight(value: 0.62)
  }
  public static func system(_ style: TextStyle, design: Design? = nil, weight: Weight? = nil) -> Font { Font(.style(style, design, weight)) }
  @_disfavoredOverload public static func system(_ style: TextStyle, design: Design = .default) -> Font { Font(.style(style, design, nil)) }
  public static func system(size: CGFloat, weight: Weight? = nil, design: Design? = nil) -> Font { Font(.system(size, weight, design)) }
  @_disfavoredOverload public static func system(size: CGFloat, weight: Weight = .regular, design: Design = .default) -> Font { Font(.system(size, weight, design)) }
  public static func custom(_ name: String, size: CGFloat) -> Font { Font(.custom(name, size)) }
  public static func custom(_ name: String, size: CGFloat, relativeTo textStyle: TextStyle) -> Font { Font(.custom(name, size)) }  // the size of text is always `large` here
  public static func custom(_ name: String, fixedSize: CGFloat) -> Font { Font(.custom(name, fixedSize)) }
  public static let largeTitle = system(.largeTitle)
  public static let title = system(.title)
  public static let title2 = system(.title2)
  public static let title3 = system(.title3)
  public static let headline = system(.headline)
  public static let subheadline = system(.subheadline)
  public static let body = system(.body)
  public static let callout = system(.callout)
  public static let footnote = system(.footnote)
  public static let caption = system(.caption)
  public static let caption2 = system(.caption2)
  public func weight(_ weight: Weight) -> Font { Font(.weight(box.kind, weight)) }
  public func bold() -> Font { weight(.bold) }
  public func italic() -> Font { Font(.italic(box.kind)) }
  public func monospacedDigit() -> Font { Font(.monospacedDigits(box.kind)) }
  public func monospaced() -> Font { Font(.monospaced(box.kind)) }

  var look: Look { Font.look(box.kind) }
  private static func look(_ k: Kind) -> Look {
    var l: Look
    switch k {
    case .style(let s, let d, let w): l = Look(size: s.size, weight: w ?? (s == .headline ? .semibold : .regular), design: d ?? .default, style: s)
    case .system(let s, let w, let d): l = Look(size: s, weight: w ?? .regular, design: d ?? .default)
    case .custom(let n, let s): l = Look(size: s, name: n)
    case .native(let f): l = Look(size: 0, native: f)
    case .weight(let k, let w): l = look(k); l.weight = w
    case .italic(let k): l = look(k); l.italic = true
    case .monospacedDigits(let k): l = look(k); l.monospacedDigits = true
    case .monospaced(let k): l = look(k); l.design = .monospaced
    }
    return l
  }
}
extension Font.TextStyle {
  /// The sizes at the default setting, from the Human Interface Guidelines.
  var size: CGFloat {
    switch self {
    case .largeTitle: return 34
    case .title: return 28
    case .title2: return 22
    case .title3: return 20
    case .headline, .body: return 17
    case .callout: return 16
    case .subheadline: return 15
    case .footnote: return 13
    case .caption: return 12
    case .caption2: return 11
    }
  }
}
extension EnvironmentValues {
  private enum FontTag {}
  public var font: Font? {
    get { self[_ApxKey(FontTag.self, nil)] }
    set { self[_ApxKey(FontTag.self, nil)] = newValue }
  }
}
extension View {
  @inlinable nonisolated public func font(_ font: Font?) -> some View { environment(\.font, font) }
}

#if canImport(UIKit)
extension Font { public init(_ font: UIFont) { self.init(.native(font)) } }
extension Font.TextStyle {
  var native: UIFont.TextStyle {
    switch self {
    case .largeTitle: return .largeTitle
    case .title: return .title1
    case .title2: return .title2
    case .title3: return .title3
    case .headline: return .headline
    case .body: return .body
    case .callout: return .callout
    case .subheadline: return .subheadline
    case .footnote: return .footnote
    case .caption: return .caption1
    case .caption2: return .caption2
    }
  }
}
extension Font.Look {
  var uiFont: UIFont {
    if let native { return native as! UIFont }
    // A text style follows the size that the user chose.
    let size = style.map { UIFont.preferredFont(forTextStyle: $0.native).pointSize } ?? size, weight = UIFont.Weight(rawValue: weight.value)
    var f: UIFont
    if let name {
      if let c = UIFont(name: name, size: size) { f = c } else { _apxGap("the font \(name), which is not there"); f = .systemFont(ofSize: size, weight: weight) }
    } else if design == .monospaced { f = .monospacedSystemFont(ofSize: size, weight: weight) }
    else if monospacedDigits { f = .monospacedDigitSystemFont(ofSize: size, weight: weight) }
    else { f = .systemFont(ofSize: size, weight: weight) }
    if design == .rounded || design == .serif {
      if let d = f.fontDescriptor.withDesign(design == .serif ? .serif : .rounded) { f = UIFont(descriptor: d, size: size) }
    }
    if italic, let d = f.fontDescriptor.withSymbolicTraits(f.fontDescriptor.symbolicTraits.union(.traitItalic)) { f = UIFont(descriptor: d, size: size) }
    return f
  }
}
#endif
