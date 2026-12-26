import Dispatch
import Foundation
import Darwin

@_silgen_name("apx_nw_socket")
private func nwSocket(_ host: UnsafePointer<CChar>, _ port: Int32, _ listener: Int32, _ datagram: Int32,
                      _ reuse: Int32, _ version: Int32,
                      _ tune: @convention(c) (Int32, UnsafeRawPointer) -> Void, _ context: UnsafeRawPointer) -> Int32
@_silgen_name("apx_nw_proxy") private func nwProxy(_ to: UnsafePointer<CChar>, _ host: UnsafeMutablePointer<CChar>, _ capacity: Int) -> Int32
@_silgen_name("apx_nw_tunnel") private func nwTunnel(_ fd: Int32, _ host: UnsafePointer<CChar>, _ port: Int32, _ milliseconds: Int32) -> Int32
@_silgen_name("apx_nw_error") private func nwError(_ fd: Int32) -> Int32
@_silgen_name("apx_nw_accept") func nwAccept(_ fd: Int32) -> Int32
@_silgen_name("apx_nw_address") private func nwAddress(_ fd: Int32, _ peer: Int32, _ host: UnsafeMutablePointer<CChar>) -> Int32
@_silgen_name("apx_nw_write") private func nwWrite(_ fd: Int32, _ data: UnsafeRawPointer?, _ count: Int) -> Int
@_silgen_name("apx_nw_read") private func nwRead(_ fd: Int32, _ data: UnsafeMutableRawPointer?, _ count: Int) -> Int
// TLS over the connected socket, by runtime/net.c.
@_silgen_name("apx_tls_open")
private func tlsOpen(_ fd: Int32, _ peer: UnsafePointer<CChar>, _ verify: Int32, _ milliseconds: Int32, _ chain: UnsafeRawPointer?, _ context: UnsafeRawPointer?,
                     _ error: UnsafeMutablePointer<Int32>) -> OpaquePointer?
@_silgen_name("apx_tls_send") private func tlsSend(_ tls: OpaquePointer, _ data: UnsafeRawPointer?, _ count: Int) -> Int
@_silgen_name("apx_tls_recv") private func tlsReceive(_ tls: OpaquePointer, _ data: UnsafeMutableRawPointer?, _ count: Int) -> Int
@_silgen_name("apx_tls_close") private func tlsClose(_ tls: OpaquePointer?)

extension NWEndpoint {
    static func address(_ fd: Int32, peer: Bool) -> NWEndpoint? {
        var text = [CChar](repeating: 0, count: 46)
        let port = nwAddress(fd, peer ? 1 : 0, &text)
        guard port >= 0 else { return nil }
        return .hostPort(host: Host(String(cString: text)), port: Port(rawValue: UInt16(port))!)
    }
    private var isService: Bool { if case .service = self { true } else { false } }
    /// Where a connection to it goes. For an address of the web: its host, and its port or the one of its scheme.
    var place: NWEndpoint {
        switch self {
        case .url(let url):
            guard let host = url.host, let scheme = url.scheme?.lowercased() else { return self }
            let secure = scheme == "wss" || scheme == "https"
            guard let port = UInt16(exactly: url.port ?? (secure ? 443 : 80)) else { return self }
            return .hostPort(host: Host(host.trimmingCharacters(in: ["[", "]"])), port: Port(rawValue: port)!)
        case .service: return bonjourPlace(of: self) ?? self
        default: return self
        }
    }
    /// `tunnel`: set when the socket goes to the proxy of `--ios-net-proxy`, which is still to be asked for the place. Services of the local
    /// network and this device are reached without it.
    func open(_ p: NWParameters, listener: Bool, tunnel: UnsafeMutablePointer<Bool>? = nil) -> Int32 {
        guard p.supported(listener: listener) else { return -ENOTSUP }
        let place = place
        if case .service = place { return -EHOSTUNREACH }
        guard case let .hostPort(host, port) = place else {
            networkGap("Network: non-IP endpoints")
            return -ENOTSUP
        }
        if case .name(_, .some) = host {
            networkGap("Network: interface-scoped host names")
            return -ENOTSUP
        }
        let name = host.debugDescription
        guard !name.isEmpty && !name.utf8.contains(0) else { return -EINVAL }
        func socket(_ host: UnsafePointer<CChar>, _ port: Int32, listener: Bool = false, datagram: Bool = false, reuse: Bool = false, version: Int32 = 0) -> Int32 {
            withExtendedLifetime(p) {
                nwSocket(host, port, listener ? 1 : 0, datagram ? 1 : 0, reuse ? 1 : 0, version, { fd, p in
                    Unmanaged<NWParameters>.fromOpaque(p).takeUnretainedValue().tune(fd)
                }, Unmanaged.passUnretained(p).toOpaque())
            }
        }
        if let tunnel, !p.datagram, !isService {
            var at = [CChar](repeating: 0, count: 256)
            let to = nwProxy(name, &at, at.count)
            if to != 0 {
                tunnel.pointee = true
                return to < 0 ? to : socket(at, to)
            }
        }
        return socket(name, Int32(port.rawValue), listener: listener, datagram: p.datagram, reuse: p.allowLocalEndpointReuse,
                      version: p.version == .v6 ? 6 : p.version == .v4 ? 4 : 0)
    }
}

public final class NWConnection: CustomDebugStringConvertible, @unchecked Sendable {
    public var debugDescription: String { "NWConnection(\(endpoint), \(parameters), state: \(state))" }
    public enum State: Equatable, Sendable {
        case setup, waiting(NWError), preparing, ready, failed(NWError), cancelled
    }
    public enum SendCompletion {
        case idempotent
        case contentProcessed((NWError?) -> Void)
    }
    public class ContentContext: @unchecked Sendable {
        public static let defaultMessage = ContentContext(identifier: "default")
        /// The bytes of a connection as one message. UNDOCUMENTED: that it is final, so that `isComplete` with it ends them.
        public static let defaultStream = ContentContext(identifier: "stream", isFinal: true)
        public static let finalMessage = ContentContext(identifier: "final", isFinal: true)
        public let identifier: String
        public let expirationMilliseconds: UInt64
        public let relativePriority: Double
        public let isFinal: Bool
        public let antecedent: ContentContext?
        // Xcode calls the getter through the class dispatch thunk. A stored let is final.
        private let metadataValues: [NWProtocolMetadata]
        public var protocolMetadata: [NWProtocolMetadata] { metadataValues }
        public init(identifier: String, expiration: UInt64 = 0, priority: Double = 0.5, isFinal: Bool = false,
                    antecedent: ContentContext? = nil, metadata: [NWProtocolMetadata]? = []) {
            self.identifier = identifier
            expirationMilliseconds = expiration
            relativePriority = priority
            self.isFinal = isFinal
            self.antecedent = antecedent
            metadataValues = metadata ?? []
        }
        public func protocolMetadata(definition: NWProtocolDefinition) -> NWProtocolMetadata? {
            protocolMetadata.first { $0.of === definition }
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
    private var tls: OpaquePointer?
    private var streaming = false  // bytes can go, which a web socket's handshake does while the connection is preparing
    private var socket: WebSocketLayer?
    private var hold: NWConnection?  // itself, while the app waits for a message

    public init(to endpoint: NWEndpoint, using parameters: NWParameters) {
        self.endpoint = endpoint
        self.parameters = parameters.copy()
        io.setSpecific(key: Self.onIO, value: ObjectIdentifier(self))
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
        if inbound { connected(); return }
        tunnelled = false
        fd = endpoint.open(parameters, listener: false, tunnel: &tunnelled)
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
                if self.streaming { self.writePending(); return }
                if error != 0 { self.fail(NWError(error)); return }
                self.connected()
            } else { self.writePending() }
        }
        writer = source
        source.resume()
    }
    private var tunnelled = false
    /// The socket has its peer, or the proxy. The proxy's tunnel, TLS and a web socket's handshake come before the app hears of it.
    private func connected() {
        writer?.cancel()
        writer = nil
        let secure = parameters.tlsOptions != nil, tunnelled = tunnelled
        guard secure || tunnelled, !inbound else { return secured() }
        guard case .hostPort(let host, let port) = endpoint.place else { return fail(.posix(.EINVAL)) }
        let fd = self.fd, limit = parameters.timeout > 0 ? parameters.timeout : 60
        DispatchQueue.global().async {  // it waits for the other side
            var error: Int32 = 0
            let refusal = tunnelled ? nwTunnel(fd, host.debugDescription, Int32(port.rawValue), Int32(clamping: limit * 1000)) : 0
            let tls = refusal != 0 || !secure ? nil : tlsOpen(fd, host.debugDescription, 2, Int32(clamping: limit * 1000), nil, nil, &error)
            self.io.async {
                guard self.state == .preparing else {  // cancelled: the socket was left for here
                    tlsClose(tls)
                    _ = close(fd)
                    return
                }
                self.securing = false
                if refusal != 0 { return self.fail(NWError(refusal)) }
                guard let tls else {
                    if !secure { return self.secured() }
                    // UNDOCUMENTED: which code. These are errSSLXCertChainInvalid and errSSLPeerHandshakeFail.
                    return self.fail(error == -1001 ? .posix(.ETIMEDOUT) : .tls((-1204 ... -1201).contains(error) ? -9807 : -9824))
                }
                self.tls = tls
                self.secured()
            }
        }
        securing = true
    }
    private var securing = false
    private func secured() {
        streaming = true
        guard let options = parameters.webSocket else { return ready() }
        let layer = WebSocketLayer(options, server: inbound)
        layer.write = { [weak self] data, completion in
            guard let self else { return }
            self.writes.append(Write(data: data, final: false, completion: completion ?? .idempotent))
            self.writePending()
        }
        // RFC 6455, 5.5.3: a server that does not take the answers to its pings gets that to the last one only.
        layer.pong = { [weak self] data in
            guard let self else { return }
            if self.writes.count > 64, self.writes.last?.isPong == true { self.writes.removeLast() }
            self.writes.append(Write(data: data, final: false, completion: .idempotent, isPong: true))
            if self.writer == nil { self.writePending() }
        }
        layer.goOn = { [weak self] in self?.later(NWConnection.hear) }
        layer.refused = { [weak self] completion, error in self?.sent(completion, error) }
        layer.later = { [weak self] work in self?.io.async(execute: work) }
        layer.opened = { [weak self] in self?.ready() }
        layer.failed = { [weak self] error in self?.fail(error) }
        layer.ended = { [weak self] in self?.eof = true }
        socket = layer
        hold = self  // until it is ready
        var host = "", path = "/"
        if case .hostPort(let name, let port) = endpoint.place {
            let text = name.debugDescription.contains(":") ? "[\(name.debugDescription)]" : name.debugDescription
            host = port == (parameters.tlsOptions == nil ? .http : .https) ? text : "\(text):\(port.rawValue)"
        }
        if case .url(let url) = endpoint, let c = URLComponents(url: url, resolvingAgainstBaseURL: true) {
            path = (c.percentEncodedPath.isEmpty ? "/" : c.percentEncodedPath) + (c.percentEncodedQuery.map { "?" + $0 } ?? "")
        }
        layer.begin(host: host, path: path)
        listen()
    }
    /// Reads for the web socket, whether or not the app waits for a message: pings and the close come in between.
    private func listen() {
        guard let socket, fd >= 0, reader == nil, !eof, !socket.isFull else { return }
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: io)
        source.setEventHandler { [weak self] in self?.hear() }
        reader = source
        source.resume()
        hear()  // TLS may hold bytes that the socket does not show
    }
    /// Another side that never pauses does not keep `io` from what the app wants: after each piece the others there have their turn.
    private var goesOn = false
    private func later(_ work: @escaping (NWConnection) -> () -> Void) {
        if goesOn { return }
        goesOn = true
        io.async { self.goesOn = false; work(self)() }
    }
    private func hear() {
        guard let socket else { return }
        if fd >= 0 && !eof && !socket.isFull && socket.hasMore {
            socket.pump()
        } else if fd >= 0 && !eof && !socket.isFull {
            var bytes = [UInt8](repeating: 0, count: 65536)
            let n = bytes.withUnsafeMutableBytes { rawRead($0.baseAddress, $0.count) }
            if n > 0 { bytes.withUnsafeBytes { socket.feed(UnsafeRawBufferPointer(rebasing: $0[..<n])) } }
            else if n != -Int(EINTR) && n != -Int(EAGAIN) { deliver(); fail(n < 0 ? NWError(Int32(-n)) : .posix(.ECONNRESET)); return }  // without a close
            if n != -Int(EAGAIN) { later(NWConnection.hear) }
        }
        if eof || socket.isFull {
            reader?.cancel()
            reader = nil
        }
        deliver()
    }
    private func deliver() {
        guard let socket, state == .ready else { return }
        while let r = reads.first {
            guard let m = socket.take() else {
                if eof && terminal == nil {  // after the close: as a socket that is not connected
                    reads.removeFirst()
                    queue?.async { r.handler(nil, nil, false, .posix(.ENOTCONN)) }
                    continue
                }
                break
            }
            reads.removeFirst()
            let context = ContentContext(identifier: "WebSocket", metadata: [m.metadata])
            queue?.async { r.handler(m.data, context, true, nil) }
        }
        hold = reads.isEmpty ? nil : self
        if !eof { io.async { [weak self] in self?.listen() } }
    }
    private func rawRead(_ to: UnsafeMutableRawPointer?, _ count: Int) -> Int {
        guard let tls else { return nwRead(fd, to, count) }
        let n = tlsReceive(tls, to, count)
        return n == -1 ? -Int(EAGAIN) : n < 0 ? -Int(ECONNRESET) : n
    }
    private func rawWrite(_ from: UnsafeRawPointer?, _ count: Int) -> Int {
        guard let tls, count > 0 else { return nwWrite(fd, from, count) }
        let n = tlsSend(tls, from, count)
        return n == -1 ? -Int(EAGAIN) : n < 0 ? -Int(EPIPE) : n
    }

    private func ready() {
        if inbound { parameters.tune(fd) }
        currentPath = NWPath(online: true, local: .address(fd, peer: false), remote: .address(fd, peer: true))
        update(.ready)
        let early = early
        self.early = []
        early.forEach { $0() }
        writePending()
        readPending()
    }

    private struct Write {
        let data: Data
        let final: Bool
        let completion: SendCompletion
        var isPong = false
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
            let metadata = contentContext.protocolMetadata.first { $0 is NWProtocolWebSocket.Metadata } as? NWProtocolWebSocket.Metadata
            if contentContext.expirationMilliseconds != 0 || contentContext.relativePriority != 0.5 ||
                contentContext.antecedent != nil || contentContext.protocolMetadata.contains(where: { $0 !== metadata && !($0 is NWProtocolUDP.Metadata) && !(($0 as? NWProtocolIP.Metadata)?.isPlain ?? false) }) {
                networkGap("Network: send scheduling and protocol metadata")
            }
            if self.parameters.datagram && !isComplete {
                networkGap("Network: fragmented UDP messages")
                self.sent(completion, .posix(.ENOTSUP))
                return
            }
            if self.parameters.webSocket != nil {
                if let socket = self.socket { socket.send(content, metadata, complete: isComplete, completion) }
                else { self.early.append { self.socket?.send(content, metadata, complete: isComplete, completion) ?? self.sent(completion, self.terminal) } }
                return
            }
            self.writes.append(Write(data: content ?? Data(), final: isComplete && contentContext.isFinal,
                                     completion: completion))
            self.writePending()
        }
    }
    public func send<Content: DataProtocol>(content: Content?, contentContext: ContentContext = .defaultMessage,
                                            isComplete: Bool = true, completion: SendCompletion) {
        send(content: content.map { Data($0) }, contentContext: contentContext, isComplete: isComplete, completion: completion)
    }
    private var early: [() -> Void] = []  // a web socket's messages from before there is a connection
    private func writePending() {
        guard streaming, fd >= 0 else { return }
        while let w = writes.first {
            let count = w.data.count - w.offset
            let n = w.data.withUnsafeBytes { (p: UnsafeRawBufferPointer) in
                rawWrite(p.baseAddress?.advanced(by: w.offset), count)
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
        if socket != nil { return deliver() }
        var left = 16
        while let r = reads.first {
            guard r.maxBytes > 0 && r.minBytes >= 0 && r.minBytes <= r.maxBytes else {
                reads.removeFirst()
                queue?.async { r.handler(nil, nil, false, .posix(.EINVAL)) }
                continue
            }
            if !eof {
                if left == 0 { return later(NWConnection.readPending) }
                left -= 1
                var bytes = [UInt8](repeating: 0, count: min(65536, r.maxBytes - r.data.count))
                let n = bytes.withUnsafeMutableBytes { rawRead($0.baseAddress, $0.count) }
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
            var context: ContentContext = eof ? .finalMessage : .defaultMessage
            if parameters.datagram {  // UNDOCUMENTED: that each has them
                let ip = NWProtocolIP.Metadata()
                if parameters.ip?.shouldCalculateReceiveTime == true { ip.receiveTime = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW) }
                context = ContentContext(identifier: "Datagram", metadata: [ip, NWProtocolUDP.Metadata()])
            }
            let data = eof && r.data.isEmpty ? nil : r.data
            queue?.async { r.handler(data, context, complete, nil) }
        }
        reader?.cancel()
        reader = nil
    }

    /// What is known of one of the connection's protocols. UNDOCUMENTED: that there is nothing before it is ready, and that `definition` may be
    /// one that has data with each message only, as IP and UDP.
    public func metadata(definition: NWProtocolDefinition) -> NWProtocolMetadata? {
        guard state == .ready else { return nil }
        switch definition {
        case NWProtocolTCP.definition: return parameters.datagram ? nil : NWProtocolTCP.Metadata(self)
        case NWProtocolTLS.definition: return parameters.tlsOptions == nil ? nil : NWProtocolTLS.Metadata()
        case NWProtocolUDP.definition: return parameters.datagram ? NWProtocolUDP.Metadata() : nil
        case NWProtocolIP.definition: return NWProtocolIP.Metadata()
        default: return socket?.metadata(definition)
        }
    }
    /// The socket stays while `use` runs, which must not wait for the connection's queue.
    func withSocket<T>(_ use: (Int32) -> T) -> T? {
        guard state == .ready else { return nil }
        return DispatchQueue.getSpecific(key: Self.onIO) == ObjectIdentifier(self) ? use(fd) : io.sync { fd >= 0 ? use(fd) : nil }
    }
    private static let onIO = DispatchSpecificKey<ObjectIdentifier>()

    private func disconnect() {
        writer?.cancel()
        reader?.cancel()
        writer = nil
        reader = nil
        streaming = false
        tlsClose(tls)
        tls = nil
        if fd >= 0 {
            if securing { _ = shutdown(fd, SHUT_RDWR) } else { _ = close(fd) }  // who negotiates closes it
            fd = -1
        }
    }
    deinit { disconnect() }
    private func finish(_ error: NWError) {
        terminal = error
        disconnect()
        currentPath = nil
        socket?.finish(error)
        hold = nil
        let early = early
        self.early = []
        early.forEach { $0() }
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
