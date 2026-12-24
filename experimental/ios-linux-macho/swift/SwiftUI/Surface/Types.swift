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

@resultBuilder @frozen public struct ViewBuilder {
    @_alwaysEmitIntoClient public static func buildExpression<Content: View>(_ content: Content) -> Content { content }
    @_alwaysEmitIntoClient public static func buildBlock() -> EmptyView { EmptyView() }
    @_alwaysEmitIntoClient public static func buildBlock<Content: View>(_ content: Content) -> Content { content }
    @_alwaysEmitIntoClient public static func buildBlock<each Content: View>(_ content: repeat each Content) -> TupleView<(repeat each Content)> { TupleView((repeat each content)) }
    @_alwaysEmitIntoClient public static func buildIf<Content: View>(_ content: Content?) -> Content? { content }
    @_alwaysEmitIntoClient public static func buildEither<T: View, F: View>(first: T) -> _ConditionalContent<T, F> { _ConditionalContent(storage: .trueContent(first)) }
    @_alwaysEmitIntoClient public static func buildEither<T: View, F: View>(second: F) -> _ConditionalContent<T, F> { _ConditionalContent(storage: .falseContent(second)) }
    @_alwaysEmitIntoClient public static func buildLimitedAvailability<Content: View>(_ content: Content) -> AnyView { AnyView(content) }
}
@resultBuilder @frozen public struct SceneBuilder {
    @_alwaysEmitIntoClient public static func buildExpression<Content: Scene>(_ content: Content) -> Content { content }
}
@resultBuilder @frozen public struct ToolbarContentBuilder {
    @_alwaysEmitIntoClient public static func buildExpression<Content: ToolbarContent>(_ content: Content) -> Content { content }
}
@resultBuilder @frozen public struct CommandsBuilder {
    @_alwaysEmitIntoClient public static func buildExpression<Content: Commands>(_ content: Content) -> Content { content }
    @_alwaysEmitIntoClient public static func buildBlock<Content: Commands>(_ content: Content) -> Content { content }
}
@resultBuilder @frozen public struct WidgetBundleBuilder {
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

extension Never: View {}
@frozen public struct EmptyView: View { public typealias Body = Never; @inlinable public init() {} }
@frozen public struct TupleView<T>: View { public typealias Body = Never; public var value: T }  // LAYOUT: guess
@frozen public struct _ConditionalContent<TrueContent, FalseContent> {  // LAYOUT: guess
    @frozen public enum Storage { case trueContent(TrueContent), falseContent(FalseContent) }
    public let storage: Storage
}
extension _ConditionalContent: View where TrueContent: View, FalseContent: View { public typealias Body = Never }
extension Optional: View where Wrapped: View { public typealias Body = Never }
@frozen public struct ModifiedContent<Content, Modifier> {  // LAYOUT: guess
    public typealias Body = Never
    public var content: Content
    public var modifier: Modifier
    @inlinable public init(content: Content, modifier: Modifier) { self.content = content; self.modifier = modifier }
}
extension ModifiedContent: View where Content: View, Modifier: ViewModifier {}
extension ModifiedContent: ViewModifier where Content: ViewModifier, Modifier: ViewModifier {}
extension ModifiedContent: Equatable where Content: Equatable, Modifier: Equatable {}
@frozen public struct EmptyModifier: ViewModifier { public typealias Body = Never; public static let identity = EmptyModifier(); @inlinable public init() {} }
@frozen public struct Group<Content> { public typealias Body = Never; @usableFromInline var content: Content }  // LAYOUT: guess
extension Group: View where Content: View {
    @inlinable public init(@ViewBuilder content: () -> Content) { self.content = content() }
}
public struct ForEach<Data: RandomAccessCollection, ID: Hashable, Content> {
    public var data: Data
    public var content: (Data.Element) -> Content
    var _apxID: ((Data.Element) -> ID)
}
extension ForEach: View where Content: View { public typealias Body = Never }
extension ForEach: DynamicViewContent where Content: View {}
extension ForEach: TabContent where Content: TabContent { public typealias TabValue = Content.TabValue; public typealias _IdentifiedView = EmptyView; public var _identifiedView: EmptyView { EmptyView() } }
public struct Section<Parent, Content, Footer> {
    var header: Parent, content: Content, footer: Footer, isExpanded: Binding<Bool>?
}
extension Section: View where Parent: View, Content: View, Footer: View { public typealias Body = Never }
@frozen public struct AnyView: View {  // LAYOUT: guess
    public typealias Body = Never
    @usableFromInline final class Storage { let view: any View; init(_ v: any View) { view = v } }
    @usableFromInline var storage: Storage
    public init<V: View>(_ view: V) { storage = Storage(view) }
    public init<V: View>(erasing view: V) { storage = Storage(view) }
}
@frozen public struct IDView<Content: View, ID: Hashable>: View { public typealias Body = Never; @usableFromInline var content: Content; @usableFromInline var id: ID }  // LAYOUT: guess
@frozen public struct EquatableView<Content: View & Equatable>: View { public var content: Content; @inlinable public init(content: Content) { self.content = content }; public var body: Content { content } }  // LAYOUT: guess
@frozen public struct SubscriptionView<PublisherType: Publisher, Content: View>: View where PublisherType.Failure == Never {  // LAYOUT: guess
    public typealias Body = Never
    public var content: Content
    public var publisher: PublisherType
    public var action: (PublisherType.Output) -> Void
    @inlinable public init(content: Content, publisher: PublisherType, action: @escaping (PublisherType.Output) -> Void) { self.content = content; self.publisher = publisher; self.action = action }
}
@frozen public enum _VariadicView {
    @frozen public struct Tree<Root, Content> {  // LAYOUT: guess
        public var root: Root
        public var content: Content
        @inlinable public init(root: Root, content: Content) { self.root = root; self.content = content }
        @inlinable public init(_ root: Root, @ViewBuilder content: () -> Content) { self.root = root; self.content = content() }
    }
}
extension _VariadicView.Tree: View where Root: _VariadicView_ViewRoot, Content: View { public typealias Body = Never }
public struct PlaceholderContentView<Value>: View { public typealias Body = Never }
public struct LimitedAvailabilityConfiguration {}

// MARK: State (1)

public class AnyLocationBase { init() {} }
/// The class that apps name for what a binding refers to.
public class AnyLocation<Value>: AnyLocationBase {}
@frozen @propertyWrapper public struct State<Value>: DynamicProperty {  // LAYOUT: guess
    @usableFromInline var _value: Value
    @usableFromInline var _location: AnyLocation<Value>?
}
extension State where Value: ExpressibleByNilLiteral { @inlinable public init() { self.init(wrappedValue: nil) } }
@propertyWrapper public struct LazyState<Value>: DynamicProperty {
    public enum Storage { case make(() -> Value), value(State<Value>) }
    var storage: Storage
}
@frozen @propertyWrapper @dynamicMemberLookup public struct Binding<Value>: DynamicProperty {  // LAYOUT: guess
    public var transaction: Transaction
    @usableFromInline var location: AnyLocation<Value>
    @usableFromInline var _value: Value
}
extension Binding: Identifiable where Value: Identifiable { public var id: Value.ID { wrappedValue.id } }
extension Binding: Sequence where Value: MutableCollection {
    public typealias Element = Binding<Value.Element>
    public typealias Iterator = IndexingIterator<Binding<Value>>
    public typealias SubSequence = Slice<Binding<Value>>
}
extension Binding: Collection where Value: MutableCollection {
    public typealias Index = Value.Index
    public typealias Indices = Value.Indices
    public var indices: Value.Indices { wrappedValue.indices }
    public func index(after i: Value.Index) -> Value.Index { wrappedValue.index(after: i) }
}
extension Binding: BidirectionalCollection where Value: BidirectionalCollection, Value: MutableCollection {
    public func index(before i: Value.Index) -> Value.Index { wrappedValue.index(before: i) }
}
extension Binding: RandomAccessCollection where Value: MutableCollection, Value: RandomAccessCollection {}
@frozen @propertyWrapper public struct StateObject<ObjectType: ObservableObject>: DynamicProperty {  // LAYOUT: guess
    @frozen @usableFromInline enum Storage { case initially(() -> ObjectType), object(ObservedObject<ObjectType>) }
    @usableFromInline var storage: Storage
}
@frozen @propertyWrapper public struct ObservedObject<ObjectType: ObservableObject>: DynamicProperty {  // LAYOUT: guess
    @frozen @dynamicMemberLookup public struct Wrapper { let root: ObjectType }  // LAYOUT: guess
    @usableFromInline var _seed = 0
    public var wrappedValue: ObjectType
    public init(wrappedValue: ObjectType) { self.wrappedValue = wrappedValue }
    public init(initialValue: ObjectType) { self.wrappedValue = initialValue }
}
@frozen @propertyWrapper public struct EnvironmentObject<ObjectType: ObservableObject>: DynamicProperty {  // LAYOUT: guess
    @frozen @dynamicMemberLookup public struct Wrapper { let root: ObjectType }  // LAYOUT: guess
    @usableFromInline var _store: ObjectType?
    @usableFromInline var _seed = 0
    @inlinable public var wrappedValue: ObjectType {
        guard let store = _store else { error() }
        return store
    }
}
@frozen @propertyWrapper public struct Environment<Value>: DynamicProperty {  // LAYOUT: guess
    @frozen @usableFromInline enum Content { case keyPath(KeyPath<EnvironmentValues, Value>), value(Value) }
    @usableFromInline var content: Content
    @inlinable public init(_ keyPath: KeyPath<EnvironmentValues, Value>) { content = .keyPath(keyPath) }
    /// Inlined into apps, as the imports of real ones show: so the value has to be in the property itself when `body` runs.
    @inlinable public var wrappedValue: Value {
        switch content {
        case .value(let value): return value
        case .keyPath(let keyPath): return EnvironmentValues()[keyPath: keyPath]
        }
    }
}
@propertyWrapper @dynamicMemberLookup public struct Bindable<Value> { public var wrappedValue: Value; public var projectedValue: Bindable<Value> { self } }
@frozen @propertyWrapper public struct FocusState<Value: Hashable>: DynamicProperty {  // LAYOUT: guess
    @frozen @propertyWrapper public struct Binding {  // LAYOUT: guess
        @usableFromInline var _binding: SwiftUI.Binding<Value>
        public var wrappedValue: Value { get { _binding.wrappedValue } nonmutating set { _binding.wrappedValue = newValue } }
        public var projectedValue: FocusState<Value>.Binding { self }
    }
    @usableFromInline var _value: Value
    @usableFromInline var _location: AnyLocation<Value>?
    public var wrappedValue: Value { get { _value } nonmutating set { _apxGap("FocusState.wrappedValue =") } }
    public var projectedValue: FocusState<Value>.Binding { _apxGap("FocusState.projectedValue"); return FocusState<Value>.Binding(_binding: .constant(_value)) }
    public init() where Value == Bool { _value = false }
    public init<T: Hashable>() where Value == T? { _value = nil }
}
@frozen @propertyWrapper public struct AccessibilityFocusState<Value: Hashable>: DynamicProperty {  // LAYOUT: guess
    @frozen @propertyWrapper public struct Binding {  // LAYOUT: guess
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
@frozen @propertyWrapper public struct GestureState<Value>: DynamicProperty {  // LAYOUT: guess
    @usableFromInline var _state: State<Value>
    @usableFromInline var _reset: (Value, inout Transaction) -> Void
    public var wrappedValue: Value { _state.wrappedValue }
    public var projectedValue: GestureState<Value> { self }
    public init(wrappedValue: Value) { _state = State(wrappedValue: wrappedValue); _reset = { _, _ in } }
}
@propertyWrapper public struct FocusedValue<Value>: DynamicProperty {
    public enum Content { case keyPath(KeyPath<FocusedValues, Value?>), value(Value?) }
    var content: Content
    public init(_ keyPath: KeyPath<FocusedValues, Value?>) { content = .keyPath(keyPath) }
    public var wrappedValue: Value? { if case .value(let v) = content { return v }; _apxGap("FocusedValue.wrappedValue"); return nil }
}
@propertyWrapper public struct FocusedBinding<Value>: DynamicProperty {
    var content: FocusedValue<Binding<Value>>
    public init(_ keyPath: KeyPath<FocusedValues, Binding<Value>?>) { content = FocusedValue(keyPath) }
    public var wrappedValue: Value? { get { content.wrappedValue?.wrappedValue } nonmutating set { if let v = newValue { content.wrappedValue?.wrappedValue = v } } }
    public var projectedValue: Binding<Value?> { Binding(get: { self.wrappedValue }, set: { self.wrappedValue = $0 }) }
}
public struct FocusedValues { var values: [ObjectIdentifier: Any] = [:] }
@frozen @propertyWrapper public struct Namespace: DynamicProperty {  // LAYOUT: guess
    @frozen public struct ID: Hashable { @usableFromInline var id: Int }
    @usableFromInline var id: Int
    @inlinable public init() { id = 0 }
    public var wrappedValue: Namespace.ID { _apxGap("Namespace.wrappedValue"); return ID(id: id) }
}
@propertyWrapper public struct ScaledMetric<Value: BinaryFloatingPoint>: DynamicProperty {
    var value: Value, style: Font.TextStyle?
    public init(wrappedValue: Value) { value = wrappedValue }
    public init(wrappedValue: Value, relativeTo textStyle: Font.TextStyle) { value = wrappedValue; style = textStyle }
    public var wrappedValue: Value { value }  // the size of text that a user has set is always `large` here
}
@frozen public struct Transaction { @usableFromInline var _apx: _ApxTransaction?; @inlinable public init() { _apx = nil } }  // LAYOUT: guess
@usableFromInline final class _ApxTransaction { var animation: Animation?, disablesAnimations = false, isContinuous = false; init() {} }
@propertyWrapper public struct UIApplicationDelegateAdaptor<DelegateType: NSObject & UIApplicationDelegate>: DynamicProperty {
    public init(_ delegateType: DelegateType.Type = DelegateType.self) { _apxGap("UIApplicationDelegateAdaptor") }
    public var wrappedValue: DelegateType {
        guard let d = UIApplication.shared.delegate as? DelegateType else { _apxStop("UIApplicationDelegateAdaptor.wrappedValue") }
        return d
    }
}

// MARK: Data (8)

@frozen @propertyWrapper public struct AppStorage<Value>: DynamicProperty {  // LAYOUT: guess
    @usableFromInline var _apx: _ApxStored<Value>
    public var wrappedValue: Value { get { _apxGap("AppStorage.wrappedValue"); return _apx.now } nonmutating set { _apxGap("AppStorage.wrappedValue ="); _apx.now = newValue } }
    public var projectedValue: Binding<Value> { Binding(get: { self.wrappedValue }, set: { self.wrappedValue = $0 }) }
}
@frozen @propertyWrapper public struct SceneStorage<Value>: DynamicProperty {  // LAYOUT: guess
    @usableFromInline var _apx: _ApxStored<Value>
    public var wrappedValue: Value { get { _apxGap("SceneStorage.wrappedValue"); return _apx.now } nonmutating set { _apxGap("SceneStorage.wrappedValue ="); _apx.now = newValue } }
    public var projectedValue: Binding<Value> { Binding(get: { self.wrappedValue }, set: { self.wrappedValue = $0 }) }
}
@usableFromInline final class _ApxStored<Value> { let key: String, first: Value, store: UserDefaults?; var now: Value; init(_ key: String, _ first: Value, _ store: UserDefaults? = nil) { self.key = key; self.first = first; self.store = store; now = first } }
extension AppStorage {
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Bool { _apx = _ApxStored(key, wrappedValue, store) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Int { _apx = _ApxStored(key, wrappedValue, store) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Double { _apx = _ApxStored(key, wrappedValue, store) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == String { _apx = _ApxStored(key, wrappedValue, store) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == URL { _apx = _ApxStored(key, wrappedValue, store) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value == Data { _apx = _ApxStored(key, wrappedValue, store) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value: RawRepresentable, Value.RawValue == Int { _apx = _ApxStored(key, wrappedValue, store) }
    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) where Value: RawRepresentable, Value.RawValue == String { _apx = _ApxStored(key, wrappedValue, store) }
}
extension SceneStorage {
    public init(wrappedValue: Value, _ key: String) where Value == Bool { _apx = _ApxStored(key, wrappedValue) }
    public init(wrappedValue: Value, _ key: String) where Value == Int { _apx = _ApxStored(key, wrappedValue) }
    public init(wrappedValue: Value, _ key: String) where Value == Double { _apx = _ApxStored(key, wrappedValue) }
    public init(wrappedValue: Value, _ key: String) where Value == String { _apx = _ApxStored(key, wrappedValue) }
}
@propertyWrapper public struct FetchRequest<Result: NSFetchRequestResult>: DynamicProperty {
    var request: NSFetchRequest<Result>?, animation: Animation?
    public init(fetchRequest: NSFetchRequest<Result>, animation: Animation? = nil) { request = fetchRequest; self.animation = animation }
    public var wrappedValue: FetchedResults<Result> { _apxGap("FetchRequest.wrappedValue"); return FetchedResults() }
    public var projectedValue: Binding<Configuration> { _apxStop("FetchRequest.projectedValue") }
    public struct Configuration { public var nsSortDescriptors: [NSSortDescriptor]; public var nsPredicate: NSPredicate? }
}
public struct FetchedResults<Result: NSFetchRequestResult>: RandomAccessCollection {
    var results: [Result] = []
    public var startIndex: Int { 0 }
    public var endIndex: Int { results.count }
    public subscript(position: Int) -> Result { results[position] }
}
@propertyWrapper public struct SectionedFetchRequest<SectionIdentifier: Hashable, Result: NSFetchRequestResult>: DynamicProperty {
    public init(fetchRequest: NSFetchRequest<Result>, sectionIdentifier: KeyPath<Result, SectionIdentifier>, animation: Animation? = nil) {}
    public var wrappedValue: SectionedFetchResults<SectionIdentifier, Result> { _apxGap("SectionedFetchRequest.wrappedValue"); return SectionedFetchResults() }
}
public struct SectionedFetchResults<SectionIdentifier: Hashable, Result: NSFetchRequestResult> {}

// MARK: Modifiers

@frozen public struct _EnvironmentKeyWritingModifier<Value>: ViewModifier {  // LAYOUT: guess
    public typealias Body = Never
    public var keyPath: WritableKeyPath<EnvironmentValues, Value>
    public var value: Value
    @inlinable public init(keyPath: WritableKeyPath<EnvironmentValues, Value>, value: Value) { self.keyPath = keyPath; self.value = value }
}
@frozen public struct _EnvironmentKeyTransformModifier<Value>: ViewModifier {  // LAYOUT: guess
    public typealias Body = Never
    public var keyPath: WritableKeyPath<EnvironmentValues, Value>
    public var transform: (inout Value) -> Void
    @inlinable public init(keyPath: WritableKeyPath<EnvironmentValues, Value>, transform: @escaping (inout Value) -> Void) { self.keyPath = keyPath; self.transform = transform }
}
@frozen public struct _PreferenceWritingModifier<Key: PreferenceKey>: ViewModifier { public typealias Body = Never; public var value: Key.Value; @inlinable public init(key: Key.Type = Key.self, value: Key.Value) { self.value = value } }  // LAYOUT: guess
@frozen public struct _PreferenceTransformModifier<Key: PreferenceKey>: ViewModifier { public typealias Body = Never; public var transform: (inout Key.Value) -> Void; @inlinable public init(key: Key.Type = Key.self, transform: @escaping (inout Key.Value) -> Void) { self.transform = transform } }  // LAYOUT: guess
@frozen public struct _PreferenceActionModifier<Key: PreferenceKey>: ViewModifier where Key.Value: Equatable { public typealias Body = Never; public var action: (Key.Value) -> Void; @inlinable public init(action: @escaping (Key.Value) -> Void) { self.action = action } }  // LAYOUT: guess
@frozen public struct _AnchorWritingModifier<AnchorValue, Key: PreferenceKey>: ViewModifier { public typealias Body = Never; public var anchor: Anchor<AnchorValue>.Source; public var transform: (Anchor<AnchorValue>) -> Key.Value; @inlinable public init(anchor: Anchor<AnchorValue>.Source, transform: @escaping (Anchor<AnchorValue>) -> Key.Value) { self.anchor = anchor; self.transform = transform } }  // LAYOUT: guess
public struct _OverlayPreferenceModifier {}
@frozen public struct _TraitWritingModifier<Trait: _ViewTraitKey>: ViewModifier { public typealias Body = Never; public let value: Trait.Value; @inlinable public init(value: Trait.Value) { self.value = value } }  // LAYOUT: guess
@frozen public struct _TagTraitWritingModifier<Tag: Hashable>: ViewModifier { public typealias Body = Never; public let value: Tag; public let includeOptional: Bool; @inlinable public init(value: Tag, includeOptional: Bool) { self.value = value; self.includeOptional = includeOptional } }  // LAYOUT: guess
@frozen public struct _AlignmentWritingModifier: ViewModifier { public typealias Body = Never; @usableFromInline let key: Int; @usableFromInline let computeValue: (ViewDimensions) -> CGFloat }  // LAYOUT: guess
@frozen public struct _AppearanceActionModifier: ViewModifier { public typealias Body = Never; public var appear: (() -> Void)?; public var disappear: (() -> Void)?; @inlinable public init(appear: (() -> Void)? = nil, disappear: (() -> Void)? = nil) { self.appear = appear; self.disappear = disappear } }  // LAYOUT: guess
@frozen public struct _ValueActionModifier<Value: Equatable>: ViewModifier { public typealias Body = Never; public var value: Value; public var action: (Value) -> Void; @inlinable public init(value: Value, action: @escaping (Value) -> Void) { self.value = value; self.action = action } }  // LAYOUT: guess
public struct _TaskModifier: ViewModifier { public typealias Body = Never; var priority: TaskPriority, action: @Sendable () async -> Void }
public struct _TaskModifier2: ViewModifier { public typealias Body = Never; var name: String?, priority: TaskPriority, action: () async -> Void }
public struct _TaskValueModifier<Value: Equatable>: ViewModifier { public typealias Body = Never; var value: Value, priority: TaskPriority, action: @Sendable () async -> Void }
public struct _TaskValueModifier2<Value: Equatable>: ViewModifier { public typealias Body = Never; var value: Value, name: String?, priority: TaskPriority, action: () async -> Void }
public struct _GeometryActionModifier<Value: Equatable>: ViewModifier { public typealias Body = Never; public var value: (GeometryProxy) -> Value; public var action: (Value) -> Void }
@frozen public struct _CoordinateSpaceModifier<Name: Hashable>: ViewModifier { public typealias Body = Never; public var name: Name; @inlinable public init(name: Name) { self.name = name } }  // LAYOUT: guess

// MARK: Layout (2)

@frozen public struct _PaddingLayout: ViewModifier { public typealias Body = Never; public var edges: Edge.Set; public var insets: EdgeInsets?; @inlinable public init(edges: Edge.Set = .all, insets: EdgeInsets?) { self.edges = edges; self.insets = insets } }  // LAYOUT: guess
@frozen public struct _FrameLayout: ViewModifier { public typealias Body = Never; @usableFromInline let width: CGFloat?; @usableFromInline let height: CGFloat?; @usableFromInline let alignment: Alignment }  // LAYOUT: guess
@frozen public struct _FlexFrameLayout: ViewModifier { public typealias Body = Never; @usableFromInline let minWidth: CGFloat?; @usableFromInline let idealWidth: CGFloat?; @usableFromInline let maxWidth: CGFloat?; @usableFromInline let minHeight: CGFloat?; @usableFromInline let idealHeight: CGFloat?; @usableFromInline let maxHeight: CGFloat?; @usableFromInline let alignment: Alignment }  // LAYOUT: guess
@frozen public struct _FixedSizeLayout: ViewModifier { public typealias Body = Never; @usableFromInline var horizontal: Bool; @usableFromInline var vertical: Bool; @inlinable public init(horizontal: Bool = true, vertical: Bool = true) { self.horizontal = horizontal; self.vertical = vertical } }  // LAYOUT: guess
@frozen public struct _AspectRatioLayout: ViewModifier { public typealias Body = Never; public var aspectRatio: CGFloat?; public var contentMode: ContentMode; @inlinable public init(aspectRatio: CGFloat?, contentMode: ContentMode) { self.aspectRatio = aspectRatio; self.contentMode = contentMode } }  // LAYOUT: guess
@frozen public struct _PositionLayout: ViewModifier { public typealias Body = Never; public var position: CGPoint; @inlinable public init(position: CGPoint) { self.position = position } }  // LAYOUT: guess
@frozen public struct _OffsetEffect: ViewModifier { public typealias Body = Never; public var offset: CGSize; @inlinable public init(offset: CGSize) { self.offset = offset } }  // LAYOUT: guess
@frozen public struct _SafeAreaRegionsIgnoringLayout: ViewModifier { public typealias Body = Never; public var regions: SafeAreaRegions; public var edges: Edge.Set; @inlinable public init(regions: SafeAreaRegions, edges: Edge.Set) { self.regions = regions; self.edges = edges } }  // LAYOUT: guess
@frozen public struct _SafeAreaIgnoringLayout: ViewModifier { public typealias Body = Never; public var edges: Edge.Set; @inlinable public init(edges: Edge.Set = .all) { self.edges = edges } }  // LAYOUT: guess
@frozen public struct _GridAlignmentModifier: ViewModifier { public typealias Body = Never; @usableFromInline var alignment: HorizontalAlignment }  // LAYOUT: guess
public struct _InsetViewModifier<Inset: View>: ViewModifier { public typealias Body = Never; var content: Inset, edge: Edge, alignment: Alignment, spacing: CGFloat? }
public struct SafeAreaPaddingModifier: ViewModifier { public typealias Body = Never; var edges: Edge.Set, insets: EdgeInsets? }
@frozen public struct VStack<Content: View>: View { public typealias Body = Never; @usableFromInline var _tree: _VariadicView.Tree<_VStackLayout, Content> }  // LAYOUT: guess
@frozen public struct HStack<Content: View>: View { public typealias Body = Never; @usableFromInline var _tree: _VariadicView.Tree<_HStackLayout, Content> }  // LAYOUT: guess
@frozen public struct ZStack<Content: View>: View { public typealias Body = Never; @usableFromInline var _tree: _VariadicView.Tree<_ZStackLayout, Content> }  // LAYOUT: guess
@frozen public struct _VStackLayout: _VariadicView_ViewRoot { public typealias Body = Never; public var alignment: HorizontalAlignment; public var spacing: CGFloat?; @inlinable public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) { self.alignment = alignment; self.spacing = spacing } }  // LAYOUT: guess
@frozen public struct _HStackLayout: _VariadicView_ViewRoot { public typealias Body = Never; public var alignment: VerticalAlignment; public var spacing: CGFloat?; @inlinable public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) { self.alignment = alignment; self.spacing = spacing } }  // LAYOUT: guess
@frozen public struct _ZStackLayout: _VariadicView_ViewRoot { public typealias Body = Never; public var alignment: Alignment; @inlinable public init(alignment: Alignment = .center) { self.alignment = alignment } }  // LAYOUT: guess
@frozen public struct _LayoutRoot<L: Layout>: _VariadicView_ViewRoot { public typealias Body = Never; @usableFromInline var layout: L; @inlinable init(_ layout: L) { self.layout = layout } }  // LAYOUT: guess
public struct _SizeFittingRoot: _VariadicView_ViewRoot { public typealias Body = Never; var axes: Axis.Set = [] }
@frozen public struct VStackLayout { public var alignment: HorizontalAlignment; public var spacing: CGFloat?; @inlinable public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) { self.alignment = alignment; self.spacing = spacing } }  // LAYOUT: guess
@frozen public struct HStackLayout { public var alignment: VerticalAlignment; public var spacing: CGFloat?; @inlinable public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) { self.alignment = alignment; self.spacing = spacing } }  // LAYOUT: guess
@frozen public struct ZStackLayout { public var alignment: Alignment; @inlinable public init(alignment: Alignment = .center) { self.alignment = alignment } }  // LAYOUT: guess
@frozen public struct GridLayout { public var alignment: Alignment; public var horizontalSpacing: CGFloat?; public var verticalSpacing: CGFloat?; @inlinable public init(alignment: Alignment = .center, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil) { self.alignment = alignment; self.horizontalSpacing = horizontalSpacing; self.verticalSpacing = verticalSpacing } }  // LAYOUT: guess
/// Until Layout/ has them.
public protocol _ApxLayoutToCome: Layout {}
extension _ApxLayoutToCome {
    public func makeCache(subviews: Subviews) {}
    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize { _apxGap("\(Self.self)"); return .zero }
    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {}
}
extension VStackLayout: _ApxLayoutToCome {}
extension HStackLayout: _ApxLayoutToCome {}
extension ZStackLayout: _ApxLayoutToCome {}
extension GridLayout: _ApxLayoutToCome {}
@frozen public struct AnyLayout: _ApxLayoutToCome { @usableFromInline final class Storage { let layout: any Layout; init(_ l: any Layout) { layout = l } }; @usableFromInline var storage: Storage }  // LAYOUT: guess
public struct Grid<Content: View>: View { public typealias Body = Never; var alignment: Alignment, horizontalSpacing: CGFloat?, verticalSpacing: CGFloat?, content: Content }
public struct GridRow<Content: View>: View { public typealias Body = Never; var alignment: VerticalAlignment?, content: Content }
public struct ViewThatFits<Content: View>: View { public typealias Body = Never; var axes: Axis.Set, content: Content }
@frozen public struct GeometryReader<Content: View>: View { public typealias Body = Never; public var content: (GeometryProxy) -> Content; @inlinable public init(@ViewBuilder content: @escaping (GeometryProxy) -> Content) { self.content = content } }  // LAYOUT: guess
public struct GeometryProxy { var _apx: _ApxGeometry }
/// Asked by a `GeometryProxy`: who makes one knows where it is.
open class _ApxGeometry { public init() {}; open var size: CGSize { .zero }; open var safeAreaInsets: EdgeInsets { EdgeInsets() }; open func frame(in space: CoordinateSpace) -> CGRect { CGRect(origin: .zero, size: size) } }
public struct LayoutProperties { public var stackOrientation: Axis?; public init() {} }
public struct ViewSpacing { public init() {}; public static let zero = ViewSpacing() }
public struct ViewDimensions { public internal(set) var width: CGFloat; public internal(set) var height: CGFloat; var guides: [String: CGFloat] = [:] }
@frozen public struct Spacer: View { public typealias Body = Never; public var minLength: CGFloat?; @inlinable public init(minLength: CGFloat? = nil) { self.minLength = minLength } }  // LAYOUT: guess
public struct Divider: View { public typealias Body = Never }
public struct ArrangementView<Primary: View, Secondary: View>: View { public typealias Body = Never; var primary: Primary, secondary: Secondary }
public struct SplitArrangementViewStyle: ArrangementViewStyle { public init() {} }
public struct ReservedRegion {
    public struct Kind: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
    @frozen public struct QueryOptions: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue } }
}

// MARK: Geometry

@frozen public enum Edge: Int8, CaseIterable, Hashable, Sendable {
    case top, leading, bottom, trailing
    @frozen public struct Set: OptionSet, Sendable {
        public typealias Element = Edge.Set
        public let rawValue: Int8
        @inlinable public init(rawValue: Int8) { self.rawValue = rawValue }
        public static let top = Set(rawValue: 1), leading = Set(rawValue: 2), bottom = Set(rawValue: 4), trailing = Set(rawValue: 8)
        public static let all: Set = [.top, .leading, .bottom, .trailing], horizontal: Set = [.leading, .trailing], vertical: Set = [.top, .bottom]
        public init(_ e: Edge) { self.init(rawValue: 1 << e.rawValue) }
    }
}
@frozen public enum HorizontalEdge: Int8, CaseIterable, Codable, Hashable, Sendable {
    case leading, trailing
    @frozen public struct Set: OptionSet { public let rawValue: Int8; @inlinable public init(rawValue: Int8) { self.rawValue = rawValue }; public static let leading = Set(rawValue: 1), trailing = Set(rawValue: 2), all: Set = [.leading, .trailing]; public init(_ e: HorizontalEdge) { self.init(rawValue: 1 << e.rawValue) } }
}
@frozen public enum VerticalEdge: Int8, CaseIterable, Codable, Hashable, Sendable {
    case top, bottom
    @frozen public struct Set: OptionSet { public let rawValue: Int8; @inlinable public init(rawValue: Int8) { self.rawValue = rawValue }; public static let top = Set(rawValue: 1), bottom = Set(rawValue: 2), all: Set = [.top, .bottom]; public init(_ e: VerticalEdge) { self.init(rawValue: 1 << e.rawValue) } }
}
@frozen public enum Axis: Int8, CaseIterable, Hashable, Sendable {
    case horizontal, vertical
    @frozen public struct Set: OptionSet, Sendable { public let rawValue: Int8; @inlinable public init(rawValue: Int8) { self.rawValue = rawValue }; public static let horizontal = Set(rawValue: 1), vertical = Set(rawValue: 2) }
}
@frozen public struct EdgeInsets: Equatable, Sendable {  // LAYOUT: guess
    public var top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat
    @inlinable public init(top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) { self.top = top; self.leading = leading; self.bottom = bottom; self.trailing = trailing }
    @inlinable public init() { self.init(top: 0, leading: 0, bottom: 0, trailing: 0) }
    @usableFromInline init(_all: CGFloat) { self.init(top: _all, leading: _all, bottom: _all, trailing: _all) }
}
@frozen public struct UnitPoint: Hashable, Sendable {  // LAYOUT: guess
    public var x: CGFloat, y: CGFloat
    @inlinable public init(x: CGFloat, y: CGFloat) { self.x = x; self.y = y }
    @inlinable public init() { self.init(x: 0, y: 0) }
    public static let zero = UnitPoint(), center = UnitPoint(x: 0.5, y: 0.5), leading = UnitPoint(x: 0, y: 0.5), trailing = UnitPoint(x: 1, y: 0.5), top = UnitPoint(x: 0.5, y: 0), bottom = UnitPoint(x: 0.5, y: 1)
    public static let topLeading = UnitPoint(x: 0, y: 0), topTrailing = UnitPoint(x: 1, y: 0), bottomLeading = UnitPoint(x: 0, y: 1), bottomTrailing = UnitPoint(x: 1, y: 1)
}
@frozen public struct Angle: Hashable, Comparable, Animatable, Sendable {  // LAYOUT: guess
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
@frozen public struct HorizontalAlignment: Hashable {  // LAYOUT: guess
    @usableFromInline let key: Int
    init(key: Int) { self.key = key }
    public init(_ id: AlignmentID.Type) { key = unsafeBitCast(ObjectIdentifier(id), to: Int.self) }
    public static let leading = HorizontalAlignment(key: 1), center = HorizontalAlignment(key: 2), trailing = HorizontalAlignment(key: 3), listRowSeparatorLeading = HorizontalAlignment(key: 4), listRowSeparatorTrailing = HorizontalAlignment(key: 5)
}
@frozen public struct VerticalAlignment: Hashable {  // LAYOUT: guess
    @usableFromInline let key: Int
    init(key: Int) { self.key = key }
    public init(_ id: AlignmentID.Type) { key = unsafeBitCast(ObjectIdentifier(id), to: Int.self) }
    public static let top = VerticalAlignment(key: 11), center = VerticalAlignment(key: 12), bottom = VerticalAlignment(key: 13), firstTextBaseline = VerticalAlignment(key: 14), lastTextBaseline = VerticalAlignment(key: 15)
}
@frozen public struct Alignment: Equatable {  // LAYOUT: guess
    public var horizontal: HorizontalAlignment, vertical: VerticalAlignment
    @inlinable public init(horizontal: HorizontalAlignment, vertical: VerticalAlignment) { self.horizontal = horizontal; self.vertical = vertical }
    public static let center = Alignment(horizontal: .center, vertical: .center), leading = Alignment(horizontal: .leading, vertical: .center), trailing = Alignment(horizontal: .trailing, vertical: .center)
    public static let top = Alignment(horizontal: .center, vertical: .top), bottom = Alignment(horizontal: .center, vertical: .bottom), topLeading = Alignment(horizontal: .leading, vertical: .top), topTrailing = Alignment(horizontal: .trailing, vertical: .top)
    public static let bottomLeading = Alignment(horizontal: .leading, vertical: .bottom), bottomTrailing = Alignment(horizontal: .trailing, vertical: .bottom)
    public static let centerFirstTextBaseline = Alignment(horizontal: .center, vertical: .firstTextBaseline), leadingFirstTextBaseline = Alignment(horizontal: .leading, vertical: .firstTextBaseline), trailingFirstTextBaseline = Alignment(horizontal: .trailing, vertical: .firstTextBaseline)
}
@frozen public enum TextAlignment: Hashable, CaseIterable, Sendable { case leading, center, trailing }
@frozen public enum ContentMode: Hashable, CaseIterable, Sendable { case fit, fill }
@frozen public enum Visibility: Hashable, CaseIterable, Sendable { case automatic, visible, hidden }
public enum LayoutDirection: Hashable, CaseIterable, Sendable { case leftToRight, rightToLeft }
public enum LayoutDirectionBehavior: Hashable, Sendable {
    case fixed, mirrors(in: LayoutDirection)
    public static var mirrors: LayoutDirectionBehavior { .mirrors(in: .rightToLeft) }
}
public enum UserInterfaceSizeClass: Hashable, Sendable { case compact, regular }
public enum DynamicTypeSize: Hashable, Comparable, CaseIterable, Sendable {
    case xSmall, small, medium, large, xLarge, xxLarge, xxxLarge, accessibility1, accessibility2, accessibility3, accessibility4, accessibility5
    public var isAccessibilitySize: Bool { self >= .accessibility1 }
}
public enum ColorScheme: Hashable, CaseIterable, Sendable { case light, dark }
public enum ColorSchemeContrast: Hashable, CaseIterable, Sendable { case standard, increased }
public enum LegibilityWeight: Hashable, Sendable { case regular, bold }
public enum ControlSize: Hashable, CaseIterable, Sendable { case mini, small, regular, large, extraLarge }
public enum ScenePhase: Hashable, Comparable, Sendable { case background, inactive, active }
public enum CoordinateSpace: Hashable { case global, local, named(AnyHashable) }
public struct GlobalCoordinateSpace: CoordinateSpaceProtocol { public init() {}; public var coordinateSpace: CoordinateSpace { .global } }
public struct LocalCoordinateSpace: CoordinateSpaceProtocol { public init() {}; public var coordinateSpace: CoordinateSpace { .local } }
public struct NamedCoordinateSpace: CoordinateSpaceProtocol, Equatable { var name: AnyHashable; public var coordinateSpace: CoordinateSpace { .named(name) } }
extension CoordinateSpaceProtocol where Self == NamedCoordinateSpace { public static func named(_ name: some Hashable) -> NamedCoordinateSpace { NamedCoordinateSpace(name: AnyHashable(name)) } }
@frozen public struct SafeAreaRegions: OptionSet, Sendable { public let rawValue: UInt; @inlinable public init(rawValue: UInt) { self.rawValue = rawValue }; public static let container = SafeAreaRegions(rawValue: 1), keyboard = SafeAreaRegions(rawValue: 2), all = SafeAreaRegions(rawValue: .max) }
@frozen public struct ProjectionTransform { public var m11: CGFloat = 1, m12: CGFloat = 0, m13: CGFloat = 0, m21: CGFloat = 0, m22: CGFloat = 1, m23: CGFloat = 0, m31: CGFloat = 0, m32: CGFloat = 0, m33: CGFloat = 1; @inlinable public init() {} }  // LAYOUT: guess
@frozen public struct Anchor<Value> { @frozen public struct Source { @usableFromInline var _apx: _ApxAnchor<Value> }; @usableFromInline var _apx: _ApxAnchor<Value> }  // LAYOUT: guess
open class _ApxAnchor<Value> { init() {} }
@frozen public struct EventModifiers: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let capsLock = EventModifiers(rawValue: 1), shift = EventModifiers(rawValue: 2), control = EventModifiers(rawValue: 4), option = EventModifiers(rawValue: 8), command = EventModifiers(rawValue: 16), numericPad = EventModifiers(rawValue: 32), all = EventModifiers(rawValue: 63) }

// MARK: Text and pictures (3)

@frozen public struct Text: View, Equatable {  // LAYOUT: guess
    public typealias Body = Never
    @frozen @usableFromInline enum Storage { case verbatim(String), anyText(_ApxText) }
    @usableFromInline var storage: Storage
    @usableFromInline var modifiers: [_ApxText] = []
    public init(verbatim content: String) { storage = .verbatim(content) }
    public static func == (a: Text, b: Text) -> Bool { if case .verbatim(let x) = a.storage, case .verbatim(let y) = b.storage, a.modifiers.isEmpty, b.modifiers.isEmpty { return x == y }; return false }
    public enum Case: Hashable { case uppercase, lowercase }
    public enum TruncationMode: Hashable { case head, tail, middle }
    public struct DateStyle: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
    public struct LineStyle: Hashable { public struct Pattern: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }; var pattern: Pattern?, color: Color?; public init(pattern: Pattern = .init(_apx: _ApxToken("solid")), color: Color? = nil) { self.pattern = pattern; self.color = color }; public static let single = LineStyle() }
    public struct Scale: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
}
/// What a `Text` that is not a plain string holds, and each of its modifiers.
open class _ApxText { init() {} }
@frozen public struct LocalizedStringKey: Equatable, ExpressibleByStringInterpolation {  // LAYOUT: guess
    var key: String
    var hasFormatting = false
    var arguments: [Argument] = []
    @usableFromInline struct Argument: Equatable { var value: Any; @usableFromInline static func == (a: Argument, b: Argument) -> Bool { (a.value as? AnyHashable).map { x in (b.value as? AnyHashable).map { x == $0 } ?? false } ?? false } }
    public init(_ value: String) { key = value }
    public init(stringLiteral value: String) { key = value }
    public init(stringInterpolation: StringInterpolation) { key = stringInterpolation.key; arguments = stringInterpolation.arguments; hasFormatting = true }
    public struct StringInterpolation: StringInterpolationProtocol { var key = "", arguments: [Argument] = []; public init(literalCapacity: Int, interpolationCount: Int) {} }
}
@frozen public struct Image: View, Equatable {  // LAYOUT: guess
    public typealias Body = Never
    @usableFromInline var provider: _ApxImage
    public static func == (a: Image, b: Image) -> Bool { a.provider === b.provider }
    public enum ResizingMode: Hashable { case tile, stretch }
    public enum Interpolation: Hashable { case none, low, medium, high }
    public enum Scale: Hashable { case small, medium, large }
    public enum TemplateRenderingMode: Hashable { case template, original }
    @frozen public enum Orientation: UInt8, CaseIterable, Hashable { case up, upMirrored, down, downMirrored, left, leftMirrored, right, rightMirrored }
}
open class _ApxImage { init() {} }
@frozen public struct Font: Hashable {  // LAYOUT: guess
    @usableFromInline var provider: _ApxFont
    init(_apx t: _ApxToken) { provider = _ApxFont(t) }
    public static func == (a: Font, b: Font) -> Bool { a.provider === b.provider || a.provider.token == b.provider.token }
    public func hash(into h: inout Hasher) { h.combine(provider.token) }
    public enum TextStyle: Hashable, CaseIterable, Sendable { case largeTitle, title, title2, title3, headline, subheadline, body, callout, footnote, caption, caption2 }
    public enum Design: Hashable, Sendable { case `default`, serif, rounded, monospaced }
    @frozen public struct Weight: Hashable, Sendable { @usableFromInline var value: Double; init(_ v: Double) { value = v }; public static let ultraLight = Weight(-0.8), thin = Weight(-0.6), light = Weight(-0.4), regular = Weight(0), medium = Weight(0.23), semibold = Weight(0.3), bold = Weight(0.4), heavy = Weight(0.56), black = Weight(0.62) }  // LAYOUT: guess
    public enum Leading: Hashable, Sendable { case standard, tight, loose }
    public struct Width: Hashable, Sendable { public var value: CGFloat; public init(_ value: CGFloat) { self.value = value }; public static let compressed = Width(-0.2), condensed = Width(-0.1), standard = Width(0), expanded = Width(0.2) }
}
/// What a font was asked for: `Font.title.weight(.bold)` is "weight" of (.bold, title's).
@usableFromInline final class _ApxFont { let token: _ApxToken; init(_ t: _ApxToken) { token = t } }
public struct SymbolRenderingMode: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct SymbolColorRenderingMode: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct SymbolVariants: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct ContentTransition: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
@frozen public struct AsyncImage<Content: View>: View { public typealias Body = Never; @usableFromInline var _apx: _ApxAsyncImage<Content> }  // LAYOUT: guess
@usableFromInline final class _ApxAsyncImage<Content> { let url: URL?, scale: CGFloat, content: (AsyncImagePhase) -> Content; init(_ u: URL?, _ s: CGFloat, _ c: @escaping (AsyncImagePhase) -> Content) { url = u; scale = s; content = c } }
@frozen public enum AsyncImagePhase { case empty, success(Image), failure(Error); public var error: Error? { if case .failure(let e) = self { return e }; return nil } }  // LAYOUT: guess

// MARK: Colors, styles, shapes (3)

@frozen public struct Color: View, Hashable, ShapeStyle {  // LAYOUT: guess
    public typealias Body = Never
    @usableFromInline var provider: _ApxColor
    init(_apx t: _ApxToken) { provider = _ApxColor(t) }
    public static func == (a: Color, b: Color) -> Bool { a.provider === b.provider || a.provider.token == b.provider.token }
    public func hash(into h: inout Hasher) { h.combine(provider.token) }
    public enum RGBColorSpace: Hashable, Sendable { case sRGB, sRGBLinear, displayP3 }
    @frozen public struct Resolved: Hashable { public var linearRed: Float, linearGreen: Float, linearBlue: Float, opacity: Float; public init(colorSpace: RGBColorSpace = .sRGBLinear, red: Float, green: Float, blue: Float, opacity: Float = 1) { linearRed = red; linearGreen = green; linearBlue = blue; self.opacity = opacity } }  // LAYOUT: guess
}
extension Color.Resolved: ShapeStyle { public typealias Resolved = Never }
/// What a color was asked for. A Swift object, as apps copy a `Color` with swift_retain; Draw/ makes the `UIColor` from it.
@usableFromInline final class _ApxColor { let token: _ApxToken; init(_ t: _ApxToken) { token = t } }
@frozen public struct Gradient: Hashable {  // LAYOUT: guess
    @frozen public struct Stop: Hashable { public var color: Color; public var location: CGFloat; @inlinable public init(color: Color, location: CGFloat) { self.color = color; self.location = location } }  // LAYOUT: guess
    public var stops: [Stop]
    @inlinable public init(stops: [Stop]) { self.stops = stops }
    public init(colors: [Color]) { stops = colors.enumerated().map { Stop(color: $1, location: colors.count < 2 ? 0 : CGFloat(Double($0) / Double(colors.count - 1))) } }
    public struct ColorSpace: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
}
@frozen public struct LinearGradient: ShapeStyle, View { public typealias Body = _ShapeView<Rectangle, LinearGradient>; var gradient: Gradient; var startPoint: UnitPoint; var endPoint: UnitPoint; public init(gradient: Gradient, startPoint: UnitPoint, endPoint: UnitPoint) { self.gradient = gradient; self.startPoint = startPoint; self.endPoint = endPoint } }  // LAYOUT: guess
@frozen public struct RadialGradient: ShapeStyle, View { public typealias Body = _ShapeView<Rectangle, RadialGradient>; var gradient: Gradient; var center: UnitPoint; var startRadius: CGFloat; var endRadius: CGFloat; public init(gradient: Gradient, center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) { self.gradient = gradient; self.center = center; self.startRadius = startRadius; self.endRadius = endRadius } }  // LAYOUT: guess
@frozen public struct AngularGradient: ShapeStyle, View { public typealias Body = _ShapeView<Rectangle, AngularGradient>; var gradient: Gradient; var center: UnitPoint; var startAngle: Angle; var endAngle: Angle; public init(gradient: Gradient, center: UnitPoint, startAngle: Angle = .zero, endAngle: Angle = .zero) { self.gradient = gradient; self.center = center; self.startAngle = startAngle; self.endAngle = endAngle } }  // LAYOUT: guess
@frozen public struct EllipticalGradient: ShapeStyle, View { public typealias Body = _ShapeView<Rectangle, EllipticalGradient>; var gradient: Gradient; var center: UnitPoint; var startRadiusFraction: CGFloat; var endRadiusFraction: CGFloat; public init(gradient: Gradient, center: UnitPoint = .center, startRadiusFraction: CGFloat = 0, endRadiusFraction: CGFloat = 0.5) { self.gradient = gradient; self.center = center; self.startRadiusFraction = startRadiusFraction; self.endRadiusFraction = endRadiusFraction } }  // LAYOUT: guess
@frozen public struct AnyGradient: ShapeStyle, Hashable { var gradient: Gradient; public init(_ gradient: Gradient) { self.gradient = gradient } }  // LAYOUT: guess
@frozen public struct AnyShapeStyle: ShapeStyle { @usableFromInline final class Storage { let style: any ShapeStyle; init(_ s: any ShapeStyle) { style = s } }; @usableFromInline var storage: Storage; public init<S: ShapeStyle>(_ style: S) { storage = Storage(style) } }  // LAYOUT: guess
@frozen public struct HierarchicalShapeStyle: ShapeStyle { @usableFromInline var id: UInt32; init(id: UInt32) { self.id = id }; public static let primary = HierarchicalShapeStyle(id: 0), secondary = HierarchicalShapeStyle(id: 1), tertiary = HierarchicalShapeStyle(id: 2), quaternary = HierarchicalShapeStyle(id: 3), quinary = HierarchicalShapeStyle(id: 4) }  // LAYOUT: guess
@frozen public struct ForegroundStyle: ShapeStyle { @inlinable public init() {} }
@frozen public struct BackgroundStyle: ShapeStyle { @inlinable public init() {} }
public struct TintShapeStyle: ShapeStyle { public init() {} }
public struct SelectionShapeStyle: ShapeStyle { public init() {} }
public struct SeparatorShapeStyle: ShapeStyle { public init() {} }
public struct Material: ShapeStyle, _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
@frozen public struct _OpacityShapeStyle<Style: ShapeStyle>: ShapeStyle { public var style: Style; public var opacity: Float; @inlinable public init(style: Style, opacity: Float) { self.style = style; self.opacity = opacity } }  // LAYOUT: guess
@frozen public struct ImagePaint: ShapeStyle { public var image: Image; public var sourceRect: CGRect; public var scale: CGFloat; public init(image: Image, sourceRect: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1), scale: CGFloat = 1) { self.image = image; self.sourceRect = sourceRect; self.scale = scale } }  // LAYOUT: guess
@frozen public struct Path: Equatable, LosslessStringConvertible, Shape {  // LAYOUT: guess
    @usableFromInline var _apx: _ApxPath
    public init() { _apx = _ApxPath(CGMutablePath()) }
    public init(_ path: CGPath) { _apx = _ApxPath(path.mutableCopy()!) }
    public init(_ path: CGMutablePath) { _apx = _ApxPath(path.mutableCopy()!) }
    public init(_ callback: (inout Path) -> Void) { self.init(); callback(&self) }
    public init?(_ string: String) { _apxGap("Path(String)"); return nil }
    public var cgPath: CGPath { _apx.path }
    public var description: String { "Path" }
    public func path(in rect: CGRect) -> Path { self }
    public static func == (a: Path, b: Path) -> Bool { a._apx === b._apx || a._apx.path == b._apx.path }
    @frozen public enum Element: Equatable { case move(to: CGPoint), line(to: CGPoint), quadCurve(to: CGPoint, control: CGPoint), curve(to: CGPoint, control1: CGPoint, control2: CGPoint), closeSubpath }
    /// Before a change: a path that another value has too is copied.
    mutating func _apxOwn() -> CGMutablePath { if !isKnownUniquelyReferenced(&_apx) { _apx = _ApxPath(_apx.path.mutableCopy()!) }; return _apx.path }
}
@usableFromInline final class _ApxPath { let path: CGMutablePath; init(_ p: CGMutablePath) { path = p } }
public enum RoundedCornerStyle: Hashable { case circular, continuous }
@frozen public enum ShapeRole: Hashable { case fill, stroke, separator }
@frozen public struct Circle: InsettableShape { @inlinable public init() {}; @frozen public struct _Inset: InsettableShape { @usableFromInline var amount: CGFloat } }  // LAYOUT: guess
@frozen public struct Ellipse: InsettableShape { @inlinable public init() {}; @frozen public struct _Inset: InsettableShape { @usableFromInline var amount: CGFloat } }  // LAYOUT: guess
@frozen public struct Rectangle: InsettableShape { @inlinable public init() {}; @frozen public struct _Inset: InsettableShape { @usableFromInline var amount: CGFloat } }  // LAYOUT: guess
public struct Capsule: InsettableShape { public var style: RoundedCornerStyle; public init(style: RoundedCornerStyle = .continuous) { self.style = style }; @frozen public struct _Inset: InsettableShape { @usableFromInline var amount: CGFloat } }  // LAYOUT: guess
public struct RoundedRectangle: InsettableShape { public var cornerSize: CGSize; public var style: RoundedCornerStyle; public init(cornerSize: CGSize, style: RoundedCornerStyle = .continuous) { self.cornerSize = cornerSize; self.style = style }; public init(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) { self.init(cornerSize: CGSize(width: cornerRadius, height: cornerRadius), style: style) }
    public struct _Inset: InsettableShape { var base: RoundedRectangle, amount: CGFloat } }
@frozen public struct RectangleCornerRadii: Equatable { public var topLeading: CGFloat, bottomLeading: CGFloat, bottomTrailing: CGFloat, topTrailing: CGFloat; @inlinable public init(topLeading: CGFloat = 0, bottomLeading: CGFloat = 0, bottomTrailing: CGFloat = 0, topTrailing: CGFloat = 0) { self.topLeading = topLeading; self.bottomLeading = bottomLeading; self.bottomTrailing = bottomTrailing; self.topTrailing = topTrailing }
    public init(topLeft: CGFloat, topRight: CGFloat, bottomRight: CGFloat, bottomLeft: CGFloat) { self.init(topLeading: topLeft, bottomLeading: bottomLeft, bottomTrailing: bottomRight, topTrailing: topRight) } }  // LAYOUT: guess
public struct UnevenRoundedRectangle: InsettableShape { public var cornerRadii: RectangleCornerRadii; public var style: RoundedCornerStyle; public init(cornerRadii: RectangleCornerRadii, style: RoundedCornerStyle = .continuous) { self.cornerRadii = cornerRadii; self.style = style }; public init(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0, topTrailingRadius: CGFloat = 0, style: RoundedCornerStyle = .continuous) { self.init(cornerRadii: RectangleCornerRadii(topLeading: topLeadingRadius, bottomLeading: bottomLeadingRadius, bottomTrailing: bottomTrailingRadius, topTrailing: topTrailingRadius), style: style) }
    public struct _Inset: InsettableShape { var base: UnevenRoundedRectangle, amount: CGFloat } }
@frozen public struct ContainerRelativeShape: InsettableShape { @inlinable public init() {}; @frozen public struct _Inset: InsettableShape { @usableFromInline var amount: CGFloat } }  // LAYOUT: guess
public struct DefaultGlassEffectShape: Shape { public init() {} }
public struct AnyShape: Shape { var shape: any Shape; public init<S: Shape>(_ shape: S) { self.shape = shape } }
/// Until Draw/ has their outlines.
extension Shape { public func path(in rect: CGRect) -> Path { _apxGap("the outline of \(Self.self)"); return Path() } }
extension InsettableShape where InsetShape == Self { public func inset(by amount: CGFloat) -> Self { _apxGap("\(Self.self).inset(by:)"); return self } }
extension Circle { @inlinable public func inset(by amount: CGFloat) -> Circle._Inset { _Inset(amount: amount) } }
extension Ellipse { @inlinable public func inset(by amount: CGFloat) -> Ellipse._Inset { _Inset(amount: amount) } }
extension Rectangle { @inlinable public func inset(by amount: CGFloat) -> Rectangle._Inset { _Inset(amount: amount) } }
extension Capsule { public func inset(by amount: CGFloat) -> Capsule._Inset { _Inset(amount: amount) } }
extension ContainerRelativeShape { @inlinable public func inset(by amount: CGFloat) -> ContainerRelativeShape._Inset { _Inset(amount: amount) } }
extension RoundedRectangle { public func inset(by amount: CGFloat) -> RoundedRectangle._Inset { _Inset(base: self, amount: amount) } }
extension UnevenRoundedRectangle { public func inset(by amount: CGFloat) -> UnevenRoundedRectangle._Inset { _Inset(base: self, amount: amount) } }
@frozen public struct OffsetShape<Content: Shape>: Shape { public var shape: Content; public var offset: CGSize; @inlinable public init(shape: Content, offset: CGSize) { self.shape = shape; self.offset = offset } }  // LAYOUT: guess
@frozen public struct RotatedShape<Content: Shape>: Shape { public var shape: Content; public var angle: Angle; public var anchor: UnitPoint; @inlinable public init(shape: Content, angle: Angle, anchor: UnitPoint = .center) { self.shape = shape; self.angle = angle; self.anchor = anchor } }  // LAYOUT: guess
@frozen public struct ScaledShape<Content: Shape>: Shape { public var shape: Content; public var scale: CGSize; public var anchor: UnitPoint; @inlinable public init(shape: Content, scale: CGSize, anchor: UnitPoint = .center) { self.shape = shape; self.scale = scale; self.anchor = anchor } }  // LAYOUT: guess
@frozen public struct TransformedShape<Content: Shape>: Shape { public var shape: Content; public var transform: CGAffineTransform; @inlinable public init(shape: Content, transform: CGAffineTransform) { self.shape = shape; self.transform = transform } }  // LAYOUT: guess
@frozen public struct _TrimmedShape<S: Shape>: Shape { public var shape: S; public var startFraction: CGFloat; public var endFraction: CGFloat; @inlinable public init(shape: S, startFraction: CGFloat = 0, endFraction: CGFloat = 1) { self.shape = shape; self.startFraction = startFraction; self.endFraction = endFraction } }  // LAYOUT: guess
@frozen public struct _StrokedShape<S: Shape>: Shape { public var shape: S; public var style: StrokeStyle; @inlinable public init(shape: S, style: StrokeStyle) { self.shape = shape; self.style = style } }  // LAYOUT: guess
@frozen public struct _SizedShape<S: Shape>: Shape { public var shape: S; public var size: CGSize; @inlinable public init(shape: S, size: CGSize) { self.shape = shape; self.size = size } }  // LAYOUT: guess
@frozen public struct _ShapeView<Content: Shape, Style: ShapeStyle>: View { public typealias Body = Never; public var shape: Content; public var style: Style; public var fillStyle: FillStyle; @inlinable public init(shape: Content, style: Style, fillStyle: FillStyle = FillStyle()) { self.shape = shape; self.style = style; self.fillStyle = fillStyle } }  // LAYOUT: guess
public protocol ShapeView<Content>: View { associatedtype Content: Shape; var shape: Content { get } }
extension _ShapeView: ShapeView {}
@frozen public struct StrokeShapeView<Content: Shape, Style: ShapeStyle, Background: View>: ShapeView { public typealias Body = Never; public var shape: Content; public var style: Style; public var strokeStyle: StrokeStyle; public var isAntialiased: Bool; public var background: Background }  // LAYOUT: guess
@frozen public struct StrokeBorderShapeView<Content: InsettableShape, Style: ShapeStyle, Background: View>: ShapeView { public typealias Body = Never; public var shape: Content; public var style: Style; public var strokeStyle: StrokeStyle; public var isAntialiased: Bool; public var background: Background }  // LAYOUT: guess
@frozen public struct StrokeStyle: Equatable { public var lineWidth: CGFloat; public var lineCap: CGLineCap; public var lineJoin: CGLineJoin; public var miterLimit: CGFloat; public var dash: [CGFloat]; public var dashPhase: CGFloat; public init(lineWidth: CGFloat = 1, lineCap: CGLineCap = .butt, lineJoin: CGLineJoin = .miter, miterLimit: CGFloat = 10, dash: [CGFloat] = [], dashPhase: CGFloat = 0) { self.lineWidth = lineWidth; self.lineCap = lineCap; self.lineJoin = lineJoin; self.miterLimit = miterLimit; self.dash = dash; self.dashPhase = dashPhase } }  // LAYOUT: guess
@frozen public struct FillStyle: Equatable { public var isEOFilled: Bool; public var isAntialiased: Bool; @inlinable public init(eoFill: Bool = false, antialiased: Bool = true) { isEOFilled = eoFill; isAntialiased = antialiased } }  // LAYOUT: guess
public enum BlendMode: Hashable { case normal, multiply, screen, overlay, darken, lighten, colorDodge, colorBurn, softLight, hardLight, difference, exclusion, hue, saturation, color, luminosity, sourceAtop, destinationOver, destinationOut, plusDarker, plusLighter }
public enum ColorRenderingMode: Hashable { case nonLinear, linear, extendedLinear }
@frozen public struct Canvas<Symbols: View>: View { public typealias Body = Never; public var symbols: Symbols; public var renderer: (inout GraphicsContext, CGSize) -> Void; public var isOpaque: Bool; public var colorMode: ColorRenderingMode; public var rendersAsynchronously: Bool }  // LAYOUT: guess
@frozen public struct GraphicsContext {  // LAYOUT: guess
    @usableFromInline var _apx: _ApxGraphics
    @frozen public struct BlurOptions: OptionSet { public let rawValue: UInt32; public init(rawValue: UInt32) { self.rawValue = rawValue }; public static let opaque = BlurOptions(rawValue: 1), dithersResult = BlurOptions(rawValue: 2) }
    @frozen public struct FilterOptions: OptionSet { public let rawValue: UInt32; public init(rawValue: UInt32) { self.rawValue = rawValue }; public static let linearColor = FilterOptions(rawValue: 1) }
    @frozen public struct GradientOptions: OptionSet { public let rawValue: UInt32; public init(rawValue: UInt32) { self.rawValue = rawValue }; public static let `repeat` = GradientOptions(rawValue: 1), mirror = GradientOptions(rawValue: 2), linearColor = GradientOptions(rawValue: 4) }
    public struct Filter { var _apx: _ApxToken }
    public struct Shading { var _apx: _ApxToken }
}
open class _ApxGraphics { init() {} }
public final class ImageRenderer<Content: View>: ObservableObject { public var content: Content; public init(content: Content) { self.content = content } }
@frozen public struct _BackgroundModifier<Background: View>: ViewModifier { public typealias Body = Never; public var background: Background; public var alignment: Alignment; @inlinable public init(background: Background, alignment: Alignment = .center) { self.background = background; self.alignment = alignment } }  // LAYOUT: guess
@frozen public struct _OverlayModifier<Overlay: View>: ViewModifier { public typealias Body = Never; public var overlay: Overlay; public var alignment: Alignment; @inlinable public init(overlay: Overlay, alignment: Alignment = .center) { self.overlay = overlay; self.alignment = alignment } }  // LAYOUT: guess
@frozen public struct _BackgroundStyleModifier<Style: ShapeStyle>: ViewModifier { public typealias Body = Never; @usableFromInline var style: Style; @usableFromInline var ignoresSafeAreaEdges: Edge.Set }  // LAYOUT: guess
public struct _OverlayStyleModifier<Style: ShapeStyle>: ViewModifier { public typealias Body = Never; var style: Style, ignoresSafeAreaEdges: Edge.Set }
public struct _BackgroundShapeModifier<Style: ShapeStyle, Bounds: Shape>: ViewModifier { public typealias Body = Never; var style: Style, shape: Bounds, fillStyle: FillStyle }
@frozen public struct _InsettableBackgroundShapeModifier<Style: ShapeStyle, Bounds: InsettableShape>: ViewModifier { public typealias Body = Never; public var style: Style; public var shape: Bounds; public var fillStyle: FillStyle; @inlinable public init(style: Style, shape: Bounds, fillStyle: FillStyle) { self.style = style; self.shape = shape; self.fillStyle = fillStyle } }  // LAYOUT: guess
@frozen public struct _ClipEffect<ClipShape: Shape>: ViewModifier { public typealias Body = Never; public var shape: ClipShape; public var style: FillStyle; @inlinable public init(shape: ClipShape, style: FillStyle = FillStyle()) { self.shape = shape; self.style = style } }  // LAYOUT: guess
@frozen public struct _MaskEffect<Mask: View>: ViewModifier { public typealias Body = Never; public var mask: Mask; @inlinable public init(mask: Mask) { self.mask = mask } }  // LAYOUT: guess
@frozen public struct _MaskAlignmentEffect<Mask: View>: ViewModifier { public typealias Body = Never; public var alignment: Alignment; public var mask: Mask; @inlinable public init(alignment: Alignment, @ViewBuilder mask: () -> Mask) { self.alignment = alignment; self.mask = mask() } }  // LAYOUT: guess
@frozen public struct _ContentShapeModifier<ContentShape: Shape>: ViewModifier { public typealias Body = Never; public var shape: ContentShape; public var eoFill: Bool; @inlinable public init(shape: ContentShape, eoFill: Bool = false) { self.shape = shape; self.eoFill = eoFill } }  // LAYOUT: guess
@frozen public struct _ContentShapeKindModifier<ContentShape: Shape>: ViewModifier { public typealias Body = Never; public var kind: ContentShapeKinds; public var shape: ContentShape; public var eoFill: Bool }  // LAYOUT: guess
@frozen public struct ContentShapeKinds: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let interaction = ContentShapeKinds(rawValue: 1), dragPreview = ContentShapeKinds(rawValue: 2), contextMenuPreview = ContentShapeKinds(rawValue: 4), hoverEffect = ContentShapeKinds(rawValue: 8), accessibility = ContentShapeKinds(rawValue: 16) }
@frozen public struct _ForegroundStyleModifier<Style: ShapeStyle>: ViewModifier { public typealias Body = Never; public var style: Style; @inlinable public init(style: Style) { self.style = style } }  // LAYOUT: guess
@frozen public struct _ForegroundStyleModifier2<S1: ShapeStyle, S2: ShapeStyle>: ViewModifier { public typealias Body = Never; public var primary: S1; public var secondary: S2; @inlinable public init(primary: S1, secondary: S2) { self.primary = primary; self.secondary = secondary } }  // LAYOUT: guess
@frozen public struct _ForegroundStyleModifier3<S1: ShapeStyle, S2: ShapeStyle, S3: ShapeStyle>: ViewModifier { public typealias Body = Never; public var primary: S1; public var secondary: S2; public var tertiary: S3; @inlinable public init(primary: S1, secondary: S2, tertiary: S3) { self.primary = primary; self.secondary = secondary; self.tertiary = tertiary } }  // LAYOUT: guess
@frozen public struct _OpacityEffect: ViewModifier { public typealias Body = Never; public var opacity: Double; @inlinable public init(opacity: Double) { self.opacity = opacity } }  // LAYOUT: guess
@frozen public struct _ScaleEffect: ViewModifier { public typealias Body = Never; public var scale: CGSize; public var anchor: UnitPoint; @inlinable public init(scale: CGSize, anchor: UnitPoint = .center) { self.scale = scale; self.anchor = anchor } }  // LAYOUT: guess
@frozen public struct _RotationEffect: ViewModifier { public typealias Body = Never; public var angle: Angle; public var anchor: UnitPoint; @inlinable public init(angle: Angle, anchor: UnitPoint = .center) { self.angle = angle; self.anchor = anchor } }  // LAYOUT: guess
@frozen public struct _Rotation3DEffect: ViewModifier { public typealias Body = Never; public var angle: Angle; public var axis: (x: CGFloat, y: CGFloat, z: CGFloat); public var anchor: UnitPoint; public var anchorZ: CGFloat; public var perspective: CGFloat; @inlinable public init(angle: Angle, axis: (x: CGFloat, y: CGFloat, z: CGFloat), anchor: UnitPoint = .center, anchorZ: CGFloat = 0, perspective: CGFloat = 1) { self.angle = angle; self.axis = axis; self.anchor = anchor; self.anchorZ = anchorZ; self.perspective = perspective } }  // LAYOUT: guess
@frozen public struct _ShadowEffect: ViewModifier { public typealias Body = Never; public var color: Color; public var radius: CGFloat; public var offset: CGSize; @inlinable public init(color: Color, radius: CGFloat, offset: CGSize) { self.color = color; self.radius = radius; self.offset = offset } }  // LAYOUT: guess
@frozen public struct _BlurEffect: ViewModifier { public typealias Body = Never; public var radius: CGFloat; public var isOpaque: Bool; @inlinable public init(radius: CGFloat, isOpaque: Bool) { self.radius = radius; self.isOpaque = isOpaque } }  // LAYOUT: guess
@frozen public struct _SaturationEffect: ViewModifier { public typealias Body = Never; public var amount: Double; @inlinable public init(amount: Double) { self.amount = amount } }  // LAYOUT: guess
@frozen public struct _BlendModeEffect: ViewModifier { public typealias Body = Never; public var blendMode: BlendMode; @inlinable public init(blendMode: BlendMode) { self.blendMode = blendMode } }  // LAYOUT: guess
@frozen public struct _CompositingGroupEffect: ViewModifier { public typealias Body = Never; @inlinable public init() {} }
@frozen public struct _HiddenModifier: ViewModifier { public typealias Body = Never; @inlinable public init() {} }
@frozen public struct _AllowsHitTestingModifier: ViewModifier { public typealias Body = Never; public var allowsHitTesting: Bool; @inlinable public init(allowsHitTesting: Bool) { self.allowsHitTesting = allowsHitTesting } }  // LAYOUT: guess
@frozen public struct _HoverRegionModifier: ViewModifier { public typealias Body = Never; public let callback: (Bool) -> Void; @inlinable public init(_ callback: @escaping (Bool) -> Void) { self.callback = callback } }  // LAYOUT: guess
public struct _DiscreteSymbolEffectModifier<Value: Equatable>: ViewModifier { public typealias Body = Never }
public struct _IndefiniteSymbolEffectModifier: ViewModifier { public typealias Body = Never }
public struct Glass: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct GlassEffectContainer<Content: View>: View { public typealias Body = Never; var spacing: CGFloat?, content: Content }
public struct GlassEffectTransition: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }

// MARK: Controls (4)

public struct Button<Label: View>: View { public typealias Body = Never; var role: ButtonRole?, action: () -> Void, label: Label }
public struct ButtonRole: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct DefaultButtonLabel: View { public typealias Body = Never }
public struct ButtonBorderShape: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct ButtonRepeatBehavior: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct ButtonSizing: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct ButtonStyleConfiguration { public struct Label: View { public typealias Body = Never; var _apx: AnyView }; public let role: ButtonRole?; public let label: Label; public let isPressed: Bool }
public struct PrimitiveButtonStyleConfiguration { public struct Label: View { public typealias Body = Never; var _apx: AnyView }; public let role: ButtonRole?; public let label: Label; let action: () -> Void; public func trigger() { action() } }
public struct Toggle<Label: View>: View { public typealias Body = Never; var isOn: Binding<Bool>, label: Label }
public struct ToggleStyleConfiguration { public struct Label: View { public typealias Body = Never; var _apx: AnyView }; public let label: Label; @Binding public var isOn: Bool }
@frozen public struct Label<Title: View, Icon: View>: View { public typealias Body = Never; var title: Title; var icon: Icon; public init(@ViewBuilder title: () -> Title, @ViewBuilder icon: () -> Icon) { self.title = title(); self.icon = icon() } }  // LAYOUT: guess
public struct LabelStyleConfiguration { public struct Title: View { public typealias Body = Never; var _apx: AnyView }; public struct Icon: View { public typealias Body = Never; var _apx: AnyView }; public let title: Title; public let icon: Icon }
public struct TextField<Label: View>: View { public typealias Body = Never; var text: Binding<String>, prompt: Text?, label: Label, axis: Axis = .horizontal, onEditingChanged: (Bool) -> Void = { _ in }, onCommit: () -> Void = {} }
public struct SecureField<Label: View>: View { public typealias Body = Never; var text: Binding<String>, prompt: Text?, label: Label, onCommit: () -> Void = {} }
public struct TextEditor: View { public typealias Body = Never; var text: Binding<String> }
public struct Picker<Label: View, SelectionValue: Hashable, Content: View>: View { public typealias Body = Never; var selection: Binding<SelectionValue>, label: Label, content: Content }
public struct DatePicker<Label: View>: View { public typealias Body = Never; var selection: Binding<Date>, from: Date?, to: Date?, components: DatePickerComponents, label: Label }
@frozen public struct ColorPicker<Label: View>: View { public typealias Body = Never; @usableFromInline var _apx: _ApxColorPicker<Label> }  // LAYOUT: guess
@usableFromInline final class _ApxColorPicker<Label> { let selection: Binding<Color>, supportsOpacity: Bool, label: Label; init(_ s: Binding<Color>, _ o: Bool, _ l: Label) { selection = s; supportsOpacity = o; label = l } }
public struct Stepper<Label: View>: View { public typealias Body = Never; var label: Label, onIncrement: (() -> Void)?, onDecrement: (() -> Void)?, onEditingChanged: (Bool) -> Void }
public struct Slider<Label: View, ValueLabel: View>: View { public typealias Body = Never; var value: Binding<Double>, bounds: ClosedRange<Double>, step: Double?, label: Label?, minimum: ValueLabel?, maximum: ValueLabel?, onEditingChanged: (Bool) -> Void }
public struct Menu<Label: View, Content: View>: View { public typealias Body = Never; var label: Label, content: Content, primaryAction: (() -> Void)? }
public struct Link<Label: View>: View { public typealias Body = Never; var label: Label, destination: URL }
public struct ShareLink<Data: RandomAccessCollection, PreviewImage, PreviewIcon, Label: View>: View { public typealias Body = Never; var items: Data, subject: Text?, message: Text?, label: Label }
public struct SharePreview<Image, Icon> { var title: Text, image: Image?, icon: Icon? }
public struct ProgressView<Label: View, CurrentValueLabel: View>: View { public typealias Body = Never; var fraction: Double?, label: Label?, currentValueLabel: CurrentValueLabel? }
public struct ProgressViewStyleConfiguration { public struct Label: View { public typealias Body = Never; var _apx: AnyView }; public struct CurrentValueLabel: View { public typealias Body = Never; var _apx: AnyView }; public let fractionCompleted: Double?; public var label: Label?; public var currentValueLabel: CurrentValueLabel? }
public struct Gauge<Label: View, CurrentValueLabel: View, BoundsLabel: View, MarkedValueLabels: View>: View { public typealias Body = Never; var value: Double, label: Label, currentValueLabel: CurrentValueLabel?, minimum: BoundsLabel?, maximum: BoundsLabel?, marked: MarkedValueLabels? }
public struct GaugeStyleConfiguration { public struct Label: View { public typealias Body = Never; var _apx: AnyView }; public struct CurrentValueLabel: View { public typealias Body = Never; var _apx: AnyView }; public struct MinimumValueLabel: View { public typealias Body = Never; var _apx: AnyView }; public struct MaximumValueLabel: View { public typealias Body = Never; var _apx: AnyView }; public var value: Double; public var label: Label; public var currentValueLabel: CurrentValueLabel?; public var minimumValueLabel: MinimumValueLabel?; public var maximumValueLabel: MaximumValueLabel? }
public struct GroupBox<Label: View, Content: View>: View { public typealias Body = Never; var label: Label?, content: Content }
public struct GroupBoxStyleConfiguration { public struct Label: View { public typealias Body = Never; var _apx: AnyView }; public struct Content: View { public typealias Body = Never; var _apx: AnyView }; public let label: Label; public let content: Content }
public struct ControlGroup<Content: View>: View { public typealias Body = Never; var content: Content }
public struct ControlGroupStyleConfiguration { public struct Label: View { public typealias Body = Never; var _apx: AnyView }; public struct Content: View { public typealias Body = Never; var _apx: AnyView }; public let content: Content; public let label: Label }
public struct MenuStyleConfiguration { public struct Label: View { public typealias Body = Never; var _apx: AnyView }; public struct Content: View { public typealias Body = Never; var _apx: AnyView } }
public struct LabeledContent<Label, Content> { var label: Label, content: Content }
extension LabeledContent: View where Label: View, Content: View { public typealias Body = Never }
public struct LabeledContentStyleConfiguration { public struct Label: View { public typealias Body = Never; var _apx: AnyView }; public struct Content: View { public typealias Body = Never; var _apx: AnyView }; public let label: Label; public let content: Content }
public struct FormStyleConfiguration { public struct Content: View { public typealias Body = Never; var _apx: AnyView }; public let content: Content }
public struct DatePickerStyleConfiguration { public struct Label: View { public typealias Body = Never; var _apx: AnyView }; public let label: Label; @Binding public var selection: Date; public var displayedComponents: DatePickerComponents }
public struct DisclosureGroupStyleConfiguration { public struct Label: View { public typealias Body = Never; var _apx: AnyView }; public struct Content: View { public typealias Body = Never; var _apx: AnyView }; public let label: Label; public let content: Content; @Binding public var isExpanded: Bool }
public struct EditButton: View { public typealias Body = Never; public init() {} }
public struct PasteButton: View { public typealias Body = Never }
@frozen public struct ContentUnavailableView<Label: View, Description: View, Actions: View>: View { public typealias Body = Never; var label: Label; var description: Description; var actions: Actions; public init(@ViewBuilder label: () -> Label, @ViewBuilder description: () -> Description = { EmptyView() }, @ViewBuilder actions: () -> Actions = { EmptyView() }) { self.label = label(); self.description = description(); self.actions = actions() } }  // LAYOUT: guess
public struct SearchUnavailableContent { public struct Label: View { public typealias Body = Never; var text: String? }; public struct Description: View { public typealias Body = Never; var text: String? }; public struct Actions: View { public typealias Body = Never } }
public struct DatePickerComponents: OptionSet { public let rawValue: UInt; public init(rawValue: UInt) { self.rawValue = rawValue }; public static let hourAndMinute = DatePickerComponents(rawValue: 1), date = DatePickerComponents(rawValue: 2) }
public enum EditMode: Hashable { case inactive, transient, active; public var isEditing: Bool { self != .inactive } }
public struct SubmitLabel: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct SubmitTriggers: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let text = SubmitTriggers(rawValue: 1), search = SubmitTriggers(rawValue: 2) }
public struct TextInputAutocapitalization: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct KeyEquivalent: Hashable, ExpressibleByExtendedGraphemeClusterLiteral { public var character: Character; public init(_ character: Character) { self.character = character }; public init(extendedGraphemeClusterLiteral l: Character) { character = l }; public static let upArrow = KeyEquivalent("\u{F700}"), downArrow = KeyEquivalent("\u{F701}"), leftArrow = KeyEquivalent("\u{F702}"), rightArrow = KeyEquivalent("\u{F703}"), escape = KeyEquivalent("\u{1B}"), delete = KeyEquivalent("\u{8}"), tab = KeyEquivalent("\t"), space = KeyEquivalent(" "), `return` = KeyEquivalent("\r") }
public struct KeyboardShortcut: Hashable { public var key: KeyEquivalent; public var modifiers: EventModifiers; public init(_ key: KeyEquivalent, modifiers: EventModifiers = .command) { self.key = key; self.modifiers = modifiers }; public static let defaultAction = KeyboardShortcut(.return, modifiers: []), cancelAction = KeyboardShortcut(.escape, modifiers: []); public static func == (a: KeyboardShortcut, b: KeyboardShortcut) -> Bool { a.key == b.key && a.modifiers == b.modifiers }; public func hash(into h: inout Hasher) { h.combine(key); h.combine(modifiers.rawValue) } }
public struct FocusInteractions: OptionSet { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let activate = FocusInteractions(rawValue: 1), edit = FocusInteractions(rawValue: 2), automatic: FocusInteractions = [.activate, .edit] }
public struct EnabledTextSelectability: TextSelectability { public init() {}; public static var allowsSelection: Bool { true } }
public struct DisabledTextSelectability: TextSelectability { public init() {}; public static var allowsSelection: Bool { false } }
public struct MenuOrder: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }

// MARK: Styles that come with it

public struct _ApxStyled: View { public typealias Body = Never; let style: String }
public struct DefaultButtonStyle: PrimitiveButtonStyle { public init() {} }
public struct PlainButtonStyle: PrimitiveButtonStyle { public init() {} }
public struct BorderlessButtonStyle: PrimitiveButtonStyle { public init() {} }
public struct BorderedButtonStyle: PrimitiveButtonStyle { public init() {} }
public struct BorderedProminentButtonStyle: PrimitiveButtonStyle { public init() {} }
public struct GlassButtonStyle: PrimitiveButtonStyle { public init() {} }
public struct GlassProminentButtonStyle: PrimitiveButtonStyle { public init() {} }
public struct DefaultToggleStyle: ToggleStyle { public init() {} }
public struct SwitchToggleStyle: ToggleStyle { var tint: Color?; public init() {} }
public struct ButtonToggleStyle: ToggleStyle { public init() {} }
public struct DefaultLabelStyle: LabelStyle { public init() {} }
public struct IconOnlyLabelStyle: LabelStyle { public init() {} }
public struct TitleOnlyLabelStyle: LabelStyle { public init() {} }
public struct TitleAndIconLabelStyle: LabelStyle { public init() {} }
public struct DefaultProgressViewStyle: ProgressViewStyle { public init() {} }
public struct LinearProgressViewStyle: ProgressViewStyle { var tint: Color?; public init() {} }
public struct CircularProgressViewStyle: ProgressViewStyle { var tint: Color?; public init() {} }
public struct DefaultGaugeStyle: GaugeStyle { public init() {} }
public struct LinearCapacityGaugeStyle: GaugeStyle { public init() {} }
public struct AccessoryLinearGaugeStyle: GaugeStyle { public init() {} }
public struct AccessoryCircularGaugeStyle: GaugeStyle { public init() {} }
public struct AccessoryCircularCapacityGaugeStyle: GaugeStyle { public init() {} }
public struct DefaultMenuStyle: MenuStyle { public init() {} }
public struct BorderlessButtonMenuStyle: MenuStyle { public init() {} }
public struct ButtonMenuStyle: MenuStyle { public init() {} }
public struct DefaultGroupBoxStyle: GroupBoxStyle { public init() {} }
public struct AutomaticControlGroupStyle: ControlGroupStyle { public init() {} }
public struct NavigationControlGroupStyle: ControlGroupStyle { public init() {} }
public struct CompactMenuControlGroupStyle: ControlGroupStyle { public init() {} }
public struct PaletteControlGroupStyle: ControlGroupStyle { public init() {} }
public struct AutomaticFormStyle: FormStyle { public init() {} }
public struct GroupedFormStyle: FormStyle { public init() {} }
public struct ColumnsFormStyle: FormStyle { public init() {} }
public struct DefaultDatePickerStyle: DatePickerStyle { public init() {} }
public struct CompactDatePickerStyle: DatePickerStyle { public init() {} }
public struct GraphicalDatePickerStyle: DatePickerStyle { public init() {} }
public struct WheelDatePickerStyle: DatePickerStyle { public init() {} }
public struct AutomaticLabeledContentStyle: LabeledContentStyle { public init() {} }
public struct AutomaticDisclosureGroupStyle: DisclosureGroupStyle { public init() {} }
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
public struct DefaultPickerStyle: PickerStyle { public init() {} }
public struct InlinePickerStyle: PickerStyle { public init() {} }
public struct MenuPickerStyle: PickerStyle { public init() {} }
public struct SegmentedPickerStyle: PickerStyle { public init() {} }
public struct WheelPickerStyle: PickerStyle { public init() {} }
public struct PalettePickerStyle: PickerStyle { public init() {} }
public struct NavigationLinkPickerStyle: PickerStyle { public init() {} }
public struct DefaultTextFieldStyle: TextFieldStyle { public init() {} }
public struct PlainTextFieldStyle: TextFieldStyle { public init() {} }
public struct RoundedBorderTextFieldStyle: TextFieldStyle { public init() {} }
public struct DefaultTabViewStyle: TabViewStyle { public init() {} }
public struct PageTabViewStyle: TabViewStyle { public struct IndexDisplayMode: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }; var indexDisplayMode: IndexDisplayMode; public init(indexDisplayMode: IndexDisplayMode = IndexDisplayMode(_apx: _ApxToken("automatic"))) { self.indexDisplayMode = indexDisplayMode } }
public struct VerticalPageTabViewStyle: TabViewStyle { public init() {} }
public struct SidebarAdaptableTabViewStyle: TabViewStyle { public init() {} }
public struct TabBarOnlyTabViewStyle: TabViewStyle { public init() {} }
public struct PageIndexViewStyle: IndexViewStyle { public struct BackgroundDisplayMode: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }; public init(backgroundDisplayMode: BackgroundDisplayMode = BackgroundDisplayMode(_apx: _ApxToken("automatic"))) {} }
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

@frozen public struct ScrollView<Content: View>: View { public var content: Content; @usableFromInline var _apx: _ApxScrollView; public typealias Body = Never }  // LAYOUT: guess
@usableFromInline final class _ApxScrollView { let axes: Axis.Set, showsIndicators: Bool; init(_ a: Axis.Set, _ s: Bool) { axes = a; showsIndicators = s } }
@frozen public struct ScrollViewReader<Content: View>: View { public typealias Body = Never; public var content: (ScrollViewProxy) -> Content; @inlinable public init(@ViewBuilder content: @escaping (ScrollViewProxy) -> Content) { self.content = content } }  // LAYOUT: guess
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
public struct DisclosureGroup<Label: View, Content: View>: View { public typealias Body = Never; var isExpanded: Binding<Bool>?, label: Label, content: () -> Content }
public struct OutlineSubgroupChildren: View { public typealias Body = Never }
public struct ListItemTint: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct ListSectionSpacing: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
public struct TagValueTraitKey<V: Hashable>: _ViewTraitKey { public enum Value { case untagged, tagged(V) }; public static var defaultValue: Value { .untagged } }
public struct ListRowBackgroundTraitKey: _ViewTraitKey { public static var defaultValue: AnyView? { nil } }
public struct ListRowInsetsTraitKey: _ViewTraitKey { public static var defaultValue: EdgeInsets? { nil } }
public struct ListItemTintTraitKey: _ViewTraitKey { public static var defaultValue: ListItemTint? { nil } }
public struct ListSectionSpacingTraitKey: _ViewTraitKey { public static var defaultValue: ListSectionSpacing? { nil } }
public struct IsMoveDisabledTraitKey: _ViewTraitKey { public static var defaultValue: Bool { false } }
public struct IsDeleteDisabledTraitKey: _ViewTraitKey { public static var defaultValue: Bool { false } }
public struct IsSelectionEnabledTraitKey: _ViewTraitKey { public static var defaultValue: Bool { true } }
public struct OnDeleteTraitKey: _ViewTraitKey { public static var defaultValue: ((IndexSet) -> Void)? { nil } }
public struct OnMoveTraitKey: _ViewTraitKey { public static var defaultValue: ((IndexSet, Int) -> Void)? { nil } }
public struct LayoutPriorityTraitKey: _ViewTraitKey { public static var defaultValue: Double { 0 } }
public struct ZIndexTraitKey: _ViewTraitKey { public static var defaultValue: Double { 0 } }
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
extension Tab: TabContent where Value: Hashable, Content: View, Label: View { public typealias TabValue = Value; public typealias Body = Never; public var _identifiedView: EmptyView { EmptyView() } }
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
public struct OpenURLAction { @frozen public struct Result { @usableFromInline var kind: Int; @usableFromInline var _apx: _ApxResult? = nil; public static let handled = Result(kind: 0), discarded = Result(kind: 1), systemAction = Result(kind: 2) }; var open: (URL) -> Result; public init(handler: @escaping (URL) -> Result) { open = handler } }  // LAYOUT: guess
@usableFromInline final class _ApxResult { let url: URL; init(_ u: URL) { url = u } }

// MARK: Motion, gestures, accessibility (7)

@frozen public struct Animation: Hashable {  // LAYOUT: guess
    @usableFromInline var box: _ApxAnimation
    init(_apx t: _ApxToken) { box = _ApxAnimation(t) }
    public static func == (a: Animation, b: Animation) -> Bool { a.box === b.box || a.box.token == b.box.token }
    public func hash(into h: inout Hasher) { h.combine(box.token) }
}
@usableFromInline final class _ApxAnimation { let token: _ApxToken; init(_ t: _ApxToken) { token = t } }
@frozen public struct AnyTransition { @usableFromInline var box: _ApxTransition; init(_apx t: _ApxToken) { box = _ApxTransition(t) } }  // LAYOUT: guess
@usableFromInline final class _ApxTransition { let token: _ApxToken; init(_ t: _ApxToken) { token = t } }
public struct AnimationCompletionCriteria: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
@frozen public struct EmptyAnimatableData: VectorArithmetic { @inlinable public init() {}; @inlinable public static var zero: EmptyAnimatableData { .init() }; @inlinable public static func += (a: inout EmptyAnimatableData, b: EmptyAnimatableData) {}; @inlinable public static func -= (a: inout EmptyAnimatableData, b: EmptyAnimatableData) {}; @inlinable public static func + (a: EmptyAnimatableData, b: EmptyAnimatableData) -> EmptyAnimatableData { .zero }; @inlinable public static func - (a: EmptyAnimatableData, b: EmptyAnimatableData) -> EmptyAnimatableData { .zero }; @inlinable public mutating func scale(by rhs: Double) {}; @inlinable public var magnitudeSquared: Double { 0 } }
@frozen public struct AnimatablePair<First: VectorArithmetic, Second: VectorArithmetic>: VectorArithmetic {  // LAYOUT: guess
    public var first: First
    public var second: Second
    @inlinable public init(_ first: First, _ second: Second) { self.first = first; self.second = second }
    @inlinable public static var zero: Self { .init(.zero, .zero) }
    @inlinable public static func + (a: Self, b: Self) -> Self { .init(a.first + b.first, a.second + b.second) }
    @inlinable public static func - (a: Self, b: Self) -> Self { .init(a.first - b.first, a.second - b.second) }
    @inlinable public mutating func scale(by rhs: Double) { first.scale(by: rhs); second.scale(by: rhs) }
    @inlinable public var magnitudeSquared: Double { first.magnitudeSquared + second.magnitudeSquared }
}
extension Double: VectorArithmetic { public mutating func scale(by rhs: Double) { self *= rhs }; public var magnitudeSquared: Double { self * self } }
extension Float: VectorArithmetic { public mutating func scale(by rhs: Double) { self *= Float(rhs) }; public var magnitudeSquared: Double { Double(self * self) } }
extension CGFloat: VectorArithmetic { public mutating func scale(by rhs: Double) { self = CGFloat(native * rhs) }; public var magnitudeSquared: Double { native * native } }
@frozen public struct _AnimationModifier<Value: Equatable>: ViewModifier { public typealias Body = Never; public var animation: Animation?; public var value: Value; @inlinable public init(animation: Animation?, value: Value) { self.animation = animation; self.value = value } }  // LAYOUT: guess
@frozen public struct _AnimationView<Content: View & Equatable>: View { public typealias Body = Never; public var content: Content; public var animation: Animation?; @inlinable public init(content: Content, animation: Animation?) { self.content = content; self.animation = animation } }  // LAYOUT: guess
public struct _TransactionModifier: ViewModifier { public typealias Body = Never; var transform: (inout Transaction) -> Void }
@frozen public struct _MatchedGeometryEffect<ID: Hashable>: ViewModifier { public typealias Body = Never; public var id: ID; public var namespace: Namespace.ID; public var properties: MatchedGeometryProperties; public var anchor: UnitPoint; public var isSource: Bool }  // LAYOUT: guess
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
public struct SpatialTapGesture: Gesture { public typealias Body = Never; public struct Value: Equatable { public var location: CGPoint; public static func == (a: Value, b: Value) -> Bool { a.location.equalTo(b.location) } }; public var count: Int; public var coordinateSpace: CoordinateSpace }
@frozen public struct AnyGesture<Value>: Gesture { public typealias Body = Never; @usableFromInline final class Storage { let gesture: Any; init(_ g: Any) { gesture = g } }; @usableFromInline var storage: Storage; public init<T: Gesture>(_ gesture: T) where Value == T.Value { storage = Storage(gesture) } }  // LAYOUT: guess
public struct _EndedGesture<Content: Gesture>: Gesture { public typealias Value = Content.Value; public typealias Body = Never; var content: Content, action: (Value) -> Void }
public struct _ChangedGesture<Content: Gesture>: Gesture where Content.Value: Equatable { public typealias Value = Content.Value; public typealias Body = Never; var content: Content, action: (Value) -> Void }
public struct _MapGesture<Content: Gesture, Value>: Gesture { public typealias Body = Never; var content: Content, map: (Content.Value) -> Value }
@frozen public struct GestureStateGesture<Base: Gesture, State>: Gesture { public typealias Value = Base.Value; public typealias Body = Never; public var base: Base; public var state: GestureState<State>; public var body_: (Value, inout State, inout Transaction) -> Void; @inlinable public init(base: Base, state: GestureState<State>, body: @escaping (Value, inout State, inout Transaction) -> Void) { self.base = base; self.state = state; self.body_ = body } }  // LAYOUT: guess
@frozen public struct SequenceGesture<First: Gesture, Second: Gesture>: Gesture { public typealias Body = Never; @frozen public enum Value { case first(First.Value), second(First.Value, Second.Value?) }; public var first: First; public var second: Second; @inlinable public init(_ first: First, _ second: Second) { self.first = first; self.second = second } }  // LAYOUT: guess
extension SequenceGesture.Value: Equatable where First.Value: Equatable, Second.Value: Equatable {}
@frozen public struct SimultaneousGesture<First: Gesture, Second: Gesture>: Gesture { public typealias Body = Never; @frozen public struct Value { public var first: First.Value?; public var second: Second.Value? }; public var first: First; public var second: Second; @inlinable public init(_ first: First, _ second: Second) { self.first = first; self.second = second } }  // LAYOUT: guess
extension SimultaneousGesture.Value: Equatable where First.Value: Equatable, Second.Value: Equatable {}
@frozen public struct ExclusiveGesture<First: Gesture, Second: Gesture>: Gesture { public typealias Body = Never; @frozen public enum Value { case first(First.Value), second(Second.Value) }; public var first: First; public var second: Second; @inlinable public init(_ first: First, _ second: Second) { self.first = first; self.second = second } }  // LAYOUT: guess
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

public struct WindowGroup<Content: View>: Scene { public typealias Body = Never; var content: () -> Content }
public struct CommandGroup<Content: View>: Commands { public typealias Body = Never; var content: Content }
public struct CommandMenu<Content: View>: Commands { public typealias Body = Never; var content: Content }
public struct EmptyCommands: Commands { public typealias Body = Never; public init() {} }
public struct TupleCommandContent<T>: Commands { public typealias Body = Never; public var value: T; public init(_ value: T) { self.value = value } }
public struct CommandGroupPlacement: _ApxTokened { public var _apx: _ApxToken; public init(_apx: _ApxToken) { self._apx = _apx } }
@frozen public struct EmptyWidgetConfiguration: WidgetConfiguration { public typealias Body = Never; public var body: Never { fatalError() }; @inlinable public init() {} }
@frozen public struct LimitedAvailabilityWidget: Widget { public typealias Body = EmptyWidgetConfiguration; @usableFromInline final class Storage {}; @usableFromInline var storage: Storage; public init() { storage = Storage() }; public var body: EmptyWidgetConfiguration { EmptyWidgetConfiguration() } }  // LAYOUT: guess
public struct TupleWidget<T>: Widget { public typealias Body = EmptyWidgetConfiguration; var value: T?; public init() { value = nil }; public init(_ value: T) { self.value = value }; public var body: EmptyWidgetConfiguration { EmptyWidgetConfiguration() } }
public struct _ControlWidgetAdaptor<C: ControlWidget>: Widget { public typealias Body = EmptyWidgetConfiguration; public init() {}; public init(_ content: C) {}; public var body: EmptyWidgetConfiguration { EmptyWidgetConfiguration() } }
public struct UIViewRepresentableContext<Representable: UIViewRepresentable> { public let coordinator: Representable.Coordinator; public internal(set) var transaction: Transaction; public internal(set) var environment: EnvironmentValues }
public struct UIViewControllerRepresentableContext<Representable: UIViewControllerRepresentable> { public let coordinator: Representable.Coordinator; public internal(set) var transaction: Transaction; public internal(set) var environment: EnvironmentValues }
public struct UIGestureRecognizerRepresentableContext<Representable: UIGestureRecognizerRepresentable> { public let coordinator: Representable.Coordinator; public let converter: UIGestureRecognizerRepresentableCoordinateSpaceConverter }
public struct UIGestureRecognizerRepresentableCoordinateSpaceConverter {}
open class UIHostingController<Content: View>: UIViewController {
    open var rootView: Content
    public init(rootView: Content) { self.rootView = rootView; super.init(nibName: nil, bundle: nil); _apxGap("UIHostingController") }
    public init?(coder: NSCoder, rootView: Content) { self.rootView = rootView; super.init(coder: coder); _apxGap("UIHostingController") }
    public required dynamic init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
public struct UIHostingConfiguration<Content: View, Background: View>: UIContentConfiguration {
    var content: Content, background: Background, insets: [(Edge.Set, CGFloat)] = []
    public func updated(for state: UIConfigurationState) -> UIHostingConfiguration<Content, Background> { self }
}
public enum Log {}

// MARK: Initializers that keep what they are given where the names alone do not say how

extension ScrollView {
    nonisolated public init(_ axes: Axis.Set = .vertical, showsIndicators: Bool = true, @ViewBuilder content: () -> Content) { self.content = content(); _apx = _ApxScrollView(axes, showsIndicators) }
}
extension ColorPicker {
    nonisolated public init(selection: Binding<Color>, supportsOpacity: Bool = true, @ViewBuilder label: () -> Label) { _apx = _ApxColorPicker(selection, supportsOpacity, label()) }
}
extension ColorPicker where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<Color>, supportsOpacity: Bool = true) { _apx = _ApxColorPicker(selection, supportsOpacity, Text(titleKey)) }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<Color>, supportsOpacity: Bool = true) { _apx = _ApxColorPicker(selection, supportsOpacity, Text(title)) }
}
extension LabeledContent where Label == Text, Content == Text {
    nonisolated public init<S: StringProtocol>(_ titleKey: LocalizedStringKey, value: S) { label = Text(titleKey); content = Text(value) }
    @_disfavoredOverload nonisolated public init<S1: StringProtocol, S2: StringProtocol>(_ title: S1, value: S2) { label = Text(title); content = Text(value) }
}
extension ContentUnavailableView where Label == SwiftUI.Label<Text, Image>, Description == Text?, Actions == EmptyView {
    nonisolated public init(_ title: LocalizedStringKey, systemImage name: String, description: Text? = nil) { label = SwiftUI.Label(title, systemImage: name); self.description = description; actions = EmptyView() }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, systemImage name: String, description: Text? = nil) { label = SwiftUI.Label(title, systemImage: name); self.description = description; actions = EmptyView() }
    nonisolated public init(_ title: LocalizedStringKey, image name: String, description: Text? = nil) { label = SwiftUI.Label(title, image: name); self.description = description; actions = EmptyView() }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, image name: String, description: Text? = nil) { label = SwiftUI.Label(title, image: name); self.description = description; actions = EmptyView() }
}
extension ShareLink where PreviewImage == Never, PreviewIcon == Never, Data == CollectionOfOne<URL> {
    nonisolated public init(item: URL, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) { items = CollectionOfOne(item); self.subject = subject; self.message = message; self.label = label() }
}
extension ShareLink where PreviewImage == Never, PreviewIcon == Never, Data == CollectionOfOne<String> {
    nonisolated public init(item: String, subject: Text? = nil, message: Text? = nil, @ViewBuilder label: () -> Label) { items = CollectionOfOne(item); self.subject = subject; self.message = message; self.label = label() }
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
extension Tab where Value: Hashable, Content: View, Label == DefaultTabLabel {
    nonisolated public init(value: Value, role: TabRole? = nil, @ViewBuilder content: () -> Content) { self.value = value; self.role = role; self.content = content(); label = DefaultTabLabel() }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, value: Value, @ViewBuilder content: () -> Content) {
        self.value = value; self.content = content(); label = DefaultTabLabel(title: Text(title), image: Image(systemName: systemImage))
    }
}
extension TabView {
    nonisolated public init<C: TabContent>(selection: Binding<SelectionValue>, @TabContentBuilder<SelectionValue> content: () -> C) where Content == TabContentBuilder<SelectionValue>.Content<C>, C.TabValue == SelectionValue {
        self.selection = selection; self.content = TabContentBuilder<SelectionValue>.Content(content: content())
    }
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
extension Stepper {
    nonisolated public init<V: Strideable>(value: Binding<V>, in bounds: ClosedRange<V>, step: V.Stride = 1, onEditingChanged: @escaping (Bool) -> Void = { _ in }, @ViewBuilder label: () -> Label) {
        self.label = label(); self.onEditingChanged = onEditingChanged
        onIncrement = { value.wrappedValue = min(bounds.upperBound, value.wrappedValue.advanced(by: step)) }
        onDecrement = { value.wrappedValue = max(bounds.lowerBound, value.wrappedValue.advanced(by: 0 - step)) }
    }
}
