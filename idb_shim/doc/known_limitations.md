# Known limitations

## sembast implementation (io and memory)

The io (`idbFactorySembastIo`) and memory (`idbFactoryMemory`) factories run
IndexedDB on top of [sembast](https://pub.dev/packages/sembast):

* A cursor walks the records read when it was opened: records added, changed
  or deleted by other requests of the same transaction while it runs are not
  seen (`cursor.update()` and `cursor.delete()` are).
* The `nextunique` and `prevunique` cursor directions are not supported.
* `Cursor.source` is not supported.
* There is no other connection to block: `onBlocked` and
  `Database.onVersionChange` never fire, an upgrade always runs.
* Two `open()` of the same database share one sembast database: closing one
  closes the other.
* With `autoIncrement`, a key given explicitly must be an int to be taken
  into account by the key generator.
* A database file is for a single process: use
  [`idb_sqflite`](https://pub.dev/packages/idb_sqflite) when several
  processes (or isolates) open it.
* The values read are read only, at every depth: `(await
  store.getObject(1) as Map)['done'] = true` throws `Bad state: read only`
  (the web and idb_sqflite return mutable copies). Copy before changing
  (`Map.of(value)`, or a deep copy for nested maps and lists).
* `DateTime` is not a key: an indexed `DateTime` field is indexed, but its
  keys come back as a sembast `Timestamp`, `index.getKey(date)` throws a
  `DataError` and a key range with `DateTime` bounds matches nothing. Index a
  millisecond `int` or an ISO 8601 string instead.
* An index request (`get`, `getKey`, `count`, a cursor) reads and sorts the
  whole index: a loop of index lookups is slow on large stores.
* The store name `_main` is reserved: the database meta (its version and the
  list of its stores) lives there. A store of that name lists the meta
  entries, a record keyed `version` or `stores` there makes the database
  impossible to open again, and its export cannot be imported.

## Web

* Errors are DOM exceptions, wrapped in a `DatabaseError`.
* The values are converted with a custom encoder (`DateTime` included, which
  Firefox does not store natively), to be the same as on the other platforms.
* Numbers are JavaScript numbers: an int beyond 2^53 loses precision
  (2^53 + 1 is read back as 2^53), and with dart2wasm an integral double is
  read back as an `int` (`1.0` gives `1`, so `as double` fails: read numbers
  as `num`).
* A `DateTime` value keeps its milliseconds only.

## Older browsers

Kept for reference, these browsers are no longer tested.

IE 11, Edge 12:

* no support for reading the `objectStore.autoIncrement` property
* `ObjectStore.count()` without argument throws a `DataError` exception
* the transaction is closed sooner than in Chrome or Firefox: calling a
  function that wraps an idb call can terminate it
* `IDBIndex.multiEntry` is not supported

Safari 9:

* no support for transactions on multiple stores (idb_shim simulates them
  with one transaction per store, without abort)
* very short transaction life cycle
