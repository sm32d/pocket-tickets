import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jira_mobile/data/sample_issues.dart';
import 'package:jira_mobile/screens/ticket_detail_screen.dart';
import 'package:jira_mobile/services/field_prefs.dart';
import 'package:jira_mobile/services/jira_api_service.dart';

Future<void> _open(WidgetTester tester) async {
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
  // The first sample ticket has every section.
  final issue = sampleIssues().first;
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
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('a long ticket offers to choose fields, once', (tester) async {
    await _open(tester);
    expect(find.text('Show only what you need'), findsOneWidget);

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('Show only what you need'), findsNothing);
    expect(await FieldPrefs.tipSeen(), isTrue);

    // A ticket opened later does not ask again.
    await tester.pumpWidget(const SizedBox());
    await _open(tester);
    expect(find.text('Show only what you need'), findsNothing);
  });

  testWidgets('Choose fields opens the picker', (tester) async {
    await _open(tester);

    await tester.tap(find.text('Choose fields'));
    await tester.pumpAndSettle();

    expect(find.text('Customise fields'), findsOneWidget);
    expect(find.text('Show only what you need'), findsNothing);
    expect(await FieldPrefs.tipSeen(), isTrue);
  });

  testWidgets('someone who has already arranged fields is not asked',
      (tester) async {
    await FieldPrefs.save({'Labels'});
    await _open(tester);

    expect(find.text('Show only what you need'), findsNothing);
  });
}
