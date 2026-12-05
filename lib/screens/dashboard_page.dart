import 'package:material_ui/material_ui.dart';

import 'lbank_account_verification_page.dart';
import 'lbank_connection_page.dart';
import 'lbank_spot_account_page.dart';
import 'markets_page.dart';
import 'manual_trade_page.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('داشبورد LBank Futures')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.verified_user_outlined, color: Colors.orange),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'وضعیت اتصال حساب',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'برای تأیید اتصال، درخواست خصوصی امضاشده ارسال و اطلاعات واقعی حساب Futures دریافت می‌شود.',
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const LbankAccountVerificationPage(),
                        ),
                      ),
                      icon: const Icon(Icons.link),
                      label: const Text('آزمایش اتصال و دریافت موجودی'),
                    ),
                    TextButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const LbankConnectionPage(),
                        ),
                      ),
                      icon: const Icon(Icons.key),
                      label: const Text('مدیریت API Key و Secret Key'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            const _MetricTile(
              title: 'موجودی Futures',
              value: '—',
              subtitle: 'پس از تأیید موفق حساب نمایش داده می‌شود',
              icon: Icons.account_balance_wallet_outlined,
            ),
            const _MetricTile(
              title: 'مارجین آزاد',
              value: '—',
              subtitle: 'تا دریافت فیلد معتبر از پاسخ صرافی خالی می‌ماند',
              icon: Icons.pie_chart_outline,
            ),
            const _MetricTile(
              title: 'سود و زیان شناور',
              value: '—',
              subtitle: 'اطلاعات خصوصی هنوز دریافت نشده است',
              icon: Icons.trending_up,
            ),
            const _MetricTile(
              title: 'موقعیت‌های باز',
              value: '—',
              subtitle: 'پس از پیاده‌سازی endpoint مربوطه',
              icon: Icons.view_list_outlined,
            ),
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.show_chart),
                    title: const Text('مشاهده بازار'),
                    subtitle: const Text('فهرست قراردادهای عمومی'),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const MarketsPage()),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.account_balance_wallet_outlined),
                    title: const Text('حساب Spot'),
                    subtitle: const Text('اتصال خصوصی و موجودی واقعی دارایی‌ها'),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const LbankSpotAccountPage(),
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.swap_horiz),
                    title: const Text('معامله دستی'),
                    subtitle: const Text('آماده‌سازی پیش‌نمایش سفارش'),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ManualTradePage(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: Icon(icon),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: Text(
            value,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
      );
}
