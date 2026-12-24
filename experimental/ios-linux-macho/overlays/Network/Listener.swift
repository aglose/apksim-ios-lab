import Foundation
import Dispatch
import Darwin

public final class NWListener {
    public enum State: Equatable { case setup, waiting(NWError), ready, failed(NWError), cancelled }
    public struct Service {
        public var name: String?
        public var type: String
        public var domain: String?
        public var txtRecord: NWTXTRecord
        public init(name: String? = nil, type: String, domain: String? = nil, txtRecord: NWTXTRecord) {
            self.name = name
            self.type = type
            self.domain = domain
            self.txtRecord = txtRecord
        }
    }
    public let parameters: NWParameters
    @_ApxNetworkLocked public private(set) var queue: DispatchQueue? = nil
    @_ApxNetworkLocked public private(set) var port: NWEndpoint.Port? = nil
    @_ApxNetworkLocked public private(set) var state = State.setup
    @_ApxNetworkLocked public var stateUpdateHandler: ((State) -> Void)? = nil
    @_ApxNetworkLocked public var newConnectionHandler: ((NWConnection) -> Void)? = nil
    @_ApxNetworkLocked public var service: Service? = nil {
        didSet { if service != nil { networkGap("Network: Bonjour advertising") } }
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
        guard let peer = NWEndpoint.address(client, peer: true), let handler = newConnectionHandler else {
            _ = close(client)
            return
        }
        let connection = NWConnection(accepted: client, peer: peer, using: parameters)
        queue?.async { handler(connection) }
    }
    private func stop() {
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
        }
    }
}
