// Stands for Combine's ObservableObject until the module Combine is there; then this file is empty. Enough for the property
// wrappers of Objects.swift and to test them natively: `Published` sends, and an object without one has an `objectWillChange` to send.
#if !canImport(Combine)
import Foundation

public final class ObservableObjectPublisher {
  private var listeners: [Int: () -> Void] = [:], last = 0
  public init() {}
  public func send() { _apxLock.lock(); let all = listeners; _apxLock.unlock(); for (_, f) in all.sorted(by: { $0.key < $1.key }) { f() } }
  func listen(_ f: @escaping () -> Void) -> AnyObject {
    _apxLock.lock(); defer { _apxLock.unlock() }
    last += 1; listeners[last] = f
    return Listener(self, last)
  }
  private final class Listener {
    let to: ObservableObjectPublisher, number: Int
    init(_ t: ObservableObjectPublisher, _ n: Int) { to = t; number = n }
    deinit { _apxLock.lock(); let f = to.listeners.removeValue(forKey: number); _apxLock.unlock(); _ = f }
  }
}
public protocol ObservableObject: AnyObject { var objectWillChange: ObservableObjectPublisher { get } }
private struct Entry { weak var object: AnyObject?; let publisher: ObservableObjectPublisher }
nonisolated(unsafe) private var publishers: [ObjectIdentifier: Entry] = [:], room = 64
extension ObservableObject {
  public var objectWillChange: ObservableObjectPublisher {
    _apxLock.lock(); defer { _apxLock.unlock() }
    let id = ObjectIdentifier(self)
    if let e = publishers[id], e.object === self { return e.publisher }
    if publishers.count >= room { publishers = publishers.filter { $0.value.object != nil }; room = max(64, publishers.count * 2) }
    let p = ObservableObjectPublisher()
    publishers[id] = Entry(object: self, publisher: p); return p
  }
}
@propertyWrapper public struct Published<Value> {
  var value: Value
  public init(wrappedValue: Value) { value = wrappedValue }
  public init(initialValue: Value) { value = initialValue }
  @available(*, unavailable) public var wrappedValue: Value { get { fatalError() } set { fatalError() } }
  public static subscript<O: ObservableObject>(_enclosingInstance o: O, wrapped wrapped: ReferenceWritableKeyPath<O, Value>,
                                               storage storage: ReferenceWritableKeyPath<O, Published<Value>>) -> Value {
    get { o[keyPath: storage].value }
    set { o.objectWillChange.send(); o[keyPath: storage].value = newValue }
  }
}
func _apxSubscribe<O: ObservableObject>(_ o: O, _ f: @escaping () -> Void) -> AnyObject { o.objectWillChange.listen(f) }
#endif
