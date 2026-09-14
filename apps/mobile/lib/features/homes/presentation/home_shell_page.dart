import 'package:flutter/material.dart';

import '../../../app/home_scope.dart';
import '../../../l10n/ledger_text.dart';
import '../../assets/presentation/inventory_page.dart';
import '../../expenses/presentation/expenses_page.dart';
import '../../timeline/presentation/timeline_page.dart';
import '../domain/home.dart';
import 'home_dashboard_page.dart';

enum HomeTab { home, assets, timeline, expenses }

/// One home in the «دفتر البيت» layout: a bottom bar over the dashboard, the
/// appliances, the timeline and the expenses. A tab is built the first time it
/// is opened, so opening a home does not load four screens at once.
class HomeShellPage extends StatefulWidget {
  const HomeShellPage({required this.scope, super.key});

  final HomeScope scope;

  @override
  State<HomeShellPage> createState() => _HomeShellPageState();
}

class _HomeShellPageState extends State<HomeShellPage> {
  HomeTab _tab = HomeTab.home;
  final Set<HomeTab> _opened = {HomeTab.home};

  /// A viewer reads neither the household ledger nor its history.
  List<HomeTab> get _tabs => [
    HomeTab.home,
    HomeTab.assets,
    if (widget.scope.home.role != HomeRole.viewer &&
        widget.scope.timeline != null)
      HomeTab.timeline,
    if (widget.scope.home.role != HomeRole.viewer) HomeTab.expenses,
  ];

  void _open(HomeTab tab) {
    if (!_tabs.contains(tab)) return;
    setState(() {
      _tab = tab;
      _opened.add(tab);
    });
  }

  Widget _page(HomeTab tab) => switch (tab) {
    HomeTab.home => HomeDashboardPage(scope: widget.scope, onOpenTab: _open),
    HomeTab.assets => InventoryPage(scope: widget.scope, embedded: true),
    HomeTab.timeline => TimelinePage(scope: widget.scope, embedded: true),
    HomeTab.expenses => ExpensesPage(scope: widget.scope, embedded: true),
  };

  @override
  Widget build(BuildContext context) {
    final tabs = _tabs;
    final index = tabs.indexOf(_tab).clamp(0, tabs.length - 1);
    return Scaffold(
      body: IndexedStack(
        index: index,
        children: [
          for (final tab in tabs)
            _opened.contains(tab) ? _page(tab) : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => _open(tabs[i]),
        destinations: [
          for (final tab in tabs)
            switch (tab) {
              HomeTab.home => const NavigationDestination(
                key: Key('tab-home'),
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: LedgerText.tabHome,
              ),
              HomeTab.assets => const NavigationDestination(
                key: Key('tab-assets'),
                icon: Icon(Icons.grid_view_outlined),
                selectedIcon: Icon(Icons.grid_view),
                label: LedgerText.tabAssets,
              ),
              HomeTab.timeline => const NavigationDestination(
                key: Key('tab-timeline'),
                icon: Icon(Icons.history),
                label: LedgerText.tabTimeline,
              ),
              HomeTab.expenses => const NavigationDestination(
                key: Key('tab-expenses'),
                icon: Icon(Icons.account_balance_wallet_outlined),
                selectedIcon: Icon(Icons.account_balance_wallet),
                label: LedgerText.tabExpenses,
              ),
            },
        ],
      ),
    );
  }
}
