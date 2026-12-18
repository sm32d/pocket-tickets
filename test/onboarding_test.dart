import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jira_mobile/screens/onboarding_screen.dart';
import 'package:jira_mobile/screens/sign_in_page.dart';
import 'package:jira_mobile/services/jira_api_service.dart';

void _phone(WidgetTester tester, [Size size = const Size(400, 860)]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('three pages, a status to tap, then the two ways in',
      (tester) async {
    _phone(tester);
    var reached = 0;
    var sample = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: OnboardingScreen(
          service: JiraApiService(),
          onReachedSignIn: () => reached++,
          onSample: () => sample++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Skip'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    for (final next in ['In Progress', 'Done']) {
      await tester.tap(find.byType(ActionChip));
      await tester.pumpAndSettle();
      expect(find.text(next), findsOneWidget);
    }

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Try sample tickets'));
    expect(sample, 1);
    await tester.tap(find.text('Connect to Jira'));
    await tester.pumpAndSettle();
    expect(reached, 1);
    expect(find.byType(SignInPage), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(3));

    // Back returns to the page it was opened from.
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(SignInPage), findsNothing);
    expect(find.text('Find any ticket'), findsOneWidget);
    expect(find.text('Connect to Jira'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('swiping works across the picture too', (tester) async {
    _phone(tester);
    await tester.pumpWidget(
      const MaterialApp(home: OnboardingScreen()),
    );
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(350, 250), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(find.byType(ActionChip), findsOneWidget);
  });

  testWidgets('the typed search holds until its page has gone', (tester) async {
    _phone(tester);
    await tester.pumpWidget(const MaterialApp(home: OnboardingScreen()));
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    expect(find.text('sign'), findsOneWidget);

    // Most of the way back, finger still down.
    final drag = await tester.startGesture(const Offset(50, 700));
    await drag.moveBy(const Offset(30, 0));
    await drag.moveBy(const Offset(250, 0));
    await tester.pump();
    expect(find.text('sign'), findsOneWidget);
    await drag.up();
    await tester.pumpAndSettle();
    expect(find.text('sign'), findsNothing);
  });

  testWidgets('fits a small phone with large text, without motion',
      (tester) async {
    _phone(tester, const Size(320, 568));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: const TextScaler.linear(1.6),
          ),
          child: child!,
        ),
        home: const OnboardingScreen(),
      ),
    );
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Done'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
