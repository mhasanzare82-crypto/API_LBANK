import 'package:material_ui/material_ui.dart';
import '../services/lbank_trading_settings.dart';
import 'lbank_connection_page.dart';
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}
class _SettingsPageState extends State<SettingsPage> {
  final _store = LbankTradingSettingsStore();
  LbankTradingSettings _settings = const LbankTradingSettings();
  bool _loaded = false, _tradingLocked = true;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async { final s = await _store.load(); if (mounted) setState(() { _settings = s; _loaded = true; }); }
  Future<void> _save(LbankTradingSettings s) async { setState(() => _settings = s); await _store.save(s); }
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('تنظیمات و امنیت')), body: ListView(padding: const EdgeInsets.all(16), children: [
    Card(child: Column(children: [
      ListTile(title: const Text('حداکثر اهرم پیش‌فرض'), subtitle: const Text('ترجیح محلی؛ تا زمان اتصال API به صرافی اعمال نمی‌شود'), trailing: Text('${_settings.leverage}x')),
      if (_loaded) Slider(value: _settings.leverage.toDouble(), min: 1, max: 125, divisions: 124, onChanged: (v) => _save(_settings.copyWith(leverage: v.round()))),
      const Divider(height: 1),
      SwitchListTile(title: const Text('قفل ارسال سفارش'), subtitle: const Text('در نسخه فعلی ارسال سفارش غیرفعال است'), value: _tradingLocked, onChanged: (v) => setState(() => _tradingLocked = v)),
      const Divider(height: 1),
      ListTile(leading: const Icon(Icons.key), title: const Text('مدیریت API'), trailing: const Icon(Icons.chevron_left), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LbankConnectionPage()))),
    ])),
    const SizedBox(height: 12),
    const Card(child: Padding(padding: EdgeInsets.all(14), child: Text('امنیت: مجوز برداشت و انتقال دارایی را برای API فعال نکنید. کلیدها فقط در حافظه امن دستگاه نگهداری می‌شوند. قفل معاملاتی در این نسخه صرفاً وضعیت رابط کاربری است و جایگزین محدودیت سمت صرافی نیست.'))),
  ]));
}
