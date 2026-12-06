import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:exm1/services/lbank_futures_account_service.dart';

void main() {
  const serverTimestamp = 1796472000123;

  test('uses the exchange server timestamp for the private Futures request', () async {
    final client = _FakeClient([
      http.Response(
        '{"success":true,"result":"true","error_code":0,"data":$serverTimestamp}',
        200,
        headers: {'content-type': 'application/json'},
      ),
      http.Response(
        '{"success":true,"result":"true","error_code":0,"data":{"asset":"USDT","totalBalance":"123.45"}}',
        200,
        headers: {'content-type': 'application/json'},
      ),
    ]);
    final service = LbankFuturesAccountService(client: client);

    final account = await service.testConnection(
      apiKey: 'test-api-key',
      secretKey: 'test-secret-key',
    );

    expect(account.totalBalance, '123.45');
    expect(client.requests, hasLength(2));
    expect(client.requests.first.url.path, '/cfd/openApi/v1/pub/getTime');

    final privateRequest = client.requests.last as http.Request;
    expect(privateRequest.url.path, '/cfd/openApi/v1/prv/account');
    expect(privateRequest.headers['timestamp'], serverTimestamp.toString());
    final body = jsonDecode(privateRequest.body) as Map<String, dynamic>;
    expect(body['timestamp'], serverTimestamp.toString());
    expect(body['productGroup'], 'SwapU');
    expect(body['asset'], 'USDT');

    service.close();
  });

  test('preserves diagnostics when the public server-time endpoint returns HTML 403', () async {
    final client = _FakeClient([
      http.Response(
        '<html><title>Public endpoint denied</title><body>Forbidden</body></html>',
        403,
        headers: {
          'content-type': 'text/html; charset=UTF-8',
          'server': 'cloudflare',
          'cf-ray': 'public-test-ray',
        },
      ),
    ]);
    final service = LbankFuturesAccountService(client: client);

    LbankAccountException? failure;
    try {
      await service.testConnection(
        apiKey: 'test-api-key',
        secretKey: 'test-secret-key',
      );
    } on LbankAccountException catch (error) {
      failure = error;
    }

    expect(failure, isNotNull);
    final error = failure!;
    expect(error.kind, LbankAccountFailure.gatewayRejected);
    expect(error.httpStatus, 403);
    expect(error.stage, 'دریافت زمان سرور');
    expect(error.contentType, contains('text/html'));
    expect(error.server, 'cloudflare');
    expect(error.cfRay, 'public-test-ray');
    expect(error.responsePreview, contains('Public endpoint denied'));
    expect(client.requests, hasLength(1));
    expect(client.requests.single.url.path, '/cfd/openApi/v1/pub/getTime');

    service.close();
  });

  test('preserves safe diagnostics for an HTML HTTP 403 response from the private account endpoint', () async {
    final client = _FakeClient([
      http.Response(
        '{"success":true,"result":"true","error_code":0,"data":$serverTimestamp}',
        200,
        headers: {'content-type': 'application/json'},
      ),
      http.Response(
        '<html><title>Access denied</title><body>Forbidden test-api-key test-secret-key</body></html>',
        403,
        headers: {
          'content-type': 'text/html; charset=UTF-8',
          'server': 'cloudflare',
          'cf-ray': 'private-test-ray',
        },
      ),
    ]);
    final service = LbankFuturesAccountService(client: client);

    LbankAccountException? failure;
    try {
      await service.testConnection(
        apiKey: 'test-api-key',
        secretKey: 'test-secret-key',
      );
    } on LbankAccountException catch (error) {
      failure = error;
    }

    expect(failure, isNotNull);
    final error = failure!;
    expect(error.kind, LbankAccountFailure.gatewayRejected);
    expect(error.httpStatus, 403);
    expect(error.stage, 'خواندن حساب Perpetual Futures');
    expect(error.contentType, contains('text/html'));
    expect(error.server, 'cloudflare');
    expect(error.cfRay, 'private-test-ray');
    expect(error.responsePreview, contains('Access denied'));
    expect(error.responsePreview, contains('Forbidden'));
    expect(error.responsePreview, isNot(contains('test-api-key')));
    expect(error.responsePreview, isNot(contains('test-secret-key')));

    service.close();
  });
}

class _FakeClient extends http.BaseClient {
  _FakeClient(this._responses);

  final List<http.Response> _responses;
  final List<http.BaseRequest> requests = [];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    final response = _responses.removeAt(0);
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(response.body)),
      response.statusCode,
      headers: response.headers,
    );
  }
}
