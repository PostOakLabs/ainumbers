// ART-574. Exact rational hours, integer cents, half rounds toward +infinity.
datatype N = Missing | Other | CannotString | Fin(x:real)
datatype Text = Blank | Present(s:string) | NonText
datatype W = W(cls:string,b:N,f:N)
datatype Pay = Pay(id:string,cls:string,st:N,ot:N,b:N,f:N)
datatype Sub = Sub(id:string,gross:N)
datatype Rate = NotFound | NonNumeric | Rate(base:int,fringe:int)
datatype Gross = Unknown | Gross(cents:int)
datatype Row = Row(id:string,found:bool,req:Gross,paid:Gross,deficit:int)
datatype Stats = Stats(count:int,total:int,unresolved:bool)
datatype P = P(currency:Text, project:Text, pwaf:Text, pwa:bool, week:Text, wd:seq<W>, pay:seq<Pay>, sub:seq<Sub>)
datatype Out = TypeError | Payload(verdict:string, deficient_worker_count:int, total_deficiency_minor_units:int,pwa_mode:bool,submitted_supplied:bool)
const Safe := 9007199254740991.0
function Cents(v:N):int { if v.Fin? && -Safe<=v.x<=Safe && v.x==(v.x.Floor as real) then v.x.Floor else 0 }
function Hours(v:N):real { if v.Fin? && v.x>=0.0 then v.x else 0.0 }
function Decimal(n:nat):string decreases n { (if n>=10 then Decimal(n/10) else []) + [('0' as int+n%10) as char] }
function Name(s:string,prefix:string,i:nat):string { if s!="" then s else prefix+Decimal(i+1) }
predicate Inherited(s:string) { s in {"__proto__","constructor","toString","toLocaleString","valueOf","hasOwnProperty","isPrototypeOf","propertyIsEnumerable","__defineGetter__","__defineSetter__","__lookupGetter__","__lookupSetter__"} }
function Lookup(a:seq<W>,cls:string,n:nat):Rate
  decreases |a|
{
  if cls=="" then NotFound else if a==[] then (if Inherited(cls) then NonNumeric else NotFound)
  else if cls==Name(a[|a|-1].cls,"CLASS-",n+|a|-1) then Rate(Cents(a[|a|-1].b),Cents(a[|a|-1].f))
  else Lookup(a[..|a|-1],cls,n)
}
function Wage(st:real,ot:real,base:int,fringe:int):int
{ (st*(base as real)+ot*(base as real)*1.5+(st+ot)*(fringe as real)+0.5).Floor }
function Entry(r:Pay,w:Rate,i:nat):Row
{
  var id:=Name(r.id,"WORKER-",i);
  if w.NotFound? then Row(id,false,Unknown,Unknown,0)
  else
    var paid:=Wage(Hours(r.st),Hours(r.ot),Cents(r.b),Cents(r.f));
    if w.NonNumeric? then Row(id,true,Unknown,Gross(paid),0)
    else
      var req:=Wage(Hours(r.st),Hours(r.ot),w.base,w.fringe);
      Row(id,true,Gross(req),Gross(paid),if req>paid then req-paid else 0)
}
function Rows(rs:seq<Pay>,ws:seq<W>,i:nat):seq<Row> decreases |rs| {
  if rs==[] then [] else [Entry(rs[0],Lookup(ws,rs[0].cls,0),i)]+Rows(rs[1..],ws,i+1)
}
function Plus(r:Row,s:Stats):Stats
{ Stats(if r.deficit>0 then s.count+1 else s.count, if r.deficit>0 then s.total+r.deficit else s.total,!r.found || s.unresolved) }
function Sum(rs:seq<Row>):Stats decreases |rs| {
  if rs==[] then Stats(0,0,false) else Plus(rs[0],Sum(rs[1..]))
}
function Last(rows:seq<Row>,s:string):Gross decreases |rows| {
  if rows==[] then Unknown else if rows[|rows|-1].id==s then rows[|rows|-1].req else Last(rows[..|rows|-1],s)
}
function GoodSub(s:seq<Sub>,r:seq<Row>,i:nat):bool decreases |s| {
  if s==[] then true else
    var a:=Last(r,Name(s[0].id,"SUBMITTED-",i));
    a.Gross? && a.cents==Cents(s[0].gross) && GoodSub(s[1..],r,i+1)
}
function SubIds(s:seq<Sub>,i:nat):set<string> decreases |s| {
  if s==[] then {} else {Name(s[0].id,"SUBMITTED-",i)}+SubIds(s[1..],i+1)
}
predicate Fault(p:P) {
  (exists w | w in p.wd :: w.b.CannotString? || w.f.CannotString?) ||
  (exists r | r in p.pay :: r.st.CannotString? || r.ot.CannotString? || r.b.CannotString? || r.f.CannotString?) ||
  (exists s | s in p.sub :: s.gross.CannotString?)
}
predicate MissingField(p:P) { p.currency.Blank? || p.project.Blank? || p.pwaf.Blank? || p.week.Blank? }
function Decide(p:P,r:seq<Row>,s:Stats):string
{
  if MissingField(p) || p.wd==[] || r==[] || s.unresolved || p.sub==[] then "INDETERMINATE"
  else if GoodSub(p.sub,r,0) && (forall x | x in r :: x.id in SubIds(p.sub,0)) then "MATCHES" else "DIVERGES"
}
function Compute(p:P):Out {
  if Fault(p) then TypeError else
    var r:=Rows(p.pay,p.wd,0);
    var s:=Sum(r);
    Payload(Decide(p,r,s),s.count,s.total,p.pwa,p.sub!=[])
}
method TwinCompute(p:P) returns (o:Out)
  ensures o.TypeError? == ((exists w | w in p.wd :: w.b.CannotString? || w.f.CannotString?) || (exists r | r in p.pay :: r.st.CannotString? || r.ot.CannotString? || r.b.CannotString? || r.f.CannotString?) || (exists s | s in p.sub :: s.gross.CannotString?))
  ensures o.Payload? ==> o.pwa_mode==p.pwa
  ensures o.Payload? ==> o.submitted_supplied==(|p.sub|>0)
  ensures o.Payload? ==> o.deficient_worker_count==Sum(Rows(p.pay,p.wd,0)).count
  ensures o.Payload? ==> o.total_deficiency_minor_units==Sum(Rows(p.pay,p.wd,0)).total
  ensures o.Payload? ==> (var r:=Rows(p.pay,p.wd,0); o.verdict==(if (p.currency.Blank? || p.project.Blank? || p.pwaf.Blank? || p.week.Blank?) || p.wd==[] || r==[] || Sum(r).unresolved || p.sub==[] then "INDETERMINATE" else if (forall x | x in r :: x.id in SubIds(p.sub,0)) && GoodSub(p.sub,r,0) then "MATCHES" else "DIVERGES"))
{ o:=Compute(p); }
method TwinComputeFull(p:P) returns (o:Out) { o:=TwinCompute(p); }
method AssertSpec(p:P)
{
  hide *;
  var o := TwinCompute(p);
  assert o.TypeError? == ((exists w | w in p.wd :: w.b.CannotString? || w.f.CannotString?) || (exists r | r in p.pay :: r.st.CannotString? || r.ot.CannotString? || r.b.CannotString? || r.f.CannotString?) || (exists s | s in p.sub :: s.gross.CannotString?));
  assert o.Payload? ==> o.pwa_mode==p.pwa;
  assert o.Payload? ==> o.submitted_supplied==(|p.sub|>0);
  assert o.Payload? ==> o.deficient_worker_count==Sum(Rows(p.pay,p.wd,0)).count;
  assert o.Payload? ==> o.total_deficiency_minor_units==Sum(Rows(p.pay,p.wd,0)).total;
  assert o.Payload? ==> (var r:=Rows(p.pay,p.wd,0); o.verdict==(if (p.currency.Blank? || p.project.Blank? || p.pwaf.Blank? || p.week.Blank?) || p.wd==[] || r==[] || Sum(r).unresolved || p.sub==[] then "INDETERMINATE" else if (forall x | x in r :: x.id in SubIds(p.sub,0)) && GoodSub(p.sub,r,0) then "MATCHES" else "DIVERGES"));
}
lemma OvertimeFringeIsNotPremium() ensures Wage(2.0,2.0,1000,400)==6600 {}
lemma UnmatchedClassDoesNotGuessWages()
  ensures Entry(Pay("w","unknown",Fin(2.0),Fin(4.0),Fin(1000.0),Fin(200.0)),NotFound,0)==Row("w",false,Unknown,Unknown,0)
{}
lemma DeficiencyUsesRoundedGross()
  ensures Entry(Pay("w","x",Fin(0.5),Fin(0.0),Fin(100.0),Fin(0.0)),Rate(101,0),0).deficit==1
{}
