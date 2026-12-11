# SDB - Iterate

The `iterate` method walks the records of a store or an index one at a time, in key order, and
calls `onRow` for each of them.

The row handed to `onRow` (`SdbCursorRow`, `SdbIndexCursorRow`) only has one method,
`update(value)`, which **replaces the whole value** of the record at the cursor position. It
gives neither the key nor the value of the record. `iterate` is meant for:

* counting or stopping after a number of rows,
* overwriting every record of a range with a value you build without reading the old one (a
  reset, a migration that does not depend on the old value).

To read the records, use `findRecords` (one list) or `streamRecords` (one at a time). To change
records depending on their current value, read them and write them back with `put` in one
read-write transaction (see [Updating records from their value](#updating-records-from-their-value)).

## Store iterate

```dart
var count = 0;
await bookStore.iterate(db, onRow: (row) {
  count++;
  return true; // return false to stop early
});
```

The `onRow` callback receives an `SdbCursorRow` and must return `true` to continue or `false` to
stop iteration. The callback may be `async`, but it must only await sdb calls (see
[Key points](#key-points)).

### Stopping early

```dart
var count = 0;
await bookStore.iterate(db, onRow: (row) async {
  count++;
  return count < 10; // stop after 10 rows
});
```

### Overwriting records in place

To overwrite records during iteration, pass `mode: SdbTransactionMode.readWrite` and call
`row.update()` with the **complete** new value: the fields you do not pass are removed from the
record.

```dart
await bookStore.iterate(
  db,
  mode: SdbTransactionMode.readWrite,
  onRow: (row) async {
    // The whole value is replaced: the record now only holds these fields.
    await row.update({'title': 'Untitled', 'status': 'archived'});
    return true;
  },
);
```

### Using options

Use `SdbFindOptions` to limit, offset, filter, or set boundaries on the iteration. The options
type parameter matches the store's key type.

```dart
// Iterate only the first 10 records
await bookStore.iterate(
  db,
  options: SdbFindOptions(limit: 10),
  onRow: (row) {
    // ...
    return true;
  },
);

// Iterate records with keys between 100 and 200 (exclusive upper bound)
await bookStore.iterate(
  db,
  options: SdbFindOptions(
    boundaries: SdbBoundaries(SdbLowerBoundary(100), SdbUpperBoundary(200)),
  ),
  onRow: (row) {
    // ...
    return true;
  },
);
```

### Iterating inside an existing transaction

You can pass a transaction instead of the database. The transaction mode must be compatible (i.e.
`readWrite` if you intend to call `row.update()`).

```dart
await db.inStoreTransaction(bookStore, SdbTransactionMode.readWrite, (txn) async {
  await bookStore.iterate(txn, onRow: (row) async {
    await row.update({'title': 'Untitled', 'migrated': true});
    return true;
  });
});
```

## Index iterate

Index `iterate` works the same way but uses `SdbIndexCursorRow`, which carries the index key type
information. The boundaries of the `options` apply to the index key, so type them with the index
key type (`SdbFindOptions<String>` below); options typed with the store key type are still
accepted.

```dart
var bookStore = SdbStoreRef<int, SdbModel>('books');
var authorIndex = bookStore.index<String>('author');

await authorIndex.iterate(db, onRow: (row) {
  // ...
  return true;
});
```

### Updating via an index cursor

`row.update()` replaces the whole value here too. Keep the indexed field in the new value: a
value without it (or with another key) leaves the index being walked, and on idb_sqflite an
update that moves rows out of the walked range can make the iteration skip rows past the first
200.

```dart
await authorIndex.iterate(
  db,
  mode: SdbTransactionMode.readWrite,
  onRow: (row) async {
    // Keeps the indexed 'author' field, so the row stays in the index.
    await row.update({'author': 'Unknown', 'verified': true});
    return true;
  },
);
```

### Index boundaries

```dart
// Authors from 'A' (included) to 'M' (excluded)
await authorIndex.iterate(
  db,
  options: SdbFindOptions<String>(
    boundaries: SdbBoundaries(SdbLowerBoundary('A'), SdbUpperBoundary('M')),
  ),
  onRow: (row) {
    // ...
    return true;
  },
);
```

### Limiting index iteration

```dart
// Iterate only the first 5 records as ordered by the index
await authorIndex.iterate(
  db,
  options: SdbFindOptions(limit: 5),
  onRow: (row) {
    // ...
    return true;
  },
);
```

## Updating records from their value

`iterate` cannot read the record, so a change that depends on the current value (flag one field,
keep the others) reads the records first, then writes them back, in one read-write transaction:

```dart
await db.inStoreTransaction(bookStore, SdbTransactionMode.readWrite, (txn) async {
  var records = await bookStore.findRecords(
    txn,
    options: SdbFindOptions(
      boundaries: SdbBoundaries(SdbLowerBoundary(100), SdbUpperBoundary(200)),
    ),
  );
  for (var record in records) {
    await bookStore.record(record.key).put(txn, {...record.value, 'verified': true});
  }
});
```

## Key points

- Return `true` to continue, `false` to stop early. If `onRow` throws, the iteration stops and
  `iterate` completes with that error.
- `row.update()` replaces the whole value; it encodes it like `put` (timestamps, blobs) and the
  change listeners (`onSnapshot`, `onSnapshots`...) are notified.
- The default transaction mode is `readOnly`. Use `mode: SdbTransactionMode.readWrite` when
  calling `row.update()`.
- **Do not await anything but sdb calls** inside the callback (no `Future.delayed`, network or
  UI): the transaction ends meanwhile, and on the web, memory and io backends `iterate` then never
  completes.
- For reads, prefer `findRecords` (everything in one list) or `streamRecords` (one record at a
  time).
- On idb_sqflite an index `iterate` (and `streamRecords`) reads its rows by pages of 200 at a
  growing offset: on a large index (tens of thousands of rows) it is much slower than
  `findRecords`.
