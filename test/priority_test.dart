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

  test('allowed priorities come from the ticket edit screen', () async {
    Uri? asked;
    final service = await _live((request) {
      asked = request.url;
      return http.Response(
        jsonEncode({
          'fields': {
            'priority': {
              'allowedValues': [
                {'id': '1', 'name': 'Highest'},
                {'id': '3', 'name': 'Medium'},
              ],
            },
          },
        }),
        200,
      );
    });

    final choices = await service.fetchPriorities(issue.key);

    expect(asked?.path, '/rest/api/3/issue/${issue.key}/editmeta');
    expect(choices.map((c) => '${c.id}:${c.name}'), ['1:Highest', '3:Medium']);
  });

  test('no priority on the edit screen means none to offer', () async {
    final service = await _live(
      (request) => http.Response(jsonEncode({'fields': {}}), 200),
    );

    expect(await service.fetchPriorities(issue.key), isEmpty);
  });

  test('setting a priority sends its id', () async {
    String? method;
    String? path;
    Map<String, dynamic>? body;
    final service = await _live((request) {
      method = request.method;
      path = request.url.path;
      body = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response('', 204);
    });

    final updated = await service.setPriority(
      issue,
      const PriorityChoice('4', 'Low'),
    );

    expect(method, 'PUT');
    expect(path, '/rest/api/3/issue/${issue.key}');
    expect(body, {
      'fields': {
        'priority': {'id': '4'},
      },
    });
    expect(updated.priority, 'Low');
  });

  test('a refusal from Jira is reported', () async {
    final service = await _live(
      (request) => http.Response(
        jsonEncode({
          'errorMessages': ['Field priority cannot be set.'],
        }),
        400,
      ),
    );

    await expectLater(
      service.setPriority(issue, const PriorityChoice('4', 'Low')),
      throwsA(
        isA<JiraApiException>().having(
          (e) => e.message,
          'message',
          contains('cannot be set'),
        ),
      ),
    );
  });

  testWidgets('the priority can be changed, and undone', (tester) async {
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
    final other = first.priority == 'Lowest' ? 'Highest' : 'Lowest';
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

    await tester.tap(find.text(first.priority));
    await tester.pumpAndSettle();
    await tester.tap(find.text(other).last);
    await tester.pumpAndSettle();

    expect(find.text('Priority set to $other'), findsOneWidget);
    expect(find.text(first.priority), findsNothing);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(find.text(first.priority), findsOneWidget);
  });
}
