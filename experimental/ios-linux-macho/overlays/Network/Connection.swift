import Dispatch
import Foundation
import Darwin

@_silgen_name("apx_nw_socket")
private func nwSocket(_ host: UnsafePointer<CChar>, _ port: Int32, _ listener: Int32, _ datagram: Int32,
                      _ reuse: Int32, _ version: Int32) -> Int32
@_silgen_name("apx_nw_error") private func nwError(_ fd: Int32) -> Int32
@_silgen_name("apx_nw_accept") func nwAccept(_ fd: Int32) -> Int32
@_silgen_name("apx_nw_address") private func nwAddress(_ fd: Int32, _ peer: Int32, _ host: UnsafeMutablePointer<CChar>) -> Int32
@_silgen_name("apx_nw_write") private func nwWrite(_ fd: Int32, _ data: UnsafeRawPointer?, _ count: Int) -> Int
@_silgen_name("apx_nw_read") private func nwRead(_ fd: Int32, _ data: UnsafeMutableRawPointer?, _ count: Int) -> Int

extension NWEndpoint {
    static func address(_ fd: Int32, peer: Bool) -> NWEndpoint? {
        var text = [CChar](repeating: 0, count: 46)
        let port = nwAddress(fd, peer ? 1 : 0, &text)
        guard port >= 0 else { return nil }
        return .hostPort(host: Host(String(cString: text)), port: Port(rawValue: UInt16(port))!)
    }
    func open(_ p: NWParameters, listener: Bool) -> Int32 {
        guard p.supported(listener: listener) else { return -ENOTSUP }
        guard case let .hostPort(host, port) = self else {
            networkGap("Network: non-IP endpoints")
            return -ENOTSUP
        }
        if case .name(_, .some) = host {
            networkGap("Network: interface-scoped host names")
            return -ENOTSUP
        }
        let name = host.debugDescription
        guard !name.isEmpty && !name.utf8.contains(0) else { return -EINVAL }
        return nwSocket(name, Int32(port.rawValue), listener ? 1 : 0, p.datagram ? 1 : 0,
                        p.allowLocalEndpointReuse ? 1 : 0, p.version == .v6 ? 6 : p.version == .v4 ? 4 : 0)
    }
}

public final class NWConnection {
    public enum State: Equatable {
        case setup, waiting(NWError), preparing, ready, failed(NWError), cancelled
    }
    public enum SendCompletion {
        case idempotent
        case contentProcessed((NWError?) -> Void)
    }
    public class ContentContext {
        public static let defaultMessage = ContentContext(identifier: "default")
        public static let finalMessage = ContentContext(identifier: "final", isFinal: true)
        public let identifier: String
        public let expiration: UInt64
        public let priority: Double
        public let isFinal: Bool
        public let antecedent: ContentContext?
        public let protocolMetadata: [NWProtocolMetadata]?
        public init(identifier: String, expiration: UInt64 = 0, priority: Double = 0.5, isFinal: Bool = false,
                    antecedent: ContentContext? = nil, metadata: [NWProtocolMetadata]? = []) {
            self.identifier = identifier
            self.expiration = expiration
            self.priority = priority
            self.isFinal = isFinal
            self.antecedent = antecedent
            protocolMetadata = metadata
        }
        public func protocolMetadata(definition: NWProtocolDefinition) -> NWProtocolMetadata? {
            protocolMetadata?.first { ($0 as? NWProtocolFramer.Message)?.definition === definition }
        }
    }
    public let endpoint: NWEndpoint
    public let parameters: NWParameters
    @_ApxNetworkLocked public private(set) var state = State.setup
    @_ApxNetworkLocked public private(set) var currentPath: NWPath? = nil
    @_ApxNetworkLocked public private(set) var queue: DispatchQueue? = nil
    @_ApxNetworkLocked public var stateUpdateHandler: ((State) -> Void)? = nil

    // Only io touches the socket and pending operations. Never block a dispatch thread waiting for
    // bytes: arm a source on EAGAIN, and cancel it when there are no more requests.
    private let io = DispatchQueue(label: "Network.connection")
    private var fd: Int32 = -1
    private var reader: DispatchSourceRead?
    private var writer: DispatchSourceWrite?
    private var terminal: NWError?
    private var inbound = false
    private var eof = false

    public init(to endpoint: NWEndpoint, using parameters: NWParameters) {
        self.endpoint = endpoint
        self.parameters = parameters.copy()
    }
    public convenience init(host: NWEndpoint.Host, port: NWEndpoint.Port, using parameters: NWParameters) {
        self.init(to: .hostPort(host: host, port: port), using: parameters)
    }
    convenience init(accepted: Int32, peer: NWEndpoint, using parameters: NWParameters) {
        self.init(to: peer, using: parameters)
        fd = accepted
        inbound = true
    }
    private func update(_ value: State) {
        state = value
        if let handler = stateUpdateHandler {
            queue?.async { withExtendedLifetime(self) { handler(value) } }
        }
    }
    public func start(queue: DispatchQueue) {
        io.async {
            guard self.state == .setup else { return }
            self.queue = queue
            self.prepare()
        }
    }
    public func restart() {
        io.async {
            if case .waiting = self.state { self.prepare() }
        }
    }
    private func prepare() {
        update(.preparing)
        if inbound { ready(); return }
        fd = endpoint.open(parameters, listener: false)
        if fd < 0 {
            let error = NWError(-fd)
            if error == .posix(.ENETUNREACH) { update(.waiting(error)) }
            else { fail(error) }
            return
        }
        watchWrite()
        let seconds = parameters.timeout
        if seconds > 0 {
            io.asyncAfter(deadline: .now() + .seconds(seconds)) { [weak self] in
                if self?.state == .preparing { self?.fail(.posix(.ETIMEDOUT)) }
            }
        }
    }
    private func watchWrite() {
        guard writer == nil else { return }
        let source = DispatchSource.makeWriteSource(fileDescriptor: fd, queue: io)
        // Hold the connection through the outstanding operation. Draining the queue,
        // failure and cancellation all disarm the source and release its handler.
        source.setEventHandler {
            guard self.fd >= 0 else { return }
            if self.state == .preparing {
                let error = nwError(self.fd)
                if error != 0 { self.fail(NWError(error)); return }
                self.ready()
            } else { self.writePending() }
        }
        writer = source
        source.resume()
    }
    private func ready() {
        parameters.tune(fd)
        currentPath = NWPath(online: true, local: .address(fd, peer: false), remote: .address(fd, peer: true))
        update(.ready)
        writePending()
        readPending()
    }

    private struct Write {
        let data: Data
        let final: Bool
        let completion: SendCompletion
        var offset = 0
    }
    private var writes: [Write] = []
    private func sent(_ completion: SendCompletion, _ error: NWError?) {
        if case .contentProcessed(let handler) = completion { (queue ?? .main).async { handler(error) } }
    }
    public func send(content: Data?, contentContext: ContentContext = .defaultMessage,
                     isComplete: Bool = true, completion: SendCompletion) {
        io.async {
            if let error = self.terminal { self.sent(completion, error); return }
            if contentContext.expiration != 0 || contentContext.priority != 0.5 ||
                contentContext.antecedent != nil || contentContext.protocolMetadata?.isEmpty == false {
                networkGap("Network: send scheduling and protocol metadata")
            }
            if self.parameters.datagram && !isComplete {
                networkGap("Network: fragmented UDP messages")
                self.sent(completion, .posix(.ENOTSUP))
                return
            }
            self.writes.append(Write(data: content ?? Data(), final: isComplete && contentContext.isFinal,
                                     completion: completion))
            self.writePending()
        }
    }
    private func writePending() {
        guard state == .ready else { return }
        while let w = writes.first {
            let count = w.data.count - w.offset
            let n = w.data.withUnsafeBytes { (p: UnsafeRawBufferPointer) in
                nwWrite(fd, p.baseAddress?.advanced(by: w.offset), count)
            }
            if n == -Int(EINTR) { continue }
            if n == -Int(EAGAIN) { watchWrite(); return }
            if n < 0 { fail(NWError(Int32(-n))); return }
            if n < count {
                guard n > 0 else { fail(.posix(.EPIPE)); return }
                writes[0].offset += n
                continue
            }
            if w.final && !parameters.datagram && shutdown(fd, SHUT_WR) != 0 { fail(NWError(errno)); return }
            writes.removeFirst()
            sent(w.completion, nil)
        }
        writer?.cancel()
        writer = nil
    }

    private final class Read {
        let minBytes: Int
        let maxBytes: Int
        let handler: (Data?, ContentContext?, Bool, NWError?) -> Void
        var data = Data()
        init(_ min: Int, _ max: Int, _ handler: @escaping (Data?, ContentContext?, Bool, NWError?) -> Void) {
            minBytes = min
            maxBytes = max
            self.handler = handler
        }
    }
    private var reads: [Read] = []
    public func receiveMessage(completion: @escaping (Data?, ContentContext?, Bool, NWError?) -> Void) {
        // A TCP stream is one message, complete only at FIN.
        receive(minimumIncompleteLength: Int.max, maximumLength: Int.max, completion: completion)
    }
    public func receive(minimumIncompleteLength: Int, maximumLength: Int,
                        completion: @escaping (Data?, ContentContext?, Bool, NWError?) -> Void) {
        io.async {
            if let error = self.terminal { (self.queue ?? .main).async { completion(nil, nil, false, error) }; return }
            self.reads.append(Read(minimumIncompleteLength, maximumLength, completion))
            self.readPending()
        }
    }
    private func readPending() {
        guard state == .ready else { return }
        while let r = reads.first {
            guard r.maxBytes > 0 && r.minBytes >= 0 && r.minBytes <= r.maxBytes else {
                reads.removeFirst()
                queue?.async { r.handler(nil, nil, false, .posix(.EINVAL)) }
                continue
            }
            if !eof {
                var bytes = [UInt8](repeating: 0, count: min(65536, r.maxBytes - r.data.count))
                let n = bytes.withUnsafeMutableBytes { nwRead(fd, $0.baseAddress, $0.count) }
                if n == -Int(EINTR) { continue }
                if n == -Int(EAGAIN) {
                    if reader == nil {
                        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: io)
                        source.setEventHandler { self.readPending() }
                        reader = source
                        source.resume()
                    }
                    return
                }
                if n < 0 { fail(NWError(Int32(-n))); return }
                eof = !parameters.datagram && n == 0
                r.data.append(contentsOf: bytes.prefix(n))
                if !eof && !parameters.datagram && r.data.count < r.minBytes { continue }
            }
            reads.removeFirst()
            let complete = eof || parameters.datagram
            let context: ContentContext = eof ? .finalMessage : .defaultMessage
            let data = eof && r.data.isEmpty ? nil : r.data
            queue?.async { r.handler(data, context, complete, nil) }
        }
        reader?.cancel()
        reader = nil
    }

    private func disconnect() {
        writer?.cancel()
        reader?.cancel()
        writer = nil
        reader = nil
        if fd >= 0 { _ = close(fd); fd = -1 }
    }
    deinit { disconnect() }
    private func finish(_ error: NWError) {
        terminal = error
        disconnect()
        currentPath = nil
        for w in writes { sent(w.completion, error) }
        for r in reads { (queue ?? .main).async { r.handler(nil, nil, false, error) } }
        writes.removeAll()
        reads.removeAll()
    }
    private func fail(_ error: NWError) {
        finish(error)
        update(.failed(error))
    }
    public func cancel() {
        io.async {
            guard self.state != .cancelled else { return }
            self.finish(.posix(.ECANCELED))
            self.update(.cancelled)
            self.stateUpdateHandler = nil
        }
    }
}
