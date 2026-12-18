import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jira_mobile/screens/ticket_detail_screen.dart';
import 'package:jira_mobile/services/jira_api_service.dart';
import 'package:material_ui/material_ui.dart';

Future<JiraApiService> _sampleService() async {
  FlutterSecureStorage.setMockInitialValues({});
  final service = JiraApiService();
  await service.connect(
    siteUrl: '',
    email: '',
    apiToken: '',
    useSampleData: true,
  );
  return service;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a ticket opened again shows at once, not after the loader', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = await _sampleService();
    final first = (await service.fetchMyIssues()).first;
    Widget screen() => MaterialApp(
          home: TicketDetailScreen(
            service: service,
            issueKey: first.key,
            initialIssue: first,
          ),
        );

    // First time: the loader is held, so the fields are not there yet.
    await tester.pumpWidget(screen());
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Due date'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Due date'), findsOneWidget);

    // Away and back.
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    expect(service.cachedTicket(first.key), isNotNull);
    await tester.pumpWidget(screen());
    // The very first frame already has the fields, with no loader.
    expect(find.text('Due date'), findsOneWidget);
    await tester.pumpAndSettle();
  });

  test('only the last 20 tickets are kept, and signing out drops them',
      () async {
    final service = await _sampleService();
    final issue = (await service.fetchMyIssues()).first;
    final cached = (
      issue: issue,
      transitions: <Transition>[],
      priorities: <PriorityChoice>[],
      hidden: <String>{},
      order: <String>[],
      showTip: false,
    );
    for (var i = 0; i < 25; i++) {
      service.cacheTicket('T-$i', cached);
    }
    expect(service.cachedTicket('T-0'), isNull);
    expect(service.cachedTicket('T-4'), isNull);
    expect(service.cachedTicket('T-5'), isNotNull);
    expect(service.cachedTicket('T-24'), isNotNull);

    service.trimMemory();
    expect(service.cachedTicket('T-24'), isNull);

    service.cacheTicket('T-1', cached);
    await service.signOut();
    expect(service.cachedTicket('T-1'), isNull);
  });
}
