// Table, as an iPhone shows it: a list of the first column, without headers. No app that was looked at imports it, so its names are from the documentation only.
#if canImport(UIKit)
import CoreGraphics
import Foundation

public protocol TableColumnContent<TableRowValue, TableColumnSortComparator> {
  associatedtype TableRowValue: Identifiable
  associatedtype TableColumnSortComparator: SortComparator
#if !APX_CLIENT
  var _apxCell: (TableRowValue) -> AnyView { get }
#endif
}
#if !APX_CLIENT
extension TableColumnContent { public var _apxCell: (TableRowValue) -> AnyView { { _ in _apxGap("the type \(Self.self) of a table's column"); return AnyView(EmptyView()) } } }
#endif
public struct TableColumn<RowValue: Identifiable, Sort: SortComparator, Content: View, Label: View>: TableColumnContent {
  public typealias TableRowValue = RowValue
  public typealias TableColumnSortComparator = Sort
  let label: Label, content: (RowValue) -> Content
  public var _apxCell: (RowValue) -> AnyView { { AnyView(content($0)) } }
  /// There is one column, as wide as the table.
  public func width(_ width: CGFloat? = nil) -> TableColumn { if width != nil { _apxGap("TableColumn.width: only the first column is shown, over the whole width") }; return self }
  public func width(min: CGFloat? = nil, ideal: CGFloat? = nil, max: CGFloat? = nil) -> TableColumn { width(min ?? ideal ?? max) }
}
extension TableColumn where Sort == Never, Label == Text {
  public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: @escaping (RowValue) -> Content) { label = Text(titleKey); self.content = content }
  @_disfavoredOverload public init<S: StringProtocol>(_ title: S, @ViewBuilder content: @escaping (RowValue) -> Content) { label = Text(title); self.content = content }
  public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, String>) where Content == Text { label = Text(titleKey); content = { Text($0[keyPath: value]) } }
  @_disfavoredOverload public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, String>) where Content == Text { label = Text(title); content = { Text($0[keyPath: value]) } }
}
/// Columns that a Table with a `sortOrder` can be sorted by, where it has headers to tap on.
extension TableColumn where Label == Text {
  public init<V: Comparable>(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, V>, @ViewBuilder content: @escaping (RowValue) -> Content) where Sort == KeyPathComparator<RowValue> { label = Text(titleKey); self.content = content }
  @_disfavoredOverload public init<S: StringProtocol, V: Comparable>(_ title: S, value: KeyPath<RowValue, V>, @ViewBuilder content: @escaping (RowValue) -> Content) where Sort == KeyPathComparator<RowValue> { label = Text(title); self.content = content }
  public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, String>) where Sort == KeyPathComparator<RowValue>, Content == Text { label = Text(titleKey); content = { Text($0[keyPath: value]) } }
  @_disfavoredOverload public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, String>) where Sort == KeyPathComparator<RowValue>, Content == Text { label = Text(title); content = { Text($0[keyPath: value]) } }
  public init(_ titleKey: LocalizedStringKey, sortUsing comparator: Sort, @ViewBuilder content: @escaping (RowValue) -> Content) { label = Text(titleKey); self.content = content }
}
/// More columns than one: the first is the one that is seen.
public struct TupleTableColumnContent<RowValue: Identifiable, Sort: SortComparator, T>: TableColumnContent {
  public typealias TableRowValue = RowValue
  public typealias TableColumnSortComparator = Sort
  public var value: T
  let first: (RowValue) -> AnyView
  public var _apxCell: (RowValue) -> AnyView { first }
}
@resultBuilder public struct TableColumnBuilder<RowValue: Identifiable, Sort: SortComparator> {
  public static func buildExpression<C: TableColumnContent>(_ column: C) -> C where C.TableRowValue == RowValue, C.TableColumnSortComparator == Sort { column }
  /// A column that nobody can sort by, in a table with an order.
  @_disfavoredOverload public static func buildExpression<C: TableColumnContent>(_ column: C) -> C where C.TableRowValue == RowValue, C.TableColumnSortComparator == Never { column }
  public static func buildBlock<C: TableColumnContent>(_ column: C) -> C where C.TableRowValue == RowValue { column }
  public static func buildBlock<C: TableColumnContent, each D: TableColumnContent>(_ c: C, _ d: repeat each D) -> TupleTableColumnContent<RowValue, Sort, (C, repeat each D)> where C.TableRowValue == RowValue {
    TupleTableColumnContent(value: (c, repeat each d), first: c._apxCell)
  }
}
public struct Table<Value: Identifiable, Rows, Columns: TableColumnContent>: View where Columns.TableRowValue == Value {
  let list: AnyView
  public var body: some View { list }
}
/// The rows of a table made of data.
public struct TableForEachContent<Data: RandomAccessCollection> { let data: Data }
extension Table {
  public init<Data: RandomAccessCollection>(_ data: Data, @TableColumnBuilder<Value, Never> columns: () -> Columns) where Rows == TableForEachContent<Data>, Data.Element == Value {
    let cell = columns()._apxCell; list = AnyView(List(data) { cell($0) })
  }
  public init<Data: RandomAccessCollection>(_ data: Data, selection: Binding<Value.ID?>, @TableColumnBuilder<Value, Never> columns: () -> Columns) where Rows == TableForEachContent<Data>, Data.Element == Value {
    let cell = columns()._apxCell; list = AnyView(List(data, selection: selection) { cell($0) })
  }
  public init<Data: RandomAccessCollection>(_ data: Data, selection: Binding<Set<Value.ID>>, @TableColumnBuilder<Value, Never> columns: () -> Columns) where Rows == TableForEachContent<Data>, Data.Element == Value {
    let cell = columns()._apxCell; list = AnyView(List(data, selection: selection) { cell($0) })
  }

  public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, sortOrder: Binding<[Sort]>, @TableColumnBuilder<Value, Sort> columns: () -> Columns) where Rows == TableForEachContent<Data>, Data.Element == Value, Columns.TableColumnSortComparator == Sort {
    let cell = columns()._apxCell; list = AnyView(List(data) { cell($0) })
  }
  public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, selection: Binding<Value.ID?>, sortOrder: Binding<[Sort]>, @TableColumnBuilder<Value, Sort> columns: () -> Columns) where Rows == TableForEachContent<Data>, Data.Element == Value, Columns.TableColumnSortComparator == Sort {
    let cell = columns()._apxCell; list = AnyView(List(data, selection: selection) { cell($0) })
  }
  public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, selection: Binding<Set<Value.ID>>, sortOrder: Binding<[Sort]>, @TableColumnBuilder<Value, Sort> columns: () -> Columns) where Rows == TableForEachContent<Data>, Data.Element == Value, Columns.TableColumnSortComparator == Sort {
    let cell = columns()._apxCell; list = AnyView(List(data, selection: selection) { cell($0) })
  }
}
#endif
