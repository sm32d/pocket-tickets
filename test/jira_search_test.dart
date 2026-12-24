import 'package:flutter/services.dart';
import 'package:jira_mobile/services/field_prefs.dart';
import 'package:jira_mobile/services/search_history.dart';
import 'dart:convert';

import 'package:jira_mobile/models/issue.dart';
import 'package:jira_mobile/data/sample_issues.dart';
import 'package:material_ui/material_ui.dart';
import 'package:jira_mobile/screens/ticket_detail_screen.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jira_mobile/services/jira_api_service.dart';

Map<String, dynamic> _issue(String key) => {
      'key': key,
      'fields': {
        'project': {'key': key.split('-').first},
      },
    };

http.Response _issues(List<String> keys) => http.Response(
      jsonEncode({'issues': keys.map(_issue).toList()}),
      200,
    );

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

String _jql(http.Request request) => request.url.queryParameters['jql'] ?? '';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'account switch forgets projects, previews, opened files and saved issues',
      () async {
    const channel = MethodChannel('jira_mobile/files');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var clears = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'clear') clears++;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    var previews = 0;
    final queries = <String>[];
    final service = await _live((r) async {
      if (r.url.path.contains('/thumbnail/')) {
        return http.Response('preview${++previews}', 200);
      }
      if (r.url.path.endsWith('/jql')) {
        queries.add(_jql(r));
        return _issues(['WEB-7']);
      }
      return http.Response(jsonEncode(_issue('WEB-7')), 200);
    });
    await service.fetchIssue('WEB-7');
    await service.searchIssues('words');
    await service.thumbnail('42');
    await service.connect(
        siteUrl: 'example.atlassian.net',
        email: 'another@example.com',
        apiToken: 'test',
        useSampleData: false);
    expect(clears, 1);
    expect(service.savedIssue('WEB-7'), isNull);
    queries.clear();
    await service.searchIssues('7');
    expect(queries.any((q) => q.contains('WEB-7')), isFalse);
    await service.thumbnail('42');
    expect(previews, 2);
    await service.setMockMode(true);
    await expectLater(
        service.thumbnail('42'), throwsA(isA<JiraApiException>()));
  });

  test('Inbox sends open and date filters without assignee display names',
      () async {
    final service = await _live((r) async {
      expect(_jql(r), contains('statusCategory != Done'));
      expect(_jql(r), contains('updated >= -3d'));
      expect(_jql(r), isNot(contains('Example Person')));
      return _issues([]);
    });
    service.inboxPrefs.addAll({
      'Reported by me:days': '3',
      'Reported by me:Assignee': 'Example Person'
    });
    await service.inbox('Reported by me');
  });

  test('verified account changes clear data, equivalent origins retain it',
      () async {
    var status = 200;
    final service = await _live((r) async => http.Response('{}', status));
    Future<void> login(String site) => service.connect(
        siteUrl: site,
        email: 'A@EXAMPLE.COM',
        apiToken: 'test',
        useSampleData: false);
    await service.saveDraft('WEB-21', 'draft');
    await service.togglePin('WEB-21');
    await FieldPrefs.save({'custom:Team'});
    await FieldPrefs.markTipSeen();
    await SearchHistory.add((query: 'test', jql: false));
    for (final site in [
      'EXAMPLE.atlassian.net/',
      'https://example.atlassian.net:443/path'
    ]) {
      await login(site);
      expect(service.drafts['WEB-21'], 'draft');
      expect(service.pinned('WEB-21'), isTrue);
    }
    for (final site in ['https:///missing', 'example.net@other.test']) {
      await expectLater(login(site), throwsA(isA<JiraApiException>()));
    }
    status = 401;
    await expectLater(login('other.test'), throwsA(isA<JiraApiException>()));
    expect(service.drafts, isNotEmpty);
    status = 200;
    await login('other.test');
    expect(service.siteUrl, 'https://other.test');
    expect(service.drafts, isEmpty);
    expect(service.pinned('WEB-21'), isFalse);
    expect(await FieldPrefs.load(), isEmpty);
    expect(await FieldPrefs.tipSeen(), isFalse);
    expect(await SearchHistory.load(), isEmpty);
  });

  test('status submits selected ID directly and rejects a redirect', () async {
    final service = await _live((r) async {
      expect(r.method, 'POST');
      expect(r.followRedirects, isFalse);
      expect(jsonDecode(r.body)['transition']['id'], '2');
      return http.Response('', 303);
    });
    await expectLater(
        service.transitionIssue(sampleIssues().first, 'Done',
            transitionId: '2'),
        throwsA(isA<JiraApiException>()));
  });
  test('inbox pins survive restore and mentions use account IDs across pages',
      () async {
    final service = await _live((request) async {
      if (request.url.path.endsWith('/myself')) {
        return http.Response('{"accountId":"me"}', 200);
      }
      final later = request.url.queryParameters.containsKey('nextPageToken');
      final doc = {
        'type': 'doc',
        'content': [
          {
            'type': 'mention',
            'attrs': {'id': later ? 'me' : 'other', 'text': '@Alex'}
          }
        ]
      };
      return http.Response(
          jsonEncode({
            if (!later) 'nextPageToken': 'more',
            'issues': [
              {
                'key': 'WEB-123',
                'fields': {
                  'comment': {
                    'comments': [
                      {'body': doc}
                    ]
                  }
                }
              }
            ]
          }),
          200);
    });
    final page = await service.inbox('Mentions');
    expect(page, isEmpty);
    expect((await page.more!()).single.key, 'WEB-123');
    await service.togglePin('WEB-123');
    final restored = JiraApiService();
    await restored.restoreSavedSession();
    expect(restored.pinned('WEB-123'), isTrue);
    await restored.setMockMode(true);
    expect(restored.pinned('WEB-123'), isFalse);
    await restored.setMockMode(false);
    await restored.signOut();
    expect(restored.pinned('WEB-123'), isFalse);
  });

  test(
      'offline copies and drafts restore, isolate samples and clear on sign out',
      () async {
    final service = await _live((request) async =>
        http.Response(jsonEncode(_issue(request.url.pathSegments.last)), 200));
    for (var i = 1; i <= 21; i++) {
      await service.fetchIssue('WEB-$i');
    }
    service.draftMentions['WEB-21'] = {'@Alex': 'a'};
    await service.saveDraft('WEB-21', '@Alex check', uncertain: true);
    final restored =
        JiraApiService(client: MockClient((_) async => http.Response('', 403)));
    await restored.restoreSavedSession();
    final recent = await restored.inbox('Recent');
    expect(recent.length, 20);
    expect(recent.first.key, 'WEB-21');
    expect(restored.savedIssue('WEB-1'), isNull);
    expect(restored.drafts['WEB-21'], '@Alex check');
    expect(restored.draftMentions['WEB-21']?['@Alex'], 'a');
    expect(restored.uncertainPosts, contains('WEB-21'));
    await restored.setMockMode(true);
    expect(restored.drafts, isEmpty);
    expect(await restored.inbox('Recent'), isEmpty);
    await restored.setMockMode(false);
    expect(restored.savedAt('WEB-21'), isNotNull);
    await expectLater(
        restored.fetchIssue('WEB-21'), throwsA(isA<JiraApiException>()));
    expect(restored.savedIssue('WEB-21'), isNull);
    await restored.saveDraft('WEB-21', '');
    expect(restored.uncertainPosts, isEmpty);
    await restored.signOut();
    expect(await restored.inbox('Recent'), isEmpty);
    expect(await const FlutterSecureStorage().read(key: 'offline_recent_v1'),
        isNull);
    expect(await const FlutterSecureStorage().read(key: 'offline_drafts_v1'),
        isNull);
  });

  testWidgets(
      'offline details can draft without posting and recover on refresh',
      (tester) async {
    final service = await _live(
        (request) async => http.Response(jsonEncode(_issue('WEB-7')), 200));
    await service.fetchIssue('WEB-7');
    await service.saveDraft('WEB-7', 'unfinished');
    var online = false;
    final restored = JiraApiService(client: MockClient((request) async {
      expect(request.method, 'GET');
      if (!online) throw http.ClientException('offline');
      return http.Response(jsonEncode(_issue('WEB-7')), 200);
    }));
    await restored.restoreSavedSession();
    await tester.pumpWidget(MaterialApp(
        home: TicketDetailScreen(
            service: restored,
            issueKey: 'WEB-7',
            initialIssue: (await restored.inbox('Recent')).single)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Saved copy'), findsOneWidget);
    expect(find.text('unfinished'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'edited offline');
    await tester.pumpAndSettle();
    expect(restored.drafts['WEB-7'], 'edited offline');
    await tester.ensureVisible(find.text('Refresh'));
    await tester.pumpAndSettle();
    online = true;
    await tester.tap(find.text('Refresh'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Saved copy'), findsNothing);
    expect(find.text('edited offline'), findsOneWidget);
  });

  for (final failPage in [false, true]) {
    test(
        'comment pages start from zero and preserve partial status on failure: $failPage',
        () async {
      Map<String, dynamic> comment(int id) =>
          {'id': '$id', 'body': 'reply $id'};
      final offsets = <int>[];
      final service = await _live((request) async {
        if (request.url.path.endsWith('/comment')) {
          final offset = int.parse(request.url.queryParameters['startAt']!);
          offsets.add(offset);
          if (failPage && offset == 2) return http.Response('', 503);
          return http.Response(
              jsonEncode({
                'total': 3,
                'startAt': offset,
                'comments':
                    offset == 0 ? [comment(1), comment(2)] : [comment(3)]
              }),
              200);
        }
        return http.Response(
            jsonEncode({
              'key': 'WEB-1',
              'fields': {
                'comment': {
                  'total': 3,
                  'startAt': 2,
                  'comments': [comment(3)]
                }
              }
            }),
            200);
      });
      final issue = await service.fetchIssue('WEB-1');
      expect(offsets, [0, 2]);
      expect(issue.commentCount, 3);
      expect(issue.incompleteComments, failPage);
      expect(
          issue.comments.map((c) => c.id), failPage ? ['3'] : ['1', '2', '3']);
    });
  }

  test('notification activity uses Jira identities and stable per-change IDs',
      () async {
    final now = DateTime.now().toUtc().toIso8601String();
    final actor = {'accountId': 'other', 'displayName': 'Casey'};
    final service = await _live((request) async {
      if (request.url.path.endsWith('/myself')) {
        return http.Response('{"accountId":"me"}', 200);
      }
      expect(request.url.queryParameters['expand'], 'changelog');
      expect(_jql(request), isNot(contains('watcher')));
      return http.Response(
          jsonEncode({
            'issues': [
              {
                'key': 'WEB-7',
                'id': '7',
                'fields': {
                  'assignee': {'accountId': 'me'},
                  'comment': {
                    'comments': [
                      {
                        'id': '42',
                        'author': actor,
                        'created': now,
                        'body': {
                          'type': 'doc',
                          'content': [
                            {
                              'type': 'mention',
                              'attrs': {'id': 'me', 'text': '@Alex'}
                            }
                          ]
                        }
                      },
                      {
                        'id': '43',
                        'author': actor,
                        'created': now,
                        'body': 'Hi'
                      },
                    ]
                  },
                  'attachment': [
                    {
                      'id': '9',
                      'filename': 'photo.png',
                      'author': actor,
                      'created': now
                    }
                  ],
                },
                'changelog': {
                  'histories': [
                    {
                      'id': '12',
                      'author': actor,
                      'created': now,
                      'items': [
                        for (final field in [
                          'status',
                          'priority',
                          'assignee',
                          'duedate',
                          'labels'
                        ])
                          {
                            'fieldId': field,
                            'to': 'me',
                            'fromString': 'Before',
                            'toString': 'After'
                          }
                      ]
                    }
                  ]
                }
              }
            ]
          }),
          200);
    });
    final events = (await service.inbox('Notifications')).events;
    expect(events.map((e) => e.kind).toSet(), {
      'Status',
      'Priority',
      'Assignments',
      'Labels',
      'Due date',
      'Mentions',
      'Comments',
      'Attachments'
    });
    expect(events.map((e) => e.id).toSet().length, 8);
    expect(events.first.actor.displayName, 'Casey');
    service.readEvents.add(events.first.id);
    service.inboxPrefs['event:Status'] = 'no';
    await service.saveInbox();
    final restored = JiraApiService();
    await restored.restoreSavedSession();
    expect(restored.readEvents, contains(events.first.id));
    expect(restored.inboxPrefs['event:Status'], 'no');
    await restored.setMockMode(true);
    expect(restored.readEvents, isEmpty);
    expect(restored.inboxPrefs, isEmpty);
    await restored.setMockMode(false);
    expect(restored.readEvents, contains(events.first.id));
    await restored.signOut();
    expect(await const FlutterSecureStorage().read(key: 'inbox_preferences_v1'),
        isNull);
  });

  test('deadline windows follow calendar boundaries and custom dates',
      () async {
    final service = await _live((request) async {
      expect(_jql(request), contains('duedate <= "2030-01-10"'));
      expect(_jql(request), isNot(contains('duedate >=')));
      return _issues([]);
    });
    final day = DateTime(2026, 12, 31, 20);
    expect(service.dueWindow(day).to, DateTime(2026, 12, 31));
    service.inboxPrefs['deadline'] = 'This week';
    expect(service.dueWindow(day).to, DateTime(2027, 1, 3));
    service.inboxPrefs['deadline'] = 'Overdue';
    expect(service.dueWindow(day).from, isNull);
    expect(service.dueWindow(day).to, DateTime(2026, 12, 30));
    service.inboxPrefs['deadline'] = '2030-01-10';
    service.inboxPrefs['overdue'] = 'yes';
    await service.inbox('Due by');
  });

  test(
      'failed text lookup preserves key matches except on authentication failure',
      () async {
    var status = 503;
    final service = await _live((r) async => _jql(r).startsWith('key =')
        ? _issues(['WEB-7'])
        : http.Response('', status));
    expect((await service.searchIssues('WEB-7')).single.key, 'WEB-7');
    status = 401;
    await expectLater(
        service.searchIssues('WEB-7'),
        throwsA(isA<JiraApiException>()
            .having((e) => e.statusCode, 'status', 401)));
    expect(
        service.linkedKey('See https://example.atlassian.net/browse/WEB-7).'),
        'WEB-7');
  });

  test('saved edits survive expired credentials but not lost access', () async {
    var status = 200;
    final service = await _live(
        (r) async => http.Response(jsonEncode(_issue('WEB-7')), status));
    final issue = await service.fetchIssue('WEB-7');
    await service.setDueDate(issue, DateTime(2030, 1, 2));
    status = 401;
    await expectLater(
        service.fetchIssue('WEB-7'), throwsA(isA<JiraApiException>()));
    expect(service.savedIssue('WEB-7')!.dueDate!.day, 2);
    status = 403;
    await expectLater(
        service.fetchIssue('WEB-7'), throwsA(isA<JiraApiException>()));
    expect(service.savedIssue('WEB-7'), isNull);
  });

  test('invalid field preferences fall back eagerly', () async {
    FlutterSecureStorage.setMockInitialValues(
        {'hidden_ticket_fields': '[1]', 'ticket_field_order': '{'});
    expect(await FieldPrefs.load(), isEmpty);
    expect(await FieldPrefs.loadOrder(), isEmpty);
  });

  test('files cannot split a list prefix or a picked mention', () async {
    late List blocks;
    final service = await _live((r) async {
      if (r.method == 'POST') blocks = jsonDecode(r.body)['body']['content'];
      return http.Response(jsonEncode(_issue('WEB-7')), 200);
    });
    for (final at in [1, 2, 4]) {
      await service.addComment(sampleIssues().first, '• @Sam Lee', mentions: {
        '@Sam Lee': 'me'
      }, files: const [
        Attachment(id: '42', filename: 'note.txt', sizeBytes: 3)
      ], fileOffsets: {
        'uploaded:42': at
      });
      expect(blocks.last['type'], 'bulletList');
      expect(jsonEncode(blocks.last), contains('"type":"mention"'));
    }
  });

  for (final mode in ['native', 'missing', 'rejected', 'uncertain']) {
    test('comment media $mode', () async {
      const uuid = '12345678-1234-1234-1234-123456789abc';
      final posts = <List>[];
      final service = await _live((request) async {
        if (request.url.path.endsWith('/content/42')) {
          expect(request.followRedirects, isFalse);
          return mode == 'missing'
              ? http.Response('', 200)
              : http.Response('', 303, headers: {
                  'location':
                      Uri.https('api.media.atlassian.com', '/file/$uuid/binary')
                          .toString()
                });
        }
        if (request.method == 'POST') {
          posts.add(jsonDecode(request.body)['body']['content']);
          if (mode == 'uncertain') return http.Response('', 503);
          if (mode == 'rejected' && posts.length == 1) {
            return http.Response('', 400);
          }
          return http.Response('{}', 201);
        }
        return http.Response(jsonEncode(_issue('WEB-7')), 200);
      });
      final submit = service
          .addComment(sampleIssues().first, 'Hi', formats: '11', files: const [
        Attachment(
            id: '42',
            filename: 'shot.png',
            sizeBytes: 3,
            mimeType: 'image/png',
            width: 400,
            height: 800)
      ]);
      if (mode == 'uncertain') {
        await expectLater(submit, throwsA(isA<JiraApiException>()));
      } else {
        await submit;
      }
      expect(posts.length, mode == 'rejected' ? 2 : 1);
      expect(posts.first.first['content'][0]['marks'][0]['type'], 'strong');
      if (mode != 'missing') {
        expect(posts.first.last['type'], 'mediaSingle');
        final attrs = posts.first.last['content'][0]['attrs'];
        expect(attrs['id'], uuid);
        expect(attrs['height'], 800);
      }
      if (mode == 'missing' || mode == 'rejected') {
        final node = posts.last.last['content'][0];
        expect(node['text'], 'shot.png');
        expect(node['marks'][0]['attrs']['href'],
            endsWith('/attachment/content/42'));
      }
    });
  }

  test('only direct mentions survive on unrelated tickets', () async {
    final service = await _live((request) async {
      if (request.url.path.endsWith('/myself')) {
        return http.Response('{"accountId":"me"}', 200);
      }
      return http.Response(
          jsonEncode({
            'issues': [
              {
                'key': 'ABC-4',
                'fields': {
                  'created': DateTime.now().toIso8601String(),
                  'description': {
                    'type': 'doc',
                    'content': [
                      {
                        'type': 'mention',
                        'attrs': {'id': 'me'}
                      }
                    ]
                  },
                  'assignee': {'accountId': 'other'},
                  'reporter': {'accountId': 'other'},
                  'comment': {
                    'comments': [
                      {'id': '9', 'body': 'unrelated'},
                      for (final id in ['me', 'other'])
                        {
                          'id': id,
                          'body': {
                            'type': 'doc',
                            'content': [
                              {
                                'type': 'mention',
                                'attrs': {'id': id, 'text': '@Alex'}
                              }
                            ]
                          }
                        }
                    ]
                  }
                }
              }
            ]
          }),
          200);
    });
    final events = (await service.inbox('Notifications')).events;
    expect(events.map((e) => e.kind), ['Mentions', 'Mentions']);
    expect(events.first.id, endsWith(':c:me'));
  });

  test('own comment edits and deletes and file removal use the right endpoints',
      () async {
    final calls = <String>[];
    final service = await _live((request) async {
      if (request.url.path.endsWith('/myself')) {
        return http.Response('{"accountId":"sample-me"}', 200);
      }
      calls.add('${request.method} ${request.url.path}');
      return http.Response('', 200);
    });
    await service.resolveAccount();
    final issue = sampleIssues().first;
    final mine = issue.comments[1];
    final edited = await service.changeComment(issue, mine, {
      'type': 'doc',
      'version': 1,
      'content': [
        {
          'type': 'paragraph',
          'content': [
            {'type': 'text', 'text': 'Corrected'}
          ]
        }
      ]
    });
    expect(edited.comments[1].body, 'Corrected');
    await service.changeComment(edited, mine, null);
    await service.removeAttachment(
        edited,
        const Attachment(
            id: '31', filename: 'test', sizeBytes: 3, authorId: 'sample-me'));
    await expectLater(service.changeComment(issue, issue.comments.first, null),
        throwsA(isA<JiraApiException>()));
    expect(calls, [
      'PUT /rest/api/3/issue/WEB-123/comment/c2',
      'DELETE /rest/api/3/issue/WEB-123/comment/c2',
      'DELETE /rest/api/3/attachment/31'
    ]);
  });

  test('finds a ticket by its key, ahead of tickets that mention it', () async {
    final service = await _live((request) async {
      return _jql(request) == 'key = "WEB-7"'
          ? _issues(['WEB-7'])
          : _issues(['WEB-9', 'WEB-7']);
    });
    final found = await service.searchIssues('web-7');
    expect(found.map((i) => i.key), ['WEB-7', 'WEB-9']);
  });

  test('a key that does not exist is empty, not an error', () async {
    final service = await _live((request) async {
      return _jql(request).startsWith('key =')
          ? http.Response('{"errorMessages":["No such issue"]}', 400)
          : _issues([]);
    });
    expect(await service.searchIssues('NOPE-1'), isEmpty);
  });

  test('looks a bare number up in projects already seen', () async {
    final service = await _live((request) async {
      final jql = _jql(request);
      if (jql.startsWith('assignee')) return _issues(['OPS-1']);
      return _issues(jql == 'key = "OPS-45"' ? ['OPS-45'] : []);
    });
    await service.fetchMyIssues();
    final found = await service.searchIssues('45');
    expect(found.map((i) => i.key), ['OPS-45']);
  });

  test('text search matches part words and labels', () {
    expect(
      JiraApiService.textSearchJql('enrol'),
      'text ~ "enrol" OR text ~ "enrol*" OR labels = "enrol" '
      'ORDER BY updated DESC',
    );
    expect(
      JiraApiService.textSearchJql('[CRM 12/APP "x"]'),
      'text ~ "CRM 12 APP x" OR text ~ "CRM* 12* APP* x*" '
      'ORDER BY updated DESC',
    );
    expect(JiraApiService.textSearchJql('[]'), isNull);
  });

  test('being offline is reported as such', () async {
    final service = await _live(
      (request) async => throw http.ClientException('no route'),
    );
    await expectLater(
      service.fetchMyIssues(),
      throwsA(
        isA<JiraApiException>().having(
          (e) => e.message,
          'message',
          contains('Cannot reach Jira'),
        ),
      ),
    );
  });

  test("shows Jira's reason for a rejected query", () async {
    final service = await _live(
      (request) async => http.Response(
          '{"errorMessages":["Field \'x\' does not exist"]}', 400),
    );
    await expectLater(
      service.searchIssuesByJql('x = 1'),
      throwsA(
        isA<JiraApiException>()
            .having((e) => e.message, 'message', "Field 'x' does not exist"),
      ),
    );
  });
}
