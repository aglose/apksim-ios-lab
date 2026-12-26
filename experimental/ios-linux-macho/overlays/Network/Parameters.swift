import Darwin
import Foundation
import Network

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
        public var transportProtocol: NWProtocolOptions?
        public var internetProtocol: NWProtocolOptions? = NWProtocolIP.Options()
        public var applicationProtocols: [NWProtocolOptions] = []
    }
    public let defaultProtocolStack = ProtocolStack()
    public var allowLocalEndpointReuse = false
    public var requiredLocalEndpoint: NWEndpoint?
    public var includePeerToPeer = false
    private(set) var tlsOptions: NWProtocolTLS.Options?
    private var tcpOptions: NWProtocolTCP.Options? { defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options }
    var datagram: Bool { defaultProtocolStack.transportProtocol is NWProtocolUDP.Options }
    public enum ServiceClass: Sendable { case background, bestEffort, interactiveVideo, interactiveVoice, responsiveData, signaling }
    public init() {}
    public convenience init(tls: NWProtocolTLS.Options?, tcp: NWProtocolTCP.Options = NWProtocolTCP.Options()) {
        self.init()
        tlsOptions = tls
        defaultProtocolStack.transportProtocol = tcp
    }
    public convenience init(dtls: NWProtocolTLS.Options?, udp: NWProtocolUDP.Options = NWProtocolUDP.Options()) {
        self.init()
        tlsOptions = dtls
        defaultProtocolStack.transportProtocol = udp
    }
    public static var tcp: NWParameters { NWParameters(tls: nil, tcp: .init()) }
    public static var tls: NWParameters { NWParameters(tls: .init(), tcp: .init()) }
    public static var udp: NWParameters { NWParameters(dtls: nil) }
    public static var dtls: NWParameters { NWParameters(dtls: .init()) }
    public func copy() -> NWParameters {
        let p = NWParameters()
        p.allowLocalEndpointReuse = allowLocalEndpointReuse
        p.requiredLocalEndpoint = requiredLocalEndpoint
        p.includePeerToPeer = includePeerToPeer
        p.tlsOptions = tlsOptions
        let from = defaultProtocolStack, to = p.defaultProtocolStack
        to.applicationProtocols = from.applicationProtocols.map { $0.copy() }
        to.transportProtocol = from.transportProtocol?.copy()
        to.internetProtocol = from.internetProtocol?.copy()
        return p
    }
    var ip: NWProtocolIP.Options? { defaultProtocolStack.internetProtocol as? NWProtocolIP.Options }
    var version: NWProtocolIP.Options.Version { ip?.version ?? .any }
    var webSocket: NWProtocolWebSocket.Options? { defaultProtocolStack.applicationProtocols.first as? NWProtocolWebSocket.Options }
    var timeout: Int { tcpOptions?.connectionTimeout ?? 0 }
    /// Sets the socket of a connection up.
    func tune(_ fd: Int32) {
        if !datagram { tcpOptions?.tune(fd) }
        ip?.tune(fd)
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
