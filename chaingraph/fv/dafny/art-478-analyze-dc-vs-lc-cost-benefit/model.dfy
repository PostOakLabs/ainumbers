datatype Num = NoNum | Num(value:real)
datatype Txt = NoText | Txt(value:string)
function N(x:Num):real { if x.Num? then x.value else 0.0 }
function S(x:Txt,fallback:string):string { if x.Txt? && x.value!="" then x.value else fallback }
function Max(a:real,b:real):real { if a>b then a else b }
function Min(a:int,b:int):int { if a<b then a else b }
function Ceil(x:real):int { -((-x).Floor) }
datatype Raw = Raw(i:Num,days:Num,ip:Num,advising:Num,cp:Num,np:Num,af:Num,ac:Num,dc:Num,remit:Num,protest:Num,nonpay:Num,seller:Txt,buyer:Txt,rel:Txt,goods:Txt,lc:Txt)
datatype Output = Output(l:real,d:real,exposure:real,la:real,da:real,score:int,heur:bool,be:real,rec:string,note:string)
method TwinCompute(p:Raw) returns (o:Output)
  ensures o.l == N(p.i)*(N(p.ip)/100.0)*Max(1.0, Ceil(N(p.days)/90.0) as real) + N(p.advising) + N(p.i)*(N(p.cp)/100.0)*Max(1.0, Ceil(N(p.days)/90.0) as real) + N(p.i)*(N(p.np)/100.0) + N(p.af)*N(p.ac)
  ensures o.d == N(p.i)*(N(p.dc)/100.0) + N(p.remit) + (N(p.nonpay)/100.0)*N(p.protest)
  ensures o.exposure == N(p.i)*(N(p.nonpay)/100.0)*0.4
  ensures o.la == o.l
  ensures o.da == o.d + o.exposure
  ensures o.score == Min(100, 50 + (if S(p.buyer, "medium") == "high" then 20 else if S(p.buyer, "medium") == "medium" then 10 else 0) + (if S(p.seller, "medium") == "high" then 10 else 0) + (if S(p.rel, "lt2") == "new" then 10 else if S(p.rel, "lt2") == "lt2" then 5 else 0) + (if S(p.lc, "sight") in {"confirmed_sight", "confirmed_usance"} then 10 else 0) + (if S(p.goods, "shipped") == "manufacture" then 5 else 0))
  ensures o.heur
  ensures o.be == (if N(p.protest)+N(p.i)*0.4 > 0.0 then Max(0.0, (o.l - N(p.i)*(N(p.dc)/100.0) - N(p.remit)) / (N(p.protest)+N(p.i)*0.4) * 100.0) else 0.0)
  ensures o.rec == (if S(p.buyer, "medium") in {"medium", "high"} || S(p.rel, "lt2") in {"new", "lt2"} || S(p.goods, "shipped") == "manufacture" || N(p.nonpay) >= o.be then "LC" else "DC")
  ensures o.note == "lcProtectionScore is a disclosed additive heuristic (0-100), not a computed fact. All USD/percentage figures above it are deterministic fee/break-even arithmetic."
{
  var i := N(p.i);
  var days := N(p.days);
  var quarters := Max(1.0, Ceil(days/90.0) as real);
  var l := i*(N(p.ip)/100.0)*quarters + N(p.advising) + i*(N(p.cp)/100.0)*quarters + i*(N(p.np)/100.0) + N(p.af)*N(p.ac);
  var collect := i*(N(p.dc)/100.0);
  var pr := N(p.nonpay)/100.0;
  var d := collect + N(p.remit) + pr*N(p.protest);
  var exp := i*pr*0.4;
  var b := N(p.protest)+i*0.4;
  var be := if b>0.0 then Max(0.0,(l-collect-N(p.remit))/b*100.0) else 0.0;
  var seller := S(p.seller,"medium");
  var buyer := S(p.buyer,"medium");
  var rel := S(p.rel,"lt2");
  var goods := S(p.goods,"shipped");
  var lc := S(p.lc,"sight");
  var score := 50 + (if buyer=="high" then 20 else if buyer=="medium" then 10 else 0) + (if seller=="high" then 10 else 0) + (if rel=="new" then 10 else if rel=="lt2" then 5 else 0) + (if lc in {"confirmed_sight", "confirmed_usance"} then 10 else 0) + (if goods=="manufacture" then 5 else 0);
  var rec := if buyer in {"medium", "high"} || rel in {"new", "lt2"} || goods=="manufacture" || N(p.nonpay)>=be then "LC" else "DC";
  o := Output(l,d,exp,l,d+exp,Min(100,score),true,be,rec,"lcProtectionScore is a disclosed additive heuristic (0-100), not a computed fact. All USD/percentage figures above it are deterministic fee/break-even arithmetic.");
}
method TwinComputeFull(p:Raw) returns (o:Output) { o := TwinCompute(p); }
method AssertSpec(p:Raw) {
  var o := TwinCompute(p);
  assert o.l == N(p.i)*(N(p.ip)/100.0)*Max(1.0, Ceil(N(p.days)/90.0) as real) + N(p.advising) + N(p.i)*(N(p.cp)/100.0)*Max(1.0, Ceil(N(p.days)/90.0) as real) + N(p.i)*(N(p.np)/100.0) + N(p.af)*N(p.ac);
  assert o.d == N(p.i)*(N(p.dc)/100.0) + N(p.remit) + (N(p.nonpay)/100.0)*N(p.protest);
  assert o.exposure == N(p.i)*(N(p.nonpay)/100.0)*0.4;
  assert o.la == o.l;
  assert o.da == o.d + o.exposure;
  assert o.score == Min(100, 50 + (if S(p.buyer, "medium") == "high" then 20 else if S(p.buyer, "medium") == "medium" then 10 else 0) + (if S(p.seller, "medium") == "high" then 10 else 0) + (if S(p.rel, "lt2") == "new" then 10 else if S(p.rel, "lt2") == "lt2" then 5 else 0) + (if S(p.lc, "sight") in {"confirmed_sight", "confirmed_usance"} then 10 else 0) + (if S(p.goods, "shipped") == "manufacture" then 5 else 0));
  assert o.heur;
  assert o.be == (if N(p.protest)+N(p.i)*0.4 > 0.0 then Max(0.0, (o.l - N(p.i)*(N(p.dc)/100.0) - N(p.remit)) / (N(p.protest)+N(p.i)*0.4) * 100.0) else 0.0);
  assert o.rec == (if S(p.buyer, "medium") in {"medium", "high"} || S(p.rel, "lt2") in {"new", "lt2"} || S(p.goods, "shipped") == "manufacture" || N(p.nonpay) >= o.be then "LC" else "DC");
  assert o.note == "lcProtectionScore is a disclosed additive heuristic (0-100), not a computed fact. All USD/percentage figures above it are deterministic fee/break-even arithmetic.";
}
lemma PublishedLowRiskBreakEven()
  ensures (455.0 - 250.0 - 50.0)/(500.0 + 250000.0*0.4)*100.0 == 15500.0/100500.0
  ensures 0.05 < 15500.0/100500.0
{}
lemma ZeroInvoiceWithNoProtest()
  ensures !(0.0 + 0.0*0.4 > 0.0)
  ensures Max(1.0, Ceil(0.0/90.0) as real) == 1.0
{}
lemma CancellationAtThree()
  ensures (-1.2 + 3.0*0.4) == 0.0
  ensures Max(0.0, 0.0) == 0.0
{}
