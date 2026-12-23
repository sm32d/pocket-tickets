import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jira_mobile/models/issue.dart';
import 'package:jira_mobile/screens/search_screen.dart';
import 'package:jira_mobile/screens/ticket_detail_screen.dart';
import 'package:jira_mobile/screens/tickets_screen.dart';
import 'package:jira_mobile/services/jira_api_service.dart';
import 'package:jira_mobile/services/search_history.dart';
import 'package:jira_mobile/widgets/rich_body.dart';

Map<String, dynamic> _node(String type, [List<Object>? content]) =>
    {'type': type, if (content != null) 'content': content};

Map<String, dynamic> _text(String text, [String? href]) => {
      'type': 'text',
      'text': text,
      if (href != null)
        'marks': [
          {
            'type': 'link',
            'attrs': {'href': href},
          },
        ],
    };

Map<String, dynamic> _item(String text, [Map<String, dynamic>? nested]) =>
    _node('listItem', [
      _node('paragraph', [_text(text)]),
      if (nested != null) nested,
    ]);

Future<JiraApiService> _sample() async {
  final service = JiraApiService();
  await service.connect(
    siteUrl: '',
    email: '',
    apiToken: '',
    useSampleData: true,
  );
  return service;
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('lists keep their bullets, numbers and nesting', () {
    final text = extractText(
      _node('doc', [
        _node('bulletList', [
          _item('one', _node('orderedList', [_item('inner'), _item('next')])),
          _item('two'),
        ]),
      ]),
    );
    expect(text, '• one\n   1. inner\n   2. next\n• two');
  });

  testWidgets('links are tappable and tables keep their cells', (tester) async {
    final text = extractText(
      _node('doc', [
        _node('paragraph', [
          _text('See '),
          _text('the runbook', 'https://example.com/run'),
          _text(' or https://example.com/other.'),
        ]),
        _node('table', [
          _node('tableRow', [
            _node('tableHeader', [
              _node('paragraph', [_text('Name')]),
            ]),
            _node('tableCell', [
              _node('paragraph', [_text('Value')]),
            ]),
          ]),
        ]),
      ]),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body:
              RichBody(text, service: JiraApiService(), attachments: const []),
        ),
      ),
    );

    final linked = <String>[];
    final prose = tester.widget<Text>(find.textContaining('See '));
    prose.textSpan!.visitChildren((span) {
      if (span is TextSpan && span.recognizer != null) linked.add(span.text!);
      return true;
    });
    expect(linked, ['the runbook', 'https://example.com/other']);
    expect(find.byType(Table), findsOneWidget);
    expect(find.text('Value'), findsOneWidget);
  });

  testWidgets('a failed list offers Retry under its header', (tester) async {
    FlutterSecureStorage.setMockInitialValues({
      'jira_site_url': 'example.atlassian.net',
      'jira_email': 'a@example.com',
      'jira_api_token': 'test-token',
    });
    final service = JiraApiService(
      client: MockClient((request) async => http.Response('', 500)),
    );
    await service.restoreSavedSession();
    await tester.pumpWidget(
      MaterialApp(home: TicketsScreen(service: service, onSignIn: () {})),
    );
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('code inside a list keeps its own spacing', () {
    final text = extractText(
      _node('doc', [
        _node('bulletList', [
          _node('listItem', [
            _node('paragraph', [_text('run')]),
            _node('codeBlock', [_text('a\n\n  b')]),
          ]),
        ]),
      ]),
    );
    expect(text, contains('${codeStart}a\n\n  b$codeEnd'));
  });

  test('a move says which fields it needs', () async {
    FlutterSecureStorage.setMockInitialValues({
      'jira_site_url': 'example.atlassian.net',
      'jira_email': 'a@example.com',
      'jira_api_token': 'test-token',
    });
    Map<String, dynamic> to(String name) => {
          'name': name,
          'statusCategory': {'key': 'done'},
        };
    final service = JiraApiService(
      client: MockClient(
        (request) async => http.Response(
          jsonEncode({
            'transitions': [
              {
                'to': to('Done'),
                'fields': {
                  'resolution': {
                    'required': true,
                    'allowedValues': [
                      {'id': '1', 'name': 'Fixed'},
                    ],
                  },
                },
              },
              {
                'to': to('Rejected'),
                'fields': {
                  'customfield_1': {'required': true, 'name': 'Reason'},
                },
              },
            ],
          }),
          200,
        ),
      ),
    );
    await service.restoreSavedSession();
    final moves = await service.fetchTransitions('A-1');
    expect(moves.first.resolutions, {'1': 'Fixed'});
    expect(moves.first.needs, isEmpty);
    expect(moves.last.needs, ['Reason']);
    expect(moves.last.closes, isTrue);
  });

  testWidgets('closing a ticket asks first', (tester) async {
    _tall(tester);
    final service = await _sample();
    final issue = (await service.fetchMyIssues()).first;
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

    await tester.tap(find.byType(ActionChip));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, 'Done'));
    await tester.pumpAndSettle();
    expect(find.text('Move to Done?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect((await service.fetchIssue(issue.key)).status, issue.status);

    // The tall viewport already shows the composer.
    expect(find.byType(FloatingActionButton), findsNothing);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
      isTrue,
    );
  });

  testWidgets('searches are remembered and can be cleared', (tester) async {
    _tall(tester);
    final service = await _sample();
    await tester.pumpWidget(
      MaterialApp(home: SearchScreen(service: service, onSignIn: () {})),
    );
    await tester.enterText(find.byType(TextField), 'zzz-nothing');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.textContaining('No tickets found.'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'zzz-nothing'), findsOneWidget);
    expect(await SearchHistory.load(), [(query: 'zzz-nothing', jql: false)]);
  });
}
