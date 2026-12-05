import 'package:material_ui/material_ui.dart';

import '../security/lbank_credentials_store.dart';
import '../services/lbank_spot_account_service.dart';
import 'lbank_connection_page.dart';

class LbankSpotAccountPage extends StatefulWidget {
  const LbankSpotAccountPage({super.key});

  @override
  State<LbankSpotAccountPage> createState() => _LbankSpotAccountPageState();
}

class _LbankSpotAccountPageState extends State<LbankSpotAccountPage> {
  final _credentials = LbankCredentialsStore();
  final _service = LbankSpotAccountService();

  bool _checking = false;
  bool _hasCredentials = false;
  String? _error;
  LbankSpotAccount? _account;

  @override
  void initState() {
    super.initState();
    _loadCredentials();
  }

  Future<void> _loadCredentials() async {
    final value = await _credentials.hasCredentials();
    if (mounted) setState(() => _hasCredentials = value);
  }

  Future<void> _verify() async {
    setState(() {
      _checking = true;
      _error = null;
      _account = null;
    });
    try {
      final keys = await _credentials.read();
      if (keys == null) {
        throw const LbankSpotException(
          'ابتدا API Key و Secret Key را در صفحه اتصال ذخیره کنید.',
        );
      }
      final account = await _service.fetchAccount(
        apiKey: keys.apiKey,
        secretKey: keys.secretKey,
      );
      if (mounted) setState(() => _account = account);
    } on LbankSpotException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'خطای پیش‌بینی‌نشده در بررسی حساب Spot.');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  void dispose() {
    _service.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final account = _account;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('حساب Spot - LBank')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          account == null ? Icons.cloud_off : Icons.verified,
                          color: account == null ? Colors.orange : Colors.green,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            account == null
                                ? 'اتصال Spot تأیید نشده'
                                : 'حساب Spot با موفقیت تأیید شد',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'این بررسی فقط اطلاعات حساب و موجودی Spot را می‌خواند؛ هیچ سفارش، برداشت یا انتقالی انجام نمی‌شود.',
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _checking || !_hasCredentials ? null : _verify,
                      icon: _checking
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.link),
                      label: Text(
                        _checking ? 'در حال بررسی...' : 'آزمایش اتصال و دریافت موجودی Spot',
                      ),
                    ),
                    if (!_hasCredentials) ...[
                      const SizedBox(height: 8),
                      const Text('ابتدا کلیدهای API را ذخیره کنید.'),
                      OutlinedButton(
                        onPressed: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const LbankConnectionPage(),
                            ),
                          );
                          await _loadCredentials();
                        },
                        child: const Text('مدیریت کلیدهای API'),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(color: Theme.of(context).colorScheme.error),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (account != null) ...[
              const SizedBox(height: 12),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      title: const Text('شناسه حساب'),
                      trailing: Text(account.uid ?? '—'),
                    ),
                    ListTile(
                      title: const Text('معامله Spot'),
                      trailing: Text(account.canTrade ? 'مجاز' : 'غیرفعال'),
                    ),
                    ListTile(
                      title: const Text('واریز'),
                      trailing: Text(account.canDeposit ? 'مجاز' : 'غیرفعال'),
                    ),
                    ListTile(
                      title: const Text('برداشت'),
                      trailing: Text(account.canWithdraw ? 'مجاز' : 'غیرفعال'),
                    ),
                    ListTile(
                      title: const Text('آخرین تأیید'),
                      subtitle: Text(account.verifiedAt.toLocal().toString()),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text('موجودی‌های Spot', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              if (account.balances.isEmpty)
                const Card(
                  child: ListTile(
                    title: Text('فهرست موجودی خالی است'),
                    subtitle: Text('حساب تأیید شد؛ دارایی قابل‌نمایشی برنگشته است.'),
                  ),
                )
              else
                ...account.balances.map(
                  (balance) => Card(
                    child: ListTile(
                      leading: const Icon(Icons.account_balance_wallet_outlined),
                      title: Text(balance.asset),
                      subtitle: Text('قفل‌شده: ${balance.locked}'),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('آزاد: ${balance.free}'),
                          Text('کل: ${balance.total}'),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
