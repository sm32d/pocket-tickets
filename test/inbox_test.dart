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
    expect(find.text('Notifications'), findsOneWidget);
    await tester.tap(find.byTooltip('Notification preferences'));
    await tester.pumpAndSettle();
    await tap('Mentions');
    await tap('Apply');
    expect(find.textContaining('mentioned you'), findsNothing);
    await tester.tap(find.byTooltip('Mark as read').first);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Mark as unread'), findsOneWidget);
    await tap('Mark all read');
    await tap('Unread (0)');
    expect(find.text('No unread notifications.'), findsOneWidget);
    await tap('Notifications');
    await tap('Updated');
    expect(find.text('Assigned to you, newest changes first'), findsOneWidget);
    await tap('Filters');
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tap('WEB');
    await tap('Apply');
    expect(service.inboxPrefs['Updated:Project'], 'WEB');
    expect(find.text('OPS-45'), findsNothing);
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
    await tap('Due by');
    expect(find.text('OPS-45'), findsOneWidget);
    await tap('Deadline');
    await tap('Next 7 days');
    await tap('Apply');
    expect(service.inboxPrefs['deadline'], 'Next 7 days');
    expect(find.text('WEB-118'), findsOneWidget);
    await tap('Due by');
    await tap('Reported by me');
    expect(find.text('No matching tickets.'), findsNothing);
    await tap('Filters');
    await tap('Include completed');
    await tap('Apply');
    expect(service.inboxPrefs['Reported by me:closed'], 'yes');
    expect(service.inboxPrefs['Updated:Project'], 'WEB');
  });
}
