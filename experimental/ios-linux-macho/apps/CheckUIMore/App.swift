// One page for each group of things, opened by its name in a URL: checkuimore://Cells.
import SwiftUI

@main
struct CheckUIMoreApp: App {
  init() { setvbuf(stdout, nil, _IOLBF, 0) }
  var body: some Scene { WindowGroup { Pages() } }
}

struct Pages: View {
  @State private var page = "none"
  var body: some View {
    Group {
      switch page {
      case "Cells": Table().ignoresSafeArea()
      case "Grid": Collection().ignoresSafeArea()
      case "Fields": Fields()
      case "Chat": NavigationStack { Chat() }
      case "Bottom": Bottom(ignores: false)
      case "Ignores": Bottom(ignores: true)
      case "Long": Long()
      case "Scopes": Scopes()
      case "Effects": Effects()
      case "Keys": Keys()
      case "Phases": Phases()
      case "Rows": EditedRows()
      case "Offered": Offered()
      case "Menus": SelectionMenus()
      case "Title": TitleMenu()
      case "Sets": Sets()
      case "Suggest": Suggest()
      case "Split": Columns()
      default: Text("page \(page)")
      }
    }
    .onOpenURL { page = $0.host ?? "none" }
  }
}
