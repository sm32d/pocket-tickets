import 'package:material_ui/material_ui.dart';

import 'package:intl/intl.dart';
import '../models/issue.dart';
import '../models/inbox_event.dart';
import '../services/jira_api_service.dart';
import '../theme.dart';
import '../widgets/error_view.dart';
import '../widgets/issue_card.dart';
import '../widgets/open_from.dart';
import '../widgets/pull_to_refresh.dart';
import 'ticket_detail_screen.dart';

class InboxScreen extends StatefulWidget {
  const InboxScreen(
      {super.key,
      required this.service,
      required this.onSignIn,
      required this.visible,
      this.onUnread});
  final void Function(int count, bool more)? onUnread;
  final JiraApiService service;
  final VoidCallback onSignIn;
  final bool visible;
  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  static const views = {
    'Notifications': Icons.notifications_outlined,
    'Updated': Icons.update,
    'Due by': Icons.today_outlined,
    'Mentions': Icons.alternate_email,
    'Reported by me': Icons.flag_outlined,
    'Pinned': Icons.push_pin_outlined,
    'Recent': Icons.history,
  };
  String view = 'Notifications';
  List<InboxEvent> events = [];
  bool unreadOnly = false;
  Map<String, String> get prefs => widget.service.inboxPrefs;
  bool get feed => view == 'Notifications';
  bool get filtered => view == 'Updated' || view == 'Reported by me';
  bool read(InboxEvent e) => widget.service.readEvents.contains(e.id);
  bool enabled(String kind) =>
      (prefs['event:$kind'] ??
          (InboxEvent.defaults.contains(kind) ? 'yes' : 'no')) ==
      'yes';
  List<InboxEvent> get notifications {
    final since = DateTime.now().subtract(const Duration(days: 7));
    final byId = {
      for (final e in events)
        if (e.at.isAfter(since) &&
            enabled(e.kind) &&
            (enabled('My own activity') ||
                e.actor.accountId != widget.service.inboxAccount) &&
            (enabled('Automation') || !e.actor.isApp))
          e.id: e
    };
    return byId.values.toList()..sort((a, b) => b.at.compareTo(a.at));
  }

  void updateBadge() {
    if (feed) {
      widget.onUnread
          ?.call(notifications.where((e) => !read(e)).length, more != null);
    }
  }

  Future<void> save() async {
    updateBadge();
    await widget.service.saveInbox();
    if (mounted && widget.service.storageFailed) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save inbox preferences.')));
    }
  }

  void mark(Iterable<InboxEvent> items, bool seen) {
    setState(() {
      for (final e in items) {
        if (seen) {
          widget.service.readEvents.add(e.id);
        } else {
          widget.service.readEvents.remove(e.id);
        }
      }
    });
    save();
  }

  List<Issue> tickets = [];
  Future<IssuePage> Function()? more;
  bool loading = false;
  JiraApiException? error;
  int request = 0;
  final scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    if (widget.visible) load();
  }

  @override
  void didUpdateWidget(InboxScreen old) {
    super.didUpdateWidget(old);
    if (!old.visible && widget.visible) load();
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  Future<void> load({bool next = false, String? select}) async {
    final token = ++request;
    final wanted = next || select != null ? 0 : tickets.length;
    if (select != null && scroll.hasClients) scroll.jumpTo(0);
    setState(() {
      if (select != null) {
        view = select;
        tickets = [];
        events = [];
        more = null;
      }
      loading = true;
      error = null;
    });
    try {
      var page = next ? await more!() : await widget.service.inbox(view);
      final rows = [if (next) ...tickets, ...page];
      final activity = [if (next) ...events, ...page.events];
      while (view != 'Mentions' &&
          (rows.length < wanted ||
              (filtered &&
                  prefs.keys.any((k) =>
                      k.startsWith('$view:') &&
                      k != '$view:closed' &&
                      k != '$view:days'))) &&
          page.more != null &&
          mounted &&
          token == request) {
        page = await page.more!();
        rows.addAll(page);
        activity.addAll(page.events);
      }
      if (!mounted || token != request) return;
      setState(() {
        tickets = rows;
        events = activity;
        more = page.more;
      });
      updateBadge();
    } on JiraApiException catch (e) {
      if (mounted && token == request) setState(() => error = e);
    } finally {
      if (mounted && token == request) setState(() => loading = false);
    }
  }

  Future<void> open(Issue issue) async {
    final route = OpenFromRoute<void>(
        origin: OpenOrigin.takeRect(),
        radius: 24,
        builder: (_) => TicketDetailScreen(
            service: widget.service,
            issueKey: issue.key,
            initialIssue: issue,
            onSignIn: widget.onSignIn));
    await Navigator.of(context).push(route);
    await route.completed;
    if (mounted) load();
  }

  Future<void> choose() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
          child: ListView(shrinkWrap: true, children: [
        for (final item in views.entries)
          ListTile(
            leading: Icon(item.value),
            title: Text(item.key),
            selected: item.key == view,
            trailing: item.key == view ? const Icon(Icons.check) : null,
            onTap: () => Navigator.pop(context, item.key),
          ),
      ])),
    );
    if (mounted && selected != null && selected != view) load(select: selected);
  }

  Map<String, String> attributes(Issue i) => {
        'Project': i.projectKey,
        'Status': i.status,
        'Priority': i.priority,
        if (view == 'Reported by me') 'Assignee': i.assignee.displayName
      };
  bool matches(Issue i) {
    if (!filtered) return true;
    if (i.isDone &&
        (prefs['$view:closed'] ?? (view == 'Updated' ? 'yes' : 'no')) == 'no') {
      return false;
    }
    for (final a in attributes(i).entries) {
      final wanted = prefs['$view:${a.key}'];
      if (wanted != null && wanted != a.value) return false;
    }
    final days = int.tryParse(prefs['$view:days'] ?? '');
    if (days != null &&
        i.updated.isBefore(DateTime.now().subtract(Duration(days: days)))) {
      return false;
    }
    final type = prefs['$view:change'];
    return type == null ||
        events.any((e) =>
            e.issue.key == i.key &&
            e.kind == type &&
            (days == null ||
                e.at.isAfter(DateTime.now().subtract(Duration(days: days)))));
  }

  Future<void> configure() async {
    final draft = {...prefs};
    final due = view == 'Due by';
    final title = feed
        ? 'Notification preferences'
        : due
            ? 'Due by'
            : 'Filter $view';
    final accepted = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (ctx) => StatefulBuilder(builder: (ctx, change) {
              Widget toggle(String label, String key, bool initial) =>
                  SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(label),
                      value: (draft[key] ?? (initial ? 'yes' : 'no')) == 'yes',
                      onChanged: (v) =>
                          change(() => draft[key] = v ? 'yes' : 'no'));
              Widget select(String label, String key, Iterable<String> values,
                  {String Function(String)? display}) {
                final choices = {...values, if (draft[key] != null) draft[key]!}
                  ..remove('');
                return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: DropdownButtonFormField<String>(
                        key: ValueKey((key, draft[key])),
                        initialValue: draft[key] ?? '',
                        isExpanded: true,
                        decoration: InputDecoration(labelText: label),
                        items: [
                          const DropdownMenuItem(value: '', child: Text('Any')),
                          for (final v in choices)
                            DropdownMenuItem(
                                value: v,
                                child: Text(display?.call(v) ?? v,
                                    overflow: TextOverflow.ellipsis))
                        ],
                        onChanged: (v) => change(() {
                              if (v == null || v.isEmpty) {
                                draft.remove(key);
                              } else {
                                draft[key] = v;
                              }
                            })));
              }

              final deadline = draft['deadline'] ?? 'Today';
              return SafeArea(
                  child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(title,
                                style: Theme.of(ctx).textTheme.titleLarge),
                            const SizedBox(height: 14),
                            Flexible(
                                child: ListView(shrinkWrap: true, children: [
                              if (feed) ...[
                                const Text(
                                    'The last 7 days of activity on tickets you reported or are assigned to, plus direct mentions on any ticket. Read status stays on this phone.'),
                                for (final k in InboxEvent.kinds)
                                  toggle(k, 'event:$k',
                                      InboxEvent.defaults.contains(k)),
                                const Divider(),
                                toggle('Automation', 'event:Automation', false),
                                toggle('My own activity',
                                    'event:My own activity', false),
                              ] else if (due) ...[
                                for (final d in [
                                  'Overdue',
                                  'Today',
                                  'Tomorrow',
                                  'Next 3 days',
                                  'Next 7 days',
                                  'This week',
                                  'This month',
                                  'Custom date'
                                ])
                                  ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(d == 'Custom date' &&
                                              DateTime.tryParse(deadline) !=
                                                  null
                                          ? 'Custom date · $deadline'
                                          : d),
                                      trailing: deadline == d ||
                                              (d == 'Custom date' &&
                                                  DateTime.tryParse(deadline) !=
                                                      null)
                                          ? const Icon(Icons.check)
                                          : null,
                                      onTap: () async {
                                        if (d != 'Custom date') {
                                          change(() => draft['deadline'] = d);
                                          return;
                                        }
                                        final now =
                                            DateUtils.dateOnly(DateTime.now());
                                        final old = DateTime.tryParse(deadline);
                                        final date = await showDatePicker(
                                            context: ctx,
                                            initialDate: old != null &&
                                                    !old.isBefore(now)
                                                ? old
                                                : now,
                                            firstDate: now,
                                            lastDate: DateTime(now.year + 20));
                                        if (date != null && ctx.mounted) {
                                          change(() => draft['deadline'] =
                                              DateFormat('yyyy-MM-dd')
                                                  .format(date));
                                        }
                                      }),
                                if (deadline != 'Overdue')
                                  toggle('Include overdue', 'overdue', false),
                              ] else ...[
                                for (final a in [
                                  'Project',
                                  'Status',
                                  'Priority',
                                  if (view == 'Reported by me') 'Assignee'
                                ])
                                  select(
                                      a,
                                      '$view:$a',
                                      tickets
                                          .map((i) => attributes(i)[a]!)
                                          .toSet()
                                          .toList()
                                        ..sort()),
                                select('Updated within', '$view:days',
                                    ['1', '3', '7', '30'],
                                    display: (s) => s == '1'
                                        ? 'Last 24 hours'
                                        : 'Last $s days'),
                                if (view == 'Updated')
                                  select('Change type', '$view:change',
                                      InboxEvent.kinds),
                                toggle('Include completed', '$view:closed',
                                    view == 'Updated'),
                              ],
                            ])),
                            Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  TextButton(
                                      onPressed: () => change(() =>
                                          draft.removeWhere((k, _) => feed
                                              ? k.startsWith('event:')
                                              : due
                                                  ? ['deadline', 'overdue']
                                                      .contains(k)
                                                  : k.startsWith('$view:'))),
                                      child: const Text('Reset')),
                                  FilledButton(
                                      onPressed: () => Navigator.pop(ctx, true),
                                      child: const Text('Apply')),
                                ]),
                          ])));
            }));
    if (!mounted || accepted != true) return;
    setState(() {
      prefs
        ..clear()
        ..addAll(draft);
    });
    save();
    if (due || filtered) load(select: view);
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Widget eventRow(InboxEvent e) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final seen = read(e);
    final icon = const {
          'Mentions': Icons.alternate_email,
          'Comments': Icons.chat_bubble_outline,
          'Assignments': Icons.person_outline,
          'Due date': Icons.event_outlined,
          'Priority': Icons.flag_outlined,
          'Labels': Icons.label_outline,
          'Attachments': Icons.attach_file
        }[e.kind] ??
        Icons.swap_horiz;
    return Material(
        color: seen ? scheme.surface : scheme.surfaceContainerLow,
        child: InkWell(
          onTap: () {
            mark([e], true);
            open(e.issue);
          },
          child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 4, 14),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Icon(icon,
                        color: seen ? scheme.onSurfaceVariant : scheme.primary,
                        size: 22)),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Wrap(spacing: 10, children: [
                            Text(e.issue.key,
                                style: theme.textTheme.labelLarge
                                    ?.copyWith(color: scheme.primary)),
                            Text(
                                DateFormat('d MMM · HH:mm')
                                    .format(e.at.toLocal()),
                                style: theme.textTheme.bodySmall
                                    ?.copyWith(color: scheme.onSurfaceVariant)),
                          ])),
                      const SizedBox(height: 4),
                      Text('${e.actor.displayName} ${e.action}',
                          style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight:
                                  seen ? FontWeight.w400 : FontWeight.w700)),
                      const SizedBox(height: 3),
                      Text(e.preview.isEmpty ? e.issue.summary : e.preview,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant)),
                    ])),
                IconButton(
                    tooltip: seen ? 'Mark as unread' : 'Mark as read',
                    onPressed: () => mark([e], !seen),
                    icon: Icon(seen ? Icons.circle_outlined : Icons.circle,
                        size: 14,
                        color: seen ? scheme.outline : scheme.primary)),
              ])),
        ));
  }

  @override
  Widget build(BuildContext context) {
    final active = [
      for (final name in [
        'Project',
        'Status',
        'Priority',
        'Assignee',
        'days',
        'change'
      ])
        if (prefs['$view:$name'] != null)
          name == 'days' ? '${prefs['$view:$name']}d' : prefs['$view:$name']!,
      if (view == 'Updated' && prefs['Updated:closed'] == 'no') 'Open only',
    ];
    final shown = tickets.where(matches).toList();
    final all = feed ? notifications : <InboxEvent>[];
    final pending = all.where((e) => !read(e)).toList();
    final visible = unreadOnly ? pending : all;
    final today = DateUtils.dateOnly(DateTime.now());
    String group(InboxEvent e) {
      final day = DateUtils.dateOnly(e.at.toLocal());
      if (day == today) return 'Today';
      if (day == DateTime(today.year, today.month, today.day - 1)) {
        return 'Yesterday';
      }
      return 'Earlier';
    }

    final theme = Theme.of(context);
    final hint = switch (view) {
      'Updated' => 'Assigned to you, newest changes first',
      'Notifications' =>
        'Assigned, reported or @mentioned · Last 7 days. Busy tickets may omit older comments and changes.',
      'Due by' =>
        'Open tickets assigned to you · ${prefs['deadline'] ?? 'Today'}${prefs['overdue'] == 'yes' && prefs['deadline'] != 'Overdue' ? ' including overdue' : ''}',
      'Mentions' =>
        'Checks descriptions and returned comments on tickets updated in the last 7 days. Some mentions may be missing.',
      'Reported by me' => prefs['Reported by me:closed'] == 'yes'
          ? 'Tickets you reported'
          : 'Open tickets you reported',
      'Pinned' => 'Open a ticket and choose Pin to inbox from its menu.',
      _ => widget.service.isMock
          ? 'Tickets viewed in this sample session'
          : 'Up to 20 saved tickets, available offline',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Inbox'), actions: [
        if (widget.service.isMock) const Chip(label: Text('SAMPLE')),
        IconButton(
            tooltip: 'Refresh inbox',
            onPressed: loading ? null : () => load(),
            icon: const Icon(Icons.refresh)),
      ]),
      body: PullToRefresh(
          onRefresh: () => load(),
          child: CustomScrollView(
            controller: scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                  child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                FilledButton.tonal(
                                    onPressed: choose,
                                    child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(views[view]),
                                          const SizedBox(width: 10),
                                          Flexible(child: Text(view)),
                                          const SizedBox(width: 8),
                                          const Icon(Icons.expand_more),
                                        ])),
                                if (feed)
                                  IconButton(
                                      tooltip: 'Notification preferences',
                                      onPressed: configure,
                                      icon: const Icon(Icons.tune))
                                else if (filtered || view == 'Due by')
                                  TextButton.icon(
                                      onPressed: configure,
                                      icon: Icon(filtered
                                          ? Icons.filter_list
                                          : Icons.date_range),
                                      label: Text(
                                          filtered ? 'Filters' : 'Deadline')),
                              ]),
                          if (feed)
                            Wrap(
                                spacing: 10,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  ChoiceChip(
                                      label: const Text('All'),
                                      selected: !unreadOnly,
                                      onSelected: (_) =>
                                          setState(() => unreadOnly = false)),
                                  ChoiceChip(
                                      label: Text('Unread (${pending.length})'),
                                      selected: unreadOnly,
                                      onSelected: (_) =>
                                          setState(() => unreadOnly = true)),
                                  TextButton(
                                      onPressed: pending.isEmpty
                                          ? null
                                          : () => mark(pending, true),
                                      child: const Text('Mark all read')),
                                ]),
                          const SizedBox(height: 8),
                          Text(
                              filtered && active.isNotEmpty
                                  ? active.join(' · ')
                                  : hint,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant)),
                        ],
                      ))),
              if (loading && tickets.isEmpty)
                const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: LoadingIndicator.contained()))
              else if (error != null)
                SliverFillRemaining(
                    hasScrollBody: false,
                    child: ErrorView(
                        error: error!,
                        onRetry: () =>
                            load(next: tickets.isNotEmpty && more != null),
                        onSignIn: widget.onSignIn))
              else ...[
                if (feed) ...[
                  if (visible.isEmpty)
                    SliverToBoxAdapter(
                        child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Text(
                                unreadOnly
                                    ? 'No unread notifications.'
                                    : 'No matching activity.',
                                textAlign: TextAlign.center))),
                  SliverList.builder(
                      itemCount: visible.length,
                      itemBuilder: (_, i) {
                        final item = visible[i];
                        final header = group(item);
                        return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (i == 0 || header != group(visible[i - 1]))
                                Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                        16, 12, 16, 8),
                                    child: Text(header,
                                        style: theme.textTheme.titleSmall)),
                              eventRow(item),
                              const Divider(height: 1, indent: 50),
                            ]);
                      }),
                ] else ...[
                  if (shown.isEmpty)
                    SliverToBoxAdapter(
                        child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Text(
                                more != null
                                    ? 'No matches on the loaded pages.'
                                    : switch (view) {
                                        'Due by' =>
                                          'Nothing due in this period.',
                                        'Pinned' => 'No pinned tickets yet.',
                                        'Recent' => 'No tickets viewed yet.',
                                        'Mentions' => 'No mentions found.',
                                        _ => 'No matching tickets.',
                                      },
                                textAlign: TextAlign.center))),
                  SliverList.builder(
                      itemCount: shown.length,
                      itemBuilder: (_, i) => IssueCard(
                          issue: shown[i],
                          mine: view == 'Updated' || view == 'Due by',
                          borderRadius: groupShape(i, shown.length),
                          onTap: () => open(shown[i]))),
                ],
                if (more != null)
                  SliverToBoxAdapter(
                      child: LoadMore(
                          busy: loading,
                          onPressed: () => load(next: true),
                          label: feed || view == 'Mentions'
                              ? 'Check next 50 tickets'
                              : 'Load more tickets')),
              ],
            ],
          )),
    );
  }
}
