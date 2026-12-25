import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jira_mobile/screens/ticket_detail_screen.dart';
import 'package:jira_mobile/screens/tickets_screen.dart';
import 'package:jira_mobile/services/jira_api_service.dart';
import 'package:jira_mobile/widgets/issue_card.dart';

Future<JiraApiService> _live(
  Future<http.Response> Function(http.Request) handler,
) async {
  FlutterSecureStorage.setMockInitialValues({
    'jira_site_url': 'example.atlassian.net',
    'jira_email': 'a@example.com',
    'jira_api_token': 'test-token',
  });
  final service = JiraApiService(client: MockClient(handler));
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

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('search reaches a third page without pressing load more',
      (tester) async {
    _tall(tester);
    final service = await _live((request) async {
      final n = int.parse(request.url.queryParameters['nextPageToken'] ?? '1');
      return http.Response(
          jsonEncode({
            'issues': [
              {
                'key': 'A-$n',
                'fields': {'summary': n == 3 ? 'Hidden needle' : 'Other'}
              }
            ],
            if (n < 3) 'nextPageToken': '${n + 1}'
          }),
          200);
    });
    await tester.pumpWidget(
        MaterialApp(home: TicketsScreen(service: service, onSignIn: () {})));
    await tester.pumpAndSettle();
    expect(find.text('Hidden needle'), findsNothing);
    await tester.enterText(find.byType(TextField), 'needle');
    await tester.pumpAndSettle();
    expect(find.text('Hidden needle'), findsOneWidget);
    expect(find.text('1 of 3 tickets'), findsOneWidget);
  });

  test('a long list comes in pages', () async {
    final service = await _live((request) async {
      final second = request.url.queryParameters['nextPageToken'] == 'two';
      return http.Response(
        jsonEncode({
          'issues': [
            {'key': second ? 'A-2' : 'A-1', 'fields': <String, dynamic>{}},
          ],
          if (!second) 'nextPageToken': 'two',
        }),
        200,
      );
    });
    final first = await service.fetchMyIssues();
    expect(first.map((i) => i.key), ['A-1']);
    final next = await first.more!();
    expect(next.map((i) => i.key), ['A-2']);
    expect(next.more, isNull);
  });

  test('an empty list with a dead token is an error, not "no tickets"',
      () async {
    final service = await _live(
      (request) async => request.url.path.endsWith('/myself')
          ? http.Response('', 401)
          : http.Response('{"issues":[]}', 200),
    );
    await expectLater(
      service.fetchMyIssues(),
      throwsA(
        isA<JiraApiException>().having((e) => e.statusCode, 'status', 401),
      ),
    );
  });

  testWidgets('My Tickets lists your open work and filters it', (tester) async {
    _tall(tester);
    final service = await _sample();
    final mine = await service.fetchMyIssues();
    expect(mine.every((i) => !i.isDone), isTrue);
    expect(mine.every((i) => i.assignee.accountId == 'sample-me'), isTrue);

    await tester.pumpWidget(
      MaterialApp(home: TicketsScreen(service: service, onSignIn: () {})),
    );
    await tester.pumpAndSettle();
    expect(find.byType(IssueCard), findsNWidgets(mine.length));
    expect(find.byType(AssigneeAvatar), findsNothing);

    await tester.tap(find.text('Project'));
    await tester.pumpAndSettle();
    final project = mine.first.projectKey;
    await tester.tap(find.widgetWithText(MenuItemButton, project));
    await tester.pumpAndSettle();
    expect(
      find.byType(IssueCard),
      findsNWidgets(mine.where((i) => i.projectKey == project).length),
    );
  });

  testWidgets('an unsent comment is still there on return', (tester) async {
    _tall(tester);
    final service = await _sample();
    final issue = (await service.fetchMyIssues()).first;
    Widget detail() => MaterialApp(
          home: TicketDetailScreen(
            service: service,
            issueKey: issue.key,
            initialIssue: issue,
          ),
        );

    await tester.pumpWidget(detail());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'half written');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(detail());
    await tester.pumpAndSettle();
    expect(find.text('half written'), findsOneWidget);
  });
}
