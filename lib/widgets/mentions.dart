import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/issue.dart';
import '../models/mentions.dart';
import '../services/jira_api_service.dart';
import 'issue_card.dart';

/// A comment box that knows which '@Name's are real mentions, and shows them
/// in colour.
class MentionController extends TextEditingController {
  MentionController({super.text, Map<String, String>? mentions})
      : mentions = mentions ?? {};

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
    if (parts.every((part) => part.accountId == null)) {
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
    return TextSpan(
      style: style,
      children: [
        for (final part in parts)
          TextSpan(
            text: part.text,
            style: part.accountId == null ? null : marked,
          ),
      ],
    );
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
