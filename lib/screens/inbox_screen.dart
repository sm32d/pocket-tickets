import 'package:material_ui/material_ui.dart';

import '../models/issue.dart';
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
      required this.visible});
  final JiraApiService service;
  final VoidCallback onSignIn;
  final bool visible;
  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  static const views = {
    'Updated': Icons.update,
    'Due today': Icons.today_outlined,
    'Mentions': Icons.alternate_email,
    'Reported by me': Icons.flag_outlined,
    'Pinned': Icons.push_pin_outlined,
    'Recent': Icons.history,
  };
  String view = 'Updated';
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
        more = null;
      }
      loading = true;
      error = null;
    });
    try {
      var page = next ? await more!() : await widget.service.inbox(view);
      final rows = [if (next) ...tickets, ...page];
      while (view != 'Mentions' &&
          rows.length < wanted &&
          page.more != null &&
          mounted &&
          token == request) {
        page = await page.more!();
        rows.addAll(page);
      }
      if (!mounted || token != request) return;
      setState(() {
        tickets = rows;
        more = page.more;
      });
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hint = switch (view) {
      'Updated' => 'Assigned to you, newest changes first',
      'Due today' => 'Open tickets assigned to you',
      'Mentions' =>
        'Checks descriptions and returned comments on tickets updated in the last 7 days. Some mentions may be missing.',
      'Reported by me' => 'Tickets you reported, including closed ones',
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
                          const SizedBox(height: 8),
                          Text(hint,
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
                if (tickets.isEmpty)
                  SliverToBoxAdapter(
                      child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Text(
                              more != null
                                  ? 'No mentions on this page.'
                                  : switch (view) {
                                      'Due today' => 'Nothing due today.',
                                      'Pinned' => 'No pinned tickets yet.',
                                      'Recent' => 'No tickets viewed yet.',
                                      'Mentions' => 'No mentions found.',
                                      _ => 'No matching tickets.',
                                    },
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleMedium))),
                SliverList.builder(
                    itemCount: tickets.length,
                    itemBuilder: (_, i) => IssueCard(
                        issue: tickets[i],
                        mine: view == 'Updated' || view == 'Due today',
                        borderRadius: groupShape(i, tickets.length),
                        onTap: () => open(tickets[i]))),
                if (more != null)
                  SliverToBoxAdapter(
                      child: LoadMore(
                          busy: loading,
                          onPressed: () => load(next: true),
                          label: view == 'Mentions'
                              ? 'Check next 50 tickets'
                              : 'Load more tickets')),
              ],
            ],
          )),
    );
  }
}
