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

  test('fields added by apps show by value, without the noise', () {
    final issue = Issue.fromJson({
      'key': 'X-1',
      'names': {
        'customfield_1': 'Sprint',
        'customfield_2': 'Epic Link',
        'customfield_3': 'Request Type',
        'customfield_4': 'Organizations',
        'customfield_5': 'Development',
        'customfield_6': 'Flagged',
        'customfield_7': 'Time to resolution',
        'customfield_8': 'Rank',
        'customfield_9': 'Team',
        'customfield_10': 'Score',
      },
      'schema': {
        'customfield_1': {'custom': 'com.pyxis.greenhopper.jira:gh-sprint'},
        'customfield_2': {'custom': 'com.pyxis.greenhopper.jira:gh-epic-link'},
        'customfield_3': {'custom': 'com.atlassian.servicedesk:vp-origin'},
        'customfield_4': {
          'custom': 'com.atlassian.servicedesk:sd-customer-organizations',
        },
        'customfield_5': {'custom': 'com.atlassian.jira.plugins:devsummarycf'},
        'customfield_6': {'custom': 'com.atlassian.jira.plugin.system:flag'},
        'customfield_7': {'custom': 'com.atlassian.servicedesk:sd-sla-field'},
        'customfield_8': {'custom': 'com.pyxis.greenhopper.jira:gh-lexo-rank'},
        'customfield_9': {'custom': '${_type}atlassian-team'},
        'customfield_10': {'custom': 'com.example.app:score'},
      },
      'fields': {
        'customfield_1': [
          {'id': 7, 'name': 'Sprint 12', 'state': 'active'},
          {'id': 6, 'name': 'Sprint 11', 'state': 'closed'},
        ],
        'customfield_2': 'WEB-100',
        'customfield_3': {
          'requestType': {'name': 'Get IT help'},
        },
        'customfield_4': [
          {'name': 'Acme Ltd'},
        ],
        'customfield_5': '{pullrequest={overall={count=1}}}',
        'customfield_6': [
          {'value': 'Impediment'},
        ],
        'customfield_7': {
          'ongoingCycle': {'breached': false},
        },
        'customfield_8': '0|i0001:',
        'customfield_9': {'id': 'abc', 'name': 'Platform'},
        'customfield_10': 42,
      },
    });

    expect(
      {for (final f in issue.customFields) f.name: f.text},
      {
        'Sprint': 'Sprint 12, Sprint 11',
        'Epic Link': 'WEB-100',
        'Request Type': 'Get IT help',
        'Organizations': 'Acme Ltd',
        'Flagged': 'Impediment',
        'Team': 'Platform',
        'Score': '42',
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
