import Darwin
import Foundation

public enum NWError: Error, Equatable, CustomDebugStringConvertible {
    case posix(POSIXErrorCode), dns(Int32), tls(Int32)
    public var debugDescription: String {
        switch self {
        case .posix(let code): return "\(code): \(String(cString: strerror(code.rawValue)))"
        case .dns(let code):
            let names: [Int32: String] = [-65540: "BadParam", -65548: "NameConflict", -65555: "NoAuth", -65570: "PolicyDenied"]
            return "\(code)" + (names[code].map { ": \($0)" } ?? "")
        case .tls(let code): return "\(code)"
        }
    }
    init(_ code: Int32) { self = .posix(POSIXErrorCode(rawValue: code) ?? .EIO) }
}

private func parseIP(_ text: String, family: Int32) -> Data? {
    guard !text.utf8.contains(0) else { return nil }
    var bytes = [UInt8](repeating: 0, count: family == AF_INET ? 4 : 16)
    guard inet_pton(family, text, &bytes) == 1 else { return nil }
    return Data(bytes)
}

private func formatIP(_ data: Data) -> String {
    var bytes = [CChar](repeating: 0, count: 46)
    data.withUnsafeBytes { (p: UnsafeRawBufferPointer) in
        _ = inet_ntop(data.count == 4 ? AF_INET : AF_INET6, p.baseAddress, &bytes, 46)
    }
    return String(cString: bytes)
}

public struct IPv4Address: Hashable, CustomDebugStringConvertible {
    public let rawValue: Data
    public init?(_ text: String) {
        guard let bytes = parseIP(text, family: AF_INET) else { return nil }
        rawValue = bytes
    }
    public static let loopback = IPv4Address("127.0.0.1")!
    public var debugDescription: String { formatIP(rawValue) }
}

public struct IPv6Address: Hashable, CustomDebugStringConvertible {
    public let rawValue: Data
    public init?(_ text: String) {
        guard let bytes = parseIP(text, family: AF_INET6) else { return nil }
        rawValue = bytes
    }
    public static let loopback = IPv6Address("::1")!
    public var debugDescription: String { formatIP(rawValue) }
}

public enum NWEndpoint: Hashable {
    case hostPort(host: Host, port: Port)
    case service(name: String, type: String, domain: String, interface: NWInterface?)
    case unix(path: String)
    case url(URL)

    public enum Host: Hashable, ExpressibleByStringLiteral, CustomDebugStringConvertible {
        case name(String, NWInterface?)
        case ipv4(IPv4Address)
        case ipv6(IPv6Address)
        public init(_ name: String) {
            if let ip = IPv4Address(name) { self = .ipv4(ip) }
            else if let ip = IPv6Address(name) { self = .ipv6(ip) }
            else { self = .name(name, nil) }
        }
        public init(stringLiteral value: String) { self.init(value) }
        public var debugDescription: String {
            switch self {
            case .name(let name, _): return name
            case .ipv4(let ip): return ip.debugDescription
            case .ipv6(let ip): return ip.debugDescription
            }
        }
        var isLoopback: Bool {
            switch self {
            case .name(let name, _): return name.lowercased() == "localhost"
            case .ipv4(let ip): return ip.rawValue.first == 127
            case .ipv6(let ip): return ip == .loopback
            }
        }
    }

    public struct Port: RawRepresentable, Hashable, ExpressibleByIntegerLiteral, CustomDebugStringConvertible {
        public let rawValue: UInt16
        public init?(rawValue: UInt16) { self.rawValue = rawValue }
        public init(integerLiteral value: UInt16) { rawValue = value }
        public init?(_ name: String) {
            if let value = UInt16(name) { rawValue = value }
            else {
                guard !name.utf8.contains(0), let service = getservbyname(name, "tcp") else { return nil }
                rawValue = UInt16(bigEndian: UInt16(truncatingIfNeeded: service.pointee.s_port))
            }
        }
        public static let any: Port = 0
        public static let http: Port = 80
        public static let https: Port = 443
        public var debugDescription: String { String(rawValue) }
    }
}
