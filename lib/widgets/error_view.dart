import 'package:material_ui/material_ui.dart';

import '../services/jira_api_service.dart';

/// A failed load, with the way out: sign in again if the token is the
/// problem, otherwise retry.
class ErrorView extends StatelessWidget {
  const ErrorView({
    super.key,
    required this.error,
    required this.onRetry,
    required this.onSignIn,
  });

  final JiraApiException error;
  final VoidCallback onRetry;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    final expired = error.statusCode == 401;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(error.message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: expired ? onSignIn : onRetry,
              child: Text(expired ? 'Sign in again' : 'Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

/// The last row of a list that has another page.
class LoadMore extends StatelessWidget {
  const LoadMore({
    super.key,
    required this.busy,
    required this.onPressed,
    this.label = 'Load more tickets',
  });

  final bool busy;
  final VoidCallback onPressed;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: busy
            ? const LoadingIndicator.contained()
            : TextButton(
                onPressed: onPressed,
                child: Text(label),
              ),
      ),
    );
  }
}
