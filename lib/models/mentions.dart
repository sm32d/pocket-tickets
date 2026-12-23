/// A run of comment text; [accountId] is set where it mentions someone.
typedef TextPart = ({String text, String? accountId});

/// Cuts [text] at each '@Name' that was picked from the suggestions.
/// [mentions] maps those to account ids; anything else typed stays text.
List<TextPart> splitMentions(String text, Map<String, String> mentions) {
  if (mentions.isEmpty) return [(text: text, accountId: null)];
  // Longest first, so "@Sam Lee" is not read as "@Sam".
  final names = mentions.keys.toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  final pattern = RegExp(
    '(?<![\\p{L}\\p{N}_@])(?:${names.map(RegExp.escape).join('|')})'
    '(?![\\p{L}\\p{N}_])',
    unicode: true,
  );
  final parts = <TextPart>[];
  var end = 0;
  for (final match in pattern.allMatches(text)) {
    if (match.start > end) {
      parts.add((text: text.substring(end, match.start), accountId: null));
    }
    parts.add((text: match[0]!, accountId: mentions[match[0]]));
    end = match.end;
  }
  if (end < text.length) {
    parts.add((text: text.substring(end), accountId: null));
  }
  return parts;
}

/// Native Jira paragraphs, list items, text marks and picked mentions.
List<Map<String, dynamic>> commentBlocks(
    String text, String formats, Map<String, String> mentions) {
  final blocks = <Map<String, dynamic>>[];
  if (text.trim().isEmpty) return blocks;
  final styles = formats.length == text.length ? formats : '0' * text.length;
  int mask(int i) => styles.codeUnitAt(i) - 48;
  var offset = text.length - text.trimLeft().length;
  for (final line in text.trim().split('\n')) {
    final bullet = line.startsWith('• ');
    if (bullet) offset += 2;
    final runs = <Map<String, dynamic>>[];
    for (final part
        in splitMentions(bullet ? line.substring(2) : line, mentions)) {
      final end = offset + part.text.length;
      if (part.accountId != null) {
        runs.add({
          'type': 'mention',
          'attrs': {'id': part.accountId, 'text': part.text}
        });
        offset = end;
        continue;
      }
      while (offset < end) {
        final start = offset;
        final bits = mask(offset++);
        while (offset < end && mask(offset) == bits) {
          offset++;
        }
        final marks = [
          for (final m in const {
            1: 'strong',
            2: 'em',
            4: 'underline',
            8: 'code'
          }.entries)
            if (bits & m.key != 0) {'type': m.value}
        ];
        runs.add({
          'type': 'text',
          'text': text.substring(start, offset),
          if (marks.isNotEmpty) 'marks': marks
        });
      }
    }
    final paragraph = {'type': 'paragraph', 'content': runs};
    if (bullet) {
      if (blocks.isEmpty || blocks.last['type'] != 'bulletList') {
        blocks.add({'type': 'bulletList', 'content': <Map<String, dynamic>>[]});
      }
      (blocks.last['content'] as List).add({
        'type': 'listItem',
        'content': [paragraph]
      });
    } else {
      blocks.add(paragraph);
    }
    offset++;
  }
  return blocks;
}
