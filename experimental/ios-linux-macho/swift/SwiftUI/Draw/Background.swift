// What is drawn behind and in front of a view, in its size: background, overlay, border.
#if canImport(UIKit)
import CoreGraphics
import Foundation
import UIKit

/// An element with a second tree in its size, which changes nothing about the layout.
final class _ApxDecorated: _ApxWrapper {
  var isInFront = false, alignment = Alignment.center
  /// Edges at which a style goes on to the end of the screen, where the view reaches the safe area's edge.
  var reaches: Edge.Set = []
  func show<V: View>(_ v: V, _ a: Alignment, inFront: Bool, reaches r: Edge.Set = []) {
    if a != alignment || inFront != isInFront || r != reaches { alignment = a; isInFront = inFront; reaches = r; sizeChanged() }
    only(v, context)
  }
  override var drawn: [_ApxNode] { isInFront ? [inside] + children : children + [inside] }
  override func arrange(_ r: CGRect) {
    super.arrange(r)
    guard let layer = children.first else { return }
    if !reaches.isEmpty { layer.place(extended(r)); return }
    let p = ProposedViewSize(r.size), z = layer.size(p)
    let own = ViewDimensions(node: inside, size: r.size), its = ViewDimensions(node: layer, size: z)
    var x = own[alignment.horizontal] - its[alignment.horizontal]
    if context.environment.layoutDirection == .rightToLeft { x = r.width - x - z.width }
    layer.place(CGRect(x: r.minX + x, y: r.minY + own[alignment.vertical] - its[alignment.vertical], width: z.width, height: z.height), p)
  }
  private func extended(_ r: CGRect) -> CGRect {
    guard let all = context.host.container?.bounds, case let at = fromHere(r) else { return r }
    let safe = context.host.bounds()
    if safe == all { return r }
    let rtl = context.environment.layoutDirection == .rightToLeft
    let near = { (a: CGFloat, b: CGFloat) in abs(a - b) < 0.5 }
    let left = reaches.contains(rtl ? .trailing : .leading) && near(at.minX, safe.minX) ? at.minX - all.minX : 0
    let right = reaches.contains(rtl ? .leading : .trailing) && near(at.maxX, safe.maxX) ? all.maxX - at.maxX : 0
    let top = reaches.contains(.top) && near(at.minY, safe.minY) ? at.minY - all.minY : 0
    let bottom = reaches.contains(.bottom) && near(at.maxY, safe.maxY) ? all.maxY - at.maxY : 0
    return CGRect(x: r.minX - left, y: r.minY - top, width: r.width + left + right, height: r.height + top + bottom)
  }
  static func make<M, C: View, V: View>(_ m: M, _ c: C, _ old: _ApxNode?, _ cx: _ApxContext, inFront: Bool, _ a: Alignment = .center, reaches: Edge.Set = [], _ layer: @escaping (M) -> V) -> _ApxNode {
    _ApxEachNode<M, _ApxDecorated>.make(m, c, old, cx, new: { _ApxDecorated($0, $1) }, tune: { w, m in w.show(layer(m), a, inFront: inFront, reaches: reaches) })
  }
}

@frozen public struct _BackgroundModifier<Background: View>: ViewModifier {      // LAYOUT: probed
  public typealias Body = Never
  public var background: Background
  public var alignment: Alignment
  @inlinable public init(background: Background, alignment: Alignment = .center) { self.background = background; self.alignment = alignment }
  public static func _apxNode<C: View>(_ m: Self, _ c: C, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    _ApxEachNode<Self, _ApxDecorated>.make(m, c, old, cx, new: { _ApxDecorated($0, $1) }, tune: { w, m in w.show(_ApxLayoutView(layout: ZStackLayout(alignment: m.alignment), content: m.background), m.alignment, inFront: false) })
  }
}
@frozen public struct _OverlayModifier<Overlay: View>: ViewModifier {            // LAYOUT: probed
  public typealias Body = Never
  public var overlay: Overlay
  public var alignment: Alignment
  @inlinable public init(overlay: Overlay, alignment: Alignment = .center) { self.overlay = overlay; self.alignment = alignment }
  public static func _apxNode<C: View>(_ m: Self, _ c: C, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    _ApxEachNode<Self, _ApxDecorated>.make(m, c, old, cx, new: { _ApxDecorated($0, $1) }, tune: { w, m in w.show(_ApxLayoutView(layout: ZStackLayout(alignment: m.alignment), content: m.overlay), m.alignment, inFront: true) })
  }
}
@frozen public struct _BackgroundStyleModifier<Style: ShapeStyle>: ViewModifier {  // LAYOUT: probed
  public typealias Body = Never
  @usableFromInline var style: Style
  @usableFromInline var ignoresSafeAreaEdges: Edge.Set
  @inlinable init(style: Style, ignoresSafeAreaEdges: Edge.Set) { self.style = style; self.ignoresSafeAreaEdges = ignoresSafeAreaEdges }
  public static func _apxNode<C: View>(_ m: Self, _ c: C, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    _ApxDecorated.make(m, c, old, cx, inFront: false, reaches: m.ignoresSafeAreaEdges) { _ShapeView(shape: Rectangle(), style: $0.style) }
  }
}
public struct _OverlayStyleModifier<Style: ShapeStyle>: ViewModifier {
  public typealias Body = Never
  var style: Style, ignoresSafeAreaEdges: Edge.Set
  public static func _apxNode<C: View>(_ m: Self, _ c: C, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    _ApxDecorated.make(m, c, old, cx, inFront: true, reaches: m.ignoresSafeAreaEdges) { _ShapeView(shape: Rectangle(), style: $0.style) }
  }
}
public struct _BackgroundShapeModifier<Style: ShapeStyle, Bounds: Shape>: ViewModifier {
  public typealias Body = Never
  var style: Style, shape: Bounds, fillStyle: FillStyle
  public static func _apxNode<C: View>(_ m: Self, _ c: C, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    _ApxDecorated.make(m, c, old, cx, inFront: false) { _ShapeView(shape: $0.shape, style: $0.style, fillStyle: $0.fillStyle) }
  }
}
@frozen public struct _InsettableBackgroundShapeModifier<Style: ShapeStyle, Bounds: InsettableShape>: ViewModifier {  // LAYOUT: probed
  public typealias Body = Never
  public var style: Style
  public var shape: Bounds
  public var fillStyle: FillStyle
  @inlinable public init(style: Style, shape: Bounds, fillStyle: FillStyle) { self.style = style; self.shape = shape; self.fillStyle = fillStyle }
  public static func _apxNode<C: View>(_ m: Self, _ c: C, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    _ApxDecorated.make(m, c, old, cx, inFront: false) { _ShapeView(shape: $0.shape, style: $0.style, fillStyle: $0.fillStyle) }
  }
}

extension View {
  nonisolated public func background<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { modifier(_BackgroundModifier(background: content(), alignment: alignment)) }
  @_disfavoredOverload @inlinable nonisolated public func background<Background: View>(_ background: Background, alignment: Alignment = .center) -> some View { modifier(_BackgroundModifier(background: background, alignment: alignment)) }
  nonisolated public func background<S: ShapeStyle>(_ style: S, ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View { modifier(_BackgroundStyleModifier(style: style, ignoresSafeAreaEdges: edges)) }
  nonisolated public func background(ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View { background(BackgroundStyle(), ignoresSafeAreaEdges: edges) }
  nonisolated public func background<S: ShapeStyle, T: Shape>(_ style: S, in shape: T, fillStyle: FillStyle = FillStyle()) -> some View { modifier(_BackgroundShapeModifier(style: style, shape: shape, fillStyle: fillStyle)) }
  nonisolated public func background<S: Shape>(in shape: S, fillStyle: FillStyle = FillStyle()) -> some View { background(BackgroundStyle(), in: shape, fillStyle: fillStyle) }
  nonisolated public func background<S: ShapeStyle, T: InsettableShape>(_ style: S, in shape: T, fillStyle: FillStyle = FillStyle()) -> some View { modifier(_InsettableBackgroundShapeModifier(style: style, shape: shape, fillStyle: fillStyle)) }
  nonisolated public func background<S: InsettableShape>(in shape: S, fillStyle: FillStyle = FillStyle()) -> some View { background(BackgroundStyle(), in: shape, fillStyle: fillStyle) }
  nonisolated public func overlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { modifier(_OverlayModifier(overlay: content(), alignment: alignment)) }
  @_disfavoredOverload @inlinable nonisolated public func overlay<Overlay: View>(_ overlay: Overlay, alignment: Alignment = .center) -> some View { modifier(_OverlayModifier(overlay: overlay, alignment: alignment)) }
  nonisolated public func overlay<S: ShapeStyle>(_ style: S, ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View { modifier(_OverlayStyleModifier(style: style, ignoresSafeAreaEdges: edges)) }
  nonisolated public func overlay<S: ShapeStyle, T: Shape>(_ style: S, in shape: T, fillStyle: FillStyle = FillStyle()) -> some View { overlay(shape.fill(style, style: fillStyle)) }
  nonisolated public func border<S: ShapeStyle>(_ content: S, width: CGFloat = 1) -> some View { overlay(Rectangle().strokeBorder(content, lineWidth: width)) }
  nonisolated public func backgroundStyle<S: ShapeStyle>(_ style: S) -> some View { environment(\.backgroundStyle, AnyShapeStyle(style)) }
}
#endif
