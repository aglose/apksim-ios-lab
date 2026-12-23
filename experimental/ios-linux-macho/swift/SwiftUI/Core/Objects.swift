// Views of an ObservableObject: @StateObject, @ObservedObject, @EnvironmentObject.
import Foundation
#if canImport(Combine)
import Combine
#endif

/// The subscription of a node to an object. `objectWillChange` is sent before the change, so the body runs later in the turn.
final class _ApxObserver: _ApxComparable {
  let object: AnyObject, subscription: AnyObject
  init<O: ObservableObject>(_ o: O, _ n: _ApxNode) {
    object = o
    subscription = _apxSubscribe(o) { [weak n] in n?.invalidate() }
  }
  static func same(_ a: _ApxObserver, _ b: _ApxObserver) -> Bool { a === b }
  /// The one in the slot, if it is for this object.
  static func attach<O: ObservableObject>(_ o: O, _ n: _ApxNode, _ slot: Int) {
    if let was = n.slots[slot] as? _ApxObserver, was.object === o { return }
    n.slots[slot] = _ApxObserver(o, n)
  }
}

@frozen @propertyWrapper public struct ObservedObject<ObjectType: ObservableObject>: DynamicProperty {      // LAYOUT: guess
  @dynamicMemberLookup @frozen public struct Wrapper {
    let root: ObjectType
    public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<ObjectType, Subject>) -> Binding<Subject> {
      Binding(location: _ApxObjectLocation(root, keyPath), value: root[keyPath: keyPath])
    }
  }
  public var wrappedValue: ObjectType
  public init(wrappedValue: ObjectType) { self.wrappedValue = wrappedValue }
  @_alwaysEmitIntoClient public init(initialValue: ObjectType) { self.init(wrappedValue: initialValue) }
  public var projectedValue: Wrapper { Wrapper(root: wrappedValue) }
  public mutating func _apxAttach(_ o: _ApxNode, _ slot: Int) { _ApxObserver.attach(wrappedValue, o, slot) }
}

final class _ApxObjectBox<O: ObservableObject> {
  let object: O
  private var observer: _ApxObserver?
  init(_ o: O, _ n: _ApxNode) { object = o; observer = _ApxObserver(o, n) }
}
@frozen @propertyWrapper public struct StateObject<ObjectType: ObservableObject>: DynamicProperty {         // LAYOUT: guess
  @usableFromInline var make: () -> ObjectType
  @usableFromInline var box: AnyObject?
  @inlinable public init(wrappedValue thunk: @autoclosure @escaping () -> ObjectType) { make = thunk; box = nil }
  public var wrappedValue: ObjectType {
    if let box { return unsafeDowncast(box, to: _ApxObjectBox<ObjectType>.self).object }
    _apxGap("a StateObject<\(ObjectType.self)> that is read outside of a view's body: it makes a new object each time")
    return make()
  }
  public var projectedValue: ObservedObject<ObjectType>.Wrapper { ObservedObject.Wrapper(root: wrappedValue) }
  public mutating func _apxAttach(_ o: _ApxNode, _ slot: Int) {
    let b = o.slots[slot] as? _ApxObjectBox<ObjectType> ?? _ApxObjectBox(make(), o)
    o.slots[slot] = b; box = b
  }
}

@frozen @propertyWrapper public struct EnvironmentObject<ObjectType: ObservableObject>: DynamicProperty {   // LAYOUT: guess
  @dynamicMemberLookup @frozen public struct Wrapper {
    let root: ObjectType
    public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<ObjectType, Subject>) -> Binding<Subject> {
      Binding(location: _ApxObjectLocation(root, keyPath), value: root[keyPath: keyPath])
    }
  }
  @usableFromInline var _store: ObjectType?
  public init() { _store = nil }
  @inlinable public var wrappedValue: ObjectType { guard let o = _store else { error() }; return o }
  public var projectedValue: Wrapper { Wrapper(root: wrappedValue) }
  @usableFromInline func error() -> Never {
    fatalError("No ObservableObject of type \(ObjectType.self) found. A View.environmentObject(_:) for \(ObjectType.self) may be missing as an ancestor of this view.")
  }
  public mutating func _apxAttach(_ o: _ApxNode, _ slot: Int) {
    _store = o.context.environment[object: _ApxObjectKey<ObjectType>()]
    if let s = _store { _ApxObserver.attach(s, o, slot) }
  }
}

#if canImport(Combine)
func _apxSubscribe<O: ObservableObject>(_ o: O, _ f: @escaping () -> Void) -> AnyObject { o.objectWillChange.sink { _ in f() } }
#endif
