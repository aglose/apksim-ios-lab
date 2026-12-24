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

public struct _CommandsInputs { var a = 0 }
public struct _CommandsOutputs { var a = 0 }
public struct _ResolvedCommands { var a = 0 }
public struct _ToolbarInputs { var a = 0 }
public struct _ToolbarOutputs { var a = 0 }
public struct _ToolbarItemList { var a = 0 }

/// In a requirement of Apple's that nothing here calls.
func _apxHidden(_ what: String) -> Never { fatalError("\(what) is a part of Apple's SwiftUI that this one does without") }

// MARK: Views

// MARK: Values that go down, up and sideways

extension EnvironmentKey where Value: Equatable {
    public static func _valuesEqual(_ a: Value, _ b: Value) -> Bool { a == b }
}

extension PreferenceKey where Value: Equatable {
}

extension PreferenceKey where Value: ExpressibleByNilLiteral {
}

public protocol FocusedValueKey {
    associatedtype Value
}

// MARK: Animation

extension Animatable where AnimatableData == EmptyAnimatableData {
    public static func _makeAnimatable(value: inout _GraphValue<Self>, inputs: _GraphInputs) {}
}

extension Animatable where Self: VectorArithmetic {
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

public protocol CoordinateSpaceProtocol {
    var coordinateSpace: CoordinateSpace { get }
}

public protocol ContainerValueKey {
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

/// Works from what a style of the app has, `resolve(in:)`. DESIGN.md, 7.3.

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

// MARK: Styles. A style of an app has a body; the built-in ones say which they are, and the control asks.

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
public protocol ControlWidgetTemplate {
    associatedtype Body: ControlWidgetTemplate
    @MainActor(unsafe) var body: Body { get }
}
extension Never: ControlWidgetTemplate {}

// MARK: UIKit in SwiftUI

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
