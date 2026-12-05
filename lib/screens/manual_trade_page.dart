import 'package:material_ui/material_ui.dart';
import '../services/lbank_futures_market_service.dart';
import '../services/lbank_order_preflight.dart';
import '../services/lbank_trading_settings.dart';

class ManualTradePage extends StatefulWidget {
  const ManualTradePage({super.key});
  @override
  State<ManualTradePage> createState() => _ManualTradePageState();
}
class _ManualTradePageState extends State<ManualTradePage> {
  final _market = LbankFuturesMarketService();
  final _quantity = TextEditingController();
  List<LbankFutureInstrument> _instruments = [];
  String? _symbol; LbankOrderSide _side = LbankOrderSide.openLong;
  bool _loading = false; String? _message;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async { setState(() => _loading = true); try { final v = await _market.fetchActiveUsdtContracts(); if (mounted) setState(() { _instruments = v; _symbol = v.any((e) => e.symbol == 'BTCUSDT') ? 'BTCUSDT' : v.first.symbol; }); } catch (e) { if (mounted) setState(() => _message = 'دریافت مشخصات قرارداد ناموفق بود: $e'); } finally { if (mounted) setState(() => _loading = false); } }
  @override
  void dispose() { _market.close(); _quantity.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('ثبت معامله دستی')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('پیش‌نمایش سفارش', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text('این صفحه در حال حاضر فقط پیش‌نمایش و اعتبارسنجی محلی می‌سازد. ارسال سفارش واقعی تا تأیید قرارداد خصوصی V2 غیرفعال است.'),
        const SizedBox(height: 12),
        if (_loading) const LinearProgressIndicator() else if (_instruments.isNotEmpty) DropdownButtonFormField<String>(initialValue: _symbol, decoration: const InputDecoration(labelText: 'نماد'), items: _instruments.map((e) => DropdownMenuItem(value: e.symbol, child: Text(e.symbol))).toList(), onChanged: (v) => setState(() => _symbol = v)),
        const SizedBox(height: 12),
        DropdownButtonFormField<LbankOrderSide>(initialValue: _side, decoration: const InputDecoration(labelText: 'جهت معامله'), items: const [
          DropdownMenuItem(value: LbankOrderSide.openLong, child: Text('باز کردن Long')),
          DropdownMenuItem(value: LbankOrderSide.openShort, child: Text('باز کردن Short')),
          DropdownMenuItem(value: LbankOrderSide.closeLong, child: Text('بستن Long')),
          DropdownMenuItem(value: LbankOrderSide.closeShort, child: Text('بستن Short')),
        ], onChanged: (v) { if (v != null) setState(() => _side = v); }),
        const SizedBox(height: 12),
        TextField(controller: _quantity, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'حجم قرارداد', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: _loading || _symbol == null ? null : _preview, icon: const Icon(Icons.fact_check_outlined), label: const Text('اعتبارسنجی و پیش‌نمایش')),
        if (_message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_message!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      ]))),
      const SizedBox(height: 12),
      const Card(child: Padding(padding: EdgeInsets.all(14), child: Text('کنترل‌های اهرم، مارجین، قیمت Limit و حد سود/ضرر پس از دریافت متادیتای معتبر و تأیید قرارداد API به سفارش متصل می‌شوند. هیچ سفارش واقعی از این صفحه ارسال نمی‌شود.'))),
    ]));
  void _preview() {
    try {
      final instrument = _instruments.firstWhere((e) => e.symbol == _symbol);
      final preview = const LbankOrderPreflight().buildPreview(instrument: instrument, side: _side, quantityText: _quantity.text, settings: const LbankTradingSettings());
      setState(() => _message = 'پیش‌نمایش محلی معتبر است: ${preview.symbol} • ${preview.side.name} • حجم ${preview.quantity} • اهرم ${preview.leverage}x. این سفارش ارسال نشده است.');
    } catch (e) { setState(() => _message = 'اعتبارسنجی ناموفق: $e'); }
  }
}
