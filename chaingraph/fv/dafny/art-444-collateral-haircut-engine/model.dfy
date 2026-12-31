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
datatype Tab = Tab(asset:str,bucket:str,cut:M<real>)
datatype Input = Input(id:str,asset:str,bucket:str,mv:real,ccy:str,over:bool,requested:M<real>,reason:str)
datatype Line = Line(src:Input,listed:real,raw:real,h:real,fx:real,effective:real,adjusted:int,miss:bool,unlisted:bool,mismatch:bool)
datatype Terms = Terms(scale:real,fx:real,floor:real,currency:str)
datatype Out = Out(items:seq<Line>,total:int,unlisted:nat,over:nat,miss:nat,he:real,adj:int,net:int)
function P(x:Opt,k:string):Opt { Prop(x,U(k)) }
function T(x:Opt,d:str):str { if x.Some? && x.v.JStr? && |x.v.s|>0 then x.v.s else d }
function Num(x:Opt):M<real> { if x.Some? && x.v.JNum? then Val(x.v.r) else Nil }
function Or(x:M<real>,d:real):real { if x.Val? then x.x else d }
function N(x:Opt,d:real):real { Or(Num(x),d) }
function A(x:Opt):seq<J> { if x.Some? && x.v.JArr? then x.v.a else [] }
function Max(a:real,b:real):real { if a>b then a else b }
opaque function Clamp(x:real):real { if x<0.0 then 0.0 else if x>100.0 then 100.0 else x }
function C(x:real):int { (x*100.0+0.5).Floor }
function R(x:real):O { OReal((C(x) as real)/100.0) }
function Money(c:int):O { OReal((c as real)/100.0) }
function Text(x:str):O { if |x|==0 then ONull else OStr(x) }
function Flag(b:bool,t:string):seq<O> { if b then [OStr(U(t))] else [] }
function Lookup(s:seq<Tab>,a:str,b:str):M<real> {
  if |s|==0 then Nil else if s[0].asset==a && (s[0].bucket==b || |s[0].bucket|==0) then s[0].cut else Lookup(s[1..],a,b)
}
opaque function Scale(x:real,y:real):real { Clamp(x*y) }
opaque function Adjust(mv:real,effective:real):int { C(mv*(1.0-effective/100.0)) }
function Classify(v:Input,s:seq<Tab>,t:Terms):Line {
  var hc:=Lookup(s,v.asset,v.bucket);
  var listed:=Or(hc,100.0);
  var raw:=if v.over then Clamp(Or(v.requested,listed)) else listed;
  var mismatch:=v.ccy!=t.currency;
  var h:=Scale(raw,t.scale); var fx:=if mismatch then Scale(t.fx,t.scale) else 0.0;
  var effective:=Max(Clamp(h+fx),Clamp(t.floor));
  Line(v,listed,raw,h,fx,effective,Adjust(v.mv,effective),v.over && |v.reason|==0,hc.Nil?,mismatch)
}
function Lines(x:seq<Input>,s:seq<Tab>,t:Terms):seq<Line> ensures |Lines(x,s,t)|==|x| {
  seq(|x|,j requires 0<=j<|x|=>Classify(x[j],s,t))
}
function Sum(x:seq<Line>):int { if |x|==0 then 0 else x[0].adjusted+Sum(x[1..]) }
function Count(x:seq<Line>,pick:Line->bool):nat { if |x|==0 then 0 else (if pick(x[0]) then 1 else 0)+Count(x[1..],pick) }
function He(s:seq<Tab>,asset:str,bucket:str):M<real> { if asset==U("cash") then Val(0.0) else Lookup(s,asset,bucket) }
function Compute(x:seq<Input>,s:seq<Tab>,t:Terms,ex:real,asset:str,bucket:str):Out {
  var items:=Lines(x,s,t); var h:=He(s,asset,bucket); var he:=Clamp(Or(h,100.0)*t.scale);
  var total:=Sum(items); var a:=C(ex*(1.0+he/100.0));
  Out(items,total,Count(items,(l:Line)=>l.unlisted)+(if h.Nil? then 1 else 0),Count(items,(l:Line)=>l.src.over),Count(items,(l:Line)=>l.miss),he,a,if a>total then a-total else 0)
}
predicate OneOK(v:Input,s:seq<Tab>,t:Terms,l:Line) {
  var h:=Lookup(s,v.asset,v.bucket);
  l.src==v && l.unlisted==h.Nil? && l.listed==Or(h,100.0) && l.miss==(v.over && |v.reason|==0) &&
  l.raw==(if v.over then Clamp(Or(v.requested,l.listed)) else l.listed) && l.mismatch==(v.ccy!=t.currency) && l.h==Scale(l.raw,t.scale) && l.fx==(if l.mismatch then Scale(t.fx,t.scale) else 0.0) &&
  l.effective==Max(Clamp(l.h+l.fx),Clamp(t.floor)) && l.adjusted==Adjust(v.mv,l.effective)
}
predicate ClassOK(x:seq<Input>,s:seq<Tab>,t:Terms,o:seq<Line>) {
  |x|==|o| && forall j | 0<=j<|x| :: OneOK(x[j],s,t,o[j])
}
lemma Local(v:Input,s:seq<Tab>,t:Terms)
  ensures OneOK(v,s,t,Classify(v,s,t))
{
  var l := Classify(v,s,t);
  var raw := if v.over then Clamp(Or(v.requested,Or(Lookup(s,v.asset,v.bucket),100.0))) else Or(Lookup(s,v.asset,v.bucket),100.0);
  assert l.raw == raw;
  assert l.h == Scale(raw,t.scale);
  assert l.h == Scale(l.raw,t.scale);
}
method TwinCompute(x:seq<Input>,s:seq<Tab>,t:Terms,ex:real,asset:str,bucket:str) returns(o:Out)
  ensures ClassOK(x,s,t,o.items)
  ensures o.total==Sum(o.items)
  ensures o.unlisted==Count(o.items,(l:Line)=>l.unlisted)+(if He(s,asset,bucket).Nil? then 1 else 0)
  ensures o.over==Count(o.items,(l:Line)=>l.src.over) && o.miss==Count(o.items,(l:Line)=>l.miss)
  ensures o.he==Clamp(Or(He(s,asset,bucket),100.0)*t.scale)
  ensures o.adj==C(ex*(1.0+o.he/100.0))
  ensures o.net==(if o.adj>o.total then o.adj-o.total else 0)
{
  o:=Compute(x,s,t,ex,asset,bucket);
  assert |x|==|o.items|;
  forall j | 0<=j<|x|
    ensures OneOK(x[j],s,t,o.items[j])
  {
    assert o.items[j]==Classify(x[j],s,t);
    Local(x[j],s,t);
  }
  assert ClassOK(x,s,t,o.items);
}
method AssertSpec(x:seq<Input>,s:seq<Tab>,t:Terms,ex:real,asset:str,bucket:str) {
  hide *;
  var o := TwinCompute(x,s,t,ex,asset,bucket);
  assert ClassOK(x,s,t,o.items);
  assert o.total==Sum(o.items);
  assert o.unlisted==Count(o.items,(l:Line)=>l.unlisted)+(if He(s,asset,bucket).Nil? then 1 else 0);
  assert o.over==Count(o.items,(l:Line)=>l.src.over) && o.miss==Count(o.items,(l:Line)=>l.miss);
  assert o.he==Clamp(Or(He(s,asset,bucket),100.0)*t.scale);
  assert o.adj==C(ex*(1.0+o.he/100.0));
  assert o.net==(if o.adj>o.total then o.adj-o.total else 0);
}
lemma Witnesses()
  ensures Clamp(120.0)==100.0 && Clamp(-5.0)==0.0
  ensures C(2.005)==201
  ensures He([Tab(U("cash"),[],Val(30.0))],U("cash"),[])==Val(0.0)
  ensures Lookup([Tab([1],[],Val(3.0)),Tab([1],[2],Val(5.0))],[1],[2])==Val(3.0)
{ reveal Clamp; }
function Table(j:J):Tab { var x:=Some(j); Tab(T(P(x,"asset_class"),[]),T(P(x,"maturity_bucket"),[]),Num(P(x,"haircut_pct"))) }
function Item(j:J,i:nat,ccy:str):Input {
  var x:=Some(j); var p:=P(x,"haircut_override_pct"); var over:=p.Some? && !p.v.JNull?;
  Input(T(P(x,"item_id"),U("item-")+NatStr(i)),T(P(x,"asset_class"),U("unclassified")),T(P(x,"maturity_bucket"),[]),Max(0.0,N(P(x,"market_value"),0.0)),
    T(P(x,"currency"),ccy),over,Num(p),if over then T(P(x,"override_reason_code"),[]) else [])
}
function RenderLine(l:Line):O {
  var x:=l.src;
  OObj([(U("item_id"),OStr(x.id)),(U("asset_class"),OStr(x.asset)),(U("maturity_bucket"),Text(x.bucket)),(U("market_value"),R(x.mv)),(U("currency"),OStr(x.ccy)),
    (U("table_haircut_pct"),R(l.listed)),(U("haircut_pct"),R(l.raw)),(U("haircut_scaled_pct"),R(l.h)),(U("fx_haircut_scaled_pct"),R(l.fx)),(U("combined_haircut_pct"),R(l.effective)),
    (U("adjusted_value"),Money(l.adjusted)),(U("currency_mismatch"),OBool(l.mismatch)),(U("unclassified"),OBool(l.unlisted)),(U("override_applied"),OBool(x.over)),(U("override_reason_code"),Text(x.reason))])
}
method Render(pp:Opt,sq:real->real) returns(o:O) {
  var d:=Max(0.0,N(P(pp,"holding_period_days"),10.0)); var scale:=sq(if d>0.0 then d/10.0 else 1.0);
  var table:=A(P(pp,"haircut_table")); var items:=A(P(pp,"collateral_items")); var e:=P(pp,"exposure"); var ccy:=T(P(e,"currency"),U("USD"));
  var ex:=Max(0.0,N(P(e,"amount"),0.0)); var asset:=T(P(e,"asset_class"),U("cash")); var bucket:=T(P(e,"maturity_bucket"),[]);
  var ts:=Terms(scale,Max(0.0,N(P(pp,"fx_haircut_pct"),8.0)),Max(0.0,N(P(pp,"min_haircut_floor_pct"),0.0)),ccy);
  var s:=TwinCompute(seq(|items|,j requires 0<=j<|items|=>Item(items[j],j,ccy)),seq(|table|,j requires 0<=j<|table|=>Table(table[j])),ts,ex,asset,bucket);
  var flags:=Flag(s.miss>0,"CRE22_OVERRIDE_MISSING_REASON_CODE")+Flag(s.miss==0,"CRE22_HAIRCUT_APPLIED")+
    Flag(s.unlisted>0,"CRE22_UNCLASSIFIED_ASSET_CLASS")+Flag(s.net>0,"CRE22_NET_EXPOSURE_UNCOLLATERALIZED");
  o:=OObj([(U("haircut_table_version"),Text(T(P(pp,"haircut_table_version"),[]))),(U("holding_period_days"),OReal(d)),(U("time_scale_factor"),R(scale)),
    (U("exposure_amount"),R(ex)),(U("exposure_currency"),OStr(ccy)),(U("exposure_asset_class"),OStr(asset)),(U("exposure_haircut_scaled_pct"),R(s.he)),(U("exposure_adjusted"),Money(s.adj)),
    (U("item_count"),OInt(|s.items|)),(U("override_count"),OInt(s.over)),(U("override_missing_reason_count"),OInt(s.miss)),(U("unclassified_count"),OInt(s.unlisted)),
    (U("collateral_items"),OArr(MapO(RenderLine,s.items))),(U("collateral_adjusted_total"),Money(s.total)),(U("net_exposure"),Money(s.net)),(U("compliance_flags"),OArr(flags))]);
}
