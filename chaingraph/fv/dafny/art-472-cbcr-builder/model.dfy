datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JInf(neg: bool) | JNaN | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
// Product and quotient are opaque so the solver treats them as terms; ExampleCommon checks them.
opaque function Mul(a: real, b: real): real { a * b }
opaque function Div(a: real, b: real): real
  requires b != 0.0
{ a / b }
function Abs(x: real): real { if x < 0.0 then -x else x }
lemma ExampleCommon()
  ensures Mul(6.0, 2.0) == 12.0 && Div(6.0, 2.0) == 3.0 && Abs(-2.0) == 2.0 && Abs(2.0) == 2.0
  ensures Get(JN, "a") == JU
{
  reveal Mul();
  reveal Div();
}
function List(p: J,k: string): seq<J> { var x := Get(p,k); if x.JA? then x.a else [] }
function T1(p: J): seq<J> { List(p,"table1_jurisdictions") }
function T2(p: J): seq<J> { List(p,"table2_entities") }
function K(row: J): J { Get(row,"jurisdiction_code") }
function NumOr(v: Opt<real>, d: real): real { if v.Some? then v.x else d }
function Re(row: J,n: J -> Opt<real>): Opt<real> { n(Get(row,"total_revenue")) }
function Em(row: J,n: J -> Opt<real>): Opt<real> { n(Get(row,"number_of_employees")) }
function Ta(row: J,n: J -> Opt<real>): Opt<real> { n(Get(row,"tangible_assets")) }
function Profit(row: J,n: J -> Opt<real>): Opt<real> { n(Get(row,"profit_before_tax")) }
function Tol(p: J,n: J -> Opt<real>): real {
  var t := NumOr(n(Get(p,"rounding_tolerance")),1.0); if t < 0.0 then 0.0 else t
}
function SumOf(row: J,n: J -> Opt<real>,fl: real -> real): real {
  fl(NumOr(n(Get(row,"related_party_revenue")),0.0) + NumOr(n(Get(row,"unrelated_party_revenue")),0.0))
}
predicate RevOk(row: J,t: real,n: J -> Opt<real>,fl: real -> real) {
  var v := Re(row,n); v.Some? && Abs(fl(v.x - SumOf(row,n,fl))) <= t
}
predicate Nonnegative(v: Opt<real>) { v.Some? && v.x >= 0.0 }
predicate Truth(j: J) {
  !j.JN? && !j.JU? && !j.JNaN? && (!j.JB? || j.b) && (!j.JNum? || j.r != 0.0) && (!j.JS? || |j.s| > 0)
}
function Norm(j: J, text: J -> string): Opt<string> {
  var v := text(j); if |v| == 0 then Nil else Some(v)
}
function Mode(j: J): string {
  if j == JS("eu_public") then "eu_public" else if j == JS("au_public") then "au_public" else "private_filing"
}
function Schema(p: J,text: J -> string): Opt<string> {
  var s := Get(p,"schema_version"); if Truth(s) then Norm(s,text) else Nil
}
function ListedKey(j: J,text: J -> string): string { text(if Truth(j) then K(j) else j) }
predicate Linked(e: J, xs: seq<J>, text: J -> string) {
  var k := text(K(e)); |k| > 0 && (exists i :: 0 <= i < |xs| && ListedKey(xs[i],text) == k)
}
opaque predicate Bounded(p: J, n: J -> Opt<real>) {
  |T1(p)| <= 32 && |T2(p)| <= 32 && (forall i :: 0 <= i < |T1(p)| ==>
    Abs(NumOr(n(Get(T1(p)[i],"related_party_revenue")),0.0)) <= 1.0e120 &&
    Abs(NumOr(n(Get(T1(p)[i],"unrelated_party_revenue")),0.0)) <= 1.0e120 &&
    Abs(NumOr(Re(T1(p)[i],n),0.0)) <= 1.0e120)
}
datatype Check = Check(jurisdiction_code: Opt<string>, passed: bool, severity: string)
opaque function Checks(a: seq<J>, b: seq<J>, tol: real, n: J -> Opt<real>,text: J -> string,fl: real -> real): seq<Check> {
  seq(3*|a|+|b|, i requires 0 <= i < 3*|a|+|b| =>
    if i < 3*|a| then var r := a[i/3]; Check(Norm(K(r),text),
      if i%3 == 0 then RevOk(r,tol,n,fl) else if i%3 == 1 then Nonnegative(Em(r,n)) else Nonnegative(Ta(r,n)),"fatal")
    else var e := b[i-3*|a|]; Check(Norm(K(e),text),Linked(e,a,text),"fatal"))
}
function Failed(cs: seq<Check>,i: nat, acc: nat): nat
  requires i <= |cs|
  decreases |cs|-i
{ if i == |cs| then acc else Failed(cs,i+1,acc + (if cs[i].passed then 0 else 1)) }
datatype Party = Party(entity_name: Opt<string>, tin: Opt<string>)
datatype Xml = Xml(schema_version: Opt<string>, root_element: string, reporting_entity: Party, table1_jurisdiction_count: nat, table2_entity_count: nat)
datatype Orphan = Orphan(entity_name: Opt<string>, jurisdiction_code: Opt<string>)
datatype Anomaly = Anomaly(jurisdiction_code: Opt<string>, pattern: string)
function Orphans(es: seq<J>,a: seq<J>,text: J -> string,i: nat): seq<Orphan>
  requires i <= |es|
  decreases |es|-i
{
  if i == |es| then [] else
  (if Linked(es[i],a,text) then [] else [Orphan(Norm(Get(es[i],"entity_name"),text),Norm(K(es[i]),text))]) + Orphans(es,a,text,i+1)
}
function Anomalies(xs: seq<J>,n: J -> Opt<real>,text: J -> string,i: nat): seq<Anomaly>
  requires i <= |xs|
  decreases |xs|-i
{
  if i == |xs| then [] else var j := xs[i];
  (if NumOr(Profit(j,n),0.0) > 0.0 && NumOr(Em(j,n),0.0) == 0.0 then [Anomaly(Norm(K(j),text),"profit_with_zero_employees")] else []) + Anomalies(xs,n,text,i+1)
}
function Pack(v: Opt<real>): J { if v.Some? then JNum(v.x) else JN }
datatype Jur = Jur(jurisdiction_code: Opt<string>, total_revenue: Opt<real>, profit_before_tax: Opt<real>, income_tax_paid: Opt<real>,
  income_tax_accrued: J, stated_capital: J, accumulated_earnings: J, number_of_employees: Opt<real>, tangible_assets: J)
function JurOf(j: J, mode: string, n: J -> Opt<real>, text: J -> string): Jur {
  Jur(Norm(K(j),text),Re(j,n),Profit(j,n),n(Get(j,"income_tax_paid")),
    if mode == "au_public" then JU else Pack(n(Get(j,"income_tax_accrued"))),
    if mode == "eu_public" then JU else Pack(n(Get(j,"stated_capital"))),
    if mode == "eu_public" then JU else Pack(n(Get(j,"accumulated_earnings"))),
    Em(j,n),if mode == "eu_public" then JU else Pack(Ta(j,n)))
}
function Jurs(xs: seq<J>, mode: string, n: J -> Opt<real>, text: J -> string): seq<Jur> {
  seq(|xs|,i requires 0 <= i < |xs| => JurOf(xs[i],mode,n,text))
}
datatype Out = Out(schema_version: Opt<string>, export_mode: string, xml_schema_skeleton: Xml, jurisdictions: seq<Jur>, orphan_entities: seq<Orphan>,
  checks: seq<Check>, fatal_failure_count: nat, all_fatal_passed: bool, gate_status: string, anomaly_flags: seq<Anomaly>)
datatype Result = Outside | Done(d: Out)

lemma CheckAt(a: seq<J>, b: seq<J>, tol: real, n: J -> Opt<real>, text: J -> string, fl: real -> real, i: int)
  requires 0 <= i < 3*|a|+|b|
  ensures |Checks(a,b,tol,n,text,fl)| == 3*|a|+|b|
  ensures i < 3*|a| ==> Checks(a,b,tol,n,text,fl)[i] == (var r := a[i/3]; Check(Norm(K(r),text), if i%3 == 0 then RevOk(r,tol,n,fl) else if i%3 == 1 then Nonnegative(Em(r,n)) else Nonnegative(Ta(r,n)),"fatal"))
  ensures i >= 3*|a| ==> Checks(a,b,tol,n,text,fl)[i] == (var e := b[i-3*|a|]; Check(Norm(K(e),text),Linked(e,a,text),"fatal"))
{
  reveal Checks();
}
ghost opaque predicate JurisdictionAndRevenue(p: J, mode: string, rs: seq<Jur>, n: J -> Opt<real>, text: J -> string) {
  forall i :: 0 <= i < |T1(p)| && i < |rs| ==> rs[i].jurisdiction_code == Norm(K(T1(p)[i]),text) && rs[i].total_revenue == n(Get(T1(p)[i],"total_revenue"))
}
ghost opaque predicate ProfitAndTaxPaid(p: J, mode: string, rs: seq<Jur>, n: J -> Opt<real>, text: J -> string) {
  forall i :: 0 <= i < |T1(p)| && i < |rs| ==> rs[i].profit_before_tax == n(Get(T1(p)[i],"profit_before_tax")) && rs[i].income_tax_paid == n(Get(T1(p)[i],"income_tax_paid"))
}
ghost opaque predicate AccruedTax(p: J, mode: string, rs: seq<Jur>, n: J -> Opt<real>, text: J -> string) {
  forall i :: 0 <= i < |T1(p)| && i < |rs| ==> rs[i].income_tax_accrued == (if mode == "au_public" then JU else Pack(n(Get(T1(p)[i],"income_tax_accrued"))))
}
ghost opaque predicate Capital(p: J, mode: string, rs: seq<Jur>, n: J -> Opt<real>, text: J -> string) {
  forall i :: 0 <= i < |T1(p)| && i < |rs| ==> rs[i].stated_capital == (if mode == "eu_public" then JU else Pack(n(Get(T1(p)[i],"stated_capital")))) && rs[i].accumulated_earnings == (if mode == "eu_public" then JU else Pack(n(Get(T1(p)[i],"accumulated_earnings"))))
}
ghost opaque predicate EmployeesAndAssets(p: J, mode: string, rs: seq<Jur>, n: J -> Opt<real>, text: J -> string) {
  forall i :: 0 <= i < |T1(p)| && i < |rs| ==> rs[i].number_of_employees == n(Get(T1(p)[i],"number_of_employees")) && rs[i].tangible_assets == (if mode == "eu_public" then JU else Pack(n(Get(T1(p)[i],"tangible_assets"))))
}
ghost opaque predicate RevenueTolerance(p: J, cs: seq<Check>, n: J -> Opt<real>, text: J -> string, fl: real -> real) {
  forall i :: 0 <= i < |T1(p)| && 3*i+0 < |cs| ==> cs[3*i+0].passed == (Re(T1(p)[i],n).Some? && Abs(fl(Re(T1(p)[i],n).x - fl(NumOr(n(Get(T1(p)[i],"related_party_revenue")),0.0) + NumOr(n(Get(T1(p)[i],"unrelated_party_revenue")),0.0)))) <= Tol(p,n))
}
ghost opaque predicate EmployeesCheck(p: J, cs: seq<Check>, n: J -> Opt<real>, text: J -> string, fl: real -> real) {
  forall i :: 0 <= i < |T1(p)| && 3*i+1 < |cs| ==> cs[3*i+1].passed == (Em(T1(p)[i],n).Some? && Em(T1(p)[i],n).x >= 0.0)
}
ghost opaque predicate AssetsCheck(p: J, cs: seq<Check>, n: J -> Opt<real>, text: J -> string, fl: real -> real) {
  forall i :: 0 <= i < |T1(p)| && 3*i+2 < |cs| ==> cs[3*i+2].passed == (Ta(T1(p)[i],n).Some? && Ta(T1(p)[i],n).x >= 0.0)
}
ghost opaque predicate ReferencesCheck(p: J, cs: seq<Check>, n: J -> Opt<real>, text: J -> string, fl: real -> real) {
  forall i :: 0 <= i < |T2(p)| && 3*|T1(p)|+i < |cs| ==> cs[3*|T1(p)|+i].passed == Linked(T2(p)[i],T1(p),text)
}
ghost opaque predicate CheckSeverity(p: J, cs: seq<Check>, n: J -> Opt<real>, text: J -> string, fl: real -> real) {
  forall i :: 0 <= i < |cs| ==> cs[i].severity == "fatal"
}
ghost opaque predicate Table1CheckJurisdiction(p: J, cs: seq<Check>, n: J -> Opt<real>, text: J -> string, fl: real -> real) {
  forall i :: 0 <= i < |cs| && i < 3*|T1(p)| ==> cs[i].jurisdiction_code == Norm(K(T1(p)[i/3]),text)
}
ghost opaque predicate Table2CheckJurisdiction(p: J, cs: seq<Check>, n: J -> Opt<real>, text: J -> string, fl: real -> real) {
  forall i :: 0 <= i < |T2(p)| && 3*|T1(p)|+i < |cs| ==> cs[3*|T1(p)|+i].jurisdiction_code == Norm(K(T2(p)[i]),text)
}
method BuildJurs(p: J, mode: string, n: J -> Opt<real>, text: J -> string) returns (rs: seq<Jur>)
  ensures |rs| == |T1(p)|
  ensures JurisdictionAndRevenue(p,mode,rs,n,text)
  ensures ProfitAndTaxPaid(p,mode,rs,n,text)
  ensures AccruedTax(p,mode,rs,n,text)
  ensures Capital(p,mode,rs,n,text)
  ensures EmployeesAndAssets(p,mode,rs,n,text)
{
  rs := Jurs(T1(p),mode,n,text);
  assert JurisdictionAndRevenue(p,mode,rs,n,text) by { reveal JurisdictionAndRevenue(); }
  assert ProfitAndTaxPaid(p,mode,rs,n,text) by { reveal ProfitAndTaxPaid(); }
  assert AccruedTax(p,mode,rs,n,text) by { reveal AccruedTax(); }
  assert Capital(p,mode,rs,n,text) by { reveal Capital(); }
  assert EmployeesAndAssets(p,mode,rs,n,text) by { reveal EmployeesAndAssets(); }
}
method {:isolate_assertions} BuildChecks(p: J, n: J -> Opt<real>, text: J -> string, fl: real -> real) returns (cs: seq<Check>)
  ensures |cs| == 3*|T1(p)|+|T2(p)|
  ensures RevenueTolerance(p,cs,n,text,fl)
  ensures EmployeesCheck(p,cs,n,text,fl)
  ensures AssetsCheck(p,cs,n,text,fl)
  ensures ReferencesCheck(p,cs,n,text,fl)
  ensures CheckSeverity(p,cs,n,text,fl)
  ensures Table1CheckJurisdiction(p,cs,n,text,fl)
  ensures Table2CheckJurisdiction(p,cs,n,text,fl)
{
  var a := T1(p); var b := T2(p); var tol := Tol(p,n);
  cs := Checks(a,b,tol,n,text,fl);
  assert |cs| == 3*|a|+|b| by { reveal Checks(); }
  assert RevenueTolerance(p,cs,n,text,fl) by {
    reveal RevenueTolerance();
    forall i | 0 <= i < |T1(p)| && 3*i+0 < |cs|
      ensures cs[3*i+0].passed == (Re(T1(p)[i],n).Some? && Abs(fl(Re(T1(p)[i],n).x - fl(NumOr(n(Get(T1(p)[i],"related_party_revenue")),0.0) + NumOr(n(Get(T1(p)[i],"unrelated_party_revenue")),0.0)))) <= Tol(p,n))
    {
      CheckAt(a,b,tol,n,text,fl,3*i+0);
    }
  }
  assert EmployeesCheck(p,cs,n,text,fl) by {
    reveal EmployeesCheck();
    forall i | 0 <= i < |T1(p)| && 3*i+1 < |cs|
      ensures cs[3*i+1].passed == (Em(T1(p)[i],n).Some? && Em(T1(p)[i],n).x >= 0.0)
    {
      CheckAt(a,b,tol,n,text,fl,3*i+1);
    }
  }
  assert AssetsCheck(p,cs,n,text,fl) by {
    reveal AssetsCheck();
    forall i | 0 <= i < |T1(p)| && 3*i+2 < |cs|
      ensures cs[3*i+2].passed == (Ta(T1(p)[i],n).Some? && Ta(T1(p)[i],n).x >= 0.0)
    {
      CheckAt(a,b,tol,n,text,fl,3*i+2);
    }
  }
  assert ReferencesCheck(p,cs,n,text,fl) by {
    reveal ReferencesCheck();
    forall i | 0 <= i < |T2(p)| && 3*|T1(p)|+i < |cs|
      ensures cs[3*|T1(p)|+i].passed == Linked(T2(p)[i],T1(p),text)
    {
      CheckAt(a,b,tol,n,text,fl,3*|a|+i);
    }
  }
  assert CheckSeverity(p,cs,n,text,fl) by {
    reveal CheckSeverity();
    forall i | 0 <= i < |cs|
      ensures cs[i].severity == "fatal"
    {
      CheckAt(a,b,tol,n,text,fl,i);
    }
  }
  assert Table1CheckJurisdiction(p,cs,n,text,fl) by {
    reveal Table1CheckJurisdiction();
    forall i | 0 <= i < |cs| && i < 3*|T1(p)|
      ensures cs[i].jurisdiction_code == Norm(K(T1(p)[i/3]),text)
    {
      CheckAt(a,b,tol,n,text,fl,i);
    }
  }
  assert Table2CheckJurisdiction(p,cs,n,text,fl) by {
    reveal Table2CheckJurisdiction();
    forall i | 0 <= i < |T2(p)| && 3*|T1(p)|+i < |cs|
      ensures cs[3*|T1(p)|+i].jurisdiction_code == Norm(K(T2(p)[i]),text)
    {
      CheckAt(a,b,tol,n,text,fl,3*|a|+i);
    }
  }
}
method TwinCompute(p: J, n: J -> Opt<real>, text: J -> string, fl: real -> real) returns (o: Result)
  ensures o.Outside? <==> !Bounded(p,n)
  ensures o.Done? ==> (o.d.schema_version == Schema(p,text) && o.d.xml_schema_skeleton.schema_version == o.d.schema_version)
  ensures o.Done? ==> (o.d.export_mode == (if Get(p,"export_mode") == JS("eu_public") then "eu_public" else if Get(p,"export_mode") == JS("au_public") then "au_public" else "private_filing"))
  ensures o.Done? ==> (o.d.xml_schema_skeleton.root_element == "CBC_OECD" && o.d.xml_schema_skeleton.reporting_entity == Party(Norm(Get(p,"reporting_entity_name"),text),Norm(Get(p,"reporting_entity_tin"),text)))
  ensures o.Done? ==> (o.d.xml_schema_skeleton.table1_jurisdiction_count == |T1(p)| && o.d.xml_schema_skeleton.table2_entity_count == |T2(p)|)
  ensures o.Done? ==> (|o.d.jurisdictions| == |T1(p)|)
  ensures o.Done? ==> JurisdictionAndRevenue(p,o.d.export_mode,o.d.jurisdictions,n,text)
  ensures o.Done? ==> ProfitAndTaxPaid(p,o.d.export_mode,o.d.jurisdictions,n,text)
  ensures o.Done? ==> AccruedTax(p,o.d.export_mode,o.d.jurisdictions,n,text)
  ensures o.Done? ==> Capital(p,o.d.export_mode,o.d.jurisdictions,n,text)
  ensures o.Done? ==> EmployeesAndAssets(p,o.d.export_mode,o.d.jurisdictions,n,text)
  ensures o.Done? ==> (|o.d.checks| == 3*|T1(p)| + |T2(p)|)
  ensures o.Done? ==> RevenueTolerance(p,o.d.checks,n,text,fl)
  ensures o.Done? ==> EmployeesCheck(p,o.d.checks,n,text,fl)
  ensures o.Done? ==> AssetsCheck(p,o.d.checks,n,text,fl)
  ensures o.Done? ==> ReferencesCheck(p,o.d.checks,n,text,fl)
  ensures o.Done? ==> CheckSeverity(p,o.d.checks,n,text,fl)
  ensures o.Done? ==> Table1CheckJurisdiction(p,o.d.checks,n,text,fl)
  ensures o.Done? ==> Table2CheckJurisdiction(p,o.d.checks,n,text,fl)
  ensures o.Done? ==> (o.d.fatal_failure_count == Failed(o.d.checks,0,0))
  ensures o.Done? ==> (o.d.all_fatal_passed <==> |T1(p)| > 0 && o.d.fatal_failure_count == 0)
  ensures o.Done? ==> (o.d.gate_status == (if o.d.all_fatal_passed then "auto_pass" else "review_required"))
  ensures o.Done? ==> (o.d.orphan_entities == Orphans(T2(p),T1(p),text,0))
  ensures o.Done? ==> (o.d.anomaly_flags == Anomalies(T1(p),n,text,0))
{
  if !Bounded(p,n) { return Outside; }
  var a := T1(p); var b := T2(p);
  var mode := Mode(Get(p,"export_mode")); var schema := Schema(p,text);
  var xml := Xml(schema,"CBC_OECD",Party(Norm(Get(p,"reporting_entity_name"),text),Norm(Get(p,"reporting_entity_tin"),text)),|a|,|b|);
  var cs := BuildChecks(p,n,text,fl);
  var rs := BuildJurs(p,mode,n,text);
  var failures := Failed(cs,0,0);
  var pass := |a| > 0 && failures == 0;
  o := Done(Out(schema,mode,xml,rs,Orphans(b,a,text,0),cs,failures,pass,if pass then "auto_pass" else "review_required",Anomalies(a,n,text,0)));
}
function Identity(x: real): real { x }
function ExampleNumber(j: J): Opt<real> { if j.JNum? then Some(j.r) else Nil }
lemma ExampleClosedTolerance()
  ensures RevOk(JO([],map["total_revenue":=JNum(12.0),"related_party_revenue":=JNum(7.0),"unrelated_party_revenue":=JNum(4.0)]),1.0,ExampleNumber,Identity)
  ensures !RevOk(JO([],map["total_revenue":=JNum(12.0),"related_party_revenue":=JNum(7.0),"unrelated_party_revenue":=JNum(4.0)]),0.99,ExampleNumber,Identity)
{
}
lemma ExampleMissingAndZero()
  ensures !Nonnegative(Nil) && Nonnegative(Some(0.0)) && !Nonnegative(Some(-1.0))
  ensures Tol(JO([],map["rounding_tolerance":=JNum(-1.0)]),ExampleNumber) == 0.0
  ensures Tol(JO([],map[]),ExampleNumber) == 1.0
{
}

method AssertSpec(p: J, n: J -> Opt<real>, text: J -> string, fl: real -> real)
{
  hide *;
  var o := TwinCompute(p, n, text, fl);
  assert o.Outside? <==> !Bounded(p,n);
  assert o.Done? ==> (o.d.schema_version == Schema(p,text) && o.d.xml_schema_skeleton.schema_version == o.d.schema_version);
  assert o.Done? ==> (o.d.export_mode == (if Get(p,"export_mode") == JS("eu_public") then "eu_public" else if Get(p,"export_mode") == JS("au_public") then "au_public" else "private_filing"));
  assert o.Done? ==> (o.d.xml_schema_skeleton.root_element == "CBC_OECD" && o.d.xml_schema_skeleton.reporting_entity == Party(Norm(Get(p,"reporting_entity_name"),text),Norm(Get(p,"reporting_entity_tin"),text)));
  assert o.Done? ==> (o.d.xml_schema_skeleton.table1_jurisdiction_count == |T1(p)| && o.d.xml_schema_skeleton.table2_entity_count == |T2(p)|);
  assert o.Done? ==> (|o.d.jurisdictions| == |T1(p)|);
  assert o.Done? ==> JurisdictionAndRevenue(p,o.d.export_mode,o.d.jurisdictions,n,text);
  assert o.Done? ==> ProfitAndTaxPaid(p,o.d.export_mode,o.d.jurisdictions,n,text);
  assert o.Done? ==> AccruedTax(p,o.d.export_mode,o.d.jurisdictions,n,text);
  assert o.Done? ==> Capital(p,o.d.export_mode,o.d.jurisdictions,n,text);
  assert o.Done? ==> EmployeesAndAssets(p,o.d.export_mode,o.d.jurisdictions,n,text);
  assert o.Done? ==> (|o.d.checks| == 3*|T1(p)| + |T2(p)|);
  assert o.Done? ==> RevenueTolerance(p,o.d.checks,n,text,fl);
  assert o.Done? ==> EmployeesCheck(p,o.d.checks,n,text,fl);
  assert o.Done? ==> AssetsCheck(p,o.d.checks,n,text,fl);
  assert o.Done? ==> ReferencesCheck(p,o.d.checks,n,text,fl);
  assert o.Done? ==> CheckSeverity(p,o.d.checks,n,text,fl);
  assert o.Done? ==> Table1CheckJurisdiction(p,o.d.checks,n,text,fl);
  assert o.Done? ==> Table2CheckJurisdiction(p,o.d.checks,n,text,fl);
  assert o.Done? ==> (o.d.fatal_failure_count == Failed(o.d.checks,0,0));
  assert o.Done? ==> (o.d.all_fatal_passed <==> |T1(p)| > 0 && o.d.fatal_failure_count == 0);
  assert o.Done? ==> (o.d.gate_status == (if o.d.all_fatal_passed then "auto_pass" else "review_required"));
  assert o.Done? ==> (o.d.orphan_entities == Orphans(T2(p),T1(p),text,0));
  assert o.Done? ==> (o.d.anomaly_flags == Anomalies(T1(p),n,text,0));
}
