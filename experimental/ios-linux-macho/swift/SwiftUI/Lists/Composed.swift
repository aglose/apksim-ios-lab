// Views of rows and lists that are made of others: badges, LabeledContent, DisclosureGroup, OutlineGroup, ContentUnavailableView.
#if canImport(UIKit)
import CoreGraphics
import Foundation
import UIKit

// MARK: badge

/// Rows of a List read it, and what makes a tab bar.
enum _ApxBadgeKey: _ViewTraitKey { static var defaultValue: _ApxBadge? { nil } }
struct _ApxBadge { let text: Text }
public struct BadgeProminence: Hashable, Sendable {
  enum Kind { case decreased, standard, increased }
  let kind: Kind
  public static let decreased = BadgeProminence(kind: .decreased), standard = BadgeProminence(kind: .standard), increased = BadgeProminence(kind: .increased)
}
extension EnvironmentValues { private enum Badge {}; public var badgeProminence: BadgeProminence { get { self[_ApxKey(Badge.self, .standard)] } set { self[_ApxKey(Badge.self, .standard)] = newValue } } }
extension View {
  /// Zero shows none, as documented.
  nonisolated public func badge(_ count: Int) -> some View { _trait(_ApxBadgeKey.self, count == 0 ? nil : _ApxBadge(text: Text(verbatim: "\(count)"))) }
  nonisolated public func badge(_ label: Text?) -> some View { _trait(_ApxBadgeKey.self, label.map(_ApxBadge.init)) }
  nonisolated public func badge(_ key: LocalizedStringKey?) -> some View { badge(key.map { Text($0) }) }
  @_disfavoredOverload nonisolated public func badge<S: StringProtocol>(_ label: S?) -> some View { badge(label.map { Text($0) }) }
  nonisolated public func badgeProminence(_ prominence: BadgeProminence) -> some View { environment(\.badgeProminence, prominence) }
}

// MARK: LabeledContent

/// A view of a style's configuration, whose content somebody else made.
struct _ApxGivenView: View { let view: AnyView; typealias Body = Never
  static func _apxNode(_ v: Self, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode { AnyView._apxNode(v.view, old, cx) }
}
public struct LabeledContent<Label, Content> { var label: Label, content: Content }
public struct LabeledContentStyleConfiguration {
  public struct Label: View { let _apx: AnyView; public var body: some View { _ApxGivenView(view: _apx) } }
  public struct Content: View { let _apx: AnyView; public var body: some View { _ApxGivenView(view: _apx) } }
  public let label: Label
  public let content: Content
}
extension LabeledContent: View where Label: View, Content: View { public var body: some View { _ApxLabeled(label: AnyView(label), content: AnyView(content)) } }
private struct _ApxLabeled: View {
  let label: AnyView, content: AnyView
  @Environment(\.labeledStyling) private var styling
  var body: some View {
    let c = LabeledContentStyleConfiguration(label: .init(_apx: label), content: .init(_apx: content))
    if let styling { styling.body(c).environment(\.labeledStyling, nil) } else { _ApxLabeledRow(label: c.label, content: c.content) }
  }
}
/// UNDOCUMENTED: the label at the leading side, the content in the secondary style at the trailing one; outside of lists too.
private struct _ApxLabeledRow: View {
  let label: LabeledContentStyleConfiguration.Label, content: LabeledContentStyleConfiguration.Content
  var body: some View {
    HStack { label; Spacer(minLength: 8); content.foregroundStyle(Color.secondary).multilineTextAlignment(.trailing) }
  }
}
final class _ApxLabeledStyling { let body: (LabeledContentStyleConfiguration) -> AnyView; init(_ f: @escaping (LabeledContentStyleConfiguration) -> AnyView) { body = f } }
extension EnvironmentValues { private enum Labeled {}; var labeledStyling: _ApxLabeledStyling? { get { self[_ApxKey(Labeled.self, nil)] } set { self[_ApxKey(Labeled.self, nil)] = newValue } } }
public struct AutomaticLabeledContentStyle: LabeledContentStyle { public init() {}; public func makeBody(configuration: Configuration) -> some View { _ApxLabeledRow(label: configuration.label, content: configuration.content) } }
extension LabeledContentStyle where Self == AutomaticLabeledContentStyle { public static var automatic: AutomaticLabeledContentStyle { AutomaticLabeledContentStyle() } }
/// A style's own @Environment and @State belong to a view.
private struct _ApxLabeledStyled<S: LabeledContentStyle>: View {
  let style: S, configuration: LabeledContentStyleConfiguration
  typealias Body = Never
  static func _apxNode(_ v: Self, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    let n = old as? _ApxStyledNode ?? _ApxStyledNode(cx)
    n.context = cx; n.make = { n in var s = v.style; _apxAttachProperties(of: &s, n); return AnyView(s.makeBody(configuration: v.configuration)) }
    n.update(); return n
  }
}
final class _ApxStyledNode: _ApxNode { var make: ((_ApxNode) -> AnyView)?; override func update() { only(_apxTracking(self) { make!(self) }, context) } }
private struct _ApxLabeledStyleModifier<S: LabeledContentStyle>: ViewModifier {
  typealias Body = Never
  let style: S
  static func _apxNode<C: View>(_ m: Self, _ c: C, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    _ApxEnvironmentNode.make(m, c, old, cx) { $0.labeledStyling = _ApxLabeledStyling { c in AnyView(_ApxLabeledStyled(style: m.style, configuration: c)) } }
  }
}
extension View { nonisolated public func labeledContentStyle<S: LabeledContentStyle>(_ style: S) -> some View { modifier(_ApxLabeledStyleModifier(style: style)) } }
extension LabeledContent where Label: View, Content: View {
  nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { self.content = content(); self.label = label() }
}
extension LabeledContent where Label == Text, Content: View {
  nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) { self.content = content(); label = Text(titleKey) }
  @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) { self.content = content(); label = Text(title) }
}
extension LabeledContent where Label == Text, Content == Text {
  nonisolated public init<S: StringProtocol>(_ titleKey: LocalizedStringKey, value: S) { label = Text(titleKey); content = Text(value) }
  @_disfavoredOverload nonisolated public init<S1: StringProtocol, S2: StringProtocol>(_ title: S1, value: S2) { label = Text(title); content = Text(value) }
  nonisolated public init<F: FormatStyle>(_ titleKey: LocalizedStringKey, value: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String { label = Text(titleKey); content = Text(value, format: format) }
  @_disfavoredOverload nonisolated public init<S: StringProtocol, F: FormatStyle>(_ title: S, value: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String { label = Text(title); content = Text(value, format: format) }
}
extension LabeledContent where Label == LabeledContentStyleConfiguration.Label, Content == LabeledContentStyleConfiguration.Content {
  nonisolated public init(_ configuration: LabeledContentStyleConfiguration) { label = configuration.label; content = configuration.content }
}

// MARK: DisclosureGroup, OutlineGroup

public struct DisclosureGroup<Label: View, Content: View>: View {
  var isExpanded: Binding<Bool>?, label: Label, content: () -> Content
  @State private var isOpen = false
  @Environment(\.disclosureStyling) private var styling
  @Environment(\.listLook) private var list
  public var body: some View {
    let on = isExpanded ?? $isOpen
    let c = DisclosureGroupStyleConfiguration(label: .init(_apx: AnyView(label)), content: .init(_apx: AnyView(_ApxLater(content: content))), isExpanded: on)
    if let styling { styling.body(c).environment(\.disclosureStyling, nil) } else if list != nil { _ApxDisclosureRows(configuration: c) } else { VStack(alignment: .leading) { _ApxDisclosureRows(configuration: c) } }
  }
}
private struct _ApxLater<C: View>: View { let content: () -> C; var body: some View { content() } }
/// The label is a row, and what it discloses are rows below it, a step further in.
private struct _ApxDisclosureRows: View {
  let configuration: DisclosureGroupStyleConfiguration
  @Environment(\.listLook) private var list
  var body: some View {
    let isOn = configuration.isExpanded
    Button(action: { withAnimation { configuration.isExpanded.toggle() } }) {
      HStack {
        configuration.label.foregroundStyle(Color.primary)
        Spacer(minLength: 8)
        Image(systemName: isOn ? "chevron.down" : "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.accentColor)
      }
    }
    if isOn { if list != nil { configuration.content.padding(.leading, 20) } else { configuration.content } }
  }
}
public struct DisclosureGroupStyleConfiguration {
  public struct Label: View { let _apx: AnyView; public var body: some View { _ApxGivenView(view: _apx) } }
  public struct Content: View { let _apx: AnyView; public var body: some View { _ApxGivenView(view: _apx) } }
  public let label: Label
  public let content: Content
  @Binding public var isExpanded: Bool
}
final class _ApxDisclosureStyling { let body: (DisclosureGroupStyleConfiguration) -> AnyView; init(_ f: @escaping (DisclosureGroupStyleConfiguration) -> AnyView) { body = f } }
extension EnvironmentValues { private enum Disclosure {}; var disclosureStyling: _ApxDisclosureStyling? { get { self[_ApxKey(Disclosure.self, nil)] } set { self[_ApxKey(Disclosure.self, nil)] = newValue } } }
public struct AutomaticDisclosureGroupStyle: DisclosureGroupStyle { public init() {}; public func makeBody(configuration: Configuration) -> some View { _ApxDisclosureRows(configuration: configuration) } }
extension DisclosureGroupStyle where Self == AutomaticDisclosureGroupStyle { public static var automatic: AutomaticDisclosureGroupStyle { AutomaticDisclosureGroupStyle() } }
private struct _ApxDisclosureStyled<S: DisclosureGroupStyle>: View {
  let style: S, configuration: DisclosureGroupStyleConfiguration
  typealias Body = Never
  static func _apxNode(_ v: Self, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    let n = old as? _ApxStyledNode ?? _ApxStyledNode(cx)
    n.context = cx; n.make = { n in var s = v.style; _apxAttachProperties(of: &s, n); return AnyView(s.makeBody(configuration: v.configuration)) }
    n.update(); return n
  }
}
private struct _ApxDisclosureStyleModifier<S: DisclosureGroupStyle>: ViewModifier {
  typealias Body = Never
  let style: S
  static func _apxNode<C: View>(_ m: Self, _ c: C, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    _ApxEnvironmentNode.make(m, c, old, cx) { $0.disclosureStyling = _ApxDisclosureStyling { c in AnyView(_ApxDisclosureStyled(style: m.style, configuration: c)) } }
  }
}
extension View { nonisolated public func disclosureGroupStyle<S: DisclosureGroupStyle>(_ style: S) -> some View { modifier(_ApxDisclosureStyleModifier(style: style)) } }
extension DisclosureGroup {
  nonisolated public init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) { self.init(nil, label(), content) }
  nonisolated public init(isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content, @ViewBuilder label: () -> Label) { self.init(isExpanded, label(), content) }
  nonisolated init(_ on: Binding<Bool>?, _ l: Label, _ c: @escaping () -> Content) { isExpanded = on; label = l; content = c; _isOpen = State(initialValue: false) }
}
extension DisclosureGroup where Label == Text {
  nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) { self.init(nil, Text(titleKey), content) }
  nonisolated public init(_ titleKey: LocalizedStringKey, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) { self.init(isExpanded, Text(titleKey), content) }
  @_disfavoredOverload public init<S: StringProtocol>(_ label: S, @ViewBuilder content: @escaping () -> Content) { self.init(nil, Text(label), content) }
  @_disfavoredOverload public init<S: StringProtocol>(_ label: S, isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> Content) { self.init(isExpanded, Text(label), content) }
}

public struct OutlineSubgroupChildren: View { let _apx: AnyView; public var body: some View { _ApxGivenView(view: _apx) } }
/// A tree of data: an element with children is a DisclosureGroup, another one its row.
public struct OutlineGroup<Data: RandomAccessCollection, ID: Hashable, Parent, Leaf, Subgroup> {
  let data: Data, id: KeyPath<Data.Element, ID>, children: (Data.Element) -> Data?, row: (Data.Element) -> Leaf
}
extension OutlineGroup: View where Parent: View, Leaf: View, Subgroup: View {
  public var body: some View {
    ForEach(data, id: id) { e in
      if let c = children(e) {
        DisclosureGroup(nil, row(e)) { OutlineSubgroupChildren(_apx: AnyView(OutlineGroup(data: c, id: id, children: children, row: row))) }
      } else { row(e) }
    }
  }
}
extension OutlineGroup where Parent: View, Parent == Leaf, Subgroup == DisclosureGroup<Parent, OutlineSubgroupChildren> {
  public init<DataElement: Identifiable>(_ data: Data, children: KeyPath<DataElement, Data?>, @ViewBuilder content: @escaping (DataElement) -> Leaf) where ID == DataElement.ID, DataElement == Data.Element {
    self.init(data: data, id: \.id, children: { $0[keyPath: children] }, row: content)
  }
  public init<DataElement>(_ data: Data, id: KeyPath<DataElement, ID>, children: KeyPath<DataElement, Data?>, @ViewBuilder content: @escaping (DataElement) -> Leaf) where DataElement == Data.Element {
    self.init(data: data, id: id, children: { $0[keyPath: children] }, row: content)
  }
  public init<DataElement: Identifiable>(_ root: DataElement, children: KeyPath<DataElement, Data?>, @ViewBuilder content: @escaping (DataElement) -> Leaf) where ID == DataElement.ID, DataElement == Data.Element, Data: RangeReplaceableCollection {
    self.init(data: Data([root]), id: \.id, children: { $0[keyPath: children] }, row: content)
  }
}
extension List where SelectionValue == Never {
  public init<Data: RandomAccessCollection, RowContent: View>(_ data: Data, children: KeyPath<Data.Element, Data?>, @ViewBuilder rowContent: @escaping (Data.Element) -> RowContent)
    where Content == OutlineGroup<Data, Data.Element.ID, RowContent, RowContent, DisclosureGroup<RowContent, OutlineSubgroupChildren>>, Data.Element: Identifiable {
    self.init { OutlineGroup(data, children: children, content: rowContent) }
  }
}

// MARK: ContentUnavailableView

@frozen public struct ContentUnavailableView<Label: View, Description: View, Actions: View>: View {  // LAYOUT: guess
  var label: Label
  var description: Description
  var actions: Actions
  public init(@ViewBuilder label: () -> Label, @ViewBuilder description: () -> Description = { EmptyView() }, @ViewBuilder actions: () -> Actions = { EmptyView() }) { self.label = label(); self.description = description(); self.actions = actions() }
  /// UNDOCUMENTED: sizes and distances. It fills the space that it has.
  public var body: some View {
    VStack(spacing: 20) {
      VStack(spacing: 8) {
        _ApxUnavailableLabel(label: AnyView(label))
        description.font(.subheadline).foregroundStyle(Color.secondary)
      }
      actions
    }
    .multilineTextAlignment(.center).padding(.horizontal, 32)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}
/// The symbol above the title: a Label's own two parts are put there.
private struct _ApxUnavailableLabel: View { let label: AnyView; var body: some View { label.labelStyle(_ApxUnavailableStyle()) } }
private struct _ApxUnavailableStyle: LabelStyle {
  func makeBody(configuration: Configuration) -> some View {
    VStack(spacing: 12) {
      configuration.icon.font(.system(size: 48)).foregroundStyle(Color.secondary)
      configuration.title.font(.title2.weight(.bold))
    }
  }
}
public struct SearchUnavailableContent {
  public struct Label: View { let text: String?; public var body: some View { SwiftUI.Label(title: { if let text, !text.isEmpty { Text("No Results for \u{201C}\(text)\u{201D}") } else { Text("No Results") } }, icon: { Image(systemName: "magnifyingglass") }) } }
  public struct Description: View { let text: String?; public var body: some View { Text("Check the spelling or try a new search.") } }
  public struct Actions: View { public var body: some View { EmptyView() } }
}
extension ContentUnavailableView where Label == SearchUnavailableContent.Label, Description == SearchUnavailableContent.Description, Actions == SearchUnavailableContent.Actions {
  public static var search: Self { Self(label: { Label(text: nil) }, description: { Description(text: nil) }, actions: { Actions() }) }
  public static func search(text: String) -> Self { Self(label: { Label(text: text) }, description: { Description(text: text) }, actions: { Actions() }) }
}
extension ContentUnavailableView where Label == SwiftUI.Label<Text, Image>, Description == Text?, Actions == EmptyView {
  nonisolated public init(_ title: LocalizedStringKey, systemImage name: String, description: Text? = nil) { label = SwiftUI.Label(title, systemImage: name); self.description = description; actions = EmptyView() }
  @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, systemImage name: String, description: Text? = nil) { label = SwiftUI.Label(title, systemImage: name); self.description = description; actions = EmptyView() }
  nonisolated public init(_ title: LocalizedStringKey, image name: String, description: Text? = nil) { label = SwiftUI.Label(title, image: name); self.description = description; actions = EmptyView() }
  @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, image name: String, description: Text? = nil) { label = SwiftUI.Label(title, image: name); self.description = description; actions = EmptyView() }
}
#endif
