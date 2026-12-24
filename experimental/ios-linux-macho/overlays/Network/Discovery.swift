import Foundation
import Dispatch

public struct NWTXTRecord: Hashable {
    public private(set) var dictionary: [String: String]
    public init(_ values: [String: String]) { dictionary = values }
    public subscript(key: String) -> String? {
        get { dictionary.first { $0.key.lowercased() == key.lowercased() }?.value }
        set {
            let existing = dictionary.keys.first { $0.lowercased() == key.lowercased() }
            dictionary[existing ?? key] = newValue
        }
    }
}

public final class NWBrowser {
    public enum Descriptor {
        case bonjour(type: String, domain: String?)
        case bonjourWithTXTRecord(type: String, domain: String?)
    }
    public enum State: Equatable { case setup, ready, waiting(NWError), failed(NWError), cancelled }
    public struct Result: Hashable {
        public enum Metadata: Hashable { case none, bonjour(NWTXTRecord) }
        public enum Change: Hashable {
            public struct Flags: OptionSet, Hashable {
                public let rawValue: UInt64
                public init(rawValue: UInt64) { self.rawValue = rawValue }
            }
            case added(Result), removed(Result), changed(old: Result, new: Result, flags: Flags)
        }
        public let endpoint: NWEndpoint
        public let metadata: Metadata
    }
    public let descriptor: Descriptor
    public let parameters: NWParameters
    @_ApxNetworkLocked public var stateUpdateHandler: ((State) -> Void)? = nil
    @_ApxNetworkLocked public var browseResultsChangedHandler: ((Set<Result>, Set<Result.Change>) -> Void)? = nil
    @_ApxNetworkLocked public private(set) var state = State.setup
    private let io = DispatchQueue(label: "Network.browser")
    private var queue: DispatchQueue?
    public init(for descriptor: Descriptor, using parameters: NWParameters) {
        self.descriptor = descriptor
        self.parameters = parameters.copy()
    }
    public func start(queue: DispatchQueue) {
        io.async {
            guard self.state == .setup else { return }
            self.queue = queue
            networkGap("Network: Bonjour discovery")
            let error = State.failed(.posix(.ENOTSUP))
            self.state = error
            if let handler = self.stateUpdateHandler { queue.async { handler(error) } }
        }
    }
    public func cancel() {
        io.async {
            guard self.state != .cancelled else { return }
            self.state = .cancelled
            if let handler = self.stateUpdateHandler { self.queue?.async { handler(.cancelled) } }
            self.stateUpdateHandler = nil
            self.browseResultsChangedHandler = nil
        }
    }
}
