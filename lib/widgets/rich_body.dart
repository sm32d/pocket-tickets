import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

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
    this.onIssue,
    this.height = 1.5,
  });

  final ValueChanged<String>? onIssue;
  final String text;
  final JiraApiService service;

  /// The ticket's files, where those named in the text are looked up.
  final List<Attachment> attachments;
  final double height;

  // A table or panel comes first: its cells may hold the others.
  static final _blocks = RegExp(
    '$tableStart(.*?)$tableEnd|$codeStart(.*?)$codeEnd|'
    '$mediaStart(.*?)$mediaEnd|($ruleMark)|'
    '$panelStart(.)(.*?)$panelEnd',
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
      var start = 0;
      void paragraph(String s) {
        if (s.trim().isNotEmpty) {
          parts.add(_Prose(s.trim(),
              height: height, service: service, onIssue: onIssue));
        }
      }

      for (final line in RegExp(r'^.+$', multiLine: true).allMatches(trimmed)) {
        final source = line.group(0)!.trim();
        var url = source;
        if (source.startsWith(linkStart) && source.endsWith(linkEnd)) {
          final fields =
              source.substring(1, source.length - 1).split(linkSplit);
          if (fields.length != 2) continue;
          url = fields.last;
        }
        if (!url.startsWith('https://') && !url.startsWith('/issues/')) {
          continue;
        }
        final query = service.embeddedQuery(url);
        if (query == null) continue;
        paragraph(trimmed.substring(start, line.start));
        parts.add(_FilterTable(
            key: ValueKey((query, line.start)),
            service: service,
            query: query,
            url: url,
            onIssue: onIssue));
        start = line.end;
      }
      paragraph(trimmed.substring(start));
    }

    var end = 0;
    for (final match in _blocks.allMatches(text)) {
      prose(text.substring(end, match.start));
      final table = match.group(1);
      final code = match.group(2);
      final media = match.group(3);
      parts.add(
        table != null
            ? _TableBlock(table, cell: _cell)
            : code != null
                ? _CodeBlock(code)
                : media != null
                    ? _media(media)
                    : match.group(4) != null
                        ? const Divider(height: 1)
                        : _PanelBlock(match.group(5)!, match.group(6)!, _cell),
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
        onIssue: onIssue,
        attachments: attachments,
        height: height,
      );
}

class _FilterTable extends StatefulWidget {
  const _FilterTable(
      {required super.key,
      required this.service,
      required this.query,
      required this.url,
      required this.onIssue});
  final JiraApiService service;
  final String query;
  final String url;
  final ValueChanged<String>? onIssue;
  @override
  State<_FilterTable> createState() => _FilterTableState();
}

class _FilterTableState extends State<_FilterTable> {
  final rows = <Issue>[];
  Future<IssuePage> Function()? more;
  int limit = 5;
  bool busy = false;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool next = false}) async {
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      final page =
          await (next ? more!() : widget.service.embeddedResults(widget.query));
      if (!mounted) return;
      setState(() {
        if (!next) {
          rows.clear();
          limit = 5;
        } else {
          limit += 5;
        }
        rows.addAll(page);
        more = page.more;
      });
    } on JiraApiException {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
            child: Text('Filter results',
                style: Theme.of(context).textTheme.titleSmall)),
        if (!widget.service.isMock)
          IconButton(
              tooltip: 'Open in Jira',
              onPressed: () => openWebPage(widget.url),
              icon: const Icon(Icons.open_in_new)),
        IconButton(
            tooltip: 'Refresh results',
            onPressed: busy ? null : () => load(),
            icon: const Icon(Icons.refresh)),
      ]),
      if (busy) const LinearProgressIndicator(),
      if (failed) const Text('Could not load filter results. Try refreshing.'),
      if (!busy && !failed && rows.isEmpty) const Text('No matching tickets.'),
      if (rows.isNotEmpty)
        SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              showCheckboxColumn: false,
              horizontalMargin: 4,
              columnSpacing: 16,
              dataRowMaxHeight: 72,
              columns: const [
                DataColumn(label: Text('Key')),
                DataColumn(label: Text('Summary')),
                DataColumn(label: Text('Status'))
              ],
              rows: [
                for (final issue in rows.take(limit))
                  DataRow(
                      onSelectChanged: widget.onIssue == null
                          ? null
                          : (_) => widget.onIssue!(issue.key),
                      cells: [
                        DataCell(Text(issue.key)),
                        DataCell(SizedBox(
                            width: 180,
                            child: Text(issue.summary,
                                maxLines: 2, overflow: TextOverflow.ellipsis))),
                        DataCell(Text(issue.status))
                      ])
              ],
            )),
      if (limit < rows.length || more != null)
        TextButton(
            onPressed: busy
                ? null
                : () {
                    if (limit < rows.length) {
                      setState(() => limit += 5);
                    } else {
                      load(next: true);
                    }
                  },
            child: const Text('Show more tickets')),
    ]);
  }
}

/// Running text, in which mentions stand out and links and bare web addresses
/// can be tapped.
class _Prose extends StatefulWidget {
  const _Prose(this.text,
      {required this.height, required this.service, required this.onIssue});
  final JiraApiService service;
  final ValueChanged<String>? onIssue;

  final String text;
  final double height;

  @override
  State<_Prose> createState() => _ProseState();
}

class _ProseState extends State<_Prose> {
  static final _marked = RegExp(
    '$linkStart(.*?)$linkSplit(.*?)$linkEnd|'
    '$mentionStart(.*?)$mentionEnd|'
    'https?://[^\\s<>"$codeStart-$panelEnd]+|'
    '$headingStart(\\d)|'
    '([$boldOn-$inlineCodeOff$headingEnd-$quoteEnd])',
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
    final key = widget.service.linkedKey(url);
    if (key != null && widget.onIssue != null) {
      widget.onIssue!(key);
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    if (!await openWebPage(url)) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not open this link: $url')),
      );
    }
  }

  /// [style] is how the words would look without the link.
  InlineSpan _link(String words, String url, TextStyle? style) {
    final scheme = Uri.tryParse(url)?.scheme.toLowerCase();
    // Anything else (a page path, another app's scheme) stays as text.
    if (!const {'http', 'https', 'mailto'}.contains(scheme)) {
      return TextSpan(text: words, style: style);
    }
    final tap = TapGestureRecognizer()..onTap = () => _open(url);
    _taps.add(tap);
    final color = Theme.of(context).colorScheme.primary;
    return TextSpan(
      text: words,
      recognizer: tap,
      style: (style ?? const TextStyle()).copyWith(
        color: color,
        decoration: TextDecoration.combine([
          TextDecoration.underline,
          if (style?.decoration != null) style!.decoration!,
        ]),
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final text = widget.text;
    final spans = <InlineSpan>[];

    // Which styles are switched on at this point in the text.
    var bold = false, italic = false, strike = false, underline = false;
    var code = false, quote = false;
    int? heading;

    TextStyle? style() {
      if (!(bold || italic || strike || underline || code || quote) &&
          heading == null) {
        return null;
      }
      const sizes = {1: 24.0, 2: 21.0, 3: 18.0, 4: 16.0, 5: 15.0, 6: 14.0};
      return TextStyle(
        fontWeight: bold || heading != null ? FontWeight.w700 : null,
        fontStyle: italic || quote ? FontStyle.italic : null,
        decoration: TextDecoration.combine([
          if (strike) TextDecoration.lineThrough,
          if (underline) TextDecoration.underline,
        ]),
        color: quote ? scheme.onSurfaceVariant : null,
        fontSize: heading == null ? (code ? 13 : null) : sizes[heading],
        fontFamily: code ? 'monospace' : null,
        backgroundColor: code ? scheme.surfaceContainerHighest : null,
      );
    }

    void plain(String value) {
      if (value.isNotEmpty) spans.add(TextSpan(text: value, style: style()));
    }

    var end = 0;
    for (final match in _marked.allMatches(text)) {
      plain(text.substring(end, match.start));
      final words = match.group(1);
      final name = match.group(3);
      final level = match.group(4);
      final switchMark = match.group(5);
      if (words != null) {
        spans.add(_link(words, match.group(2)!, style()));
      } else if (name != null) {
        spans.add(_mention(name));
      } else if (level != null) {
        heading = int.parse(level);
      } else if (switchMark != null) {
        switch (switchMark) {
          case boldOn || boldOff:
            bold = switchMark == boldOn;
          case italicOn || italicOff:
            italic = switchMark == italicOn;
          case strikeOn || strikeOff:
            strike = switchMark == strikeOn;
          case underlineOn || underlineOff:
            underline = switchMark == underlineOn;
          case inlineCodeOn || inlineCodeOff:
            code = switchMark == inlineCodeOn;
          case headingEnd:
            heading = null;
          case quoteStart || quoteEnd:
            quote = switchMark == quoteStart;
        }
      } else {
        final url = match.group(0)!.replaceFirst(_trailing, '');
        spans.add(_link(url, url, style()));
        plain(match.group(0)!.substring(url.length));
      }
      end = match.end;
    }
    plain(text.substring(end));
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

/// An info, note, success, warning or error panel. The icon says which, so
/// the colour is not left to carry it alone.
class _PanelBlock extends StatelessWidget {
  const _PanelBlock(this.kind, this.body, this.cell);

  final String kind;
  final String body;
  final Widget Function(String) cell;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, label, background, foreground) = switch (kind) {
      'n' => (
          Icons.edit_note,
          'Note',
          scheme.tertiaryContainer,
          scheme.onTertiaryContainer,
        ),
      's' => (
          Icons.check_circle_outline,
          'Success',
          scheme.secondaryContainer,
          scheme.onSecondaryContainer,
        ),
      'w' => (
          Icons.warning_amber,
          'Warning',
          scheme.tertiaryContainer,
          scheme.onTertiaryContainer,
        ),
      'e' => (
          Icons.error_outline,
          'Error',
          scheme.errorContainer,
          scheme.onErrorContainer,
        ),
      _ => (
          Icons.info_outline,
          'Info',
          scheme.primaryContainer,
          scheme.onPrimaryContainer,
        ),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: foreground, semanticLabel: label),
          const SizedBox(width: 12),
          Expanded(
            child: DefaultTextStyle.merge(
              style: TextStyle(color: foreground),
              child: cell(body),
            ),
          ),
        ],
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
