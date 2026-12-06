class DemoTicker {
  const DemoTicker({required this.symbol, required this.last, required this.mark, required this.change24h, required this.volume24h, required this.fundingRate, required this.timestamp});
  final String symbol;
  final double last, mark, change24h, volume24h, fundingRate;
  final int timestamp;
  factory DemoTicker.fromJson(Map<String, dynamic> j) => DemoTicker(
    symbol: (j['s'] ?? j['symbol'] ?? '').toString().toUpperCase(),
    last: _n(j['c'] ?? j['lastPrice']), mark: _n(j['m'] ?? j['markPrice']),
    change24h: _n(j['p'] ?? j['price24hPcnt']), volume24h: _n(j['v'] ?? j['volume24']),
    fundingRate: _n(j['f'] ?? j['fundingRate']), timestamp: int.tryParse((j['t'] ?? j['ts'] ?? '0').toString()) ?? 0,
  );
  DemoTicker copyWith({double? last, double? mark, double? change24h, double? volume24h, double? fundingRate, int? timestamp}) => DemoTicker(symbol:symbol,last:last??this.last,mark:mark??this.mark,change24h:change24h??this.change24h,volume24h:volume24h??this.volume24h,fundingRate:fundingRate??this.fundingRate,timestamp:timestamp??this.timestamp);
}
double _n(dynamic v) => v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '') ?? 0;

enum DemoSide { long, short }
enum DemoOrderType { market, limit }
enum DemoOrderStatus { open, filled, cancelled }

class DemoPosition {
  DemoPosition({required this.id, required this.symbol, required this.side, required this.quantity, required this.entryPrice, required this.leverage, required this.margin, required this.openedAt, this.takeProfit, this.stopLoss});
  final String id, symbol;
  final DemoSide side;
  double quantity, entryPrice, leverage, margin;
  final int openedAt;
  double? takeProfit, stopLoss;
  double unrealized(double price) => (side == DemoSide.long ? price-entryPrice : entryPrice-price) * quantity;
  Map<String,dynamic> toJson()=>{'id':id,'symbol':symbol,'side':side.name,'quantity':quantity,'entryPrice':entryPrice,'leverage':leverage,'margin':margin,'openedAt':openedAt,'takeProfit':takeProfit,'stopLoss':stopLoss};
  factory DemoPosition.fromJson(Map<String,dynamic> j)=>DemoPosition(id:j['id'].toString(),symbol:j['symbol'].toString(),side:DemoSide.values.byName(j['side']),quantity:_n(j['quantity']),entryPrice:_n(j['entryPrice']),leverage:_n(j['leverage']),margin:_n(j['margin']),openedAt:(j['openedAt'] as num).toInt(),takeProfit:j['takeProfit']==null?null:_n(j['takeProfit']),stopLoss:j['stopLoss']==null?null:_n(j['stopLoss']));
}

class DemoOrder {
  DemoOrder({required this.id,required this.symbol,required this.side,required this.type,required this.quantity,required this.price,required this.leverage,required this.status,required this.createdAt,this.takeProfit,this.stopLoss});
  final String id,symbol;
  final DemoSide side;
  final DemoOrderType type;
  final double quantity,price,leverage;
  DemoOrderStatus status;
  final int createdAt;
  final double? takeProfit, stopLoss;
  Map<String,dynamic> toJson()=>{'id':id,'symbol':symbol,'side':side.name,'type':type.name,'quantity':quantity,'price':price,'leverage':leverage,'status':status.name,'createdAt':createdAt,'takeProfit':takeProfit,'stopLoss':stopLoss};
  factory DemoOrder.fromJson(Map<String,dynamic> j)=>DemoOrder(id:j['id'].toString(),symbol:j['symbol'].toString(),side:DemoSide.values.byName(j['side']),type:DemoOrderType.values.byName(j['type']),quantity:_n(j['quantity']),price:_n(j['price']),leverage:_n(j['leverage']),status:DemoOrderStatus.values.byName(j['status']),createdAt:(j['createdAt'] as num).toInt(),takeProfit:j['takeProfit']==null?null:_n(j['takeProfit']),stopLoss:j['stopLoss']==null?null:_n(j['stopLoss']));
}
