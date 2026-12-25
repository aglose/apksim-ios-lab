// Modifiers that are accepted, and sliders and labels that are a little different.
import SwiftUI

struct Controls: View {
  @State private var value = 0.5
  @State private var text = "words"
  var body: some View {
    VStack(spacing: 20) {
      Text("value \(value, format: .number.precision(.fractionLength(2)))")
      Slider(value: $value, in: 0 ... 1, enabledBounds: 0.25 ... 0.75) { Text("bounded") } currentValueLabel: { Text("now") } ticks: { SliderTick(0.25); SliderTick("middle", 0.5) }
        .accessibilityIdentifier("bounded")
      Slider(value: $value).sliderThumbVisibility(.hidden).accessibilityIdentifier("bare")
      Label("near", systemImage: "star.fill").labelStyle(.titleAndIcon).labelIconToTitleSpacing(0)
      Label("far", systemImage: "star.fill").labelStyle(.titleAndIcon).labelIconToTitleSpacing(60).labelReservedIconWidth(40)
      TextField("field", text: $text).writingToolsBehavior(.disabled).writingToolsAffordanceVisibility(.hidden)
      TextField("complete", text: $text).writingToolsBehavior(.complete)
      TextField("suggested", text: $text).textInputSuggestions { Text("a word").textInputCompletion("a word") }
      Text("pencil").onPencilSqueeze { _ in text = "squeezed" }.onPencilDoubleTap { _ in text = "tapped" }
      HStack { Text("a"); Text("b") }.geometryGroup().handGestureShortcut(.primaryAction)
      Button("press") { text = "pressed" }.sensoryFeedback(.press(.button), trigger: text)
    }
    .padding()
  }
}
