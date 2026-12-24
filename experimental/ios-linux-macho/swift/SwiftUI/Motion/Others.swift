// Types for keys of a keyboard and for those who read the screen aloud, which apps name. What uses them is a gap that says so.
#if canImport(UIKit)
import CoreGraphics
import Foundation
import UIKit

public struct KeyPress: Sendable {
  public struct Phases: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let down = Phases(rawValue: 1), `repeat` = Phases(rawValue: 2), up = Phases(rawValue: 4), all: Phases = [.down, .repeat, .up]
  }
  public enum Result: Sendable { case handled, ignored }
  public let phase: Phases, key: KeyEquivalent, characters: String, modifiers: EventModifiers
}
extension View {
  nonisolated public func onKeyPress(_ key: KeyEquivalent, action: @escaping () -> KeyPress.Result) -> some View { _apxGap("View.onKeyPress"); return self }
  nonisolated public func onKeyPress(_ key: KeyEquivalent, phases: KeyPress.Phases, action: @escaping (KeyPress) -> KeyPress.Result) -> some View { _apxGap("View.onKeyPress"); return self }
  nonisolated public func onKeyPress(keys: Set<KeyEquivalent>, phases: KeyPress.Phases = [.down, .repeat], action: @escaping (KeyPress) -> KeyPress.Result) -> some View { _apxGap("View.onKeyPress"); return self }
  nonisolated public func onKeyPress(characters: CharacterSet, phases: KeyPress.Phases = [.down, .repeat], action: @escaping (KeyPress) -> KeyPress.Result) -> some View { _apxGap("View.onKeyPress"); return self }
  nonisolated public func onKeyPress(phases: KeyPress.Phases = [.down, .repeat], action: @escaping (KeyPress) -> KeyPress.Result) -> some View { _apxGap("View.onKeyPress"); return self }
}

public struct SpringLoadingBehavior: Hashable, Sendable { let n: Int; public static let automatic = SpringLoadingBehavior(n: 0), enabled = SpringLoadingBehavior(n: 1), disabled = SpringLoadingBehavior(n: 2) }
extension View { nonisolated public func springLoadingBehavior(_ behavior: SpringLoadingBehavior) -> some View { if behavior == .enabled { _apxGap("View.springLoadingBehavior") }; return self } }

public struct AccessibilityTechnologies: SetAlgebra, Sendable {
  var bits = 0
  public init() {}
  init(_ b: Int) { bits = b }
  public static let voiceOver = AccessibilityTechnologies(1), switchControl = AccessibilityTechnologies(2)
  public init(arrayLiteral e: AccessibilityTechnologies...) { bits = e.reduce(0) { $0 | $1.bits } }
  public func contains(_ m: AccessibilityTechnologies) -> Bool { bits & m.bits == m.bits }
  public func union(_ o: AccessibilityTechnologies) -> AccessibilityTechnologies { .init(bits | o.bits) }
  public func intersection(_ o: AccessibilityTechnologies) -> AccessibilityTechnologies { .init(bits & o.bits) }
  public func symmetricDifference(_ o: AccessibilityTechnologies) -> AccessibilityTechnologies { .init(bits ^ o.bits) }
  @discardableResult public mutating func insert(_ m: AccessibilityTechnologies) -> (inserted: Bool, memberAfterInsert: AccessibilityTechnologies) { let had = contains(m); bits |= m.bits; return (!had, m) }
  @discardableResult public mutating func remove(_ m: AccessibilityTechnologies) -> AccessibilityTechnologies? { let r = bits & m.bits; bits &= ~m.bits; return r == 0 ? nil : .init(r) }
  @discardableResult public mutating func update(with m: AccessibilityTechnologies) -> AccessibilityTechnologies? { let r = bits & m.bits; bits |= m.bits; return r == 0 ? nil : .init(r) }
  public mutating func formUnion(_ o: AccessibilityTechnologies) { bits |= o.bits }
  public mutating func formIntersection(_ o: AccessibilityTechnologies) { bits &= o.bits }
  public mutating func formSymmetricDifference(_ o: AccessibilityTechnologies) { bits ^= o.bits }
}
public struct AccessibilityTextContentType: Sendable {
  let n: Int
  public static let plain = AccessibilityTextContentType(n: 0), console = AccessibilityTextContentType(n: 1), fileSystem = AccessibilityTextContentType(n: 2), messaging = AccessibilityTextContentType(n: 3)
  public static let narrative = AccessibilityTextContentType(n: 4), sourceCode = AccessibilityTextContentType(n: 5), spreadsheet = AccessibilityTextContentType(n: 6), wordProcessing = AccessibilityTextContentType(n: 7)
}
public struct AccessibilityCustomContentKey: Equatable, Sendable {
  let label: Text, id: String
  public init(_ label: Text, id: String) { self.label = label; self.id = id }
  public init(_ labelKey: LocalizedStringKey, id: String) { self.init(Text(labelKey), id: id) }
  public init(_ labelKey: LocalizedStringKey) { label = Text(labelKey); id = label.string(EnvironmentValues()) }
}
public struct AccessibilitySystemRotor: Sendable {
  let n: Int
  public static let links = AccessibilitySystemRotor(n: 0), headings = AccessibilitySystemRotor(n: 1), boldText = AccessibilitySystemRotor(n: 2), italicText = AccessibilitySystemRotor(n: 3), underlineText = AccessibilitySystemRotor(n: 4)
  public static let misspelledWords = AccessibilitySystemRotor(n: 5), images = AccessibilitySystemRotor(n: 6), textFields = AccessibilitySystemRotor(n: 7), tables = AccessibilitySystemRotor(n: 8), lists = AccessibilitySystemRotor(n: 9), landmarks = AccessibilitySystemRotor(n: 10)
}
public struct AccessibilityRotorEntry<ID: Hashable> { let id: ID }
extension View {
  nonisolated public func accessibilityTextContentType(_ value: AccessibilityTextContentType) -> some View { _apxGap("View.accessibilityTextContentType"); return self }
}

public enum AccessibilityLabeledPairRole: Hashable, Sendable { case label, content }
public struct AccessibilityDirectTouchOptions: OptionSet, Sendable {
  public let rawValue: UInt
  public init(rawValue: UInt) { self.rawValue = rawValue }
  public static let silentOnTouch = AccessibilityDirectTouchOptions(rawValue: 1), requiresActivation = AccessibilityDirectTouchOptions(rawValue: 2)
}
extension View {
  /// How a reader or a filter of the system treats the view, none of which is here.
  nonisolated public func accessibilityRespondsToUserInteraction(_ responds: Bool = true) -> some View { self }
  nonisolated public func accessibilityIgnoresInvertColors(_ active: Bool = true) -> some View { self }
  nonisolated public func accessibilityDirectTouch(_ isDirectTouchArea: Bool = true, options: AccessibilityDirectTouchOptions = []) -> some View { self }
  nonisolated public func accessibilityLabeledPair<ID: Hashable>(role: AccessibilityLabeledPairRole, id: ID, in namespace: Namespace.ID) -> some View { _apxGap("View.accessibilityLabeledPair"); return self }
  nonisolated public func accessibilityLinkedGroup<ID: Hashable>(id: ID, in namespace: Namespace.ID) -> some View { self }
  /// Nothing reads the screen, so nothing has its focus: the value stays as it is.
  nonisolated public func accessibilityFocused(_ condition: AccessibilityFocusState<Bool>.Binding) -> some View { _apxGap("View.accessibilityFocused"); return self }
  nonisolated public func accessibilityFocused<V: Hashable>(_ binding: AccessibilityFocusState<V>.Binding, equals value: V) -> some View { _apxGap("View.accessibilityFocused"); return self }
  nonisolated public func accessibilityScrollAction(_ handler: @escaping (Edge) -> Void) -> some View { _apxGap("View.accessibilityScrollAction"); return self }
  nonisolated public func accessibilityRotorEntry<ID: Hashable>(id: ID, in namespace: Namespace.ID) -> some View { self }
}

/// UNDOCUMENTED here: symbols come and go without their effect.
public struct SymbolEffectTransition: Transition {
  public static var properties: TransitionProperties { TransitionProperties(hasMotion: false) }
  public init() { _apxGap("the transition symbolEffect") }
  public func body(content: Content, phase: TransitionPhase) -> some View { content }
}
extension Transition where Self == SymbolEffectTransition { public static var symbolEffect: SymbolEffectTransition { SymbolEffectTransition() } }
#endif
