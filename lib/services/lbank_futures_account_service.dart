import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../security/lbank_contract_signer.dart';
import 'lbank_network_client.dart';

/// Read-only account probe for the LBank Contract API (SwapU / USDT).
/// This service never submits, modifies, or cancels an order.
class LbankFuturesAccountService {
  LbankFuturesAccountService({
    http.Client? client,
    LbankContractSigner signer = const LbankContractSigner(),
  })  : _client = client ?? LbankNetworkClient.shared,
        _ownsClient = client != null,
        _signer = signer;

  static const _baseUrl = 'https://lbkperp.lbank.com';
  static const _accountPath = '/cfd/openApi/v1/prv/account';
  static const _productGroup = 'SwapU';
  static const _asset = 'USDT';

  final http.Client _client;
  final bool _ownsClient;
  final LbankContractSigner _signer;

  Future<LbankFuturesAccount> testConnection({
    required String apiKey,
    required String secretKey,
  }) async {
    if (apiKey.trim().isEmpty || secretKey.isEmpty) {
      throw const LbankAccountException(
        'کلیدهای API ذخیره نشده‌اند.',
        kind: LbankAccountFailure.missingCredentials,
      );
    }

    final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    final echostr = _signer.createEchostr();
    final parameters = <String, String>{
      'api_key': apiKey.trim(),
      'asset': _asset,
      'productGroup': _productGroup,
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

    late http.Response response;
    try {
      response = await _client
          .post(
            Uri.parse('$_baseUrl$_accountPath'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'timestamp': timestamp,
              'signature_method': 'HmacSHA256',
              'echostr': echostr,
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(minutes: 2));
    } on TimeoutException {
      throw const LbankAccountException(
        'مهلت پاسخ LBank تمام شد. اتصال اینترنت را بررسی کنید.',
        kind: LbankAccountFailure.timeout,
      );
    } on http.ClientException {
      throw const LbankAccountException(
        'ارتباط امن با سرور LBank برقرار نشد. DNS، TLS و اینترنت را بررسی کنید.',
        kind: LbankAccountFailure.network,
      );
    } catch (_) {
      throw const LbankAccountException(
        'ارتباط با LBank برقرار نشد. تنظیمات شبکه را بررسی کنید.',
        kind: LbankAccountFailure.network,
      );
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      throw LbankAccountException(
        'پاسخ سرور قابل‌خواندن نیست (HTTP ${response.statusCode}).',
        kind: LbankAccountFailure.invalidResponse,
        httpStatus: response.statusCode,
      );
    }

    if (decoded is! Map) {
      throw LbankAccountException(
        'ساختار پاسخ LBank غیرمنتظره است (HTTP ${response.statusCode}).',
        kind: LbankAccountFailure.invalidResponse,
        httpStatus: response.statusCode,
      );
    }
    final payload = Map<String, dynamic>.from(decoded);
    final code = payload['error_code']?.toString();
    final message = (payload['msg'] ?? payload['message'] ?? '').toString();

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _mapApiError(code, message, response.statusCode);
    }

    final result = payload['result'];
    final success = payload['success'];
    final isSuccessful = success == true ||
        result == true ||
        result?.toString().toLowerCase() == 'true' ||
        (code == '0' && payload['data'] != null);

    if (!isSuccessful) {
      throw _mapApiError(code, message, response.statusCode);
    }

    final rawData = payload['data'];
    if (rawData is! Map || rawData.isEmpty) {
      throw const LbankAccountException(
        'کلیدها پاسخ موفق دریافت کردند، اما اطلاعات حساب Futures در پاسخ وجود ندارد؛ اتصال هنوز تأیید نمی‌شود.',
        kind: LbankAccountFailure.noAccountData,
      );
    }

    final data = Map<String, dynamic>.from(rawData);
    return LbankFuturesAccount(
      asset: _AssetValue.findAsset(data, _asset),
      fields: data,
      verifiedAt: DateTime.now(),
    );
  }

  LbankAccountException _mapApiError(
    String? code,
    String message,
    int httpStatus,
  ) {
    final detail = message.isEmpty ? 'بدون توضیح از طرف سرور' : message;
    switch (code) {
      case '1710016':
      case '1710014':
        return LbankAccountException(
          'IP مجاز نیست (کد $code). IP خروجی اینترنت فعلی را در فهرست مجاز API در LBank ثبت کنید.',
          kind: LbankAccountFailure.ipNotAllowed,
          apiCode: code,
          httpStatus: httpStatus,
        );
      case '1710003':
      case '1710020':
      case '1710008':
      case '1710022':
        return LbankAccountException(
          'API Key یا امضای درخواست معتبر نیست (کد $code): $detail',
          kind: LbankAccountFailure.invalidCredentials,
          apiCode: code,
          httpStatus: httpStatus,
        );
      case '1710004':
      case '1710015':
      case '1710018':
      case '1710023':
        return LbankAccountException(
          'مجوز لازم برای خواندن حساب Futures فعال نیست (کد $code): $detail',
          kind: LbankAccountFailure.permissionDenied,
          apiCode: code,
          httpStatus: httpStatus,
        );
      default:
        return LbankAccountException(
          'LBank درخواست خصوصی را نپذیرفت. کد: ${code ?? 'نامشخص'}؛ $detail (HTTP $httpStatus)',
          kind: LbankAccountFailure.apiRejected,
          apiCode: code,
          httpStatus: httpStatus,
        );
    }
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}

enum LbankAccountFailure {
  missingCredentials,
  timeout,
  network,
  invalidResponse,
  noAccountData,
  ipNotAllowed,
  invalidCredentials,
  permissionDenied,
  apiRejected,
}

class LbankAccountException implements Exception {
  const LbankAccountException(
    this.message, {
    required this.kind,
    this.apiCode,
    this.httpStatus,
  });

  final String message;
  final LbankAccountFailure kind;
  final String? apiCode;
  final int? httpStatus;

  @override
  String toString() => message;
}

class LbankFuturesAccount {
  const LbankFuturesAccount({
    required this.asset,
    required this.fields,
    required this.verifiedAt,
  });

  final String? asset;
  final Map<String, dynamic> fields;
  final DateTime verifiedAt;

  String? get totalBalance => _firstValue(const [
        'totalBalance',
        'balance',
        'accountBalance',
        'walletBalance',
        'equity',
      ]);

  String? get availableBalance => _firstValue(const [
        'availableBalance',
        'available',
        'availableMargin',
        'free',
      ]);

  String? _firstValue(List<String> keys) {
    for (final key in keys) {
      final value = fields[key];
      if (value != null && value.toString().isNotEmpty) {
        return value.toString();
      }
    }
    return null;
  }
}

class _AssetValue {
  static String? findAsset(Map<String, dynamic> data, String expected) {
    final value = data['asset'] ?? data['currency'];
    if (value != null) return value.toString();
    final balances = data['balances'];
    if (balances is List) {
      for (final item in balances.whereType<Map>()) {
        final map = Map<String, dynamic>.from(item);
        if ((map['asset'] ?? map['currency'])?.toString().toUpperCase() ==
            expected) {
          return expected;
        }
      }
    }
    return null;
  }
}
