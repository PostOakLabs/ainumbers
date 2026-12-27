datatype J = Missing | Other | NonFinite | Nil | S(text:string) | B(bit:bool) | R(number:real) | A(items:seq<J>) | O(fields:map<string,J>)
const MaxWhole := 9007199254740991
function Get(j:J,k:string):J { if j.O? && k in j.fields then j.fields[k] else Missing }
function Num(j:J):real {if j.R? then j.number else 0.0}
function Txt(j:J):string {if j.S? then j.text else ""}
function IsNull(j:J):bool {j.Missing? || j.Nil?}
predicate Unsafe(j:J) decreases j {
  if j.R? then j.number == j.number.Floor as real && (j.number.Floor < -MaxWhole || j.number.Floor > MaxWhole)
  else if j.A? then exists i | 0<=i<|j.items| :: Unsafe(j.items[i])
  else if j.O? then exists k | k in j.fields :: Unsafe(j.fields[k])
  else false
}
datatype NumX = Q(x:real) | Nan | PlusInf | MinusInf
datatype Arg = Arg(value:J, number:NumX, shown:string, fields:map<string,Arg>, rows:seq<Arg>)
datatype Rate = Rate(value:J, numeric:NumX) | Err(name:string, msg:string)
datatype Day = Day(date:string, key:nat, amount:real)
datatype Row = Row(date:string, key:nat, denominator:nat, rate:J, principal:real, interest:NumX, cumulative:NumX, core:J)
datatype Sim = Sim(rows:seq<Row>, total:NumX) | Over | Failed(kind:string,msg:string)
datatype Raw = Raw(days:seq<Day>,core:seq<Day>, terms:Arg)
datatype Read = Invalid(errors:seq<string>) | Valid(raw:Raw) | Boom(kind:string,msg:string)
datatype Payload = Accepted(valid:bool, errors:seq<string>, schedule:seq<Row>, total:J, coreTotal:J, verdict:string, first:J, convention:J, compound:J, rateType:J, note:string) | Refused(refusal:J)
datatype Result = Inside(p:Payload,flags:seq<string>) | Thrown(kind:string,msg:string) | Outside(reason:string)
function Empty():Arg {Arg(Missing,Nan,"undefined",map[],[])}
function G(p:Arg,k:string):Arg {if k in p.fields then p.fields[k] else Empty()}
function Text(p:Arg,k:string):string {Txt(G(p,k).value)}
function Arr(a:Arg):seq<Arg> {if a.value.A? then a.rows else []}
function Whole(j:J):bool {j.R? && j.number==j.number.Floor as real}
function Dec(n:nat):string decreases n {(if n<10 then [] else Dec(n/10))+[((n%10)+48) as char]}
function Show(x:NumX):string {
 if x.Nan? then "NaN" else if x.PlusInf? then "Infinity" else if x.MinusInf? then "-Infinity" else
 var n:=x.x.Floor; if n<0 then "-"+Dec(-n) else Dec(n)
}
function D(c:char):nat {if '0'<=c<='9' then (c as int)-48 else 0}
function ISO(s:J):bool {
 s.S? && |s.text|==10 && s.text[4]=='-' && s.text[7]=='-' && (forall i | 0<=i<10 && i!=4 && i!=7 :: '0'<=s.text[i]<='9')
}
function Year(s:string):nat {if |s|<4 then 0 else 1000*D(s[0])+100*D(s[1])+10*D(s[2])+D(s[3])}
function Key(s:string):nat {if |s|!=10 then 0 else 10000*Year(s)+1000*D(s[5])+100*D(s[6])+10*D(s[8])+D(s[9])}
function Den(c:string,d:string):nat ensures Den(c,d)>0 {
 if c=="30/360" || c=="actual/360" then 360 else if c=="actual/365" then 365
 else var y:=Year(d); if (y%4==0 && y%100!=0) || y%400==0 then 366 else 365
}
function Insert(r:Day,s:seq<Day>):seq<Day> {if |s|==0 || r.key<=s[0].key then [r]+s else [s[0]]+Insert(r,s[1..])}
function Sort(s:seq<Day>):seq<Day> {if |s|==0 then [] else Insert(s[0],Sort(s[1..]))}
function SourceRows(s:seq<Arg>,k:string):seq<Day> {
 seq(|s|,i requires 0<=i<|s| => var date:=Text(s[i],"date");Day(date,Key(date),Num(G(s[i],k).value)))
}
function TermsErr(pt:Arg):seq<string> {
 if !pt.value.O? && !pt.value.A? then ["product_terms is required"] else
 (if Text(pt,"day_count_convention") in {"30/360","actual/360","actual/365","actual/actual"} then [] else ["product_terms.day_count_convention must be one of 30/360, actual/360, actual/365, actual/actual"])+
 (if Text(pt,"compounding") in {"daily","monthly","none"} then [] else ["product_terms.compounding must be one of daily, monthly, none"])+
 (if Text(pt,"rate_type")=="fixed" then (if G(pt,"rate_value").value.R? && Num(G(pt,"rate_value").value)>=0.0 then [] else ["product_terms.rate_value must be a non-negative number for rate_type \"fixed\""])
 else if Text(pt,"rate_type")=="tiered" then (if |Arr(G(pt,"tiers"))|>0 then [] else ["product_terms.tiers must be a non-empty array for rate_type \"tiered\""])
 else ["product_terms.rate_type must be \"fixed\" or \"tiered\""])
}
function RowErr(a:Arg,k:string,core:bool):seq<string> {
 var d:=G(a,"date");var j:=G(a,k).value;var n:=if core then "core_reported_accruals" else "daily_balances";
 (if ISO(d.value) then [] else [n+" entry has a non-ISO date: "+d.shown])+
 (if Whole(j) && (core || Num(j)>=0.0) then [] else [n+(if core then " entry has a non-integer amount_cents: " else " entry has a non-negative-integer principal_balance_cents: ")+d.shown])
}
function Errors(s:seq<Arg>,k:string,core:bool):seq<string> {if |s|==0 then [] else RowErr(s[0],k,core)+Errors(s[1..],k,core)}
function NullDeref(s:seq<Arg>):string {
 if |s|==0 then "" else if s[0].value.Nil? then "Cannot read properties of null (reading 'date')" else if s[0].value.Missing? then "Cannot read properties of undefined (reading 'date')" else NullDeref(s[1..])
}
function ReadIn(p:Arg):Read {
 var da:=G(p,"daily_balances");var ca:=G(p,"core_reported_accruals");var pt:=G(p,"product_terms");var ds:=Arr(da);var cs:=Arr(ca);
 var dn:=NullDeref(ds);var cn:=NullDeref(cs);
 if dn!="" then Boom("TypeError",dn) else if cn!="" then Boom("TypeError",cn) else
 var es:=(if |ds|>0 then [] else ["daily_balances must be a non-empty array"])+
 (if ca.value.A? then [] else ["core_reported_accruals must be an array (empty is legal, yields INDETERMINATE)"])+TermsErr(pt)+
 Errors(ds,"principal_balance_cents",false)+Errors(cs,"amount_cents",true);
 if |es|>0 then Invalid(es) else Valid(Raw(Sort(SourceRows(ds,"principal_balance_cents")),Sort(SourceRows(cs,"amount_cents")),pt))
}
function GE(a:NumX,b:NumX):bool {
 !a.Nan? && !b.Nan? && (a.PlusInf? || b.MinusInf? || (a.Q? && b.Q? && a.x>=b.x))
}
function LT(a:NumX,b:NumX):bool {!a.Nan? && !b.Nan? && !GE(a,b)}
function NormJ(j:J):J {if j.NonFinite? then Nil else j}
function Tier(ts:seq<Arg>,balance:NumX):Rate {
 if |ts|==0 then Err("Error","NO_MATCHING_TIER: balance "+Show(balance)+" cents matches no declared tier")
 else var t:=ts[0];var ceiling:=G(t,"tier_ceiling_cents");var rate:=G(t,"rate_value");
 if t.value.Nil? then Err("TypeError","Cannot read properties of null (reading 'tier_floor_cents')")
 else if t.value.Missing? then Err("TypeError","Cannot read properties of undefined (reading 'tier_floor_cents')")
 else if GE(balance,G(t,"tier_floor_cents").number) && (IsNull(ceiling.value) || LT(balance,ceiling.number)) then Rate(NormJ(rate.value),rate.number)
 else Tier(ts[1..],balance)
}
function RateOf(pt:Arg,b:NumX):Rate {
 if Text(pt,"rate_type")=="fixed" then Rate(G(pt,"rate_value").value,G(pt,"rate_value").number) else Tier(Arr(G(pt,"tiers")),b)
}
function Add(a:NumX,b:NumX):NumX {
 if a.Nan? || b.Nan? || (a.PlusInf? && b.MinusInf?) || (a.MinusInf? && b.PlusInf?) then Nan
 else if a.PlusInf? || b.PlusInf? then PlusInf else if a.MinusInf? || b.MinusInf? then MinusInf else Q(a.x+b.x)
}
function Neg(a:NumX):NumX {if a.Q? then Q(-a.x) else if a.PlusInf? then MinusInf else if a.MinusInf? then PlusInf else Nan}
function Sign(a:NumX):int {if a.PlusInf? || (a.Q? && a.x>0.0) then 1 else if a.MinusInf? || (a.Q? && a.x<0.0) then -1 else 0}
function Mul(a:NumX,b:NumX):NumX {
 if a.Nan? || b.Nan? then Nan else if a.Q? && b.Q? then Q(a.x*b.x) else
 var s:=Sign(a)*Sign(b);if s==0 then Nan else if s>0 then PlusInf else MinusInf
}
function ToJ(a:NumX):J {if a.Q? then R(a.x) else Nil}
function Excess(a:NumX):bool {a.Q? && (a.x>MaxWhole as real || a.x< -(MaxWhole as real))}
function Daily(b:NumX,r:NumX,d:nat):NumX requires d>0 {
 var v:=Mul(b,r);if v.Q? then Q(((v.x/d as real+0.5).Floor) as real) else v
}
function {:fuel 7, 8} Simulate(ds:seq<Day>,pt:Arg,total:NumX):Sim decreases |ds| {
 if |ds|==0 then Sim([],total) else
 var d:=ds[0];var den:=Den(Text(pt,"day_count_convention"),d.date);
 var b:=if Text(pt,"compounding")=="daily" then Add(Q(d.amount),total) else Q(d.amount);
 if Excess(b) then Over else var r:=RateOf(pt,b);
 if r.Err? then Failed(r.name,r.msg) else
 var accrual:=Daily(b,r.numeric,den);var sum:=Add(total,accrual);
 if Excess(accrual) || Excess(sum) then Over else
 var s:=Simulate(ds[1..],pt,sum);
 if s.Sim? then Sim([Row(d.date,d.key,den,r.value,d.amount,accrual,sum,Nil)]+s.rows,s.total) else s
}
function SumCore(s:seq<Day>,acc:real):(real,bool) decreases |s| {
 if |s|==0 then (acc,false) else var u:=acc+s[0].amount;
 if Excess(Q(u)) then (u,true) else SumCore(s[1..],u)
}
function {:fuel 7, 8} Through(s:seq<Row>,k:nat,acc:NumX):(seq<Row>,NumX) decreases |s| {
 if |s|==0 || s[0].key>k then (s,acc) else Through(s[1..],k,s[0].cumulative)
}
function Divergence(s:seq<Row>,c:seq<Day>,expected:NumX,posted:real):J decreases |c| {
 if |c|==0 then Nil else var (rest,x):=Through(s,c[0].key,expected);var now:=posted+c[0].amount;var diff:=Add(x,Q(-now));
 if diff!=Q(0.0) then O(map["date":=S(c[0].date),"diff_cents":=ToJ(diff)]) else Divergence(rest,c[1..],x,now)
}
function Stamp(s:seq<Row>,c:seq<Day>,acc:real):seq<Row> decreases |s| {
 if |s|==0 || |c|==0 then s else if s[0].key==c[0].key then
 var v:=acc+c[0].amount;[s[0].(core := R(v))]+Stamp(s[1..],c[1..],v)
 else [s[0]]+Stamp(s[1..],c,acc)
}
function RowJSON(r:Row):J {
 O(map["date":=S(r.date),"day_count_denominator":=R(r.denominator as real),"principal_balance_cents":=R(r.principal),"daily_accrual_cents":=ToJ(r.interest),
 "cumulative_recomputed_cents":=ToJ(r.cumulative),"cumulative_core_reported_cents":=r.core]+(if r.rate.Missing? then map[] else map["applicable_rate":=r.rate]))
}
function TextList(s:seq<string>):J {A(seq(|s|,i requires 0<=i<|s| => S(s[i])))}
opaque function Reject(e:seq<string>):J {
 O(map["valid_input":=B(false),"domain_errors":=TextList(e),"schedule":=A([]),"total_recomputed_accrual_cents":=Nil,"core_reported_total_cents":=Nil,"verdict":=S("INDETERMINATE"),"first_divergence":=Nil])
}
function Verdict(core:seq<Day>,d:J):string {if |core|==0 then "INDETERMINATE" else if d.Nil? then "MATCHES" else "DIVERGES"}
const Note:="Verify-only recomputation of per-day interest accrual over the caller-declared day-count convention and compounding basis, diffed against the core's own posted accrual/interest-paid ledger entries. This is an independent recompute-and-receipt, not a claim to find defects in the core, and not an endorsement or substitution of any core platform."
function Flags(v:string):seq<string> {[if v=="MATCHES" then "ACCRUAL_RECOMPUTE_MATCHES" else if v=="DIVERGES" then "ACCRUAL_RECOMPUTE_DIVERGES" else "ACCRUAL_RECOMPUTE_INDETERMINATE_NO_CORE_POSTINGS"]}
opaque function Build(p:Raw,s:Sim):Payload requires s.Sim?
 ensures Build(p,s).Accepted?
 ensures Build(p,s).valid==true
 ensures Build(p,s).errors==[]
 ensures Build(p,s).schedule==Stamp(s.rows,p.core,0.0)
 ensures Build(p,s).total==ToJ(s.total)
 ensures Build(p,s).coreTotal==R(SumCore(p.core,0.0).0)
 ensures Build(p,s).verdict==Verdict(p.core,Divergence(s.rows,p.core,Q(0.0),0.0))
 ensures Build(p,s).first==Divergence(s.rows,p.core,Q(0.0),0.0)
 ensures Build(p,s).convention==G(p.terms,"day_count_convention").value
 ensures Build(p,s).compound==G(p.terms,"compounding").value
 ensures Build(p,s).rateType==G(p.terms,"rate_type").value
 ensures Build(p,s).note==Note {
 var d:=Divergence(s.rows,p.core,Q(0.0),0.0);
 Accepted(true,[],Stamp(s.rows,p.core,0.0),ToJ(s.total),R(SumCore(p.core,0.0).0),Verdict(p.core,d),d,G(p.terms,"day_count_convention").value,G(p.terms,"compounding").value,G(p.terms,"rate_type").value,Note)
}
function Serialize(p:Payload):J {
 if p.Refused? then p.refusal else O(map["valid_input":=B(p.valid),"domain_errors":=TextList(p.errors),"schedule":=A(seq(|p.schedule|,i requires 0<=i<|p.schedule|=>RowJSON(p.schedule[i]))),
 "total_recomputed_accrual_cents":=p.total,"core_reported_total_cents":=p.coreTotal,"verdict":=S(p.verdict),"first_divergence":=p.first,
 "day_count_convention":=p.convention,"compounding":=p.compound,"rate_type":=p.rateType,"note":=S(p.note)])
}
datatype Work = Prepared(raw:Raw, sim:Sim) | Refusal(errors:seq<string>) | Failure(kind:string,msg:string) | DerivedOutside
opaque function Prepare(p:Arg):Work ensures Prepare(p).Prepared? ==> Prepare(p).sim.Sim? {
 var q:=ReadIn(p);
 if q.Invalid? then Refusal(q.errors) else if q.Boom? then Failure(q.kind,q.msg) else
 var s:=Simulate(q.raw.days,q.raw.terms,Q(0.0));
 if s.Over? then DerivedOutside else if s.Failed? then Failure(s.kind,s.msg) else
 var d:=Divergence(s.rows,q.raw.core,Q(0.0),0.0);
 if !s.total.Q? || SumCore(q.raw.core,0.0).1 || Excess(Q(Num(Get(d,"diff_cents")))) then DerivedOutside else Prepared(q.raw,s)
}
method TwinCompute(p:Arg) returns (o:Result)
  ensures o.Outside? == (Unsafe(p.value) || (!Unsafe(p.value) && Prepare(p).DerivedOutside?))
  ensures o.Outside? && Unsafe(p.value) ==> o.reason=="input_whole"
  ensures o.Outside? && (!Unsafe(p.value) && Prepare(p).DerivedOutside?) ==> o.reason=="derived_amount"
  ensures o.Thrown? == (!Unsafe(p.value) && Prepare(p).Failure?)
  ensures o.Thrown? && Prepare(p).Failure? ==> o.kind==Prepare(p).kind && o.msg==Prepare(p).msg
  ensures o.Inside? ==> (o.p.Accepted? == Prepare(p).Prepared?) && (o.p.Refused? == Prepare(p).Refusal?)
  ensures o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.valid==true)
  ensures o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.errors==[])
  ensures o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.schedule==Stamp(s.rows,q.core,0.0))
  ensures o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.total==ToJ(s.total))
  ensures o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.coreTotal==R(SumCore(q.core,0.0).0))
  ensures o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.verdict==Verdict(q.core,Divergence(s.rows,q.core,Q(0.0),0.0)))
  ensures o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.first==Divergence(s.rows,q.core,Q(0.0),0.0))
  ensures o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.convention==G(q.terms,"day_count_convention").value)
  ensures o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.compound==G(q.terms,"compounding").value)
  ensures o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.rateType==G(q.terms,"rate_type").value)
  ensures o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.note==Note)
  ensures o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> o.flags==Flags(o.p.verdict)
  ensures o.Inside? && o.p.Refused? && Prepare(p).Refusal? ==> o.p.refusal==Reject(Prepare(p).errors)
  ensures o.Inside? && o.p.Refused? && Prepare(p).Refusal? ==> o.flags==["ACCRUAL_INPUT_OUT_OF_DECLARED_DOMAIN"]
{
 if Unsafe(p.value) { o:=Outside("input_whole"); }
 else { var w:=Prepare(p);
  if w.Refusal? { o:=Inside(Refused(Reject(w.errors)),["ACCRUAL_INPUT_OUT_OF_DECLARED_DOMAIN"]); }
  else if w.Failure? { o:=Thrown(w.kind,w.msg); }
  else if w.DerivedOutside? { o:=Outside("derived_amount"); }
  else { var a:=Build(w.raw,w.sim); o:=Inside(a,Flags(a.verdict)); }
 }
}
method TwinComputeFull(p:Arg) returns (o:Result)
{
  o:=TwinCompute(p);
}

method AssertSpec(p:Arg)
{
 var o:=TwinCompute(p);
 assert o.Outside? == (Unsafe(p.value) || (!Unsafe(p.value) && Prepare(p).DerivedOutside?));
 assert o.Outside? && Unsafe(p.value) ==> o.reason=="input_whole";
 assert o.Outside? && (!Unsafe(p.value) && Prepare(p).DerivedOutside?) ==> o.reason=="derived_amount";
 assert o.Thrown? == (!Unsafe(p.value) && Prepare(p).Failure?);
 assert o.Thrown? && Prepare(p).Failure? ==> o.kind==Prepare(p).kind && o.msg==Prepare(p).msg;
 assert o.Inside? ==> (o.p.Accepted? == Prepare(p).Prepared?) && (o.p.Refused? == Prepare(p).Refusal?);
 assert o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.valid==true);
 assert o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.errors==[]);
 assert o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.schedule==Stamp(s.rows,q.core,0.0));
 assert o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.total==ToJ(s.total));
 assert o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.coreTotal==R(SumCore(q.core,0.0).0));
 assert o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.verdict==Verdict(q.core,Divergence(s.rows,q.core,Q(0.0),0.0)));
 assert o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.first==Divergence(s.rows,q.core,Q(0.0),0.0));
 assert o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.convention==G(q.terms,"day_count_convention").value);
 assert o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.compound==G(q.terms,"compounding").value);
 assert o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.rateType==G(q.terms,"rate_type").value);
 assert o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> (var w:=Prepare(p); var q:=w.raw; var s:=w.sim; o.p.note==Note);
 assert o.Inside? && o.p.Accepted? && Prepare(p).Prepared? ==> o.flags==Flags(o.p.verdict);
 assert o.Inside? && o.p.Refused? && Prepare(p).Refusal? ==> o.p.refusal==Reject(Prepare(p).errors);
 assert o.Inside? && o.p.Refused? && Prepare(p).Refusal? ==> o.flags==["ACCRUAL_INPUT_OUT_OF_DECLARED_DOMAIN"];
}

// Published fixture: matches-fixed-rate-single-posting (typed schedule, terms and posting).
lemma ExampleAccrualMatches()
{
  var days := [Day("2026-01-01", 20260101, 100000.000000), Day("2026-01-02", 20260102, 100000.000000), Day("2026-01-03", 20260103, 100000.000000), Day("2026-01-04", 20260104, 100000.000000), Day("2026-01-05", 20260105, 100000.000000)];
  var core := [Day("2026-01-05", 20260105, 70.000000)];
  var terms := Arg(O(map["day_count_convention" := S("actual/365"), "compounding" := S("none"), "rate_type" := S("fixed"), "rate_value" := R(0.05)]), Nan, "", map["day_count_convention" := Arg(S("actual/365"), Nan, "\"actual/365\"", map[], []), "compounding" := Arg(S("none"), Nan, "\"none\"", map[], []), "rate_type" := Arg(S("fixed"), Nan, "\"fixed\"", map[], []), "rate_value" := Arg(R(0.05), Q(0.05), "\"0.05\"", map[], [])], []);
  assert TermsErr(terms) == [];
  assert Den("actual/365", days[0].date) == 365;
  assert Daily(Q(100000.0),Q(0.05),365) == Q(14.0);
  var s := Simulate(days,terms,Q(0.0));
  assert s.Sim?;
  assert s.total == Q(70.0);
  assert SumCore(core,0.0) == (70.000000,false);
  assert Divergence(s.rows,core,Q(0.0),0.0) == Nil;
  assert Verdict(core,Divergence(s.rows,core,Q(0.0),0.0)) == "MATCHES";
}

// Published fixture: diverges-fixed-rate-single-posting (typed schedule, terms and posting).
lemma ExampleAccrualDiverges()
{
  var days := [Day("2026-01-01", 20260101, 100000.000000), Day("2026-01-02", 20260102, 100000.000000), Day("2026-01-03", 20260103, 100000.000000), Day("2026-01-04", 20260104, 100000.000000), Day("2026-01-05", 20260105, 100000.000000)];
  var core := [Day("2026-01-05", 20260105, 65.000000)];
  var terms := Arg(O(map["day_count_convention" := S("actual/365"), "compounding" := S("none"), "rate_type" := S("fixed"), "rate_value" := R(0.05)]), Nan, "", map["day_count_convention" := Arg(S("actual/365"), Nan, "\"actual/365\"", map[], []), "compounding" := Arg(S("none"), Nan, "\"none\"", map[], []), "rate_type" := Arg(S("fixed"), Nan, "\"fixed\"", map[], []), "rate_value" := Arg(R(0.05), Q(0.05), "\"0.05\"", map[], [])], []);
  assert TermsErr(terms) == [];
  assert Den("actual/365", days[0].date) == 365;
  assert Daily(Q(100000.0),Q(0.05),365) == Q(14.0);
  var s := Simulate(days,terms,Q(0.0));
  assert s.Sim?;
  assert s.total == Q(70.0);
  assert SumCore(core,0.0) == (65.000000,false);
  assert Divergence(s.rows,core,Q(0.0),0.0) == O(map["date" := S("2026-01-05"), "diff_cents" := R(5.000000)]);
  assert Verdict(core,Divergence(s.rows,core,Q(0.0),0.0)) == "DIVERGES";
}
