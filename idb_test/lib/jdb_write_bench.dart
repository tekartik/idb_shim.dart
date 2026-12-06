// ignore_for_file: experimental_member_use

library;

import 'dart:async';

import 'package:idb_shim/idb_jdb.dart';
import 'package:idb_shim/idb_shim.dart';
import 'package:sembast/sembast.dart' as sembast;

/// A scenario of [runJdbWriteBench].
enum JdbWriteBenchScenario {
  /// count new records in one transaction.
  insert,

  /// The same count records overwritten in one transaction.
  overwrite,

  /// 50 transactions of 50 writes.
  smallTransactions,
}

/// One measure of [runJdbWriteBench].
class JdbWriteBenchMeasure {
  /// Duration of the writes.
  final Duration duration;

  /// Longest stall of the event loop during the writes.
  final Duration longestStall;

  /// Number of stalls over 50 ms (long tasks).
  final int longStallCount;

  /// One measure.
  JdbWriteBenchMeasure(this.duration, this.longestStall, this.longStallCount);
}

/// Result of [runJdbWriteBench].
class JdbWriteBenchReport {
  /// Number of records of the insert and overwrite scenarios.
  final int count;

  /// Batch sizes measured, 0 for all the entries of a write at once.
  final List<int> batchSizes;

  /// Measures by scenario and batch size, one per run.
  final measures =
      <JdbWriteBenchScenario, Map<int, List<JdbWriteBenchMeasure>>>{};

  /// Result of [runJdbWriteBench].
  JdbWriteBenchReport(this.count, this.batchSizes);

  String _label(JdbWriteBenchScenario scenario) => switch (scenario) {
    JdbWriteBenchScenario.insert => '$count inserts, 1 txn',
    JdbWriteBenchScenario.overwrite => '$count overwrites, 1 txn',
    JdbWriteBenchScenario.smallTransactions => '50 txns x 50 writes',
  };

  /// A text table: median duration, the duration of each run, median longest
  /// stall and median count of stalls over 50 ms.
  String format() {
    int median(Iterable<int> values) {
      var sorted = values.toList()..sort();
      return sorted[sorted.length ~/ 2];
    }

    var sb = StringBuffer();
    for (var entry in measures.entries) {
      sb.writeln(
        '${_label(entry.key)}: median ms (each run) | longest stall ms | '
        'stalls > 50 ms',
      );
      for (var size in batchSizes) {
        var list = entry.value[size]!;
        var ms = median(list.map((m) => m.duration.inMilliseconds));
        var runs = list.map((m) => m.duration.inMilliseconds).join('/');
        var stall = median(list.map((m) => m.longestStall.inMilliseconds));
        var longCount = median(list.map((m) => m.longStallCount));
        sb.writeln(
          '${(size == 0 ? 'all' : '$size').padLeft(5)}: '
          '${'$ms'.padLeft(6)} ($runs) | $stall | $longCount',
        );
      }
      sb.writeln();
    }
    return sb.toString();
  }
}

/// Longest stall of the event loop, measured by a chain of zero timers.
class _LoopMonitor {
  final _sw = Stopwatch();
  var _running = false;
  var _last = 0;
  var _maxGapUs = 0;
  var _longCount = 0;

  void start() {
    _running = true;
    _sw.start();
    Timer(Duration.zero, _tick);
  }

  void _tick() {
    if (!_running) {
      return;
    }
    var now = _sw.elapsedMicroseconds;
    var gap = now - _last;
    if (gap > _maxGapUs) {
      _maxGapUs = gap;
    }
    if (gap > 50000) {
      _longCount++;
    }
    _last = now;
    Timer(Duration.zero, _tick);
  }

  void stop() {
    _tick();
    _running = false;
  }
}

final _store = sembast.intMapStoreFactory.store('bench');

Map<String, Object?> _value(int i, int version) => {
  'name': 'record $i',
  'value': i,
  'version': version,
  'tags': ['a', 'b', 'c'],
  'text':
      'Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do '
      'eiusmod tempor incididunt ut labore et dolore magna aliqua $i',
};

Future<JdbWriteBenchMeasure> _measure(Future<void> Function() action) async {
  var monitor = _LoopMonitor()..start();
  // Let the monitor tick once.
  await Future<void>.delayed(const Duration(milliseconds: 20));
  var sw = Stopwatch()..start();
  await action();
  sw.stop();
  monitor.stop();
  return JdbWriteBenchMeasure(
    sw.elapsed,
    Duration(microseconds: monitor._maxGapUs),
    monitor._longCount,
  );
}

/// Measures sembast writes over jdb over [idbFactory] for each of
/// [batchSizes] ([JdbFactoryIdb.writeBatchSize], 0 for all the entries of a
/// write at once), [runs] times, the order of the sizes rotated at each run.
///
/// [onProgress] is called after each batch size of each run.
Future<JdbWriteBenchReport> runJdbWriteBench(
  IdbFactory idbFactory, {
  int count = 5000,
  int runs = 3,
  List<int> batchSizes = const [1, 8, 16, 32, 64, 128, 256, 1024, 0],
  List<JdbWriteBenchScenario> scenarios = JdbWriteBenchScenario.values,
  void Function(String message)? onProgress,
}) async {
  var report = JdbWriteBenchReport(count, batchSizes);
  for (var scenario in scenarios) {
    report.measures[scenario] = {for (var size in batchSizes) size: []};
  }
  for (var run = 0; run < runs; run++) {
    var shift = run % batchSizes.length;
    var order = [...batchSizes.skip(shift), ...batchSizes.take(shift)];
    for (var size in order) {
      var jdbFactory = JdbFactoryIdb(idbFactory)
        ..writeBatchSize = size == 0 ? 1 << 30 : size;
      var factory = DatabaseFactoryJdb(jdbFactory);
      var name = 'jdb_write_bench_$size.db';
      await factory.deleteDatabase(name);
      var db = await factory.openDatabase(name);
      try {
        Future<void> measure(
          JdbWriteBenchScenario scenario,
          Future<void> Function() action,
        ) async {
          var result = await _measure(action);
          // The overwrite scenario needs the inserted records, measured only
          // when asked.
          report.measures[scenario]?[size]!.add(result);
        }

        Future<void> putAll(int version) async {
          await db.transaction((txn) async {
            for (var i = 1; i <= count; i++) {
              await _store.record(i).put(txn, _value(i, version));
            }
          });
        }

        if (scenarios.contains(JdbWriteBenchScenario.insert) ||
            scenarios.contains(JdbWriteBenchScenario.overwrite)) {
          await measure(JdbWriteBenchScenario.insert, () => putAll(1));
        }
        if (scenarios.contains(JdbWriteBenchScenario.overwrite)) {
          await measure(JdbWriteBenchScenario.overwrite, () => putAll(2));
        }
        if (scenarios.contains(JdbWriteBenchScenario.smallTransactions)) {
          await measure(JdbWriteBenchScenario.smallTransactions, () async {
            for (var t = 0; t < 50; t++) {
              await db.transaction((txn) async {
                for (var i = 1; i <= 50; i++) {
                  await _store.record(t * 50 + i).put(txn, _value(i, 3));
                }
              });
            }
          });
        }
      } finally {
        await db.close();
        await factory.deleteDatabase(name);
      }
      onProgress?.call('run $run batch size ${size == 0 ? 'all' : size} done');
    }
  }
  return report;
}
