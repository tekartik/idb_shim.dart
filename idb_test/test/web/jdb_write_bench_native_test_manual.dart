// ignore_for_file: avoid_print

// Benchmark of JdbFactoryIdb.writeBatchSize on the browser IndexedDB, by
// hand:
//
//   dart test test/web/jdb_write_bench_native_test_manual.dart -p chrome
//
// (-c dart2wasm for wasm). dart test compiles with asserts (and wasm with
// -O0): the durations are longer than in a release build, the batch sizes
// still compare. Change the arguments of runJdbWriteBench below to measure
// other sizes.
@TestOn('browser')
library;

import 'package:idb_test/idb_test_common.dart';
import 'package:idb_test/jdb_write_bench.dart';

void main() {
  test('jdb write batch size bench', () async {
    var report = await runJdbWriteBench(
      idbFactoryNative,
      count: 5000,
      runs: 3,
      batchSizes: [1, 8, 16, 32, 64, 128, 256, 1024, 0],
      onProgress: print,
    );
    print(report.format());
  }, timeout: Timeout.none);
}
