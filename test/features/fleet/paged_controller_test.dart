import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:vms_frontend/core/network/api_exception.dart';
import 'package:vms_frontend/features/fleet/async_controller.dart';
import 'package:vms_frontend/features/fleet/paged_controller.dart';
import 'package:vms_frontend/models/fleet/page_result.dart';

const down = ApiException(
  kind: ApiErrorKind.network,
  message: 'Cannot reach the server.',
);

PageResult<int> pageOf(
  List<int> items,
  int page, {
  int totalPages = 3,
  int? total,
}) => PageResult(
  items: items,
  page: page,
  size: 2,
  totalElements: total ?? totalPages * 2,
  totalPages: totalPages,
);

void main() {
  group('PagedController', () {
    test('starts loading, then shows the page', () async {
      final gate = Completer<void>();
      final c = PagedController<int>((page, size) async {
        await gate.future;
        return pageOf([1, 2], page);
      });

      final loading = c.load();
      expect(c.phase, LoadPhase.loading);

      gate.complete();
      await loading;
      expect(c.phase, LoadPhase.ready);
      expect(c.items, [1, 2]);
      expect(c.hasNext, isTrue);
      expect(c.hasPrevious, isFalse);
    });

    test('next and previous move through the pages', () async {
      final asked = <int>[];
      final c = PagedController<int>((page, size) async {
        asked.add(page);
        return pageOf([page * 2 + 1, page * 2 + 2], page);
      });
      await c.load();

      await c.next();
      expect(c.items, [3, 4]);
      await c.next();
      expect(c.items, [5, 6]);
      expect(c.hasNext, isFalse);
      await c.next();
      await c.previous();

      expect(asked, [0, 1, 2, 1], reason: 'no request past the last page');
    });

    test('reload goes back to the first page', () async {
      final c = PagedController<int>(
        (page, size) async => pageOf([page], page),
      );
      await c.load();
      await c.next();

      await c.reload();

      expect(c.page, 0);
    });

    test(
      'a first-load failure is a failed phase, and a retry recovers',
      () async {
        var failing = true;
        final c = PagedController<int>((page, size) async {
          if (failing) throw down;
          return pageOf([1], page, totalPages: 1);
        });

        await c.load();
        expect(c.phase, LoadPhase.failed);
        expect(c.error, down.message);

        failing = false;
        await c.load();
        expect(c.phase, LoadPhase.ready);
        expect(c.error, isNull);
      },
    );

    test('a failed refresh keeps the rows and reports the problem', () async {
      var failing = false;
      final c = PagedController<int>((page, size) async {
        if (failing) throw down;
        return pageOf([1, 2], page, totalPages: 1);
      });
      await c.load();

      failing = true;
      await c.load();

      expect(c.phase, LoadPhase.ready);
      expect(c.items, [1, 2]);
      expect(c.error, down.message);
    });

    test(
      'a slow answer to an old search never overwrites the newer one',
      () async {
        final first = Completer<PageResult<int>>();
        final second = Completer<PageResult<int>>();
        final answers = [first, second];
        final c = PagedController<int>(
          (page, size) => answers.removeAt(0).future,
        );

        final oldRequest = c.load();
        final newRequest = c.load();
        second.complete(pageOf([2], 0, totalPages: 1));
        await newRequest;
        first.complete(pageOf([1], 0, totalPages: 1));
        await oldRequest;

        expect(c.items, [
          2,
        ], reason: 'the newest request wins even if it answers first');
      },
    );

    test(
      'when the last page empties out, it steps back to the previous page',
      () async {
        var pageTwoGone = false;
        final c = PagedController<int>((page, size) async {
          if (page == 1 && pageTwoGone) {
            return pageOf([], 1, totalPages: 1, total: 2);
          }
          if (page == 0) {
            return pageOf(
              [1, 2],
              0,
              totalPages: pageTwoGone ? 1 : 2,
              total: pageTwoGone ? 2 : 3,
            );
          }
          return pageOf([3], 1, totalPages: 2, total: 3);
        });
        await c.load();
        await c.next();
        expect(c.page, 1);

        pageTwoGone = true;
        await c.load();

        expect(c.page, 0);
        expect(c.items, [1, 2]);
      },
    );

    test('an empty result is a valid result', () async {
      final c = PagedController<int>(
        (page, size) async => const PageResult<int>.empty(),
      );

      await c.load();

      expect(c.phase, LoadPhase.ready);
      expect(c.items, isEmpty);
      expect(c.totalElements, 0);
    });

    test('disposing while a request is running does not throw', () async {
      final gate = Completer<void>();
      final c = PagedController<int>((page, size) async {
        await gate.future;
        return pageOf([1], 0, totalPages: 1);
      });
      final loading = c.load();

      c.dispose();
      gate.complete();

      await loading;
    });
  });

  group('AsyncController', () {
    test('loads one value', () async {
      final c = AsyncController<String>(() async => 'hello');

      await c.load();

      expect(c.phase, LoadPhase.ready);
      expect(c.data, 'hello');
    });

    test(
      'failure on first load fails; a failed refresh keeps the value',
      () async {
        var failing = true;
        final c = AsyncController<String>(() async {
          if (failing) throw down;
          return 'hello';
        });

        await c.load();
        expect(c.phase, LoadPhase.failed);

        failing = false;
        await c.load();
        failing = true;
        await c.load();

        expect(c.phase, LoadPhase.ready);
        expect(c.data, 'hello');
        expect(c.error, down.message);
      },
    );

    test('only the newest request counts', () async {
      final first = Completer<String>();
      final second = Completer<String>();
      final answers = [first, second];
      final c = AsyncController<String>(() => answers.removeAt(0).future);

      final a = c.load();
      final b = c.load();
      second.complete('new');
      await b;
      first.complete('old');
      await a;

      expect(c.data, 'new');
    });
  });
}
