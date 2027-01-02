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

datatype N = Bad | Num(x: real)
datatype Ops = Ops(fl: real -> real, parse: str -> N)
datatype Flow = Flow(period: nat, cash: real)
datatype Sc = Sc(name: str, w: real, loss: real)
datatype Seg = Seg(id: str, exp: real, ead: real, life: real, lgd: real, sc: seq<Sc>, loss: real)
datatype Weight = Weight(name: str, w: real)
datatype Out = TypeErr | Outside | Done(mode: str, version: str, seg: seq<Seg>, weight: seq<Weight>, total: real, prior: real, charge: real, recovery: real, provision: real, end: real, delta: real, balanced: bool)

function Get(v: J, k: string): Opt { Prop(Some(v), U(k)) }
function Arr(v: Opt): seq<J> { if v.Some? && v.v.JArr? then v.v.a else [] }
function Val(v: Opt, m: Ops): N {
 if v.None? then Bad else match v.v
 case JNum(x, _) => Num(x)
 case JNull => Num(0.0)
 case JBool(b) => Num(if b then 1.0 else 0.0)
 case JObj(_) => Bad
 case _ => m.parse(ToStr(v.v))
}
function Safe(v: Opt, d: real, m: Ops): real { var n := Val(v,m); if n.Num? then n.x else d }
function V(v: J, k: string, m: Ops): real { Safe(Get(v,k),0.0,m) }
function Text(v: Opt,d: str): str { if Truthy(v) && v.Some? then ToStr(v.v) else d }
function Lower(s: str): str { seq(|s|,i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i]+32 else s[i]) }
function Mode(p:J):str {
 var k := Lower(Trim(Text(Get(p,"method"),U("warm"))));
 if k == U("dcf") || k == U("loss_rate") then k else U("warm")
}
function Max(a:real,b:real):real { if a > b then a else b }
function Clamp(a:real):real { if a < 0.0 then 0.0 else if a > 1.0 then 1.0 else a }
function Abs(a:real):real { if a < 0.0 then -a else a }
function R(a:real,k:real,m:Ops):real {
 if k == 0.0 then 0.0 else var b := m.fl(a*k); var i := b.Floor;
 m.fl(((if b-(i as real) >= 0.5 then i+1 else i) as real)/k)
}
function Period(v:J,m:Ops):nat { var n := V(v,"period",m).Floor; if n > 1 then n else 1 }
function Discount(n:nat, d:real, b:real,m:Ops):real { if n == 0 then d else Discount(n-1,m.fl(d*b),b,m) }
function Cf(a:seq<J>,m:Ops):seq<Flow> { seq(|a|,i requires 0 <= i < |a| => Flow(Period(a[i],m),V(a[i],"contractual_payment_usd",m))) }
function Insert(a:seq<Flow>,x:Flow):seq<Flow> { if |a| == 0 || x.period <= a[0].period then [x]+a else [a[0]]+Insert(a[1..],x) }
function Sort(a:seq<Flow>):seq<Flow> { if |a| == 0 then [] else Insert(Sort(a[1..]),a[0]) }
function Pd(a:seq<J>,n:nat,m:Ops):real {
 if |a| == 0 then 0.0 else Clamp(Safe(Some(a[if 1 <= n <= |a| then n-1 else |a|-1]),0.0,m))
}
function Dcf(a:seq<Flow>, pd:seq<J>,lgd:real,b:real, acc:real,m:Ops):real {
 if |a| == 0 then acc else
 var flow := a[0]; var x := m.fl(m.fl(flow.cash*Pd(pd,flow.period,m))*lgd);
 var d := Discount(flow.period,1.0,b,m);
 Dcf(a[1..],pd,lgd,b,m.fl(acc+(if d > 0.0 then m.fl(x/d) else x)),m)
}
function Loss(s:J,mode:str,ead:real,life:real,lgd:real,b:real,m:Ops):real {
 if mode == U("warm") then m.fl(m.fl(ead*Clamp(V(s,"annual_loss_rate_pct",m)))*life)
 else if mode == U("loss_rate") then m.fl(ead*Clamp(V(s,"lifetime_loss_rate_pct",m)))
 else Dcf(Sort(Cf(Arr(Get(s,"cash_flows")),m)),Arr(Get(s,"pd_curve")),lgd,b,0.0,m)
}
function WeightFor(name:Opt,w:seq<J>,m:Ops):N {
 if |w| == 0 || !name.Some? || !name.v.JStr? then Bad else
 var r := w[|w|-1]; var n := Val(Get(r,"weight"),m);
 if Get(r,"scenario") == name && n.Num? then n else WeightFor(name,w[..|w|-1],m)
}
function RawWeight(s:J,w:seq<J>,m:Ops):real {
 var n := WeightFor(Get(s,"scenario"),w,m); var x := Get(s,"weight");
 Max(0.0, if n.Num? then n.x else if x.Some? && x.v.JNum? then x.v.r else 0.0)
}
function Sum(s:seq<real>,acc:real,m:Ops):real { if |s| == 0 then acc else Sum(s[1..],m.fl(acc+s[0]),m) }
function Weighted(a:seq<real>,w:seq<real>,acc:real,m:Ops):real {
 if |a| == 0 || |w| == 0 then acc else Weighted(a[1..],w[1..],m.fl(acc+m.fl(a[0]*w[0])),m)
}
function Scenarios(v:J):seq<J> { Arr(Get(v,"scenarios")) }
function One(v:J,mode:str,w:seq<J>,m:Ops):Seg {
 var ea := V(v,"exposure_balance_usd",m); var ead := Safe(Get(v,"ead_usd"),ea,m);
 var life := Max(0.0,V(v,"remaining_life_years",m)); var lgd := Clamp(V(v,"lgd_pct",m));
 var b := if mode == U("dcf") then m.fl(1.0+m.fl(V(v,"effective_interest_rate_pct",m)/100.0)) else 1.0;
 var ss := Scenarios(v);
 var raw := seq(|ss|,i requires 0<=i<|ss| => RawWeight(ss[i],w,m));
 var sum := Sum(raw,0.0,m);
 var ws := seq(|ss|,i requires 0<=i<|ss| => if sum > 0.0 then m.fl(raw[i]/sum) else m.fl(1.0/(|ss| as real)));
 var losses := seq(|ss|,i requires 0<=i<|ss| => Loss(ss[i],mode,ead,life,lgd,b,m));
 var sc := seq(|ss|,i requires 0<=i<|ss| => Sc(Trim(Text(Get(ss[i],"scenario"),U("scenario_")+IntStr(i))),R(ws[i],1000000.0,m),R(losses[i],100.0,m)));
 Seg(Trim(Text(Get(v,"segment_id"),[])),R(ea,100.0,m),R(ead,100.0,m),life,lgd,sc,R(Weighted(losses,ws,0.0,m),100.0,m))
}
function Segs(p:J):seq<J> { Arr(Get(p,"segments")) }
function Weights(p:J):seq<J> { Arr(Get(p,"forecast_weights")) }
predicate T(v:J,k:string) { var j:=Get(v,k); j.Some? && Throws(j.v) }
predicate AnyT(a:seq<J>,k:string) { exists i | 0<=i<|a| :: T(a[i],k) }
predicate BadInput(p:J) {
 T(p,"method") || T(p,"constants_version") || T(p,"prior_allowance_balance_usd") || T(p,"charge_offs_usd") || T(p,"recoveries_usd")
 || AnyT(Weights(p),"scenario") || AnyT(Weights(p),"weight")
 || exists i | 0<=i<|Segs(p)| :: var v:=Segs(p)[i];
 (T(v,"segment_id") || T(v,"exposure_balance_usd") || T(v,"ead_usd") || T(v,"remaining_life_years") || T(v,"lgd_pct") ||
 (Mode(p)==U("dcf") && |Scenarios(v)|>0 && T(v,"effective_interest_rate_pct")) ||
 (exists j | 0<=j<|Scenarios(v)| :: var s:=Scenarios(v)[j];
 T(s,"scenario") || (Mode(p)==U("warm") && T(s,"annual_loss_rate_pct")) || (Mode(p)==U("loss_rate") && T(s,"lifetime_loss_rate_pct")) ||
 (Mode(p)==U("dcf") && ((exists k | 0<=k<|Arr(Get(s,"pd_curve"))| :: Throws(Arr(Get(s,"pd_curve"))[k])) || AnyT(Arr(Get(s,"cash_flows")),"period") || AnyT(Arr(Get(s,"cash_flows")),"contractual_payment_usd")))))
}
predicate TooLong(p:J,m:Ops) {
 Mode(p)==U("dcf") && (exists i,j,k | 0<=i<|Segs(p)| && 0<=j<|Scenarios(Segs(p)[i])| && 0<=k<|Arr(Get(Scenarios(Segs(p)[i])[j],"cash_flows"))| :: Period(Arr(Get(Scenarios(Segs(p)[i])[j],"cash_flows"))[k],m)>2048)
}
function Total(s:seq<Seg>,m:Ops):real { Sum(seq(|s|,i requires 0<=i<|s| => s[i].loss),0.0,m) }
function Prior(p:J,m:Ops):real { V(p,"prior_allowance_balance_usd",m) }
function Charge(p:J,m:Ops):real { V(p,"charge_offs_usd",m) }
function Recovery(p:J,m:Ops):real { V(p,"recoveries_usd",m) }
function Provision(t:real,p:J,m:Ops):real { m.fl(m.fl(m.fl(t-Prior(p,m))+Charge(p,m))-Recovery(p,m)) }
function End(t:real,p:J,m:Ops):real { m.fl(m.fl(m.fl(Prior(p,m)+Provision(t,p,m))-Charge(p,m))+Recovery(p,m)) }
function Delta(t:real,p:J,m:Ops):real { m.fl(End(t,p,m)-t) }
method TwinCompute(p:J,m:Ops) returns (o:Out)
  ensures o.TypeErr? <==> BadInput(p)
  ensures o.Outside? <==> !BadInput(p) && TooLong(p,m)
  ensures o.Done? ==> o.mode == Mode(p)
  ensures o.Done? ==> o.version == Trim(Text(Get(p,"constants_version"),[]))
  ensures o.Done? ==> |o.seg| == |Segs(p)|
  ensures o.Done? ==> |o.weight| == |Weights(p)|
  ensures o.Done? ==> o.total == R(Total(o.seg,m),100.0,m)
  ensures o.Done? ==> o.prior == R(Prior(p,m),100.0,m)
  ensures o.Done? ==> o.charge == R(Charge(p,m),100.0,m)
  ensures o.Done? ==> o.recovery == R(Recovery(p,m),100.0,m)
  ensures o.Done? ==> o.provision == R(Provision(Total(o.seg,m),p,m),100.0,m)
  ensures o.Done? ==> o.end == R(End(Total(o.seg,m),p,m),100.0,m)
  ensures o.Done? ==> o.delta == R(Delta(Total(o.seg,m),p,m),100.0,m)
  ensures o.Done? ==> (o.balanced <==> Abs(Delta(Total(o.seg,m),p,m)) < m.fl(0.005))
{
 hide BadInput,TooLong,Mode,One,R,Total,Text,Prior,Charge,Recovery,Provision,End,Delta,Get,Weights,Segs;
 if BadInput(p) { return TypeErr; }
 if TooLong(p,m) { return Outside; }
 var mode := Mode(p); var raw := Segs(p); var w := Weights(p);
 var s := seq(|raw|,i requires 0<=i<|raw| => One(raw[i],mode,w,m));
 var fw := seq(|w|,i requires 0<=i<|w| => Weight(Text(Get(w[i],"scenario"),[]), V(w[i],"weight",m)));
 var t := Total(s,m);
 o := Done(mode,Trim(Text(Get(p,"constants_version"),[])),s,fw,R(t,100.0,m),R(Prior(p,m),100.0,m),R(Charge(p,m),100.0,m),R(Recovery(p,m),100.0,m),R(Provision(t,p,m),100.0,m),R(End(t,p,m),100.0,m),R(Delta(t,p,m),100.0,m),Abs(Delta(t,p,m)) < m.fl(0.005));
}
method AssertSpec(p:J,m:Ops) {
 hide *;
 var o := TwinCompute(p,m);
  assert o.TypeErr? <==> BadInput(p);
  assert o.Outside? <==> !BadInput(p) && TooLong(p,m);
  assert o.Done? ==> o.mode == Mode(p);
  assert o.Done? ==> o.version == Trim(Text(Get(p,"constants_version"),[]));
  assert o.Done? ==> |o.seg| == |Segs(p)|;
  assert o.Done? ==> |o.weight| == |Weights(p)|;
  assert o.Done? ==> o.total == R(Total(o.seg,m),100.0,m);
  assert o.Done? ==> o.prior == R(Prior(p,m),100.0,m);
  assert o.Done? ==> o.charge == R(Charge(p,m),100.0,m);
  assert o.Done? ==> o.recovery == R(Recovery(p,m),100.0,m);
  assert o.Done? ==> o.provision == R(Provision(Total(o.seg,m),p,m),100.0,m);
  assert o.Done? ==> o.end == R(End(Total(o.seg,m),p,m),100.0,m);
  assert o.Done? ==> o.delta == R(Delta(Total(o.seg,m),p,m),100.0,m);
  assert o.Done? ==> (o.balanced <==> Abs(Delta(Total(o.seg,m),p,m)) < m.fl(0.005));
}
lemma ClampBoundsExample() ensures Clamp(-0.3)==0.0 && Clamp(1.4)==1.0 {}
lemma OneDiscountStep(m:Ops) ensures Discount(1,1.0,1.25,m)==m.fl(1.25) {}
function BoundaryNote():str { U("PD/LGD/EAD curves and forecast scenario weights are policy inputs supplied by the caller (human/model judgment); this kernel performs only the arithmetic combination into ECL and allowance reconciliation. It does not estimate, calibrate, or validate any PD/LGD/EAD model.") }
function Disambiguation():str { U("CECL (ASC 326) recognizes lifetime expected credit losses from origination -- there is no 3-stage staging transfer regime here, unlike IFRS9 (see tools 196/198/204, a distinct standard). WARM applies an annualized historical loss rate x remaining life; loss-rate applies a lifetime historical loss rate directly (no discounting); DCF discounts period expected shortfalls (contractual cash flow x PD x LGD) at the effective interest rate.") }
