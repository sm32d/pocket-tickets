import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jira_mobile/models/issue.dart';
import 'package:jira_mobile/services/theme_prefs.dart';
import 'package:jira_mobile/theme.dart';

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

  test('system colours are used as given, for each brightness', () {
    const system = {
      'primary_light': 0xFF9C0054,
      'primary_dark': 0xFFFFB0CA,
      'surface_dark': 0xFF260B1C,
    };
    final dark = expressiveTheme(Brightness.dark, system).colorScheme;
    expect(dark.primary, const Color(0xFFFFB0CA));
    expect(dark.surface, const Color(0xFF260B1C));
    expect(dark.inversePrimary, const Color(0xFF9C0054));

    final light = expressiveTheme(Brightness.light, system).colorScheme;
    expect(light.primary, const Color(0xFF9C0054));
  });

  test('system bars are see-through, with icons to suit the theme', () {
    final dark = systemBars(Brightness.dark);
    expect(dark.systemNavigationBarColor, Colors.transparent);
    expect(dark.systemNavigationBarContrastEnforced, isTrue);
    expect(
      systemBars(Brightness.dark, shaded: false)
          .systemNavigationBarContrastEnforced,
      isFalse,
    );
    expect(dark.systemNavigationBarIconBrightness, Brightness.light);
    expect(
      systemBars(Brightness.light).systemNavigationBarIconBrightness,
      Brightness.dark,
    );
  });

  test('the theme follows the system until chosen, then remembered', () async {
    FlutterSecureStorage.setMockInitialValues({});
    await ThemePrefs.load();
    expect(ThemePrefs.mode.value, ThemeMode.system);

    await ThemePrefs.save(ThemeMode.light);
    ThemePrefs.mode.value = ThemeMode.dark;
    await ThemePrefs.load();
    expect(ThemePrefs.mode.value, ThemeMode.light);
  });
}
