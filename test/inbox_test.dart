import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:jira_mobile/services/jira_api_service.dart';
import 'package:jira_mobile/screens/home_screen.dart';
import 'package:jira_mobile/theme.dart';

void main() {
  testWidgets('inbox views, pinning and recent tickets at phone width',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({});
    final service = JiraApiService();
    await service.connect(
        siteUrl: '', email: '', apiToken: '', useSampleData: true);
    await tester.pumpWidget(MaterialApp(
        theme: expressiveTheme(Brightness.dark),
        home: HomeScreen(
            service: service, onSignedOut: () {}, onConnectJira: () {})));
    Future<void> tap(String label) async {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await tester.pumpAndSettle();
    await tap('Inbox');
    expect(find.text('Assigned to you, newest changes first'), findsOneWidget);
    await tap('Updated');
    await tap('Mentions');
    await tap('WEB-123');
    await tester.tap(find.byTooltip('Ticket menu'));
    await tester.pumpAndSettle();
    await tap('Pin to inbox');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap('Mentions');
    await tap('Pinned');
    expect(find.text('WEB-123'), findsOneWidget);
    await tap('Pinned');
    await tap('Recent');
    expect(find.text('WEB-123'), findsOneWidget);
    await tap('Recent');
    await tap('Due today');
    expect(find.text('Nothing due today.'), findsNothing);
    await tap('Due today');
    await tap('Reported by me');
    expect(find.text('No matching tickets.'), findsNothing);
  });
}
