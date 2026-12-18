import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/saved_filter.dart';
import '../services/jira_api_service.dart';
import '../theme.dart';
import '../widgets/error_view.dart';
import '../widgets/filter_tile.dart';

/// Every saved filter you can see: the starred ones first, then the rest.
/// Tapping one pops it, for the Search tab to run.
class FiltersScreen extends StatefulWidget {
  const FiltersScreen({
    super.key,
    required this.service,
    required this.onSignIn,
  });

  final JiraApiService service;
  final VoidCallback onSignIn;

  @override
  State<FiltersScreen> createState() => _FiltersScreenState();
}

class _FiltersScreenState extends State<FiltersScreen> {
  final _controller = TextEditingController();
  Timer? _typing;
  List<SavedFilter> _starred = [];
  List<SavedFilter> _others = [];
  Future<FilterPage> Function()? _more;
  bool _loading = true;
  bool _loadingMore = false;
  int _searches = 0;
  JiraApiException? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _typing?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final search = ++_searches;
    final typed = _controller.text.trim();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final (starred, page) = await (
        widget.service.fetchStarredFilters(),
        widget.service.searchFilters(typed),
      ).wait;
      if (!mounted || search != _searches) return;
      final lower = typed.toLowerCase();
      setState(() {
        _starred = [
          for (final filter in starred)
            if (filter.name.toLowerCase().contains(lower)) filter,
        ];
        _others = _unstarred(page, starred);
        _more = page.more;
        _loading = false;
      });
    } on ParallelWaitError<dynamic, (AsyncError?, AsyncError?)> catch (e) {
      if (!mounted || search != _searches) return;
      final cause = (e.errors.$1 ?? e.errors.$2)!.error;
      if (cause is! JiraApiException) rethrow;
      setState(() {
        _error = cause;
        _loading = false;
      });
    }
  }

  static List<SavedFilter> _unstarred(
    Iterable<SavedFilter> page,
    Iterable<SavedFilter> starred,
  ) {
    final ids = {for (final filter in starred) filter.id};
    return [
      for (final filter in page)
        if (!ids.contains(filter.id)) filter.copyWith(starred: false),
    ];
  }

  Future<void> _loadMore() async {
    final search = _searches;
    setState(() => _loadingMore = true);
    try {
      final page = await _more!();
      if (mounted && search == _searches) {
        setState(() {
          _others = [..._others, ..._unstarred(page, _starred)];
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

  // Waits for a pause in typing before asking Jira.
  void _typed(String _) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 350), _load);
    setState(() {});
  }

  /// The star flips where it is: moving the row would pull it from under
  /// the finger.
  Future<void> _star(SavedFilter filter) async {
    final changed = await toggleStar(context, widget.service, filter);
    if (!mounted) return;
    List<SavedFilter> swap(List<SavedFilter> list) =>
        [for (final old in list) old.id == changed.id ? changed : old];
    setState(() {
      _starred = swap(_starred);
      _others = swap(_others);
    });
  }

  List<Widget> _group(String title, List<SavedFilter> filters) => [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
        ),
        for (var i = 0; i < filters.length; i++)
          FilterTile(
            key: ValueKey(filters[i].id),
            filter: filters[i],
            index: i,
            count: filters.length,
            showOwner: true,
            onTap: () => Navigator.of(context).pop(filters[i]),
            onStar: () => _star(filters[i]),
          ),
      ];

  Widget _list() {
    if (_loading) return const Center(child: LoadingIndicator.contained());
    final error = _error;
    if (error != null) {
      return ErrorView(error: error, onRetry: _load, onSignIn: widget.onSignIn);
    }
    if (_starred.isEmpty && _others.isEmpty && _more == null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Text(
            _controller.text.trim().isEmpty
                ? 'No saved filters yet.\nRun a search, then tap Save filter.'
                : 'No filters match.\nTry part of the name.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return ListView(
      // Clear of the system navigation bar, which the list runs under.
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (_starred.isNotEmpty) ..._group('Starred', _starred),
        if (_others.isNotEmpty) ..._group('Other filters', _others),
        if (_more != null)
          LoadMore(
            busy: _loadingMore,
            onPressed: _loadMore,
            label: 'Load more filters',
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('All filters')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              controller: _controller,
              textInputAction: TextInputAction.search,
              onChanged: _typed,
              decoration: searchDecoration(
                context,
                hint: 'Filter name',
                suffixIcon: _controller.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _typing?.cancel();
                          _controller.clear();
                          _load();
                        },
                      ),
              ),
            ),
          ),
          Expanded(child: _list()),
        ],
      ),
    );
  }
}
