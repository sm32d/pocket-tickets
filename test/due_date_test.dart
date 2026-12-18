import 'dart:convert';

import 'package:material_ui/material_ui.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  final issue = sampleIssues().first;

  test('a due date is sent as a plain date, and clearing sends null', () async {
    String? path;
    final bodies = <Map<String, dynamic>>[];
    final service = await _live((request) {
      path = '${request.method} ${request.url.path}';
      bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
      return http.Response('', 204);
    });

    final set = await service.setDueDate(issue, DateTime(2027, 3, 8, 15, 30));
    final cleared = await service.setDueDate(set, null);

    expect(path, 'PUT /rest/api/3/issue/${issue.key}');
    expect(bodies, [
      {
        'fields': {'duedate': '2027-03-08'},
      },
      {
        'fields': {'duedate': null},
      },
    ]);
    expect(set.dueDate, DateTime(2027, 3, 8));
    expect(cleared.dueDate, isNull);
  });

  test('a refusal from Jira is reported', () async {
    final service = await _live(
      (request) => http.Response(
        jsonEncode({
          'errors': {'duedate': 'Field duedate cannot be set.'},
        }),
        400,
      ),
    );

    await expectLater(
      service.setDueDate(issue, DateTime(2027, 3, 8)),
      throwsA(isA<JiraApiException>()),
    );
  });

  testWidgets('a due date can be cleared, then undone', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = JiraApiService();
    await service.connect(
      siteUrl: '',
      email: '',
      apiToken: '',
      useSampleData: true,
    );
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
    expect(find.text('Set due date'), findsNothing);

    await tester.tap(find.byTooltip('Clear due date'));
    await tester.pumpAndSettle();

    expect(find.text('Set due date'), findsOneWidget);
    expect(find.text('Due date cleared'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(find.text('Set due date'), findsNothing);
    expect(find.byTooltip('Clear due date'), findsOneWidget);
  });

  testWidgets('a due date can be picked', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = JiraApiService();
    await service.connect(
      siteUrl: '',
      email: '',
      apiToken: '',
      useSampleData: true,
    );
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

    await tester.tap(find.byTooltip('Clear due date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set due date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('Set due date'), findsNothing);
    expect(find.byTooltip('Clear due date'), findsOneWidget);
  });
}
