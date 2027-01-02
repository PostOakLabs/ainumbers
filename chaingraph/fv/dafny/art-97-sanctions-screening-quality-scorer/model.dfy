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

datatype Item = Item(key:str,score:nat,weight:nat,action:str)
datatype Out = TypeErr | Scored(list:nat,cal:nat,alert:nat,escal:nat,valid:nat,pct:int,grade:str,priorities:seq<Item>)
function Get(p:J,k:string):Opt { Prop(Some(p),U(k)) }
function Input(p:J):Opt { Get(p,"inputs") }
function FindInput(p:J,k:string):Opt { Prop(Input(p),U(k)) }
function Field(p:J,k:string,d:string):Opt { var v:=FindInput(p,k); if v.None? then Some(JStr(U(d))) else v }
predicate Is(v:Opt,s:string) { v==Some(JStr(U(s))) }
predicate BadGrade(p:J,k:string) { var v:=FindInput(p,k); v.Some? && !v.v.JNull? && !v.v.JStr? }
predicate Invalid(p:J) { p.JNull? || (Input(p).Some? && Input(p).v.JNull?) || BadGrade(p,"list_coverage_grade") || BadGrade(p,"calibration_grade") }
function Grade(v:Opt):nat {
 if v.None? || !v.v.JStr? || |v.v.s|!=1 then 0 else var k:=v.v.s[0];
 if k==65 || k==97 then 100 else if k==66 || k==98 then 80 else if k==67 || k==99 then 60 else if k==68 || k==100 then 40 else if k==70 || k==102 then 20 else 0
}
function Alert(v:Opt):nat { if Is(v,"tight") then 90 else if Is(v,"calibrated") then 75 else if Is(v,"loose") then 30 else 0 }
function Escal(v:Opt):nat { if Is(v,"defined") then 90 else if Is(v,"partial") then 50 else 0 }
function Valid(v:Opt):nat { if Is(v,"yes") then 90 else if Is(v,"partial") then 50 else 0 }
function Round(x:real):int { var a:=x.Floor; if x-(a as real)>=0.5 then a+1 else a }
function Weighted(a:nat,b:nat,f:real->real):real { f(f((a*b) as real)/100.0) }
function Composite(a:nat,b:nat,c:nat,d:nat,e:nat,f:real->real):int {
 var x:=f(f(f(f(Weighted(a,25,f)+Weighted(b,25,f))+Weighted(c,20,f))+Weighted(d,15,f))+Weighted(e,15,f));
 Round(f(f(x/100.0)*100.0))
}
function Letter(n:int):str { if n>=88 then U("A") else if n>=72 then U("B") else if n>=56 then U("C") else if n>=40 then U("D") else U("F") }
function Items(a:nat,b:nat,c:nat,d:nat,e:nat):seq<Item> {
 [Item(U("list_coverage"),a,25,Static(0)),Item(U("match_calibration"),b,25,Static(1)),Item(U("alert_tuning"),c,20,Static(2)),Item(U("escalation_workflow"),d,15,Static(3)),Item(U("model_validation"),e,15,Static(4))]
}
function Count(a:seq<Item>):nat { if |a|==0 then 0 else (if a[0].score<75 then 1 else 0)+Count(a[1..]) }
function Rank(x:Item):nat { x.score*x.weight }
function Insert(x:Item,a:seq<Item>):seq<Item> {
 if |a|==0 || Rank(x)<=Rank(a[0]) then [x]+a else [a[0]]+Insert(x,a[1..])
}
function Priorities(a:seq<Item>):seq<Item> {
 if |a|==0 then [] else if a[0].score<75 then Insert(a[0],Priorities(a[1..])) else Priorities(a[1..])
}
lemma InsertFacts(x:Item,a:seq<Item>)
  ensures |Insert(x,a)|==1+|a|
  ensures x.score<75 && (forall i | 0<=i<|a| :: a[i].score<75) ==> forall i | 0<=i<|Insert(x,a)| :: Insert(x,a)[i].score<75
  ensures (forall i | 0<=i && i+1<|a| :: Rank(a[i])<=Rank(a[i+1])) ==> forall i | 0<=i && i+1<|Insert(x,a)| :: Rank(Insert(x,a)[i])<=Rank(Insert(x,a)[i+1])
{
  if |a|>0 && Rank(x)>Rank(a[0]) { InsertFacts(x,a[1..]); }
}
lemma PriorityFacts(a:seq<Item>)
  ensures |Priorities(a)|==Count(a)
  ensures forall i | 0<=i<|Priorities(a)| :: Priorities(a)[i].score<75
  ensures forall i | 0<=i && i+1<|Priorities(a)| :: Rank(Priorities(a)[i])<=Rank(Priorities(a)[i+1])
{
  if |a|>0 {
   PriorityFacts(a[1..]);
   if a[0].score<75 { InsertFacts(a[0],Priorities(a[1..])); }
  }
}
method TwinCompute(p:J,f:real->real) returns (o:Out)
  ensures o.TypeErr? <==> Invalid(p)
  ensures o.Scored? ==> o.list==Grade(Field(p,"list_coverage_grade","F"))
  ensures o.Scored? ==> o.cal==Grade(Field(p,"calibration_grade","F"))
  ensures o.Scored? ==> o.alert==Alert(Field(p,"alert_tuning","loose"))
  ensures o.Scored? ==> o.escal==Escal(Field(p,"escalation_workflow","none"))
  ensures o.Scored? ==> o.valid==Valid(Field(p,"model_validation","no"))
  ensures o.Scored? ==> o.pct==Composite(o.list,o.cal,o.alert,o.escal,o.valid,f)
  ensures o.Scored? ==> o.grade==Letter(o.pct)
  ensures o.Scored? ==> |o.priorities|==Count(Items(o.list,o.cal,o.alert,o.escal,o.valid))
  ensures o.Scored? ==> forall i | 0<=i<|o.priorities| :: o.priorities[i].score<75
  ensures o.Scored? ==> forall i | 0<=i && i+1<|o.priorities| :: Rank(o.priorities[i])<=Rank(o.priorities[i+1])
{
 hide Invalid, Grade, Field, Alert, Escal, Valid, Composite, Letter, Count, Items, Priorities;
 if Invalid(p) { return TypeErr; }
 var a:=Grade(Field(p,"list_coverage_grade","F")); var b:=Grade(Field(p,"calibration_grade","F"));
 var c:=Alert(Field(p,"alert_tuning","loose")); var d:=Escal(Field(p,"escalation_workflow","none")); var e:=Valid(Field(p,"model_validation","no"));
 var pct:=Composite(a,b,c,d,e,f); var items:=Items(a,b,c,d,e); PriorityFacts(items);
 return Scored(a,b,c,d,e,pct,Letter(pct),Priorities(items));
}
method AssertSpec(p:J,f:real->real) {
 hide *;
 var o := TwinCompute(p,f);
  assert o.TypeErr? <==> Invalid(p);
  assert o.Scored? ==> o.list==Grade(Field(p,"list_coverage_grade","F"));
  assert o.Scored? ==> o.cal==Grade(Field(p,"calibration_grade","F"));
  assert o.Scored? ==> o.alert==Alert(Field(p,"alert_tuning","loose"));
  assert o.Scored? ==> o.escal==Escal(Field(p,"escalation_workflow","none"));
  assert o.Scored? ==> o.valid==Valid(Field(p,"model_validation","no"));
  assert o.Scored? ==> o.pct==Composite(o.list,o.cal,o.alert,o.escal,o.valid,f);
  assert o.Scored? ==> o.grade==Letter(o.pct);
  assert o.Scored? ==> |o.priorities|==Count(Items(o.list,o.cal,o.alert,o.escal,o.valid));
  assert o.Scored? ==> forall i | 0<=i<|o.priorities| :: o.priorities[i].score<75;
  assert o.Scored? ==> forall i | 0<=i && i+1<|o.priorities| :: Rank(o.priorities[i])<=Rank(o.priorities[i+1]);
}
lemma GradeBoundaries() ensures Letter(88)==U("A") && Letter(87)==U("B") && Letter(39)==U("F") {}
lemma CalibratedIsNotAnImprovementPriority() ensures Alert(Some(JStr(U("calibrated"))))==75 {}
function Static(i:int):str { if i==0 then U("Run sanctions-list-coverage chain \U{2014} remediate missing lists and nexus gaps") else if i==1 then U("Run sanctions-fuzzy-calibration chain \U{2014} calibrate threshold to minimise false negatives") else if i==2 then U("Review alert generation rules \U{2014} calibrate suppression rules to reduce false positives without reducing recall") else if i==3 then U("Define and document alert review SLA and escalation path") else if i==4 then U("Commission independent model validation of the screening engine") else [] }
function Note_wolfsberg_note():str { U("Wolfsberg Sanctions Screening Guidance (2019) sets benchmarks across list coverage, match quality, alert management, and governance. Verify current guidance version.") }
function Note_reference_version():str { U("2026-06") }
function Note_note():str { U("DECISION-SUPPORT DRAFT. Program grades reflect inputs only \U{2014} comprehensive assessment requires examination of underlying evidence. Verify Wolfsberg/FATF/OFAC/OFSI guidance for current expectations.") }
