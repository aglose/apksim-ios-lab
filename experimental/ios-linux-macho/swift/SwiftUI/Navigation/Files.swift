// Files, and what the rest of the documentation has for pages.
#if canImport(UIKit)
import CoreGraphics
import Foundation
import UIKit
import UniformTypeIdentifiers

// MARK: Files

/// There is no browser of files: nothing is shown, which is said, and the app sees what it sees when the user picks nothing.
struct _ApxNoFiles: ViewModifier {
  typealias Body = Never
  let what: String, isPresented: Binding<Bool>, cancelled: (() -> Void)?
  static func _apxNode<C: View>(_ m: Self, _ c: C, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    if m.isPresented.wrappedValue { cx.host.after(.presentation) { if m.isPresented.wrappedValue { _apxGap("\(m.what): there is no browser of files"); m.isPresented.wrappedValue = false; m.cancelled?() } } }
    return C._apxNode(c, old, cx)
  }
}
extension View {
  nonisolated private func _apxNoFiles(_ what: String, _ p: Binding<Bool>, _ cancelled: (() -> Void)? = nil) -> some View { modifier(_ApxNoFiles(what: what, isPresented: p, cancelled: cancelled)) }
  nonisolated public func fileImporter(isPresented: Binding<Bool>, allowedContentTypes: [UTType], allowsMultipleSelection: Bool, onCompletion: @escaping (Result<[URL], any Error>) -> Void) -> some View { _apxNoFiles("fileImporter", isPresented) }
  nonisolated public func fileImporter(isPresented: Binding<Bool>, allowedContentTypes: [UTType], onCompletion: @escaping (Result<URL, any Error>) -> Void) -> some View { _apxNoFiles("fileImporter", isPresented) }
  nonisolated public func fileImporter(isPresented: Binding<Bool>, allowedContentTypes: [UTType], allowsMultipleSelection: Bool, onCompletion: @escaping (Result<[URL], any Error>) -> Void, onCancellation: @escaping () -> Void) -> some View {
    _apxNoFiles("fileImporter", isPresented, onCancellation)
  }
  nonisolated public func fileMover(isPresented: Binding<Bool>, file: URL?, onCompletion: @escaping (Result<URL, any Error>) -> Void) -> some View { _apxNoFiles("fileMover", isPresented) }
  nonisolated public func fileMover<C: Collection>(isPresented: Binding<Bool>, files: C, onCompletion: @escaping (Result<[URL], any Error>) -> Void) -> some View where C.Element == URL { _apxNoFiles("fileMover", isPresented) }
}

// MARK: Transitions between pages

public protocol NavigationTransition {}
public struct AutomaticNavigationTransition: NavigationTransition { public init() {} }
public struct ZoomNavigationTransition: NavigationTransition { let id: AnyHashable, namespace: Namespace.ID }
extension NavigationTransition where Self == AutomaticNavigationTransition { @_alwaysEmitIntoClient public static var automatic: AutomaticNavigationTransition { AutomaticNavigationTransition() } }
extension NavigationTransition where Self == ZoomNavigationTransition { public static func zoom<T: Hashable>(sourceID: T, in namespace: Namespace.ID) -> ZoomNavigationTransition { ZoomNavigationTransition(id: sourceID, namespace: namespace) } }
extension View {
  nonisolated public func navigationTransition<T: NavigationTransition>(_ style: T) -> some View { _apxGapped(style is AutomaticNavigationTransition ? nil : "navigationTransition(.zoom): the page comes in as others do") }
  /// Only the zoom of `navigationTransition` looks at it.
  nonisolated public func matchedTransitionSource<T: Hashable>(id: T, in namespace: Namespace.ID) -> some View { self }
}

// MARK: Behind the page, and around it

public struct ContainerBackgroundPlacement: _ApxTokened {                         // WidgetKit and StoreKit have more of them
  public var _apx: _ApxToken
  public init(_apx: _ApxToken) { self._apx = _apx }
  public static var navigation: ContainerBackgroundPlacement { ContainerBackgroundPlacement(_apx: _ApxToken("navigation")) }
  public static var navigationSplitView: ContainerBackgroundPlacement { ContainerBackgroundPlacement(_apx: _ApxToken("navigationSplitView")) }
  public static var tabView: ContainerBackgroundPlacement { ContainerBackgroundPlacement(_apx: _ApxToken("tabView")) }
  public static var widget: ContainerBackgroundPlacement { ContainerBackgroundPlacement(_apx: _ApxToken("widget")) }
}
extension View {
  /// In an app that of a widget is not there.
  nonisolated public func containerBackground<V: View>(for container: ContainerBackgroundPlacement, alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View {
    let v = content(), isShown = container != .widget
    return background(alignment: alignment) { if isShown { v.ignoresSafeArea() } }
  }
  nonisolated public func containerBackground<S: ShapeStyle>(_ style: S, for container: ContainerBackgroundPlacement) -> some View { containerBackground(for: container) { Rectangle().fill(style) } }
  /// The runner has no gestures of the system at the edges, and draws nothing over the app: both have what they ask for.
  nonisolated public func defersSystemGestures(on edges: Edge.Set) -> some View { self }
  nonisolated public func persistentSystemOverlays(_ visibility: Visibility) -> some View { self }
}
#endif
