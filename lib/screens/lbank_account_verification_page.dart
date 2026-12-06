import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../security/lbank_credentials_store.dart';
import '../services/lbank_futures_account_service.dart';
import 'lbank_connection_page.dart';

class LbankAccountVerificationPage extends StatefulWidget {
  const LbankAccountVerificationPage({super.key});

  @override
  State<LbankAccountVerificationPage> createState() =>
      _LbankAccountVerificationPageState();
}

class _LbankAccountVerificationPageState
    extends State<LbankAccountVerificationPage> {
  final _credentials = LbankCredentialsStore();
  final _accountService = LbankFuturesAccountService();

  bool _checking = false;
  bool _hasCredentials = false;
  String? _error;
  LbankAccountException? _accountError;
  LbankFuturesAccount? _account;

  @override
  void initState() {
    super.initState();
    _loadCredentials();
  }

  Future<void> _loadCredentials() async {
    final saved = await _credentials.hasCredentials();
    if (!mounted) return;
    setState(() => _hasCredentials = saved);
  }

  Future<void> _verify() async {
    setState(() {
      _checking = true;
      _error = null;
      _accountError = null;
      _account = null;
    });
    try {
      final keys = await _credentials.read();
      if (keys == null) {
        throw const LbankAccountException(
          'ابتدا API Key و Secret Key را در صفحه اتصال ذخیره کنید.',
          kind: LbankAccountFailure.missingCredentials,
        );
      }
      final account = await _accountService.testConnection(
        apiKey: keys.apiKey,
        secretKey: keys.secretKey,
      );
      if (!mounted) return;
      setState(() => _account = account);
    } on LbankAccountException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _accountError = error;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'خطای پیش‌بینی‌نشده هنگام بررسی حساب رخ داد.');
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  void dispose() {
    _accountService.close();
    super.dispose();
  }

  String _displayValue(dynamic value) {
    if (value == null) return '—';
    if (value is Map || value is List) {
      return const JsonEncoder.withIndent('  ').convert(value);
    }
    return value.toString();
  }

  @override
  Widget build(BuildContext context) {
    final account = _account;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('تأیید اتصال حساب Futures')),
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
                          account == null
                              ? Icons.cloud_off
                              : Icons.verified,
                          color: account == null
                              ? Theme.of(context).colorScheme.outline
                              : Colors.green,
                          size: 30,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            account == null
                                ? 'اتصال حساب تأیید نشده'
                                : 'اتصال خصوصی حساب تأیید شد',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'این آزمایش فقط درخواست خواندن اطلاعات حساب SwapU با دارایی USDT را ارسال می‌کند. هیچ سفارش یا انتقالی انجام نمی‌شود.',
                    ),
                    const SizedBox(height: 14),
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
                        _checking ? 'در حال بررسی حساب...' : 'آزمایش اتصال واقعی',
                      ),
                    ),
                    if (!_hasCredentials) ...[
                      const SizedBox(height: 10),
                      const Text(
                        'کلید API ذخیره‌شده‌ای پیدا نشد.',
                        style: TextStyle(color: Colors.orange),
                      ),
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
                        child: const Text('رفتن به صفحه ذخیره کلیدها'),
                      ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    if (_accountError != null &&
                        (_accountError!.httpStatus != null ||
                            _accountError!.contentType != null ||
                            _accountError!.responsePreview != null ||
                            _accountError!.server != null ||
                            _accountError!.cfRay != null)) ...[
                      const SizedBox(height: 12),
                      const Divider(),
                      Text(
                        'جزئیات تشخیصی پاسخ سرور',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      if (_accountError!.stage != null)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('مرحله درخواست'),
                          subtitle: Text(_accountError!.stage!),
                        ),
                      if (_accountError!.httpStatus != null)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('وضعیت HTTP'),
                          subtitle: Text(_accountError!.httpStatus.toString()),
                        ),
                      if (_accountError!.contentType != null)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Content-Type'),
                          subtitle: SelectableText(_accountError!.contentType!),
                        ),
                      if (_accountError!.server != null)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Server'),
                          subtitle: SelectableText(_accountError!.server!),
                        ),
                      if (_accountError!.cfRay != null)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('شناسه CF-Ray'),
                          subtitle: SelectableText(_accountError!.cfRay!),
                        ),
                      if (_accountError!.responsePreview != null &&
                          _accountError!.responsePreview!.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        const Text('خلاصه پاسخ سرور (بدون تگ‌های HTML):'),
                        SelectableText(_accountError!.responsePreview!),
                      ],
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
                      leading: const Icon(Icons.account_balance_wallet),
                      title: const Text('دارایی درخواست‌شده'),
                      trailing: Text(account.asset ?? 'USDT'),
                    ),
                    if (account.totalBalance != null)
                      ListTile(
                        title: const Text('موجودی کل'),
                        trailing: Text(account.totalBalance!),
                      ),
                    if (account.availableBalance != null)
                      ListTile(
                        title: const Text('موجودی قابل‌استفاده'),
                        trailing: Text(account.availableBalance!),
                      ),
                    ListTile(
                      leading: const Icon(Icons.check_circle_outline),
                      title: const Text('زمان آخرین تأیید'),
                      subtitle: Text(account.verifiedAt.toLocal().toString()),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'اطلاعات واقعی برگشتی از LBank',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      ...account.fields.entries.map(
                        (entry) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.key,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              SelectableText(_displayValue(entry.value)),
                            ],
                          ),
                        ),
                      ),
                    ],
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
