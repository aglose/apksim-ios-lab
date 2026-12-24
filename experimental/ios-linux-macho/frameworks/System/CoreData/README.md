# Core Data for small test stores

The SQLite store holds a revisioned property list. Row changes and history
commit together, and a stale writer gets an error. Use a fresh store created by
this implementation. Apple SQLite stores and compiled mapping models have
different formats.

## History and snapshots

Enable `NSPersistentHistoryTrackingKey` before opening the store. Root saves
and batch operations record changed object IDs, updated field names, author,
context, timestamp and process metadata. Empty saves add no transaction.
[History requests](https://developer.apple.com/documentation/coredata/nspersistenthistorychangerequest)
can read after a date, token or transaction, or prune entries strictly before
one. Tokens support secure coding and carry the store identity. A transaction's
object ID notification can be passed to the context merge API. A change fetched
on its own carries transaction metadata without the sibling changes.

The implementation uses one store per coordinator. It does not watch other
processes, emit remote notifications or preserve deleted values as tombstones.
A disabled store rejects history requests.

If automatic migration removes an empty entity, its old object IDs still carry
the entity name. Updates retain the names of removed fields. These historical
descriptions contain no inferred types and do not appear in the new model.
History grows with saves and is read and rewritten with the snapshot. Prune
it when the consumer no longer needs it.

[Query generations](https://developer.apple.com/documentation/coredata/nsquerygenerationtoken)
pin a root context to an in-process snapshot. A batch writes to the store
while the context keeps reading its pinned snapshot. Reset, merge and a
successful save (even with no edits) advance the pin. A save checks edited
objects against their committed values and preserves unrelated writes.
Refresh previously registered objects separately when repinning.

## Properties and migration

Fetched properties execute on each read with `FETCH_SOURCE` and
`FETCHED_PROPERTY` substitutions. Dictionary fetches evaluate named row
expressions or aggregate the selected rows with sum, count, average, minimum
or maximum. Offset and limit apply before aggregation. Mixed aggregate and
row projections fail. Grouping and result type coercion are outside this subset.
A constraint conflict carries the supplied snapshots and values. The store
does not enforce uniqueness constraints.

[Explicit migration](https://developer.apple.com/documentation/coredata/nsmigrationmanager)
uses an inferred mapping, an existing source and a new destination SQLite URL.
Compatible field renames, defaults and optional fields use the same conversion
as automatic migration. The copy starts with a fresh identity and history.
Custom mapping and entity policy callbacks report an error and a gap.
The manager consumes a [cancellation error](https://developer.apple.com/documentation/coredata/nsmigrationmanager/cancelmigrationwitherror%28_%3A%29)
once. This implementation permits retrying with the same manager after
cancellation. A macOS probe returned a failure without an error on retry,
so use a fresh manager for portable code.

## Checks

Run `python3 build.py frameworks CheckCoreData` followed by
`python3 tests/run.py CheckCoreData` inside the lab container. The fixture
reopens its store in a separate process and checks history filtering, token
coding, pruning, pinned reads across batches, save conflicts, fetched
properties, aggregate projections, history after entity removal, migration
cancellation and retry, and the existing context and batch behavior. The CheckLedger variants
exercise Swift callers.
