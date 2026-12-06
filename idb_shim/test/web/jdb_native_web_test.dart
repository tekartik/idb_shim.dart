@TestOn('browser')
library;

import 'package:idb_shim/idb_browser.dart';
import 'package:idb_shim/idb_jdb.dart';
import 'package:test/test.dart';

import '../multiplatform/jdb_write_test_common.dart';

void main() {
  defineJdbWriteTests(DatabaseFactoryJdb(JdbFactoryIdb(idbFactoryNative)));
}
