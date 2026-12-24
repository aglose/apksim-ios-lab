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
        self.types = types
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
