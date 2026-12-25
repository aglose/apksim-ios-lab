// What iOS 18 and 26 added to SwiftUI. One page for each group of things, opened by its name in a URL: checkuinew://Texts.
import SwiftUI

@main
struct CheckUINewApp: App {
  init() { setvbuf(stdout, nil, _IOLBF, 0) }
  var body: some Scene { WindowGroup { Pages() } }
}

struct Pages: View {
  @State private var page = "none"
  var body: some View {
    Group {
      switch page {
      case "Texts": Texts()
      case "Shapes": Shapes()
      case "Glass": Plates()
      case "Sections": Sections()
      case "Index": Letters()
      case "Tabs": Tabs()
      case "Search": Searching(isSmall: false)
      case "Small": Searching(isSmall: true)
      case "Controls": Controls()
      case "Worded": Worded()
      case "Colors": Colors()
      case "Snaps": Snaps()
      case "Finding": Finding()
      case "Accepted": Accepted()
      default: Text("page \(page)")
      }
    }
    .onOpenURL { page = $0.host ?? "none" }
  }
}
