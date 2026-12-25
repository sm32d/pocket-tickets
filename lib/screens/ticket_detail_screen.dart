import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models/issue.dart';
import '../services/device_files.dart';
import '../services/field_prefs.dart';
import '../services/jira_api_service.dart';
import '../theme.dart' show groupGap, groupShape, spatialSpring;
import '../widgets/pull_to_refresh.dart';
import '../widgets/assignee_picker.dart';
import '../widgets/attachments.dart';
import '../widgets/error_view.dart';
import '../widgets/field_picker.dart';
import '../widgets/issue_card.dart';
import '../widgets/mentions.dart';
import '../widgets/open_from.dart';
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
    this.onSignIn,
  });

  final JiraApiService service;
  final String issueKey;
  final Issue initialIssue;

  /// Opens the sign-in form, for a token that has stopped working.
  final VoidCallback? onSignIn;

  @override
  State<TicketDetailScreen> createState() => _TicketDetailScreenState();
}

class _TicketDetailScreenState extends State<TicketDetailScreen>
    with SingleTickerProviderStateMixin {
  late Issue _issue;
  List<Transition> _transitions = [];

  /// What Jira lets this ticket's priority be changed to; empty if it does
  /// not let it be changed.
  List<PriorityChoice> _priorityChoices = [];
  final _composer = GlobalKey();
  final _composerFocus = FocusNode();
  bool _loading = true;
  bool _busy = false;
  bool _expandedComposer = false;
  bool _composerVisible = false;
  final _draftBox = GlobalKey();
  final _inputKey = GlobalKey();
  final _viewport = GlobalKey();
  Rect _origin = Rect.zero;
  late final _reveal = AnimationController(
      vsync: this, duration: Motion.pageOpen, reverseDuration: Motion.pageClose)
    ..addStatusListener((status) {
      if (status == AnimationStatus.dismissed && mounted) {
        setState(() => _expandedComposer = false);
      }
    });

  void _checkComposer() {
    if (!mounted || _expandedComposer) return;
    final field = _draftBox.currentContext?.findRenderObject() as RenderBox?;
    final viewport = _viewport.currentContext?.findRenderObject() as RenderBox?;
    final visible = field != null &&
        field.hasSize &&
        viewport != null &&
        viewport.hasSize &&
        (field.localToGlobal(Offset.zero) & field.size)
            .overlaps(viewport.localToGlobal(Offset.zero) & viewport.size);
    if (visible != _composerVisible) setState(() => _composerVisible = visible);
  }

  bool _uploading = false;
  bool _moving = false;
  final _togglingSubtasks = <String>{};
  bool _openingLink = false;

  /// Long comments shown in full, by [_commentKey].
  final Set<String> _openComments = {};
  bool _assigning = false;
  bool _changingPriority = false;
  bool _changingLabel = false;
  bool _changingDue = false;
  // A notifier, so scrolling rebuilds only the button, not the ticket.
  final _fabExtended = ValueNotifier<bool>(true);

  /// Not yet offered the choice of fields. Off until preferences are read,
  /// so the card never flashes up.
  bool _showTip = false;
  JiraApiException? _error;
  late final _commentController = MentionController(
    text: widget.service.drafts[widget.issueKey],
    offsets: widget.service.draftOffsets.putIfAbsent(widget.issueKey, () => {}),
    formats: widget.service.draftFormats[widget.issueKey] ?? '',
    mentions:
        widget.service.draftMentions.putIfAbsent(widget.issueKey, () => {}),
  );
  Set<String> _hidden = {};
  List<String> _order = [];

  /// Started from [JiraApiService.cachedTicket], so nothing is held back.
  bool _fromCache = false;
  DateTime? _saved;
  bool _draftWarning = false;

  /// A remembered ticket is being brought up to date; shows the refresh
  /// indicator meanwhile.
  bool _updating = false;

  /// Comment was tapped with comments hidden: show them for this visit.
  bool _revealComments = false;

  @override
  void initState() {
    super.initState();
    _issue = widget.initialIssue;
    // Opened before this session: start from what was read last, with no
    // loader, and bring it up to date behind it.
    final seen = widget.service.cachedTicket(widget.issueKey);
    if (seen != null) {
      _issue = seen.issue;
      _transitions = seen.transitions;
      _priorityChoices = seen.priorities;
      _hidden = seen.hidden;
      _order = seen.order;
      _showTip = seen.showTip;
      _loading = false;
      _fromCache = true;
      _updating = true;
    }
    final service = widget.service;
    final session = service.connection;
    _commentController.addListener(() async {
      if (service.connection != session ||
          ((service.drafts[widget.issueKey] ?? '') == _commentController.text &&
              (service.draftFormats[widget.issueKey] ?? '') ==
                  _commentController.formats)) {
        return;
      }
      await service.saveDraft(widget.issueKey, _commentController.text,
          formats: _commentController.formats);
      if (mounted && service.storageFailed && !_draftWarning) {
        setState(() => _draftWarning = true);
      }
    });
    _load();
  }

  bool _shows(String id) =>
      !_hidden.contains(id) || (id == 'Comments' && _revealComments);

  /// Jira sends times with an offset; show them in the phone's time zone.
  String _dateTime(DateTime time) =>
      DateFormat('d MMM yyyy, HH:mm').format(time.toLocal());

  List<String> get _fieldIds =>
      FieldPrefs.defaultOrder([for (final f in _issue.customFields) f.name]);

  void _chooseFields() {
    // A field hidden elsewhere is listed too, so it can be brought back
    // from any ticket.
    final names = {for (final f in _issue.customFields) f.name};
    final ids = FieldPrefs.defaultOrder([
      ...names,
      for (final id in _hidden)
        if (FieldPrefs.isCustom(id)) FieldPrefs.label(id),
    ]);
    final absent = {
      for (final id in ids)
        if (_section(context, id).isEmpty) id,
    };
    showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: sheetMotion,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => FieldPicker(
        fieldIds: ids,
        absent: absent,
        hidden: _hidden,
        order: _order,
        onHidden: (hidden) {
          setState(() {
            _hidden = hidden;
            _revealComments = false;
          });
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
    _reveal.dispose();
    _commentController.dispose();
    _composerFocus.dispose();
    _fabExtended.dispose();
    // Keeps edits made here, so reopening shows them.
    if (!_loading && _error == null && _saved == null) {
      widget.service.cacheTicket(widget.issueKey, (
        issue: _issue,
        transitions: _transitions,
        priorities: _priorityChoices,
        hidden: _hidden,
        order: _order,
        showTip: _showTip,
      ));
    }
    super.dispose();
  }

  /// [refresh] keeps the ticket on screen while it is read again.
  int _generation = 0;
  Future<void> _load({bool refresh = false}) async {
    final generation = ++_generation;
    final started = DateTime.now();
    // Failures leave the ticket on screen, and nothing is held back.
    final quiet = refresh || _fromCache;
    _fromCache = false;
    if (!quiet) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      // Read before the ticket draws, so hidden fields never flash up.
      final hidden = await FieldPrefs.load();
      final order = await FieldPrefs.loadOrder();
      final tipSeen = await FieldPrefs.tipSeen();
      if (mounted && generation == _generation) {
        _hidden = hidden;
        _order = order;
        _showTip = !tipSeen;
        final copy = widget.service.savedIssue(widget.issueKey);
        if (!quiet && copy != null) {
          setState(() {
            _issue = copy;
            _saved = widget.service.savedAt(widget.issueKey);
            _loading = false;
            _updating = true;
          });
        }
      }
      if (!mounted || generation != _generation) return;
      final results = await Future.wait([
        widget.service.fetchIssue(widget.issueKey),
        widget.service.fetchTransitions(widget.issueKey),
        // Not worth failing the ticket over: without it, priority is
        // simply shown as text.
        widget.service
            .fetchPriorities(widget.issueKey)
            .onError<JiraApiException>((_, __) => <PriorityChoice>[]),
        widget.service.resolveAccount().then((_) => true),
      ]);
      if (mounted && generation == _generation) {
        setState(() {
          _saved = null;
          _issue = results[0] as Issue;
          _transitions = results[1] as List<Transition>;
          _priorityChoices = results[2] as List<PriorityChoice>;
        });
      }
    } on JiraApiException catch (e) {
      if (!mounted || generation != _generation) return;
      // A failed refresh leaves the ticket readable, unless signed out.
      final copy = widget.service.savedIssue(widget.issueKey);
      if (copy != null && (e.statusCode == null || e.statusCode! >= 500)) {
        setState(() {
          _issue = copy;
          _saved = widget.service.savedAt(widget.issueKey);
          _error = null;
        });
      } else if (quiet && ![401, 403, 404].contains(e.statusCode)) {
        _say(e.message);
      } else {
        setState(() => _error = e);
      }
    } finally {
      // Opening a ticket holds the loader for one full turn, or it flashes
      // by too quickly to read as loading. Not for errors, or with
      // animations off.
      if (!quiet && _error == null && mounted) {
        final left = _loaderTurn - DateTime.now().difference(started);
        if (!left.isNegative && !MediaQuery.disableAnimationsOf(context)) {
          await Future<void>.delayed(left);
        }
      }
      if (mounted && generation == _generation) {
        setState(() {
          _loading = false;
          _updating = false;
        });
      }
    }
  }

  /// One full turn of the loader.
  static const _loaderTurn = Duration(seconds: 1);

  void _say(String message, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), action: action, persist: false),
      );
  }

  /// A tap in the status menu. Moves that close a ticket ask first, and
  /// moves needing more than the app can supply say so.
  Future<void> _choose(Transition move) async {
    if (move.needs.isNotEmpty) return _explainNeeds(move);
    String? resolutionId;
    if (move.resolutions.isNotEmpty) {
      resolutionId = await _askResolution(move);
      if (resolutionId == null) return;
    } else if (move.closes && !await _confirmClose(move)) {
      return;
    }
    if (mounted) await _changeStatus(move, resolutionId: resolutionId);
  }

  Future<bool> _confirmClose(Transition move) async =>
      await showOpenFromDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Move to ${move.name}?'),
          content: Text('This closes ${widget.issueKey}.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Close ticket'),
            ),
          ],
        ),
      ) ??
      false;

  Future<String?> _askResolution(Transition move) => showOpenFromDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text('Move to ${move.name} as'),
          children: [
            for (final entry in move.resolutions.entries)
              SimpleDialogOption(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
                onPressed: () => Navigator.of(context).pop(entry.key),
                child: Text(entry.value),
              ),
          ],
        ),
      );

  Future<void> _explainNeeds(Transition move) => showOpenFromDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Finish this in Jira'),
          content: Text(
            'Moving to ${move.name} needs ${move.needs.join(', ')}, which '
            'this app cannot fill in.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(context).pop();
                openWebPage(
                  '${widget.service.connection!.baseUrl}'
                  '/browse/${widget.issueKey}',
                );
              },
              child: const Text('Open in Jira'),
            ),
          ],
        ),
      );

  Future<void> _changeStatus(
    Transition move, {
    String? resolutionId,
    bool offerUndo = true,
  }) async {
    final newStatus = move.name;
    final previous = _issue.status;
    if (newStatus == previous || _moving) return;
    setState(() => _moving = true);
    try {
      final updated = await widget.service.transitionIssue(
        _issue,
        newStatus,
        transitionId: move.id,
        resolutionId: resolutionId,
      );
      // Each status allows different moves.
      var transitions = <Transition>[];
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
      // Offered only where the workflow allows a plain way back.
      final undo = transitions
          .where(
            (t) =>
                t.name == previous && t.needs.isEmpty && t.resolutions.isEmpty,
          )
          .firstOrNull;
      _say(
        'Moved to $newStatus',
        action: offerUndo && undo != null
            ? SnackBarAction(
                label: 'Undo',
                onPressed: () {
                  if (mounted) _changeStatus(undo, offerUndo: false);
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

  Future<void> _chooseAssignee() async {
    final choice = await showModalBottomSheet<AssigneeChoice>(
      context: context,
      sheetAnimationStyle: sheetMotion,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => AssigneePicker(service: widget.service, issue: _issue),
    );
    if (choice == null || !mounted) return;
    await _setAssignee(choice.person);
  }

  Future<void> _setAssignee(JiraUser? person, {bool offerUndo = true}) async {
    final previous = _issue.assignee;
    final target = person ?? JiraUser.unassigned;
    if (target.accountId == previous.accountId || _assigning) return;
    setState(() => _assigning = true);
    try {
      final updated = await widget.service.assignIssue(_issue, person);
      if (!mounted) return;
      setState(() => _issue = updated);
      _say(
        person == null ? 'Unassigned' : 'Assigned to ${person.displayName}',
        action: offerUndo
            ? SnackBarAction(
                label: 'Undo',
                onPressed: () {
                  if (mounted) {
                    _setAssignee(
                      previous.accountId.isEmpty ? null : previous,
                      offerUndo: false,
                    );
                  }
                },
              )
            : null,
      );
    } on JiraApiException catch (e) {
      if (mounted) _say(e.message);
    } finally {
      if (mounted) setState(() => _assigning = false);
    }
  }

  Future<void> _chooseDueDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final current = _issue.dueDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? today,
      // Past dates are allowed: a ticket can be overdue.
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Due date',
    );
    if (picked == null || !mounted) return;
    await _setDue(picked);
  }

  Future<void> _setDue(DateTime? date, {bool offerUndo = true}) async {
    if (_changingDue) return;
    final previous = _issue.dueDate;
    setState(() => _changingDue = true);
    try {
      final updated = await widget.service.setDueDate(_issue, date);
      if (!mounted) return;
      setState(() => _issue = updated);
      _say(
        date == null
            ? 'Due date cleared'
            : 'Due ${DateFormat('d MMM yyyy').format(date)}',
        action: offerUndo
            ? SnackBarAction(
                label: 'Undo',
                onPressed: () {
                  if (mounted) _setDue(previous, offerUndo: false);
                },
              )
            : null,
      );
    } on JiraApiException catch (e) {
      if (mounted) _say(e.message);
    } finally {
      if (mounted) setState(() => _changingDue = false);
    }
  }

  Future<void> _addLabel() async {
    final typed = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: sheetMotion,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _LabelSheet(
        existing: _issue.labels,
        suggest: widget.service.searchLabels,
      ),
    );
    if (typed == null || !mounted) return;
    await _changeLabel(typed, add: true);
  }

  Future<void> _removeLabel(String label) => _changeLabel(label, add: false);

  Future<void> _changeLabel(
    String label, {
    required bool add,
    bool offerUndo = true,
  }) async {
    if (_changingLabel) return;
    setState(() => _changingLabel = true);
    try {
      final updated = await widget.service.changeLabel(
        _issue,
        label,
        add: add,
      );
      if (!mounted) return;
      setState(() => _issue = updated);
      _say(
        add ? 'Added label $label' : 'Removed label $label',
        action: offerUndo
            ? SnackBarAction(
                label: 'Undo',
                onPressed: () {
                  if (!mounted) return;
                  // The guard above has cleared by the time Undo is tapped.
                  _changeLabel(label, add: !add, offerUndo: false);
                },
              )
            : null,
      );
    } on JiraApiException catch (e) {
      if (mounted) _say(e.message);
    } finally {
      if (mounted) setState(() => _changingLabel = false);
    }
  }

  /// A tap in the priority menu.
  Future<void> _changePriority(PriorityChoice choice,
      {bool offerUndo = true}) async {
    if (_saved != null || _changingPriority || choice.name == _issue.priority) {
      return;
    }
    final previous = _priorityChoices
        .where((option) => option.name == _issue.priority)
        .firstOrNull;
    setState(() => _changingPriority = true);
    try {
      final updated = await widget.service.setPriority(_issue, choice);
      if (!mounted) return;
      setState(() => _issue = updated);
      _say(
        'Priority set to ${choice.name}',
        action: !offerUndo || previous == null
            ? null
            : SnackBarAction(
                label: 'Undo',
                onPressed: () => _changePriority(previous, offerUndo: false),
              ),
      );
    } on JiraApiException catch (e) {
      if (mounted) _say(e.message);
    } finally {
      if (mounted) setState(() => _changingPriority = false);
    }
  }

  int _filePage = 0;
  bool _mutating = false;
  Future<bool> _confirmRemoval(String title, String detail) async =>
      await showDialog<bool>(
          context: context,
          builder: (ctx) =>
              AlertDialog(title: Text(title), content: Text(detail), actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel')),
                FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: Theme.of(ctx).colorScheme.error,
                        foregroundColor: Theme.of(ctx).colorScheme.onError),
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Delete')),
              ])) ??
      false;

  Future<void> _change(Future<Issue> Function() submit) async {
    if (!mounted || _mutating) return;
    setState(() => _mutating = true);
    try {
      final result = await submit();
      if (mounted) {
        setState(() {
          _issue = result;
          _filePage = 0;
        });
      }
    } on JiraApiException catch (e) {
      if (mounted) _say(e.message);
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  Future<void> _removeFile(Attachment file) async {
    if (await _confirmRemoval('Delete attachment?',
        '${file.filename} will be deleted from the ticket for everyone. Comments and descriptions using it may lose their preview.')) {
      await _change(() => widget.service.removeAttachment(_issue, file));
    }
  }

  Future<void> _editComment(IssueComment c) async {
    // Change text runs in place. Preserve marks, mentions, links and media IDs.
    final doc = c.document == null
        ? <String, dynamic>{
            'type': 'doc',
            'version': 1,
            'content': [
              {
                'type': 'paragraph',
                'content': [
                  {'type': 'text', 'text': c.body}
                ]
              }
            ]
          }
        : jsonDecode(jsonEncode(c.document)) as Map<String, dynamic>;
    final updated = await Navigator.of(context).push<Issue>(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _CommentEditor(
        ticket: _issue.key,
        document: doc,
        save: () => widget.service.changeComment(_issue, c, doc),
      ),
    ));
    if (mounted && updated != null) setState(() => _issue = updated);
  }

  Widget _actions({IssueComment? comment, Attachment? file}) => MenuAnchor(
          menuChildren: [
            if (comment != null)
              MenuItemButton(
                  leadingIcon: const Icon(Icons.edit_outlined),
                  onPressed: () => _editComment(comment),
                  child: const Text('Edit comment')),
            if (file != null)
              MenuItemButton(
                  leadingIcon: const Icon(Icons.upload_file),
                  onPressed: _attach,
                  child: const Text('Upload corrected file')),
            MenuItemButton(
                leadingIcon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (file != null) {
                    await _removeFile(file);
                  } else if (await _confirmRemoval('Delete comment?',
                      'This removes your comment for everyone. Attached files stay on the ticket.')) {
                    await _change(() =>
                        widget.service.changeComment(_issue, comment!, null));
                  }
                },
                child: Text(
                    file == null ? 'Delete comment' : 'Delete attachment')),
          ],
          builder: (_, menu, child) => IconButton(
              tooltip: file == null ? 'Comment actions' : 'Attachment actions',
              onPressed: _mutating || _busy || _uploading
                  ? null
                  : () => menu.isOpen ? menu.close() : menu.open(),
              icon: const Icon(Icons.more_vert)));

  Future<void> _attach() async {
    setState(() => _uploading = true);
    final connection = widget.service.connection;
    try {
      final file = await pickAttachment();
      if (!mounted || file == null) return;
      final sample = widget.service.isMock;
      final size =
          Attachment(id: '', filename: file.name, sizeBytes: file.bytes.length)
              .sizeLabel;
      final ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                title: Text('Attach to ${_issue.key}?'),
                content: SingleChildScrollView(
                    child: Text(
                        '${file.name} ($size)\n\n${sample ? "Sample only. Nothing will be uploaded." : "People who can see this ticket may see the file."}')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(sample ? 'Add to sample' : 'Upload')),
                ],
              ));
      if (!mounted || ok != true || connection != widget.service.connection) {
        return;
      }
      final added =
          await widget.service.uploadAttachment(_issue, file.name, file.bytes);
      if (!mounted) return;
      setState(() => _issue =
          _issue.copyWith(attachments: [..._issue.attachments, added]));
      setState(() => _filePage = 0);
      _say('File attached.');
    } on PlatformException catch (e) {
      if (mounted) {
        _say(e.code == 'large'
            ? 'Choose a file up to 10 MB.'
            : 'Could not read this file.');
      }
    } on JiraApiException catch (e) {
      if (mounted) _say(e.message);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  late final _pending =
      widget.service.pendingFiles.putIfAbsent(widget.issueKey, () => []);
  late final _uploaded =
      widget.service.postedFiles.putIfAbsent(widget.issueKey, () => []);
  bool get _hasFiles => _pending.isNotEmpty || _uploaded.isNotEmpty;
  bool _picking = false;

  int get _cursor => _commentController.selection.isValid
      ? _commentController.selection.end
      : _commentController.text.length;
  void _place(String key) {
    setState(() => _commentController.fileOffsets[key] = _cursor);
  }

  String _placement(String key) {
    final text = _commentController.text;
    final at = (_commentController.fileOffsets[key] ?? text.length)
        .clamp(0, text.length);
    if (at == 0) return 'At start';
    if (at == text.length) return 'At end';
    final before = text.substring(0, at).trim().split(RegExp(r'\s+'));
    return 'After “${before.skip((before.length - 3).clamp(0, before.length)).join(' ')}”';
  }

  Future<void> _pickForComment() async {
    final offset = _cursor;
    setState(() => _picking = true);
    final session = widget.service.connection;
    try {
      final file = await pickAttachment();
      if (!mounted || file == null || session != widget.service.connection) {
        return;
      }
      if (_pending.any((p) => p.name == file.name)) {
        _say('A file with this name is already selected.');
        return;
      }
      final total = widget.service.pendingFiles.values
          .expand((list) => list)
          .fold<int>(0, (sum, f) => sum + f.bytes.length);
      if (total + file.bytes.length > 20 * 1024 * 1024) {
        _say('Keep pending files across drafts under 20 MB.');
        return;
      }
      _commentController.fileOffsets['pending:${file.name}'] = offset;
      setState(() => _pending.add(file));
    } on PlatformException catch (e) {
      if (mounted) {
        _say(e.code == 'large'
            ? 'Choose a file up to 10 MB.'
            : 'Could not read this file.');
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _switchComposer(bool expand) {
    final still = stillOf(context);
    if (!expand) {
      if (still) {
        _reveal.value = 0;
      } else if (_reveal.status != AnimationStatus.reverse) {
        _reveal.reverse();
      }
      return;
    }
    final field = _draftBox.currentContext!.findRenderObject() as RenderBox;
    _origin =
        field.localToGlobal(Offset.zero, ancestor: context.findRenderObject()) &
            field.size;
    setState(() => _expandedComposer = true);
    _composerFocus.requestFocus();
    if (still) {
      _reveal.value = 1;
    } else {
      _reveal.forward();
    }
  }

  Widget _attachmentButton() => IconButton(
      tooltip: 'Attach to comment',
      onPressed: _busy || _picking ? null : _pickForComment,
      icon: const Icon(Icons.attach_file));

  Widget _input() => TextField(
      key: _inputKey,
      onTapOutside: _expandedComposer ? null : (_) => _composerFocus.unfocus(),
      readOnly: _busy,
      focusNode: _composerFocus,
      controller: _commentController,
      minLines: _expandedComposer ? 5 : 1,
      maxLines: _expandedComposer ? null : 5,
      textCapitalization: TextCapitalization.sentences,
      scrollPadding: const EdgeInsets.fromLTRB(20, 72, 20, 96),
      decoration: InputDecoration(
        isDense: true,
        hintText: _expandedComposer
            ? 'Add a comment, @ to mention'
            : 'Add a comment…',
        filled: false,
        border: InputBorder.none,
        focusedBorder: InputBorder.none,
        enabledBorder: InputBorder.none,
        contentPadding: EdgeInsets.zero,
      ));

  Widget _inlineComposer() {
    if (_expandedComposer) {
      return Container(
        height: _origin.height,
        decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(20)),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return ListenableBuilder(
        listenable: Listenable.merge([_composerFocus, _commentController]),
        builder: (context, _) {
          final active = _composerFocus.hasFocus ||
              _commentController.text.isNotEmpty ||
              _hasFiles ||
              _picking;
          final duration = stillOf(context) ? Duration.zero : Motion.quick;
          return TextFieldTapRegion(
              child: AnimatedContainer(
                  key: _draftBox,
                  duration: duration,
                  curve: Motion.pageCurve,
                  decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          width: 1.5,
                          color: _composerFocus.hasFocus
                              ? scheme.primary
                              : Colors.transparent)),
                  child: Column(children: [
                    Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!active) _attachmentButton(),
                          Expanded(
                              key: const ValueKey('draft'),
                              child: Padding(
                                  padding: EdgeInsets.only(
                                      left: active ? 14 : 0,
                                      top: 12,
                                      bottom: 12),
                                  child: _input())),
                          IconButton(
                              tooltip: 'Write in full screen',
                              onPressed: _busy || _picking
                                  ? null
                                  : () => _switchComposer(true),
                              icon: const Icon(Icons.open_in_full)),
                        ]),
                    AnimatedSize(
                        duration: duration,
                        curve: Motion.pageCurve,
                        alignment: Alignment.topCenter,
                        child: active
                            ? Column(children: [
                                Divider(
                                    height: 1,
                                    indent: 12,
                                    endIndent: 12,
                                    color: scheme.outlineVariant),
                                Row(children: [
                                  Expanded(
                                      child: SingleChildScrollView(
                                          scrollDirection: Axis.horizontal,
                                          child: _toolbar())),
                                  _postButton(),
                                ])
                              ])
                            : const SizedBox(width: double.infinity)),
                  ])));
        });
  }

  List<Widget> _draftFields() => [
        if (_draftWarning)
          const Text('Could not save this draft on your phone.'),
        if (_saved != null)
          const Text('You can draft a comment. Refresh before posting.'),
        if (_expandedComposer) _input() else _inlineComposer(),
        for (final file in _pending)
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.insert_drive_file_outlined),
              title:
                  Text(file.name, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: ListenableBuilder(
                  listenable: _commentController,
                  builder: (_, __) => Text(
                      '${_placement('pending:${file.name}')} · ${Attachment(id: '', filename: file.name, sizeBytes: file.bytes.length).sizeLabel}')),
              onTap: _busy ? null : () => _place('pending:${file.name}'),
              trailing: IconButton(
                  tooltip: 'Remove file',
                  icon: const Icon(Icons.close),
                  onPressed: _busy
                      ? null
                      : () => setState(() => _pending.remove(file)))),
        if (_pending.isNotEmpty)
          Text(
              widget.service.isMock
                  ? 'Sample only. Nothing will be uploaded.'
                  : 'Tap a file to move it to the cursor. Reselect files after restarting.',
              style: Theme.of(context).textTheme.bodySmall),
        for (final file in _uploaded)
          ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(file.filename),
              subtitle: ListenableBuilder(
                  listenable: _commentController,
                  builder: (_, __) => Text(
                      'Already on ticket · ${_placement('uploaded:${file.id}')}')),
              onTap: _busy ? null : () => _place('uploaded:${file.id}'),
              trailing: IconButton(
                  tooltip: 'Remove from comment',
                  icon: const Icon(Icons.close),
                  onPressed: _busy
                      ? null
                      : () => setState(() => _uploaded.remove(file)))),
      ];

  Widget _postButton() => ValueListenableBuilder<TextEditingValue>(
        valueListenable: _commentController,
        builder: (context, value, _) {
          final enabled = _saved != null ||
                  _busy ||
                  _picking ||
                  (value.text.trim().isEmpty && !_hasFiles)
              ? null
              : _addComment;
          final icon = _busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
              : const Icon(Icons.send_outlined);
          return _expandedComposer
              ? FilledButton.icon(
                  onPressed: enabled,
                  icon: icon,
                  label: Text(_busy ? 'Posting' : 'Post'))
              : IconButton.filledTonal(
                  tooltip: _busy ? 'Posting' : 'Post comment',
                  onPressed: enabled,
                  icon: icon);
        },
      );

  Widget _fullComposer(ColorScheme scheme) => SafeArea(
      top: false,
      child: Column(children: [
        Expanded(
            child: SingleChildScrollView(
          primary: false,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _draftFields()),
        )),
        Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            child: Material(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(28),
                child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.all(4),
                    child: _toolbar()))),
      ]));

  Widget _toolbar() {
    final c = _commentController;
    return TextFieldTapRegion(
        child: ListenableBuilder(
            listenable: c,
            builder: (context, _) =>
                Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                  _attachmentButton(),
                  ..._formatActions(context, c, _composerFocus, _busy),
                  IconButton(
                      tooltip: 'Bulleted list',
                      onPressed: _busy
                          ? null
                          : () {
                              c.bullet();
                              _composerFocus.requestFocus();
                            },
                      icon: const Icon(Icons.format_list_bulleted)),
                ])));
  }

  Future<void> _addComment() async {
    final text = _commentController.text;
    if (text.trim().isEmpty && !_hasFiles) return;
    final service = widget.service;
    final session = service.connection;
    if (_pending.isNotEmpty && !service.isMock) {
      final yes = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                title: Text('Post to ${widget.issueKey}?'),
                content: const Text(
                    'Files upload to the ticket before the comment is sent. People with access may see them even if the comment fails.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Upload and post')),
                ],
              ));
      if (!mounted || yes != true || session != service.connection) return;
    }
    if (service.uncertainPosts.contains(widget.issueKey)) {
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                title: const Text('Send again?'),
                content: const Text(
                    'Jira may already have this comment. Check the latest comments before sending it again.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Send again')),
                ],
              ));
      if (!mounted || confirmed != true) return;
    }
    setState(() => _busy = true);
    try {
      while (_pending.isNotEmpty) {
        final file = _pending.first;
        final added =
            await service.uploadAttachment(_issue, file.name, file.bytes);
        if (session != service.connection) return;
        _pending.removeAt(0);
        _uploaded.add(added);
        _filePage = 0;
        _commentController.fileOffsets['uploaded:${added.id}'] =
            _commentController.fileOffsets.remove('pending:${file.name}') ??
                text.length;
        if (!mounted) return;
        setState(() => _issue =
            _issue.copyWith(attachments: [..._issue.attachments, added]));
      }
      await service.saveDraft(widget.issueKey, text,
          uncertain: true, formats: _commentController.formats);
      if (!mounted || session != service.connection) return;
      late final Issue updated;
      try {
        updated = await widget.service.addComment(
          _issue,
          text,
          mentions: Map.of(_commentController.mentions),
          formats: _commentController.formats,
          files: List.of(_uploaded),
          fileOffsets: Map.of(_commentController.fileOffsets),
        );
      } on JiraApiException catch (e) {
        if (session == service.connection &&
            const [400, 401, 403, 404, 413, 422].contains(e.statusCode) &&
            (service.drafts[widget.issueKey] ?? '') == text) {
          await service.saveDraft(widget.issueKey, text, uncertain: false);
        }
        rethrow;
      }
      if (session == service.connection) _uploaded.clear();
      if (session == service.connection &&
          (service.drafts[widget.issueKey] ?? '') == text) {
        await service.saveDraft(widget.issueKey, '');
      }
      if (mounted) {
        setState(() {
          _issue = updated;
        });
        if (_expandedComposer) _switchComposer(false);
        _commentController.clear();
        FocusScope.of(context).unfocus();
      }
    } on JiraApiException catch (e) {
      if (mounted) _say(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleSubtask(Subtask subtask) async {
    if (!_togglingSubtasks.add(subtask.key)) return;
    setState(() {});
    try {
      final updated = await widget.service.toggleSubtask(_issue, subtask);
      if (mounted) setState(() => _issue = updated);
    } on JiraApiException catch (e) {
      if (mounted) _say(e.message);
    } finally {
      _togglingSubtasks.remove(subtask.key);
      if (mounted) setState(() {});
    }
  }

  /// Reads the linked ticket first, so it opens with its own details.
  Future<void> _openLink(String key) async {
    if (_openingLink || _saved != null) return;
    setState(() => _openingLink = true);
    try {
      final issue = await widget.service.fetchIssue(key);
      if (!mounted) return;
      await Navigator.of(context).push(
        OpenFromRoute<void>(
          origin: OpenOrigin.takeRectOrTouch(),
          builder: (_) => TicketDetailScreen(
            service: widget.service,
            issueKey: key,
            initialIssue: issue,
            onSignIn: widget.onSignIn,
          ),
        ),
      );
    } on JiraApiException catch (e) {
      if (mounted) _say(e.message);
    } finally {
      if (mounted) setState(() => _openingLink = false);
    }
  }

  RichBody _body(String text, {double height = 1.5}) => RichBody(
        text,
        onIssue: _saved == null ? _openLink : null,
        service: widget.service,
        attachments: _issue.attachments,
        height: height,
      );

  Future<void> _jumpToComment() async {
    if (!_shows('Comments')) {
      setState(() => _revealComments = true);
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    final composer = _composer.currentContext;
    if (composer == null || !composer.mounted) return;
    await Scrollable.ensureVisible(
      composer,
      alignment: 0.05,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
    // Focus afterwards: focusing first cuts the scroll short, leaving
    // "Post comment" under the keyboard.
    if (mounted) _composerFocus.requestFocus();
  }

  Future<void> _ticketLink(String action) async {
    if (action == 'pin') {
      try {
        await widget.service.togglePin(widget.issueKey);
        if (mounted) setState(() {});
      } on JiraApiException catch (e) {
        if (mounted) _say(e.message);
      } on PlatformException {
        if (mounted) _say('Could not save pinned tickets.');
      }
      return;
    }
    final url =
        '${widget.service.connection!.baseUrl}/browse/${widget.issueKey}';
    if (action == 'copy') {
      await Clipboard.setData(ClipboardData(text: url));
      if (mounted) _say('Ticket link copied.');
      return;
    }
    final ok =
        action == 'share' ? await shareTicketLink(url) : await openWebPage(url);
    if (!ok && mounted) _say('Could not open the ticket link.');
  }

  Future<void> _copyKey() async {
    await Clipboard.setData(ClipboardData(text: widget.issueKey));
    if (mounted) _say('Copied ${widget.issueKey}');
  }

  /// Back to the tabs, then to the sign-in form that replaces them.
  void _signIn() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    widget.onSignIn?.call();
  }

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
                  onTap: _saved != null || _assigning ? null : _chooseAssignee,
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
        // Always shown, so a ticket without a due date can be given one.
        if (_issue.dueDate == null) {
          return [
            // The same kind of action as Add label below it.
            _InlineSection(
              title: 'Due date',
              trailing: TextButton.icon(
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Set due date'),
                onPressed:
                    _saved != null || _changingDue ? null : _chooseDueDate,
              ),
            ),
          ];
        }
        return [
          _Section(
            title: 'Due date',
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    button: true,
                    hint: 'Change due date',
                    child: InkWell(
                      onTap: _saved != null || _changingDue
                          ? null
                          : _chooseDueDate,
                      borderRadius: BorderRadius.circular(8),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                DateFormat('EEEE, d MMMM yyyy')
                                    .format(_issue.dueDate!),
                              ),
                            ),
                            Icon(
                              Icons.edit_outlined,
                              size: 20,
                              color: scheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Clear due date',
                  icon: const Icon(Icons.close),
                  onPressed: _saved != null || _changingDue
                      ? null
                      : () => _setDue(null),
                ),
              ],
            ),
          ),
        ];
      case 'Labels':
        final addLabel = TextButton.icon(
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add label'),
          onPressed: _saved != null || _changingLabel ? null : _addLabel,
        );
        // Always shown, so a ticket without labels can be given one.
        if (_issue.labels.isEmpty) {
          return [
            _InlineSection(title: 'Labels', trailing: addLabel),
          ];
        }
        return [
          _Section(
            title: 'Labels',
            child: Wrap(
              spacing: 8,
              children: [
                for (final label in _issue.labels)
                  InputChip(
                    label: Text(label),
                    deleteButtonTooltipMessage: 'Remove label $label',
                    onDeleted: _saved != null || _changingLabel
                        ? null
                        : () => _removeLabel(label),
                  ),
                addLabel,
              ],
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
                  return CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: title,
                    subtitle: Text(subtask.key),
                    value: subtask.done,
                    onChanged: _saved != null ||
                            _togglingSubtasks.contains(subtask.key)
                        ? null
                        : (_) => _toggleSubtask(subtask),
                  );
                }).toList(),
              ),
            ),
        ];
      case 'Linked issues':
        return [
          if (_issue.links.isNotEmpty)
            _Section(
              title: 'Linked issues (${_issue.links.length})',
              child: Column(
                children: [
                  for (final link in _issue.links)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      // A finished ticket reads quieter, but stays legible.
                      title: Text(
                        link.summary,
                        style: link.isDone
                            ? TextStyle(color: scheme.onSurfaceVariant)
                            : null,
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('${link.relation} · ${link.key}'),
                            if (link.status.isNotEmpty)
                              StatusBadge(
                                status: link.status,
                                category: link.statusCategory,
                              ),
                          ],
                        ),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _saved != null || _openingLink
                          ? null
                          : () => _openLink(link.key),
                    ),
                ],
              ),
            ),
        ];
      case 'Attachments':
        final count = _issue.attachments.length;
        final page = _filePage.clamp(0, count == 0 ? 0 : (count - 1) ~/ 4);
        return [
          _Section(
            title: 'Attachments',
            child: Column(
              children: [
                Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: _saved != null || _uploading ? null : _attach,
                      icon: const Icon(Icons.attach_file),
                      label: const Text('Attach file'),
                    )),
                if (_uploading) const LinearProgressIndicator(),
                for (final a
                    in _issue.attachments.reversed.skip(page * 4).take(4))
                  Row(key: ValueKey(a.id), children: [
                    Expanded(
                        child: AttachmentTile(
                            service: widget.service, attachment: a)),
                    if (widget.service.mine(a.authorId)) _actions(file: a),
                  ]),
                if (count > 4)
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    IconButton(
                        tooltip: 'Previous attachments',
                        onPressed: page == 0
                            ? null
                            : () => setState(() => _filePage = page - 1),
                        icon: const Icon(Icons.chevron_left)),
                    Flexible(
                        child: Text(
                            '${page * 4 + 1}–${(page * 4 + 4).clamp(1, count)} of $count')),
                    IconButton(
                        tooltip: 'Next attachments',
                        onPressed: (page + 1) * 4 >= count
                            ? null
                            : () => setState(() => _filePage = page + 1),
                        icon: const Icon(Icons.chevron_right)),
                  ]),
              ],
            ),
          ),
        ];
      case 'Comments':
        // One grouped list: the composer, then a block per comment. Where a
        // comment ends is shape and spacing, not a line, and the blocks
        // fold when long.
        final blocks = _issue.comments.length + 1;
        final newestFirst = _issue.comments.reversed.toList();
        final long = {
          for (final comment in newestFirst)
            if (_folds(comment)) _commentKey(comment),
        };
        final allOpen = _openComments.containsAll(long);
        return [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _CommentSegment(
                  shape: groupShape(0, blocks),
                  color: scheme.surfaceContainer,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        key: _composer,
                        children: [
                          Expanded(
                            child: Text(
                              'Comments (${_issue.commentCount})',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(color: scheme.primary),
                            ),
                          ),
                          // Only worth a button when there is more than one
                          // long comment; one has its own Show more.
                          if (long.length > 1)
                            TextButton(
                              onPressed: () => setState(() {
                                if (allOpen) {
                                  _openComments.removeAll(long);
                                } else {
                                  _openComments.addAll(long);
                                }
                              }),
                              child:
                                  Text(allOpen ? 'Collapse all' : 'Expand all'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_issue.incompleteComments)
                        Text(
                            'Showing ${_issue.comments.length} of ${_issue.commentCount} comments. Pull down to retry.'),
                      if (_expandedComposer)
                        _inlineComposer()
                      else
                        ..._draftFields(),
                      if (newestFirst.isEmpty &&
                          !_issue.incompleteComments) ...[
                        const SizedBox(height: 16),
                        const Text('No comments yet.'),
                      ],
                    ],
                  ),
                ),
                for (var i = 0; i < newestFirst.length; i++) ...[
                  const SizedBox(height: groupGap),
                  _CommentBlock(
                    // Keeps a folded or unfolded block as it was when a new
                    // comment is added above it.
                    key: ValueKey(_commentKey(newestFirst[i])),
                    comment: newestFirst[i],
                    actions: _saved == null &&
                            widget.service.mine(newestFirst[i].author.accountId)
                        ? _actions(comment: newestFirst[i])
                        : null,
                    shape: groupShape(i + 1, blocks),
                    body: (text, height) => _body(text, height: height),
                    open: _openComments.contains(_commentKey(newestFirst[i])),
                    onToggle: () => setState(() {
                      final key = _commentKey(newestFirst[i]);
                      if (!_openComments.remove(key)) _openComments.add(key);
                    }),
                  ),
                ],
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

  /// Sections this ticket shows, when it is long enough to be worth trimming
  /// and the person has not yet arranged anything.
  int get _tipSections {
    if (!_showTip || _hidden.isNotEmpty || _order.isNotEmpty) return 0;
    final count = [
      for (final id in _fieldIds)
        if (_section(context, id).isNotEmpty) id,
    ].length;
    return count >= 6 ? count : 0;
  }

  Future<void> _closeTip({bool choose = false}) async {
    setState(() => _showTip = false);
    await FieldPrefs.markTipSeen();
    if (choose && mounted) _chooseFields();
  }

  /// A one-time offer to choose fields, since the list can be long and the
  /// button for it is easy to miss.
  Widget _tipCard(BuildContext context, int sections) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Show only what you need',
              style: theme.textTheme.titleMedium
                  ?.copyWith(color: scheme.onSecondaryContainer),
            ),
            const SizedBox(height: 8),
            Text(
              'This ticket has $sections sections. Pick the ones you want and '
              'put them in your order. It applies to every ticket, and the '
              'sliders icon in the top bar changes it any time.',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSecondaryContainer),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: scheme.onSecondaryContainer,
                    ),
                    onPressed: _closeTip,
                    child: const Text('Not now'),
                  ),
                  FilledButton(
                    onPressed: () => _closeTip(choose: true),
                    child: const Text('Choose fields'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Says what this ticket has that is switched off, so it never just
  /// looks missing.
  Widget _hiddenNote(BuildContext context) {
    final names = [
      for (final id in FieldPrefs.arrange(_fieldIds, _order))
        if (!_shows(id) && _section(context, id).isNotEmpty)
          FieldPrefs.label(id),
    ];
    if (names.isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: _chooseFields,
        icon: const Icon(Icons.visibility_off_outlined),
        label: Text(
          names.length <= 2
              ? 'Hidden: ${names.join(', ')}'
              : '${names.length} fields hidden',
        ),
      ),
    );
  }

  /// The priority chip is also how it is changed, with a menu like the
  /// status one. Plain text where Jira does not let it be changed.
  Widget _priorityControl(BuildContext context) {
    // One row per destination, and not the priority it already has.
    final options = [
      for (final option in _priorityChoices)
        if (option.name != _issue.priority) option,
    ];
    if (_saved != null || options.isEmpty) {
      return PriorityChip(priority: _issue.priority);
    }
    return MenuAnchor(
      alignmentOffset: const Offset(0, 4),
      menuChildren: [
        for (final option in options)
          MenuItemButton(
            leadingIcon: Icon(
              priorityMark(context, option.name).$1,
              color: priorityMark(context, option.name).$2,
            ),
            onPressed: () => _changePriority(option),
            child: Text(option.name),
          ),
      ],
      builder: (context, menu, _) => PriorityChip(
        priority: _issue.priority,
        // Never null here, or the chip would turn to text while saving.
        onTap: () {
          if (_changingPriority) return;
          menu.isOpen ? menu.close() : menu.open();
        },
      ),
    );
  }

  /// The status badge is also how it is changed.
  Widget _statusControl(BuildContext context) {
    // One row per destination, and not the status it is already in.
    final moves = {
      for (final t in _transitions)
        if (t.name != _issue.status) t.name: t,
      for (final t in _transitions)
        if (t.name != _issue.status && t.needs.isEmpty) t.name: t,
    }.values;
    if (_saved != null || moves.isEmpty) {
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
        for (final move in moves)
          MenuItemButton(
            leadingIcon: Icon(
              move.closes ? Icons.check_circle_outline : Icons.arrow_forward,
            ),
            onPressed: () => _choose(move),
            child: Text(move.name),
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
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkComposer());
    return PopScope(
        canPop: !_expandedComposer,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _expandedComposer) _switchComposer(false);
          if (didPop) ScaffoldMessenger.of(context).hideCurrentSnackBar();
        },
        child: Stack(fit: StackFit.expand, children: [
          ExcludeSemantics(
              excluding: _expandedComposer,
              child: IgnorePointer(
                  ignoring: _expandedComposer,
                  child: Scaffold(
                    appBar: AppBar(
                      // Shrinks a long key to fit instead of cutting it off.
                      title: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(widget.issueKey),
                      ),
                      actions: [
                        IconButton(
                          icon: const Icon(Icons.copy_outlined),
                          tooltip: 'Copy ticket key',
                          onPressed: _copyKey,
                        ),
                        IconButton(
                          icon: const Icon(Icons.tune),
                          tooltip: 'Customise fields',
                          onPressed: _loading ? null : _chooseFields,
                        ),
                        MenuAnchor(
                          alignmentOffset: const Offset(-12, 4),
                          menuChildren: [
                            MenuItemButton(
                              leadingIcon: Icon(
                                  widget.service.pinned(widget.issueKey)
                                      ? Icons.push_pin
                                      : Icons.push_pin_outlined),
                              onPressed: () => _ticketLink('pin'),
                              child: Text(widget.service.pinned(widget.issueKey)
                                  ? 'Unpin from inbox'
                                  : 'Pin to inbox'),
                            ),
                            if (!widget.service.isMock) ...[
                              MenuItemButton(
                                leadingIcon: const Icon(Icons.link),
                                onPressed: () => _ticketLink('copy'),
                                child: const Text('Copy link'),
                              ),
                              MenuItemButton(
                                leadingIcon: const Icon(Icons.share_outlined),
                                onPressed: () => _ticketLink('share'),
                                child: const Text('Share ticket'),
                              ),
                              MenuItemButton(
                                leadingIcon: const Icon(Icons.open_in_new),
                                onPressed: () => _ticketLink('open'),
                                child: const Text('Open in Jira'),
                              ),
                            ],
                          ],
                          builder: (context, menu, _) => IconButton(
                            tooltip: 'Ticket menu',
                            icon: const Icon(Icons.more_vert),
                            onPressed: () =>
                                menu.isOpen ? menu.close() : menu.open(),
                          ),
                        ),
                      ],
                    ),
                    floatingActionButton: !_composerVisible &&
                            !_expandedComposer &&
                            !_loading &&
                            _error == null &&
                            // Out of the way while typing.
                            MediaQuery.viewInsetsOf(context).bottom == 0
                        ? FloatingActionButton.extended(
                            heroTag: null,
                            onPressed: _jumpToComment,
                            tooltip: 'Add a comment',
                            // Shrinks to its icon while reading on, so it stops
                            // covering the text. Always the extended kind, with the
                            // label sliding away, since swapping kinds is a jump.
                            extendedPadding:
                                const EdgeInsets.symmetric(horizontal: 16),
                            extendedIconLabelSpacing: 0,
                            icon: const Icon(Icons.add_comment_outlined),
                            label: AnimatedSize(
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : spatialSpring.duration,
                              curve: spatialSpring,
                              alignment: Alignment.centerLeft,
                              child: ValueListenableBuilder<bool>(
                                valueListenable: _fabExtended,
                                builder: (context, extended, _) => extended
                                    ? const Padding(
                                        padding:
                                            EdgeInsets.only(left: 8, right: 4),
                                        child: Text('Comment',
                                            maxLines: 1, softWrap: false),
                                      )
                                    : const SizedBox(width: 0),
                              ),
                            ),
                          )
                        : null,
                    body: Column(
                      // The strip spans the screen however few people are in it.
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                            key: _viewport,
                            child: NotificationListener<ScrollNotification>(
                                onNotification: (notification) {
                                  if (notification.depth == 0) {
                                    WidgetsBinding.instance
                                        .addPostFrameCallback(
                                            (_) => _checkComposer());
                                  }
                                  return false;
                                },
                                child: _content(context, scheme))),
                        if (!_expandedComposer &&
                            !_loading &&
                            _error == null &&
                            _shows('Comments'))
                          _mentions(),
                      ],
                    ),
                  ))),
          if (_expandedComposer)
            PageReveal(
                animation: _reveal,
                origin: _origin,
                radius: 20,
                tint: scheme.surfaceContainerHigh,
                scrim: scheme.scrim,
                child: Scaffold(
                  appBar: AppBar(
                    leading: IconButton(
                        tooltip: 'Return to ticket',
                        icon: const SizedBox.square(dimension: 24),
                        onPressed: () => _switchComposer(false)),
                    title: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Add comment',
                                  style:
                                      Theme.of(context).textTheme.titleLarge),
                              Text(widget.issueKey,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium
                                      ?.copyWith(color: scheme.primary))
                            ])),
                    actions: [
                      Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _postButton())
                    ],
                  ),
                  body: Column(children: [
                    Expanded(child: _fullComposer(scheme)),
                    _mentions()
                  ]),
                )),
          if (_expandedComposer)
            IgnorePointer(
                child: AnimatedBuilder(
                    animation: _reveal,
                    builder: (context, _) {
                      final t = Motion.pageCurve.transform(_reveal.value);
                      final from =
                          Offset(_origin.right - 25.5, _origin.top + 25.5);
                      final to = Offset(
                          kToolbarHeight / 2,
                          MediaQuery.paddingOf(context).top +
                              kToolbarHeight / 2);
                      final centre = Offset.lerp(from, to, t)!;
                      return Stack(children: [
                        Positioned(
                            left: centre.dx - 12,
                            top: centre.dy - 12,
                            child: Transform.scale(
                                scale: (2 * t - 1).abs(),
                                child: Icon(
                                    t < 0.5
                                        ? Icons.open_in_full
                                        : Icons.close_fullscreen,
                                    size: 24,
                                    color: scheme.onSurface)))
                      ]);
                    })),
        ]));
  }

  Widget _mentions() => MentionBar(
      controller: _commentController,
      focusNode: _composerFocus,
      search: (query) => widget.service.searchPeople(_issue, query));

  /// What the list already knows about the ticket, so it can show while the
  /// rest loads.
  List<Widget> _header(BuildContext context, ColorScheme scheme) => [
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
            _priorityControl(context),
            // Left out when empty, to avoid a double gap.
            if (_issue.dueDate != null) DueChip(issue: _issue),
            // Not in the app bar: it squeezed the key.
            if (_issue.isSample) const Chip(label: Text('SAMPLE')),
          ],
        ),
        const SizedBox(height: 10),
        // Facts about the ticket, apart from the chips above, which
        // are its state. One flowing line, so it wraps by itself.
        Text(
          '${_issue.issueType} · '
          'Created ${_dateTime(_issue.created)} · '
          'Updated ${_dateTime(_issue.updated)}',
          style: TextStyle(
            fontSize: 12,
            height: 1.5,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
      ];

  Widget _content(BuildContext context, ColorScheme scheme) {
    if (_loading) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ..._header(context, scheme),
            const SizedBox(height: 24),
            const Center(child: _Spin(child: LoadingIndicator.contained())),
          ],
        ),
      );
    }
    if (_error != null) {
      return ErrorView(error: _error!, onRetry: _load, onSignIn: _signIn);
    }
    return NotificationListener<UserScrollNotification>(
      onNotification: (scroll) {
        // Reading on shrinks it; scrolling back, or being at the top,
        // restores it.
        final bool? extend = switch (scroll.direction) {
          ScrollDirection.reverse => false,
          ScrollDirection.forward => true,
          ScrollDirection.idle =>
            scroll.metrics.extentBefore == 0 ? true : null,
        };
        if (extend != null) _fabExtended.value = extend;
        return false;
      },
      child: PullToRefresh(
        refreshing: _updating,
        onRefresh: () => _load(refresh: true),
        // Not a lazy list: Comment scrolls to the composer.
        child: SingleChildScrollView(
          key: PageStorageKey(widget.issueKey),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: SelectionArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_saved != null)
                  Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          const Icon(Icons.offline_pin_outlined),
                          Text(
                              'Saved copy · ${DateFormat.yMMMd().add_jm().format(_saved!.toLocal())}'),
                          TextButton(
                              onPressed:
                                  _updating ? null : () => _load(refresh: true),
                              child: Text(
                                  _updating ? 'Checking Jira…' : 'Refresh')),
                        ],
                      )),
                for (final part in _header(context, scheme))
                  IgnorePointer(ignoring: _saved != null, child: part),
                if (_moving)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: LinearProgressIndicator(
                      semanticsLabel: 'Changing status',
                    ),
                  ),
                if (!_loading && _error == null && _tipSections > 0)
                  _tipCard(context, _tipSections),
                for (final id in FieldPrefs.arrange(_fieldIds, _order))
                  if (_shows(id))
                    for (final part in _section(context, id))
                      IgnorePointer(
                          ignoring: _saved != null && id != 'Comments',
                          child: part),
                _hiddenNote(context),
                // Room for the Comment button.
                const SizedBox(height: 80),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A one-line section for a field with no value yet: the title, and what
/// can be done about it. Keeps an empty field from taking a whole card.
class _InlineSection extends StatelessWidget {
  const _InlineSection({required this.title, required this.trailing});

  final String title;

  /// The one action, a text button with a plus, so every empty field offers
  /// it the same way.
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final line = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            Text(
              title,
              style: theme.textTheme.titleSmall
                  ?.copyWith(color: theme.colorScheme.primary),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Align(alignment: Alignment.centerRight, child: trailing),
            ),
          ],
        ),
      ),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: theme.colorScheme.surfaceContainer,
      child: line,
    );
  }
}

/// How long ago a comment was made, for its header. Tapping the header shows
/// the exact time, so nothing is lost by saying "3 days ago".
String commentAge(DateTime created, DateTime now) {
  final gap = now.difference(created);
  if (gap.inMinutes < 1) return 'just now';
  if (gap.inMinutes < 60) return '${gap.inMinutes} min ago';
  if (gap.inHours < 24) {
    return gap.inHours == 1 ? '1 hour ago' : '${gap.inHours} hours ago';
  }
  if (gap.inDays < 7) {
    return gap.inDays == 1 ? '1 day ago' : '${gap.inDays} days ago';
  }
  return DateFormat(created.year == now.year ? 'd MMM' : 'd MMM yyyy')
      .format(created);
}

/// A rough count of the lines [text] takes on a phone, to decide whether a
/// comment is long enough to fold.
int _lineEstimate(String text) => [
      for (final line in text.split('\n'))
        (line.length / 40).ceil().clamp(1, 999),
    ].fold(0, (a, b) => a + b);

/// Lines a comment shows before it folds. App accounts are mostly
/// notifications, so theirs fold sooner.
int _foldLimit(IssueComment comment) => comment.author.isApp ? 3 : 6;

bool _folds(IssueComment comment) =>
    _lineEstimate(comment.body) > _foldLimit(comment) + 1;

/// Identifies a comment while the screen is open, so a block keeps its
/// folded state when another is added above it.
String _commentKey(IssueComment comment) => '${comment.id}|${comment.created}';

/// One block of the comments list: a tonal surface with a grouped-list
/// shape.
class _CommentSegment extends StatelessWidget {
  const _CommentSegment({
    required this.shape,
    required this.color,
    required this.child,
  });

  final BorderRadius shape;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      shape: RoundedRectangleBorder(borderRadius: shape),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: child,
      ),
    );
  }
}

/// One comment. Its header (who, and how long ago) runs the full width, so
/// the text under it does too. Long comments fold, and those from app
/// accounts, which are mostly notifications, are quieter and fold sooner.
class _CommentBlock extends StatefulWidget {
  const _CommentBlock({
    super.key,
    required this.comment,
    required this.shape,
    required this.body,
    required this.open,
    required this.onToggle,
    this.actions,
  });

  final Widget? actions;
  final IssueComment comment;
  final BorderRadius shape;
  final Widget Function(String text, double height) body;

  /// Whether a long comment is showing in full. Kept by the screen, so one
  /// button can open every comment.
  final bool open;
  final VoidCallback onToggle;

  @override
  State<_CommentBlock> createState() => _CommentBlockState();
}

class _CommentBlockState extends State<_CommentBlock> {
  static const _lineHeight = 1.45;

  bool _exact = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final comment = widget.comment;
    final app = comment.author.isApp;
    final fontSize = theme.textTheme.bodyMedium?.fontSize ?? 14;
    final foldHeight = _foldLimit(comment) *
        MediaQuery.textScalerOf(context).scale(fontSize) *
        _lineHeight;
    final long = _folds(comment);
    final open = widget.open;
    final created = comment.created.toLocal();
    final time = _exact
        ? DateFormat('d MMM yyyy, HH:mm').format(created)
        : commentAge(created, DateTime.now());
    final body = widget.body(comment.body, _lineHeight);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return _CommentSegment(
      shape: widget.shape,
      color: app ? scheme.surfaceContainerLow : scheme.surfaceContainer,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: true,
            hint: _exact ? 'Show how long ago' : 'Show exact time',
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _exact = !_exact),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    AssigneeAvatar(
                      user: comment.author,
                      radius: app ? 12 : 14,
                    ),
                    const SizedBox(width: 10),
                    // One text, so with large type it wraps instead of
                    // running off the edge.
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: comment.author.displayName,
                              style: TextStyle(
                                fontWeight:
                                    app ? FontWeight.w600 : FontWeight.w700,
                                color: app ? scheme.onSurfaceVariant : null,
                              ),
                            ),
                            TextSpan(
                              text: ' · $time',
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (widget.actions != null) widget.actions!,
                  ],
                ),
              ),
            ),
          ),
          if (!long)
            body
          else ...[
            AnimatedSize(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 320),
              // A little overshoot, then settle.
              curve: const Cubic(0.34, 1.25, 0.64, 1),
              alignment: Alignment.topCenter,
              child: open
                  ? SizedBox(width: double.infinity, child: body)
                  : _Folded(height: foldHeight, child: body),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: widget.onToggle,
                // No side padding, so the word lines up with the text above
                // it. The height stays 48 dp to tap.
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(48, 48),
                  alignment: Alignment.centerLeft,
                ),
                child: Text(open ? 'Show less' : 'Show more'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// [child] cut off at [height], fading out at the cut.
class _Folded extends StatelessWidget {
  const _Folded({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [Colors.white, Colors.white, Colors.transparent],
        stops: [0, (1 - 28 / rect.height).clamp(0.0, 1.0), 1],
      ).createShader(rect),
      child: ClipRect(
        child: SizedBox(
          width: double.infinity,
          height: height,
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minHeight: 0,
            maxHeight: double.infinity,
            child: child,
          ),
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

/// Asks for one label, suggesting ones already used in Jira. Jira labels
/// cannot contain spaces, so a typed space becomes a hyphen.
class _LabelSheet extends StatefulWidget {
  const _LabelSheet({required this.existing, required this.suggest});

  final List<String> existing;
  final Future<List<String>> Function(String typed) suggest;

  @override
  State<_LabelSheet> createState() => _LabelSheetState();
}

class _LabelSheetState extends State<_LabelSheet> {
  final _controller = TextEditingController();
  Timer? _wait;
  List<String> _suggestions = [];
  bool _searching = false;

  /// Only the latest search may show its answer.
  int _round = 0;

  String get _label => _controller.text.trim();
  bool get _duplicate => widget.existing.contains(_label);
  bool get _canAdd => _label.isNotEmpty && !_duplicate;

  @override
  void dispose() {
    _wait?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _typed(String text) {
    _wait?.cancel();
    final round = ++_round;
    final query = text.trim();
    if (query.isEmpty) {
      setState(() {
        _suggestions = [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _wait = Timer(const Duration(milliseconds: 250), () async {
      final found = await widget.suggest(query);
      if (!mounted || round != _round) return;
      setState(() {
        _suggestions = [
          for (final label in found)
            if (!widget.existing.contains(label)) label,
        ];
        _searching = false;
      });
    });
  }

  void _add() {
    if (_canAdd) Navigator.of(context).pop(_label);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final typed = _label.isNotEmpty;

    return Padding(
      // Keeps the button above the keyboard.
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
                child: Text('Add label', style: theme.textTheme.titleLarge),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _controller,
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  TextInputFormatter.withFunction(
                    (before, after) => after.copyWith(
                      text: after.text.replaceAll(RegExp(r'\s'), '-'),
                    ),
                  ),
                ],
                onChanged: _typed,
                onSubmitted: (_) => _add(),
                decoration: InputDecoration(
                  labelText: 'Label',
                  helperText: 'No spaces. A space becomes a hyphen.',
                  errorText: _duplicate ? 'Already on this ticket.' : null,
                  prefixIcon: const Icon(Icons.sell_outlined),
                ),
              ),
            ),
            if (_searching)
              const LinearProgressIndicator(minHeight: 2)
            else
              const SizedBox(height: 2),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(top: 8, bottom: 8),
                children: [
                  if (_suggestions.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
                      child: Text('Already used in Jira', style: quiet),
                    ),
                    for (final label in _suggestions)
                      ListTile(
                        minVerticalPadding: 12,
                        leading: const Icon(Icons.sell_outlined),
                        title: Text(label),
                        onTap: () => Navigator.of(context).pop(label),
                      ),
                  ] else if (!typed)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                      child: Text(
                        'Start typing to see labels already used in Jira.',
                        style: quiet,
                      ),
                    )
                  else if (!_searching && !_duplicate)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                      child: Text(
                        'No label like this yet. Adding it creates it.',
                        style: quiet,
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _canAdd ? _add : null,
                  child: Text(
                    typed ? 'Add “$_label”' : 'Add label',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.label, required this.user, this.onTap});

  final String label;
  final JiraUser user;

  /// Set where the person can be changed.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final row = Row(
      children: [
        SizedBox(
          width: MediaQuery.textScalerOf(context).scale(80),
          child: Text(
            label,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ),
        AssigneeAvatar(user: user, radius: 14),
        const SizedBox(width: 8),
        Expanded(child: Text(user.displayName)),
        if (onTap != null)
          Icon(Icons.edit_outlined, size: 20, color: scheme.onSurfaceVariant),
      ],
    );
    if (onTap == null) return row;
    return Semantics(
      button: true,
      hint: 'Change $label',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Align(alignment: Alignment.centerLeft, child: row),
        ),
      ),
    );
  }
}

/// Turns [child] once every [_TicketDetailScreenState._loaderTurn], so a
/// short load still shows it spinning.
class _Spin extends StatefulWidget {
  const _Spin({required this.child});

  final Widget child;

  @override
  State<_Spin> createState() => _SpinState();
}

class _SpinState extends State<_Spin> with SingleTickerProviderStateMixin {
  late final _turns = AnimationController(
    vsync: this,
    duration: _TicketDetailScreenState._loaderTurn,
  )..repeat();

  @override
  void dispose() {
    _turns.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MediaQuery.disableAnimationsOf(context)
      ? widget.child
      : RotationTransition(turns: _turns, child: widget.child);
}

List<Widget> _formatActions(BuildContext context, MentionController c,
        FocusNode focus, bool busy) =>
    [
      for (final item in const [
        (1, 'Bold', Icons.format_bold),
        (2, 'Italic', Icons.format_italic),
        (4, 'Underline', Icons.format_underline),
        (8, 'Inline code', Icons.code)
      ])
        IconButton.filledTonal(
            style: !c.active(item.$1)
                ? IconButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    foregroundColor:
                        Theme.of(context).colorScheme.onSurfaceVariant)
                : null,
            tooltip: item.$2,
            isSelected: c.active(item.$1),
            onPressed: busy
                ? null
                : () {
                    focus.requestFocus();
                    c.toggle(item.$1);
                  },
            icon: Icon(item.$3)),
    ];

class _CommentEditor extends StatefulWidget {
  const _CommentEditor(
      {required this.ticket, required this.document, required this.save});
  final String ticket;
  final Map<String, dynamic> document;
  final Future<Issue> Function() save;

  @override
  State<_CommentEditor> createState() => _CommentEditorState();
}

class _CommentEditorState extends State<_CommentEditor> {
  static const marks = {'strong': 1, 'em': 2, 'underline': 4, 'code': 8};
  final fields = <MentionController, FocusNode>{};
  final sections = <Widget>[];
  final write = <void Function()>[];
  final original = <MentionController, (String, String)>{};
  MentionController? active;
  bool saving = false;
  String? error;
  bool get changed =>
      fields.keys.any((c) => original[c] != (c.text, c.formats));

  @override
  void initState() {
    super.initState();
    collect(widget.document);
    if (fields.isEmpty) {
      final paragraph = <String, dynamic>{
        'type': 'paragraph',
        'content': <dynamic>[
          {'type': 'text', 'text': ''}
        ]
      };
      widget.document['content'].add(paragraph);
      collect(paragraph);
    }
  }

  // Combine adjacent Jira text runs into a single editable sentence. Keep
  // structural nodes and unfamiliar marks intact, including link targets.
  void collect(Map parent) {
    final children = parent['content'] as List? ?? [];
    final output = <List<Map> Function()>[];
    if (children.isNotEmpty) {
      write.add(
          () => parent['content'] = [for (final build in output) ...build()]);
    }
    for (int i = 0; i < children.length;) {
      final node = children[i++] as Map<String, dynamic>;
      final type = node['type'];
      if (type != 'text' && type != 'hardBreak') {
        output.add(() => [node]);
        if (node['content'] is List) {
          collect(node);
        } else {
          final attrs = node['attrs'] as Map? ?? {};
          final mention = type == 'mention';
          final label = attrs['text'] ??
              attrs['alt'] ??
              attrs['url'] ??
              attrs['shortName'] ??
              (mention
                  ? 'Mention'
                  : type == 'media'
                      ? 'Attachment'
                      : '$type');
          sections.add(Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Icon(mention ? Icons.person_outline : Icons.attach_file,
                    size: 18),
                const SizedBox(width: 8),
                Flexible(
                    child: Text('$label',
                        maxLines: 2, overflow: TextOverflow.ellipsis)),
              ])));
        }
        continue;
      }
      bool supported(Map n) =>
          n['type'] == 'hardBreak' ||
          parent['type'] != 'codeBlock' &&
              n['type'] == 'text' &&
              (n['marks'] as List? ?? [])
                  .every((m) => marks.containsKey(m['type']));
      final rich = supported(node);
      final runs = [node];
      while (rich && i < children.length && supported(children[i])) {
        runs.add(children[i++] as Map<String, dynamic>);
      }
      int mask(Map n) => (n['marks'] as List? ?? [])
          .fold<int>(0, (v, m) => v | (marks[m['type']] ?? 0));
      String content(Map n) =>
          n['type'] == 'hardBreak' ? '\n' : n['text'] as String;
      final c = MentionController(
          text: runs.map(content).join(),
          formats: runs
              .map((n) => String.fromCharCode(48 + mask(n)) * content(n).length)
              .join());
      final focus = FocusNode();
      original[c] = (c.text, c.formats);
      focus.addListener(() {
        if (focus.hasFocus) setState(() => active = rich ? c : null);
      });
      if (fields.isEmpty && rich) active = c;
      fields[c] = focus;
      sections.add(TextFormField(
        controller: c,
        focusNode: focus,
        autofocus: fields.length == 1,
        textCapitalization: TextCapitalization.sentences,
        minLines: 1,
        maxLines: null,
        decoration: InputDecoration(
            prefixIcon: rich
                ? null
                : Icon(parent['type'] == 'codeBlock'
                    ? Icons.code
                    : Icons.lock_outline),
            hintText: 'Write a comment',
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 12)),
      ));
      output.add(() {
        if (original[c] == (c.text, c.formats)) return runs;
        final result = <Map>[];
        for (int pos = 0; pos < c.text.length;) {
          final start = pos;
          final bits = c.styleAt(pos++);
          if (c.text[start] == '\n' && parent['type'] != 'codeBlock') {
            result.add({'type': 'hardBreak'});
            continue;
          }
          while (pos < c.text.length &&
              c.styleAt(pos) == bits &&
              c.text[pos] != '\n') {
            pos++;
          }
          final styles = [
            for (final entry in marks.entries)
              if (bits & entry.value != 0) {'type': entry.key}
          ];
          result.add(<String, dynamic>{
            ...node,
            'type': 'text',
            'text': c.text.substring(start, pos),
            if (rich) 'marks': styles
          }..removeWhere((key, value) =>
              key == 'marks' && value is List && value.isEmpty));
        }
        return result;
      });
    }
  }

  @override
  void dispose() {
    fields.forEach((c, f) {
      f.dispose();
      c.dispose();
    });
    super.dispose();
  }

  Future<void> close() async {
    if (saving) return;
    if (changed) {
      final discard = await showDialog<bool>(
          context: context,
          builder: (ctx) =>
              AlertDialog(title: const Text('Discard changes?'), actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Keep editing')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Discard')),
              ]));
      if (discard != true || !mounted) return;
    }
    Navigator.pop(context);
  }

  Future<void> submit() async {
    setState(() {
      saving = true;
      error = null;
    });
    for (final apply in write) {
      apply();
    }
    try {
      final result = await widget.save();
      if (mounted) Navigator.pop(context, result);
    } on JiraApiException catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colours = theme.colorScheme;
    return ListenableBuilder(
        listenable: Listenable.merge(fields.keys.toList()),
        builder: (context, _) {
          final c = active;
          final valid = fields.keys.any((item) => item.text.trim().isNotEmpty);
          return PopScope(
              canPop: !changed && !saving,
              onPopInvokedWithResult: (popped, _) {
                if (!popped) close();
              },
              child: Scaffold(
                  appBar: AppBar(
                      leading: IconButton(
                          tooltip: 'Close',
                          onPressed: saving ? null : close,
                          icon: const Icon(Icons.close)),
                      title: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Edit comment',
                                style: theme.textTheme.titleLarge),
                            Text(widget.ticket,
                                style: theme.textTheme.labelMedium
                                    ?.copyWith(color: colours.primary)),
                          ])),
                  body: SafeArea(
                      top: false,
                      child: Column(children: [
                        Expanded(
                            child: AbsorbPointer(
                                absorbing: saving,
                                child: SingleChildScrollView(
                                    padding: const EdgeInsets.fromLTRB(
                                        20, 16, 20, 32),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: sections)))),
                        if (error != null || !valid)
                          Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(
                                  error ??
                                      'Enter some text to save your comment.',
                                  style: TextStyle(color: colours.error))),
                        Padding(
                            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                            child: Material(
                                borderRadius: BorderRadius.circular(28),
                                color: colours.surfaceContainerHigh,
                                child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 8),
                                    child: Wrap(
                                        alignment: WrapAlignment.center,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          if (c != null)
                                            TextFieldTapRegion(
                                                child: Wrap(
                                                    children: _formatActions(
                                                        context,
                                                        c,
                                                        fields[c]!,
                                                        saving))),
                                          FilledButton(
                                              onPressed:
                                                  !saving && changed && valid
                                                      ? submit
                                                      : null,
                                              child: Text(saving
                                                  ? 'Saving…'
                                                  : 'Save changes')),
                                        ])))),
                      ]))));
        });
  }
}
