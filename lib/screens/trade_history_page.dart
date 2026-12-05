import 'package:material_ui/material_ui.dart';
class TradeHistoryPage extends StatelessWidget {
  const TradeHistoryPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('تاریخچه معاملات')), body: const Center(child: Padding(padding: EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.history, size: 48), SizedBox(height: 16), Text('تاریخچه هنوز متصل نشده است', style: TextStyle(fontWeight: FontWeight.bold)), SizedBox(height: 8), Text('سوابق سفارش و اجرا پس از تأیید API خصوصی دریافت می‌شوند. اطلاعات ساختگی نمایش داده نمی‌شود.', textAlign: TextAlign.center)]))));
}
