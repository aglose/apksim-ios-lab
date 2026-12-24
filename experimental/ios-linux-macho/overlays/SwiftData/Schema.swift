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
            // About where and how a store keeps the value, which nothing shows.
            public static let externalStorage = Self(flag: 2)
            public static let allowsCloudEncryption = Self(flag: 3)
            public static let preserveValueOnDeletion = Self(flag: 4)
            public static var spotlight: Self {
                unavailable("Attribute.Option.spotlight: nothing is indexed")
                return Self(flag: 5)
            }
            public static var ephemeral: Self {
                unavailable("Attribute.Option.ephemeral: the value is saved")
                return Self(flag: 6)
            }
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
    // How the type of a property goes into a store's description of itself: the same in each run and in each version of a
    // schema whose models carry the same names.
    static func describe(_ type: Any.Type) -> String {
        if let target = type as? any PersistentModel.Type { return "relationship " + String(describing: target) }
        if let wrapper = type as? RelationshipTarget.Type { return "optional relationship " + String(describing: wrapper.target) }
        if let collection = type as? any RelationshipCollection.Type { return "relationships " + String(describing: collection.elementModel) }
        return plain(String(reflecting: type))
    }
    // A private or local type's name has the address of its context in it, which differs from run to run.
    static func plain(_ name: String) -> String {
        var rest = Substring(name), result = ""
        while let start = rest.range(of: "(unknown context at "), let end = rest[start.upperBound...].firstIndex(of: ")") {
            result += rest[..<start.lowerBound] + "(local)"
            rest = rest[rest.index(after: end)...]
        }
        return result + rest
    }
    static func isOptional(_ type: Any.Type) -> Bool { type is ExpressibleByNilLiteral.Type }

    public convenience init(versionedSchema: any VersionedSchema.Type) {
        self.init(versionedSchema.models, version: versionedSchema.versionIdentifier)
    }
    public convenience init(_ types: any PersistentModel.Type..., version: Version = Version(1, 0, 0)) {
        self.init(types, version: version)
    }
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
public protocol VersionedSchema {
    static var models: [any PersistentModel.Type] { get }
    static var versionIdentifier: Schema.Version { get }
}
public protocol SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { get }
    static var stages: [MigrationStage] { get }
}
public enum MigrationStage {
    case lightweight(fromVersion: any VersionedSchema.Type, toVersion: any VersionedSchema.Type)
    case custom(fromVersion: any VersionedSchema.Type, toVersion: any VersionedSchema.Type,
                willMigrate: ((ModelContext) throws -> Void)?, didMigrate: ((ModelContext) throws -> Void)?)
}

public struct PersistentIdentifier: Codable, Hashable, Sendable {
    public let entityName: String
    let key: UUID

    init(_ type: any PersistentModel.Type) {
        entityName = String(describing: type)
        key = Self.newKey()
    }

    // Keys sort in the order the models were made, which is the order of a fetch that asks for none.
    private static let lock = NSLock()
    nonisolated(unsafe) private static var last: UInt64 = 0
    private static func newKey() -> UUID {
        lock.lock()
        last = max(UInt64(Date().timeIntervalSince1970 * 1_000_000), last + 1)
        let time = last
        lock.unlock()
        var bytes = UUID().uuid
        withUnsafeMutableBytes(of: &bytes) { $0.storeBytes(of: time.bigEndian, as: UInt64.self) }
        return UUID(uuid: bytes)
    }
    static func inOrder(_ a: Self, _ b: Self) -> Bool { a.key.uuidString < b.key.uuidString }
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

extension RelationshipCollection {
    static var elementModel: any PersistentModel.Type { PersistentElement.self }
}

protocol RelationshipTarget {
    static var target: any PersistentModel.Type { get }
}
extension Optional: RelationshipTarget where Wrapped: PersistentModel {
    static var target: any PersistentModel.Type { Wrapped.self }
}
