import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Whether the introduction has been shown. It is shown once, and again
/// after signing out.
class OnboardingPrefs {
  // Bump the number to show a rewritten introduction again.
  static const _key = 'onboarding_seen:v1';
  static const _storage = FlutterSecureStorage();

  static Future<bool> seen() async => await _storage.read(key: _key) != null;

  static Future<void> markSeen() => _storage.write(key: _key, value: 'yes');

  static Future<void> reset() => _storage.delete(key: _key);
}
