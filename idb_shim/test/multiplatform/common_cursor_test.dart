library;

import 'package:idb_shim/src/common/common_cursor.dart';

import '../idb_test_common.dart';

/// A cursor recording how it is moved.
class _FakeCursor implements IdbCursor {
  final calls = <String>[];

  @override
  void next() => calls.add('next');

  @override
  void advance(int count) => calls.add('advance $count');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() => defineTests();

void defineTests() {
  group('common_cursor', () {
    test('CursorControllerImpl.next uses next()', () {
      // advance(1) gives the same result but is not prefetched by browsers.
      var cursor = _FakeCursor();
      CursorControllerImpl<IdbCursor, int>().next(cursor);
      expect(cursor.calls, ['next']);
    });

    test('LimitOffsetControllerImpl moves with next()', () {
      var cursor = _FakeCursor();
      var controller = LimitOffsetControllerImpl<IdbCursor, int>(
        offset: 1,
        limit: 2,
      );
      // A null row is skipped.
      controller.next(cursor, null);
      // Offset.
      controller.next(cursor, 1);
      controller.next(cursor, 2);
      // Limit reached: the cursor is ended.
      controller.next(cursor, 3);
      expect(cursor.calls, ['next', 'next', 'next', 'advance 4294967295']);
    });
  });
}
