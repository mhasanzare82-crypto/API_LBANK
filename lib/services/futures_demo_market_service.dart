import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../models/futures_demo_models.dart';
import 'lbank_network_client.dart';

class FuturesDemoMarketService {
  FuturesDemoMarketService({http.Client? client}) : _client=client??LbankNetworkClient.shared, _ownsClient=client!=null;
  static const _host='https://openapi.lbank.com';
  static const _ws='wss://openapi.lbank.com/wss/openapi/public';
  final http.Client _client; final bool _ownsClient;
  WebSocket? _socket; StreamSubscription? _subscription; Timer? _reconnect; Timer? _poll;
  bool _closed=false; int _attempt=0;
  void Function(DemoTicker)? onTicker;
  Future<List<DemoTicker>> fetchAll() async {
    final uri=Uri.parse('$_host/api/v3/market/tickers-full');
    final response=await _client.post(uri,headers:{'content-type':'application/json'},body:jsonEncode({'category':'linear'})).timeout(const Duration(seconds:25));
    if(response.statusCode<200||response.statusCode>=300) throw HttpException('LBank market HTTP ${response.statusCode}');
    final root=jsonDecode(response.body);
    if(root is! Map || root['code']!=200) throw FormatException('LBank market response: ${root is Map?root['message']:'invalid response'}');
    final data=root['data']; final list=data is Map?data['list']:null;
    if(list is! List) throw const FormatException('Missing futures ticker list');
    return list.whereType<Map>().map((e)=>DemoTicker.fromJson(Map<String,dynamic>.from(e))).where((e)=>e.symbol.endsWith('USDT')&&e.last>0).toList()..sort((a,b)=>a.symbol.compareTo(b.symbol));
  }
  void connect(List<String> symbols) {
    if(_closed||symbols.isEmpty)return;
    _poll?.cancel();
    _open(symbols);
  }
  Future<void> _open(List<String> symbols) async {
    try {
      final socket=await WebSocket.connect(_ws).timeout(const Duration(seconds:15));
      if(_closed){socket.close();return;}
      _socket=socket;_attempt=0;
      final chunks=[for(var i=0;i<symbols.length;i+=30) symbols.skip(i).take(30).toList()];
      for(final chunk in chunks) {
        socket.add(jsonEncode({'op':'sub','ts':DateTime.now().millisecondsSinceEpoch,'tid':'demo-${DateTime.now().microsecondsSinceEpoch}','tps':[{'t':'tick','ch':'linear','p':{'pairs':chunk}}]}));
      }
      _subscription=socket.listen((event){
        try {
          final decoded=jsonDecode(event.toString());
          if(decoded is Map && decoded['data'] is Map) {
            final ticker=DemoTicker.fromJson(Map<String,dynamic>.from(decoded['data']));
            if(ticker.symbol.isNotEmpty&&ticker.last>0)onTicker?.call(ticker);
          }
        } catch (_) {}
      },onDone:()=>_scheduleReconnect(symbols),onError:(_)=>_scheduleReconnect(symbols),cancelOnError:true);
    } catch (_) { _scheduleReconnect(symbols); }
  }
  void _scheduleReconnect(List<String> symbols) {
    if(_closed)return;
    _reconnect?.cancel();
    final delay=Duration(seconds:(_attempt++<6?1<<_attempt:60).clamp(2,60));
    _reconnect=Timer(delay,()=>_open(symbols));
  }
  void startRestFallback(List<String> symbols) {
    _poll?.cancel();
    _poll=Timer.periodic(const Duration(seconds:8),(_){fetchAll().then((items){for(final item in items){if(symbols.contains(item.symbol))onTicker?.call(item);}}).catchError((_){});});
  }
  void close(){_closed=true;_reconnect?.cancel();_poll?.cancel();_subscription?.cancel();_socket?.close();if(_ownsClient)_client.close();}
}
