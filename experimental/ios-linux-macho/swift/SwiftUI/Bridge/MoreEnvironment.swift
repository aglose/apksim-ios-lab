// Values of the environment that few apps ask for, and what sets them.
#if canImport(UIKit)
import CoreGraphics
import Foundation
import UIKit

public enum SidebarRowSize: Hashable, Sendable { case small, medium, large }
public struct SearchSuggestionsPlacement: Equatable, Sendable {
  enum Kind { case automatic, menu, content }
  let kind: Kind
  public static var automatic: SearchSuggestionsPlacement { Self(kind: .automatic) }
  public static var menu: SearchSuggestionsPlacement { Self(kind: .menu) }
  public static var content: SearchSuggestionsPlacement { Self(kind: .content) }
  public struct Set: OptionSet, Sendable {
    public var rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let menu = Set(rawValue: 1), content = Set(rawValue: 2)
  }
}
extension Font {
  /// What a font depends on beside itself. For a custom font that resolves with it.
  public struct Context: Hashable, CustomDebugStringConvertible, Sendable {
    let size: DynamicTypeSize, isBold: Bool
    public var debugDescription: String { "Font.Context(\(size))" }
  }
}
extension EnvironmentValues {
  private enum Row {}
  private enum Spring {}
  public var fontResolutionContext: Font.Context { Font.Context(size: dynamicTypeSize, isBold: legibilityWeight == .bold) }
  /// A setting of a Mac. UNDOCUMENTED: that of a phone.
  public var sidebarRowSize: SidebarRowSize { get { self[_ApxKey(Row.self, .medium)] } set { _apxUnread("sidebarRowSize", newValue, .medium); self[_ApxKey(Row.self, .medium)] = newValue } }
  /// They are over the content of the page here, wherever the view that asks stands.
  public var searchSuggestionsPlacement: SearchSuggestionsPlacement { .content }
  public internal(set) var springLoadingBehavior: SpringLoadingBehavior { get { self[_ApxKey(Spring.self, .automatic)] } set { self[_ApxKey(Spring.self, .automatic)] = newValue } }
  public var navigationLinkIndicatorVisibility: Visibility { navigationIndicatorVisibility }
}
extension View {
  /// No drag here opens what it rests on.
  nonisolated public func springLoadingBehavior(_ behavior: SpringLoadingBehavior) -> some View { if behavior == .enabled { _apxGap("View.springLoadingBehavior") }; return environment(\.springLoadingBehavior, behavior) }
  /// Hidden where they are shown here, there are none.
  nonisolated public func searchSuggestions(_ visibility: Visibility, for placements: SearchSuggestionsPlacement.Set) -> some View { _apxHidingSuggestions(visibility == .hidden && placements.contains(.content)) }
  /// Documented for a widget whose button was pressed and that is not drawn again yet. An app's views are never in that state.
  public func invalidatableContent(_ invalidatable: Bool = true) -> some View { self }
  /// For a drag that the list or the view offers.
  nonisolated public func itemProvider(_ action: (() -> NSItemProvider?)?) -> some View { modifier(_ApxDragModifier { action?().map { _ApxDragged(provider: $0, value: nil) } }) }
}
#endif
