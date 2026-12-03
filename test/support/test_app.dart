import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vms_frontend/app.dart';
import 'package:vms_frontend/core/config/app_config.dart';

import 'fake_auth_repository.dart';
import 'fake_backend.dart';
import 'fake_fleet.dart';
import 'fake_vehicle_repository.dart';

/// Opens the app on a desktop-sized window, without signing in.
Future<void> openApp(
  WidgetTester tester,
  FakeVehicleRepository repository, {
  FakeAuthRepository? auth,
  FakeFleet? fleet,
  Size size = const Size(1440, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    VmsApp(
      repository: repository,
      authRepository: auth ?? FakeAuthRepository(),
      fleet: (fleet ?? FakeFleet(vehicles: repository)).services,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> typeCredentials(
  WidgetTester tester, {
  String email = validEmail,
  String password = validPassword,
}) async {
  await tester.enterText(find.byType(EditableText).at(0), email);
  await tester.enterText(find.byType(EditableText).at(1), password);
}

/// Opens the app and signs in with valid credentials. With `settle: false` it
/// returns as soon as the vehicle screen starts, so loading states can be
/// observed.
Future<void> openVehicles(
  WidgetTester tester,
  FakeVehicleRepository repository, {
  FakeAuthRepository? auth,
  FakeFleet? fleet,
  Size size = const Size(1440, 900),
  bool settle = true,
}) async {
  await openApp(tester, repository, auth: auth, fleet: fleet, size: size);

  await typeCredentials(tester);
  await tester.tap(find.text('Sign in'));
  if (settle) {
    await tester.pumpAndSettle(const Duration(seconds: 2));
    await goTo(tester, 'Vehicles');
  } else {
    // Past the sign-in call and the route transition, but not settled.
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
    await goTo(tester, 'Vehicles', settle: false);
  }
}

/// Opens a section from the sidebar the way a user does: the full sidebar on
/// wide screens, the icon rail (labels are tooltips) on tablets, and the
/// drawer behind the menu button on phones.
Future<void> goTo(
  WidgetTester tester,
  String section, {
  bool settle = true,
}) async {
  final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
  if (width < 700) {
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text(section)),
    );
  } else if (width < 1100) {
    await tester.tap(find.byTooltip(section));
  } else {
    await tester.tap(find.text(section).first);
  }
  if (settle) {
    await tester.pumpAndSettle(const Duration(seconds: 2));
  } else {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
  }
}

Finder field(String label) => find.widgetWithText(TextFormField, label);

/// The real app (UI, controllers, repositories, ApiClient) talking to a fake
/// server over a fake HTTP transport.
Future<FakeBackend> openAgainstBackend(
  WidgetTester tester, {
  Size size = const Size(1440, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final backend = FakeBackend();
  await tester.pumpWidget(
    VmsApp(
      config: const AppConfig(apiBaseUrl: 'http://api.test'),
      httpClient: backend.client,
    ),
  );
  await tester.pumpAndSettle();
  return backend;
}

/// Fills the sign-up form (email, password, confirm, registration code).
Future<void> typeSignUp(
  WidgetTester tester, {
  String email = 'new.user@example.com',
  String password = 'a-brand-new-password-1',
  String? confirm,
  String code = validRegistrationCode,
}) async {
  await tester.enterText(find.byType(EditableText).at(0), email);
  await tester.enterText(find.byType(EditableText).at(1), password);
  await tester.enterText(find.byType(EditableText).at(2), confirm ?? password);
  await tester.enterText(find.byType(EditableText).at(3), code);
}

/// Signs in and, when [section] is given, opens it from the sidebar. With no
/// section the app is left on the dashboard, where it lands after sign-in.
Future<void> openSection(
  WidgetTester tester,
  FakeVehicleRepository repository,
  FakeFleet fleet, {
  String? section,
  Size size = const Size(1440, 900),
}) async {
  await openApp(tester, repository, fleet: fleet, size: size);
  await typeCredentials(tester);
  await tester.tap(find.text('Sign in'));
  await tester.pumpAndSettle(const Duration(seconds: 2));
  if (section != null) await goTo(tester, section);
}

/// Taps the first widget of [type] whose text matches, scrolling it into view.
Future<void> tapText(
  WidgetTester tester,
  String text, {
  bool last = false,
}) async {
  final finder = last ? find.text(text).last : find.text(text).first;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Types into the text field whose label is [label].
Future<void> fillField(WidgetTester tester, String label, String text) async {
  final field = find.widgetWithText(TextFormField, label);
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

/// Opens a date field and accepts the calendar's default day (today).
Future<void> pickToday(WidgetTester tester, String label) async {
  final field = find.widgetWithText(TextFormField, label);
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.tap(field);
  await tester.pumpAndSettle();
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

/// Chooses [option] in the drop-down currently showing [current].
Future<void> choose(WidgetTester tester, String current, String option) async {
  // Prefer the open dialog: the list behind it can show the same words.
  final inDialog = find.descendant(
    of: find.byType(AlertDialog),
    matching: find.text(current),
  );
  final dropdown = inDialog.evaluate().isNotEmpty
      ? inDialog.first
      : find.text(current).first;
  await tester.ensureVisible(dropdown);
  await tester.pumpAndSettle();
  // Hint text ignores pointers; the tap still lands on the dropdown itself.
  await tester.tap(dropdown, warnIfMissed: false);
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

/// Taps the button with this tooltip (icon buttons have no text).
Future<void> tapTooltip(WidgetTester tester, String tooltip) async {
  final finder = find.byTooltip(tooltip).first;
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Scrolls the page's main list until [finder] is built and on screen (the
/// lists build rows lazily, so things far down do not exist until scrolled to).
Future<void> scrollTo(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    300,
    scrollable: find
        .descendant(
          of: find.byType(ListView).first,
          matching: find.byType(Scrollable),
        )
        .first,
  );
}
