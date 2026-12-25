import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jira_mobile/data/sample_issues.dart';
import 'package:jira_mobile/screens/ticket_detail_screen.dart';
import 'package:jira_mobile/services/field_prefs.dart';
import 'package:jira_mobile/services/jira_api_service.dart';

void main() {
  testWidgets('hiding a field removes it and is remembered', (tester) async {
    // Tall enough for every section of the ticket to be built.
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({});
    final service = JiraApiService();
    await service.connect(
        siteUrl: '', email: '', apiToken: '', useSampleData: true);
    final issue = sampleIssues().first;
    Widget screen(Key key) => MaterialApp(
          home: TicketDetailScreen(
            key: key,
            service: service,
            issueKey: issue.key,
            initialIssue: issue,
          ),
        );

    await tester.pumpWidget(screen(const Key('first')));
    await tester.pumpAndSettle();
    expect(find.text('Labels'), findsOneWidget);

    await tester.tap(find.byTooltip('Customise fields'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(SwitchListTile, 'Labels'));
    await tester.pumpAndSettle();
    expect(await FieldPrefs.load(), {'Labels'});

    // A freshly opened ticket reads the saved choice.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(screen(const Key('second')));
    await tester.pumpAndSettle();
    expect(find.text('Labels'), findsNothing);
    expect(find.text('People'), findsOneWidget);

    // Search narrows the list, and sorting reorders the ticket.
    await tester.tap(find.byTooltip('Customise fields'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'Search fields…'), 'desc');
    await tester.pumpAndSettle();
    expect(find.byType(SwitchListTile), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextField, 'Search fields…'), '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sort A–Z'));
    await tester.pumpAndSettle();
    expect((await FieldPrefs.loadOrder()).first, 'Attachments');

    // Sorted, "Labels" precedes "People", but it is hidden so lists below.
    await tester.enterText(
        find.widgetWithText(TextField, 'Search fields…'), 'l');
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<SwitchListTile>(find.byType(SwitchListTile))
          .map((tile) => (tile.title! as Text).data),
      ['Linked issues', 'People', 'Labels'],
    );
  });

  Future<void> openSheet(
    WidgetTester tester, {
    Set<String> hidden = const {},
    Size size = const Size(400, 860),
    double scale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({});
    await FieldPrefs.save(hidden);
    final service = JiraApiService();
    await service.connect(
        siteUrl: '', email: '', apiToken: '', useSampleData: true);
    final issue = sampleIssues().first;
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: TicketDetailScreen(
        service: service,
        issueKey: issue.key,
        initialIssue: issue,
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Customise fields'));
    await tester.pumpAndSettle();
  }

  Iterable<String> moves(WidgetTester tester, String row) => tester
      .widgetList<Semantics>(find.ancestor(
          of: find.widgetWithText(SwitchListTile, row),
          matching: find.byType(Semantics)))
      .expand((s) =>
          s.properties.customSemanticsActions?.keys ?? const Iterable.empty())
      .map((action) => (action as CustomSemanticsAction).label!);

  testWidgets('screen reader moves only where they work', (tester) async {
    await openSheet(tester, hidden: {'Labels'});
    expect(moves(tester, 'People'), isNotEmpty);
    expect(moves(tester, 'Labels'), isEmpty);

    await tester.enterText(find.byType(TextField).last, 'p');
    await tester.pumpAndSettle();
    expect(moves(tester, 'People'), isEmpty);
  });

  testWidgets('bulk actions can be undone', (tester) async {
    await openSheet(tester, hidden: {'Labels'});

    // One hidden field is enough to offer both.
    expect(find.text('Hide all'), findsOneWidget);
    await tester.tap(find.text('Show all'));
    await tester.pumpAndSettle();
    expect(await FieldPrefs.load(), isEmpty);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(await FieldPrefs.load(), {'Labels'});

    await tester.tap(find.text('Sort A–Z'));
    await tester.pumpAndSettle();
    expect((await FieldPrefs.loadOrder()).first, 'Attachments');
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(await FieldPrefs.loadOrder(), isEmpty);
    expect(find.text('Undo'), findsNothing);

    // Left alone, the toast goes away.
    await tester.tap(find.text('Sort A–Z'));
    await tester.pump(const Duration(seconds: 7));
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('dragging the handle reorders', (tester) async {
    await openSheet(tester);
    final handle = find.byType(ReorderableDragStartListener).first;
    expect(tester.getSize(handle).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(handle).width, greaterThanOrEqualTo(48));
    final drag = await tester.startGesture(tester.getCenter(handle));
    for (var i = 0; i < 10; i++) {
      await drag.moveBy(const Offset(0, 14));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await drag.up();
    await tester.pumpAndSettle();
    final order = await FieldPrefs.loadOrder();
    expect(order.indexOf('People'), greaterThan(0));
  });

  testWidgets('the ticket says what is hidden, and can still be commented on',
      (tester) async {
    await openSheet(
      tester,
      hidden: {'Comments', 'custom:Elsewhere'},
      size: const Size(400, 1000),
    );
    // A field hidden on another ticket can be brought back from here.
    expect(find.widgetWithText(SwitchListTile, 'Elsewhere'), findsOneWidget);
    expect(find.text('Not on this ticket'), findsWidgets);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Hidden: Comments'), findsOneWidget);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Post comment'), findsOneWidget);
    expect(await FieldPrefs.load(), contains('Comments'));
  });

  testWidgets('results stay visible with large text and the keyboard up',
      (tester) async {
    await openSheet(tester, size: const Size(360, 640), scale: 1.6);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'desc');
    await tester.pumpAndSettle();
    final row = find.widgetWithText(SwitchListTile, 'Description');
    expect(tester.getBottomLeft(row).dy, lessThanOrEqualTo(340));
    expect(tester.takeException(), isNull);
  });

  test('signing out forgets custom field names only', () async {
    FlutterSecureStorage.setMockInitialValues({});
    await FieldPrefs.save({'Labels', 'custom:Secret'});
    await FieldPrefs.saveOrder(['custom:Secret', 'People']);
    await FieldPrefs.forgetCustom();
    expect(await FieldPrefs.load(), {'Labels'});
    expect(await FieldPrefs.loadOrder(), ['People']);
  });

  test('saved order keeps new and absent fields in sensible places', () {
    final ids = FieldPrefs.defaultOrder(['Details']);
    expect(FieldPrefs.arrange(ids, []), ids);

    // "Details" dragged to the top: the whole list is what gets saved.
    final saved = [
      'custom:Details',
      ...ids.where((i) => i != 'custom:Details')
    ];
    expect(FieldPrefs.arrange(ids, saved), saved);

    // A field seen for the first time follows its default neighbour.
    final more = FieldPrefs.defaultOrder(['Details', 'Severity']);
    final arranged = FieldPrefs.arrange(more, saved);
    expect(arranged.first, 'custom:Details');
    expect(arranged[arranged.indexOf('custom:Severity') - 1], 'custom:Details');

    // Reordering on a ticket without a field does not forget its place.
    expect(
      FieldPrefs.weave(['B', 'A'], ['A', 'X', 'B']),
      ['B', 'A', 'X'],
    );
  });
}
