// Dragging things within the app: a long press lifts a view, the drop goes to the view under the finger. The kit here has no drag of its own.
#if canImport(UIKit)
import CoreGraphics
import CoreTransferable
import Foundation
import UIKit
import UniformTypeIdentifiers

public struct DropInfo {
  public let location: CGPoint
  let items: [NSItemProvider]
  public func hasItemsConforming(to contentTypes: [UTType]) -> Bool { !itemProviders(for: contentTypes).isEmpty }
  public func itemProviders(for contentTypes: [UTType]) -> [NSItemProvider] { _apxTaken(items, contentTypes) }
}
private func _apxTaken(_ items: [NSItemProvider], _ types: [UTType]) -> [NSItemProvider] { items.filter { i in types.contains { i.hasItemConformingToTypeIdentifier($0.identifier) } } }
public enum DropOperation: Hashable, Sendable { case cancel, forbidden, copy, move }
public struct DropProposal: Sendable { public let operation: DropOperation; public init(operation: DropOperation) { self.operation = operation } }
@MainActor @preconcurrency public protocol DropDelegate {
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

/// What is dragged. `value`: as the app gave it, for a destination that wants just that type.
struct _ApxDragged { var provider: NSItemProvider, value: Any? }
/// What a destination does. Points are its own.
struct _ApxDrop {
  var accepts: ([_ApxDragged]) -> Bool, enter: ([_ApxDragged], CGPoint) -> Void = { _, _ in }, move: ([_ApxDragged], CGPoint) -> Bool = { _, _ in true }
  var exit: ([_ApxDragged], CGPoint) -> Void = { _, _ in }, perform: ([_ApxDragged], CGPoint) -> Void
}
final class _ApxDropWrapper: _ApxWrapper {
  let ui = _ApxTouchView()
  var drop: _ApxDrop?
  nonisolated(unsafe) static let all = NSHashTable<_ApxDropWrapper>.weakObjects()
  override init(_ e: _ApxNode, _ cx: _ApxContext) { super.init(e, cx); Self.all.add(self) }
  override var view: _ApxView? { ui }
  override func end() { Self.all.remove(self); drop = nil; super.end() }
}
struct _ApxDropModifier: ViewModifier {
  typealias Body = Never
  var drop: _ApxDrop
  static func _apxNode<C: View>(_ m: Self, _ c: C, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    _ApxEachNode<Self, _ApxDropWrapper>.make(m, c, old, cx, new: { _ApxDropWrapper($0, $1) }, tune: { w, m in w.drop = cx.environment.isEnabled ? m.drop : nil })
  }
}
final class _ApxDragWrapper: _ApxWrapper {
  let ui = _ApxTouchView(), press = UILongPressGestureRecognizer()
  var make: () -> _ApxDragged? = { nil }
  private var items: [_ApxDragged] = [], over: _ApxDropWrapper?, lifted: UIView?, isAllowed = true
  override init(_ e: _ApxNode, _ cx: _ApxContext) { super.init(e, cx); press.addTarget(self, action: #selector(go)); ui.addGestureRecognizer(press) }
  override var view: _ApxView? { ui }
  override func end() { if isAlive { press.isEnabled = false; ui.removeGestureRecognizer(press); finish() }; super.end() }
  private func finish() { lifted?.removeFromSuperview(); lifted = nil; items = []; over = nil }
  @objc private func go() {
    let p = press.location(in: nil)
    switch press.state {
    case .began:
      guard let i = make() else { return }
      items = [i]
      if let w = ui.window, let s = ui.snapshotView(afterScreenUpdates: false) { s.isUserInteractionEnabled = false; s.alpha = 0.8; s.accessibilityElementsHidden = true; w.addSubview(s); lifted = s }
      moved(p)
    case .changed: if !items.isEmpty { moved(p) }
    case .ended:
      if !items.isEmpty { moved(p); let o = over, i = items; if let o, isAllowed { o.drop?.perform(i, o.ui.convert(p, from: nil)) } else { o?.drop?.exit(i, p) } }
      finish()
    default: if let o = over { o.drop?.exit(items, o.ui.convert(p, from: nil)) }; finish()
    }
  }
  private func moved(_ p: CGPoint) {
    lifted?.center = p
    let under = _ApxDropWrapper.all.allObjects.filter { w in w.ui.window != nil && w.ui.window === ui.window && w.ui.bounds.contains(w.ui.convert(p, from: nil)) && w.drop?.accepts(items) == true }
    let to = under.first { a in !under.contains { $0 !== a && $0.ui.isDescendant(of: a.ui) } }
    if to !== over { if let o = over { o.drop?.exit(items, o.ui.convert(p, from: nil)) }; over = to; if let to { to.drop?.enter(items, to.ui.convert(p, from: nil)) } }
    isAllowed = to.map { $0.drop?.move(items, $0.ui.convert(p, from: nil)) ?? false } ?? false
  }
}
struct _ApxDragModifier: ViewModifier {
  typealias Body = Never
  var make: () -> _ApxDragged?
  static func _apxNode<C: View>(_ m: Self, _ c: C, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    _ApxEachNode<Self, _ApxDragWrapper>.make(m, c, old, cx, new: { _ApxDragWrapper($0, $1) }, tune: { w, m in w.make = m.make; w.press.isEnabled = cx.environment.isEnabled })
  }
}

private func provider<T: Transferable>(_ v: T) -> NSItemProvider {
  let p = NSItemProvider()
  for part in T.transferRepresentation._apxParts() as Any as? [_ApxTransferPart<T>] ?? [] where part.isOffered(v) {
    guard let export = part.export else { continue }
    p.registerDataRepresentation(forTypeIdentifier: part.type.identifier, visibility: .all) { done in
      nonisolated(unsafe) let v = v, done = done
      Task { do { done(try await export(v), nil) } catch { done(nil, error) } }
      return nil
    }
  }
  return p
}
private func types<T: Transferable>(_: T.Type) -> [_ApxTransferPart<T>] { (T.transferRepresentation._apxParts() as Any as? [_ApxTransferPart<T>] ?? []).filter { $0.import != nil } }
private func load<T: Transferable>(_ i: _ApxDragged, _ done: @escaping (T?) -> Void) {
  if let v = i.value as? T { done(v); return }
  guard let part = types(T.self).first(where: { i.provider.hasItemConformingToTypeIdentifier($0.type.identifier) }) else { done(nil); return }
  _ = i.provider.loadDataRepresentation(forTypeIdentifier: part.type.identifier) { data, _ in
    nonisolated(unsafe) let done = done
    guard let data else { _apxOnMain { done(nil) }; return }
    Task { nonisolated(unsafe) let v = try? await part.import!(data); _apxOnMain { done(v) } }
  }
}

extension View {
  nonisolated public func onDrag(_ data: @escaping () -> NSItemProvider) -> some View { modifier(_ApxDragModifier { _ApxDragged(provider: data(), value: nil) }) }
  /// UNDOCUMENTED here: what is lifted is the view itself, not the preview.
  nonisolated public func onDrag<V: View>(_ data: @escaping () -> NSItemProvider, @ViewBuilder preview: () -> V) -> some View { _apxGap("the preview of a drag"); return onDrag(data) }
  nonisolated public func draggable<T: Transferable>(_ payload: @autoclosure @escaping () -> T) -> some View { modifier(_ApxDragModifier { let v = payload(); return _ApxDragged(provider: provider(v), value: v) }) }
  nonisolated public func draggable<V: View, T: Transferable>(_ payload: @autoclosure @escaping () -> T, @ViewBuilder preview: () -> V) -> some View { _apxGap("the preview of a drag"); return draggable(payload()) }

  nonisolated public func onDrop(of supportedContentTypes: [UTType], isTargeted: Binding<Bool>?, perform action: @escaping ([NSItemProvider]) -> Bool) -> some View { onDrop(of: supportedContentTypes, isTargeted: isTargeted) { i, _ in action(i) } }
  nonisolated public func onDrop(of supportedContentTypes: [UTType], isTargeted: Binding<Bool>?, perform action: @escaping (_ providers: [NSItemProvider], _ location: CGPoint) -> Bool) -> some View {
    modifier(_ApxDropModifier(drop: _ApxDrop(accepts: { !_apxTaken($0.map(\.provider), supportedContentTypes).isEmpty }, enter: { _, _ in isTargeted?.wrappedValue = true }, exit: { _, _ in isTargeted?.wrappedValue = false },
                                             perform: { i, p in _ = action(_apxTaken(i.map(\.provider), supportedContentTypes), p); isTargeted?.wrappedValue = false })))
  }
  nonisolated public func onDrop(of supportedContentTypes: [UTType], delegate: any DropDelegate) -> some View {
    func info(_ i: [_ApxDragged], _ p: CGPoint) -> DropInfo { DropInfo(location: p, items: i.map(\.provider)) }
    return modifier(_ApxDropModifier(drop: _ApxDrop(
      accepts: { i in MainActor.assumeIsolated { !_apxTaken(i.map(\.provider), supportedContentTypes).isEmpty && delegate.validateDrop(info: info(i, .zero)) } },
      enter: { i, p in MainActor.assumeIsolated { delegate.dropEntered(info: info(i, p)) } },
      move: { i, p in MainActor.assumeIsolated { let o = delegate.dropUpdated(info: info(i, p))?.operation; return o != .cancel && o != .forbidden } },
      exit: { i, p in MainActor.assumeIsolated { delegate.dropExited(info: info(i, p)) } }, perform: { i, p in MainActor.assumeIsolated { _ = delegate.performDrop(info: info(i, p)) } })))
  }
  nonisolated public func dropDestination<T: Transferable>(for payloadType: T.Type = T.self, action: @escaping (_ items: [T], _ location: CGPoint) -> Bool, isTargeted: @escaping (Bool) -> Void = { _ in }) -> some View {
    modifier(_ApxDropModifier(drop: _ApxDrop(
      accepts: { $0.contains { i in i.value is T || types(T.self).contains { i.provider.hasItemConformingToTypeIdentifier($0.type.identifier) } } }, enter: { _, _ in isTargeted(true) }, exit: { _, _ in isTargeted(false) },
      perform: { items, p in
        var got: [T] = [], left = items.count
        for i in items { load(i) { (v: T?) in if let v { got.append(v) }; left -= 1; if left == 0 && !got.isEmpty { _ = action(got, p) } } }
        isTargeted(false)
      })))
  }
}
#endif
