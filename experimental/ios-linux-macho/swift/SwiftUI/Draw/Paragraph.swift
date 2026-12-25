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
extension _ApxTextLabel {
  /// What sets the paragraphs of a text of these runs; nil where the label's own properties say it all.
  /// The largest font counts for all lines of the text, not for its own line alone.
  func paragraphs(_ runs: [_ApxTextRun], _ e: EnvironmentValues) -> ((NSMutableAttributedString) -> Void)? {
    let turned = e.writingDirectionStrategy == .layoutBased && e.layoutDirection == .rightToLeft
    let size = runs.map(\.look.uiFont.pointSize).max() ?? 0, heights = runs.map { ($0.look.lineHeight ?? e.lineHeight)?.points(size) }
    guard lineSpacing != 0 || turned || heights.contains(where: { $0 != nil }) || runs.contains(where: { $0.look.alignment != nil }) else { return nil }
    if let h = heights.first ?? nil { rise = h - (runs.first?.look.uiFont.lineHeight ?? h); line = heights.compactMap { $0 }.max() ?? line }
    return { [self] all in
      var at = 0
      for (r, h) in zip(runs, heights) {
        let n = r.image != nil ? 1 : (r.string as NSString).length
        let p = NSMutableParagraphStyle()
        p.lineSpacing = lineSpacing; p.lineBreakMode = lineBreakMode; p.alignment = textAlignment
        if let a = r.look.alignment { p.alignment = switch a { case .left: .left; case .right: .right; case .center: .center } }
        if turned { p.baseWritingDirection = .rightToLeft }
        if let h { p.minimumLineHeight = h; p.maximumLineHeight = h }
        all.addAttribute(.paragraphStyle, value: p, range: NSRange(location: at, length: min(n, all.length - at)))
        at += n
      }
    }
  }
}
#endif
