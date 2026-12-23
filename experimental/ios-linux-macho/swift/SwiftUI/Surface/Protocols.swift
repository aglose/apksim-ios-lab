// The protocols of SwiftUI. An app's type conforms to them, and its witness table names each requirement: those that the documentation shows,
// and those that only the names in apps' binaries tell of (`_makeView`, `_valuesEqual`). The latter are here with their signature and a default
// and are never called: this SwiftUI asks a view through requirements of its own, `_apx...`, which stand behind `#if !APX_CLIENT` since Xcode's
// module does not have them.
//
// An app's conformance has functions for what the app wrote. For any other requirement the runtime takes the default from the extension of that
// very protocol, never one from a constrained extension or a refining protocol. So each `_apx` requirement has one default, unconditional.
// The defaults of `_apxNode` and the like are in Core/ and in the folders of their owners.
import Combine
import CoreGraphics
import Foundation
import UIKit

// MARK: What only the names tell of. Public, without anything that can be known about them.

public struct _Graph { var a = 0 }
public struct _GraphInputs { var a = 0 }
public struct _CommandsInputs { var a = 0 }
public struct _CommandsOutputs { var a = 0 }
public struct _ResolvedCommands { var a = 0 }
public struct _ToolbarInputs { var a = 0 }
public struct _ToolbarOutputs { var a = 0 }
public struct _ToolbarItemList { var a = 0 }
public struct _DynamicPropertyBuffer { var a = 0 }
public struct _ProposedSize { var a = 0 }
public struct _LayoutTraits { var a = 0 }
public struct _PlatformViewRepresentableLayoutOptions { var a = 0 }
public enum _IdentifiedViewTree { case empty }

/// In a requirement of Apple's that nothing here calls.
func _apxHidden(_ what: String) -> Never { fatalError("\(what) is a part of Apple's SwiftUI that this one does without") }

// MARK: Views

public protocol View {
    associatedtype Body: View
    @ViewBuilder @MainActor(unsafe) var body: Body { get }
    static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs
    static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs
    static func _viewListCount(inputs: _ViewListCountInputs) -> Int?
    #if !APX_CLIENT
    static func _apxNode(_ v: Self, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode
    #endif
}

extension View {
    public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs { _apxHidden("View._makeView") }
    public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs { _apxHidden("View._makeViewList") }
    public static func _viewListCount(inputs: _ViewListCountInputs) -> Int? { nil }
}

extension View where Body == Never {
    public var body: Never { fatalError("\(Self.self) has no body") }
}

public protocol ViewModifier {
    associatedtype Body: View
    typealias Content = _ViewModifier_Content<Self>
    @ViewBuilder @MainActor(unsafe) func body(content: Content) -> Body
    static func _makeView(modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs) -> _ViewOutputs
    static func _makeViewList(modifier: _GraphValue<Self>, inputs: _ViewListInputs, body: @escaping (_Graph, _ViewListInputs) -> _ViewListOutputs) -> _ViewListOutputs
    static func _viewListCount(inputs: _ViewListCountInputs, body: (_ViewListCountInputs) -> Int?) -> Int?
    #if !APX_CLIENT
    static func _apxNode<C: View>(_ m: Self, _ content: C, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode
    #endif
}

extension ViewModifier {
    public static func _makeView(modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs) -> _ViewOutputs { _apxHidden("ViewModifier._makeView") }
    public static func _makeViewList(modifier: _GraphValue<Self>, inputs: _ViewListInputs, body: @escaping (_Graph, _ViewListInputs) -> _ViewListOutputs) -> _ViewListOutputs { _apxHidden("ViewModifier._makeViewList") }
    public static func _viewListCount(inputs: _ViewListCountInputs, body: (_ViewListCountInputs) -> Int?) -> Int? { nil }
}

extension ViewModifier where Body == Never {
    public func body(content: Content) -> Never { fatalError("\(Self.self) has no body") }
}

public protocol DynamicViewContent: View {
    associatedtype Data: Collection
    var data: Data { get }
}

/// The root of a `_VariadicView.Tree`, which is what a stack of an app keeps.
public protocol _VariadicView_Root {}
public protocol _VariadicView_ViewRoot: _VariadicView_Root {
    associatedtype Body: View
}

// MARK: Values that go down, up and sideways

public protocol DynamicProperty {
    static func _makeProperty<V>(in buffer: inout _DynamicPropertyBuffer, container: _GraphValue<V>, fieldOffset: Int, inputs: inout _GraphInputs)
    static var _propertyBehaviors: UInt32 { get }
    static var _propertyStorageSize: Int? { get }
    mutating func update()
    #if !APX_CLIENT
    mutating func _apxAttach(_ owner: _ApxNode, _ slot: Int)
    #endif
}

extension DynamicProperty {
    public static func _makeProperty<V>(in buffer: inout _DynamicPropertyBuffer, container: _GraphValue<V>, fieldOffset: Int, inputs: inout _GraphInputs) { _apxHidden("DynamicProperty._makeProperty") }
    public static var _propertyBehaviors: UInt32 { 0 }
    public static var _propertyStorageSize: Int? { nil }
    public mutating func update() {}
}

public protocol EnvironmentKey {
    associatedtype Value
    static var defaultValue: Value { get }
    static func _valuesEqual(_ a: Value, _ b: Value) -> Bool
}

extension EnvironmentKey {
    public static func _valuesEqual(_ a: Value, _ b: Value) -> Bool { false }  // which only costs an update
}

extension EnvironmentKey where Value: Equatable {
    public static func _valuesEqual(_ a: Value, _ b: Value) -> Bool { a == b }
}

public protocol PreferenceKey {
    associatedtype Value
    static var defaultValue: Value { get }
    static func reduce(value: inout Value, nextValue: () -> Value)
    static var _includesRemovedValues: Bool { get }
    static var _isReadableByHost: Bool { get }
    static func _preferenceValuesEqual(_ a: Value, _ b: Value) -> Bool
}

extension PreferenceKey {
    public static var _includesRemovedValues: Bool { false }
    public static var _isReadableByHost: Bool { false }
    public static func _preferenceValuesEqual(_ a: Value, _ b: Value) -> Bool { false }
}

extension PreferenceKey where Value: Equatable {
    public static func _preferenceValuesEqual(_ a: Value, _ b: Value) -> Bool { a == b }
}

extension PreferenceKey where Value: ExpressibleByNilLiteral {
    public static var defaultValue: Value { nil }
}

public protocol _ViewTraitKey {
    associatedtype Value
    static var defaultValue: Value { get }
}

public protocol FocusedValueKey {
    associatedtype Value
}

// MARK: Animation

public protocol VectorArithmetic: AdditiveArithmetic {
    mutating func scale(by rhs: Double)
    var magnitudeSquared: Double { get }
}

public protocol Animatable {
    associatedtype AnimatableData: VectorArithmetic = EmptyAnimatableData
    var animatableData: AnimatableData { get set }
    static func _makeAnimatable(value: inout _GraphValue<Self>, inputs: _GraphInputs)
}

extension Animatable {
    public static func _makeAnimatable(value: inout _GraphValue<Self>, inputs: _GraphInputs) {}
}

extension Animatable where AnimatableData == EmptyAnimatableData {
    public var animatableData: EmptyAnimatableData {
        get { EmptyAnimatableData() }
        set {}
    }
    public static func _makeAnimatable(value: inout _GraphValue<Self>, inputs: _GraphInputs) {}
}

extension Animatable where Self: VectorArithmetic {
    public var animatableData: Self {
        get { self }
        set { self = newValue }
    }
}

public protocol Transition {
    associatedtype Body: View
    @ViewBuilder @MainActor(unsafe) func body(content: Content, phase: TransitionPhase) -> Body
    static var properties: TransitionProperties { get }
    typealias Content = PlaceholderContentView<Self>
}

extension Transition {
    public static var properties: TransitionProperties { TransitionProperties() }
}

public protocol Gesture {
    associatedtype Value
    associatedtype Body: Gesture
    @MainActor(unsafe) var body: Body { get }
    #if !APX_CLIENT
    static func _apxGesture(_ g: Self, _ owner: _ApxNode, _ slot: Int) -> _ApxGesture<Value>
    #endif
}

extension Gesture where Body == Never {
    public var body: Never { fatalError("\(Self.self) has no body") }
}

extension Gesture {
    public static func _apxGesture(_ g: Self, _ owner: _ApxNode, _ slot: Int) -> _ApxGesture<Value> {
        if Body.self == Never.self { _apxGap("the gesture \(Self.self)"); return _ApxGesture() }
        return (Body._apxGesture(g.body, owner, slot) as? _ApxGesture<Value>) ?? _ApxGesture()
    }
}

extension Never: Gesture {
    public typealias Value = Never
}

// MARK: Layout

public protocol Layout: Animatable {
    static var layoutProperties: LayoutProperties { get }
    associatedtype Cache = Void
    typealias Subviews = LayoutSubviews
    func makeCache(subviews: Subviews) -> Cache
    func updateCache(_ cache: inout Cache, subviews: Subviews)
    func spacing(subviews: Subviews, cache: inout Cache) -> ViewSpacing
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache)
    func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGFloat?
    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGFloat?
    static func _makeLayoutView(root: _GraphValue<Self>, inputs: _ViewInputs, body: (_Graph, _ViewInputs) -> _ViewListOutputs) -> _ViewOutputs
}

extension Layout {
    public static var layoutProperties: LayoutProperties { LayoutProperties() }
    public func updateCache(_ cache: inout Cache, subviews: Subviews) { cache = makeCache(subviews: subviews) }
    public func spacing(subviews: Subviews, cache: inout Cache) -> ViewSpacing { ViewSpacing() }
    public func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGFloat? { nil }
    public func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGFloat? { nil }
    public static func _makeLayoutView(root: _GraphValue<Self>, inputs: _ViewInputs, body: (_Graph, _ViewInputs) -> _ViewListOutputs) -> _ViewOutputs { _apxHidden("Layout._makeLayoutView") }
}

extension Layout where Cache == Void {
    public func makeCache(subviews: Subviews) {}
}

public protocol AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat
}

public protocol CoordinateSpaceProtocol {
    var coordinateSpace: CoordinateSpace { get }
}

public protocol ContainerValueKey {
    associatedtype Value
    static var defaultValue: Value { get }
}

public protocol LayoutValueKey {
    associatedtype Value
    static var defaultValue: Value { get }
}

public protocol ScrollTargetBehavior {
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext)
    func properties(context: PropertiesContext) -> Properties
    static func _makeInputs(_ behavior: _GraphValue<Self>, inputs: inout _ViewInputs)
    func _updateEnvironment(_ environment: inout EnvironmentValues, context: _ScrollTargetBehaviorEnvironmentContext)
    typealias TargetContext = ScrollTargetBehaviorContext
    typealias PropertiesContext = ScrollTargetBehaviorPropertiesContext
    typealias Properties = ScrollTargetBehaviorProperties
}

extension ScrollTargetBehavior {
    public func properties(context: PropertiesContext) -> Properties { ScrollTargetBehaviorProperties() }
    public static func _makeInputs(_ behavior: _GraphValue<Self>, inputs: inout _ViewInputs) {}
    public func _updateEnvironment(_ environment: inout EnvironmentValues, context: _ScrollTargetBehaviorEnvironmentContext) {}
}

// MARK: Drawing

public protocol ShapeStyle {
    associatedtype Resolved: ShapeStyle = Never
    func resolve(in environment: EnvironmentValues) -> Resolved
    #if !APX_CLIENT
    static func _apxFill(_ s: Self, _ e: EnvironmentValues, level: Int) -> _ApxFill
    #endif
}

extension Never: ShapeStyle {
    public func resolve(in environment: EnvironmentValues) -> Never { fatalError() }
}

/// Works from what a style of the app has, `resolve(in:)`. DESIGN.md, 7.3.
extension ShapeStyle {
    public static func _apxFill(_ s: Self, _ e: EnvironmentValues, level: Int) -> _ApxFill {
        if Resolved.self == Never.self { _apxGap("the style \(Self.self)"); return .color(red: 0, green: 0, blue: 0, alpha: 1) }
        return Resolved._apxFill(s.resolve(in: e), e, level: level)
    }
}

extension ShapeStyle where Resolved == Never {
    public func resolve(in environment: EnvironmentValues) -> Never { fatalError("\(Self.self) does not resolve to a style") }
}

/// A shape style can be a view: a gradient, a material, a color.
extension ShapeStyle where Self: View, Body == _ShapeView<Rectangle, Self> {
    public var body: _ShapeView<Rectangle, Self> { _ShapeView(shape: Rectangle(), style: self) }
}

public protocol Shape: Animatable, View {
    func path(in rect: CGRect) -> Path
    static var role: ShapeRole { get }
    var layoutDirectionBehavior: LayoutDirectionBehavior { get }
    func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize
}

extension Shape {
    public static var role: ShapeRole { .fill }
    public var layoutDirectionBehavior: LayoutDirectionBehavior { .mirrors }
    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { CGSize(width: proposal.width ?? 10, height: proposal.height ?? 10) }
    public var body: _ShapeView<Self, ForegroundStyle> { _ShapeView(shape: self, style: ForegroundStyle()) }
    public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs { _apxHidden("Shape._makeView") }
    public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs { _apxHidden("Shape._makeViewList") }
}

public protocol InsettableShape: Shape {
    associatedtype InsetShape: InsettableShape
    func inset(by amount: CGFloat) -> InsetShape
}

public protocol VisualEffect: Sendable, Animatable {}

/// What an interpolation in a `LocalizedStringKey` takes with a format: `%lld`, `%lf`.
public protocol _FormatSpecifiable: Equatable {
    associatedtype _Arg: CVarArg
    var _arg: _Arg { get }
    var _specifier: String { get }
}

// MARK: Styles. A style of an app has a body; the built-in ones say which they are, and the control asks.

public protocol ButtonStyle {
    associatedtype Body: View
    @ViewBuilder @MainActor(unsafe) func makeBody(configuration: Configuration) -> Body
    typealias Configuration = ButtonStyleConfiguration
}
public protocol PrimitiveButtonStyle {
    associatedtype Body: View
    @ViewBuilder @MainActor(unsafe) func makeBody(configuration: Configuration) -> Body
    typealias Configuration = PrimitiveButtonStyleConfiguration
}
public protocol ToggleStyle {
    associatedtype Body: View
    @ViewBuilder @MainActor(unsafe) func makeBody(configuration: Configuration) -> Body
    typealias Configuration = ToggleStyleConfiguration
}
public protocol LabelStyle {
    associatedtype Body: View
    @ViewBuilder @MainActor(unsafe) func makeBody(configuration: Configuration) -> Body
    typealias Configuration = LabelStyleConfiguration
}
public protocol ProgressViewStyle {
    associatedtype Body: View
    @ViewBuilder @MainActor(unsafe) func makeBody(configuration: Configuration) -> Body
    typealias Configuration = ProgressViewStyleConfiguration
}
public protocol GaugeStyle {
    associatedtype Body: View
    @ViewBuilder @MainActor(unsafe) func makeBody(configuration: Configuration) -> Body
    typealias Configuration = GaugeStyleConfiguration
}
public protocol MenuStyle {
    associatedtype Body: View
    @ViewBuilder @MainActor(unsafe) func makeBody(configuration: Configuration) -> Body
    typealias Configuration = MenuStyleConfiguration
}
public protocol GroupBoxStyle {
    associatedtype Body: View
    @ViewBuilder @MainActor(unsafe) func makeBody(configuration: Configuration) -> Body
    typealias Configuration = GroupBoxStyleConfiguration
}
public protocol ControlGroupStyle {
    associatedtype Body: View
    @ViewBuilder @MainActor(unsafe) func makeBody(configuration: Configuration) -> Body
    typealias Configuration = ControlGroupStyleConfiguration
}
public protocol DisclosureGroupStyle {
    associatedtype Body: View
    @ViewBuilder @MainActor(unsafe) func makeBody(configuration: Configuration) -> Body
    typealias Configuration = DisclosureGroupStyleConfiguration
}
public protocol LabeledContentStyle {
    associatedtype Body: View
    @ViewBuilder @MainActor(unsafe) func makeBody(configuration: Configuration) -> Body
    typealias Configuration = LabeledContentStyleConfiguration
}
public protocol FormStyle {
    associatedtype Body: View
    @ViewBuilder @MainActor(unsafe) func makeBody(configuration: Configuration) -> Body
    typealias Configuration = FormStyleConfiguration
}
public protocol DatePickerStyle {
    associatedtype Body: View
    @ViewBuilder @MainActor(unsafe) func makeBody(configuration: Configuration) -> Body
    typealias Configuration = DatePickerStyleConfiguration
}
public protocol NavigationSplitViewStyle {
    associatedtype Body: View
    @ViewBuilder @MainActor(unsafe) func makeBody(configuration: Configuration) -> Body
    typealias Configuration = NavigationSplitViewStyleConfiguration
}
public protocol ArrangementViewStyle {}
public protocol ListStyle {}
public protocol PickerStyle {}
public protocol TextFieldStyle {}
public protocol TextEditorStyle {}
public protocol TabViewStyle {}
public protocol IndexViewStyle {}
public protocol NavigationViewStyle {}
public protocol NavigationTransition {}
public protocol TextSelectability {
    static var allowsSelection: Bool { get }
}
public protocol HoverEffectContent {}
public protocol CustomHoverEffect {
    associatedtype Body: CustomHoverEffect
}
extension Never: CustomHoverEffect {}
public protocol KeyframeTrackContent<Value> {
    associatedtype Value: Animatable
}
public protocol Keyframes<Value> {
    associatedtype Value
}

public protocol TimelineSchedule {
    associatedtype Entries: Sequence where Entries.Element == Date
    typealias Mode = TimelineScheduleMode
    func entries(from startDate: Date, mode: Mode) -> Entries
}

public protocol DropDelegate {
    func validateDrop(info: DropInfo) -> Bool
    func performDrop(info: DropInfo) -> Bool
    func dropEntered(info: DropInfo)
    func dropUpdated(info: DropInfo) -> DropProposal?
    func dropExited(info: DropInfo)
}
extension DropDelegate {
    public func validateDrop(info: DropInfo) -> Bool { true }
    public func dropEntered(info: DropInfo) {}
    public func dropUpdated(info: DropInfo) -> DropProposal? { nil }
    public func dropExited(info: DropInfo) {}
}

// MARK: Apps, scenes, bars

public protocol App {
    associatedtype Body: Scene
    @SceneBuilder @MainActor(unsafe) var body: Body { get }
    @MainActor(unsafe) init()
}

public protocol Scene {
    associatedtype Body: Scene
    @SceneBuilder @MainActor(unsafe) var body: Body { get }
    #if !APX_CLIENT
    static func _apxPart(_ s: Self, _ old: _ApxPartNode?, _ cx: _ApxContext) -> _ApxPartNode
    #endif
}
extension Scene {
    public static func _apxPart(_ s: Self, _ old: _ApxPartNode?, _ cx: _ApxContext) -> _ApxPartNode {
        let n = old ?? _ApxPartNode(cx)
        if Body.self == Never.self { _apxGap("the scene \(Self.self)"); return n }
        var s = s
        _apxAttachProperties(of: &s, n.slots)
        n.children = [Body._apxPart(s.body, n.children.first, cx)]
        return n
    }
}
extension Scene where Body == Never {
    public var body: Never { fatalError("\(Self.self) has no body") }
}
extension Never: Scene {}

public protocol Commands {
    associatedtype Body: Commands
    @CommandsBuilder @MainActor(unsafe) var body: Body { get }
    static func _makeCommands(content: _GraphValue<Self>, inputs: _CommandsInputs) -> _CommandsOutputs
    func _resolve(into resolved: inout _ResolvedCommands)
}
extension Commands {
    public static func _makeCommands(content: _GraphValue<Self>, inputs: _CommandsInputs) -> _CommandsOutputs { _apxHidden("Commands._makeCommands") }
    public func _resolve(into resolved: inout _ResolvedCommands) {}
}
extension Commands where Body == Never {
    public var body: Never { fatalError("\(Self.self) has no body") }
}
extension Never: Commands {}

public protocol ToolbarContent {
    associatedtype Body: ToolbarContent
    @ToolbarContentBuilder @MainActor(unsafe) var body: Body { get }
    static func _makeToolbar(content: _GraphValue<Self>, inputs: _ToolbarInputs) -> _ToolbarOutputs
    static func _makeContent(content: _GraphValue<Self>, inputs: _GraphInputs, resolved: inout _ToolbarItemList)
}
extension ToolbarContent {
    public static func _makeToolbar(content: _GraphValue<Self>, inputs: _ToolbarInputs) -> _ToolbarOutputs { _apxHidden("ToolbarContent._makeToolbar") }
    public static func _makeContent(content: _GraphValue<Self>, inputs: _GraphInputs, resolved: inout _ToolbarItemList) {}
}
extension ToolbarContent where Body == Never {
    public var body: Never { fatalError("\(Self.self) has no body") }
}
extension Never: ToolbarContent {}

public protocol CustomizableToolbarContent: ToolbarContent where Body: CustomizableToolbarContent {}
extension Never: CustomizableToolbarContent {}

public protocol TabContent<TabValue> {
    associatedtype TabValue: Hashable  // documented with `where TabValue == Body.TabValue`, which no witness table tells of and `Never` does not fulfil
    associatedtype Body: TabContent
    @MainActor(unsafe) var body: Body { get }
    associatedtype _IdentifiedView: View
    @MainActor(unsafe) var _identifiedView: _IdentifiedView { get }
}
extension TabContent where Body == Never {
    public var body: Never { fatalError("\(Self.self) has no body") }
}
extension Never: TabContent {
    public typealias TabValue = Never
    public var _identifiedView: EmptyView { fatalError() }
}

public protocol Widget {
    associatedtype Body: WidgetConfiguration
    @MainActor(unsafe) var body: Body { get }
    @MainActor(unsafe) init()
}
public protocol WidgetConfiguration {
    associatedtype Body: WidgetConfiguration
    @MainActor(unsafe) var body: Body { get }
}
extension Never: WidgetConfiguration {}
public protocol WidgetBundle {
    associatedtype Body: Widget
    @WidgetBundleBuilder @MainActor(unsafe) var body: Body { get }
    @MainActor(unsafe) init()
}
public protocol ControlWidget {
    associatedtype Body: ControlWidgetConfiguration
    @MainActor(unsafe) var body: Body { get }
    @MainActor(unsafe) init()
}
public protocol ControlWidgetConfiguration {
    associatedtype Body: ControlWidgetConfiguration
    @MainActor(unsafe) var body: Body { get }
}
extension Never: ControlWidgetConfiguration {}

// MARK: UIKit in SwiftUI

public protocol UIViewRepresentable: View where Body == Never {
    associatedtype UIViewType: UIView
    associatedtype Coordinator = Void
    typealias Context = UIViewRepresentableContext<Self>
    @MainActor(unsafe) func makeUIView(context: Context) -> UIViewType
    @MainActor(unsafe) func updateUIView(_ uiView: UIViewType, context: Context)
    @MainActor(unsafe) static func dismantleUIView(_ uiView: UIViewType, coordinator: Coordinator)
    @MainActor(unsafe) func makeCoordinator() -> Coordinator
    @MainActor(unsafe) func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIViewType, context: Context) -> CGSize?
    @MainActor(unsafe) func _identifiedViewTree(in uiView: UIViewType) -> _IdentifiedViewTree
    @MainActor(unsafe) func _overrideSizeThatFits(_ size: inout CGSize, in proposedSize: _ProposedSize, uiView: UIViewType)
    @MainActor(unsafe) func _overrideLayoutTraits(_ layoutTraits: inout _LayoutTraits, for uiView: UIViewType)
    static func _modifyBridgedViewInputs(_ inputs: inout _ViewInputs)
    @MainActor(unsafe) static func _layoutOptions(_ provider: UIViewType) -> _PlatformViewRepresentableLayoutOptions
}

extension UIViewRepresentable where Coordinator == Void {
    public func makeCoordinator() {}
}

extension UIViewRepresentable {
    public var body: Never { fatalError("\(Self.self) has no body") }
    public static func dismantleUIView(_ uiView: UIViewType, coordinator: Coordinator) {}
    public func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIViewType, context: Context) -> CGSize? { nil }
    public func _identifiedViewTree(in uiView: UIViewType) -> _IdentifiedViewTree { .empty }
    public func _overrideSizeThatFits(_ size: inout CGSize, in proposedSize: _ProposedSize, uiView: UIViewType) {}
    public func _overrideLayoutTraits(_ layoutTraits: inout _LayoutTraits, for uiView: UIViewType) {}
    public static func _modifyBridgedViewInputs(_ inputs: inout _ViewInputs) {}
    public static func _layoutOptions(_ provider: UIViewType) -> _PlatformViewRepresentableLayoutOptions { _PlatformViewRepresentableLayoutOptions() }
    public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs { _apxHidden("UIViewRepresentable._makeView") }
    public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs { _apxHidden("UIViewRepresentable._makeViewList") }
}

public protocol UIViewControllerRepresentable: View where Body == Never {
    associatedtype UIViewControllerType: UIViewController
    associatedtype Coordinator = Void
    typealias Context = UIViewControllerRepresentableContext<Self>
    @MainActor(unsafe) func makeUIViewController(context: Context) -> UIViewControllerType
    @MainActor(unsafe) func updateUIViewController(_ uiViewController: UIViewControllerType, context: Context)
    @MainActor(unsafe) static func dismantleUIViewController(_ uiViewController: UIViewControllerType, coordinator: Coordinator)
    @MainActor(unsafe) func makeCoordinator() -> Coordinator
    @MainActor(unsafe) func sizeThatFits(_ proposal: ProposedViewSize, uiViewController: UIViewControllerType, context: Context) -> CGSize?
    @MainActor(unsafe) func _identifiedViewTree(in uiViewController: UIViewControllerType) -> _IdentifiedViewTree
    @MainActor(unsafe) static func _layoutOptions(_ provider: UIViewControllerType) -> _PlatformViewRepresentableLayoutOptions
}

extension UIViewControllerRepresentable where Coordinator == Void {
    public func makeCoordinator() {}
}

extension UIViewControllerRepresentable {
    public var body: Never { fatalError("\(Self.self) has no body") }
    public static func dismantleUIViewController(_ uiViewController: UIViewControllerType, coordinator: Coordinator) {}
    public func sizeThatFits(_ proposal: ProposedViewSize, uiViewController: UIViewControllerType, context: Context) -> CGSize? { nil }
    public func _identifiedViewTree(in uiViewController: UIViewControllerType) -> _IdentifiedViewTree { .empty }
    public static func _layoutOptions(_ provider: UIViewControllerType) -> _PlatformViewRepresentableLayoutOptions { _PlatformViewRepresentableLayoutOptions() }
    public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs { _apxHidden("UIViewControllerRepresentable._makeView") }
    public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs { _apxHidden("UIViewControllerRepresentable._makeViewList") }
}

public protocol UIGestureRecognizerRepresentable {
    associatedtype UIGestureRecognizerType: UIGestureRecognizer
    associatedtype Coordinator = Void
    typealias Context = UIGestureRecognizerRepresentableContext<Self>
    typealias CoordinateSpaceConverter = UIGestureRecognizerRepresentableCoordinateSpaceConverter
    @MainActor(unsafe) func makeUIGestureRecognizer(context: Context) -> UIGestureRecognizerType
    @MainActor(unsafe) func handleUIGestureRecognizerAction(_ recognizer: UIGestureRecognizerType, context: Context)
    @MainActor(unsafe) func updateUIGestureRecognizer(_ recognizer: UIGestureRecognizerType, context: Context)
    @MainActor(unsafe) func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator
}

extension UIGestureRecognizerRepresentable where Coordinator == Void {
    public func makeCoordinator(converter: CoordinateSpaceConverter) {}
}

extension UIGestureRecognizerRepresentable {
    public func handleUIGestureRecognizerAction(_ recognizer: UIGestureRecognizerType, context: Context) {}
    public func updateUIGestureRecognizer(_ recognizer: UIGestureRecognizerType, context: Context) {}
}
