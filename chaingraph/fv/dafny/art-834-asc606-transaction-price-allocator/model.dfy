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

datatype N = Bad | Num(n:int)
datatype Ob = Ob(id:str,ssp:N,cap:N,candidate:bool,target:bool)
datatype Scan = Scan(os:seq<Ob>, invalid:bool, duplicate:bool, missing:bool)
datatype Settings = Settings(round:Opt,discount:Opt,residual:Opt)
datatype Row = Row(id:str,amount:int,ssp:N,share:N,discount:int,cap:N,exceeds:bool)
datatype Result = TypeErr | Refused(price:N,cfg:Settings,flags:seq<str>) | Allocated(price:N,cfg:Settings,flags:seq<str>,rows:seq<Row>,ssp:int,total:int,discount:int)
const Limit:int := 1000000000000000
function Get(j:J,k:string):Opt { Prop(Some(j),U(k)) }
function Arr(j:Opt):seq<J> { if j.Some? && j.v.JArr? then j.v.a else [] }
predicate Nullish(j:Opt) { j.None? || j.v.JNull? }
predicate Is(j:Opt,x:string) { j==Some(JStr(U(x))) }
predicate Digits(s:str) { |s|==0 || (48<=s[0]<=57 && Digits(s[1..])) }
function Dec(s:str,n:int):int { if |s|==0 then n else Dec(s[1..],n*10+s[0]-48) }
function ReadNum(j:Opt):N {
 if j.None? then Bad else match j.v
 case JNum(r,_) => if r==(r.Floor as real) && -9007199254740991<=r.Floor<=9007199254740991 then Num(r.Floor) else Bad
 case JStr(s) => var neg:=|s|>0 && s[0]==45; var d:=if neg then s[1..] else s; if 1<=|d|<=20 && Digits(d) then Num((if neg then -1 else 1)*Dec(d,0)) else Bad
 case _ => Bad
}
function I(n:N):int { if n.Num? then n.n else 0 }
function AddFlag(p:bool,n:string):seq<str> { if p then [U(n)] else [] }
function Pick(v:Opt,a:seq<string>):Opt { if exists i | 0<=i<|a| :: Is(v,a[i]) then v else None }
function Price(p:J):N { ReadNum(Get(p,"transaction_price_minor")) }
function Rules(p:J):Settings {
 Settings(Pick(Get(p,"rounding_rule"),["largest_remainder","half_up_remainder_to_largest"]),Pick(Get(p,"discount_handling"),["proportional","assign","none"]),Pick(Get(p,"residual_approach"),["off","on"]))
}
function Raw(p:J):seq<J> { Arr(Get(p,"obligations")) }
function Top(p:J):seq<str> {
 var c:=Rules(p); var a:=Price(p); var n:=|Raw(p)|;
 AddFlag(a.Bad? || I(a)<0 || I(a)>Limit,"TRANSACTION_PRICE_INVALID_OR_MISSING")+
 AddFlag(c.round.None?,"ROUNDING_RULE_INVALID_OR_MISSING")+
 AddFlag(c.discount.None?,"DISCOUNT_HANDLING_INVALID_OR_MISSING")+
 AddFlag(c.residual.None?,"RESIDUAL_APPROACH_INVALID_OR_MISSING")+
 AddFlag(n==0,"OBLIGATIONS_MISSING")+AddFlag(n>64,"MAX_OBLIGATIONS_EXCEEDED")
}
predicate IsAlphaNum(x:int) { 48<=x<=57 || 97<=x<=122 }
predicate GoodId(x:Opt) { x.Some? && x.v.JStr? && 1<=|x.v.s|<=64 && IsAlphaNum(x.v.s[0]) && (forall i | 1<=i<|x.v.s| :: IsAlphaNum(x.v.s[i]) || x.v.s[i]==45 || x.v.s[i]==95) }
function On(p:J):bool { Is(Rules(p).residual,"on") }
function ResidId(p:J):str { var j:=Get(p,"residual_obligation_id"); if Nullish(j) || j.None? then [] else ToStr(j.v) }
predicate BadText(p:J) { var j:=Get(p,"residual_obligation_id"); j.Some? && Throws(j.v) }
function Walk(a:seq<J>,enabled:bool,rid:str,s:Scan,ids:set<str>):Scan {
 if |a|==0 then s else var p:=a[0]; var id:=Get(p,"id");
 if !GoodId(id) || !id.Some? || !id.v.JStr? then Walk(a[1..],enabled,rid,s.(invalid:=true),ids)
 else if id.v.s in ids then Walk(a[1..],enabled,rid,s.(duplicate:=true),ids)
 else var res:=enabled && id.v.s==rid; var x:=Get(p,"ssp_minor"); var y:=Get(p,"cap_minor"); var nx:=ReadNum(x); var ny:=ReadNum(y);
 var bad:=(!Nullish(x) && (nx.Bad? || I(nx)<=0 || I(nx)>Limit)) || (!Nullish(y) && (ny.Bad? || I(ny)<0 || I(ny)>Limit));
 Walk(a[1..],enabled,rid,Scan(s.os+[Ob(id.v.s,nx,ny,Get(p,"residual_candidate")==Some(JBool(true)),res)],s.invalid || bad,s.duplicate,s.missing || (Nullish(x) && !res)),ids+{id.v.s})
}
function Obs(p:J):Scan { Walk(Raw(p),On(p),ResidId(p),Scan([],false,false,false),{}) }
function Assign(p:J):seq<J> { Arr(Get(p,"discount_assigned_ids")) }
predicate Known(a:seq<Ob>,j:J) { j.JStr? && (exists i | 0<=i<|a| :: a[i].id==j.s) }
function ObFlags(p:J,s:Scan):seq<str> {
 var a:=Assign(p); var ass:=Is(Rules(p).discount,"assign") && !On(p);
 AddFlag(s.invalid,"OBLIGATION_FIELD_INVALID")+AddFlag(s.duplicate,"DUPLICATE_OBLIGATION_ID")+AddFlag(s.missing,"SSP_MISSING")+
 AddFlag(On(p) && !(exists i | 0<=i<|s.os| :: s.os[i].target && s.os[i].candidate),"RESIDUAL_TARGET_INVALID")+
 AddFlag(ass && |a|==0,"DISCOUNT_ASSIGNMENT_MISSING")+
 AddFlag(ass && (exists i | 0<=i<|a| :: !Known(s.os,a[i])),"DISCOUNT_ASSIGNMENT_ID_UNKNOWN")
}
function Sum(v:seq<int>):int { if |v|==0 then 0 else v[0]+Sum(v[1..]) }
function SumSsp(a:seq<Ob>):int { if |a|==0 then 0 else I(a[0].ssp)+SumSsp(a[1..]) }
function Others(a:seq<Ob>):int { if |a|==0 then 0 else (if a[0].target then 0 else I(a[0].ssp))+Others(a[1..]) }
function Listed(a:seq<Ob>,ids:seq<J>):int { if |a|==0 then 0 else (if JStr(a[0].id) in ids then I(a[0].ssp) else 0)+Listed(a[1..],ids) }
function Lex(a:str,b:str):bool { if |a|==0 then |b|>0 else if |b|==0 then false else if a[0]==b[0] then Lex(a[1..],b[1..]) else a[0]<b[0] }
function Better(a:Ob,b:Ob,x:int,y:int):bool { if x!=y then x>y else if I(a.ssp)!=I(b.ssp) then I(a.ssp)>I(b.ssp) else Lex(a.id,b.id) }
function Rank(a:seq<Ob>,rs:seq<int>,b:Ob,r:int):nat { if |a|==0 || |rs|==0 then 0 else (if Better(a[0],b,rs[0],r) then 1 else 0)+Rank(a[1..],rs[1..],b,r) }
function RuleFlags(p:J,s:seq<Ob>):seq<str> {
 var d:=SumSsp(s)-I(Price(p));
 if On(p) || d<=0 then [] else if Is(Rules(p).discount,"assign") then AddFlag(d>Listed(s,Assign(p)),"DISCOUNT_EXCEEDS_ASSIGNED_SSP") else AddFlag(Is(Rules(p).discount,"none"),"PRICE_BELOW_SSP_NO_DISCOUNT_RULE")
}
function RawAlloc(p:J,a:seq<Ob>):seq<int> {
 var price:=I(Price(p)); var total:=SumSsp(a);
 if On(p) then seq(|a|,i requires 0<=i<|a| => if a[i].target then price-Others(a) else I(a[i].ssp)) else
 var selected:=price<total && Is(Rules(p).discount,"assign"); var ids:=Assign(p);
 var d:=total-price; var den:=if selected then Listed(a,ids) else total;
 var num:=seq(|a|,i requires 0<=i<|a| => I(a[i].ssp)*(if !selected then price else if JStr(a[i].id) in ids then den-d else den));
 var q:=seq(|a|,i requires 0<=i<|a| => if den==0 then 0 else num[i]/den);
 var r:=seq(|a|,i requires 0<=i<|a| => if den==0 then 0 else num[i]%den);
 if Is(Rules(p).round,"largest_remainder") then
  var left:=price-Sum(q); seq(|a|,i requires 0<=i<|a| => q[i]+(if Rank(a,r,a[i],r[i])<left then 1 else 0))
 else var hr:=seq(|a|,i requires 0<=i<|a| => q[i]+(if 2*r[i]>=den then 1 else 0));
 var diff:=price-Sum(hr); var z:=seq(|a|,i requires 0<=i<|a| => 0);
 seq(|a|,i requires 0<=i<|a| => hr[i]+(if Rank(a,z,a[i],0)==0 then diff else 0))
}
function ToRow(a:Ob,x:int,d:bool,s:int):Row {
 Row(a.id,x,a.ssp,if a.ssp.Bad? || s==0 then Bad else Num(I(a.ssp)*10000/s),if d then I(a.ssp)-x else 0,a.cap,a.cap.Num? && x>I(a.cap))
}
function Ds(r:seq<Row>):int { if |r|==0 then 0 else r[0].discount+Ds(r[1..]) }
predicate Caps(r:seq<Row>) { exists i | 0<=i<|r| :: r[i].exceeds }
predicate Negs(r:seq<Row>) { exists i | 0<=i<|r| :: r[i].amount<0 }
function TotalRows(r:seq<Row>):int { if |r|==0 then 0 else r[0].amount+TotalRows(r[1..]) }
predicate Rejected(p:J) { |Top(p)|>0 || (!BadText(p) && (|ObFlags(p,Obs(p))|>0 || |RuleFlags(p,Obs(p).os)|>0)) }
method Warnings(neg:bool,over:bool,cap:bool,low:bool) returns (f:seq<str>)
  ensures U("RESIDUAL_NEGATIVE_OR_ZERO") in f <==> neg
  ensures U("PRICE_EXCEEDS_TOTAL_SSP") in f <==> over
  ensures U("ALLOCATION_EXCEEDS_CAP") in f <==> cap
  ensures U("ALLOCATION_NEGATIVE") in f <==> low
{
 f:=AddFlag(neg,"RESIDUAL_NEGATIVE_OR_ZERO")+AddFlag(over,"PRICE_EXCEEDS_TOTAL_SSP")+AddFlag(cap,"ALLOCATION_EXCEEDS_CAP")+AddFlag(low,"ALLOCATION_NEGATIVE");
 assert forall a,b | 0<=a<b<4 :: [U("RESIDUAL_NEGATIVE_OR_ZERO"),U("PRICE_EXCEEDS_TOTAL_SSP"),U("ALLOCATION_EXCEEDS_CAP"),U("ALLOCATION_NEGATIVE")][a] != [U("RESIDUAL_NEGATIVE_OR_ZERO"),U("PRICE_EXCEEDS_TOTAL_SSP"),U("ALLOCATION_EXCEEDS_CAP"),U("ALLOCATION_NEGATIVE")][b];
}
method TwinCompute(p:J) returns (o:Result)
  ensures o.TypeErr? <==> |Top(p)|==0 && BadText(p)
  ensures o.Refused? <==> Rejected(p)
  ensures !o.TypeErr? ==> o.price==Price(p)
  ensures !o.TypeErr? ==> o.cfg==Rules(p)
  ensures o.Refused? ==> |o.flags|>0 && o.flags[|o.flags|-1]==U("INDETERMINATE")
  ensures o.Allocated? ==> |o.rows|==|Obs(p).os|
  ensures o.Allocated? ==> o.ssp==SumSsp(Obs(p).os)
  ensures o.Allocated? ==> o.total==TotalRows(o.rows)
  ensures o.Allocated? ==> o.discount==Ds(o.rows)
  ensures o.Allocated? ==> (U("ALLOCATION_EXCEEDS_CAP") in o.flags <==> Caps(o.rows))
  ensures o.Allocated? ==> (U("ALLOCATION_NEGATIVE") in o.flags <==> Negs(o.rows))
  ensures o.Allocated? ==> forall i | 0<=i<|o.rows| && i<|Obs(p).os| :: o.rows[i].discount==(if !On(p) && I(Price(p))<SumSsp(Obs(p).os) then I(Obs(p).os[i].ssp)-o.rows[i].amount else 0)
  ensures o.Allocated? ==> (U("RESIDUAL_NEGATIVE_OR_ZERO") in o.flags <==> On(p) && I(Price(p))<=Others(Obs(p).os))
  ensures o.Allocated? ==> (U("PRICE_EXCEEDS_TOTAL_SSP") in o.flags <==> !On(p) && I(Price(p))>SumSsp(Obs(p).os))
  ensures o.Allocated? ==> forall i | 0<=i<|o.rows| && i<|Obs(p).os| :: o.rows[i].id==Obs(p).os[i].id && o.rows[i].ssp==Obs(p).os[i].ssp
  ensures o.Allocated? && On(p) ==> forall i | 0<=i<|o.rows| && i<|Obs(p).os| && Obs(p).os[i].target :: o.rows[i].amount==I(Price(p))-Others(Obs(p).os)
{
 hide Raw,ReadNum,Top,ObFlags,RuleFlags,Obs,RawAlloc,SumSsp,Price,Rules;
 var a:=Price(p); var c:=Rules(p); var f:=Top(p);
 if |f|>0 { return Refused(a,c,f+[U("INDETERMINATE")]); }
 if BadText(p) { return TypeErr; }
 var s:=Obs(p); f:=ObFlags(p,s);
 if |f|>0 { return Refused(a,c,f+[U("INDETERMINATE")]); }
 f:=RuleFlags(p,s.os);
 if |f|>0 { return Refused(a,c,f+[U("INDETERMINATE")]); }
 var totalS:=SumSsp(s.os); var x:=RawAlloc(p,s.os);
 assert |x|==|s.os| by { reveal RawAlloc; }
 var given:=!On(p) && I(a)<totalS;
 assert given <==> (!On(p) && I(Price(p))<SumSsp(Obs(p).os));
 var r:=seq(|s.os|,i requires 0<=i<|s.os| => ToRow(s.os[i],x[i],given,totalS));
 var neg:=On(p) && I(a)-Others(s.os)<=0; var over:=!On(p) && I(a)>totalS;
 assert neg <==> (On(p) && I(Price(p))<=Others(Obs(p).os));
 assert over <==> (!On(p) && I(Price(p))>SumSsp(Obs(p).os));
 f:=Warnings(neg,over,Caps(r),Negs(r));
 return Allocated(a,c,f,r,totalS,TotalRows(r),Ds(r));
}
method AssertSpec(p:J) {
 hide *;
 var o := TwinCompute(p);
  assert o.TypeErr? <==> |Top(p)|==0 && BadText(p);
  assert o.Refused? <==> Rejected(p);
  assert !o.TypeErr? ==> o.price==Price(p);
  assert !o.TypeErr? ==> o.cfg==Rules(p);
  assert o.Refused? ==> |o.flags|>0 && o.flags[|o.flags|-1]==U("INDETERMINATE");
  assert o.Allocated? ==> |o.rows|==|Obs(p).os|;
  assert o.Allocated? ==> o.ssp==SumSsp(Obs(p).os);
  assert o.Allocated? ==> o.total==TotalRows(o.rows);
  assert o.Allocated? ==> o.discount==Ds(o.rows);
  assert o.Allocated? ==> (U("ALLOCATION_EXCEEDS_CAP") in o.flags <==> Caps(o.rows));
  assert o.Allocated? ==> (U("ALLOCATION_NEGATIVE") in o.flags <==> Negs(o.rows));
  assert o.Allocated? ==> forall i | 0<=i<|o.rows| && i<|Obs(p).os| :: o.rows[i].discount==(if !On(p) && I(Price(p))<SumSsp(Obs(p).os) then I(Obs(p).os[i].ssp)-o.rows[i].amount else 0);
  assert o.Allocated? ==> (U("RESIDUAL_NEGATIVE_OR_ZERO") in o.flags <==> On(p) && I(Price(p))<=Others(Obs(p).os));
  assert o.Allocated? ==> (U("PRICE_EXCEEDS_TOTAL_SSP") in o.flags <==> !On(p) && I(Price(p))>SumSsp(Obs(p).os));
  assert o.Allocated? ==> forall i | 0<=i<|o.rows| && i<|Obs(p).os| :: o.rows[i].id==Obs(p).os[i].id && o.rows[i].ssp==Obs(p).os[i].ssp;
  assert o.Allocated? && On(p) ==> forall i | 0<=i<|o.rows| && i<|Obs(p).os| && Obs(p).os[i].target :: o.rows[i].amount==I(Price(p))-Others(Obs(p).os);
}
lemma ShareExample() ensures ToRow(Ob([],Num(20),Bad,false,false),19,true,40).share==Num(5000) {}
lemma RemainderBeatsSsp() ensures Better(Ob([],Num(1),Bad,false,false),Ob([],Num(20),Bad,false,false),2,1) {}
