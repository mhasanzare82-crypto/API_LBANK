import 'package:material_ui/material_ui.dart';
class PositionsPage extends StatelessWidget {
  const PositionsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('موقعیت‌های باز')), body: const _EmptyPage(icon: Icons.account_balance_wallet_outlined, title: 'اطلاعات موقعیت‌ها در دسترس نیست', detail: 'برای نمایش موقعیت‌های واقعی، ابتدا احراز هویت خصوصی Futures باید تکمیل شود. هیچ داده آزمایشی به‌عنوان موجودی یا موقعیت واقعی نمایش داده نمی‌شود.'));
}
class _EmptyPage extends StatelessWidget {
  const _EmptyPage({required this.icon, required this.title, required this.detail});
  final IconData icon; final String title, detail;
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 48, color: Theme.of(context).colorScheme.secondary), const SizedBox(height: 16), Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center), const SizedBox(height: 8), Text(detail, textAlign: TextAlign.center)])));
}
