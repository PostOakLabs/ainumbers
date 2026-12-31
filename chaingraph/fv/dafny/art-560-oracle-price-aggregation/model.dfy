// Text is a sequence of UTF-16 code units. A JSON number carries its exact value and the text JavaScript prints for it.
type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
// Output values, converted to JavaScript by the driver.
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }
predicate Truthy(v: Opt) {
  v.Some? && match v.v {
    case JNull => false
    case JBool(b) => b
    case JNum(r, _) => r != 0.0
    case JStr(s) => |s| != 0
    case JArr(_) => true
    case JObj(_) => true
  }
}
// String(x) throws a TypeError for an object with its own "toString" member, also inside an array.
predicate Throws(v: J) {
  match v
  case JObj(o) => Find(o, U("toString")).Some?
  case JArr(a) => exists i | 0 <= i < |a| :: Throws(a[i])
  case _ => false
}
function Join(parts: seq<str>, sep: str): str {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + Join(parts[1..], sep)
}
function ToStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
// String.prototype.trim: white space and line terminators.
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: str): str { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimR(TrimL(s)) }
function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
function MapO<T>(f: T -> O, s: seq<T>): seq<O> { seq(|s|, i requires 0 <= i < |s| => f(s[i])) }

datatype M<T> = Nil | Val(x:T)
datatype Mode = NoMode | Filtered | Stake | ThreeVote | Plain
datatype Row = Row(id:str, price:real, weight:M<real>, conf:M<real>)
datatype Stats = Stats(w:real, p:real, n:nat)
datatype Out = Out(price:M<real>, confidence:M<real>, kept:M<nat>, removed:seq<Row>, error:string)
function P(v:Opt,k:string):Opt { Prop(v,U(k)) }
function Text(v:Opt):str { if v.Some? && v.v.JStr? then Trim(v.v.s) else [] }
function Num(v:Opt):M<real> { if v.Some? && v.v.JNum? then Val(v.v.r) else Nil }
function Or(v:M<real>,d:real):real { if v.Val? then v.x else d }
function Abs(x:real):real { if x<0.0 then -x else x }
function Maximum(x:real,y:real):real { if x>y then x else y }
function Round(x:real,scale:real):real requires scale>0.0 { (if x<0.0 then -1.0 else 1.0)*((Abs(x)*scale+0.5).Floor as real)/scale }
function P10(x:real):real { Round(x,10000000000.0) }
function P6(x:real):real { Round(x,1000000.0) }
function Insert<T>(s:seq<T>, v:T, key:T->real):seq<T> ensures |Insert(s,v,key)|==|s|+1 {
  if |s|==0 || key(v)<=key(s[0]) then [v]+s else [s[0]]+Insert(s[1..],v,key)
}
function Sort<T>(s:seq<T>, key:T->real):seq<T> ensures |Sort(s,key)|==|s| {
  if |s|==0 then [] else Insert(Sort(s[1..],key),s[0],key)
}
function Med(s:seq<real>):real requires |s|>0 {
  if |s|%2==1 then s[|s|/2] else (s[|s|/2-1]+s[|s|/2])/2.0
}
function Quart(s:seq<real>,q:nat):real requires |s|>0 && q<4 {
  var ticks:=(|s|-1)*q;
  var lo:=ticks/4; var hi:=(ticks+3)/4;
  s[lo]+(s[hi]-s[lo])*((ticks%4) as real)/4.0
}
function Pick(s:seq<Row>, all:Row->bool):seq<Row> {
  if |s|==0 then [] else (if all(s[0]) then [s[0]] else [])+Pick(s[1..],all)
}
function Values(s:seq<Row>):seq<real> ensures |Values(s)|==|s| { seq(|s|, i requires 0<=i<|s| => s[i].price) }
function Votes(s:seq<Row>):seq<real> ensures |Votes(s)|==3*|s| {
  if |s|==0 then [] else var v:=s[0]; var c:=Or(v.conf,0.0); [v.price,v.price+c,v.price-c]+Votes(s[1..])
}
function Weights(s:seq<Row>):real { if |s|==0 then 0.0 else Or(s[0].weight,0.0)+Weights(s[1..]) }
function Weighted(s:seq<Row>, target:real):real requires |s|>0 {
  var w:=Or(s[0].weight,0.0);
  if w>target || |s|==1 then s[0].price else if w==target then (s[0].price+s[1].price)/2.0 else Weighted(s[1..],target-w)
}
function Sum(s:seq<Row>, byConf:bool):Stats {
  if |s|==0 then Stats(0.0,0.0,0) else
   var t:=Sum(s[1..],byConf); var w:=if byConf then Or(s[0].conf,0.0) else 1.0;
   if w<=0.0 then t else Stats(t.w+w,t.p+w*s[0].price,t.n+1)
}
function Deviation(x:real,m:real):real { if m>0.0 then Abs(x-m)/m*100.0 else 0.0 }
function PriceMedian(s:seq<Row>):real requires |s|>0 { Med(Sort(Values(s),x=>x)) }
function FilteredOut(s:seq<Row>,t:real):Out requires |s|>0 {
  var mid:=PriceMedian(s);
  var kept:=Pick(s,(r:Row)=>Deviation(r.price,mid)<=t);
  var left:=Pick(s,(r:Row)=>Deviation(r.price,mid)>t);
  var a:=Sum(kept,true); var b:=Sum(kept,false);
  var p:=if a.w>0.0 then Val(P10(a.p/a.w)) else if b.w>0.0 then Val(P10(b.p/b.w)) else Nil;
  Out(p,if a.w>0.0 && a.n>0 then Val(P10(a.w/(a.n as real))) else Nil,Val(|kept|),left,"")
}
function VoteOut(s:seq<Row>):Out requires |s|>0 {
  var votes:=Sort(Votes(s),x=>x); var m:=Med(votes);
  Out(Val(P10(m)),Val(P10(Maximum(Abs(m-Quart(votes,1)),Abs(Quart(votes,3)-m)))),Val(|s|),[],"")
}
function WeightedRows(s:seq<Row>):seq<Row> { Sort(Pick(s,(r:Row)=>Or(r.weight,0.0)>0.0),(r:Row)=>r.price) }
function Error(m:Mode,pair:bool,s:seq<Row>):string {
  if m==NoMode then "mode is required."
  else if !pair then "currency_pair is required."
  else if |s|==0 then "submissions must contain at least one entry with a usable price."
  else if m==Stake && |WeightedRows(s)|==0 then "stake_weighted_median_frequency requires at least one submission with a positive weight_pct."
  else if m==ThreeVote && |Pick(s,(r:Row)=>r.conf.Val?)|==0 then "three_vote_confidence_median requires at least one submission with a confidence."
  else ""
}
function Compute(m:Mode,pair:bool,s:seq<Row>,t:real):Out {
  var err:=Error(m,pair,s);
  if err!="" || |s|==0 then Out(Nil,Nil,Nil,[],err)
  else if m==Filtered then FilteredOut(s,t)
  else if m==Stake then var w:=WeightedRows(s); Out(if |w|>0 then Val(P10(Weighted(w,Weights(w)/2.0))) else Nil,Nil,Val(|s|),[],"")
  else if m==ThreeVote then VoteOut(s)
  else Out(Val(P10(PriceMedian(s))),Nil,Val(|s|),[],"")
}
function StakePrice(s:seq<Row>):M<real> {
  var w:=WeightedRows(s);
  if |w|==0 then Nil else Val(P10(Weighted(w,Weights(w)/2.0)))
}
predicate PlainOK(o:Out,s:seq<Row>) {
  |s|>0 && o.price==Val(P10(PriceMedian(s))) && o.confidence.Nil? && |o.removed|==0 && o.kept==Val(|s|)
}
predicate FilterOK(o:Out,s:seq<Row>,t:real) {
  |s|>0 && (var m:=PriceMedian(s); var kept:=Pick(s,(r:Row)=>Deviation(r.price,m)<=t);
  var a:=Sum(kept,true); var b:=Sum(kept,false);
  o.removed==Pick(s,(r:Row)=>Deviation(r.price,m)>t) && o.kept==Val(|kept|) &&
  o.price==(if a.w>0.0 then Val(P10(a.p/a.w)) else if b.w>0.0 then Val(P10(b.p/b.w)) else Nil) &&
  o.confidence==(if a.w>0.0 && a.n>0 then Val(P10(a.w/(a.n as real))) else Nil))
}
predicate ThreeOK(o:Out,s:seq<Row>) {
  |s|>0 && (
    var v:=Sort(Votes(s),x=>x);
    var m:=Med(v);
    o.price==Val(P10(m)) &&
    o.confidence==Val(P10(Maximum(Abs(m-Quart(v,1)),Abs(Quart(v,3)-m)))) && |o.removed|==0 && o.kept==Val(|s|))
}
method TwinCompute(m:Mode,pair:bool,s:seq<Row>,t:real) returns(o:Out)
  ensures o.error==Error(m,pair,s)
  ensures o.error!="" ==> o.price.Nil? && o.confidence.Nil? && o.kept.Nil? && |o.removed|==0
  ensures m.Plain? && !(o.error!="") ==> PlainOK(o,s)
  ensures m.Filtered? && !(o.error!="") ==> FilterOK(o,s,t)
  ensures m.ThreeVote? && !(o.error!="") ==> ThreeOK(o,s)
  ensures m.Stake? && !(o.error!="") ==> o.price==StakePrice(s) && o.confidence.Nil? && o.kept==Val(|s|) && |o.removed|==0
{
  o:=Compute(m,pair,s,t);
}
method AssertSpec(m:Mode,pair:bool,s:seq<Row>,t:real) {
  hide *;
  var o := TwinCompute(m,pair,s,t);
  assert o.error==Error(m,pair,s);
  assert o.error!="" ==> o.price.Nil? && o.confidence.Nil? && o.kept.Nil? && |o.removed|==0;
  assert m.Plain? && !(o.error!="") ==> PlainOK(o,s);
  assert m.Filtered? && !(o.error!="") ==> FilterOK(o,s,t);
  assert m.ThreeVote? && !(o.error!="") ==> ThreeOK(o,s);
  assert m.Stake? && !(o.error!="") ==> o.price==StakePrice(s) && o.confidence.Nil? && o.kept==Val(|s|) && |o.removed|==0;
}
lemma Witnesses()
  ensures Med([1.0,3.0])==2.0
  ensures Quart([1.0,3.0],1)==1.5 && Quart([1.0,3.0],3)==2.5
  ensures Deviation(120.0,100.0)==20.0
  ensures Round(-1.25,10.0)==-1.3
  ensures Weighted([Row([],1.0,Val(2.0),Nil),Row([],3.0,Val(2.0),Nil)],2.0)==2.0
{}
function Parse(s:seq<J>):seq<Row> {
  if |s|==0 then [] else
  var x:=Some(s[0]); var p:=Num(P(x,"price"));
  var tail:=Parse(s[1..]);
  if p.Val? && p.x>0.0 then [Row(Text(P(x,"id")),p.x,Num(P(x,"weight_pct")),Num(P(x,"confidence")))]+tail else tail
}
function N(x:M<real>):O { if x.Val? then OReal(x.x) else ONull }
function Id(x:str):O { if |x|==0 then ONull else OStr(x) }
function ModeOf(t:str):Mode {
  if t==U("median_filtered_confidence_weighted_mean") then Filtered
  else if t==U("stake_weighted_median_frequency") then Stake
  else if t==U("three_vote_confidence_median") then ThreeVote
  else if t==U("plain_median") then Plain else NoMode
}
function Detail(s:seq<Row>,mid:real):seq<O> {
  if |s|==0 then [] else var r:=s[0]; var d:=Deviation(r.price,mid);
  var raw:=Maximum(0.0,d*d-225.0)*Or(r.conf,0.0)*0.001/10000.0;
  [OObj([(U("id"),Id(r.id)),(U("deviation_pct"),OReal(P6(d))),
   (U("outlier_penalty_rate_pct"),OReal(Round(if raw<0.5 then raw else 0.5,100000000.0)))])]+Detail(s[1..],mid)
}
method Render(pp:Opt) returns(v:O) {
  var raw:=P(pp,"submissions"); var items:=if raw.Some? && raw.v.JArr? then raw.v.a else [];
  var rows:=Parse(items); var t:=Or(Num(P(pp,"outlier_threshold_pct")),3.0);
  var th:=if t<0.0 then 3.0 else t; var pair:=Text(P(pp,"currency_pair"));
  var mt:=Text(P(pp,"mode")); var mode:=ModeOf(mt); var o:=TwinCompute(mode,|pair|>0,rows,th);
  var sorted:=Sort(Values(rows),x=>x);
  var low:=if |sorted|>0 then Val(P10(sorted[0])) else Nil;
  var high:=if |sorted|>0 then Val(P10(sorted[|sorted|-1])) else Nil;
  var spread:=if low.Val? && high.Val? && low.x>0.0 then Val(P6((high.x-low.x)/low.x*100.0)) else Nil;
  var count:=|rows|; var f:=(count-1)/3;
  var ft:=if mode==Plain && o.error=="" then OObj([(U("report_count"),OInt(count)),(U("tolerable_faults"),OInt(f)),(U("signatures_required"),OInt(2*f+1))]) else ONull;
  var details:=if |rows|>0 then Detail(o.removed,PriceMedian(rows)) else [];
  v:=OObj([(U("currency_pair"),Id(pair)),(U("epoch"),N(Num(P(pp,"epoch")))),(U("structural_error"),if o.error=="" then ONull else OStr(U(o.error))),
    (U("aggregated_price"),N(o.price)),(U("aggregation_method"),if mode==NoMode then ONull else OStr(mt)),(U("aggregate_confidence"),N(o.confidence)),
    (U("submission_count"),OInt(|items|)),(U("priced_submission_count"),OInt(count)),(U("surviving_count"),if o.kept.Val? then OInt(o.kept.x) else ONull),
    (U("outlier_count"),OInt(|o.removed|)),(U("outliers_flagged"),OArr(MapO((r:Row)=>Id(r.id),o.removed))),(U("outlier_detail"),OArr(details)),
    (U("outlier_threshold_pct"),OReal(P6(th))),(U("price_spread_pct"),N(spread)),(U("min_submitted"),N(low)),(U("max_submitted"),N(high)),(U("fault_tolerance"),ft)]);
}
