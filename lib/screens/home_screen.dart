import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../services/jira_api_service.dart';
import '../theme.dart';
import '../widgets/open_from.dart';
import 'inbox_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';
import 'tickets_screen.dart';
import 'ticket_detail_screen.dart';

/// Bottom navigation shell: My Tickets, Inbox, Search, Settings.
/// [onSignedOut] sends the user back to Connect; [onModeChanged]
/// rebuilds so the mock / live badge updates everywhere.

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.service,
    required this.onSignedOut,
    required this.onConnectJira,
    this.initialTab = 0,
    this.onTabChanged,
  });

  final JiraApiService service;
  final VoidCallback onSignedOut;
  final VoidCallback onConnectJira;

  /// The tab to open on, so backing out of sign-in returns to the same one.
  final int initialTab;
  final ValueChanged<int>? onTabChanged;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  static const _links = MethodChannel('jira_mobile/links');
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _links.setMethodCallHandler((call) async {
      if (call.method == 'ready') await _takeLink();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _takeLink();
    });
  }

  Future<void> _takeLink() async {
    try {
      final text = await _links.invokeMethod<String>('take');
      if (!mounted || text == null) return;
      final request = ++_request;
      final service = widget.service;
      final connection = service.connection;
      final key = service.linkedKey(text);
      if (key == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('Choose a ticket link from your connected Jira site.')));
        return;
      }
      final issue = await service.fetchIssue(key);
      if (!mounted || request != _request || connection != service.connection) {
        return;
      }
      if (service.isMock && issue.key != key) {
        throw const JiraApiException('No matching sample ticket.');
      }
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => TicketDetailScreen(
              service: service,
              issueKey: issue.key,
              initialIssue: issue,
              onSignIn: widget.onConnectJira)));
    } on MissingPluginException {
      // Widget tests have no Android activity.
    } on JiraApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  String _unread = '';
  late int _index = widget.initialTab;

  /// Runs each time a tab is chosen: the new page settles in.
  late final _settle = AnimationController(
    vsync: this,
    duration: Motion.quick,
    value: 1,
  );

  @override
  void dispose() {
    _links.setMethodCallHandler(null);
    _settle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      // Keyed by mode: switching drops the other mode's tickets.
      TicketsScreen(
        key: ValueKey('tickets-${widget.service.isMock}'),
        service: widget.service,
        onSignIn: widget.onConnectJira,
      ),
      InboxScreen(
        key: ValueKey('inbox-${widget.service.isMock}'),
        service: widget.service,
        onSignIn: widget.onConnectJira,
        visible: _index == 1,
        onUnread: (count, more) {
          final label = count == 0 ? '' : '$count${more ? "+" : ""}';
          if (mounted && label != _unread) setState(() => _unread = label);
        },
      ),
      SearchScreen(
        key: ValueKey('search-${widget.service.isMock}'),
        service: widget.service,
        onSignIn: widget.onConnectJira,
      ),
      SettingsScreen(
        service: widget.service,
        visible: _index == 3,
        onSignedOut: widget.onSignedOut,
        onModeChanged: () => setState(() {
          _unread = '';
        }),
        onConnectJira: widget.onConnectJira,
      ),
    ];
    // The navigation bar is behind the system buttons here, so no shading.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemBars(Theme.of(context).brightness, shaded: false),
      child: Scaffold(
        body: AnimatedBuilder(
          animation: _settle,
          child: IndexedStack(index: _index, children: pages),
          builder: (context, child) {
            final t = Motion.sheetCurve.transform(_settle.value);
            return Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, 16 * (1 - t)),
                child: child,
              ),
            );
          },
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (index) {
            widget.onTabChanged?.call(index);
            if (index != _index && !stillOf(context)) _settle.forward(from: 0);
            setState(() => _index = index);
          },
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.assignment_outlined),
              selectedIcon: Icon(Icons.assignment),
              label: 'My Tickets',
            ),
            NavigationDestination(
              icon: Badge(
                  label: Text(_unread),
                  isLabelVisible: _unread.isNotEmpty,
                  child: const Icon(Icons.inbox_outlined)),
              selectedIcon: Badge(
                  label: Text(_unread),
                  isLabelVisible: _unread.isNotEmpty,
                  child: const Icon(Icons.inbox)),
              label: 'Inbox',
            ),
            const NavigationDestination(
              icon: Icon(Icons.search_outlined),
              selectedIcon: Icon(Icons.search),
              label: 'Search',
            ),
            const NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
