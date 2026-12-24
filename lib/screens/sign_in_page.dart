import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../services/device_files.dart';
import '../services/jira_api_service.dart';
import '../widgets/onboarding_stage.dart';

/// The last step of the onboarding: Jira site URL, email and API token.
///
/// No SSO / OAuth flow. The token is stored via flutter_secure_storage
/// inside JiraApiService, never in plain text and never logged.
class SignInPage extends StatefulWidget {
  const SignInPage({
    super.key,
    required this.service,
    required this.onConnected,
    this.onSample,
    required this.onBack,
  });

  final JiraApiService service;

  /// Signed in; the rect is the button that did it.
  final ValueChanged<Rect> onConnected;

  /// Opens the sample tickets instead. Null when there is an app to go
  /// back to.
  final ValueChanged<Rect>? onSample;

  /// To the introduction, or to the app this was opened from.
  final VoidCallback onBack;

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage>
    with SingleTickerProviderStateMixin {
  final _siteController = TextEditingController();
  final _emailController = TextEditingController();
  final _tokenController = TextEditingController();
  final _connectButton = GlobalKey();
  late final _drop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  bool _started = false;
  bool _obscureToken = true;
  bool _busy = false;
  String? _error;

  static const _tokenPage =
      'https://id.atlassian.com/manage-profile/security/api-tokens';

  @override
  void initState() {
    super.initState();
    // Signing in again: only the token needs retyping.
    if (!widget.service.isMock) {
      _siteController.text = widget.service.siteUrl;
      _emailController.text = widget.service.email;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    MediaQuery.disableAnimationsOf(context) ? _drop.value = 1 : _drop.forward();
  }

  @override
  void dispose() {
    _siteController.dispose();
    _emailController.dispose();
    _tokenController.dispose();
    _drop.dispose();
    super.dispose();
  }

  Future<void> _open(String url) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await openWebPage(url)) {
      messenger.showSnackBar(
        SnackBar(content: Text('Open this in a browser: $url')),
      );
    }
  }

  static Rect _rectOf(BuildContext context) {
    final box = context.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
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
        useSampleData: false,
      );
      if (!mounted) return;
      // Lets a password manager offer to save the details.
      TextInput.finishAutofillContext();
      widget.onConnected(_rectOf(_connectButton.currentContext!));
    } on JiraApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not connect. Check your details and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.colorScheme.onSurfaceVariant;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    tooltip: 'Back',
                    icon: const Icon(Icons.arrow_back),
                    onPressed: widget.onBack,
                  ),
                ),
                // The ticket from the introduction, back in its pocket.
                SizedBox(
                  height: 168,
                  child: ExcludeSemantics(
                    child: FittedBox(
                      child: AnimatedBuilder(
                        animation: _drop,
                        builder: (context, _) => OnboardingStage(
                          position: 0,
                          intro: _drop.value,
                          pulse: 0,
                          typing: 0,
                          status: 0,
                          onMove: () {},
                        ),
                      ),
                    ),
                  ),
                ),
                Semantics(
                  header: true,
                  child: Text(
                    'Connect to Jira',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Enter your site, email and an API token.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(color: quiet),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _siteController,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.url],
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
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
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
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => _busy ? null : _connect(),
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
                    onPressed: () => _open(_tokenPage),
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: const Text('Create an API token'),
                  ),
                ),
                Text(
                  'Check the site address. Your token is sent there and '
                  'stored securely on this device. Make sure your '
                  'organisation allows third-party apps.',
                  style: theme.textTheme.bodySmall?.copyWith(color: quiet),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  'By connecting to Jira, you agree to the Terms of use.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(color: quiet),
                ),
                // Wraps to two lines where large text needs it.
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    TextButton(
                      onPressed: () => _open(termsPage),
                      child: const Text('Terms of use'),
                    ),
                    TextButton(
                      onPressed: () => _open(privacyPage),
                      child: const Text('Privacy policy'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                FilledButton(
                  key: _connectButton,
                  onPressed: _busy ? null : _connect,
                  child: _busy
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Connect'),
                ),
                if (widget.onSample != null) ...[
                  const SizedBox(height: 4),
                  Builder(
                    builder: (context) => TextButton(
                      onPressed: _busy
                          ? null
                          : () => widget.onSample!(_rectOf(context)),
                      child: const Text('Try sample tickets'),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  'Third-party app. Not affiliated with or endorsed by Atlassian.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(color: quiet),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
