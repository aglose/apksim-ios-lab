// What a NavigationLink is to the row that it stands in, and badges, which tabs have too. Navigation/ has the same declarations; with both folders in one tree this file goes.
import Foundation

/// A link in a row of a list: the whole row is it.
protocol _ApxRowLink: _ApxNode {
  /// False: a link with a value that is nil.
  var leads: Bool { get }
  /// For a list with a selection, whose tag a link with a value is.
  var value: AnyHashable? { get }
  func follow()
}
extension EnvironmentValues {
  private enum Rows {}
  /// In a list: a link shows its label only, and the row does the rest.
  var linksAreRows: Bool { get { self[_ApxKey(Rows.self, false)] } set { self[_ApxKey(Rows.self, false)] = newValue } }
}

/// Rows of a List read it, and what makes a tab bar.
enum _ApxBadgeKey: _ViewTraitKey { static var defaultValue: _ApxBadge? { nil } }
struct _ApxBadge { let text: Text }
extension View {
  /// Zero shows none, as documented.
  nonisolated public func badge(_ count: Int) -> some View { _trait(_ApxBadgeKey.self, count == 0 ? nil : _ApxBadge(text: Text(verbatim: "\(count)"))) }
  nonisolated public func badge(_ label: Text?) -> some View { _trait(_ApxBadgeKey.self, label.map(_ApxBadge.init)) }
  nonisolated public func badge(_ key: LocalizedStringKey?) -> some View { badge(key.map { Text($0) }) }
  @_disfavoredOverload nonisolated public func badge<S: StringProtocol>(_ label: S?) -> some View { badge(label.map { Text($0) }) }
}
