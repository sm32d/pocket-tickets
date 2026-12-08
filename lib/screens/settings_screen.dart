import 'package:flutter/material.dart';

import '../services/jira_api_service.dart';
import '../services/theme_prefs.dart';
import '../theme.dart';
import 'onboarding_screen.dart';

/// Settings: connection status, mock / live toggle, sign out.
///
/// Signing out deletes the saved API token from secure storage.
/// Switching from mock to live requires a saved token — otherwise the
/// user is sent to the sign-in form to re-enter all three fields.

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.service,
    required this.visible,
    required this.onSignedOut,
    required this.onModeChanged,
    required this.onConnectJira,
  });

  final JiraApiService service;

  /// Whether this tab is showing. The token is checked each time it is.
  final bool visible;
  final VoidCallback onSignedOut;
  final VoidCallback onModeChanged;

  /// Opens the sign-in form, for leaving sample mode with no saved token.
  final VoidCallback onConnectJira;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  String? _message;
  bool _checking = false;
  JiraApiException? _problem;

  @override
  void didUpdateWidget(SettingsScreen old) {
    super.didUpdateWidget(old);
    if (widget.visible && !old.visible) _verify();
  }

  Future<void> _verify() async {
    if (widget.service.isMock || _checking) return;
    setState(() => _checking = true);
    JiraApiException? problem;
    try {
      await widget.service.checkConnection();
    } on JiraApiException catch (e) {
      problem = e;
    }
    if (mounted) {
      setState(() {
        _checking = false;
        _problem = problem;
      });
    }
  }

  Future<void> _toggleMock(bool useSampleData) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (!useSampleData && !await widget.service.hasSavedToken()) {
        widget.onConnectJira();
        return;
      }
      await widget.service.setMockMode(useSampleData);
      widget.onModeChanged();
      _verify();
    } on JiraApiException catch (e) {
      setState(() => _message = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'This deletes the saved API token from this device. '
          'You will need to enter your site URL, email and token again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.service.signOut();
      widget.onSignedOut();
    }
  }

  void _showIntro() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => OnboardingScreen(
          onDone: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }

  Widget _status(ColorScheme scheme) {
    final (Widget icon, String text) = widget.service.isMock
        ? (const Icon(Icons.info_outline, size: 18), 'Not using your Jira')
        : _checking
            ? (
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                'Checking…'
              )
            : _problem != null
                ? (
                    Icon(Icons.error, size: 18, color: scheme.error),
                    _problem!.message
                  )
                : (
                    Icon(
                      Icons.check_circle,
                      size: 18,
                      color: SignalColors.of(context).done.primary,
                    ),
                    'Connected'
                  );
    return Row(
      children: [icon, const SizedBox(width: 8), Expanded(child: Text(text))],
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = widget.service;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            margin: const EdgeInsets.only(bottom: groupGap),
            shape: RoundedRectangleBorder(borderRadius: groupShape(0, 3)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Connection',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  _Row(
                      label: 'Mode',
                      value:
                          service.isMock ? 'Sample data' : 'Live Jira Cloud'),
                  const SizedBox(height: 8),
                  _Row(label: 'Site', value: service.siteUrl),
                  const SizedBox(height: 8),
                  _Row(label: 'Email', value: service.email),
                  const SizedBox(height: 8),
                  _status(scheme),
                  if (_problem?.statusCode == 401 && !service.isMock)
                    TextButton(
                      onPressed: widget.onConnectJira,
                      child: const Text('Sign in again'),
                    ),
                ],
              ),
            ),
          ),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(borderRadius: groupShape(1, 3)),
            child: SwitchListTile(
              title: const Text('Use sample data'),
              subtitle: const Text('Turn off to use your own Jira.'),
              value: service.isMock,
              onChanged: _busy ? null : _toggleMock,
            ),
          ),
          Card(
            margin: const EdgeInsets.only(top: groupGap),
            shape: RoundedRectangleBorder(borderRadius: groupShape(2, 3)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Theme',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  ValueListenableBuilder<ThemeMode>(
                    valueListenable: ThemePrefs.mode,
                    builder: (context, mode, _) => SegmentedButton<ThemeMode>(
                      segments: const [
                        ButtonSegment(
                          value: ThemeMode.dark,
                          label: Text('Dark'),
                        ),
                        ButtonSegment(
                          value: ThemeMode.light,
                          label: Text('Light'),
                        ),
                        ButtonSegment(
                          value: ThemeMode.system,
                          label: Text('System'),
                        ),
                      ],
                      selected: {mode},
                      onSelectionChanged: (chosen) =>
                          ThemePrefs.save(chosen.single),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_message != null) ...[
            const SizedBox(height: 8),
            Text(_message!, style: TextStyle(color: scheme.error)),
          ],
          const SizedBox(height: 16),
          const Text(
            'About',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          const Text(
            'Pocket Tickets 0.1.0 is an unofficial app for Jira Cloud. It is not '
            'affiliated with or endorsed by Atlassian.\n\n'
            'Your API token is kept in secure storage on this device and sent '
            'only to your own Jira site.',
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _showIntro,
              icon: const Icon(Icons.play_circle_outline),
              label: const Text('Show the intro again'),
            ),
          ),
          const SizedBox(height: 16),
          // Quiet by design: it is rarely wanted, and it asks first.
          OutlinedButton.icon(
            onPressed: _signOut,
            icon: const Icon(Icons.logout_outlined),
            label: const Text('Sign out / clear token'),
            style: OutlinedButton.styleFrom(
              foregroundColor: scheme.error,
              minimumSize: const Size(64, 56),
              side: BorderSide(color: scheme.outlineVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: MediaQuery.textScalerOf(context).scale(64),
          child: Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(child: Text(value)),
      ],
    );
  }
}
