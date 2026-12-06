library;

import 'package:idb_shim/utils/idb_cursor_utils.dart';

import 'idb_test_common.dart';

// so that this can be run directly
void main() {
  defineTests(idbMemoryContext);
}

void defineTests(TestContext ctx) {
  final idbFactory = ctx.factory;

  // new
  late String dbName;
  // prepare for test
  Future<String> setupDeleteDb() async {
    dbName = ctx.dbName;
    await idbFactory.deleteDatabase(dbName);
    return dbName;
  }

  group('delete', () {
    test('delete database', () async {
      await setupDeleteDb();
      return idbFactory.deleteDatabase(dbName);
    });
  });

  group('open', () {
    test('no param', () async {
      await setupDeleteDb();
      return idbFactory.open(dbName).then((Database database) {
        expect(database.version, 1);
        database.close();
      });
    });

    test('close then re-open', () async {
      await setupDeleteDb();
      return idbFactory.open(dbName).then((Database database) {
        database.close();
        return idbFactory.open(dbName).then((Database database) {
          database.close();
        });
      });
    });

    /*
    test('no name', () {
      return idbFactory.open(null).then((Database database) {
        fail('should fail');
      }, onError: (e) {});
    }, testOn: '!js');

    test('no name', () {
      return idbFactory.open(null).then((Database database) {
        database.close();
      });
    }, testOn: 'js');
    */

    test('onUpgradeNeeded no version', () async {
      await setupDeleteDb();
      var onVersionChangeCalled = false;

      void onUpgradeNeeded(VersionChangeEvent e) {
        onVersionChangeCalled = true;
      }

      var db = await idbFactory.open(dbName, onUpgradeNeeded: onUpgradeNeeded);
      try {
        expect(db.version, 1);
        expect(onVersionChangeCalled, isTrue);
      } finally {
        db.close();
      }
      onVersionChangeCalled = false;
      db = await idbFactory.open(dbName, onUpgradeNeeded: onUpgradeNeeded);
      try {
        expect(db.version, 1);
        expect(onVersionChangeCalled, isFalse);
      } finally {
        db.close();
      }
    });

    test('no onUpgradeNeeded version', () async {
      await setupDeleteDb();

      var db = await idbFactory.open(dbName, version: 2);
      try {
        expect(db.version, 2);
      } finally {
        db.close();
      }
      db = await idbFactory.open(dbName, version: 3);
      try {
        expect(db.version, 3);
      } finally {
        db.close();
      }
    });

    test('onUpgradeNeeded version and no version', () async {
      await setupDeleteDb();
      var onVersionChangeCalled = false;

      void onUpgradeNeeded(VersionChangeEvent e) {
        onVersionChangeCalled = true;
      }

      var db = await idbFactory.open(dbName, version: 3);
      try {
        expect(db.version, 3);
      } finally {
        db.close();
      }
      onVersionChangeCalled = false;
      db = await idbFactory.open(dbName, onUpgradeNeeded: onUpgradeNeeded);
      try {
        expect(db.version, 3);
        expect(onVersionChangeCalled, isFalse);
      } finally {
        db.close();
      }

      db = await idbFactory.open(dbName, version: 4);
      try {
        expect(db.version, 4);
      } finally {
        db.close();
      }
    });

    test('throw in onUpgradeNeeded', () async {
      await setupDeleteDb();

      try {
        await idbFactory.open(
          dbName,
          onUpgradeNeeded: (_) {
            throw StateError('My error');
          },
          version: 1,
        );
        fail('should fail');
      } on StateError catch (e) {
        expect(e.message, 'My error');
      }
    });

    test('throw late in onUpgradeNeeded', () async {
      await setupDeleteDb();

      try {
        await idbFactory.open(
          dbName,
          onUpgradeNeeded: (_) {
            throw StateError('My error');
          },
          version: 1,
        );
        fail('should fail');
      } on StateError catch (e) {
        expect(e.message, 'My error');
      }
    });

    test('open with version 0', () async {
      await setupDeleteDb();
      var initCalled = false;
      void onUpgradeNeeded(VersionChangeEvent e) {
        // should be called
        initCalled = true;
      }

      try {
        await idbFactory.open(
          dbName,
          version: 0,
          onUpgradeNeeded: onUpgradeNeeded,
        );
        fail('should not open');
      } catch (e) {
        // error Error: Failed to execute 'open' on 'IDBFactory': The version provided must not be 0.
        // cannot check type here, but it must not be the failure above.
        expect(e, isNot(isA<TestFailure>()));
        expect(initCalled, isFalse);
      }
    });

    test('default then version 1', () async {
      await setupDeleteDb();
      var database = await idbFactory.open(dbName);
      expect(database.version, 1);
      database.close();

      // devPrint('#1');
      // not working in memory since not persistent
      if (!ctx.isInMemory) {
        // devPrint('#2');
        var initCalled = false;
        void onUpgradeNeeded(VersionChangeEvent e) {
          // should not be called
          // devPrint('previous ${e.oldVersion} new ${e.newVersion}');
          initCalled = true;
        }

        database = await idbFactory.open(
          dbName,
          version: 1,
          onUpgradeNeeded: onUpgradeNeeded,
        );
        expect(initCalled, false);
        database.close();
      }
    });

    test('version 1', () async {
      await setupDeleteDb();
      var initCalled = false;

      void onUpgradeNeeded(VersionChangeEvent e) {
        // should be called
        var onUpgradeOldVersion = e.oldVersion;
        var onUpgradeNewVersion = e.newVersion;
        expect(onUpgradeOldVersion, 0);
        expect(onUpgradeNewVersion, 1);
        initCalled = true;
      }

      var database = await idbFactory.open(
        dbName,
        version: 1,
        onUpgradeNeeded: onUpgradeNeeded,
      );

      expect(initCalled, true);
      database.close();
    });

    test('version 1 then 2', () async {
      await setupDeleteDb();
      var initCalled = false;
      late int onUpgradeOldVersion;
      late int onUpgradeNewVersion;
      void onUpgradeNeeded(VersionChangeEvent e) {
        onUpgradeOldVersion = e.oldVersion;
        onUpgradeNewVersion = e.newVersion;
        initCalled = true;
      }

      var database = await idbFactory.open(
        dbName,
        version: 1,
        onUpgradeNeeded: onUpgradeNeeded,
      );
      expect(onUpgradeOldVersion, 0);
      expect(onUpgradeNewVersion, 1);
      expect(initCalled, true);
      expect(database.version, 1);
      database.close();

      // not working in memory since not persistent
      if (!ctx.isInMemory) {
        var upgradeCalled = false;
        void onUpgradeNeeded(VersionChangeEvent e) {
          // should be called
          onUpgradeOldVersion = e.oldVersion;
          onUpgradeNewVersion = e.newVersion;
          upgradeCalled = true;
        }

        database = await idbFactory.open(
          dbName,
          version: 2,
          onUpgradeNeeded: onUpgradeNeeded,
        );

        expect(upgradeCalled, true);
        expect(database.version, 2);
        expect(onUpgradeOldVersion, 1);
        expect(onUpgradeNewVersion, 2);
        database.close();

        database = await idbFactory.open(dbName);
        expect(database.version, 2);
        database.close();
      }
    });

    test('no version while open at version 2', () async {
      await setupDeleteDb();
      var database = await idbFactory.open(
        dbName,
        version: 2,
        onUpgradeNeeded: (e) {
          e.database.createObjectStore(testStoreName);
        },
      );
      var txn = database.transaction(testStoreName, idbModeReadWrite);
      await txn.objectStore(testStoreName).put('value', 'key');
      await txn.completed;

      // Opened again without a version: at its current version, as IndexedDB
      // does (idb_sqflite opened it at version 1 when already open in the
      // process, a read then failed with 'database upgraded from 1 to 2').
      var other = await idbFactory.open(dbName);
      try {
        expect(other.version, 2);
        txn = other.transaction(testStoreName, idbModeReadOnly);
        expect(await txn.objectStore(testStoreName).getObject('key'), 'value');
        await txn.completed;
      } finally {
        other.close();
        database.close();
      }
    });

    test('version 2 then downgrade', () async {
      await setupDeleteDb();
      var initCalled = false;
      void onUpgradeNeeded(VersionChangeEvent e) {
        // should not be called
        initCalled = true;
      }

      var database = await idbFactory.open(
        dbName,
        version: 2,
        onUpgradeNeeded: onUpgradeNeeded,
      );

      expect(initCalled, true);
      database.close();

      // not working in memory since not persistent
      if (!ctx.isInMemory) {
        var downgradeCalled = false;
        void onUpgradeNeeded(VersionChangeEvent e) {
          // should not be be called
          downgradeCalled = true;
        }

        try {
          await idbFactory.open(
            dbName,
            version: 1,
            onUpgradeNeeded: onUpgradeNeeded,
          );
          fail('should fail');
        } catch (e) {
          // print('error ${e.runtimeType}');
          // print('error $e');
          expect(e, isNot(const TypeMatcher<TestFailure>()));
        }
        expect(downgradeCalled, false);
      }
    });

    test('openOnDowngradeDelete downgrade', () async {
      await setupDeleteDb();

      var db = await idbFactory.open(
        dbName,
        version: 2,
        onUpgradeNeeded: (VersionChangeEvent e) async {
          var db = e.database;
          var store = db.createObjectStore('store');
          await store.put('value2', 'key2');
        },
      );
      Future<List<(Object, Object)>> getRows() async {
        var store = db
            .transaction('store', idbModeReadOnly)
            .objectStore('store');

        var cursor = store.openCursor(direction: idbDirectionNext);
        return (await cursor.toRowList()).map((e) => (e.key, e.value)).toList();
      }

      expect(await getRows(), [('key2', 'value2')]);
      db.close();
      if (!ctx.isInMemory) {
        db = await idbFactory.openOnDowngradeDelete(
          dbName,
          version: 1,
          onUpgradeNeeded: (VersionChangeEvent e) async {
            var db = e.database;
            var store = db.createObjectStore('store');
            await store.put('value1', 'key1');
          },
        );
        expect(await getRows(), [('key1', 'value1')]);
        db.close();
      }
    });

    test('abort', () async {
      var initCalled = false;
      await setupDeleteDb();
      try {
        await idbFactory.open(
          dbName,
          version: 2,
          onUpgradeNeeded: (event) {
            initCalled = true;
            event.transaction.abort();
          },
        );
        fail('should fail');
      } catch (e) {
        expect(e, isNot(const TypeMatcher<TestFailure>()));
      }
      expect(initCalled, true);
      initCalled = false;

      late int initialOldVersion, initialNewVersion;
      var db = await idbFactory.open(
        dbName,
        version: 3,
        onUpgradeNeeded: (event) {
          initialOldVersion = event.oldVersion;
          initialNewVersion = event.newVersion;

          initCalled = true;
        },
      );
      expect(initialOldVersion, 0);
      expect(initialNewVersion, 3);
      expect(initCalled, true);
      db.close();
    });

    test('put_read_in_open_transaction', () async {
      await setupDeleteDb();
      late Object putKey;
      late Object? putValue;
      var db = await idbFactory.open(
        dbName,
        version: 1,
        onUpgradeNeeded: (event) async {
          var store = event.database.createObjectStore('note');
          putKey = await store.put('my_value', 'my_key');
          putValue = await store.getObject('my_key');
        },
      );
      expect(putKey, 'my_key');
      expect(putValue, 'my_value');
      try {
        var txn = db.transaction('note', idbModeReadOnly);
        var store = txn.objectStore('note');
        expect(await store.getObject('my_key'), 'my_value');
        await txn.completed;
      } finally {
        db.close();
      }
      db = await idbFactory.open(
        dbName,
        version: 2,
        onUpgradeNeeded: (event) async {
          var store = event.transaction.objectStore('note');
          putValue = await store.getObject(putKey);
          await store.put('value2', 'key2');
          store = event.database.createObjectStore('note2');
          await store.put('value3', 'key3');
        },
      );
      expect(putValue, 'my_value');
      try {
        var txn = db.transaction(['note'], idbModeReadOnly);
        var store = txn.objectStore('note');
        expect(await store.getObject('my_key'), 'my_value');
        expect(await store.getObject('key2'), 'value2');
        await txn.completed;

        txn = db.transaction(['note', 'note2'], idbModeReadOnly);
        store = txn.objectStore('note');
        expect(await store.getObject('my_key'), 'my_value');
        expect(await store.getObject('key2'), 'value2');
        store = txn.objectStore('note2');
        expect(await store.getObject('key3'), 'value3');
        await txn.completed;
      } finally {
        db.close();
      }
    });

    test('clear_object_store_in_open_transaction', () async {
      await setupDeleteDb();
      var db = await idbFactory.open(
        dbName,
        version: 1,
        onUpgradeNeeded: (event) async {
          var store = event.database.createObjectStore(testStoreName);
          await store.put(testValue, testKey);
        },
      );

      var txn = db.transaction(testStoreName, idbModeReadOnly);
      var store = txn.objectStore(testStoreName);
      expect(await store.getObject(testKey), testValue);
      db.close();
      db = await idbFactory.open(
        dbName,
        version: 2,
        onUpgradeNeeded: (event) async {
          var store = event.transaction.objectStore(testStoreName);
          await store.clear();
        },
      );
      txn = db.transaction(testStoreName, idbModeReadOnly);
      store = txn.objectStore(testStoreName);
      expect(await store.getObject(testKey), isNull);
    });

    test('clear_object_stores_in_open_transaction', () async {
      await setupDeleteDb();
      var db = await idbFactory.open(
        dbName,
        version: 1,
        onUpgradeNeeded: (event) async {
          var db = event.database;
          var store = db.createObjectStore(testStoreName);
          await store.put(testValue, testKey);
          store = db.createObjectStore(testStoreName2);
          await store.put(testValue2, testKey);
        },
      );

      var txn = db.transactionList([
        testStoreName,
        testStoreName2,
      ], idbModeReadOnly);
      var store = txn.objectStore(testStoreName);
      expect(await store.getObject(testKey), testValue);
      store = txn.objectStore(testStoreName2);
      expect(await store.getObject(testKey), testValue2);
      db.close();
      db = await idbFactory.open(
        dbName,
        version: 2,
        onUpgradeNeeded: (event) async {
          var txn = event.transaction;
          var store = txn.objectStore(testStoreName);
          var store2 = txn.objectStore(testStoreName2);
          await Future.wait([store.clear(), store2.clear()]);
        },
      );
      txn = db.transactionList([
        testStoreName,
        testStoreName2,
      ], idbModeReadOnly);
      store = txn.objectStore(testStoreName);
      expect(await store.getObject(testKey), isNull);
      store = txn.objectStore(testStoreName2);
      expect(await store.getObject(testKey), isNull);
      db.close();
    });

    test('delete_recreate_object_store_in_open_transaction', () async {
      await setupDeleteDb();
      var db = await idbFactory.open(
        dbName,
        version: 1,
        onUpgradeNeeded: (event) async {
          var store = event.database.createObjectStore(testStoreName);
          await store.put(testValue, testKey);
        },
      );

      var txn = db.transaction(testStoreName, idbModeReadOnly);
      var store = txn.objectStore(testStoreName);
      expect(await store.getObject(testKey), testValue);
      db.close();
      db = await idbFactory.open(
        dbName,
        version: 2,
        onUpgradeNeeded: (event) async {
          var db = event.database;
          db.deleteObjectStore(testStoreName);
          expect(db.objectStoreNames, isNot(contains(testStoreName)));
          db.createObjectStore(testStoreName);
          expect(db.objectStoreNames, contains(testStoreName));
        },
      );
      txn = db.transaction(testStoreName, idbModeReadOnly);
      store = txn.objectStore(testStoreName);
      expect(await store.getObject(testKey), isNull);
      db.close();
    });
  });
}
