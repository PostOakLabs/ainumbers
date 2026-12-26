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

const Scale: int := 100000000
function P(x: Opt, k: string): Opt { Prop(x,U(k)) }
predicate Given(v: Opt) { v.Some? && !v.v.JNull? }
function Text(v: Opt): str { if v.Some? && v.v.JStr? then v.v.s else [] }
function Pow10(n: nat): nat ensures Pow10(n)>0 { if n==0 then 1 else 10*Pow10(n-1) }
function Abs(x: int): nat { if x<0 then -x else x }
function Trunc(x: int,y: int): int { if y==0 then 0 else if (x<0)==(y<0) then Abs(x)/Abs(y) else -(Abs(x)/Abs(y)) }
function Mul(x:int,y:int): int { Trunc(x*y,Scale) }
function Div(x:int,y:int): int { Trunc(x*Scale,y) }
function Pos(x:int): nat { if x>0 then x else 0 }
function Min(x:int,y:int): int { if x<y then x else y }
function Max(x:int,y:int): int { if x>y then x else y }
function Digits(s:str): nat { if |s|==0 then 0 else 10*Digits(s[..|s|-1])+Pos(s[|s|-1]-48) }
predicate AllDigits(s:str) { forall i | 0<=i<|s| :: 48<=s[i]<=57 }
function Dot(s:str): nat ensures Dot(s)<=|s| { if |s|==0 || s[0]==46 then 0 else 1+Dot(s[1..]) }
function Fixed(v: Opt): int {
  var s:= if Given(v) then Trim(ToStr(v.v)) else [];
  var neg:= |s|>0 && s[0]==45;
  var t:= if |s|>0 && (neg || s[0]==43) then s[1..] else s;
  var d:=Dot(t);
  var f:=if d<|t| then t[d+1..] else [];
  var n:=if |f|>8 then 8 else |f|;
  if AllDigits(t[..d]) && AllDigits(f) then (if neg then -1 else 1)*(Digits(t[..d])*Scale+Digits(f[..n])*Pow10(8-n)) else 0
}
datatype RMode = Truncate | HalfUp | HalfEven
function Pad(s:str,n:nat): str { if n==0 then s else [48]+Pad(s,n-1) }
function Round(m: RMode,x:int,p:nat): str requires p<=8 {
  var div:=Pow10(8-p);
  var q:=Abs(x)/div; var r:=Abs(x)%div;
  var n:=q+(if m!=Truncate && (2*r>div || (2*r==div && (m==HalfUp || q%2==1))) then 1 else 0);
  var whole:=NatStr(Pos(n/Pow10(p))); var tail:=NatStr(n%Pow10(p));
  var rendered:=if p==0 then whole else whole+[46]+Pad(tail,Pos(p-|tail|));
  (if x<0 && n>0 then [45] else [])+rendered
}
datatype Kind = Hard | Soft | NoHurdle | Invalid
function Type(s: str): Kind { if s==U("hard") then Hard else if s==U("soft") then Soft else if s==U("none") then NoHurdle else Invalid }
datatype Inputs = In(opening:int, closing:int, base:int, mfRate:int, days:int, year:int, positive:bool, pfRate:int, hurdle:int, kind:Kind, prior:int, first:bool, carry:bool, realisation:bool, defaulted:bool, triggered:bool)
datatype Fees = Fees(mgmt:int, ret:int, clears:bool, excess:int, gain:int, mark:int, eligible:int, perf:int, payable:int, accrued:int)
function Compute(a:Inputs): Fees {
  var m:=if a.positive && a.base>0 then Mul(Mul(a.base,a.mfRate),Div(a.days,a.year)) else 0;
  var r:=if a.opening>0 then Div(a.closing-a.opening,a.opening) else 0;
  var clear:=a.kind!=Invalid && r>(if a.kind==NoHurdle then 0 else a.hurdle);
  var e:=Mul(if clear then Pos(r-(if a.kind==Hard then a.hurdle else 0)) else 0,a.opening);
  var g:=Pos(a.closing-a.prior);
  var h:=if a.carry then Max(a.closing,a.prior) else a.closing;
  var b:=if clear && g>0 then Min(g,Pos(e)) else 0;
  var f:=Mul(b,a.pfRate);
  var now:=!a.realisation || a.triggered;
  Fees(m,r,clear,e,g,h,b,f,if now then f else 0,if now then 0 else f)
}
method TwinCompute(a:Inputs) returns(o:Fees)
  ensures o.mgmt == (if a.positive && a.base>0 then Mul(Mul(a.base,a.mfRate),Div(a.days,a.year)) else 0)
  ensures o.ret == (if a.opening>0 then Div(a.closing-a.opening,a.opening) else 0)
  ensures o.clears == (a.kind!=Invalid && o.ret>(if a.kind==NoHurdle then 0 else a.hurdle))
  ensures o.excess == Mul(if o.clears then Pos(o.ret-(if a.kind==Hard then a.hurdle else 0)) else 0,a.opening)
  ensures o.gain == Pos(a.closing-a.prior)
  ensures o.mark == (if a.carry then Max(a.closing,a.prior) else a.closing)
  ensures o.eligible == (if o.clears && o.gain>0 then Min(o.gain,Pos(o.excess)) else 0)
  ensures o.perf == Mul(o.eligible,a.pfRate)
  ensures o.payable == (if !a.realisation || a.triggered then o.perf else 0)
  ensures o.accrued == (if !a.realisation || a.triggered then 0 else o.perf)
{
  o:=Compute(a);
}
method AssertSpec(a:Inputs) {
  hide *;
  var o := TwinCompute(a);
  assert o.mgmt == (if a.positive && a.base>0 then Mul(Mul(a.base,a.mfRate),Div(a.days,a.year)) else 0);
  assert o.ret == (if a.opening>0 then Div(a.closing-a.opening,a.opening) else 0);
  assert o.clears == (a.kind!=Invalid && o.ret>(if a.kind==NoHurdle then 0 else a.hurdle));
  assert o.excess == Mul(if o.clears then Pos(o.ret-(if a.kind==Hard then a.hurdle else 0)) else 0,a.opening);
  assert o.gain == Pos(a.closing-a.prior);
  assert o.mark == (if a.carry then Max(a.closing,a.prior) else a.closing);
  assert o.eligible == (if o.clears && o.gain>0 then Min(o.gain,Pos(o.excess)) else 0);
  assert o.perf == Mul(o.eligible,a.pfRate);
  assert o.payable == (if !a.realisation || a.triggered then o.perf else 0);
  assert o.accrued == (if !a.realisation || a.triggered then 0 else o.perf);
}
lemma Examples()
  ensures Mul(-100000001,1)==-1
  ensures Div(3700000000,36000000000)==10277777
  ensures Div(1,0)==0
  ensures Round(HalfEven,250000000,0)==U("2")
  ensures Round(HalfUp,-250000000,0)==U("-3")
  ensures Round(Truncate,-10000,0)==U("0")
{}
function Row(key: string, v:Opt, x:int,p:nat): seq<O> requires p<=8 {
  if !v.Some? then [] else
    var c:=Fixed(v);
    [OObj([(U("component"),OStr(U(key))),(U("computed"),OStr(Round(Truncate,x,p))),
      (U("charged"),OStr(Round(Truncate,c,p))),(U("delta"),OStr(Round(Truncate,x-c,p))),(U("matches"),OBool(x==c))])]
}
function OptOut(v: Opt): O { if v.Some? && v.v.JNum? then OReal(v.v.r) else ONull }
function Flag(b: bool,t:string):seq<O> { if b then [OStr(U(t))] else [] }
method Render(pp:Opt, days:Opt, yr:Opt) returns (out:O) {
  var rounding:=P(pp,"rounding"); var raw:=P(rounding,"decimal_places");
  var places:=if raw.Some? && raw.v.JNum? && raw.v.r==raw.v.r.Floor as real then raw.v.r.Floor else 2;
  if places<0 || places>6 { out:=OObj([(U("outside_model"),OBool(true))]); return; }
  var p:=places as nat;
  var mod:=Text(P(rounding,"mode"));
  var mode:=if mod==U("truncate") then Truncate else if mod==U("half_even") then HalfEven else HalfUp;
  var nav:=P(pp,"nav"); var mf:=P(pp,"management_fee"); var pf:=P(pp,"performance_fee");
  var opening:=Fixed(P(nav,"opening")); var wat:=P(pf,"high_water_mark"); var first:=!Given(wat);
  var carry:=P(pf,"loss_carryforward")!=Some(JBool(false));
  var ct:=Text(P(pf,"crystallisation")); var rl:=ct==U("realisation");
  var hr:=Text(P(pf,"hurdle_type")); var h:=Type(hr);
  var a:=In(opening,Fixed(P(nav,"closing")),Fixed(P(nav,"fee_base")),Fixed(P(mf,"rate")),Fixed(days),Fixed(yr),
    days.Some? && days.v.JNum? && days.v.r>0.0,Fixed(P(pf,"rate")),Fixed(P(pf,"hurdle_rate")),h,if first then opening else Fixed(wat),first,carry,rl,!rl && ct!=U("period"),P(pf,"realisation_triggered")==Some(JBool(true)));
  var o:=TwinCompute(a);
  var ch:=P(pp,"charged_amounts"); var cm:=P(ch,"management_fee"); var cp:=P(ch,"performance_fee_crystallised"); var ca:=P(ch,"performance_fee_accrued");
  var any:=(cm.Some? && Fixed(cm)!=o.mgmt)||(cp.Some? && Fixed(cp)!=o.payable)||(ca.Some? && Fixed(ca)!=o.accrued);
  var flags:=Flag(!a.positive,"FEE_PERIOD_NOT_POSITIVE")+Flag(a.base<=0,"FEE_BASE_ZERO_OR_NEGATIVE")+Flag(h==Invalid,"ESCALATION_RAISED")
   +Flag(h!=Invalid && h!=NoHurdle && !o.clears,"FEE_HURDLE_NOT_MET")+Flag(first,"FEE_HWM_FIRST_PERIOD")+Flag(o.gain==0,"FEE_HWM_NOT_EXCEEDED")
   +Flag(a.defaulted,"FEE_CRYSTALLISATION_MODE_DEFAULTED_PERIOD")+[OStr(U(if !Given(ch) then "FEE_RECOMPUTE_ONLY" else if any then "FEE_DIFFERS" else "FEE_MATCHES")),OStr(U("FEE_RECOMPUTED"))];
  var pfOut:=OObj([
    (U("hurdle_type"),if h==Invalid then ONull else OStr(hr)),(U("hurdle_rate"),if h==Invalid then ONull else OStr(Round(mode,a.hurdle,p+2))),
    (U("period_return_pct"),OStr(Round(mode,o.ret,p+2))),(U("hurdle_cleared"),if h==Invalid then ONull else OBool(o.clears)),
    (U("hurdle_excess_amount"),if h==Invalid then ONull else OStr(Round(Truncate,Pos(o.excess),p))),
    (U("prior_high_water_mark"),OStr(Round(Truncate,a.prior,p))),(U("first_period_no_prior_hwm"),OBool(first)),
    (U("loss_carryforward"),OBool(carry)),(U("new_high_water_mark"),OStr(Round(Truncate,o.mark,p))),
    (U("hwm_exceeded"),OBool(o.gain>0)),(U("gain_above_hwm"),OStr(Round(Truncate,o.gain,p))),(U("eligible_gain"),OStr(Round(Truncate,o.eligible,p))),
    (U("performance_fee_crystallised"),OStr(Round(Truncate,o.payable,p))),(U("performance_fee_accrued"),OStr(Round(Truncate,o.accrued,p))),
    (U("crystallisation"),OStr(U(if rl then "realisation" else "period")))]);
  out:=OObj([(U("period_days"),OptOut(days)),(U("rounding"),OObj([(U("decimal_places"),OInt(p)),(U("mode"),OStr(U(if mode==HalfEven then "half_even" else if mode==HalfUp then "half_up" else "truncate")))])),
    (U("management_fee_computed"),OStr(Round(Truncate,o.mgmt,p))),(U("performance_fee"),pfOut),(U("recompute_only"),OBool(!Given(ch))),
    (U("diff"),OArr(Row("management_fee",cm,o.mgmt,p)+Row("performance_fee_crystallised",cp,o.payable,p)+Row("performance_fee_accrued",ca,o.accrued,p))),
    (U("compliance_flags"),OArr(flags))]);
}
