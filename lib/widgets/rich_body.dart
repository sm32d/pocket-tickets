import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../models/issue.dart';
import '../services/device_files.dart';
import '../services/jira_api_service.dart';
import 'attachments.dart';

/// Text from a Jira rich text field, with its links, tables, pictures and
/// files in place and its code blocks set apart in a monospace box. Long
/// code lines and wide tables scroll sideways.
class RichBody extends StatelessWidget {
  const RichBody(
    this.text, {
    super.key,
    required this.service,
    required this.attachments,
    this.height = 1.5,
  });

  final String text;
  final JiraApiService service;

  /// The ticket's files, where those named in the text are looked up.
  final List<Attachment> attachments;
  final double height;

  // A table comes first: its cells may hold the other two.
  static final _blocks = RegExp(
    '$tableStart(.*?)$tableEnd|$codeStart(.*?)$codeEnd|'
    '$mediaStart(.*?)$mediaEnd',
    dotAll: true,
  );

  Widget _media(String name) {
    final byId = name.startsWith(mediaById);
    final named = attachments
        .where((a) => byId ? name == '$mediaById${a.id}' : a.filename == name)
        .toList();
    // No name, or two files sharing it: better to point than to guess.
    if (named.length != 1) {
      return Text(
        '[${name.isEmpty || byId ? 'Image or file' : name}: see Attachments]',
        style: TextStyle(height: height),
      );
    }
    final file = named.single;
    return file.isImage && !service.isMock
        ? InlineImage(service: service, attachment: file)
        : AttachmentTile(service: service, attachment: file);
  }

  @override
  Widget build(BuildContext context) {
    final parts = <Widget>[];
    void prose(String value) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return;
      parts.add(_Prose(trimmed, height: height));
    }

    var end = 0;
    for (final match in _blocks.allMatches(text)) {
      prose(text.substring(end, match.start));
      final table = match.group(1);
      final code = match.group(2);
      parts.add(
        table != null
            ? _TableBlock(table, cell: _cell)
            : code != null
                ? _CodeBlock(code)
                : _media(match.group(3)!),
      );
      end = match.end;
    }
    prose(text.substring(end));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: parts,
    );
  }

  Widget _cell(String text) => RichBody(
        text,
        service: service,
        attachments: attachments,
        height: height,
      );
}

/// Running text, in which mentions stand out and links and bare web addresses
/// can be tapped.
class _Prose extends StatefulWidget {
  const _Prose(this.text, {required this.height});

  final String text;
  final double height;

  @override
  State<_Prose> createState() => _ProseState();
}

class _ProseState extends State<_Prose> {
  static final _marked = RegExp(
    '$linkStart(.*?)$linkSplit(.*?)$linkEnd|'
    '$mentionStart(.*?)$mentionEnd|'
    'https?://[^\\s<>"$codeStart-$mentionEnd]+',
    dotAll: true,
  );

  /// Punctuation that ends a sentence rather than an address.
  static final _trailing = RegExp(r'[.,;:!?)\]]+$');

  final _taps = <TapGestureRecognizer>[];

  void _clearTaps() {
    for (final tap in _taps) {
      tap.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _clearTaps();
    super.dispose();
  }

  Future<void> _open(String url) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await openWebPage(url)) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not open this link: $url')),
      );
    }
  }

  InlineSpan _link(String words, String url) {
    final scheme = Uri.tryParse(url)?.scheme.toLowerCase();
    // Anything else (a page path, another app's scheme) stays as text.
    if (!const {'http', 'https', 'mailto'}.contains(scheme)) {
      return TextSpan(text: words);
    }
    final tap = TapGestureRecognizer()..onTap = () => _open(url);
    _taps.add(tap);
    final color = Theme.of(context).colorScheme.primary;
    return TextSpan(
      text: words,
      recognizer: tap,
      style: TextStyle(
        color: color,
        decoration: TextDecoration.underline,
        decorationColor: color,
      ),
    );
  }

  /// Tinted rather than underlined: it does not open anything.
  InlineSpan _mention(String name) {
    final scheme = Theme.of(context).colorScheme;
    return TextSpan(
      text: name,
      style: TextStyle(
        color: scheme.onPrimaryContainer,
        backgroundColor: scheme.primaryContainer,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _clearTaps();
    final text = widget.text;
    final spans = <InlineSpan>[];
    var end = 0;
    for (final match in _marked.allMatches(text)) {
      spans.add(TextSpan(text: text.substring(end, match.start)));
      final words = match.group(1);
      final name = match.group(3);
      if (words != null) {
        spans.add(_link(words, match.group(2)!));
      } else if (name != null) {
        spans.add(_mention(name));
      } else {
        final url = match.group(0)!.replaceFirst(_trailing, '');
        spans.add(_link(url, url));
        spans.add(TextSpan(text: match.group(0)!.substring(url.length)));
      }
      end = match.end;
    }
    spans.add(TextSpan(text: text.substring(end)));
    return Text.rich(
      TextSpan(children: spans),
      style: TextStyle(height: widget.height),
    );
  }
}

class _TableBlock extends StatelessWidget {
  const _TableBlock(this.source, {required this.cell});

  final String source;
  final Widget Function(String) cell;

  static const _minColumn = 140.0;

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final row in source.split(rowBreak)) row.split(cellBreak),
    ];
    final columns = rows.map((r) => r.length).reduce(max);
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: FixedColumnWidth(
            max(_minColumn, box.maxWidth / columns),
          ),
          border: TableBorder.all(
            color: Theme.of(context).colorScheme.outlineVariant,
            borderRadius: BorderRadius.circular(8),
          ),
          children: [
            for (final row in rows)
              TableRow(
                children: [
                  for (var i = 0; i < columns; i++)
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: cell(i < row.length ? row[i] : ''),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _CodeBlock extends StatelessWidget {
  const _CodeBlock(this.code);

  final String code;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(12),
        child: SelectableText(
          code,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 13,
            height: 1.4,
          ),
        ),
      ),
    );
  }
}
