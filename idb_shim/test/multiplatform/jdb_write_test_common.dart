library;

import 'package:sembast/sembast.dart';
import 'package:test/test.dart';

/// Writes many records in single transactions through [factory] and checks
/// what a reopened database reads back.
void defineJdbWriteTests(DatabaseFactory factory) {
  group('jdb_write', () {
    var store = intMapStoreFactory.store('test');

    Future<Database> reopen(String name, Database db) async {
      await db.close();
      return factory.openDatabase(name);
    }

    test('many records in one transaction', () async {
      var name = 'jdb_write_many.db';
      await factory.deleteDatabase(name);
      var db = await factory.openDatabase(name);
      await db.transaction((txn) async {
        for (var i = 1; i <= 500; i++) {
          await store.record(i).put(txn, {'value': i});
        }
      });
      // Overwrite half and delete a tenth, again in one transaction.
      await db.transaction((txn) async {
        for (var i = 1; i <= 500; i++) {
          if (i % 10 == 0) {
            await store.record(i).delete(txn);
          } else if (i.isEven) {
            await store.record(i).put(txn, {'value': -i});
          }
        }
      });
      db = await reopen(name, db);
      var records = await store.find(db);
      expect(records.length, 450);
      for (var record in records) {
        var i = record.key;
        expect(i % 10, isNot(0));
        expect(record.value['value'], i.isEven ? -i : i);
      }
      await db.close();
    });

    test('a record written twice in one transaction', () async {
      var name = 'jdb_write_twice.db';
      await factory.deleteDatabase(name);
      var db = await factory.openDatabase(name);
      await store.record(1).put(db, {'value': 'first'});
      await db.transaction((txn) async {
        await store.record(1).put(txn, {'value': 'second'});
        await store.record(2).put(txn, {'value': 'other'});
        await store.record(1).put(txn, {'value': 'third'});
      });
      db = await reopen(name, db);
      expect(await store.record(1).get(db), {'value': 'third'});
      expect(await store.record(2).get(db), {'value': 'other'});
      expect(await store.count(db), 2);
      await db.close();
    });
  });
}
