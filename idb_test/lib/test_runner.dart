library;

import 'package:idb_shim/sdb.dart';
import 'package:idb_test/sdb_changes_listener_persistent_test.dart';
import 'package:idb_test/sdb_count_test.dart';
import 'package:idb_test/sdb_export_format_test.dart';
import 'package:idb_test/sdb_format_test.dart';
import 'package:idb_test/sdb_join_test.dart';
import 'package:idb_test/sdb_native_value_test.dart';
import 'package:idb_test/sdb_on_snapshot_test.dart';
import 'package:idb_test/sdb_open_test.dart';
import 'package:idb_test/sdb_paging_test.dart';
import 'package:idb_test/sdb_review_regression_test.dart';
import 'package:idb_test/sdb_schema_test.dart';
import 'package:idb_test/sdb_test.dart';
import 'package:idb_test/sdb_type_test.dart';

import 'cursor_test.dart' as cursor_test;
import 'database_test.dart' as database_test;
import 'exception_test.dart' as exception_test;
import 'factory_test.dart' as factory_test;
import 'idb_test_common.dart';
import 'index_cursor_test.dart' as index_cursor_test;
import 'index_test.dart' as index_test;
import 'indexeddb_1_test.dart' as indexeddb_1_test;
import 'indexeddb_2_test.dart' as indexeddb_2_test;
import 'indexeddb_3_test.dart' as indexeddb_3_test;
import 'indexeddb_4_test.dart' as indexeddb_4_test;
import 'indexeddb_5_test.dart' as indexeddb_5_test;
import 'jdb_write_test.dart' as jdb_write_test;
import 'key_order_test.dart' as key_order_test;
import 'key_range_test.dart' as key_range_test;
import 'native_value_test.dart' as native_value_test;
import 'object_store_test.dart' as object_store_test;
import 'open_test.dart' as open_test;
import 'quick_standalone_test.dart' as quick_standalone_test;
import 'review_regression_level3_test.dart' as review_regression_level3_test;
import 'review_regression_test.dart' as review_regression_test;
import 'sandbox_test.dart';
import 'scenario_test.dart' as scenario_test;
import 'sdb_index_test.dart';
import 'sdb_iterate_test.dart';
import 'simple_provider_test.dart' as simple_provider_test;
import 'store_behavior_test.dart' as store_behavior_test;
import 'transaction_test.dart' as transaction_test;
import 'type_test.dart' as type_test;
import 'utils_test.dart' as utils_test;

/// All sdb tests on an idb factory.
void defineAllSdbTests(TestContext ctx) {
  var sdbCtx = SdbTestContext(sdbFactoryFromIdb(ctx.factory));
  sdbDefineAllTests(sdbCtx);
  // idb based only (iterate errors, row update, limit 0, codec)
  sdbIterateTests(sdbCtx);
  // idb based only (idb errors)
  sdbReviewRegressionTests(sdbCtx);
}

/// All sdb tests on any sdb factory, idb based or not.
void sdbDefineAllTests(SdbTestContext ctx) {
  simpleSdbTest(ctx);
  sdbCountTests(ctx);
  sdbPagingTests(ctx);
  sdbJoinTests(ctx);
  defineSdbChangesListenerTests(ctx);
  defineSdbOnSnapshotTests(ctx);
  sdbIndexTests(ctx);
  sdbTypeTest(ctx);
  sdbOpenTests(ctx);
  sdbUtilsTests(ctx);
  schemaSdbTest(ctx);
  sdbNativeValueTests(ctx);
  sdbExportFormatTests(ctx);
}

void defineAllTests(TestContext ctx) {
  database_test.defineTests(ctx);
  index_cursor_test.defineTests(ctx);
  transaction_test.defineTests(ctx);
  cursor_test.defineTests(ctx);
  open_test.defineTests(ctx);
  object_store_test.defineTests(ctx);
  key_range_test.defineTests(ctx);
  key_order_test.defineTests(ctx);
  store_behavior_test.defineTests(ctx);
  factory_test.defineTests(ctx);
  index_test.defineTests(ctx);
  simple_provider_test.defineTests(ctx);
  quick_standalone_test.defineTests(ctx);
  scenario_test.defineTests(ctx);
  utils_test.defineTests(ctx);
  exception_test.defineTests(ctx);
  type_test.defineTests(ctx);
  native_value_test.defineTests(ctx);
  review_regression_test.defineTests(ctx);
  review_regression_level3_test.defineTests(ctx);
  idbSandboxTests(ctx);
  jdb_write_test.defineTests(ctx);
  defineAllSdbTests(ctx);

  group('indexeddb_1', () {
    indexeddb_1_test.defineTests(ctx);
  });
  group('indexeddb_2', () {
    indexeddb_2_test.defineTests(ctx);
  });
  group('indexeddb_3', () {
    indexeddb_3_test.defineTests(ctx);
  });
  group('indexeddb_4', () {
    indexeddb_4_test.defineTests(ctx);
  });
  group('indexeddb_5', () {
    indexeddb_5_test.defineTests(ctx);
  });
}
