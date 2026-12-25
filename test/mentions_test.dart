import 'dart:convert';

import 'package:flutter/services.dart';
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
import 'package:jira_mobile/widgets/open_from.dart';
import 'package:jira_mobile/widgets/rich_body.dart';

void main() {
  testWidgets(
      'composer reveals from the field, reverses and respects reduced motion',
      (tester) async {
    tester.view.physicalSize = const Size(390, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({});
    final service = JiraApiService();
    await service.connect(
        siteUrl: '', email: '', apiToken: '', useSampleData: true);
    final issue = (await service.fetchMyIssues()).first;
    await tester.pumpWidget(MaterialApp(
        home: TicketDetailScreen(
            service: service, issueKey: issue.key, initialIssue: issue)));
    await tester.pumpAndSettle();

    final expand = find.byTooltip('Write in full screen');
    await Scrollable.ensureVisible(tester.element(expand), alignment: 0.25);
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.byTooltip('Attach to comment'), findsOneWidget);
    expect(find.byTooltip('Bold'), findsNothing);
    expect(find.byTooltip('Post comment'), findsNothing);
    final field = find.byType(TextField);
    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Bold'), findsOneWidget);
    tester.widget<TextField>(field).focusNode!.unfocus();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Bold'), findsNothing);
    await tester.enterText(field, 'Ready for review');
    await tester.pumpAndSettle();
    final focus = tester.widget<TextField>(field).focusNode!;
    final start = tester.getRect(field);
    await tester.tap(expand);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    final reveal = tester.widget<PageReveal>(find.byType(PageReveal));
    expect(reveal.origin.contains(start.center), isTrue);
    expect(reveal.animation.value, closeTo(0.5, 0.05));
    expect(focus.hasFocus, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(reveal.animation.value, lessThan(0.5));
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isTrue);
    focus.unfocus();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Post comment'), findsOneWidget);
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
        tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpAndSettle();
    await tester.tap(expand);
    await tester.pump();
    expect(
        tester.widget<PageReveal>(find.byType(PageReveal)).animation.value, 1);
    await tester.tap(find.byTooltip('Return to ticket'));
    await tester.pump();
    expect(find.byType(PageReveal), findsNothing);
    expect(find.text('Ready for review'), findsOneWidget);
  });

  test('mixed marks and bullet items preserve picked mentions', () {
    final c = MentionController(text: 'hello @Alex\n• item\n• more');
    c.selection = const TextSelection(baseOffset: 0, extentOffset: 5);
    c.toggle(1);
    c.toggle(2);
    final blocks = commentBlocks(c.text, c.formats, {'@Alex': '7'});
    expect(blocks.last['type'], 'bulletList');
    expect(blocks.last['content'], hasLength(2));
    expect(blocks.first['content'][0]['marks'], [
      {'type': 'strong'},
      {'type': 'em'}
    ]);
    expect(blocks.first['content'][2]['type'], 'mention');
    c.clear();
    c.toggle(8);
    c.value = const TextEditingValue(
        text: 'new', selection: TextSelection.collapsed(offset: 3));
    expect(c.formats, '888');
    c.dispose();
  });

  testWidgets('stage a file, remove it and post a formatted sample comment',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    final service = JiraApiService();
    await service.connect(
        siteUrl: '', email: '', apiToken: '', useSampleData: true);
    final issue = (await service.fetchMyIssues()).first;
    await tester.pumpWidget(MaterialApp(
        home: TicketDetailScreen(
            service: service, issueKey: issue.key, initialIssue: issue)));
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      await tester.ensureVisible(find.text(label).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await tap('Comment');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('jira_mobile/files'),
        (call) async => {'name': 'evidence.png', 'bytes': Uint8List(12000)});
    final field = find.byType(TextField);
    await tester.enterText(field, 'Testing the update');
    final controller = tester.widget<TextField>(field).controller!;
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 7);
    await tester.pumpAndSettle();
    Future<void> tool(String label) async {
      await tester.ensureVisible(find.byTooltip(label));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(label));
      await tester.pumpAndSettle();
    }

    await tool('Bold');
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();
    await tool('Write in full screen');
    tester.view.viewInsets = const FakeViewPadding(bottom: 310);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.byTooltip('Bold')).dy, lessThan(490));
    expect(find.text('Add comment'), findsOneWidget);
    expect(controller.selection,
        const TextSelection(baseOffset: 0, extentOffset: 7));
    await tool('Attach to comment');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Write in full screen'), findsOneWidget);
    expect(find.text('evidence.png'), findsOneWidget);
    expect(controller.text, 'Testing the update');
    await tool('Write in full screen');
    await tool('Return to ticket');
    expect(find.text('Testing the update'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Post comment'));
    await tester.pumpAndSettle();
    expect((await service.fetchIssue(issue.key)).attachments.length,
        issue.attachments.length);
    await tool('Remove file');
    expect(find.text('evidence.png'), findsNothing);
    await tool('Attach to comment');
    await tool('Write in full screen');
    await tap('Post');
    expect(find.byTooltip('Return to ticket'), findsNothing);
    final updated = await service.fetchIssue(issue.key);
    expect(updated.attachments.last.filename, 'evidence.png');
    expect(updated.comments.last.body, contains('evidence.png'));
    expect(updated.comments.last.body, contains('Testing'));
    expect(updated.comments.last.document!['content'][1]['type'], 'mediaGroup');
    expect(updated.comments.last.document!['content'][2]['content'][0]['text'],
        'the update');
    expect(service.drafts[issue.key], isNull);
    expect(service.pendingFiles[issue.key], isEmpty);
  });

  testWidgets('file pages, own comment corrections and confirmed deletion',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = JiraApiService();
    await service.connect(
        siteUrl: '', email: '', apiToken: '', useSampleData: true);
    var issue = (await service.fetchMyIssues()).first;
    for (var n = 1; n <= 5; n++) {
      await service.uploadAttachment(issue, 'page$n.txt', Uint8List(10));
    }
    issue = await service.fetchIssue(issue.key);
    issue = await service.changeComment(issue, issue.comments[1], {
      'type': 'doc',
      'version': 1,
      'content': [
        {
          'type': 'paragraph',
          'content': [
            {
              'type': 'mention',
              'attrs': {'id': 'sample-other', 'text': '@Priya'}
            },
            {'type': 'text', 'text': 'I checked the '},
            {
              'type': 'text',
              'text': 'login fix',
              'marks': [
                {'type': 'strong'}
              ]
            },
            {'type': 'text', 'text': ' on a slow connection. It works now.'},
          ]
        },
        {
          'type': 'mediaGroup',
          'content': [
            {
              'type': 'media',
              'attrs': {
                'type': 'file',
                'id': 'sample-file',
                'alt': 'login-check.png'
              }
            }
          ]
        }
      ]
    });
    await tester.pumpWidget(MaterialApp(
        home: TicketDetailScreen(
            service: service, issueKey: issue.key, initialIssue: issue)));
    await tester.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await Scrollable.ensureVisible(tester.element(f.first), alignment: 0.45);
      await tester.pumpAndSettle();
      await tester.tap(f.first);
      await tester.pumpAndSettle();
    }

    expect(find.text('1–4 of 7'), findsOneWidget);
    await tap(find.byTooltip('Next attachments'));
    expect(find.text('5–7 of 7'), findsOneWidget);
    await tap(find.byTooltip('Previous attachments'));
    await tap(find.byTooltip('Attachment actions'));
    await tap(find.text('Delete attachment'));
    await tap(find.text('Delete'));
    expect((await service.fetchIssue(issue.key)).attachments, hasLength(6));
    await tap(find.byTooltip('Comment actions'));
    await tap(find.text('Edit comment'));
    expect(find.byType(TextFormField), findsOneWidget);
    final editor = tester
        .widget<TextFormField>(find.byType(TextFormField))
        .controller! as MentionController;
    expect(editor.styleAt(15), 1);
    expect(find.text('login-check.png'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 310);
    await tester.enterText(find.byType(TextFormField), 'Corrected sample');
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(find.text('Save changes')).dy, lessThan(510));
    await tap(find.byTooltip('Close'));
    await tap(find.text('Keep editing'));
    expect(find.text('Corrected sample'), findsOneWidget);
    tester.view.resetViewInsets();
    await tap(find.text('Save changes'));
    final saved =
        (await service.fetchIssue(issue.key)).comments[1].document!['content'];
    expect(saved[0]['content'][1]['text'], 'Corrected sample');
    expect(saved[0]['content'][0]['attrs']['id'], 'sample-other');
    expect(saved[1]['content'][0]['attrs']['id'], 'sample-file');
    await tap(find.byTooltip('Comment actions'));
    await tap(find.text('Delete comment'));
    await tap(find.text('Delete'));
    expect((await service.fetchIssue(issue.key)).comments, hasLength(2));
  });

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
    await tester.tap(find.byTooltip('Write in full screen'));
    await tester.pumpAndSettle();
    await tester.enterText(field, 'Ask @pri');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'Priya Nair'));
    await tester.pumpAndSettle();

    final controller =
        tester.widget<TextField>(field).controller! as MentionController;
    await tester.tap(find.byTooltip('Return to ticket'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller, same(controller));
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
