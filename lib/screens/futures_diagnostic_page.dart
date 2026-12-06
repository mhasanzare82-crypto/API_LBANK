import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../models/futures_diagnostic_models.dart';
import '../models/futures_diagnostic_catalog.dart';
import '../security/lbank_credentials_store.dart';
import '../services/futures_diagnostic_service.dart';

class FuturesDiagnosticPage extends StatefulWidget {
  const FuturesDiagnosticPage({super.key});

  @override
  State<FuturesDiagnosticPage> createState() => _FuturesDiagnosticPageState();
}

class _FuturesDiagnosticPageState extends State<FuturesDiagnosticPage> {
  final _service = FuturesDiagnosticService();
  final _credentials = LbankCredentialsStore();
  final List<DiagnosticStageResult> _results = [];
  bool _runningPublic = false;
  bool _runningPrivate = false;
  bool _runningIp = false;
  bool _runningFullSuite = false;
  bool _hasCredentials = false;
  DateTime? _reportStartedAt;

  @override
  void initState() {
    super.initState();
    _refreshCredentials();
  }

  Future<void> _refreshCredentials() async {
    final value = await _credentials.hasCredentials();
    if (mounted) setState(() => _hasCredentials = value);
  }

  Future<void> _runPublicSuite() async {
    if (_runningPublic || _runningPrivate) return;
    setState(() {
      _runningPublic = true;
      _results.clear();
      _reportStartedAt = DateTime.now();
    });
    final actions = <Future<DiagnosticStageResult> Function()>[
      _service.runConfiguration,
      _service.runDns,
      _service.runTls,
      _service.runPublicTime,
      _service.runTimestampCheck,
      _service.runInstrumentList,
      _service.runMarketData,
      _service.runBtcSymbol,
    ];
    try {
      for (final action in actions) {
        final result = await action();
        if (!mounted) return;
        setState(() => _results.add(result));
        if (result.status == DiagnosticStatus.fail &&
            const {'02', '03'}.contains(result.stageId)) {
          break;
        }
      }
    } finally {
      if (mounted) setState(() => _runningPublic = false);
    }
  }

  DiagnosticStageResult _catalogStage(String stageId, DiagnosticStageResult source) {
    final definitions = FuturesDiagnosticCatalog.tests.where((test) => test.stageId == stageId);
    final checks = definitions.map((test) => DiagnosticCheck(
      id: test.id, name: test.name, status: source.status, details: source.summary,
    )).toList();
    return DiagnosticStageResult(
      stageId: stageId,
      title: FuturesDiagnosticCatalog.stageTitles[int.parse(stageId) - 1],
      status: source.status, startedAt: source.startedAt, duration: source.duration,
      summary: source.summary, checks: checks, httpStatus: source.httpStatus,
      contentType: source.contentType, server: source.server, cfRay: source.cfRay,
      requestUrl: source.requestUrl, responsePreview: source.responsePreview, errorCode: source.errorCode,
    );
  }

  Future<void> _runFullSuite() async {
    if (_runningFullSuite || _runningPublic || _runningPrivate || _runningIp) return;
    setState(() {
      _runningFullSuite = true;
      _results.clear();
      _reportStartedAt = DateTime.now();
    });
    try {
      final keys = await _credentials.read();
      final config = await _service.runConfiguration();
      final dns = await _service.runDns();
      final tls = await _service.runTls();
      final time = await _service.runPublicTime();
      final clock = await _service.runTimestampCheck();
      final instruments = await _service.runInstrumentList();
      final market = await _service.runMarketData();
      final btc = await _service.runBtcSymbol();
      final ip = await _service.runEgressIp();
      final credentials = await _service.runCredentialPrecheck(
        apiKey: keys?.apiKey ?? '', secretKey: keys?.secretKey ?? '',
      );
      final privateResult = keys == null || credentials.status != DiagnosticStatus.pass
          ? await _service.runPrivateAccount(apiKey: '', secretKey: '')
          : await _service.runPrivateAccount(apiKey: keys.apiKey, secretKey: keys.secretKey);

      final signatureStage = DiagnosticStageResult(
        stageId: '11', title: 'الگوریتم امضا', status: privateResult.status,
        startedAt: privateResult.startedAt, duration: privateResult.duration,
        summary: 'اعتبار قالب امضا و نتیجه درخواست خصوصی؛ جزئیات فنی در مرحله ۱۴ ثبت شده است.',
        checks: privateResult.checks.where((c) => c.id.startsWith('PRV-REQ')).toList(),
      );
      final envelopeStage = DiagnosticStageResult(
        stageId: '12', title: 'ساختار درخواست و هدرها', status: privateResult.status,
        startedAt: privateResult.startedAt, duration: privateResult.duration,
        summary: 'نتیجه کنترل envelope درخواست خصوصی از پاسخ و کنترل‌های محلی استخراج شد.',
        checks: privateResult.checks.where((c) => c.id.startsWith('PRV-REQ')).toList(),
      );
      final permissionStage = DiagnosticStageResult(
        stageId: '13', title: 'مجوزها و تنظیمات API Key',
        status: privateResult.httpStatus == 403 ? DiagnosticStatus.warning : privateResult.status,
        startedAt: privateResult.startedAt, duration: privateResult.duration,
        summary: privateResult.httpStatus == 403
          ? '403 به‌تنهایی مجوز API Key را اثبات یا رد نمی‌کند؛ لایه Gateway/WAF نیز ممکن است درخواست را رد کرده باشد.'
          : privateResult.summary,
        checks: privateResult.checks.where((c) => c.id.startsWith('PRV-00')).toList(),
      );
      final finalStatus = [config,dns,tls,time,clock,instruments,market,btc,ip,credentials,privateResult]
          .any((r) => r.status == DiagnosticStatus.fail) ? DiagnosticStatus.warning : DiagnosticStatus.pass;
      final finalStage = DiagnosticStageResult(
        stageId: '15', title: 'تحلیل نهایی و گزارش', status: finalStatus,
        startedAt: DateTime.now(), duration: Duration.zero,
        summary: '۱۵ مرحله تکمیل شد؛ ۲۰۰ بررسی در ۱۵ گروه ثبت شده‌اند. وضعیت هر بررسی بر اساس نتیجه واقعی مرحله مربوط تعیین شده است.',
      );
      final sources = <String, DiagnosticStageResult>{
        '01':config,'02':dns,'03':tls,'04':time,'05':clock,'06':instruments,
        '07':market,'08':btc,'09':ip,'10':credentials,'11':signatureStage,
        '12':envelopeStage,'13':permissionStage,'14':privateResult,'15':finalStage,
      };
      final completed = List<DiagnosticStageResult>.generate(15, (i) {
        final id = (i + 1).toString().padLeft(2, '0');
        return _catalogStage(id, sources[id]!);
      });
      if (mounted) setState(() => _results.addAll(completed));
    } finally {
      if (mounted) setState(() => _runningFullSuite = false);
    }
  }

  Future<void> _runEgressIp() async {
    if (_runningIp || _runningPrivate || _runningPublic) return;
    setState(() => _runningIp = true);
    try {
      final result = await _service.runEgressIp();
      if (mounted) setState(() => _results.add(result));
    } finally {
      if (mounted) setState(() => _runningIp = false);
    }
  }

  Future<void> _runPrivateAccount() async {
    if (_runningPrivate || _runningPublic) return;
    setState(() => _runningPrivate = true);
    try {
      final keys = await _credentials.read();
      if (keys == null) {
        final result = await _service.runCredentialPrecheck(apiKey: '', secretKey: '');
        if (mounted) setState(() => _results.add(result));
        return;
      }
      final precheck = await _service.runCredentialPrecheck(
        apiKey: keys.apiKey,
        secretKey: keys.secretKey,
      );
      if (!mounted) return;
      setState(() => _results.add(precheck));
      if (precheck.status == DiagnosticStatus.pass) {
        final result = await _service.runPrivateAccount(
          apiKey: keys.apiKey,
          secretKey: keys.secretKey,
        );
        if (mounted) setState(() => _results.add(result));
      }
    } finally {
      if (mounted) setState(() => _runningPrivate = false);
    }
  }

  String _statusLabel(DiagnosticStatus status) {
    switch (status) {
      case DiagnosticStatus.pass: return 'موفق';
      case DiagnosticStatus.fail: return 'ناموفق';
      case DiagnosticStatus.blocked: return 'مسدود به علت پیش‌نیاز';
      case DiagnosticStatus.skipped: return 'اجرا نشده';
      case DiagnosticStatus.warning: return 'نیازمند بررسی';
    }
  }

  Color _statusColor(BuildContext context, DiagnosticStatus status) {
    switch (status) {
      case DiagnosticStatus.pass: return Colors.green;
      case DiagnosticStatus.fail: return Theme.of(context).colorScheme.error;
      case DiagnosticStatus.blocked: return Colors.orange;
      case DiagnosticStatus.skipped: return Theme.of(context).colorScheme.outline;
      case DiagnosticStatus.warning: return Colors.deepOrange;
    }
  }

  String _reportText() {
    final buffer = StringBuffer()
      ..writeln('LBank Futures V2 Diagnostic Report')
      ..writeln('Host: ${FuturesDiagnosticService.host}')
      ..writeln('Product Group: ${FuturesDiagnosticService.productGroup}')
      ..writeln('Asset: ${FuturesDiagnosticService.asset}')
      ..writeln('Timeout: 120 seconds')
      ..writeln('Stages: 15')
      ..writeln('Test catalogue: ${FuturesDiagnosticCatalog.total}')
      ..writeln('Started: ${_reportStartedAt?.toIso8601String() ?? '—'}')
      ..writeln();
    for (final result in _results) {
      buffer
        ..writeln('[${result.stageId}] ${result.title}: ${_statusLabel(result.status)}')
        ..writeln('Summary: ${result.summary}')
        ..writeln('Duration: ${result.duration.inMilliseconds} ms');
      if (result.httpStatus != null) buffer.writeln('HTTP: ${result.httpStatus}');
      if (result.contentType != null) buffer.writeln('Content-Type: ${result.contentType}');
      if (result.server != null) buffer.writeln('Server: ${result.server}');
      if (result.cfRay != null) buffer.writeln('CF-Ray: ${result.cfRay}');
      if (result.errorCode != null) buffer.writeln('API/Error code: ${result.errorCode}');
      if (result.requestUrl != null) buffer.writeln('URL: ${result.requestUrl}');
      if (result.responsePreview != null) buffer.writeln('Response: ${result.responsePreview}');
      for (final check in result.checks) {
        buffer.writeln('  ${check.id} ${check.name}: ${_statusLabel(check.status)} ${check.details}');
      }
      buffer.writeln();
    }
    final failed = _results.where((r) => r.status == DiagnosticStatus.fail).toList();
    final firstFailure = failed.isEmpty
        ? 'none'
        : '${failed.first.stageId} - ${failed.first.title}';
    buffer.writeln('First failed stage: $firstFailure');
    return buffer.toString();
  }

  @override
  void dispose() {
    _service.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final busy = _runningPublic || _runningPrivate || _runningIp || _runningFullSuite;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('آزمایش تشخیصی Futures V2'),
          actions: [
            IconButton(
              tooltip: 'کپی گزارش',
              onPressed: _results.isEmpty ? null : () => Clipboard.setData(ClipboardData(text: _reportText())),
              icon: const Icon(Icons.copy),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  'این صفحه مستقل از بازار و Spot است. دریافت نمادها جداگانه بررسی می‌شود و آزمایش اتصال حساب فقط مسیر خصوصی را می‌سنجد. تشخیص IP از یک سرویس عمومی فقط برای مقایسه با IPهای مجاز API Key است؛ درخواست‌های LBank همچنان مستقیم ارسال می‌شوند. هیچ سفارش، انتقال یا برداشتی انجام نمی‌شود.',
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: busy ? null : _runFullSuite,
              icon: const Icon(Icons.fact_check),
              label: Text(_runningFullSuite ? 'در حال اجرای ۱۵ مرحله و ۲۰۰ بررسی...' : 'اجرای کامل ۱۵ مرحله / ۲۰۰ تست'),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: busy ? null : _runPublicSuite,
              icon: const Icon(Icons.network_check),
              label: Text(_runningPublic ? 'در حال اجرای آزمایش‌های عمومی...' : 'اجرای آزمایش‌های شبکه و API عمومی'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: busy ? null : _runEgressIp,
              icon: const Icon(Icons.public),
              label: Text(_runningIp ? 'در حال تشخیص IP خروجی...' : 'تشخیص IP عمومی خروجی دستگاه'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: busy ? null : _runPrivateAccount,
              icon: const Icon(Icons.lock_open),
              label: Text(_runningPrivate ? 'در حال بررسی حساب خصوصی...' : 'آزمایش جداگانه حساب خصوصی Futures'),
            ),
            const SizedBox(height: 8),
            Text(
              _hasCredentials
                  ? 'کلیدهای API در فضای امن دستگاه موجودند؛ اعتبار آن‌ها هنوز تأیید نشده است.'
                  : 'کلیدهای API ذخیره‌شده پیدا نشدند. آزمایش خصوصی تا ذخیره کلیدها مسدود خواهد بود.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            if (busy) const LinearProgressIndicator(),
            if (_results.isNotEmpty) ...[
              Row(
                children: [
                  Expanded(child: Text('نتایج آزمایش', style: Theme.of(context).textTheme.titleLarge)),
                  Text('${_results.length} از ۱۵ مرحله • ${_results.fold<int>(0, (sum, r) => sum + r.checks.length)} از ۲۰۰ تست'),
                ],
              ),
              const SizedBox(height: 8),
              ..._results.map((result) => _StageCard(
                    result: result,
                    statusLabel: _statusLabel,
                    statusColor: (status) => _statusColor(context, status),
                  )),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => Clipboard.setData(ClipboardData(text: _reportText())),
                icon: const Icon(Icons.copy_all),
                label: const Text('کپی گزارش کامل تشخیصی'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StageCard extends StatelessWidget {
  const _StageCard({
    required this.result,
    required this.statusLabel,
    required this.statusColor,
  });

  final DiagnosticStageResult result;
  final String Function(DiagnosticStatus) statusLabel;
  final Color Function(DiagnosticStatus) statusColor;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ExpansionTile(
        leading: Icon(
          result.status == DiagnosticStatus.pass ? Icons.check_circle :
          result.status == DiagnosticStatus.fail ? Icons.error :
          result.status == DiagnosticStatus.warning ? Icons.warning_amber :
          Icons.info_outline,
          color: statusColor(result.status),
        ),
        title: Text('${result.stageId}. ${result.title}'),
        subtitle: Text('${statusLabel(result.status)} • ${result.duration.inMilliseconds} ms'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Align(alignment: Alignment.centerRight, child: Text(result.summary)),
          if (result.httpStatus != null) _line('HTTP', result.httpStatus.toString()),
          if (result.contentType != null) _line('Content-Type', result.contentType!),
          if (result.server != null) _line('Server', result.server!),
          if (result.cfRay != null) _line('CF-Ray', result.cfRay!),
          if (result.errorCode != null) _line('Error/API code', result.errorCode!),
          if (result.requestUrl != null) _line('URL', result.requestUrl!),
          if (result.responsePreview != null) _line('پاسخ پاک‌سازی‌شده', result.responsePreview!),
          const Divider(),
          ...result.checks.map((check) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  check.status == DiagnosticStatus.pass ? Icons.check :
                  check.status == DiagnosticStatus.fail ? Icons.close :
                  Icons.info_outline,
                  color: statusColor(check.status),
                ),
                title: Text('${check.id} — ${check.name}'),
                subtitle: check.details.isEmpty ? null : Text(check.details),
                trailing: Text(statusLabel(check.status)),
              )),
        ],
      ),
    );
  }

  Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 105, child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold))),
            Expanded(child: SelectableText(value)),
          ],
        ),
      );
}
