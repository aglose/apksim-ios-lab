# SwiftData in the runner

An Xcode build already contains the code that the `@Model` macro generated. This module supplies the runtime
interfaces that code uses. It does not provide a compiler plug-in. `apps/CheckSwiftData` declares a model by hand.
`swift/fixtures/CheckSwiftDataModel` uses the macro, a predicate, sorting, a date and an inverse relationship with
cascade deletion. The latter builds with Xcode independently of SwiftUI.

A container holds value snapshots. A context materializes at most one instance of a model for each identifier and
loads related models when their properties are read. Call `fetch` again on
`ModelContext._apxModelsDidChange` to include pending edits in a query. The notification's object is the context.
A compound operation can issue several notifications, so schedule the refresh after the operation. `willSave` and
`didSave` bracket a successful save. The latter's user info contains sets of identifiers, keyed by
`ModelContext.NotificationKey` raw values. The SwiftUI overlay owns `@Query` and the scene's container modifier.

A disk store is a JSON archive of format `apksim.swiftdata.1`. The default file is
`Library/Application Support/default.apx-swiftdata` in the app's home. There is no Core Data dependency or
compatibility with device store files. The archive includes a schema version and field types. Rows have a UUID,
entity name, JSON-encoded attribute values and ordered arrays of related identifiers. The runner rejects
incompatible stores and checks for conflicting snapshots before replacing a file atomically. This covers two
contexts or containers in one process. It does not coordinate independent writers in different processes.

The subset here assumes a single configuration, explicit model types, Codable attributes and scalar or array
relationships. There is no migration plan, custom backing store, CloudKit, group container, undo manager or
transformable property implementation. A duplicate unique value reports a gap and fails the save. There is no
automatic upsert. A no-action delete rule reports a gap and nullifies the reference. The main context schedules
autosave on the next main queue turn. A clean context refreshes on fetch. A conflicting dirty context must roll
back before retrying. Identity uses a UUID from construction, including before the first save. These are runner
choices, and the timing and conflict behavior have not been compared with a device.

The implementation follows Apple's public descriptions of [PersistentModel](https://developer.apple.com/documentation/swiftdata/persistentmodel),
[BackingData](https://developer.apple.com/documentation/swiftdata/backingdata) and
[ModelContext](https://developer.apple.com/documentation/swiftdata/modelcontext). The import lists of the two
Notebook builds and the separate Xcode check exercise the binary interface independently of the local compiler.
