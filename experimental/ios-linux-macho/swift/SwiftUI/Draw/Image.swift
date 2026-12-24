// Image, as far as a Label needs it: a symbol, a picture of the app, a UIImage, at its own size.
import Foundation
#if canImport(UIKit)
import CoreGraphics
import UIKit
#endif

@frozen public struct Image: Equatable {                                         // LAYOUT: probed
  enum Kind: Equatable { case system(String), named(String, Bundle?), native(NSObject) }
  @usableFromInline final class Box { let kind: Kind; init(_ k: Kind) { kind = k } }
  let box: Box
  init(_ k: Kind) { box = Box(k) }
  public static func == (a: Image, b: Image) -> Bool { a.box === b.box || a.box.kind == b.box.kind }
  public init(systemName: String) { self.init(.system(systemName)) }
  public init(_ name: String, bundle: Bundle? = nil) { self.init(.named(name, bundle)) }
}
extension Image: View {
  public typealias Body = Never
  public static func _apxNode(_ v: Self, _ old: _ApxNode?, _ cx: _ApxContext) -> _ApxNode {
    let n = old as? _ApxImageNode ?? _ApxImageNode(cx)
    if n === old, n.context.same(cx), n.image == v { return n }
    n.context = cx; n.image = v; n.show(v.box.kind); return n
  }
}

#if canImport(UIKit)
extension Image { public init(uiImage: UIImage) { self.init(.native(uiImage)) } }
final class _ApxImageNode: _ApxLeaf<UIImageView> {
  var image: Image?
  init(_ cx: _ApxContext) { super.init(UIImageView(), cx) }
  func show(_ k: Image.Kind) {
    var i: UIImage?, what = ""
    switch k {
    case .native(let o): i = (o as! UIImage)
    case .named(let n, let b): i = UIImage(named: n, in: b, with: nil); what = "the image \(n), which is not in the bundle"
    case .system(let n):
      // As large as the text that it stands beside.
      let f = _ApxTextLook(context.environment).font.uiFont
      i = UIImage(systemName: n, withConfiguration: UIImage.SymbolConfiguration(font: f, scale: context.environment.imageScale.symbolScale)); what = "the symbol \(n)"
    }
    if i == nil { _apxGap(what) }
    ui.image = i
    ui.tintColor = ForegroundStyle._apxFill(ForegroundStyle(), context.environment, level: 0).uiColor
    sizeChanged()
  }
  override func measure(_ p: ProposedViewSize) -> CGSize { ui.image?.size ?? .zero }
}
#else
final class _ApxImageNode: _ApxLeaf<_ApxView> {
  var image: Image?
  init(_ cx: _ApxContext) { super.init(_ApxView(), cx) }
  func show(_ k: Image.Kind) { if case .system(let n) = k { ui.text = "<\(n)>" }; sizeChanged() }
  override func measure(_ p: ProposedViewSize) -> CGSize { CGSize(width: 1, height: 1) }
}
#endif
