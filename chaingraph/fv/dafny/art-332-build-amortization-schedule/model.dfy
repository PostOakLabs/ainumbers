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

datatype Mode = Level | IO | Balloon | Arm | Buydown
datatype Row = Row(interest:int,principal:int,payment:int,balance:nat)
datatype Reset = Reset(k:nat,index:real)
datatype Shift = Shift(year:nat,amount:real)
datatype Rate = Rate(pct:real,pmt:int,flags:seq<O>)
datatype Params = Terms(mode:Mode,base:nat,rate:real,n:pos, per:pos, io:nat, nominal:pos, hasPmt:bool, givenPmt:int, recast:bool, changes:seq<Reset>, margin:real,pCap:real,lCap:real,floor:real)
type pos = x:int | x>0 witness 1
function P(x:Opt,k:string):Opt { Prop(x,U(k)) }
function Num(x:Opt,d:real):real { if x.Some? && x.v.JNum? then x.v.r else d }
function S(x:Opt,d:str):str { if x.Some? && x.v.JStr? then x.v.s else d }
function A(x:Opt):seq<J> { if x.Some? && x.v.JArr? then x.v.a else [] }
function Pos(x:int):nat { if x>0 then x else 0 }
function AtLeastOne(x:int):pos { if x>=1 then x else 1 }
function Min(a:int,b:int):int { if a<b then a else b }
function Max(a:real,b:real):real { if a>b then a else b }
function RMin(a:real,b:real):real { if a<b then a else b }
function Round(x:real):int { (x+0.5).Floor }
function R6(x:real):real { Round(x*1000000.0) as real /1000000.0 }
function Money(c:int):real { c as real / 100.0 }
function Abs(x:real):real { if x<0.0 then -x else x }
function Pow(x:real,n:nat):real { if n==0 then 1.0 else var z:=Pow(x,n/2); if n%2==0 then z*z else x*z*z }
function Payment(b:nat,r:real,n:pos):int {
  var fallback:=Round((b as real)/(n as real));
  if Abs(r)<0.000000000001 then fallback else var f:=Pow(1.0+r,n);
  if f<=1.0 then fallback else Round((b as real)*r*f/(f-1.0))
}
function Per(r:real,n:pos):real { r/100.0/(n as real) }
function StdStep(b:nat,r:real,amt:int,io:bool,last:bool):Row {
  var i:=Round((b as real)*r);
  var p:=if io then 0 else if last then b else Min(b,Pos(amt-i));
  Row(i,p,i+p,Pos(b-p))
}
function ArmStep(b:nat,r:real,amt:int,last:bool):Row {
  var i:=Round((b as real)*r);
  var p:=if last then b else Min(b,amt-i);
  Row(i,p,i+p,Pos(b-p))
}
function Flag(b:bool,s:str):seq<O> { if b then [OStr(s)] else [] }
function ResetAt(ch:seq<Reset>,k:nat,b:nat,f:Params,z:Rate):Rate {
  if |ch|==0 then z else if ch[0].k!=k then ResetAt(ch[1..],k,b,f,z) else
   var uncapped:=ch[0].index+f.margin;
   var a:=RMin(uncapped,z.pct+f.pCap);
   var c:=Max(a,z.pct-f.pCap);
   var d:=RMin(c,f.rate+f.lCap);
   var e:=Max(d,f.rate+f.floor);
   var pct:=R6(e);
   var amt:=if f.recast then Payment(b,Per(pct,f.per),AtLeastOne(f.n-k+1)) else z.pmt;
   ResetAt(ch[1..],k,b,f,Rate(pct,amt,z.flags+Flag(e!=uncapped,U("ARM_RATE_CAPPED_AT_PERIOD_")+NatStr(k))))
}
function Pmt(f:Params):int {
  if f.mode==Level && f.hasPmt then f.givenPmt else Payment(f.base,Per(f.rate,f.per),
    if f.mode==Balloon then f.nominal else if f.mode==IO then AtLeastOne(f.n-f.io) else f.n)
}
function Prev(s:seq<Row>,base:nat,j:nat): nat { if j==0 || j>|s| then base else s[j-1].balance }
method Ledger(f:Params) returns(rows:seq<Row>, residual:nat, af:seq<O>)
  ensures |rows|==f.n
  ensures rows[|rows|-1].balance==0
  ensures f.mode!=Balloon ==> residual==0
  ensures forall j | 0<=j<|rows| :: rows[j].payment==rows[j].interest+rows[j].principal
  ensures forall j {:trigger Prev(rows,f.base,j)} | 0<=j<|rows| :: rows[j].balance+rows[j].principal==Prev(rows,f.base,j)
  ensures f.mode==IO && f.io<f.n ==> forall j | 0<=j<f.io :: rows[j].principal==0
  requires f.mode==IO ==> f.io<f.n
{
  var k:nat:=0; var b:=f.base; var z:=Rate(f.rate,Pmt(f),[]);
  rows:=[]; residual:=0;
  while k<f.n
    invariant k<=f.n && |rows|==k
    invariant b==(if k==0 then f.base else rows[k-1].balance)
    invariant k==f.n ==> b==0
    invariant f.mode!=Balloon ==> residual==0
    invariant forall j | 0<=j<k :: rows[j].payment==rows[j].interest+rows[j].principal
    invariant forall j {:trigger Prev(rows,f.base,j)} | 0<=j<|rows| :: rows[j].balance+rows[j].principal==Prev(rows,f.base,j)
    invariant f.mode==IO ==> forall j | 0<=j<k && j<f.io :: rows[j].principal==0
  {
    var end:=k+1==f.n;
    var r:Row;
    if f.mode==Arm {
      z:=ResetAt(f.changes,k+1,b,f,z);
      var ar:=ArmStep(b,Per(z.pct,f.per),z.pmt,end);
      z:=Rate(z.pct,z.pmt,z.flags+Flag(z.pmt-ar.interest<0,U("ARM_NEGATIVE_AMORTIZATION_PERIOD_")+NatStr(k+1)));
      r:=ar;
    } else {
      r:=StdStep(b,Per(f.rate,f.per),z.pmt,f.mode==IO && k<f.io,end && f.mode!=Balloon);
      if f.mode==Balloon && end {
        residual:=r.balance;
        r:=Row(r.interest,r.principal+residual,r.payment+residual,0);
      }
    }
    assert r.balance+r.principal==b;
    assert end ==> r.balance==0;
    var oldRows:=rows;
    assert forall j {:trigger Prev(oldRows,f.base,j)} | 0<=j<k :: oldRows[j].balance+oldRows[j].principal==Prev(oldRows,f.base,j);
    rows:=rows+[r];
    forall j | 0<=j<k+1
      ensures rows[j].balance+rows[j].principal==Prev(rows,f.base,j)
    {
      if j<k { assert oldRows[j].balance+oldRows[j].principal==Prev(oldRows,f.base,j); assert rows[j]==oldRows[j]; }
      if j>0 { assert rows[j-1]==oldRows[j-1]; }
    }
    assert forall j {:trigger Prev(rows,f.base,j)} | 0<=j<|rows| :: rows[j].balance+rows[j].principal==Prev(rows,f.base,j);
    b:=r.balance; k:=k+1;
  }
  af:=z.flags;
}
method TwinCompute(f:Params) returns(o:seq<Row>,residual:nat,flags:seq<O>)
  requires f.mode==IO ==> f.io<f.n
  ensures |o|==f.n
  ensures |o|>0 ==> o[|o|-1].balance==0
  ensures f.mode!=Balloon ==> residual==0
  ensures forall j | 0<=j<|o| :: o[j].payment==o[j].interest+o[j].principal
  ensures forall j | 0<=j<|o| :: o[j].balance+o[j].principal==Prev(o,f.base,j)
  ensures f.mode==IO ==> forall j | 0<=j<|o| && j<f.io :: o[j].principal==0
{
  o,residual,flags:=Ledger(f);
}
method AssertSpec(f:Params)
  requires f.mode==IO ==> f.io<f.n
{
  hide *;
  var o,residual,flags := TwinCompute(f);
  assert |o|==f.n;
  assert |o|>0 ==> o[|o|-1].balance==0;
  assert f.mode!=Balloon ==> residual==0;
  assert forall j | 0<=j<|o| :: o[j].payment==o[j].interest+o[j].principal;
  assert forall j | 0<=j<|o| :: o[j].balance+o[j].principal==Prev(o,f.base,j);
  assert f.mode==IO ==> forall j | 0<=j<|o| && j<f.io :: o[j].principal==0;
}
lemma Witnesses()
  ensures Payment(10000,0.0,3)==3333
  ensures StdStep(10000,0.01,2000,true,false)==Row(100,0,100,10000)
  ensures StdStep(10000,0.01,2000,false,true)==Row(100,10000,10100,0)
  ensures ArmStep(10000,0.01,50,false)==Row(100,-50,50,10050)
  ensures Round(-0.5)==0 && Round(0.5)==1
  ensures var f:=Terms(Arm,10000,10.0,5,12,0,5,false,0,false,[],0.0,1.0,999.0,-999.0); ResetAt([Reset(1,5.0)],1,10000,f,Rate(10.0,500,[])).pct==9.0
{}
function Change(x:J, fallback:real):Reset { Reset(AtLeastOne(Round(Num(P(Some(x),"period_index"),1.0))),Num(P(Some(x),"index_value_pct"),fallback)) }
function Reduction(s:seq<J>,year:nat,default:real):real {
  if |s|==0 then default else var x:=Some(s[|s|-1]);
  if AtLeastOne(Round(Num(P(x,"year_index"),1.0)))==year then Max(0.0,Num(P(x,"reduction_pct"),0.0)) else Reduction(s[..|s|-1],year,default)
}
function Period(odd:real,k:nat):real { Money(Round((odd+(k as real))*100.0)) }
function OR(x:real):O { OReal(x) }
function Line(x:Row,odd:real,k:nat):O { OObj([(U("period_index"),OInt(k)),(U("periods_from_consummation"),OR(Period(odd,k))),(U("payment_amount"),OR(Money(x.payment))),
  (U("principal"),OR(Money(x.principal))),(U("interest"),OR(Money(x.interest))),(U("ending_balance"),OR(Money(x.balance)))]) }
method Render(pp:Opt) returns(o:O) {
  var t:=S(P(pp,"schedule_type"),[]);
  var typ:=if t==U("arm") then Arm else if t==U("balloon") then Balloon else if t==U("interest_only") then IO else if t==U("temp_buydown") then Buydown else Level;
  var loan:=Max(0.0,Num(P(pp,"loan_amount"),0.0)); var base:=Pos(Round(loan*100.0));
  var per:=AtLeastOne(Round(Num(P(pp,"periods_per_year"),12.0)));
  var req:=Round(Num(P(pp,"num_payments"),1.0)); var count:=AtLeastOne(Min(12000,req));
  var r:=Num(P(pp,"note_rate_pct"),0.0); var m:=Num(P(pp,"margin_pct"),0.0);
  var day:=Max(0.0,Num(P(pp,"odd_days"),0.0)); var unit:=Max(1.0,Num(P(pp,"unit_period_days"),30.0)); var odd:=day/unit;
  var io:=Pos(Min((count as int)-1,Round(Num(P(pp,"io_periods"),0.0))));
  var asked:=Round(Num(P(pp,"nominal_amortization_periods"),count as real));
  var nom:=AtLeastOne(Min(12000,if asked>count then asked else count));
  var v:=P(pp,"payment_amount"); var changes:=A(P(pp,"rate_changes"));
  var f:=Terms(typ,base,r,count,per,io,nom,v.Some? && v.v.JNum?,Round(Num(v,0.0)*100.0),P(pp,"recast")!=Some(JBool(false)),
    seq(|changes|,i requires 0<=i<|changes|=>Change(changes[i],r-m)),m,
    Max(0.0,Num(P(pp,"periodic_cap_pct"),999.0)),Max(0.0,Num(P(pp,"lifetime_cap_pct"),999.0)),Num(P(pp,"lifetime_floor_pct"),-999.0));
  var rows,balloon,af:=TwinCompute(f);
  var ti:int:=0; var tp:int:=0; var i:nat:=0;
  while i<|rows| invariant i<=|rows| { ti:=ti+rows[i].interest; tp:=tp+rows[i].principal; i:=i+1; }
  var flags:=Flag(req>12000,U("NUM_PAYMENTS_CAPPED"))+Flag(typ==Balloon && asked>12000,U("NOMINAL_AMORTIZATION_PERIODS_CAPPED"))+af;
  var pmt:=Pmt(f); var bType:=S(P(pp,"buydown_type"),U("2-1"));
  var data:seq<(str,O)>:=[];
  if typ==Level { data:=[(U("payment_amount"),OR(Money(pmt)))]; }
  if typ==IO { data:=[(U("io_periods"),OInt(io)),(U("amortizing_periods"),OInt(count-io)),(U("amortizing_payment_amount"),OR(Money(pmt)))]; }
  if typ==Balloon { data:=[(U("nominal_amortization_periods"),OInt(nom)),(U("regular_payment_amount"),OR(Money(pmt))),(U("balloon_payment_amount"),OR(Money(balloon)))]; }
  if typ==Arm { data:=[(U("recast"),OBool(f.recast)),(U("initial_rate_pct"),OR(R6(r)))]; }
  if typ==Buydown {
    var custom:=A(P(pp,"buydown_schedule")); var sub:seq<O>:=[]; var k:nat:=1; var last:nat:=0; var borrower:=pmt; var reduction:=0.0;
    while k<=count {
      var y:=AtLeastOne((k+per-1)/per);
      if y!=last {
        reduction:=if |custom|>0 then Reduction(custom,y,0.0) else Max(0.0,((if bType==U("3-2-1") then 4 else 3)-(y as int)) as real);
        borrower:=if reduction>0.0 then Payment(base,Per(Max(0.0,r-reduction),per),count) else pmt;
        last:=y;
      }
      sub:=sub+[OObj([(U("period_index"),OInt(k)),(U("year"),OInt(y)),(U("reduction_pct"),OR(reduction)),(U("borrower_payment_amount"),OR(Money(borrower))),(U("subsidy_amount"),OR(Money(Pos(pmt-borrower))))])];
      k:=k+1;
    }
    data:=[(U("note_payment_amount"),OR(Money(pmt))),(U("buydown_type"),OStr(bType)),(U("buydown_subsidy_schedule"),OArr(sub))];
  }
  o:=OObj([(U("schedule_type"),OStr(if typ==Level then U("level_payment") else t)),(U("loan_amount"),OR(Money(base))),
    (U("note_rate_pct"),OR(R6(r))),(U("periods_per_year"),OInt(per)),(U("num_payments"),OInt(|rows|)),(U("odd_days"),OR(day)),(U("unit_period_days"),OR(unit)),
    (U("schedule"),OArr(seq(|rows|,j requires 0<=j<|rows|=>Line(rows[j],odd,j+1)))),
    (U("totals"),OObj([(U("total_interest"),OR(Money(ti))),(U("total_principal"),OR(Money(tp))),(U("num_payments"),OInt(|rows|)),(U("ending_balance"),OR(0.0))])),
    (U("advances"),OArr([OObj([(U("amount"),OR(loan)),(U("periods_from_consummation"),OInt(0))])])),
    (U("payments"),OArr(seq(|rows|,j requires 0<=j<|rows|=>OObj([(U("amount"),OR(Money(rows[j].payment))),(U("periods_from_consummation"),OR(Period(odd,j+1)))])))),
    (U("compliance_flags"),OArr(flags))]+data);
}
