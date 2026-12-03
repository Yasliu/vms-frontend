import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vms_frontend/models/vehicle.dart';

import '../support/fake_fleet.dart';
import '../support/fake_vehicle_repository.dart';
import '../support/test_app.dart';

void main() {
  late FakeVehicleRepository repo;
  late FakeFleet fleet;

  Future<void> open(WidgetTester tester, {Size size = const Size(1440, 900)}) =>
      openVehicles(tester, repo, fleet: fleet, size: size);

  Map<String, Object?> lastQuery() => repo.listQueries.last;

  setUp(() {
    repo = FakeVehicleRepository([
      sampleVehicle(id: 1, number: 'CCC 3', type: 'Van', company: 'Beta Co'),
      sampleVehicle(id: 2, number: 'AAA 1', type: 'Truck', company: 'Zeta Co'),
      sampleVehicle(
        id: 3,
        number: 'BBB 2',
        type: 'Car',
        company: 'Alpha Co',
        status: VehicleStatus.maintenance,
      ),
    ]);
    fleet = FakeFleet(vehicles: repo);
  });

  testWidgets('the list is read from the server and sorted by vehicle number', (
    tester,
  ) async {
    await open(tester);

    expect(repo.listCalls, greaterThan(0));
    expect(lastQuery()['sort'], 'vehicleNumber,asc');
    expect(lastQuery()['page'], 0);
    final order = ['AAA 1', 'BBB 2', 'CCC 3'];
    final tops = [for (final n in order) tester.getTopLeft(find.text(n)).dy];
    expect(
      tops,
      orderedEquals([...tops]..sort()),
      reason: 'rows are in server order',
    );
    expect(find.text('Showing 3 of 3 vehicles'), findsOneWidget);
    expect(
      repo.fetchCalls,
      0,
      reason: 'the list screen does not download every vehicle',
    );
  });

  testWidgets('the summary tiles show fleet-wide counts from the dashboard', (
    tester,
  ) async {
    await open(tester);

    expect(find.text('Total vehicles'), findsOneWidget);
    expect(find.text('12'), findsWidgets);
    expect(
      find.text('9'),
      findsWidgets,
      reason: 'active vehicles on the dashboard sample',
    );
  });

  testWidgets('if the dashboard fails the list still works', (tester) async {
    fleet.dashboard.error = networkError;
    await open(tester);

    expect(find.text('AAA 1'), findsOneWidget);
    expect(find.text('Total vehicles'), findsNothing);
  });

  group('search and filters', () {
    testWidgets('typing searches on the server once, after a pause', (
      tester,
    ) async {
      await open(tester);
      final before = repo.listCalls;

      await tester.enterText(
        find.widgetWithText(TextField, 'Search vehicles'),
        'bbb',
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        repo.listCalls,
        before,
        reason: 'still waiting for a pause in typing',
      );
      await tester.pumpAndSettle(const Duration(seconds: 1));

      expect(repo.listCalls, before + 1);
      expect(lastQuery()['query'], 'bbb');
      expect(find.text('BBB 2'), findsOneWidget);
      expect(find.text('AAA 1'), findsNothing);
      expect(find.text('Showing 1 of 1 vehicles'), findsOneWidget);
    });

    testWidgets('status chips filter on the server', (tester) async {
      await open(tester);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Maintenance'));
      await tester.pumpAndSettle();

      expect(lastQuery()['status'], VehicleStatus.maintenance);
      expect(find.text('BBB 2'), findsOneWidget);
      expect(find.text('AAA 1'), findsNothing);
    });

    testWidgets('the type filter offers the types in the fleet', (
      tester,
    ) async {
      await open(tester);

      await choose(tester, 'All types', 'Truck');

      expect(lastQuery()['type'], 'Truck');
      expect(find.text('AAA 1'), findsOneWidget);
      expect(find.text('CCC 3'), findsNothing);
    });

    testWidgets('the driver filter asks for assigned or not', (tester) async {
      repo.assignedIds.add(2);
      await open(tester);

      await choose(tester, 'With or without a driver', 'Has a driver');

      expect(lastQuery()['assigned'], isTrue);
      expect(find.text('AAA 1'), findsOneWidget);
      expect(find.text('BBB 2'), findsNothing);

      await choose(tester, 'Has a driver', 'No driver');
      expect(lastQuery()['assigned'], isFalse);
      expect(find.text('AAA 1'), findsNothing);
      expect(find.text('BBB 2'), findsOneWidget);
    });

    testWidgets('filters combine, and clearing them keeps the sort', (
      tester,
    ) async {
      await open(tester);
      await choose(tester, 'Vehicle number A–Z', 'Company A–Z');

      await choose(tester, 'All types', 'Van');
      await tester.enterText(
        find.widgetWithText(TextField, 'Search vehicles'),
        'zzz',
      );
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(find.text('No vehicles match your search'), findsOneWidget);
      expect(lastQuery()['type'], 'Van');
      expect(lastQuery()['query'], 'zzz');

      await tapText(tester, 'Clear filters', last: true);

      expect(lastQuery()['type'], isNull);
      expect(lastQuery()['query'], '');
      expect(lastQuery()['sort'], 'company,asc,ignorecase');
      expect(find.text('Showing 3 of 3 vehicles'), findsOneWidget);
    });
  });

  group('sorting', () {
    testWidgets(
      'each option sends its sort to the server and reorders the rows',
      (tester) async {
        await open(tester);

        Future<List<String>> order() async =>
            [
              for (final n in ['AAA 1', 'BBB 2', 'CCC 3']) n,
            ]..sort(
              (a, b) => tester
                  .getTopLeft(find.text(a))
                  .dy
                  .compareTo(tester.getTopLeft(find.text(b)).dy),
            );

        await choose(tester, 'Vehicle number A–Z', 'Vehicle number Z–A');
        expect(lastQuery()['sort'], 'vehicleNumber,desc');
        expect(await order(), ['CCC 3', 'BBB 2', 'AAA 1']);

        await choose(tester, 'Vehicle number Z–A', 'Company A–Z');
        expect(lastQuery()['sort'], 'company,asc,ignorecase');
        expect(await order(), [
          'BBB 2',
          'CCC 3',
          'AAA 1',
        ], reason: 'Alpha, Beta, Zeta');

        await choose(tester, 'Company A–Z', 'Newest registered');
        expect(lastQuery()['sort'], 'id,desc');
        expect(await order(), ['BBB 2', 'AAA 1', 'CCC 3']);
      },
    );

    testWidgets('changing the sort goes back to the first page', (
      tester,
    ) async {
      repo.vehicles
        ..clear()
        ..addAll([
          for (var i = 1; i <= 25; i++)
            sampleVehicle(id: i, number: 'V ${i.toString().padLeft(2, '0')}'),
        ]);
      await open(tester);
      await scrollTo(tester, find.byTooltip('Next page'));
      await tester.tap(find.byTooltip('Next page'));
      await tester.pumpAndSettle();
      expect(lastQuery()['page'], 1);

      await tester.drag(find.byType(ListView).first, const Offset(0, 3000));
      await tester.pumpAndSettle();
      await choose(tester, 'Vehicle number A–Z', 'Vehicle number Z–A');

      expect(lastQuery()['page'], 0);
    });
  });

  group('paging', () {
    setUp(() {
      repo.vehicles
        ..clear()
        ..addAll([
          for (var i = 1; i <= 25; i++)
            sampleVehicle(id: i, number: 'V ${i.toString().padLeft(2, '0')}'),
        ]);
    });

    testWidgets('twenty rows per page with a pager that walks both ways', (
      tester,
    ) async {
      await open(tester);

      expect(lastQuery()['size'], 20);
      expect(find.text('Page 1 of 2 · 25 vehicles'), findsOneWidget);
      expect(find.text('V 01'), findsOneWidget);
      expect(find.text('V 21'), findsNothing);
      await scrollTo(tester, find.byTooltip('Next page'));
      expect(find.text('Showing 1–20 of 25 vehicles'), findsOneWidget);

      await tester.tap(find.byTooltip('Next page'));
      await tester.pumpAndSettle();

      expect(lastQuery()['page'], 1);
      await tester.drag(find.byType(ListView).first, const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(find.text('V 21'), findsOneWidget);
      expect(find.text('V 01'), findsNothing);
      await scrollTo(tester, find.byTooltip('Previous page'));
      expect(find.text('Showing 21–25 of 25 vehicles'), findsOneWidget);

      await tester.tap(find.byTooltip('Previous page'));
      await tester.pumpAndSettle();
      expect(lastQuery()['page'], 0);
      expect(find.text('V 01'), findsOneWidget);
    });

    testWidgets('searching from page two returns to page one', (tester) async {
      await open(tester);
      await scrollTo(tester, find.byTooltip('Next page'));
      await tester.tap(find.byTooltip('Next page'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, 3000));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Search vehicles'),
        'V 0',
      );
      await tester.pumpAndSettle(const Duration(seconds: 1));

      expect(lastQuery()['page'], 0);
      expect(lastQuery()['query'], 'V 0');
    });

    testWidgets('a short list has no pager', (tester) async {
      repo.vehicles.removeRange(3, 25);
      await open(tester);

      expect(find.byTooltip('Next page'), findsNothing);
    });
  });

  group('staying in step with the server', () {
    testWidgets('a vehicle registered through the form appears in the list', (
      tester,
    ) async {
      await open(tester);
      final before = repo.listCalls;

      await tester.tap(find.text('Register vehicle').first);
      await tester.pumpAndSettle();
      for (final f in {
        'Vehicle number *': 'new 777',
        'Company *': 'Stark Danmark',
        'Type *': 'Truck',
        'Brand *': 'Scania',
        'Model *': 'R450',
      }.entries) {
        await tester.enterText(
          find.widgetWithText(TextFormField, f.key),
          f.value,
        );
      }
      await tester.ensureVisible(find.text('Register vehicle').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Register vehicle').last);
      await tester.pumpAndSettle();

      expect(
        repo.listCalls,
        greaterThan(before),
        reason: 'the list was read again',
      );
      expect(find.text('NEW 777'), findsOneWidget);
    });

    testWidgets('deleting re-reads the page and the summary', (tester) async {
      await open(tester);
      final listBefore = repo.listCalls;
      final statsBefore = fleet.dashboard.dashboardCalls;

      await tapText(tester, 'Delete');
      await tapText(tester, 'Delete', last: true);

      expect(find.text('AAA 1 deleted'), findsOneWidget);
      expect(find.text('AAA 1'), findsNothing);
      expect(repo.listCalls, greaterThan(listBefore));
      expect(fleet.dashboard.dashboardCalls, greaterThan(statsBefore));
    });

    testWidgets(
      'a failed load shows Try again, and a failed refresh keeps the rows',
      (tester) async {
        repo.fetchError = networkError;
        await open(tester);
        expect(find.text('Could not load vehicles'), findsOneWidget);

        repo.fetchError = null;
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(find.text('AAA 1'), findsOneWidget);

        repo.fetchError = networkError;
        await tester.tap(find.byTooltip('Refresh list'));
        await tester.pumpAndSettle();
        expect(find.text('AAA 1'), findsOneWidget);
        expect(find.textContaining('Could not refresh'), findsOneWidget);
      },
    );
  });

  testWidgets('fits phone, tablet and desktop with the extra controls', (
    tester,
  ) async {
    for (final size in const [
      Size(390, 844),
      Size(820, 1000),
      Size(1440, 900),
    ]) {
      await open(tester, size: size);
      expect(find.text('AAA 1'), findsOneWidget, reason: '${size.width}');
      expect(tester.takeException(), isNull, reason: '${size.width}');
      await tester.pumpWidget(const SizedBox());
    }
  });
}
