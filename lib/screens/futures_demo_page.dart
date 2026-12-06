import 'package:material_ui/material_ui.dart';
import '../models/futures_demo_models.dart';
import '../services/futures_demo_market_service.dart';
import '../services/futures_demo_store.dart';

class FuturesDemoPage extends StatefulWidget { const FuturesDemoPage({super.key}); @override State<FuturesDemoPage> createState()=>_FuturesDemoPageState(); }
class _FuturesDemoPageState extends State<FuturesDemoPage> {
 final _market=FuturesDemoMarketService(); final _store=FuturesDemoStore(); final _search=TextEditingController(); final _qty=TextEditingController(text:'0.01'); final _limit=TextEditingController(); final _tp=TextEditingController(); final _sl=TextEditingController();
 final Map<String,DemoTicker> _tickers={}; List<DemoTicker> _all=[]; String? _symbol; DemoSide _side=DemoSide.long; DemoOrderType _type=DemoOrderType.market; double _leverage=5; bool _loading=true; String? _error; bool _showPositions=true;
 @override void initState(){super.initState();_market.onTicker=(t){if(!mounted)return;setState(()=>_tickers[t.symbol]=t);_checkTriggers(t);};_init();}
 Future<void> _init() async {await _store.load();await _refresh();}
 Future<void> _refresh() async {setState(()=>_loading=true);try{final list=await _market.fetchAll();if(!mounted)return;setState((){_all=list;for(final t in list){_tickers[t.symbol]=t;}_symbol??=list.any((e)=>e.symbol=='BTCUSDT')?'BTCUSDT':(list.isEmpty?null:list.first.symbol);_error=null;});_market.connect(list.map((e)=>e.symbol).toList());_market.startRestFallback(list.map((e)=>e.symbol).toList());}catch(e){if(mounted)setState(()=>_error=e.toString());}finally{if(mounted)setState(()=>_loading=false);}}
 @override void dispose(){_market.close();_search.dispose();_qty.dispose();_limit.dispose();_tp.dispose();_sl.dispose();super.dispose();}
 double _num(TextEditingController c)=>double.tryParse(c.text.trim())??0;
 String _money(double n)=>n.toStringAsFixed(2);
 void _notify(String s)=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));
 Future<void> _open() async {
  final t=_tickers[_symbol];final q=_num(_qty);final px=_type==DemoOrderType.market?(t?.last??0):_num(_limit);
  if(t==null||px<=0||q<=0){_notify('نماد، قیمت و حجم معتبر وارد کن.');return;}
  final notional=q*px, margin=notional/_leverage, fee=notional*FuturesDemoStore.takerFeeRate;
  if(margin+fee>_store.freeBalance(_tickers)){_notify('موجودی آزاد دمو کافی نیست.');return;}
  final id=DateTime.now().microsecondsSinceEpoch.toString();
  final order=DemoOrder(id:id,symbol:t.symbol,side:_side,type:_type,quantity:q,price:px,leverage:_leverage,status:_type==DemoOrderType.market?DemoOrderStatus.filled:DemoOrderStatus.open,createdAt:DateTime.now().millisecondsSinceEpoch,takeProfit:_num(_tp)>0?_num(_tp):null,stopLoss:_num(_sl)>0?_num(_sl):null);
  _store.orders.insert(0,order);
  if(_type==DemoOrderType.market){_store.feesPaid+=fee;_store.positions.add(DemoPosition(id:id,symbol:t.symbol,side:_side,quantity:q,entryPrice:px,leverage:_leverage,margin:margin,openedAt:order.createdAt,takeProfit:order.takeProfit,stopLoss:order.stopLoss));}
  await _store.save();if(mounted)setState((){});_notify(_type==DemoOrderType.market?'موقعیت دمو باز شد؛ هیچ سفارشی به LBank ارسال نشد.':'سفارش Limit دمو ثبت شد؛ فقط در برنامه ذخیره شد.');
 }
 Future<void> _cancel(DemoOrder o) async {o.status=DemoOrderStatus.cancelled;await _store.save();setState((){});}
 Future<void> _closePosition(DemoPosition p,[double? part]) async {
  final t=_tickers[p.symbol];if(t==null)return;final qty=(part??p.quantity).clamp(0,p.quantity).toDouble();if(qty<=0)return;
  final oldQuantity=p.quantity;final pnl=p.unrealized(t.mark>0?t.mark:t.last)*(qty/oldQuantity);final fee=qty*(t.last)*FuturesDemoStore.takerFeeRate;
  _store.realizedPnl+=pnl;_store.feesPaid+=fee;p.margin*=((oldQuantity-qty)/oldQuantity);p.quantity-=qty;if(p.quantity<1e-10)_store.positions.remove(p);
  await _store.save();if(mounted)setState((){});_notify('موقعیت دمو بسته شد؛ PnL: ${_money(pnl-fee)} USDT');
 }
 void _checkTriggers(DemoTicker t){
  for(final o in [..._store.orders]){
   if(o.status!=DemoOrderStatus.open||o.type!=DemoOrderType.limit||o.symbol!=t.symbol)continue;
   final crossed=o.side==DemoSide.long?t.last<=o.price:t.last>=o.price;
   if(crossed)_fillLimit(o,t);
  }
  for(final p in [..._store.positions]){
   if(p.symbol!=t.symbol)continue;
   final hit=(p.takeProfit!=null&&(p.side==DemoSide.long?t.last>=p.takeProfit!:t.last<=p.takeProfit!))||(p.stopLoss!=null&&(p.side==DemoSide.long?t.last<=p.stopLoss!:t.last>=p.stopLoss!));
   if(hit)_closePosition(p);
  }
 }
 Future<void> _fillLimit(DemoOrder o,DemoTicker t) async {
  if(o.status!=DemoOrderStatus.open)return;
  final margin=o.quantity*o.price/o.leverage,fee=o.quantity*o.price*FuturesDemoStore.takerFeeRate;
  if(margin+fee>_store.freeBalance(_tickers)){o.status=DemoOrderStatus.cancelled;await _store.save();if(mounted)setState((){});return;}
  o.status=DemoOrderStatus.filled;_store.feesPaid+=fee;
  _store.positions.add(DemoPosition(id:o.id,symbol:o.symbol,side:o.side,quantity:o.quantity,entryPrice:o.price,leverage:o.leverage,margin:margin,openedAt:DateTime.now().millisecondsSinceEpoch,takeProfit:o.takeProfit,stopLoss:o.stopLoss));
  await _store.save();if(mounted)setState((){});_notify('سفارش Limit دمو در موتور محلی اجرا شد.');
 }
 @override Widget build(BuildContext context){
  final query=_search.text.trim().toUpperCase();final shown=_all.where((t)=>t.symbol.contains(query)).toList()..sort((a,b)=>b.volume24h.compareTo(a.volume24h));
  final current=_tickers[_symbol];final upnl=_store.unrealized(_tickers);
  return Scaffold(appBar:AppBar(title:const Text('معاملات دمو Futures'),actions:[IconButton(onPressed:_loading?null:_refresh,icon:const Icon(Icons.refresh))]),body:ListView(padding:const EdgeInsets.all(12),children:[
   Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('حساب آزمایشی مستقل',style:TextStyle(fontWeight:FontWeight.bold)),const SizedBox(height:8),Wrap(spacing:16,runSpacing:8,children:[_metric('موجودی',_money(_store.balance)+' USDT'),_metric('آزاد',_money(_store.freeBalance(_tickers))+' USDT'),_metric('PnL شناور',_money(upnl)+' USDT'),_metric('PnL تحقق‌یافته',_money(_store.realizedPnl)+' USDT')]),const SizedBox(height:6),Text('کارمزد فرضی: ${(FuturesDemoStore.takerFeeRate*100).toStringAsFixed(3)}٪ • اهرم تا 20x در موتور دمو',style:Theme.of(context).textTheme.bodySmall)]))),
   TextField(controller:_search,onChanged:(_)=>setState((){}),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),labelText:'جست‌وجوی تمام قراردادهای USDT Futures',border:OutlineInputBorder())),
   ExpansionTile(title:Text('فهرست کامل بازار • ${shown.length} قرارداد'),leading:const Icon(Icons.list_alt),children:shown.map((t)=>ListTile(dense:true,title:Text(t.symbol),subtitle:Text('تغییر ۲۴ساعته: ${(t.change24h*100).toStringAsFixed(2)}٪'),trailing:Text(t.last.toString(),style:const TextStyle(fontWeight:FontWeight.bold)),selected:t.symbol==_symbol,onTap:()=>setState(()=>_symbol=t.symbol))).toList()),
   if(_loading)const LinearProgressIndicator(),
   if(_error!=null)Text('دریافت بازار ناموفق: $_error'),
   const SizedBox(height:8),DropdownButtonFormField<String>(value:shown.any((t)=>t.symbol==_symbol)?_symbol:null,decoration:const InputDecoration(labelText:'نماد قرارداد'),items:shown.map((t)=>DropdownMenuItem(value:t.symbol,child:Text(t.symbol))).toList(),onChanged:(v)=>setState(()=>_symbol=v)),
   if(current!=null)Card(child:Padding(padding:const EdgeInsets.all(12),child:Wrap(spacing:14,runSpacing:8,children:[_metric('آخرین قیمت',current.last.toString()),_metric('Mark',current.mark.toString()),_metric('تغییر ۲۴ساعته','${(current.change24h*100).toStringAsFixed(2)}٪'),_metric('Funding','${(current.fundingRate*100).toStringAsFixed(4)}٪')]))),
   const SizedBox(height:8),SegmentedButton<DemoSide>(segments:const[ButtonSegment(value:DemoSide.long,label:Text('خرید / Long')),ButtonSegment(value:DemoSide.short,label:Text('فروش / Short'))],selected:{_side},onSelectionChanged:(v)=>setState(()=>_side=v.first)),
   const SizedBox(height:8),SegmentedButton<DemoOrderType>(segments:const[ButtonSegment(value:DemoOrderType.market,label:Text('Market')),ButtonSegment(value:DemoOrderType.limit,label:Text('Limit'))],selected:{_type},onSelectionChanged:(v)=>setState(()=>_type=v.first)),
   TextField(controller:_qty,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'حجم قرارداد')),
   if(_type==DemoOrderType.limit)TextField(controller:_limit,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'قیمت Limit')),
   Row(children:[const Text('اهرم'),Expanded(child:Slider(value:_leverage,min:1,max:20,divisions:19,label:'${_leverage.toStringAsFixed(0)}x',onChanged:(v)=>setState(()=>_leverage=v))),Text('${_leverage.toStringAsFixed(0)}x')]),
   Row(children:[Expanded(child:TextField(controller:_tp,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'حد سود (اختیاری)'))),const SizedBox(width:8),Expanded(child:TextField(controller:_sl,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'حد ضرر (اختیاری)')))]),
   const SizedBox(height:8),FilledButton(onPressed:_loading||current==null?null:_open,child:Text(_side==DemoSide.long?'اجرای خرید دمو':'اجرای فروش دمو')),
   const Padding(padding:EdgeInsets.symmetric(vertical:10),child:Text('حالت کاملاً آزمایشی: این صفحه فقط داده عمومی بازار را می‌خواند. هیچ API Key، حساب شخصی یا endpoint ثبت سفارش واقعی استفاده نمی‌شود.',style:TextStyle(fontWeight:FontWeight.w600))),
   const Divider(),Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[Text('موقعیت‌ها (${_store.positions.length})',style:Theme.of(context).textTheme.titleMedium),TextButton(onPressed:()=>setState(()=>_showPositions=!_showPositions),child:Text(_showPositions?'پنهان':'نمایش'))]),
   if(_showPositions) ..._store.positions.map((p){final t=_tickers[p.symbol];final pnl=p.unrealized(t?.mark??p.entryPrice);return Card(child:ListTile(title:Text('${p.symbol} • ${p.side==DemoSide.long?'Long':'Short'}'),subtitle:Text('حجم ${p.quantity} • ورود ${p.entryPrice} • ${p.leverage}x • PnL ${_money(pnl)}'),trailing:PopupMenuButton<String>(onSelected:(v){if(v=='all')_closePosition(p);else _closePosition(p,p.quantity/2);},itemBuilder:(_)=>const[PopupMenuItem(value:'half',child:Text('بستن ۵۰٪')),PopupMenuItem(value:'all',child:Text('بستن کامل'))])));}),
   const Divider(),Text('سفارش‌های Limit دمو',style:Theme.of(context).textTheme.titleMedium),
   ..._store.orders.take(50).map((o)=>Card(child:ListTile(title:Text('${o.symbol} • ${o.side.name} • ${o.type.name}'),subtitle:Text('${o.quantity} @ ${o.price} • ${o.status.name}'),trailing:o.status==DemoOrderStatus.open?TextButton(onPressed:()=>_cancel(o),child:const Text('لغو')):Text(o.status==DemoOrderStatus.cancelled?'لغوشده':'پرشده')))),
  ]));
 }
 Widget _metric(String title,String value)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:const TextStyle(fontSize:12,color:Colors.grey)),Text(value,style:const TextStyle(fontWeight:FontWeight.bold))]);
}
