import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:exm1/models/futures_diagnostic_models.dart';
import 'package:exm1/services/futures_diagnostic_service.dart';

void main() {
  test('configuration stage preserves the V2 read-only contract', () async {
    final service = FuturesDiagnosticService(client: _FakeClient([]));
    final result = await service.runConfiguration();

    expect(result.status, DiagnosticStatus.pass);
    expect(result.checks.any((item) => item.details == 'SwapU'), isTrue);
    expect(result.checks.any((item) => item.details == '120 seconds'), isTrue);
    service.close();
  });

  test('instrument stage sends only the documented public V2 request', () async {
    final client = _FakeClient([
      http.Response(
        jsonEncode([
          {'symbol': 'BTCUSDT', 'symbolName': 'BTC/USDT'},
        ]),
        200,
        headers: {'content-type': 'application/json'},
      ),
    ]);
    final service = FuturesDiagnosticService(client: client);

    final result = await service.runInstrumentList();

    expect(result.status, DiagnosticStatus.pass);
    expect(client.requests, hasLength(1));
    expect(client.requests.single.method, 'GET');
    expect(client.requests.single.url.host, 'lbkperp.lbank.com');
    expect(client.requests.single.url.path, '/cfd/openApi/v1/pub/instrument');
    expect(client.requests.single.url.queryParameters, {'productGroup': 'SwapU'});
    service.close();
  });

  test('BTC symbol stage identifies the contract but does not send .P to API', () async {
    final client = _FakeClient([
      http.Response(
        jsonEncode([
          {'symbol': 'BTCUSDT', 'symbolName': 'BTC/USDT'},
        ]),
        200,
        headers: {'content-type': 'application/json'},
      ),
    ]);
    final service = FuturesDiagnosticService(client: client);

    final result = await service.runBtcSymbol();

    expect(result.status, DiagnosticStatus.pass);
    expect(result.summary, contains('BTCUSDT.P'));
    expect(client.requests.single.url.queryParameters, {'productGroup': 'SwapU'});
    service.close();
  });

  test('HTML 403 response retains safe gateway diagnostics', () async {
    final client = _FakeClient([
      http.Response(
        '<html><title>Forbidden</title><body>Access denied</body><script>{"api_key":"SENSITIVE_KEY","sign":"SENSITIVE_SIGNATURE"}</script></html>',
        403,
        headers: {
          'content-type': 'text/html; charset=utf-8',
          'server': 'cloudflare',
          'cf-ray': 'diagnostic-ray-id',
        },
      ),
    ]);
    final service = FuturesDiagnosticService(client: client);

    final result = await service.runInstrumentList();

    expect(result.stageId, '10');
    expect(result.status, DiagnosticStatus.fail);
    expect(result.httpStatus, 403);
    expect(result.contentType, contains('text/html'));
    expect(result.server, 'cloudflare');
    expect(result.cfRay, 'diagnostic-ray-id');
    expect(result.responsePreview, contains('Forbidden'));
    expect(result.responsePreview, isNot(contains('SENSITIVE_KEY')));
    expect(result.responsePreview, isNot(contains('SENSITIVE_SIGNATURE')));
    expect(result.summary, contains('403'));
    service.close();
  });

  test('timestamp check is warning when server time response has no timestamp field', () async {
    final service = FuturesDiagnosticService(client: _FakeClient([]));
    final result = await service.runTimestampCheck();

    expect(result.status, DiagnosticStatus.warning);
    expect(result.summary, contains('Timestamp'));
    service.close();
  });

  test('private account stage is blocked when credentials are missing', () async {
    final client = _FakeClient([]);
    final service = FuturesDiagnosticService(client: client);

    final result = await service.runPrivateAccount(apiKey: '', secretKey: '');

    expect(result.status, DiagnosticStatus.blocked);
    expect(client.requests, isEmpty);
    service.close();
  });

  test('private HTML 403 is captured with Cloudflare metadata and no account data parsing', () async {
    final client = _FakeClient([
      http.Response(
        '{"success":true,"result":"true","error_code":0,"data":1796472000123}',
        200,
        headers: {'content-type': 'application/json'},
      ),
      http.Response(
        '<html><title>Access denied</title><body>Forbidden</body></html>',
        403,
        headers: {
          'content-type': 'text/html; charset=utf-8',
          'server': 'cloudflare',
          'cf-ray': 'private-diagnostic-ray',
        },
      ),
    ]);
    final service = FuturesDiagnosticService(client: client);

    final result = await service.runPrivateAccount(
      apiKey: 'masked-test-key',
      secretKey: 'masked-test-secret',
    );

    expect(result.status, DiagnosticStatus.fail);
    expect(result.httpStatus, 403);
    expect(result.contentType, contains('text/html'));
    expect(result.server, 'cloudflare');
    expect(result.cfRay, 'private-diagnostic-ray');
    expect(result.responsePreview, contains('Access denied'));
    expect(client.requests, hasLength(2));
    expect(client.requests.last.url.path, '/cfd/openApi/v1/prv/account');
    service.close();
  });

  test('report finds the first failed stage', () {
    final now = DateTime.now();
    final report = DiagnosticReport(startedAt: now, results: [
      DiagnosticStageResult(
        stageId: '01',
        title: 'Configuration',
        status: DiagnosticStatus.pass,
        startedAt: now,
        duration: Duration.zero,
      ),
      DiagnosticStageResult(
        stageId: '02',
        title: 'DNS',
        status: DiagnosticStatus.fail,
        startedAt: now,
        duration: Duration.zero,
      ),
      DiagnosticStageResult(
        stageId: '03',
        title: 'TLS',
        status: DiagnosticStatus.blocked,
        startedAt: now,
        duration: Duration.zero,
      ),
    ]);

    expect(report.firstFailure?.stageId, '02');
  });
}

class _FakeClient extends http.BaseClient {
  _FakeClient(this._responses);

  final List<http.Response> _responses;
  final List<http.BaseRequest> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    if (_responses.isEmpty) {
      throw StateError('Unexpected extra request: ${request.url}');
    }
    final response = _responses.removeAt(0);
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(response.body)),
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  }
}
