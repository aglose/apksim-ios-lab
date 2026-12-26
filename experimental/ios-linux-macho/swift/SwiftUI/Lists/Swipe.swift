// What is behind a row of a List: `swipeActions`, or Delete where the rows have `onDelete`.
#if canImport(UIKit)
import CoreGraphics
import Foundation
import UIKit

struct _ApxSwipe { let isLeading: Bool, isFull: Bool, content: AnyView }
enum _ApxSwipeKey: _ViewTraitKey { static var defaultValue: [_ApxSwipe] { [] } }
/// UNDOCUMENTED: of several modifiers for one edge all count, the inner ones nearer to the edge.
final class _ApxSwipeWrapper: _ApxWrapper {
  var value: _ApxSwipe?
  override func trait<K: _ViewTraitKey>(_ k: K.Type) -> K.Value? {
    if k != _ApxSwipeKey.self { return super.trait(k) }
    return (((super.trait(_ApxSwipeKey.self) ?? []) + [value].compactMap { $0 }) as! K.Value)
  }
}
private struct _ApxSwipeModifier: ViewModifier {
  typealias Body = Never
  let value: _ApxSwipe
  static func _apxNode<C: View>(_ m: Self, _ c: C, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    _ApxEachNode<Self, _ApxSwipeWrapper>.make(m, c, old, cx, new: { _ApxSwipeWrapper($0, $1) }, tune: { w, m in w.value = m.value })
  }
}
extension View {
  public func swipeActions<T: View>(edge: HorizontalEdge = .trailing, allowsFullSwipe: Bool = true, @ViewBuilder content: () -> T) -> some View {
    modifier(_ApxSwipeModifier(value: _ApxSwipe(isLeading: edge == .leading, isFull: allowsFullSwipe, content: AnyView(content()))))
  }
  /// For rows that are not in a List, which does by itself what this asks for.
  nonisolated public func swipeActionsContainer() -> some View { _apxGapped("swipeActionsContainer: only the rows of a List can be swiped") }
}

/// The buttons, in the room that the row leaves them. The first one is at the edge.
final class _ApxSwipeView: UIView {
  let isLeading: Bool, isFull: Bool, wanted: CGFloat
  private var buttons: [(view: UIButton, width: CGFloat)] = []
  private weak var node: _ApxCellNode?
  /// nil: there are none at this edge.
  init?(_ n: _ApxCellNode, leading: Bool) {
    let all = (n.trait(_ApxSwipeKey.self) ?? []).filter { $0.isLeading == leading }
    var found: [(action: _ApxAction, color: UIColor)] = []
    for s in all {
      let tree = AnyView._apxNode(s.content, nil, n.inside.context), own = n.inside.context.environment
      func go(_ x: _ApxNode) {
        guard let a = x as? _ApxActionNode else { for c in x.children { go(c) }; return }
        // A tint around the whole list is not one of the action.
        let e = x.context.environment, tint = e.tint.flatMap { t in own.tint.map { _apxSame($0, t) } ?? false ? nil : t }
        found.append((a.action, tint?.box.fill(e, 0).uiColor ?? (a.action.isDestructive ? .systemRed : .systemGray)))
      }
      go(tree); tree.end()
    }
    isFull = all.first?.isFull ?? true
    if !leading && !(n.trait(_ApxSwipeKey.self) ?? []).contains(where: { !$0.isLeading }) && n.canDelete {
      found.append((_ApxAction(title: "Delete", isDestructive: true, run: { [weak n] in n?.delete() }), .systemRed))
    }
    if found.isEmpty { return nil }
    isLeading = leading; node = n
    var width: CGFloat = 0
    for f in found {
      let b = UIButton(type: .custom)
      b.backgroundColor = f.color
      if let i = f.action.image as? UIImage { b.setImage(i, for: .normal); b.tintColor = .white; b.accessibilityLabel = f.action.title } else { b.setTitle(f.action.title, for: .normal) }
      b.titleLabel?.font = .preferredFont(forTextStyle: .subheadline)
      b.setTitleColor(.white, for: .normal)
      b.isEnabled = f.action.isEnabled
      let run = f.action.run, w = max(74, b.sizeThatFits(CGSize(width: 1000, height: 1000)).width + 30)
      b.addAction(UIAction { [weak n] _ in n?.ui.close(); run() }, for: .touchUpInside)
      buttons.append((b, w)); width += w
    }
    wanted = width
    super.init(frame: .zero)
    clipsToBounds = true
    for b in buttons.reversed() { addSubview(b.view) }
    first_ = found[0].action.run
  }
  required init?(coder: NSCoder) { fatalError("made in code only") }
  private var first_: () -> Void = {}
  /// The whole row has been swiped away.
  func first() { let run = first_; node?.ui.close(); run() }

  func lay(_ w: CGFloat, _ h: CGFloat, _ open: CGFloat) {
    let onRight = isLeading == (node?.context.environment.layoutDirection == .rightToLeft)
    frame = CGRect(x: onRight ? w - open : 0, y: 0, width: open, height: h)
    let part = wanted > 0 ? open / wanted : 0
    var at: CGFloat = 0
    for (i, b) in buttons.enumerated() {
      let z = i == 0 && open > w * 0.6 && isFull ? open : b.width * part
      b.view.frame = CGRect(x: onRight ? open - at - z : at, y: 0, width: z, height: h)
      at += z
    }
  }
}
#endif
