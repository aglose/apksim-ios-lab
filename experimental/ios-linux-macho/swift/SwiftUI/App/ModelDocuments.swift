// A DocumentGroup whose files something else keeps up: a store of SwiftData, for overlays/_SwiftData_SwiftUI. UIDocument brings the file into being and
// knows where it is; it neither reads nor saves it.
#if canImport(UIKit)
import Foundation
import UniformTypeIdentifiers

extension DocumentGroup {
  /// create: a new file in a folder of its own. editor: what shows the store at a place, which may write to it; `close` runs when its page is gone.
  nonisolated public init<Editor: View>(_apxStores type: UTType, isEditable: Bool, create: @escaping (URL) throws -> Void, close: @escaping (URL) -> Void, @ViewBuilder editor: @escaping (URL) -> Editor) {
    kind = _ApxDocumentKind(reads: [type], writes: [type], isEditable: isEditable) { file, isNew in
      file.write = { c in
        if !isNew || c.existingFile != nil { return try FileWrapper(url: file.fileURL, options: .immediate) }
        let place = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try create(place)
        defer { try? FileManager.default.removeItem(at: place) }
        return FileWrapper(regularFileWithContents: try Data(contentsOf: place))
      }
      file.show = { [weak file] in file.map { f in AnyView(editor(f.fileURL).onDisappear { close(f.fileURL) }) } ?? AnyView(EmptyView()) }
    }
  }
}
#endif
