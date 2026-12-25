// Corners that follow those around them, and plates of glass that belong together.
import SwiftUI

struct Shapes: View {
  var body: some View {
    VStack(spacing: 20) {
      ZStack {
        RoundedRectangle(cornerRadius: 40).fill(.red)
        ConcentricRectangle().fill(.blue).padding(10)
      }
      .frame(width: 200, height: 200).containerShape(RoundedRectangle(cornerRadius: 40))
      ConcentricRectangle(corners: .fixed(20)).fill(.blue).frame(width: 100, height: 100)
      Color.green.frame(width: 100, height: 40).backgroundExtensionEffect()
      Text("shapes")
    }
  }
}
struct Plates: View {
  @Namespace private var space
  @State private var isOpen = false
  var body: some View {
    GlassEffectContainer(spacing: 20) {
      VStack(spacing: 20) {
        HStack(spacing: 4) {
          ForEach(0 ..< 3) { i in Text("p\(i)").frame(width: 50, height: 50).glassEffect().glassEffectUnion(id: i < 2 ? 0 : 1, namespace: space) }
        }
        Text("first").padding().glassEffect().glassEffectID("a", in: space)
        if isOpen { Text("second").padding().glassEffect().glassEffectID("b", in: space).glassEffectTransition(.materialize) }
        Button("open") { withAnimation { isOpen.toggle() } }
      }
    }
  }
}
