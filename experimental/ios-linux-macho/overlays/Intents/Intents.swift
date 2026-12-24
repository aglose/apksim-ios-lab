@_exported import Intents
import Foundation

@_silgen_name("apx_gap") private func gap(_ what: UnsafePointer<CChar>)

public enum INShortcut {
    case intent(INIntent)
    case userActivity(NSUserActivity)
    public init?(intent: INIntent) { self = .intent(intent) }
    public init(userActivity: NSUserActivity) { self = .userActivity(userActivity) }
    public var intent: INIntent? {
        if case .intent(let value) = self { return value }
        return nil
    }
    public var userActivity: NSUserActivity? {
        if case .userActivity(let value) = self { return value }
        return nil
    }
    public func _bridgeToObjectiveC() -> INShortcutReference {
        switch self {
        case .intent(let value): return INShortcutReference(intent: value)!
        case .userActivity(let value): return INShortcutReference(userActivity: value)
        }
    }
}

public enum INMediaDestination {
    case library
    case playlist(String)
    public var playlistName: String? {
        if case .playlist(let name) = self { return name }
        return nil
    }
    public static func _unconditionallyBridgeFromObjectiveC(_ source: INMediaDestinationReference?) -> Self {
        guard let source else { fatalError("nil media destination") }
        if let playlist = source.playlistName { return .playlist(playlist) }
        return .library
    }
}

public protocol _INIntentSetImageKeyPath: INIntent {}
extension INIntent: _INIntentSetImageKeyPath {}
extension _INIntentSetImageKeyPath {
    public func setImage<Value>(_ image: INImage?, forParameterNamed path: KeyPath<Self, Value>) {
        guard let key = path._kvcKeyPathString else {
            gap("Intents: parameter key path without an Objective-C name")
            return
        }
        setImage(image, forParameterNamed: key)
    }
}

extension INPlayMediaIntent {
    public var playShuffled: Bool? { __playShuffled?.boolValue }
    public var playbackSpeed: Double? { __playbackSpeed?.doubleValue }
}
extension INMediaUserContext {
    public var numberOfLibraryItems: Int? {
        get { __numberOfLibraryItems?.intValue }
        set { __numberOfLibraryItems = newValue.map { NSNumber(value: $0) } }
    }
}
extension NSString {
    public static func deferredLocalizedIntentsString(with format: String, _ arguments: CVarArg...) -> NSString {
        // There is no Siri process to localize the value later.
        gap("Intents: deferred localization uses the app language immediately")
        return String(format: NSLocalizedString(format, comment: ""), arguments: arguments) as NSString
    }
}
