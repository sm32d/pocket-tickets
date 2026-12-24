import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jira_mobile/main.dart';
import 'package:jira_mobile/screens/home_screen.dart';
import 'package:jira_mobile/screens/onboarding_screen.dart';
import 'package:jira_mobile/screens/sign_in_page.dart';
import 'package:jira_mobile/services/onboarding_prefs.dart';

void main() {
  Future<void> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({});
    // Signing out clears opened files on the Android side.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('jira_mobile/files'),
      (_) async => null,
    );
    await tester.pumpWidget(const JiraMobileApp());
    await tester.pumpAndSettle();
  }

  testWidgets('the next screen opens over the introduction', (tester) async {
    await start(tester);
    await tester.tap(find.text('Skip'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    // Part way through, both are on screen.
    expect(find.text('Next'), findsOneWidget);
    expect(find.byType(SignInPage), findsOneWidget);
    final arriving = tester.state(find.byType(SignInPage));

    await tester.pumpAndSettle();
    expect(find.text('Next'), findsNothing);
    // The screen that grew in is the same one left standing.
    expect(tester.state(find.byType(SignInPage)), same(arriving));
    expect(tester.takeException(), isNull);
  });

  testWidgets('sign-in shows the agreement and links above Connect',
      (tester) async {
    await start(tester);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    final connect = tester.getTopLeft(find.text('Connect')).dy;
    for (final label in [
      'By connecting to Jira, you agree to the Terms of use.',
      'Terms of use',
      'Privacy policy',
    ]) {
      expect(tester.getBottomLeft(find.text(label)).dy, lessThan(connect));
    }
  });

  testWidgets('sign-in has a way back after reopening the app', (tester) async {
    await start(tester);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    // Closed and opened again: straight to sign-in, as the intro was seen.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const JiraMobileApp());
    await tester.pumpAndSettle();
    expect(find.byType(SignInPage), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(SignInPage), findsNothing);
    expect(find.text('Your tickets, in your pocket'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('signing out brings the introduction back', (tester) async {
    await start(tester);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Try sample tickets'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(await OnboardingPrefs.seen(), isTrue);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    // No token in sample mode: nothing to sign out of or confirm.
    expect(find.text('Sign out'), findsNothing);
    expect(find.text('sample@example.com'), findsNothing);
    await tester.tap(find.text('Leave sample data'));
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    // And again if the app is closed before getting past it.
    expect(await OnboardingPrefs.seen(), isFalse);
  });
}
