// ignore_for_file: invalid_use_of_visible_for_testing_member, experimental_member_use

library;

import 'package:idb_shim/idb_jdb.dart';
import 'package:sembast/sembast.dart' as sembast;
// ignore: implementation_imports
import 'package:sembast/src/api/protected/database.dart'
    show DatabaseOpenOptions;
// ignore: implementation_imports
import 'package:sembast/src/api/protected/jdb.dart'
    show JdbRawWriteEntry, JdbReadEntry;

import 'idb_test_common.dart';

void main() {
  defineTests(idbMemoryContext);
}

/// sembast over jdb over [TestContext.factory]: the entries of one write.
///
/// idb_shim makes the requests of a jdb write in batches, without awaiting
/// each one: these check that the entries still land in order, one per
/// record, whatever the idb implementation.
void defineTests(TestContext ctx) {
  group('jdb_write', () {
    var store = sembast.intMapStoreFactory.store('test');

    sembast.DatabaseFactory newFactory() =>
        DatabaseFactoryJdb(JdbFactoryIdb(ctx.factory));

    test('many records in one transaction', () async {
      var factory = newFactory();
      var name = ctx.dbName;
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
      await db.close();
      db = await factory.openDatabase(name);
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
      var factory = newFactory();
      var name = ctx.dbName;
      await factory.deleteDatabase(name);
      var db = await factory.openDatabase(name);
      await store.record(1).put(db, {'value': 'first'});
      await db.transaction((txn) async {
        await store.record(1).put(txn, {'value': 'second'});
        await store.record(2).put(txn, {'value': 'other'});
        await store.record(1).put(txn, {'value': 'third'});
      });
      await db.close();
      db = await factory.openDatabase(name);
      expect(await store.record(1).get(db), {'value': 'third'});
      expect(await store.record(2).get(db), {'value': 'other'});
      expect(await store.count(db), 2);
      await db.close();
    });

    // sembast keeps only the last write of a record in a transaction: the
    // same record twice in one write only comes from jdb addEntries. With 3
    // entries both are in the same batch, with 40 in two batches (32 per
    // batch by default), with a batch size of 1 each entry is its own batch.
    for (var batchSize in [jdbIdbWriteBatchSizeDefault, 1, 2, 1000]) {
      for (var count in [3, 40]) {
        test(
          'a record twice in one write of $count entries, batch size $batchSize',
          () async {
            var name = ctx.dbName;
            await ctx.factory.deleteDatabase(name);
            var jdbFactory = JdbFactoryIdb(ctx.factory)
              ..writeBatchSize = batchSize;
            var jdb = await jdbFactory.open(name, DatabaseOpenOptions());
            var mainStore = sembast.StoreRef<int, String>.main();
            var entries = [
              JdbRawWriteEntry(value: 'first', record: mainStore.record(1)),
              for (var i = 2; i < count; i++)
                JdbRawWriteEntry(value: 'v$i', record: mainStore.record(i)),
              JdbRawWriteEntry(value: 'last', record: mainStore.record(1)),
            ];
            try {
              await jdb.addEntries(entries);
              // Revisions in the order of the entries.
              expect(entries.map((entry) => entry.revision), [
                for (var i = 1; i <= count; i++) i,
              ]);
              // The second write of record 1 replaced its first entry.
              var read = (await jdb.entries.toList()).cast<JdbReadEntry>();
              expect(read.map((entry) => entry.id), [
                for (var i = 2; i <= count; i++) i,
              ]);
              expect(
                read.where((entry) => entry.record.key == 1),
                hasLength(1),
              );
              expect(read.last.record.key, 1);
              expect(read.last.value, 'last');
            } finally {
              jdb.close();
            }
          },
        );
      }
    }
  });
}
