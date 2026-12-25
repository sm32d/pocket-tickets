import 'package:flutter/services.dart';
import 'package:jira_mobile/screens/home_screen.dart';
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

  testWidgets('cold and warm links use only the connected site',
      (tester) async {
    final service = JiraApiService();
    await service.connect(
        siteUrl: '', email: '', apiToken: '', useSampleData: true);
    final site = service.connection!.baseUrl;
    final issues = await service.fetchMyIssues();
    final first = issues.first.key;
    final second = issues.last.key;
    expect(service.linkedKey('$site.invalid/browse/$first'), isNull);
    expect(service.linkedKey('$site/browse/invalid'), isNull);
    expect(
        service.linkedKey('$site/browse/$first $site/browse/$second'), isNull);
    expect(
        service.linkedKey('$site/jira/boards/1?selectedIssue=$first'), first);
    const channel = MethodChannel('jira_mobile/links');
    final messenger = tester.binding.defaultBinaryMessenger;
    String? pending = 'Review $site/browse/$first?source=share';
    messenger.setMockMethodCallHandler(channel, (call) async {
      final value = pending;
      pending = null;
      return value;
    });
    await tester.pumpWidget(MaterialApp(
        home: HomeScreen(
            service: service, onSignedOut: () {}, onConnectJira: () {})));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<TicketDetailScreen>(find.byType(TicketDetailScreen))
            .issueKey,
        first);
    pending = '$site/browse/$second';
    await messenger.handlePlatformMessage(channel.name,
        channel.codec.encodeMethodCall(const MethodCall('ready')), (_) {});
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<TicketDetailScreen>(find.byType(TicketDetailScreen))
            .issueKey,
        second);
  });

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
