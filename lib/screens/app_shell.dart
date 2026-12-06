import 'package:material_ui/material_ui.dart';
import 'dashboard_page.dart';
import 'markets_page.dart';
import 'manual_trade_page.dart';
import 'positions_page.dart';
import 'more_page.dart';
import 'futures_demo_page.dart';

class LbankAppShell extends StatefulWidget {
  const LbankAppShell({super.key});
  @override
  State<LbankAppShell> createState() => _LbankAppShellState();
}
class _LbankAppShellState extends State<LbankAppShell> {
  int _index = 0;
  late final List<Widget> _pages = const [
    DashboardPage(), MarketsPage(), ManualTradePage(), FuturesDemoPage(),
    PositionsPage(), MorePage(),
  ];
  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      body: SafeArea(child: IndexedStack(index: _index, children: _pages)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'داشبورد'),
          NavigationDestination(icon: Icon(Icons.show_chart), label: 'بازار'),
          NavigationDestination(icon: Icon(Icons.swap_vert_circle_outlined), selectedIcon: Icon(Icons.swap_vert_circle), label: 'معامله واقعی'),
          NavigationDestination(icon: Icon(Icons.science_outlined), selectedIcon: Icon(Icons.science), label: 'دمو'),
          NavigationDestination(icon: Icon(Icons.account_balance_wallet_outlined), selectedIcon: Icon(Icons.account_balance_wallet), label: 'موقعیت‌ها'),
          NavigationDestination(icon: Icon(Icons.menu), label: 'بیشتر'),
        ],
      ),
    ),
  );
}
