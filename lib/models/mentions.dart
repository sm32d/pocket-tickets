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
