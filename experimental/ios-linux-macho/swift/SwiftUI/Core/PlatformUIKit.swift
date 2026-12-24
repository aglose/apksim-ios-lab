// The runner's UIKit as the kernel's world.
#if canImport(UIKit)
import CoreGraphics
import Darwin
import Foundation
import UIKit

public typealias _ApxView = UIView
extension UIView {
  /// Where the zero of its own coordinates is in those of the view above: a scroll view moves it.
  var zero: CGPoint { let b = bounds, f = transform.isIdentity ? frame.origin : CGPoint(x: center.x - b.width / 2, y: center.y - b.height / 2); return CGPoint(x: f.x - b.origin.x, y: f.y - b.origin.y) }
}

// The runner's own functions, which are C: nothing but pointers, so Swift's calling convention is the same.
@_silgen_name("ApxCABeforeCommit") private func beforeCommit(_ f: @convention(c) (UnsafeMutableRawPointer?) -> Void, _ context: UnsafeMutableRawPointer?)
@_silgen_name("apx_main_async") private func mainAsync(_ f: @convention(c) (UnsafeMutableRawPointer?) -> Void, _ context: UnsafeMutableRawPointer?)
@_silgen_name("apx_gap") private func gap(_ what: UnsafePointer<CChar>)

private final class Work { let run: () -> Void; init(_ f: @escaping () -> Void) { run = f } }
private func call(_ p: UnsafeMutableRawPointer?) { Unmanaged<Work>.fromOpaque(p!).takeRetainedValue().run() }

func _apxIsMain() -> Bool { pthread_main_np() != 0 }
func _apxOnMain(_ f: @escaping () -> Void) { mainAsync(call, Unmanaged.passRetained(Work(f)).toOpaque()) }
func _apxGapSink(_ s: String) { gap(s) }

final class _ApxUIKit: _ApxHostPlatform {
  static let shared = _ApxUIKit()
  /// Ahead of the kit's next commit, so that the layout, the display and the start of animations of a change are one frame, a touch
  /// that comes before it finds the screen changed, and `settle`, which waits for a scheduled commit, waits for this as well.
  func schedule(_ f: @escaping () -> Void) { beforeCommit(call, Unmanaged.passRetained(Work(f)).toOpaque()) }

  func setSubviews(_ v: UIView, from old: [UIView], to new: [UIView]) {
    let keep = Set(new.map(ObjectIdentifier.init))
    for s in old where !keep.contains(ObjectIdentifier(s)) && s.superview === v { s.removeFromSuperview() }
    // Views that the app put into a hosting view itself stay, in front of ours. A view that is in its place is not touched:
    // to be put in again would end its touches and animations.
    var there = v.subviews
    for (i, w) in new.enumerated() {
      if i < there.count && there[i] === w { continue }
      if i >= there.count && w.superview !== v { v.addSubview(w); there.append(w); continue }
      v.insertSubview(w, at: numericCast(i)); there = v.subviews
    }
  }
  func inWindow(_ v: UIView, _ r: CGRect) -> CGRect { v.window == nil ? r : v.convert(r, to: nil) }
  func animate(_ a: Animation, _ body: () -> Void) {
    withoutActuallyEscaping(body) { b in
      UIView.animate(withDuration: a.duration, delay: a.delay, options: a.options, animations: { b() }, completion: nil)
    }
  }
  func still(_ body: () -> Void) { withoutActuallyEscaping(body) { b in UIView.performWithoutAnimation { b() } } }
}
extension Animation {
  var options: UIView.AnimationOptions {
    var o: UIView.AnimationOptions
    switch curve {
    case .linear: o = .curveLinear
    case .easeIn: o = .curveEaseIn
    case .easeOut: o = .curveEaseOut
    case .easeInOut: o = []
    }
    o.insert(.allowUserInteraction); o.insert(.beginFromCurrentState)
    if repeats { o.insert(.repeat) }
    if reverses { o.insert(.autoreverse) }
    return o
  }
}

final class _ApxLabel: _ApxLeaf<UILabel> {
  init(_ cx: _ApxContext) { super.init(_ApxTextLabel(), cx) }
  /// In one line, once it has been asked: most of what a stack proposes is wider.
  private var whole: CGSize?
  func changed() { whole = nil; sizeChanged() }
  override func measure(_ p: ProposedViewSize) -> CGSize {
    if let whole, (p.width ?? .infinity) >= whole.width, (p.height ?? .infinity) >= whole.height { return whole }
    let most: CGFloat = 1e5, s = ui.sizeThatFits(CGSize(width: min(p.width ?? most, most), height: min(p.height ?? most, most)))
    if p.width ?? most >= most && p.height ?? most >= most { whole = s }
    return CGSize(width: min(s.width, p.width ?? most), height: s.height)
  }
  /// The lines of a text stand by its font; a view that has none stands on its lower edge.
  override func guide(_ k: _ApxGuide, _ d: ViewDimensions) -> CGFloat? {
    guard case .vertical(let id) = k, let f = ui.font else { return nil }
    if id == VerticalAlignment.FirstBaseline.self { return f.ascender }
    return id == VerticalAlignment.LastBaseline.self ? d.height + f.descender : nil
  }
}
/// Takes the touches of all that is in it.
final class _ApxButtonView: UIControl {
  var pressed: () -> Void = {}, highlight: (Bool) -> Void = { _ in }
  init() { super.init(frame: .zero); addTarget(self, action: #selector(fire), for: .touchUpInside) }
  required init?(coder: NSCoder) { fatalError("made in code only") }
  @objc private func fire() { pressed() }
  override var isHighlighted: Bool { didSet { if isHighlighted != oldValue { highlight(isHighlighted) } } }
  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    let v = super.hitTest(point, with: event)
    return v == nil || v is UIControl ? v : self
  }
}
final class _ApxControl: _ApxPressable {
  init(_ cx: _ApxContext) {
    super.init(_ApxButtonView(), cx)
    let b = ui as! _ApxButtonView
    b.pressed = { [unowned self] in self.press() }
    b.highlight = { [unowned self] in self.isPressed = $0 }
  }
  override func enable(_ on: Bool) { (ui as! UIControl).isEnabled = on }
}
#endif
