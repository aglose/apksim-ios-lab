// iOS 18's requests, which are done by the older ones, and the handler. Those that are not listed here have not been written.
@_exported import Vision  // Clang module
import CoreImage
import CoreMedia
import CoreVideo
import Foundation
import ImageIO

public enum ComputeStage: Codable, Hashable, Sendable {
    case main
    case postProcessing
}

public protocol VisionRequest: CustomStringConvertible, Hashable, Sendable {
    associatedtype Result: Sendable
    var descriptor: RequestDescriptor { get }
    func _apxRequest() -> VNImageBasedRequest
    func _apxResult(_ request: VNImageBasedRequest) -> Result
    func _apxAnswer(_ result: Result) -> VisionResult
}
extension VisionRequest {
    public var description: String { "\(Self.self)(\(descriptor))" }
}

public protocol ImageProcessingRequest: VisionRequest {
    var regionOfInterest: NormalizedRect { get set }
}
extension ImageProcessingRequest {
    public func perform(on image: CGImage, orientation: CGImagePropertyOrientation? = nil) async throws -> Result {
        try await ImageRequestHandler(image, orientation: orientation).perform(self)
    }
    public func perform(on image: CIImage, orientation: CGImagePropertyOrientation? = nil) async throws -> Result {
        try await ImageRequestHandler(image, orientation: orientation).perform(self)
    }
    public func perform(on pixelBuffer: CVPixelBuffer, orientation: CGImagePropertyOrientation? = nil) async throws -> Result {
        try await ImageRequestHandler(pixelBuffer, orientation: orientation).perform(self)
    }
    public func perform(on sampleBuffer: CMSampleBuffer, orientation: CGImagePropertyOrientation? = nil) async throws -> Result {
        try await ImageRequestHandler(sampleBuffer, orientation: orientation).perform(self)
    }
    public func perform(on data: Data, orientation: CGImagePropertyOrientation? = nil) async throws -> Result {
        try await ImageRequestHandler(data, orientation: orientation).perform(self)
    }
    public func perform(on url: URL, orientation: CGImagePropertyOrientation? = nil) async throws -> Result {
        try await ImageRequestHandler(url, orientation: orientation).perform(self)
    }
}

public final class ImageRequestHandler: @unchecked Sendable {
    let handler: VNImageRequestHandler
    init(_ handler: VNImageRequestHandler) { self.handler = handler }
    public convenience init(_ image: CGImage, orientation: CGImagePropertyOrientation? = nil) {
        self.init(orientation.map { VNImageRequestHandler(cgImage: image, orientation: $0, options: [:]) } ?? VNImageRequestHandler(cgImage: image, options: [:]))
    }
    public convenience init(_ image: CIImage, orientation: CGImagePropertyOrientation? = nil) {
        self.init(orientation.map { VNImageRequestHandler(ciImage: image, orientation: $0, options: [:]) } ?? VNImageRequestHandler(ciImage: image, options: [:]))
    }
    public convenience init(_ pixelBuffer: CVPixelBuffer, orientation: CGImagePropertyOrientation? = nil) {
        self.init(orientation.map { VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: $0, options: [:]) }
            ?? VNImageRequestHandler(cvPixelBuffer: pixelBuffer, options: [:]))
    }
    public convenience init(_ sampleBuffer: CMSampleBuffer, orientation: CGImagePropertyOrientation? = nil) {
        self.init(orientation.map { VNImageRequestHandler(cmSampleBuffer: sampleBuffer, orientation: $0, options: [:]) }
            ?? VNImageRequestHandler(cmSampleBuffer: sampleBuffer, options: [:]))
    }
    public convenience init(_ data: Data, orientation: CGImagePropertyOrientation? = nil) {
        self.init(orientation.map { VNImageRequestHandler(data: data, orientation: $0, options: [:]) } ?? VNImageRequestHandler(data: data, options: [:]))
    }
    public convenience init(_ imageURL: URL, orientation: CGImagePropertyOrientation? = nil) {
        self.init(orientation.map { VNImageRequestHandler(url: imageURL, orientation: $0, options: [:]) } ?? VNImageRequestHandler(url: imageURL, options: [:]))
    }

    public final func perform<T: VisionRequest>(_ request: T) async throws -> T.Result {
        try await Self.away { try self.now(request) }
    }
    public final func perform<each T: VisionRequest>(_ request: repeat each T) async throws -> (repeat (each T).Result) {
        (repeat try await perform(each request))
    }
    /// What each gives, as it comes; one that fails is an `error` among them.
    public final func performAll(_ requests: some Collection<any VisionRequest>) -> some AsyncSequence<VisionResult, Never> {
        let all = Array(requests)
        return AsyncStream<VisionResult> { out in
            let task = Task.detached {
                for r in all { out.yield(self.answer(r)) }
                out.finish()
            }
            out.onTermination = { _ in task.cancel() }
        }
    }
    func answer(_ r: some VisionRequest) -> VisionResult {
        do { return r._apxAnswer(try now(r)) } catch { return .error(r, error) }
    }
    func now<T: VisionRequest>(_ request: T) throws -> T.Result {
        if Task.isCancelled { throw VisionError.requestCancelled("The request was cancelled") }
        let old = request._apxRequest()
        do { try handler.perform([old]) } catch { throw VisionError(error) }
        return request._apxResult(old)
    }
    /// Not on the actor of whoever asks, who may be the main one.
    static func away<R: Sendable>(_ work: @escaping @Sendable () throws -> R) async throws -> R {
        let task = Task.detached(operation: work)
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }
}

public enum RequestDescriptor: Codable, Hashable, Sendable, CustomStringConvertible {
    case classifyImageRequest(ClassifyImageRequest.Revision)
    case detectBarcodesRequest(DetectBarcodesRequest.Revision)
    case detectFaceRectanglesRequest(DetectFaceRectanglesRequest.Revision)
    case detectHumanRectanglesRequest(DetectHumanRectanglesRequest.Revision)
    case detectRectanglesRequest(DetectRectanglesRequest.Revision)
    case recognizeTextRequest(RecognizeTextRequest.Revision)
    public var description: String {
        switch self {
        case .classifyImageRequest(let r): return "ClassifyImageRequest, \(r)"
        case .detectBarcodesRequest(let r): return "DetectBarcodesRequest, \(r)"
        case .detectFaceRectanglesRequest(let r): return "DetectFaceRectanglesRequest, \(r)"
        case .detectHumanRectanglesRequest(let r): return "DetectHumanRectanglesRequest, \(r)"
        case .detectRectanglesRequest(let r): return "DetectRectanglesRequest, \(r)"
        case .recognizeTextRequest(let r): return "RecognizeTextRequest, \(r)"
        }
    }
}

public enum VisionResult: Sendable, CustomStringConvertible {
    case classifyImage(ClassifyImageRequest, [ClassificationObservation])
    case detectBarcodes(DetectBarcodesRequest, [BarcodeObservation])
    case detectFaceRectangles(DetectFaceRectanglesRequest, [FaceObservation])
    case detectHumanRectangles(DetectHumanRectanglesRequest, [HumanObservation])
    case detectRectangles(DetectRectanglesRequest, [RectangleObservation])
    case recognizeText(RecognizeTextRequest, [RecognizedTextObservation])
    case error(any VisionRequest, any Error)
    public var description: String {
        switch self {
        case .classifyImage(let r, let o): return "\(r): \(o)"
        case .detectBarcodes(let r, let o): return "\(r): \(o)"
        case .detectFaceRectangles(let r, let o): return "\(r): \(o)"
        case .detectHumanRectangles(let r, let o): return "\(r): \(o)"
        case .detectRectangles(let r, let o): return "\(r): \(o)"
        case .recognizeText(let r, let o): return "\(r): \(o)"
        case .error(let r, let e): return "\(r): \(e)"
        }
    }
}

public struct DetectBarcodesRequest: ImageProcessingRequest {
    public enum Revision: Codable, Hashable, Sendable, CaseIterable { case revision4 }
    public static let supportedRevisions: [Revision] = [.revision4]
    public let revision: Revision
    public var regionOfInterest = NormalizedRect.fullImage
    public var symbologies: [BarcodeSymbology]
    public var coalescesCompositeSymbologies = false
    public init(_ revision: Revision? = nil) {
        self.revision = revision ?? .revision4
        symbologies = Self.readable
    }
    static let readable = (try? VNDetectBarcodesRequest().supportedSymbologies())?.compactMap { BarcodeSymbology.kinds[$0] } ?? []
    public var supportedSymbologies: [BarcodeSymbology] { Self.readable }
    public var descriptor: RequestDescriptor { .detectBarcodesRequest(revision) }
    public func _apxRequest() -> VNImageBasedRequest {
        let r = VNDetectBarcodesRequest()
        r.symbologies = symbologies.compactMap { BarcodeSymbology.names[$0] }
        r.regionOfInterest = regionOfInterest.cgRect
        return r
    }
    public func _apxResult(_ request: VNImageBasedRequest) -> [BarcodeObservation] {
        (request.results as? [VNBarcodeObservation] ?? []).map { BarcodeObservation($0, descriptor) }
    }
    public func _apxAnswer(_ result: [BarcodeObservation]) -> VisionResult { .detectBarcodes(self, result) }
}

public struct DetectRectanglesRequest: ImageProcessingRequest {
    public enum Revision: Codable, Hashable, Sendable, CaseIterable { case revision1 }
    public static let supportedRevisions: [Revision] = [.revision1]
    public let revision: Revision
    public var regionOfInterest = NormalizedRect.fullImage
    public var minimumAspectRatio: Float = 0.5
    public var maximumAspectRatio: Float = 1  // UNDOCUMENTED, as in the older request
    public var quadratureToleranceDegrees: Float = 30
    public var minimumSize: Float = 0.2
    public var minimumConfidence: Float = 0
    public var maximumObservations = 1
    public init(_ revision: Revision? = nil) { self.revision = revision ?? .revision1 }
    public var descriptor: RequestDescriptor { .detectRectanglesRequest(revision) }
    public func _apxRequest() -> VNImageBasedRequest {
        let r = VNDetectRectanglesRequest()
        (r.minimumAspectRatio, r.maximumAspectRatio, r.quadratureTolerance) = (minimumAspectRatio, maximumAspectRatio, quadratureToleranceDegrees)
        (r.minimumSize, r.minimumConfidence, r.maximumObservations) = (minimumSize, minimumConfidence, max(0, maximumObservations))
        r.regionOfInterest = regionOfInterest.cgRect
        return r
    }
    public func _apxResult(_ request: VNImageBasedRequest) -> [RectangleObservation] {
        (request.results as? [VNRectangleObservation] ?? []).map { RectangleObservation($0, descriptor) }
    }
    public func _apxAnswer(_ result: [RectangleObservation]) -> VisionResult { .detectRectangles(self, result) }
}

// ---- What fails: the older request says so, and names itself as a gap ----
public struct RecognizeTextRequest: ImageProcessingRequest {
    public enum Revision: Codable, Hashable, Sendable, CaseIterable { case revision3 }
    public enum RecognitionLevel: Codable, Hashable, Sendable { case accurate, fast }
    public static let supportedRevisions: [Revision] = [.revision3]
    public let revision: Revision
    public var regionOfInterest = NormalizedRect.fullImage
    public var recognitionLevel = RecognitionLevel.accurate
    public var recognitionLanguages = [Locale.Language(identifier: "en-US")]  // UNDOCUMENTED
    public var automaticallyDetectsLanguage = false
    public var usesLanguageCorrection = true
    public var customWords: [String] = []
    public var minimumTextHeightFraction: Float = 0
    public init(_ revision: Revision? = nil) { self.revision = revision ?? .revision3 }
    public var supportedRecognitionLanguages: [Locale.Language] { [] }
    public var descriptor: RequestDescriptor { .recognizeTextRequest(revision) }
    public func _apxRequest() -> VNImageBasedRequest { VNRecognizeTextRequest() }
    public func _apxResult(_ request: VNImageBasedRequest) -> [RecognizedTextObservation] { [] }
    public func _apxAnswer(_ result: [RecognizedTextObservation]) -> VisionResult { .recognizeText(self, result) }
}
public struct DetectFaceRectanglesRequest: ImageProcessingRequest {
    public enum Revision: Codable, Hashable, Sendable, CaseIterable { case revision3 }
    public static let supportedRevisions: [Revision] = [.revision3]
    public let revision: Revision
    public var regionOfInterest = NormalizedRect.fullImage
    public init(_ revision: Revision? = nil) { self.revision = revision ?? .revision3 }
    public var descriptor: RequestDescriptor { .detectFaceRectanglesRequest(revision) }
    public func _apxRequest() -> VNImageBasedRequest { VNDetectFaceRectanglesRequest() }
    public func _apxResult(_ request: VNImageBasedRequest) -> [FaceObservation] { [] }
    public func _apxAnswer(_ result: [FaceObservation]) -> VisionResult { .detectFaceRectangles(self, result) }
}
public struct DetectHumanRectanglesRequest: ImageProcessingRequest {
    public enum Revision: Codable, Hashable, Sendable, CaseIterable { case revision2 }
    public static let supportedRevisions: [Revision] = [.revision2]
    public let revision: Revision
    public var regionOfInterest = NormalizedRect.fullImage
    public var upperBodyOnly = true
    public init(_ revision: Revision? = nil) { self.revision = revision ?? .revision2 }
    public var descriptor: RequestDescriptor { .detectHumanRectanglesRequest(revision) }
    public func _apxRequest() -> VNImageBasedRequest { VNDetectHumanRectanglesRequest() }
    public func _apxResult(_ request: VNImageBasedRequest) -> [HumanObservation] { [] }
    public func _apxAnswer(_ result: [HumanObservation]) -> VisionResult { .detectHumanRectangles(self, result) }
}
public struct ClassifyImageRequest: ImageProcessingRequest {
    public enum Revision: Codable, Hashable, Sendable, CaseIterable { case revision2 }
    public static let supportedRevisions: [Revision] = [.revision2]
    public let revision: Revision
    public var regionOfInterest = NormalizedRect.fullImage
    public init(_ revision: Revision? = nil) { self.revision = revision ?? .revision2 }
    public var supportedIdentifiers: [String] { [] }
    public var descriptor: RequestDescriptor { .classifyImageRequest(revision) }
    public func _apxRequest() -> VNImageBasedRequest { VNClassifyImageRequest() }
    public func _apxResult(_ request: VNImageBasedRequest) -> [ClassificationObservation] { [] }
    public func _apxAnswer(_ result: [ClassificationObservation]) -> VisionResult { .classifyImage(self, result) }
}
