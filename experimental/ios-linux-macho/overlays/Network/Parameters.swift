import Foundation
import Network

public class NWProtocolOptions {}
public class NWProtocolDefinition {}
public class NWProtocolMetadata {}
public class NWProtocolTCP {
    public class Options: NWProtocolOptions {
        public override init() {}
        public var connectionTimeout: Int = 0
    }
}
public class NWProtocolIP {
    public class Options: NWProtocolOptions {
        public enum Version { case any, v4, v6 }
        public var version: Version = .any
    }
}
private final class TLSConfiguration: NSObject, OS_sec_protocol_options {}
public class NWProtocolTLS {
    public class Options: NWProtocolOptions {
        public override init() {}
        private let configuration = TLSConfiguration()
        public var securityProtocolOptions: sec_protocol_options_t {
            networkGap("Network: TLS security options")
            return configuration
        }
    }
}

public final class NWParameters {
    public class ProtocolStack {
        public var internetProtocol: NWProtocolOptions? = NWProtocolIP.Options()
        public var applicationProtocols: [NWProtocolOptions] = []
    }
    public let defaultProtocolStack = ProtocolStack()
    public var allowLocalEndpointReuse = false
    public var requiredLocalEndpoint: NWEndpoint?
    public var includePeerToPeer = false
    private var tlsOptions: NWProtocolTLS.Options?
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
            p.tcpOptions = tcp
        }
        p.defaultProtocolStack.applicationProtocols = defaultProtocolStack.applicationProtocols
        let ip = NWProtocolIP.Options()
        ip.version = version
        p.defaultProtocolStack.internetProtocol = ip
        return p
    }
    var version: NWProtocolIP.Options.Version {
        (defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version ?? .any
    }
    var timeout: Int { tcpOptions?.connectionTimeout ?? 0 }
    func supported(listener: Bool) -> Bool {
        if includePeerToPeer { networkGap("Network: peer-to-peer Wi-Fi") }
        if tlsOptions != nil { networkGap("Network: TLS connections"); return false }
        if !defaultProtocolStack.applicationProtocols.isEmpty {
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
