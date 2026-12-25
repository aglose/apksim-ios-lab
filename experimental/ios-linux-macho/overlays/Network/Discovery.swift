import Foundation
import Dispatch
import Darwin

public struct NWTXTRecord: Equatable, CustomDebugStringConvertible, Sendable {
    public var debugDescription: String { dictionary.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ") }
    public private(set) var dictionary: [String: String]
    public init(_ values: [String: String]) { dictionary = values }
    /// As it is on the wire: each entry behind the byte that says how long it is.
    init(wire: Data) {
        var all: [String: String] = [:], rest = wire[...]
        while let n = rest.popFirst() {
            let entry = String(decoding: rest.prefix(Int(n)), as: UTF8.self).split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            if let key = entry.first, !key.isEmpty { all[String(key)] = entry.count > 1 ? String(entry[1]) : "" }
            rest = rest.dropFirst(Int(n))
        }
        self.init(all)
    }
    public subscript(key: String) -> String? {
        get { dictionary.first { $0.key.lowercased() == key.lowercased() }?.value }
        set {
            let existing = dictionary.keys.first { $0.lowercased() == key.lowercased() }
            dictionary[existing ?? key] = newValue
        }
    }
}

public final class NWBrowser: CustomDebugStringConvertible, @unchecked Sendable {
    public var debugDescription: String { "NWBrowser(\(descriptor), state: \(state))" }
    public enum Descriptor: Sendable {
        case bonjour(type: String, domain: String?)
        case bonjourWithTXTRecord(type: String, domain: String?)
    }
    public enum State: Equatable, Sendable { case setup, ready, waiting(NWError), failed(NWError), cancelled }
    public struct Result: Hashable, Sendable {
        public enum Metadata: Equatable, CustomDebugStringConvertible, Sendable {
            case none, bonjour(NWTXTRecord)
            public var debugDescription: String { if case .bonjour(let record) = self { return "\(record)" } else { return "none" } }
        }
        public func hash(into h: inout Hasher) { h.combine(endpoint) }
        public enum Change: Hashable, Sendable {
            public struct Flags: OptionSet, Hashable, Sendable {
                public let rawValue: UInt64
                public init(rawValue: UInt64) { self.rawValue = rawValue }
                public static let identical = Flags([]), interfaceAdded = Flags(rawValue: 1), interfaceRemoved = Flags(rawValue: 2)
                public static let metadataChanged = Flags(rawValue: 4)  // UNDOCUMENTED: the numbers
            }
            case identical, added(Result), removed(Result), changed(old: Result, new: Result, flags: Flags)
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
    private var watch: BonjourWatch?
    @_ApxNetworkLocked public private(set) var browseResults: Set<Result> = []
    public init(for descriptor: Descriptor, using parameters: NWParameters) {
        self.descriptor = descriptor
        self.parameters = parameters.copy()
    }
    private func update(_ value: State) {
        state = value
        if let handler = stateUpdateHandler { queue?.async { handler(value) } }
    }
    public func start(queue: DispatchQueue) {
        io.async {
            guard self.state == .setup else { return }
            self.queue = queue
            let type: String
            switch self.descriptor {
            case .bonjour(let t, _), .bonjourWithTXTRecord(let t, _): type = bonjourType(t)
            }
            localNetworkAsk(type) { [weak self] error in
                self?.io.async {
                    guard let self, self.state == .setup else { return }
                    // The user may still allow it, so it is not over.
                    if error == -65570 { return self.update(.waiting(.dns(error))) }
                    if error != 0 { return self.update(.failed(.dns(error))) }
                    self.update(.ready)
                    self.watch = BonjourWatch(self.io) { [weak self] in self?.look(type) }
                }
            }
        }
    }
    private func look(_ type: String) {
        guard state == .ready else { return }
        var withRecord = false
        if case .bonjourWithTXTRecord = descriptor { withRecord = true }
        let old = Dictionary(uniqueKeysWithValues: browseResults.map { ($0.endpoint, $0) })
        let new = Dictionary(bonjourServices(type).map {
            ($0.endpoint, Result(endpoint: $0.endpoint, metadata: withRecord ? .bonjour(NWTXTRecord(wire: $0.record)) : .none))
        }, uniquingKeysWith: { a, _ in a })
        var changes: Set<Result.Change> = []
        for (endpoint, r) in new where old[endpoint] != r {
            changes.insert(old[endpoint].map { .changed(old: $0, new: r, flags: .metadataChanged) } ?? .added(r))
        }
        for (endpoint, r) in old where new[endpoint] == nil { changes.insert(.removed(r)) }
        guard !changes.isEmpty else { return }
        let all = Set(new.values)
        browseResults = all
        if let handler = browseResultsChangedHandler { queue?.async { handler(all, changes) } }
    }
    public func cancel() {
        io.async {
            guard self.state != .cancelled else { return }
            self.watch = nil
            self.update(.cancelled)
            self.stateUpdateHandler = nil
            self.browseResultsChangedHandler = nil
        }
    }
}

// ---- Services of the apps on this machine: runtime/bonjour.c, which NSNetService uses too ----
@_silgen_name("ApxLocalNetworkAsk") private func localAsk(_ type: UnsafePointer<CChar>?, _ done: @escaping @convention(block) (Int32) -> Void)
@_silgen_name("apx_bonjour_list") private func bonjourList(_ type: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>?
@_silgen_name("apx_bonjour_watch") private func bonjourWatch() -> Int32

func localNetworkAsk(_ type: String?, _ done: @escaping (Int32) -> Void) {
    if let type { localAsk(type, done) } else { localAsk(nil, done) }
}
func bonjourType(_ type: String) -> String { type.trimmingCharacters(in: ["."]).lowercased() }
struct BonjourService {
    let name: String, type: String, record: Data, port: UInt16
    var endpoint: NWEndpoint { .service(name: name, type: type, domain: "local.", interface: nil) }
}
func bonjourServices(_ type: String) -> [BonjourService] {
    guard let text = bonjourList(type) else { return [] }
    defer { free(text) }
    func bytes(_ hex: Substring) -> Data {
        let digits = hex.utf8.map { $0 < 58 ? $0 - 48 : $0 - 87 }
        return Data(stride(from: 0, to: digits.count, by: 2).map { digits[$0] << 4 | digits[$0 + 1] })
    }
    return String(cString: text).split(separator: "\n").compactMap {
        let f = $0.split(separator: "\t", omittingEmptySubsequences: false)
        guard f.count == 4, let port = UInt16(f[3]) else { return nil }
        return BonjourService(name: String(decoding: bytes(f[0]), as: UTF8.self), type: String(decoding: bytes(f[1]), as: UTF8.self), record: bytes(f[2]), port: port)
    }
}
/// Where the app of a service listens.
func bonjourPlace(of endpoint: NWEndpoint) -> NWEndpoint? {
    guard case .service(let name, let type, _, _) = endpoint, let s = bonjourServices(bonjourType(type)).first(where: { $0.name == name }) else { return nil }
    return .hostPort(host: .ipv4(.loopback), port: NWEndpoint.Port(rawValue: s.port)!)
}
final class BonjourWatch {
    private let source: DispatchSourceRead?
    init(_ queue: DispatchQueue, _ look: @escaping () -> Void) {
        let fd = bonjourWatch()
        source = fd < 0 ? nil : DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source?.setEventHandler {
            var bytes = [UInt8](repeating: 0, count: 4096)
            while read(fd, &bytes, bytes.count) > 0 {}
            queue.asyncAfter(deadline: .now() + .milliseconds(100), execute: look)  // see bonjour.h
        }
        source?.setCancelHandler { close(fd) }
        source?.resume()
        look()
    }
    deinit { source?.cancel() }
}
