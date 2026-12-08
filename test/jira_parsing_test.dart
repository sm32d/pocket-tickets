import 'package:flutter_test/flutter_test.dart';
import 'package:jira_mobile/models/issue.dart';
import 'package:jira_mobile/services/jira_api_service.dart';

const _type = 'com.atlassian.jira.plugin.system.customfieldtypes:';

void main() {
  test('shows readable custom fields from any site and skips the rest', () {
    final issue = Issue.fromJson({
      'key': 'X-1',
      'names': {
        'customfield_1': 'Details',
        'customfield_2': 'Environment type',
        'customfield_3': 'Rank',
        'customfield_4': 'Empty',
      },
      'schema': {
        'customfield_2': {'custom': '${_type}multiselect'},
        'customfield_3': {'custom': 'com.pyxis.greenhopper.jira:gh-lexo-rank'},
        'customfield_4': {'custom': '${_type}textfield'},
      },
      'fields': {
        'customfield_1': {
          'type': 'doc',
          'content': [
            {
              'type': 'paragraph',
              'content': [
                {'type': 'text', 'text': 'Hello '},
                {
                  'type': 'mention',
                  'attrs': {'text': '@A'},
                },
              ],
            },
          ],
        },
        'customfield_2': [
          {'value': 'UAT'},
          {'value': 'Production'},
        ],
        'customfield_3': '0|i0001:',
        'customfield_4': null,
      },
    });

    expect(
      {for (final f in issue.customFields) f.name: f.text},
      {
        'Details': 'Hello $mentionStart@A$mentionEnd',
        'Environment type': 'UAT, Production',
      },
    );
  });

  test('site address becomes an HTTPS origin', () {
    for (final input in [
      'your-site.atlassian.net',
      'http://your-site.atlassian.net/',
      ' https://your-site.atlassian.net/jira/software/projects/X ',
    ]) {
      final connection =
          JiraConnection(siteUrl: input, email: 'a@example.com', isMock: false);
      expect(connection.baseUrl, 'https://your-site.atlassian.net');
    }
  });
}
