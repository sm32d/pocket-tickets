import 'package:material_ui/material_ui.dart';

import '../services/device_files.dart';
import '../services/jira_api_service.dart';
import '../services/theme_prefs.dart';
import '../theme.dart';
import '../widgets/open_from.dart';
import 'onboarding_screen.dart';

/// Settings: account, theme and about.
///
/// Signing out deletes the saved API token from secure storage. In sample
/// mode with no saved token there is no account to show, only the way to
/// connect one.

/// Must match `version` in pubspec.yaml; a test checks that it does.
const appVersion = '0.7.0';

const _helpPage = 'https://ptix.sume.uk/help/';
const _tokenPage =
    'https://id.atlassian.com/manage-profile/security/api-tokens';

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

  /// Opens the sign-in form.
  final VoidCallback onConnectJira;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  String? _message;
  bool _checking = false;
  bool _hasToken = false;
  JiraApiException? _problem;

  @override
  void initState() {
    super.initState();
    _readToken();
    // Coming back from sign-in can open straight onto this tab.
    if (widget.visible) _verify();
  }

  @override
  void didUpdateWidget(SettingsScreen old) {
    super.didUpdateWidget(old);
    if (widget.visible && !old.visible) _verify();
  }

  Future<void> _readToken() async {
    final saved = await widget.service.hasSavedToken();
    if (mounted) setState(() => _hasToken = saved);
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

  Future<void> _setSample(bool useSampleData) async {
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
      await _readToken();
      widget.onModeChanged();
      _verify();
    } on JiraApiException catch (e) {
      setState(() => _message = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showOpenFromDialog<bool>(
      context: context,
      builder: (context) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        Widget gone(IconData icon, String text) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(icon, size: 20, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 16),
                  Expanded(child: Text(text)),
                ],
              ),
            );
        return AlertDialog(
          icon: const Icon(Icons.logout),
          title: const Text('Sign out?'),
          scrollable: true,
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Removed from this phone:',
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 8),
              gone(Icons.key_outlined, 'Your API token'),
              gone(Icons.history,
                  'Saved tickets, pins, recent searches and unposted comments'),
              gone(Icons.tune,
                  'Field choices, inbox preferences, read states and opened files'),
              const SizedBox(height: 16),
              Text(
                'Signing in again needs your site URL, email and token. '
                'The token stays valid in Jira until you revoke it.',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            // Destructive, so it takes the error colours.
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.error,
                foregroundColor: scheme.onError,
              ),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Sign out'),
            ),
          ],
        );
      },
    );
    if (confirmed == true) await _leave();
  }

  Future<void> _leave() async {
    await widget.service.signOut();
    widget.onSignedOut();
  }

  Future<void> _open(String url) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await openWebPage(url)) {
      messenger.showSnackBar(SnackBar(content: Text('Could not open $url')));
    }
  }

  void _showIntro() {
    Navigator.of(context).push(
      OpenFromRoute<void>(
        origin: OpenOrigin.takeRectOrTouch(),
        radius: 16,
        builder: (context) => OnboardingScreen(
          onDone: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }

  Widget _status(ColorScheme scheme) {
    final (Widget icon, String text) = _checking
        ? (
            const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            'Checking…'
          )
        : _problem != null
            ? (Icon(Icons.error, color: scheme.error), _problem!.message)
            : (
                Icon(
                  Icons.check_circle,
                  color: SignalColors.of(context).done.primary,
                ),
                'Connected'
              );
    return Semantics(
      liveRegion: true,
      child: Row(
        children: [
          icon,
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.titleMedium),
          ),
        ],
      ),
    );
  }

  /// The top of the account group: what the app is connected to.
  List<Widget> _connection(ThemeData theme) {
    final service = widget.service;
    final scheme = theme.colorScheme;
    if (service.isMock) {
      return [
        Text('Sample tickets', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          _hasToken
              ? 'Nothing here comes from or goes to Jira. Your sign-in is '
                  'still saved.'
              : 'Nothing here comes from or goes to Jira.',
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : () => _setSample(false),
          child: Text(_hasToken ? 'Back to your Jira' : 'Connect your Jira'),
        ),
      ];
    }
    return [
      _status(scheme),
      const SizedBox(height: 12),
      _Row(label: 'Site', value: service.siteUrl),
      const SizedBox(height: 8),
      _Row(label: 'Email', value: service.email),
      if (_problem != null && !_checking) ...[
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: _problem!.statusCode == 401
              ? TextButton(
                  onPressed: widget.onConnectJira,
                  child: const Text('Sign in again'),
                )
              : TextButton(onPressed: _verify, child: const Text('Retry')),
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isMock = widget.service.isMock;
    // With no token there is nothing to sign out of.
    final canSignOut = !isMock || _hasToken;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          const _Heading('Account'),
          _Group(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ..._connection(theme),
                    if (_message != null) ...[
                      const SizedBox(height: 8),
                      Text(_message!, style: TextStyle(color: scheme.error)),
                    ],
                  ],
                ),
              ),
              if (!isMock)
                ListTile(
                  leading: const Icon(Icons.science_outlined),
                  title: const Text('Try sample tickets'),
                  subtitle: const Text('Until you close the app'),
                  enabled: !_busy,
                  onTap: () => _setSample(true),
                ),
              ListTile(
                leading: const Icon(Icons.logout_outlined),
                title: Text(canSignOut ? 'Sign out' : 'Leave sample data'),
                iconColor: canSignOut ? scheme.error : null,
                textColor: canSignOut ? scheme.error : null,
                onTap: canSignOut ? _signOut : _leave,
              ),
            ],
          ),
          const _Heading('Theme'),
          ValueListenableBuilder<ThemeMode>(
            valueListenable: ThemePrefs.mode,
            builder: (context, mode, _) => SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('System')),
                ButtonSegment(value: ThemeMode.light, label: Text('Light')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Dark')),
              ],
              selected: {mode},
              onSelectionChanged: (chosen) => ThemePrefs.save(chosen.single),
            ),
          ),
          const _Heading('About'),
          _Group(
            children: [
              ListTile(
                leading: const Icon(Icons.help_outline),
                title: const Text('Help & Support'),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => _open(_helpPage),
              ),
              ListTile(
                leading: const Icon(Icons.key_outlined),
                title: const Text('Manage API tokens'),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => _open(_tokenPage),
              ),
              ListTile(
                leading: const Icon(Icons.play_circle_outline),
                title: const Text('Show the intro again'),
                onTap: _showIntro,
              ),
              ListTile(
                leading: const Icon(Icons.gavel_outlined),
                title: const Text('Terms of use'),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => _open(termsPage),
              ),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: const Text('Privacy policy'),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => _open(privacyPage),
              ),
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: const Text('Open source licences'),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'Pocket Tickets',
                  applicationVersion: appVersion,
                  applicationLegalese: 'Licensed under the GNU GPL v3.0.',
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(
              'Pocket Tickets $appVersion is a third-party app for Jira Cloud. '
              'It is not affiliated with or endorsed by Atlassian.\n\n'
              'Your API token is kept in secure storage on this device and '
              'sent only to your own Jira site.',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: theme.textTheme.titleSmall
              ?.copyWith(color: theme.colorScheme.primary),
        ),
      ),
    );
  }
}

/// Rows that belong together, joined into one grouped list.
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, child) in children.indexed)
          Card(
            margin: EdgeInsets.only(top: index == 0 ? 0 : groupGap),
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: groupShape(index, children.length),
            ),
            child: child,
          ),
      ],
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
