// What an app in the Swift 6 language mode may share between threads, as with Apple's SDK.
// swift-version: 6
import CoreText
import UIKit

func shared<T: Sendable>(_ value: T) -> T { value }

final class Loader: Sendable {
  let session = URLSession.shared
  let lock = NSLock()
  let recursive = NSRecursiveLock()
  let condition = NSCondition()
  let phases = NSConditionLock(condition: 0)
}

nonisolated func traits() -> UIAccessibilityTraits {
  [shared(.button), .header, .image, .link, .selected, .adjustable, .updatesFrequently]
}

@MainActor func announce(_ text: String) {
  UIAccessibility.post(notification: .announcement, argument: text)
  UIAccessibility.post(notification: .layoutChanged, argument: nil)
}

// A UIFont is a CTFont, and the other way round.
@MainActor func fonts(_ label: UILabel) -> CGFloat {
  let font = UIFont.systemFont(ofSize: 17) as CTFont
  label.font = font as UIFont
  let descriptor = label.font.fontDescriptor as CTFontDescriptor
  return CTFontGetSize(CTFontCreateWithFontDescriptor(descriptor, 0, nil))
}
