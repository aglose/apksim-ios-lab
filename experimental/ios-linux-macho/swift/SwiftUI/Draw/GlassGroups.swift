// Glass effects that belong together: one that takes the place of another, and several that are one shape.
#if canImport(UIKit)
import CoreGraphics
import Foundation
import UIKit

/// What `glassEffectID` or `glassEffectUnion` says of the effects inside.
struct _ApxGlassName: Hashable { var id: AnyHashable, space: Namespace.ID }
/// The part of a view in the shape of its union.
struct _ApxGlassPart { let name: _ApxGlassName, glass: Glass, shape: AnyShape, place: Anchor<CGRect> }
enum _ApxGlassParts: PreferenceKey {
  static var defaultValue: [_ApxGlassPart] { [] }
  static func reduce(value: inout [_ApxGlassPart], nextValue: () -> [_ApxGlassPart]) { value += nextValue() }
}
extension EnvironmentValues {
  private enum ID {}
  private enum Union {}
  private enum Container {}
  var glassID: _ApxGlassName? { get { self[_ApxKey(ID.self, nil)] } set { self[_ApxKey(ID.self, nil)] = newValue } }
  var glassUnion: _ApxGlassName? { get { self[_ApxKey(Union.self, nil)] } set { self[_ApxKey(Union.self, nil)] = newValue } }
  /// There is a container around, which draws the unions.
  var isInGlassContainer: Bool { get { self[_ApxKey(Container.self, false)] } set { self[_ApxKey(Container.self, false)] = newValue } }
}
/// The glass itself.
struct _ApxGlassPlate: View {
  let glass: Glass, shape: AnyShape
  var body: some View {
    ZStack {
      shape.fill(glass.kind == .clear ? Material.ultraThin : Material.thin)
      if let c = glass.color { shape.fill(c.opacity(0.7)) }
      shape.stroke(Color.white.opacity(0.4), lineWidth: 0.5)
    }
  }
}
/// Behind one view: its own plate, or its part in a union.
struct _ApxGlassBack: View {
  let glass: Glass, shape: AnyShape
  @Environment(\.glassID) private var id
  @Environment(\.glassUnion) private var union
  @Environment(\.isInGlassContainer) private var isInContainer
  var body: some View {
    if glass.kind == .identity { EmptyView() } else if let union, isInContainer {
      Color.clear.anchorPreference(key: _ApxGlassParts.self, value: .bounds) { [_ApxGlassPart(name: union, glass: glass, shape: shape, place: $0)] }
    } else if let id {
      _ApxGlassPlate(glass: glass, shape: shape).matchedGeometryEffect(id: id.id, in: id.space)
    } else { _ApxGlassPlate(glass: glass, shape: shape) }
  }
}
/// Behind all of a container: a plate for each union, as large as its parts together. As documented, those of one shape and one glass.
struct _ApxGlassUnions: View {
  let parts: [_ApxGlassPart]
  private struct Whole: Identifiable { let id: Int, part: _ApxGlassPart; var rect: CGRect }
  private func wholes(_ g: GeometryProxy) -> [Whole] {
    var all: [Whole] = []
    for p in parts {
      let r = g[p.place]
      if let i = all.firstIndex(where: { $0.part.name == p.name && $0.part.glass == p.glass && _apxSame($0.part.shape, p.shape) }) { all[i].rect = all[i].rect.union(r) }
      else { all.append(Whole(id: all.count, part: p, rect: r)) }
    }
    return all
  }
  var body: some View {
    GeometryReader { g in
      ForEach(wholes(g)) { w in
        _ApxGlassPlate(glass: w.part.glass, shape: w.part.shape).frame(width: w.rect.width, height: w.rect.height).offset(x: w.rect.minX, y: w.rect.minY)
      }
    }
  }
}
/// UNDOCUMENTED: `spacing`, within which shapes flow together, does nothing here.
public struct GlassEffectContainer<Content: View>: View {
  var spacing: CGFloat?, content: Content
  public init(spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) { self.spacing = spacing; self.content = content() }
  public var body: some View {
    content.environment(\.isInGlassContainer, true)
      .backgroundPreferenceValue(_ApxGlassParts.self) { p in if !p.isEmpty { _ApxGlassUnions(parts: p) } }
      .transformPreference(_ApxGlassParts.self) { $0 = [] }
  }
}
extension GlassEffectTransition {
  public static var materialize: GlassEffectTransition { GlassEffectTransition(_apx: _ApxToken("materialize")) }
  public static var identity: GlassEffectTransition { GlassEffectTransition(_apx: _ApxToken("identity")) }
  public static var matchedGeometry: GlassEffectTransition { GlassEffectTransition(_apx: _ApxToken("matchedGeometry")) }
}
extension View {
  /// Of two effects with one name the one that comes starts where the other one was.
  nonisolated public func glassEffectID(_ id: (some Hashable & Sendable)?, in namespace: Namespace.ID) -> some View { environment(\.glassID, id.map { _ApxGlassName(id: AnyHashable($0), space: namespace) }) }
  /// Without a GlassEffectContainer around it every effect stays a shape of its own.
  nonisolated public func glassEffectUnion(id: (some Hashable & Sendable)?, namespace: Namespace.ID) -> some View { environment(\.glassUnion, id.map { _ApxGlassName(id: AnyHashable($0), space: namespace) }) }
  /// A view with glass comes and goes as any other: it fades, but for the one that has no transition. No shape comes out of one beside it.
  public func glassEffectTransition(_ transition: GlassEffectTransition) -> some View {
    if transition == .matchedGeometry { _apxGap("GlassEffectTransition.matchedGeometry: the view fades") }
    return modifier(_ApxGlassTransition(isNone: transition == .identity))
  }

  nonisolated public func backgroundExtensionEffect() -> some View { modifier(_ApxExtension(isEnabled: true)) }
  nonisolated public func backgroundExtensionEffect(isEnabled: Bool) -> some View { modifier(_ApxExtension(isEnabled: isEnabled)) }
}
private struct _ApxGlassTransition: ViewModifier {
  let isNone: Bool
  func body(content: Content) -> some View { if isNone { content.transition(.identity) } else { content } }
}

/// Mirrored and blurred copies of a view where the safe area beside it ends. They are views made of the same content, with a state of their own.
private struct _ApxExtension: ViewModifier {
  let isEnabled: Bool
  func body(content: Content) -> some View {
    content.background { if isEnabled { GeometryReader { g in copies(content, g.size, g.safeAreaInsets) } } }
  }
  @ViewBuilder private func copies(_ content: Content, _ z: CGSize, _ i: EdgeInsets) -> some View {
    ForEach(0 ..< 9, id: \.self) { n in
      let x = n % 3 - 1, y = n / 3 - 1, w = x < 0 ? i.leading : x > 0 ? i.trailing : z.width, h = y < 0 ? i.top : y > 0 ? i.bottom : z.height
      if n != 4, w > 0, h > 0 {
        // UNDOCUMENTED: how much it is blurred.
        content.frame(width: z.width, height: z.height).scaleEffect(x: x == 0 ? 1 : -1, y: y == 0 ? 1 : -1).blur(radius: 20, opaque: true)
          .frame(width: w, height: h, alignment: Alignment(horizontal: x < 0 ? .trailing : .leading, vertical: y < 0 ? .bottom : .top)).clipped()
          .offset(x: x < 0 ? -w : x > 0 ? z.width : 0, y: y < 0 ? -h : y > 0 ? z.height : 0)
          .allowsHitTesting(false).accessibilityHidden(true)
      }
    }
  }
}
#endif
