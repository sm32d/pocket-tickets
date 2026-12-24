import 'package:material_ui/material_ui.dart';

import '../models/issue.dart';
import '../services/jira_api_service.dart';
import '../theme.dart';
import '../widgets/pull_to_refresh.dart';
import '../widgets/error_view.dart';
import '../widgets/issue_card.dart';
import '../widgets/open_from.dart';
import 'ticket_detail_screen.dart';

/// My Tickets: assigned to the current user, with search, an overdue
/// filter and menus for project / status / priority. Pull to refresh.

class TicketsScreen extends StatefulWidget {
  const TicketsScreen({
    super.key,
    required this.service,
    required this.onSignIn,
  });

  final JiraApiService service;
  final VoidCallback onSignIn;

  @override
  State<TicketsScreen> createState() => _TicketsScreenState();
}

class _TicketsScreenState extends State<TicketsScreen> {
  List<Issue> _all = [];
  Future<IssuePage> Function()? _more;
  bool _loading = true;
  bool _loadingMore = false;
  bool _refreshing = false;
  int _loads = 0; // so a slow, older load cannot overwrite a newer one
  JiraApiException? _error;
  final _search = TextEditingController();
  String _query = '';
  bool _overdueOnly = false;
  String? _projectFilter;
  String? _statusFilter;
  String? _priorityFilter;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool get _narrowed =>
      _query.trim().isNotEmpty ||
      _overdueOnly ||
      _projectFilter != null ||
      _statusFilter != null ||
      _priorityFilter != null;

  void _showAll() {
    _search.clear();
    setState(() {
      _query = '';
      _overdueOnly = false;
      _projectFilter = null;
      _statusFilter = null;
      _priorityFilter = null;
    });
  }

  /// Loads, or refreshes in place: the list stays put while it runs, and
  /// as many pages as were showing are read again.
  Future<void> _load() async {
    final load = ++_loads;
    final wanted = _all.length;
    setState(() {
      _refreshing = true;
      _loadingMore = false;
      _loading = _all.isEmpty;
      _error = null;
    });
    try {
      var page = await widget.service.fetchMyIssues();
      final issues = [...page];
      while (mounted &&
          load == _loads &&
          page.more != null &&
          issues.length < wanted) {
        page = await page.more!();
        issues.addAll(page);
      }
      if (mounted && load == _loads) {
        setState(() {
          _refreshing = false;
          _all = issues;
          _more = page.more;
        });
        if (_narrowed && _more != null) await _loadMore();
      }
    } on JiraApiException catch (e) {
      if (mounted && load == _loads) _failed(e);
    } finally {
      if (mounted && load == _loads) {
        setState(() {
          _loading = false;
          _refreshing = false;
        });
      }
    }
  }

  void _narrow(VoidCallback change) {
    setState(change);
    if (_narrowed && _more != null && !_loadingMore) _loadMore();
  }

  Future<void> _loadMore() async {
    if (_refreshing || _loadingMore || _more == null) return;
    final load = _loads;
    setState(() => _loadingMore = true);
    try {
      do {
        final page = await _more!();
        if (!mounted || load != _loads) return;
        setState(() {
          _all = [..._all, ...page];
          _more = page.more;
        });
      } while (_narrowed && _more != null);
    } on JiraApiException catch (e) {
      if (mounted && load == _loads) _failed(e);
    } finally {
      if (mounted && load == _loads) setState(() => _loadingMore = false);
    }
  }

  void _failed(JiraApiException error) {
    // With nothing to show, or a dead token, the error takes the screen.
    if (_all.isEmpty || error.statusCode == 401) {
      setState(() => _error = error);
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  List<Issue> get _filtered {
    final query = _query.trim().toLowerCase();
    return _all.where((issue) {
      if (_overdueOnly && !issue.isOverdue) return false;
      if (_projectFilter != null && issue.projectKey != _projectFilter) {
        return false;
      }
      if (_statusFilter != null && issue.status != _statusFilter) return false;
      if (_priorityFilter != null && issue.priority != _priorityFilter) {
        return false;
      }
      if (query.isEmpty) return true;
      return issue.key.toLowerCase().contains(query) ||
          issue.summary.toLowerCase().contains(query) ||
          issue.labels.any((label) => label.toLowerCase().contains(query)) ||
          issue.description.toLowerCase().contains(query);
    }).toList();
  }

  Future<void> _openDetail(Issue issue) async {
    final route = OpenFromRoute<void>(
      origin: OpenOrigin.takeRect(),
      radius: 24,
      builder: (_) => TicketDetailScreen(
        service: widget.service,
        issueKey: issue.key,
        initialIssue: issue,
        onSignIn: widget.onSignIn,
      ),
    );
    await Navigator.of(context).push(route);
    await route.completed;
    if (!mounted) return;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final projects = _all.map((i) => i.projectKey).toSet().toList()..sort();
    final statuses = _all.map((i) => i.status).toSet().toList()..sort();
    final priorities = _all.map((i) => i.priority).toSet().toList();
    final filtered = _filtered;
    final openCount = _all.where((i) => !i.isDone).length;
    final overdueCount = _all.where((i) => i.isOverdue).length;
    final plus = _more == null ? '' : '+';

    final summary = [
      '$openCount$plus open',
      if (overdueCount > 0) '$overdueCount$plus overdue',
    ];

    return Scaffold(
      body: PullToRefresh(
        onRefresh: _load,
        child: CustomScrollView(
          // Pulls to refresh even when nothing fills it.
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // The title stays; search and filters scroll away.
            SliverAppBar(
              pinned: true,
              // Two lines of title, at any font size.
              toolbarHeight: MediaQuery.textScalerOf(context).scale(80),
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('My Tickets'),
                  if (_all.isNotEmpty)
                    Text(
                      summary.join(' · '),
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: overdueCount > 0
                                ? Theme.of(context).colorScheme.error
                                : Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                          ),
                    ),
                ],
              ),
              actions: [
                if (widget.service.isMock)
                  const Padding(
                    padding: EdgeInsets.only(right: 16),
                    child: Chip(label: Text('SAMPLE')),
                  ),
              ],
            ),
            SliverToBoxAdapter(
                child: _controls(projects, statuses, priorities)),
            if (_loading)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: LoadingIndicator.contained()),
              )
            else if (_error != null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: ErrorView(
                  error: _error!,
                  onRetry: _load,
                  onSignIn: widget.onSignIn,
                ),
              )
            else
              SliverList.builder(
                itemCount: filtered.length + 1,
                itemBuilder: (context, index) {
                  if (index == filtered.length) {
                    return _footer(filtered.isEmpty);
                  }
                  final issue = filtered[index];
                  return IssueCard(
                    mine: true,
                    borderRadius: groupShape(index, filtered.length),
                    issue: issue,
                    onTap: () => _openDetail(issue),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _controls(
    List<String> projects,
    List<String> statuses,
    List<String> priorities,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: TextField(
            controller: _search,
            onChanged: (value) => _narrow(() => _query = value),
            decoration: searchDecoration(
              context,
              hint: 'Search my tickets…',
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                    ),
            ),
          ),
        ),
        if (_all.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Wrap(
              spacing: 6,
              children: [
                FilterChip(
                  label: const Text('Overdue'),
                  labelPadding: _chipLabel,
                  selected: _overdueOnly,
                  onSelected: (on) => _narrow(() => _overdueOnly = on),
                ),
                _FilterMenu(
                  name: 'Project',
                  value: _projectFilter,
                  options: projects,
                  onChanged: (v) => _narrow(() => _projectFilter = v),
                ),
                _FilterMenu(
                  name: 'Status',
                  value: _statusFilter,
                  options: statuses,
                  onChanged: (v) => _narrow(() => _statusFilter = v),
                ),
                _FilterMenu(
                  name: 'Priority',
                  value: _priorityFilter,
                  options: priorities,
                  onChanged: (v) => _narrow(() => _priorityFilter = v),
                ),
              ],
            ),
          ),
        if (_all.isNotEmpty && _narrowed)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _more == null
                        ? '${_filtered.length} of ${_all.length} tickets'
                        : _loadingMore
                            ? 'Searching all tickets… ${_all.length} checked'
                            : 'Search incomplete. Load more tickets to retry.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                TextButton(onPressed: _showAll, child: const Text('Clear all')),
              ],
            ),
          ),
        const SizedBox(height: 4),
      ],
    );
  }

  Widget _footer(bool nothingShown) {
    return Column(
      children: [
        if (nothingShown && _more == null)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Text(
              _all.isEmpty
                  ? 'No open tickets are assigned to you.'
                  : 'No tickets match.\nTry clearing a filter or search.',
              textAlign: TextAlign.center,
            ),
          ),
        if (_more != null) LoadMore(busy: _loadingMore, onPressed: _loadMore),
      ],
    );
  }
}

/// Tight enough for all four filters to share one row.
const _chipLabel = EdgeInsets.symmetric(horizontal: 2);

/// A chip that names a filter, or its chosen value, and opens the choices.
class _FilterMenu extends StatelessWidget {
  const _FilterMenu({
    required this.name,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String name;
  final String? value;
  final List<String> options;
  final ValueChanged<String?> onChanged;

  Widget _item(ColorScheme scheme, String label, String? option) =>
      MenuItemButton(
        style: option == value ? chosenMenuItem(scheme) : null,
        leadingIcon: option == value
            ? const Icon(Icons.check)
            : const SizedBox(width: 24),
        onPressed: () => onChanged(option),
        child: Text(label),
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return MenuAnchor(
      // Drops below the chip rather than over it.
      alignmentOffset: const Offset(0, 4),
      menuChildren: [
        _item(scheme, 'Any ${name.toLowerCase()}', null),
        for (final option in options) _item(scheme, option, option),
      ],
      builder: (context, menu, _) => FilterChip(
        showCheckmark: false,
        labelPadding: _chipLabel,
        selected: value != null,
        tooltip: 'Filter by ${name.toLowerCase()}',
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(value ?? name, overflow: TextOverflow.ellipsis),
            ),
            const Icon(Icons.arrow_drop_down, size: 18),
          ],
        ),
        onSelected: (_) => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}
