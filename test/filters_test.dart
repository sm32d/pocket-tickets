import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jira_mobile/models/saved_filter.dart';
import 'package:jira_mobile/screens/search_screen.dart';
import 'package:jira_mobile/services/jira_api_service.dart';

Future<JiraApiService> _live(
  Future<http.Response> Function(http.Request) handler,
) async {
  FlutterSecureStorage.setMockInitialValues({
    'jira_site_url': 'example.atlassian.net',
    'jira_email': 'a@example.com',
    'jira_api_token': 'test-token',
  });
  final service = JiraApiService(client: MockClient(handler));
  await service.restoreSavedSession();
  return service;
}

http.Response _json(Object body) => http.Response(jsonEncode(body), 200);

Map<String, Object> _filter(String id, {bool favourite = false}) => {
      'id': id,
      'name': 'Filter $id',
      'jql': 'project = WEB',
      'favourite': favourite,
      'owner': {'displayName': 'Sam Tan'},
    };

Future<JiraApiService> _openSearch(WidgetTester tester) async {
  tester.view.physicalSize = const Size(400, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  FlutterSecureStorage.setMockInitialValues({});
  final service = JiraApiService();
  await service.connect(
      siteUrl: '', email: '', apiToken: '', useSampleData: true);
  await tester.pumpWidget(
    MaterialApp(home: SearchScreen(service: service, onSignIn: () {})),
  );
  await tester.pumpAndSettle();
  return service;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('saving a filter creates it, then stars it', () async {
    final calls = <String>[];
    final service = await _live((request) async {
      calls.add('${request.method} ${request.url.path}');
      if (request.method == 'POST') {
        expect(jsonDecode(request.body), {'name': 'Mine', 'jql': 'a = b'});
        return _json(_filter('7'));
      }
      return _json(_filter('7', favourite: true));
    });

    final saved = await service.saveFilter('Mine', 'a = b');
    expect(saved.starred, isTrue);
    await service.setFilterStarred(saved, false);
    expect(calls, [
      'POST /rest/api/3/filter',
      'PUT /rest/api/3/filter/7/favourite',
      'DELETE /rest/api/3/filter/7/favourite',
    ]);
  });

  test('a saved filter survives a refused star', () async {
    final service = await _live(
      (request) async => request.method == 'POST'
          ? _json(_filter('7'))
          : http.Response('', 403),
    );
    final saved = await service.saveFilter('Mine', 'a = b');
    expect(saved.id, '7');
    expect(saved.starred, isFalse);
  });

  test('a taken name is reported in Jira\'s words', () async {
    final service = await _live(
      (_) async => http.Response(
        jsonEncode({
          'errors': {'filterName': 'Filter with same name already exists.'},
        }),
        400,
      ),
    );
    expect(
      () => service.saveFilter('Mine', 'a = b'),
      throwsA(
        isA<JiraApiException>().having(
          (e) => e.message,
          'message',
          'Filter with same name already exists.',
        ),
      ),
    );
  });

  test('all filters are paged', () async {
    final asked = <Map<String, String>>[];
    final service = await _live((request) async {
      asked.add(request.url.queryParameters);
      final first = request.url.queryParameters['startAt'] == '0';
      return _json({
        'isLast': !first,
        'values': [_filter(first ? '1' : '2')],
      });
    });

    final page = await service.searchFilters('web');
    final next = await page.more!();
    expect(next.more, isNull);
    expect([page.first.id, next.first.id], ['1', '2']);
    expect(page.first.owner, 'Sam Tan');
    expect(asked.first['filterName'], 'web');
    expect(asked.first['isSubstringMatch'], 'true');
    expect(asked.last['startAt'], '1');
  });

  test('starred filters come by name', () async {
    final service = await _live(
      (_) async => _json([
        _filter('2', favourite: true),
        _filter('1', favourite: true),
      ]),
    );
    final starred = await service.fetchStarredFilters();
    expect(starred.map((SavedFilter f) => f.id), ['1', '2']);
  });

  testWidgets('Search fits large text with the keyboard up', (tester) async {
    await _openSearch(tester);
    tester.view.physicalSize = const Size(360, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.enterText(find.byType(TextField), 'login');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('sample comments made together get their own ids', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final service = JiraApiService();
    await service.connect(
        siteUrl: '', email: '', apiToken: '', useSampleData: true);
    var issue = (await service.fetchMyIssues()).first;
    issue = await service.addComment(issue, 'One');
    issue = await service.addComment(issue, 'Two');
    final ids = issue.comments.map((c) => c.id).toList();
    expect(ids.toSet(), hasLength(ids.length));
  });

  testWidgets('five starred filters show, and one runs', (tester) async {
    await _openSearch(tester);
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(5));

    await tester.tap(find.text('Open bugs'));
    await tester.pumpAndSettle();
    expect(find.text('WEB-123'), findsOneWidget);
    expect(find.text('SUP-78'), findsNothing);
    expect(find.byTooltip('Unstar Open bugs'), findsOneWidget);

    await tester.tap(find.byTooltip('Close filter'));
    await tester.pumpAndSettle();
    expect(find.text('Starred filters'), findsOneWidget);
  });

  testWidgets('any filter can be found, starred and run', (tester) async {
    final service = await _openSearch(tester);
    await tester.tap(find.text('All filters'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'support');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Star Support queue'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Unstar Support queue'), findsOneWidget);
    expect(
      (await service.fetchStarredFilters()).map((f) => f.name),
      contains('Support queue'),
    );

    await tester.tap(find.text('Support queue'));
    await tester.pumpAndSettle();
    expect(find.text('All filters'), findsNothing);
    expect(find.text('SUP-78'), findsOneWidget);
  });

  testWidgets('a search can be saved as a filter', (tester) async {
    final service = await _openSearch(tester);
    await tester.enterText(find.byType(TextField), 'login');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save filter'));
    await tester.pumpAndSettle();
    final name = find.widgetWithText(TextField, 'Filter name');

    // A taken name keeps the dialog, and what was typed.
    await tester.enterText(name, 'Website');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
        find.text('A filter with this name already exists.'), findsOneWidget);

    await tester.enterText(name, 'Login work');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Unstar Login work'), findsOneWidget);
    expect(find.text('Save filter'), findsNothing);

    final saved = (await service.fetchStarredFilters())
        .firstWhere((f) => f.name == 'Login work');
    expect((await service.runFilter(saved)).map((i) => i.key), ['WEB-123']);
  });
}
