import 'package:flutter/material.dart';

import '../models/issue.dart';
import '../services/jira_api_service.dart';
import '../services/search_history.dart';
import '../theme.dart';
import '../widgets/error_view.dart';
import '../widgets/issue_card.dart';
import 'ticket_detail_screen.dart';

/// Search tab: free-text search across key / summary / description /
/// labels in mock mode, and Jira text search in live mode.
/// A JQL input is included for power use — see README for examples.

class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.service,
    required this.onSignIn,
  });

  final JiraApiService service;
  final VoidCallback onSignIn;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  /// Ready-made JQL, to run as it is or to learn from.
  static const _examples = {
    'My unfinished': 'assignee = currentUser() AND statusCategory != Done',
    'Overdue': 'duedate < now() AND statusCategory != Done',
    'Changed this week': 'updated >= -7d ORDER BY updated DESC',
    'Reported by me': 'reporter = currentUser() ORDER BY created DESC',
  };

  final _controller = TextEditingController();
  List<Issue> _results = [];
  Future<IssuePage> Function()? _more;
  bool _loadingMore = false;
  int _searches = 0;
  bool _loading = false;
  bool _searched = false;
  bool _useJql = false;
  JiraApiException? _error;
  List<PastSearch> _recent = [];

  @override
  void initState() {
    super.initState();
    SearchHistory.load().then((recent) {
      if (mounted) setState(() => _recent = recent);
    });
  }

  void _run(String query, {required bool jql}) {
    _controller.text = query;
    setState(() => _useJql = jql);
    _search();
  }

  /// Back to the starting view, with the recent searches.
  void _clear() {
    _controller.clear();
    _searches++; // an answer still on its way no longer applies
    setState(() {
      _results = [];
      _more = null;
      _searched = false;
      _loading = false;
      _error = null;
    });
  }

  Future<void> _remember(String query) async {
    if (query.isEmpty) return;
    final recent = await SearchHistory.add((query: query, jql: _useJql));
    if (mounted) setState(() => _recent = recent);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _controller.text.trim();
    // Only the newest search may change the screen.
    final search = ++_searches;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = _useJql && !widget.service.isMock
          ? await widget.service.searchIssuesByJql(query)
          : await widget.service.searchIssues(query);
      if (mounted && search == _searches) {
        setState(() {
          _results = results;
          _more = results.more;
          _searched = true;
        });
        _remember(query);
      }
    } on JiraApiException catch (e) {
      if (mounted && search == _searches) setState(() => _error = e);
    } finally {
      if (mounted && search == _searches) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    final search = _searches;
    setState(() => _loadingMore = true);
    try {
      final page = await _more!();
      if (mounted && search == _searches) {
        final seen = {for (final issue in _results) issue.key};
        setState(() {
          _results = [
            ..._results,
            ...page.where((issue) => !seen.contains(issue.key)),
          ];
          _more = page.more;
        });
      }
    } on JiraApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _openDetail(Issue issue) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TicketDetailScreen(
          service: widget.service,
          issueKey: issue.key,
          initialIssue: issue,
          onSignIn: widget.onSignIn,
        ),
      ),
    );
    // Its status or comments may have changed: read that one again.
    try {
      final fresh = await widget.service.fetchIssue(issue.key);
      if (!mounted) return;
      setState(() {
        _results = [
          for (final old in _results) old.key == fresh.key ? fresh : old,
        ];
      });
    } on JiraApiException {
      // The older copy stays; opening it reports the problem.
    }
  }

  /// Before a search: recent ones, and JQL examples in JQL mode.
  Widget _start(BuildContext context) {
    final heading = Theme.of(context).textTheme.titleSmall;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        if (_useJql && !widget.service.isMock) ...[
          Text('Examples', style: heading),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final example in _examples.entries)
                ActionChip(
                  label: Text(example.key),
                  tooltip: example.value,
                  onPressed: () => _run(example.value, jql: true),
                ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (_recent.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 32),
            child: Text(
              'Search all tickets, not just yours.',
              textAlign: TextAlign.center,
            ),
          )
        else ...[
          Row(
            children: [
              Expanded(child: Text('Recent', style: heading)),
              TextButton(
                onPressed: () async {
                  await SearchHistory.clear();
                  if (mounted) setState(() => _recent = []);
                },
                child: const Text('Clear'),
              ),
            ],
          ),
          for (final past in _recent)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.history),
              title: Text(
                past.query,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: past.jql ? const Text('JQL') : null,
              onTap: () => _run(past.query, jql: past.jql),
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Search')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextField(
                  controller: _controller,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _search(),
                  decoration: searchDecoration(
                    context,
                    hint: _useJql ? 'JQL query' : 'Key, words or label',
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _controller,
                          builder: (context, value, _) => value.text.isEmpty
                              ? const SizedBox.shrink()
                              : IconButton(
                                  tooltip: 'Clear search',
                                  icon: const Icon(Icons.close),
                                  onPressed: _clear,
                                ),
                        ),
                        IconButton(
                          tooltip: 'Search',
                          icon: const Icon(Icons.arrow_forward_outlined),
                          onPressed: _search,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text('JQL mode'),
                    Switch(
                      value: _useJql,
                      onChanged: (value) => setState(() => _useJql = value),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        !_useJql
                            ? 'Searches ticket keys, text and labels.'
                            : widget.service.isMock
                                ? 'Sample data cannot run JQL, so this searches text.'
                                : 'Field, operator, value. Join with AND or OR.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? ErrorView(
                        error: _error!,
                        onRetry: _search,
                        onSignIn: widget.onSignIn,
                      )
                    : !_searched
                        ? _start(context)
                        : _results.isEmpty
                            ? const Center(
                                child: Text(
                                  'No tickets found.\n'
                                  'Try fewer words, or a ticket key.',
                                  textAlign: TextAlign.center,
                                ),
                              )
                            : ListView.builder(
                                itemCount:
                                    _results.length + (_more == null ? 0 : 1),
                                itemBuilder: (context, index) {
                                  if (index == _results.length) {
                                    return LoadMore(
                                      busy: _loadingMore,
                                      onPressed: _loadMore,
                                    );
                                  }
                                  final issue = _results[index];
                                  return IssueCard(
                                    borderRadius:
                                        groupShape(index, _results.length),
                                    issue: issue,
                                    onTap: () => _openDetail(issue),
                                  );
                                },
                              ),
          ),
        ],
      ),
    );
  }
}
