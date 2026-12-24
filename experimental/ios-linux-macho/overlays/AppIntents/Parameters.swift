import Foundation

public enum InputConnectionBehavior { case `default` }
extension String { public struct IntentInputOptions {} }
extension Bool { public struct IntentDisplayName {} }

@propertyWrapper
public final class IntentParameter<Value: _IntentValue & Sendable> {
    public enum IntControlStyle { case stepper }
    public let title: LocalizedStringResource
    public let description: LocalizedStringResource?
    public let defaultValue: Value.UnwrappedType?
    private var supplied: Value?

    private init(_ title: LocalizedStringResource, _ description: LocalizedStringResource?, _ value: Value.UnwrappedType?) {
        self.title = title
        self.description = description
        defaultValue = value
        supplied = value as? Value
    }
    public var projectedValue: IntentParameter<Value> { self }
    public var wrappedValue: Value {
        get {
            guard let value = supplied else {
                _ = unsupported("resolving a required parameter")
                fatalError("AppIntents: the app must supply the parameter value")
            }
            return value
        }
        set { supplied = newValue }
    }
}
public typealias Parameter<Value: _IntentValue & Sendable> = IntentParameter<Value>

extension IntentParameter where Value.ValueType == String {
    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil,
                            default value: _const Value.UnwrappedType? = nil, inputOptions: String.IntentInputOptions? = nil,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: _const InputConnectionBehavior = .default) {
        self.init(title, description, value)
    }
}
extension IntentParameter where Value.ValueType == Bool {
    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil,
                            default value: _const Value.UnwrappedType? = nil, displayName: Bool.IntentDisplayName? = nil,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: _const InputConnectionBehavior = .default) {
        self.init(title, description, value)
    }
}
extension IntentParameter where Value.ValueType == Int {
    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil,
                            default value: _const Value.UnwrappedType? = nil, controlStyle: _const IntControlStyle = .stepper,
                            inclusiveRange: _const (lowerBound: Int, upperBound: Int)? = nil,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: _const InputConnectionBehavior = .default) {
        self.init(title, description, value)
    }
}
extension IntentParameter where Value.ValueType: AppEntity {
    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil,
                            default value: _const Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil,
                            requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: _const InputConnectionBehavior = .default) {
        self.init(title, description, value)
    }
    // Earlier callers did not require the default entity to be a constant.
    @_disfavoredOverload
    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil,
                            default value: Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil,
                            requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: _const InputConnectionBehavior = .default) {
        self.init(title, description, value)
    }
}
extension IntentParameter where Value.ValueType: AppEnum {
    public convenience init(title: LocalizedStringResource, description: LocalizedStringResource? = nil,
                            default value: _const Value.UnwrappedType? = nil, requestValueDialog: IntentDialog? = nil,
                            requestDisambiguationDialog: IntentDialog? = nil, inputConnectionBehavior: _const InputConnectionBehavior = .default,
                            supportedValues: [Value.ValueType] = []) {
        self.init(title, description, value)
    }
}
