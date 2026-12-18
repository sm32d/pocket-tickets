import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/issue.dart';
import '../services/jira_api_service.dart';
import '../theme.dart';
import 'issue_card.dart';

/// What was chosen in [AssigneePicker]. [person] is null for "Unassigned".
/// Closing the sheet returns no choice at all.
class AssigneeChoice {
  const AssigneeChoice(this.person);

  final JiraUser? person;
}

/// Bottom sheet for giving a ticket to someone Jira says it can be assigned
/// to, or to no one.
class AssigneePicker extends StatefulWidget {
  const AssigneePicker({super.key, required this.service, required this.issue});

  final JiraApiService service;
  final Issue issue;

  @override
  State<AssigneePicker> createState() => _AssigneePickerState();
}

class _AssigneePickerState extends State<AssigneePicker> {
  final _search = TextEditingController();
  Timer? _wait;
  List<JiraUser> _people = [];
  String? _error;
  bool _loading = true;

  /// Only the latest search may show its answer.
  int _round = 0;

  @override
  void initState() {
    super.initState();
    _find();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _typed(String _) {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 250), _find);
    setState(() {});
  }

  Future<void> _find() async {
    final round = ++_round;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final people = await widget.service.searchAssignable(
        widget.issue,
        _search.text,
      );
      if (mounted && round == _round) setState(() => _people = people);
    } on JiraApiException catch (e) {
      if (mounted && round == _round) {
        setState(() {
          _people = [];
          _error = e.message;
        });
      }
    } finally {
      if (mounted && round == _round) setState(() => _loading = false);
    }
  }

  void _choose(JiraUser? person) =>
      Navigator.of(context).pop(AssigneeChoice(person));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final current = widget.issue.assignee;
    final typing = _search.text.trim().isNotEmpty;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;

    Widget tile({
      required Widget leading,
      required String name,
      required bool selected,
      required VoidCallback onTap,
    }) =>
        ListTile(
          minVerticalPadding: 12,
          leading: leading,
          title: Text(name),
          trailing: selected
              ? Icon(Icons.check,
                  color: scheme.primary, semanticLabel: 'Current')
              : null,
          selected: selected,
          onTap: onTap,
        );

    return Padding(
      // Keeps the list above the keyboard while searching.
      padding: EdgeInsets.only(bottom: keyboard),
      child: FractionallySizedBox(
        heightFactor: keyboard > 0 ? 1 : 0.7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: Semantics(
                header: true,
                child: Text('Assignee', style: theme.textTheme.titleLarge),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _search,
                onChanged: _typed,
                decoration: searchDecoration(
                  context,
                  hint: 'Search people…',
                  suffixIcon: typing
                      ? IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _search.clear();
                            _find();
                          },
                        )
                      : null,
                ),
              ),
            ),
            if (_loading) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(top: 8, bottom: 16),
                children: [
                  // Offered while the list is not narrowed to a name.
                  if (!typing)
                    tile(
                      leading: CircleAvatar(
                        backgroundColor: scheme.surfaceContainerHighest,
                        child: Icon(
                          Icons.person_off_outlined,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      name: 'Unassigned',
                      selected: current.accountId.isEmpty,
                      onTap: () => _choose(null),
                    ),
                  for (final person in _people)
                    tile(
                      leading: AssigneeAvatar(user: person, radius: 20),
                      name: person.displayName,
                      selected: person.accountId == current.accountId,
                      onTap: () => _choose(person),
                    ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error!),
                    )
                  else if (!_loading && _people.isEmpty && typing)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('No one found who can be assigned this.'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
