import Foundation

public struct ModelConfiguration {
    public struct CloudKitDatabase {
        public static let automatic = Self()
        public static let none = Self()
    }
    public struct GroupContainer {
        public static let automatic = Self()
        public static let none = Self()
    }

    public let url: URL
    public let isStoredInMemoryOnly, allowsSave: Bool

    public init(isStoredInMemoryOnly: Bool = false) {
        self.init(nil, isStoredInMemoryOnly: isStoredInMemoryOnly)
    }

    public init(_ name: String? = nil, schema: Schema? = nil, isStoredInMemoryOnly: Bool = false, allowsSave: Bool = true,
                groupContainer: GroupContainer = .automatic, cloudKitDatabase: CloudKitDatabase = .automatic) {
        self.isStoredInMemoryOnly = isStoredInMemoryOnly
        self.allowsSave = allowsSave
        url = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
            .appendingPathComponent((name ?? "default") + ".apx-swiftdata")
    }

    public init(_ name: String? = nil, schema: Schema? = nil, url: URL, allowsSave: Bool = true,
                cloudKitDatabase: CloudKitDatabase = .automatic) {
        self.url = url
        self.isStoredInMemoryOnly = false
        self.allowsSave = allowsSave
    }
}

enum StoreError: Error {
    case unsupportedConfiguration, invalidStore, invalidSchema, conflict, readOnly, invalidRelationship, duplicateAttribute
}

private struct Archive: Codable {
    let format: String
    let version: Schema.Version
    let entities: [String: [String: String]]
    let rows: [Row]
}

// Keep model objects local to their context. Only value snapshots cross contexts.
// Disk stores use the runner's own versioned format. Never rewrite a foreign or newer file.
public class ModelContainer {
    public let schema: Schema
    let types: [String: any PersistentModel.Type]
    private let configuration: ModelConfiguration
    private let entities: [String: [String: String]]
    private var rows: [PersistentIdentifier: Row] = [:]
    private var lastRead: Data?
    private var revision = 0
    private let lock = NSLock()
    private static let diskLock = NSLock()
    private static let format = "apksim.swiftdata.1"

    @MainActor private weak var current: ModelContext?
    @MainActor public var mainContext: ModelContext {
        if let current { return current }
        let context = ModelContext(self)
        context.autosaveEnabled = true
        current = context
        return context
    }

    public convenience init(for types: any PersistentModel.Type..., migrationPlan: (any SchemaMigrationPlan.Type)? = nil,
                            configurations: ModelConfiguration...) throws {
        try self.init(for: Schema(types), migrationPlan: migrationPlan, configurations: configurations)
    }

    public convenience init(for schema: Schema, migrationPlan: (any SchemaMigrationPlan.Type)? = nil,
                            configurations: ModelConfiguration...) throws {
        try self.init(for: schema, migrationPlan: migrationPlan, configurations: configurations)
    }

    public init(for schema: Schema, migrationPlan: (any SchemaMigrationPlan.Type)? = nil,
                configurations: [ModelConfiguration]) throws {
        guard migrationPlan == nil, configurations.count < 2 else {
            unavailable("migration plans and multiple configurations")
            throw StoreError.unsupportedConfiguration
        }
        self.schema = schema
        self.configuration = configurations.first ?? ModelConfiguration()
        var byName: [String: any PersistentModel.Type] = [:]
        var entities: [String: [String: String]] = [:]
        for type in schema.types {
            let name = String(describing: type)
            guard byName[name] == nil else { throw StoreError.invalidSchema }
            byName[name] = type
            var attributes: [String: String] = [:]
            for p in type.schemaMetadata {
                guard attributes[p.name] == nil else { throw StoreError.invalidSchema }
                attributes[p.name] = String(reflecting: Swift.type(of: p.keypath).valueType)
            }
            entities[name] = attributes
        }
        self.types = byName
        self.entities = entities
        if let data = try read() {
            let archive = try JSONDecoder().decode(Archive.self, from: data)
            guard archive.format == Self.format, archive.entities == entities,
                  archive.version == schema.version else { throw StoreError.invalidStore }
            for row in archive.rows {
                guard rows[row.id] == nil else { throw StoreError.invalidStore }
                rows[row.id] = row
            }
            try validate(rows)
            lastRead = data
        }
    }

    private func read() throws -> Data? {
        guard !configuration.isStoredInMemoryOnly else { return nil }
        let url = configuration.url
        guard url.isFileURL else { throw StoreError.unsupportedConfiguration }
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try Data(contentsOf: url)
    }

    private func validate(_ rows: [PersistentIdentifier: Row]) throws {
        var seen: [String: [String: Set<Data>]] = [:]
        for (id, row) in rows {
            let name = id.entityName
            guard let type = types[name], let fields = entities[name],
                  row.attributes.keys.allSatisfy({ fields[$0] != nil && row.links[$0] == nil }),
                  row.links.keys.allSatisfy({ fields[$0] != nil }) else { throw StoreError.invalidStore }
            for property in type.schemaMetadata {
                let key = property.name
                if let attribute = property.metadata as? Schema.Attribute,
                   attribute.options.contains(.unique), let data = row.attributes[key],
                   !seen[name, default: [:]][key, default: []].insert(data).inserted {
                    unavailable("duplicate unique value in \(name).\(key), no upsert")
                    throw StoreError.duplicateAttribute
                }
                let links = row.links[key] ?? []
                guard links.allSatisfy({ rows[$0] != nil }) else { throw StoreError.invalidRelationship }
                if let relation = property.metadata as? Schema.Relationship {
                    // The unbounded @Relationship in CheckSwiftDataModel passes 0 for both counts.
                    let maximum = relation.maximumModelCount ?? 0
                    if links.count < (relation.minimumModelCount ?? 0) || (maximum > 0 && links.count > maximum) {
                        throw StoreError.invalidRelationship
                    }
                }
            }
        }
    }

    func snapshot() -> (Int, [PersistentIdentifier: Row]) {
        lock.lock()
        defer { lock.unlock() }
        return (revision, rows)
    }

    func commit(_ next: [PersistentIdentifier: Row], from base: Int) throws -> Int {
        lock.lock()
        defer { lock.unlock() }
        guard configuration.allowsSave else { throw StoreError.readOnly }
        guard revision == base else { throw StoreError.conflict }
        try validate(next)
        if !configuration.isStoredInMemoryOnly {
            Self.diskLock.lock()
            defer { Self.diskLock.unlock() }
            guard try read() == lastRead else { throw StoreError.conflict }
            let archive = Archive(format: Self.format, version: schema.version, entities: entities, rows: Array(next.values))
            let data = try JSONEncoder().encode(archive)
            let url = configuration.url
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            lastRead = data
        }
        rows = next
        revision += 1
        return revision
    }
}
