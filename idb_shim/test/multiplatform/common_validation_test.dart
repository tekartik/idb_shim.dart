library;

import 'package:idb_shim/idb_sdb.dart';
import 'package:idb_shim/src/common/common_error.dart';
import 'package:idb_shim/src/common/common_validation.dart';

import '../idb_test_common.dart';

void main() => defineTests();

void defineTests() {
  group('validation', () {
    void checkKeyParamFail(Object? key) {
      try {
        checkKeyParam(key);
      } catch (_) {
        return;
      }
      fail('$key should fail');
    }

    test('checkKeyParam', () {
      checkKeyParam('');
      checkKeyParam('a');
      checkKeyParam(0);
      checkKeyParam(1.1);
      checkKeyParam([1, '123', 1.1]);

      checkKeyParamFail(null);
      checkKeyParamFail([]);
      checkKeyParamFail(DateTime.now());
    });

    void checkKeyValueParamFail({
      Object? keyPath,
      Object? key,
      Object? value,
      bool? autoIncrement,
    }) {
      try {
        checkKeyValueParam(
          keyPath: keyPath,
          key: key,
          value: value,
          autoIncrement: autoIncrement,
        );
      } catch (_) {
        return;
      }
      fail('$key should fail');
    }

    test('isValidKeyParam', () {
      expect(isValidKeyParam(DateTime.now()), false);
      expect(isValidKeyParam(SdbTimestamp.now()), false);
      expect(isValidKeyParam(null), false);
      expect(isValidKeyParam(''), true);
      expect(isValidKeyParam('a'), true);
      expect(isValidKeyParam(0), true);
      // NaN is not a key in IndexedDB (DataError), the infinities are.
      expect(isValidKeyParam(double.nan), false);
      expect(isValidKeyParam([1, double.nan]), false);
      expect(isValidKeyParam(double.infinity), true);
      expect(isValidKeyParam(double.negativeInfinity), true);
      checkKeyParamFail(double.nan);
      checkKeyValueParamFail(key: double.nan, value: 'v');
    });

    test('composite checkKeyValueParam', () {
      // DataError: neither keyPath nor autoIncrement set and trying to add object without key.
      checkKeyValueParamFail(keyPath: ['my', 'key']);
      checkKeyValueParamFail(
        keyPath: ['my', 'key'],
        value: {'my': 1, 'key': null},
      );
      checkKeyValueParamFail(keyPath: ['my', 'key'], value: {'my': 1});
      checkKeyValueParam(
        keyPath: ['my', 'key'],
        value: {'my': 1, 'key': 'text'},
      );
    });
    test('checkKeyValueParam', () {
      checkKeyValueParamFail(
        keyPath: 'keyPath',
        key: 'key',
        value: <String, Object?>{},
      );
      checkKeyValueParamFail(
        keyPath: 'keyPath',
        key: 'key',
        value: {'keyPath': 'key'},
      );
      checkKeyValueParam(keyPath: 'keyPath', value: {'keyPath': 'key'});
      checkKeyValueParamFail(keyPath: 'keyPath', value: {'noKeyPath': 'key'});
      checkKeyValueParamFail(
        keyPath: 'key.path',
        key: 'key',
        value: {
          'key': {'path': 'key'},
        },
      );

      try {
        checkKeyValueParam();
        fail('should fail');
      } on DatabaseMissingKeyError catch (_) {}

      checkKeyValueParam(autoIncrement: true);
      checkKeyValueParam(value: {}, autoIncrement: true);
    });
  });
}
