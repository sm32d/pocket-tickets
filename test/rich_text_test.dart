import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jira_mobile/models/issue.dart';
import 'package:jira_mobile/services/jira_api_service.dart';
import 'package:jira_mobile/widgets/rich_body.dart';

Map<String, dynamic> _text(String text, [List<String> marks = const []]) => {
      'type': 'text',
      'text': text,
      if (marks.isNotEmpty)
        'marks': [
          for (final mark in marks) {'type': mark},
        ],
    };

Map<String, dynamic> _paragraph(List<Map<String, dynamic>> content) =>
    {'type': 'paragraph', 'content': content};

Map<String, dynamic> _doc(List<Map<String, dynamic>> content) =>
    {'type': 'doc', 'content': content};

Future<void> _show(WidgetTester tester, String text) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RichBody(
              text,
              service: JiraApiService(),
              attachments: const [],
            ),
          ),
        ),
      ),
    );

/// The text spans of the first piece of running text, by their words.
Map<String, TextStyle?> _spans(WidgetTester tester) {
  final rich = tester.widget<RichText>(find.byType(RichText).first);
  final spans = <String, TextStyle?>{};
  rich.text.visitChildren((span) {
    if (span is TextSpan && span.text != null) spans[span.text!] = span.style;
    return true;
  });
  return spans;
}

void main() {
  test('styled words carry their marks', () {
    final text = extractText(
      _doc([
        _paragraph([
          _text('plain '),
          _text('bold', ['strong']),
          _text(' and '),
          _text('both', ['strong', 'em']),
        ]),
      ]),
    );

    expect(
      text,
      'plain ${boldOn}bold$boldOff and $boldOn${italicOn}both$boldOff$italicOff',
    );
  });

  test('dates, expand titles and headings keep what they say', () {
    final text = extractText(
      _doc([
        {
          'type': 'heading',
          'attrs': {'level': 2},
          'content': [_text('Plan')],
        },
        _paragraph([
          _text('Due '),
          {
            'type': 'date',
            'attrs': {'timestamp': '1767225600000'},
          },
        ]),
        {
          'type': 'expand',
          'attrs': {'title': 'More detail'},
          'content': [
            _paragraph([_text('Hidden text')]),
          ],
        },
      ]),
    );

    expect(text, contains('${headingStart}2Plan$headingEnd'));
    expect(text, contains('Due 1 Jan 2026'));
    expect(text, contains('${boldOn}More detail$boldOff\nHidden text'));
  });

  testWidgets('bold, italic, strikethrough and code are drawn', (tester) async {
    await _show(
      tester,
      extractText(
        _doc([
          _paragraph([
            _text('b', ['strong']),
            _text('i', ['em']),
            _text('s', ['strike']),
            _text('c', ['code']),
          ]),
        ]),
      ),
    );

    final spans = _spans(tester);
    expect(spans['b']?.fontWeight, FontWeight.w700);
    expect(spans['i']?.fontStyle, FontStyle.italic);
    expect(spans['s']?.decoration, TextDecoration.lineThrough);
    expect(spans['c']?.fontFamily, 'monospace');
    expect(spans['c']?.backgroundColor, isNotNull);
  });

  testWidgets('a heading is larger and bolder than the text under it',
      (tester) async {
    await _show(
      tester,
      extractText(
        _doc([
          {
            'type': 'heading',
            'attrs': {'level': 1},
            'content': [_text('Title')],
          },
          _paragraph([_text('Body')]),
        ]),
      ),
    );

    final spans = _spans(tester);
    expect(spans['Title']?.fontSize, 24);
    expect(spans['Title']?.fontWeight, FontWeight.w700);
    expect(spans['Body'], isNull);
  });

  testWidgets('panels, quotes and rules are set apart', (tester) async {
    await _show(
      tester,
      extractText(
        _doc([
          {
            'type': 'panel',
            'attrs': {'panelType': 'warning'},
            'content': [
              _paragraph([_text('Careful')]),
            ],
          },
          {
            'type': 'blockquote',
            'content': [
              _paragraph([_text('Said once')]),
            ],
          },
          {'type': 'rule'},
          _paragraph([_text('After')]),
        ]),
      ),
    );

    expect(find.byIcon(Icons.warning_amber), findsOneWidget);
    expect(find.text('Careful'), findsOneWidget);
    expect(find.byType(Divider), findsOneWidget);
    expect(find.text('After'), findsOneWidget);
    final quote = tester.widgetList<RichText>(find.byType(RichText)).firstWhere(
          (r) => r.text.toPlainText() == 'Said once',
        );
    TextStyle? style;
    quote.text.visitChildren((span) {
      if (span is TextSpan && span.text == 'Said once') style = span.style;
      return true;
    });
    expect(style?.fontStyle, FontStyle.italic);
  });

  testWidgets('a link keeps its words styled', (tester) async {
    await _show(
      tester,
      extractText(
        _doc([
          _paragraph([
            {
              'type': 'text',
              'text': 'docs',
              'marks': [
                {'type': 'strong'},
                {
                  'type': 'link',
                  'attrs': {'href': 'https://example.com'},
                },
              ],
            },
          ]),
        ]),
      ),
    );

    final style = _spans(tester)['docs'];
    expect(style?.fontWeight, FontWeight.w700);
    expect(style?.decoration, TextDecoration.underline);
  });
}
