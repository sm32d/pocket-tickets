import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/device_files.dart';
import '../services/jira_api_service.dart';

/// Connect screen — exactly three fields:
/// Jira site URL, email, API token. Plus the sample-data toggle.
///
/// No SSO / OAuth flow. The token is stored via flutter_secure_storage
/// inside JiraApiService, never in plain text and never logged.

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({
    super.key,
    required this.service,
    required this.onConnected,
    this.startWithSampleData = true,
  });

  final JiraApiService service;
  final VoidCallback onConnected;

  /// False when the user leaves sample mode to sign in.
  final bool startWithSampleData;

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _siteController = TextEditingController();
  final _emailController = TextEditingController();
  final _tokenController = TextEditingController();
  late bool _useSampleData = widget.startWithSampleData;
  bool _obscureToken = true;
  bool _busy = false;
  String? _error;

  static const _tokenPage =
      'https://id.atlassian.com/manage-profile/security/api-tokens';

  @override
  void initState() {
    super.initState();
    // Signing in again: only the token needs retyping.
    if (!widget.startWithSampleData && !widget.service.isMock) {
      _siteController.text = widget.service.siteUrl;
      _emailController.text = widget.service.email;
    }
  }

  Future<void> _createToken() async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await openWebPage(_tokenPage)) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Open this in a browser: $_tokenPage')),
      );
    }
  }

  @override
  void dispose() {
    _siteController.dispose();
    _emailController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.connect(
        siteUrl: _siteController.text,
        email: _emailController.text,
        apiToken: _tokenController.text,
        useSampleData: _useSampleData,
      );
      if (mounted) widget.onConnected();
    } on JiraApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = 'Could not connect: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // No app bar here to set the status bar icons for the theme.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Theme.of(context).brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: _form(context),
    );
  }

  Widget _form(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 32),
              Icon(
                Icons.view_kanban_outlined,
                size: 56,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'Jira Mobile',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                'Your tickets, on your phone.\nSign in with an API token.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 32),
              Card(
                margin: EdgeInsets.zero,
                clipBehavior: Clip.antiAlias,
                child: SwitchListTile(
                  title: const Text('Use sample data'),
                  subtitle: const Text(
                    'Try the app with 8 clearly-labelled sample tickets. '
                    'No credentials needed.',
                  ),
                  value: _useSampleData,
                  onChanged: (value) => setState(() {
                    _useSampleData = value;
                    _error = null;
                  }),
                ),
              ),
              const SizedBox(height: 16),
              if (!_useSampleData) ...[
                TextField(
                  controller: _siteController,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Jira site URL',
                    hintText: 'https://your-site.atlassian.net',
                    prefixIcon: Icon(Icons.link_outlined),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Email',
                    hintText: 'you@company.com',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _tokenController,
                  obscureText: _obscureToken,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: 'API token',
                    hintText: 'Paste your token',
                    prefixIcon: const Icon(Icons.key_outlined),
                    suffixIcon: IconButton(
                      tooltip: _obscureToken ? 'Show token' : 'Hide token',
                      icon: Icon(
                        _obscureToken
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                      onPressed: () =>
                          setState(() => _obscureToken = !_obscureToken),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _createToken,
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: const Text('Create an API token'),
                  ),
                ),
                Text(
                  'Your token is stored in secure storage on this device '
                  'only. It is never sent anywhere except your own Jira '
                  'site.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _busy ? null : _connect,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          _useSampleData
                              ? 'Open sample tickets'
                              : 'Connect to Jira',
                          style: const TextStyle(fontSize: 16),
                        ),
                ),
              ),
              if (_useSampleData) ...[
                const SizedBox(height: 12),
                Text(
                  'Sample mode shows made-up WEB / OPS / SUP tickets so you '
                  'can judge the UI first. Switch to live in Settings '
                  'when you are ready — you will need your real site URL, '
                  'email and API token.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Text(
                'Unofficial app. Not affiliated with or endorsed by Atlassian.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
