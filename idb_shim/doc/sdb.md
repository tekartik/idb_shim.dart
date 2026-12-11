# SDB - Simple Database

SDB (Simple DB) is a lightweight database abstraction layer for Dart that provides a unified API over IndexedDB (for web) and SQLite (for mobile and desktop). It is designed to be a simple, efficient, and cross-platform solution for data persistence.

The API is inspired by `sembast` but with a stronger emphasis on schema definition and type safety. Key features include:

- **Schema-First:** You must define your database schema, including stores and indexes, before using it. This ensures data consistency and helps prevent common errors.
- **Type-Safe:** The API is designed to be type-safe, allowing you to specify the key and value types for your stores.
- **Cross-Platform:** SDB works seamlessly on the web, mobile (iOS, Android), and desktop (Windows, Linux, macOS).
- **Efficient Queries:** Supports efficient queries using key ranges (boundaries) and indexes. In-memory filtering is also available for more complex queries.
- **Pay-as-you-go:** Data is not preloaded into memory, making it efficient for large datasets.

This document provides a comprehensive guide to using SDB in your Dart and Flutter applications.

* [notepad_sdb](https://github.com/alextekartik/flutter_app_example/tree/master/notepad_sdb): Simple flutter notepad
  working on all platforms (web/mobile/desktop)
  ([online demo](https://notepad_sdb.surge.sh))
* [demo_sdb](https://github.com/alextekartik/flutter_app_example/tree/master/demo_sdb): Simplest counter persistent app
  working on all platforms (web/mobile/desktop)
  ([online demo](https://demo_sdb.surge.sh))
* [DartPad counter](https://dartpad.dev/?id=2290b7c07983f9122c32ecf93391efba): Persistent counter
  using `onSnapshot`, editable and runnable in the browser, nothing to install
  ([gist](https://gist.github.com/alextekartik/2290b7c07983f9122c32ecf93391efba))

## Installation

To get started with SDB, add the `idb_shim` package to your `pubspec.yaml` file:

```yaml
dependencies:
  idb_shim:
```

For mobile and desktop applications, it is highly recommended to use the `idb_sqflite` implementation, which provides a more robust and performant solution using SQLite. To use it, add the `idb_sqflite` package to your `pubspec.yaml`:

```yaml
dependencies:
  idb_sqflite:
```

## Core Concepts

Before diving into the code, let's understand the core concepts of SDB.

### Factory

The `SdbFactory` is the entry point for creating and managing databases. Different factories are provided for different platforms:

- `sdbFactoryWeb`: For web applications, using IndexedDB.
- `sdbFactoryIo`: For mobile and desktop applications, using a simple file-based storage (not recommended for production).
- `sdbFactorySqflite`: For mobile and desktop applications, using SQLite (recommended).

### Database

An `SdbDatabase` represents a single database, which is a collection of stores. Each database has a name and a version.

### Store

A store is a container for your data, similar to a table in a relational database. Each store has a name and holds records, which are key-value pairs. An `SdbStoreRef<K, V>` refers to a store by its name and types its keys and values.

### Record

A record is a single entry in a store. It consists of a unique key and a value. The key is used to identify the record, and the value holds the actual data. An `SdbRecordRef` refers to a record by its key (`store.record(key)`), an `SdbRecordSnapshot` is a record read (`key` and `value`).

### Schema

The `SdbDatabaseSchema` defines the structure of your database, including the stores and their indexes. The schema is used to create and migrate the database.

## Usage

Now that you understand the core concepts, let's see how to use SDB in practice.

### Choosing a Factory

The first step is to choose the appropriate factory for your platform. Here's how you can do it:

```dart
import 'package:idb_shim/sdb.dart';
import 'package:idb_sqflite/sdb_sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'dart:io' show Platform;

late SdbFactory factory;

if (kSdbDartIsWeb) {
  // Use IndexedDB on the web
  factory = sdbFactoryWeb;
} else {
  // Use sqflite on mobile and desktop
  if (Platform.isWindows || Platform.isLinux) {
    // Use sqflite_common_ffi on Windows and Linux
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
  factory = sdbFactorySqflite;
}
```

### Defining the Schema

Next, you need to define the schema for your database. This involves creating store references and defining their properties.

A good practice is to use an `int` as the key and `SdbModel` (a type alias for `Map<String, Object?>`) as the value.

```dart
// Define a store for books with an integer key and a map value.
var bookStore = SdbStoreRef<int, SdbModel>('books');
```

### Opening a Database

To open a database, you need to provide a name and, in `SdbOpenDatabaseOptions`, a version and an `onVersionChange` callback to create or migrate the schema.

```dart
// Open the database
var db = await factory.openDatabase(
  'my_database.db',
  options: SdbOpenDatabaseOptions(
    version: 1,
    onVersionChange: (event) {
      var db = event.db;
      if (event.oldVersion < 1) {
        // Create the 'books' store if it doesn't exist.
        db.createStore(bookStore);
      }
    },
  ),
);

// ... use the database ...

// Close the database when you're done.
await db.close();
```

Alternatively, you can provide an `SdbDatabaseSchema` object, which will handle the schema creation and migration for you automatically.

```dart
class MyAppDatabase {
  final schoolStore = SdbStoreRef<String, SdbModel>('schools');
  final studentStore = SdbStoreRef<int, SdbModel>('students');

  late final studentSchoolIndex = studentStore.index<String>('school_id');

  late final schema = SdbDatabaseSchema(
    stores: [
      schoolStore.schema(),
      studentStore.schema(
        autoIncrement: true,
        indexes: [studentSchoolIndex.schema(keyPath: 'schoolId')],
      ),
    ],
  );

  Future<SdbDatabase> open(SdbFactory factory, String dbName) async {
    return factory.openDatabase(
      dbName,
      options: SdbOpenDatabaseOptions(
        version: 1,
        schema: schema,
      ),
    );
  }
}
```

### Other tabs: version change and blocked

On the web, an open at a higher version waits until every other connection
to the database is closed: another tab, window or frame of the same origin,
often an older version of the app. The browser asks them first (the
IndexedDB `versionchange` event); while one keeps the database open, the
open is blocked, with no timeout and no error.

sdb handles both sides on its own, with `SdbOpenDatabaseOptions`:

* `versionChangeAction` (`SdbVersionChangeAction`): what an open database
  does when another connection opens it at a higher version or deletes it.
  `close` by default: it closes inside the browser event, so the other open
  is not blocked, and `SdbDatabase.isClosed` tells it is unusable. The other
  choices: `none` (stay open, the other waits), `closeAndReload` and
  `closeAlertAndReload` (the page reloads on the new version, after an
  alert for the latter).
* `onVersionChangeRequest`: called first, with the current and the
  requested version (`null` on a delete), to save what must be or tell the
  user your own way. Synchronous: do not await anything to delay the close.
* `blockedAction` (`SdbBlockedAction`): what the open does while blocked by
  a connection that does not close (a tab of an older version of the app,
  which does not have this code yet). `alert` by default, a blocking alert
  asking to close the other tabs (`sdbBlockedMessage`); `none` to say it
  your own way.
* `onBlocked`: called first, with the database name and the requested
  version.

The open completes once the other connection closes, whatever the action.

```dart
var db = await sdbFactoryWeb.openDatabase(
  'my_app.db',
  options: SdbOpenDatabaseOptions(
    version: 2,
    schema: schema,
    // This tab, when a newer version of the app opens the database in
    // another tab: tell the user and reload on the new version.
    versionChangeAction: SdbVersionChangeAction.closeAlertAndReload,
    // While an older tab blocks this open: a banner instead of the alert.
    blockedAction: SdbBlockedAction.none,
    onBlocked: (event) => showCloseOtherTabsBanner(),
  ),
);
```

`deleteDatabase` (and what deletes first: `openDatabaseOnDowngradeDelete`,
an import into an existing database) waits the same way while another
connection keeps the database open (a tab with `versionChangeAction: none`,
or a tab of an older version of the app), with no `onBlocked` and no alert:
it completes once that connection closes.

Blocking is a browser matter: the io and memory (sembast) databases have no
other connection and never see these events. The example
[sdb_version_change_exp](https://github.com/tekartik/idb_shim.dart/tree/master/example/sdb_version_change_exp)
runs one app twice, in two frames, to try each option.

### Adding and Reading Data

Once the database is open, you can add, read, update, and delete data.

#### Adding a Record

To add a new record to a store, use the `add` method.

```dart
// Add a new book and get its auto-generated key.
var key = await bookStore.add(db, {'title': 'The Hitchhiker\'s Guide to the Galaxy'});
```

#### Reading a Record

To read a record, create a `SdbRecordRef` and use the `get` method.

```dart
var recordRef = bookStore.record(key);
var snapshot = await recordRef.get(db);

print(snapshot?.key);   // The record's key
print(snapshot?.value); // The record's data: {'title': 'The Hitchhiker\'s Guide to the Galaxy'}
```

### Tracking record changes.

You can track changes on a single record. The stream sees the writes made through this database object and, on the web, those of the other tabs; not those of another connection to the same database opened in the same page or isolate.

```dart
var recordRef = bookStore.record(key);
var subscription = recordRef.onSnapshot(db).listen((snapshot) {
   print(snapshot?.key);   // The record's key
   print(snapshot?.value); // The record's data: {'title': 'The Hitchhiker\'s Guide to the Galaxy'}
});
...
subscription.cancel();
```

You can also track change on a store (same scope as above: this database object and, on the web, the other tabs)

```dart
var subscription = bookStore.onSnapshots(db).listen((snapshots) {
  for (var snapshot in snapshots) {
    print(snapshot.key);   // The record's key
    print(snapshot.value); // The record's data
  }
});
```

Similarly, you can track changes on an index record or query.

### Using Transactions

All database operations in SDB are performed within a transaction. This ensures data consistency and atomicity.

```dart
await db.inStoreTransaction(bookStore, SdbTransactionMode.readWrite, (txn) async {
  await bookStore.add(txn, {'title': 'The Restaurant at the End of the Universe'});
  await bookStore.add(txn, {'title': 'Life, the Universe and Everything'});
});
```

**Important considerations for transactions:**

- **Keep them short:** Transactions should be as short-lived as possible to avoid blocking other operations.
- **Avoid non-database async operations:** Do not perform any async operations inside a transaction that are not related  
  to the database (e.g., network requests) as the inner transaction may be completed before.
- **Let exceptions propagate:** Do not catch exceptions within a transaction. A failed request (a missing key, a
  unique index violation...) aborts the transaction and rolls back its changes, and its error is rethrown. An exception
  thrown by your own code in the callback is rethrown too, but it does not abort the transaction: the writes done
  before it are committed. Check the data before writing rather than throwing in the middle.
- **Avoid exceptions**: Instead of relying for unique constraint, read the db first.

### Working with Indexes

Indexes are essential for efficient querying of your data. You can create indexes on one or more fields in a store.

#### Creating an Index


**Prefer defining indexes in the `SdbDatabaseSchema`** for better maintainability and automatic migration. However, you can also create indexes manually during the `onVersionChange` callback if needed.

Indexes must be created during the `onVersionChange` callback or by defining them in the `SdbDatabaseSchema`.

```dart
var bookStore = SdbStoreRef<int, SdbModel>('books');
var serialIndex = bookStore.index<String>('serial');

// ... in onVersionChange ...
if (event.oldVersion < 2) {
  var store = db.objectStore(bookStore);
  store.createIndex(serialIndex, 'serial_number');
}
```

#### Querying with Indexes

You can use indexes to find records based on specific field values.

```dart
// Find a book by its serial number.
var book = await serialIndex.record('SN12345').get(db);
print(book?.value['title']);
```

You can also perform range queries using boundaries.

```dart
// Find all books with serial numbers between SN10000 and SN20000.
var books = await serialIndex.findRecords(db,
    boundaries: SdbBoundaries.values('SN10000', 'SN20000'));
```

### Generic Filters

SDB also provides generic filters, similar to `sembast`, for more complex queries. However, these filters are less 
efficient than using indexes because they require loading records into memory to perform the filtering.

It's always recommended to use indexes and boundaries for querying whenever possible.

```dart
// Find all books with the title 'Hamlet'.
var filteredBooks = await serialIndex.findRecords(
  db,
  filter: SdbFilter.equals('title', 'Hamlet'),
);
```

### Iterating over records

For cursor-based iteration — useful for large datasets or in-place updates — see [sdb_iterate.md](sdb_iterate.md).

### Joining two stores

To walk the records of a store together with the records they reference in another store — the equivalent of an sql `LEFT JOIN` — see [sdb_join.md](sdb_join.md).

### Supported types

- All idb types:
  - `int`
  - `String`
  - `Uint8List`
  - `DateTime`
  - `bool`
  - `num`
  - `double`
  - `List`
  - `Map`
- Added built-in types:
  - `SdbBlob`
  - `SdbTimestamp`
  - `SdbModel` (map)

For compatibility, only fields with type `int`, `String` or `SdbTimestamp` can be indexed
(`store.index<int>`, `index<String>`, `index<SdbTimestamp>`).

To index a date, store an `SdbTimestamp` (`SdbTimestamp.fromDateTime(dateTime)`) and declare an
`index<SdbTimestamp>`: a `DateTime` value is stored as a native date, an `SdbTimestamp` index
does not see it (the record is missing from the index, without an error), and `index<DateTime>`
is refused.

#### Limitations

- An indexed field must hold a single value (or nothing), not a list: on the web and the memory
  / io backends a record whose indexed field holds a list makes `findRecords`,
  `findRecordKeys`, `streamRecords` and `onSnapshots` of that index throw an `ArgumentError`
  once their range reaches it (`count` and `iterate` work); idb_sqflite refuses the write.
- The store name `_main` is reserved: the memory and io backends keep the database meta there
  (a record keyed `version` or `stores` in a user store `_main` makes the database impossible to
  open again), and on every backend an export holding a user store `_main` cannot be imported.