import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/issue.dart';
import '../services/field_prefs.dart';
import '../services/jira_api_service.dart';
import '../widgets/attachments.dart';
import '../widgets/field_picker.dart';
import '../widgets/issue_card.dart';
import '../widgets/rich_body.dart';

/// Ticket detail.
/// Full description, comments, assignee / reporter, status, priority,
/// labels, subtasks, attachments, due date, status transition and
/// add-comment. In mock mode changes are local; in live mode they call
/// the Jira Cloud v3 API.

class TicketDetailScreen extends StatefulWidget {
  const TicketDetailScreen({
    super.key,
    required this.service,
    required this.issueKey,
    required this.initialIssue,
  });

  final JiraApiService service;
  final String issueKey;
  final Issue initialIssue;

  @override
  State<TicketDetailScreen> createState() => _TicketDetailScreenState();
}

class _TicketDetailScreenState extends State<TicketDetailScreen> {
  late Issue _issue;
  List<String> _transitions = [];
  bool _loading = true;
  bool _busy = false;
  bool _moving = false;
  String? _error;
  late final _commentController = TextEditingController(
    text: widget.service.drafts[widget.issueKey],
  );
  Set<String> _hidden = {};
  List<String> _order = [];

  @override
  void initState() {
    super.initState();
    _issue = widget.initialIssue;
    _commentController.addListener(
      () => widget.service.drafts[widget.issueKey] = _commentController.text,
    );
    _load();
  }

  bool _shows(String id) => !_hidden.contains(id);

  /// Jira sends times with an offset; show them in the phone's time zone.
  String _dateTime(DateTime time) =>
      DateFormat('d MMM yyyy, HH:mm').format(time.toLocal());

  List<String> get _fieldIds =>
      FieldPrefs.defaultOrder([for (final f in _issue.customFields) f.name]);

  void _chooseFields() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FieldPicker(
        fieldIds: _fieldIds,
        hidden: _hidden,
        order: _order,
        onHidden: (hidden) {
          setState(() => _hidden = hidden);
          FieldPrefs.save(hidden);
        },
        onOrder: (order) {
          setState(() => _order = order);
          FieldPrefs.saveOrder(order);
        },
      ),
    );
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Read before the ticket draws, so hidden fields never flash up.
      final hidden = await FieldPrefs.load();
      final order = await FieldPrefs.loadOrder();
      if (mounted) {
        _hidden = hidden;
        _order = order;
      }
      final results = await Future.wait([
        widget.service.fetchIssue(widget.issueKey),
        widget.service.fetchTransitions(widget.issueKey),
      ]);
      if (mounted) {
        setState(() {
          _issue = results[0] as Issue;
          _transitions = results[1] as List<String>;
        });
      }
    } on JiraApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _say(String message, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), action: action, persist: false),
      );
  }

  Future<void> _changeStatus(String newStatus, {bool offerUndo = true}) async {
    final previous = _issue.status;
    if (newStatus == previous || _moving) return;
    setState(() => _moving = true);
    try {
      final updated = await widget.service.transitionIssue(_issue, newStatus);
      // Each status allows different moves.
      var transitions = <String>[];
      try {
        transitions = await widget.service.fetchTransitions(widget.issueKey);
      } on JiraApiException {
        // The move worked. The list comes back when the ticket reloads.
      }
      if (!mounted) return;
      setState(() {
        _issue = updated;
        _transitions = transitions;
      });
      // Offered only where the workflow allows the way back.
      _say(
        'Moved to $newStatus',
        action: offerUndo && transitions.contains(previous)
            ? SnackBarAction(
                label: 'Undo',
                onPressed: () {
                  if (mounted) _changeStatus(previous, offerUndo: false);
                },
              )
            : null,
      );
    } on JiraApiException catch (e) {
      if (mounted) _say(e.message);
    } finally {
      if (mounted) setState(() => _moving = false);
    }
  }

  Future<void> _addComment() async {
    final text = _commentController.text;
    if (text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final updated = await widget.service.addComment(_issue, text);
      if (mounted) {
        setState(() => _issue = updated);
        _commentController.clear();
        FocusScope.of(context).unfocus();
      }
    } on JiraApiException catch (e) {
      if (mounted) _say(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toggleSubtask(Subtask subtask) {
    setState(() {
      _issue = widget.service.toggleSubtask(_issue, subtask);
    });
  }

  RichBody _body(String text, {double height = 1.5}) => RichBody(
        text,
        service: widget.service,
        attachments: _issue.attachments,
        height: height,
      );

  /// The widgets for one optional section; empty if the ticket has none.
  List<Widget> _section(BuildContext context, String id) {
    final scheme = Theme.of(context).colorScheme;
    switch (id) {
      case 'People':
        return [
          _Section(
            title: 'People',
            child: Column(
              children: [
                _PersonRow(
                  label: 'Assignee',
                  user: _issue.assignee,
                ),
                const SizedBox(height: 8),
                _PersonRow(
                  label: 'Reporter',
                  user: _issue.reporter,
                ),
              ],
            ),
          ),
        ];
      case 'Due date':
        return [
          if (_issue.dueDate != null)
            _Section(
              title: 'Due date',
              child: Text(
                DateFormat('EEEE, d MMMM yyyy').format(_issue.dueDate!),
              ),
            ),
        ];
      case 'Labels':
        return [
          if (_issue.labels.isNotEmpty)
            _Section(
              title: 'Labels',
              child: Wrap(
                spacing: 8,
                children:
                    _issue.labels.map((l) => Chip(label: Text(l))).toList(),
              ),
            ),
        ];
      case 'Description':
        return [
          // Skip an empty description when custom fields hold the content.
          if (_issue.description.isNotEmpty || _issue.customFields.isEmpty)
            _Section(
              title: 'Description',
              child: _body(
                _issue.description.isEmpty
                    ? 'No description.'
                    : _issue.description,
              ),
            ),
        ];
      case 'Subtasks':
        return [
          if (_issue.subtasks.isNotEmpty)
            _Section(
              title:
                  'Subtasks (${_issue.subtasks.where((s) => s.done).length}/${_issue.subtasks.length})',
              child: Column(
                children: _issue.subtasks.map((subtask) {
                  final title = Text(
                    subtask.summary,
                    style: subtask.done
                        ? const TextStyle(
                            decoration: TextDecoration.lineThrough,
                          )
                        : null,
                  );
                  if (_issue.isSample) {
                    return CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: title,
                      subtitle: Text(subtask.key),
                      value: subtask.done,
                      onChanged: (_) => _toggleSubtask(subtask),
                    );
                  }
                  // Live ticks are not saved to Jira, so show state only.
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      subtask.done
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      semanticLabel: subtask.done ? 'Done' : 'Not done',
                    ),
                    title: title,
                    subtitle: Text(subtask.key),
                  );
                }).toList(),
              ),
            ),
        ];
      case 'Attachments':
        return [
          if (_issue.attachments.isNotEmpty)
            _Section(
              title: 'Attachments',
              child: Column(
                children: [
                  for (final a in _issue.attachments)
                    AttachmentTile(service: widget.service, attachment: a),
                ],
              ),
            ),
        ];
      case 'Comments':
        return [
          _Section(
            title: 'Comments (${_issue.comments.length})',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _commentController,
                  minLines: 1,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(hintText: 'Add a comment'),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _commentController,
                    builder: (context, value, _) => FilledButton.icon(
                      onPressed: _busy || value.text.trim().isEmpty
                          ? null
                          : _addComment,
                      icon: _busy
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send_outlined),
                      label: Text(_busy ? 'Posting' : 'Post comment'),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (_issue.comments.isEmpty) const Text('No comments yet.'),
                for (final comment in _issue.comments.reversed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AssigneeAvatar(user: comment.author, radius: 16),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      comment.author.displayName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    DateFormat('d MMM, HH:mm')
                                        .format(comment.created.toLocal()),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              _body(comment.body, height: 1.45),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ];
      default:
        return [
          for (final field in _issue.customFields)
            if (FieldPrefs.custom(field.name) == id)
              _Section(
                title: field.name,
                child: _body(field.text),
              ),
        ];
    }
  }

  /// The status badge is also how it is changed.
  Widget _statusControl(BuildContext context) {
    final moves = _transitions.toSet()..remove(_issue.status);
    if (moves.isEmpty) {
      return StatusBadge(
        status: _issue.status,
        category: _issue.statusCategory,
      );
    }
    final (background, foreground) = statusColors(
      context,
      _issue.status,
      _issue.statusCategory,
    );
    return MenuAnchor(
      alignmentOffset: const Offset(0, 4),
      menuChildren: [
        for (final status in moves)
          MenuItemButton(
            leadingIcon: const Icon(Icons.arrow_forward),
            onPressed: () => _changeStatus(status),
            child: Text(status),
          ),
      ],
      builder: (context, menu, _) => ActionChip(
        tooltip: 'Change status',
        backgroundColor: background,
        labelStyle: TextStyle(color: foreground, fontWeight: FontWeight.w700),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Text(_issue.status, overflow: TextOverflow.ellipsis),
            ),
            Icon(Icons.arrow_drop_down, size: 20, color: foreground),
          ],
        ),
        onPressed:
            _moving ? null : () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) ScaffoldMessenger.of(context).hideCurrentSnackBar();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.issueKey),
          actions: [
            if (_issue.isSample)
              const Padding(
                padding: EdgeInsets.only(right: 16),
                child: Chip(label: Text('SAMPLE')),
              ),
            IconButton(
              icon: const Icon(Icons.tune),
              tooltip: 'Choose fields',
              onPressed: _loading ? null : _chooseFields,
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: _load,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        _issue.summary,
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _statusControl(context),
                          TypeBadge(type: _issue.issueType),
                          PriorityChip(priority: _issue.priority),
                          // Left out when empty, to avoid a double gap.
                          if (_issue.dueDate != null) DueChip(issue: _issue),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Created ${_dateTime(_issue.created)}\n'
                        'Updated ${_dateTime(_issue.updated)}',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_moving)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: LinearProgressIndicator(
                            semanticsLabel: 'Changing status',
                          ),
                        ),
                      for (final id in FieldPrefs.arrange(_fieldIds, _order))
                        if (_shows(id)) ..._section(context, id),
                      const SizedBox(height: 24),
                    ],
                  ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall
                    ?.copyWith(color: theme.colorScheme.primary),
              ),
              const SizedBox(height: 8),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.label, required this.user});

  final String label;
  final JiraUser user;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 80,
          child: Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        AssigneeAvatar(user: user, radius: 14),
        const SizedBox(width: 8),
        Expanded(child: Text(user.displayName)),
      ],
    );
  }
}
