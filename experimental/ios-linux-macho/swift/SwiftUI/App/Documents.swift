// DocumentGroup: an app whose windows are files. The kit's UIDocument reads, saves and undoes; the browser in front of it is a list of ours.
#if canImport(UIKit)
import Combine
import CoreGraphics
import Foundation
import UIKit
import UniformTypeIdentifiers

/// A document with an identity of its own: it is saved from a snapshot, and an undo that the app registers says that it changed.
@preconcurrency public protocol ReferenceFileDocument: ObservableObject, Sendable {
  associatedtype Snapshot
  typealias ReadConfiguration = FileDocumentReadConfiguration
  typealias WriteConfiguration = FileDocumentWriteConfiguration
  static var readableContentTypes: [UTType] { get }
  static var writableContentTypes: [UTType] { get }
  init(configuration: ReadConfiguration) throws
  func snapshot(contentType: UTType) throws -> Snapshot
  func fileWrapper(snapshot: Snapshot, configuration: WriteConfiguration) throws -> FileWrapper
}
extension ReferenceFileDocument { public static var writableContentTypes: [UTType] { readableContentTypes } }

public struct FileDocumentConfiguration<Document: FileDocument> {
  @Binding public var document: Document
  public var fileURL: URL?
  public var isEditable: Bool
}
public struct ReferenceFileDocumentConfiguration<Document: ReferenceFileDocument> {
  @ObservedObject public var document: Document
  public var fileURL: URL?
  public var isEditable: Bool
}
/// What a view inside asks for with `\.documentConfiguration`.
public struct DocumentConfiguration: Equatable, Sendable {
  public var fileURL: URL?
  public var isEditable: Bool
}
extension EnvironmentValues {
  private enum Document {}
  private enum Undo {}
  public internal(set) var documentConfiguration: DocumentConfiguration? { get { self[_ApxKey(Document.self, nil)] } set { self[_ApxKey(Document.self, nil)] = newValue } }
  /// That of the document around: `undoManager` answers with it before it asks the window.
  var documentUndo: UndoManager? { get { self[_ApxKey(Undo.self, nil)] } set { self[_ApxKey(Undo.self, nil)] = newValue } }
}

public struct DocumentGroup<Document, Content: View>: Scene {
  public typealias Body = Never
  let kind: _ApxDocumentKind
  public static func _apxPart(_ s: Self, _ old: _ApxPartNode?, _ cx: _ApxContext) -> _ApxPartNode {
    let n = old as? _ApxWindowPart ?? _ApxWindowPart(cx)
    n.context = cx; n.content = { AnyView(_ApxWindowRoot { _ApxDocumentBrowser(kind: s.kind) }) }
    return n
  }
}
extension DocumentGroup where Document: FileDocument {
  nonisolated public init(newDocument: @autoclosure @escaping () -> Document, @ViewBuilder editor: @escaping (FileDocumentConfiguration<Document>) -> Content) { kind = Self.kind(newDocument, editor) }
  nonisolated public init(viewing documentType: Document.Type, @ViewBuilder viewer: @escaping (FileDocumentConfiguration<Document>) -> Content) { kind = Self.kind(nil, viewer) }
  nonisolated private static func kind(_ new: (() -> Document)?, _ editor: @escaping (FileDocumentConfiguration<Document>) -> Content) -> _ApxDocumentKind {
    _ApxDocumentKind(reads: Document.readableContentTypes, writes: Document.writableContentTypes, isEditable: new != nil) { file, isNew in
      var now = isNew ? new?() : nil
      file.read = { now = try Document(configuration: $0) }
      file.write = { try now?.fileWrapper(configuration: $0) }
      // A binding outlives the page, and with it the file, when the app keeps one: `file` stays weak in it. The undo manager is the file's own.
      file.show = { [weak file] in
        guard let first = now, let shown = file else { return AnyView(EmptyView()) }
        // The value before is what an undo goes back to, and an undo of that comes here again.
        func set(_ v: Document) {
          guard let file, file.isEditable, let was = now else { return }
          now = v
          file.undoManager.registerUndo(withTarget: file) { _ in set(was) }
          file.updateChangeCount(.done)                       // the group of the undo closes only with the turn, and the document may close before
          file.objectWillChange.send()
        }
        return AnyView(editor(.init(document: Binding(get: { now ?? first }, set: { set($0) }), fileURL: shown.fileURL, isEditable: shown.isEditable)))
      }
    }
  }
}
extension DocumentGroup where Document: ReferenceFileDocument {
  nonisolated public init(newDocument: @escaping () -> Document, @ViewBuilder editor: @escaping (ReferenceFileDocumentConfiguration<Document>) -> Content) { kind = Self.kind(newDocument, editor) }
  nonisolated public init(viewing documentType: Document.Type, @ViewBuilder viewer: @escaping (ReferenceFileDocumentConfiguration<Document>) -> Content) { kind = Self.kind(nil, viewer) }
  nonisolated private static func kind(_ new: (() -> Document)?, _ editor: @escaping (ReferenceFileDocumentConfiguration<Document>) -> Content) -> _ApxDocumentKind {
    _ApxDocumentKind(reads: Document.readableContentTypes, writes: Document.writableContentTypes, isEditable: new != nil) { file, isNew in
      var now = isNew ? new?() : nil
      file.read = { now = try Document(configuration: $0) }
      file.write = { c in try now.map { try $0.fileWrapper(snapshot: $0.snapshot(contentType: c.contentType), configuration: c) } }
      file.show = { [weak file] in
        guard let now, let file else { return AnyView(EmptyView()) }
        return AnyView(_ApxReferenceEditor(document: now) { editor(.init(document: $0, fileURL: file.fileURL, isEditable: file.isEditable)) })
      }
    }
  }
}
/// The editor's closure reads the document: it runs again when that changes.
private struct _ApxReferenceEditor<Document: ReferenceFileDocument, Content: View>: View {
  @ObservedObject var document: Document
  let editor: (Document) -> Content
  var body: some View { editor(document) }
}

/// A kind of document without its type. `fill` gives a file the closures that know the type; true: for a new one.
struct _ApxDocumentKind {
  let reads: [UTType], writes: [UTType], isEditable: Bool, fill: (_ApxDocumentFile, Bool) -> Void
  nonisolated init(reads: [UTType], writes: [UTType], isEditable: Bool, fill: @escaping (_ApxDocumentFile, Bool) -> Void) { self.reads = reads; self.writes = writes; self.isEditable = isEditable; self.fill = fill }
  func type(of u: URL) -> UTType? { UTType(filenameExtension: u.pathExtension).flatMap { t in reads.contains { t.conforms(to: $0) } ? t : nil } }
}
final class _ApxDocumentFile: UIDocument, ObservableObject {
  let objectWillChange = ObservableObjectPublisher()
  var read: (FileDocumentReadConfiguration) throws -> Void = { _ in }, write: (FileDocumentWriteConfiguration) throws -> FileWrapper? = { _ in nil }, show: () -> AnyView = { AnyView(EmptyView()) }, ends: () -> Void = {}
  var type = UTType.data, isEditable = false
  /// As it was read or written last: the app may keep parts of it.
  private var existing: FileWrapper?
  private(set) var failure: (any Error)?
  override func load(fromContents contents: Any, ofType typeName: String?) throws {
    let w = contents as? FileWrapper ?? FileWrapper(regularFileWithContents: contents as? Data ?? Data())
    if w.filename == nil { w.filename = fileURL.lastPathComponent }
    do { try read(.init(contentType: type, file: w)) } catch { failure = error; throw error }
    existing = w; objectWillChange.send()
  }
  override func contents(forType typeName: String) throws -> Any {
    guard let w = try write(.init(contentType: type, existingFile: existing)) else { throw CocoaError(.fileWriteUnknown) }
    existing = w; return w
  }
  override func close(completionHandler: ((Bool) -> Void)? = nil) { ends(); super.close(completionHandler: completionHandler) }
  override var savingFileType: String? { type.identifier }
}

/// Which document is open.
final class _ApxOpenDocument: ObservableObject {
  @Published var file: _ApxDocumentFile?
  @Published var isShown = false
  @Published var failure: String?
  @Published var files: [URL] = []
  private let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
  func look(_ kind: _ApxDocumentKind) {
    let all = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
    files = all.filter { kind.type(of: $0) != nil }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
  }
  func open(_ u: URL, _ kind: _ApxDocumentKind) {
    if isShown, file?.fileURL.standardizedFileURL == u.standardizedFileURL { return }
    guard let type = kind.type(of: u) else { failure = u.lastPathComponent; return }
    let f = _ApxDocumentFile(fileURL: u)
    f.type = type; f.isEditable = kind.isEditable && kind.writes.contains { type.conforms(to: $0) }
    kind.fill(f, false)
    let isScoped = u.startAccessingSecurityScopedResource()
    f.open { ok in MainActor.assumeIsolated { if ok { self.show(f) } else { if isScoped { u.stopAccessingSecurityScopedResource() }; self.failure = u.lastPathComponent } } }
  }
  /// UNDOCUMENTED: the name of a new one.
  func create(_ kind: _ApxDocumentKind) {
    let type = kind.writes.first ?? .data
    var n = 1, u: URL
    repeat {
      u = folder.appendingPathComponent(n == 1 ? "Untitled" : "Untitled \(n)")
      if let e = type.preferredFilenameExtension { u.appendPathExtension(e) }
      n += 1
    } while FileManager.default.fileExists(atPath: u.path)
    let f = _ApxDocumentFile(fileURL: u)
    f.type = type; f.isEditable = true
    kind.fill(f, true)
    f.save(to: u, for: .forCreating) { ok in MainActor.assumeIsolated { if ok { self.show(f) } else { self.failure = u.lastPathComponent } } }
  }
  private func show(_ f: _ApxDocumentFile) { let was = isShown ? file : nil; file = f; isShown = true; was?.close(completionHandler: nil) }
  /// Closing saves. The page goes on showing the document while it moves away.
  func close(_ kind: _ApxDocumentKind) {
    isShown = false
    let f = file
    f?.close { _ in f?.fileURL.stopAccessingSecurityScopedResource(); MainActor.assumeIsolated { self.look(kind) } }
  }
}
/// UNDOCUMENTED how it looks: a phone shows its own browser of files. The app's documents, a new one, and those elsewhere through the kit's browser;
/// the open one is a page above the list, with its name as the title.
struct _ApxDocumentBrowser: View {
  let kind: _ApxDocumentKind
  @StateObject private var open = _ApxOpenDocument()
  @State private var picks = false
  var body: some View {
    NavigationStack {
      List {
        if kind.isEditable { Button("Create Document") { open.create(kind) } }
        ForEach(open.files, id: \.self) { u in Button(u.deletingPathExtension().lastPathComponent) { open.open(u, kind) } }
      }
      .navigationTitle("Documents")
      .toolbar { ToolbarItem(placement: .primaryAction) { Button("Browse") { picks = true } } }
      .navigationDestination(isPresented: Binding(get: { open.isShown }, set: { if !$0 { open.close(kind) } })) { if let f = open.file { _ApxDocumentPage(file: f).id(ObjectIdentifier(f)) } }
    }
    .onAppear { open.look(kind) }
    .onOpenURL { if $0.isFileURL { open.open($0, kind) } }
    .fileImporter(isPresented: $picks, allowedContentTypes: kind.reads) { if case .success(let u) = $0 { open.open(u, kind) } }
    .alert("The document “\(open.failure ?? "")” could not be opened.", isPresented: Binding(get: { open.failure != nil }, set: { if !$0 { open.failure = nil } })) { Button("OK", role: .cancel) {} }
  }
}
private struct _ApxDocumentPage: View {
  @ObservedObject var file: _ApxDocumentFile
  var body: some View {
    file.show()
      .environment(\.documentConfiguration, DocumentConfiguration(fileURL: file.fileURL, isEditable: file.isEditable))
      .environment(\.documentUndo, file.undoManager)
      .navigationTitle(file.fileURL.deletingPathExtension().lastPathComponent).navigationBarTitleDisplayMode(.inline)
  }
}

// MARK: Exporting one

/// To the exporter for values: it asks once, when the browser comes.
private struct _ApxReferenceExport<D: ReferenceFileDocument>: FileDocument {
  static var readableContentTypes: [UTType] { D.readableContentTypes }
  static var writableContentTypes: [UTType] { D.writableContentTypes }
  nonisolated(unsafe) let document: D
  init(_ d: D) { document = d }
  init(configuration c: ReadConfiguration) throws { document = try D(configuration: c) }
  func fileWrapper(configuration c: WriteConfiguration) throws -> FileWrapper { try document.fileWrapper(snapshot: document.snapshot(contentType: c.contentType), configuration: c) }
}
extension View {
  nonisolated public func fileExporter<D: ReferenceFileDocument>(isPresented: Binding<Bool>, document: D?, contentType: UTType, defaultFilename: String? = nil, onCompletion: @escaping (Result<URL, any Error>) -> Void) -> some View {
    fileExporter(isPresented: isPresented, document: document.map { _ApxReferenceExport($0) }, contentType: contentType, defaultFilename: defaultFilename, onCompletion: onCompletion)
  }
  nonisolated public func fileExporter<C: Collection>(isPresented: Binding<Bool>, documents: C, contentType: UTType, onCompletion: @escaping (Result<[URL], any Error>) -> Void) -> some View where C.Element: ReferenceFileDocument {
    fileExporter(isPresented: isPresented, documents: documents.map { _ApxReferenceExport($0) }, contentType: contentType, onCompletion: onCompletion)
  }
  nonisolated public func fileExporter<D: ReferenceFileDocument>(isPresented: Binding<Bool>, document: D?, contentTypes: [UTType] = [], defaultFilename: String? = nil, onCompletion: @escaping (Result<URL, any Error>) -> Void, onCancellation: @escaping () -> Void) -> some View {
    fileExporter(isPresented: isPresented, document: document.map { _ApxReferenceExport($0) }, contentTypes: contentTypes, defaultFilename: defaultFilename, onCompletion: onCompletion, onCancellation: onCancellation)
  }
}
#endif
