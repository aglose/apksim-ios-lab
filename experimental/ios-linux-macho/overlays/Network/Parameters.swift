import Darwin
import Foundation
import Network

public class NWProtocolOptions: @unchecked Sendable {}
public class NWProtocolDefinition: Equatable, CustomDebugStringConvertible, @unchecked Sendable {
    public let name: String
    init(name: String) { self.name = name }
    public static func == (a: NWProtocolDefinition, b: NWProtocolDefinition) -> Bool { a === b }
    public var debugDescription: String { name }
}
public class NWProtocolMetadata: @unchecked Sendable {}
public class NWProtocol: @unchecked Sendable {}
public class NWProtocolTCP: NWProtocol {
    public class Options: NWProtocolOptions {
        public override init() {}
        public var connectionTimeout: Int = 0
        // These are options of the socket. 0: what the system does.
        public var noDelay = false
        public var enableKeepalive = false
        public var keepaliveIdle = 0
        public var keepaliveInterval = 0
        public var keepaliveCount = 0
    }
}
public class NWProtocolIP: NWProtocol {
    public class Options: NWProtocolOptions {
        public enum Version { case any, v4, v6 }
        public var version: Version = .any
    }
}
private final class TLSConfiguration: NSObject, OS_sec_protocol_options {}
public class NWProtocolTLS: NWProtocol {
    public class Options: NWProtocolOptions {
        public override init() {}
        private let configuration = TLSConfiguration()
        public var securityProtocolOptions: sec_protocol_options_t {
            networkGap("Network: TLS security options")
            return configuration
        }
    }
}

public final class NWParameters: CustomDebugStringConvertible, @unchecked Sendable {
    public var debugDescription: String {
        var said = [datagram ? "udp" : "tcp"]
        if tlsOptions != nil { said.append("tls") }
        if webSocket != nil { said.append("ws") }
        if let requiredLocalEndpoint { said.append("local: \(requiredLocalEndpoint)") }
        if allowLocalEndpointReuse { said.append("reuse local address") }
        if includePeerToPeer { said.append("include peer to peer") }
        return said.joined(separator: ", ")
    }
    public class ProtocolStack: @unchecked Sendable {
        public var internetProtocol: NWProtocolOptions? = NWProtocolIP.Options()
        public var applicationProtocols: [NWProtocolOptions] = []
    }
    public let defaultProtocolStack = ProtocolStack()
    public var allowLocalEndpointReuse = false
    public var requiredLocalEndpoint: NWEndpoint?
    public var includePeerToPeer = false
    private(set) var tlsOptions: NWProtocolTLS.Options?
    private var tcpOptions: NWProtocolTCP.Options?
    private(set) var datagram = false
    public init() {}
    public convenience init(tls: NWProtocolTLS.Options?, tcp: NWProtocolTCP.Options) {
        self.init()
        tlsOptions = tls
        tcpOptions = tcp
    }
    public static var tcp: NWParameters { NWParameters(tls: nil, tcp: .init()) }
    public static var tls: NWParameters { NWParameters(tls: .init(), tcp: .init()) }
    public static var udp: NWParameters {
        let p = NWParameters()
        p.datagram = true
        return p
    }
    public func copy() -> NWParameters {
        let p = NWParameters()
        p.allowLocalEndpointReuse = allowLocalEndpointReuse
        p.requiredLocalEndpoint = requiredLocalEndpoint
        p.includePeerToPeer = includePeerToPeer
        p.datagram = datagram
        p.tlsOptions = tlsOptions
        if let tcpOptions {
            let tcp = NWProtocolTCP.Options()
            tcp.connectionTimeout = tcpOptions.connectionTimeout
            tcp.noDelay = tcpOptions.noDelay
            tcp.enableKeepalive = tcpOptions.enableKeepalive
            tcp.keepaliveIdle = tcpOptions.keepaliveIdle
            tcp.keepaliveInterval = tcpOptions.keepaliveInterval
            tcp.keepaliveCount = tcpOptions.keepaliveCount
            p.tcpOptions = tcp
        }
        p.defaultProtocolStack.applicationProtocols = defaultProtocolStack.applicationProtocols.map { ($0 as? NWProtocolWebSocket.Options)?.copy() ?? $0 }
        let ip = NWProtocolIP.Options()
        ip.version = version
        p.defaultProtocolStack.internetProtocol = ip
        return p
    }
    var version: NWProtocolIP.Options.Version {
        (defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version ?? .any
    }
    var webSocket: NWProtocolWebSocket.Options? { defaultProtocolStack.applicationProtocols.first as? NWProtocolWebSocket.Options }
    var timeout: Int { tcpOptions?.connectionTimeout ?? 0 }
    /// Sets the socket of a connection up. A failure leaves the system's way, as these only tune it.
    func tune(_ fd: Int32) {
        guard !datagram, let tcp = tcpOptions else { return }
        func set(_ level: Int32, _ option: Int32, _ value: Int) {
            var v = Int32(clamping: value)
            _ = setsockopt(fd, level, option, &v, socklen_t(MemoryLayout<Int32>.size))
        }
        if tcp.noDelay { set(IPPROTO_TCP, TCP_NODELAY, 1) }
        guard tcp.enableKeepalive else { return }
        set(SOL_SOCKET, SO_KEEPALIVE, 1)
        if tcp.keepaliveIdle > 0 { set(IPPROTO_TCP, TCP_KEEPALIVE, tcp.keepaliveIdle) }
        if tcp.keepaliveInterval > 0 { set(IPPROTO_TCP, TCP_KEEPINTVL, tcp.keepaliveInterval) }
        if tcp.keepaliveCount > 0 { set(IPPROTO_TCP, TCP_KEEPCNT, tcp.keepaliveCount) }
    }
    func supported(listener: Bool) -> Bool {
        if includePeerToPeer { networkGap("Network: peer-to-peer Wi-Fi") }
        if listener && tlsOptions != nil { networkGap("Network: TLS listeners"); return false }
        if datagram && tlsOptions != nil { networkGap("Network: DTLS"); return false }
        if defaultProtocolStack.applicationProtocols.count > (webSocket == nil ? 0 : 1) || (webSocket != nil && datagram) {
            networkGap("Network: application protocols")
            return false
        }
        if listener && datagram { networkGap("Network: UDP listeners"); return false }
        if !listener && requiredLocalEndpoint != nil {
            networkGap("Network: binding outgoing connections to a local endpoint")
            return false
        }
        return true
    }
}
