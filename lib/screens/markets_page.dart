import 'package:material_ui/material_ui.dart';
import '../services/lbank_futures_market_service.dart';

class MarketsPage extends StatefulWidget {
  const MarketsPage({super.key});
  @override
  State<MarketsPage> createState() => _MarketsPageState();
}
class _MarketsPageState extends State<MarketsPage> {
  final _service = LbankFuturesMarketService();
  final _search = TextEditingController();
  List<LbankFutureInstrument> _items = [];
  bool _loading = false; String? _error;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try { final result = await _service.fetchActiveUsdtContracts(); if (mounted) setState(() => _items = result); }
    catch (e) { if (mounted) setState(() => _error = e.toString()); }
    finally { if (mounted) setState(() => _loading = false); }
  }
  @override
  void dispose() { _search.dispose(); _service.close(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final q = _search.text.trim().toUpperCase();
    final shown = _items.where((e) => e.symbol.contains(q) || e.name.toUpperCase().contains(q)).toList();
    return Scaffold(appBar: AppBar(title: const Text('بازار Futures'), actions: [IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh))]),
      body: Column(children: [
        Padding(padding: const EdgeInsets.all(12), child: TextField(controller: _search, onChanged: (_) => setState(() {}), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'جست‌وجوی نماد', border: OutlineInputBorder())),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null) Padding(padding: const EdgeInsets.all(16), child: Column(children: [Text('خطا در دریافت بازار: $_error'), TextButton(onPressed: _load, child: const Text('تلاش دوباره'))])),
        Expanded(child: shown.isEmpty && !_loading ? const Center(child: Text('نمادی برای نمایش وجود ندارد.')) : ListView.separated(itemCount: shown.length, separatorBuilder: (_, __) => const Divider(height: 1), itemBuilder: (_, i) { final item = shown[i]; return ListTile(leading: const CircleAvatar(child: Icon(Icons.currency_exchange)), title: Text(item.symbol), subtitle: Text('حداقل حجم: ${item.minOrderVolume}  •  گام حجم: ${item.volumeTick}'), trailing: const Icon(Icons.chevron_left), onTap: () => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('نماد ${item.symbol} انتخاب شد؛ داده قیمت زنده هنوز به این صفحه متصل نیست.')))); })),
      ]),
    );
  }
}
