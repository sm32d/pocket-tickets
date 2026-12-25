import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jira_mobile/screens/ticket_detail_screen.dart';
import 'package:jira_mobile/services/jira_api_service.dart';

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
  _loadingTest();

  testWidgets('an empty due date takes one line, not a card', (tester) async {
    await _open(tester);
    final card = find.ancestor(
      of: find.text('Due date'),
      matching: find.byType(Card),
    );
    final full = tester.getSize(card.first).height;

    await tester.tap(find.byTooltip('Clear due date'));
    await tester.pumpAndSettle();

    expect(find.text('Set due date'), findsOneWidget);
    final line = tester.getSize(card.first).height;
    // The 56 dp line and the card's 12 dp margin below it.
    expect(line, lessThanOrEqualTo(68));
    expect(line, lessThan(full));
  });

  testWidgets('the Comment button shrinks to its icon while reading on', (
    tester,
  ) async {
    await _open(tester);
    tester.view.physicalSize = const Size(800, 1000);
    await tester.pumpAndSettle();
    double width() => tester.getSize(find.byType(FloatingActionButton)).width;
    final wide = width();
    expect(find.text('Comment'), findsOneWidget);

    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -500),
    );
    // Part of the way: neither jumped to the icon nor still full.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    expect(width(), lessThan(wide));
    expect(width(), greaterThan(60));

    await tester.pumpAndSettle();
    expect(find.text('Comment'), findsNothing);
    final narrow = width();
    expect(narrow, lessThanOrEqualTo(60));

    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, 500),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));
    expect(width(), greaterThan(narrow));
    expect(width(), lessThan(wide));

    await tester.pumpAndSettle();
    expect(find.text('Comment'), findsOneWidget);
    expect(width(), wide);
  });

  testWidgets('priority is a dropdown like the status, and stays a chip', (
    tester,
  ) async {
    await _open(tester);

    await tester.tap(find.byTooltip('Change priority'));
    await tester.pumpAndSettle();

    // A menu, not a sheet, and the chip behind it has not turned to text.
    expect(find.byType(MenuItemButton), findsWidgets);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byTooltip('Change priority'), findsOneWidget);
  });

  testWidgets('the type sits with the dates, not between the chips', (
    tester,
  ) async {
    await _open(tester);

    final facts = tester.widget<Text>(find.textContaining('Created'));
    expect(
      facts.data,
      matches(RegExp(r'^\S.* · Created .* · Updated ')),
    );
    expect(find.byTooltip('Change priority'), findsOneWidget);
    expect(find.byTooltip('Change status'), findsOneWidget);
  });
}

void _loadingTest() {
  testWidgets('the ticket header shows while the rest loads', (tester) async {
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
    // One frame in: still loading.
    expect(find.byType(LoadingIndicator), findsOneWidget);
    expect(find.text(first.summary), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('Due date'), findsOneWidget);
    expect(find.text(first.summary), findsOneWidget);
  });
}
