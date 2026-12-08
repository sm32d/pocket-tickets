import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'services/jira_api_service.dart';
import 'services/onboarding_prefs.dart';
import 'services/theme_prefs.dart';
import 'theme.dart';
import 'widgets/screen_reveal.dart';

void main() {
  runApp(const JiraMobileApp());
}

/// Root widget. Material 3, dark unless the user picks otherwise.
/// Tries to restore a saved live session on startup; otherwise shows the
/// onboarding, which ends in the sign-in form and is skipped to once seen.
/// Signing out brings it all back. Mock sessions are never persisted.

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
  bool _introSeen = false;
  Rect? _leftFrom; // the introduction button that was pressed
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
    final seen = !restored && await OnboardingPrefs.seen();
    if (mounted) {
      setState(() {
        _introSeen = seen;
        _connected = restored;
        _checkingSavedSession = false;
      });
    }
  }

  void _signedOut() {
    OnboardingPrefs.reset();
    setState(() {
      _connected = false;
      _signingIn = false;
      _introSeen = false;
    });
  }

  Rect? _takeOrigin() {
    final origin = _leftFrom;
    _leftFrom = null;
    return origin;
  }

  Future<void> _trySample() async {
    await _service.connect(
      siteUrl: '',
      email: '',
      apiToken: '',
      useSampleData: true,
    );
    if (!mounted) return;
    OnboardingPrefs.markSeen();
    setState(() => _connected = true);
  }

  Widget _home() {
    if (_checkingSavedSession) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_connected) {
      return HomeScreen(
        service: _service,
        onSignedOut: _signedOut,
        onConnectJira: () => setState(() {
          _connected = false;
          _signingIn = true;
        }),
      );
    }
    return OnboardingScreen(
      service: _service,
      startAtSignIn: _signingIn || _introSeen,
      onReachedSignIn: OnboardingPrefs.markSeen,
      onSample: _trySample,
      onLeaveFrom: (button) => _leftFrom = button,
      onCancel: _signingIn
          ? () => setState(() {
                _connected = true;
                _signingIn = false;
              })
          : null,
      onConnected: () => setState(() {
        OnboardingPrefs.markSeen();
        _connected = true;
        _signingIn = false;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemePrefs.mode,
      builder: (context, mode, home) => MaterialApp(
        title: 'Pocket Tickets',
        debugShowCheckedModeBanner: false,
        themeMode: mode,
        theme: expressiveTheme(Brightness.light, _wallpaper),
        darkTheme: expressiveTheme(Brightness.dark, _wallpaper),
        home: home,
      ),
      child: ScreenReveal(takeOrigin: _takeOrigin, child: _home()),
    );
  }
}
