import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Light, dark or the phone's setting. Dark until the user chooses.
class ThemePrefs {
  static const _key = 'theme_mode';
  static const _storage = FlutterSecureStorage();

  static final mode = ValueNotifier(ThemeMode.dark);

  static Future<void> load() async {
    final saved = await _storage.read(key: _key);
    mode.value = ThemeMode.values.asNameMap()[saved] ?? ThemeMode.dark;
  }

  static Future<void> save(ThemeMode chosen) async {
    mode.value = chosen;
    await _storage.write(key: _key, value: chosen.name);
  }
}
