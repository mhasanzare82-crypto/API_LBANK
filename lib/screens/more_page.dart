import 'package:material_ui/material_ui.dart';
import 'active_orders_page.dart';
import 'trade_history_page.dart';
import 'settings_page.dart';
import 'lbank_connection_page.dart';
import 'futures_diagnostic_page.dart';
class MorePage extends StatelessWidget {
  const MorePage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('بخش‌های بیشتر')), body: ListView(padding: const EdgeInsets.all(12), children: [
    _Entry(icon: Icons.link, title: 'اتصال حساب LBank', subtitle: 'ورود و ذخیره امن API', page: const LbankConnectionPage()),
    _Entry(icon: Icons.health_and_safety_outlined, title: 'آزمایش تشخیصی Futures', subtitle: 'بررسی شبکه، API عمومی و اتصال خصوصی با گزارش خطا', page: const FuturesDiagnosticPage()),
    _Entry(icon: Icons.pending_actions, title: 'سفارش‌های فعال', subtitle: 'مشاهده و لغو سفارش‌ها', page: const ActiveOrdersPage()),
    _Entry(icon: Icons.history, title: 'تاریخچه معاملات', subtitle: 'سفارش‌ها و اجراهای قبلی', page: const TradeHistoryPage()),
    _Entry(icon: Icons.settings_outlined, title: 'تنظیمات و امنیت', subtitle: 'ترجیحات و محافظت معاملاتی', page: const SettingsPage()),
  ]));
}
class _Entry extends StatelessWidget {
  const _Entry({required this.icon, required this.title, required this.subtitle, required this.page});
  final IconData icon; final String title, subtitle; final Widget page;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(leading: Icon(icon), title: Text(title), subtitle: Text(subtitle), trailing: const Icon(Icons.chevron_left), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page))));
}
