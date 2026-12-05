import 'dart:async';

import 'package:idb_shim/idb_shim.dart';
import 'package:idb_shim/idb_shim.dart' as idb;
import 'package:idb_shim/src/jdb/web_defs.dart';
import 'package:idb_shim/utils/idb_import_export.dart' as import_export;
import 'package:sembast/src/storage.dart'; // ignore: implementation_imports
import 'package:sembast/utils/key_utils.dart';
import 'package:synchronized/synchronized.dart';

import 'jdb_constant.dart';
import 'jdb_factory_idb.dart';
import 'jdb_import.dart' as jdb;

var _debug = false; // devWarning(true); // false

/// In memory database.
class JdbDatabaseIdb implements jdb.JdbDatabase {
  /// New in memory database.
  JdbDatabaseIdb(
    this._factory,
    this._idbDatabase,
    this._id,
    this._path,
    this._options,
  );
  final idb.Database _idbDatabase;
  final int _id;
  final String _path;
  final _revisionUpdateController = StreamController<int>();
  final jdb.DatabaseOpenOptions? _options;

  @override
  jdb.DatabaseOpenOptions get openOptions => _options!;

  // It has to be a sync codec
  jdb.JdbReadEntry _entryFromCursorSync(CursorWithValue cwv) {
    var entryEncoded = _encodedEntryFromCursor(cwv);
    return decodeReadEntrySync(entryEncoded);
  }

  jdb.JdbReadEntryEncoded _encodedEntryFromCursor(CursorWithValue cwv) {
    var map = cwv.value as Map;

    // Deleted is an int in jdb
    var deleted = map[idbDeletedKey] == 1;

    var key = map[idbKeyKey] as jdb.Key;
    var storeName = map[idbStoreKey] as String;
    var id = cwv.key as int;

    Object? valueEncoded;
    if (!deleted) {
      valueEncoded = map[idbValueKey] as Object;
    }
    var entry = jdb.JdbReadEntryEncoded(
      id,
      storeName,
      key,
      deleted,
      valueEncoded,
    );

    return entry;
  }

  final JdbFactoryIdb _factory;

  //final _entries = <JdbEntryIdb>[];
  String get _debugPrefix => '[idb-$_id]';

  @override
  Stream<jdb.JdbEntry> get entries => _entries();

  var _closed = false;

  @override
  void close() {
    if (!_closed) {
      // Clear from our list of open database

      var list = _factory.databases[_path];
      if (list != null) {
        list.remove(this);
        if (list.isEmpty) {
          _factory.databases.remove(_path);
        }
        _factory.checkAllClosed();
      }
      if (_debug) {
        // ignore: avoid_print
        print('$_debugPrefix closing');
      }
      _closed = true;
      _idbDatabase.close();
    }
  }

  @override
  Future<jdb.JdbInfoEntry> getInfoEntry(String id) async {
    var txn = _idbDatabase.transaction(idbInfoStore, idbModeReadOnly);
    return _txnGetInfoEntry(txn, id);
  }

  Future<jdb.JdbInfoEntry> _txnGetInfoEntry(
    idb.Transaction txn,
    String id,
  ) async {
    var info = await txn.objectStore(idbInfoStore).getObject(id);
    return jdb.JdbInfoEntry()
      ..id = id
      ..value = info;
  }

  @override
  Future setInfoEntry(jdb.JdbInfoEntry entry) async {
    var txn = _idbDatabase.transaction(idbInfoStore, idbModeReadWrite);
    await _txnSetInfoEntry(txn, entry);
    await txn.completed;
  }

  Future _txnSetInfoEntry(idb.Transaction txn, jdb.JdbInfoEntry entry) async {
    await txn.objectStore(idbInfoStore).put(entry.value as Object, entry.id);
  }

  @override
  Future addEntries(List<jdb.JdbWriteEntry> entries) async {
    final entriesEncoded = await encodeEntries(entries);

    var txn = _idbDatabase.transaction([
      idbEntryStore,
      idbInfoStore,
    ], idbModeReadWrite);
    // var lastEntryId =
    await _txnAddEntries(txn, entriesEncoded);
    await txn.completed;

    /*
    don't notify - this is mainly for testing
     */
  }

  Future _txnPutRevision(idb.Transaction txn, int revision) async {
    var infoStore = txn.objectStore(idbInfoStore);
    await infoStore.put(revision, idbRevisionKey);
  }

  Future _txnPutDeltaMinRevision(idb.Transaction txn, int revision) async {
    var infoStore = txn.objectStore(idbInfoStore);
    await infoStore.put(revision, jdbDeltaMinRevisionKey);
  }

  Future<int?> _txnGetRevision(idb.Transaction txn) async {
    var infoStore = txn.objectStore(idbInfoStore);
    return (await infoStore.getObject(idbRevisionKey)) as int?;
  }

  /// How many entries [_txnAddEntries] makes its requests for at once.
  ///
  /// The requests of a batch, and the answers to them, run on the thread
  /// without a frame between them: a 5 000-entry write made in one go held it
  /// for over half a second in Chrome, and a page stopped drawing meanwhile.
  /// At this size the same write dropped no more frames there than one made
  /// a request at a time, and took less than half as long.
  static const _entriesPerBatch = 32;

  // Return the last entryId
  //
  // The requests of a batch are made at once rather than each awaited in
  // turn: a transaction runs its requests in the order they are made, so the
  // entries land as they would one by one, without a round trip per request.
  // A batch reads the entries it replaces once the batch before it is
  // written, and holds no record twice, so a record written twice replaces
  // its own earlier entry as it would one by one.
  Future<int?> _txnAddEntries(
    idb.Transaction txn,
    Iterable<jdb.JdbWriteEntryEncoded> entries,
  ) async {
    var objectStore = txn.objectStore(idbEntryStore);
    var index = objectStore.index(idbRecordIndex);
    var list = entries.toList();
    int? lastEntryId;
    for (var start = 0; start < list.length;) {
      var batch = _batchFrom(list, start);
      lastEntryId = await _txnAddBatch(objectStore, index, batch);
      start += batch.length;
    }
    return lastEntryId;
  }

  /// At most [_entriesPerBatch] entries of [list] from [start] on, up to the
  /// first that writes a record the batch already holds.
  static List<jdb.JdbWriteEntryEncoded> _batchFrom(
    List<jdb.JdbWriteEntryEncoded> list,
    int start,
  ) {
    var records = <(String, Object)>{};
    var end = start;
    while (end < list.length &&
        end - start < _entriesPerBatch &&
        records.add((list[end].storeName, list[end].recordKey))) {
      end++;
    }
    return list.sublist(start, end);
  }

  // Return the batch's last entryId
  Future<int> _txnAddBatch(
    idb.ObjectStore objectStore,
    idb.Index index,
    List<jdb.JdbWriteEntryEncoded> batch,
  ) async {
    var idbKeys = await Future.wait([
      for (var entry in batch) index.getKey([entry.storeName, entry.recordKey]),
    ]);

    var requests = <Future<void>>[];
    late Future<int> lastAdded;
    for (var i = 0; i < batch.length; i++) {
      var jdbWriteEntry = batch[i];
      var store = jdbWriteEntry.storeName;
      var key = jdbWriteEntry.recordKey;

      var idbKey = idbKeys[i];
      if (idbKey != null) {
        if (_debug) {
          // ignore: avoid_print
          print('$_debugPrefix deleting entry $idbKey');
        }
        requests.add(objectStore.delete(idbKey));
      }

      /// Serialize value
      ///
      Object? value;
      if (!jdbWriteEntry.deleted) {
        value = jdbWriteEntry.valueEncoded;
      }
      var add = objectStore
          .add(<String, Object?>{
            idbStoreKey: store,
            idbKeyKey: key,
            idbValueKey: ?value,
            if (jdbWriteEntry.deleted) idbDeletedKey: 1,
          })
          .then((entryId) {
            var lastEntryId = entryId as int;
            // Save the revision in memory!
            jdbWriteEntry.revision = lastEntryId;
            if (_debug) {
              // ignore: avoid_print
              print('$_debugPrefix added entry $lastEntryId $jdbWriteEntry');
            }
            return lastEntryId;
          });
      requests.add(add);
      lastAdded = add;
    }
    await Future.wait(requests);
    return lastAdded;
  }

  /// Notify other clients of the new revision
  void notifyRevision(int revision) {
    _factory.notifyRevision(NotificationRevision(_path, revision));
  }

  @override
  String toString() => 'JdbDatabaseIdb($_id, $_path)';

  String _storeLastIdKey(String store) => jdbStoreLastIdKey(store);

  @override
  Future<List<int>> generateUniqueIntKeys(String store, int count) async {
    var keys = <int>[];
    var txn = _idbDatabase.transaction([
      idbEntryStore,
      idbInfoStore,
    ], idbModeReadOnly);
    var infoStore = txn.objectStore(idbInfoStore);
    var infoKey = _storeLastIdKey(store);
    var lastId = (await infoStore.getObject(infoKey) as int?) ?? 0;

    for (var i = 0; i < count; i++) {
      lastId++;
      keys.add(lastId);
    }
    await txn.completed;
    return keys;
  }

  @override
  Future<List<String>> generateUniqueStringKeys(String store, int count) async {
    return List.generate(count, (index) => generateStringKey()).toList();
  }

  Stream<jdb.JdbEntry> _entries({int? afterRevision}) {
    late StreamController<jdb.JdbEntry> ctlr;

    var hasAsyncCodec = this.hasAsyncCodec;
    // Only for async codec
    var asyncCodecLock = Lock();
    ctlr = StreamController<jdb.JdbEntry>(
      onListen: () async {
        var keyRange = afterRevision == null
            ? null
            : KeyRange.lowerBound(afterRevision, true);
        var asyncCodecFutures = <Future>[];
        await _idbDatabase
            .transaction(idbEntryStore, idbModeReadOnly)
            .objectStore(idbEntryStore)
            .openCursor(range: keyRange, autoAdvance: true)
            .listen((cwv) {
              if (hasAsyncCodec) {
                var entry = _encodedEntryFromCursor(cwv);
                asyncCodecFutures.add(
                  asyncCodecLock.synchronized(() async {
                    var decoded = await decodeReadEntryAsync(entry);
                    if (_debug) {
                      // ignore: avoid_print
                      print(
                        '$_debugPrefix reading async entry after revision $entry',
                      );
                    }
                    ctlr.add(decoded);
                  }),
                );
              } else {
                var entry = _entryFromCursorSync(cwv);
                if (_debug) {
                  // ignore: avoid_print
                  print('$_debugPrefix reading entry after revision $entry');
                }
                ctlr.add(entry);
              }
            })
            .asFuture<void>();
        if (hasAsyncCodec) {
          await Future.wait(asyncCodecFutures);
        }
        await ctlr.close();
      },
    );
    return ctlr.stream;
  }

  @override
  Stream<jdb.JdbEntry> entriesAfterRevision(int revision) =>
      _entries(afterRevision: revision);

  @override
  Future<int> getRevision() async {
    return (await getInfoEntry(idbRevisionKey)).value as int? ?? 0;
  }

  @override
  Stream<int> get revisionUpdate => _revisionUpdateController.stream;

  /// Will notify.
  void addRevision(int revision) {
    _revisionUpdateController.add(revision);
  }

  @override
  Future<jdb.StorageJdbWriteResult> writeIfRevision(
    jdb.StorageJdbWriteQuery query,
  ) async {
    // Encode before creating the transaction to handle async codec.
    var encodedList = await encodeEntries(query.entries);

    var expectedRevision = query.revision ?? 0;
    var txn = _idbDatabase.transaction([
      idbInfoStore,
      idbEntryStore,
    ], idbModeReadWrite);

    int? readRevision = (await _txnGetRevision(txn)) ?? 0;
    var success = (expectedRevision == readRevision);

    // Notify for the web
    int? shouldNotifyRevision;

    if (success) {
      if (query.entries.isNotEmpty) {
        readRevision = await _txnAddEntries(txn, encodedList);
        // Set revision info
        if (readRevision != null) {
          await _txnPutRevision(txn, readRevision);
          shouldNotifyRevision = readRevision;
        }
      }
      if (query.infoEntries.isNotEmpty) {
        for (var infoEntry in query.infoEntries) {
          await _txnSetInfoEntry(txn, infoEntry);
        }
      }
    }
    await txn.completed;
    if (shouldNotifyRevision != null) {
      notifyRevision(shouldNotifyRevision);
    }
    return jdb.StorageJdbWriteResult(
      revision: readRevision,
      query: query,
      success: success,
    );
  }

  @override
  Future<Map<String, Object?>> exportToMap() async {
    var txn = _idbDatabase.transaction([
      idbInfoStore,
      idbEntryStore,
    ], idbModeReadOnly);
    var map = <String, Object?>{};
    map['infos'] = await _txnStoreToDebugMap(txn, idbInfoStore);
    map['entries'] = await _txnStoreToDebugMap(txn, idbEntryStore);

    return map;
  }

  Future<List<Map<String, Object?>>> _txnStoreToDebugMap(
    idb.Transaction txn,
    String name,
  ) async {
    var list = <Map<String, Object?>>[];
    var store = txn.objectStore(name);
    await store.openCursor(autoAdvance: true).listen((cwv) {
      Object? value = cwv.value;

      if (value is Map) {
        Map? newMap;
        // hack to remove the store when testing
        if (value[idbStoreKey] == debugSembastMainStoreName) {
          // Sembast main store TODO do not hardcode
          newMap ??= Map.from(value);
          newMap.remove(idbStoreKey);
        }
        // Hack to change deleted from 1 to true
        if (value[idbDeletedKey] == 1) {
          newMap ??= Map.from(value);
          newMap.remove(idbValueKey);
          newMap[idbDeletedKey] = true;
        }
        value = newMap ?? value;
      }
      list.add(<String, Object?>{'id': cwv.key, 'value': value});
    }).asFuture<void>();
    return list;
  }

  @override
  Future compact() async {
    var txn = _idbDatabase.transaction([
      idbInfoStore,
      idbEntryStore,
    ], idbModeReadWrite);
    var deltaMinRevision = await _txnGetDeltaMinRevision(txn);
    var currentRevision = await _txnGetRevision(txn) ?? 0;
    var newDeltaMinRevision = deltaMinRevision;
    var deleteIndex = txn.objectStore(idbEntryStore).index(idbDeletedIndex);
    await deleteIndex.openCursor(autoAdvance: true).listen((cwv) {
      assert(cwv.key is int);
      var revision = cwv.primaryKey as int;
      if (revision > newDeltaMinRevision && revision <= currentRevision) {
        newDeltaMinRevision = revision;
        cwv.delete();
      }
    }).asFuture<void>();
    // devPrint('compact $newDeltaMinRevision vs $deltaMinRevision, $currentRevision');
    if (newDeltaMinRevision > deltaMinRevision) {
      await _txnPutDeltaMinRevision(txn, newDeltaMinRevision);
    }
    await txn.completed;
  }

  @override
  Future<int> getDeltaMinRevision() async {
    return (await getInfoEntry(jdbDeltaMinRevisionKey)).value as int? ?? 0;
  }

  Future<int> _txnGetDeltaMinRevision(idb.Transaction txn) async {
    return (await txn
                .objectStore(idbInfoStore)
                .getObject(jdbDeltaMinRevisionKey))
            as int? ??
        0;
  }

  @override
  Future clearAll() async {
    var txn = _idbDatabase.transaction([
      idbInfoStore,
      idbEntryStore,
    ], idbModeReadWrite);
    await txn.objectStore(idbInfoStore).clear();
    await txn.objectStore(idbEntryStore).clear();
    await txn.completed;
  }

  /// Export the database using sdb format
  Future<Map> sdbExportDatabase() async =>
      import_export.idbExportDatabase(_idbDatabase);
}
