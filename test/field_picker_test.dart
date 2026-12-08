import 'package:flutter/material.dart';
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

    await tester.tap(find.byTooltip('Choose fields'));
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
    await tester.tap(find.byTooltip('Choose fields'));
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
      ['People', 'Labels'],
    );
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
