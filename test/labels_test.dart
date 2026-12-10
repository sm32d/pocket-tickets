import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jira_mobile/data/sample_issues.dart';
import 'package:jira_mobile/screens/ticket_detail_screen.dart';
import 'package:jira_mobile/services/jira_api_service.dart';

Future<JiraApiService> _live(
  http.Response Function(http.Request request) answer,
) async {
  FlutterSecureStorage.setMockInitialValues({
    'jira_site_url': 'example.atlassian.net',
    'jira_email': 'a@example.com',
    'jira_api_token': 'test-token',
  });
  final service = JiraApiService(
    client: MockClient((request) async => answer(request)),
  );
  await service.restoreSavedSession();
  return service;
}

Future<void> _open(WidgetTester tester, JiraApiService service) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final first = (await service.fetchMyIssues()).first;
  await tester.pumpWidget(
    MaterialApp(
      home: TicketDetailScreen(
        service: service,
        issueKey: first.key,
        initialIssue: first,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  final issue = sampleIssues().first;

  test('adding and removing a label send one update each', () async {
    final bodies = <Map<String, dynamic>>[];
    String? path;
    final service = await _live((request) {
      path = '${request.method} ${request.url.path}';
      bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
      return http.Response('', 204);
    });

    final added = await service.changeLabel(issue, 'urgent', add: true);
    final removed = await service.changeLabel(added, 'urgent', add: false);

    expect(path, 'PUT /rest/api/3/issue/${issue.key}');
    expect(bodies, [
      {
        'update': {
          'labels': [
            {'add': 'urgent'},
          ],
        },
      },
      {
        'update': {
          'labels': [
            {'remove': 'urgent'},
          ],
        },
      },
    ]);
    expect(added.labels, [...issue.labels, 'urgent']);
    expect(removed.labels, issue.labels);
  });

  test('a refusal from Jira is reported', () async {
    final service = await _live(
      (request) => http.Response(
        jsonEncode({
          'errorMessages': ['You do not have permission to edit labels.'],
        }),
        403,
      ),
    );

    await expectLater(
      service.changeLabel(issue, 'urgent', add: true),
      throwsA(isA<JiraApiException>()),
    );
  });

  testWidgets('a label can be added, then undone', (tester) async {
    final service = JiraApiService();
    await service.connect(
      siteUrl: '',
      email: '',
      apiToken: '',
      useSampleData: true,
    );
    await _open(tester, service);

    await tester.tap(find.text('Add label'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(TextField)),
        'urgent');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.text('urgent'), findsOneWidget);
    expect(find.text('Added label urgent'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(find.text('urgent'), findsNothing);
  });

  testWidgets('a label with a space is refused, with a suggestion', (
    tester,
  ) async {
    final service = JiraApiService();
    await service.connect(
      siteUrl: '',
      email: '',
      apiToken: '',
      useSampleData: true,
    );
    await _open(tester, service);

    await tester.tap(find.text('Add label'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(TextField)),
        'needs review');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Try needs-review'), findsOneWidget);
    expect(find.text('needs review'), findsOneWidget);
  });

  testWidgets('a label can be removed, then undone', (tester) async {
    final service = JiraApiService();
    await service.connect(
      siteUrl: '',
      email: '',
      apiToken: '',
      useSampleData: true,
    );
    await _open(tester, service);
    final label = issue.labels.first;

    await tester.tap(find.byTooltip('Remove label $label'));
    await tester.pumpAndSettle();

    expect(find.text('Removed label $label'), findsOneWidget);
    expect(find.byTooltip('Remove label $label'), findsNothing);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Remove label $label'), findsOneWidget);
  });
}
