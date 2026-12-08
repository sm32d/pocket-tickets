import 'package:flutter/material.dart';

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
  });

  /// Fields available on the open ticket, in default order.
  final List<String> fieldIds;
  final Set<String> hidden;
  final List<String> order;
  final ValueChanged<Set<String>> onHidden;
  final ValueChanged<List<String>> onOrder;

  @override
  State<FieldPicker> createState() => _FieldPickerState();
}

class _FieldPickerState extends State<FieldPicker> {
  late final Set<String> _hidden = {...widget.hidden};
  late List<String> _order = [...widget.order];
  String _query = '';

  List<String> get _arranged => FieldPrefs.arrange(widget.fieldIds, _order);

  void _set(Iterable<String> ids, bool show) {
    setState(() => show ? _hidden.removeAll(ids) : _hidden.addAll(ids));
    widget.onHidden({..._hidden});
  }

  void _saveOrder(List<String> order) {
    setState(() => _order = order);
    widget.onOrder(order);
  }

  /// Keeps the places of fields that other tickets have and this one lacks.
  void _reorder(List<String> visible) =>
      _saveOrder(FieldPrefs.weave(visible, _order));

  void _sortByName() {
    _reorder(
      _arranged
        ..sort(
          (a, b) => FieldPrefs.label(a)
              .toLowerCase()
              .compareTo(FieldPrefs.label(b).toLowerCase()),
        ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final searching = query.isNotEmpty;
    final matches = _arranged
        .where((id) => FieldPrefs.label(id).toLowerCase().contains(query))
        .toList();
    // Switched-on fields first, in ticket order; hidden ones below.
    final shown = matches.where((id) => !_hidden.contains(id)).toList();
    final ids = [...shown, ...matches.where(_hidden.contains)];
    final anyShown = shown.isNotEmpty;

    return Padding(
      // Keeps the list above the keyboard while searching.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.9,
        child: Column(
          children: [
            const ListTile(
              title: Text(
                'Fields to show',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text('Drag to reorder. Applies to every ticket.'),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                onChanged: (value) => setState(() => _query = value),
                decoration: searchDecoration(context, hint: 'Search fields…'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Wrap(
                children: [
                  TextButton(
                    onPressed: ids.isEmpty ? null : () => _set(ids, !anyShown),
                    child: Text(
                      '${anyShown ? 'Hide' : 'Show'} '
                      '${searching ? 'matches' : 'all'}',
                    ),
                  ),
                  TextButton(
                    onPressed: _sortByName,
                    child: const Text('Sort A–Z'),
                  ),
                  TextButton(
                    onPressed: _order.isEmpty ? null : () => _saveOrder([]),
                    child: const Text('Reset order'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ids.isEmpty
                  ? const Center(child: Text('No fields match.'))
                  : ReorderableListView.builder(
                      buildDefaultDragHandles: false,
                      itemCount: ids.length,
                      onReorderItem: (from, to) {
                        final moved = [...ids];
                        moved.insert(to, moved.removeAt(from));
                        // Hidden fields keep their places, so one switched
                        // back on returns to where it was.
                        final next =
                            moved.where((id) => !_hidden.contains(id)).iterator;
                        _reorder([
                          for (final id in _arranged)
                            _hidden.contains(id)
                                ? id
                                : (next..moveNext()).current,
                        ]);
                      },
                      itemBuilder: (context, index) {
                        final id = ids[index];
                        return SwitchListTile(
                          key: ValueKey(id),
                          // Dragging within search results would be unclear.
                          // Hidden fields have no place on the ticket to move.
                          secondary: searching || _hidden.contains(id)
                              ? const SizedBox(width: 24)
                              : ReorderableDragStartListener(
                                  index: index,
                                  child: const Icon(Icons.drag_handle),
                                ),
                          title: Text(FieldPrefs.label(id)),
                          subtitle: FieldPrefs.isCustom(id)
                              ? const Text('Custom field')
                              : null,
                          value: !_hidden.contains(id),
                          onChanged: (show) => _set([id], show),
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
