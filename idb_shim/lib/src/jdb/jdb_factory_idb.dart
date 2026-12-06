import 'dart:async';

import 'package:idb_shim/idb_shim.dart';
import 'package:idb_shim/idb_shim.dart' as idb;
import 'package:idb_shim/src/jdb/web_defs.dart';
import 'package:meta/meta.dart';
import 'jdb_constant.dart';
import 'jdb_database_idb.dart';
import 'jdb_import.dart';
import 'jdb_import.dart' as jdb;

var _debug = false; // devWarning(true); // false

/// Default [JdbFactoryIdb.writeBatchSize].
@experimental
const jdbIdbWriteBatchSizeDefault = 32;

/// In memory jdb.
class JdbFactoryIdb implements jdb.JdbFactory {
  /// Idb factory
  JdbFactoryIdb(this.idbFactory);
  var _lastId = 0;

  /// The idb factory used
  final IdbFactory idbFactory;

  /// Keep track of open databases.
  final databases = <String, List<JdbDatabaseIdb>>{};

  /// How many entries of a write the databases of this factory make their
  /// requests for at once, instead of awaiting each request in turn (at least
  /// 1, [jdbIdbWriteBatchSizeDefault] by default).
  ///
  /// In Chrome, a 5000-record write takes about half the time of one request
  /// at a time from 16 on, and no less beyond. The requests of a batch run on
  /// the thread without a frame between them: all 5000 at once stalled it
  /// longer than any batch size up to 1024. Read by each write: a change
  /// applies to the next one.
  @experimental
  int writeBatchSize = jdbIdbWriteBatchSizeDefault;

  @override
  Future<jdb.JdbDatabase> open(
    String path,
    DatabaseOpenOptions? options,
  ) async {
    var id = ++_lastId;
    if (_debug) {
      // ignore: avoid_print
      print('[idb-$id] opening $path');
    }
    var iDb = await idbFactory.open(
      path,
      version: 2,
      onUpgradeNeeded: (event) {
        if (_debug) {
          // ignore: avoid_print
          print(
            '[idb-$id] migrating ${event.oldVersion} -> ${event.newVersion}',
          );
        }
        var db = event.database;
        if (event.oldVersion < 2) {
          db.createObjectStore(idbInfoStore);
          var entryStore = db.createObjectStore(
            idbEntryStore,
            autoIncrement: true,
          );
          entryStore.createIndex(idbRecordIndex, [idbStoreKey, idbKeyKey]);
          entryStore.createIndex(
            idbDeletedIndex,
            idbDeletedKey,
            multiEntry: true,
          );
        }
      },
    );

    var db = JdbDatabaseIdb(this, iDb, id, path, options);

    /// Add to our list
    if (databases.isEmpty) {
      start();
    }
    var list = databases[path] ??= <JdbDatabaseIdb>[];
    list.add(db);

    return db;
  }

  @override
  Future<void> delete(String path) async {
    try {
      if (_debug) {
        // ignore: avoid_print
        print('[idb] deleting $path');
      }

      databases.remove(path);
      checkAllClosed();

      await idbFactory.deleteDatabase(path);
      notifyRevision(NotificationRevision(path, 0));
      if (_debug) {
        // ignore: avoid_print
        print('[idb] deleted $path');
      }
    } catch (e) {
      if (_debug) {
        // ignore: avoid_print
        print(e);
      }
    }
  }

  @override
  Future<bool> exists(String path) async {
    late idb.Database db;
    try {
      db = await idbFactory.open(path);
      var meta = await db
          .transaction(idbInfoStore, idbModeReadOnly)
          .objectStore(idbInfoStore)
          .getObject(jdb.metaKey);
      if (meta is Map && meta['sembast'] is int) {
        return true;
      }
    } catch (_) {
    } finally {
      try {
        db.close();
      } catch (_) {}
    }
    return false;
  }

  @override
  String toString() => 'JdbFactoryIdb($idbFactory)';

  /// Stop if all databases are closed
  void checkAllClosed() {
    if (databases.isEmpty) {
      stop();
    }
  }

  /// Start (listeners), one db is opened.
  void start() {}

  /// Stop (listeners), alls dbs closed.
  void stop() {}

  /// Notify other app (web only))
  void notifyRevision(NotificationRevision notificationRevision) {
    if (debugNotificationRevision) {
      // ignore: avoid_print
      print('notifyRevision $notificationRevision: not supported');
    }
  }
}

JdbFactoryIdb _jdbFactoryIdbMemory = JdbFactoryIdb(idbFactoryMemory);

/// Jdb Factory in memory
JdbFactoryIdb get jdbFactoryIdbMemory => _jdbFactoryIdbMemory;
