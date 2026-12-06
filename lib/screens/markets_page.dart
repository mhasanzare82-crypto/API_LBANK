import 'package:material_ui/material_ui.dart';
import '../services/lbank_futures_market_service.dart';

class MarketsPage extends StatefulWidget {
  const MarketsPage({super.key});

  @override
  State<MarketsPage> createState() => _MarketsPageState();
}

class _MarketsPageState extends State<MarketsPage> {
  final LbankFuturesMarketService _service = LbankFuturesMarketService();
  LbankFutureInstrument? _instrument;
  bool _loading = false;
  String? _error;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _probe();
  }

  Future<void> _probe() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
      _completed = false;
      _instrument = null;
    });
    try {
      // Exactly one request: GET /pub/instrument?productGroup=SwapU.
      // No marketData, account, or order endpoint is called in this test.
      final result = await _service.fetchBtcUsdtPerpetual();
      if (!mounted) return;
      setState(() {
        _instrument = result;
        _completed = true;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _service.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('آزمایش نماد Perpetual'),
        actions: [
          IconButton(
            onPressed: _loading ? null : _probe,
            icon: const Icon(Icons.refresh),
            tooltip: 'تکرار آزمایش',
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('نماد مورد آزمایش', style: TextStyle(fontSize: 16)),
              const SizedBox(height: 8),
              const Text(
                'BTCUSDT.P',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),
              if (_loading) ...[
                const CircularProgressIndicator(),
                const SizedBox(height: 12),
                const Text('در حال درخواست از فهرست عمومی قراردادهای LBank...'),
              ] else if (_error != null) ...[
                const Text('درخواست با خطا مواجه شد.'),
                const SizedBox(height: 8),
                SelectableText(_error!, textAlign: TextAlign.center),
              ] else if (_completed && _instrument != null) ...[
                const Icon(Icons.check_circle, color: Colors.green, size: 36),
                const SizedBox(height: 8),
                const Text('نماد در پاسخ LBank پیدا شد.'),
                const SizedBox(height: 8),
                Text('نماد خام API: ${_instrument!.symbol}'),
                Text('نماد نمایشی برنامه: ${_instrument!.displaySymbol}'),
                Text('نام قرارداد: ${_instrument!.name}'),
                Text('حداقل حجم: ${_instrument!.minOrderVolume}'),
                Text('گام قیمت: ${_instrument!.priceTick}'),
              ] else if (_completed) ...[
                const Icon(Icons.search_off, size: 36),
                const SizedBox(height: 8),
                const Text(
                  'درخواست موفق بود، اما BTCUSDT در فهرست قراردادهای SwapU پیدا نشد.',
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _loading ? null : _probe,
                child: const Text('اجرای دوباره آزمایش'),
              ),
              const SizedBox(height: 12),
              const Text(
                'این آزمایش فقط اطلاعات عمومی قرارداد را می‌خواند و هیچ درخواست حساب یا سفارشی ارسال نمی‌کند.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
