// The public model types used by the @Model code that Xcode puts in an application.
// The runner imports these symbols at run time. There is no macro plug-in in this module.
import Foundation

public final class Schema {
    public struct Version: Hashable, Codable {
        public let major, minor, patch: Int
        public init(_ major: Int, _ minor: Int, _ patch: Int) {
            self.major = major
            self.minor = minor
            self.patch = patch
        }
    }

    public struct PropertyMetadata {
        public let name: String
        public let keypath: AnyKeyPath
        public let defaultValue: Any?
        public let metadata: (any SchemaProperty)?
        public init(name: String, keypath: AnyKeyPath, defaultValue: Any? = nil, metadata: (any SchemaProperty)? = nil) {
            self.name = name
            self.keypath = keypath
            self.defaultValue = defaultValue
            self.metadata = metadata
        }
    }

    public class Attribute: SchemaProperty {
        public struct Option: Hashable {
            private let flag: Int
            public static let unique = Self(flag: 1)
        }
        public let options: [Option]
        public let originalName, hashModifier: String?
        public init(_ options: Option..., originalName: String? = nil, hashModifier: String? = nil) {
            self.options = options
            self.originalName = originalName
            self.hashModifier = hashModifier
        }
    }

    public final class Relationship: SchemaProperty {
        public enum DeleteRule { case cascade, deny, noAction, nullify }
        public struct Option {}
        public let deleteRule: DeleteRule
        public let inverseKeyPath: AnyKeyPath?
        public let minimumModelCount, maximumModelCount: Int?
        public let originalName, hashModifier: String?
        public init(_ options: Option..., deleteRule: DeleteRule = .nullify, minimumModelCount: Int? = nil,
                    maximumModelCount: Int? = nil, originalName: String? = nil, inverse: AnyKeyPath? = nil,
                    hashModifier: String? = nil) {
            self.deleteRule = deleteRule
            self.inverseKeyPath = inverse
            self.minimumModelCount = minimumModelCount
            self.maximumModelCount = maximumModelCount
            self.originalName = originalName
            self.hashModifier = hashModifier
        }
    }

    public let version: Version
    let types: [any PersistentModel.Type]
    public init(_ types: [any PersistentModel.Type], version: Version = Version(1, 0, 0)) {
        // A root type also registers its related models. Visit each metatype once:
        // an inverse points back to an entity we have already inspected.
        var discovered: [any PersistentModel.Type] = []
        var seen = Set<ObjectIdentifier>()
        func discover(_ type: any PersistentModel.Type) {
            guard seen.insert(ObjectIdentifier(type)).inserted else { return }
            discovered.append(type)
            for property in type.schemaMetadata {
                let value = Swift.type(of: property.keypath).valueType
                if let target = value as? any PersistentModel.Type { discover(target) }
                if let wrapper = value as? RelationshipTarget.Type { discover(wrapper.target) }
                if let collection = value as? any RelationshipCollection.Type { discover(collection.elementModel) }
            }
        }
        for type in types { discover(type) }
        self.types = discovered
        self.version = version
    }
}

public protocol SchemaProperty {}
public protocol SchemaMigrationPlan {}

public struct PersistentIdentifier: Codable, Hashable, Sendable {
    public let entityName: String
    let key: UUID

    init(_ type: any PersistentModel.Type) {
        entityName = String(describing: type)
        key = UUID()
    }
}

public protocol RelationshipCollection {
    associatedtype PersistentElement: PersistentModel
}

extension Array: RelationshipCollection where Element: PersistentModel {
    public typealias PersistentElement = Element
}

extension Optional: RelationshipCollection where Wrapped: Sequence, Wrapped.Element: PersistentModel {
    public typealias PersistentElement = Wrapped.Element
}

private extension RelationshipCollection {
    static var elementModel: any PersistentModel.Type { PersistentElement.self }
}

private protocol RelationshipTarget {
    static var target: any PersistentModel.Type { get }
}
extension Optional: RelationshipTarget where Wrapped: PersistentModel {
    static var target: any PersistentModel.Type { Wrapped.self }
}
