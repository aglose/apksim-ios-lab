// What came to SwiftUI late or was left for last: an editor of an AttributedString, an exporter of items, events of all fingers, elements that
// nobody sees, and documents that are stores of SwiftData.
import AuthenticationServices
import CoreTransferable
import Observation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

@main enum Start {
  /// A DocumentGroup is the first scene of its app, so it is a launch of its own.
  static func main() { if UserDefaults.standard.bool(forKey: "documents") { Shelves.main() } else { Pages.main() } }
}
struct Pages: App {
  var body: some Scene {
    WindowGroup {
      TabView {
        Tab("Editor", systemImage: "pencil") { EditorPage() }
        Tab("Other", systemImage: "star") { OtherPage() }
      }
    }
  }
}

// MARK: The editor

struct MarkKey: AttributedStringKey { typealias Value = Bool; static let name = "dev.apksim.mark" }
struct RestScope: AttributeScope {
  let foregroundColor: AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute
  let font: AttributeScopes.SwiftUIAttributes.FontAttribute
  let mark: MarkKey
}
/// What is marked is red, and nothing else has a colour.
struct MarksAreRed: AttributedTextValueConstraint {
  typealias Scope = RestScope
  typealias AttributeKey = AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute
  func constrain(_ container: inout Attributes) { container.foregroundColor = container.mark == true ? .red : nil }
}
struct Rules: AttributedTextFormattingDefinition {
  typealias Scope = RestScope
  var body: some AttributedTextFormattingDefinition<RestScope> {
    MarksAreRed()
    AttributedTextFormatting.ValueConstraint(for: \.font, values: [nil, .body.bold()], default: nil)
  }
}
struct EditorPage: View {
  @State private var text = AttributedString("Hello world")
  @State private var selection = AttributedTextSelection()
  @State private var rules = false
  /// Each run: b(old), m(arked), r(ed), u(nderlined), and its letters.
  private var told: String {
    text.runs.map { r in
      let f = (r.font != nil ? "b" : "") + (r[MarkKey.self] == true ? "m" : "") + (r.foregroundColor == .red ? "r" : "") + (r[AttributeScopes.SwiftUIAttributes.UnderlineStyleAttribute.self] != nil ? "u" : "")
      return "\(f)<\(String(text[r.range].characters))>"
    }.joined()
  }
  private var place: String {
    func n(_ i: AttributedString.Index) -> Int { text.characters.distance(from: text.startIndex, to: i) }
    switch selection.indices(in: text) {
    case .insertionPoint(let i): return "at \(n(i))"
    case .ranges(let r): return "from " + r.ranges.map { "\(n($0.lowerBound)) to \(n($0.upperBound))" }.joined(separator: ", ")
    }
  }
  private func select(_ word: String) { if let r = text.range(of: word) { selection = AttributedTextSelection(range: r) } }
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      if rules { editor.attributedTextFormattingDefinition(Rules()) } else { editor }
      Text("text \(told)")
      Text(place)
      HStack(spacing: 14) {
        Button("Bold") { text.transformAttributes(in: &selection) { $0.font = $0.font == nil ? .body.bold() : nil } }
        Button("Mark") { text.transformAttributes(in: &selection) { $0[MarkKey.self] = true } }
        Button("Underline") { text.transformAttributes(in: &selection) { $0[AttributeScopes.SwiftUIAttributes.UnderlineStyleAttribute.self] = .single } }
        Button("Swap") { text.replaceSelection(&selection, withCharacters: "there") }
      }
      HStack(spacing: 14) {
        Button("Select world") { select("world") }
        Button("Select all") { selection = AttributedTextSelection(range: text.startIndex..<text.endIndex) }
        Button("End") { selection = AttributedTextSelection(insertionPoint: text.endIndex) }
        Button("Rules") { rules.toggle() }
      }
      Spacer()
    }.padding()
  }
  private var editor: some View { TextEditor(text: $text, selection: $selection).frame(height: 120).border(.gray) }
}

// MARK: The others

struct Card: Transferable, Codable {
  var name: String
  static var transferRepresentation: some TransferRepresentation {
    DataRepresentation(exportedContentType: .plainText) { c in
      if c.name == "bad" { throw CocoaError(.fileWriteUnknown) }
      return Data("card of \(c.name)".utf8)
    }.suggestedFileName { $0.name }
    CodableRepresentation(contentType: .json)
  }
}
struct OtherPage: View {
  @State private var one = false
  @State private var many = false
  @State private var asJSON = false
  @State private var bad = false
  @State private var none = false
  @State private var done = "nothing"
  @State private var fingers = "no fingers"
  @State private var most = 0
  @State private var pressed = "no bar"
  @Environment(\.authorizationController) private var authorization
  private func tell(_ r: Result<URL, any Error>) {
    switch r {
    case .success(let u): done = "wrote \(u.lastPathComponent): \((try? String(contentsOf: u, encoding: .utf8)) ?? "?")"
    case .failure(let e): done = "failed \((e as NSError).code)"
    }
  }
  var body: some View {
    VStack(spacing: 14) {
      Text(done)
      Button("Export card") { one = true }.fileExporter(isPresented: $one, item: Card(name: "ann"), onCompletion: tell) { done = "cancelled" }
      Button("Export as JSON") { asJSON = true }.fileExporter(isPresented: $asJSON, item: Card(name: "bob"), contentTypes: [.png, .json], defaultFilename: "own", onCompletion: tell)
      Button("Export cards") { many = true }.fileExporter(isPresented: $many, items: [Card(name: "cy"), Card(name: "di")]) { if case .success(let u) = $0 { done = "wrote \(u.count)" } }
      Button("Export bad") { bad = true }.fileExporter(isPresented: $bad, item: Card(name: "bad"), onCompletion: tell)
      Button("Export nothing") { none = true; done = "none" }.fileExporter(isPresented: $none, item: nil as Card?, onCompletion: tell)
      Text(fingers)
      Color.yellow.frame(width: 300, height: 140)
        .gesture(SpatialEventGesture().onChanged { all in
          most = max(most, all.count)
          let f = all.first!
          fingers = "\(all.count) down at \(Int(f.location.x)),\(Int(f.location.y))"
        }.onEnded { all in fingers = "\(all.count) \(all.allSatisfy { $0.phase == .ended } ? "ended" : "?"), most \(most)" })
      Canvas { c, size in for i in 0..<3 { c.fill(Path(CGRect(x: Double(i) * 100, y: 0, width: 80, height: size.height)), with: .color(.blue)) } }
        .frame(width: 300, height: 60)
        .accessibilityChildren {
          HStack(spacing: 20) { ForEach(0..<3) { i in Rectangle().frame(width: 80).accessibilityLabel("bar \(i)").accessibilityAction { pressed = "bar \(i) pressed" } } }
        }
      Text(pressed)
      Button("Passkey") {
        Task {
          let p = ASAuthorizationPlatformPublicKeyCredentialProvider(relyingPartyIdentifier: "example.com")
          do {
            guard case .passkeyRegistration(let new) = try await authorization.performRequest(p.createCredentialRegistrationRequest(challenge: Data([1, 2]), name: "ann", userID: Data("7".utf8))),
                  case .passkeyAssertion(let old) = try await authorization.performRequests([p.createCredentialAssertionRequest(challenge: Data([3]))]) else { return }
            done = "signed in \(new.credentialID == old.credentialID) \(String(decoding: old.userID, as: UTF8.self))"
            _ = try await authorization.performRequest(p.createCredentialAssertionRequest(challenge: Data([3])))
          } catch { done += (error as? ASAuthorizationError)?.code == .canceled ? ", then cancelled" : "\(error)" }
        }
      }
      Button("Be documents") { UserDefaults.standard.set(true, forKey: "documents"); done = "documents next" }
    }
  }
}

// MARK: Documents of SwiftData

extension UTType { static var shelf: UTType { UTType(exportedAs: "dev.apksim.shelf") } }
struct Shelves: App {
  var body: some Scene {
    DocumentGroup(editing: Item.self, contentType: .shelf) { ShelfPage() } prepareDocument: { $0.insert(Item("first")) }
  }
}
struct ShelfPage: View {
  @Environment(\.modelContext) private var context
  private var _items: Query<Item, [Item]> = Query(sort: \Item.title)
  var body: some View {
    VStack(spacing: 12) {
      Text("items " + _items.wrappedValue.map(\.title).joined(separator: " "))
      Button("add") { context.insert(Item("more\(_items.wrappedValue.count)")) }
      Button("leave") { UserDefaults.standard.set(false, forKey: "documents") }
    }
  }
}
/// As `@Model` writes it.
final class Item: PersistentModel {
  private let registrar = ObservationRegistrar()
  private var backing: any BackingData<Item>
  var persistentBackingData: any BackingData<Item> { get { backing } set { backing = newValue } }
  static var schemaMetadata: [Schema.PropertyMetadata] { [.init(name: "title", keypath: \Item.title)] }
  init(backingData: any BackingData<Item>) { backing = backingData }
  init(_ title: String) { backing = Item.createBackingData(); self.title = title }
  var title: String {
    get { registrar.access(self, keyPath: \.title); return getValue(forKey: \.title) }
    set { registrar.withMutation(of: self, keyPath: \.title) { setValue(forKey: \.title, to: newValue) } }
  }
}
