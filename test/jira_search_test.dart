import 'dart:convert';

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
