import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../security/lbank_contract_signer.dart';
import 'lbank_network_client.dart';

/// Read-only LBank Spot account query. No trading or transfer endpoints exist here.
class LbankSpotAccountService {
  LbankSpotAccountService({
    http.Client? client,
    LbankContractSigner signer = const LbankContractSigner(),
  })  : _client = client ?? LbankNetworkClient.shared,
        _ownsClient = client != null,
        _signer = signer;

  static const _endpoint =
      'https://api.lbkex.com/v2/supplement/user_info_account.do';

  final http.Client _client;
  final bool _ownsClient;
  final LbankContractSigner _signer;

  Future<LbankSpotAccount> fetchAccount({
    required String apiKey,
    required String secretKey,
  }) async {
    if (apiKey.trim().isEmpty || secretKey.isEmpty) {
      throw const LbankSpotException('کلیدهای API ذخیره نشده‌اند.');
    }

    final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    final echostr = _signer.createEchostr();
    final parameters = <String, String>{'api_key': apiKey.trim()};
    final sign = _signer.signHmacSha256(
      parameters: parameters,
      secretKey: secretKey,
      timestamp: timestamp,
      echostr: echostr,
    );

    late http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse(_endpoint),
            headers: {
              'Content-Type': 'application/x-www-form-urlencoded',
              'Accept': 'application/json',
              'timestamp': timestamp,
              'signature_method': 'HmacSHA256',
              'echostr': echostr,
            },
            body: {
              ...parameters,
              'sign': sign,
            },
          )
          .timeout(const Duration(minutes: 2));
    } on TimeoutException {
      throw const LbankSpotException(
        'مهلت پاسخ LBank تمام شد (۲ دقیقه).',
      );
    } on http.ClientException {
      throw const LbankSpotException(
        'ارتباط امن با سرور LBank برقرار نشد؛ DNS، TLS و اینترنت را بررسی کنید.',
      );
    } catch (error) {
      if (error is LbankSpotException) rethrow;
      throw const LbankSpotException('خطای شبکه هنگام اتصال به LBank رخ داد.');
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      throw LbankSpotException(
        'پاسخ سرور قابل‌خواندن نیست (HTTP ${response.statusCode}).',
      );
    }
    if (decoded is! Map) {
      throw const LbankSpotException('ساختار پاسخ LBank معتبر نیست.');
    }
    final payload = Map<String, dynamic>.from(decoded);
    final code = payload['error_code']?.toString();
    final result = payload['result']?.toString().toLowerCase();
    final success = result == 'true' || payload['success'] == true ||
        (code == '0' && payload['data'] is Map);

    if (response.statusCode < 200 || response.statusCode >= 300 || !success) {
      final message = (payload['msg'] ?? payload['message'] ?? 'بدون توضیح').toString();
      throw LbankSpotException(
        'درخواست خصوصی Spot رد شد؛ کد: ${code ?? 'نامشخص'}؛ $message (HTTP ${response.statusCode}).',
      );
    }

    final rawData = payload['data'];
    if (rawData is! Map) {
      throw const LbankSpotException(
        'پاسخ موفق بود اما اطلاعات حساب Spot در آن وجود ندارد.',
      );
    }
    final data = Map<String, dynamic>.from(rawData);
    final rawBalances = data['balances'];
    if (rawBalances is! List) {
      throw const LbankSpotException(
        'پاسخ حساب دریافت شد اما فهرست balances وجود ندارد؛ اتصال Spot تأیید نمی‌شود.',
      );
    }

    final balances = rawBalances
        .whereType<Map>()
        .map((item) => LbankSpotBalance.fromJson(
              Map<String, dynamic>.from(item),
            ))
        .toList(growable: false);

    return LbankSpotAccount(
      uid: data['uid']?.toString(),
      balances: balances,
      canTrade: data['canTrade'] == true,
      canDeposit: data['canDeposit'] == true,
      canWithdraw: data['canWithdraw'] == true,
      verifiedAt: DateTime.now(),
    );
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}

class LbankSpotException implements Exception {
  const LbankSpotException(this.message);
  final String message;
  @override
  String toString() => message;
}

class LbankSpotBalance {
  const LbankSpotBalance({
    required this.asset,
    required this.free,
    required this.locked,
  });

  factory LbankSpotBalance.fromJson(Map<String, dynamic> json) =>
      LbankSpotBalance(
        asset: (json['asset'] ?? '').toString().toUpperCase(),
        free: (json['free'] ?? '0').toString(),
        locked: (json['locked'] ?? '0').toString(),
      );

  final String asset;
  final String free;
  final String locked;

  String get total {
    final freeValue = double.tryParse(free) ?? 0;
    final lockedValue = double.tryParse(locked) ?? 0;
    return (freeValue + lockedValue).toString();
  }
}

class LbankSpotAccount {
  const LbankSpotAccount({
    required this.uid,
    required this.balances,
    required this.canTrade,
    required this.canDeposit,
    required this.canWithdraw,
    required this.verifiedAt,
  });

  final String? uid;
  final List<LbankSpotBalance> balances;
  final bool canTrade;
  final bool canDeposit;
  final bool canWithdraw;
  final DateTime verifiedAt;
}
