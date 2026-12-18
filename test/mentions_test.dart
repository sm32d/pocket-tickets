import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jira_mobile/data/sample_issues.dart';
import 'package:jira_mobile/models/issue.dart';
import 'package:jira_mobile/models/mentions.dart';
import 'package:jira_mobile/screens/ticket_detail_screen.dart';
import 'package:jira_mobile/services/jira_api_service.dart';
import 'package:jira_mobile/widgets/mentions.dart';
import 'package:jira_mobile/widgets/rich_body.dart';

void main() {
  test('only picked names become mentions, longest first', () {
    final parts = splitMentions(
      '@Sam Lee and @Sam, not @Samuel or a@Sam',
      {'@Sam': '1', '@Sam Lee': '2'},
    );
    expect(
      [
        for (final p in parts)
          if (p.accountId != null) (p.text, p.accountId),
      ],
      [('@Sam Lee', '2'), ('@Sam', '1')],
    );
    expect(parts.map((p) => p.text).join(),
        '@Sam Lee and @Sam, not @Samuel or a@Sam');
  });

  test('live mode searches the ticket and posts a mention node', () async {
    FlutterSecureStorage.setMockInitialValues({
      'jira_site_url': 'https://x.atlassian.net',
      'jira_email': 'a@example.com',
      'jira_api_token': 'test-token',
    });
    Uri? searched;
    Map<String, dynamic>? posted;
    final service = JiraApiService(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/viewissue/search')) {
          searched = request.url;
          return http.Response(
            jsonEncode([
              {'accountId': '7', 'displayName': 'Priya Nair'},
              {'accountId': '8', 'displayName': 'Bot', 'accountType': 'app'},
              {'accountId': '9', 'displayName': 'Gone', 'active': false},
            ]),
            200,
          );
        }
        if (request.method == 'POST') {
          posted = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response('{}', 201);
        }
        return http.Response('', 500);
      }),
    );
    await service.restoreSavedSession();
    final issue = sampleIssues().first;

    final people = await service.searchPeople(issue, 'pri');
    expect(people.map((p) => p.accountId), ['7']);
    expect(searched!.queryParameters['issueKey'], issue.key);
    expect(searched!.queryParameters['query'], 'pri');

    await service.addComment(
      issue,
      'Hi @Priya Nair, look',
      mentions: {'@Priya Nair': '7'},
    );
    expect(((posted!['body'] as Map)['content'] as List).first['content'], [
      {'type': 'text', 'text': 'Hi '},
      {
        'type': 'mention',
        'attrs': {'id': '7', 'text': '@Priya Nair'},
      },
      {'type': 'text', 'text': ', look'},
    ]);
  });

  testWidgets('a mention read from Jira stands out', (tester) async {
    final text = extractText({
      'type': 'doc',
      'content': [
        {
          'type': 'paragraph',
          'content': [
            {'type': 'text', 'text': 'Hi '},
            {
              'type': 'mention',
              'attrs': {'id': '7', 'text': '@Priya Nair'},
            },
          ],
        },
      ],
    });
    await tester.pumpWidget(MaterialApp(
      home: Material(
        child: RichBody(text, service: JiraApiService(), attachments: const []),
      ),
    ));

    TextStyle? style;
    tester.widget<RichText>(find.byType(RichText)).text.visitChildren((span) {
      if (span is TextSpan && span.text == '@Priya Nair') style = span.style;
      return true;
    });
    expect(style?.backgroundColor, isNotNull);
    // No marker characters are left to be seen or copied.
    expect(find.text('Hi @Priya Nair', findRichText: true), findsOneWidget);
  });

  testWidgets('typing @ offers people and picking one fills the name in',
      (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({});
    final service = JiraApiService();
    await service.connect(
        siteUrl: '', email: '', apiToken: '', useSampleData: true);
    final issue = sampleIssues().first;
    await tester.pumpWidget(MaterialApp(
      home: TicketDetailScreen(
        service: service,
        issueKey: issue.key,
        initialIssue: issue,
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comment'));
    await tester.pumpAndSettle();

    final field = find.byType(TextField);
    await tester.enterText(field, 'Ask @pri');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'Priya Nair'));
    await tester.pumpAndSettle();

    final controller =
        tester.widget<TextField>(field).controller! as MentionController;
    expect(controller.text, 'Ask @Priya Nair ');
    expect(controller.mentions.keys, ['@Priya Nair']);
    // The strip has gone.
    expect(
      find.descendant(
        of: find.byType(MentionBar),
        matching: find.byType(ActionChip),
      ),
      findsNothing,
    );
    expect(service.draftMentions[issue.key], controller.mentions);
    expect(tester.takeException(), isNull);
  });
}
