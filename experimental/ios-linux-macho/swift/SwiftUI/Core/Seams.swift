// Where the parts meet: what one owner calls and another writes. DESIGN.md, sections 4 and 7.
// A requirement of ours stands behind `#if !APX_CLIENT` and has exactly ONE default, in the extension of the protocol itself.
import Foundation

// MARK: Motion/ gives, everybody uses
extension _ApxNode {
  /// From where the value is on the screen now to `new`, by the animation of `t`, else at once. `apply` runs on each frame, sets the
  /// value and calls `sizeChanged` or draws. One run for a (node, key); ends with the node. `settle` waits for all that are not endless.
  /// Until Motion/ writes it: at once.
  public final func animate<V: Animatable>(_ key: Int, to new: V, from old: V, _ t: Transaction, apply: @escaping (V) -> Void) { apply(new) }
  /// Removal: `gone` takes the views away. A node whose transition is an identity calls it at once.
  public final func leave(_ t: Transaction, gone: @escaping () -> Void) { gone() }
}

// MARK: Draw/ gives
/// What a style is at a place: a look that a layer can have, without UIKit's types, so that styles are tested natively.
public indirect enum _ApxFill {
  case color(red: Double, green: Double, blue: Double, alpha: Double)
  case native(AnyObject)                             // a UIColor, which follows dark mode
  case gradient(stops: [(at: CGFloat, _ApxFill)], from: CGPoint, to: CGPoint, radial: Bool), material(Int), image(AnyObject), opacity(Double, _ApxFill)
}

// MARK: Controls/ gives; alerts, menus, bars, swipe actions read it
/// A button, toggle, picker row, submenu or divider as data, read from the nodes that its view made. Such nodes override `action`.
public struct _ApxAction {
  public var title: String, image: AnyObject? = nil, isDestructive = false, isCancel = false, isOn: Bool? = nil, isEnabled = true, children: [_ApxAction] = [], run: () -> Void = {}
  /// The children stand in the menu itself: a section, or a picker in a menu.
  public var isInline = false
}
public protocol _ApxActionNode: _ApxNode { var action: _ApxAction { get } }
public func _apxActions(_ n: _ApxNode) -> [_ApxAction] { if let a = n as? _ApxActionNode { return [a.action] }; return n.children.flatMap(_apxActions) }

// MARK: Lists/ reads rows without making all of them: `_ApxRowSource`, beside ForEach in Structure.swift
/// The node of a scroll view, for what is inside of it. It calls `scrollMoved()` when it has moved, or its container changed its size.
public protocol _ApxScroller: _ApxNode {
  var scrollAxes: Axis.Set { get }
  /// The room for content without what covers it: `containerRelativeFrame`.
  var containerSize: CGSize { get }
}
extension _ApxNode {
  /// The scroll view that this node is in, within its host.
  public final var scroller: (any _ApxScroller)? {
    var n = above
    while let x = n { if let s = x as? any _ApxScroller { return s }; n = x.above }
    return nil
  }
  /// What asked for places in the window, or for the size of the container, looks again.
  public final func scrollMoved() { context.host.windowMoved() }
}

// MARK: Navigation/ gives; `navigationTitle`, `toolbar`, `sheet`, `tabItem` are preferences that the nearest container reads after layout
public struct _ApxPresentation {
  public enum Kind { case sheet, cover, popover, alert, dialog }
  public var kind: Kind, owner: _ApxNode, item: AnyHashable?, content: (_ApxHost) -> Void, dismissed: () -> Void
}
public enum _ApxPresentations: PreferenceKey {
  public static var defaultValue: [_ApxPresentation] { [] }
  public static func reduce(value: inout [_ApxPresentation], nextValue: () -> [_ApxPresentation]) { value += nextValue() }
}

// MARK: App/ and Navigation/: the other trees that an app writes. As with views, the default goes on with `body` (App/Scene.swift)
open class _ApxPartNode {
  public final var context: _ApxContext, children: [_ApxPartNode] = []
  /// Keeps the state of a scene or toolbar item.
  public final let slots: _ApxNode
  public init(_ cx: _ApxContext) { context = cx; slots = _ApxPartState(cx) }
  /// State of the part changed: the owner of the tree makes it again. Set at its root.
  public final var changed: (() -> Void)? { get { (slots as! _ApxPartState).changed } set { (slots as! _ApxPartState).changed = newValue } }
  open func end() { for c in children { c.end() }; slots.end() }
}
private final class _ApxPartState: _ApxNode {
  var changed: (() -> Void)?
  override func update() { changed?() }
}

// MARK: Motion/: gestures
public final class _ApxGesture<Value> {
  public var recognizers: [AnyObject] = [], changed: (Value, inout Transaction) -> Void = { _, _ in }, ended: (Value) -> Void = { _ in }, reset: () -> Void = {}
  public init() {}
}
