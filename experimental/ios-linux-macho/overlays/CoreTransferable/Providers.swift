// Values of Transferable types in item providers, and by themselves: a value as data or as a file, and one made of either.
// UNDOCUMENTED: the errors, and which representation a type stands for that none has exactly; here the first that conforms to it.
import Foundation
import UniformTypeIdentifiers

extension Transferable {
  /// The compiler does not know that the items of a type's representation are of the type.
  public static var _apxTransferParts: [_ApxTransferPart<Self>] { transferRepresentation._apxParts() as Any as? [_ApxTransferPart<Self>] ?? [] }
}
private func chosen<T>(_ parts: [_ApxTransferPart<T>], _ fits: (UTType) -> Bool, _ type: UTType?) throws -> _ApxTransferPart<T> {
  guard let part = type.flatMap({ t in parts.first { $0.type == t } }) ?? parts.first(where: { type == nil || fits($0.type) }) else { throw _ApxTransferError.noSuchContent }
  return part
}
/// A folder of its own for one file.
private func folder() throws -> URL {
  let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
  try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  return url
}
extension _ApxTransferPart {
  /// Writes the item into the folder, under its own name or the suggested one.
  fileprivate func write(_ item: Item, into folder: URL) async throws -> URL {
    let sent = try await exportFile?(item)
    var name = suggestedName?(item)?.replacingOccurrences(of: "/", with: "-") ?? sent?.file.lastPathComponent ?? "Item"
    if (name as NSString).pathExtension.isEmpty, let ending = type.preferredFilenameExtension { name += "." + ending }
    let to = folder.appendingPathComponent(name)
    if let sent { try FileManager.default.copyItem(at: sent.file, to: to) } else { try await export!(item).write(to: to) }
    return to
  }
}

@available(iOS 18.2, *) extension Transferable {
  private func offered(_ type: UTType?) throws -> _ApxTransferPart<Self> {
    try chosen(Self._apxTransferParts.filter { $0.export != nil && $0.isOffered(self) }, { $0.conforms(to: type!) }, type)
  }
  private static func taken(_ type: UTType?) throws -> _ApxTransferPart<Self> {
    try chosen(_apxTransferParts.filter { $0.import != nil }, { type!.conforms(to: $0) }, type)
  }
  public init(importing data: Data, contentType: UTType?) async throws { self = try await Self.taken(contentType).import!(data) }
  public init(importing file: URL, contentType: UTType?) async throws {
    let part = try Self.taken(contentType ?? UTType(filenameExtension: file.pathExtension))
    if let take = part.importFile { self = try await take(ReceivedTransferredFile(file: file, isOriginalFile: true)) }
    else { self = try await part.import!(Data(contentsOf: file)) }
  }
  public func exported(as contentType: UTType?) async throws -> Data { try await offered(contentType).export!(self) }
  public func export(to destinationDirectory: URL, contentType: UTType?) async throws -> URL { try await offered(contentType).write(self, into: destinationDirectory) }
  public func withExportedFile<Result>(contentType: UTType?, fileHandler: (URL) async throws -> Result) async throws -> Result {
    let place = try folder()
    defer { try? FileManager.default.removeItem(at: place) }
    return try await fileHandler(export(to: place, contentType: contentType))
  }
  public var suggestedFilename: String? { Self._apxTransferParts.lazy.filter { $0.isOffered(self) }.compactMap { $0.suggestedName?(self) }.first }
  /// Those that somebody with this visibility gets.
  public func exportedContentTypes(_ visibility: TransferRepresentationVisibility = .all) -> [UTType] {
    Self._apxTransferParts.filter { $0.export != nil && $0.visibility.rank <= visibility.rank && $0.isOffered(self) }.map(\.type)
  }
  public func importedContentTypes() -> [UTType] { Self.importedContentTypes() }
  public static func exportedContentTypes(visibility: TransferRepresentationVisibility = .all) -> [UTType] {
    _apxTransferParts.filter { $0.export != nil && $0.visibility.rank <= visibility.rank }.map(\.type)
  }
  public static func importedContentTypes() -> [UTType] { _apxTransferParts.filter { $0.import != nil }.map(\.type) }
}

private struct Unchecked<T>: @unchecked Sendable { let value: T }

extension NSItemProvider {
  /// Everything that the value's type can give. UNDOCUMENTED: when the value is made; here with the first that is loaded, unless a condition or
  /// a name depends on it.
  @nonobjc public func register<T: Transferable>(_ transferable: @autoclosure @escaping @Sendable () -> T) {
    let parts = T._apxTransferParts.filter { $0.export != nil }
    let needed = parts.contains { $0.condition != nil || $0.suggestedName != nil } ? transferable() : nil
    let make: @Sendable () -> T = { needed ?? transferable() }
    if let needed, let name = parts.lazy.compactMap({ $0.suggestedName?(needed) }).first { suggestedName = name }
    for part in parts where needed.map(part.isOffered) ?? true {
      let visibility: NSItemProviderRepresentationVisibility = part.visibility == .all ? .all : part.visibility == .team ? .team : .ownProcess
      if let file = part.exportFile {
        registerFileRepresentation(forTypeIdentifier: part.type.identifier, fileOptions: part.opensInPlace ? .openInPlace : [], visibility: visibility) { done in
          let done = Unchecked(value: done)
          Task { do { done.value(try await file(make()).file, false, nil) } catch { done.value(nil, false, error) } }
          return nil
        }
      } else {
        registerDataRepresentation(forTypeIdentifier: part.type.identifier, visibility: visibility) { done in
          let done = Unchecked(value: done)
          Task { do { done.value(try await part.export!(make()), nil) } catch { done.value(nil, error) } }
          return nil
        }
      }
    }
  }

  /// The first of the type's representations that the provider has something for. UNDOCUMENTED: where the handler is called.
  @nonobjc public func loadTransferable<T: Transferable>(type transferableType: T.Type, completionHandler: @escaping @Sendable (Result<T, any Error>) -> Void) -> Progress {
    let progress = Progress(totalUnitCount: 1)
    let ended: @Sendable (Result<T, any Error>) -> Void = { r in progress.completedUnitCount = 1; completionHandler(r) }
    guard let part = T._apxTransferParts.first(where: { $0.import != nil && hasItemConformingToTypeIdentifier($0.type.identifier) }) else {
      ended(.failure(NSError(domain: NSItemProvider.errorDomain, code: NSItemProvider.ErrorCode.itemUnavailableError.rawValue)))
      return progress
    }
    let unavailable: @Sendable () -> any Error = { NSError(domain: NSItemProvider.errorDomain, code: NSItemProvider.ErrorCode.itemUnavailableError.rawValue) }
    if let take = part.importFile {
      let use: @Sendable (URL?, Bool, (any Error)?) -> Void = { url, isOriginal, error in
        guard let url else { return ended(.failure(error ?? unavailable())) }
        do {
          // A copy is gone when this returns, which is before the app has done with it.
          let place = isOriginal ? nil : try folder(), file = place?.appendingPathComponent(url.lastPathComponent) ?? url
          if place != nil { try FileManager.default.copyItem(at: url, to: file) }
          Task {
            let r: Result<T, any Error>
            do { r = .success(try await take(ReceivedTransferredFile(file: file, isOriginalFile: isOriginal))) } catch { r = .failure(error) }
            if let place { try? FileManager.default.removeItem(at: place) }
            ended(r)
          }
        } catch { ended(.failure(error)) }
      }
      if part.opensInPlace { _ = loadInPlaceFileRepresentation(forTypeIdentifier: part.type.identifier, completionHandler: use) }
      else { _ = loadFileRepresentation(forTypeIdentifier: part.type.identifier) { use($0, false, $1) } }
    } else {
      _ = loadDataRepresentation(forTypeIdentifier: part.type.identifier) { data, error in
        guard let data else { return ended(.failure(error ?? unavailable())) }
        Task { do { ended(.success(try await part.import!(data))) } catch { ended(.failure(error)) } }
      }
    }
    return progress
  }
}
