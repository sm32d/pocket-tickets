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

  test('label suggestions come from Jira, and failures give none', () async {
    Uri? asked;
    var fail = false;
    final service = await _live((request) {
      asked = request.url;
      if (fail) return http.Response('{}', 500);
      return http.Response(
        jsonEncode({
          'results': [
            {'value': 'urgent', 'displayName': '<b>ur</b>gent'},
            {'value': 'urban', 'displayName': '<b>ur</b>ban'},
          ],
        }),
        200,
      );
    });

    expect(await service.searchLabels('ur'), ['urgent', 'urban']);
    expect(
      asked?.path,
      '/rest/api/3/jql/autocompletedata/suggestions',
    );
    expect(asked?.queryParameters['fieldName'], 'labels');
    expect(asked?.queryParameters['fieldValue'], 'ur');

    fail = true;
    expect(await service.searchLabels('ur'), isEmpty);
    expect(await service.searchLabels('  '), isEmpty);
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

  Future<JiraApiService> sample() async {
    final service = JiraApiService();
    await service.connect(
      siteUrl: '',
      email: '',
      apiToken: '',
      useSampleData: true,
    );
    return service;
  }

  final sheet = find.byType(BottomSheet);
  final field = find.descendant(of: sheet, matching: find.byType(TextField));

  Future<void> typeLabel(WidgetTester tester, String text) async {
    await tester.tap(find.text('Add label'));
    await tester.pumpAndSettle();
    await tester.enterText(field, text);
    // Past the pause before suggestions are looked up.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
  }

  testWidgets('a label can be added, then undone', (tester) async {
    await _open(tester, await sample());

    await typeLabel(tester, 'urgent');
    await tester.tap(find.text('Add “urgent”'));
    await tester.pumpAndSettle();

    expect(find.text('urgent'), findsOneWidget);
    expect(find.text('Added label urgent'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(find.text('urgent'), findsNothing);
  });

  testWidgets('typing offers labels that already exist, and one can be picked',
      (tester) async {
    await _open(tester, await sample());

    await typeLabel(tester, 'por');
    expect(find.text('Already used in Jira'), findsOneWidget);

    // 'portal' is on another sample ticket.
    await tester.tap(find.descendant(of: sheet, matching: find.text('portal')));
    await tester.pumpAndSettle();

    expect(find.text('Added label portal'), findsOneWidget);
  });

  testWidgets('a space becomes a hyphen as it is typed', (tester) async {
    await _open(tester, await sample());

    await typeLabel(tester, 'needs review');

    expect(find.text('needs-review'), findsOneWidget);
    await tester.tap(find.text('Add “needs-review”'));
    await tester.pumpAndSettle();

    expect(find.text('Added label needs-review'), findsOneWidget);
  });

  testWidgets('a label the ticket already has cannot be added again',
      (tester) async {
    await _open(tester, await sample());

    await typeLabel(tester, issue.labels.first);

    expect(find.text('Already on this ticket.'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.descendant(of: sheet, matching: find.byType(FilledButton)),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('a new label says that adding it creates it', (tester) async {
    await _open(tester, await sample());

    await tester.tap(find.text('Add label'));
    await tester.pumpAndSettle();
    expect(
      find.text('Start typing to see labels already used in Jira.'),
      findsOneWidget,
    );

    await tester.enterText(field, 'zzzz');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(
      find.text('No label like this yet. Adding it creates it.'),
      findsOneWidget,
    );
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
