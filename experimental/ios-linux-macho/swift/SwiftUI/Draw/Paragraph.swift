// What holds for whole lines of a text: how high they are, and which side they begin at.
#if canImport(UIKit)
import CoreGraphics
import CoreText
import Foundation
import UIKit

extension Text {
  public struct AlignmentStrategy: Hashable, Sendable {
    let kind: Int
    public static let `default` = AlignmentStrategy(kind: 0), layoutBased = AlignmentStrategy(kind: 1), writingDirectionBased = AlignmentStrategy(kind: 2)
  }
  public struct WritingDirectionStrategy: Hashable, Sendable {
    let kind: Int
    public static let `default` = WritingDirectionStrategy(kind: 0), contentBased = WritingDirectionStrategy(kind: 1), layoutBased = WritingDirectionStrategy(kind: 2)
  }
}
extension EnvironmentValues {
  private enum Height {}
  private enum Alignment {}
  private enum Direction {}
  public var lineHeight: AttributedString.LineHeight? { get { self[_ApxKey(Height.self, nil)] } set { self[_ApxKey(Height.self, nil)] = newValue } }
  var textAlignmentStrategy: Text.AlignmentStrategy { get { self[_ApxKey(Alignment.self, .default)] } set { self[_ApxKey(Alignment.self, .default)] = newValue } }
  var writingDirectionStrategy: Text.WritingDirectionStrategy { get { self[_ApxKey(Direction.self, .default)] } set { self[_ApxKey(Direction.self, .default)] = newValue } }
}
extension View {
  nonisolated public func lineHeight(_ lineHeight: AttributedString.LineHeight?) -> some View { environment(\.lineHeight, lineHeight) }
  nonisolated public func multilineTextAlignment(strategy: Text.AlignmentStrategy) -> some View { environment(\.textAlignmentStrategy, strategy) }
  nonisolated public func writingDirection(strategy: Text.WritingDirectionStrategy) -> some View { environment(\.writingDirectionStrategy, strategy) }
}
extension AttributedString.LineHeight {
  /// nil: as the fonts say.
  func points(_ size: CGFloat) -> CGFloat? { switch _apx { case .fonts: nil; case .points(let p): max(0, p); case .size(let k, let d): max(0, size * k + d) } }
}
private extension String {
  /// nil: nothing in it has a direction.
  var goesLeft: Bool? { utf16.lazy.compactMap { $0.isRightToLeft ? true : Unicode.Scalar($0)?.properties.isAlphabetic == true ? false : nil }.first }
}
extension _ApxTextLabel {
  /// What sets the paragraphs of a text of these runs; nil where the label's own properties say it all.
  /// The largest font counts for all lines of the text, not for its own line alone.
  func paragraphs(_ runs: [_ApxTextRun], _ e: EnvironmentValues) -> ((NSMutableAttributedString) -> Void)? {
    // UNDOCUMENTED: a paragraph goes the way of its first letter that has one.
    let base: NSWritingDirection? = e.writingDirectionStrategy == .layoutBased ? (e.layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight) : nil
    let byWords = e.textAlignmentStrategy == .writingDirectionBased && e.multilineTextAlignment != .center, atEnd = e.multilineTextAlignment == .trailing
    let size = runs.map(\.look.uiFont.pointSize).max() ?? 0, heights = runs.map { ($0.look.lineHeight ?? e.lineHeight)?.points(size) }
    guard lineSpacing != 0 || base != nil || byWords || heights.contains(where: { $0 != nil }) || runs.contains(where: { $0.look.alignment != nil }) else { rise = 0; return nil }
    if let h = heights.first ?? nil { rise = h - (runs.first?.look.uiFont.lineHeight ?? h); line = heights.compactMap { $0 }.max() ?? line } else { rise = 0 }
    return { [self] all in
      var at = 0
      for (r, h) in zip(runs, heights) {
        let n = r.image != nil ? 1 : (r.string as NSString).length
        let p = NSMutableParagraphStyle()
        p.lineSpacing = lineSpacing; p.lineBreakMode = lineBreakMode; p.alignment = textAlignment
        if let a = r.look.alignment { p.alignment = switch a { case .left: .left; case .right: .right; case .center: .center } }
        if let base { p.baseWritingDirection = base }
        if let h { p.minimumLineHeight = h; p.maximumLineHeight = h }
        all.addAttribute(.paragraphStyle, value: p, range: NSRange(location: at, length: min(n, all.length - at)))
        at += n
      }
      if byWords { align(all, base, atEnd) }
    }
  }
  private func align(_ all: NSMutableAttributedString, _ base: NSWritingDirection?, _ atEnd: Bool) {
    let s = all.string as NSString
    var i = 0
    while i < s.length {
      let r = s.paragraphRange(for: NSRange(location: i, length: 0)), toLeft = base.map { $0 == .rightToLeft } ?? s.substring(with: r).goesLeft ?? (effectiveUserInterfaceLayoutDirection == .rightToLeft)
      all.enumerateAttribute(.paragraphStyle, in: r) { v, part, _ in
        guard let p = (v as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle, p.alignment != .center else { return }
        p.alignment = toLeft != atEnd ? .right : .left
        all.addAttribute(.paragraphStyle, value: p, range: part)
      }
      i = NSMaxRange(r)
    }
  }
}
#endif
