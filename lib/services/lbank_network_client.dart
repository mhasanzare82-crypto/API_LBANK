import 'package:http/http.dart' as http;

/// Shared direct HTTP transport for all LBank Spot and Futures services.
///
/// The singleton uses the platform's normal HTTPS routing. It does not add a
/// proxy, tunnel, custom DNS resolver, or Cloudflare intermediary.
class LbankNetworkClient {
  LbankNetworkClient._();

  static final http.Client shared = http.Client();
}
