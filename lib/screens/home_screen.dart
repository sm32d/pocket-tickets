import 'package:flutter/material.dart';

import '../services/jira_api_service.dart';
import 'search_screen.dart';
import 'settings_screen.dart';
import 'tickets_screen.dart';

/// Bottom navigation shell: My Tickets, Search, Settings.
/// [onSignedOut] sends the user back to Connect; [onModeChanged]
/// rebuilds so the mock / live badge updates everywhere.

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.service,
    required this.onSignedOut,
    required this.onConnectJira,
  });

  final JiraApiService service;
  final VoidCallback onSignedOut;
  final VoidCallback onConnectJira;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      // Keyed by mode: switching drops the other mode's tickets.
      TicketsScreen(
        key: ValueKey('tickets-${widget.service.isMock}'),
        service: widget.service,
        onSignIn: widget.onConnectJira,
      ),
      SearchScreen(
        key: ValueKey('search-${widget.service.isMock}'),
        service: widget.service,
        onSignIn: widget.onConnectJira,
      ),
      SettingsScreen(
        service: widget.service,
        visible: _index == 2,
        onSignedOut: widget.onSignedOut,
        onModeChanged: () => setState(() {}),
        onConnectJira: widget.onConnectJira,
      ),
    ];
    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment),
            label: 'My Tickets',
          ),
          NavigationDestination(
            icon: Icon(Icons.search_outlined),
            selectedIcon: Icon(Icons.search),
            label: 'Search',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
