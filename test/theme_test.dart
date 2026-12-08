import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jira_mobile/models/issue.dart';
import 'package:jira_mobile/services/theme_prefs.dart';

String _initials(String name) =>
    JiraUser(accountId: '', displayName: name).initials;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('initials skip bracketed suffixes', () {
    expect(_initials('Sam Tan (Vendor)'), 'ST');
    expect(_initials('Sam (SSG)'), 'S');
    expect(_initials('Sam Tan [X] - Contractor'), 'SC');
    expect(_initials('(bot)'), '?');
  });

  test('the theme is dark until chosen, then remembered', () async {
    FlutterSecureStorage.setMockInitialValues({});
    await ThemePrefs.load();
    expect(ThemePrefs.mode.value, ThemeMode.dark);

    await ThemePrefs.save(ThemeMode.light);
    ThemePrefs.mode.value = ThemeMode.dark;
    await ThemePrefs.load();
    expect(ThemePrefs.mode.value, ThemeMode.light);
  });
}
