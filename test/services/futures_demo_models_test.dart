import 'package:flutter_test/flutter_test.dart';
import 'package:exm1/models/futures_demo_models.dart';
void main(){
 test('parses linear ticker fields',(){final t=DemoTicker.fromJson({'s':'BTCUSDT','c':'65000','m':'64990','p':'0.02','v':'10','f':'0.0001','t':'123'});expect(t.symbol,'BTCUSDT');expect(t.last,65000);expect(t.mark,64990);});
 test('calculates long and short unrealized pnl',(){final l=DemoPosition(id:'1',symbol:'BTCUSDT',side:DemoSide.long,quantity:0.1,entryPrice:100,leverage:5,margin:2,openedAt:1);final s=DemoPosition(id:'2',symbol:'BTCUSDT',side:DemoSide.short,quantity:0.1,entryPrice:100,leverage:5,margin:2,openedAt:1);expect(l.unrealized(110),1);expect(s.unrealized(110),-1);});
}
