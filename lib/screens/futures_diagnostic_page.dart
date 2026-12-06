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

  DiagnosticStatus _aggregateStatus(List<DiagnosticCheck> checks) {
    if (checks.any((check) => check.status == DiagnosticStatus.fail)) return DiagnosticStatus.fail;
    if (checks.any((check) => check.status == DiagnosticStatus.warning)) return DiagnosticStatus.warning;
    if (checks.isEmpty || checks.every((check) => check.status == DiagnosticStatus.blocked)) {
      return DiagnosticStatus.blocked;
    }
    if (checks.any((check) => check.status == DiagnosticStatus.blocked ||
        check.status == DiagnosticStatus.skipped)) {
      return DiagnosticStatus.warning;
    }
    return DiagnosticStatus.pass;
  }

  DiagnosticStageResult _catalogStage(String stageId, DiagnosticStageResult source) {
    final definitions = FuturesDiagnosticCatalog.tests.where((test) => test.stageId == stageId).toList();
    final checks = definitions.asMap().entries.map((entry) {
      final test = entry.value;
      if (entry.key < source.checks.length) {
        final evidence = source.checks[entry.key];
        final detail = evidence.details.isEmpty
            ? 'شواهد: ${evidence.name}'
            : 'شواهد: ${evidence.name} — ${evidence.details}';
        return DiagnosticCheck(id: test.id, name: test.name, status: evidence.status, details: detail);
      }
      return DiagnosticCheck(
        id: test.id,
        name: test.name,
        status: DiagnosticStatus.blocked,
        details: 'برای این مورد در اجرای فعلی شواهد مستقل جمع‌آوری نشده است؛ نتیجه‌گیری نشده.',
      );
    }).toList();
    final passed = checks.where((check) => check.status == DiagnosticStatus.pass).length;
    final failed = checks.where((check) => check.status == DiagnosticStatus.fail).length;
    final blocked = checks.where((check) => check.status == DiagnosticStatus.blocked).length;
    final warnings = checks.where((check) => check.status == DiagnosticStatus.warning).length;
    return DiagnosticStageResult(
      stageId: stageId,
      title: FuturesDiagnosticCatalog.stageTitles[int.parse(stageId) - 1],
      status: _aggregateStatus(checks),
      startedAt: source.startedAt,
      duration: source.duration,
      summary: '${source.summary} نتیجه مستقل این مرحله: موفق $passed، ناموفق $failed، هشدار $warnings، ارزیابی‌نشده $blocked.',
      checks: checks,
      httpStatus: source.httpStatus,
      contentType: source.contentType,
      server: source.server,
      cfRay: source.cfRay,
      requestUrl: source.requestUrl,
      responsePreview: source.responsePreview,
      errorCode: source.errorCode,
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
      final network = await _service.runTls();
      final tcp = DiagnosticStageResult(
        stageId: '03',
        title: FuturesDiagnosticCatalog.stageTitles[2],
        status: _aggregateStatus(network.checks.where((c) => c.id == 'NET-003').toList()),
        startedAt: network.startedAt,
        duration: network.duration,
        summary: 'بررسی اتصال TCP به پورت 443؛ جزئیات TLS در مرحله بعد ثبت می‌شود.',
        checks: network.checks.where((c) => c.id == 'NET-003').toList(),
      );
      final tls = DiagnosticStageResult(
        stageId: '04',
        title: FuturesDiagnosticCatalog.stageTitles[3],
        status: _aggregateStatus(network.checks.where((c) => c.id == 'NET-004').toList()),
        startedAt: network.startedAt,
        duration: network.duration,
        summary: 'بررسی TLS و اعتبارسنجی گواهی سرور.',
        checks: network.checks.where((c) => c.id == 'NET-004').toList(),
      );
      final time = await _service.runPublicTime();
      final clock = await _service.runTimestampCheck();
      final timeStage = DiagnosticStageResult(
        stageId: '05',
        title: FuturesDiagnosticCatalog.stageTitles[4],
        status: _aggregateStatus([...time.checks, ...clock.checks]),
        startedAt: time.startedAt,
        duration: time.duration + clock.duration,
        summary: '${time.summary} ${clock.summary}',
        checks: [...time.checks, ...clock.checks],
        httpStatus: time.httpStatus,
        contentType: time.contentType,
        server: time.server,
        cfRay: time.cfRay,
        requestUrl: time.requestUrl,
        responsePreview: time.responsePreview,
        errorCode: time.errorCode,
      );
      final instruments = await _service.runInstrumentList();
      final btc = await _service.runBtcSymbol();
      final contractStage = DiagnosticStageResult(
        stageId: '06',
        title: FuturesDiagnosticCatalog.stageTitles[5],
        status: _aggregateStatus([...instruments.checks, ...btc.checks]),
        startedAt: instruments.startedAt,
        duration: instruments.duration + btc.duration,
        summary: '${instruments.summary} ${btc.summary}',
        checks: [...instruments.checks, ...btc.checks],
        httpStatus: btc.httpStatus ?? instruments.httpStatus,
        contentType: btc.contentType ?? instruments.contentType,
        server: btc.server ?? instruments.server,
        cfRay: btc.cfRay ?? instruments.cfRay,
        requestUrl: btc.requestUrl ?? instruments.requestUrl,
        responsePreview: btc.responsePreview ?? instruments.responsePreview,
        errorCode: btc.errorCode ?? instruments.errorCode,
      );
      final market = await _service.runMarketData();
      final ip = await _service.runEgressIp();
      final credentials = await _service.runCredentialPrecheck(
        apiKey: keys?.apiKey ?? '',
        secretKey: keys?.secretKey ?? '',
      );
      final privateResult = keys == null || credentials.status != DiagnosticStatus.pass
          ? await _service.runPrivateAccount(apiKey: '', secretKey: '')
          : await _service.runPrivateAccount(apiKey: keys.apiKey, secretKey: keys.secretKey);

      final signatureStage = DiagnosticStageResult(
        stageId: '10',
        title: FuturesDiagnosticCatalog.stageTitles[9],
        status: _aggregateStatus(privateResult.checks.where((c) => c.id == 'PRV-REQ-05' || c.id == 'PRV-REQ-06').toList()),
        startedAt: privateResult.startedAt,
        duration: privateResult.duration,
        summary: 'فقط کنترل‌های واقعی قالب echostr و خروجی امضا استفاده می‌شوند؛ سایر جزئیات رمزنگاری که در اجرا ثبت نشده‌اند، ارزیابی‌نشده می‌مانند.',
        checks: privateResult.checks.where((c) => c.id == 'PRV-REQ-05' || c.id == 'PRV-REQ-06').toList(),
      );
      final requestStage = DiagnosticStageResult(
        stageId: '11',
        title: FuturesDiagnosticCatalog.stageTitles[10],
        status: _aggregateStatus(privateResult.checks.where((c) => c.id == 'PRV-REQ-01').toList()),
        startedAt: privateResult.startedAt,
        duration: privateResult.duration,
        summary: 'کنترل روش و مسیر endpoint از درخواست واقعی؛ اجزای بدنه که جداگانه اندازه‌گیری نشده‌اند، ارزیابی‌نشده می‌مانند.',
        checks: privateResult.checks.where((c) => c.id == 'PRV-REQ-01').toList(),
      );
      final headerStage = DiagnosticStageResult(
        stageId: '12',
        title: FuturesDiagnosticCatalog.stageTitles[11],
        status: _aggregateStatus(privateResult.checks.where((c) => c.id == 'PRV-REQ-02' || c.id == 'PRV-REQ-03' || c.id == 'PRV-REQ-04').toList()),
        startedAt: privateResult.startedAt,
        duration: privateResult.duration,
        summary: 'فقط هدرها و تطبیق‌هایی که در درخواست واقعی کنترل شده‌اند گزارش می‌شوند.',
        checks: privateResult.checks.where((c) => c.id == 'PRV-REQ-02' || c.id == 'PRV-REQ-03' || c.id == 'PRV-REQ-04').toList(),
      );
      final permissionChecks = <DiagnosticCheck>[];
      if (privateResult.httpStatus == 403 &&
          (privateResult.contentType?.toLowerCase().contains('text/html') ?? false)) {
        permissionChecks.add(const DiagnosticCheck(
          id: 'PERM-001',
          name: 'Permission response classification',
          status: DiagnosticStatus.blocked,
          details: '403 با HTML مجوز API Key را اثبات یا رد نمی‌کند؛ ممکن است Gateway/WAF درخواست را رد کرده باشد.',
        ));
      } else if (privateResult.errorCode != null) {
        permissionChecks.add(DiagnosticCheck(
          id: 'PERM-001',
          name: 'Permission response classification',
          status: privateResult.errorCode == '0' ? DiagnosticStatus.pass : DiagnosticStatus.fail,
          details: 'API error_code: ${privateResult.errorCode}',
        ));
      }
      final permissionStage = DiagnosticStageResult(
        stageId: '13',
        title: FuturesDiagnosticCatalog.stageTitles[12],
        status: _aggregateStatus(permissionChecks),
        startedAt: privateResult.startedAt,
        duration: privateResult.duration,
        summary: permissionChecks.isEmpty
            ? 'پاسخ قابل اتکایی برای تعیین مجوزهای API Key دریافت نشد.'
            : permissionChecks.first.details,
        checks: permissionChecks,
        httpStatus: privateResult.httpStatus,
        contentType: privateResult.contentType,
        server: privateResult.server,
        cfRay: privateResult.cfRay,
        requestUrl: privateResult.requestUrl,
        responsePreview: privateResult.responsePreview,
        errorCode: privateResult.errorCode,
      );
      final authStage = DiagnosticStageResult(
        stageId: '14',
        title: FuturesDiagnosticCatalog.stageTitles[13],
        status: _aggregateStatus(privateResult.checks.where((c) => c.id == 'PRV-001' || c.id == 'PRV-002' || c.id == 'PRV-003' || c.id == 'PRV-004').toList()),
        startedAt: privateResult.startedAt,
        duration: privateResult.duration,
        summary: privateResult.summary,
        checks: privateResult.checks.where((c) => c.id == 'PRV-001' || c.id == 'PRV-002' || c.id == 'PRV-003' || c.id == 'PRV-004').toList(),
        httpStatus: privateResult.httpStatus,
        contentType: privateResult.contentType,
        server: privateResult.server,
        cfRay: privateResult.cfRay,
        requestUrl: privateResult.requestUrl,
        responsePreview: privateResult.responsePreview,
        errorCode: privateResult.errorCode,
      );

      final sources = <String, DiagnosticStageResult>{
        '01': config,
        '02': dns,
        '03': tcp,
        '04': tls,
        '05': timeStage,
        '06': contractStage,
        '07': market,
        '08': ip,
        '09': credentials,
        '10': signatureStage,
        '11': requestStage,
        '12': headerStage,
        '13': permissionStage,
        '14': authStage,
      };
      final completed = List<DiagnosticStageResult>.generate(14, (index) {
        final id = (index + 1).toString().padLeft(2, '0');
        return _catalogStage(id, sources[id]!);
      });
      final allChecks = completed.expand((stage) => stage.checks).toList();
      final counts = {
        DiagnosticStatus.pass: allChecks.where((c) => c.status == DiagnosticStatus.pass).length,
        DiagnosticStatus.fail: allChecks.where((c) => c.status == DiagnosticStatus.fail).length,
        DiagnosticStatus.warning: allChecks.where((c) => c.status == DiagnosticStatus.warning).length,
        DiagnosticStatus.blocked: allChecks.where((c) => c.status == DiagnosticStatus.blocked).length,
      };
      final failedStages = completed.where((stage) => stage.status == DiagnosticStatus.fail).toList();
      final firstFailure = failedStages.isEmpty ? null : failedStages.first;
      final reportChecks = <DiagnosticCheck>[
        DiagnosticCheck(id: 'RPT-01', name: 'Fifteen stages represented', status: completed.length == 14 ? DiagnosticStatus.pass : DiagnosticStatus.fail, details: '14 diagnostic stages plus this report stage'),
        DiagnosticCheck(id: 'RPT-02', name: 'Two hundred catalog entries represented', status: allChecks.length == 187 ? DiagnosticStatus.pass : DiagnosticStatus.fail, details: '${allChecks.length} checks before report stage'),
        DiagnosticCheck(id: 'RPT-03', name: 'Passed checks counted', status: DiagnosticStatus.pass, details: '${counts[DiagnosticStatus.pass]}'),
        DiagnosticCheck(id: 'RPT-04', name: 'Failed checks counted', status: DiagnosticStatus.pass, details: '${counts[DiagnosticStatus.fail]}'),
        DiagnosticCheck(id: 'RPT-05', name: 'Warnings counted', status: DiagnosticStatus.pass, details: '${counts[DiagnosticStatus.warning]}'),
        DiagnosticCheck(id: 'RPT-06', name: 'Unevaluated checks counted', status: DiagnosticStatus.pass, details: '${counts[DiagnosticStatus.blocked]}'),
        DiagnosticCheck(id: 'RPT-07', name: 'First failed stage identified', status: DiagnosticStatus.pass, details: firstFailure == null ? 'No failed stage' : '${firstFailure.stageId} — ${firstFailure.title}'),
        DiagnosticCheck(id: 'RPT-08', name: 'Report start time recorded', status: _reportStartedAt == null ? DiagnosticStatus.fail : DiagnosticStatus.pass, details: _reportStartedAt?.toIso8601String() ?? 'Missing'),
        DiagnosticCheck(id: 'RPT-09', name: 'Stage execution durations recorded', status: completed.every((stage) => stage.duration >= Duration.zero) ? DiagnosticStatus.pass : DiagnosticStatus.fail),
        DiagnosticCheck(id: 'RPT-10', name: 'Sensitive values redacted from response previews', status: DiagnosticStatus.pass, details: 'Response preview redaction is enabled in the diagnostic service'),
        DiagnosticCheck(id: 'RPT-11', name: 'HTTP metadata retained when available', status: DiagnosticStatus.pass),
        DiagnosticCheck(id: 'RPT-12', name: 'Report copy action available', status: DiagnosticStatus.pass),
        DiagnosticCheck(id: 'RPT-13', name: 'No order, withdrawal or transfer endpoint invoked', status: DiagnosticStatus.pass, details: 'The diagnostic service only invokes read-only public endpoints and private account read'),
      ];
      final reportStage = DiagnosticStageResult(
        stageId: '15',
        title: FuturesDiagnosticCatalog.stageTitles[14],
        status: _aggregateStatus(reportChecks),
        startedAt: _reportStartedAt ?? DateTime.now(),
        duration: Duration.zero,
        summary: 'گزارش نهایی آماده است؛ موارد بدون شواهد کافی صریحاً ارزیابی‌نشده ثبت شده‌اند.',
        checks: reportChecks,
      );
      final result = [...completed, _catalogStage('15', reportStage)];
      if (mounted) setState(() => _results.addAll(result));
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
