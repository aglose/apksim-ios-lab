// What a NavigationLink is to the row that it stands in. Navigation/ has the same two declarations; with both folders in one tree this file goes.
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
