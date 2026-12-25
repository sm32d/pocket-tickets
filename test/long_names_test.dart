import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jira_mobile/data/sample_issues.dart';
import 'package:jira_mobile/screens/ticket_detail_screen.dart';
import 'package:jira_mobile/services/jira_api_service.dart';

const _long = 'Pending Deployment to Production After Sign Off';

class _LongStatusService extends JiraApiService {
  @override
  Future<List<Transition>> fetchTransitions(String key) async =>
      const [Transition(_long), Transition('Done', category: 'done')];
}

void main() {
  testWidgets('a long status name fits on a narrow phone', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final service = _LongStatusService();
    await service.connect(
        siteUrl: '', email: '', apiToken: '', useSampleData: true);
    final issue = sampleIssues().first.copyWith(status: _long);
    await service.transitionIssue(issue, _long, transitionId: "");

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

    // A layout overflow is reported as a test exception.
    expect(tester.takeException(), isNull);
    expect(find.byType(ActionChip), findsOneWidget);
  });
}
