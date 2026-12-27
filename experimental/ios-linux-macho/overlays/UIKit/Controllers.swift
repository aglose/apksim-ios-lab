@_exported import UIKit
import Foundation

extension UIStoryboard {
  @nonobjc public func instantiateInitialViewController<Controller: UIViewController>(
    creator: ((NSCoder) -> Controller?)? = nil
  ) -> Controller? {
    __instantiateInitialViewController(creator: creator) as! Controller?
  }
  @nonobjc public func instantiateViewController<Controller: UIViewController>(
    identifier: String, creator: ((NSCoder) -> Controller?)? = nil
  ) -> Controller {
    __instantiateViewController(withIdentifier: identifier, creator: creator) as! Controller
  }
}

extension UISheetPresentationController {
  /// nil: the corners that the system gives to a sheet.
  @nonobjc public var preferredCornerRadius: CGFloat? {
    get { __preferredCornerRadius == Self.automaticDimension ? nil : __preferredCornerRadius }
    set { __preferredCornerRadius = newValue ?? Self.automaticDimension }
  }
}

extension UISheetPresentationController.Detent {
  public class func custom(
    identifier: Identifier? = nil, resolver: @escaping (_ context: UISheetPresentationControllerDetentResolutionContext) -> CGFloat?
  ) -> UISheetPresentationController.Detent {
    __customDetent(withIdentifier: identifier) { resolver($0) ?? __UISheetPresentationControllerDetentInactive }
  }
}

extension UIImage {
  /// The symbols here have no layers that a value could fill: it is not used.
  public convenience init?(systemName name: String, variableValue: Double, configuration: UIImage.Configuration? = nil) {
    self.init(systemName: name, withConfiguration: configuration)
  }
}

extension UIViewController {
  @nonobjc public func setContentScrollView(_ scrollView: UIScrollView?) { setContentScrollView(scrollView, for: .all) }
}

extension UIApplicationDelegate {
  /// What `@main` on an app's delegate starts.
  @MainActor @preconcurrency public static func main() {
    _ = UIApplicationMain(CommandLine.argc, CommandLine.unsafeArgv, nil, NSStringFromClass(self as! AnyClass))
  }
}
