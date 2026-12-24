// Animations as far as the kernel needs them: a curve and a length. Springs are shown as an ease-out of their length until Motion/ has
// an animator of its own.
import Foundation

@frozen public struct Animation: Equatable, Sendable {                           // LAYOUT: probed
  @usableFromInline final class Box: Sendable {
    let curve: Curve, duration: Double, delay: Double, repeats: Bool, reverses: Bool
    init(_ c: Curve, _ d: Double, _ w: Double = 0, _ r: Bool = false, _ b: Bool = false) { curve = c; duration = d; delay = w; repeats = r; reverses = b }
  }
  enum Curve: Sendable { case linear, easeIn, easeOut, easeInOut }
  let box: Box
  init(_ b: Box) { box = b }
  public static func == (a: Animation, b: Animation) -> Bool {
    a.box === b.box || (a.curve == b.curve && a.duration == b.duration && a.delay == b.delay && a.repeats == b.repeats && a.reverses == b.reverses)
  }
  var curve: Curve { box.curve }
  var duration: Double { box.duration }
  var delay: Double { box.delay }
  var repeats: Bool { box.repeats }
  var reverses: Bool { box.reverses }

  public static let `default` = Animation(Box(.easeOut, 0.35))                   // UNDOCUMENTED: how long the default is
  public static func linear(duration: Double) -> Animation { Animation(Box(.linear, duration)) }
  public static var linear: Animation { linear(duration: 0.35) }
  public static func easeIn(duration: Double) -> Animation { Animation(Box(.easeIn, duration)) }
  public static var easeIn: Animation { easeIn(duration: 0.35) }
  public static func easeOut(duration: Double) -> Animation { Animation(Box(.easeOut, duration)) }
  public static var easeOut: Animation { easeOut(duration: 0.35) }
  public static func easeInOut(duration: Double) -> Animation { Animation(Box(.easeInOut, duration)) }
  public static var easeInOut: Animation { easeInOut(duration: 0.35) }
  public static func spring(response: Double = 0.5, dampingFraction: Double = 0.825, blendDuration: Double = 0) -> Animation { Animation(Box(.easeOut, response)) }
  public static func interactiveSpring(response: Double = 0.15, dampingFraction: Double = 0.86, blendDuration: Double = 0.25) -> Animation { Animation(Box(.easeOut, response)) }
  public func delay(_ delay: Double) -> Animation { Animation(Box(curve, duration, self.delay + delay, repeats, reverses)) }
  public func speed(_ speed: Double) -> Animation { Animation(Box(curve, duration / speed, delay / speed, repeats, reverses)) }
  public func repeatForever(autoreverses: Bool = true) -> Animation { Animation(Box(curve, duration, delay, true, autoreverses)) }
}

public protocol VectorArithmetic: AdditiveArithmetic {
  mutating func scale(by rhs: Double)
  var magnitudeSquared: Double { get }
}
@frozen public struct EmptyAnimatableData: VectorArithmetic {
  @inlinable public init() {}
  @inlinable public static var zero: EmptyAnimatableData { EmptyAnimatableData() }
  @inlinable public static func += (lhs: inout EmptyAnimatableData, rhs: EmptyAnimatableData) {}
  @inlinable public static func -= (lhs: inout EmptyAnimatableData, rhs: EmptyAnimatableData) {}
  @inlinable public static func + (lhs: EmptyAnimatableData, rhs: EmptyAnimatableData) -> EmptyAnimatableData { lhs }
  @inlinable public static func - (lhs: EmptyAnimatableData, rhs: EmptyAnimatableData) -> EmptyAnimatableData { lhs }
  @inlinable public mutating func scale(by rhs: Double) {}
  @inlinable public var magnitudeSquared: Double { 0 }
  @inlinable public static func == (a: EmptyAnimatableData, b: EmptyAnimatableData) -> Bool { true }
}
public protocol Animatable {
  associatedtype AnimatableData: VectorArithmetic = EmptyAnimatableData
  var animatableData: AnimatableData { get set }
  static func _makeAnimatable(value: inout _GraphValue<Self>, inputs: _GraphInputs)
}
extension Animatable { public static func _makeAnimatable(value: inout _GraphValue<Self>, inputs: _GraphInputs) {} }
extension Animatable where AnimatableData == EmptyAnimatableData {
  public var animatableData: EmptyAnimatableData { get { EmptyAnimatableData() } set {} }
}
extension Animatable where Self: VectorArithmetic { public var animatableData: Self { get { self } set { self = newValue } } }
