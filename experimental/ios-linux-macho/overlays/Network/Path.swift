@_exported import Network
import Foundation
import Dispatch
import Darwin

@_silgen_name("apx_gap") func networkGap(_ what: UnsafePointer<CChar>)

// The caller can read state and replace a handler while a queue delivers an event.
// Never call into app code (including deinit of a replaced handler) with the lock held.
@propertyWrapper public final class _ApxNetworkLocked<Value> {
    private let lock = NSLock()
    private var value: Value
    public init(wrappedValue: Value) { value = wrappedValue }
    public var wrappedValue: Value {
        get { lock.lock(); defer { lock.unlock() }; return value }
        set {
            lock.lock()
            let old = value
            value = newValue
            lock.unlock()
            withExtendedLifetime(old) {}
        }
    }
}

public struct NWInterface: Hashable {
    public enum InterfaceType: Hashable { case other, wifi, cellular, wiredEthernet, loopback }
    public let type: InterfaceType
    public let name: String
    public let index: Int
}

public struct NWPath: Equatable {
    public enum Status: Equatable { case satisfied, unsatisfied, requiresConnection }
    public let status: Status
    public let availableInterfaces: [NWInterface]
    public let localEndpoint: NWEndpoint?
    public let remoteEndpoint: NWEndpoint?
    public var isExpensive: Bool { false }
    public var isConstrained: Bool { false }
    public var supportsIPv4: Bool { status == .satisfied && !supportsIPv6 }
    public var supportsIPv6: Bool {
        if case .hostPort(.ipv6, _) = localEndpoint { return true }
        return false
    }
    public var supportsDNS: Bool { usesInterfaceType(.wifi) }
    public var gateways: [NWEndpoint] {
        networkGap("Network: path gateways")
        return []
    }
    public func usesInterfaceType(_ type: NWInterface.InterfaceType) -> Bool {
        availableInterfaces.contains { $0.type == type }
    }

    init(online: Bool, local: NWEndpoint? = nil, remote: NWEndpoint? = nil) {
        status = online ? .satisfied : .unsatisfied
        localEndpoint = local
        remoteEndpoint = remote
        // Same interface as the simulated device in Reachability.m.
        if !online { availableInterfaces = [] }
        else if case let .hostPort(host, _) = remote, host.isLoopback {
            availableInterfaces = [.init(type: .loopback, name: "lo0", index: 1)]
        } else { availableInterfaces = [.init(type: .wifi, name: "en0", index: 2)] }
    }
}

private extension NWInterface.InterfaceType {
    var native: nw_interface_type_t {
        switch self {
        case .other: return nw_interface_type_other
        case .wifi: return nw_interface_type_wifi
        case .cellular: return nw_interface_type_cellular
        case .wiredEthernet: return nw_interface_type_wired
        case .loopback: return nw_interface_type_loopback
        }
    }
}

public final class NWPathMonitor {
    private let monitor: nw_path_monitor_t
    private let lifecycle = NSLock()
    private var cancelled = false
    @_ApxNetworkLocked public private(set) var queue: DispatchQueue? = nil
    @_ApxNetworkLocked public private(set) var currentPath = NWPath(online: false)
    @_ApxNetworkLocked public var pathUpdateHandler: ((NWPath) -> Void)? = nil

    public init() { monitor = nw_path_monitor_create() }
    public init(requiredInterfaceType: NWInterface.InterfaceType) {
        monitor = nw_path_monitor_create_with_type(requiredInterfaceType.native)
    }
    public init(prohibitedInterfaceTypes: [NWInterface.InterfaceType]) {
        monitor = nw_path_monitor_create()
        for type in prohibitedInterfaceTypes { nw_path_monitor_prohibit_interface_type(monitor, type.native) }
    }
    public func start(queue: DispatchQueue) {
        lifecycle.lock()
        defer { lifecycle.unlock() }
        guard self.queue == nil && !cancelled else { return }
        self.queue = queue
        nw_path_monitor_set_queue(monitor, queue)
        nw_path_monitor_set_update_handler(monitor) { [weak self] path in
            guard let self else { return }
            let value = NWPath(online: nw_path_get_status(path) == nw_path_status_satisfied)
            self.currentPath = value
            self.pathUpdateHandler?(value)
        }
        nw_path_monitor_start(monitor)
    }
    public func cancel() {
        lifecycle.lock()
        cancelled = true
        nw_path_monitor_cancel(monitor)
        lifecycle.unlock()
        pathUpdateHandler = nil
    }
    deinit { cancel() }
}
