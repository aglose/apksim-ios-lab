// What the documentation has and no name of swiftui-names.txt shows: functions that Xcode copies into the apps, or that few apps use. An app
// that is compiled here may call them. By hand; what somebody implements goes from here (surface.py prune). Where the documentation says
// which modifier or type a function makes, it makes that one, so that these work as soon as the type does; the others report a gap.
import Combine
import CoreTransferable
import CoreData
import CoreGraphics
import Foundation
import Observation
import UIKit
import UniformTypeIdentifiers

// MARK: Structure

extension View {
    nonisolated public func handlesExternalEvents(preferring: Set<String>, allowing: Set<String>) -> some View { _apxGap("View.handlesExternalEvents"); return self }
}
extension DynamicViewContent {
    nonisolated public func onInsert(of supportedContentTypes: [UTType], perform action: @escaping (Int, [NSItemProvider]) -> Void) -> some DynamicViewContent { _apxGap("DynamicViewContent.onInsert"); return self }
}
extension Group where Content: View {
    nonisolated public init<Base: View, Result: View>(sections view: Base, @ViewBuilder transform: @escaping (Any) -> Result) where Content == Result { _apxGap("Group(sections:)"); self.init { transform(view) } }
}

// MARK: Layout

// MARK: Drawing

extension Shape {
    nonisolated public func stroke<S: ShapeStyle>(_ content: S, style: StrokeStyle, antialiased: Bool) -> some View { stroke(style: style).fill(content, style: FillStyle(antialiased: antialiased)) }
    nonisolated public func stroke<S: ShapeStyle>(_ content: S, lineWidth: CGFloat = 1, antialiased: Bool) -> some View { stroke(content, style: StrokeStyle(lineWidth: lineWidth), antialiased: antialiased) }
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
extension ShapeStyle where Self == LinearGradient {
    @_alwaysEmitIntoClient public static func linearGradient(_ gradient: Gradient, startPoint: UnitPoint, endPoint: UnitPoint) -> LinearGradient { LinearGradient(gradient: gradient, startPoint: startPoint, endPoint: endPoint) }
    @_alwaysEmitIntoClient public static func linearGradient(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) -> LinearGradient { LinearGradient(gradient: Gradient(colors: colors), startPoint: startPoint, endPoint: endPoint) }
    @_alwaysEmitIntoClient public static func linearGradient(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) -> LinearGradient { LinearGradient(gradient: Gradient(stops: stops), startPoint: startPoint, endPoint: endPoint) }
}
extension ShapeStyle where Self == RadialGradient {
    @_alwaysEmitIntoClient public static func radialGradient(_ gradient: Gradient, center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) -> RadialGradient { RadialGradient(gradient: gradient, center: center, startRadius: startRadius, endRadius: endRadius) }
    @_alwaysEmitIntoClient public static func radialGradient(colors: [Color], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) -> RadialGradient { RadialGradient(gradient: Gradient(colors: colors), center: center, startRadius: startRadius, endRadius: endRadius) }
    @_alwaysEmitIntoClient public static func radialGradient(stops: [Gradient.Stop], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) -> RadialGradient { RadialGradient(gradient: Gradient(stops: stops), center: center, startRadius: startRadius, endRadius: endRadius) }
}
extension ShapeStyle where Self == AngularGradient {
    @_alwaysEmitIntoClient public static func angularGradient(_ gradient: Gradient, center: UnitPoint, startAngle: Angle, endAngle: Angle) -> AngularGradient { AngularGradient(gradient: gradient, center: center, startAngle: startAngle, endAngle: endAngle) }
    @_alwaysEmitIntoClient public static func angularGradient(colors: [Color], center: UnitPoint, startAngle: Angle, endAngle: Angle) -> AngularGradient { AngularGradient(gradient: Gradient(colors: colors), center: center, startAngle: startAngle, endAngle: endAngle) }
    @_alwaysEmitIntoClient public static func angularGradient(stops: [Gradient.Stop], center: UnitPoint, startAngle: Angle, endAngle: Angle) -> AngularGradient { AngularGradient(gradient: Gradient(stops: stops), center: center, startAngle: startAngle, endAngle: endAngle) }
}
extension ShapeStyle where Self == AngularGradient {
    @_alwaysEmitIntoClient public static func conicGradient(_ gradient: Gradient, center: UnitPoint, angle: Angle = .zero) -> AngularGradient { AngularGradient(gradient: gradient, center: center, startAngle: angle, endAngle: .radians(angle.radians + 2 * .pi)) }
    @_alwaysEmitIntoClient public static func conicGradient(colors: [Color], center: UnitPoint, angle: Angle = .zero) -> AngularGradient { AngularGradient(gradient: Gradient(colors: colors), center: center, startAngle: angle, endAngle: .radians(angle.radians + 2 * .pi)) }
    @_alwaysEmitIntoClient public static func conicGradient(stops: [Gradient.Stop], center: UnitPoint, angle: Angle = .zero) -> AngularGradient { AngularGradient(gradient: Gradient(stops: stops), center: center, startAngle: angle, endAngle: .radians(angle.radians + 2 * .pi)) }
}
extension ShapeStyle where Self == EllipticalGradient {
    @_alwaysEmitIntoClient public static func ellipticalGradient(_ gradient: Gradient, center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) -> EllipticalGradient { EllipticalGradient(gradient: gradient, center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction) }
    @_alwaysEmitIntoClient public static func ellipticalGradient(colors: [Color], center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) -> EllipticalGradient { EllipticalGradient(gradient: Gradient(colors: colors), center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction) }
    @_alwaysEmitIntoClient public static func ellipticalGradient(stops: [Gradient.Stop], center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) -> EllipticalGradient { EllipticalGradient(gradient: Gradient(stops: stops), center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction) }
}
extension Path {
    /// Clockwise as on a screen whose y goes up, which is how the documentation of UIKit and that of this one differ.
}
extension ProjectionTransform {
    public init(_ m: CGAffineTransform) { self.init(); m11 = m.a; m12 = m.b; m21 = m.c; m22 = m.d; m31 = m.tx; m32 = m.ty }
    public var isIdentity: Bool { m11 == 1 && m12 == 0 && m13 == 0 && m21 == 0 && m22 == 1 && m23 == 0 && m31 == 0 && m32 == 0 && m33 == 1 }
    public var isAffine: Bool { m13 == 0 && m23 == 0 && m33 == 1 }
}

// MARK: Controls

extension Stepper {
    nonisolated public init<V: Strideable>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, @ViewBuilder label: () -> Label) { self.init(value: value, in: bounds, step: step, onEditingChanged: { _ in }, label: label) }
}
// The order of the arguments that apps name; where a condition stands, on the extension or on the function, is part of the name.
extension LabeledContent where Label: View, Content: View {
}
extension LabeledContent where Label == Text, Content: View {
}
extension ProgressView where CurrentValueLabel == EmptyView, Label: View {
}
extension Gauge where CurrentValueLabel == EmptyView, BoundsLabel == EmptyView, MarkedValueLabels == EmptyView {
    nonisolated public init<V: BinaryFloatingPoint>(value: V, @ViewBuilder label: () -> Label) { self.init(value: value, in: 0...1, label: label) }
}

// MARK: Lists and scrolling

// MARK: Navigation and presentation

extension TabViewStyle where Self == PageTabViewStyle { @_alwaysEmitIntoClient public static func page(indexDisplayMode: PageTabViewStyle.IndexDisplayMode) -> PageTabViewStyle { PageTabViewStyle(indexDisplayMode: indexDisplayMode) } }
extension IndexViewStyle where Self == PageIndexViewStyle { @_alwaysEmitIntoClient public static func page(backgroundDisplayMode: PageIndexViewStyle.BackgroundDisplayMode) -> PageIndexViewStyle { PageIndexViewStyle(backgroundDisplayMode: backgroundDisplayMode) } }

// MARK: Motion, gestures, accessibility

// MARK: Previews, which nothing shows here

public enum PreviewLayout { case device, sizeThatFits, fixed(width: CGFloat, height: CGFloat) }
extension View { nonisolated public func previewLayout(_ value: PreviewLayout) -> some View { self } }

// MARK: What is accepted and has no effect here

extension View {
    /// Nothing here searches the text of a field, so there is nothing to keep from it.
    nonisolated public func findDisabled(_ isDisabled: Bool = true) -> some View { self }
    nonisolated public func replaceDisabled(_ isDisabled: Bool = true) -> some View { self }
    nonisolated public func findNavigator(isPresented: Binding<Bool>) -> some View { if isPresented.wrappedValue { _apxGap("View.findNavigator") }; return self }
    nonisolated public func navigationDocument(_ url: URL) -> some View { _apxGap("View.navigationDocument"); return self }
    nonisolated public func navigationDocument<D: Transferable>(_ document: D) -> some View { _apxGap("View.navigationDocument"); return self }
    nonisolated public func navigationDocument<D: Transferable, I1: Transferable, I2: Transferable>(_ document: D, preview: SharePreview<I1, I2>) -> some View { _apxGap("View.navigationDocument"); return self }
    nonisolated public func dialogIcon(_ icon: Image?) -> some View { if icon != nil { _apxGap("View.dialogIcon") }; return self }
    nonisolated public func dialogSuppressionToggle(isSuppressed: Binding<Bool>) -> some View { _apxGap("View.dialogSuppressionToggle"); return self }
    nonisolated public func dialogSuppressionToggle(_ titleKey: LocalizedStringKey, isSuppressed: Binding<Bool>) -> some View { _apxGap("View.dialogSuppressionToggle"); return self }
    nonisolated public func dialogSuppressionToggle(_ label: Text, isSuppressed: Binding<Bool>) -> some View { _apxGap("View.dialogSuppressionToggle"); return self }
    @_disfavoredOverload nonisolated public func dialogSuppressionToggle<S: StringProtocol>(_ title: S, isSuppressed: Binding<Bool>) -> some View { _apxGap("View.dialogSuppressionToggle"); return self }
    nonisolated public func fileDialogMessage(_ message: Text?) -> some View { if message != nil { _apxGap("View.fileDialogMessage") }; return self }
    nonisolated public func fileDialogMessage(_ messageKey: LocalizedStringKey) -> some View { _apxGap("View.fileDialogMessage"); return self }
    nonisolated public func fileDialogConfirmationLabel(_ label: Text?) -> some View { if label != nil { _apxGap("View.fileDialogConfirmationLabel") }; return self }
    nonisolated public func fileDialogConfirmationLabel(_ titleKey: LocalizedStringKey) -> some View { _apxGap("View.fileDialogConfirmationLabel"); return self }
    nonisolated public func fileDialogDefaultDirectory(_ defaultDirectory: URL?) -> some View { if defaultDirectory != nil { _apxGap("View.fileDialogDefaultDirectory") }; return self }
    nonisolated public func fileDialogBrowserOptions(_ options: FileDialogBrowserOptions) -> some View { _apxGap("View.fileDialogBrowserOptions"); return self }
    nonisolated public func fileDialogCustomizationID(_ id: String) -> some View { self }
    nonisolated public func itemProvider(_ action: (() -> NSItemProvider?)?) -> some View { if action != nil { _apxGap("View.itemProvider") }; return self }
    /// For the measurements that Apple gives to developers.
    nonisolated public func interactionActivityTrackingTag(_ tag: String) -> some View { self }
    /// A list chooses no row by its first letters here.
    nonisolated public func typeSelectEquivalent(_ text: Text?) -> some View { self }
    nonisolated public func typeSelectEquivalent(_ stringKey: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload nonisolated public func typeSelectEquivalent<S: StringProtocol>(_ string: S) -> some View { self }
    /// Nothing speaks the text.
    nonisolated public func speechAlwaysIncludesPunctuation(_ value: Bool = true) -> some View { self }
    nonisolated public func speechSpellsOutCharacters(_ value: Bool = true) -> some View { self }
    nonisolated public func speechAdjustedPitch(_ value: Double) -> some View { self }
    nonisolated public func speechAnnouncementsQueued(_ value: Bool = true) -> some View { self }
}
extension Text {
    nonisolated public func speechAlwaysIncludesPunctuation(_ value: Bool = true) -> Text { self }
    nonisolated public func speechSpellsOutCharacters(_ value: Bool = true) -> Text { self }
    nonisolated public func speechAdjustedPitch(_ value: Double) -> Text { self }
    nonisolated public func speechAnnouncementsQueued(_ value: Bool = true) -> Text { self }
}
public struct FileDialogBrowserOptions: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let enumeratePackages = FileDialogBrowserOptions(rawValue: 1), includeHiddenFiles = FileDialogBrowserOptions(rawValue: 2), displayFileExtensions = FileDialogBrowserOptions(rawValue: 4)
}

// MARK: What only an assistive technology asks for

public struct AccessibilityZoomGestureAction {
    public enum Direction: Sendable { case zoomIn, zoomOut }
    public let direction: Direction, location: UnitPoint, point: CGPoint
}
public protocol AccessibilityRotorContent {
    associatedtype Body: AccessibilityRotorContent
    @AccessibilityRotorContentBuilder @MainActor(unsafe) var body: Body { get }
}
extension Never: AccessibilityRotorContent {}
extension AccessibilityRotorContent where Body == Never { public var body: Never { fatalError("\(Self.self) has no body") } }
extension AccessibilityRotorEntry: AccessibilityRotorContent { public typealias Body = Never }
extension ForEach: AccessibilityRotorContent where Content: AccessibilityRotorContent {}
extension Group: AccessibilityRotorContent where Content: AccessibilityRotorContent {}
extension Optional: AccessibilityRotorContent where Wrapped: AccessibilityRotorContent { public typealias Body = Never }
@resultBuilder public struct AccessibilityRotorContentBuilder {
    public static func buildExpression<C: AccessibilityRotorContent>(_ content: C) -> C { content }
    public static func buildBlock<C: AccessibilityRotorContent>(_ content: C) -> C { content }
    public static func buildIf<C: AccessibilityRotorContent>(_ content: C?) -> C? { content }
}
extension AccessibilityRotorEntry {
    public init(_ label: Text, id: ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) { self.id = id }
    public init(_ label: Text, id: ID, in namespace: Namespace.ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) { self.id = id }
    public init(_ labelKey: LocalizedStringKey, id: ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) { self.id = id }
    public init(_ labelKey: LocalizedStringKey, id: ID, in namespace: Namespace.ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) { self.id = id }
    @_disfavoredOverload public init<S: StringProtocol>(_ label: S, id: ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) { self.id = id }
    @_disfavoredOverload public init<S: StringProtocol>(_ label: S, id: ID, in namespace: Namespace.ID, textRange: Range<String.Index>? = nil, prepare: @escaping () -> Void = {}) { self.id = id }
}
extension AccessibilityRotorEntry where ID == Never { public init(_ label: Text? = nil, textRange: Range<String.Index>, prepare: @escaping () -> Void = {}) { fatalError("a rotor entry of a range of text") } }
extension View {
    nonisolated public func accessibilityChildren<V: View>(@ViewBuilder children: () -> V) -> some View { _apxGap("View.accessibilityChildren"); return self }
    nonisolated public func accessibilityZoomAction(_ handler: @escaping (AccessibilityZoomGestureAction) -> Void) -> some View { _apxGap("View.accessibilityZoomAction"); return self }
    nonisolated public func accessibilityActivationPoint(_ activationPoint: CGPoint) -> some View { _apxGap("View.accessibilityActivationPoint"); return self }
    nonisolated public func accessibilityRotor<C: AccessibilityRotorContent>(_ label: Text, @AccessibilityRotorContentBuilder entries: () -> C) -> some View { _apxGap("View.accessibilityRotor"); return self }
    nonisolated public func accessibilityRotor<E: Identifiable>(_ label: Text, entries: [E], entryLabel: KeyPath<E, String>) -> some View { _apxGap("View.accessibilityRotor"); return self }
    nonisolated public func accessibilityRotor<E, ID: Hashable>(_ label: Text, entries: [E], entryID: KeyPath<E, ID>, entryLabel: KeyPath<E, String>) -> some View { _apxGap("View.accessibilityRotor"); return self }
    nonisolated public func accessibilityRotor(_ label: Text, textRanges: [Range<String.Index>]) -> some View { _apxGap("View.accessibilityRotor"); return self }
    nonisolated public func accessibilityRotor<C: AccessibilityRotorContent>(_ labelKey: LocalizedStringKey, @AccessibilityRotorContentBuilder entries: () -> C) -> some View { _apxGap("View.accessibilityRotor"); return self }
    nonisolated public func accessibilityRotor<E: Identifiable>(_ labelKey: LocalizedStringKey, entries: [E], entryLabel: KeyPath<E, String>) -> some View { _apxGap("View.accessibilityRotor"); return self }
    nonisolated public func accessibilityRotor<E, ID: Hashable>(_ labelKey: LocalizedStringKey, entries: [E], entryID: KeyPath<E, ID>, entryLabel: KeyPath<E, String>) -> some View { _apxGap("View.accessibilityRotor"); return self }
    nonisolated public func accessibilityRotor(_ labelKey: LocalizedStringKey, textRanges: [Range<String.Index>]) -> some View { _apxGap("View.accessibilityRotor"); return self }
    @_disfavoredOverload nonisolated public func accessibilityRotor<S: StringProtocol, C: AccessibilityRotorContent>(_ label: S, @AccessibilityRotorContentBuilder entries: () -> C) -> some View { _apxGap("View.accessibilityRotor"); return self }
    @_disfavoredOverload nonisolated public func accessibilityRotor<S: StringProtocol, E: Identifiable>(_ label: S, entries: [E], entryLabel: KeyPath<E, String>) -> some View { _apxGap("View.accessibilityRotor"); return self }
    @_disfavoredOverload nonisolated public func accessibilityRotor<S: StringProtocol, E, ID: Hashable>(_ label: S, entries: [E], entryID: KeyPath<E, ID>, entryLabel: KeyPath<E, String>) -> some View { _apxGap("View.accessibilityRotor"); return self }
    @_disfavoredOverload nonisolated public func accessibilityRotor<S: StringProtocol>(_ label: S, textRanges: [Range<String.Index>]) -> some View { _apxGap("View.accessibilityRotor"); return self }
    nonisolated public func accessibilityRotor<C: AccessibilityRotorContent>(_ systemRotor: AccessibilitySystemRotor, @AccessibilityRotorContentBuilder entries: () -> C) -> some View { _apxGap("View.accessibilityRotor"); return self }
    nonisolated public func accessibilityRotor<E: Identifiable>(_ systemRotor: AccessibilitySystemRotor, entries: [E], entryLabel: KeyPath<E, String>) -> some View { _apxGap("View.accessibilityRotor"); return self }
    nonisolated public func accessibilityRotor<E, ID: Hashable>(_ systemRotor: AccessibilitySystemRotor, entries: [E], entryID: KeyPath<E, ID>, entryLabel: KeyPath<E, String>) -> some View { _apxGap("View.accessibilityRotor"); return self }
    nonisolated public func accessibilityRotor(_ systemRotor: AccessibilitySystemRotor, textRanges: [Range<String.Index>]) -> some View { _apxGap("View.accessibilityRotor"); return self }
}
extension View {
    nonisolated public func accessibilityCustomContent(_ key: AccessibilityCustomContentKey, _ value: Text?) -> some View { _apxGap("View.accessibilityCustomContent"); return self }
    nonisolated public func accessibilityCustomContent(_ key: AccessibilityCustomContentKey, _ valueKey: LocalizedStringKey) -> some View { _apxGap("View.accessibilityCustomContent"); return self }
    nonisolated public func accessibilityCustomContent(_ label: Text, _ value: Text) -> some View { _apxGap("View.accessibilityCustomContent"); return self }
    nonisolated public func accessibilityCustomContent(_ labelKey: LocalizedStringKey, _ value: Text) -> some View { _apxGap("View.accessibilityCustomContent"); return self }
    nonisolated public func accessibilityCustomContent(_ labelKey: LocalizedStringKey, _ valueKey: LocalizedStringKey) -> some View { _apxGap("View.accessibilityCustomContent"); return self }
    @_disfavoredOverload nonisolated public func accessibilityCustomContent<V: StringProtocol>(_ key: AccessibilityCustomContentKey, _ value: V) -> some View { _apxGap("View.accessibilityCustomContent"); return self }
    @_disfavoredOverload nonisolated public func accessibilityCustomContent<V: StringProtocol>(_ labelKey: LocalizedStringKey, _ value: V) -> some View { _apxGap("View.accessibilityCustomContent"); return self }
}

// MARK: A text drawn by the app

public protocol TextAttribute {}
/// Nothing makes one: a text with a renderer is drawn as any other.
@preconcurrency public protocol TextRenderer: Animatable {
    func draw(layout: Text.Layout, in ctx: inout GraphicsContext)
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize
    var displayPadding: EdgeInsets { get }
}
extension TextRenderer {
    public func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize { text.sizeThatFits(proposal) }
    public var displayPadding: EdgeInsets { EdgeInsets() }
}
public struct TextProxy { let size: (ProposedViewSize) -> CGSize; public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { size(proposal) } }
extension Text {
    public struct Layout: RandomAccessCollection, Equatable {
        public struct TypographicBounds: Equatable, Sendable {
            public var origin = CGPoint.zero, width: CGFloat = 0, ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
            public init() {}
            public var rect: CGRect { CGRect(x: origin.x, y: origin.y - ascent, width: width, height: ascent + descent) }
        }
        public struct Line: RandomAccessCollection, Equatable {
            let runs: [Run]
            public var origin: CGPoint
            public var startIndex: Int { 0 }
            public var endIndex: Int { runs.count }
            public subscript(i: Int) -> Run { runs[i] }
            public var typographicBounds: TypographicBounds { TypographicBounds() }
        }
        public struct Run: RandomAccessCollection, Equatable {
            let slices: [RunSlice]
            public var startIndex: Int { 0 }
            public var endIndex: Int { slices.count }
            public subscript(i: Int) -> RunSlice { slices[i] }
            public subscript<T: TextAttribute>(key: T.Type) -> T? { nil }
            public var typographicBounds: TypographicBounds { TypographicBounds() }
            public var layoutDirection: LayoutDirection { .leftToRight }
        }
        public struct RunSlice: Equatable { public var typographicBounds: TypographicBounds { TypographicBounds() } }
        let lines: [Line]
        public var isTruncated: Bool { false }
        public var startIndex: Int { 0 }
        public var endIndex: Int { lines.count }
        public subscript(i: Int) -> Line { lines[i] }
    }
    /// UNDOCUMENTED here: no text says where its lines are.
    public struct LayoutKey: PreferenceKey {
        public struct AnchoredLayout: Equatable { public var origin: Anchor<CGPoint>, layout: Text.Layout; public static func == (a: Self, b: Self) -> Bool { a.layout == b.layout } }
        public static var defaultValue: [AnchoredLayout] { [] }
        public static func reduce(value: inout [AnchoredLayout], nextValue: () -> [AnchoredLayout]) { value += nextValue() }
    }
    nonisolated public func customAttribute<T: TextAttribute>(_ value: T) -> Text { _apxGap("Text.customAttribute"); return self }
}
extension GraphicsContext {
    public func draw(_ line: Text.Layout.Line) { _apxGap("GraphicsContext.draw of a line of text") }
    public func draw(_ run: Text.Layout.Run) { _apxGap("GraphicsContext.draw of a run of text") }
    public func draw(_ slice: Text.Layout.RunSlice) { _apxGap("GraphicsContext.draw of a slice of text") }
}
extension View { nonisolated public func textRenderer<T: TextRenderer>(_ renderer: T) -> some View { _apxGap("View.textRenderer: the text is drawn as any other"); return self } }
