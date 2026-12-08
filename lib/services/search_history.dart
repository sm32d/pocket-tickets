import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// One past search, and whether it was JQL.
typedef PastSearch = ({String query, bool jql});

/// The last few searches, newest first. Kept in secure storage, as a query
/// can name people and projects, and cleared on sign out.
class SearchHistory {
  static const _key = 'recent_searches';
  static const _storage = FlutterSecureStorage();
  static const _limit = 6;

  static Future<List<PastSearch>> load() async {
    final saved = await _storage.read(key: _key);
    if (saved == null) return [];
    try {
      return [
        for (final item in jsonDecode(saved) as List)
          (query: item['q'] as String, jql: item['jql'] == true),
      ];
    } catch (_) {
      return []; // damaged: start again
    }
  }

  static Future<List<PastSearch>> add(PastSearch search) async {
    final list = [
      search,
      ...(await load()).where((past) => past != search),
    ].take(_limit).toList();
    await _storage.write(
      key: _key,
      value: jsonEncode([
        for (final past in list) {'q': past.query, 'jql': past.jql},
      ]),
    );
    return list;
  }

  static Future<void> clear() => _storage.delete(key: _key);
}
