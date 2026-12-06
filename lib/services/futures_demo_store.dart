import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/futures_demo_models.dart';

class FuturesDemoStore {
  static const _key='lbank_futures_demo_account_v1';
  double balance=10000, realizedPnl=0, feesPaid=0;
  final List<DemoPosition> positions=[];
  final List<DemoOrder> orders=[];
  Future<void> load() async {
    final prefs=await SharedPreferences.getInstance(); final raw=prefs.getString(_key); if(raw==null)return;
    try {final j=jsonDecode(raw) as Map<String,dynamic>;balance=(j['balance'] as num?)?.toDouble()??10000;realizedPnl=(j['realizedPnl'] as num?)?.toDouble()??0;feesPaid=(j['feesPaid'] as num?)?.toDouble()??0;positions..clear()..addAll((j['positions'] as List? ?? []).map((e)=>DemoPosition.fromJson(Map<String,dynamic>.from(e))));orders..clear()..addAll((j['orders'] as List? ?? []).map((e)=>DemoOrder.fromJson(Map<String,dynamic>.from(e))));}catch(_){}
  }
  Future<void> save() async {final prefs=await SharedPreferences.getInstance();await prefs.setString(_key,jsonEncode({'balance':balance,'realizedPnl':realizedPnl,'feesPaid':feesPaid,'positions':positions.map((e)=>e.toJson()).toList(),'orders':orders.map((e)=>e.toJson()).toList()}));}
  double unrealized(Map<String,DemoTicker> tickers)=>positions.fold(0,(sum,p)=>sum+p.unrealized(tickers[p.symbol]?.mark??tickers[p.symbol]?.last??p.entryPrice));
  double usedMargin()=>positions.fold(0,(sum,p)=>sum+p.margin);
  double freeBalance(Map<String,DemoTicker> tickers)=>balance+realizedPnl-feesPaid+unrealized(tickers)-usedMargin();
  static const takerFeeRate=0.0006; // Clearly disclosed simulation assumption until a verified instrument fee is loaded.
}
