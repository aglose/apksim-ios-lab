// Text of an AttributedString and of a formatted value, and SwiftUI's attributes. Foundation finds the scope by its symbol.
#if canImport(UIKit)
import CoreGraphics
import DeveloperToolsSupport
import Foundation
import UIKit

extension AttributeScopes {
  public var swiftUI: SwiftUIAttributes.Type { SwiftUIAttributes.self }
  /// Not here: Accessibility's attributes, whose framework has no Swift side yet.
  public struct SwiftUIAttributes: AttributeScope {
    public let font: FontAttribute
    public let foregroundColor: ForegroundColorAttribute
    public let backgroundColor: BackgroundColorAttribute
    public let strikethroughStyle: StrikethroughStyleAttribute
    public let underlineStyle: UnderlineStyleAttribute
    public let kern: KerningAttribute
    public let tracking: TrackingAttribute
    public let baselineOffset: BaselineOffsetAttribute
    public let uiKit: UIKitAttributes
    public let foundation: FoundationAttributes
  }
}
extension AttributeDynamicLookup {
  public subscript<T: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeScopes.SwiftUIAttributes, T>) -> T { self[T.self] }
}
/// UNDOCUMENTED: the names of the keys, which a program sees in `AttributedString.description` and as keys of an NSAttributedString.
extension AttributeScopes.SwiftUIAttributes {
  @frozen public enum FontAttribute: AttributedStringKey { public typealias Value = Font; public static let name = "SwiftUI.Font" }
  @frozen public enum ForegroundColorAttribute: AttributedStringKey { public typealias Value = Color; public static let name = "SwiftUI.ForegroundColor" }
  @frozen public enum BackgroundColorAttribute: AttributedStringKey { public typealias Value = Color; public static let name = "SwiftUI.BackgroundColor" }
  @frozen public enum StrikethroughStyleAttribute: AttributedStringKey { public typealias Value = Text.LineStyle; public static let name = "SwiftUI.StrikethroughStyle" }
  @frozen public enum UnderlineStyleAttribute: AttributedStringKey { public typealias Value = Text.LineStyle; public static let name = "SwiftUI.UnderlineStyle" }
  @frozen public enum KerningAttribute: AttributedStringKey { public typealias Value = CGFloat; public static let name = "SwiftUI.Kern" }
  @frozen public enum TrackingAttribute: AttributedStringKey { public typealias Value = CGFloat; public static let name = "SwiftUI.Tracking" }
  @frozen public enum BaselineOffsetAttribute: AttributedStringKey { public typealias Value = CGFloat; public static let name = "SwiftUI.BaselineOffset" }
}

final class _ApxAttributedStorage: _ApxTextStorage {
  let text: AttributedString
  init(_ s: AttributedString) { text = s }
  override func isSame(_ o: _ApxTextStorage) -> Bool { (o as? _ApxAttributedStorage)?.text == text }
  override func runs(_ e: EnvironmentValues, _ outer: _ApxTextLook) -> [_ApxTextRun] {
    typealias Ours = AttributeScopes.SwiftUIAttributes
    typealias Kit = AttributeScopes.UIKitAttributes
    return text.runs.map { r in
      var l = outer
      if let f = r[Kit.FontAttribute.self] { l.font = Font(f).look }
      if let c = r[Kit.ForegroundColorAttribute.self] { l.fill = .native(c) }
      if let c = r[Kit.BackgroundColorAttribute.self] { l.background = .native(c) }
      if let k = r[Kit.KernAttribute.self] ?? r[Kit.TrackingAttribute.self] { l.kerning = k }
      if let b = r[Kit.BaselineOffsetAttribute.self] { l.baseline = b }
      if let u = r[Kit.UnderlineStyleAttribute.self], u != [] { l.underline = true }
      if let s = r[Kit.StrikethroughStyleAttribute.self], s != [] { l.strikethrough = true }
      if r.link != nil {
        l.fill = .native(UIColor.tintColor)
        _apxGap("a link in a Text: it is drawn, a tap on it does nothing")
      }
      if let f = r[Ours.FontAttribute.self] { l.font = f.look }
      if let c = r[Ours.ForegroundColorAttribute.self] { l.fill = c.box.kind.fill(e) }
      if let c = r[Ours.BackgroundColorAttribute.self] { l.background = c.box.kind.fill(e) }
      if let u = r[Ours.UnderlineStyleAttribute.self] { l.underline = true; l.lineColor = u.color }
      if let s = r[Ours.StrikethroughStyleAttribute.self] { l.strikethrough = true; l.lineColor = s.color }
      if let k = r[Ours.KerningAttribute.self] ?? r[Ours.TrackingAttribute.self] { l.kerning = k }
      if let b = r[Ours.BaselineOffsetAttribute.self] { l.baseline = b }
      if let i = r.inlinePresentationIntent {
        if i.contains(.stronglyEmphasized) { l.font.weight = .bold }
        if i.contains(.emphasized) { l.font.italic = true }
        if i.contains(.strikethrough) { l.strikethrough = true }
        if i.contains(.code) { l.font.design = .monospaced }
      }
      return _ApxTextRun(string: String(text[r.range].characters), look: l)
    }
  }
}
/// A value with its format, which is asked again when the locale is another.
final class _ApxFormatStorage<F: FormatStyle>: _ApxTextStorage where F.FormatInput: Equatable, F.FormatOutput == String {
  let input: F.FormatInput, format: F
  init(_ i: F.FormatInput, _ f: F) { input = i; format = f }
  override func isSame(_ o: _ApxTextStorage) -> Bool { (o as? _ApxFormatStorage<F>).map { $0.input == input && $0.format == format } ?? false }
  /// The format's own locale counts unless the environment has another than the program.
  override func runs(_ e: EnvironmentValues, _ l: _ApxTextLook) -> [_ApxTextRun] {
    [_ApxTextRun(string: (e.locale == .autoupdatingCurrent || e.locale == .current ? format : format.locale(e.locale)).format(input), look: l)]
  }
}
final class _ApxResourceStorage: _ApxTextStorage {
  let resource: LocalizedStringResource
  init(_ r: LocalizedStringResource) { resource = r }
  override func isSame(_ o: _ApxTextStorage) -> Bool { (o as? _ApxResourceStorage)?.resource == resource }
  override func runs(_ e: EnvironmentValues, _ l: _ApxTextLook) -> [_ApxTextRun] { [_ApxTextRun(string: String(localized: resource), look: l)] }
}

extension Text {
  init(_apx s: _ApxTextStorage) { self.init(_apx: ""); storage = .other(s) }
  public init(_ attributedContent: AttributedString) { self.init(_apx: _ApxAttributedStorage(attributedContent)) }
  public init<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String { self.init(_apx: _ApxFormatStorage(input, format)) }
  @available(iOS 16, *) @_disfavoredOverload public init(_ resource: LocalizedStringResource) { self.init(_apx: _ApxResourceStorage(resource)) }
}

extension Color { public init(_ resource: ColorResource) { self.init(resource._apx.name, bundle: resource._apx.bundle) } }
extension Image { public init(_ resource: ImageResource) { self.init(resource._apx.name, bundle: resource._apx.bundle) } }
#endif
