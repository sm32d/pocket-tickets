import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Which ticket sections the user has switched off, and the order they
/// want them in. Saved on the device.
///
/// Hidden ids are stored rather than shown ones, so a field the user has
/// never seen appears until they choose to hide it.
class FieldPrefs {
  static const _hiddenKey = 'hidden_ticket_fields';
  static const _orderKey = 'ticket_field_order';
  static const _tipKey = 'field_tip_seen:v1';
  static const _storage = FlutterSecureStorage();
  static const _customPrefix = 'custom:';

  /// Id for a custom field. Names are shared across a site's tickets, and
  /// the prefix keeps one called "Labels" apart from the built-in section.
  static String custom(String name) => '$_customPrefix$name';

  static bool isCustom(String id) => id.startsWith(_customPrefix);

  static String label(String id) =>
      isCustom(id) ? id.substring(_customPrefix.length) : id;

  /// Ids for one ticket, in the order used until the user changes it.
  static List<String> defaultOrder(Iterable<String> customNames) => [
        'People',
        'Due date',
        'Labels',
        ...{for (final name in customNames) custom(name)},
        'Description',
        'Subtasks',
        'Linked issues',
        'Attachments',
        'Comments',
      ];

  /// [ids] in the user's [saved] order. Ids they have not arranged yet stay
  /// next to their default neighbours.
  static List<String> arrange(List<String> ids, List<String> saved) =>
      weave(saved.where(ids.contains).toList(), ids);

  /// [base] plus anything in [extra] that it lacks, each placed after the
  /// item it follows in [extra].
  static List<String> weave(List<String> base, List<String> extra) {
    final result = [...base];
    var after = 0;
    for (final id in extra) {
      final found = result.indexOf(id);
      if (found >= 0) {
        after = found + 1;
      } else {
        result.insert(after++, id);
      }
    }
    return result;
  }

  static Future<Set<String>> load() async => (await _read(_hiddenKey)).toSet();

  static Future<void> save(Set<String> hidden) =>
      _write(_hiddenKey, hidden.toList());

  /// Whether the card offering to choose fields has been dealt with. It is
  /// shown once, and again after signing out.
  static Future<bool> tipSeen() async =>
      await _storage.read(key: _tipKey) != null;

  static Future<void> markTipSeen() =>
      _storage.write(key: _tipKey, value: 'yes');

  static Future<void> resetTip() => _storage.delete(key: _tipKey);

  static Future<List<String>> loadOrder() => _read(_orderKey);

  static Future<void> saveOrder(List<String> order) => _write(_orderKey, order);

  /// Drops custom field names, which belong to the site being signed out of.
  /// Choices about the built-in fields stay.
  static Future<void> forgetCustom() async {
    await save((await load()).where((id) => !isCustom(id)).toSet());
    await saveOrder([
      for (final id in await loadOrder())
        if (!isCustom(id)) id,
    ]);
  }

  static Future<List<String>> _read(String key) async {
    try {
      final saved = await _storage.read(key: key);
      return saved == null ? [] : List<String>.from(jsonDecode(saved) as List);
    } catch (_) {
      return [];
    }
  }

  static Future<void> _write(String key, List<String> ids) =>
      _storage.write(key: key, value: jsonEncode(ids));
}
