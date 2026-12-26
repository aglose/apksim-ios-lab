import Foundation

// Apps can construct and inspect these protocol descriptions. NWParameters refuses connections
// that require a framer before sending any bytes.
public protocol NWProtocolFramerImplementation: AnyObject {
    static var label: String { get }
    init(framer: NWProtocolFramer.Instance)
    func start(framer: NWProtocolFramer.Instance) -> NWProtocolFramer.StartResult
    func handleInput(framer: NWProtocolFramer.Instance) -> Int
    func handleOutput(framer: NWProtocolFramer.Instance, message: NWProtocolFramer.Message,
                      messageLength: Int, isComplete: Bool)
    func wakeup(framer: NWProtocolFramer.Instance)
    func stop(framer: NWProtocolFramer.Instance) -> Bool
    func cleanup(framer: NWProtocolFramer.Instance)
}

public class NWProtocolFramer: NWProtocol {
    public enum StartResult { case ready, willMarkReady }
    public class Definition: NWProtocolDefinition {
        let implementation: NWProtocolFramerImplementation.Type
        public init(implementation: NWProtocolFramerImplementation.Type) {
            self.implementation = implementation
            super.init(name: implementation.label)
        }
    }
    public class Options: NWProtocolOptions {
        let definition: Definition
        public init(definition: Definition) { self.definition = definition }
    }
    public class Message: NWProtocolMetadata {
        let definition: Definition
        private var values: [String: Any] = [:]
        override var of: NWProtocolDefinition? { definition }
        public required init(definition: Definition) { self.definition = definition }
        public subscript(key: String) -> Any? {
            get { values[key] }
            set { values[key] = newValue }
        }
    }
    public final class Instance: CustomDebugStringConvertible, @unchecked Sendable {
        public var debugDescription: String { "NWProtocolFramer.Instance" }
        public func parseInput(minimumIncompleteLength: Int, maximumLength: Int,
                               parse: (UnsafeMutableRawBufferPointer?, Bool) -> Int) -> Bool {
            networkGap("Network: protocol framer input")
            return false
        }
        public func deliverInputNoCopy(length: Int, message: Message, isComplete: Bool) -> Bool {
            networkGap("Network: protocol framer delivery")
            return false
        }
        public func writeOutput(data: Data) { networkGap("Network: protocol framer output") }
        public func writeOutputNoCopy(length: Int) throws {
            networkGap("Network: protocol framer output")
            throw NWError.posix(.ENOTSUP)
        }
    }
}
