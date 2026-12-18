import 'package:material_ui/material_ui.dart';

import '../models/saved_filter.dart';
import '../services/jira_api_service.dart';
import '../theme.dart';
import 'open_from.dart';

/// Stars or unstars a saved filter.
class StarButton extends StatelessWidget {
  const StarButton({
    super.key,
    required this.filter,
    required this.onPressed,
  });

  final SavedFilter filter;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: filter.starred ? 'Unstar ${filter.name}' : 'Star ${filter.name}',
      isSelected: filter.starred,
      icon: const Icon(Icons.star_border_rounded),
      selectedIcon: Icon(Icons.star_rounded, color: scheme.primary),
      onPressed: onPressed,
    );
  }
}

/// A saved filter as one row of a grouped list.
class FilterTile extends StatelessWidget {
  const FilterTile({
    super.key,
    required this.filter,
    required this.index,
    required this.count,
    required this.onTap,
    required this.onStar,
    this.showOwner = false,
  });

  final SavedFilter filter;
  final int index;
  final int count;
  final VoidCallback onTap;
  final VoidCallback? onStar;
  final bool showOwner;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: groupGap),
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: groupShape(index, count),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.only(left: 16, right: 4),
          minTileHeight: 64,
          title: Text(
            filter.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          subtitle: showOwner && filter.owner.isNotEmpty
              ? Text(filter.owner, maxLines: 1, overflow: TextOverflow.ellipsis)
              : null,
          trailing: StarButton(filter: filter, onPressed: onStar),
          onTap: onTap,
        ),
      ),
    );
  }
}

/// Stars or unstars [filter] in Jira. Returns it as it now is, after
/// saying why if Jira refused.
Future<SavedFilter> toggleStar(
  BuildContext context,
  JiraApiService service,
  SavedFilter filter,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    return await service.setFilterStarred(filter, !filter.starred);
  } on JiraApiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
    return filter;
  }
}

/// Asks for a name and saves [jql] under it. Null if cancelled. A refusal,
/// such as a name already taken, is shown without losing what was typed.
Future<SavedFilter?> showSaveFilterDialog(
  BuildContext context,
  JiraApiService service,
  String jql,
) =>
    showOpenFromDialog<SavedFilter>(
      context: context,
      builder: (_) => _SaveFilterDialog(service: service, jql: jql),
    );

class _SaveFilterDialog extends StatefulWidget {
  const _SaveFilterDialog({required this.service, required this.jql});

  final JiraApiService service;
  final String jql;

  @override
  State<_SaveFilterDialog> createState() => _SaveFilterDialogState();
}

class _SaveFilterDialogState extends State<_SaveFilterDialog> {
  final _name = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await widget.service.saveFilter(name, widget.jql);
      if (mounted) Navigator.of(context).pop(saved);
    } on JiraApiException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Save filter'),
      scrollable: true,
      content: TextField(
        controller: _name,
        autofocus: true,
        maxLength: 255,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        onChanged: (_) => setState(() => _error = null),
        onSubmitted: (_) => _save(),
        decoration: InputDecoration(
          labelText: 'Filter name',
          errorText: _error,
          errorMaxLines: 4,
          counterText: '',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving || _name.text.trim().isEmpty ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}
