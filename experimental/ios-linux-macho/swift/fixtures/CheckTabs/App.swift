// The tabs of an iPad: the bar at the top, and the sidebar that it turns into. First with UIKit (Kit.swift), then with SwiftUI (Views.swift).
// checktabs://Kit and checktabs://Views open them; the paths of the links ask for changes.
import SwiftUI
import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
  var window: UIWindow?
  func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
    setvbuf(stdout, nil, _IOLBF, 0)
    window = UIWindow(frame: UIScreen.main.bounds)
    window!.rootViewController = UIHostingController(rootView: Text("page none"))
    window!.makeKeyAndVisible()
    return true
  }
  func application(_ a: UIApplication, open url: URL, options o: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
    guard #available(iOS 18, *) else { return false }
    let what = String(url.path.dropFirst())
    if !what.isEmpty {
      if let k = window?.rootViewController as? Kit { k.does(what) } else { Shop.shared.does(what) }
      return true
    }
    switch url.host {
    case "Kit": window!.rootViewController = Kit()
    case "Old": window!.rootViewController = old()
    case "Views": window!.rootViewController = UIHostingController(rootView: Views(isAdaptable: true))
    case "Plain": window!.rootViewController = UIHostingController(rootView: Views(isAdaptable: false))
    default: window!.rootViewController = UIHostingController(rootView: Text("page none"))
    }
    return true
  }
}

final class Page: UIViewController {
  let name: String
  init(_ n: String) { name = n; super.init(nibName: nil, bundle: nil); title = n }
  required init?(coder: NSCoder) { fatalError() }
  override func viewDidLoad() {
    view.backgroundColor = .systemBackground
    let l = UILabel()
    l.text = "This is \(name)"; l.accessibilityIdentifier = "at"
    l.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(l)
    NSLayoutConstraint.activate([l.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20), l.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor)])
    print("made \(name)")
  }
}
/// Tabs as an app from before iOS 18 has them: an iPad shows them at the top too.
@MainActor func old() -> UITabBarController {
  let t = UITabBarController()
  t.viewControllers = ["One", "Two", "Three"].enumerated().map { i, n in
    let p = Page(n), c = i == 1 ? UINavigationController(rootViewController: p) : p
    c.tabBarItem = UITabBarItem(title: n, image: UIImage(systemName: "star"), tag: i)
    if i == 1 { p.navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .add) }
    return c
  }
  return t
}
