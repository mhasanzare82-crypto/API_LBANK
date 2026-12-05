import 'package:material_ui/material_ui.dart';
class ActiveOrdersPage extends StatelessWidget {
  const ActiveOrdersPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('سفارش‌های فعال')), body: const Center(child: Padding(padding: EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.pending_actions, size: 48), SizedBox(height: 16), Text('سفارشی برای نمایش دریافت نشده', style: TextStyle(fontWeight: FontWeight.bold)), SizedBox(height: 8), Text('فهرست سفارش‌ها پس از پیاده‌سازی و تأیید endpoint خصوصی V2 نمایش داده می‌شود.', textAlign: TextAlign.center)]))));
}
