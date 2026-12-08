import 'package:flutter/material.dart';

import '../models/issue.dart';
import '../services/jira_api_service.dart';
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
  static const _example = 'assignee = currentUser() AND statusCategory != Done';

  final _controller = TextEditingController();
  List<Issue> _results = [];
  Future<IssuePage> Function()? _more;
  bool _loadingMore = false;
  int _searches = 0;
  bool _loading = false;
  bool _searched = false;
  bool _useJql = false;
  JiraApiException? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _controller.text.trim();
    _searches++;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = _useJql && !widget.service.isMock
          ? await widget.service.searchIssuesByJql(query)
          : await widget.service.searchIssues(query);
      if (mounted) {
        setState(() {
          _results = results;
          _more = results.more;
          _searched = true;
        });
      }
    } on JiraApiException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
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
        ),
      ),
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
                    suffixIcon: IconButton(
                      tooltip: 'Search',
                      icon: const Icon(Icons.arrow_forward_outlined),
                      onPressed: _search,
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
                                : 'Runs your query in Jira.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                if (!widget.service.isMock && _useJql)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ActionChip(
                      avatar: const Icon(Icons.play_arrow_outlined),
                      label: const Text('Try: my unfinished tickets'),
                      onPressed: () {
                        _controller.text = _example;
                        _search();
                      },
                    ),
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
                        ? const Center(
                            child: Text('Search all tickets, not just yours.'),
                          )
                        : _results.isEmpty
                            ? const Center(child: Text('No tickets found.'))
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
