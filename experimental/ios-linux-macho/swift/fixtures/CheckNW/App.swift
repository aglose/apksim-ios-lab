// A real TCP exchange on an ephemeral port. No network or DNS service is required.
import Foundation
import Dispatch
import Network

@main struct CheckNW {
  static func main() throws {
    let queue = DispatchQueue(label: "CheckNW")
    let listener = try NWListener(using: .tcp, on: .any)
    let monitor = NWPathMonitor()
    let finished = DispatchGroup()
    var server: NWConnection?
    let payload = Data((0..<131072).map { UInt8(truncatingIfNeeded: $0) })

    finished.enter()
    monitor.pathUpdateHandler = { path in
        precondition(path.status == .satisfied)
        precondition(path == monitor.currentPath && !path.availableInterfaces.isEmpty)
        monitor.cancel()
        finished.leave()
    }
    monitor.start(queue: queue)

    finished.enter()
    listener.newConnectionHandler = { peer in
        server = peer
        peer.start(queue: queue)
        peer.receive(minimumIncompleteLength: 3, maximumLength: 3) { header, _, _, error in
            precondition(header == Data([1, 2, 3]) && error == nil)
            peer.receiveMessage { body, _, complete, error in
                precondition(body == payload && complete && error == nil)
                peer.send(content: Data([4, 5]), contentContext: .finalMessage, isComplete: true,
                          completion: .contentProcessed { error in precondition(error == nil) })
            }
        }
    }
    listener.stateUpdateHandler = { state in
        switch state {
        case .ready:
            let port = listener.port!
            precondition(port.rawValue != 0)
            let connection = NWConnection(host: "127.0.0.1", port: port, using: .tcp)
            // The operation must survive start() returning, even with no external owner.
            connection.stateUpdateHandler = { [weak connection] state in
                switch state {
                case .ready:
                    guard let connection else { fatalError("Lost pending connection") }
                    precondition(connection.currentPath != nil)
                    connection.send(content: Data([1]), completion: .idempotent)
                    connection.send(content: Data([2, 3]), completion: .idempotent)
                    connection.send(content: payload, contentContext: .finalMessage, isComplete: true,
                                    completion: .contentProcessed { error in precondition(error == nil) })
                    connection.receiveMessage { reply, _, complete, error in
                        precondition(reply == Data([4, 5]) && complete && error == nil)
                        connection.cancel()
                        server?.cancel()
                        listener.cancel()
                    }
                case .failed(let error): fatalError("Connection failed: \(error)")
                default: break
                }
            }
            connection.start(queue: queue)
        case .failed(let error): fatalError("Listener failed: \(error)")
        case .cancelled: finished.leave()
        default: break
        }
    }
    listener.start(queue: queue)
    finished.wait()
    print("Network OK")
  }
}
