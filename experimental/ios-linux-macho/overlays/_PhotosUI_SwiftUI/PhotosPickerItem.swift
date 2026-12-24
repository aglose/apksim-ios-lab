// What was picked, and loading it as a type of the app.
import CoreTransferable
import Foundation
@_exported import PhotosUI
import UniformTypeIdentifiers

@_silgen_name("apx_gap") private func apxGap(_ what: UnsafePointer<CChar>)
func gap(_ what: String) { apxGap("PhotosPicker: " + what) }

public struct PhotosPickerItem: Equatable, Hashable, @unchecked Sendable {
    public struct EncodingDisambiguationPolicy: Equatable, Hashable, Sendable {
        let mode: PHPickerConfiguration.AssetRepresentationMode
        public static let automatic = Self(mode: .automatic)
        public static let current = Self(mode: .current)
        public static let compatible = Self(mode: .compatible)
    }
    public let itemIdentifier: String?
    let result: PHPickerResult?
    public init(itemIdentifier: String) { self.itemIdentifier = itemIdentifier; result = nil }
    init(_ r: PHPickerResult) { itemIdentifier = r.assetIdentifier; result = r }

    public var supportedContentTypes: [UTType] { result?.itemProvider.registeredTypeIdentifiers.compactMap { UTType($0) } ?? [] }

    /// nil when the item has no form that the type takes, as documented.
    public func loadTransferable<T: Transferable>(type: T.Type) async throws -> T? {
        guard let provider = result?.itemProvider else { gap("an item made from its identifier"); return nil }
        for part in T.transferRepresentation._apxParts() {
            guard let take = part.import, let name = provider.registeredTypeIdentifiers.first(where: { UTType($0)?.conforms(to: part.type) ?? ($0 == part.type.identifier) }) else { continue }
            let data: Data = try await withCheckedThrowingContinuation { k in
                _ = provider.loadDataRepresentation(forTypeIdentifier: name) { data, error in
                    if let data { k.resume(returning: data) } else { k.resume(throwing: error ?? CocoaError(.fileReadUnknown)) }
                }
            }
            return try await take(data) as? T
        }
        return nil
    }
    @preconcurrency @discardableResult
    public func loadTransferable<T: Transferable>(type: T.Type, completionHandler: @escaping @Sendable (Result<T?, any Error>) -> Void) -> Progress {
        let progress = Progress(totalUnitCount: 1), done = Unchecked(value: completionHandler)
        Task {
            let r: Result<T?, any Error>
            do { r = .success(try await loadTransferable(type: type)) } catch { r = .failure(error) }
            progress.completedUnitCount = 1
            done.value(r)
        }
        return progress
    }
}
private struct Unchecked<T>: @unchecked Sendable { let value: T }

public struct PhotosPickerSelectionBehavior: Equatable, Hashable, Sendable {
    let isOrdered: Bool, isContinuous: Bool
    public static let `default` = Self(isOrdered: false, isContinuous: false)
    public static let ordered = Self(isOrdered: true, isContinuous: false)
    @available(iOS 17, *) public static let continuous = Self(isOrdered: false, isContinuous: true)
    @available(iOS 17, *) public static let continuousAndOrdered = Self(isOrdered: true, isContinuous: true)
}
@available(iOS 17, *) public struct PhotosPickerStyle: Equatable, Hashable, Sendable {
    let name: String
    public static let presentation = Self(name: "presentation")
    public static let inline = Self(name: "inline")
    public static let compact = Self(name: "compact")
}
