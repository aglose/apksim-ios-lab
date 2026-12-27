// What an app from Xcode hands over in registers: plain enumerations and small structures that Apple's interface fixes. If ours are free, or the
// other way round, each side looks for them in another place, which an app compiled with our own module never shows. The reader's cursor and Core
// Location's sequences, which use such values, come with it.
import CoreLocation
import SwiftUI

@main struct CheckReaderApp: App { var body: some Scene { WindowGroup { Page() } } }

struct Line: Shape {
  static var role: ShapeRole { .stroke }
  func path(in r: CGRect) -> Path { Path(r) }
}
func name(_ r: ShapeRole) -> String { switch r { case .fill: "fill"; case .stroke: "stroke"; case .separator: "separator"; @unknown default: "?" } }
func role<S: Shape>(of s: S) -> String { name(S.role) }

struct Page: View {
  @AccessibilityFocusState private var isThere: Bool
  @AccessibilityFocusState private var place: Int?
  @Namespace private var names
  @State private var scale = 1
  @State private var said = "nothing"
  @State private var live = "live"
  @State private var seen: Set<Double> = []
  @State private var background: CLBackgroundActivitySession?
  @State private var monitor: CLMonitor?
  var body: some View {
    VStack(spacing: 10) {
      Text("there \(isThere ? "yes" : "no"), place \(place ?? 0)")
      Text(said)
      Text(live)
      Text("roles \(role(of: Rectangle())) \(role(of: Line()))")
      Text("target").accessibilityFocused($isThere)
      Text("three").accessibilityFocused($place, equals: 3).accessibilityHeading(.h2).foregroundStyle(.link)
      Button("To three") { place = 3 }
      HStack {
        Text("Speed").accessibilityLabeledPair(role: .label, id: 1, in: names)
        Text("42").accessibilityLabeledPair(role: .content, id: 1, in: names).accessibilityIdentifier("content")
      }
      Text("map").accessibilityZoomAction { a in
        scale += a.direction == .zoomIn ? 1 : -1
        said = "scale \(scale)"
      }
      ScrollView {
        VStack { ForEach(0..<20) { Text("row \($0)").frame(height: 40).scrollTransition { c, phase in c.opacity(phase.isIdentity ? 1 : 0.5 + abs(phase.value) / 10) } } }
      }.frame(height: 100)
      MeshGradient(width: 2, height: 2, locations: .bezierPoints([point(0, 0), point(1, 0), point(0, 1), point(1, 1)]), colors: .colors([.red, .green, .blue, .yellow])).frame(height: 40)
      Button("Go") {
        background = CLBackgroundActivitySession()
        Task { for try await u in CLLocationUpdate.liveUpdates() where u.stationary { live = "at \(Int(u.location?.coordinate.latitude ?? -1))" } }
      }
      Button("Watch") {
        Task {
          let m = await CLMonitor("reader")
          monitor = m
          await m.add(CLMonitor.CircularGeographicCondition(center: .init(latitude: 10, longitude: 20), radius: 100), identifier: "home")
          for try await e in await m.events { said = "\(e.identifier) \(e.state == .satisfied ? "in" : e.state == .unsatisfied ? "out" : "unknown")" }
        }
      }
    }
  }
  private func point(_ x: Float, _ y: Float) -> MeshGradient.BezierPoint {
    let p = SIMD2<Float>(x, y)
    return .init(position: p, leadingControlPoint: p, topControlPoint: p, trailingControlPoint: p, bottomControlPoint: p)
  }
}
