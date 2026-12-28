// The examples of the documentation for UIArrangementViewController, and the shadow of a background and the bars that shrink as values.
import AVFoundation
import UIKit

@MainActor func arrangements(_ controller: UIViewController) {
  guard controller.view.window != nil else { return }  // random input went on to another screen meanwhile
  let two = UIArrangementViewController(), first = UIViewController(), second = UIViewController()
  controller.addChild(two)
  two.view.frame = CGRect(x: 0, y: 0, width: 600, height: 300)
  controller.view.addSubview(two.view)
  two.didMove(toParent: controller)
  defer {
    two.willMove(toParent: nil)
    two.view.removeFromSuperview()
    two.removeFromParent()
  }
  two.setViewController(first, for: .primary)
  two.setViewController(second, for: .secondary)
  expect(two.viewController(for: .primary) === first, true)
  expect(two.placement(for: second), .secondary)
  expect(two.placement(for: controller) == nil, true)

  two.updateArrangement(.overlay)
  two.view.layoutIfNeeded()
  expect(two.state(for: .primary)?.splitAxis, UIAxis([]))
  expect((two.state(for: .primary)?.zIndex ?? 0) > (two.state(for: .secondary)?.zIndex ?? 0), true)
  expect(first.view.frame.size, second.view.frame.size)

  var split = UISplitArrangement.split
  var properties = split.defaultViewProperties
  var range = UISplitArrangement.DimensionRange()
  range.minimum = .absolute(100)
  range.preferred = .fractional(0.25)
  properties.width = range
  split.setViewProperties(properties, for: .primary)
  two.updateArrangement(split.axes(.horizontal))
  two.view.layoutIfNeeded()
  expect(two.state(for: .primary)?.splitAxis, .horizontal)
  expect(abs(first.view.frame.width - 150) < 12, true)
  expect(second.view.frame.width > 400, true)
  two.updateArrangement(.split.axes(.vertical))  // the room is wide, so there is no split
  two.view.layoutIfNeeded()
  expect(two.state(for: .secondary)?.isHidden, true)
  two.updateArrangement(.overlay.axes(.vertical))
  two.view.layoutIfNeeded()
  expect(two.state(for: .secondary)?.isHidden, true)
  expect(two.state(for: .primary)?.isHidden, false)
  var overlay = UIOverlayArrangement.overlay
  var edge = overlay.defaultViewProperties
  edge.edge = .leading
  overlay.setViewProperties(edge, for: .primary)
  two.updateArrangement(overlay, animated: false)
  two.view.layoutIfNeeded()
  expect(two.state(for: .secondary)?.isHidden, false)

  let plain = UIBackgroundConfiguration.clear()
  var shaded = plain
  shaded.shadowProperties.radius = 4
  shaded.shadowProperties.opacity = 0.5
  shaded.shadowProperties.offset = CGSize(width: 1, height: 2)
  expect(shaded.shadowProperties.radius, 4)
  expect(shaded.shadowProperties.offset.height, 2)
  expect(plain.shadowProperties.radius, 0)
  expect(plain == shaded, false)

  var small = UIBarMinimization()
  small.minimizationBehavior = .onScrollDown
  let item = UINavigationItem(title: "a")
  expect(item.navigationBarMinimization, UIBarMinimization())
  item.navigationBarMinimization = small
  expect(item.navigationBarMinimization.minimizationBehavior, .onScrollDown)

  let session = AVAudioSession.sharedInstance()
  expect(session.preferredInput == nil, true)
  expect(session.inputLatency >= 0 && session.maximumOutputNumberOfChannels > 0, true)
  expect(session.isEchoCancelledInputEnabled, false)
}
