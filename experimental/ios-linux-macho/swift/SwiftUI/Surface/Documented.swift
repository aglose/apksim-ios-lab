// What the documentation has and no name of swiftui-names.txt shows: functions that Xcode copies into the apps, or that few apps use. An app
// that is compiled here may call them. By hand; what somebody implements goes from here (surface.py prune). Where the documentation says
// which modifier or type a function makes, it makes that one, so that these work as soon as the type does; the others report a gap.
import Combine
import CoreData
import CoreGraphics
import Foundation
import Observation
import UIKit
import UniformTypeIdentifiers

// MARK: Structure

extension View {
    nonisolated public func overlayPreferenceValue<K: PreferenceKey, V: View>(_ key: K.Type = K.self, alignment: Alignment = .center, @ViewBuilder _ transform: @escaping (K.Value) -> V) -> some View { _apxGap("View.overlayPreferenceValue"); return self }
    nonisolated public func backgroundPreferenceValue<K: PreferenceKey, V: View>(_ key: K.Type = K.self, alignment: Alignment = .center, @ViewBuilder _ transform: @escaping (K.Value) -> V) -> some View { _apxGap("View.backgroundPreferenceValue"); return self }
    nonisolated public func anchorPreference<A, K: PreferenceKey>(key: K.Type = K.self, value: Anchor<A>.Source, transform: @escaping (Anchor<A>) -> K.Value) -> some View { _apxGap("View.anchorPreference"); return self }
    nonisolated public func transformAnchorPreference<A, K: PreferenceKey>(key: K.Type = K.self, value: Anchor<A>.Source, transform: @escaping (inout K.Value, Anchor<A>) -> Void) -> some View { _apxGap("View.transformAnchorPreference"); return self }
    nonisolated public func userActivity(_ activityType: String, isActive: Bool = true, _ update: @escaping (NSUserActivity) -> Void) -> some View { _apxGap("View.userActivity"); return self }
    nonisolated public func handlesExternalEvents(preferring: Set<String>, allowing: Set<String>) -> some View { _apxGap("View.handlesExternalEvents"); return self }
}
extension DynamicViewContent {
    nonisolated public func onDelete(perform action: ((IndexSet) -> Void)?) -> some DynamicViewContent { _apxGap("DynamicViewContent.onDelete"); return self }
    nonisolated public func onInsert(of supportedContentTypes: [UTType], perform action: @escaping (Int, [NSItemProvider]) -> Void) -> some DynamicViewContent { _apxGap("DynamicViewContent.onInsert"); return self }
}
extension Group where Content: View {
    nonisolated public init<Base: View, Result: View>(sections view: Base, @ViewBuilder transform: @escaping (Any) -> Result) where Content == Result { _apxGap("Group(sections:)"); self.init { transform(view) } }
}

// MARK: Layout

extension View {
    nonisolated public func offset(_ offset: CGSize) -> some View { modifier(_OffsetEffect(offset: offset)) }
    nonisolated public func position(_ position: CGPoint) -> some View { modifier(_PositionLayout(position: position)) }
    nonisolated public func fixedSize() -> some View { fixedSize(horizontal: true, vertical: true) }
    nonisolated public func aspectRatio(_ aspectRatio: CGFloat? = nil, contentMode: ContentMode) -> some View { modifier(_AspectRatioLayout(aspectRatio: aspectRatio, contentMode: contentMode)) }
    nonisolated public func aspectRatio(_ aspectRatio: CGSize, contentMode: ContentMode) -> some View { self.aspectRatio(aspectRatio.width / aspectRatio.height, contentMode: contentMode) }
    nonisolated public func scaledToFit() -> some View { aspectRatio(contentMode: .fit) }
    nonisolated public func scaledToFill() -> some View { aspectRatio(contentMode: .fill) }
    nonisolated public func edgesIgnoringSafeArea(_ edges: Edge.Set) -> some View { modifier(_SafeAreaIgnoringLayout(edges: edges)) }
    nonisolated public func alignmentGuide(_ g: HorizontalAlignment, computeValue: @escaping (ViewDimensions) -> CGFloat) -> some View { _apxGap("View.alignmentGuide"); return self }
    nonisolated public func alignmentGuide(_ g: VerticalAlignment, computeValue: @escaping (ViewDimensions) -> CGFloat) -> some View { _apxGap("View.alignmentGuide"); return self }
    nonisolated public func gridCellColumns(_ count: Int) -> some View { _apxGap("View.gridCellColumns"); return self }
    nonisolated public func gridCellAnchor(_ anchor: UnitPoint) -> some View { _apxGap("View.gridCellAnchor"); return self }
    nonisolated public func gridCellUnsizedAxes(_ axes: Axis.Set) -> some View { _apxGap("View.gridCellUnsizedAxes"); return self }
    nonisolated public func gridColumnAlignment(_ guide: HorizontalAlignment) -> some View { modifier(_GridAlignmentModifier(alignment: guide)) }
    nonisolated public func containerRelativeFrame(_ axes: Axis.Set, alignment: Alignment = .center, _ length: @escaping (CGFloat, Axis) -> CGFloat) -> some View { _apxGap("View.containerRelativeFrame"); return self }
    nonisolated public func safeAreaPadding(_ edges: Edge.Set = .all, _ length: CGFloat? = nil) -> some View { modifier(SafeAreaPaddingModifier(edges: edges, insets: length.map { EdgeInsets(top: $0, leading: $0, bottom: $0, trailing: $0) })) }
    nonisolated public func safeAreaPadding(_ insets: EdgeInsets) -> some View { modifier(SafeAreaPaddingModifier(edges: .all, insets: insets)) }
    nonisolated public func safeAreaPadding(_ length: CGFloat) -> some View { safeAreaPadding(.all, length) }
    nonisolated public func onGeometryChange<T: Equatable>(for type: T.Type, of transform: @escaping (GeometryProxy) -> T, action: @escaping (T) -> Void) -> some View { modifier(_GeometryActionModifier(value: transform, action: action)) }
}
extension LazyHGrid {
    nonisolated public init(rows: [GridItem], alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, pinnedViews: PinnedScrollableViews = .init(), @ViewBuilder content: () -> Content) {
        self.rows = rows; self.alignment = alignment; self.spacing = spacing; pinned = pinnedViews; self.content = content()
    }
}
extension Grid {
    nonisolated public init(alignment: Alignment = .center, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.alignment = alignment; self.horizontalSpacing = horizontalSpacing; self.verticalSpacing = verticalSpacing; self.content = content()
    }
}
extension GridRow {
    nonisolated public init(alignment: VerticalAlignment? = nil, @ViewBuilder content: () -> Content) { self.alignment = alignment; self.content = content() }
}

// MARK: Drawing

extension Shape {
    nonisolated public func fill<S: ShapeStyle>(_ content: S, style: FillStyle = FillStyle()) -> some View { _ShapeView(shape: self, style: content, fillStyle: style) }
    nonisolated public func fill(style: FillStyle = FillStyle()) -> some View { _ShapeView(shape: self, style: ForegroundStyle(), fillStyle: style) }
    nonisolated public func stroke<S: ShapeStyle>(_ content: S, style: StrokeStyle) -> some View { stroke(style: style).fill(content) }
    nonisolated public func stroke<S: ShapeStyle>(_ content: S, lineWidth: CGFloat = 1) -> some View { stroke(content, style: StrokeStyle(lineWidth: lineWidth)) }
    nonisolated public func stroke(style: StrokeStyle) -> some Shape { _StrokedShape(shape: self, style: style) }
    nonisolated public func stroke(lineWidth: CGFloat = 1) -> some Shape { stroke(style: StrokeStyle(lineWidth: lineWidth)) }
    nonisolated public func stroke<S: ShapeStyle>(_ content: S, style: StrokeStyle, antialiased: Bool) -> some View { stroke(style: style).fill(content, style: FillStyle(antialiased: antialiased)) }
    nonisolated public func stroke<S: ShapeStyle>(_ content: S, lineWidth: CGFloat = 1, antialiased: Bool) -> some View { stroke(content, style: StrokeStyle(lineWidth: lineWidth), antialiased: antialiased) }
    nonisolated public func trim(from startFraction: CGFloat = 0, to endFraction: CGFloat = 1) -> some Shape { _TrimmedShape(shape: self, startFraction: startFraction, endFraction: endFraction) }
    nonisolated public func size(_ size: CGSize) -> some Shape { _SizedShape(shape: self, size: size) }
    nonisolated public func size(width: CGFloat, height: CGFloat) -> some Shape { _SizedShape(shape: self, size: CGSize(width: width, height: height)) }
    nonisolated public func rotation(_ angle: Angle, anchor: UnitPoint = .center) -> some Shape { _apxGap("Shape.rotation"); return self }
    nonisolated public func scale(_ scale: CGFloat, anchor: UnitPoint = .center) -> some Shape { _apxGap("Shape.scale"); return self }
    nonisolated public func scale(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> some Shape { _apxGap("Shape.scale"); return self }
    nonisolated public func offset(_ offset: CGSize) -> some Shape { _apxGap("Shape.offset"); return self }
    nonisolated public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some Shape { _apxGap("Shape.offset"); return self }
    nonisolated public func transform(_ transform: CGAffineTransform) -> some Shape { _apxGap("Shape.transform"); return self }
}
extension InsettableShape {
    nonisolated public func strokeBorder<S: ShapeStyle>(_ content: S, style: StrokeStyle, antialiased: Bool = true) -> some View { inset(by: style.lineWidth / 2).stroke(style: style).fill(content, style: FillStyle(antialiased: antialiased)) }
    nonisolated public func strokeBorder<S: ShapeStyle>(_ content: S, lineWidth: CGFloat = 1, antialiased: Bool = true) -> some View { strokeBorder(content, style: StrokeStyle(lineWidth: lineWidth), antialiased: antialiased) }
    nonisolated public func strokeBorder(style: StrokeStyle, antialiased: Bool = true) -> some View { strokeBorder(ForegroundStyle(), style: style, antialiased: antialiased) }
    nonisolated public func strokeBorder(lineWidth: CGFloat = 1, antialiased: Bool = true) -> some View { strokeBorder(ForegroundStyle(), lineWidth: lineWidth, antialiased: antialiased) }
}
extension Shape where Self == RoundedRectangle {
    @_alwaysEmitIntoClient public static func rect(cornerSize: CGSize, style: RoundedCornerStyle = .continuous) -> RoundedRectangle { RoundedRectangle(cornerSize: cornerSize, style: style) }
    @_alwaysEmitIntoClient public static func rect(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) -> RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius, style: style) }
}
extension Shape where Self == UnevenRoundedRectangle {
    @_alwaysEmitIntoClient public static func rect(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0, topTrailingRadius: CGFloat = 0, style: RoundedCornerStyle = .continuous) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: topLeadingRadius, bottomLeadingRadius: bottomLeadingRadius, bottomTrailingRadius: bottomTrailingRadius, topTrailingRadius: topTrailingRadius, style: style)
    }
}
extension Shape where Self == Capsule { @_alwaysEmitIntoClient public static func capsule(style: RoundedCornerStyle) -> Capsule { Capsule(style: style) } }
extension LinearGradient {
    nonisolated public init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) { self.init(gradient: Gradient(colors: colors), startPoint: startPoint, endPoint: endPoint) }
    nonisolated public init(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) { self.init(gradient: Gradient(stops: stops), startPoint: startPoint, endPoint: endPoint) }
}
extension ShapeStyle where Self == LinearGradient {
    @_alwaysEmitIntoClient public static func linearGradient(_ gradient: Gradient, startPoint: UnitPoint, endPoint: UnitPoint) -> LinearGradient { LinearGradient(gradient: gradient, startPoint: startPoint, endPoint: endPoint) }
    @_alwaysEmitIntoClient public static func linearGradient(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) -> LinearGradient { LinearGradient(gradient: Gradient(colors: colors), startPoint: startPoint, endPoint: endPoint) }
    @_alwaysEmitIntoClient public static func linearGradient(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) -> LinearGradient { LinearGradient(gradient: Gradient(stops: stops), startPoint: startPoint, endPoint: endPoint) }
}
extension RadialGradient {
    nonisolated public init(colors: [Color], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) { self.init(gradient: Gradient(colors: colors), center: center, startRadius: startRadius, endRadius: endRadius) }
    nonisolated public init(stops: [Gradient.Stop], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) { self.init(gradient: Gradient(stops: stops), center: center, startRadius: startRadius, endRadius: endRadius) }
}
extension ShapeStyle where Self == RadialGradient {
    @_alwaysEmitIntoClient public static func radialGradient(_ gradient: Gradient, center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) -> RadialGradient { RadialGradient(gradient: gradient, center: center, startRadius: startRadius, endRadius: endRadius) }
    @_alwaysEmitIntoClient public static func radialGradient(colors: [Color], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) -> RadialGradient { RadialGradient(gradient: Gradient(colors: colors), center: center, startRadius: startRadius, endRadius: endRadius) }
    @_alwaysEmitIntoClient public static func radialGradient(stops: [Gradient.Stop], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) -> RadialGradient { RadialGradient(gradient: Gradient(stops: stops), center: center, startRadius: startRadius, endRadius: endRadius) }
}
extension AngularGradient {
    nonisolated public init(colors: [Color], center: UnitPoint, startAngle: Angle, endAngle: Angle) { self.init(gradient: Gradient(colors: colors), center: center, startAngle: startAngle, endAngle: endAngle) }
    nonisolated public init(stops: [Gradient.Stop], center: UnitPoint, startAngle: Angle, endAngle: Angle) { self.init(gradient: Gradient(stops: stops), center: center, startAngle: startAngle, endAngle: endAngle) }
}
extension ShapeStyle where Self == AngularGradient {
    @_alwaysEmitIntoClient public static func angularGradient(_ gradient: Gradient, center: UnitPoint, startAngle: Angle, endAngle: Angle) -> AngularGradient { AngularGradient(gradient: gradient, center: center, startAngle: startAngle, endAngle: endAngle) }
    @_alwaysEmitIntoClient public static func angularGradient(colors: [Color], center: UnitPoint, startAngle: Angle, endAngle: Angle) -> AngularGradient { AngularGradient(gradient: Gradient(colors: colors), center: center, startAngle: startAngle, endAngle: endAngle) }
    @_alwaysEmitIntoClient public static func angularGradient(stops: [Gradient.Stop], center: UnitPoint, startAngle: Angle, endAngle: Angle) -> AngularGradient { AngularGradient(gradient: Gradient(stops: stops), center: center, startAngle: startAngle, endAngle: endAngle) }
}
extension AngularGradient {
    nonisolated public init(gradient: Gradient, center: UnitPoint, angle: Angle = .zero) { self.init(gradient: gradient, center: center, startAngle: angle, endAngle: .radians(angle.radians + 2 * .pi)) }
    nonisolated public init(colors: [Color], center: UnitPoint, angle: Angle = .zero) { self.init(gradient: Gradient(colors: colors), center: center, startAngle: angle, endAngle: .radians(angle.radians + 2 * .pi)) }
    nonisolated public init(stops: [Gradient.Stop], center: UnitPoint, angle: Angle = .zero) { self.init(gradient: Gradient(stops: stops), center: center, startAngle: angle, endAngle: .radians(angle.radians + 2 * .pi)) }
}
extension ShapeStyle where Self == AngularGradient {
    @_alwaysEmitIntoClient public static func conicGradient(_ gradient: Gradient, center: UnitPoint, angle: Angle = .zero) -> AngularGradient { AngularGradient(gradient: gradient, center: center, startAngle: angle, endAngle: .radians(angle.radians + 2 * .pi)) }
    @_alwaysEmitIntoClient public static func conicGradient(colors: [Color], center: UnitPoint, angle: Angle = .zero) -> AngularGradient { AngularGradient(gradient: Gradient(colors: colors), center: center, startAngle: angle, endAngle: .radians(angle.radians + 2 * .pi)) }
    @_alwaysEmitIntoClient public static func conicGradient(stops: [Gradient.Stop], center: UnitPoint, angle: Angle = .zero) -> AngularGradient { AngularGradient(gradient: Gradient(stops: stops), center: center, startAngle: angle, endAngle: .radians(angle.radians + 2 * .pi)) }
}
extension EllipticalGradient {
    nonisolated public init(colors: [Color], center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) { self.init(gradient: Gradient(colors: colors), center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction) }
    nonisolated public init(stops: [Gradient.Stop], center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) { self.init(gradient: Gradient(stops: stops), center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction) }
}
extension ShapeStyle where Self == EllipticalGradient {
    @_alwaysEmitIntoClient public static func ellipticalGradient(_ gradient: Gradient, center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) -> EllipticalGradient { EllipticalGradient(gradient: gradient, center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction) }
    @_alwaysEmitIntoClient public static func ellipticalGradient(colors: [Color], center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) -> EllipticalGradient { EllipticalGradient(gradient: Gradient(colors: colors), center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction) }
    @_alwaysEmitIntoClient public static func ellipticalGradient(stops: [Gradient.Stop], center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) -> EllipticalGradient { EllipticalGradient(gradient: Gradient(stops: stops), center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction) }
}
extension Path {
    /// Clockwise as on a screen whose y goes up, which is how the documentation of UIKit and that of this one differ.
    public mutating func addArc(center: CGPoint, radius: CGFloat, startAngle: Angle, endAngle: Angle, clockwise: Bool, transform: CGAffineTransform = .identity) {
        let to = _apxOwn(); to.addArc(center: center, radius: radius, startAngle: CGFloat(startAngle.radians), endAngle: CGFloat(endAngle.radians), clockwise: clockwise, transform: transform)
    }
    public mutating func addRelativeArc(center: CGPoint, radius: CGFloat, startAngle: Angle, delta: Angle, transform: CGAffineTransform = .identity) {
        let to = _apxOwn(); to.addRelativeArc(center: center, radius: radius, startAngle: CGFloat(startAngle.radians), delta: CGFloat(delta.radians), transform: transform)
    }
    public mutating func addQuadCurve(to p: CGPoint, control cp: CGPoint) { _apxOwn().addQuadCurve(to: p, control: cp) }
    public mutating func addRoundedRect(in rect: CGRect, cornerSize: CGSize, style: RoundedCornerStyle = .circular, transform: CGAffineTransform = .identity) {
        _apxOwn().addRoundedRect(in: rect, cornerWidth: min(cornerSize.width, rect.width / 2), cornerHeight: min(cornerSize.height, rect.height / 2), transform: transform)
    }
    public mutating func addRects(_ rects: [CGRect], transform: CGAffineTransform = .identity) { _apxOwn().addRects(rects, transform: transform) }
    public mutating func addPath(_ path: Path, transform: CGAffineTransform = .identity) { _apxOwn().addPath(path.cgPath, transform: transform) }
    public init(_ rect: CGRect) { self.init(CGPath(rect: rect, transform: nil)) }
    public init(roundedRect rect: CGRect, cornerSize: CGSize, style: RoundedCornerStyle = .circular) { self.init(); addRoundedRect(in: rect, cornerSize: cornerSize, style: style) }
    public var isEmpty: Bool { cgPath.isEmpty }
    public var boundingRect: CGRect { cgPath.boundingBoxOfPath }
    public var currentPoint: CGPoint? { isEmpty ? nil : cgPath.currentPoint }
    public func contains(_ p: CGPoint, eoFill: Bool = false) -> Bool { cgPath.contains(p, using: eoFill ? .evenOdd : .winding) }
}
extension Material { public static var ultraThick: Material { Material(_apx: _ApxToken("ultraThick")) } }
extension ShapeStyle where Self == Material {
    @_alwaysEmitIntoClient public static var ultraThinMaterial: Material { .ultraThin }
    @_alwaysEmitIntoClient public static var thinMaterial: Material { .thin }
    @_alwaysEmitIntoClient public static var regularMaterial: Material { .regular }
    @_alwaysEmitIntoClient public static var thickMaterial: Material { .thick }
    @_alwaysEmitIntoClient public static var ultraThickMaterial: Material { .ultraThick }
}
extension Color { public var gradient: AnyGradient { _apxGap("Color.gradient, of one color for now"); return AnyGradient(Gradient(colors: [self, self])) } }
extension ProjectionTransform {
    public init(_ m: CGAffineTransform) { self.init(); m11 = m.a; m12 = m.b; m21 = m.c; m22 = m.d; m31 = m.tx; m32 = m.ty }
    public var isIdentity: Bool { m11 == 1 && m12 == 0 && m13 == 0 && m21 == 0 && m22 == 1 && m23 == 0 && m31 == 0 && m32 == 0 && m33 == 1 }
    public var isAffine: Bool { m13 == 0 && m23 == 0 && m33 == 1 }
}
extension Image {
    public init(decorative name: String, bundle: Bundle? = nil) { self.init(name, bundle: bundle) }
}
extension ShapeStyle {
    @_alwaysEmitIntoClient public func blendMode(_ mode: BlendMode) -> some ShapeStyle { _apxGap("ShapeStyle.blendMode"); return self }
}
extension View {
    nonisolated public func overlay<S: ShapeStyle>(_ style: S, ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View { modifier(_OverlayStyleModifier(style: style, ignoresSafeAreaEdges: edges)) }
    nonisolated public func overlay<S: ShapeStyle, T: Shape>(_ style: S, in shape: T, fillStyle: FillStyle = FillStyle()) -> some View { overlay(shape.fill(style, style: fillStyle)) }
    nonisolated public func background<S: Shape>(in shape: S, fillStyle: FillStyle = FillStyle()) -> some View { background(BackgroundStyle(), in: shape, fillStyle: fillStyle) }
    nonisolated public func background(ignoresSafeAreaEdges edges: Edge.Set = .all) -> some View { background(BackgroundStyle(), ignoresSafeAreaEdges: edges) }
    nonisolated public func cornerRadius(_ radius: CGFloat, antialiased: Bool = true) -> some View { clipShape(RoundedRectangle(cornerRadius: radius, style: .circular), style: FillStyle(antialiased: antialiased)) }
    nonisolated public func border<S: ShapeStyle>(_ content: S, width: CGFloat = 1) -> some View { overlay(Rectangle().strokeBorder(content, lineWidth: width)) }
    nonisolated public func scaleEffect(_ scale: CGSize, anchor: UnitPoint = .center) -> some View { modifier(_ScaleEffect(scale: scale, anchor: anchor)) }
    nonisolated public func scaleEffect(_ s: CGFloat, anchor: UnitPoint = .center) -> some View { scaleEffect(CGSize(width: s, height: s), anchor: anchor) }
    nonisolated public func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> some View { scaleEffect(CGSize(width: x, height: y), anchor: anchor) }
    nonisolated public func rotationEffect(_ angle: Angle, anchor: UnitPoint = .center) -> some View { modifier(_RotationEffect(angle: angle, anchor: anchor)) }
    nonisolated public func rotation3DEffect(_ angle: Angle, axis: (x: CGFloat, y: CGFloat, z: CGFloat), anchor: UnitPoint = .center, anchorZ: CGFloat = 0, perspective: CGFloat = 1) -> some View {
        modifier(_Rotation3DEffect(angle: angle, axis: axis, anchor: anchor, anchorZ: anchorZ, perspective: perspective))
    }
    nonisolated public func shadow(color: Color = Color(.sRGBLinear, white: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View { modifier(_ShadowEffect(color: color, radius: radius, offset: CGSize(width: x, height: y))) }
    nonisolated public func blur(radius: CGFloat, opaque: Bool = false) -> some View { modifier(_BlurEffect(radius: radius, isOpaque: opaque)) }
    nonisolated public func saturation(_ amount: Double) -> some View { modifier(_SaturationEffect(amount: amount)) }
    nonisolated public func blendMode(_ blendMode: BlendMode) -> some View { modifier(_BlendModeEffect(blendMode: blendMode)) }
    nonisolated public func compositingGroup() -> some View { modifier(_CompositingGroupEffect()) }
    nonisolated public func drawingGroup(opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear) -> some View { modifier(_CompositingGroupEffect()) }
    nonisolated public func brightness(_ amount: Double) -> some View { _apxGap("View.brightness"); return self }
    nonisolated public func contrast(_ amount: Double) -> some View { _apxGap("View.contrast"); return self }
    nonisolated public func grayscale(_ amount: Double) -> some View { _apxGap("View.grayscale"); return self }
    nonisolated public func hueRotation(_ angle: Angle) -> some View { _apxGap("View.hueRotation"); return self }
    nonisolated public func colorInvert() -> some View { _apxGap("View.colorInvert"); return self }
    nonisolated public func colorMultiply(_ color: Color) -> some View { _apxGap("View.colorMultiply"); return self }
    nonisolated public func luminanceToAlpha() -> some View { _apxGap("View.luminanceToAlpha"); return self }
    nonisolated public func projectionEffect(_ transform: ProjectionTransform) -> some View { _apxGap("View.projectionEffect"); return self }
    nonisolated public func transformEffect(_ transform: CGAffineTransform) -> some View { _apxGap("View.transformEffect"); return self }
    nonisolated public func contentShape<S: Shape>(_ kind: ContentShapeKinds, _ shape: S, eoFill: Bool = false) -> some View { modifier(_ContentShapeKindModifier(shape: shape, eoFill: eoFill, kind: kind)) }
    nonisolated public func symbolRenderingMode(_ mode: SymbolRenderingMode?) -> some View { environment(\.symbolRenderingMode, mode) }
    nonisolated public func allowsTightening(_ flag: Bool) -> some View { environment(\.allowsTightening, flag) }
    nonisolated public func kerning(_ kerning: CGFloat) -> some View { _apxGap("View.kerning"); return self }
    nonisolated public func tracking(_ tracking: CGFloat) -> some View { _apxGap("View.tracking"); return self }
    nonisolated public func baselineOffset(_ baselineOffset: CGFloat) -> some View { _apxGap("View.baselineOffset"); return self }
    nonisolated public func underline(_ isActive: Bool = true, pattern: Text.LineStyle.Pattern = .solid, color: Color? = nil) -> some View { _apxGap("View.underline"); return self }
    nonisolated public func strikethrough(_ isActive: Bool = true, pattern: Text.LineStyle.Pattern = .solid, color: Color? = nil) -> some View { _apxGap("View.strikethrough"); return self }
    nonisolated public func fontDesign(_ design: Font.Design?) -> some View { _apxGap("View.fontDesign"); return self }
    nonisolated public func fontWidth(_ width: Font.Width?) -> some View { _apxGap("View.fontWidth"); return self }
    nonisolated public func monospaced(_ isActive: Bool = true) -> some View { _apxGap("View.monospaced"); return self }
    nonisolated public func lineLimit(_ limit: ClosedRange<Int>) -> some View { _apxGap("View.lineLimit(ClosedRange)"); return lineLimit(limit.upperBound) }
    nonisolated public func lineLimit(_ limit: PartialRangeFrom<Int>) -> some View { _apxGap("View.lineLimit(PartialRangeFrom)"); return self }
    nonisolated public func lineLimit(_ limit: PartialRangeThrough<Int>) -> some View { lineLimit(limit.upperBound) }
    nonisolated public func privacySensitive(_ sensitive: Bool = true) -> some View { self }
    nonisolated public func redacted(reason: RedactionReasons) -> some View { _apxGap("View.redacted"); return self }
    nonisolated public func flipsForRightToLeftLayoutDirection(_ enabled: Bool) -> some View { _apxGap("View.flipsForRightToLeftLayoutDirection"); return self }
    nonisolated public func backgroundStyle<S: ShapeStyle>(_ style: S) -> some View { _apxGap("View.backgroundStyle"); return self }
}
extension Canvas where Symbols == EmptyView {
    nonisolated public init(opaque: Bool = false, colorMode: ColorRenderingMode = .nonLinear, rendersAsynchronously: Bool = false, renderer: @escaping (inout GraphicsContext, CGSize) -> Void) {
        self.symbols = EmptyView(); self.renderer = renderer; self.isOpaque = opaque; self.colorMode = colorMode; self.rendersAsynchronously = rendersAsynchronously
    }
}

// MARK: Controls

extension View {
    nonisolated public func autocapitalization(_ style: UITextAutocapitalizationType) -> some View { _apxGap("View.autocapitalization"); return self }
    nonisolated public func autocorrectionDisabled(_ disable: Bool = true) -> some View { disableAutocorrection(disable) }
    nonisolated public func textContentType(_ textContentType: UITextContentType?) -> some View { environment(\.textContentType, textContentType?.rawValue) }
    nonisolated public func menuStyle<S: MenuStyle>(_ style: S) -> some View { _apxGap("View.menuStyle"); return self }
    nonisolated public func menuIndicator(_ visibility: Visibility) -> some View { environment(\.menuIndicatorVisibility, visibility) }
    nonisolated public func groupBoxStyle<S: GroupBoxStyle>(_ style: S) -> some View { _apxGap("View.groupBoxStyle"); return self }
    nonisolated public func disclosureGroupStyle<S: DisclosureGroupStyle>(_ style: S) -> some View { _apxGap("View.disclosureGroupStyle"); return self }
    nonisolated public func labeledContentStyle<S: LabeledContentStyle>(_ style: S) -> some View { _apxGap("View.labeledContentStyle"); return self }
    nonisolated public func buttonBorderShape(_ shape: ButtonBorderShape) -> some View { environment(\._buttonBorderShape, shape) }
    nonisolated public func defaultFocus<V: Hashable>(_ binding: FocusState<V>.Binding, _ value: V, priority: DefaultFocusEvaluationPriority = .automatic) -> some View { _apxGap("View.defaultFocus"); return self }
    nonisolated public func focusable(_ isFocusable: Bool = true) -> some View { focusable(isFocusable, interactions: .automatic) }
    nonisolated public func submitScope(_ isBlocking: Bool = true) -> some View { _apxGap("View.submitScope"); return self }
    nonisolated public func contextMenu<M: View, P: View>(@ViewBuilder menuItems: () -> M, @ViewBuilder preview: () -> P) -> some View { _apxGap("View.contextMenu(preview:)"); return self }
}
public struct DefaultFocusEvaluationPriority { let isUser: Bool; public static let automatic = DefaultFocusEvaluationPriority(isUser: false), userInitiated = DefaultFocusEvaluationPriority(isUser: true) }
extension Stepper {
    nonisolated public init<V: Strideable>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> Label) { self.init(value: value, in: bounds, step: step, onEditingChanged: { _ in }, label: label) }
}
// The order of the arguments that apps name; where a condition stands, on the extension or on the function, is part of the name.
extension Slider where ValueLabel == EmptyView {
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, onEditingChanged: @escaping (Bool) -> Void = { _ in }, @ViewBuilder label: () -> Label) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, in: bounds, label: label, onEditingChanged: onEditingChanged)
    }
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in }, @ViewBuilder label: () -> Label) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, in: bounds, step: step, label: label, onEditingChanged: onEditingChanged)
    }
}
extension Slider {
    @_disfavoredOverload nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, @ViewBuilder label: () -> Label, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint, ValueLabel == EmptyView {
        self.value = Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = V($0) }); self.bounds = Double(bounds.lowerBound)...Double(bounds.upperBound); self.label = label(); self.onEditingChanged = onEditingChanged
    }
    @_disfavoredOverload nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> Label, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint, ValueLabel == EmptyView {
        self.init(value: value, in: bounds, label: label, onEditingChanged: onEditingChanged); self.step = Double(step)
    }
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V> = 0...1, @ViewBuilder label: () -> Label, @ViewBuilder minimumValueLabel: () -> ValueLabel, @ViewBuilder maximumValueLabel: () -> ValueLabel, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.value = Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = V($0) }); self.bounds = Double(bounds.lowerBound)...Double(bounds.upperBound); self.label = label(); minimum = minimumValueLabel(); maximum = maximumValueLabel()
        self.onEditingChanged = onEditingChanged
    }
    nonisolated public init<V: BinaryFloatingPoint>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> Label, @ViewBuilder minimumValueLabel: () -> ValueLabel, @ViewBuilder maximumValueLabel: () -> ValueLabel, onEditingChanged: @escaping (Bool) -> Void = { _ in }) where V.Stride: BinaryFloatingPoint {
        self.init(value: value, in: bounds, label: label, minimumValueLabel: minimumValueLabel, maximumValueLabel: maximumValueLabel, onEditingChanged: onEditingChanged); self.step = Double(step)
    }
}
extension Link {
    nonisolated public init(destination: URL, @ViewBuilder label: () -> Label) { self.destination = destination; self.label = label() }
}
extension Link where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, destination: URL) { self.init(destination: destination) { Text(titleKey) } }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, destination: URL) { self.init(destination: destination) { Text(title) } }
}
extension Menu {
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { self.content = content(); self.label = label() }
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label, primaryAction: @escaping () -> Void) { self.content = content(); self.label = label(); self.primaryAction = primaryAction }
}
extension Menu {
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) where Label == Text { self.init(content: content) { Text(titleKey) } }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) where Label == Text { self.init(content: content) { Text(title) } }
}
extension Menu where Label == SwiftUI.Label<Text, Image> {
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> Content) { self.init(content: content) { SwiftUI.Label(titleKey, systemImage: systemImage) } }
}
extension GroupBox {
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { self.content = content(); self.label = label() }
}
extension GroupBox where Label == EmptyView { nonisolated public init(@ViewBuilder content: () -> Content) { self.content = content(); label = EmptyView() } }
extension GroupBox where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) { self.content = content(); label = Text(titleKey) }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) { self.content = content(); label = Text(title) }
}
extension LabeledContent where Label: View, Content: View {
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { self.content = content(); self.label = label() }
}
extension LabeledContent where Label == Text, Content: View {
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) { self.content = content(); label = Text(titleKey) }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) { self.content = content(); label = Text(title) }
}
extension Picker where Label == Text {
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) { self.selection = selection; label = Text(title); self.content = content() }
}
extension Picker where Label == SwiftUI.Label<Text, Image> {
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) { self.selection = selection; label = SwiftUI.Label(titleKey, systemImage: systemImage); self.content = content() }
}
extension ProgressView where CurrentValueLabel == EmptyView, Label: View {
    nonisolated public init(@ViewBuilder label: () -> Label) { self.label = label() }
}
extension ProgressView {
    nonisolated public init<V: BinaryFloatingPoint>(_ titleKey: LocalizedStringKey, value: V?, total: V = 1) where Label == Text, CurrentValueLabel == EmptyView { fraction = value.map { Double($0 / total) }; label = Text(titleKey) }
}
extension ProgressView {
    nonisolated public init<V: BinaryFloatingPoint>(value: V?, total: V = 1, @ViewBuilder label: () -> Label) where CurrentValueLabel == EmptyView { fraction = value.map { Double($0 / total) }; self.label = label() }
    nonisolated public init<V: BinaryFloatingPoint>(value: V?, total: V = 1, @ViewBuilder label: () -> Label, @ViewBuilder currentValueLabel: () -> CurrentValueLabel) { fraction = value.map { Double($0 / total) }; self.label = label(); self.currentValueLabel = currentValueLabel() }
}
extension Picker {
    nonisolated public init(selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { self.selection = selection; self.content = content(); self.label = label() }
}
extension DatePicker {
    nonisolated public init(selection: Binding<Date>, displayedComponents: DatePickerComponents = [.hourAndMinute, .date], @ViewBuilder label: () -> Label) { self.selection = selection; components = displayedComponents; self.label = label() }
    nonisolated public init(selection: Binding<Date>, in range: PartialRangeFrom<Date>, displayedComponents: DatePickerComponents = [.hourAndMinute, .date], @ViewBuilder label: () -> Label) { self.selection = selection; from = range.lowerBound; components = displayedComponents; self.label = label() }
}
extension DatePicker where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, displayedComponents: DatePickerComponents = [.hourAndMinute, .date]) { self.init(selection: selection, displayedComponents: displayedComponents) { Text(titleKey) } }
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, in range: ClosedRange<Date>, displayedComponents: DatePickerComponents = [.hourAndMinute, .date]) { self.init(selection: selection, in: range, displayedComponents: displayedComponents) { Text(titleKey) } }
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Date>, in range: PartialRangeFrom<Date>, displayedComponents: DatePickerComponents = [.hourAndMinute, .date]) { self.init(selection: selection, in: range, displayedComponents: displayedComponents) { Text(titleKey) } }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<Date>, displayedComponents: DatePickerComponents = [.hourAndMinute, .date]) { self.init(selection: selection, displayedComponents: displayedComponents) { Text(title) } }
}
extension SecureField {
    nonisolated public init(text: Binding<String>, prompt: Text? = nil, @ViewBuilder label: () -> Label) { self.text = text; self.prompt = prompt; self.label = label() }
}
extension SecureField where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, text: Binding<String>) { self.init(text: text) { Text(titleKey) } }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, text: Binding<String>) { self.init(text: text) { Text(title) } }
}
extension AsyncImage {
    nonisolated public init(url: URL?, scale: CGFloat = 1) where Content == Image { self.init(url: url, scale: scale) { $0.image ?? Image(uiImage: UIImage()) } }
    nonisolated public init<I: View, P: View>(url: URL?, scale: CGFloat = 1, @ViewBuilder content: @escaping (Image) -> I, @ViewBuilder placeholder: @escaping () -> P) where Content == _ConditionalContent<I, P> {
        self.init(url: url, scale: scale) { if let image = $0.image { content(image) } else { placeholder() } }
    }
}
extension Gauge where CurrentValueLabel == EmptyView, BoundsLabel == EmptyView, MarkedValueLabels == EmptyView {
    nonisolated public init<V: BinaryFloatingPoint>(value: V, @ViewBuilder label: () -> Label) { self.init(value: value, in: 0...1, label: label) }
}
extension KeyEquivalent {
    public static let pageUp = KeyEquivalent("\u{F72C}"), pageDown = KeyEquivalent("\u{F72D}"), clear = KeyEquivalent("\u{F739}")
}

// MARK: Lists and scrolling

extension View {
    nonisolated public func listRowInsets(_ insets: EdgeInsets?) -> some View { _apxGap("View.listRowInsets"); return self }
    nonisolated public func listRowSeparatorTint(_ color: Color?, edges: VerticalEdge.Set = .all) -> some View { _apxGap("View.listRowSeparatorTint"); return self }
    nonisolated public func listSectionSeparator(_ visibility: Visibility, edges: VerticalEdge.Set = .all) -> some View { _apxGap("View.listSectionSeparator"); return self }
    nonisolated public func listItemTint(_ tint: Color?) -> some View { _apxGap("View.listItemTint"); return self }
    nonisolated public func listRowSpacing(_ spacing: CGFloat?) -> some View { environment(\.listRowSpacing, spacing) }
    nonisolated public func listSectionSpacing(_ spacing: CGFloat) -> some View { _apxGap("View.listSectionSpacing"); return self }
    nonisolated public func listSectionSpacing(_ spacing: ListSectionSpacing) -> some View { _apxGap("View.listSectionSpacing"); return self }
    nonisolated public func deleteDisabled(_ isDisabled: Bool) -> some View { _apxGap("View.deleteDisabled"); return self }
    nonisolated public func moveDisabled(_ isDisabled: Bool) -> some View { _apxGap("View.moveDisabled"); return self }
    nonisolated public func headerProminence(_ prominence: Prominence) -> some View { _apxGap("View.headerProminence"); return self }
    nonisolated public func searchable(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: LocalizedStringKey) -> some View { searchable(text: text, placement: placement, prompt: Text(prompt)) }
    @_disfavoredOverload nonisolated public func searchable<S: StringProtocol>(text: Binding<String>, placement: SearchFieldPlacement = .automatic, prompt: S) -> some View { searchable(text: text, placement: placement, prompt: Text(prompt)) }
    nonisolated public func searchSuggestions<S: View>(@ViewBuilder _ suggestions: () -> S) -> some View { _apxGap("View.searchSuggestions"); return self }
    nonisolated public func searchCompletion(_ completion: String) -> some View { _apxGap("View.searchCompletion"); return self }
    nonisolated public func searchScopes<V: Hashable, S: View>(_ scope: Binding<V>, @ViewBuilder scopes: () -> S) -> some View { _apxGap("View.searchScopes"); return self }
    nonisolated public func defaultScrollAnchor(_ anchor: UnitPoint?) -> some View { _apxGap("View.defaultScrollAnchor"); return self }
    nonisolated public func scrollClipDisabled(_ disabled: Bool = true) -> some View { _apxGap("View.scrollClipDisabled"); return self }
    nonisolated public func scrollIndicatorsFlash(onAppear: Bool) -> some View { _apxGap("View.scrollIndicatorsFlash"); return self }
    nonisolated public func contentMargins(_ edges: Edge.Set = .all, _ length: CGFloat?, for placement: ContentMarginPlacement = .automatic) -> some View { _apxGap("View.contentMargins"); return self }
    nonisolated public func contentMargins(_ length: CGFloat, for placement: ContentMarginPlacement = .automatic) -> some View { contentMargins(.all, length, for: placement) }
    nonisolated public func indexViewStyle<S: IndexViewStyle>(_ style: S) -> some View { _apxGap("View.indexViewStyle"); return self }
}
extension List where SelectionValue == Never {
    nonisolated public init<Data: RandomAccessCollection, RowContent: View>(_ data: Data, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent) where Content == ForEach<Data, Data.Element.ID, RowContent>, Data.Element: Identifiable { self.content = ForEach(data, content: rowContent) }
    nonisolated public init<Data: RandomAccessCollection, ID: Hashable, RowContent: View>(_ data: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent) where Content == ForEach<Data, ID, RowContent> { self.content = ForEach(data, id: id, content: rowContent) }
    nonisolated public init<RowContent: View>(_ data: Range<Int>, @ViewBuilder rowContent: @escaping (Int) -> RowContent) where Content == ForEach<Range<Int>, Int, RowContent> { self.content = ForEach(data, content: rowContent) }
}
extension List {
    nonisolated public init(selection: Binding<Set<SelectionValue>>?, @ViewBuilder content: () -> Content) { self.selection = selection; self.content = content() }
    nonisolated public init<Data: RandomAccessCollection, RowContent: View>(_ data: Data, selection: Binding<SelectionValue?>?, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent) where Content == ForEach<Data, Data.Element.ID, RowContent>, Data.Element: Identifiable { one = selection; self.content = ForEach(data, content: rowContent) }
    nonisolated public init<Data: RandomAccessCollection, RowContent: View>(_ data: Data, selection: Binding<Set<SelectionValue>>?, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent) where Content == ForEach<Data, Data.Element.ID, RowContent>, Data.Element: Identifiable { self.selection = selection; self.content = ForEach(data, content: rowContent) }
}
extension Section where Parent: View, Content: View, Footer: View {
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Parent, @ViewBuilder footer: () -> Footer) { self.init(header: header(), content: content(), footer: footer(), isExpanded: nil) }
}
extension Section where Parent: View, Content: View, Footer == EmptyView {
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Parent) { self.init(header: header(), content: content(), footer: EmptyView(), isExpanded: nil) }
    nonisolated public init(header: Parent, @ViewBuilder content: () -> Content) { self.init(header: header, content: content(), footer: EmptyView(), isExpanded: nil) }
}
extension Section where Parent: View, Content: View, Footer: View {
    nonisolated public init(header: Parent, footer: Footer, @ViewBuilder content: () -> Content) { self.init(header: header, content: content(), footer: footer, isExpanded: nil) }
}
extension DisclosureGroup {
    nonisolated public init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) { self.content = content; self.label = label() }
    nonisolated public init(isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) { self.isExpanded = isExpanded; self.content = content; self.label = label() }
}
extension DisclosureGroup where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) { self.content = content; label = Text(titleKey) }
    nonisolated public init(_ titleKey: LocalizedStringKey, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) { self.isExpanded = isExpanded; self.content = content; label = Text(titleKey) }
}
extension ScrollTargetBehavior where Self == ViewAlignedScrollTargetBehavior {
    @_alwaysEmitIntoClient public static func viewAligned(limitBehavior: ViewAlignedScrollTargetBehavior.LimitBehavior) -> Self { ViewAlignedScrollTargetBehavior(limitBehavior: limitBehavior) }
}
extension ListItemTint {
    public static func fixed(_ tint: Color) -> ListItemTint { ListItemTint(_apx: _ApxToken("fixed", tint)) }
    public static func preferred(_ tint: Color) -> ListItemTint { ListItemTint(_apx: _ApxToken("preferred", tint)) }
}
extension ListSectionSpacing { public static func custom(_ spacing: CGFloat) -> ListSectionSpacing { ListSectionSpacing(_apx: _ApxToken("custom", spacing)) } }

// MARK: Navigation and presentation

extension View {
    @_disfavoredOverload nonisolated public func navigationTitle(_ titleKey: LocalizedStringKey) -> some View { navigationTitle(Text(titleKey)) }
    nonisolated public func navigationTitle(_ title: Binding<String>) -> some View { navigationTitle(Text(title.wrappedValue)) }
    nonisolated public func navigationBarTitle(_ title: Text) -> some View { navigationTitle(title) }
    nonisolated public func navigationBarTitle(_ titleKey: LocalizedStringKey) -> some View { navigationTitle(Text(titleKey)) }
    @_disfavoredOverload nonisolated public func navigationBarTitle<S: StringProtocol>(_ title: S) -> some View { navigationTitle(Text(title)) }
    nonisolated public func navigationBarTitle(_ titleKey: LocalizedStringKey, displayMode: NavigationBarItem.TitleDisplayMode) -> some View { navigationTitle(Text(titleKey)).navigationBarTitleDisplayMode(displayMode) }
    @_disfavoredOverload nonisolated public func navigationBarTitle<S: StringProtocol>(_ title: S, displayMode: NavigationBarItem.TitleDisplayMode) -> some View { navigationTitle(Text(title)).navigationBarTitleDisplayMode(displayMode) }
    nonisolated public func navigationBarHidden(_ hidden: Bool) -> some View { toolbar(hidden ? .hidden : .automatic, for: .navigationBar) }
    nonisolated public func navigationBarItems<L: View, T: View>(leading: L, trailing: T) -> some View { toolbar { ToolbarItem(placement: .navigationBarLeading) { leading }; ToolbarItem(placement: .navigationBarTrailing) { trailing } } }
    nonisolated public func navigationBarItems<L: View>(leading: L) -> some View { toolbar { ToolbarItem(placement: .navigationBarLeading) { leading } } }
    nonisolated public func navigationBarItems<T: View>(trailing: T) -> some View { toolbar { ToolbarItem(placement: .navigationBarTrailing) { trailing } } }
    nonisolated public func navigationSplitViewStyle<S: NavigationSplitViewStyle>(_ style: S) -> some View { _apxGap("View.navigationSplitViewStyle"); return self }
    nonisolated public func navigationSplitViewColumnWidth(_ width: CGFloat) -> some View { _apxGap("View.navigationSplitViewColumnWidth"); return self }
    nonisolated public func navigationSplitViewColumnWidth(min: CGFloat? = nil, ideal: CGFloat, max: CGFloat? = nil) -> some View { _apxGap("View.navigationSplitViewColumnWidth"); return self }
    @_disfavoredOverload nonisolated public func toolbar<C: View>(@ViewBuilder content: () -> C) -> some View { toolbar { ToolbarItemGroup { content() } } }
    nonisolated public func badge(_ count: Int) -> some View { _apxGap("View.badge"); return self }
    nonisolated public func badge(_ label: Text?) -> some View { _apxGap("View.badge"); return self }
    nonisolated public func badge(_ key: LocalizedStringKey?) -> some View { _apxGap("View.badge"); return self }
    @_disfavoredOverload nonisolated public func badge<S: StringProtocol>(_ label: S?) -> some View { _apxGap("View.badge"); return self }
    nonisolated public func alert<E: LocalizedError, A: View>(isPresented: Binding<Bool>, error: E?, @ViewBuilder actions: () -> A) -> some View { alert(error?.errorDescription ?? "", isPresented: isPresented, actions: actions) }
    nonisolated public func alert<E: LocalizedError, A: View, M: View>(isPresented: Binding<Bool>, error: E?, @ViewBuilder actions: (E) -> A, @ViewBuilder message: (E) -> M) -> some View {
        alert(Text(verbatim: error?.errorDescription ?? ""), isPresented: isPresented, presenting: error, actions: actions, message: message)
    }
    nonisolated public func alert<A: View, T>(_ titleKey: LocalizedStringKey, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: (T) -> A) -> some View { alert(Text(titleKey), isPresented: isPresented, presenting: data, actions: actions, message: { _ in EmptyView() }) }
    nonisolated public func actionSheet(isPresented: Binding<Bool>, content: () -> ActionSheet) -> some View { _apxGap("View.actionSheet"); return self }
    nonisolated public func popover<Item: Identifiable, Content: View>(item: Binding<Item?>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds), arrowEdge: Edge = .top, @ViewBuilder content: @escaping (Item) -> Content) -> some View { _apxGap("View.popover(item:)"); return self }
    nonisolated public func presentationCornerRadius(_ cornerRadius: CGFloat?) -> some View { _apxGap("View.presentationCornerRadius"); return self }
    nonisolated public func presentationBackgroundInteraction(_ interaction: PresentationBackgroundInteraction) -> some View { _apxGap("View.presentationBackgroundInteraction"); return self }
    nonisolated public func presentationBackground<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { _apxGap("View.presentationBackground"); return self }
    nonisolated public func statusBarHidden(_ hidden: Bool = true) -> some View { statusBar(hidden: hidden) }
    nonisolated public func inspector<V: View>(isPresented: Binding<Bool>, @ViewBuilder content: () -> V) -> some View { _apxGap("View.inspector"); return self }
}
extension ToolbarContentBuilder {
    public static func buildBlock<C0: ToolbarContent, C1: ToolbarContent>(_ c0: C0, _ c1: C1) -> some ToolbarContent { _ApxToolbarTuple(content: (c0, c1)) }
    public static func buildBlock<C0: ToolbarContent, C1: ToolbarContent, C2: ToolbarContent>(_ c0: C0, _ c1: C1, _ c2: C2) -> some ToolbarContent { _ApxToolbarTuple(content: (c0, c1, c2)) }
    public static func buildBlock<C0: ToolbarContent, C1: ToolbarContent, C2: ToolbarContent, C3: ToolbarContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3) -> some ToolbarContent { _ApxToolbarTuple(content: (c0, c1, c2, c3)) }
    public static func buildBlock<C0: ToolbarContent, C1: ToolbarContent, C2: ToolbarContent, C3: ToolbarContent, C4: ToolbarContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4) -> some ToolbarContent { _ApxToolbarTuple(content: (c0, c1, c2, c3, c4)) }
    public static func buildBlock<C0: ToolbarContent, C1: ToolbarContent, C2: ToolbarContent, C3: ToolbarContent, C4: ToolbarContent, C5: ToolbarContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5) -> some ToolbarContent { _ApxToolbarTuple(content: (c0, c1, c2, c3, c4, c5)) }
    public static func buildBlock<C0: ToolbarContent, C1: ToolbarContent, C2: ToolbarContent, C3: ToolbarContent, C4: ToolbarContent, C5: ToolbarContent, C6: ToolbarContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6) -> some ToolbarContent { _ApxToolbarTuple(content: (c0, c1, c2, c3, c4, c5, c6)) }
    public static func buildBlock<C0: ToolbarContent, C1: ToolbarContent, C2: ToolbarContent, C3: ToolbarContent, C4: ToolbarContent, C5: ToolbarContent, C6: ToolbarContent, C7: ToolbarContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7) -> some ToolbarContent { _ApxToolbarTuple(content: (c0, c1, c2, c3, c4, c5, c6, c7)) }
    public static func buildBlock<C0: ToolbarContent, C1: ToolbarContent, C2: ToolbarContent, C3: ToolbarContent, C4: ToolbarContent, C5: ToolbarContent, C6: ToolbarContent, C7: ToolbarContent, C8: ToolbarContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8) -> some ToolbarContent { _ApxToolbarTuple(content: (c0, c1, c2, c3, c4, c5, c6, c7, c8)) }
    public static func buildBlock<C0: ToolbarContent, C1: ToolbarContent, C2: ToolbarContent, C3: ToolbarContent, C4: ToolbarContent, C5: ToolbarContent, C6: ToolbarContent, C7: ToolbarContent, C8: ToolbarContent, C9: ToolbarContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9) -> some ToolbarContent { _ApxToolbarTuple(content: (c0, c1, c2, c3, c4, c5, c6, c7, c8, c9)) }
}
/// Several toolbar items. What reads a toolbar goes through the tuple.
struct _ApxToolbarTuple<T>: ToolbarContent { typealias Body = Never; var content: T }
/// What a view shows in place of content that is private or not there yet.
public struct RedactionReasons: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let placeholder = RedactionReasons(rawValue: 1), privacy = RedactionReasons(rawValue: 2), invalidated = RedactionReasons(rawValue: 4) }
public enum Prominence: Hashable, Sendable { case standard, increased }
extension NavigationLink {
    nonisolated public init(@ViewBuilder destination: () -> Destination, @ViewBuilder label: () -> Label) { self.destination = destination(); self.label = label() }
    nonisolated public init(destination: Destination, isActive: Binding<Bool>, @ViewBuilder label: () -> Label) { self.isActive = isActive; self.destination = destination; self.label = label() }
    nonisolated public init(isActive: Binding<Bool>, @ViewBuilder destination: () -> Destination, @ViewBuilder label: () -> Label) { self.isActive = isActive; self.destination = destination(); self.label = label() }
}
extension NavigationLink where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder destination: () -> Destination) { self.destination = destination(); label = Text(titleKey) }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder destination: () -> Destination) { self.destination = destination(); label = Text(title) }
}
extension NavigationLink where Destination == Never {
    nonisolated public init<P: Hashable>(_ titleKey: LocalizedStringKey, value: P?) where Label == Text { self.init(value: value) { Text(titleKey) } }
    nonisolated public init<P: Hashable & Codable>(_ titleKey: LocalizedStringKey, value: P?) where Label == Text { self.init(value: value) { Text(titleKey) } }
    @_disfavoredOverload nonisolated public init<S: StringProtocol, P: Hashable>(_ title: S, value: P?) where Label == Text { self.init(value: value) { Text(title) } }
    @_disfavoredOverload nonisolated public init<S: StringProtocol, P: Hashable & Codable>(_ title: S, value: P?) where Label == Text { self.init(value: value) { Text(title) } }
}
extension NavigationView { nonisolated public init(@ViewBuilder content: () -> Content) { self.content = content() } }
extension NavigationSplitView {
    nonisolated public init(columnVisibility: Binding<NavigationSplitViewVisibility>, @ViewBuilder sidebar: () -> Sidebar, @ViewBuilder content: () -> Content, @ViewBuilder detail: () -> Detail) {
        visibility = columnVisibility; self.sidebar = sidebar(); self.content = content(); self.detail = detail()
    }
    nonisolated public init(@ViewBuilder sidebar: () -> Sidebar, @ViewBuilder content: () -> Content, @ViewBuilder detail: () -> Detail) { self.sidebar = sidebar(); self.content = content(); self.detail = detail() }
    nonisolated public init(columnVisibility: Binding<NavigationSplitViewVisibility>, @ViewBuilder sidebar: () -> Sidebar, @ViewBuilder detail: () -> Detail) where Content == EmptyView { visibility = columnVisibility; self.sidebar = sidebar(); self.detail = detail() }
    nonisolated public init(@ViewBuilder sidebar: () -> Sidebar, @ViewBuilder detail: () -> Detail) where Content == EmptyView { self.sidebar = sidebar(); self.detail = detail() }
}
extension TabView where SelectionValue == Int { nonisolated public init(@ViewBuilder content: () -> Content) { self.content = content() } }
extension Tab where Value: Hashable, Content: View, Label == DefaultTabLabel {
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, value: Value, @ViewBuilder content: () -> Content) { self.value = value; self.content = content(); label = DefaultTabLabel(title: Text(titleKey), image: Image(systemName: systemImage)) }
}
extension Tab where Value == Never, Content: View, Label == DefaultTabLabel {
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, role: TabRole? = nil, @ViewBuilder content: () -> Content) { self.role = role; self.content = content(); label = DefaultTabLabel(title: Text(titleKey), image: Image(systemName: systemImage)) }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, role: TabRole? = nil, @ViewBuilder content: () -> Content) { self.role = role; self.content = content(); label = DefaultTabLabel(title: Text(title), image: Image(systemName: systemImage)) }
}
extension PresentationDetent {
    public static func height(_ height: CGFloat) -> PresentationDetent { PresentationDetent(_apx: _ApxToken("height", height)) }
    public static func fraction(_ fraction: CGFloat) -> PresentationDetent { PresentationDetent(_apx: _ApxToken("fraction", fraction)) }
}
extension TabViewStyle where Self == PageTabViewStyle { @_alwaysEmitIntoClient public static func page(indexDisplayMode: PageTabViewStyle.IndexDisplayMode) -> PageTabViewStyle { PageTabViewStyle(indexDisplayMode: indexDisplayMode) } }
extension IndexViewStyle where Self == PageIndexViewStyle { @_alwaysEmitIntoClient public static func page(backgroundDisplayMode: PageIndexViewStyle.BackgroundDisplayMode) -> PageIndexViewStyle { PageIndexViewStyle(backgroundDisplayMode: backgroundDisplayMode) } }

// MARK: Motion, gestures, accessibility

extension View {
    nonisolated public func animation(_ animation: Animation?) -> some View { _apxGap("View.animation without a value"); return self }
    nonisolated public func transaction(_ transform: @escaping (inout Transaction) -> Void) -> some View { modifier(_TransactionModifier(transform: transform)) }
    nonisolated public func contentTransition(_ transition: ContentTransition) -> some View { environment(\.contentTransition, transition) }
    nonisolated public func geometryGroup() -> some View { _apxGap("View.geometryGroup"); return self }
    nonisolated public func onHover(perform action: @escaping (Bool) -> Void) -> some View { modifier(_HoverRegionModifier(action)) }
    nonisolated public func onDrop(of supportedContentTypes: [UTType], isTargeted: Binding<Bool>?, perform action: @escaping ([NSItemProvider]) -> Bool) -> some View { _apxGap("View.onDrop"); return self }
    nonisolated public func onLongPressGesture(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10, perform action: @escaping () -> Void, onPressingChanged: ((Bool) -> Void)? = nil) -> some View {
        onLongPressGesture(minimumDuration: minimumDuration, maximumDistance: maximumDistance, pressing: onPressingChanged, perform: action)
    }
    nonisolated public func phaseAnimator<P: Equatable>(_ phases: some Sequence<P>, @ViewBuilder content: @escaping (PlaceholderContentView<Self>, P) -> some View, animation: @escaping (P) -> Animation? = { _ in .default }) -> some View { _apxGap("View.phaseAnimator"); return self }
    nonisolated public func phaseAnimator<P: Equatable>(_ phases: some Sequence<P>, trigger: some Equatable, @ViewBuilder content: @escaping (PlaceholderContentView<Self>, P) -> some View, animation: @escaping (P) -> Animation? = { _ in .default }) -> some View { _apxGap("View.phaseAnimator"); return self }
    nonisolated public func accessibilityRemoveTraits(_ traits: AccessibilityTraits) -> some View { _apxGap("View.accessibilityRemoveTraits"); return self }
    nonisolated public func accessibilityAction(_ actionKind: AccessibilityActionKind = .default, _ handler: @escaping () -> Void) -> some View { _apxGap("View.accessibilityAction"); return self }
    nonisolated public func accessibilityAction(named nameKey: LocalizedStringKey, _ handler: @escaping () -> Void) -> some View { _apxGap("View.accessibilityAction"); return self }
    nonisolated public func accessibilityAdjustableAction(_ handler: @escaping (AccessibilityAdjustmentDirection) -> Void) -> some View { _apxGap("View.accessibilityAdjustableAction"); return self }
    nonisolated public func accessibilitySortPriority(_ sortPriority: Double) -> some View { _apxGap("View.accessibilitySortPriority"); return self }
    nonisolated public func accessibilityInputLabels(_ inputLabels: [LocalizedStringKey]) -> some View { _apxGap("View.accessibilityInputLabels"); return self }
    nonisolated public func accessibilityHeading(_ level: AccessibilityHeadingLevel) -> some View { _apxGap("View.accessibilityHeading"); return self }
}
/// The springs by how long they seem to last and how much they bounce, with what the documentation of `Spring` says of the two and the others:
/// the response is the duration, the damping is 1 - bounce, or 1 / (1 + bounce) where it is negative.
extension Animation {
    @_disfavoredOverload public static func spring(duration: Double = 0.5, bounce: Double = 0, blendDuration: Double = 0) -> Animation { spring(response: duration, dampingFraction: bounce < 0 ? 1 / (1 + bounce) : 1 - bounce, blendDuration: blendDuration) }
    public static var spring: Animation { spring(duration: 0.5, bounce: 0) }
    public static var interactiveSpring: Animation { interactiveSpring() }
    public static func smooth(duration: Double = 0.5, extraBounce: Double = 0) -> Animation { spring(duration: duration, bounce: extraBounce) }
    public static var smooth: Animation { smooth() }
    public static func snappy(duration: Double = 0.5, extraBounce: Double = 0) -> Animation { spring(duration: duration, bounce: 0.15 + extraBounce) }
    public static var snappy: Animation { snappy() }
    public static func bouncy(duration: Double = 0.5, extraBounce: Double = 0) -> Animation { spring(duration: duration, bounce: 0.3 + extraBounce) }
    public static var bouncy: Animation { bouncy() }
    public static func interpolatingSpring(mass: Double = 1, stiffness: Double, damping: Double, initialVelocity: Double = 0) -> Animation { spring(response: 2 * .pi / (stiffness / mass).squareRoot(), dampingFraction: damping / (2 * (stiffness * mass).squareRoot())) }
    public static func timingCurve(_ p1x: Double, _ p1y: Double, _ p2x: Double, _ p2y: Double, duration: Double = 0.35) -> Animation { _apxGap("Animation.timingCurve"); return easeInOut(duration: duration) }
    public func repeatCount(_ repeatCount: Int, autoreverses: Bool = true) -> Animation { _apxGap("Animation.repeatCount"); return self }
}
extension SpatialTapGesture { public init(count: Int = 1, coordinateSpace: some CoordinateSpaceProtocol = .local) { self.count = count; self.coordinateSpace = coordinateSpace.coordinateSpace } }
extension TimelineSchedule where Self == PeriodicTimelineSchedule { @_alwaysEmitIntoClient public static func periodic(from startDate: Date, by interval: TimeInterval) -> PeriodicTimelineSchedule { PeriodicTimelineSchedule(from: startDate, by: interval) } }
extension Gesture {
    public func updating<S>(_ state: GestureState<S>, body: @escaping (Value, inout S, inout Transaction) -> Void) -> GestureStateGesture<Self, S> { GestureStateGesture(base: self, state: state, body: body) }
    public func simultaneously<G: Gesture>(with other: G) -> SimultaneousGesture<Self, G> { SimultaneousGesture(self, other) }
    public func sequenced<G: Gesture>(before other: G) -> SequenceGesture<Self, G> { SequenceGesture(self, other) }
    public func exclusively<G: Gesture>(before other: G) -> ExclusiveGesture<Self, G> { ExclusiveGesture(self, other) }
    public func map<T>(_ body: @escaping (Value) -> T) -> _MapGesture<Self, T> { _MapGesture(content: self, map: body) }
}
public enum AccessibilityAdjustmentDirection: Hashable, Sendable { case increment, decrement }
public enum AccessibilityHeadingLevel: UInt { case unspecified, h1, h2, h3, h4, h5, h6 }
extension SensoryFeedback {
    public static func impact(weight: Weight = .medium, intensity: Double = 1) -> SensoryFeedback { SensoryFeedback(_apx: _ApxToken("impact", weight, intensity)) }
    public static func impact(flexibility: Flexibility, intensity: Double = 1) -> SensoryFeedback { SensoryFeedback(_apx: _ApxToken("impact", flexibility, intensity)) }
}
extension AnyTransition {
    public static func move(edge: Edge) -> AnyTransition { AnyTransition(_apx: _ApxToken("move", edge)) }
    public static func push(from edge: Edge) -> AnyTransition { AnyTransition(_apx: _ApxToken("push", edge)) }
    public static func offset(_ offset: CGSize) -> AnyTransition { AnyTransition(_apx: _ApxToken("offset", offset.width, offset.height)) }
    public static func offset(x: CGFloat = 0, y: CGFloat = 0) -> AnyTransition { AnyTransition(_apx: _ApxToken("offset", x, y)) }
    public static func asymmetric(insertion: AnyTransition, removal: AnyTransition) -> AnyTransition { AnyTransition(_apx: _ApxToken("asymmetric", insertion, removal)) }
    public static func modifier<E: ViewModifier>(active: E, identity: E) -> AnyTransition { AnyTransition(_apx: _ApxToken("modifier", active, identity)) }
    public func animation(_ animation: Animation?) -> AnyTransition { AnyTransition(_apx: _ApxToken("animation", self, animation as Any)) }
}

// MARK: Previews, which nothing shows here

public enum PreviewLayout { case device, sizeThatFits, fixed(width: CGFloat, height: CGFloat) }
extension View { nonisolated public func previewLayout(_ value: PreviewLayout) -> some View { self } }
extension GraphicsContext { public struct ResolvedSymbol { public var size: CGSize { .zero } } }
