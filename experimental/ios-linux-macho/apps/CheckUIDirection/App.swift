// What is right only from left to right, at the default text size, upright, or in one locale's digits.
import SwiftUI
import UIKit

// A page for each, opened by its name in a URL: checkuidirection://Fills.
@main
struct CheckUIDirectionApp: App {
  var body: some Scene { WindowGroup { Pages() } }
}
struct Pages: View {
  @State private var page = "none"
  var body: some View {
    Group {
      switch page {
      case "Fills": Fills()
      case "Leaves": Leaves()
      case "Around": Around()
      case "Digits": Digits()
      default: Text("page \(page)")
      }
    }
    .onOpenURL { page = $0.host ?? "none" }
  }
}

// MARK: What fills, or stands at a point of its view

struct Fills: View {
  @State private var turned = false
  var body: some View {
    VStack(spacing: 10) {
      Button("Turn") { turned.toggle() }
      row("gradient") { LinearGradient(stops: [.init(color: .red, location: 0.4), .init(color: .white, location: 0.6)], startPoint: .leading, endPoint: .trailing) }
      row("radial") { RadialGradient(stops: [.init(color: .red, location: 0.9), .init(color: .white, location: 1)], center: .leading, startRadius: 0, endRadius: 100) }
      row("scaled") { Color.red.scaleEffect(x: 0.25, anchor: .leading) }
      row("visual") { Color.red.visualEffect { e, _ in e.scaleEffect(x: 0.25, anchor: .leading) } }
      row("slider") { Slider(value: .constant(0.5)).tint(.red) }
      row("progress") { ProgressView(value: 0.5).tint(.red) }
      row("gauge") { Gauge(value: 0.5) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity).tint(.red) }
      row("symbol") { Image(systemName: "rectangle.portrait.and.arrow.forward").resizable().foregroundStyle(.red) }
    }
  }
  /// The name stays where it is; what is beside it is 200 wide and begins 110 further on.
  private func row<C: View>(_ name: String, @ViewBuilder _ content: () -> C) -> some View {
    HStack(spacing: 0) {
      Text(name).frame(width: 110, alignment: .leading)
      content().environment(\.layoutDirection, turned ? .rightToLeft : .leftToRight).frame(width: 200, height: 30).background(Color.white)
    }.frame(width: 310)
  }
}

// MARK: Pages of a TabView, turned and with the screen on its side

struct Leaves: View {
  @State private var turned = true
  @State private var at = 0
  var body: some View {
    VStack {
      HStack { Button("Turn") { turned.toggle() }; Button("Last") { at = 2 }; Text("at \(at)") }
      TabView(selection: $at) { ForEach(0 ..< 3) { i in Text("leaf \(i)").frame(maxWidth: .infinity, maxHeight: .infinity).tag(i) } }
        .tabViewStyle(.page).environment(\.layoutDirection, turned ? .rightToLeft : .leftToRight)
    }
  }
}

// MARK: What an app has set around a stack reaches its pages and its sheets

struct Around: View {
  var body: some View {
    NavigationStack {
      VStack(spacing: 12) { NavigationLink("Further") { Says(name: "page") }; Says(name: "root"); Sheet() }.navigationTitle("Around")
    }
    .environment(\.layoutDirection, .rightToLeft).dynamicTypeSize(.xLarge)
  }
}
struct Sheet: View {
  @State private var isShown = false
  var body: some View { Button("Sheet") { isShown = true }.sheet(isPresented: $isShown) { Says(name: "sheet"); Button("Close") { isShown = false } } }
}
struct Says: View {
  let name: String
  @Environment(\.layoutDirection) private var direction
  @Environment(\.dynamicTypeSize) private var size
  @Environment(\.verticalSizeClass) private var height
  var body: some View { Text("\(name) \(direction == .rightToLeft ? "right" : "left") \(String(describing: size)) \(height == .compact ? "low" : "high")") }
}

// MARK: Numbers that no text of the app says

struct Digits: View {
  @State private var days: Set<DateComponents> = []
  private let start = Date()
  var body: some View {
    VStack {
      List { Text("Mail").badge(12) }.frame(height: 90)
      ProgressView(timerInterval: start.addingTimeInterval(-7200) ... start.addingTimeInterval(-3600), countsDown: false)
      MultiDatePicker("Days", selection: $days)
    }.environment(\.locale, Locale(identifier: "ar_EG"))
  }
}
