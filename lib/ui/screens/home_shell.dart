import 'package:material_ui/material_ui.dart';

import '../../state/app_controller.dart';
import '../widgets/add_edit_transaction_sheet.dart';
import 'insights_screen.dart';
import 'overview_screen.dart';
import 'settings_screen.dart';
import 'sms_hub_screen.dart';
import 'transactions_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.controller});

  final AppController controller;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  static const _titles = [
    'Paisa Pulse',
    'Transactions',
    'Insights',
    'SMS Hub',
    'Settings',
  ];

  void _setTab(int index) => setState(() => _selectedIndex = index);

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;

    if (ctrl.isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final pages = [
      OverviewScreen(controller: ctrl, onNavigateTab: _setTab),
      TransactionsScreen(controller: ctrl),
      InsightsScreen(controller: ctrl),
      SmsHubScreen(controller: ctrl),
      SettingsScreen(controller: ctrl),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_selectedIndex]),
        actions: [
          if (_selectedIndex == 0 || _selectedIndex == 1)
            IconButton(
              tooltip: 'SMS Hub',
              icon: const Icon(Icons.sms_outlined),
              onPressed: () => _setTab(3),
            ),
        ],
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: pages,
      ),
      floatingActionButton: (_selectedIndex == 0 || _selectedIndex == 1)
          ? FloatingActionButton.extended(
              onPressed: () => showAddEditTransactionSheet(
                context,
                controller: ctrl,
              ),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _setTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded),
            label: 'Ledger',
          ),
          NavigationDestination(
            icon: Icon(Icons.insights_outlined),
            selectedIcon: Icon(Icons.insights_rounded),
            label: 'Insights',
          ),
          NavigationDestination(
            icon: Icon(Icons.sms_outlined),
            selectedIcon: Icon(Icons.sms_rounded),
            label: 'SMS Hub',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
