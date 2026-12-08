import 'package:flutter/material.dart';

import 'screens/connect_screen.dart';
import 'screens/home_screen.dart';
import 'services/jira_api_service.dart';
import 'services/theme_prefs.dart';
import 'theme.dart';

void main() {
  runApp(const JiraMobileApp());
}

/// Root widget. Material 3, dark unless the user picks otherwise.
/// Tries to restore a saved live session on startup; otherwise shows
/// the Connect screen. Mock sessions are never persisted.

class JiraMobileApp extends StatefulWidget {
  const JiraMobileApp({super.key});

  @override
  State<JiraMobileApp> createState() => _JiraMobileAppState();
}

class _JiraMobileAppState extends State<JiraMobileApp>
    with WidgetsBindingObserver {
  final JiraApiService _service = JiraApiService();
  bool _connected = false;
  bool _checkingSavedSession = true;
  bool _signingIn = false; // left sample mode to enter real details
  Color? _wallpaper;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _readWallpaper();
    ThemePrefs.load();
    _restoreSession();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // The wallpaper may have changed while the app was in the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _readWallpaper();
  }

  Future<void> _readWallpaper() async {
    final color = await wallpaperColor();
    if (mounted && color != _wallpaper) setState(() => _wallpaper = color);
  }

  Future<void> _restoreSession() async {
    final restored = await _service.restoreSavedSession();
    if (mounted) {
      setState(() {
        _connected = restored;
        _checkingSavedSession = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemePrefs.mode,
      builder: (context, mode, home) => MaterialApp(
        title: 'Jira Mobile',
        debugShowCheckedModeBanner: false,
        themeMode: mode,
        theme: expressiveTheme(Brightness.light, _wallpaper),
        darkTheme: expressiveTheme(Brightness.dark, _wallpaper),
        home: home,
      ),
      child: _checkingSavedSession
          ? const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            )
          : _connected
              ? HomeScreen(
                  service: _service,
                  onSignedOut: () => setState(() => _connected = false),
                  onConnectJira: () => setState(() {
                    _connected = false;
                    _signingIn = true;
                  }),
                )
              : ConnectScreen(
                  service: _service,
                  startWithSampleData: !_signingIn,
                  onConnected: () => setState(() {
                    _connected = true;
                    _signingIn = false;
                  }),
                ),
    );
  }
}
