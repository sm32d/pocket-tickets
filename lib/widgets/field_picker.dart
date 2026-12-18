import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../services/field_prefs.dart';
import '../theme.dart';

/// Bottom sheet for choosing which ticket fields to show, and their order.
class FieldPicker extends StatefulWidget {
  const FieldPicker({
    super.key,
    required this.fieldIds,
    required this.hidden,
    required this.order,
    required this.onHidden,
    required this.onOrder,
    this.absent = const {},
  });

  /// Fields to offer, in default order.
  final List<String> fieldIds;
  final Set<String> hidden;
  final List<String> order;
  final ValueChanged<Set<String>> onHidden;
  final ValueChanged<List<String>> onOrder;

  /// Fields the open ticket has nothing in, so switching them changes
  /// nothing on screen.
  final Set<String> absent;

  @override
  State<FieldPicker> createState() => _FieldPickerState();
}

/// What the last bulk action replaced, so it can be put back.
typedef _Undo = ({String done, Set<String> hidden, List<String> order});

class _FieldPickerState extends State<FieldPicker> {
  late final Set<String> _hidden = {...widget.hidden};
  late List<String> _order = [...widget.order];
  final _search = TextEditingController();
  _Undo? _undo;
  Timer? _undoExpiry;

  /// The row just switched, which fades in where it lands.
  String? _landed;

  @override
  void dispose() {
    _undoExpiry?.cancel();
    _search.dispose();
    super.dispose();
  }

  List<String> get _arranged => FieldPrefs.arrange(widget.fieldIds, _order);

  void _setHidden(Set<String> hidden) {
    setState(() {
      _hidden
        ..clear()
        ..addAll(hidden);
    });
    widget.onHidden({..._hidden});
  }

  void _saveOrder(List<String> order) {
    setState(() => _order = order);
    widget.onOrder(order);
  }

  /// Keeps the places of fields that other tickets have and this one lacks.
  void _reorder(List<String> visible) =>
      _saveOrder(FieldPrefs.weave(visible, _order));

  void _switch(String id, bool show) {
    _undo = null;
    _landed = id;
    _setHidden(show ? ({..._hidden}..remove(id)) : {..._hidden, id});
  }

  void _remember(String done) {
    _undo = (done: done, hidden: {..._hidden}, order: [..._order]);
    _landed = null;
    _undoExpiry?.cancel();
    // Goes by itself, but not from under someone using a screen reader.
    if (!MediaQuery.accessibleNavigationOf(context)) {
      _undoExpiry = Timer(const Duration(seconds: 6), () {
        setState(() => _undo = null);
      });
    }
  }

  void _setAll(List<String> ids, bool show) {
    _remember(
      '${show ? 'Showing' : 'Hid'} ${ids.length} '
      '${ids.length == 1 ? 'field' : 'fields'}',
    );
    _setHidden(
      show ? ({..._hidden}..removeAll(ids)) : {..._hidden, ...ids},
    );
  }

  void _sortByName() {
    _remember('Sorted A–Z');
    _reorder(
      _arranged
        ..sort(
          (a, b) => FieldPrefs.label(a)
              .toLowerCase()
              .compareTo(FieldPrefs.label(b).toLowerCase()),
        ),
    );
  }

  void _resetOrder() {
    _remember('Order reset');
    _saveOrder([]);
  }

  void _revert() {
    final undo = _undo!;
    _undo = null;
    _setHidden(undo.hidden);
    _saveOrder(undo.order);
  }

  /// Hidden fields keep their places, so one switched back on returns to
  /// where it was.
  void _move(List<String> shown, int from, int to) {
    final moved = [...shown];
    moved.insert(to, moved.removeAt(from));
    final next = moved.iterator;
    _undo = null;
    _reorder([
      for (final id in _arranged)
        _hidden.contains(id) ? id : (next..moveNext()).current,
    ]);
  }

  /// A custom field named like a built-in one needs telling apart.
  String? _note(String id) {
    final twin = FieldPrefs.isCustom(id) &&
        widget.fieldIds.contains(FieldPrefs.label(id));
    final notes = [
      if (twin) 'Custom field',
      if (widget.absent.contains(id)) 'Not on this ticket',
    ];
    return notes.isEmpty ? null : notes.join(' · ');
  }

  Widget _row(List<String> ids, int index, {bool draggable = false}) {
    final id = ids[index];
    final scheme = Theme.of(context).colorScheme;
    final note = _note(id);
    Widget tile = SwitchListTile(
      contentPadding: EdgeInsets.only(left: draggable ? 0 : 16, right: 16),
      title: Text(FieldPrefs.label(id)),
      subtitle: note == null ? null : Text(note),
      value: !_hidden.contains(id),
      onChanged: (show) => _switch(id, show),
    );
    if (draggable) {
      // Side by side, not nested: the handle drags at once, the rest of
      // the row after a long press.
      tile = Row(
        children: [
          ReorderableDragStartListener(
            index: index,
            child: const SizedBox.square(
              dimension: 56,
              child: Icon(Icons.drag_handle),
            ),
          ),
          Expanded(
            child: ReorderableDelayedDragStartListener(
              index: index,
              child: tile,
            ),
          ),
        ],
      );
    }
    final row = Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, groupGap),
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: groupShape(index, ids.length),
        clipBehavior: Clip.antiAlias,
        child: tile,
      ),
    );
    final arriving = id == _landed && !MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      key: ValueKey('$id ${_hidden.contains(id)}'),
      tween: Tween(begin: arriving ? 0 : 1, end: 1),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(opacity: t, child: child),
      child: row,
    );
  }

  Widget _heading(String text) {
    final theme = Theme.of(context);
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
        child: Semantics(
          header: true,
          child: Text(
            text,
            style: theme.textTheme.titleSmall
                ?.copyWith(color: theme.colorScheme.primary),
          ),
        ),
      ),
    );
  }

  Widget _title() {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text('Customise fields', style: text.titleLarge),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Done'),
              ),
            ],
          ),
          const Text('Drag to reorder. Applies to every ticket.'),
        ],
      ),
    );
  }

  /// Looks like the app's other toasts. A real SnackBar would show behind
  /// the sheet.
  Widget _undoBar() {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Material(
          color: theme.snackBarTheme.backgroundColor,
          elevation: 6,
          shape: theme.snackBarTheme.shape,
          child: Padding(
            padding: const EdgeInsets.only(left: 16, right: 8),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      _undo!.done,
                      style: theme.snackBarTheme.contentTextStyle,
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: theme.snackBarTheme.actionTextColor,
                  ),
                  onPressed: _revert,
                  child: const Text('Undo'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final searching = query.isNotEmpty;
    final matches = _arranged
        .where((id) => FieldPrefs.label(id).toLowerCase().contains(query))
        .toList();
    final shown = matches.where((id) => !_hidden.contains(id)).toList();
    final hidden = matches.where(_hidden.contains).toList();
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final which = searching ? 'matches' : 'all';

    return Padding(
      // Keeps the list above the keyboard while searching.
      padding: EdgeInsets.only(bottom: keyboard),
      child: FractionallySizedBox(
        heightFactor: keyboard > 0 ? 1 : 0.9,
        child: Column(
          children: [
            Expanded(
              child: CustomScrollView(
                slivers: [
                  // Makes room for results while the keyboard is up.
                  SliverToBoxAdapter(
                    child: keyboard > 0 ? const SizedBox() : _title(),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: TextField(
                        controller: _search,
                        onChanged: (_) => setState(() {}),
                        decoration: searchDecoration(
                          context,
                          hint: 'Search fields…',
                          suffixIcon: searching
                              ? IconButton(
                                  tooltip: 'Clear search',
                                  icon: const Icon(Icons.close),
                                  onPressed: () => setState(_search.clear),
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                      child: Wrap(
                        children: [
                          if (hidden.isNotEmpty)
                            TextButton(
                              onPressed: () => _setAll(hidden, true),
                              child: Text('Show $which'),
                            ),
                          if (shown.isNotEmpty)
                            TextButton(
                              onPressed: () => _setAll(shown, false),
                              child: Text('Hide $which'),
                            ),
                          // Ordering is about the whole list, not matches.
                          if (!searching) ...[
                            TextButton(
                              onPressed: _sortByName,
                              child: const Text('Sort A–Z'),
                            ),
                            TextButton(
                              onPressed: _order.isEmpty ? null : _resetOrder,
                              child: const Text('Reset order'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (matches.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: Text('No fields match.')),
                      ),
                    ),
                  if (shown.isNotEmpty) ...[
                    _heading('On the ticket'),
                    // Search results are not a place to reorder, so they
                    // offer no drag or screen reader move.
                    if (searching)
                      SliverList.builder(
                        itemCount: shown.length,
                        itemBuilder: (_, i) => _row(shown, i),
                      )
                    else
                      SliverReorderableList(
                        itemCount: shown.length,
                        onReorderItem: (from, to) => _move(shown, from, to),
                        itemBuilder: (_, i) => _row(shown, i, draggable: true),
                      ),
                  ],
                  if (hidden.isNotEmpty) ...[
                    _heading('Hidden'),
                    SliverList.builder(
                      itemCount: hidden.length,
                      itemBuilder: (_, i) => _row(hidden, i),
                    ),
                  ],
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 16 + MediaQuery.paddingOf(context).bottom,
                    ),
                  ),
                ],
              ),
            ),
            if (_undo != null) _undoBar(),
          ],
        ),
      ),
    );
  }
}
