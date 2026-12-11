library;

import 'package:idb_shim/sdb.dart';

import '../idb_test_common.dart';

void main() => defineTests();

void defineTests() {
  group('sdb_join_find_options', () {
    test('chunkSize', () {
      expect(const SdbJoinFindOptions().chunkSize, sdbJoinIterateChunkSize);
      expect(const SdbJoinFindOptions(chunkSize: 1).chunkSize, 1);
      // 0 made the native (idb_sqflite) join return no row while the
      // generic path returned every row.
      expect(
        () => SdbJoinFindOptions(chunkSize: 0),
        throwsA(isA<AssertionError>()),
      );
      expect(
        () => SdbJoinFindOptions(chunkSize: -1),
        throwsA(isA<AssertionError>()),
      );
    });
  });
}
