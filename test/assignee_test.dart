import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jira_mobile/data/sample_issues.dart';
import 'package:jira_mobile/models/issue.dart';
import 'package:jira_mobile/screens/ticket_detail_screen.dart';
import 'package:jira_mobile/services/jira_api_service.dart';

const _mei = JiraUser(accountId: 'sample-mei', displayName: 'Mei Chen');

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

Future<JiraApiService> _sample() async {
  final service = JiraApiService();
  await service.connect(
    siteUrl: '',
    email: '',
    apiToken: '',
    useSampleData: true,
  );
  return service;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  final issue = sampleIssues().first;

  test('assignable people come from the ticket, without apps or closed ones',
      () async {
    Uri? asked;
    final service = await _live((request) {
      asked = request.url;
      return http.Response(
        jsonEncode([
          {'accountId': 'a1', 'displayName': 'Ana', 'accountType': 'atlassian'},
          {'accountId': 'a2', 'displayName': 'Bot', 'accountType': 'app'},
          {
            'accountId': 'a3',
            'displayName': 'Gone',
            'accountType': 'atlassian',
            'active': false,
          },
        ]),
        200,
      );
    });

    final people = await service.searchAssignable(issue, 'an');

    expect(asked?.path, '/rest/api/3/user/assignable/search');
    expect(asked?.queryParameters['issueKey'], issue.key);
    expect(asked?.queryParameters['query'], 'an');
    expect(people.map((p) => p.displayName), ['Ana']);
  });

  test('assigning sends the account id, and unassigning sends null', () async {
    final bodies = <Map<String, dynamic>>[];
    final paths = <String>[];
    final service = await _live((request) {
      paths.add('${request.method} ${request.url.path}');
      bodies.add(jsonDecode(request.body) as Map<String, dynamic>);
      return http.Response('', 204);
    });

    final given = await service.assignIssue(issue, _mei);
    final taken = await service.assignIssue(given, null);

    expect(paths, ['PUT /rest/api/3/issue/${issue.key}/assignee', paths.last]);
    expect(bodies, [
      {'accountId': 'sample-mei'},
      {'accountId': null},
    ]);
    expect(given.assignee.displayName, 'Mei Chen');
    expect(taken.assignee.accountId, isEmpty);
  });

  test('a refusal from Jira is reported, and the ticket is unchanged',
      () async {
    final service = await _live(
      (request) => http.Response(
        jsonEncode({
          'errorMessages': ['You do not have permission to assign issues.'],
        }),
        403,
      ),
    );

    await expectLater(
      service.assignIssue(issue, _mei),
      throwsA(
        isA<JiraApiException>().having(
          (e) => e.message,
          'message',
          contains('permission to assign'),
        ),
      ),
    );
  });

  testWidgets('the assignee can be changed, and undone', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = await _sample();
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
    expect(find.text(first.assignee.displayName), findsWidgets);

    await tester.tap(find.byIcon(Icons.edit_outlined).first);
    await tester.pumpAndSettle();
    expect(find.text('Assignee'), findsWidgets);
    await tester.tap(find.text('Mei Chen').last);
    await tester.pumpAndSettle();

    expect(find.text('Assigned to Mei Chen'), findsOneWidget);
    expect(find.text('Mei Chen'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(find.text('Mei Chen'), findsNothing);
    expect(find.text(first.assignee.displayName), findsWidgets);
  });

  testWidgets('a ticket can be left unassigned', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = await _sample();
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

    await tester.tap(find.byIcon(Icons.edit_outlined).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unassigned'));
    await tester.pumpAndSettle();

    // The row and the message both say so.
    expect(find.text('Unassigned'), findsNWidgets(2));
    expect((await service.fetchIssue(first.key)).assignee.accountId, isEmpty);
  });
}
