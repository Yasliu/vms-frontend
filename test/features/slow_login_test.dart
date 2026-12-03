import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vms_frontend/core/network/api_exception.dart';

import '../support/fake_auth_repository.dart';
import '../support/fake_vehicle_repository.dart';
import '../support/test_app.dart';

const hint =
    'Still working… If the server has been idle it needs up to a '
    'minute to wake up. Please keep this page open.';

void main() {
  late FakeAuthRepository auth;
  late FakeVehicleRepository repo;

  setUp(() {
    auth = FakeAuthRepository();
    repo = FakeVehicleRepository();
  });

  Future<void> startSignIn(WidgetTester tester) async {
    await openApp(tester, repo, auth: auth);
    await typeCredentials(tester);
    await tester.tap(find.text('Sign in'));
    await tester.pump();
  }

  testWidgets('opening the login screen nudges a sleeping server once', (
    tester,
  ) async {
    await openApp(tester, repo, auth: auth);

    expect(auth.wakeCalls, 1);
  });

  testWidgets('a quick sign-in never shows the waiting message', (
    tester,
  ) async {
    await startSignIn(tester);
    await tester.pumpAndSettle(const Duration(seconds: 2));

    expect(find.text(hint), findsNothing);
    expect(auth.attempts, hasLength(1));
  });

  testWidgets('the message waits six seconds, then explains, then goes away', (
    tester,
  ) async {
    auth.gate = Completer<void>();
    await startSignIn(tester);

    await tester.pump(const Duration(seconds: 5));
    expect(find.text(hint), findsNothing, reason: 'not yet');

    await tester.pump(const Duration(seconds: 2));
    expect(find.text(hint), findsOneWidget);

    auth.gate!.complete();
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.text(hint), findsNothing);
  });

  testWidgets(
    'if the wait ends in an error the message is replaced by the error',
    (tester) async {
      auth.gate = Completer<void>();
      auth.failWith = const ApiException(
        kind: ApiErrorKind.timeout,
        message: 'The server took too long to respond. Please try again.',
      );
      await startSignIn(tester);
      await tester.pump(const Duration(seconds: 7));
      expect(find.text(hint), findsOneWidget);

      auth.gate!.complete();
      await tester.pumpAndSettle();

      expect(find.text(hint), findsNothing);
      expect(
        find.text('The server took too long to respond. Please try again.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('a second attempt starts the countdown again', (tester) async {
    auth.gate = Completer<void>();
    auth.failWith = const ApiException(
      kind: ApiErrorKind.network,
      message: 'down',
    );
    await startSignIn(tester);
    await tester.pump(const Duration(seconds: 7));
    auth.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.text(hint), findsNothing);

    auth.gate = Completer<void>();
    await typeCredentials(tester);
    await tester.tap(find.text('Sign in'));
    await tester.pump();
    expect(
      find.text(hint),
      findsNothing,
      reason: 'the timer restarted from zero',
    );
    await tester.pump(const Duration(seconds: 7));
    expect(find.text(hint), findsOneWidget);
    auth.gate!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('the message fits on a phone', (tester) async {
    auth.gate = Completer<void>();
    await openApp(tester, repo, auth: auth, size: const Size(390, 844));
    await typeCredentials(tester);
    await tester.tap(find.text('Sign in'));
    await tester.pump(const Duration(seconds: 7));

    expect(find.text(hint), findsOneWidget);
    expect(tester.takeException(), isNull);
    auth.gate!.complete();
    await tester.pumpAndSettle();
  });
}
