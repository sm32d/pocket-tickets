import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jira_mobile/screens/search_screen.dart';
import 'package:jira_mobile/services/jira_api_service.dart';
import 'package:jira_mobile/services/search_history.dart';
import 'package:jira_mobile/widgets/issue_card.dart';

const _pause = Duration(milliseconds: 400);

Future<void> _open(WidgetTester tester, JiraApiService service) async {
  tester.view.physicalSize = const Size(400, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(home: SearchScreen(service: service, onSignIn: () {})),
  );
  await tester.pumpAndSettle();
}

Future<JiraApiService> _sample() async {
  FlutterSecureStorage.setMockInitialValues({});
  final service = JiraApiService();
  await service.connect(
      siteUrl: '', email: '', apiToken: '', useSampleData: true);
  return service;
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump(_pause);
  await tester.pumpAndSettle();
}

TextField _field(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField));

void main() {
  testWidgets('words are searched once typing pauses', (tester) async {
    await _open(tester, await _sample());
    await _type(tester, 'l');
    expect(find.byType(IssueCard), findsNothing);
    await _type(tester, 'login');
    expect(find.byType(IssueCard), findsWidgets);
    // Half-typed words are not worth remembering.
    expect(await SearchHistory.load(), isEmpty);

    await tester.tap(find.byType(IssueCard).first);
    await tester.pumpAndSettle();
    expect(await SearchHistory.load(), [(query: 'login', jql: false)]);
  });

  testWidgets('a recent search is offered while typing', (tester) async {
    final service = await _sample();
    await SearchHistory.add((query: 'login timeout', jql: false));
    await _open(tester, service);
    await _type(tester, 'logi');
    await tester.tap(find.widgetWithText(ListTile, 'login timeout'));
    await tester.pumpAndSettle();
    expect(_field(tester).controller!.text, 'login timeout');
  });

  testWidgets('JQL waits to be sent, in a field that grows', (tester) async {
    await _open(tester, await _sample());
    await _type(tester, 'login');
    await tester.tap(find.text('JQL'));
    await tester.pumpAndSettle();
    // Results from the other mode go.
    expect(find.byType(IssueCard), findsNothing);
    expect(_field(tester).maxLines, 5);
    expect(_field(tester).autocorrect, isFalse);
    expect(_field(tester).enableSuggestions, isFalse);

    await _type(tester, 'portal');
    expect(find.byType(IssueCard), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Search'));
    await tester.pumpAndSettle();
    expect(find.byType(IssueCard), findsWidgets);
  });

  testWidgets('closing a filter goes back to words', (tester) async {
    FlutterSecureStorage.setMockInitialValues({
      'jira_site_url': 'example.atlassian.net',
      'jira_email': 'a@example.com',
      'jira_api_token': 'test-token',
    });
    final service = JiraApiService(
      client: MockClient((request) async {
        final favourites = request.url.path.endsWith('/filter/favourite');
        return http.Response(
          jsonEncode(
            favourites
                ? [
                    {'id': '1', 'name': 'Mine', 'jql': 'project = WEB'},
                  ]
                : {'issues': <Object>[]},
          ),
          200,
        );
      }),
    );
    await service.restoreSavedSession();
    await _open(tester, service);

    await tester.tap(find.text('Mine'));
    await tester.pumpAndSettle();
    expect(_field(tester).maxLines, 5);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(_field(tester).maxLines, 1);
    expect(_field(tester).controller!.text, isEmpty);
  });
}
