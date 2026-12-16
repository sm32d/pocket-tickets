import 'dart:async';

import 'package:flutter/material.dart';

import '../models/issue.dart';
import '../models/saved_filter.dart';
import '../services/jira_api_service.dart';
import '../services/search_history.dart';
import '../theme.dart';
import '../widgets/error_view.dart';
import '../widgets/filter_tile.dart';
import '../widgets/issue_card.dart';
import 'filters_screen.dart';
import 'ticket_detail_screen.dart';

/// Search tab: free-text search across key / summary / description /
/// labels in mock mode, and Jira text search in live mode, run as the words
/// are typed. JQL has its own mode, with a field that grows and ready-made
/// examples, and runs only when asked. Jira's saved filters run from here
/// too, and any search can be saved as one.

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

  /// How long typing has to stop, and how much has to be typed, before
  /// words are searched for.
  static const _pause = Duration(milliseconds: 350);
  static const _enough = 2;

  final _controller = TextEditingController();
  final _focus = FocusNode();
  Timer? _typing;
  List<Issue> _results = [];

  /// Which search the results came from, and what was asked.
  int _shown = 0;
  String _query = '';

  /// The mode to go back to once a filter's JQL is put away.
  bool? _modeBeforeFilter;
  Future<IssuePage> Function()? _more;
  bool _loadingMore = false;
  int _searches = 0;
  bool _loading = false;
  bool _searched = false;
  bool _useJql = false;
  JiraApiException? _error;
  List<PastSearch> _recent = [];

  /// How many starred filters sit on the tab; the rest are a tap further.
  static const _shownStarred = 5;

  List<SavedFilter>? _starred; // null until the first answer
  JiraApiException? _starredError;

  /// The saved filter whose results are showing.
  SavedFilter? _filter;

  /// The JQL that would save the search on screen.
  String? _saveable;

  @override
  void initState() {
    super.initState();
    SearchHistory.load().then((recent) {
      if (mounted) setState(() => _recent = recent);
    });
    _focus.addListener(() => setState(() {}));
    _loadStarred();
  }

  Future<void> _loadStarred() async {
    try {
      final starred = await widget.service.fetchStarredFilters();
      if (mounted) {
        setState(() {
          _starred = starred;
          _starredError = null;
        });
      }
    } on JiraApiException catch (e) {
      if (mounted) setState(() => _starredError = e);
    }
  }

  void _run(String query, {required bool jql}) {
    _controller.text = query;
    _modeBeforeFilter = null;
    setState(() => _useJql = jql);
    _search();
  }

  /// Words are searched for once typing pauses. JQL waits to be sent, as
  /// half of a query is only an error.
  void _typed(String text) {
    _typing?.cancel();
    final query = text.trim();
    if (query.isEmpty) {
      _reset();
      return;
    }
    if (!_useJql && query.length >= _enough) {
      _typing = Timer(_pause, () => _search(submitted: false));
    }
    setState(() {}); // the matching recent searches
  }

  void _setMode(bool jql) {
    _modeBeforeFilter = null;
    setState(() => _useJql = jql);
    _reset(); // what is showing answered the other mode
    // Words run straight away, unless what is there reads as JQL.
    final query = _controller.text.trim();
    if (!jql && query.length >= _enough && !query.contains(RegExp('[=~<>]'))) {
      _search(submitted: false);
    }
  }

  /// Empties the field and leaves a filter.
  void _clear() {
    _controller.clear();
    _useJql = _modeBeforeFilter ?? _useJql;
    _modeBeforeFilter = null;
    _reset();
  }

  /// Back to the starting view, with the recent searches.
  void _reset() {
    _typing?.cancel();
    _searches++; // an answer still on its way no longer applies
    setState(() {
      _results = [];
      _more = null;
      _searched = false;
      _loading = false;
      _error = null;
      _filter = null;
      _saveable = null;
    });
    _loadStarred(); // stars may have changed, here or on the web
  }

  Future<void> _remember(String query, {required bool jql}) async {
    if (query.isEmpty) return;
    final recent = await SearchHistory.add((query: query, jql: jql));
    if (mounted) setState(() => _recent = recent);
  }

  @override
  void dispose() {
    _typing?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// [submitted] is false for a search run while typing, which is not yet
  /// worth remembering.
  Future<void> _search({bool submitted = true}) async {
    _typing?.cancel();
    final query = _controller.text.trim();
    // Only the newest search may change the screen.
    final search = ++_searches;
    setState(() {
      _loading = true;
      _error = null;
      _filter = null;
      _more = null; // the next page of the old search
    });
    final jql = _useJql && !widget.service.isMock;
    try {
      final results = jql
          ? await widget.service.searchIssuesByJql(query)
          : await widget.service.searchIssues(query);
      if (mounted && search == _searches) {
        setState(() {
          _results = results;
          _more = results.more;
          _searched = true;
          _shown = search;
          _query = query;
          // Sample data keeps what was typed; Jira needs it as JQL.
          _saveable = query.isEmpty
              ? null
              : jql || widget.service.isMock
                  ? query
                  : JiraApiService.textSearchJql(query);
        });
        if (submitted) _remember(query, jql: _useJql);
      }
    } on JiraApiException catch (e) {
      if (mounted && search == _searches) setState(() => _error = e);
    } finally {
      if (mounted && search == _searches) setState(() => _loading = false);
    }
  }

  Future<void> _openFilter(SavedFilter filter) async {
    _typing?.cancel();
    final search = ++_searches;
    FocusScope.of(context).unfocus();
    // The query is there to be read and changed. Sample data cannot run
    // it, so there it stays out of the way.
    final live = !widget.service.isMock;
    _controller.text = live ? filter.jql : '';
    _modeBeforeFilter ??= _useJql;
    _query = '';
    setState(() {
      _useJql = live;
      _filter = filter;
      _saveable = null;
      _loading = true;
      _searched = false;
      _error = null;
    });
    try {
      final results = await widget.service.runFilter(filter);
      if (mounted && search == _searches) {
        setState(() {
          _results = results;
          _more = results.more;
          _searched = true;
          _shown = search;
        });
      }
    } on JiraApiException catch (e) {
      if (mounted && search == _searches) setState(() => _error = e);
    } finally {
      if (mounted && search == _searches) setState(() => _loading = false);
    }
  }

  Future<void> _allFilters() async {
    final chosen = await Navigator.of(context).push(
      MaterialPageRoute<SavedFilter>(
        builder: (_) => FiltersScreen(
          service: widget.service,
          onSignIn: widget.onSignIn,
        ),
      ),
    );
    if (!mounted) return;
    _loadStarred();
    if (chosen != null) _openFilter(chosen);
  }

  Future<void> _star(SavedFilter filter) async {
    final changed = await toggleStar(context, widget.service, filter);
    if (!mounted) return;
    setState(() {
      if (_filter?.id == changed.id) _filter = changed;
    });
    await _loadStarred();
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final saved = await showSaveFilterDialog(
      context,
      widget.service,
      _saveable!,
    );
    if (saved == null || !mounted) return;
    setState(() {
      _filter = saved;
      _saveable = null;
    });
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          widget.service.isMock
              ? 'Filter saved until you close the app'
              : 'Saved to your Jira filters',
        ),
      ),
    );
    await _loadStarred();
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
    // A result worth opening makes its search worth keeping.
    if (_filter == null) _remember(_query, jql: _useJql);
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

  /// The first few starred filters, and the way to the rest.
  List<Widget> _filters(BuildContext context) {
    final theme = Theme.of(context);
    final starred = _starred;
    final error = _starredError;
    final shown = starred?.take(_shownStarred).toList() ?? const [];
    final hint = theme.textTheme.bodyMedium
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return [
      Text('Starred filters', style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      if (error != null)
        Row(
          children: [
            Expanded(child: Text(error.message, style: hint)),
            TextButton(
              onPressed:
                  error.statusCode == 401 ? widget.onSignIn : _loadStarred,
              child: Text(error.statusCode == 401 ? 'Sign in again' : 'Retry'),
            ),
          ],
        )
      else if (starred == null)
        const LinearProgressIndicator()
      else if (starred.isEmpty)
        Text('Star a filter to keep it here.', style: hint),
      if (error == null)
        for (var i = 0; i < shown.length; i++)
          FilterTile(
            key: ValueKey(shown[i].id),
            filter: shown[i],
            index: i,
            count: shown.length,
            onTap: () => _openFilter(shown[i]),
            onStar: () => _star(shown[i]),
          ),
      const SizedBox(height: 8),
      FilledButton.tonalIcon(
        style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
        onPressed: _allFilters,
        icon: const Icon(Icons.filter_list_rounded),
        label: const Text('All filters'),
      ),
      const SizedBox(height: 24),
    ];
  }

  /// Above the results: the filter they came from, or the offer to make one.
  Widget? _resultsHeader(BuildContext context) {
    final filter = _filter;
    if (filter != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  filter.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            StarButton(filter: filter, onPressed: () => _star(filter)),
            // With a query showing, the field's own clear button does this.
            if (_controller.text.isEmpty)
              IconButton(
                tooltip: 'Close filter',
                icon: const Icon(Icons.close),
                onPressed: _clear,
              ),
          ],
        ),
      );
    }
    if (_saveable == null || _error != null) return null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Align(
        alignment: Alignment.centerRight,
        child: FilledButton.tonalIcon(
          style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
          onPressed: _save,
          icon: const Icon(Icons.bookmark_add_outlined),
          label: const Text('Save filter'),
        ),
      ),
    );
  }

  /// Before a search: starred filters, recent searches, and JQL examples in
  /// JQL mode.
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
        ..._filters(context),
        if (_recent.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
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

  /// Recent word searches that fit what is being typed.
  List<Widget> _suggestions() {
    final typed = _controller.text.trim().toLowerCase();
    if (_useJql || !_focus.hasFocus || typed.isEmpty) return const [];
    final matches = _recent.where((past) {
      final query = past.query.toLowerCase();
      return !past.jql && query != typed && query.contains(typed);
    });
    return [
      for (final past in matches.take(2))
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 32),
          leading: const Icon(Icons.history),
          title: Text(
            past.query,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: () {
            _focus.unfocus();
            _run(past.query, jql: false);
          },
        ),
    ];
  }

  /// The query, and the choice of what it is. A JQL query gets the whole
  /// width and as many lines as it needs, with its buttons underneath.
  Widget _queryBox(BuildContext context) {
    final jql = _useJql;
    final clear = ValueListenableBuilder<TextEditingValue>(
      valueListenable: _controller,
      builder: (context, value, _) => value.text.isEmpty
          ? const SizedBox.shrink()
          : IconButton(
              tooltip: 'Clear search',
              icon: const Icon(Icons.close),
              onPressed: _clear,
            ),
    );
    final theme = Theme.of(context);
    OutlineInputBorder box([BorderSide side = BorderSide.none]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: side,
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          // A fresh keyboard connection, so the settings below take hold.
          key: ValueKey(jql),
          controller: _controller,
          focusNode: _focus,
          minLines: 1,
          maxLines: jql ? 5 : 1,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.search,
          // The keyboard must not rewrite field names and quotes.
          autocorrect: !jql,
          enableSuggestions: !jql,
          smartQuotesType: jql ? SmartQuotesType.disabled : null,
          smartDashesType: jql ? SmartDashesType.disabled : null,
          style: jql ? const TextStyle(fontFamily: 'monospace') : null,
          onChanged: _typed,
          onSubmitted: (_) => _search(),
          decoration: jql
              ? InputDecoration(
                  hintText: 'JQL query',
                  border: box(),
                  enabledBorder: box(),
                  focusedBorder: box(
                    BorderSide(color: theme.colorScheme.primary, width: 2),
                  ),
                )
              : searchDecoration(
                  context,
                  hint: 'Key, words or label',
                  suffixIcon: clear,
                ),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('Words')),
                ButtonSegment(value: true, label: Text('JQL')),
              ],
              selected: {jql},
              onSelectionChanged: (chosen) => _setMode(chosen.first),
            ),
            if (jql)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  clear,
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(64, 48),
                    ),
                    onPressed: _search,
                    child: const Text('Search'),
                  ),
                ],
              ),
          ],
        ),
        if (jql && widget.service.isMock) ...[
          const SizedBox(height: 8),
          Text(
            'Sample data cannot run JQL, so this searches text.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final header = _resultsHeader(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Search')),
      body: LayoutBuilder(
        builder: (context, body) => Column(
          children: [
            // Scrolls where large text and the keyboard leave too little room.
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: body.maxHeight),
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: _queryBox(context),
                    ),
                    ..._suggestions(),
                    if (header != null) header,
                  ],
                ),
              ),
            ),
            if (_loading && _searched && _results.isNotEmpty)
              const LinearProgressIndicator(),
            Expanded(
              child: _loading && (!_searched || _results.isEmpty)
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? ErrorView(
                          error: _error!,
                          onRetry: _filter == null
                              ? _search
                              : () => _openFilter(_filter!),
                          onSignIn: widget.onSignIn,
                        )
                      : !_searched && _filter == null
                          ? _start(context)
                          : _results.isEmpty
                              ? Center(
                                  child: Text(
                                    _filter == null
                                        ? 'No tickets found.\n'
                                            'Try fewer words, or a ticket key.'
                                        : 'No tickets match this filter.',
                                    textAlign: TextAlign.center,
                                  ),
                                )
                              : ListView.builder(
                                  // A new search starts at the top.
                                  key: ValueKey(_shown),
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
      ),
    );
  }
}
