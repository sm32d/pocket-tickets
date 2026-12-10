import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jira_mobile/screens/ticket_detail_screen.dart';
import 'package:jira_mobile/services/jira_api_service.dart';
import 'package:jira_mobile/widgets/issue_card.dart';

Future<void> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 1600);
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

  testWidgets('an empty due date takes one line, not a card', (tester) async {
    await _open(tester);
    final card = find.ancestor(
      of: find.text('Due date'),
      matching: find.byType(Card),
    );
    final full = tester.getSize(card.first).height;

    await tester.tap(find.byTooltip('Clear due date'));
    await tester.pumpAndSettle();

    expect(find.text('Not set'), findsOneWidget);
    final line = tester.getSize(card.first).height;
    // The 56 dp line and the card's 12 dp margin below it.
    expect(line, lessThanOrEqualTo(68));
    expect(line, lessThan(full));
  });

  testWidgets('the Comment button shrinks to its icon while reading on', (
    tester,
  ) async {
    await _open(tester);
    FloatingActionButton button() =>
        tester.widget<FloatingActionButton>(find.byType(FloatingActionButton));
    expect(button().isExtended, isTrue);

    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -500),
    );
    await tester.pumpAndSettle();
    expect(button().isExtended, isFalse);

    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, 500),
    );
    await tester.pumpAndSettle();
    expect(button().isExtended, isTrue);
  });

  testWidgets('the priority stays a chip while its list is open', (
    tester,
  ) async {
    await _open(tester);

    await tester.tap(find.byTooltip('Change priority'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // The list is up, and the chip behind it has not turned to text.
    expect(find.text('Priority'), findsOneWidget);
    expect(find.byTooltip('Change priority'), findsOneWidget);
  });

  testWidgets('the type is plain text; priority is a chip like the status', (
    tester,
  ) async {
    await _open(tester);

    expect(
      find.descendant(
        of: find.byType(TypeBadge),
        matching: find.byType(DecoratedBox),
      ),
      findsNothing,
    );
    expect(find.byTooltip('Change priority'), findsOneWidget);
    expect(find.byTooltip('Change status'), findsOneWidget);
  });
}
