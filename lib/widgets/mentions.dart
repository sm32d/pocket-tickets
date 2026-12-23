import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/issue.dart';
import '../models/mentions.dart';
import '../services/jira_api_service.dart';
import 'issue_card.dart';

/// A comment box that knows which '@Name's are real mentions, and shows them
/// in colour.
class MentionController extends TextEditingController {
  MentionController(
      {super.text,
      Map<String, String>? mentions,
      String formats = '',
      Map<String, int>? offsets})
      : fileOffsets = offsets ?? {},
        mentions = mentions ?? {} {
    _styles = formats.length == text.length ? formats : '0' * text.length;
  }

  // One bit mask per UTF-16 offset, matching TextSelection.
  late String _styles;
  String get formats => _styles;
  final Map<String, int> fileOffsets;
  int _typingStyle = 0;
  int styleAt(int i) =>
      i < 0 || i >= _styles.length ? 0 : _styles.codeUnitAt(i) - 48;

  bool active(int mask) {
    if (!selection.isValid || selection.isCollapsed) {
      return (_typingStyle & mask) != 0;
    }
    for (int i = selection.start; i < selection.end; i++) {
      if ((styleAt(i) & mask) == 0) return false;
    }
    return true;
  }

  void toggle(int mask) {
    final on = !active(mask);
    int apply(int current) =>
        on ? (mask == 8 ? 8 : (current & 7) | mask) : current & ~mask;
    if (!selection.isValid || selection.isCollapsed) {
      _typingStyle = apply(_typingStyle);
    } else {
      _styles = _styles.replaceRange(
          selection.start,
          selection.end,
          String.fromCharCodes([
            for (int i = selection.start; i < selection.end; i++)
              48 + apply(styleAt(i))
          ]));
    }
    notifyListeners();
  }

  void bullet() {
    final point = selection.isValid ? selection.start : text.length;
    final start = point == 0 ? 0 : text.lastIndexOf('\n', point - 1) + 1;
    final remove = text.startsWith('• ', start);
    value = TextEditingValue(
        text: text.replaceRange(
            start, start + (remove ? 2 : 0), remove ? '' : '• '),
        selection: TextSelection.collapsed(
            offset: (point + (remove ? -2 : 2)).clamp(start, text.length + 2)));
  }

  @override
  set value(TextEditingValue next) {
    final before = text;
    final after = next.text;
    if (before != after) {
      var start = 0;
      final limit = selection.isValid ? selection.start : before.length;
      while (start < limit &&
          start < after.length &&
          before[start] == after[start]) {
        start++;
      }
      var tail = 0;
      while (tail < before.length - start &&
          tail < after.length - start &&
          before[before.length - 1 - tail] == after[after.length - 1 - tail]) {
        tail++;
      }
      fileOffsets.updateAll((_, i) => i <= start
          ? i
          : i >= before.length - tail
              ? i + after.length - before.length
              : after.length - tail);
      _styles = _styles.replaceRange(
          start,
          before.length - tail,
          String.fromCharCode(48 + _typingStyle) *
              (after.length - start - tail));
    } else if (selection.isValid &&
        selection != next.selection &&
        next.selection.isValid) {
      _typingStyle = styleAt(next.selection.start - 1);
    }
    super.value = next;
  }

  /// '@Name' to account id, for each person picked.
  final Map<String, String> mentions;

  // An '@' that starts a word, then up to two words of a name.
  static final _typing = RegExp(r'(?:^|[\s(])@((?:[^\s@]+(?: [^\s@]*)?)?)$');

  /// What follows the '@' just before the cursor, or null.
  String? get query {
    if (!selection.isValid || !selection.isCollapsed) return null;
    final match = _typing.firstMatch(text.substring(0, selection.start));
    if (match == null) return null;
    final typed = match[1]!;
    // Carrying on after someone already picked.
    if (mentions.keys.any((name) => '@$typed'.startsWith('$name '))) {
      return null;
    }
    return typed;
  }

  void pick(JiraUser user) {
    final typed = query;
    if (typed == null) return;
    final end = selection.start;
    final start = end - typed.length - 1;
    final name = '@${user.displayName}';
    mentions[name] = user.accountId;
    final after = text.substring(end);
    value = TextEditingValue(
      text: '${text.substring(0, start)}$name'
          '${after.startsWith(' ') ? '' : ' '}$after',
      selection: TextSelection.collapsed(offset: start + name.length + 1),
    );
  }

  @override
  void clear() {
    _typingStyle = 0;
    fileOffsets.clear();
    mentions.clear();
    super.clear();
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final parts = splitMentions(text, mentions);
    if (_styles == ('0' * text.length) &&
        parts.every((part) => part.accountId == null)) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final marked = TextStyle(
      color: Theme.of(context).colorScheme.primary,
      fontWeight: FontWeight.w700,
    );
    final children = <InlineSpan>[];
    var pos = 0;
    for (final part in parts) {
      final end = pos + part.text.length;
      while (pos < end) {
        final start = pos;
        final mask = styleAt(pos++);
        while (pos < end && styleAt(pos) == mask) {
          pos++;
        }
        children.add(TextSpan(
            text: text.substring(start, pos),
            style: part.accountId != null
                ? marked
                : TextStyle(
                    fontWeight: mask & 1 != 0 ? FontWeight.bold : null,
                    fontStyle: mask & 2 != 0 ? FontStyle.italic : null,
                    decoration: mask & 4 != 0 ? TextDecoration.underline : null,
                    fontFamily: mask & 8 != 0 ? 'monospace' : null,
                    backgroundColor: mask & 8 != 0
                        ? Theme.of(context).colorScheme.surfaceContainerHighest
                        : null,
                  )));
      }
    }
    return TextSpan(style: style, children: children);
  }
}

/// The people matching what is being typed after '@', in a strip that sits on
/// the keyboard. Takes no room otherwise.
class MentionBar extends StatefulWidget {
  const MentionBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.search,
  });

  final MentionController controller;
  final FocusNode focusNode;
  final Future<List<JiraUser>> Function(String query) search;

  @override
  State<MentionBar> createState() => _MentionBarState();
}

class _MentionBarState extends State<MentionBar> {
  Timer? _wait;
  String? _query;
  List<JiraUser> _people = [];
  bool _searching = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    widget.focusNode.addListener(_changed);
  }

  @override
  void dispose() {
    _wait?.cancel();
    widget.controller.removeListener(_changed);
    widget.focusNode.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final query = widget.focusNode.hasFocus ? widget.controller.query : null;
    if (query == _query) return;
    _wait?.cancel();
    setState(() {
      if (_query == null || query == null) _people = [];
      _query = query;
      _searching = query != null;
      _error = null;
    });
    if (query != null) {
      _wait = Timer(const Duration(milliseconds: 250), () => _search(query));
    }
  }

  Future<void> _search(String query) async {
    var people = <JiraUser>[];
    String? error;
    try {
      people = await widget.search(query);
    } on JiraApiException catch (e) {
      error = e.message;
    }
    // A later keystroke has taken over.
    if (!mounted || query != _query) return;
    setState(() {
      _people = people;
      _error = error;
      _searching = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final query = _query;
    // After a space, finding no one means this is just a sentence.
    if (query == null ||
        (!_searching && _people.isEmpty && query.contains(' '))) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    return TextFieldTapRegion(
      child: Material(
        color: theme.colorScheme.surfaceContainerHigh,
        child: SafeArea(
          top: false,
          child: Semantics(
            container: true,
            label: 'People to mention',
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    for (final person in _people)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(
                          avatar: AssigneeAvatar(user: person, radius: 12),
                          label: Text(person.displayName),
                          onPressed: () => widget.controller.pick(person),
                        ),
                      ),
                    if (_people.isEmpty)
                      Text(
                        _error ?? (_searching ? 'Searching…' : 'No one found'),
                        style: theme.textTheme.bodyMedium,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
