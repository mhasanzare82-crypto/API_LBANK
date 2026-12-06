import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:exm1/services/lbank_futures_market_service.dart';

void main() {
  test('requests only the public SwapU instrument list and finds BTCUSDT', () async {
    final client = _FakeClient([
      http.Response(
        jsonEncode([
          {
            'symbol': 'ETHUSDT',
            'symbolName': 'ETH/USDT',
            'minOrderVolume': '0.01',
            'maxOrderVolume': '1000',
            'priceTick': 0.01,
            'volumeTick': 0.001,
            'defaultLeverage': 100,
          },
          {
            'symbol': 'BTCUSDT',
            'symbolName': 'BTC/USDT',
            'minOrderVolume': '0.001',
            'maxOrderVolume': '100',
            'priceTick': 0.1,
            'volumeTick': 0.001,
            'defaultLeverage': 125,
          },
        ]),
        200,
        headers: {'content-type': 'application/json'},
      ),
    ]);
    final service = LbankFuturesMarketService(client: client);

    final result = await service.fetchBtcUsdtPerpetual();

    expect(result, isNotNull);
    expect(result!.symbol, 'BTCUSDT');
    expect(result.displaySymbol, 'BTCUSDT.P');
    expect(result.name, 'BTC/USDT');
    expect(client.requests, hasLength(1));
    final request = client.requests.single;
    expect(request.method, 'GET');
    expect(request.url.host, 'lbkperp.lbank.com');
    expect(request.url.path, '/cfd/openApi/v1/pub/instrument');
    expect(request.url.queryParameters, {'productGroup': 'SwapU'});
    expect(request.url.path, isNot('/cfd/openApi/v1/pub/marketData'));
    expect(request.url.path, isNot('/cfd/openApi/v1/prv/account'));

    service.close();
  });

  test('returns null when BTCUSDT is absent without making another request', () async {
    final client = _FakeClient([
      http.Response(
        jsonEncode([
          {'symbol': 'ETHUSDT', 'symbolName': 'ETH/USDT'},
        ]),
        200,
        headers: {'content-type': 'application/json'},
      ),
    ]);
    final service = LbankFuturesMarketService(client: client);

    final result = await service.fetchBtcUsdtPerpetual();

    expect(result, isNull);
    expect(client.requests, hasLength(1));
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
