datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
opaque function Mul(a: real, b: real): real { a * b }
function Abs(x: real): real { if x < 0.0 then -x else x }
function BoundedInt(v: J, max: real, text: J -> string, number: J -> Opt<real>): Opt<real> {
  var n := if v.JNum? then Some(v.r) else if v.JS? && |text(v)| != 0 then number(v) else Nil;
  if n.Some? && n.x == n.x.Floor as real && 0.0 <= n.x <= max then n else Nil
}
function Money(v: J, text: J -> string, number: J -> Opt<real>): Opt<real> { BoundedInt(v, 10000000000.0, text, number) }
function Rate(v: J, text: J -> string, number: J -> Opt<real>): Opt<real> { BoundedInt(v, 20000.0, text, number) }
predicate Declared(v: J) { !v.JU? && !v.JN? && v != JS("") }
predicate Digit(c: char) { '0' <= c <= '9' }
predicate IsDate(v: J) {
  v.JS? && |v.s| == 10 && Digit(v.s[0]) && Digit(v.s[1]) && Digit(v.s[2]) && Digit(v.s[3]) && v.s[4] == '-' &&
  Digit(v.s[5]) && Digit(v.s[6]) && v.s[7] == '-' && Digit(v.s[8]) && Digit(v.s[9])
}
// JavaScript string order.
predicate Before(a: string, b: string)
  decreases |a|
{
  if |b| == 0 then false else if |a| == 0 then true else if a[0] != b[0] then a[0] < b[0] else Before(a[1..], b[1..])
}
datatype Period = Period(start_date: string, end_date: string)
function PeriodOf(p: J): Opt<Period> {
  var s := Get(Get(p,"statement_period"),"start_date"); var e := Get(Get(p,"statement_period"),"end_date");
  if IsDate(s) && IsDate(e) && !Before(e.s, s.s) then Some(Period(s.s, e.s)) else Nil
}
function RoundDiv(num: real, den: real, fl: real -> real): real
  requires den > 0.0
{
  var q := fl(fl(Abs(num) + (den / 2.0).Floor as real) / den).Floor as real;
  if num < 0.0 then -q else q
}
function Required(loaned: real, margin: real, fl: real -> real): real {
  fl(fl(fl(Mul(loaned, margin)) + 99.0) / 100.0).Floor as real
}
datatype Mark = Mark(date: string, loaned_market_value_minor: real, collateral_value_minor: real, required_collateral_minor: real, mark_ok: bool, daily_net_minor: real)
function MarkOf(m: J, basis: string, margin: real, text: J -> string, number: J -> Opt<real>, fl: real -> real): Opt<Mark> {
  var date := Get(m,"date");
  var loaned := Money(Get(m,"loaned_market_value_minor"), text, number);
  var coll := Money(Get(m,"collateral_value_minor"), text, number);
  var bench := Rate(Get(m,"benchmark_rate_bps"), text, number);
  var spread := Rate(Get(m,"rebate_spread_bps"), text, number);
  var fee := Rate(Get(m,"fee_rate_bps"), text, number);
  if !IsDate(date) || loaned.Nil? || coll.Nil? then Nil
  else if basis == "rebate_basis" && (bench.Nil? || spread.Nil?) then Nil
  else if basis != "rebate_basis" && fee.Nil? then Nil
  else
    var net := if basis == "rebate_basis" then -RoundDiv(fl(Mul(coll.x, fl(bench.x - spread.x))), 3600000.0, fl) else RoundDiv(fl(Mul(loaned.x, fee.x)), 3600000.0, fl);
    var req := Required(loaned.x, margin, fl);
    Some(Mark(date.s, loaned.x, coll.x, req, coll.x >= req, net))
}
function Marks(ms: seq<J>, basis: string, margin: real, text: J -> string, number: J -> Opt<real>, fl: real -> real): seq<Mark>
  decreases |ms|
{
  if |ms| == 0 then [] else
    var k := MarkOf(ms[|ms|-1], basis, margin, text, number, fl);
    Marks(ms[..|ms|-1], basis, margin, text, number, fl) + (if k.Some? then [k.x] else [])
}
function Supplied(row: J): seq<J> {
  var m := Get(row,"daily_marks");
  if !m.JA? then [] else if |m.a| > 120 then m.a[..120] else m.a
}
function Total(ms: seq<Mark>, fl: real -> real): real
  decreases |ms|
{
  if |ms| == 0 then 0.0 else fl(Total(ms[..|ms|-1], fl) + ms[|ms|-1].daily_net_minor)
}
function Breaches(ms: seq<Mark>): nat
  decreases |ms|
{
  if |ms| == 0 then 0 else Breaches(ms[..|ms|-1]) + (if ms[|ms|-1].mark_ok then 0 else 1)
}
function Short(m: Mark, fl: real -> real): real { fl(m.required_collateral_minor - m.collateral_value_minor) }
datatype Worst = Worst(date: string, shortfall: real)
function WorstOf(ms: seq<Mark>, fl: real -> real): Opt<Worst>
  decreases |ms|
{
  if |ms| == 0 then Nil else
    var w := WorstOf(ms[..|ms|-1], fl); var m := ms[|ms|-1];
    if !m.mark_ok && (w.Nil? || Short(m,fl) > w.x.shortfall) then Some(Worst(m.date, Short(m,fl))) else w
}
datatype Loan = Loan(loan_id: string, basis: string, day_count: nat, daily_marks: seq<Mark>, computed_total_minor: real, statement_amount_minor: real,
  diff_minor: real, matches: bool, collateral_breach_count: nat, worst_breach_date: Opt<string>, worst_shortfall_minor: real)
function Statement(row: J): Opt<real> {
  var a := Get(row,"statement_amount_minor");
  if a.JNum? && a.r == a.r.Floor as real && Abs(a.r) <= 10000000000.0 then Some(a.r) else Nil
}
predicate BasisOk(b: J) { b == JS("rebate_basis") || b == JS("fee_basis") }
function MakeLoan(id: string, basis: string, ms: seq<Mark>, stmt: real, tol: real, fl: real -> real): Loan {
  var total := Total(ms, fl);
  var diff := fl(total - stmt);
  var w := WorstOf(ms, fl);
  Loan(id, basis, |ms|, ms, total, stmt, diff, Abs(diff) <= tol, Breaches(ms), if w.Some? then Some(w.x.date) else Nil, if w.Some? then w.x.shortfall else 0.0)
}
predicate Used(ls: seq<Loan>, id: string) { exists i :: 0 <= i < |ls| && ls[i].loan_id == id }
function Loans(rows: seq<J>, tol: real, margin: real, text: J -> string, number: J -> Opt<real>, fl: real -> real): seq<Loan>
  decreases |rows|
{
  if |rows| == 0 then [] else
    var prev := Loans(rows[..|rows|-1], tol, margin, text, number, fl);
    var row := rows[|rows|-1];
    var id := text(Get(row,"loan_id"));
    var basis := Get(row,"basis");
    var stmt := Statement(row);
    if |prev| >= 40 || |id| == 0 || Used(prev, id) || !BasisOk(basis) || stmt.Nil? then prev else
      var ms := Marks(Supplied(row), basis.s, margin, text, number, fl);
      if |ms| == 0 then prev else prev + [MakeLoan(id, basis.s, ms, stmt.x, tol, fl)]
}
function Rows(p: J): seq<J> { var l := Get(p,"loans"); if l.JA? then l.a else [] }
datatype Finding = Finding(code: string, severity: string, loan_id: string)
function FindingsFor(l: Loan): seq<Finding> {
  (if !l.matches then [Finding("STATEMENT_AMOUNT_DIVERGES","high",l.loan_id)] else []) +
  (if l.collateral_breach_count > 0 then [Finding("COLLATERAL_MARK_BREACH","high",l.loan_id)] else [])
}
function Findings(ls: seq<Loan>): seq<Finding>
  decreases |ls|
{
  if |ls| == 0 then [] else Findings(ls[..|ls|-1]) + FindingsFor(ls[|ls|-1])
}
predicate Faulty(l: Loan) { !l.matches || l.collateral_breach_count > 0 }
datatype Decision = Decision(gate_policy: string, execution_state: string, reason: Opt<string>)
datatype Out = Out(decision: Decision, verdict: string, statement_period: Opt<Period>, diff_tolerance_minor: Opt<real>, required_margin_pct: Opt<real>,
  loan_count: nat, loans: seq<Loan>, findings: seq<Finding>)
datatype Result = Outside | Done(d: Out)
function Tolerance(p: J, text: J -> string, number: J -> Opt<real>): Opt<real> {
  if Declared(Get(p,"diff_tolerance_minor")) then Money(Get(p,"diff_tolerance_minor"), text, number) else Nil
}
function Margin(p: J, number: J -> Opt<real>): Opt<real> {
  var v := Get(p,"required_margin_pct");
  var n := if Declared(v) then number(v) else Nil;
  if n.Some? && (n.x == 102.0 || n.x == 105.0) then n else Nil
}
function Accepted(p: J, text: J -> string, number: J -> Opt<real>, fl: real -> real): seq<Loan> {
  if Tolerance(p, text, number).Some? && Margin(p,number).Some? then Loans(Rows(p), Tolerance(p, text, number).x, Margin(p,number).x, text, number, fl) else []
}
lemma WorstFacts(ms: seq<Mark>, fl: real -> real)
  ensures Breaches(ms) == 0 <==> forall j :: 0 <= j < |ms| ==> ms[j].mark_ok
  ensures WorstOf(ms,fl).Nil? <==> forall j :: 0 <= j < |ms| ==> ms[j].mark_ok
  ensures WorstOf(ms,fl).Some? ==> (exists k :: (0 <= k < |ms| && !ms[k].mark_ok && WorstOf(ms,fl).x == Worst(ms[k].date, Short(ms[k],fl))
    && (forall j :: 0 <= j < |ms| && !ms[j].mark_ok ==> Short(ms[j],fl) <= Short(ms[k],fl))
    && (forall j :: 0 <= j < k && !ms[j].mark_ok ==> Short(ms[j],fl) < Short(ms[k],fl))))
  decreases |ms|
{
  if |ms| > 0 {
    var h := ms[..|ms|-1];
    WorstFacts(h,fl);
    assert forall j :: 0 <= j < |h| ==> h[j] == ms[j];
    var w := WorstOf(h,fl); var m := ms[|ms|-1];
    if !m.mark_ok && (w.Nil? || Short(m,fl) > w.x.shortfall) {
      var k := |ms|-1;
      assert !ms[k].mark_ok && WorstOf(ms,fl).x == Worst(ms[k].date, Short(ms[k],fl));
    } else if w.Some? {
      var k :| 0 <= k < |h| && !h[k].mark_ok && w.x == Worst(h[k].date, Short(h[k],fl))
        && (forall j :: 0 <= j < |h| && !h[j].mark_ok ==> Short(h[j],fl) <= Short(h[k],fl))
        && (forall j :: 0 <= j < k && !h[j].mark_ok ==> Short(h[j],fl) < Short(h[k],fl));
      assert !ms[k].mark_ok && WorstOf(ms,fl).x == Worst(ms[k].date, Short(ms[k],fl));
    }
  }
}
predicate Shape(l: Loan, tol: real, margin: real, fl: real -> real) {
  |l.loan_id| > 0 && (l.basis == "rebate_basis" || l.basis == "fee_basis") && 1 <= |l.daily_marks| <= 120 &&
  l == MakeLoan(l.loan_id, l.basis, l.daily_marks, l.statement_amount_minor, tol, fl) &&
  (forall j :: 0 <= j < |l.daily_marks| ==> (l.daily_marks[j].required_collateral_minor == Required(l.daily_marks[j].loaned_market_value_minor, margin, fl)
    && l.daily_marks[j].mark_ok == (l.daily_marks[j].collateral_value_minor >= l.daily_marks[j].required_collateral_minor)))
}
lemma MarkFacts(ms: seq<J>, basis: string, margin: real, text: J -> string, number: J -> Opt<real>, fl: real -> real)
  ensures |Marks(ms,basis,margin, text, number,fl)| <= |ms|
  ensures forall j :: 0 <= j < |Marks(ms,basis,margin, text, number,fl)| ==>
    var m := Marks(ms,basis,margin, text, number,fl)[j];
    m.required_collateral_minor == Required(m.loaned_market_value_minor, margin, fl) && m.mark_ok == (m.collateral_value_minor >= m.required_collateral_minor)
  decreases |ms|
{
  if |ms| > 0 {
    MarkFacts(ms[..|ms|-1],basis,margin,text,number,fl);
  }
}
lemma LoanFacts(rows: seq<J>, tol: real, margin: real, text: J -> string, number: J -> Opt<real>, fl: real -> real)
  ensures |Loans(rows,tol,margin,text,number,fl)| <= 40
  ensures forall i :: 0 <= i < |Loans(rows,tol,margin,text,number,fl)| ==> Shape(Loans(rows,tol,margin,text,number,fl)[i],tol,margin,fl)
  ensures forall i, k :: 0 <= i < k < |Loans(rows,tol,margin,text,number,fl)| ==> Loans(rows,tol,margin,text,number,fl)[i].loan_id != Loans(rows,tol,margin,text,number,fl)[k].loan_id
  decreases |rows|
{
  if |rows| > 0 {
    var prev := Loans(rows[..|rows|-1],tol,margin,text,number,fl);
    LoanFacts(rows[..|rows|-1],tol,margin,text,number,fl);
    var row := rows[|rows|-1];
    var basis := Get(row,"basis");
    if BasisOk(basis) {
      MarkFacts(Supplied(row),basis.s,margin,text,number,fl);
    }
  }
}
lemma FindingFacts(ls: seq<Loan>)
  ensures |Findings(ls)| == 0 <==> forall i :: 0 <= i < |ls| ==> !Faulty(ls[i])
  ensures forall f :: f in Findings(ls) ==> f.severity == "high"
  decreases |ls|
{
  if |ls| > 0 {
    FindingFacts(ls[..|ls|-1]);
    assert forall i :: 0 <= i < |ls|-1 ==> ls[..|ls|-1][i] == ls[i];
  }
}
lemma Properties(rows: seq<J>, tol: real, margin: real, text: J -> string, number: J -> Opt<real>, fl: real -> real)
  ensures var ls := Loans(rows,tol,margin,text,number,fl); |ls| <= 40
  ensures var ls := Loans(rows,tol,margin,text,number,fl); forall i, k :: 0 <= i < k < |ls| ==> ls[i].loan_id != ls[k].loan_id
  ensures var ls := Loans(rows,tol,margin,text,number,fl); forall i, k :: 0 <= i < k < |ls| ==> ls[i].loan_id != ls[k].loan_id
  ensures var ls := Loans(rows,tol,margin,text,number,fl); forall i :: 0 <= i < |ls| ==> |ls[i].loan_id| > 0 && (ls[i].basis == "rebate_basis" || ls[i].basis == "fee_basis")
  ensures var ls := Loans(rows,tol,margin,text,number,fl); forall i :: 0 <= i < |ls| ==> ls[i].day_count == |ls[i].daily_marks| && 1 <= |ls[i].daily_marks| <= 120
  ensures var ls := Loans(rows,tol,margin,text,number,fl); forall i :: 0 <= i < |ls| ==> forall j :: 0 <= j < |ls[i].daily_marks| ==> ls[i].daily_marks[j].required_collateral_minor == fl(fl(fl(Mul(ls[i].daily_marks[j].loaned_market_value_minor, margin)) + 99.0) / 100.0).Floor as real
  ensures var ls := Loans(rows,tol,margin,text,number,fl); forall i :: 0 <= i < |ls| ==> forall j :: 0 <= j < |ls[i].daily_marks| ==> (ls[i].daily_marks[j].mark_ok <==> ls[i].daily_marks[j].collateral_value_minor >= ls[i].daily_marks[j].required_collateral_minor)
  ensures var ls := Loans(rows,tol,margin,text,number,fl); forall i :: 0 <= i < |ls| ==> ls[i].computed_total_minor == Total(ls[i].daily_marks,fl)
  ensures var ls := Loans(rows,tol,margin,text,number,fl); forall i :: 0 <= i < |ls| ==> ls[i].diff_minor == fl(ls[i].computed_total_minor - ls[i].statement_amount_minor)
  ensures var ls := Loans(rows,tol,margin,text,number,fl); forall i :: 0 <= i < |ls| ==> (ls[i].matches <==> Abs(ls[i].diff_minor) <= tol)
  ensures var ls := Loans(rows,tol,margin,text,number,fl); forall i :: 0 <= i < |ls| ==> ls[i].collateral_breach_count == Breaches(ls[i].daily_marks) && (ls[i].collateral_breach_count == 0 <==> forall j :: 0 <= j < |ls[i].daily_marks| ==> ls[i].daily_marks[j].mark_ok)
  ensures var ls := Loans(rows,tol,margin,text,number,fl); forall i :: 0 <= i < |ls| ==> (ls[i].collateral_breach_count == 0 ==> ls[i].worst_breach_date == Nil && ls[i].worst_shortfall_minor == 0.0)
  ensures var ls := Loans(rows,tol,margin,text,number,fl); forall i :: 0 <= i < |ls| ==> ls[i].collateral_breach_count > 0 ==> exists k :: 0 <= k < |ls[i].daily_marks| && !ls[i].daily_marks[k].mark_ok && ls[i].worst_breach_date == Some(ls[i].daily_marks[k].date) && ls[i].worst_shortfall_minor == fl(ls[i].daily_marks[k].required_collateral_minor - ls[i].daily_marks[k].collateral_value_minor) && (forall j :: 0 <= j < |ls[i].daily_marks| && !ls[i].daily_marks[j].mark_ok ==> Short(ls[i].daily_marks[j],fl) <= ls[i].worst_shortfall_minor) && (forall j :: 0 <= j < k && !ls[i].daily_marks[j].mark_ok ==> Short(ls[i].daily_marks[j],fl) < ls[i].worst_shortfall_minor)
{
  var ls := Loans(rows,tol,margin,text,number,fl);
  LoanFacts(rows,tol,margin,text,number,fl);
  forall i | 0 <= i < |ls|
  {
    WorstFacts(ls[i].daily_marks,fl);
  }
}
lemma MarkRules(m: J, mg: real, text: J -> string, number: J -> Opt<real>, fl: real -> real)
  ensures MarkOf(m,"fee_basis",mg, text, number,fl).Some? ==> Rate(Get(m,"fee_rate_bps"), text, number).Some? && Money(Get(m,"loaned_market_value_minor"), text, number).Some? && MarkOf(m,"fee_basis",mg, text, number,fl).x.daily_net_minor == RoundDiv(fl(Mul(Money(Get(m,"loaned_market_value_minor"), text, number).x, Rate(Get(m,"fee_rate_bps"), text, number).x)), 3600000.0, fl)
  ensures MarkOf(m,"rebate_basis",mg, text, number,fl).Some? ==> Money(Get(m,"collateral_value_minor"), text, number).Some? && Rate(Get(m,"benchmark_rate_bps"), text, number).Some? && Rate(Get(m,"rebate_spread_bps"), text, number).Some? && MarkOf(m,"rebate_basis",mg, text, number,fl).x.daily_net_minor == -RoundDiv(fl(Mul(Money(Get(m,"collateral_value_minor"), text, number).x, fl(Rate(Get(m,"benchmark_rate_bps"), text, number).x - Rate(Get(m,"rebate_spread_bps"), text, number).x))), 3600000.0, fl)
{
}
lemma MoneyRules(text: J -> string, number: J -> Opt<real>)
  ensures forall v: J {:trigger Money(v,text,number)} :: Money(v,text,number) == (if (v.JNum? || (v.JS? && |text(v)| > 0 && number(v).Some?)) && (var x := if v.JNum? then v.r else number(v).x; x == x.Floor as real && 0.0 <= x <= 10000000000.0) then Some(if v.JNum? then v.r else number(v).x) else Nil)
  ensures forall v: J {:trigger Rate(v,text,number)} :: Rate(v,text,number) == (if (v.JNum? || (v.JS? && |text(v)| > 0 && number(v).Some?)) && (var x := if v.JNum? then v.r else number(v).x; x == x.Floor as real && 0.0 <= x <= 20000.0) then Some(if v.JNum? then v.r else number(v).x) else Nil)
{
}
lemma TotalRule(fl: real -> real)
  ensures forall ms: seq<Mark> {:trigger Total(ms,fl)} :: Total(ms,fl) == (if |ms| == 0 then 0.0 else fl(Total(ms[..|ms|-1],fl) + ms[|ms|-1].daily_net_minor))
{
}
lemma ExampleRounding()
  ensures RoundDiv(1800000.0, 3600000.0, x => x) == 1.0 && RoundDiv(-1800000.0, 3600000.0, x => x) == -1.0 && RoundDiv(1799999.0, 3600000.0, x => x) == 0.0
  ensures Required(100.0, 102.0, x => x) == 102.0 && Required(101.0, 102.0, x => x) == 104.0
{
  reveal Mul();
}
lemma ExampleDates()
  ensures IsDate(JS("2026-06-01")) && !IsDate(JS("2026-6-01")) && Before("2026-06-01","2026-06-02") && !Before("2026-06-02","2026-06-02")
{
}
method TwinCompute(p: J, text: J -> string, number: J -> Opt<real>, fl: real -> real) returns (o: Result)
  ensures o.Done?
  ensures o.Done? ==> (!Declared(Get(p,"diff_tolerance_minor")) || Money(Get(p,"diff_tolerance_minor"), text, number).Nil? ==> o.d.decision.reason == Some("diff_tolerance_not_declared") && o.d.diff_tolerance_minor == Nil && o.d.required_margin_pct == Nil && o.d.statement_period == Nil && o.d.loan_count == 0)
  ensures o.Done? ==> (o.d.diff_tolerance_minor == (if Declared(Get(p,"diff_tolerance_minor")) then Money(Get(p,"diff_tolerance_minor"), text, number) else Nil))
  ensures o.Done? ==> (Tolerance(p, text, number).Some? && (!Declared(Get(p,"required_margin_pct")) || number(Get(p,"required_margin_pct")).Nil? || (number(Get(p,"required_margin_pct")).x != 102.0 && number(Get(p,"required_margin_pct")).x != 105.0)) ==> o.d.decision.reason == Some("required_margin_pct_not_declared") && o.d.required_margin_pct == Nil && o.d.statement_period == Nil && o.d.loan_count == 0)
  ensures o.Done? ==> (Tolerance(p, text, number).Some? && Declared(Get(p,"required_margin_pct")) && number(Get(p,"required_margin_pct")).Some? && (number(Get(p,"required_margin_pct")).x == 102.0 || number(Get(p,"required_margin_pct")).x == 105.0) ==> o.d.required_margin_pct == number(Get(p,"required_margin_pct")))
  ensures o.Done? ==> (o.d.statement_period == (if Tolerance(p, text, number).Some? && Margin(p,number).Some? then PeriodOf(p) else Nil))
  ensures o.Done? ==> (o.d.loan_count == |Accepted(p,text,number,fl)|)
  ensures o.Done? ==> (o.d.decision.execution_state == "ran" <==> Tolerance(p, text, number).Some? && Margin(p,number).Some? && PeriodOf(p).Some? && |Accepted(p,text,number,fl)| > 0)
  ensures o.Done? ==> (o.d.decision.execution_state == "ran" || o.d.decision.execution_state == "did_not_run")
  ensures o.Done? ==> (o.d.decision.execution_state == "ran" ==> o.d.decision.reason == Nil && o.d.loans == Accepted(p,text,number,fl))
  ensures o.Done? ==> (Tolerance(p, text, number).Some? && Margin(p,number).Some? && !(o.d.decision.execution_state == "ran") ==> o.d.decision.reason == Some("required_inputs_incomplete"))
  ensures o.Done? ==> (!(o.d.decision.execution_state == "ran") ==> o.d.verdict == "INDETERMINATE" && o.d.decision.gate_policy == "review_required" && o.d.loans == [] && o.d.findings == [])
  ensures o.Done? ==> (|o.d.loans| <= 40)
  ensures o.Done? ==> (forall i, k :: 0 <= i < k < |o.d.loans| ==> o.d.loans[i].loan_id != o.d.loans[k].loan_id)
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> |o.d.loans[i].loan_id| > 0 && (o.d.loans[i].basis == "rebate_basis" || o.d.loans[i].basis == "fee_basis"))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> o.d.loans[i].day_count == |o.d.loans[i].daily_marks| && 1 <= |o.d.loans[i].daily_marks| <= 120)
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> o.d.required_margin_pct.Some? && forall j :: 0 <= j < |o.d.loans[i].daily_marks| ==> o.d.loans[i].daily_marks[j].required_collateral_minor == fl(fl(fl(Mul(o.d.loans[i].daily_marks[j].loaned_market_value_minor, o.d.required_margin_pct.x)) + 99.0) / 100.0).Floor as real)
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> forall j :: 0 <= j < |o.d.loans[i].daily_marks| ==> (o.d.loans[i].daily_marks[j].mark_ok <==> o.d.loans[i].daily_marks[j].collateral_value_minor >= o.d.loans[i].daily_marks[j].required_collateral_minor))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> o.d.loans[i].computed_total_minor == Total(o.d.loans[i].daily_marks,fl))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> o.d.loans[i].diff_minor == fl(o.d.loans[i].computed_total_minor - o.d.loans[i].statement_amount_minor))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> o.d.diff_tolerance_minor.Some? && (o.d.loans[i].matches <==> Abs(o.d.loans[i].diff_minor) <= o.d.diff_tolerance_minor.x))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> o.d.loans[i].collateral_breach_count == Breaches(o.d.loans[i].daily_marks) && (o.d.loans[i].collateral_breach_count == 0 <==> forall j :: 0 <= j < |o.d.loans[i].daily_marks| ==> o.d.loans[i].daily_marks[j].mark_ok))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> (o.d.loans[i].collateral_breach_count == 0 ==> o.d.loans[i].worst_breach_date == Nil && o.d.loans[i].worst_shortfall_minor == 0.0))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> o.d.loans[i].collateral_breach_count > 0 ==> exists k :: 0 <= k < |o.d.loans[i].daily_marks| && !o.d.loans[i].daily_marks[k].mark_ok && o.d.loans[i].worst_breach_date == Some(o.d.loans[i].daily_marks[k].date) && o.d.loans[i].worst_shortfall_minor == fl(o.d.loans[i].daily_marks[k].required_collateral_minor - o.d.loans[i].daily_marks[k].collateral_value_minor) && (forall j :: 0 <= j < |o.d.loans[i].daily_marks| && !o.d.loans[i].daily_marks[j].mark_ok ==> Short(o.d.loans[i].daily_marks[j],fl) <= o.d.loans[i].worst_shortfall_minor) && (forall j :: 0 <= j < k && !o.d.loans[i].daily_marks[j].mark_ok ==> Short(o.d.loans[i].daily_marks[j],fl) < o.d.loans[i].worst_shortfall_minor))
  ensures o.Done? ==> (o.d.decision.execution_state == "ran" ==> o.d.findings == Findings(o.d.loans))
  ensures o.Done? ==> (o.d.decision.execution_state == "ran" ==> (o.d.verdict == "DIVERGES" <==> exists i :: 0 <= i < |o.d.loans| && (!o.d.loans[i].matches || o.d.loans[i].collateral_breach_count > 0)))
  ensures o.Done? ==> (o.d.decision.execution_state == "ran" ==> (o.d.verdict == "MATCHES" <==> forall i :: 0 <= i < |o.d.loans| ==> o.d.loans[i].matches && o.d.loans[i].collateral_breach_count == 0))
  ensures o.Done? ==> (o.d.decision.execution_state == "ran" ==> o.d.decision.gate_policy == (if o.d.verdict == "DIVERGES" then "review_required" else "auto_pass"))
  ensures forall m: J, margin: real {:trigger MarkOf(m,"fee_basis",margin, text, number,fl)} :: MarkOf(m,"fee_basis",margin, text, number,fl).Some? ==> Rate(Get(m,"fee_rate_bps"), text, number).Some? && Money(Get(m,"loaned_market_value_minor"), text, number).Some? && MarkOf(m,"fee_basis",margin, text, number,fl).x.daily_net_minor == RoundDiv(fl(Mul(Money(Get(m,"loaned_market_value_minor"), text, number).x, Rate(Get(m,"fee_rate_bps"), text, number).x)), 3600000.0, fl)
  ensures forall m: J, margin: real {:trigger MarkOf(m,"rebate_basis",margin, text, number,fl)} :: MarkOf(m,"rebate_basis",margin, text, number,fl).Some? ==> Money(Get(m,"collateral_value_minor"), text, number).Some? && Rate(Get(m,"benchmark_rate_bps"), text, number).Some? && Rate(Get(m,"rebate_spread_bps"), text, number).Some? && MarkOf(m,"rebate_basis",margin, text, number,fl).x.daily_net_minor == -RoundDiv(fl(Mul(Money(Get(m,"collateral_value_minor"), text, number).x, fl(Rate(Get(m,"benchmark_rate_bps"), text, number).x - Rate(Get(m,"rebate_spread_bps"), text, number).x))), 3600000.0, fl)
  ensures forall v: J {:trigger Money(v,text,number)} :: Money(v,text,number) == (if (v.JNum? || (v.JS? && |text(v)| > 0 && number(v).Some?)) && (var x := if v.JNum? then v.r else number(v).x; x == x.Floor as real && 0.0 <= x <= 10000000000.0) then Some(if v.JNum? then v.r else number(v).x) else Nil)
  ensures forall v: J {:trigger Rate(v,text,number)} :: Rate(v,text,number) == (if (v.JNum? || (v.JS? && |text(v)| > 0 && number(v).Some?)) && (var x := if v.JNum? then v.r else number(v).x; x == x.Floor as real && 0.0 <= x <= 20000.0) then Some(if v.JNum? then v.r else number(v).x) else Nil)
  ensures o.Done? ==> (Get(p,"diff_tolerance_minor") == JS("") || Get(p,"diff_tolerance_minor").JN? || Get(p,"diff_tolerance_minor").JU? ==> o.d.diff_tolerance_minor == Nil && o.d.decision.reason == Some("diff_tolerance_not_declared"))
  ensures o.Done? ==> (o.d.statement_period.Some? ==> Get(Get(p,"statement_period"),"start_date").JS? && IsDate(Get(Get(p,"statement_period"),"start_date")) && Get(Get(p,"statement_period"),"end_date").JS? && IsDate(Get(Get(p,"statement_period"),"end_date")) && o.d.statement_period.x == Period(Get(Get(p,"statement_period"),"start_date").s, Get(Get(p,"statement_period"),"end_date").s) && !Before(o.d.statement_period.x.end_date, o.d.statement_period.x.start_date))
  ensures o.Done? ==> (o.d.diff_tolerance_minor.Some? && o.d.required_margin_pct.Some? && Get(Get(p,"statement_period"),"start_date").JS? && IsDate(Get(Get(p,"statement_period"),"start_date")) && Get(Get(p,"statement_period"),"end_date").JS? && IsDate(Get(Get(p,"statement_period"),"end_date")) && !Before(Get(Get(p,"statement_period"),"end_date").s, Get(Get(p,"statement_period"),"start_date").s) ==> o.d.statement_period.Some?)
  ensures forall ms: seq<Mark> {:trigger Total(ms,fl)} :: Total(ms,fl) == (if |ms| == 0 then 0.0 else fl(Total(ms[..|ms|-1],fl) + ms[|ms|-1].daily_net_minor))
{
  hide *;
  reveal Accepted; reveal PeriodOf; reveal IsDate;
  MoneyRules(text,number);
  TotalRule(fl);
  var tol := Tolerance(p, text, number);
  var margin := Margin(p,number);
  reveal Tolerance; reveal Margin; reveal Declared; reveal Money; reveal BoundedInt;
  forall m: J, mg: real
  {
    MarkRules(m,mg,text,number,fl);
  }
  if tol.Nil? {
    o := Done(Out(Decision("review_required","did_not_run",Some("diff_tolerance_not_declared")),"INDETERMINATE",Nil,Nil,Nil,0,[],[]));
    return;
  }
  if margin.Nil? {
    o := Done(Out(Decision("review_required","did_not_run",Some("required_margin_pct_not_declared")),"INDETERMINATE",Nil,tol,Nil,0,[],[]));
    return;
  }
  var period := PeriodOf(p);
  var loans := Loans(Rows(p), tol.x, margin.x, text, number, fl);
  if period.Nil? || |loans| == 0 {
    o := Done(Out(Decision("review_required","did_not_run",Some("required_inputs_incomplete")),"INDETERMINATE",period,tol,margin,|loans|,[],[]));
    return;
  }
  Properties(Rows(p), tol.x, margin.x, text, number, fl);
  var findings := Findings(loans);
  FindingFacts(loans);
  var high := |findings| > 0;
  reveal Faulty;
  o := Done(Out(Decision(if high then "review_required" else "auto_pass","ran",Nil), if high then "DIVERGES" else "MATCHES", period, tol, margin, |loans|, loans, findings));
}

method AssertSpec(p: J, text: J -> string, number: J -> Opt<real>, fl: real -> real)
{
  hide *;
  var o := TwinCompute(p, text, number, fl);
  assert o.Done?;
  assert o.Done? ==> (!Declared(Get(p,"diff_tolerance_minor")) || Money(Get(p,"diff_tolerance_minor"), text, number).Nil? ==> o.d.decision.reason == Some("diff_tolerance_not_declared") && o.d.diff_tolerance_minor == Nil && o.d.required_margin_pct == Nil && o.d.statement_period == Nil && o.d.loan_count == 0);
  assert o.Done? ==> (o.d.diff_tolerance_minor == (if Declared(Get(p,"diff_tolerance_minor")) then Money(Get(p,"diff_tolerance_minor"), text, number) else Nil));
  assert o.Done? ==> (Tolerance(p, text, number).Some? && (!Declared(Get(p,"required_margin_pct")) || number(Get(p,"required_margin_pct")).Nil? || (number(Get(p,"required_margin_pct")).x != 102.0 && number(Get(p,"required_margin_pct")).x != 105.0)) ==> o.d.decision.reason == Some("required_margin_pct_not_declared") && o.d.required_margin_pct == Nil && o.d.statement_period == Nil && o.d.loan_count == 0);
  assert o.Done? ==> (Tolerance(p, text, number).Some? && Declared(Get(p,"required_margin_pct")) && number(Get(p,"required_margin_pct")).Some? && (number(Get(p,"required_margin_pct")).x == 102.0 || number(Get(p,"required_margin_pct")).x == 105.0) ==> o.d.required_margin_pct == number(Get(p,"required_margin_pct")));
  assert o.Done? ==> (o.d.statement_period == (if Tolerance(p, text, number).Some? && Margin(p,number).Some? then PeriodOf(p) else Nil));
  assert o.Done? ==> (o.d.loan_count == |Accepted(p,text,number,fl)|);
  assert o.Done? ==> (o.d.decision.execution_state == "ran" <==> Tolerance(p, text, number).Some? && Margin(p,number).Some? && PeriodOf(p).Some? && |Accepted(p,text,number,fl)| > 0);
  assert o.Done? ==> (o.d.decision.execution_state == "ran" || o.d.decision.execution_state == "did_not_run");
  assert o.Done? ==> (o.d.decision.execution_state == "ran" ==> o.d.decision.reason == Nil && o.d.loans == Accepted(p,text,number,fl));
  assert o.Done? ==> (Tolerance(p, text, number).Some? && Margin(p,number).Some? && !(o.d.decision.execution_state == "ran") ==> o.d.decision.reason == Some("required_inputs_incomplete"));
  assert o.Done? ==> (!(o.d.decision.execution_state == "ran") ==> o.d.verdict == "INDETERMINATE" && o.d.decision.gate_policy == "review_required" && o.d.loans == [] && o.d.findings == []);
  assert o.Done? ==> (|o.d.loans| <= 40);
  assert o.Done? ==> (forall i, k :: 0 <= i < k < |o.d.loans| ==> o.d.loans[i].loan_id != o.d.loans[k].loan_id);
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> |o.d.loans[i].loan_id| > 0 && (o.d.loans[i].basis == "rebate_basis" || o.d.loans[i].basis == "fee_basis"));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> o.d.loans[i].day_count == |o.d.loans[i].daily_marks| && 1 <= |o.d.loans[i].daily_marks| <= 120);
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> o.d.required_margin_pct.Some? && forall j :: 0 <= j < |o.d.loans[i].daily_marks| ==> o.d.loans[i].daily_marks[j].required_collateral_minor == fl(fl(fl(Mul(o.d.loans[i].daily_marks[j].loaned_market_value_minor, o.d.required_margin_pct.x)) + 99.0) / 100.0).Floor as real);
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> forall j :: 0 <= j < |o.d.loans[i].daily_marks| ==> (o.d.loans[i].daily_marks[j].mark_ok <==> o.d.loans[i].daily_marks[j].collateral_value_minor >= o.d.loans[i].daily_marks[j].required_collateral_minor));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> o.d.loans[i].computed_total_minor == Total(o.d.loans[i].daily_marks,fl));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> o.d.loans[i].diff_minor == fl(o.d.loans[i].computed_total_minor - o.d.loans[i].statement_amount_minor));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> o.d.diff_tolerance_minor.Some? && (o.d.loans[i].matches <==> Abs(o.d.loans[i].diff_minor) <= o.d.diff_tolerance_minor.x));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> o.d.loans[i].collateral_breach_count == Breaches(o.d.loans[i].daily_marks) && (o.d.loans[i].collateral_breach_count == 0 <==> forall j :: 0 <= j < |o.d.loans[i].daily_marks| ==> o.d.loans[i].daily_marks[j].mark_ok));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> (o.d.loans[i].collateral_breach_count == 0 ==> o.d.loans[i].worst_breach_date == Nil && o.d.loans[i].worst_shortfall_minor == 0.0));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.loans| ==> o.d.loans[i].collateral_breach_count > 0 ==> exists k :: 0 <= k < |o.d.loans[i].daily_marks| && !o.d.loans[i].daily_marks[k].mark_ok && o.d.loans[i].worst_breach_date == Some(o.d.loans[i].daily_marks[k].date) && o.d.loans[i].worst_shortfall_minor == fl(o.d.loans[i].daily_marks[k].required_collateral_minor - o.d.loans[i].daily_marks[k].collateral_value_minor) && (forall j :: 0 <= j < |o.d.loans[i].daily_marks| && !o.d.loans[i].daily_marks[j].mark_ok ==> Short(o.d.loans[i].daily_marks[j],fl) <= o.d.loans[i].worst_shortfall_minor) && (forall j :: 0 <= j < k && !o.d.loans[i].daily_marks[j].mark_ok ==> Short(o.d.loans[i].daily_marks[j],fl) < o.d.loans[i].worst_shortfall_minor));
  assert o.Done? ==> (o.d.decision.execution_state == "ran" ==> o.d.findings == Findings(o.d.loans));
  assert o.Done? ==> (o.d.decision.execution_state == "ran" ==> (o.d.verdict == "DIVERGES" <==> exists i :: 0 <= i < |o.d.loans| && (!o.d.loans[i].matches || o.d.loans[i].collateral_breach_count > 0)));
  assert o.Done? ==> (o.d.decision.execution_state == "ran" ==> (o.d.verdict == "MATCHES" <==> forall i :: 0 <= i < |o.d.loans| ==> o.d.loans[i].matches && o.d.loans[i].collateral_breach_count == 0));
  assert o.Done? ==> (o.d.decision.execution_state == "ran" ==> o.d.decision.gate_policy == (if o.d.verdict == "DIVERGES" then "review_required" else "auto_pass"));
  assert forall m: J, margin: real {:trigger MarkOf(m,"fee_basis",margin, text, number,fl)} :: MarkOf(m,"fee_basis",margin, text, number,fl).Some? ==> Rate(Get(m,"fee_rate_bps"), text, number).Some? && Money(Get(m,"loaned_market_value_minor"), text, number).Some? && MarkOf(m,"fee_basis",margin, text, number,fl).x.daily_net_minor == RoundDiv(fl(Mul(Money(Get(m,"loaned_market_value_minor"), text, number).x, Rate(Get(m,"fee_rate_bps"), text, number).x)), 3600000.0, fl);
  assert forall m: J, margin: real {:trigger MarkOf(m,"rebate_basis",margin, text, number,fl)} :: MarkOf(m,"rebate_basis",margin, text, number,fl).Some? ==> Money(Get(m,"collateral_value_minor"), text, number).Some? && Rate(Get(m,"benchmark_rate_bps"), text, number).Some? && Rate(Get(m,"rebate_spread_bps"), text, number).Some? && MarkOf(m,"rebate_basis",margin, text, number,fl).x.daily_net_minor == -RoundDiv(fl(Mul(Money(Get(m,"collateral_value_minor"), text, number).x, fl(Rate(Get(m,"benchmark_rate_bps"), text, number).x - Rate(Get(m,"rebate_spread_bps"), text, number).x))), 3600000.0, fl);
  assert forall v: J {:trigger Money(v,text,number)} :: Money(v,text,number) == (if (v.JNum? || (v.JS? && |text(v)| > 0 && number(v).Some?)) && (var x := if v.JNum? then v.r else number(v).x; x == x.Floor as real && 0.0 <= x <= 10000000000.0) then Some(if v.JNum? then v.r else number(v).x) else Nil);
  assert forall v: J {:trigger Rate(v,text,number)} :: Rate(v,text,number) == (if (v.JNum? || (v.JS? && |text(v)| > 0 && number(v).Some?)) && (var x := if v.JNum? then v.r else number(v).x; x == x.Floor as real && 0.0 <= x <= 20000.0) then Some(if v.JNum? then v.r else number(v).x) else Nil);
  assert o.Done? ==> (Get(p,"diff_tolerance_minor") == JS("") || Get(p,"diff_tolerance_minor").JN? || Get(p,"diff_tolerance_minor").JU? ==> o.d.diff_tolerance_minor == Nil && o.d.decision.reason == Some("diff_tolerance_not_declared"));
  assert o.Done? ==> (o.d.statement_period.Some? ==> Get(Get(p,"statement_period"),"start_date").JS? && IsDate(Get(Get(p,"statement_period"),"start_date")) && Get(Get(p,"statement_period"),"end_date").JS? && IsDate(Get(Get(p,"statement_period"),"end_date")) && o.d.statement_period.x == Period(Get(Get(p,"statement_period"),"start_date").s, Get(Get(p,"statement_period"),"end_date").s) && !Before(o.d.statement_period.x.end_date, o.d.statement_period.x.start_date));
  assert o.Done? ==> (o.d.diff_tolerance_minor.Some? && o.d.required_margin_pct.Some? && Get(Get(p,"statement_period"),"start_date").JS? && IsDate(Get(Get(p,"statement_period"),"start_date")) && Get(Get(p,"statement_period"),"end_date").JS? && IsDate(Get(Get(p,"statement_period"),"end_date")) && !Before(Get(Get(p,"statement_period"),"end_date").s, Get(Get(p,"statement_period"),"start_date").s) ==> o.d.statement_period.Some?);
  assert forall ms: seq<Mark> {:trigger Total(ms,fl)} :: Total(ms,fl) == (if |ms| == 0 then 0.0 else fl(Total(ms[..|ms|-1],fl) + ms[|ms|-1].daily_net_minor));
}
