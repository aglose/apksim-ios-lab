// The key that a string literal in a Text is, with what was interpolated into it.
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// What an interpolation takes with a format: `%lld`, `%lf`.
public protocol _FormatSpecifiable: Equatable {
  associatedtype _Arg: CVarArg
  var _arg: _Arg { get }
  var _specifier: String { get }
}
extension Int: _FormatSpecifiable { public var _arg: Int64 { Int64(self) }; public var _specifier: String { "%lld" } }
extension Int8: _FormatSpecifiable { public var _arg: Int32 { Int32(self) }; public var _specifier: String { "%d" } }
extension Int16: _FormatSpecifiable { public var _arg: Int32 { Int32(self) }; public var _specifier: String { "%d" } }
extension Int32: _FormatSpecifiable { public var _arg: Int32 { self }; public var _specifier: String { "%d" } }
extension Int64: _FormatSpecifiable { public var _arg: Int64 { self }; public var _specifier: String { "%lld" } }
extension UInt: _FormatSpecifiable { public var _arg: UInt64 { UInt64(self) }; public var _specifier: String { "%llu" } }
extension UInt8: _FormatSpecifiable { public var _arg: UInt32 { UInt32(self) }; public var _specifier: String { "%u" } }
extension UInt16: _FormatSpecifiable { public var _arg: UInt32 { UInt32(self) }; public var _specifier: String { "%u" } }
extension UInt32: _FormatSpecifiable { public var _arg: UInt32 { self }; public var _specifier: String { "%u" } }
extension UInt64: _FormatSpecifiable { public var _arg: UInt64 { self }; public var _specifier: String { "%llu" } }
extension Float: _FormatSpecifiable { public var _arg: Float { self }; public var _specifier: String { "%f" } }
extension Double: _FormatSpecifiable { public var _arg: Double { self }; public var _specifier: String { "%lf" } }
extension CGFloat: _FormatSpecifiable { public var _arg: CGFloat { self }; public var _specifier: String { "%lf" } }

@frozen public struct LocalizedStringKey: ExpressibleByStringInterpolation, Equatable {   // LAYOUT: probed
  /// One interpolation: text, or a number with the format it has in the code, which a translation may change (`%.1f`).
  @usableFromInline enum Argument: Equatable {
    case text(Text), string(String), number(any CVarArg, isFloat: Bool)
    @usableFromInline static func == (a: Argument, b: Argument) -> Bool {
      switch (a, b) {
      case (.text(let x), .text(let y)): return x == y
      case (.string(let x), .string(let y)): return x == y
      case (.number(let x, _), .number(let y, _)): return x._cVarArgEncoding == y._cVarArgEncoding && type(of: x) == type(of: y)
      default: return false
      }
    }
  }
  var key: String
  var hasFormatting = false
  var arguments: [Argument] = []
  public init(_ value: String) { key = value }
  public init(stringLiteral value: String) { key = value }
  public init(stringInterpolation: StringInterpolation) { key = stringInterpolation.key; arguments = stringInterpolation.arguments; hasFormatting = !arguments.isEmpty }

  public struct StringInterpolation: StringInterpolationProtocol {
    var key = "", arguments: [Argument] = []
    public init(literalCapacity: Int, interpolationCount: Int) { key.reserveCapacity(literalCapacity + interpolationCount * 4) }
    public mutating func appendLiteral(_ literal: String) { key += literal.contains("%") ? literal.split(separator: "%", omittingEmptySubsequences: false).joined(separator: "%%") : literal }
    public mutating func appendInterpolation(_ string: String) { key += "%@"; arguments.append(.string(string)) }
    public mutating func appendInterpolation(_ text: Text) { key += "%@"; arguments.append(.text(text)) }
    public mutating func appendInterpolation<T: _FormatSpecifiable>(_ value: T) { appendInterpolation(value, specifier: value._specifier) }
    public mutating func appendInterpolation<T: _FormatSpecifiable>(_ value: T, specifier: String) {
      key += specifier
      arguments.append(.number(value._arg, isFloat: value._arg is Double || value._arg is Float || value._arg is CGFloat))
    }
  }

  func runs(_ table: String?, _ bundle: Bundle?, _ e: EnvironmentValues, _ l: _ApxTextLook) -> [_ApxTextRun] {
    let s = (bundle ?? .main).localizedString(forKey: key, value: key, table: table)
    return hasFormatting ? format(s, e, l) : [_ApxTextRun(string: s, look: l)]
  }
  /// `%@` and `%1$@`, numbers by the C library. A text inside keeps its own look.
  private func format(_ s: String, _ e: EnvironmentValues, _ l: _ApxTextLook) -> [_ApxTextRun] {
    var out: [_ApxTextRun] = [], text = "", next = 0
    let c = Array(s.unicodeScalars)
    var i = 0
    while i < c.count {
      if c[i] != "%" { text.unicodeScalars.append(c[i]); i += 1; continue }
      if i + 1 < c.count && c[i + 1] == "%" { text += "%"; i += 2; continue }
      var j = i + 1
      while j < c.count, !("@dDuUxXoOfFeEgGaAcCsSp".unicodeScalars.contains(c[j])) { j += 1 }
      if j == c.count { text.unicodeScalars.append(contentsOf: c[i...]); break }
      var spec = String(String.UnicodeScalarView(c[(i + 1) ... j])), n = next
      if let d = spec.firstIndex(of: "$"), let p = Int(spec[..<d]) { n = p - 1; spec = String(spec[spec.index(after: d)...]) } else { next += 1 }
      i = j + 1
      guard arguments.indices.contains(n) else { _apxGap("a format without its value: \(s)"); continue }
      switch arguments[n] {
      case .string(let v): text += v
      case .text(let t):
        if !text.isEmpty { out.append(_ApxTextRun(string: text, look: l)); text = "" }
        out += t.runs(e, l)
      case .number(let v, let isFloat):
        // A translation that takes a number as an object, or as the other kind: by its value.
        let asFloat = "fFeEgGaA".contains(spec.last!), f = asFloat == isFloat && spec.last != "@" ? spec : isFloat ? "lf" : "lld"
        text += _apxFormat("%" + f, v)
      }
    }
    if !text.isEmpty || out.isEmpty { out.append(_ApxTextRun(string: text, look: l)) }
    return out
  }
}
func _apxFormat(_ f: String, _ v: any CVarArg) -> String {
  func once(_ n: Int) -> (Int, String) {
    withUnsafeTemporaryAllocation(of: CChar.self, capacity: n) { b in
      let used = withVaList([v]) { Int(vsnprintf(b.baseAddress!, n, f, $0)) }
      return (used, String(cString: b.baseAddress!))
    }
  }
  let r = once(64)
  return r.0 < 64 ? r.1 : once(r.0 + 1).1
}
