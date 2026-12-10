// ignore_for_file: public_member_api_docs

import 'dart:js_interop';

import 'package:idb_shim/idb.dart';
import 'package:idb_shim/src/common/common_transaction.dart';
import 'package:idb_shim/src/utils/core_imports.dart';
import 'package:idb_shim/src/utils/env_utils.dart';

import 'indexed_db_web.dart' as idb;
import 'native_database.dart';
import 'native_error.dart';
import 'native_object_store.dart';

/// TransactionNativeBase representation.
abstract class TransactionNativeBase extends IdbTransactionBase {
  TransactionNativeBase(super.database);
}

/// TransactionNative representation.
class TransactionNative extends TransactionNativeBase {
  TransactionNative(super.database, this.idbTransaction);
  idb.IDBTransaction idbTransaction;

  late final Completer _completer = () {
    var completer = Completer<JSAny?>.sync();
    idbTransaction.onerror = (idb.Event event) {
      // The error event of a failed request bubbles here before the
      // transaction aborts: the transaction has no error yet (it gets the
      // one of the request when it aborts, onabort follows).
      var error = idbTransaction.error;
      if (error != null && !completer.isCompleted) {
        completer.completeError(DatabaseErrorNative.domException(error));
      }
    }.toJS;
    idbTransaction.onabort = (idb.Event event) {
      if (!completer.isCompleted) {
        completer.completeError(
          DatabaseErrorNative('abort', 'Transaction was aborted'),
        );
      }
    }.toJS;
    idbTransaction.oncomplete = (idb.Event event) {
      if (!completer.isCompleted) {
        completer.complete();
      }
    }.toJS;
    return completer;
  }();

  @override
  Iterable<String> get objectStoreNames {
    return catchNativeError(() {
      return idbTransaction.objectStoreNames.toStringIterable();
    })!;
  }

  @override
  ObjectStore objectStore(String name) {
    return catchNativeError(() {
      final idbObjectStore = idbTransaction.objectStore(name);
      return ObjectStoreNative(idbObjectStore);
    })!;
  }

  @override
  Future<Database> get completed async {
    return _completer.future.then((_) => database);
  }

  @override
  void abort() {
    return catchNativeError(() {
      idbTransaction.abort();
    });
  }
}

//
// Safari fake multistore transaction
// create the transaction when objectStore is called
/// FakeMultiStoreTransactionNative representation.
class FakeMultiStoreTransactionNative extends TransactionNativeBase {
  FakeMultiStoreTransactionNative(super.database, this.mode);
  //List<_NativeTransaction> transactions = [];
  // We sequencialize the transactions
  DatabaseNative get _nativeDatabase => (database as DatabaseNative);
  TransactionNative? lastTransaction;
  late ObjectStore lastStore;

  idb.IDBDatabase get idbDatabase => _nativeDatabase.idbDatabase;
  String mode;

  @override
  ObjectStore objectStore(String name) {
    if (lastTransaction != null) {
      // same store, reuse it
      if (lastStore.name == name) {
        return lastStore;
      }

      // will wait for the previous transaction to be completed
      // so that it wannot be re-used
      lastTransaction!.completed;
    }
    lastTransaction =
        _nativeDatabase.transaction(name, mode) as TransactionNative;
    lastStore = lastTransaction!.objectStore(name);
    return lastStore;
  }

  @override
  Future<Database> get completed {
    if (lastTransaction == null) {
      return Future.value(database);
    } else {
      // Somehow waiting for all transaction hangs
      // just wait for the last one created!
      return lastTransaction!.completed;
    }
  }

  @override
  void abort() {
    // Not supported
    if (isDebug) {
      idbLog('abort not supported in fake multistore transaction');
    }
  }

  @override
  Iterable<String> get objectStoreNames => _nativeDatabase.objectStoreNames;
}
