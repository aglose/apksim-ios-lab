// SwiftUI in UIKit: a hosting view, and the controller that apps make and subclass.
#if canImport(UIKit)
import CoreGraphics
import Foundation
import UIKit

open class _UIHostingView<Content: View>: UIView {
  var _rootView: Content
  private(set) var host: _ApxHost!
  private var shown: (CGSize, UIEdgeInsets)?
  /// What a scene, a row or a page gives to its content.
  var given = EnvironmentValues() { didSet { shownEnvironment = nil } }
  private var shownEnvironment: EnvironmentValues?
  var keepsToSafeArea = true { didSet { if keepsToSafeArea != oldValue { shown = nil; setNeedsLayout() } } }

  public required init(rootView: Content) {
    _rootView = rootView
    super.init(frame: .zero)
    host = _ApxHost(self, _ApxUIKit.shared, bounds: { [unowned self] in self.content })
  }
  public required init?(coder: NSCoder) { fatalError("a _UIHostingView has no view to show when it comes out of a nib") }
  var rootView: Content { get { _rootView } set { _rootView = newValue; if shown != nil || host.root != nil { show() } } }

  private var content: CGRect {
    let b = bounds, i = keepsToSafeArea ? safeAreaInsets : .zero
    return CGRect(x: b.minX + i.left, y: b.minY + i.top, width: max(0, b.width - i.left - i.right), height: max(0, b.height - i.top - i.bottom))
  }
  private var environment: EnvironmentValues {
    if let shownEnvironment { return shownEnvironment }     // the same object, so that what is the same is skipped
    var e = given
    e.take(traitCollection)
    shownEnvironment = e; return e
  }
  func show() { host.set(_rootView, environment) }
  /// Makes the tree before the view is on the screen.
  func make() { start() }
  private func start() { if shown == nil && host.root == nil { show() } }
  open override func layoutSubviews() {
    super.layoutSubviews()
    let now = (bounds.size, safeAreaInsets)
    if shown == nil { shown = now; show(); host.boundsChanged() } else if shown!.0 != now.0 || shown!.1 != now.1 { shown = now; host.boundsChanged() }
    host.flush()                                                // in the commit that this layout is a part of
  }
  open override func safeAreaInsetsDidChange() { super.safeAreaInsetsDidChange(); setNeedsLayout() }
  open override func traitCollectionDidChange(_ old: UITraitCollection?) {
    super.traitCollectionDidChange(old)
    if shownEnvironment != nil { shownEnvironment = nil; show() }
  }
  open override func sizeThatFits(_ size: CGSize) -> CGSize { start(); return host.sizeThatFits(ProposedViewSize(size)) }
  open override var intrinsicContentSize: CGSize { start(); return host.sizeThatFits(.unspecified) }
}
@frozen public struct SafeAreaRegions: OptionSet, Sendable {
  public let rawValue: UInt
  @inlinable public init(rawValue: UInt) { self.rawValue = rawValue }
  public static let all = SafeAreaRegions(rawValue: .max)
  public static let container = SafeAreaRegions(rawValue: 1)
  public static let keyboard = SafeAreaRegions(rawValue: 2)
}
public struct UIHostingControllerSizingOptions: OptionSet, Sendable {
  public let rawValue: Int
  public init(rawValue: Int) { self.rawValue = rawValue }
  public static let preferredContentSize = UIHostingControllerSizingOptions(rawValue: 1)
  public static let intrinsicContentSize = UIHostingControllerSizingOptions(rawValue: 2)
}

open class UIHostingController<Content: View>: UIViewController {
  private var root: Content
  private var content: _UIHostingView<Content>? { viewIfLoaded as? _UIHostingView<Content> }
  var page: _UIHostingView<Content>? { loadViewIfNeeded(); return content }
  var host: _ApxHost? { content?.host }
  let bars = _ApxPageBars()
  /// See `_UIHostingView.given`.
  var given = EnvironmentValues() { didSet { content?.given = given } }

  public init(rootView: Content) { root = rootView; super.init(nibName: nil, bundle: nil) }
  public init?(coder aDecoder: NSCoder, rootView: Content) { root = rootView; super.init(coder: aDecoder) }
  @objc public required dynamic init?(coder aDecoder: NSCoder) { fatalError("init(coder:) must be implemented in a subclass and call super.init(coder:, rootView:)") }

  open var rootView: Content { get { root } set { root = newValue; content?.rootView = newValue } }
  open override func loadView() {
    let v = _UIHostingView(rootView: root)
    v.given = given
    v.backgroundColor = .systemBackground
    v.host.controller = self
    v.keepsToSafeArea = safeAreaRegions.contains(.container)
    v.host.updated = { [weak self] in self?.pageUpdated() }
    view = v
  }
  final public var safeAreaRegions: SafeAreaRegions = .all { didSet { content?.keepsToSafeArea = safeAreaRegions.contains(.container) } }
  public var sizingOptions: UIHostingControllerSizingOptions = [] { didSet { pageUpdated() } }
  /// After each update of the screen.
  func pageUpdated() {
    guard let v = content else { return }
    bars.read(v.host, self)
    if sizingOptions.contains(.preferredContentSize) { let s = v.intrinsicContentSize; if s != preferredContentSize { preferredContentSize = s } }
    if sizingOptions.contains(.intrinsicContentSize) { v.invalidateIntrinsicContentSize() }
  }
  open override var prefersStatusBarHidden: Bool { bars.look.hidesStatusBar ?? super.prefersStatusBarHidden }
  public func sizeThatFits(in size: CGSize) -> CGSize { loadViewIfNeeded(); return content?.sizeThatFits(size) ?? .zero }
  @available(*, deprecated) public func _render(seconds: Double) { content?.layoutIfNeeded() }
}
#endif
