## 2.11.5

* Requires sembast 3.10.2: on the memory and io factories a NaN or infinite value is refused at the
  write (on io the whole transaction holding one was lost at the next open)
* Web: cursors step with `continue()` instead of `advance(1)`, which the browser does not prefetch:
  sdb reads (`findRecords`, index reads, `onSnapshots` refreshes) and `toRowList` about 3 times
  faster in Chrome
* The logger factory rethrows the error of a failed `getObject` / `getKey` (it returned the error as
  the value read)
* NaN is not a valid key (as in IndexedDB; it broke the store on idb_sqflite)
* wasm: Infinity and NaN values are read back as is (a record holding one could not be read)
* sdb: `SdbJoinFindOptions.chunkSize` must be positive (0 returned no row on idb_sqflite)
* Documentation: sdb iterate rewritten (what a row offers, `update` replaces the whole value), join
  path differences, known limitations (the `_main` store on memory / io, a list in an indexed
  field, `DateTime` against `SdbTimestamp` indexes, read only values, `DateTime` keys), skill and
  dartdoc fixes

## 2.11.4+1

* jdb (sembast over IndexedDB, used by sembast_web): the writes of a transaction are issued in
  batches instead of one request at a time, faster large writes on the web (#79, thanks to
  [@aerotech-vadb](https://github.com/aerotech-vadb))
* jdb: `JdbFactoryIdb.writeBatchSize` (experimental) sets how many entries a write issues at once
  (`jdbIdbWriteBatchSizeDefault`, 32)
* On the web, a failed request no longer throws a null check error in the `error` handler of its
  transaction (the event reaches the transaction before it aborts, when it has no error yet)
* Documentation: other tabs on the web, version change and blocked (README, sdb)

## 2.11.3

* Requires sembast 3.10.1: `getAll` / `getAllKeys` with a count in a transaction that changed
  records return the first records by key
* An autoAdvance cursor no longer overflows the stack on big stores (sembast backend, from about
  30000 records)
* `cursor.delete()` throws a read-only error in a read-only transaction instead of deleting
  (sembast backend)
* A store deleted and created again in the same upgrade is empty and keeps the records written in
  that upgrade (they were lost)
* Cursor `delete` / `update` on an index of a store with an array key path skip or refresh the
  other entries of the record
* Indexes and array key paths on fields named `_key` or `_value` work (sembast backend)
* `event.database` of a `Database.onVersionChange` event no longer throws on the web
* On the web, an `onUpgradeNeeded` that throws no longer leaves the database upgraded (best effort
  when the error comes after the transaction committed)
* A failing sdb write reports its own error (a `DatabaseError`) instead of
  `DatabaseException: Aborted`
* `findJoinRows` / join count with `limit: 0` return no row with `inner` or `distinct`
* sdb filters (`greaterThan`, `isNull`, `notNull`, `inList`, `arrayContains`...) work on dotted
  fields
* Replacing a record of an inline key store is reported as an update to the changes listeners
* Documentation: getting started, factory per platform (idb and sdb), pitfalls, known limitations
  page; README snippets fixed (they did not compile)

## 2.11.2

* A database opened through a sandbox (`IdbFactory.sandbox`,
  `SdbFactory.sandbox`) has the name opened in the sandbox and the sandbox as
  factory, in the upgrade event and its transactions too. It is still the
  database of the implementation (it can be cast to its class).
  `sdbImportDatabase` into a sandboxed factory imports in the sandbox (it
  used to write the database outside of it).
* Export and import options: `IdbExportOptions`/`SdbExportOptions`
  (`nativeValueEncoder`, overriding the argument kept as is, and
  `typeEncoding`), `IdbImportOptions`/`SdbImportOptions`
  (`allowedTypeEncodings`). The `$` type encoding exports
  `{"$Timestamp": ...}`, `{"$Blob": ...}` with `"type_prefix": "$"` in the
  header; the import reads the encoding from the header. An export without
  options is unchanged.
* `sdbExportDatabaseLines` writes `"sdb_export": 1` in the header (still a
  sembast export) and accepts an `SdbClient`: a transaction exports its
  stores in it, its changes included. `sdbImportDatabase` accepts a
  json/jsonl string and rejects a newer `sdb_export`.
* Requires sembast 3.10.0.

## 2.11.1

* Memory factories (`idbFactoryMemory`, `newIdbFactoryMemory()`,
  `newSdbFactoryMemory()`): an `IdbNativeValue` (`SdbNativeValue`) is stored
  as is (the same object is read back, no copy), like in the native factory.
  The factories with a storage (io, sqflite, `idbFactoryMemoryFs`) still
  reject it, so does an export (`ArgumentError`).
* `idbExportDatabase`, `idbExportDatabaseLines` and `sdbExportDatabaseLines`
  get a `nativeValueEncoder` converting each native value met
  (`IdbExportNativeValueContext`/`SdbExportNativeValueContext`: store, key,
  path, value). The encoder returns the value to export in its place (`null`
  included, it drops the record when the native value is the record value),
  `IdbExportNativeValue.drop`/`SdbExportNativeValue.drop` (map entry, list
  item, or record when the native value is the record value) or
  `.dropRecord`, or throws to stop the export. It can be asynchronous (it
  runs on a memory copy, once the records are read). Without it, an export
  of a native value throws an `ArgumentError`.
* `idbExportDatabase`, `idbExportDatabaseLines` and `idbImportDatabase`: the
  temporary memory database (copy of a non sembast database) is deleted, it
  used to stay in memory.
* sdb export through the sdb api (non idb implementations): the store names
  line is sorted, like the idb export (it was in creation order).
* `copyDatabase`/`copyStore`: a failing put is reported (it used to be an
  uncaught error, the copy failing with `DatabaseException: Aborted` or
  `Bad state: Future already completed`). `copyDatabase` closes the
  destination database when the copy fails.
* Memory/io transactions: after an abort, the queued requests fail with the
  abort error and are not run anymore (they ran and failed with
  `Bad state: Future already completed`).

## 2.11.0

* Native factory: browser objects (`FileSystemFileHandle`,
  `FileSystemDirectoryHandle`, JS `Blob`, `File`...) can be stored as is by
  wrapping them in an `IdbNativeValue` (`SdbNativeValue` in sdb), alone or
  inside a map or a list. The other factories (memory, io) reject them.
* Native factory: a stored JS object that is not a plain object, an array, a
  date or a binary buffer is read back as an `IdbNativeValue`. It used to be
  read as a map of its own properties (an empty map for a `FileSystemHandle`
  or a `Blob`).

## 2.10.1+1

* sdb default codec: a map that looks like an encoded value (a single key
  `$`, `@`, `$Timestamp`, `$Blob`, `@Timestamp`, `@Blob`) is escaped when
  written (`{'$': map}`) and read back unchanged. `{'$': 'raw'}` used to be
  read back as `'raw'` and `{'$Timestamp': text}` as an `SdbTimestamp`.
  Other single `$`/`@` keys are stored as before (key paths and indexes
  unchanged). Already stored `{'$': value}` with a non map value is now read
  back as the map.

## 2.10.0+1

* sdb fixes:
  * `iterate` (store and index): an error thrown by `onRow` stops the
    iteration and completes `iterate` with that error (it used to never
    complete, the error escaping as an uncaught zone error).
  * `row.update()` during an `iterate` encodes the value like `put`
    (`SdbTimestamp`, `SdbBlob`) and notifies the change listeners
    (`onSnapshot`, `onSnapshots`...) and the other tabs.
  * A `limit` of 0 returns nothing everywhere (find, stream, keys, count,
    iterate, delete, store and index): it gave 0, 1 or all the records
    depending on the method, `delete(limit: 0)` deleted the whole store.
  * A nested map that is not a `Map<String, Object?>` (i.e. a
    `Map<dynamic, dynamic>`) is stored with its entries (it was stored as
    `{}`).
  * Index `iterate` options are `SdbFindOptions<SdbKey>`: their boundaries
    apply to the index key, so they can be typed with the index key type
    (source compatible, options typed with the store key are accepted).
  * A delete through an index notifies the other tabs.
  * `onSnapshot`/`onSnapshots`/`onCount`: a query error is added to the
    stream (it was uncaught).
* memory/io (sembast) implementation, the results now match IndexedDB:
  * key comparison (`IdbFactory.cmp`, key ranges, sort): number < string <
    binary < array, arrays compared item by item then by length
    (`cmp([1], [1, 2])` is -1, mixed types no longer compare equal or throw).
    `KeyRange.contains` works on arrays.
  * multiEntry indexes: a key range applies per entry, `count`, `getAll`
    and `getAllKeys` count the entries (not the records), entries with equal
    keys are ordered by primary key, `unique` is enforced.
  * stores with an array `keyPath`: `getAllKeys`, `getKey` and the index
    `getKey`/`getAllKeys` return the keys (not internal ids), `count` and
    `getAll` by key or range work, `getAll` follows the key order, a `put`
    keeping the same value of a unique index no longer fails.
  * `prev` direction on an index: equal keys are ordered by descending
    primary key.
  * `Index.get` and `Index.getKey` accept a `KeyRange` (native too).
  * `cursor.update()` in a readonly transaction throws a `ReadOnlyError`
    (it wrote the value), and in a store with in-line keys a value without
    the cursor primary key throws a `DataError` (it wrote another record).
  * `getAll`/`getAllKeys` with a count of 0 return every record, as in the
    IndexedDB spec (store: 1 record, index: none). sdb is unchanged (a
    `limit` of 0 returns nothing).

## 2.9.11

* sdb: the implementation is pluggable. A backend that is not IndexedDB
  implements the internal interfaces (`SdbDatabaseInterface`,
  `SdbTransactionInterface`, `SdbTransactionStoreRefInterface`,
  `SdbTransactionIndexRefInterface`, `SdbOpenStoreRefInterface`) and the
  default mixins exported by `src/sdb/sdb_mixin.dart`; the public API, joins,
  change listeners, `onSnapshot` and the schema helpers dispatch through them.
  The idb implementation is unchanged.
* sdb: `sdbExportDatabaseLines` and `sdbImportDatabase` work with any sdb
  factory, same lines format (DateTime and Uint8List exported as `@Timestamp`
  and `@Blob`).
* sdb: `compatMigrate1To2` awaits its row updates.
* idb_test: `sdbDefineAllTests(SdbTestContext)` runs the whole sdb suite on any
  `SdbFactory`.

## 2.9.10

* sdb: the version change requests of the other connections (another tab,
  an iframe, the same page), the IndexedDB `versionchange` and `blocked`
  events, on `SdbOpenDatabaseOptions`:
  * `versionChangeAction` (`SdbVersionChangeAction`, `close` by default):
    what the database does on its own when another connection opens it at a
    higher version or deletes it: `none` (stay open, the other waits),
    `close` (the other open completes instead of staying blocked forever,
    `SdbDatabase.isClosed` tells), `closeAndReload` and
    `closeAlertAndReload` (web: the page reloads on the new version);
  * `onVersionChangeRequest`: called first, with the current and the
    requested version (null on a delete), to save what must be or tell the
    user your own way;
  * `blockedAction` (`SdbBlockedAction`, `alert` by default): what the open
    does on its own while a connection that keeps the database open at a
    lower version (a tab of an older app) blocks it: a "close the other
    tabs" alert on the web, or `none`; `onBlocked` is called first. The open
    completes once that connection closes.
* `VersionChangeEvent.newVersionOrNull` (null on a delete); the native
  `Database.onVersionChange` stream delivers synchronously, so a close in the
  handler happens inside the browser event; the sembast one is an empty
  stream instead of throwing.
* Example `example/sdb_version_change_exp`: two frames of one app opening the
  same database at different versions.

## 2.9.10-1

* sdb: Add join support, walking the records of a store (or of an index)
  together with the records they reference in another store, the equivalent of
  an sql `LEFT JOIN`. On `SdbStoreRef` and `SdbIndexRef`:
  * `joinIterate`/`findJoinRows` hand out `SdbJoinRow` (both sides),
  * `joinIterateRecords`/`findJoinRecords` the source records only, one per
    source record,
  * `joinIterateJoinedRecords`/`findJoinedRecords` the referenced records only
    (always inner, so never null),
  * `joinCount` the number of rows.
* sdb: `SdbJoinTarget` says what the join key is matched against, a store (on
  its primary key) or an index (on its index key), exactly one of the two:
  `authorStore.asJoinTarget`, `authorEmailIndex.asJoinTarget`.
* sdb: `SdbJoinFindOptions` (`distinct`, `inner`, `chunkSize`) holds the join
  specific options, next to the usual `SdbFindOptions` on the iterated side;
  every join method takes both.
* sdb: A join is resolved natively when the implementation supports it
  (`idb_sqflite` turns it into a single sql `LEFT JOIN`/`INNER JOIN` per
  chunk, with the key range, `inner`, offset and limit pushed down), and by
  walking a cursor otherwise; both hand out the same rows in the same order.
* Internal (not part of the public idb API): `IdbJoinQuerySupport`,
  implemented by an `ObjectStore`/`Index` implementation able to join natively.
* Internal: `SdbIndexCursorRow` now exposes `indexKey` and `primaryKey`.

## 2.9.9

* Add `idb-shim-database` and `idb-shim-sdb` agent skills in `skills/`, installable with `dart run skills@ get`

## 2.9.8

* sdb: Apply the offset and the limit natively (sql `LIMIT`/`OFFSET`) instead of
  walking a cursor, when the implementation supports it, for `findRecords`,
  `findRecordKeys`, `streamRecords`, `iterate` and `delete` on stores and indexes.
  An implementation reading its rows in one go would otherwise read the whole
  store on every paged query.
* sdb fix: `iterate` was ignoring the offset, the skipped rows were handed to the
  handler.
* Internal (not part of the public idb API): `IdbPagedQuerySupport`, implemented
  by an `ObjectStore`/`Index` implementation able to page natively.

## 2.9.7+1

* fix: correct count logic in sdb_index and sdb_transaction_store

## 2.9.7

* Expose `IdbFactorySandbox` and `SdbFactorySandbox`

## 2.9.6+2

* Add `getDatabaseFullPath()` extension method on `IdbFactory` and `SdbFactory`
* Deprecate `fullPath`
* export `SdbDatabase.openDatabaseOptions`
* export `SdbTimestamp` helpers (`difference`, `addDuration`, `substractDuration`)

## 2.9.5

* Add `fullPath()` extension method on `IdbFactory` and `SdbFactory` to get the full
  path of a database. 
* Add `pathContext` method to `IdbFactory` and extension method to `SdbFactory`

## 2.9.4

* Add `sandbox()` extension method on `IdbFactory` and `SdbFactory` to create
  a factory where every database is located below a given path.

## 2.9.3+1

* Requires dart 3.12
* Add `onCount` for stores and indexes

## 2.9.2

* sdb: Add `iterate` on Store and Cursor.
* sdb: Add cross tab synchronization on the web

## 2.9.1

* sdb: Allow raw data and codec support

## 2.9.0

* sdb: Add support for `SdbTimestamp` in index
* sdb: new internal format for timestamp, migration with helper

## 2.8.5+2

* sdb: Add `onSnapshot` and `onSnapshots` support for stores, records, and indexes.

## 2.8.4+1

* sdb: Allow both `schema` and `onVersionChange` in open options
* sdb: deprecate params `version`, `schema`, `onVersionChanged` on `SdbFactory.openDatabase` and prefer open options
* sdb: fix `onVersionChange` transaction, allowing manipulating data during open

## 2.8.3

* Add built-in `SdbTimestamp` and `SdbBlob` to Sdb database

## 2.8.2+4

* Add onChange listener to SdbDatabase
* Add sdb import/export helpers
* Add options to `SdbFactory.openDatabaseOnDowngradeDelete` to support schema.

## 2.8.1

* Import jdb support (from sembast_web)

## 2.7.1+2

* Supports Sdb schema and improve sdb api
* Refactor sembast transaction implementation
* Add find options to all queries
* Experimental record streaming in Sdb

## 2.7.0

* Requires dart 3.10
* Supports opening a database with either `version` or `unUpgadeNeeded` specified

## 2.6.7+1

* Requires dart 3.8
* export extra sdb mixin

## 2.6.6+2

* sdb:
  * Add `bool? descending` argument to all Sdb store and index APIs.
  * Export `SdbKey`, `SdbValue`, `SdbIndexKey`, `SdbClient`.
  * Export `SdbOpenIndexRef`

## 2.6.5+1

* Add `openOnDowngradeDelete` to `IdbFactory` to handle downgrade by deleting the database.
* Add `openDatabaseOnDowngradeDelete` to `SdbFactory` to handle downgrade by deleting the database.

## 2.6.4+1

* Add Web worker support (`idbFactoryWebWorker`)

## 2.6.3+2

* Open Sdb to other implementation and add filtering support

## 2.6.2

* Requires dart 3.7

## 2.6.1+7

* Requires dart 3.5

## 2.6.0+5

* More support for sdb, including key on 2,3 and 4 fields, and more.
* Add `idbFactoryWeb` (shortcut for `idbFactoryNative`)

## 2.5.0+3

* Remove legacy `dart:html` implementation.
* Remove `dev_test` dependency

## 2.4.1+4

* Add simple sdb opinionated strong typed api based on idb database.
* Complete dart2wasm compilation support
* Deprecate old idbFactoryNative.

## 2.4.0

* Add new native implementation based on new js_interop and web package.
* Allow wasm compilation for web support (legacy implementation is still available for now by importing explicitly `idb_shim_client_native_html.dart`)

## 2.3.2

* Add new cursor stream extension in `utils/idb_cursor_utils.dart` to convert a stream to a list 
  that supports offset and limit.

## 2.3.1

* Dart 3 support

## 2.3.0+2

* Support strict-casts mode.

## 2.2.0+8

* Fix keyPath array index creation
* mimic Chrome and prevent cursor delete when using openKeyCursor and invalid KeyRange
* composite key support: allow keyPath as List<String> in createObjectStore 
* add `cursorToPrimaryKeyList()` and `cursorToKeyList` utility in idb_utils

## 2.1.0

* Fix io implementation for generated key internal storage
* Requires dart 2.18+

## 2.0.1+1

* New lint supports
* Requires dart 2.14+

## 2.0.0+2

* `nnbd` supports, breaking change.
* No longer supports `null` for record value.
* Remove deprecated methods.

## 1.12.2+3

* Add support for `Transaction.abort`
* Allow read/write during open transaction.

## 1.12.1+1

* Add `ObjectStore.getAll/getAllKeys` and `Index.getAll/getAllKeys`
* Fix import/export through sembast

## 1.11.1+1

* Export `idbFactoryNative`, `idbFactoryMemory` and `idbFactoryMemoryFs` in `idb_shim.dart`
* Allow safe import of `idb_shim.dart` on web and io.

## 1.11.0

* Add support for `DateTime` and `Uint8List`,
* fix meta export to always save the same order for stores and indecies

## 1.10.3+1

* Support keyPath array for index

## 1.10.2

* Pedantic 1.9

## 1.10.1

* Add support for `idb_sqflite`, an implementation for flutter mobile on top of sqflite
* Add support for service worker self.indexedDB

## 1.9.0

* Deprecates old names (sorry) and websql
* Fix update/delete in index cursor for sembast
* Sdk 2.4 min

## 1.8.0+3

* Sdk 2.5 support

## 1.7.6+1

* add support for `ObjectStore.openKeyCursor`

## 1.7.5

* Supports dart 2.3

## 1.7.4

* Supports multiEntry for sembast implementation
* Fix cursor update with keyPath for sembast

## 1.7.3

* Fix dot support in keyPath to match native behavior

## 1.7.2

* Dart 2.2 support, Dart 2.1 compatible

## 1.7.0

* remove websql support
* support keyPath as array

## 1.6.0

* dart2 only, no websql yet

## 1.5.0

* Dart2 compatible (except websql shim)
* Depends on sembast 1.7.0

## 1.4.2

* Add `implicit-cast: false` support

## 1.4.0

* Depends on sembast 1.4.0

## 1.3.6

* Add IdbFactory.cmp

## 1.3.5

* Simulate multistore transaction on Safari

## 1.3.3

* Add support for import/export (sembast export format)
* Fix timing to mimic IE limitation
* Add workaround for transaction bug in sdk 1.13

## 1.3.2

* Fix implementation for IE/Edge where the transaction life-cycle is shorter

## 1.3.1

* Add support for ObjectStore.deleteIndex

## 1.2.1

* Fix openCursor for Index that included null key before (sembast)
* Travis test integration

## 1.0.0

* Initial revision 