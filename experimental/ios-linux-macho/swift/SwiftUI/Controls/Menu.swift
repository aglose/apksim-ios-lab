// Menu and contextMenu: UIKit's menus, whose actions are read from the nodes of the content at the moment they open.
#if canImport(UIKit)
import CoreGraphics
import Foundation
import UIKit

@_silgen_name("apx_show_menu") private func showMenu(_ menu: UnsafeMutableRawPointer, _ source: UnsafeMutableRawPointer, _ chosen: @convention(block) (AnyObject) -> Void)

public struct Menu<Label: View, Content: View>: View {
  let label: Label, content: Content, primaryAction: (() -> Void)?
  nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { self.content = content(); self.label = label(); primaryAction = nil }
  nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label, primaryAction: @escaping () -> Void) { self.content = content(); self.label = label(); self.primaryAction = primaryAction }
  nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) where Label == Text { self.init(content: content) { Text(titleKey) } }
  @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) where Label == Text { self.init(content: content) { Text(title) } }
  nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content, primaryAction: @escaping () -> Void) where Label == Text { self.init(content: content, label: { Text(titleKey) }, primaryAction: primaryAction) }
  @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content, primaryAction: @escaping () -> Void) where Label == Text { self.init(content: content, label: { Text(title) }, primaryAction: primaryAction) }
  public var body: some View {
    _ApxStyledControl(MenuStyleConfiguration(label: .init(_apx: AnyView(label)), content: .init(_apx: AnyView(content)), primary: primaryAction), action: { [content, primaryAction] n in
      _ApxAction(title: _apxTitle(n), image: _apxPicture(n), isEnabled: n.context.environment.isEnabled, children: _ApxMenuTree.actions(content, n), run: primaryAction ?? {})
    }) { AnyView(DefaultMenuStyle().makeBody(configuration: $0)) }
  }
}
extension Menu where Label == SwiftUI.Label<Text, Image> {
  nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> Content) { self.init(content: content) { SwiftUI.Label(titleKey, systemImage: systemImage) } }
  @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, @ViewBuilder content: () -> Content) { self.init(content: content) { SwiftUI.Label(title, systemImage: systemImage) } }
  nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, @ViewBuilder content: () -> Content, primaryAction: @escaping () -> Void) { self.init(content: content, label: { SwiftUI.Label(titleKey, systemImage: systemImage) }, primaryAction: primaryAction) }
  @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, @ViewBuilder content: () -> Content, primaryAction: @escaping () -> Void) { self.init(content: content, label: { SwiftUI.Label(title, systemImage: systemImage) }, primaryAction: primaryAction) }
}
extension Menu where Label == MenuStyleConfiguration.Label, Content == MenuStyleConfiguration.Content {
  /// In the body of a style: the menu itself, in the style around it.
  nonisolated public init(_ configuration: MenuStyleConfiguration) { label = configuration.label; content = configuration.content; primaryAction = configuration.primary }
}

// MARK: Styles

public struct MenuStyleConfiguration {
  public struct Label: _ApxGiven { public typealias Body = Never; public let _apx: AnyView }
  public struct Content: _ApxGiven { public typealias Body = Never; public let _apx: AnyView }
  let label: Label, content: Content, primary: (() -> Void)?
}
public protocol MenuStyle {
  associatedtype Body: View
  @ViewBuilder @MainActor(unsafe) func makeBody(configuration: Configuration) -> Body
  typealias Configuration = MenuStyleConfiguration
}
/// The label as a button, in the style that buttons have there. The styles that come with it are the same on iOS.
struct _ApxMenuButton: View {
  let configuration: MenuStyleConfiguration
  @Environment(\.menuIndicatorVisibility) private var indicator
  var body: some View {
    let c = configuration
    _ApxOpens(longPress: c.primary != nil, menu: { _ApxMenuTree(c.content, $0) }) { open in
      Button(action: c.primary ?? open) {
        if indicator == .visible { HStack(spacing: 4) { c.label; Image(systemName: "chevron.down").imageScale(.small) } } else { c.label }
      }
    }
  }
}
public struct DefaultMenuStyle: MenuStyle { nonisolated public init() {}; public func makeBody(configuration: Configuration) -> some View { _ApxMenuButton(configuration: configuration) } }
public struct ButtonMenuStyle: MenuStyle { nonisolated public init() {}; public func makeBody(configuration: Configuration) -> some View { _ApxMenuButton(configuration: configuration) } }
public struct BorderlessButtonMenuStyle: MenuStyle { nonisolated public init() {}; public func makeBody(configuration: Configuration) -> some View { _ApxMenuButton(configuration: configuration).buttonStyle(BorderlessButtonStyle()) } }
extension MenuStyle where Self == DefaultMenuStyle { @_alwaysEmitIntoClient nonisolated public static var automatic: DefaultMenuStyle { DefaultMenuStyle() } }
extension MenuStyle where Self == ButtonMenuStyle { @_alwaysEmitIntoClient nonisolated public static var button: ButtonMenuStyle { ButtonMenuStyle() } }
extension MenuStyle where Self == BorderlessButtonMenuStyle { @_alwaysEmitIntoClient nonisolated public static var borderlessButton: BorderlessButtonMenuStyle { BorderlessButtonMenuStyle() } }

public struct MenuOrder: Hashable, Sendable {
  let kind: Int
  public static var automatic: MenuOrder { MenuOrder(kind: 0) }
  public static var priority: MenuOrder { MenuOrder(kind: 1) }
  public static var fixed: MenuOrder { MenuOrder(kind: 2) }
}
public struct MenuActionDismissBehavior: Hashable, Sendable {
  let kind: Int
  public static let automatic = MenuActionDismissBehavior(kind: 0), enabled = MenuActionDismissBehavior(kind: 1), disabled = MenuActionDismissBehavior(kind: 2)
}
extension EnvironmentValues {
  private enum Indicator {}
  private enum Order {}
  public var menuIndicatorVisibility: Visibility { get { self[_ApxKey(Indicator.self, .automatic)] } set { self[_ApxKey(Indicator.self, .automatic)] = newValue } }
  public var menuOrder: MenuOrder { get { self[_ApxKey(Order.self, .automatic)] } set { self[_ApxKey(Order.self, .automatic)] = newValue } }
}
extension View {
  nonisolated public func menuStyle<S: MenuStyle>(_ style: S) -> some View { modifier(_ApxStyleModifier<S, MenuStyleConfiguration>(style: style) { AnyView($0.makeBody(configuration: $1)) }) }
  nonisolated public func menuIndicator(_ visibility: Visibility) -> some View { environment(\.menuIndicatorVisibility, visibility) }
  /// Only `fixed` is what a menu does here: the first action is always at the top.
  nonisolated public func menuOrder(_ order: MenuOrder) -> some View { if order == .priority { _apxGap("View.menuOrder(.priority): the first action is at the top") }; return environment(\.menuOrder, order) }
  nonisolated public func menuActionDismissBehavior(_ behavior: MenuActionDismissBehavior) -> some View { if behavior == .disabled { _apxGap("View.menuActionDismissBehavior(.disabled): a menu always closes") }; return self }
}

// MARK: The content as UIKit's menu

/// The nodes of the content while its menu is open.
final class _ApxMenuTree {
  let root: _ApxNode, make: () -> [UIMenuElement]
  init<C: View>(_ c: C, _ n: _ApxNode) {
    let r = _ApxNode(n.context.inside)
    r.only(c, n.context.inside)
    root = r; make = { _ApxMenuTree.elements(r) }
  }
  init(_ a: @escaping () -> [_ApxAction], _ n: _ApxNode) { root = _ApxNode(n.context); make = { a().flatMap { $0.isInline ? $0.children : [$0] }.map(_ApxMenuTree.element) } }
  deinit { root.end() }
  var menu: UIMenu { UIMenu(title: "", children: make()) }

  static func actions<C: View>(_ c: C, _ n: _ApxNode) -> [_ApxAction] {
    let t = _ApxMenuTree(c, n)
    return _apxActions(t.root).map { keep($0, t) }
  }
  /// What an action does may need the nodes.
  private static func keep(_ a: _ApxAction, _ t: _ApxMenuTree) -> _ApxAction {
    var a = a
    let run = a.run
    a.run = { withExtendedLifetime(t, run) }; a.children = a.children.map { keep($0, t) }; return a
  }
  static func element(_ a: _ApxAction) -> UIMenuElement {
    let image = a.image as? UIImage
    if !a.children.isEmpty {
      return UIMenu(title: a.title, image: image, identifier: nil, options: a.isInline ? .displayInline : [], children: a.children.map(element))
    }
    let u = UIAction(title: a.title, image: image) { _ in a.run() }
    if a.isDestructive { u.attributes.insert(.destructive) }
    if !a.isEnabled { u.attributes.insert(.disabled) }
    if a.isOn == true { u.state = .on }
    return u
  }
  /// A divider begins a new group, and a section is one with its header as the title. Their nodes are of other parts of the module.
  private static func elements(_ n: _ApxNode) -> [UIMenuElement] {
    var groups: [[UIMenuElement]] = [[]]
    func walk(_ n: _ApxNode) {
      if let a = n as? _ApxActionNode { groups[groups.count - 1].append(element(a.action)); return }
      let name = "\(type(of: n))"
      if name.hasPrefix("_ApxDividerNode") { groups.append([]); return }
      if name.hasPrefix("_ApxSectionNode"), n.children.count == 3 {
        groups[groups.count - 1].append(UIMenu(title: _apxTitle(n.children[0]), options: .displayInline, children: elements(n.children[1]))); return
      }
      if n is _ApxTextNode { let u = UIAction(title: _apxTitle(n)) { _ in }; u.attributes = .disabled; groups[groups.count - 1].append(u); return }
      for c in n.children { walk(c) }
    }
    walk(n)
    groups.removeAll(where: \.isEmpty)
    return groups.count < 2 ? groups.first ?? [] : groups.map { UIMenu(title: "", options: .displayInline, children: $0) }
  }
}

/// A button, made with what opens the menu at it.
struct _ApxOpens<L: View>: View {
  typealias Body = Never
  let longPress: Bool, menu: (_ApxNode) -> _ApxMenuTree, label: (@escaping () -> Void) -> L
  init(longPress: Bool = false, menu: @escaping (_ApxNode) -> _ApxMenuTree, @ViewBuilder label: @escaping (@escaping () -> Void) -> L) { self.longPress = longPress; self.menu = menu; self.label = label }
  static func _apxNode(_ v: Self, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    let n = old as? _ApxOpensNode ?? _ApxOpensNode(cx)
    n.context = cx; n.menu = v.menu
    n.only(v.label { [unowned n] in n.open() }, cx)
    n.takeLongPress(v.longPress); return n
  }
}
final class _ApxOpensNode: _ApxNode {
  var menu: ((_ApxNode) -> _ApxMenuTree)?
  private var tree: _ApxMenuTree?, interaction: _ApxMenuInteraction?
  private var source: UIView? { var v: [UIView] = []; collect(&v); return v.first }
  func open() {
    guard isAlive, context.environment.isEnabled, let t = menu?(self), let v = source, v.window != nil else { return }
    tree = t
    withExtendedLifetime(t.menu) { m in showMenu(Unmanaged.passUnretained(m).toOpaque(), Unmanaged.passUnretained(v).toOpaque()) { _ in } }
  }
  func takeLongPress(_ on: Bool) {
    if !on { interaction?.remove(); interaction = nil; return }
    if interaction != nil { return }
    let i = _ApxMenuInteraction { [weak self] in guard let self, self.isAlive, self.context.environment.isEnabled else { return nil }; self.tree = self.menu?(self); return self.tree }
    interaction = i
    context.host.after(.appear) { [weak self] in if let self, self.isAlive { self.source?.addInteraction(i.interaction) } }
  }
  override func end() { interaction?.remove(); interaction = nil; tree = nil; super.end() }
}
/// Asks for the menu when the finger has been down long enough.
final class _ApxMenuInteraction: NSObject, UIContextMenuInteractionDelegate {
  private let tree: () -> _ApxMenuTree?
  /// Where the finger is, in the view that has the interaction.
  private(set) var at = CGPoint.zero
  var preview: (() -> UIViewController?)?
  private(set) lazy var interaction = UIContextMenuInteraction(delegate: self)
  init(_ t: @escaping () -> _ApxMenuTree?) { tree = t }
  func remove() { interaction.view?.removeInteraction(interaction) }
  func contextMenuInteraction(_ i: UIContextMenuInteraction, configurationForMenuAtLocation p: CGPoint) -> UIContextMenuConfiguration? {
    at = p
    guard let t = tree() else { return nil }
    let m = t.menu
    if m.children.isEmpty { return nil }                                         // documented: an empty menu turns it off
    return UIContextMenuConfiguration(identifier: nil, previewProvider: preview, actionProvider: { _ in m })
  }
}

// MARK: contextMenu

public struct ContextMenu<MenuItems: View> {
  let items: MenuItems
  nonisolated public init(@ViewBuilder menuItems: () -> MenuItems) { items = menuItems() }
}
struct _ApxContextMenuModifier<M: View, P: View>: ViewModifier {
  typealias Body = Never
  let items: M?, preview: P?
  static func _apxNode<C: View>(_ m: Self, _ c: C, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    _ApxEachNode<Self, _ApxContextMenuWrapper>.make(m, c, old, cx, new: { _ApxContextMenuWrapper($0, $1) }, tune: { w, m in
      w.tree = { [unowned w] in m.items.map { _ApxMenuTree($0, w) } }
      w.preview = m.preview.map { p in { UIHostingController(rootView: p) } }
    })
  }
}
final class _ApxContextMenuWrapper: _ApxWrapper {
  var tree: () -> _ApxMenuTree? = { nil }
  var preview: (() -> UIViewController)? { didSet { interaction?.preview = preview.map { p in { p() } } } }
  private var interaction: _ApxMenuInteraction?, open: _ApxMenuTree?
  private let area = UIView()
  override var view: _ApxView? { area }
  override init(_ e: _ApxNode, _ cx: _ApxContext) {
    super.init(e, cx)
    let i = _ApxMenuInteraction { [weak self] in guard let self, self.isAlive, self.context.environment.isEnabled else { return nil }; self.open = self.tree(); return self.open }
    interaction = i; area.addInteraction(i.interaction)
  }
}
/// `textSelection`: a long press on a text offers to copy all of it, as on an iPhone, where a Text cannot be selected in part.
struct _ApxCopyModifier: ViewModifier {
  typealias Body = Never
  static func _apxNode<C: View>(_ m: Self, _ c: C, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    _ApxEachNode<Self, _ApxCopyWrapper>.make(m, c, old, cx, new: { _ApxCopyWrapper($0, $1) }, tune: { _, _ in })
  }
}
final class _ApxCopyWrapper: _ApxWrapper {
  private var interaction: _ApxMenuInteraction?, open: _ApxMenuTree?
  private let area = UIView()
  override var view: _ApxView? { area }
  override init(_ e: _ApxNode, _ cx: _ApxContext) {
    super.init(e, cx)
    let i = _ApxMenuInteraction { [weak self] in
      guard let self, self.isAlive, let i = self.interaction, let t = self.text(self.inside, i.at) else { return nil }
      let words = _apxTitle(t)
      self.open = words.isEmpty ? nil : _ApxMenuTree({ [_ApxAction(title: "Copy") { UIPasteboard.general.string = words }] }, self)
      return self.open
    }
    interaction = i; area.addInteraction(i.interaction)
  }
  private func text(_ n: _ApxNode, _ p: CGPoint) -> _ApxNode? {
    if let l = n as? _ApxLabel { return n.context.environment.textSelectable && l.ui.isDescendant(of: area) && l.ui.convert(l.ui.bounds, to: area).contains(p) ? n : nil }
    if let w = n as? _ApxWrapper { return text(w.inside, p) }
    for c in n.children { if let t = text(c, p) { return t } }
    return nil
  }
}
extension View {
  nonisolated public func contextMenu<M: View>(@ViewBuilder menuItems: () -> M) -> some View { modifier(_ApxContextMenuModifier<M, EmptyView>(items: menuItems(), preview: nil)) }
  nonisolated public func contextMenu<M: View, P: View>(@ViewBuilder menuItems: () -> M, @ViewBuilder preview: () -> P) -> some View { modifier(_ApxContextMenuModifier(items: menuItems(), preview: preview())) }
  nonisolated public func contextMenu<M: View>(_ contextMenu: ContextMenu<M>?) -> some View { modifier(_ApxContextMenuModifier<M, EmptyView>(items: contextMenu?.items, preview: nil)) }
}
#endif
