// The types of SwiftUI by hand: what the documentation says of their parameters, conformances and cases, and whether their layout is a part of
// the interface. What is implemented moves out of here, into the folder of its owner.
//
// `@frozen` is a type whose metadata apps import directly (`...VN`), or which imported functions return while no app that calls them imports
// its metadata: such an app knows the size. A type with an accessor (`...VMa`) or with cases by name (`...WC`) is not, and its fields are ours.
// The names do not tell about a generic type; those that apps build by inlined code are taken for frozen.
// The fields of frozen types are those of the public initializer in its order: a guess, marked `// LAYOUT: guess`, until LayoutProbe has run
// (../../fixtures/LayoutProbe). References in them are to Swift classes, since apps copy them with swift_retain.
//
// A stand-in is one that has no fields. A view of such a type is a gap when it comes on the screen: its body is `Never` and no `_apxNode` is here.
import Combine
import CoreData
import CoreGraphics
import Foundation
import Observation
import UIKit
import UniformTypeIdentifiers

// MARK: How a stand-in says what it is

/// A value of the kind `ToolbarPlacement.bottomBar` or `PresentationDetent.height(11)`: its name and what it was given. Who draws or lays out
/// asks for these; a name that he does not know he reports as a gap.
public struct _ApxToken: Hashable {
    public var name: String
    public var arguments: [Any]
    init(_ name: String, _ arguments: Any...) { self.name = name; self.arguments = arguments }
    public static func == (a: _ApxToken, b: _ApxToken) -> Bool {
        a.name == b.name && a.arguments.count == b.arguments.count && zip(a.arguments, b.arguments).allSatisfy {
            guard let x = $0 as? AnyHashable, let y = $1 as? AnyHashable else { return false }
            return x == y
        }
    }
    public func hash(into h: inout Hasher) { h.combine(name) }
}

/// A public type that is nothing but such a value.
public protocol _ApxTokened: Hashable {
    var _apx: _ApxToken { get }
    init(_apx: _ApxToken)
}

/// Where no value can be made up.
func _apxStop(_ what: String) -> Never {
    _apxGap(what)
    fatalError("\(what) is not implemented, and has to give a value")
}

// MARK: Builders

@resultBuilder @frozen public struct ToolbarContentBuilder {
    @_alwaysEmitIntoClient public static func buildExpression<Content: ToolbarContent>(_ content: Content) -> Content { content }
}
@resultBuilder @frozen public struct CommandsBuilder {
    @_alwaysEmitIntoClient public static func buildExpression<Content: Commands>(_ content: Content) -> Content { content }
    @_alwaysEmitIntoClient public static func buildBlock<Content: Commands>(_ content: Content) -> Content { content }
}
@resultBuilder @frozen public struct WidgetBundleBuilder {
    public static func buildBlock() -> some Widget { _ApxNoWidget() }
    @_alwaysEmitIntoClient public static func buildExpression<Content: Widget>(_ content: Content) -> Content { content }
}
@resultBuilder public struct TabContentBuilder<TabValue: Hashable> {
    public struct Content<C: TabContent>: View { public typealias Body = Never; var content: C }
    @_alwaysEmitIntoClient public static func buildExpression<Content: TabContent>(_ content: Content) -> Content where Content.TabValue == TabValue { content }
    @_alwaysEmitIntoClient public static func buildBlock<C: TabContent>(_ content: C) -> C where C.TabValue == TabValue { content }
}
@resultBuilder public struct KeyframesBuilder<Value> { public static func buildBlock<K: Keyframes>(_ content: K) -> K where K.Value == Value { content } }
@resultBuilder public struct KeyframeTrackContentBuilder<Value: Animatable> { public static func buildBlock<K: KeyframeTrackContent>(_ content: K) -> K where K.Value == Value { content } }

// MARK: Structure (1)

extension ForEach: TabContent where Content: TabContent { public typealias TabValue = Content.TabValue; public typealias _IdentifiedView = EmptyView; public var _identifiedView: EmptyView { EmptyView() } }
public struct Section<Parent, Content, Footer> {
    var header: Parent, content: Content, footer: Footer, isExpanded: Binding<Bool>?
}
extension Section: View where Parent: View, Content: View, Footer: View { public typealias Body = Never }
public struct PlaceholderContentView<Value>: View { public typealias Body = Never }
public struct LimitedAvailabilityConfiguration {}

// MARK: State (1)

public class AnyLocationBase { init() {} }
/// The class that apps name for what a binding refers to.
public class AnyLocation<Value>: AnyLocationBase {}
extension State where Value: ExpressibleByNilLiteral {  }
@frozen @propertyWrapper public struct AccessibilityFocusState<Value: Hashable>: DynamicProperty {  // LAYOUT: probed
    @frozen @propertyWrapper public struct Binding {  // LAYOUT: probed
        @usableFromInline var _binding: SwiftUI.Binding<Value>
        public var wrappedValue: Value { get { _binding.wrappedValue } nonmutating set { _binding.wrappedValue = newValue } }
        public var projectedValue: AccessibilityFocusState<Value>.Binding { self }
    }
    @usableFromInline var _value: Value
    @usableFromInline var _location: AnyLocation<Value>?
    public var wrappedValue: Value { get { _value } nonmutating set { _apxGap("AccessibilityFocusState.wrappedValue =") } }
    public var projectedValue: AccessibilityFocusState<Value>.Binding { _apxGap("AccessibilityFocusState.projectedValue"); return AccessibilityFocusState<Value>.Binding(_binding: .constant(_value)) }
    public init() where Value == Bool { _value = false }
    public init<T: Hashable>() where Value == T? { _value = nil }
}
@frozen @propertyWrapper public struct GestureState<Value>: DynamicProperty {  // LAYOUT: probed
    @usableFromInline var _state: State<Value>
    @usableFromInline var _reset: (Value, inout Transaction) -> Void
    public var wrappedValue: Value { _state.wrappedValue }
    public var projectedValue: GestureState<Value> { self }
    public init(wrappedValue: Value) { self.init(wrappedValue: wrappedValue, reset: { _, _ in }) }
    public init(wrappedValue: Value, resetTransaction: Transaction) { self.init(wrappedValue: wrappedValue, reset: { _, t in t = resetTransaction }) }
    public init(wrappedValue: Value, reset: @escaping (Value, inout Transaction) -> Void) { _state = State(wrappedValue: wrappedValue); _reset = reset }
    public init(initialValue: Value) { self.init(wrappedValue: initialValue) }
    public init(initialValue: Value, resetTransaction: Transaction) { self.init(wrappedValue: initialValue, resetTransaction: resetTransaction) }
    public init(initialValue: Value, reset: @escaping (Value, inout Transaction) -> Void) { self.init(wrappedValue: initialValue, reset: reset) }
}
@frozen @propertyWrapper public struct Namespace: DynamicProperty {  // LAYOUT: probed
    @frozen public struct ID: Hashable { @usableFromInline var id: Int }
    @usableFromInline var id: Int
    @inlinable public init() { id = 0 }
    public var wrappedValue: Namespace.ID { _apxGap("Namespace.wrappedValue"); return ID(id: id) }
}
@usableFromInline final class _ApxTransaction { var animation: Animation?, disablesAnimations = false, isContinuous = false; init() {} }

// MARK: Modifiers

public struct _OverlayPreferenceModifier {}

// MARK: Layout (2)

public struct _SizeFittingRoot: _VariadicView_ViewRoot { public typealias Body = Never; var axes: Axis.Set = [] }
/// Asked by a `GeometryProxy`: who makes one knows where it is.
open class _ApxGeometry { public init() {}; open var size: CGSize { .zero }; open var safeAreaInsets: EdgeInsets { EdgeInsets() }; open func frame(in space: CoordinateSpace) -> CGRect { CGRect(origin: .zero, size: size) } }
public struct ArrangementView<Primary: View, Secondary: View>: View { public typealias Body = Never; var primary: Primary, secondary: Secondary }
public struct SplitArrangementViewStyle: ArrangementViewStyle { public init() {} }
public struct ReservedRegion {
    public struct Kind: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
    @frozen public struct QueryOptions: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue } }
}

// MARK: Geometry

@frozen public struct Angle: Hashable, Comparable, Animatable, Sendable {  // LAYOUT: probed
    public var radians: Double
    @inlinable public var degrees: Double { get { radians * 180 / .pi } set { radians = newValue * .pi / 180 } }
    @inlinable public init() { radians = 0 }
    @inlinable public init(radians: Double) { self.radians = radians }
    @inlinable public init(degrees: Double) { self.radians = degrees * .pi / 180 }
    @inlinable public static func radians(_ radians: Double) -> Angle { Angle(radians: radians) }
    @inlinable public static func degrees(_ degrees: Double) -> Angle { Angle(degrees: degrees) }
    public static let zero = Angle()
    @inlinable public static func < (a: Angle, b: Angle) -> Bool { a.radians < b.radians }
}
@frozen public enum Visibility: Hashable, CaseIterable, Sendable { case automatic, visible, hidden }
public enum LayoutDirectionBehavior: Hashable, Sendable {
    case fixed, mirrors(in: LayoutDirection)
    public static var mirrors: LayoutDirectionBehavior { .mirrors(in: .rightToLeft) }
}
public enum UserInterfaceSizeClass: Hashable, Sendable { case compact, regular }
public enum DynamicTypeSize: Hashable, Comparable, CaseIterable, Sendable {
    case xSmall, small, medium, large, xLarge, xxLarge, xxxLarge, accessibility1, accessibility2, accessibility3, accessibility4, accessibility5
    public var isAccessibilitySize: Bool { self >= .accessibility1 }
}
public enum ColorSchemeContrast: Hashable, CaseIterable, Sendable { case standard, increased }
public enum LegibilityWeight: Hashable, Sendable { case regular, bold }
public enum ControlSize: Hashable, CaseIterable, Sendable { case mini, small, regular, large, extraLarge }
@frozen public struct ProjectionTransform { public var m11: CGFloat = 1, m12: CGFloat = 0, m13: CGFloat = 0, m21: CGFloat = 0, m22: CGFloat = 1, m23: CGFloat = 0, m31: CGFloat = 0, m32: CGFloat = 0, m33: CGFloat = 1; @inlinable public init() {} }  // LAYOUT: probed
@frozen public struct EventModifiers: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let capsLock = EventModifiers(rawValue: 1), shift = EventModifiers(rawValue: 2), control = EventModifiers(rawValue: 4), option = EventModifiers(rawValue: 8), command = EventModifiers(rawValue: 16), numericPad = EventModifiers(rawValue: 32), all = EventModifiers(rawValue: 63) }

// MARK: Text and pictures (3)

/// What a `Text` that is not a plain string holds, and each of its modifiers.
open class _ApxText { init() {} }
open class _ApxImage { init() {} }
/// What a font was asked for: `Font.title.weight(.bold)` is "weight" of (.bold, title's).
@usableFromInline final class _ApxFont { let token: _ApxToken; init(_ t: _ApxToken) { token = t } }
public struct SymbolColorRenderingMode: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }

// MARK: Colors, styles, shapes (3)

/// What a color was asked for. A Swift object, as apps copy a `Color` with swift_retain; Draw/ makes the `UIColor` from it.
@usableFromInline final class _ApxColor { let token: _ApxToken; init(_ t: _ApxToken) { token = t } }
/// Until Draw/ has their outlines.
extension Shape { public func path(in rect: CGRect) -> Path { _apxGap("the outline of \(Self.self)"); return Path() } }
extension InsettableShape where InsetShape == Self { public func inset(by amount: CGFloat) -> Self { _apxGap("\(Self.self).inset(by:)"); return self } }
@frozen public struct _AllowsHitTestingModifier: ViewModifier { public typealias Body = Never; public var allowsHitTesting: Bool; @inlinable public init(allowsHitTesting: Bool) { self.allowsHitTesting = allowsHitTesting } }  // LAYOUT: probed
@frozen public struct _HoverRegionModifier: ViewModifier { public typealias Body = Never; public let callback: (Bool) -> Void; @inlinable public init(_ callback: @escaping (Bool) -> Void) { self.callback = callback } }  // LAYOUT: probed
public struct _DiscreteSymbolEffectModifier<Value: Equatable>: ViewModifier { public typealias Body = Never }
public struct _IndefiniteSymbolEffectModifier: ViewModifier { public typealias Body = Never }
public struct GlassEffectTransition: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }

// MARK: Controls (4)

public struct FormStyleConfiguration { public struct Content: View { public typealias Body = Never; var _apx: AnyView }; public let content: Content }
@frozen public struct ContentUnavailableView<Label: View, Description: View, Actions: View>: View { public typealias Body = Never; var label: Label; var description: Description; var actions: Actions; public init(@ViewBuilder label: () -> Label, @ViewBuilder description: () -> Description = { EmptyView() }, @ViewBuilder actions: () -> Actions = { EmptyView() }) { self.label = label(); self.description = description(); self.actions = actions() } }  // LAYOUT: probed
public struct SearchUnavailableContent { public struct Label: View { public typealias Body = Never; var text: String? }; public struct Description: View { public typealias Body = Never; var text: String? }; public struct Actions: View { public typealias Body = Never } }

// MARK: Styles that come with it

public struct _ApxStyled: View { public typealias Body = Never; let style: String }
public struct AutomaticFormStyle: FormStyle { public init() {} }
public struct GroupedFormStyle: FormStyle { public init() {} }
public struct ColumnsFormStyle: FormStyle { public init() {} }
extension PrimitiveButtonStyle where Body == _ApxStyled { public func makeBody(configuration: Configuration) -> _ApxStyled { _ApxStyled(style: "\(Self.self)") } }
extension ToggleStyle where Body == _ApxStyled { public func makeBody(configuration: Configuration) -> _ApxStyled { _ApxStyled(style: "\(Self.self)") } }
extension LabelStyle where Body == _ApxStyled { public func makeBody(configuration: Configuration) -> _ApxStyled { _ApxStyled(style: "\(Self.self)") } }
extension ProgressViewStyle where Body == _ApxStyled { public func makeBody(configuration: Configuration) -> _ApxStyled { _ApxStyled(style: "\(Self.self)") } }
extension GaugeStyle where Body == _ApxStyled { public func makeBody(configuration: Configuration) -> _ApxStyled { _ApxStyled(style: "\(Self.self)") } }
extension MenuStyle where Body == _ApxStyled { public func makeBody(configuration: Configuration) -> _ApxStyled { _ApxStyled(style: "\(Self.self)") } }
extension GroupBoxStyle where Body == _ApxStyled { public func makeBody(configuration: Configuration) -> _ApxStyled { _ApxStyled(style: "\(Self.self)") } }
extension ControlGroupStyle where Body == _ApxStyled { public func makeBody(configuration: Configuration) -> _ApxStyled { _ApxStyled(style: "\(Self.self)") } }
extension FormStyle where Body == _ApxStyled { public func makeBody(configuration: Configuration) -> _ApxStyled { _ApxStyled(style: "\(Self.self)") } }
extension DatePickerStyle where Body == _ApxStyled { public func makeBody(configuration: Configuration) -> _ApxStyled { _ApxStyled(style: "\(Self.self)") } }
extension LabeledContentStyle where Body == _ApxStyled { public func makeBody(configuration: Configuration) -> _ApxStyled { _ApxStyled(style: "\(Self.self)") } }
extension DisclosureGroupStyle where Body == _ApxStyled { public func makeBody(configuration: Configuration) -> _ApxStyled { _ApxStyled(style: "\(Self.self)") } }
extension NavigationSplitViewStyle where Body == _ApxStyled { public func makeBody(configuration: Configuration) -> _ApxStyled { _ApxStyled(style: "\(Self.self)") } }
public struct DefaultListStyle: ListStyle { public init() {} }
public struct PlainListStyle: ListStyle { public init() {} }
public struct GroupedListStyle: ListStyle { public init() {} }
public struct InsetListStyle: ListStyle { public init() {} }
public struct InsetGroupedListStyle: ListStyle { public init() {} }
public struct SidebarListStyle: ListStyle { public init() {} }
public struct DefaultTabViewStyle: TabViewStyle { public init() {} }
public struct PageTabViewStyle: TabViewStyle { public struct IndexDisplayMode: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }; var indexDisplayMode: IndexDisplayMode; public init(indexDisplayMode: IndexDisplayMode = .automatic) { self.indexDisplayMode = indexDisplayMode } }
public struct VerticalPageTabViewStyle: TabViewStyle { public init() {} }
public struct SidebarAdaptableTabViewStyle: TabViewStyle { public init() {} }
public struct TabBarOnlyTabViewStyle: TabViewStyle { public init() {} }
public struct PageIndexViewStyle: IndexViewStyle { public struct BackgroundDisplayMode: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }; public init(backgroundDisplayMode: BackgroundDisplayMode = .automatic) {} }
public struct DefaultNavigationViewStyle: NavigationViewStyle { public init() {} }
public struct StackNavigationViewStyle: NavigationViewStyle { public init() {} }
public struct ColumnNavigationViewStyle: NavigationViewStyle { public init() {} }
public struct AutomaticNavigationSplitViewStyle: NavigationSplitViewStyle { public init() {} }
public struct BalancedNavigationSplitViewStyle: NavigationSplitViewStyle { public init() {} }
public struct ProminentDetailNavigationSplitViewStyle: NavigationSplitViewStyle { public init() {} }
public struct NavigationSplitViewStyleConfiguration {}
public struct AutomaticNavigationTransition: NavigationTransition { public init() {} }
public struct ZoomNavigationTransition: NavigationTransition { var sourceID: AnyHashable, namespace: Namespace.ID }
public struct HighlightHoverEffect: CustomHoverEffect { public typealias Body = Never; public init() {} }

// MARK: Lists and scrolling (5)

@frozen public struct ScrollView<Content: View>: View { public var content: Content; @usableFromInline var _apx: _ApxScrollView; public typealias Body = Never }  // LAYOUT: probed
@usableFromInline final class _ApxScrollView { let axes: Axis.Set, showsIndicators: Bool; init(_ a: Axis.Set, _ s: Bool) { axes = a; showsIndicators = s } }
@frozen public struct ScrollViewReader<Content: View>: View { public typealias Body = Never; public var content: (ScrollViewProxy) -> Content; @inlinable public init(@ViewBuilder content: @escaping (ScrollViewProxy) -> Content) { self.content = content } }  // LAYOUT: probed
public struct ScrollViewProxy { var go: (AnyHashable, UnitPoint?) -> Void }
public struct ScrollGeometry: Equatable { public var contentOffset: CGPoint; public var contentSize: CGSize; public var contentInsets: EdgeInsets; public var containerSize: CGSize; public init(contentOffset: CGPoint, contentSize: CGSize, contentInsets: EdgeInsets, containerSize: CGSize) { self.contentOffset = contentOffset; self.contentSize = contentSize; self.contentInsets = contentInsets; self.containerSize = containerSize }; public static func == (a: ScrollGeometry, b: ScrollGeometry) -> Bool { a.contentOffset.equalTo(b.contentOffset) && a.contentSize.equalTo(b.contentSize) && a.contentInsets == b.contentInsets && a.containerSize.equalTo(b.containerSize) } }
@frozen public enum ScrollPhase: Equatable { case idle, tracking, interacting, decelerating, animating; public var isScrolling: Bool { self != .idle } }
public struct ScrollPhaseChangeContext { public var geometry: ScrollGeometry; public var velocity: CGVector? }
public struct ScrollTarget { public var rect: CGRect; public var anchor: UnitPoint? }
public struct ScrollTargetBehaviorContext { public var originalTarget: ScrollTarget; public var velocity: CGVector; public var contentSize: CGSize; public var containerSize: CGSize; public var axes: Axis.Set }
public struct ScrollTargetBehaviorProperties { public init() {} }
public struct ScrollTargetBehaviorPropertiesContext {}
public struct _ScrollTargetBehaviorEnvironmentContext {}
public struct PagingScrollTargetBehavior: ScrollTargetBehavior { public init() {}; public func updateTarget(_ target: inout ScrollTarget, context: TargetContext) { _apxGap("PagingScrollTargetBehavior") } }
public struct ViewAlignedScrollTargetBehavior: ScrollTargetBehavior { public struct LimitBehavior: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }; var limitBehavior: LimitBehavior; public init(limitBehavior: LimitBehavior = .automatic) { self.limitBehavior = limitBehavior }; public func updateTarget(_ target: inout ScrollTarget, context: TargetContext) { _apxGap("ViewAlignedScrollTargetBehavior") } }
public struct ScrollBounceBehavior: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct ScrollDismissesKeyboardMode: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct ScrollIndicatorVisibility: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct ScrollEdgeEffectStyle: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct ContentMarginPlacement: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct PinnedScrollableViews: OptionSet { public let rawValue: UInt32; public init(rawValue: UInt32) { self.rawValue = rawValue }; public static let sectionHeaders = PinnedScrollableViews(rawValue: 1), sectionFooters = PinnedScrollableViews(rawValue: 2) }
public struct GridItem { public enum Size { case fixed(CGFloat), flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity), adaptive(minimum: CGFloat, maximum: CGFloat = .infinity) }; public var size: Size; public var spacing: CGFloat?; public var alignment: Alignment?; public init(_ size: Size = .flexible(), spacing: CGFloat? = nil, alignment: Alignment? = nil) { self.size = size; self.spacing = spacing; self.alignment = alignment } }
public struct LazyVStack<Content: View>: View { public typealias Body = Never; var alignment: HorizontalAlignment, spacing: CGFloat?, pinned: PinnedScrollableViews, content: Content }
public struct LazyHStack<Content: View>: View { public typealias Body = Never; var alignment: VerticalAlignment, spacing: CGFloat?, pinned: PinnedScrollableViews, content: Content }
public struct LazyVGrid<Content: View>: View { public typealias Body = Never; var columns: [GridItem], alignment: HorizontalAlignment, spacing: CGFloat?, pinned: PinnedScrollableViews, content: Content }
public struct LazyHGrid<Content: View>: View { public typealias Body = Never; var rows: [GridItem], alignment: VerticalAlignment, spacing: CGFloat?, pinned: PinnedScrollableViews, content: Content }
public struct List<SelectionValue: Hashable, Content: View>: View { public typealias Body = Never; var selection: Binding<Set<SelectionValue>>?, one: Binding<SelectionValue?>?, content: Content }
public struct Form<Content: View>: View { public typealias Body = Never; var content: Content }
public struct OutlineSubgroupChildren: View { public typealias Body = Never }
public struct ListItemTint: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct ListSectionSpacing: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct ListRowBackgroundTraitKey: _ViewTraitKey { public static var defaultValue: AnyView? { nil } }
public struct ListRowInsetsTraitKey: _ViewTraitKey { public static var defaultValue: EdgeInsets? { nil } }
public struct ListItemTintTraitKey: _ViewTraitKey { public static var defaultValue: ListItemTint? { nil } }
public struct ListSectionSpacingTraitKey: _ViewTraitKey { public static var defaultValue: ListSectionSpacing? { nil } }
public struct IsMoveDisabledTraitKey: _ViewTraitKey { public static var defaultValue: Bool { false } }
public struct IsDeleteDisabledTraitKey: _ViewTraitKey { public static var defaultValue: Bool { false } }
public struct IsSelectionEnabledTraitKey: _ViewTraitKey { public static var defaultValue: Bool { true } }
public struct OnDeleteTraitKey: _ViewTraitKey { public static var defaultValue: ((IndexSet) -> Void)? { nil } }
public struct OnMoveTraitKey: _ViewTraitKey { public static var defaultValue: ((IndexSet, Int) -> Void)? { nil } }
public struct TransitionTraitKey: _ViewTraitKey { public static var defaultValue: AnyTransition { AnyTransition(_apx: _ApxToken("opacity")) } }
public struct PreferredColorSchemeKey: PreferenceKey { public static var defaultValue: ColorScheme? { nil }; public static func reduce(value: inout ColorScheme?, nextValue: () -> ColorScheme?) { value = value ?? nextValue() } }

// MARK: Navigation and what comes over the screen (6)

public struct NavigationView<Content: View>: View { public typealias Body = Never; var content: Content }
public struct NavigationStack<Data, Root: View>: View { public typealias Body = Never; var path: Binding<Data>?, root: Root }
public struct NavigationSplitView<Sidebar: View, Content: View, Detail: View>: View { public typealias Body = Never; var visibility: Binding<NavigationSplitViewVisibility>?, sidebar: Sidebar, content: Content?, detail: Detail }
public struct NavigationSplitViewVisibility: _ApxTokened, Codable { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx }; public init(from d: Decoder) throws { _apx = _ApxToken(try d.singleValueContainer().decode(String.self)) }; public func encode(to e: Encoder) throws { var c = e.singleValueContainer(); try c.encode(_apx.name) } }
public struct NavigationLink<Label: View, Destination: View>: View { public typealias Body = Never; var label: Label, destination: Destination?, value: AnyHashable?, isActive: Binding<Bool>? }
public struct NavigationPath: Equatable { var items: [AnyHashable] = []; public init() {}; public struct CodableRepresentation: Equatable { var items: [AnyHashable] } }
public struct NavigationBarItem { public enum TitleDisplayMode: Hashable { case automatic, inline, large } }
public struct TabView<SelectionValue: Hashable, Content: View>: View { public typealias Body = Never; var selection: Binding<SelectionValue>?, content: Content }
public struct Tab<Value, Content, Label> { var value: Value?, role: TabRole?, content: Content, label: Label }
extension Tab: TabContent where Value: Hashable, Content: View, Label: View { public typealias TabValue = Value; public typealias Body = Never; public var _identifiedView: some View { EmptyView() } }
public struct DefaultTabLabel: View { public typealias Body = Never; var title: Text?, image: Image? }
public struct TabRole: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct _TupleTabContent<TabValue: Hashable, C>: TabContent { var value: C; public init(_ value: C) { self.value = value }; public typealias Body = Never; public var _identifiedView: EmptyView { EmptyView() } }
public struct TabBarMinimizeBehavior: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public enum TabViewBottomAccessoryPlacement: Hashable { case inline, expanded }
public struct ToolbarItem<ID, Content: View>: ToolbarContent { public typealias Body = Never; var id: ID, placement: ToolbarItemPlacement, content: Content }
extension ToolbarItem: CustomizableToolbarContent where ID == String {}
public struct ToolbarItemGroup<Content: View>: ToolbarContent { public typealias Body = Never; var placement: ToolbarItemPlacement, content: Content }
public struct ToolbarSpacer: CustomizableToolbarContent { public typealias Body = Never; var sizing: SpacerSizing, placement: ToolbarItemPlacement }
public struct SpacerSizing: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct LabeledToolbarItemGroupContent<Content: View, Label: View>: View { public typealias Body = Never; var content: Content, label: Label }
public struct TupleToolbarContent<T>: ToolbarContent, CustomizableToolbarContent { public typealias Body = Never; var value: T; public init(_ value: T) { self.value = value } }
@frozen public struct LimitedAvailabilityToolbarContent: ToolbarContent { public typealias Body = Never; @usableFromInline final class Storage { let content: any ToolbarContent; init(_ c: any ToolbarContent) { content = c } }; @usableFromInline var storage: Storage }  // LAYOUT: guess
extension Group: ToolbarContent where Content: ToolbarContent {}
extension Group: CustomizableToolbarContent where Content: CustomizableToolbarContent {}
extension Group: Scene where Content: Scene {}
extension Group: Commands where Content: Commands {}
extension Optional: ToolbarContent where Wrapped: ToolbarContent {}
extension Optional: CustomizableToolbarContent where Wrapped: CustomizableToolbarContent {}
extension Optional: Gesture where Wrapped: Gesture { public typealias Value = Wrapped.Value }
extension Optional: Commands where Wrapped: Commands {}
extension _ConditionalContent: ToolbarContent where TrueContent: ToolbarContent, FalseContent: ToolbarContent {}
extension _ConditionalContent: CustomizableToolbarContent where TrueContent: CustomizableToolbarContent, FalseContent: CustomizableToolbarContent {}
public struct ToolbarItemPlacement: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct ToolbarPlacement: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct ToolbarRole: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct ToolbarTitleDisplayMode: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct ToolbarDefaultItemKind: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct Alert { public struct Button { var role: ButtonRole?, label: Text?, action: () -> Void }; var title: Text, message: Text?, buttons: [Button] }
public struct ActionSheet { public typealias Button = Alert.Button; var title: Text, message: Text?, buttons: [Button]; public init(title: Text, message: Text? = nil, buttons: [Button] = [.cancel(nil)]) { self.title = title; self.message = message; self.buttons = buttons } }
public struct PresentationDetent: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct PresentationAdaptation: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct PresentationContentInteraction: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct PresentationBackgroundInteraction: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct PresentationMode { public var isPresented: Bool; var end: () -> Void = {} }
public enum PopoverAttachmentAnchor { case rect(Anchor<CGRect>.Source), point(UnitPoint) }
public struct ContainerBackgroundPlacement: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct SearchFieldPlacement: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx }; public struct NavigationBarDrawerDisplayMode: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } } }
public struct SearchPresentationToolbarBehavior: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct DismissAction { var end: () -> Void }
public struct DismissSearchAction { var end: () -> Void }
public struct RefreshAction { var run: () async -> Void; public func callAsFunction() async { await run() } }
@usableFromInline final class _ApxResult { let url: URL; init(_ u: URL) { url = u } }

// MARK: Motion, gestures, accessibility (7)

@usableFromInline final class _ApxAnimation { let token: _ApxToken; init(_ t: _ApxToken) { token = t } }
@frozen public struct AnyTransition { @usableFromInline var box: _ApxTransition; init(_apx t: _ApxToken) { box = _ApxTransition(t) } }  // LAYOUT: probed
@usableFromInline final class _ApxTransition { let token: _ApxToken; init(_ t: _ApxToken) { token = t } }
public struct AnimationCompletionCriteria: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
@frozen public struct AnimatablePair<First: VectorArithmetic, Second: VectorArithmetic>: VectorArithmetic {  // LAYOUT: probed
    public var first: First
    public var second: Second
    @inlinable public init(_ first: First, _ second: Second) { self.first = first; self.second = second }
    @inlinable public static var zero: Self { .init(.zero, .zero) }
    @inlinable public static func + (a: Self, b: Self) -> Self { .init(a.first + b.first, a.second + b.second) }
    @inlinable public static func - (a: Self, b: Self) -> Self { .init(a.first - b.first, a.second - b.second) }
    @inlinable public mutating func scale(by rhs: Double) { first.scale(by: rhs); second.scale(by: rhs) }
    @inlinable public var magnitudeSquared: Double { first.magnitudeSquared + second.magnitudeSquared }
}
extension Double: Animatable { public typealias AnimatableData = Double }
extension Float: Animatable { public typealias AnimatableData = Float }
extension CGFloat: Animatable { public typealias AnimatableData = CGFloat }
extension Double: VectorArithmetic { public mutating func scale(by rhs: Double) { self *= rhs }; public var magnitudeSquared: Double { self * self } }
extension Float: VectorArithmetic { public mutating func scale(by rhs: Double) { self *= Float(rhs) }; public var magnitudeSquared: Double { Double(self * self) } }
extension CGFloat: VectorArithmetic { public mutating func scale(by rhs: Double) { self = CGFloat(native * rhs) }; public var magnitudeSquared: Double { native * native } }
@frozen public struct _AnimationModifier<Value: Equatable>: ViewModifier { public typealias Body = Never; public var animation: Animation?; public var value: Value; @inlinable public init(animation: Animation?, value: Value) { self.animation = animation; self.value = value } }  // LAYOUT: probed
@frozen public struct _AnimationView<Content: View & Equatable>: View { public typealias Body = Never; public var content: Content; public var animation: Animation?; @inlinable public init(content: Content, animation: Animation?) { self.content = content; self.animation = animation } }  // LAYOUT: guess
public struct _TransactionModifier: ViewModifier { public typealias Body = Never; var transform: (inout Transaction) -> Void }
@frozen public struct _MatchedGeometryEffect<ID: Hashable>: ViewModifier { public typealias Body = Never; public var id: ID; public var namespace: Namespace.ID; public var properties: MatchedGeometryProperties; public var anchor: UnitPoint; public var isSource: Bool }  // LAYOUT: probed
@frozen public struct MatchedGeometryProperties: OptionSet { public let rawValue: UInt32; @inlinable public init(rawValue: UInt32) { self.rawValue = rawValue }; public static let position = MatchedGeometryProperties(rawValue: 1), size = MatchedGeometryProperties(rawValue: 2), frame: MatchedGeometryProperties = [.position, .size] }
@frozen public enum TransitionPhase: Hashable { case willAppear, identity, didDisappear; public var isIdentity: Bool { self == .identity }; public var value: Double { self == .willAppear ? -1 : self == .identity ? 0 : 1 } }
public struct TransitionProperties { public var hasMotion: Bool; public init(hasMotion: Bool = true) { self.hasMotion = hasMotion } }
public struct OpacityTransition: Transition { public init() {}; public func body(content: Content, phase: TransitionPhase) -> _ApxStyled { _ApxStyled(style: "OpacityTransition") } }
public struct MoveTransition: Transition { public var edge: Edge; public init(edge: Edge) { self.edge = edge }; public func body(content: Content, phase: TransitionPhase) -> _ApxStyled { _ApxStyled(style: "MoveTransition") } }
public struct PushTransition: Transition { public var edge: Edge; public init(edge: Edge) { self.edge = edge }; public func body(content: Content, phase: TransitionPhase) -> _ApxStyled { _ApxStyled(style: "PushTransition") } }
public struct ScaleTransition: Transition { public var scale: Double; public var anchor: UnitPoint; public init(_ scale: Double, anchor: UnitPoint = .center) { self.scale = scale; self.anchor = anchor }; public func body(content: Content, phase: TransitionPhase) -> _ApxStyled { _ApxStyled(style: "ScaleTransition") } }
public struct SlideTransition: Transition { public init() {}; public func body(content: Content, phase: TransitionPhase) -> _ApxStyled { _ApxStyled(style: "SlideTransition") } }
public enum TimelineScheduleMode: Hashable { case normal, lowFrequency }
public struct TimelineView<Schedule: TimelineSchedule, Content> { public struct Context { public enum Cadence: Comparable, Sendable { case live, seconds, minutes }; public let date: Date; public let cadence: Cadence }; var schedule: Schedule, content: (Context) -> Content }
extension TimelineView: View where Content: View { public typealias Body = Never }
public typealias TimelineViewDefaultContext = TimelineView<EveryMinuteTimelineSchedule, Never>.Context
public struct EveryMinuteTimelineSchedule: TimelineSchedule { public init() {}; public func entries(from startDate: Date, mode: TimelineScheduleMode) -> _ApxDates { _ApxDates(next: startDate, step: 60) } }
public struct PeriodicTimelineSchedule: TimelineSchedule { var start: Date, interval: TimeInterval; public init(from startDate: Date, by interval: TimeInterval) { start = startDate; self.interval = interval }; public func entries(from startDate: Date, mode: TimelineScheduleMode) -> _ApxDates { _ApxDates(next: startDate, step: interval) } }
public struct AnimationTimelineSchedule: TimelineSchedule { var minimumInterval: Double?, paused: Bool; public init(minimumInterval: Double? = nil, paused: Bool = false) { self.minimumInterval = minimumInterval; self.paused = paused }; public func entries(from startDate: Date, mode: TimelineScheduleMode) -> _ApxDates { _ApxDates(next: startDate, step: minimumInterval ?? 1 / 60) } }
public struct ExplicitTimelineSchedule<Entries: Sequence>: TimelineSchedule where Entries.Element == Date { var dates: Entries; public init(_ dates: Entries) { self.dates = dates }; public func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries { dates } }
public struct _ApxDates: Sequence, IteratorProtocol { public typealias Element = Date; var at: Date, step: TimeInterval; init(next: Date, step: TimeInterval) { at = next; self.step = step }; public mutating func next() -> Date? { defer { at = at.addingTimeInterval(step) }; return at } }
@frozen public struct GestureMask: OptionSet { public let rawValue: UInt32; public init(rawValue: UInt32) { self.rawValue = rawValue }; public static let none: GestureMask = [], gesture = GestureMask(rawValue: 1), subviews = GestureMask(rawValue: 2), all: GestureMask = [.gesture, .subviews] }
public struct TapGesture: Gesture { public typealias Value = Void; public typealias Body = Never; public var count: Int; public init(count: Int = 1) { self.count = count } }
public struct LongPressGesture: Gesture { public typealias Value = Bool; public typealias Body = Never; public var minimumDuration: Double; public var maximumDistance: CGFloat; public init(minimumDuration: Double = 0.5, maximumDistance: CGFloat = 10) { self.minimumDuration = minimumDuration; self.maximumDistance = maximumDistance } }
public struct DragGesture: Gesture { public typealias Body = Never
    public struct Value: Equatable { public var time: Date; public var location: CGPoint; public var startLocation: CGPoint; public var velocity: CGSize; public var translation: CGSize { CGSize(width: location.x - startLocation.x, height: location.y - startLocation.y) }; public var predictedEndLocation: CGPoint { CGPoint(x: location.x + velocity.width / 4, y: location.y + velocity.height / 4) }; public var predictedEndTranslation: CGSize { CGSize(width: predictedEndLocation.x - startLocation.x, height: predictedEndLocation.y - startLocation.y) }
        public static func == (a: Value, b: Value) -> Bool { a.time == b.time && a.location.equalTo(b.location) && a.startLocation.equalTo(b.startLocation) && a.velocity.equalTo(b.velocity) } }
    public var minimumDistance: CGFloat; public var coordinateSpace: CoordinateSpace; public init(minimumDistance: CGFloat = 10, coordinateSpace: CoordinateSpace = .local) { self.minimumDistance = minimumDistance; self.coordinateSpace = coordinateSpace } }
public struct MagnificationGesture: Gesture { public typealias Value = CGFloat; public typealias Body = Never; public var minimumScaleDelta: CGFloat; public init(minimumScaleDelta: CGFloat = 0.01) { self.minimumScaleDelta = minimumScaleDelta } }
public struct MagnifyGesture: Gesture { public typealias Body = Never; public struct Value: Equatable { public var time: Date; public var magnification: CGFloat; public var velocity: CGFloat; public var startAnchor: UnitPoint; public var startLocation: CGPoint; public static func == (a: Value, b: Value) -> Bool { a.time == b.time && a.magnification == b.magnification && a.velocity == b.velocity } }; public var minimumScaleDelta: CGFloat; public init(minimumScaleDelta: CGFloat = 0.01) { self.minimumScaleDelta = minimumScaleDelta } }
public struct RotationGesture: Gesture { public typealias Value = Angle; public typealias Body = Never; public var minimumAngleDelta: Angle; public init(minimumAngleDelta: Angle = .degrees(1)) { self.minimumAngleDelta = minimumAngleDelta } }
public struct RotateGesture: Gesture { public typealias Body = Never; public struct Value: Equatable { public var time: Date; public var rotation: Angle; public var velocity: Angle; public var startAnchor: UnitPoint; public var startLocation: CGPoint; public static func == (a: Value, b: Value) -> Bool { a.time == b.time && a.rotation == b.rotation && a.velocity == b.velocity } }; public var minimumAngleDelta: Angle; public init(minimumAngleDelta: Angle = .degrees(1)) { self.minimumAngleDelta = minimumAngleDelta } }
public struct SpatialTapGesture: Gesture { public typealias Body = Never; public struct Value: Equatable { public var location: CGPoint; public static func == (a: Value, b: Value) -> Bool { a.location.equalTo(b.location) } }; public var count: Int; public var coordinateSpace: CoordinateSpace; @_disfavoredOverload public init(count: Int = 1, coordinateSpace: CoordinateSpace = .local) { self.count = count; self.coordinateSpace = coordinateSpace } }
@frozen public struct AnyGesture<Value>: Gesture { public typealias Body = Never; @usableFromInline final class Storage { let gesture: Any; init(_ g: Any) { gesture = g } }; @usableFromInline var storage: Storage; public init<T: Gesture>(_ gesture: T) where Value == T.Value { storage = Storage(gesture) } }  // LAYOUT: probed
public struct _EndedGesture<Content: Gesture>: Gesture { public typealias Value = Content.Value; public typealias Body = Never; var content: Content, action: (Value) -> Void }
public struct _ChangedGesture<Content: Gesture>: Gesture where Content.Value: Equatable { public typealias Value = Content.Value; public typealias Body = Never; var content: Content, action: (Value) -> Void }
public struct _MapGesture<Content: Gesture, Value>: Gesture { public typealias Body = Never; var content: Content, map: (Content.Value) -> Value }
@frozen public struct GestureStateGesture<Base: Gesture, State>: Gesture { public typealias Value = Base.Value; public typealias Body = Never; public var base: Base; public var state: GestureState<State>; public var body_: (Value, inout State, inout Transaction) -> Void; @inlinable public init(base: Base, state: GestureState<State>, body: @escaping (Value, inout State, inout Transaction) -> Void) { self.base = base; self.state = state; self.body_ = body } }  // LAYOUT: probed
@frozen public struct SequenceGesture<First: Gesture, Second: Gesture>: Gesture { public typealias Body = Never; @frozen public enum Value { case first(First.Value), second(First.Value, Second.Value?) }; public var first: First; public var second: Second; @inlinable public init(_ first: First, _ second: Second) { self.first = first; self.second = second } }  // LAYOUT: probed
extension SequenceGesture.Value: Equatable where First.Value: Equatable, Second.Value: Equatable {}
@frozen public struct SimultaneousGesture<First: Gesture, Second: Gesture>: Gesture { public typealias Body = Never; @frozen public struct Value { public var first: First.Value?; public var second: Second.Value? }; public var first: First; public var second: Second; @inlinable public init(_ first: First, _ second: Second) { self.first = first; self.second = second } }  // LAYOUT: probed
extension SimultaneousGesture.Value: Equatable where First.Value: Equatable, Second.Value: Equatable {}
@frozen public struct ExclusiveGesture<First: Gesture, Second: Gesture>: Gesture { public typealias Body = Never; @frozen public enum Value { case first(First.Value), second(Second.Value) }; public var first: First; public var second: Second; @inlinable public init(_ first: First, _ second: Second) { self.first = first; self.second = second } }  // LAYOUT: probed
extension ExclusiveGesture.Value: Equatable where First.Value: Equatable, Second.Value: Equatable {}
public struct SensoryFeedback: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx }; public struct Weight: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }; public struct Flexibility: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } } }
public struct AccessibilityAttachmentModifier: ViewModifier { public typealias Body = Never; var changes: [_ApxToken] = [] }
public struct AccessibilityTraits: SetAlgebra { var traits: Set<String> = []; public init() {}
    public init(arrayLiteral e: AccessibilityTraits...) { traits = Set(e.flatMap(\.traits)) }
    init(_apx t: _ApxToken) { traits = [t.name] }
    public func contains(_ m: AccessibilityTraits) -> Bool { m.traits.isSubset(of: traits) }
    public func union(_ o: AccessibilityTraits) -> AccessibilityTraits { var r = self; r.traits.formUnion(o.traits); return r }
    public func intersection(_ o: AccessibilityTraits) -> AccessibilityTraits { var r = self; r.traits.formIntersection(o.traits); return r }
    public func symmetricDifference(_ o: AccessibilityTraits) -> AccessibilityTraits { var r = self; r.traits.formSymmetricDifference(o.traits); return r }
    @discardableResult public mutating func insert(_ m: AccessibilityTraits) -> (inserted: Bool, memberAfterInsert: AccessibilityTraits) { let had = contains(m); formUnion(m); return (!had, m) }
    @discardableResult public mutating func remove(_ m: AccessibilityTraits) -> AccessibilityTraits? { let r = intersection(m); traits.subtract(m.traits); return r.traits.isEmpty ? nil : r }
    @discardableResult public mutating func update(with m: AccessibilityTraits) -> AccessibilityTraits? { let r = intersection(m); formUnion(m); return r.traits.isEmpty ? nil : r }
    public mutating func formUnion(_ o: AccessibilityTraits) { self = union(o) }
    public mutating func formIntersection(_ o: AccessibilityTraits) { self = intersection(o) }
    public mutating func formSymmetricDifference(_ o: AccessibilityTraits) { self = symmetricDifference(o) } }
public struct AccessibilityActionKind: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct AccessibilityChildBehavior: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct DropInfo { public var location: CGPoint }
@frozen public enum DropOperation: Hashable { case cancel, forbidden, copy, move }
public struct DropProposal { public let operation: DropOperation; public init(operation: DropOperation) { self.operation = operation } }

// MARK: App, scenes, bridges (1)

public struct CommandGroup<Content: View>: Commands { public typealias Body = Never; var content: Content }
public struct CommandMenu<Content: View>: Commands { public typealias Body = Never; var content: Content }
public struct EmptyCommands: Commands { public typealias Body = Never; public init() {} }
public struct TupleCommandContent<T>: Commands { public typealias Body = Never; public var value: T; public init(_ value: T) { self.value = value } }
public struct CommandGroupPlacement: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
@frozen public struct EmptyWidgetConfiguration: WidgetConfiguration { public typealias Body = Never; public var body: Never { fatalError() }; @inlinable public init() {} }
@frozen public struct LimitedAvailabilityWidget: Widget { public typealias Body = EmptyWidgetConfiguration; @usableFromInline final class Storage {}; @usableFromInline var storage: Storage; public init() { storage = Storage() }; public var body: EmptyWidgetConfiguration { EmptyWidgetConfiguration() } }  // LAYOUT: guess
public struct TupleWidget<T>: Widget { public typealias Body = EmptyWidgetConfiguration; var value: T?; public init() { value = nil }; public init(_ value: T) { self.value = value }; public var body: EmptyWidgetConfiguration { EmptyWidgetConfiguration() } }
public struct _ControlWidgetAdaptor<C: ControlWidget>: Widget { public typealias Body = EmptyWidgetConfiguration; public init() {}; public init(_ content: C) {}; public var body: EmptyWidgetConfiguration { EmptyWidgetConfiguration() } }
public struct UIGestureRecognizerRepresentableContext<Representable: UIGestureRecognizerRepresentable> { public let coordinator: Representable.Coordinator; public let converter: UIGestureRecognizerRepresentableCoordinateSpaceConverter }
public struct UIGestureRecognizerRepresentableCoordinateSpaceConverter {}
public struct UIHostingConfiguration<Content: View, Background: View>: UIContentConfiguration {
    var content: Content, background: Background, insets: [(Edge.Set, CGFloat)] = []
    public func updated(for state: UIConfigurationState) -> UIHostingConfiguration<Content, Background> { self }
}
public enum Log {}

// MARK: Initializers that keep what they are given where the names alone do not say how

extension ScrollView {
    nonisolated public init(_ axes: Axis.Set = .vertical, showsIndicators: Bool = true, @ViewBuilder content: () -> Content) { self.content = content(); _apx = _ApxScrollView(axes, showsIndicators) }
}
extension ContentUnavailableView where Label == SwiftUI.Label<Text, Image>, Description == Text?, Actions == EmptyView {
    nonisolated public init(_ title: LocalizedStringKey, systemImage name: String, description: Text? = nil) { label = SwiftUI.Label(title, systemImage: name); self.description = description; actions = EmptyView() }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, systemImage name: String, description: Text? = nil) { label = SwiftUI.Label(title, systemImage: name); self.description = description; actions = EmptyView() }
    nonisolated public init(_ title: LocalizedStringKey, image name: String, description: Text? = nil) { label = SwiftUI.Label(title, image: name); self.description = description; actions = EmptyView() }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, image name: String, description: Text? = nil) { label = SwiftUI.Label(title, image: name); self.description = description; actions = EmptyView() }
}
extension ToolbarItem where ID == () {
    nonisolated public init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> Content) { id = (); self.placement = placement; self.content = content() }
}
extension ToolbarItemGroup {
    nonisolated public init<C: View, L: View>(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> C, @ViewBuilder label: () -> L) where Content == LabeledToolbarItemGroupContent<C, L> {
        self.placement = placement; self.content = LabeledToolbarItemGroupContent(content: content(), label: label())
    }
}
extension LimitedAvailabilityToolbarContent { public init<T: ToolbarContent>(erasing content: T) { storage = Storage(content) } }
extension Tab where Value: Hashable, Content: View, Label: View {
    nonisolated public init(value: Value, role: TabRole? = nil, @ViewBuilder content: () -> Content) where Label == DefaultTabLabel { self.value = value; self.role = role; self.content = content(); label = DefaultTabLabel() }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, value: Value, @ViewBuilder content: () -> Content) where Label == DefaultTabLabel {
        self.value = value; self.content = content(); label = DefaultTabLabel(title: Text(title), image: Image(systemName: systemImage))
    }
}
extension TabView {
    nonisolated public init<C: TabContent>(selection: Binding<SelectionValue>, content: () -> C) where Content == TabContentBuilder<SelectionValue>.Content<C> {
        self.selection = selection; self.content = TabContentBuilder<SelectionValue>.Content(content: content())
    }
}
extension ContentUnavailableView where Label == SearchUnavailableContent.Label, Description == SearchUnavailableContent.Description, Actions == SearchUnavailableContent.Actions {
    public static var search: Self { Self(label: { Label(text: nil) }, description: { Description(text: nil) }, actions: { Actions() }) }
    public static func search(text: String) -> Self { Self(label: { Label(text: text) }, description: { Description(text: text) }, actions: { Actions() }) }
}
extension Alert {
    public init(title: Text, message: Text? = nil, dismissButton: Button? = nil) { self.title = title; self.message = message; buttons = [dismissButton ?? .default(Text("OK"))] }
    public init(title: Text, message: Text? = nil, primaryButton: Button, secondaryButton: Button) { self.title = title; self.message = message; buttons = [primaryButton, secondaryButton] }
}
extension Alert.Button {
    public static func `default`(_ label: Text, action: (() -> Void)? = {}) -> Alert.Button { Alert.Button(role: nil, label: label, action: action ?? {}) }
    public static func cancel(_ label: Text, action: (() -> Void)? = {}) -> Alert.Button { Alert.Button(role: .cancel, label: label, action: action ?? {}) }
    public static func cancel(_ action: (() -> Void)? = {}) -> Alert.Button { Alert.Button(role: .cancel, label: nil, action: action ?? {}) }
    public static func destructive(_ label: Text, action: (() -> Void)? = {}) -> Alert.Button { Alert.Button(role: .destructive, label: label, action: action ?? {}) }
}
extension TimelineView where Content: View {
    nonisolated public init(_ schedule: Schedule, @ViewBuilder content: @escaping (Context) -> Content) { self.schedule = schedule; self.content = content }
}
extension Section {
    public static func create(isExpanded: Binding<Bool>?, content: Content, header: Parent, footer: Footer) -> Section { Section(header: header, content: content, footer: footer, isExpanded: isExpanded) }
}
extension Section where Parent == Text, Content: View, Footer == EmptyView {
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) { self.init(header: Text(titleKey), content: content(), footer: EmptyView(), isExpanded: nil) }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) { self.init(header: Text(title), content: content(), footer: EmptyView(), isExpanded: nil) }
}
extension Gesture {
    public func onEnded(_ action: @escaping (Value) -> Void) -> _EndedGesture<Self> { _EndedGesture(content: self, action: action) }
}
extension Gesture where Value: Equatable {
    public func onChanged(_ action: @escaping (Value) -> Void) -> _ChangedGesture<Self> { _ChangedGesture(content: self, action: action) }
}
extension DragGesture {
    public init(minimumDistance: CGFloat = 10, coordinateSpace: some CoordinateSpaceProtocol) { self.init(minimumDistance: minimumDistance, coordinateSpace: coordinateSpace.coordinateSpace) }
}
extension AnyTransition { public init<T: Transition>(_ transition: T) { self.init(_apx: _ApxToken("transition", transition)) } }
extension Path {
    /// UNDOCUMENTED: both styles of corner are arcs here.
}
struct _ApxNoWidget: Widget { init() {}; var body: some WidgetConfiguration { EmptyWidgetConfiguration() } }
extension LimitedAvailabilityToolbarContent: CustomizableToolbarContent {}
// Names that say "in an extension", as Apple's module has moved these: the compiler writes that only for an extension of another module's type.
extension ForEach {
    @_silgen_name("$s7SwiftUI7ForEachVAAE6create_2id7contentACyxq_q0_Gx_s7KeyPathCy7ElementQzq_Gq0_AKctFZ")
    public static func _apxCreate(_ data: Data, id: KeyPath<Data.Element, ID>, content: @escaping (Data.Element) -> Content) -> ForEach { create(data, id: id, content: content) }
}
extension EnvironmentValues {
    @_silgen_name("$s7SwiftUI17EnvironmentValuesVAAE24symbolColorRenderingModeAA06SymbolfgH0VSgvg") public func _apxSymbolColorRenderingMode() -> SymbolColorRenderingMode? { symbolColorRenderingMode }
    @_silgen_name("$s7SwiftUI17EnvironmentValuesVAAE24symbolColorRenderingModeAA06SymbolfgH0VSgvs") public mutating func _apxSetSymbolColorRenderingMode(_ v: __owned SymbolColorRenderingMode?) { symbolColorRenderingMode = v }
}

// MARK: Inside types that are elsewhere

