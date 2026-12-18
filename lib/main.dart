import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'screens/home_screen.dart';
import 'screens/onboarding_screen.dart';
import 'services/jira_api_service.dart';
import 'services/onboarding_prefs.dart';
import 'services/theme_prefs.dart';
import 'theme.dart';
import 'widgets/open_from.dart';
import 'widgets/screen_reveal.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Android 15 does this by itself; older versions need asking.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const JiraMobileApp());
}

/// Root widget. Material 3, following the phone's theme unless the user picks.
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
  int _tab = 0; // kept while the sign-in form covers the app
  Rect? _leftFrom; // the introduction button that was pressed
  Map<String, int>? _systemColors;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    OpenOrigin.listen();
    _readSystemColors();
    ThemePrefs.load();
    _restoreSession();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // The wallpaper or theme style may have changed while in the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _readSystemColors();
  }

  @override
  void didHaveMemoryPressure() => _service.trimMemory();

  Future<void> _readSystemColors() async {
    final colors = await systemColors();
    if (mounted && !mapEquals(colors, _systemColors)) {
      setState(() => _systemColors = colors);
    }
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
      _tab = 0;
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
      return const Scaffold(body: Center(child: LoadingIndicator.contained()));
    }
    if (_connected) {
      return HomeScreen(
        service: _service,
        initialTab: _tab,
        onTabChanged: (tab) => _tab = tab,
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
        _tab = 0; // freshly signed in: show the tickets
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
        theme: expressiveTheme(Brightness.light, _systemColors),
        darkTheme: expressiveTheme(Brightness.dark, _systemColors),
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: systemBars(Theme.of(context).brightness),
          child: child!,
        ),
        home: home,
      ),
      child: ScreenReveal(takeOrigin: _takeOrigin, child: _home()),
    );
  }
}
