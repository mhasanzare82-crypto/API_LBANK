import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:exm1/services/lbank_network_client.dart';

void main() {
  test('shared LBank transport exposes one stable HTTP client', () {
    final first = LbankNetworkClient.shared;
    final second = LbankNetworkClient.shared;

    expect(first, same(second));
    expect(first, isA<http.Client>());
  });
}
