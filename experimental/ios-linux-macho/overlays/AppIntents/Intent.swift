import Foundation

@_silgen_name("apx_gap") private func gap(_ what: UnsafePointer<CChar>)

private enum Unavailable: Error { case noIntentService }
func unsupported(_ operation: String) -> Error {
    gap("AppIntents: " + operation + " without a system intent service")
    return Unavailable.noIntentService
}
public protocol PersistentlyIdentifiable {
    static var persistentIdentifier: String { get }
}
extension PersistentlyIdentifiable {
    // UNDOCUMENTED: the default identifier uses the module-qualified Swift name here.
    public static var persistentIdentifier: String { String(reflecting: Self.self) }
}

public protocol _SupportsAppDependencies {}
public protocol ParameterSummary { associatedtype Intent: AppIntent }
private struct EmptySummary<Intent: AppIntent>: ParameterSummary {}

public struct IntentDescription: ExpressibleByStringLiteral {
    public var descriptionText: LocalizedStringResource
    public var categoryName: LocalizedStringResource?
    public var searchKeywords: [LocalizedStringResource]
    public init(_ descriptionText: LocalizedStringResource, categoryName: LocalizedStringResource? = nil,
                searchKeywords: [LocalizedStringResource] = []) {
        self.descriptionText = descriptionText
        self.categoryName = categoryName
        self.searchKeywords = searchKeywords
    }
    public init(stringLiteral value: String) { self.init(LocalizedStringResource(stringLiteral: value)) }
}

public enum IntentAuthenticationPolicy { case alwaysAllowed, requiresAuthentication, requiresLocalDeviceAuthentication }
public struct IntentModes: OptionSet {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let background = Self(rawValue: 1)
    public static let foreground = Self(rawValue: 2)
}
public struct IntentExecutionTargets: OptionSet {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let main = Self(rawValue: 1)
    public static let appIntentsExtension = Self(rawValue: 2)
    public static let widgetKitExtension = Self(rawValue: 4)
    public static let `default`: Self = [.main, .appIntentsExtension, .widgetKitExtension]
}

public protocol AppIntent: PersistentlyIdentifiable, _SupportsAppDependencies, Sendable {
    associatedtype PerformResult: IntentResult
    associatedtype SummaryContent: ParameterSummary
    static var title: LocalizedStringResource { get }
    static var description: IntentDescription? { get }
    static var openAppWhenRun: Bool { get }
    static var isDiscoverable: Bool { get }
    static var parameterSummary: SummaryContent { get }
    static var authenticationPolicy: IntentAuthenticationPolicy { get }
    static var supportedModes: IntentModes { get }
    static var allowedExecutionTargets: IntentExecutionTargets { get }
    init()
    func perform() async throws -> PerformResult
}
extension AppIntent {
    public static var persistentIdentifier: String { String(reflecting: Self.self) }
    public static var description: IntentDescription? { nil }
    public static var isDiscoverable: Bool { true }
    public static var openAppWhenRun: Bool { false }
    public static var parameterSummary: some ParameterSummary { EmptySummary<Self>() }
    public static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }
    public static var supportedModes: IntentModes { openAppWhenRun ? .foreground : .background }
    public static var allowedExecutionTargets: IntentExecutionTargets { .default }
}

public protocol WidgetConfigurationIntent: AppIntent {
    associatedtype NeverResult where NeverResult == Never
}
extension WidgetConfigurationIntent {
    public func perform() async throws -> Never { throw unsupported("widget configuration") }
}
public protocol ControlConfigurationIntent: AppIntent {
    associatedtype NeverResult where NeverResult == Never
}
extension ControlConfigurationIntent {
    public func perform() async throws -> Never { throw unsupported("control configuration") }
}
public protocol CustomIntentMigratedAppIntent: AppIntent {
    static var intentClassName: String { get }
}
extension CustomIntentMigratedAppIntent {
    public static var persistentIdentifier: String { intentClassName }
}
public protocol SystemIntent: AppIntent {}
public protocol LiveActivityIntent: SystemIntent {}
public protocol AudioPlaybackIntent: SystemIntent {}
public protocol ForegroundContinuableIntent: AppIntent {}
extension ForegroundContinuableIntent {
    public func requestToContinueInForeground<T: Sendable>(_ dialog: IntentDialog? = nil,
           continuation: @MainActor () async throws -> T) async throws -> T {
        throw unsupported("foreground continuation")
    }
}

public struct IntentDialog: ExpressibleByStringLiteral {
    private let text: LocalizedStringResource
    public init(_ text: LocalizedStringResource) { self.text = text }
    public init(stringLiteral value: String) { self.init(LocalizedStringResource(stringLiteral: value)) }
}

public protocol ResolverSpecification {}
public struct EmptyResolverSpecification<T>: ResolverSpecification {}
public protocol _IntentValue {
    associatedtype ValueType: _IntentValue = Self
    associatedtype UnwrappedType: _IntentValue = Self
    associatedtype Specification: ResolverSpecification
    static var defaultResolverSpecification: Specification { get }
}
extension _IntentValue {
    public static var defaultResolverSpecification: EmptyResolverSpecification<Self> { .init() }
}
extension String: _IntentValue {}
extension Bool: _IntentValue {}
extension Int: _IntentValue {}
extension Optional: _IntentValue where Wrapped: _IntentValue {
    public typealias ValueType = Wrapped.ValueType
    public typealias UnwrappedType = Wrapped
}

public protocol IntentResult: Sendable {
    associatedtype Value: _IntentValue = Never
    associatedtype OpensAppIntent: AppIntent = Never
    associatedtype Snippet = Never
    associatedtype Dialog = Never
    var value: Value? { get }
}
public protocol ProvidesDialog: IntentResult {}
public struct IntentResultContainer<Value: _IntentValue, OpensAppIntent: AppIntent, Snippet, Dialog>: IntentResult, @unchecked Sendable {
    public let value: Value?
    public let opensIntent: OpensAppIntent?
    public let dialog: Dialog?
}
extension IntentResultContainer: ProvidesDialog where Dialog == IntentDialog {}
extension IntentResult {
    public static func result() -> IntentResultContainer<Never, Never, Never, Never>
        where Self == IntentResultContainer<Never, Never, Never, Never> {
        Self(value: nil, opensIntent: nil, dialog: nil)
    }
    public static func result(dialog: IntentDialog) -> IntentResultContainer<Never, Never, Never, IntentDialog>
        where Self == IntentResultContainer<Never, Never, Never, IntentDialog> {
        Self(value: nil, opensIntent: nil, dialog: dialog)
    }
}
public protocol ProgressReportingIntent: AppIntent {}
extension ProgressReportingIntent {
    public var progress: Progress {
        if let current = Progress.current() { return current }
        _ = unsupported("progress outside an intent invocation")
        return Progress(totalUnitCount: -1)
    }
}

extension Never: AppIntent, IntentResult, _IntentValue {
    public static var title: LocalizedStringResource { fatalError("Never has no intent title") }
    public init() { fatalError("Never is not a runnable intent") }
    public func perform() async throws -> Never { switch self {} }
    public var value: Never? { switch self {} }
}

public struct IntentDonationIdentifier: Hashable {
    private let identifier: UUID
}
public struct IntentDonationManager {
    public static let shared = Self()
    public func donate<Intent: AppIntent>(intent: Intent) async throws -> IntentDonationIdentifier {
        throw unsupported("donation")
    }
}
