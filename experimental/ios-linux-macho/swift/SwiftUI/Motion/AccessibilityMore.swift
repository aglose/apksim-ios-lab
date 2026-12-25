// What else a view tells an assistive technology: the data of a chart, details, and that it stands for another control. The kit and the module
// Accessibility have the values; what asks for them here is a test.
#if canImport(UIKit)
import Accessibility
import CoreGraphics
import Foundation
import UIKit

extension View {
  /// Sets something on the view that speaks for this one, again with each change.
  nonisolated func _apxSaying(_ f: @escaping (_ApxNode, _ApxSaysView) -> Void) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
    var m = AccessibilityAttachmentModifier()
    m.extra = [f]
    return ModifiedContent(content: self, modifier: m)
  }
}

// MARK: Charts

public protocol AXChartDescriptorRepresentable {
  func makeChartDescriptor() -> AXChartDescriptor
  func updateChartDescriptor(_ descriptor: AXChartDescriptor)
}
extension AXChartDescriptorRepresentable { public func updateChartDescriptor(_ descriptor: AXChartDescriptor) {} }
extension _ApxSaysView: AXChart {
  var accessibilityChartDescriptor: AXChartDescriptor? { get { chart as? AXChartDescriptor } set { chart = newValue } }
}
extension View {
  /// One descriptor for as long as the view is there, which the app brings up to date.
  nonisolated public func accessibilityChartDescriptor<R: AXChartDescriptorRepresentable>(_ representable: R) -> some View {
    _apxSaying { _, v in
      let c = v.accessibilityChartDescriptor ?? representable.makeChartDescriptor()
      representable.updateChartDescriptor(c); v.accessibilityChartDescriptor = c
    }
  }
}

// MARK: Details

extension _ApxSaysView: AXCustomContentProvider {
  /// Those of the modifiers inside, then its own: each of them has one.
  private var all: [(key: String, content: AnyObject?)] {
    var r = subviews.count == 1 ? (subviews[0] as? _ApxSaysView)?.all ?? [] : []
    for d in details { if let i = r.firstIndex(where: { $0.key == d.key }) { if d.content == nil { r.remove(at: i) } else { r[i] = d } } else if d.content != nil { r.append(d) } }
    return r
  }
  var accessibilityCustomContent: [AXCustomContent]? {
    get { let a = all.compactMap { $0.content as? AXCustomContent }; return a.isEmpty ? nil : a }
    set { details = (newValue ?? []).map { ($0.label, $0) } }
  }
}
extension View {
  /// Documented: a value for a key that is there already takes its place, and nil takes it away. The outer modifier is the later one.
  nonisolated private func _apxDetail(_ key: String?, _ label: Text, _ value: Text?, _ importance: AXCustomContent.Importance) -> ModifiedContent<Self, AccessibilityAttachmentModifier> {
    _apxSaying { n, v in
      let e = n.context.environment, l = label.string(e), c = value.map { AXCustomContent(label: l, value: $0.string(e)) }
      c?.importance = importance
      v.details = [(key ?? l, c)]
    }
  }
  nonisolated public func accessibilityCustomContent(_ key: AccessibilityCustomContentKey, _ value: Text?, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _apxDetail(key.id, key.label, value, importance) }
  nonisolated public func accessibilityCustomContent(_ key: AccessibilityCustomContentKey, _ valueKey: LocalizedStringKey, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _apxDetail(key.id, key.label, Text(valueKey), importance) }
  @_disfavoredOverload nonisolated public func accessibilityCustomContent<V: StringProtocol>(_ key: AccessibilityCustomContentKey, _ value: V, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _apxDetail(key.id, key.label, Text(value), importance) }
  nonisolated public func accessibilityCustomContent(_ label: Text, _ value: Text, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _apxDetail(nil, label, value, importance) }
  nonisolated public func accessibilityCustomContent(_ labelKey: LocalizedStringKey, _ value: Text, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _apxDetail(nil, Text(labelKey), value, importance) }
  nonisolated public func accessibilityCustomContent(_ labelKey: LocalizedStringKey, _ valueKey: LocalizedStringKey, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _apxDetail(nil, Text(labelKey), Text(valueKey), importance) }
  @_disfavoredOverload nonisolated public func accessibilityCustomContent<V: StringProtocol>(_ labelKey: LocalizedStringKey, _ value: V, importance: AXCustomContent.Importance = .default) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { _apxDetail(nil, Text(labelKey), Text(value), importance) }
}

// MARK: Another view in its place

/// Around the views of a representation, which nobody sees.
final class _ApxStandInView: _ApxBox {}
private final class _ApxStandInWrapper: _ApxWrapper { let ui = _ApxStandInView(); override var view: _ApxView? { ui } }
private struct _ApxStandIn: ViewModifier {
  typealias Body = Never
  static func _apxNode<C: View>(_ m: Self, _ c: C, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode { _ApxEachNode<Self, _ApxStandInWrapper>.make(m, c, old, cx, new: { _ApxStandInWrapper($0, $1) }, tune: { _, _ in }) }
}
extension View {
  /// UNDOCUMENTED here: one element, with what the first control of the representation is and all its texts, whatever that has beside it.
  nonisolated public func accessibilityRepresentation<V: View>(@ViewBuilder representation: () -> V) -> some View {
    let v = representation()
    var m = AccessibilityAttachmentModifier()
    m.children = .ignore; m.isRepresented = true
    return background { v.modifier(_ApxStandIn()).opacity(0).allowsHitTesting(false) }.modifier(m)
  }
}
#endif
