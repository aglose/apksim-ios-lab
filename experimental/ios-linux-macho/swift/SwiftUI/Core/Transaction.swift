// What goes with a change of state: its animation. The curves themselves are Motion/'s.
import Foundation

public protocol TransactionKey { associatedtype Value; static var defaultValue: Value { get } }
final class _ApxTransactionValues {
  var animation: Animation?, disablesAnimations = false, isContinuous = false, other: [ObjectIdentifier: Any] = [:]
  init() {}
  init(_ o: _ApxTransactionValues) { animation = o.animation; disablesAnimations = o.disablesAnimations; isContinuous = o.isContinuous; other = o.other }
}
@frozen public struct Transaction {                                              // LAYOUT: guess
  @usableFromInline var values: AnyObject?
  @inlinable public init() { values = nil }
  public init(animation: Animation?) { values = nil; self.animation = animation }
  private var now: _ApxTransactionValues? { values.map { unsafeDowncast($0, to: _ApxTransactionValues.self) } }
  private mutating func change(_ f: (_ApxTransactionValues) -> Void) { let v = now.map(_ApxTransactionValues.init) ?? _ApxTransactionValues(); f(v); values = v }
  public var animation: Animation? { get { now?.animation } set { change { $0.animation = newValue } } }
  public var disablesAnimations: Bool { get { now?.disablesAnimations ?? false } set { change { $0.disablesAnimations = newValue } } }
  public var isContinuous: Bool { get { now?.isContinuous ?? false } set { change { $0.isContinuous = newValue } } }
  public subscript<K: TransactionKey>(key: K.Type) -> K.Value {
    get { now?.other[ObjectIdentifier(key)] as? K.Value ?? K.defaultValue }
    set { change { $0.other[ObjectIdentifier(key)] = newValue } }
  }

  /// The one of the innermost `withTransaction` of this thread.
  static var current: Transaction { get { _apxThreadTransaction?.value ?? Transaction() } }
}
final class _ApxTransactionBox { var value: Transaction; init(_ v: Transaction) { value = v } }

public func withTransaction<Result>(_ transaction: Transaction, _ body: () throws -> Result) rethrows -> Result {
  let was = _apxThreadTransaction
  _apxThreadTransaction = _ApxTransactionBox(transaction)
  defer { _apxThreadTransaction = was }
  return try body()
}
public func withTransaction<R, V>(_ keyPath: WritableKeyPath<Transaction, V>, _ value: V, _ body: () throws -> R) rethrows -> R {
  var t = Transaction.current
  t[keyPath: keyPath] = value
  return try withTransaction(t, body)
}
public func withAnimation<Result>(_ animation: Animation? = .default, _ body: () throws -> Result) rethrows -> Result {
  var t = Transaction.current
  t.animation = animation
  return try withTransaction(t, body)
}
