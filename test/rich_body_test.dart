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
