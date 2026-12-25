// The module CoreTransferable: how a value is given to other programs, by the documentation. A representation can be asked for its data
// and make the value again (`_apx...`); nothing drags or pastes with it here yet.
import Foundation
import UniformTypeIdentifiers

@preconcurrency public protocol Transferable: Sendable {
  associatedtype Representation: TransferRepresentation
  @TransferRepresentationBuilder<Self> static var transferRepresentation: Representation { get }
}
public protocol TransferRepresentation<Item>: Sendable {
  associatedtype Item: Transferable
  associatedtype Body: TransferRepresentation
  @TransferRepresentationBuilder<Item> var body: Body { get }
  /// Ours: the types of content that it can give and take, in order. An app's own representation is asked for its `body`.
  func _apxParts() -> [_ApxTransferPart<Item>]
}
extension TransferRepresentation {
  public func _apxParts() -> [_ApxTransferPart<Item>] {
    if Body.self == Never.self { return [] }
    return body._apxParts() as Any as? [_ApxTransferPart<Item>] ?? []
  }
}
public struct _ApxTransferPart<Item>: Sendable {
  public let type: UTType
  public var export: (@Sendable (Item) async throws -> Data)?
  public var `import`: (@Sendable (Data) async throws -> Item)?
  public var suggestedName: (@Sendable (Item) -> String?)?
  public var isOffered: @Sendable (Item) -> Bool = { _ in true }
}
public enum _ApxTransferError: Error { case noSuchContent }

extension Never: Transferable {
  public static var transferRepresentation: Never { fatalError() }
}
extension Never: TransferRepresentation {
  public typealias Item = Never
  public typealias Body = Never
  public var body: Never { return fatalError() }
}

@resultBuilder public struct TransferRepresentationBuilder<Item: Transferable> {
  public static func buildExpression<Content: TransferRepresentation>(_ content: Content) -> Content where Content.Item == Item { content }
  public static func buildBlock<Content: TransferRepresentation>(_ content: Content) -> Content where Content.Item == Item { content }
  public static func buildBlock<C1: TransferRepresentation, C2: TransferRepresentation>(_ c1: C1, _ c2: C2)
    -> TupleTransferRepresentation<Item, (C1, C2)> where C1.Item == Item, C2.Item == Item { .init((c1, c2)) }
  public static func buildBlock<C1: TransferRepresentation, C2: TransferRepresentation, C3: TransferRepresentation>(_ c1: C1, _ c2: C2, _ c3: C3)
    -> TupleTransferRepresentation<Item, (C1, C2, C3)> where C1.Item == Item, C2.Item == Item, C3.Item == Item { .init((c1, c2, c3)) }
  public static func buildBlock<C1: TransferRepresentation, C2: TransferRepresentation, C3: TransferRepresentation, C4: TransferRepresentation>(_ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4)
    -> TupleTransferRepresentation<Item, (C1, C2, C3, C4)> where C1.Item == Item, C2.Item == Item, C3.Item == Item, C4.Item == Item {
    .init((c1, c2, c3, c4))
  }
}
public struct TupleTransferRepresentation<Item: Transferable, Value>: TransferRepresentation {
  public typealias Body = Never
  let parts: [_ApxTransferPart<Item>]
  /// Of a tuple of representations.
  public init(_ value: Value) {
    func of<R: TransferRepresentation>(_ r: R) -> [_ApxTransferPart<Item>] { r._apxParts() as Any as? [_ApxTransferPart<Item>] ?? [] }
    parts = Mirror(reflecting: value).children.flatMap { child in (child.value as? any TransferRepresentation).map { of($0) } ?? [] }
  }
  public var body: Never { return fatalError() }
  public func _apxParts() -> [_ApxTransferPart<Item>] { parts }
}

/// Bytes that the app makes and reads.
public struct DataRepresentation<Item: Transferable>: TransferRepresentation {
  public typealias Body = Never
  var part: _ApxTransferPart<Item>
  public init(contentType: UTType, exporting: @escaping @Sendable (Item) async throws -> Data, importing: @escaping @Sendable (Data) async throws -> Item) {
    part = .init(type: contentType, export: exporting, import: importing)
  }
  public init(exportedContentType: UTType, exporting: @escaping @Sendable (Item) async throws -> Data) { part = .init(type: exportedContentType, export: exporting) }
  public init(importedContentType: UTType, importing: @escaping @Sendable (Data) async throws -> Item) { part = .init(type: importedContentType, import: importing) }
  public var body: Never { return fatalError() }
  public func _apxParts() -> [_ApxTransferPart<Item>] { [part] }
}

/// A Codable value, as JSON unless the app has coders of its own.
public struct CodableRepresentation<Item: Transferable & Codable, Encoder, Decoder>: TransferRepresentation {
  public typealias Body = Never
  var part: _ApxTransferPart<Item>
  public var body: Never { return fatalError() }
  public func _apxParts() -> [_ApxTransferPart<Item>] { [part] }
}
extension CodableRepresentation where Encoder == JSONEncoder, Decoder == JSONDecoder {
  public init(for itemType: Item.Type = Item.self, contentType: UTType) {
    part = .init(type: contentType, export: { try JSONEncoder().encode($0) }, import: { try JSONDecoder().decode(Item.self, from: $0) })
  }
}

public struct SentTransferredFile: Sendable {
  public let file: URL
  public let allowAccessingOriginalFile: Bool
  public init(_ file: URL, allowAccessingOriginalFile: Bool = false) { self.file = file; self.allowAccessingOriginalFile = allowAccessingOriginalFile }
}
public struct ReceivedTransferredFile: Sendable {
  public let file: URL
  public let isOriginalFile: Bool
}
/// A file: here its bytes travel, in a file of its own at the other end.
public struct FileRepresentation<Item: Transferable>: TransferRepresentation {
  public typealias Body = Never
  var part: _ApxTransferPart<Item>
  public init(contentType: UTType, shouldAttemptToOpenInPlace: Bool = false, exporting: @escaping @Sendable (Item) async throws -> SentTransferredFile,
              importing: @escaping @Sendable (ReceivedTransferredFile) async throws -> Item) {
    part = .init(type: contentType, export: Self.bytes(exporting), import: Self.file(contentType, importing))
  }
  public init(exportedContentType: UTType, shouldAllowToOpenInPlace: Bool = false, exporting: @escaping @Sendable (Item) async throws -> SentTransferredFile) {
    part = .init(type: exportedContentType, export: Self.bytes(exporting))
  }
  public init(importedContentType: UTType, shouldAttemptToOpenInPlace: Bool = false, importing: @escaping @Sendable (ReceivedTransferredFile) async throws -> Item) {
    part = .init(type: importedContentType, import: Self.file(importedContentType, importing))
  }
  private static func bytes(_ f: @escaping @Sendable (Item) async throws -> SentTransferredFile) -> @Sendable (Item) async throws -> Data { { try Data(contentsOf: await f($0).file) } }
  private static func file(_ type: UTType, _ f: @escaping @Sendable (ReceivedTransferredFile) async throws -> Item) -> @Sendable (Data) async throws -> Item {
    { data in
      let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(type.preferredFilenameExtension ?? "data")
      try data.write(to: url)
      defer { try? FileManager.default.removeItem(at: url) }
      return try await f(ReceivedTransferredFile(file: url, isOriginalFile: false))
    }
  }
  public var body: Never { return fatalError() }
  public func _apxParts() -> [_ApxTransferPart<Item>] { [part] }
}

/// Another Transferable value stands for this one.
public struct ProxyRepresentation<Item: Transferable, ProxyRepresentation: Transferable>: TransferRepresentation {
  public typealias Body = Never
  let parts: [_ApxTransferPart<Item>]
  public init(exporting: @escaping @Sendable (Item) throws -> ProxyRepresentation, importing: @escaping @Sendable (ProxyRepresentation) throws -> Item) { parts = Self.parts(exporting, importing) }
  public init(exporting: @escaping @Sendable (Item) throws -> ProxyRepresentation) { parts = Self.parts(exporting, nil) }
  public init(importing: @escaping @Sendable (ProxyRepresentation) throws -> Item) { parts = Self.parts(nil, importing) }
  private static func parts(_ out: (@Sendable (Item) throws -> ProxyRepresentation)?, _ back: (@Sendable (ProxyRepresentation) throws -> Item)?) -> [_ApxTransferPart<Item>] {
    (ProxyRepresentation.transferRepresentation._apxParts() as Any as? [_ApxTransferPart<ProxyRepresentation>] ?? []).compactMap { p in
      var part = _ApxTransferPart<Item>(type: p.type)
      if let out, let give = p.export { part.export = { try await give(out($0)) } }
      if let back, let take = p.import { part.import = { try await back(take($0)) } }
      return part.export == nil && part.import == nil ? nil : part
    }
  }
  public var body: Never { return fatalError() }
  public func _apxParts() -> [_ApxTransferPart<Item>] { parts }
}

/// One that is there for some items only.
public struct _ConditionalTransferRepresentation<Content: TransferRepresentation>: TransferRepresentation {
  public typealias Item = Content.Item
  public typealias Body = Never
  let parts: [_ApxTransferPart<Item>]
  public var body: Never { return fatalError() }
  public func _apxParts() -> [_ApxTransferPart<Item>] { parts }
}
/// A representation with a changed part.
public struct _ApxChangedRepresentation<Item: Transferable>: TransferRepresentation {
  public typealias Body = Never
  let parts: [_ApxTransferPart<Item>]
  public var body: Never { return fatalError() }
  public func _apxParts() -> [_ApxTransferPart<Item>] { parts }
}
extension TransferRepresentation {
  private func with(_ f: (inout _ApxTransferPart<Item>) -> Void) -> _ApxChangedRepresentation<Item> { .init(parts: _apxParts().map { var p = $0; f(&p); return p }) }
  public func suggestedFileName(_ fileName: String) -> some TransferRepresentation<Item> { with { $0.suggestedName = { _ in fileName } } }
  public func suggestedFileName(_ fileName: @escaping @Sendable (Item) -> String?) -> some TransferRepresentation<Item> { with { $0.suggestedName = fileName } }
  public func exportingCondition(_ condition: @escaping @Sendable (Item) -> Bool) -> _ConditionalTransferRepresentation<Self> {
    .init(parts: with { p in let was = p.isOffered; p.isOffered = { was($0) && condition($0) } }.parts)
  }
}

extension String: Transferable {
  public static var transferRepresentation: some TransferRepresentation {
    DataRepresentation(contentType: .utf8PlainText, exporting: { Data($0.utf8) }, importing: { String(decoding: $0, as: UTF8.self) })
  }
}
extension Data: Transferable {
  public static var transferRepresentation: some TransferRepresentation { DataRepresentation(contentType: .data, exporting: { $0 }, importing: { $0 }) }
}
extension URL: Transferable {
  public static var transferRepresentation: some TransferRepresentation {
    DataRepresentation(contentType: .url, exporting: { Data($0.absoluteString.utf8) },
                       importing: { if let u = URL(string: String(decoding: $0, as: UTF8.self)) { return u }; throw _ApxTransferError.noSuchContent })
  }
}
extension AttributedString: Transferable {
  public static var transferRepresentation: some TransferRepresentation { ProxyRepresentation(exporting: { String($0.characters) }, importing: { AttributedString($0) }) }
}
