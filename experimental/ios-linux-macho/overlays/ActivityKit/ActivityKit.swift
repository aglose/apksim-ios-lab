import Foundation

@_silgen_name("apx_gap") private func gap(_ what: UnsafePointer<CChar>)

public protocol ActivityAttributes: Codable {
    associatedtype ContentState: Codable & Hashable
}

public struct ActivityContent<State: Codable & Hashable>: Hashable {
    public let state: State
    public let staleDate: Date?
    public let relevanceScore: Double
    public init(state: State, staleDate: Date?, relevanceScore: Double = 0) {
        self.state = state
        self.staleDate = staleDate
        self.relevanceScore = relevanceScore
    }
}

public struct ActivityUIDismissalPolicy: Hashable {
    private enum Policy: Hashable { case automatic, immediate, after(Date) }
    private let policy: Policy
    public static let `default` = Self(policy: .automatic)
    public static let immediate = Self(policy: .immediate)
    public static func after(_ date: Date) -> Self { Self(policy: .after(date)) }
}

public struct PushType: Hashable {
    private let channel: String?
    public static let token = Self(channel: nil)
    public static func channel(_ name: String) -> Self { Self(channel: name) }
}

public enum ActivityState: Hashable { case active, dismissed, pending, stale, ended }
public enum ActivityAuthorizationError: Error { case unsupported }

public final class ActivityAuthorizationInfo {
    public init() {}
    public var areActivitiesEnabled: Bool { false }
    public var frequentPushesEnabled: Bool { false }
}

// There is no Lock Screen, Dynamic Island or background activity service in this runner.
public class Activity<Attributes: ActivityAttributes>: Identifiable {
    public typealias ContentState = Attributes.ContentState
    public let id: String
    public let attributes: Attributes
    public private(set) var content: ActivityContent<ContentState>
    public private(set) var activityState: ActivityState
    private init(id: String, attributes: Attributes, content: ActivityContent<ContentState>, state: ActivityState) {
        self.id = id
        self.attributes = attributes
        self.content = content
        self.activityState = state
    }

    public static var activities: [Activity<Attributes>] { [] }
    public static func request(attributes: Attributes, content: ActivityContent<ContentState>,
                               pushType: PushType? = nil) throws -> Activity<Attributes> {
        gap("ActivityKit: Live Activities are not available")
        throw ActivityAuthorizationError.unsupported
    }
    public func update(_ content: ActivityContent<ContentState>) async {
        gap("ActivityKit: Live Activities are not available")
    }
    public func end(_ content: ActivityContent<ContentState>? = nil,
                    dismissalPolicy: ActivityUIDismissalPolicy = .default) async {
        gap("ActivityKit: Live Activities are not available")
    }
}
