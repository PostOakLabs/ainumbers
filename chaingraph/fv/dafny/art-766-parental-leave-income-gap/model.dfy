datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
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
function V(p: J, k: string): real { if Get(p,k).JNum? then Get(p,k).r else 0.0 }
function Program(p: J): string { if Get(p,"state_program").JS? then Get(p,"state_program").s else "" }
predicate ValidNum(p: J, k: string, lo: real, hi: real) { Get(p,k).JNum? && lo <= V(p,k) <= hi }
predicate IsProgram(s: string) { s in ["none","ca","ny","nj","wa","co","or","custom"] }
function Min(a: real,b: real): real { if a < b then a else b }
function Pos(a: real): real { if a < 0.0 then 0.0 else a }
function Divide(a: real,b: real,fl: real -> real): real { if b == 0.0 then 0.0 else fl(Div(a,b)) }
function Above(x: real, th: real, low: real, fl: real -> real): real {
  if x <= th then fl(Mul(x,low)) else fl(fl(Mul(th,low)) + fl(fl(x-th)*0.5))
}
function BeforeCap(s: string, g: real, salary: real, rate: real, fl: real -> real): real {
  if s == "custom" then fl(Mul(g,rate)) else
  if s == "ca" then (var q := fl(salary/4.0); if q <= fl(16279.90) then fl(Mul(g,fl(0.9))) else if q <= fl(20931.30) then 1127.0 else fl(Mul(g,fl(0.7)))) else
  if s == "ny" then fl(Mul(g,fl(0.67))) else
  if s == "nj" then fl(Mul(g,fl(0.85))) else
  if s == "wa" then Above(g,915.0,fl(0.9),fl) else
  if s == "co" then Above(g,fl(fl(1534.94)/2.0),fl(0.9),fl) else
  if s == "or" then Above(g,fl(Mul(fl(1363.80),fl(0.65))),1.0,fl) else 0.0
}
function Limit(s: string, fl: real -> real): real {
  if s == "ca" then 1765.0 else if s == "ny" then fl(1228.53) else if s == "nj" then 1119.0 else
  if s == "wa" then 1647.0 else if s == "co" then fl(1381.45) else if s == "or" then fl(1636.56) else 99999.0
}
function Weeks(p: J): nat { if V(p,"total_leave_weeks") > 0.0 then V(p,"total_leave_weeks").Floor else 0 }
function Refusal(p: J): string {
  if !p.JO? && !p.JA? then "INPUT" else
  if !ValidNum(p,"base_salary",10000.0,500000.0) then "BASE_SALARY" else
  if !ValidNum(p,"tax_rate_pct",0.0,50.0) then "TAX_RATE_PCT" else
  if !ValidNum(p,"monthly_expenses",500.0,30000.0) then "MONTHLY_EXPENSES" else
  if !ValidNum(p,"partner_income",0.0,20000.0) then "PARTNER_INCOME" else
  if !ValidNum(p,"savings",0.0,500000.0) then "SAVINGS" else
  if !ValidNum(p,"employer_paid_weeks",0.0,26.0) then "EMPLOYER_PAID_WEEKS" else
  if !ValidNum(p,"employer_partial_weeks",0.0,26.0) then "EMPLOYER_PARTIAL_WEEKS" else
  if !ValidNum(p,"employer_partial_pct",0.0,100.0) then "EMPLOYER_PARTIAL_PCT" else
  if !IsProgram(Program(p)) then "STATE_PROGRAM" else
  if !ValidNum(p,"state_pfl_weeks",0.0,16.0) then "STATE_PFL_WEEKS" else
  if !ValidNum(p,"custom_pfl_rate_pct",0.0,100.0) then "CUSTOM_PFL_RATE_PCT" else
  if !ValidNum(p,"total_leave_weeks",1.0,52.0) || V(p,"total_leave_weeks") != V(p,"total_leave_weeks").Floor as real then "TOTAL_LEAVE_WEEKS" else
  if !ValidNum(p,"baby_expense",0.0,5000.0) then "BABY_EXPENSE" else
  ""
}
datatype Row = Row(week: nat, phase: string, emp_pay: real, state_pfl: real, partner: real, total_in: real, expenses: real, net: real, windfall_capped: bool)
function Pay(w: nat, p: J, n: real, fl: real -> real): (string, real) {
  if w as real <= V(p,"employer_paid_weeks") then ("Employer Paid",n) else
  if w as real <= fl(V(p,"employer_paid_weeks") + V(p,"employer_partial_weeks")) then ("Employer Partial",fl(Mul(n,fl(V(p,"employer_partial_pct")/100.0)))) else ("Unpaid / FMLA",0.0)
}
function RowAt(w: nat, p: J, n: real, e: real, partner: real, benefit: real, fl: real -> real): Row {
  var pay := Pay(w,p,n,fl);
  var pfl := if w as real <= V(p,"state_pfl_weeks") then benefit else 0.0;
  var before := fl(pay.1 + pfl);
  var ceiling := fl(Mul(n,fl(1.05)));
  var inc := fl(Min(before,ceiling) + partner);
  Row(w,pay.0,pay.1,pfl,partner,inc,e,fl(inc-e),before > ceiling)
}
function Schedule(k: nat, p: J, n: real, e: real, partner: real, benefit: real, fl: real -> real): seq<Row>
  ensures |Schedule(k,p,n,e,partner,benefit,fl)| == k
  decreases k
{
  if k == 0 then [] else Schedule(k-1,p,n,e,partner,benefit,fl) + [RowAt(k,p,n,e,partner,benefit,fl)]
}
function Sum(r: seq<Row>, fl: real -> real): real
  decreases |r|
{
  if |r| == 0 then 0.0 else fl(Sum(r[..|r|-1],fl)+r[|r|-1].total_in)
}
function Deficits(r: seq<Row>, fl: real -> real): real
  decreases |r|
{
  if |r| == 0 then 0.0 else (
    var a := Deficits(r[..|r|-1],fl); var x := r[|r|-1].net;
    if x < 0.0 then fl(a + Abs(x)) else a)
}
function Status(covered: bool, savings: real, target: real, fl: real -> real): string {
  if covered then "positive" else if savings > fl(target*0.5) then "warn" else "danger"
}
function Ceil(x: real): int { -((-x).Floor) }
function BoolN(x: bool): nat { if x then 1 else 0 }
datatype Out = Out(total_gap: real, avg_leave_monthly: real, shortfall_monthly: real, savings_needed: real, recovery_months: int, recovery_finite: bool, is_fully_covered: bool, verdict: string, weekly_gross: real, weekly_net: real, weekly_expenses: real, weekly_partner: real, state_pfl_rate: real, state_pfl_weekly: real, state_cap: real, state_cap_binds: bool, return_monthly_net: real, surplus_per_month: real, rows: seq<Row>, warn_count: nat)
datatype Result = Bad(field: string) | Done(d: Out)
method TwinCompute(p: J, fl: real -> real) returns (o: Result)
  ensures o.Bad? <==> Refusal(p) != ""
  ensures o.Bad? ==> o.field == Refusal(p)
  ensures o.Done? ==> o.d.total_gap == Deficits(o.d.rows,fl)
  ensures o.Done? ==> o.d.avg_leave_monthly == fl(Mul(Divide(Sum(o.d.rows,fl),V(p,"total_leave_weeks"),fl),fl(4.333)))
  ensures o.Done? ==> o.d.shortfall_monthly == Pos(fl(fl(V(p,"monthly_expenses") + V(p,"baby_expense")) - o.d.avg_leave_monthly))
  ensures o.Done? ==> o.d.savings_needed == o.d.total_gap
  ensures o.Done? ==> o.d.recovery_months == (if o.d.recovery_finite then Ceil(Divide(o.d.savings_needed,o.d.surplus_per_month,fl)) else 999)
  ensures o.Done? ==> o.d.recovery_finite == (o.d.surplus_per_month > 0.0)
  ensures o.Done? ==> o.d.is_fully_covered == (V(p,"savings") >= o.d.savings_needed)
  ensures o.Done? ==> o.d.verdict == (if o.d.is_fully_covered then "positive" else if V(p,"savings") > fl(o.d.savings_needed*0.5) then "warn" else "danger")
  ensures o.Done? ==> o.d.weekly_gross == fl(V(p,"base_salary")/52.0)
  ensures o.Done? ==> o.d.weekly_net == fl(Mul(o.d.weekly_gross,fl(1.0-fl(V(p,"tax_rate_pct")/100.0))))
  ensures o.Done? ==> o.d.weekly_expenses == Divide(fl(V(p,"monthly_expenses")+V(p,"baby_expense")),fl(4.333),fl)
  ensures o.Done? ==> o.d.weekly_partner == Divide(V(p,"partner_income"),fl(4.333),fl)
  ensures o.Done? ==> o.d.state_pfl_rate == (if Program(p) == "custom" then fl(V(p,"custom_pfl_rate_pct")/100.0) else Divide(BeforeCap(Program(p),o.d.weekly_gross,V(p,"base_salary"),fl(V(p,"custom_pfl_rate_pct")/100.0),fl),o.d.weekly_gross,fl))
  ensures o.Done? ==> o.d.state_pfl_weekly == fl(Mul(Min(BeforeCap(Program(p),o.d.weekly_gross,V(p,"base_salary"),fl(V(p,"custom_pfl_rate_pct")/100.0),fl),o.d.state_cap),fl(1.0-fl(fl(V(p,"tax_rate_pct")/100.0)*0.5))))
  ensures o.Done? ==> o.d.state_cap == Limit(Program(p),fl)
  ensures o.Done? ==> o.d.state_cap_binds == (BeforeCap(Program(p),o.d.weekly_gross,V(p,"base_salary"),fl(V(p,"custom_pfl_rate_pct")/100.0),fl) >= o.d.state_cap)
  ensures o.Done? ==> o.d.return_monthly_net == fl(Mul(fl(V(p,"base_salary")/12.0),fl(1.0-fl(V(p,"tax_rate_pct")/100.0))))
  ensures o.Done? ==> o.d.surplus_per_month == Pos(fl(fl(fl(o.d.return_monthly_net + V(p,"partner_income")) - V(p,"monthly_expenses")) - V(p,"baby_expense")))
  ensures o.Done? ==> o.d.rows == Schedule(Weeks(p),p,o.d.weekly_net,o.d.weekly_expenses,o.d.weekly_partner,o.d.state_pfl_weekly,fl)
  ensures o.Done? ==> o.d.warn_count == (if o.d.state_cap_binds then 1 else 0) + (if !o.d.recovery_finite then 1 else 0)
{
  var why := Refusal(p);
  if why != "" { return Bad(why); }
  var rate := fl(V(p,"tax_rate_pct")/100.0);
  var custom := fl(V(p,"custom_pfl_rate_pct")/100.0);
  var base := V(p,"base_salary");
  var ep := V(p,"monthly_expenses");
  var baby := V(p,"baby_expense");
  var part := V(p,"partner_income");
  var gf := fl(base/52.0);
  var net := fl(Mul(gf,fl(1.0-rate)));
  var wf := Divide(fl(ep+baby),fl(4.333),fl);
  var wp := Divide(part,fl(4.333),fl);
  var program := Program(p);
  var grossBenefit := BeforeCap(program,gf,base,custom,fl);
  var c := Limit(program,fl);
  var binds := grossBenefit >= c;
  var eff := if program == "custom" then custom else Divide(grossBenefit,gf,fl);
  var benefit := fl(Mul(Min(grossBenefit,c),fl(1.0-fl(rate*0.5))));
  var rows := Schedule(Weeks(p),p,net,wf,wp,benefit,fl);
  var gap := Deficits(rows,fl);
  var avg := fl(Mul(Divide(Sum(rows,fl),V(p,"total_leave_weeks"),fl),fl(4.333)));
  var short := Pos(fl(fl(ep+baby)-avg));
  var covered := V(p,"savings") >= gap;
  var monthly := fl(Mul(fl(base/12.0),fl(1.0-rate)));
  var surplus := Pos(fl(fl(fl(monthly+part)-ep)-baby));
  var finite := surplus > 0.0;
  var rec := if finite then Ceil(Divide(gap,surplus,fl)) else 999;
  o := Done(Out(gap,avg,short,gap,rec,finite,covered,Status(covered,V(p,"savings"),gap,fl),gf,net,wf,wp,eff,benefit,c,binds,monthly,surplus,rows,BoolN(binds)+BoolN(!finite)));
}
lemma ExamplePrograms()
  ensures BeforeCap("ca",100.0,65119.60,0.0,x=>x) == 90.0 && BeforeCap("ca",100.0,65119.64,0.0,x=>x) == 1127.0
  ensures BeforeCap("ca",100.0,83725.20,0.0,x=>x) == 1127.0 && BeforeCap("ca",100.0,83725.24,0.0,x=>x) == 70.0
  ensures BeforeCap("wa",1200.0,62400.0,0.0,x=>x) == 966.0
  ensures BeforeCap("ny",100.0,5200.0,0.0,x=>x) == 67.0 && BeforeCap("nj",100.0,5200.0,0.0,x=>x) == 85.0
  ensures Limit("none",x=>x) == 99999.0 && Limit("ca",x=>x) == 1765.0 && Limit("co",x=>x) == 1381.45
{
  reveal Mul();
}
lemma ExampleVerdict()
  ensures Status(false,50.0,100.0,x=>x) == "danger" && Status(false,50.01,100.0,x=>x) == "warn" && Status(true,100.0,100.0,x=>x) == "positive"
  ensures Ceil(1.1) == 2 && Ceil(1.0) == 1 && Pos(-1.0) == 0.0 && Pos(1.0) == 1.0
{
}

method AssertSpec(p: J, fl: real -> real)
{
  hide *;
  var o := TwinCompute(p, fl);
  assert o.Bad? <==> Refusal(p) != "";
  assert o.Bad? ==> o.field == Refusal(p);
  assert o.Done? ==> o.d.total_gap == Deficits(o.d.rows,fl);
  assert o.Done? ==> o.d.avg_leave_monthly == fl(Mul(Divide(Sum(o.d.rows,fl),V(p,"total_leave_weeks"),fl),fl(4.333)));
  assert o.Done? ==> o.d.shortfall_monthly == Pos(fl(fl(V(p,"monthly_expenses") + V(p,"baby_expense")) - o.d.avg_leave_monthly));
  assert o.Done? ==> o.d.savings_needed == o.d.total_gap;
  assert o.Done? ==> o.d.recovery_months == (if o.d.recovery_finite then Ceil(Divide(o.d.savings_needed,o.d.surplus_per_month,fl)) else 999);
  assert o.Done? ==> o.d.recovery_finite == (o.d.surplus_per_month > 0.0);
  assert o.Done? ==> o.d.is_fully_covered == (V(p,"savings") >= o.d.savings_needed);
  assert o.Done? ==> o.d.verdict == (if o.d.is_fully_covered then "positive" else if V(p,"savings") > fl(o.d.savings_needed*0.5) then "warn" else "danger");
  assert o.Done? ==> o.d.weekly_gross == fl(V(p,"base_salary")/52.0);
  assert o.Done? ==> o.d.weekly_net == fl(Mul(o.d.weekly_gross,fl(1.0-fl(V(p,"tax_rate_pct")/100.0))));
  assert o.Done? ==> o.d.weekly_expenses == Divide(fl(V(p,"monthly_expenses")+V(p,"baby_expense")),fl(4.333),fl);
  assert o.Done? ==> o.d.weekly_partner == Divide(V(p,"partner_income"),fl(4.333),fl);
  assert o.Done? ==> o.d.state_pfl_rate == (if Program(p) == "custom" then fl(V(p,"custom_pfl_rate_pct")/100.0) else Divide(BeforeCap(Program(p),o.d.weekly_gross,V(p,"base_salary"),fl(V(p,"custom_pfl_rate_pct")/100.0),fl),o.d.weekly_gross,fl));
  assert o.Done? ==> o.d.state_pfl_weekly == fl(Mul(Min(BeforeCap(Program(p),o.d.weekly_gross,V(p,"base_salary"),fl(V(p,"custom_pfl_rate_pct")/100.0),fl),o.d.state_cap),fl(1.0-fl(fl(V(p,"tax_rate_pct")/100.0)*0.5))));
  assert o.Done? ==> o.d.state_cap == Limit(Program(p),fl);
  assert o.Done? ==> o.d.state_cap_binds == (BeforeCap(Program(p),o.d.weekly_gross,V(p,"base_salary"),fl(V(p,"custom_pfl_rate_pct")/100.0),fl) >= o.d.state_cap);
  assert o.Done? ==> o.d.return_monthly_net == fl(Mul(fl(V(p,"base_salary")/12.0),fl(1.0-fl(V(p,"tax_rate_pct")/100.0))));
  assert o.Done? ==> o.d.surplus_per_month == Pos(fl(fl(fl(o.d.return_monthly_net + V(p,"partner_income")) - V(p,"monthly_expenses")) - V(p,"baby_expense")));
  assert o.Done? ==> o.d.rows == Schedule(Weeks(p),p,o.d.weekly_net,o.d.weekly_expenses,o.d.weekly_partner,o.d.state_pfl_weekly,fl);
  assert o.Done? ==> o.d.warn_count == (if o.d.state_cap_binds then 1 else 0) + (if !o.d.recovery_finite then 1 else 0);
}
