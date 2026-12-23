import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jira_mobile/main.dart';
import 'package:jira_mobile/screens/settings_screen.dart';
import 'package:jira_mobile/screens/sign_in_page.dart';
import 'package:jira_mobile/services/jira_api_service.dart';

void main() {
  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  test('the version shown matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('\nversion: $appVersion+'));
  });

  testWidgets('Settings and sign-in link to the terms and privacy policy',
      (tester) async {
    phone(tester);
    FlutterSecureStorage.setMockInitialValues({});
    final opened = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('jira_mobile/files'),
      (call) async {
        if (call.method == 'openUrl') {
          opened.add((call.arguments as Map)['url'] as String);
        }
        return true;
      },
    );
    await tester.pumpWidget(const JiraMobileApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    Future<void> tapBoth() async {
      for (final label in ['Terms of use', 'Privacy policy']) {
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }
    }

    await tapBoth();
    await tester.tap(find.text('Try sample tickets'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tapBoth();

    const pages = [
      'https://ptix.sume.uk/terms/',
      'https://ptix.sume.uk/privacy/',
    ];
    await tester.ensureVisible(find.text('Help & Support'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Help & Support'));
    await tester.pumpAndSettle();
    expect(opened, [...pages, ...pages, 'https://ptix.sume.uk/help/']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('backing out of sign-in returns to Settings', (tester) async {
    phone(tester);
    FlutterSecureStorage.setMockInitialValues({});
    await tester.pumpWidget(const JiraMobileApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Try sample tickets'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Connect your Jira'));
    await tester.pumpAndSettle();
    expect(find.byType(SignInPage), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.text('Connect your Jira'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unreachable Jira can be retried, and sign out says what goes',
      (tester) async {
    phone(tester);
    FlutterSecureStorage.setMockInitialValues({
      'jira_site_url': 'https://example.atlassian.net',
      'jira_email': 'me@example.com',
      'jira_api_token': 'test-token',
    });
    var online = false;
    final service = JiraApiService(
      client: MockClient((_) async {
        if (!online) throw http.ClientException('offline');
        return http.Response('{}', 200);
      }),
    );
    await service.restoreSavedSession();
    await tester.pumpWidget(
      MaterialApp(
        home: SettingsScreen(
          service: service,
          visible: true,
          onSignedOut: () {},
          onModeChanged: () {},
          onConnectJira: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Cannot reach Jira'), findsOneWidget);

    online = true;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.textContaining('unposted comments'), findsOneWidget);
  });
}
