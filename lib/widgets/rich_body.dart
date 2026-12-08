import 'package:flutter/material.dart';

import '../models/issue.dart';
import '../services/jira_api_service.dart';
import 'attachments.dart';

/// Text from a Jira rich text field, with its pictures and files in place
/// and its code blocks set apart in a monospace box. Long code lines
/// scroll sideways rather than wrapping.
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

  static final _blocks = RegExp(
    '$codeStart(.*?)$codeEnd|$mediaStart(.*?)$mediaEnd',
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
      parts.add(Text(trimmed, style: TextStyle(height: height)));
    }

    var end = 0;
    for (final match in _blocks.allMatches(text)) {
      prose(text.substring(end, match.start));
      final code = match.group(1);
      parts.add(code != null ? _CodeBlock(code) : _media(match.group(2)!));
      end = match.end;
    }
    prose(text.substring(end));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: parts,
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
