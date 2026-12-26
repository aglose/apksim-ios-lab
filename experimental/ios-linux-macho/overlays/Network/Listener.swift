import Foundation
import Dispatch
import Darwin

@_silgen_name("apx_bonjour_publish")
private func bonjourPublish(_ name: UnsafePointer<CChar>, _ type: UnsafePointer<CChar>, _ port: Int32, _ txt: UnsafeRawPointer?, _ count: Int, _ rename: Int32,
                            _ actual: UnsafeMutablePointer<CChar>) -> Int32
@_silgen_name("ApxLocalNetworkName") private func ownName() -> UnsafeMutablePointer<CChar>
private func deviceName() -> String {
    let name = ownName()
    defer { free(name) }
    return String(cString: name)
}
@_silgen_name("apx_bonjour_unpublish") private func bonjourUnpublish(_ handle: Int32)

public final class NWListener: CustomDebugStringConvertible, @unchecked Sendable {
    public var debugDescription: String { "NWListener(port: \(port.map { "\($0)" } ?? "none"), state: \(state))" }
    public enum State: Equatable, Sendable { case setup, waiting(NWError), ready, failed(NWError), cancelled }
    /// What is published of the listener, to the apps on this machine.
    public struct Service: Equatable, CustomDebugStringConvertible, Sendable {
        public var debugDescription: String { ([name, type, domain].compactMap { $0 }.joined(separator: ".")) + (txtRecordObject.map { " \($0)" } ?? "") }
        public let name: String?, type: String, domain: String?
        /// As it is on the wire: each entry behind the byte that says how long it is.
        public let txtRecord: Data?
        public var noAutoRename = false
        public var txtRecordObject: NWTXTRecord? {
            txtRecord.map { NWTXTRecord($0) }
        }
        public init(name: String? = nil, type: String, domain: String? = nil, txtRecord: Data? = nil) {
            self.name = name
            self.type = type
            self.domain = domain
            self.txtRecord = txtRecord
        }
        public init(name: String? = nil, type: String, domain: String? = nil, txtRecord: NWTXTRecord) {
            self.init(name: name, type: type, domain: domain, txtRecord: txtRecord.data)
        }
    }
    public let parameters: NWParameters
    // UNDOCUMENTED: sentinel value. A finite limit counts deliveries, not open sockets.
    public static let InfiniteConnectionLimit = Int.max
    private let limitLock = NSLock()
    private var remaining = InfiniteConnectionLimit
    public var newConnectionLimit: Int {
        get { limitLock.lock(); defer { limitLock.unlock() }; return remaining }
        set { limitLock.lock(); remaining = max(newValue, 0); limitLock.unlock() }
    }
    private func reserveConnection() -> Bool {
        limitLock.lock()
        defer { limitLock.unlock() }
        guard remaining > 0 else { return false }
        if remaining != Self.InfiniteConnectionLimit { remaining -= 1 }
        return true
    }
    public convenience init(service: Service, using parameters: NWParameters) throws {
        try self.init(using: parameters)
        self.service = service
    }
    @_ApxNetworkLocked public private(set) var queue: DispatchQueue? = nil
    @_ApxNetworkLocked public private(set) var port: NWEndpoint.Port? = nil
    @_ApxNetworkLocked public private(set) var state = State.setup
    @_ApxNetworkLocked public var stateUpdateHandler: ((State) -> Void)? = nil
    @_ApxNetworkLocked public var newConnectionHandler: ((NWConnection) -> Void)? = nil
    @_ApxNetworkLocked public var service: Service? = nil {
        didSet { io.async { self.publish() } }
    }

    /// Told with the endpoint under which others find it: its name may be another than the wanted one.
    public enum ServiceRegistrationChange: Sendable { case add(NWEndpoint), remove(NWEndpoint) }
    @_ApxNetworkLocked public var serviceRegistrationUpdateHandler: ((ServiceRegistrationChange) -> Void)? = nil
    private var published: (service: Service, handle: Int32, endpoint: NWEndpoint)?
    private func withdraw() {
        guard let p = published else { return }
        bonjourUnpublish(p.handle)
        published = nil
        if let handler = serviceRegistrationUpdateHandler { queue?.async { handler(.remove(p.endpoint)) } }
    }
    private func publish() {
        guard fd >= 0, let port, published?.service != service else { return }
        withdraw()
        guard let service else { return }
        localNetworkAsk(nil) { [weak self] error in
            self?.io.async {
                guard let self, self.fd >= 0, self.published == nil, self.service == service else { return }
                if error != 0 { return self.update(.waiting(.dns(error))) }
                let type = bonjourType(service.type), record = service.txtRecord ?? Data()
                var actual = [CChar](repeating: 0, count: 256)
                let name = service.name.flatMap { $0.isEmpty ? nil : $0 } ?? deviceName()
                let handle = record.withUnsafeBytes {
                    bonjourPublish(name, type, Int32(port.rawValue), $0.baseAddress, $0.count, service.noAutoRename ? 0 : 1, &actual)
                }
                guard handle > 0 else {  // kDNSServiceErr_NameConflict, kDNSServiceErr_BadParam
                    self.stop()
                    return self.update(.failed(.dns(handle == -1 ? -65548 : -65540)))
                }
                let endpoint = NWEndpoint.service(name: String(cString: actual), type: type, domain: "local.", interface: nil)
                self.published = (service, handle, endpoint)
                if let handler = self.serviceRegistrationUpdateHandler { self.queue?.async { handler(.add(endpoint)) } }
            }
        }
    }

    private let io = DispatchQueue(label: "Network.listener")
    private let local: NWEndpoint
    private var source: DispatchSourceRead?
    private var fd: Int32 = -1

    public init(using parameters: NWParameters, on port: NWEndpoint.Port = .any) throws {
        self.parameters = parameters.copy()
        if let endpoint = parameters.requiredLocalEndpoint {
            guard case let .hostPort(host, bound) = endpoint,
                  bound == .any || port == .any || port == bound else { throw NWError.posix(.EINVAL) }
            local = .hostPort(host: host, port: port == .any ? bound : port)
        } else {
            local = .hostPort(host: parameters.version == .v6 ? .ipv6(.loopback) : .ipv4(.loopback), port: port)
        }
    }
    private func update(_ value: State) {
        state = value
        if let handler = stateUpdateHandler { queue?.async { handler(value) } }
    }
    public func start(queue: DispatchQueue) {
        io.async {
            guard self.state == .setup else { return }
            self.queue = queue
            self.fd = self.local.open(self.parameters, listener: true)
            if self.fd < 0 { self.update(.failed(NWError(-self.fd))); return }
            guard case .hostPort(_, let port) = NWEndpoint.address(self.fd, peer: false) else {
                self.stop()
                self.update(.failed(.posix(.EADDRNOTAVAIL)))
                return
            }
            self.port = port
            let source = DispatchSource.makeReadSource(fileDescriptor: self.fd, queue: self.io)
            source.setEventHandler { [weak self] in self?.accept() }
            self.source = source
            self.update(.ready)
            source.resume()
            self.publish()
        }
    }
    private func accept() {
        guard fd >= 0 else { return }
        let client = nwAccept(fd)
        if client == -EAGAIN || client == -EINTR || client == -ECONNABORTED { return }
        if client < 0 {
            stop()
            update(.failed(NWError(-client)))
            return
        }
        guard let peer = NWEndpoint.address(client, peer: true), let handler = newConnectionHandler, reserveConnection() else {
            _ = close(client)
            return
        }
        let connection = NWConnection(accepted: client, peer: peer, using: parameters)
        queue?.async { handler(connection) }
    }
    private func stop() {
        withdraw()
        source?.cancel()
        source = nil
        if fd >= 0 { _ = close(fd); fd = -1 }
        port = nil
    }
    deinit { stop() }
    public func cancel() {
        io.async {
            guard self.state != .cancelled else { return }
            self.stop()
            self.update(.cancelled)
            self.stateUpdateHandler = nil
            self.newConnectionHandler = nil
            self.serviceRegistrationUpdateHandler = nil
        }
    }
}
