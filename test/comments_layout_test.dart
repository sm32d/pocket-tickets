import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jira_mobile/models/issue.dart';
import 'package:jira_mobile/screens/ticket_detail_screen.dart';
import 'package:jira_mobile/services/jira_api_service.dart';

Future<void> _open(WidgetTester tester, {int longComments = 0}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  FlutterSecureStorage.setMockInitialValues({});
  final service = JiraApiService();
  await service.connect(
    siteUrl: '',
    email: '',
    apiToken: '',
    useSampleData: true,
  );
  // The first sample ticket has an automation comment as well as two from
  // people.
  var first = (await service.fetchMyIssues()).first;
  for (var i = 0; i < longComments; i++) {
    first = await service.addComment(first,
        List.filled(12, 'A long line of text for comment $i.').join('\n'));
  }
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

  test('comment times read as how long ago, then as dates', () {
    final now = DateTime(2026, 12, 10, 12);
    String age(Duration ago) => commentAge(now.subtract(ago), now);

    expect(age(const Duration(seconds: 20)), 'just now');
    expect(age(const Duration(minutes: 5)), '5 min ago');
    expect(age(const Duration(hours: 1)), '1 hour ago');
    expect(age(const Duration(hours: 5)), '5 hours ago');
    expect(age(const Duration(days: 1)), '1 day ago');
    expect(age(const Duration(days: 3)), '3 days ago');
    expect(age(const Duration(days: 20)), '20 Nov');
    expect(commentAge(DateTime(2025, 3, 2), now), '2 Mar 2025');
    // A clock a little ahead of Jira's is not "in the future".
    expect(commentAge(now.add(const Duration(minutes: 2)), now), 'just now');
  });

  test('an app account is told apart by its account type', () {
    expect(
      JiraUser.fromJson({'accountId': 'a', 'accountType': 'app'}).isApp,
      isTrue,
    );
    expect(
      JiraUser.fromJson({'accountId': 'a', 'accountType': 'atlassian'}).isApp,
      isFalse,
    );
    expect(JiraUser.fromJson({'accountId': 'a'}).isApp, isFalse);
  });

  testWidgets('a long automation comment folds, and Show more opens it', (
    tester,
  ) async {
    await _open(tester);

    final last = find.textContaining('No action needed.');
    final folded = tester.getSize(last).height;
    expect(find.text('Show more'), findsOneWidget);

    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();

    expect(find.text('Show less'), findsOneWidget);
    expect(find.text('Show more'), findsNothing);
    expect(tester.getSize(last).height, greaterThanOrEqualTo(folded));

    await tester.tap(find.text('Show less'));
    await tester.pumpAndSettle();
    expect(find.text('Show more'), findsOneWidget);
  });

  testWidgets('short comments from people do not fold', (tester) async {
    await _open(tester);

    // Two short comments from people, one folded automation comment.
    expect(find.text('Show more'), findsOneWidget);
  });

  testWidgets('tapping a comment header shows the exact time', (tester) async {
    await _open(tester);

    expect(find.textContaining('Alex Kim · 1 day ago'), findsOneWidget);

    final header = find.textContaining('Alex Kim · ');
    await tester.ensureVisible(header);
    await tester.pumpAndSettle();
    await tester.tap(header);
    await tester.pumpAndSettle();

    expect(find.textContaining('Alex Kim · 1 day ago'), findsNothing);
    expect(
        find.textContaining(RegExp(r'Alex Kim · \d+ \w{3} \d{4}, \d\d:\d\d')),
        findsOneWidget);
  });

  testWidgets('comments are blocks of a list, not lines in a card', (
    tester,
  ) async {
    await _open(tester);

    // Newest first: the automation comment, then Alex Kim, then Priya Nair.
    final newer = tester.getRect(
      find
          .ancestor(
            of: find.textContaining('Automation for Jira'),
            matching: find.byType(Material),
          )
          .first,
    );
    final older = tester.getRect(
      find
          .ancestor(
            of: find.textContaining('Alex Kim ·'),
            matching: find.byType(Material),
          )
          .first,
    );
    // A small gap between the blocks, and no divider line between them.
    expect(older.top - newer.bottom, lessThanOrEqualTo(4));
    expect(find.byType(Divider), findsNothing);
  });

  testWidgets('Expand all opens every long comment, Collapse all folds them', (
    tester,
  ) async {
    await _open(tester, longComments: 2);

    // Two long comments from people and the folded automation one.
    expect(find.text('Show more'), findsNWidgets(3));
    expect(find.text('Expand all'), findsOneWidget);

    await tester.tap(find.text('Expand all'));
    await tester.pumpAndSettle();

    expect(find.text('Show less'), findsNWidgets(3));
    expect(find.text('Collapse all'), findsOneWidget);

    await tester.tap(find.text('Collapse all'));
    await tester.pumpAndSettle();

    expect(find.text('Show more'), findsNWidgets(3));
    expect(find.text('Expand all'), findsOneWidget);
  });

  testWidgets('one long comment has no Expand all, only its Show more', (
    tester,
  ) async {
    await _open(tester);

    expect(find.text('Expand all'), findsNothing);
  });

  testWidgets('Show more lines up with the comment text above it', (
    tester,
  ) async {
    await _open(tester);

    final text = tester.getTopLeft(find.textContaining('Rule: Branch created'));
    final button = tester.getTopLeft(find.text('Show more'));
    expect(button.dx, closeTo(text.dx, 1));
    // Still a full-size target.
    expect(
      tester.getSize(find.widgetWithText(TextButton, 'Show more')).height,
      greaterThanOrEqualTo(48),
    );
  });
}
