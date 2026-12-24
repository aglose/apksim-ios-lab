// What the screen says and an app reads by `@Environment`: UIKit's traits as values of the environment.
#if canImport(UIKit)
import CoreGraphics
import Foundation
import UIKit

extension EnvironmentValues {
  private enum Horizontal {}
  private enum Vertical {}
  private enum Scale {}
  private enum TypeSize {}
  public var horizontalSizeClass: UserInterfaceSizeClass? { get { self[_ApxKey(Horizontal.self, nil)] } set { self[_ApxKey(Horizontal.self, nil)] = newValue } }
  public var verticalSizeClass: UserInterfaceSizeClass? { get { self[_ApxKey(Vertical.self, nil)] } set { self[_ApxKey(Vertical.self, nil)] = newValue } }
  public var displayScale: CGFloat { get { self[_ApxKey(Scale.self, 1)] } set { self[_ApxKey(Scale.self, 1)] = newValue } }
  public var dynamicTypeSize: DynamicTypeSize {
    get { self[_ApxKey(TypeSize.self, .large)] }
    set { self[_ApxKey(TypeSize.self, .large)] = newValue }
  }

  mutating func take(_ t: UITraitCollection) {
    layoutDirection = t.layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
    screenScheme = t.userInterfaceStyle == .dark ? .dark : .light
    horizontalSizeClass = UserInterfaceSizeClass(t.horizontalSizeClass)
    verticalSizeClass = UserInterfaceSizeClass(t.verticalSizeClass)
    if t.displayScale > 0 { displayScale = t.displayScale }
    colorSchemeContrast = ColorSchemeContrast(t.accessibilityContrast) ?? .standard
    self[_ApxKey(TypeSize.self, .large)] = DynamicTypeSize(t.preferredContentSizeCategory) ?? .large
  }
}
extension DynamicTypeSize {
  public init?(_ c: UIContentSizeCategory) {
    let all: [UIContentSizeCategory] = [.extraSmall, .small, .medium, .large, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge,
                                        .accessibilityMedium, .accessibilityLarge, .accessibilityExtraLarge, .accessibilityExtraExtraLarge, .accessibilityExtraExtraExtraLarge]
    guard let i = all.firstIndex(of: c) else { return nil }
    self = DynamicTypeSize.allCases[i]
  }
}
extension ColorScheme {
  public init?(_ s: UIUserInterfaceStyle) { switch s { case .light: self = .light; case .dark: self = .dark; default: return nil } }
}
extension UserInterfaceSizeClass {
  public init?(_ c: UIUserInterfaceSizeClass) { switch c { case .compact: self = .compact; case .regular: self = .regular; default: return nil } }
}
#endif
