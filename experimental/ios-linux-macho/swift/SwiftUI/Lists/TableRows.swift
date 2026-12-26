// The rows of a Table, where an app writes them itself. Names from the documentation only, as in Table.swift.
#if canImport(UIKit)
import CoreTransferable
import Foundation
import UIKit

/// Ours: a row or a heading above some. `look` is what the modifiers of a row do to its first cell, the only one that is shown.
public struct _ApxTableRow: Identifiable {
  public var id: AnyHashable
  var value: Any?, heading: AnyView?, look: (AnyView) -> AnyView = { $0 }
}
public struct _TableRowInputs {}
public struct _TableRowOutputs {}
@MainActor @preconcurrency public protocol TableRowContent<TableRowValue> {
  associatedtype TableRowValue: Identifiable = TableRowBody.TableRowValue
  associatedtype TableRowBody: TableRowContent
  var tableRowBody: TableRowBody { get }
  nonisolated static func _makeRows(content: _GraphValue<Self>, inputs: _TableRowInputs) -> _TableRowOutputs
  nonisolated static func _tableRowCount(inputs: _TableRowInputs) -> Int?
  nonisolated static func _containsOutlineSymbol(inputs: _TableRowInputs) -> Bool
#if !APX_CLIENT
  nonisolated static func _apxPartRows(_ s: Self) -> [_ApxTableRow]
#endif
}
extension TableRowContent {
  nonisolated public static func _makeRows(content: _GraphValue<Self>, inputs: _TableRowInputs) -> _TableRowOutputs { _apxNotRun("_makeRows") }
  nonisolated public static func _tableRowCount(inputs: _TableRowInputs) -> Int? { nil }
  nonisolated public static func _containsOutlineSymbol(inputs: _TableRowInputs) -> Bool { false }
  nonisolated public static func _apxPartRows(_ s: Self) -> [_ApxTableRow] {
    if TableRowBody.self == Never.self { _apxGap("the rows \(Self.self) of a table"); return [] }
    return MainActor.assumeIsolated { TableRowBody._apxPartRows(s.tableRowBody) }
  }
}
extension TableRowContent where TableRowBody == Never { public var tableRowBody: Never { fatalError("\(Self.self) has no body") } }
extension Never: TableRowContent { public typealias TableRowBody = Never; public typealias TableRowValue = Never }
public protocol DynamicTableRowContent: TableRowContent {
  associatedtype Data: Collection
  var data: Data { get }
}

public struct TableRow<Value: Identifiable>: TableRowContent {
  public typealias TableRowBody = Never
  public typealias TableRowValue = Value
  let value: Value
  nonisolated public init(_ value: Value) { self.value = value }
  nonisolated public static func _apxPartRows(_ s: Self) -> [_ApxTableRow] { [_ApxTableRow(id: AnyHashable(s.value.id), value: s.value)] }
}
public struct EmptyTableRowContent<Value: Identifiable>: TableRowContent {
  public typealias TableRowBody = Never
  public typealias TableRowValue = Value
  nonisolated init() {}
  nonisolated public static func _apxPartRows(_ s: Self) -> [_ApxTableRow] { [] }
}
/// The heading of a section.
public struct TableHeaderRowContent<Value: Identifiable, Content: View>: TableRowContent {
  public typealias TableRowBody = Never
  public typealias TableRowValue = Value
  let content: Content
  nonisolated init(_ c: Content) { content = c }
  nonisolated public static func _apxPartRows(_ s: Self) -> [_ApxTableRow] { [_ApxTableRow(id: 0, value: nil, heading: AnyView(s.content))] }
}
@frozen public struct TupleTableRowContent<Value: Identifiable, T>: TableRowContent {
  public typealias TableRowBody = Never
  public typealias TableRowValue = Value
  public var value: T
  @inlinable nonisolated init(_ v: T) { value = v }
  nonisolated public static func _apxPartRows(_ s: Self) -> [_ApxTableRow] {
    var all: [_ApxTableRow] = []
    func add<C: TableRowContent>(_ c: C) { all += C._apxPartRows(c) }
    for (_, v) in Mirror(reflecting: s.value).children { if let c = v as? any TableRowContent { add(c) } }
    return all
  }
}
/// One for each element: `TableRow` unless the app says otherwise.
public struct TableForEachContent<Data: RandomAccessCollection>: TableRowContent where Data.Element: Identifiable {
  public typealias TableRowBody = Never
  public typealias TableRowValue = Data.Element
  let data: Data
  nonisolated public static func _apxPartRows(_ s: Self) -> [_ApxTableRow] { s.data.flatMap { TableRow._apxPartRows(TableRow($0)) } }
}
extension ForEach: TableRowContent where Content: TableRowContent {
  public typealias TableRowBody = Never
  public typealias TableRowValue = Content.TableRowValue
  nonisolated public static func _apxPartRows(_ s: Self) -> [_ApxTableRow] { s.data.flatMap { Content._apxPartRows(s.content($0)) } }
}
extension ForEach: DynamicTableRowContent where Content: TableRowContent {}
extension Group: TableRowContent where Content: TableRowContent {
  public typealias TableRowBody = Never
  public typealias TableRowValue = Content.TableRowValue
  nonisolated public static func _apxPartRows(_ s: Self) -> [_ApxTableRow] { Content._apxPartRows(s.content) }
}
extension Optional: TableRowContent where Wrapped: TableRowContent {
  public typealias TableRowBody = Never
  public typealias TableRowValue = Wrapped.TableRowValue
  nonisolated public static func _apxPartRows(_ s: Self) -> [_ApxTableRow] { s.map(Wrapped._apxPartRows) ?? [] }
}
extension _ConditionalContent: TableRowContent where TrueContent: TableRowContent, FalseContent: TableRowContent, TrueContent.TableRowValue == FalseContent.TableRowValue {
  public typealias TableRowBody = Never
  public typealias TableRowValue = TrueContent.TableRowValue
  nonisolated public static func _apxPartRows(_ s: Self) -> [_ApxTableRow] {
    switch s.storage { case .trueContent(let t): TrueContent._apxPartRows(t); case .falseContent(let f): FalseContent._apxPartRows(f) }
  }
}
/// Its heading, then its rows unless they are folded away. UNDOCUMENTED: what a footer of rows would be, which no initializer makes.
extension Section: TableRowContent where Parent: TableRowContent, Content: TableRowContent, Footer: TableRowContent {
  public typealias TableRowBody = Never
  public typealias TableRowValue = Content.TableRowValue
  nonisolated public static func _apxPartRows(_ s: Self) -> [_ApxTableRow] {
    let rows = s.isExpanded?.wrappedValue == false ? [] : Content._apxPartRows(s.content)
    // The heading is known by the first row below it, so that it stays the same when a section is put above it.
    let head = Parent._apxPartRows(s.header).map { h in var h = h; h.id = AnyHashable(["heading", rows.first?.id ?? AnyHashable(0)] as [AnyHashable]); return h }
    return head + rows + Footer._apxPartRows(s.footer)
  }
}
extension OutlineGroup: TableRowContent where Parent: TableRowContent, Parent == Leaf, Leaf == Subgroup, ID == Data.Element.ID, Data.Element: Identifiable, Data.Element == Parent.TableRowValue {
  public typealias TableRowBody = Never
  public typealias TableRowValue = Parent.TableRowValue
  /// All of them, one below the other: a row of a table cannot be folded here.
  nonisolated public static func _apxPartRows(_ s: Self) -> [_ApxTableRow] {
    _apxGap("OutlineGroup in a Table: all rows are shown, none folded")
    func rows(_ e: Data.Element) -> [_ApxTableRow] { Leaf._apxPartRows(s.row(e)) + (s.children(e)?.flatMap(rows) ?? []) }
    return (s.root.map { [$0] } ?? s.data.map(Array.init) ?? []).flatMap(rows)
  }
}

// MARK: Modifiers of rows

@MainActor @preconcurrency public protocol _TableRowContentModifier {
#if !APX_CLIENT
  nonisolated func _apxPartOfRow(_ cell: AnyView) -> AnyView
#endif
}
extension _TableRowContentModifier { nonisolated public func _apxPartOfRow(_ cell: AnyView) -> AnyView { _apxGap("the modifier \(Self.self) of a table's row"); return cell } }
extension ModifiedContent: TableRowContent where Content: TableRowContent, Modifier: _TableRowContentModifier {
  public typealias TableRowBody = Never
  public typealias TableRowValue = Content.TableRowValue
  nonisolated public static func _apxPartRows(_ s: Self) -> [_ApxTableRow] {
    Content._apxPartRows(s.content).map { r in var r = r; let inner = r.look, m = s.modifier; r.look = { m._apxPartOfRow(inner($0)) }; return r }
  }
}
extension ModifiedContent: DynamicTableRowContent where Content: DynamicTableRowContent, Modifier: _TableRowContentModifier {
  public typealias Data = Content.Data
  public var data: Content.Data { content.data }
}
public struct _ContextMenuTableRowModifier<MenuItems: View>: _TableRowContentModifier {
  let items: MenuItems
  nonisolated public func _apxPartOfRow(_ cell: AnyView) -> AnyView { AnyView(cell.contextMenu { items }) }
}
public struct _ContextMenuPreviewTableRowModifier<MenuItems: View, Preview: View>: _TableRowContentModifier {
  let items: MenuItems, preview: Preview
  nonisolated public func _apxPartOfRow(_ cell: AnyView) -> AnyView { AnyView(cell.contextMenu { items } preview: { preview }) }
}
public struct ItemProviderTableRowModifier: _TableRowContentModifier {
  let make: (() -> NSItemProvider?)?
  nonisolated public func _apxPartOfRow(_ cell: AnyView) -> AnyView { make.map { m in AnyView(cell.onDrag { m() ?? NSItemProvider() }) } ?? cell }
}
extension TableRowContent {
  public func contextMenu<M: View>(@ViewBuilder menuItems: () -> M) -> ModifiedContent<Self, _ContextMenuTableRowModifier<M>> { .init(content: self, modifier: .init(items: menuItems())) }
  public func contextMenu<M: View, P: View>(@ViewBuilder menuItems: () -> M, @ViewBuilder preview: () -> P) -> ModifiedContent<Self, _ContextMenuPreviewTableRowModifier<M, P>> {
    .init(content: self, modifier: .init(items: menuItems(), preview: preview()))
  }
  public func itemProvider(_ action: (() -> NSItemProvider?)?) -> ModifiedContent<Self, ItemProviderTableRowModifier> { .init(content: self, modifier: .init(make: action)) }
}

// MARK: Making them

@resultBuilder public struct TableRowBuilder<Value: Identifiable> {
  public static func buildExpression<C: TableRowContent>(_ content: C) -> C where Value == C.TableRowValue { content }
  public static func buildBlock<C: TableRowContent>(_ content: C) -> C where Value == C.TableRowValue { content }
  @_disfavoredOverload public static func buildBlock<each C: TableRowContent>(_ content: repeat each C) -> TupleTableRowContent<Value, (repeat each C)> { TupleTableRowContent((repeat each content)) }
  public static func buildIf<C: TableRowContent>(_ content: C?) -> C? where Value == C.TableRowValue { content }
  public static func buildEither<T: TableRowContent, F: TableRowContent>(first: T) -> _ConditionalContent<T, F> where Value == T.TableRowValue, T.TableRowValue == F.TableRowValue { _ConditionalContent(storage: .trueContent(first)) }
  public static func buildEither<T: TableRowContent, F: TableRowContent>(second: F) -> _ConditionalContent<T, F> where Value == T.TableRowValue, T.TableRowValue == F.TableRowValue { _ConditionalContent(storage: .falseContent(second)) }
}
extension ForEach where Content: TableRowContent {
  nonisolated public init(_ data: Data) where ID == Data.Element.ID, Content == TableRow<Data.Element>, Data.Element: Identifiable { self = .create(data) { TableRow($0) } }
  nonisolated public init<V>(_ data: Data, @TableRowBuilder<V> content: @escaping (Data.Element) -> Content) where ID == Data.Element.ID, V == Content.TableRowValue, Data.Element: Identifiable { self = .create(data, content: content) }
  nonisolated public init<V>(_ data: Data, id: KeyPath<Data.Element, ID>, @TableRowBuilder<V> content: @escaping (Data.Element) -> Content) where V == Content.TableRowValue { self = .create(data, id: id, content: content) }
}
extension Group where Content: TableRowContent {
  nonisolated public init<R>(@TableRowBuilder<R> content: () -> Content) where R == Content.TableRowValue { self.init(_apx: content()) }
}
extension Section where Parent: TableRowContent, Content: TableRowContent, Footer: TableRowContent {
  nonisolated public init<V>(@TableRowBuilder<V> content: () -> Content) where Parent == EmptyTableRowContent<V>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue {
    self = .create(isExpanded: nil, content: content(), header: .init(), footer: .init())
  }
  nonisolated public init<V>(_ titleKey: LocalizedStringKey, @TableRowBuilder<V> content: () -> Content) where Parent == TableHeaderRowContent<V, Text>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue {
    self = .create(isExpanded: nil, content: content(), header: .init(Text(titleKey)), footer: .init())
  }
  @_disfavoredOverload nonisolated public init<V, S: StringProtocol>(_ title: S, @TableRowBuilder<V> content: () -> Content) where Parent == TableHeaderRowContent<V, Text>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue {
    self = .create(isExpanded: nil, content: content(), header: .init(Text(title)), footer: .init())
  }
  nonisolated public init<V, H: View>(@TableRowBuilder<V> content: () -> Content, @ViewBuilder header: () -> H) where Parent == TableHeaderRowContent<V, H>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue {
    self = .create(isExpanded: nil, content: content(), header: .init(header()), footer: .init())
  }
}
extension Section where Parent: TableRowContent, Content: TableRowContent {
  nonisolated public init<V, H: View>(isExpanded: Binding<Bool>, @TableRowBuilder<V> content: () -> Content, @ViewBuilder header: () -> H) where Parent == TableHeaderRowContent<V, H>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue {
    self = .create(isExpanded: isExpanded, content: content(), header: .init(header()), footer: .init())
  }
}
#endif
