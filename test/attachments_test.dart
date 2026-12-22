import 'dart:typed_data';

import 'package:jira_mobile/data/sample_issues.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jira_mobile/models/issue.dart';
import 'package:jira_mobile/services/jira_api_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a picture in the text keeps its file name', () {
    final text = extractText({
      'type': 'doc',
      'content': [
        {
          'type': 'mediaSingle',
          'content': [
            {
              'type': 'media',
              'attrs': {'alt': 'shot.png'},
            },
          ],
        },
      ],
    });
    expect(text, '${mediaStart}shot.png$mediaEnd');
  });

  test('an unnamed picture is matched through the rendered text', () {
    final comment = IssueComment.fromJson(
        {
          'body': {
            'type': 'doc',
            'content': [
              {'type': 'media', 'attrs': <String, dynamic>{}},
            ],
          },
        },
        '<a href="/rest/api/3/attachment/content/42">'
        '<img src="/rest/api/3/attachment/thumbnail/42"></a>');
    expect(comment.body, '$mediaStart${mediaById}42$mediaEnd');
  });

  test('sample uploads keep the filename on the ticket without a request',
      () async {
    final service =
        JiraApiService(client: MockClient((_) => fail('Unexpected request')));
    await service.connect(
        siteUrl: '', email: '', apiToken: '', useSampleData: true);
    final issue = (await service.fetchMyIssues()).first;
    await service.uploadAttachment(issue, 'demo.png', Uint8List(3));
    expect((await service.fetchIssue(issue.key)).attachments.last.filename,
        'demo.png');
  });

  test('downloads come from the Jira site itself, once per preview', () async {
    FlutterSecureStorage.setMockInitialValues({
      'jira_site_url': 'example.atlassian.net',
      'jira_email': 'a@example.com',
      'jira_api_token': 'test-token',
    });
    final asked = <Uri>[];
    final service = JiraApiService(
      client: MockClient((request) async {
        if (request.method == 'POST') {
          expect(request.url.path,
              '/rest/api/3/issue/${sampleIssues().first.key}/attachments');
          expect(request.headers['X-Atlassian-Token'], 'no-check');
          expect(request.headers['content-type'],
              startsWith('multipart/form-data'));
          expect(request.body, contains('name="file"; filename="demo.png"'));
          expect(request.followRedirects, isFalse);
          return http.Response(
              '[{"id":"8","filename":"demo.png","size":3}]', 200);
        }
        asked.add(request.url);
        return http.Response.bytes([1, 2, 3], 200);
      }),
    );
    await service.restoreSavedSession();

    final added = await service.uploadAttachment(
        sampleIssues().first, 'demo.png', Uint8List(3));
    expect(added.id, '8');
    expect(await service.thumbnail('7'), [1, 2, 3]);
    await service.thumbnail('7');
    await service.fetchAttachment('7');

    expect(asked.map((u) => u.host).toSet(), {'example.atlassian.net'});
    expect(asked.map((u) => u.path), [
      '/rest/api/3/attachment/thumbnail/7',
      '/rest/api/3/attachment/content/7',
    ]);
    expect(
        asked.every((u) => u.queryParameters['redirect'] == 'false'), isTrue);
  });
}
