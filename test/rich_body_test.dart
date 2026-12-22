import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jira_mobile/models/issue.dart';
import 'package:jira_mobile/services/jira_api_service.dart';
import 'package:jira_mobile/widgets/rich_body.dart';

Map<String, dynamic> _paragraph(String text) => {
      'type': 'paragraph',
      'content': [
        {'type': 'text', 'text': text},
      ],
    };

void main() {
  testWidgets('filter cards show matching rows and open the chosen ticket',
      (tester) async {
    final service = JiraApiService();
    await service.connect(
        siteUrl: '', email: '', apiToken: '', useSampleData: true);
    final origin = service.connection!.baseUrl;
    expect(service.embeddedQuery('$origin/issues/?jql=project%20%3D%20ABC'),
        'project = ABC');
    expect(service.embeddedQuery('$origin/issues?filter=42'), 'filter = 42');
    expect(service.embeddedQuery('$origin.invalid/issues?filter=42'), isNull);
    final text = extractText(<String, dynamic>{
      'type': 'doc',
      'content': [
        _paragraph('Before'),
        {
          'type': 'blockCard',
          'attrs': {'url': '/issues/?filter=f1'}
        },
        _paragraph('After')
      ]
    });
    String? opened;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: RichBody(text,
                    service: service,
                    attachments: const [],
                    onIssue: (key) => opened = key)))));
    await tester.pumpAndSettle();
    expect(find.text('Before'), findsOneWidget);
    expect(find.text('After'), findsOneWidget);
    final first = (await service.fetchMyIssues()).first.key;
    await tester.tap(find.text(first));
    expect(opened, first);
  });
  testWidgets('code blocks are set apart from the text around them',
      (tester) async {
    const code = 'module "x" {\n  delay = 15\n}';
    final text = extractText(<String, dynamic>{
      'type': 'doc',
      'content': [
        _paragraph('Before'),
        {
          'type': 'codeBlock',
          'content': [
            {'type': 'text', 'text': code},
          ],
        },
        _paragraph('After'),
      ],
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body:
              RichBody(text, service: JiraApiService(), attachments: const []),
        ),
      ),
    );

    expect(find.text('Before'), findsOneWidget);
    expect(find.text('After'), findsOneWidget);
    final block = tester.widget<SelectableText>(find.byType(SelectableText));
    expect(block.data, code);
    expect(block.style?.fontFamily, 'monospace');
  });
}
