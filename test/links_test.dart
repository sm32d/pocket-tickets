import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jira_mobile/models/issue.dart';
import 'package:jira_mobile/screens/ticket_detail_screen.dart';
import 'package:jira_mobile/services/jira_api_service.dart';

Map<String, dynamic> _other(String key, String summary, String category) => {
      'key': key,
      'fields': {
        'summary': summary,
        'status': {
          'name': category == 'done' ? 'Done' : 'To Do',
          'statusCategory': {'key': category},
        },
      },
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('links read from this ticket\'s side', () {
    final issue = Issue.fromJson({
      'key': 'A-1',
      'fields': {
        'issuelinks': [
          {
            'type': {
              'name': 'Blocks',
              'inward': 'is blocked by',
              'outward': 'blocks',
            },
            'outwardIssue': _other('A-2', 'Second', 'new'),
          },
          {
            'type': {
              'name': 'Blocks',
              'inward': 'is blocked by',
              'outward': 'blocks',
            },
            'inwardIssue': _other('A-3', 'Third', 'done'),
          },
          // No ticket on the far end: skipped.
          {
            'type': {'name': 'Relates'},
          },
        ],
      },
    });

    expect(issue.links.map((l) => l.key), ['A-2', 'A-3']);
    expect(issue.links[0].relation, 'blocks');
    expect(issue.links[1].relation, 'is blocked by');
    expect(issue.links[0].isDone, isFalse);
    expect(issue.links[1].isDone, isTrue);
    expect(issue.links[1].status, 'Done');
  });

  testWidgets('linked issues are listed and open their ticket', (tester) async {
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
    final issue = (await service.fetchMyIssues()).firstWhere(
      (i) => i.links.isNotEmpty,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: TicketDetailScreen(
          service: service,
          issueKey: issue.key,
          initialIssue: issue,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Linked issues (${issue.links.length})'), findsOneWidget);
    final link = issue.links.first;
    await tester.tap(find.text(link.summary));
    await tester.pumpAndSettle();

    expect(find.text(link.key), findsOneWidget);
  });
}
