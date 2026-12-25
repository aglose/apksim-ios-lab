// What iOS 18 and 26 added, as far as it needs no UIKit.
import Foundation
import SwiftUI

private func word(_ s: String) -> Text { Text(verbatim: s) }

private struct Acting: View {
  @State var n = 1
  var body: some View {
    VStack(spacing: 0) {
      Button { n += 1 } label: { word("n\(n)") }
      Section { word("a") } header: { word("h") } footer: { word("f") }.sectionActions { word("add"); word("more\(n)") }
      Group(sections: Group { Section("i") { word("b"); word("c") }.sectionActions { word("one"); word("two\(n)") }; Section("j") { word("d") } }) { all in
        ForEach(all) { s in Group(subviews: s.actions) { word("\(s.content.count) \($0.count)") }; HStack(spacing: 0) { s.actions }; s.content }
      }
    }
  }
}
func sectionActions() {
  let w = _ApxTestWindow(Acting())
  expect(w.texts, ["n1", "h", "a", "f", "add", "more1", "2 2", "one", "two1", "b", "c", "1 0", "d"], "in no list they stand after the section")
  w.tap("n1")
  expect(w.texts, ["n2", "h", "a", "f", "add", "more2", "2 2", "one", "two2", "b", "c", "1 0", "d"])
}

func corners() {
  expect(Edge.Corner.Set.top.contains(.topTrailing), true); expect(Edge.Corner.Set.top.contains(.bottomLeading), false)
  expect(Edge.Corner.Set.top.union(.bottom), .all); expect(Edge.Corner.Set.leading.intersection(.top), .topLeading)
  expect(Edge.Corner.Style.concentric, .concentric(minimum: 0)); expect(Edge.Corner.Style.concentric == 0, false); expect(Edge.Corner.Style.fixed(3), 3)
  expect(RoundedRectangularShapeCorners(topLeading: 4)[.topLeading], 4); expect(RoundedRectangularShapeCorners(topLeading: 4)[.bottomLeading], 0)
  var i = RectangleCornerInsets(); i.topLeading = CGSize(width: 5, height: 7); i.bottomLeading = CGSize(width: 9, height: 2)
  expect(EdgeInsets(top: 1, leading: 1, bottom: 1, trailing: 1).inset(by: i), EdgeInsets(top: 8, leading: 10, bottom: 3, trailing: 1))
  expect(EdgeInsets().inset(by: i, edges: .bottom), EdgeInsets(top: 0, leading: 0, bottom: 2, trailing: 0))
  var c = EdgeInsets(top: 1, leading: 1, bottom: 1, trailing: 1)
  expect(_ApxTestWindow(GeometryReader { g in let _ = c = EdgeInsets().inset(by: g.containerCornerInsets); word("x") }).texts, ["x"])
  expect(c, EdgeInsets(), "no corner of the window is covered")
}

/// What moves with its group keeps its place in it.
func groups() {
  expect(_ApxTestWindow(HStack(spacing: 0) { word("ab"); word("c") }.geometryGroup().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)).screen, ["ab at 0,0", "c at 2,0"])
  expect(_ApxTestWindow(VStack(spacing: 0) { Group { word("a"); word("b") }.geometryGroup() }).texts, ["a", "b"], "one for each view")
}

func labels() {
  func screen(_ v: some View) -> [String] { _ApxTestWindow(v.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)).screen }
  let l = Label { word("t") } icon: { word("i") }
  expect(screen(l), ["i at 0,0", "t at 9,0"])
  expect(screen(l.labelIconToTitleSpacing(2)), ["i at 0,0", "t at 3,0"])
  expect(screen(l.labelIconToTitleSpacing(2).labelReservedIconWidth(5)), ["i at 2,0", "t at 7,0"], "the icon is in the middle of its room")
}

let recentTests: [(String, () -> Void)] = [("section actions", sectionActions), ("corners", corners), ("geometry groups", groups), ("labels", labels)]
