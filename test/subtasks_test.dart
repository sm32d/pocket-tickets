import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jira_mobile/data/sample_issues.dart';
import 'package:jira_mobile/models/issue.dart';
import 'package:jira_mobile/services/jira_api_service.dart';

Map<String, dynamic> _move(
  String id,
  String name,
  String category, [
  Map<String, dynamic>? fields,
]) =>
    {
      'id': id,
      'to': {
        'name': name,
        'statusCategory': {'key': category},
      },
      if (fields != null) 'fields': fields,
    };

/// A live service whose subtask offers [moves]. Posted bodies land in [posts].
Future<JiraApiService> _live(
  List<Map<String, dynamic>> moves,
  List<Map<String, dynamic>> posts,
) async {
  FlutterSecureStorage.setMockInitialValues({
    'jira_site_url': 'example.atlassian.net',
    'jira_email': 'a@example.com',
    'jira_api_token': 'test-token',
  });
  final service = JiraApiService(
    client: MockClient((request) async {
      if (request.method == 'POST') {
        posts.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response('', 204);
      }
      return http.Response(jsonEncode({'transitions': moves}), 200);
    }),
  );
  await service.restoreSavedSession();
  return service;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final issue = sampleIssues().firstWhere((i) => i.subtasks.isNotEmpty);
  final open = issue.subtasks.firstWhere((s) => !s.done);
  final shut = issue.subtasks.firstWhere(
    (s) => s.done,
    orElse: () => const Subtask(key: 'A-9', summary: 'Shut', done: true),
  );
  final withShut = issue.copyWith(subtasks: [...issue.subtasks, shut]);

  test('ticking a live subtask moves it to a done status', () async {
    final posts = <Map<String, dynamic>>[];
    final service = await _live([
      _move('11', 'In Progress', 'indeterminate'),
      _move('31', 'Done', 'done'),
    ], posts);

    final updated = await service.toggleSubtask(issue, open);

    expect(posts, [
      {
        'transition': {'id': '31'},
      },
    ]);
    expect(updated.subtasks.firstWhere((s) => s.key == open.key).done, isTrue);
  });

  test('unticking prefers To Do over other open statuses', () async {
    final posts = <Map<String, dynamic>>[];
    final service = await _live([
      _move('11', 'In Progress', 'indeterminate'),
      _move('21', 'To Do', 'new'),
    ], posts);

    final updated = await service.toggleSubtask(withShut, shut);

    expect(posts.single['transition'], {'id': '21'});
    expect(updated.subtasks.firstWhere((s) => s.key == shut.key).done, isFalse);
  });

  test('a resolution is sent when the move asks for one', () async {
    final posts = <Map<String, dynamic>>[];
    final service = await _live([
      _move('31', 'Done', 'done', {
        'resolution': {
          'required': true,
          'allowedValues': [
            {'id': '1', 'name': 'Won\'t Do'},
            {'id': '2', 'name': 'Done'},
          ],
        },
      }),
    ], posts);

    await service.toggleSubtask(issue, open);

    expect(posts.single['fields'], {
      'resolution': {'id': '2'},
    });
  });

  test('a move needing other fields is left for Jira', () async {
    final posts = <Map<String, dynamic>>[];
    final service = await _live([
      _move('31', 'Done', 'done', {
        'customfield_1': {'required': true, 'name': 'Reason'},
      }),
    ], posts);

    await expectLater(
      service.toggleSubtask(issue, open),
      throwsA(
        isA<JiraApiException>().having(
          (e) => e.message,
          'message',
          contains('Open it in Jira'),
        ),
      ),
    );
    expect(posts, isEmpty);
  });

  test('sample subtasks still tick without a network', () async {
    final service = JiraApiService();
    await service.connect(
      siteUrl: '',
      email: '',
      apiToken: '',
      useSampleData: true,
    );
    final sample = (await service.fetchMyIssues()).firstWhere(
      (i) => i.subtasks.any((s) => !s.done),
    );
    final subtask = sample.subtasks.firstWhere((s) => !s.done);

    final updated = await service.toggleSubtask(sample, subtask);

    expect(
      updated.subtasks.firstWhere((s) => s.key == subtask.key).done,
      isTrue,
    );
  });
}
