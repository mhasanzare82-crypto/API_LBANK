import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/futures_diagnostic_models.dart';
import '../security/lbank_contract_signer.dart';

/// Read-only diagnostics for LBank Contract API V2 (SwapU / USDT).
/// This service never calls order, transfer, deposit, or withdrawal endpoints.
class FuturesDiagnosticService {
  FuturesDiagnosticService({
    http.Client? client,
    LbankContractSigner signer = const LbankContractSigner(),
  })  : _client = client ?? http.Client(),
        _signer = signer;

  static const host = 'lbkperp.lbank.com';
  static const baseUrl = 'https://$host';
  static const productGroup = 'SwapU';
  static const asset = 'USDT';
  static const timeout = Duration(seconds: 120);

  final http.Client _client;
  final LbankContractSigner _signer;
  int? _serverTimestamp;

  Future<DiagnosticStageResult> runConfiguration() async {
    final started = DateTime.now();
    const checks = [
      DiagnosticCheck(id: 'CFG-01', name: 'API version V2', status: DiagnosticStatus.pass, details: 'مسیرهای /cfd/openApi/v1 حفظ شده‌اند.'),
      DiagnosticCheck(id: 'CFG-02', name: 'Perpetual Futures host', status: DiagnosticStatus.pass, details: host),
      DiagnosticCheck(id: 'CFG-03', name: 'HTTPS transport', status: DiagnosticStatus.pass),
      DiagnosticCheck(id: 'CFG-04', name: 'Product group', status: DiagnosticStatus.pass, details: productGroup),
      DiagnosticCheck(id: 'CFG-05', name: 'Settlement asset', status: DiagnosticStatus.pass, details: asset),
      DiagnosticCheck(id: 'CFG-06', name: 'Request timeout', status: DiagnosticStatus.pass, details: '120 seconds'),
      DiagnosticCheck(id: 'CFG-07', name: 'Direct connection', status: DiagnosticStatus.pass, details: 'No application proxy configured'),
      DiagnosticCheck(id: 'CFG-08', name: 'Read-only diagnostic scope', status: DiagnosticStatus.pass, details: 'No order or transfer endpoints'),
    ];
    return _stage('01', 'تنظیمات اولیه', started, checks: checks, summary: 'تنظیمات ثابت تشخیصی بررسی شد.');
  }

  Future<DiagnosticStageResult> runDns() async {
    final started = DateTime.now();
    try {
      final addresses = await InternetAddress.lookup(host).timeout(timeout);
      if (addresses.isEmpty) {
        return _stage('02', 'DNS و شبکه', started, status: DiagnosticStatus.fail,
          summary: 'DNS هیچ IP برنگرداند.',
          checks: [const DiagnosticCheck(id: 'NET-001', name: 'DNS lookup', status: DiagnosticStatus.fail)]);
      }
      final values = addresses.map((a) => a.address).toSet().join(', ');
      return _stage('02', 'DNS و شبکه', started, summary: 'دامنه به IP تبدیل شد: $values',
        checks: [
          DiagnosticCheck(id: 'NET-001', name: 'DNS lookup', status: DiagnosticStatus.pass, details: values),
          const DiagnosticCheck(id: 'NET-002', name: 'At least one address returned', status: DiagnosticStatus.pass),
        ]);
    } on TimeoutException {
      return _stage('02', 'DNS و شبکه', started, status: DiagnosticStatus.fail, summary: 'مهلت DNS تمام شد.',
        checks: [const DiagnosticCheck(id: 'NET-001', name: 'DNS lookup', status: DiagnosticStatus.fail, details: 'Timeout')]);
    } catch (error) {
      return _stage('02', 'DNS و شبکه', started, status: DiagnosticStatus.fail, summary: _safeError(error),
        checks: [DiagnosticCheck(id: 'NET-001', name: 'DNS lookup', status: DiagnosticStatus.fail, details: _safeError(error))]);
    }
  }

  Future<DiagnosticStageResult> runTls() async {
    final started = DateTime.now();
    Socket? socket;
    try {
      socket = await Socket.connect(host, 443, timeout: timeout);
      await socket.close();
      SecureSocket? secure;
      try {
        secure = await SecureSocket.connect(host, 443, timeout: timeout);
        await secure.close();
      } on HandshakeException catch (error) {
        return _stage('03', 'اتصال TCP و TLS', started, status: DiagnosticStatus.fail,
          summary: 'TCP برقرار شد اما TLS Handshake ناموفق بود: ${_safeError(error)}',
          checks: [
            const DiagnosticCheck(id: 'NET-003', name: 'TCP port 443', status: DiagnosticStatus.pass),
            DiagnosticCheck(id: 'NET-004', name: 'TLS certificate and handshake', status: DiagnosticStatus.fail, details: _safeError(error)),
          ]);
      }
      return _stage('03', 'اتصال TCP و TLS', started, summary: 'اتصال TCP و TLS برقرار شد.',
        checks: [
          const DiagnosticCheck(id: 'NET-003', name: 'TCP port 443', status: DiagnosticStatus.pass),
          const DiagnosticCheck(id: 'NET-004', name: 'TLS certificate and handshake', status: DiagnosticStatus.pass),
        ]);
    } on TimeoutException {
      return _stage('03', 'اتصال TCP و TLS', started, status: DiagnosticStatus.fail, summary: 'اتصال به پورت 443 در مهلت مقرر برقرار نشد.',
        checks: [const DiagnosticCheck(id: 'NET-003', name: 'TCP/TLS connection', status: DiagnosticStatus.fail, details: 'Timeout')]);
    } catch (error) {
      return _stage('03', 'اتصال TCP و TLS', started, status: DiagnosticStatus.fail, summary: _safeError(error),
        checks: [DiagnosticCheck(id: 'NET-003', name: 'TCP/TLS connection', status: DiagnosticStatus.fail, details: _safeError(error))]);
    } finally {
      socket?.destroy();
    }
  }

  Future<DiagnosticStageResult> runPublicTime() async {
    return _publicGet('04', 'زمان سرور LBank', '/cfd/openApi/v1/pub/getTime');
  }

  Future<DiagnosticStageResult> runTimestampCheck() async {
    final started = DateTime.now();
    final server = _serverTimestamp;
    if (server == null) {
      return _stage('05', 'اختلاف ساعت و Timestamp', started,
        status: DiagnosticStatus.warning,
        summary: 'پاسخ endpoint زمان، Timestamp قابل‌استخراج ارائه نکرد؛ اختلاف ساعت قابل محاسبه نیست.',
        checks: [
          const DiagnosticCheck(id: 'TIME-001', name: 'Server timestamp present', status: DiagnosticStatus.warning),
          const DiagnosticCheck(id: 'TIME-002', name: 'Timestamp units', status: DiagnosticStatus.blocked),
        ]);
    }
    final local = DateTime.now().millisecondsSinceEpoch;
    final delta = local - server;
    final absoluteDelta = delta.abs();
    final status = absoluteDelta <= 5000 ? DiagnosticStatus.pass : DiagnosticStatus.warning;
    return _stage('05', 'اختلاف ساعت و Timestamp', started,
      status: status,
      summary: 'اختلاف ساعت محلی و سرور: $delta ms (قدر مطلق: $absoluteDelta ms).',
      checks: [
        const DiagnosticCheck(id: 'TIME-001', name: 'Server timestamp present', status: DiagnosticStatus.pass),
        const DiagnosticCheck(id: 'TIME-002', name: 'Timestamp unit is milliseconds', status: DiagnosticStatus.pass),
        DiagnosticCheck(id: 'TIME-003', name: 'Clock skew within 5 seconds', status: status, details: '$delta ms'),
      ]);
  }

  Future<DiagnosticStageResult> runInstrumentList() async {
    return _publicGet('06', 'فهرست قراردادهای SwapU', '/cfd/openApi/v1/pub/instrument',
      query: {'productGroup': productGroup});
  }

  Future<DiagnosticStageResult> runMarketData() async {
    return _publicGet('07', 'اطلاعات عمومی بازار', '/cfd/openApi/v1/pub/marketData',
      query: {'productGroup': productGroup});
  }

  Future<DiagnosticStageResult> runBtcSymbol() async {
    final started = DateTime.now();
    try {
      final response = await _client.get(
        Uri.parse('$baseUrl/cfd/openApi/v1/pub/instrument')
            .replace(queryParameters: {'productGroup': productGroup}),
        headers: const {'Accept': 'application/json'},
      ).timeout(timeout);
      final parsed = _decode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return _responseFailure('07', 'بررسی نماد BTCUSDT.P', started, response, 'HTTP-${response.statusCode}');
      }
      final rows = _asList(parsed);
      final symbol = rows.map((row) => (row['symbol'] ?? '').toString().toUpperCase())
          .firstWhere((value) => value.replaceAll(RegExp(r'[._-]'), '') == 'BTCUSDT', orElse: () => '');
      if (symbol.isEmpty) {
        return _stage('08', 'بررسی نماد BTCUSDT.P', started, status: DiagnosticStatus.warning,
          summary: 'درخواست موفق بود، اما نماد BTCUSDT در فهرست قراردادها پیدا نشد.',
          requestUrl: response.request?.url.toString(),
          httpStatus: response.statusCode,
          contentType: _header(response, 'content-type'),
          server: _header(response, 'server'),
          cfRay: _header(response, 'cf-ray'),
          responsePreview: _preview(response.body),
          checks: [const DiagnosticCheck(id: 'SYM-001', name: 'BTCUSDT in SwapU instrument list', status: DiagnosticStatus.warning)]);
      }
      return _stage('07', 'بررسی نماد BTCUSDT.P', started, summary: 'نماد خام API: $symbol؛ قالب نمایشی: BTCUSDT.P',
        requestUrl: response.request?.url.toString(),
        httpStatus: response.statusCode,
        contentType: _header(response, 'content-type'),
        server: _header(response, 'server'),
        cfRay: _header(response, 'cf-ray'),
        responsePreview: _preview(response.body),
        checks: [
          DiagnosticCheck(id: 'SYM-001', name: 'BTCUSDT in SwapU instrument list', status: DiagnosticStatus.pass, details: symbol),
          const DiagnosticCheck(id: 'SYM-002', name: 'Display suffix .P', status: DiagnosticStatus.pass, details: 'BTCUSDT.P is a UI label, not a query parameter'),
        ]);
    } catch (error) {
      return _stage('07', 'بررسی نماد BTCUSDT.P', started, status: DiagnosticStatus.fail, summary: _safeError(error),
        checks: [DiagnosticCheck(id: 'SYM-001', name: 'Instrument parsing', status: DiagnosticStatus.fail, details: _safeError(error))]);
    }
  }

  /// Reads the device's current public egress IP from a public IP-echo endpoint.
  /// This is a separate diagnostic request; all LBank API traffic remains direct.
  Future<DiagnosticStageResult> runEgressIp() async {
    final started = DateTime.now();
    final uri = Uri.https('api.ipify.org', '/', {'format': 'json'});
    try {
      final response = await _client.get(uri, headers: const {'Accept': 'application/json'}).timeout(timeout);
      final decoded = _decodeOrNull(response.body);
      final ip = decoded is Map ? decoded['ip']?.toString() : null;
      final valid = ip != null && InternetAddress.tryParse(ip) != null;
      final httpOk = response.statusCode >= 200 && response.statusCode < 300;
      final passed = httpOk && valid;
      return _stage('09-IP', 'IP خروجی اینترنت دستگاه', started,
        status: passed ? DiagnosticStatus.pass : DiagnosticStatus.warning,
        summary: passed
            ? 'IP عمومی خروجی این اتصال: $ip. آن را با IPهای مجاز ثبت‌شده برای API Key در LBank مقایسه کن.'
            : 'IP خروجی قابل تشخیص نبود؛ این مرحله اختیاری است و آزمایش مستقیم LBank را متوقف نمی‌کند.',
        requestUrl: uri.toString(),
        httpStatus: response.statusCode,
        contentType: _header(response, 'content-type'),
        responsePreview: valid ? 'Public egress IP: $ip' : _preview(response.body),
        checks: [
          DiagnosticCheck(id: 'IP-001', name: 'IP echo HTTP response', status: httpOk ? DiagnosticStatus.pass : DiagnosticStatus.warning, details: 'HTTP ${response.statusCode}'),
          DiagnosticCheck(id: 'IP-002', name: 'Public IP parsed', status: valid ? DiagnosticStatus.pass : DiagnosticStatus.warning, details: valid ? ip : 'No valid IP returned'),
          const DiagnosticCheck(id: 'IP-003', name: 'LBank API traffic remains direct', status: DiagnosticStatus.pass, details: 'The IP-echo endpoint is not a proxy for LBank requests'),
        ]);
    } on TimeoutException {
      return _stage('09-IP', 'IP خروجی اینترنت دستگاه', started, status: DiagnosticStatus.warning,
        summary: 'سرویس تشخیص IP پاسخ نداد؛ این مرحله اختیاری است.',
        checks: [const DiagnosticCheck(id: 'IP-001', name: 'IP echo request', status: DiagnosticStatus.warning, details: 'Timeout')]);
    } catch (error) {
      return _stage('09-IP', 'IP خروجی اینترنت دستگاه', started, status: DiagnosticStatus.warning,
        summary: 'تشخیص IP خروجی انجام نشد: ${_safeError(error)}',
        checks: [DiagnosticCheck(id: 'IP-001', name: 'IP echo request', status: DiagnosticStatus.warning, details: _safeError(error))]);
    }
  }

  Future<DiagnosticStageResult> runCredentialPrecheck({
    required String apiKey,
    required String secretKey,
  }) async {
    final started = DateTime.now();
    final validKey = apiKey.trim().isNotEmpty;
    final validSecret = secretKey.isNotEmpty;
    final checks = [
      DiagnosticCheck(id: 'AUTH-001', name: 'API Key present', status: validKey ? DiagnosticStatus.pass : DiagnosticStatus.fail),
      DiagnosticCheck(id: 'AUTH-002', name: 'Secret Key present', status: validSecret ? DiagnosticStatus.pass : DiagnosticStatus.fail),
      DiagnosticCheck(id: 'AUTH-003', name: 'API Key has no surrounding whitespace', status: apiKey == apiKey.trim() ? DiagnosticStatus.pass : DiagnosticStatus.warning),
      const DiagnosticCheck(id: 'AUTH-004', name: 'Credentials are not written to diagnostic logs', status: DiagnosticStatus.pass),
    ];
    final ok = validKey && validSecret;
    return _stage('09', 'بررسی محلی کلیدهای API', started,
      status: ok ? DiagnosticStatus.pass : DiagnosticStatus.fail,
      summary: ok ? 'هر دو مقدار در حافظه برنامه موجودند؛ اعتبار سمت LBank هنوز بررسی نشده است.' : 'یکی از کلیدهای موردنیاز خالی است.',
      checks: checks);
  }

  Future<DiagnosticStageResult> runPrivateAccount({
    required String apiKey,
    required String secretKey,
  }) async {
    final started = DateTime.now();
    if (apiKey.trim().isEmpty || secretKey.isEmpty) {
      return _stage('10', 'درخواست خصوصی حساب Futures', started, status: DiagnosticStatus.blocked,
        summary: 'کلیدهای API ذخیره نشده‌اند.',
        checks: [const DiagnosticCheck(id: 'PRV-001', name: 'Credentials available', status: DiagnosticStatus.blocked)]);
    }

    try {
      final timeResponse = await _client.get(
        Uri.parse('$baseUrl/cfd/openApi/v1/pub/getTime'),
        headers: const {'Accept': 'application/json'},
      ).timeout(timeout);
      final timeJson = _decodeOrNull(timeResponse.body);
      final timeHttpOk = timeResponse.statusCode >= 200 && timeResponse.statusCode < 300;
      final timeApiOk = timeJson is Map &&
          (timeJson['success'] == true ||
              timeJson['result'] == true ||
              timeJson['result']?.toString().toLowerCase() == 'true' ||
              timeJson['error_code']?.toString() == '0');
      if (!timeHttpOk || timeJson == null || !timeApiOk) {
        return _stage('10', 'درخواست خصوصی حساب Futures', started,
          status: DiagnosticStatus.blocked,
          summary: 'پیش‌نیاز دریافت زمان سرور ناموفق بود؛ درخواست خصوصی حساب ارسال نشد.',
          requestUrl: timeResponse.request?.url.toString(),
          httpStatus: timeResponse.statusCode,
          contentType: _header(timeResponse, 'content-type'),
          server: _header(timeResponse, 'server'),
          cfRay: _header(timeResponse, 'cf-ray'),
          responsePreview: _preview(timeResponse.body),
          checks: [
            DiagnosticCheck(id: 'PRV-TIME-01', name: 'Public server-time prerequisite', status: DiagnosticStatus.fail, details: 'HTTP ${timeResponse.statusCode}'),
          ]);
      }
      _serverTimestamp = _extractTimestamp(timeJson);
      final timestamp = (_serverTimestamp ?? DateTime.now().millisecondsSinceEpoch).toString();
      final echostr = _signer.createEchostr();
      final parameters = <String, String>{
        'api_key': apiKey.trim(),
        'asset': asset,
        'productGroup': productGroup,
      };
      final sign = _signer.signHmacSha256(
        parameters: parameters,
        secretKey: secretKey,
        timestamp: timestamp,
        echostr: echostr,
      );
      final body = <String, dynamic>{
        ...parameters,
        'signature_method': 'HmacSHA256',
        'timestamp': timestamp,
        'echostr': echostr,
        'sign': sign,
      };
      final response = await _client.post(
        Uri.parse('$baseUrl/cfd/openApi/v1/prv/account'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'timestamp': timestamp,
          'signature_method': 'HmacSHA256',
          'echostr': echostr,
        },
        body: jsonEncode(body),
      ).timeout(timeout);

      final decoded = _decodeOrNull(response.body);
      final jsonValid = decoded is Map;
      final apiCode = decoded is Map ? decoded['error_code']?.toString() : null;
      final success = decoded is Map &&
          (decoded['success'] == true ||
              decoded['result'] == true ||
              decoded['result']?.toString().toLowerCase() == 'true' ||
              (apiCode == '0' && decoded['data'] != null));
      final dataPresent = decoded is Map && decoded['data'] is Map && (decoded['data'] as Map).isNotEmpty;
      final httpOk = response.statusCode >= 200 && response.statusCode < 300;
      final status = httpOk && jsonValid && success
          ? DiagnosticStatus.pass
          : DiagnosticStatus.fail;
      final summary = status == DiagnosticStatus.pass
          ? 'پاسخ موفق endpoint خصوصی حساب دریافت شد؛ جزئیات ساختار داده جداگانه گزارش شده است.'
          : _privateFailureSummary(response.statusCode, _header(response, 'content-type'), apiCode, decoded);
      return _stage('10', 'درخواست خصوصی حساب Futures', started,
        status: status,
        summary: summary,
        requestUrl: response.request?.url.toString(),
        httpStatus: response.statusCode,
        contentType: _header(response, 'content-type'),
        server: _header(response, 'server'),
        cfRay: _header(response, 'cf-ray'),
        responsePreview: _preview(response.body),
        errorCode: apiCode,
        checks: [
          DiagnosticCheck(id: 'PRV-TIME-02', name: 'Server-provided timestamp', status: _serverTimestamp == null ? DiagnosticStatus.warning : DiagnosticStatus.pass, details: _serverTimestamp == null ? 'No timestamp field found; local clock used as fallback' : 'Server timestamp used'),
          const DiagnosticCheck(id: 'PRV-REQ-01', name: 'HTTP method and private account endpoint', status: DiagnosticStatus.pass, details: 'POST /cfd/openApi/v1/prv/account'),
          const DiagnosticCheck(id: 'PRV-REQ-02', name: 'JSON request content type', status: DiagnosticStatus.pass, details: 'application/json'),
          DiagnosticCheck(id: 'PRV-REQ-03', name: 'Timestamp header/body consistency', status: body['timestamp'] == timestamp ? DiagnosticStatus.pass : DiagnosticStatus.fail),
          DiagnosticCheck(id: 'PRV-REQ-04', name: 'Signature method header/body consistency', status: body['signature_method'] == 'HmacSHA256' ? DiagnosticStatus.pass : DiagnosticStatus.fail),
          DiagnosticCheck(id: 'PRV-REQ-05', name: 'echostr format', status: echostr.length >= 30 && echostr.length <= 40 && echostr.codeUnits.every((unit) => (unit >= 48 && unit <= 57) || (unit >= 65 && unit <= 90) || (unit >= 97 && unit <= 122)) ? DiagnosticStatus.pass : DiagnosticStatus.fail),
          DiagnosticCheck(id: 'PRV-REQ-06', name: 'HMAC-SHA256 signature format', status: sign.length == 64 && sign.codeUnits.every((unit) => (unit >= 48 && unit <= 57) || (unit >= 97 && unit <= 102)) ? DiagnosticStatus.pass : DiagnosticStatus.fail),
          DiagnosticCheck(id: 'PRV-001', name: 'HTTP response', status: httpOk ? DiagnosticStatus.pass : DiagnosticStatus.fail, details: 'HTTP ${response.statusCode}'),
          DiagnosticCheck(id: 'PRV-002', name: 'JSON response', status: jsonValid ? DiagnosticStatus.pass : DiagnosticStatus.fail, details: jsonValid ? 'Valid JSON' : 'Non-JSON response'),
          DiagnosticCheck(id: 'PRV-003', name: 'API authentication/business result', status: success ? DiagnosticStatus.pass : DiagnosticStatus.fail, details: 'API error_code: ${apiCode ?? 'not available'}'),
          DiagnosticCheck(id: 'PRV-004', name: 'Account data object', status: dataPresent ? DiagnosticStatus.pass : DiagnosticStatus.warning, details: dataPresent ? 'Data object received' : 'API accepted the request but data is absent or not an object'),
        ]);
    } on TimeoutException {
      return _stage('10', 'درخواست خصوصی حساب Futures', started, status: DiagnosticStatus.fail, summary: 'درخواست خصوصی پس از ۱۲۰ ثانیه Timeout شد.',
        checks: [const DiagnosticCheck(id: 'PRV-001', name: 'Private account request', status: DiagnosticStatus.fail, details: 'TimeoutException')]);
    } catch (error) {
      return _stage('10', 'درخواست خصوصی حساب Futures', started, status: DiagnosticStatus.fail, summary: _safeError(error),
        checks: [DiagnosticCheck(id: 'PRV-001', name: 'Private account request', status: DiagnosticStatus.fail, details: _safeError(error))]);
    }
  }

  Future<DiagnosticStageResult> _publicGet(
    String id,
    String title,
    String path, {
    Map<String, String>? query,
  }) async {
    final started = DateTime.now();
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    try {
      final response = await _client.get(uri, headers: const {'Accept': 'application/json'}).timeout(timeout);
      final decoded = _decodeOrNull(response.body);
      if (path == '/cfd/openApi/v1/pub/getTime') {
        _serverTimestamp = _extractTimestamp(decoded);
      }
      final httpOk = response.statusCode >= 200 && response.statusCode < 300;
      final jsonOk = decoded != null;
      final success = decoded is Map
          ? (decoded['success'] == true ||
              decoded['result'] == true ||
              decoded['result']?.toString().toLowerCase() == 'true' ||
              decoded['error_code']?.toString() == '0')
          : decoded is List;
      final passed = httpOk && jsonOk && (success || decoded is List);
      final result = _stage(id, title, started,
        status: passed ? DiagnosticStatus.pass : DiagnosticStatus.fail,
        summary: passed ? 'پاسخ عمومی دریافت شد.' : _publicFailureSummary(response.statusCode, _header(response, 'content-type'), decoded),
        requestUrl: uri.toString(),
        httpStatus: response.statusCode,
        contentType: _header(response, 'content-type'),
        server: _header(response, 'server'),
        cfRay: _header(response, 'cf-ray'),
        responsePreview: _preview(response.body),
        checks: [
          DiagnosticCheck(id: 'PUB-$id-01', name: 'HTTP status', status: httpOk ? DiagnosticStatus.pass : DiagnosticStatus.fail, details: 'HTTP ${response.statusCode}'),
          DiagnosticCheck(id: 'PUB-$id-02', name: 'JSON parsing', status: jsonOk ? DiagnosticStatus.pass : DiagnosticStatus.fail),
          DiagnosticCheck(id: 'PUB-$id-03', name: 'API success indicator', status: success || decoded is List ? DiagnosticStatus.pass : DiagnosticStatus.fail),
        ]);
      return result;
    } on TimeoutException {
      return _stage(id, title, started, status: DiagnosticStatus.fail, summary: 'درخواست عمومی پس از ۱۲۰ ثانیه Timeout شد.',
        requestUrl: uri.toString(), checks: [DiagnosticCheck(id: 'PUB-$id-01', name: 'HTTP request', status: DiagnosticStatus.fail, details: 'TimeoutException')]);
    } catch (error) {
      return _stage(id, title, started, status: DiagnosticStatus.fail, summary: _safeError(error),
        requestUrl: uri.toString(), checks: [DiagnosticCheck(id: 'PUB-$id-01', name: 'HTTP request', status: DiagnosticStatus.fail, details: _safeError(error))]);
    }
  }

  DiagnosticStageResult _responseFailure(String id, String title, DateTime started, http.Response response, String code) {
    return _stage(id, title, started, status: DiagnosticStatus.fail,
      summary: 'HTTP ${response.statusCode}; پاسخ عمومی ناموفق بود.',
      requestUrl: response.request?.url.toString(),
      httpStatus: response.statusCode,
      contentType: _header(response, 'content-type'),
      server: _header(response, 'server'),
      cfRay: _header(response, 'cf-ray'),
      responsePreview: _preview(response.body),
      errorCode: code);
  }

  DiagnosticStageResult _stage(
    String id,
    String title,
    DateTime started, {
    DiagnosticStatus status = DiagnosticStatus.pass,
    required String summary,
    List<DiagnosticCheck> checks = const [],
    int? httpStatus,
    String? contentType,
    String? server,
    String? cfRay,
    String? requestUrl,
    String? responsePreview,
    String? errorCode,
  }) => DiagnosticStageResult(
    stageId: id,
    title: title,
    status: status,
    startedAt: started,
    duration: DateTime.now().difference(started),
    summary: summary,
    checks: checks,
    httpStatus: httpStatus,
    contentType: contentType,
    server: server,
    cfRay: cfRay,
    requestUrl: requestUrl,
    responsePreview: responsePreview,
    errorCode: errorCode,
  );

  dynamic _decode(String body) => jsonDecode(body);
  dynamic _decodeOrNull(String body) {
    try { return jsonDecode(body); } catch (_) { return null; }
  }

  List<Map<String, dynamic>> _asList(dynamic value) {
    dynamic payload = value;
    if (payload is Map) payload = payload['data'] ?? payload['result'] ?? payload['dataList'];
    if (payload is Map) payload = payload['list'] ?? payload['rows'] ?? payload['data'];
    if (payload is! List) return const [];
    return payload.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  int? _extractTimestamp(dynamic value) {
    if (value is! Map) return null;
    final candidates = [value['data'], value['ts'], value['timestamp']];
    for (final candidate in candidates) {
      final parsed = int.tryParse(candidate?.toString() ?? '');
      if (parsed != null && parsed > 1000000000000) return parsed;
    }
    return null;
  }

  String? _header(http.Response response, String key) {
    for (final entry in response.headers.entries) {
      if (entry.key.toLowerCase() == key.toLowerCase()) return entry.value;
    }
    return null;
  }

  String _preview(String body) {
    final safe = body
        .replaceAll(RegExp(r'''["']?(api[_-]?key|secret[_-]?key|sign|signature)["']?\s*[:=]\s*["']?[^"',&\s<]+''', caseSensitive: false), r'$1=[REDACTED]')
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return safe.length <= 1200 ? safe : '${safe.substring(0, 1200)}…';
  }

  String _safeError(Object error) {
    final text = error.toString();
    return text.length <= 500 ? text : text.substring(0, 500);
  }

  String _publicFailureSummary(int status, String? contentType, dynamic decoded) {
    if (status == 403 && (contentType?.toLowerCase().contains('text/html') ?? false)) {
      return 'HTTP 403 با پاسخ HTML؛ احتمال مسدودسازی در لایه Gateway/WAF وجود دارد. منشأ دقیق فقط از روی این کد قطعی نیست.';
    }
    if (decoded == null) return 'پاسخ JSON معتبر نیست (HTTP $status).';
    return 'درخواست عمومی موفق نبود (HTTP $status).';
  }

  String _privateFailureSummary(int status, String? contentType, String? code, dynamic decoded) {
    if (status == 403 && (contentType?.toLowerCase().contains('text/html') ?? false)) {
      return 'HTTP 403 با پاسخ HTML؛ درخواست در لایه HTTP رد شده است. این پاسخ به‌تنهایی خطای API Key یا امضا را اثبات نمی‌کند.';
    }
    if (decoded == null) return 'پاسخ JSON معتبر نیست (HTTP $status).';
    final meaning = _apiErrorDescription(code);
    return 'پاسخ خصوصی ناموفق است؛ API error_code: ${code ?? 'نامشخص'}${meaning == null ? '' : ' — $meaning'} (HTTP $status).';
  }

  String? _apiErrorDescription(String? code) {
    const descriptions = {
      '65': 'IP مجاز برای این API Key پذیرفته نشده است.',
      '10001': 'همگام‌سازی احراز هویت ناموفق است.',
      '10002': 'پارامترهای احراز هویت ناقص‌اند.',
      '10003': 'اعتبارسنجی احراز هویت یا امضا ناموفق است.',
      '10004': 'درخواست از دید سرور منقضی یا Timeout شده است.',
      '10005': 'پارامتر نامعتبر است.',
      '10006': 'مسیر API برای این دسترسی باز نیست.',
      '10007': 'احراز هویت ناموفق است.',
      '10008': 'API Key در سامانه پیدا نشد.',
      '10009': 'API Key مجوز لازم برای این endpoint را ندارد.',
      '10010': 'امضای درخواست نامعتبر است.',
      '10011': 'درخواست تکراری تشخیص داده شده است.',
      '10012': 'محدودیت تعداد درخواست رعایت نشده است.',
      '176': 'API Key نامعتبر است.',
      '177': 'API Key منقضی شده است.',
    };
    return descriptions[code];
  }

  void close() => _client.close();
}
).hasMatch(echostr) ? DiagnosticStatus.pass : DiagnosticStatus.fail),
          DiagnosticCheck(id: 'PRV-REQ-06', name: 'HMAC-SHA256 signature format', status: RegExp(r'^[a-f0-9]{64}
          DiagnosticCheck(id: 'PRV-002', name: 'JSON response', status: jsonValid ? DiagnosticStatus.pass : DiagnosticStatus.fail, details: jsonValid ? 'Valid JSON' : 'Non-JSON response'),
          DiagnosticCheck(id: 'PRV-003', name: 'API authentication/business result', status: success ? DiagnosticStatus.pass : DiagnosticStatus.fail, details: 'API error_code: ${apiCode ?? 'not available'}'),
          DiagnosticCheck(id: 'PRV-004', name: 'Account data object', status: dataPresent ? DiagnosticStatus.pass : DiagnosticStatus.warning, details: dataPresent ? 'Data object received' : 'API accepted the request but data is absent or not an object'),
        ]);
    } on TimeoutException {
      return _stage('10', 'درخواست خصوصی حساب Futures', started, status: DiagnosticStatus.fail, summary: 'درخواست خصوصی پس از ۱۲۰ ثانیه Timeout شد.',
        checks: [const DiagnosticCheck(id: 'PRV-001', name: 'Private account request', status: DiagnosticStatus.fail, details: 'TimeoutException')]);
    } catch (error) {
      return _stage('10', 'درخواست خصوصی حساب Futures', started, status: DiagnosticStatus.fail, summary: _safeError(error),
        checks: [DiagnosticCheck(id: 'PRV-001', name: 'Private account request', status: DiagnosticStatus.fail, details: _safeError(error))]);
    }
  }

  Future<DiagnosticStageResult> _publicGet(
    String id,
    String title,
    String path, {
    Map<String, String>? query,
  }) async {
    final started = DateTime.now();
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    try {
      final response = await _client.get(uri, headers: const {'Accept': 'application/json'}).timeout(timeout);
      final decoded = _decodeOrNull(response.body);
      if (path == '/cfd/openApi/v1/pub/getTime') {
        _serverTimestamp = _extractTimestamp(decoded);
      }
      final httpOk = response.statusCode >= 200 && response.statusCode < 300;
      final jsonOk = decoded != null;
      final success = decoded is Map
          ? (decoded['success'] == true ||
              decoded['result'] == true ||
              decoded['result']?.toString().toLowerCase() == 'true' ||
              decoded['error_code']?.toString() == '0')
          : decoded is List;
      final passed = httpOk && jsonOk && (success || decoded is List);
      final result = _stage(id, title, started,
        status: passed ? DiagnosticStatus.pass : DiagnosticStatus.fail,
        summary: passed ? 'پاسخ عمومی دریافت شد.' : _publicFailureSummary(response.statusCode, _header(response, 'content-type'), decoded),
        requestUrl: uri.toString(),
        httpStatus: response.statusCode,
        contentType: _header(response, 'content-type'),
        server: _header(response, 'server'),
        cfRay: _header(response, 'cf-ray'),
        responsePreview: _preview(response.body),
        checks: [
          DiagnosticCheck(id: 'PUB-$id-01', name: 'HTTP status', status: httpOk ? DiagnosticStatus.pass : DiagnosticStatus.fail, details: 'HTTP ${response.statusCode}'),
          DiagnosticCheck(id: 'PUB-$id-02', name: 'JSON parsing', status: jsonOk ? DiagnosticStatus.pass : DiagnosticStatus.fail),
          DiagnosticCheck(id: 'PUB-$id-03', name: 'API success indicator', status: success || decoded is List ? DiagnosticStatus.pass : DiagnosticStatus.fail),
        ]);
      return result;
    } on TimeoutException {
      return _stage(id, title, started, status: DiagnosticStatus.fail, summary: 'درخواست عمومی پس از ۱۲۰ ثانیه Timeout شد.',
        requestUrl: uri.toString(), checks: [DiagnosticCheck(id: 'PUB-$id-01', name: 'HTTP request', status: DiagnosticStatus.fail, details: 'TimeoutException')]);
    } catch (error) {
      return _stage(id, title, started, status: DiagnosticStatus.fail, summary: _safeError(error),
        requestUrl: uri.toString(), checks: [DiagnosticCheck(id: 'PUB-$id-01', name: 'HTTP request', status: DiagnosticStatus.fail, details: _safeError(error))]);
    }
  }

  DiagnosticStageResult _responseFailure(String id, String title, DateTime started, http.Response response, String code) {
    return _stage(id, title, started, status: DiagnosticStatus.fail,
      summary: 'HTTP ${response.statusCode}; پاسخ عمومی ناموفق بود.',
      requestUrl: response.request?.url.toString(),
      httpStatus: response.statusCode,
      contentType: _header(response, 'content-type'),
      server: _header(response, 'server'),
      cfRay: _header(response, 'cf-ray'),
      responsePreview: _preview(response.body),
      errorCode: code);
  }

  DiagnosticStageResult _stage(
    String id,
    String title,
    DateTime started, {
    DiagnosticStatus status = DiagnosticStatus.pass,
    required String summary,
    List<DiagnosticCheck> checks = const [],
    int? httpStatus,
    String? contentType,
    String? server,
    String? cfRay,
    String? requestUrl,
    String? responsePreview,
    String? errorCode,
  }) => DiagnosticStageResult(
    stageId: id,
    title: title,
    status: status,
    startedAt: started,
    duration: DateTime.now().difference(started),
    summary: summary,
    checks: checks,
    httpStatus: httpStatus,
    contentType: contentType,
    server: server,
    cfRay: cfRay,
    requestUrl: requestUrl,
    responsePreview: responsePreview,
    errorCode: errorCode,
  );

  dynamic _decode(String body) => jsonDecode(body);
  dynamic _decodeOrNull(String body) {
    try { return jsonDecode(body); } catch (_) { return null; }
  }

  List<Map<String, dynamic>> _asList(dynamic value) {
    dynamic payload = value;
    if (payload is Map) payload = payload['data'] ?? payload['result'] ?? payload['dataList'];
    if (payload is Map) payload = payload['list'] ?? payload['rows'] ?? payload['data'];
    if (payload is! List) return const [];
    return payload.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  int? _extractTimestamp(dynamic value) {
    if (value is! Map) return null;
    final candidates = [value['data'], value['ts'], value['timestamp']];
    for (final candidate in candidates) {
      final parsed = int.tryParse(candidate?.toString() ?? '');
      if (parsed != null && parsed > 1000000000000) return parsed;
    }
    return null;
  }

  String? _header(http.Response response, String key) {
    for (final entry in response.headers.entries) {
      if (entry.key.toLowerCase() == key.toLowerCase()) return entry.value;
    }
    return null;
  }

  String _preview(String body) {
    final safe = body
        .replaceAll(RegExp(r'''["']?(api[_-]?key|secret[_-]?key|sign|signature)["']?\s*[:=]\s*["']?[^"',&\s<]+''', caseSensitive: false), r'$1=[REDACTED]')
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return safe.length <= 1200 ? safe : '${safe.substring(0, 1200)}…';
  }

  String _safeError(Object error) {
    final text = error.toString();
    return text.length <= 500 ? text : text.substring(0, 500);
  }

  String _publicFailureSummary(int status, String? contentType, dynamic decoded) {
    if (status == 403 && (contentType?.toLowerCase().contains('text/html') ?? false)) {
      return 'HTTP 403 با پاسخ HTML؛ احتمال مسدودسازی در لایه Gateway/WAF وجود دارد. منشأ دقیق فقط از روی این کد قطعی نیست.';
    }
    if (decoded == null) return 'پاسخ JSON معتبر نیست (HTTP $status).';
    return 'درخواست عمومی موفق نبود (HTTP $status).';
  }

  String _privateFailureSummary(int status, String? contentType, String? code, dynamic decoded) {
    if (status == 403 && (contentType?.toLowerCase().contains('text/html') ?? false)) {
      return 'HTTP 403 با پاسخ HTML؛ درخواست در لایه HTTP رد شده است. این پاسخ به‌تنهایی خطای API Key یا امضا را اثبات نمی‌کند.';
    }
    if (decoded == null) return 'پاسخ JSON معتبر نیست (HTTP $status).';
    final meaning = _apiErrorDescription(code);
    return 'پاسخ خصوصی ناموفق است؛ API error_code: ${code ?? 'نامشخص'}${meaning == null ? '' : ' — $meaning'} (HTTP $status).';
  }

  String? _apiErrorDescription(String? code) {
    const descriptions = {
      '65': 'IP مجاز برای این API Key پذیرفته نشده است.',
      '10001': 'همگام‌سازی احراز هویت ناموفق است.',
      '10002': 'پارامترهای احراز هویت ناقص‌اند.',
      '10003': 'اعتبارسنجی احراز هویت یا امضا ناموفق است.',
      '10004': 'درخواست از دید سرور منقضی یا Timeout شده است.',
      '10005': 'پارامتر نامعتبر است.',
      '10006': 'مسیر API برای این دسترسی باز نیست.',
      '10007': 'احراز هویت ناموفق است.',
      '10008': 'API Key در سامانه پیدا نشد.',
      '10009': 'API Key مجوز لازم برای این endpoint را ندارد.',
      '10010': 'امضای درخواست نامعتبر است.',
      '10011': 'درخواست تکراری تشخیص داده شده است.',
      '10012': 'محدودیت تعداد درخواست رعایت نشده است.',
      '176': 'API Key نامعتبر است.',
      '177': 'API Key منقضی شده است.',
    };
    return descriptions[code];
  }

  void close() => _client.close();
}
).hasMatch(sign) ? DiagnosticStatus.pass : DiagnosticStatus.fail),
          DiagnosticCheck(id: 'PRV-001', name: 'HTTP response', status: httpOk ? DiagnosticStatus.pass : DiagnosticStatus.fail, details: 'HTTP ${response.statusCode}'),
          DiagnosticCheck(id: 'PRV-002', name: 'JSON response', status: jsonValid ? DiagnosticStatus.pass : DiagnosticStatus.fail, details: jsonValid ? 'Valid JSON' : 'Non-JSON response'),
          DiagnosticCheck(id: 'PRV-003', name: 'API authentication/business result', status: success ? DiagnosticStatus.pass : DiagnosticStatus.fail, details: 'API error_code: ${apiCode ?? 'not available'}'),
          DiagnosticCheck(id: 'PRV-004', name: 'Account data object', status: dataPresent ? DiagnosticStatus.pass : DiagnosticStatus.warning, details: dataPresent ? 'Data object received' : 'API accepted the request but data is absent or not an object'),
        ]);
    } on TimeoutException {
      return _stage('10', 'درخواست خصوصی حساب Futures', started, status: DiagnosticStatus.fail, summary: 'درخواست خصوصی پس از ۱۲۰ ثانیه Timeout شد.',
        checks: [const DiagnosticCheck(id: 'PRV-001', name: 'Private account request', status: DiagnosticStatus.fail, details: 'TimeoutException')]);
    } catch (error) {
      return _stage('10', 'درخواست خصوصی حساب Futures', started, status: DiagnosticStatus.fail, summary: _safeError(error),
        checks: [DiagnosticCheck(id: 'PRV-001', name: 'Private account request', status: DiagnosticStatus.fail, details: _safeError(error))]);
    }
  }

  Future<DiagnosticStageResult> _publicGet(
    String id,
    String title,
    String path, {
    Map<String, String>? query,
  }) async {
    final started = DateTime.now();
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    try {
      final response = await _client.get(uri, headers: const {'Accept': 'application/json'}).timeout(timeout);
      final decoded = _decodeOrNull(response.body);
      if (path == '/cfd/openApi/v1/pub/getTime') {
        _serverTimestamp = _extractTimestamp(decoded);
      }
      final httpOk = response.statusCode >= 200 && response.statusCode < 300;
      final jsonOk = decoded != null;
      final success = decoded is Map
          ? (decoded['success'] == true ||
              decoded['result'] == true ||
              decoded['result']?.toString().toLowerCase() == 'true' ||
              decoded['error_code']?.toString() == '0')
          : decoded is List;
      final passed = httpOk && jsonOk && (success || decoded is List);
      final result = _stage(id, title, started,
        status: passed ? DiagnosticStatus.pass : DiagnosticStatus.fail,
        summary: passed ? 'پاسخ عمومی دریافت شد.' : _publicFailureSummary(response.statusCode, _header(response, 'content-type'), decoded),
        requestUrl: uri.toString(),
        httpStatus: response.statusCode,
        contentType: _header(response, 'content-type'),
        server: _header(response, 'server'),
        cfRay: _header(response, 'cf-ray'),
        responsePreview: _preview(response.body),
        checks: [
          DiagnosticCheck(id: 'PUB-$id-01', name: 'HTTP status', status: httpOk ? DiagnosticStatus.pass : DiagnosticStatus.fail, details: 'HTTP ${response.statusCode}'),
          DiagnosticCheck(id: 'PUB-$id-02', name: 'JSON parsing', status: jsonOk ? DiagnosticStatus.pass : DiagnosticStatus.fail),
          DiagnosticCheck(id: 'PUB-$id-03', name: 'API success indicator', status: success || decoded is List ? DiagnosticStatus.pass : DiagnosticStatus.fail),
        ]);
      return result;
    } on TimeoutException {
      return _stage(id, title, started, status: DiagnosticStatus.fail, summary: 'درخواست عمومی پس از ۱۲۰ ثانیه Timeout شد.',
        requestUrl: uri.toString(), checks: [DiagnosticCheck(id: 'PUB-$id-01', name: 'HTTP request', status: DiagnosticStatus.fail, details: 'TimeoutException')]);
    } catch (error) {
      return _stage(id, title, started, status: DiagnosticStatus.fail, summary: _safeError(error),
        requestUrl: uri.toString(), checks: [DiagnosticCheck(id: 'PUB-$id-01', name: 'HTTP request', status: DiagnosticStatus.fail, details: _safeError(error))]);
    }
  }

  DiagnosticStageResult _responseFailure(String id, String title, DateTime started, http.Response response, String code) {
    return _stage(id, title, started, status: DiagnosticStatus.fail,
      summary: 'HTTP ${response.statusCode}; پاسخ عمومی ناموفق بود.',
      requestUrl: response.request?.url.toString(),
      httpStatus: response.statusCode,
      contentType: _header(response, 'content-type'),
      server: _header(response, 'server'),
      cfRay: _header(response, 'cf-ray'),
      responsePreview: _preview(response.body),
      errorCode: code);
  }

  DiagnosticStageResult _stage(
    String id,
    String title,
    DateTime started, {
    DiagnosticStatus status = DiagnosticStatus.pass,
    required String summary,
    List<DiagnosticCheck> checks = const [],
    int? httpStatus,
    String? contentType,
    String? server,
    String? cfRay,
    String? requestUrl,
    String? responsePreview,
    String? errorCode,
  }) => DiagnosticStageResult(
    stageId: id,
    title: title,
    status: status,
    startedAt: started,
    duration: DateTime.now().difference(started),
    summary: summary,
    checks: checks,
    httpStatus: httpStatus,
    contentType: contentType,
    server: server,
    cfRay: cfRay,
    requestUrl: requestUrl,
    responsePreview: responsePreview,
    errorCode: errorCode,
  );

  dynamic _decode(String body) => jsonDecode(body);
  dynamic _decodeOrNull(String body) {
    try { return jsonDecode(body); } catch (_) { return null; }
  }

  List<Map<String, dynamic>> _asList(dynamic value) {
    dynamic payload = value;
    if (payload is Map) payload = payload['data'] ?? payload['result'] ?? payload['dataList'];
    if (payload is Map) payload = payload['list'] ?? payload['rows'] ?? payload['data'];
    if (payload is! List) return const [];
    return payload.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  int? _extractTimestamp(dynamic value) {
    if (value is! Map) return null;
    final candidates = [value['data'], value['ts'], value['timestamp']];
    for (final candidate in candidates) {
      final parsed = int.tryParse(candidate?.toString() ?? '');
      if (parsed != null && parsed > 1000000000000) return parsed;
    }
    return null;
  }

  String? _header(http.Response response, String key) {
    for (final entry in response.headers.entries) {
      if (entry.key.toLowerCase() == key.toLowerCase()) return entry.value;
    }
    return null;
  }

  String _preview(String body) {
    final safe = body
        .replaceAll(RegExp(r'''["']?(api[_-]?key|secret[_-]?key|sign|signature)["']?\s*[:=]\s*["']?[^"',&\s<]+''', caseSensitive: false), r'$1=[REDACTED]')
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return safe.length <= 1200 ? safe : '${safe.substring(0, 1200)}…';
  }

  String _safeError(Object error) {
    final text = error.toString();
    return text.length <= 500 ? text : text.substring(0, 500);
  }

  String _publicFailureSummary(int status, String? contentType, dynamic decoded) {
    if (status == 403 && (contentType?.toLowerCase().contains('text/html') ?? false)) {
      return 'HTTP 403 با پاسخ HTML؛ احتمال مسدودسازی در لایه Gateway/WAF وجود دارد. منشأ دقیق فقط از روی این کد قطعی نیست.';
    }
    if (decoded == null) return 'پاسخ JSON معتبر نیست (HTTP $status).';
    return 'درخواست عمومی موفق نبود (HTTP $status).';
  }

  String _privateFailureSummary(int status, String? contentType, String? code, dynamic decoded) {
    if (status == 403 && (contentType?.toLowerCase().contains('text/html') ?? false)) {
      return 'HTTP 403 با پاسخ HTML؛ درخواست در لایه HTTP رد شده است. این پاسخ به‌تنهایی خطای API Key یا امضا را اثبات نمی‌کند.';
    }
    if (decoded == null) return 'پاسخ JSON معتبر نیست (HTTP $status).';
    return 'پاسخ خصوصی ناموفق است؛ API error_code: ${code ?? 'نامشخص'} (HTTP $status).';
  }

  void close() => _client.close();
}
