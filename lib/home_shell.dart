import 'package:flutter/material.dart';
import 'leads_screen.dart';
import 'sync_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        // IndexedStack keeps scroll position and search when switching tabs.
        body: IndexedStack(index: _tab, children: const [LeadsScreen(), SyncScreen()]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.people_alt_outlined), label: 'Leads'),
            NavigationDestination(icon: Icon(Icons.sync), label: 'Sync Center'),
          ],
        ),
      );
}
