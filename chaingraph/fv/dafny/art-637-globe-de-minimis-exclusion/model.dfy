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
function Str(x: J): J { if x.JS? then x else JN }
function Value(raw: J): Opt<real> { if raw.JNum? then Some(raw.r) else if Get(raw,"value").JNum? then Some(Get(raw,"value").r) else Nil }
function Floored(v: J): Opt<real> { if v.JNum? then Some(v.r.Floor as real) else Nil }
function FlooredOpt(v: Opt<real>): Opt<real> { if v.Some? then Some(v.x.Floor as real) else Nil }
datatype Prov = Prov(effective_from: J, effective_to: J, source: J, source_digest: J)
function Provenance(raw: J): Opt<Prov> {
  if !raw.JNum? && Get(raw,"value").JNum? then Some(Prov(Str(Get(raw,"effective_from")), Str(Get(raw,"effective_to")), Str(Get(raw,"source")), Str(Get(raw,"source_digest")))) else Nil
}
datatype Thresholds = Thresholds(revenue_threshold_eur: Opt<real>, revenue_threshold_provenance: Opt<Prov>, income_threshold_eur: Opt<real>, income_threshold_provenance: Opt<Prov>)
datatype Row = Row(fiscal_year: Opt<real>, status: string, globe_revenue_eur: Opt<real>, globe_income_or_loss_eur: Opt<real>, is_loss_year: Opt<bool>)
function Years(p: J): seq<J> { var y := Get(p,"years"); if y.JA? then y.a else [] }
function Amount(y: J, k: string): Opt<real> { var v := Get(y,k); if v.JNum? then Some(v.r) else Nil }
predicate Big(y: J, k: string) { Get(y,k).JNum? && Abs(Get(y,k).r) > 1000000000000000000000000000000000000000000000000000000000000.0 }
predicate TooBig(p: J) { exists i :: 0 <= i < |Years(p)| && (Big(Years(p)[i],"globe_revenue_eur") || Big(Years(p)[i],"globe_income_or_loss_eur")) }
function Classify(y: J, cur: Opt<real>): Row {
  var fy := Floored(Get(y,"fiscal_year"));
  var rev := Amount(y,"globe_revenue_eur");
  var inc := Amount(y,"globe_income_or_loss_eur");
  if Get(y,"no_constituent_entities") == JB(true) then
    (if fy.Some? && cur.Some? && fy.x == cur.x then Row(fy,"invalid_current_year_exclusion",Nil,Nil,Nil)
     else Row(fy,"excluded_no_constituent_entities",Nil,Nil,Nil))
  else if rev.Nil? || inc.Nil? then Row(fy,"missing_data",rev,inc,Nil)
  else Row(fy,"included",rev,inc,Some(inc.x < 0.0))
}
function Count(rows: seq<Row>, s: string): nat
  decreases |rows|
{
  if |rows| == 0 then 0 else Count(rows[..|rows|-1],s) + (if rows[|rows|-1].status == s then 1 else 0)
}
function SumRev(rows: seq<Row>, fl: real -> real): real
  decreases |rows|
{
  if |rows| == 0 then 0.0 else
    var a := SumRev(rows[..|rows|-1],fl); var r := rows[|rows|-1];
    if r.status == "included" && r.globe_revenue_eur.Some? then fl(a + r.globe_revenue_eur.x) else a
}
function SumInc(rows: seq<Row>, fl: real -> real): real
  decreases |rows|
{
  if |rows| == 0 then 0.0 else
    var a := SumInc(rows[..|rows|-1],fl); var r := rows[|rows|-1];
    if r.status == "included" && r.globe_income_or_loss_eur.Some? then fl(a + r.globe_income_or_loss_eur.x) else a
}
predicate HasStatus(rows: seq<Row>, s: string) { exists i :: 0 <= i < |rows| && rows[i].status == s }
predicate Yearless(rows: seq<Row>) { exists i :: 0 <= i < |rows| && rows[i].fiscal_year.Nil? }
predicate Outsider(rows: seq<Row>, cur: Opt<real>, win: Opt<real>, fl: real -> real) {
  cur.Some? && win.Some? && exists i :: 0 <= i < |rows| && rows[i].fiscal_year.Some? && (rows[i].fiscal_year.x < fl(fl(cur.x - win.x) + 1.0) || rows[i].fiscal_year.x > cur.x)
}
predicate Repeated(rows: seq<Row>) { exists i, j :: 0 <= i < j < |rows| && rows[i].fiscal_year.Some? && rows[i].fiscal_year == rows[j].fiscal_year }
predicate Seen(rows: seq<Row>, cur: Opt<real>) { exists i :: 0 <= i < |rows| && rows[i].fiscal_year == cur }
datatype Out = Out(jurisdiction: J, fiscal_year: Opt<real>, parameter_set_version: J, averaging_window_years: Opt<real>, max_years_enforced: int,
  thresholds_applied: Thresholds, years_evaluated: seq<Row>, years_included: nat, years_excluded_no_constituent_entities: nat, partial_window_used: bool,
  average_globe_revenue_eur: Opt<real>, average_globe_income_eur: Opt<real>, average_globe_income_is_loss: Opt<bool>, revenue_test_met: Opt<bool>,
  income_test_met: Opt<bool>, de_minimis_available: bool, election_made: Opt<bool>, deemed_zero_topup: bool, manual_review_required: bool)
datatype Result = Outside | Done(d: Out)

method ReadRows(all: seq<J>, n: nat, cur: Opt<real>) returns (rows: seq<Row>)
  requires n <= |all|
  ensures |rows| == n
  ensures forall i :: 0 <= i < |rows| && i < |all| ==> rows[i].fiscal_year == (if Get(all[i],"fiscal_year").JNum? then Some(Get(all[i],"fiscal_year").r.Floor as real) else Nil)
  ensures forall i :: 0 <= i < |rows| && i < |all| ==> (rows[i].status == "invalid_current_year_exclusion" <==> Get(all[i],"no_constituent_entities") == JB(true) && ((if Get(all[i],"fiscal_year").JNum? then Some(Get(all[i],"fiscal_year").r.Floor as real) else Nil).Some? && cur.Some? && (if Get(all[i],"fiscal_year").JNum? then Some(Get(all[i],"fiscal_year").r.Floor as real) else Nil) == cur))
  ensures forall i :: 0 <= i < |rows| && i < |all| ==> (rows[i].status == "excluded_no_constituent_entities" <==> Get(all[i],"no_constituent_entities") == JB(true) && !((if Get(all[i],"fiscal_year").JNum? then Some(Get(all[i],"fiscal_year").r.Floor as real) else Nil).Some? && cur.Some? && (if Get(all[i],"fiscal_year").JNum? then Some(Get(all[i],"fiscal_year").r.Floor as real) else Nil) == cur))
  ensures forall i :: 0 <= i < |rows| && i < |all| ==> (rows[i].status == "missing_data" <==> !(Get(all[i],"no_constituent_entities") == JB(true)) && !(Get(all[i],"globe_revenue_eur").JNum? && Get(all[i],"globe_income_or_loss_eur").JNum?))
  ensures forall i :: 0 <= i < |rows| && i < |all| ==> (rows[i].status == "included" <==> !(Get(all[i],"no_constituent_entities") == JB(true)) && Get(all[i],"globe_revenue_eur").JNum? && Get(all[i],"globe_income_or_loss_eur").JNum?)
  ensures forall i :: 0 <= i < |rows| && i < |all| ==> rows[i].globe_revenue_eur == (if !(Get(all[i],"no_constituent_entities") == JB(true)) && Get(all[i],"globe_revenue_eur").JNum? then Some(Get(all[i],"globe_revenue_eur").r) else Nil)
  ensures forall i :: 0 <= i < |rows| && i < |all| ==> rows[i].globe_income_or_loss_eur == (if !(Get(all[i],"no_constituent_entities") == JB(true)) && Get(all[i],"globe_income_or_loss_eur").JNum? then Some(Get(all[i],"globe_income_or_loss_eur").r) else Nil)
  ensures forall i :: 0 <= i < |rows| && i < |all| ==> rows[i].is_loss_year == (if !(Get(all[i],"no_constituent_entities") == JB(true)) && Get(all[i],"globe_revenue_eur").JNum? && Get(all[i],"globe_income_or_loss_eur").JNum? then Some(Get(all[i],"globe_income_or_loss_eur").r < 0.0) else Nil)
{
  rows := seq(n, i requires 0 <= i < n => Classify(all[i],cur));
}
method Review(p: J, rv: Opt<real>, iv: Opt<real>, win: Opt<real>, maxYears: int, cur: Opt<real>, rows: seq<Row>, included: nat, excluded: nat, election: Opt<bool>, fl: real -> real) returns (manual: bool)
  ensures manual <==> rv.Nil? || iv.Nil? || win.Nil? || !Get(Get(p,"de_minimis_parameters"),"parameter_set_version").JS? || !Get(p,"max_years").JNum? || (Get(p,"max_years").JNum? && (Get(p,"max_years").r.Floor < 1 || Get(p,"max_years").r.Floor > 10)) || (win.Some? && win.x > (maxYears as real)) || !Get(p,"years").JA? || |Years(p)| > maxYears || cur.Nil? || (exists i :: 0 <= i < |rows| && rows[i].status == "invalid_current_year_exclusion") || (exists i :: 0 <= i < |rows| && rows[i].status == "missing_data") || (exists i :: 0 <= i < |rows| && rows[i].fiscal_year.Nil?) || (cur.Some? && win.Some? && (exists i :: 0 <= i < |rows| && rows[i].fiscal_year.Some? && (rows[i].fiscal_year.x < fl(fl(cur.x - win.x) + 1.0) || rows[i].fiscal_year.x > cur.x))) || (exists i, j :: 0 <= i < j < |rows| && rows[i].fiscal_year.Some? && rows[i].fiscal_year == rows[j].fiscal_year) || (win.Some? && ((included + excluded) as real) > win.x) || (cur.Some? && !(exists i :: 0 <= i < |rows| && rows[i].fiscal_year == cur)) || (win.Some? && ((included + excluded) as real) < win.x) || (Get(p,"years_jurisdiction_in_scope").JNum? && Get(p,"years_jurisdiction_in_scope").r.Floor != included) || included == 0 || election.Nil? || Get(p,"stateless_and_investment_entities_excluded") != JB(true)
{
  hide *;
  reveal Years; reveal HasStatus; reveal Yearless; reveal Outsider; reveal Repeated; reveal Seen;
  var declared := Get(p,"max_years");
  var all := Years(p);
  var missingParam := rv.Nil? || iv.Nil? || win.Nil? || !Get(Get(p,"de_minimis_parameters"),"parameter_set_version").JS?;
  var badMax := !declared.JNum? || declared.r.Floor < 1 || declared.r.Floor > 10;
  var badWindow := win.Some? && win.x > (maxYears as real);
  var badArray := !Get(p,"years").JA? || |all| > maxYears;
  var badRows := cur.Nil? || HasStatus(rows,"invalid_current_year_exclusion") || HasStatus(rows,"missing_data") || Yearless(rows) || Outsider(rows,cur,win,fl) || Repeated(rows);
  var badCount := (win.Some? && ((included + excluded) as real) > win.x) || (cur.Some? && !Seen(rows,cur)) || (win.Some? && ((included + excluded) as real) < win.x);
  var scope := Get(p,"years_jurisdiction_in_scope");
  var badScope := scope.JNum? && scope.r.Floor != included;
  manual := missingParam || badMax || badWindow || badArray || badRows || badCount || badScope || included == 0 || election.Nil? || Get(p,"stateless_and_investment_entities_excluded") != JB(true);
}
method Tests(rows: seq<Row>, included: nat, rv: Opt<real>, iv: Opt<real>, fl: real -> real) returns (avgRev: Opt<real>, avgInc: Opt<real>, revMet: Opt<bool>, isLoss: Opt<bool>, incMet: Opt<bool>)
  ensures avgRev == (if included > 0 then Some(fl(Div(SumRev(rows,fl), included as real))) else Nil)
  ensures avgInc == (if included > 0 then Some(fl(Div(SumInc(rows,fl), included as real))) else Nil)
  ensures revMet == (if avgRev.Some? && rv.Some? then Some(avgRev.x < rv.x) else Nil)
  ensures isLoss == (if avgInc.Some? && iv.Some? then Some(avgInc.x < 0.0) else Nil)
  ensures incMet == (if avgInc.Some? && iv.Some? then Some(avgInc.x < 0.0 || avgInc.x < iv.x) else Nil)
{
  avgRev := if included > 0 then Some(fl(Div(SumRev(rows,fl), included as real))) else Nil;
  avgInc := if included > 0 then Some(fl(Div(SumInc(rows,fl), included as real))) else Nil;
  revMet := if avgRev.Some? && rv.Some? then Some(avgRev.x < rv.x) else Nil;
  isLoss := if avgInc.Some? && iv.Some? then Some(avgInc.x < 0.0) else Nil;
  incMet := if avgInc.Some? && iv.Some? then Some(avgInc.x < 0.0 || avgInc.x < iv.x) else Nil;
}
method TwinCompute(p: J, fl: real -> real) returns (o: Result)
  ensures o.Outside? <==> TooBig(p)
  ensures o.Done? ==> (o.d.jurisdiction == Str(Get(p,"jurisdiction")))
  ensures o.Done? ==> (o.d.fiscal_year == (if Get(p,"fiscal_year").JNum? then Some(Get(p,"fiscal_year").r.Floor as real) else Nil))
  ensures o.Done? ==> (o.d.parameter_set_version == Str(Get(Get(p,"de_minimis_parameters"),"parameter_set_version")))
  ensures o.Done? ==> (o.d.averaging_window_years == (if Value(Get(Get(p,"de_minimis_parameters"),"averaging_window_years")).Some? then Some(Value(Get(Get(p,"de_minimis_parameters"),"averaging_window_years")).x.Floor as real) else Nil))
  ensures o.Done? ==> (o.d.max_years_enforced == (if Get(p,"max_years").JNum? && 1 <= Get(p,"max_years").r.Floor <= 10 then Get(p,"max_years").r.Floor else 10))
  ensures o.Done? ==> (o.d.thresholds_applied.revenue_threshold_eur == (if Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur").JNum? then Some(Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur").r) else if Get(Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur"),"value").JNum? then Some(Get(Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur"),"value").r) else Nil))
  ensures o.Done? ==> (o.d.thresholds_applied.revenue_threshold_provenance == (if !Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur").JNum? && Get(Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur"),"value").JNum? then Some(Prov(Str(Get(Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur"),"effective_from")), Str(Get(Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur"),"effective_to")), Str(Get(Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur"),"source")), Str(Get(Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur"),"source_digest")))) else Nil))
  ensures o.Done? ==> (o.d.thresholds_applied.income_threshold_eur == (if Get(Get(p,"de_minimis_parameters"),"income_threshold_eur").JNum? then Some(Get(Get(p,"de_minimis_parameters"),"income_threshold_eur").r) else if Get(Get(Get(p,"de_minimis_parameters"),"income_threshold_eur"),"value").JNum? then Some(Get(Get(Get(p,"de_minimis_parameters"),"income_threshold_eur"),"value").r) else Nil))
  ensures o.Done? ==> (o.d.thresholds_applied.income_threshold_provenance == (if !Get(Get(p,"de_minimis_parameters"),"income_threshold_eur").JNum? && Get(Get(Get(p,"de_minimis_parameters"),"income_threshold_eur"),"value").JNum? then Some(Prov(Str(Get(Get(Get(p,"de_minimis_parameters"),"income_threshold_eur"),"effective_from")), Str(Get(Get(Get(p,"de_minimis_parameters"),"income_threshold_eur"),"effective_to")), Str(Get(Get(Get(p,"de_minimis_parameters"),"income_threshold_eur"),"source")), Str(Get(Get(Get(p,"de_minimis_parameters"),"income_threshold_eur"),"source_digest")))) else Nil))
  ensures o.Done? ==> (|o.d.years_evaluated| == (if |Years(p)| > o.d.max_years_enforced then o.d.max_years_enforced else |Years(p)|))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.years_evaluated| && i < |Years(p)| ==> o.d.years_evaluated[i].fiscal_year == (if Get(Years(p)[i],"fiscal_year").JNum? then Some(Get(Years(p)[i],"fiscal_year").r.Floor as real) else Nil))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.years_evaluated| && i < |Years(p)| ==> (o.d.years_evaluated[i].status == "invalid_current_year_exclusion" <==> Get(Years(p)[i],"no_constituent_entities") == JB(true) && ((if Get(Years(p)[i],"fiscal_year").JNum? then Some(Get(Years(p)[i],"fiscal_year").r.Floor as real) else Nil).Some? && o.d.fiscal_year.Some? && (if Get(Years(p)[i],"fiscal_year").JNum? then Some(Get(Years(p)[i],"fiscal_year").r.Floor as real) else Nil) == o.d.fiscal_year)))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.years_evaluated| && i < |Years(p)| ==> (o.d.years_evaluated[i].status == "excluded_no_constituent_entities" <==> Get(Years(p)[i],"no_constituent_entities") == JB(true) && !((if Get(Years(p)[i],"fiscal_year").JNum? then Some(Get(Years(p)[i],"fiscal_year").r.Floor as real) else Nil).Some? && o.d.fiscal_year.Some? && (if Get(Years(p)[i],"fiscal_year").JNum? then Some(Get(Years(p)[i],"fiscal_year").r.Floor as real) else Nil) == o.d.fiscal_year)))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.years_evaluated| && i < |Years(p)| ==> (o.d.years_evaluated[i].status == "missing_data" <==> !(Get(Years(p)[i],"no_constituent_entities") == JB(true)) && !(Get(Years(p)[i],"globe_revenue_eur").JNum? && Get(Years(p)[i],"globe_income_or_loss_eur").JNum?)))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.years_evaluated| && i < |Years(p)| ==> (o.d.years_evaluated[i].status == "included" <==> !(Get(Years(p)[i],"no_constituent_entities") == JB(true)) && Get(Years(p)[i],"globe_revenue_eur").JNum? && Get(Years(p)[i],"globe_income_or_loss_eur").JNum?))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.years_evaluated| && i < |Years(p)| ==> o.d.years_evaluated[i].globe_revenue_eur == (if !(Get(Years(p)[i],"no_constituent_entities") == JB(true)) && Get(Years(p)[i],"globe_revenue_eur").JNum? then Some(Get(Years(p)[i],"globe_revenue_eur").r) else Nil))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.years_evaluated| && i < |Years(p)| ==> o.d.years_evaluated[i].globe_income_or_loss_eur == (if !(Get(Years(p)[i],"no_constituent_entities") == JB(true)) && Get(Years(p)[i],"globe_income_or_loss_eur").JNum? then Some(Get(Years(p)[i],"globe_income_or_loss_eur").r) else Nil))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.years_evaluated| && i < |Years(p)| ==> o.d.years_evaluated[i].is_loss_year == (if !(Get(Years(p)[i],"no_constituent_entities") == JB(true)) && Get(Years(p)[i],"globe_revenue_eur").JNum? && Get(Years(p)[i],"globe_income_or_loss_eur").JNum? then Some(Get(Years(p)[i],"globe_income_or_loss_eur").r < 0.0) else Nil))
  ensures o.Done? ==> (o.d.years_included == Count(o.d.years_evaluated,"included"))
  ensures o.Done? ==> (o.d.years_excluded_no_constituent_entities == Count(o.d.years_evaluated,"excluded_no_constituent_entities"))
  ensures o.Done? ==> (o.d.partial_window_used <==> o.d.averaging_window_years.Some? && o.d.years_included > 0 && (o.d.years_included as real) < o.d.averaging_window_years.x)
  ensures o.Done? ==> (o.d.average_globe_revenue_eur == (if o.d.years_included > 0 then Some(fl(Div(SumRev(o.d.years_evaluated,fl), o.d.years_included as real))) else Nil))
  ensures o.Done? ==> (o.d.average_globe_income_eur == (if o.d.years_included > 0 then Some(fl(Div(SumInc(o.d.years_evaluated,fl), o.d.years_included as real))) else Nil))
  ensures o.Done? ==> (o.d.revenue_test_met == (if o.d.average_globe_revenue_eur.Some? && o.d.thresholds_applied.revenue_threshold_eur.Some? then Some(o.d.average_globe_revenue_eur.x < o.d.thresholds_applied.revenue_threshold_eur.x) else Nil))
  ensures o.Done? ==> (o.d.average_globe_income_is_loss == (if o.d.average_globe_income_eur.Some? && o.d.thresholds_applied.income_threshold_eur.Some? then Some(o.d.average_globe_income_eur.x < 0.0) else Nil))
  ensures o.Done? ==> (o.d.income_test_met == (if o.d.average_globe_income_eur.Some? && o.d.thresholds_applied.income_threshold_eur.Some? then Some(o.d.average_globe_income_eur.x < 0.0 || o.d.average_globe_income_eur.x < o.d.thresholds_applied.income_threshold_eur.x) else Nil))
  ensures o.Done? ==> (o.d.election_made == (if Get(p,"election_made").JB? then Some(Get(p,"election_made").b) else Nil))
  ensures o.Done? ==> (o.d.manual_review_required <==> o.d.thresholds_applied.revenue_threshold_eur.Nil? || o.d.thresholds_applied.income_threshold_eur.Nil? || o.d.averaging_window_years.Nil? || !Get(Get(p,"de_minimis_parameters"),"parameter_set_version").JS? || !Get(p,"max_years").JNum? || (Get(p,"max_years").JNum? && (Get(p,"max_years").r.Floor < 1 || Get(p,"max_years").r.Floor > 10)) || (o.d.averaging_window_years.Some? && o.d.averaging_window_years.x > (o.d.max_years_enforced as real)) || !Get(p,"years").JA? || |Years(p)| > o.d.max_years_enforced || o.d.fiscal_year.Nil? || (exists i :: 0 <= i < |o.d.years_evaluated| && o.d.years_evaluated[i].status == "invalid_current_year_exclusion") || (exists i :: 0 <= i < |o.d.years_evaluated| && o.d.years_evaluated[i].status == "missing_data") || (exists i :: 0 <= i < |o.d.years_evaluated| && o.d.years_evaluated[i].fiscal_year.Nil?) || (o.d.fiscal_year.Some? && o.d.averaging_window_years.Some? && (exists i :: 0 <= i < |o.d.years_evaluated| && o.d.years_evaluated[i].fiscal_year.Some? && (o.d.years_evaluated[i].fiscal_year.x < fl(fl(o.d.fiscal_year.x - o.d.averaging_window_years.x) + 1.0) || o.d.years_evaluated[i].fiscal_year.x > o.d.fiscal_year.x))) || (exists i, j :: 0 <= i < j < |o.d.years_evaluated| && o.d.years_evaluated[i].fiscal_year.Some? && o.d.years_evaluated[i].fiscal_year == o.d.years_evaluated[j].fiscal_year) || (o.d.averaging_window_years.Some? && ((o.d.years_included + o.d.years_excluded_no_constituent_entities) as real) > o.d.averaging_window_years.x) || (o.d.fiscal_year.Some? && !(exists i :: 0 <= i < |o.d.years_evaluated| && o.d.years_evaluated[i].fiscal_year == o.d.fiscal_year)) || (o.d.averaging_window_years.Some? && ((o.d.years_included + o.d.years_excluded_no_constituent_entities) as real) < o.d.averaging_window_years.x) || (Get(p,"years_jurisdiction_in_scope").JNum? && Get(p,"years_jurisdiction_in_scope").r.Floor != o.d.years_included) || o.d.years_included == 0 || o.d.election_made.Nil? || Get(p,"stateless_and_investment_entities_excluded") != JB(true))
  ensures o.Done? ==> (o.d.de_minimis_available <==> o.d.revenue_test_met == Some(true) && o.d.income_test_met == Some(true) && !o.d.manual_review_required)
  ensures o.Done? ==> (o.d.deemed_zero_topup <==> o.d.de_minimis_available && Get(p,"election_made") == JB(true))
{
  hide *;
  reveal Str; reveal Value; reveal Floored; reveal FlooredOpt; reveal Provenance; reveal Years;
  if TooBig(p) { return Outside; }
  var params := Get(p,"de_minimis_parameters");
  var psv := Str(Get(params,"parameter_set_version"));
  var rv := Value(Get(params,"revenue_threshold_eur"));
  var iv := Value(Get(params,"income_threshold_eur"));
  var wv := Value(Get(params,"averaging_window_years"));
  var declared := Get(p,"max_years");
  var maxYears: int := if declared.JNum? && 1 <= declared.r.Floor <= 10 then declared.r.Floor else 10;
  var win := FlooredOpt(wv);
  var all := Years(p);
  var n: nat := if |all| > maxYears then maxYears else |all|;
  var cur := Floored(Get(p,"fiscal_year"));
  var rows := ReadRows(all,n,cur);
  var included := Count(rows,"included");
  var excluded := Count(rows,"excluded_no_constituent_entities");
  var partialUsed := win.Some? && included > 0 && (included as real) < win.x;
  var scope := Get(p,"years_jurisdiction_in_scope");
  var avgRev, avgInc, revMet, isLoss, incMet := Tests(rows,included,rv,iv,fl);
  var e := Get(p,"election_made");
  var election := if e.JB? then Some(e.b) else Nil;
  var manual := Review(p,rv,iv,win,maxYears,cur,rows,included,excluded,election,fl);
  var available := revMet == Some(true) && incMet == Some(true) && !manual;
  o := Done(Out(Str(Get(p,"jurisdiction")), cur, psv, win, maxYears,
    Thresholds(rv, Provenance(Get(params,"revenue_threshold_eur")), iv, Provenance(Get(params,"income_threshold_eur"))),
    rows, included, excluded, partialUsed, avgRev, avgInc, isLoss, revMet, incMet, available, election, available && election == Some(true), manual));
}

lemma ExampleSums()
  ensures Count([Row(Nil,"a",Nil,Nil,Nil),Row(Nil,"a",Nil,Nil,Nil)],"a") == 2
  ensures SumRev([Row(Nil,"included",Some(3.0),Some(1.0),Nil),Row(Nil,"missing_data",Some(5.0),Some(7.0),Nil),Row(Nil,"included",Some(4.0),Some(-2.0),Nil)], x => x) == 7.0
  ensures SumInc([Row(Nil,"included",Some(3.0),Some(1.0),Nil),Row(Nil,"missing_data",Some(5.0),Some(7.0),Nil),Row(Nil,"included",Some(4.0),Some(-2.0),Nil)], x => x) == -1.0
{
  var a := [Row(Nil,"a",Nil,Nil,Nil),Row(Nil,"a",Nil,Nil,Nil)];
  assert a[..1][..0] == [];
  assert Count(a[..1],"a") == 1;
  var b := [Row(Nil,"included",Some(3.0),Some(1.0),Nil),Row(Nil,"missing_data",Some(5.0),Some(7.0),Nil),Row(Nil,"included",Some(4.0),Some(-2.0),Nil)];
  assert b[..2][..1] == b[..1];
  assert b[..1][..0] == [];
  assert SumRev(b[..1], x => x) == 3.0;
  assert SumRev(b[..2], x => x) == 3.0;
  assert SumInc(b[..1], x => x) == 1.0;
  assert SumInc(b[..2], x => x) == 1.0;
}
lemma ExampleBig()
  ensures Big(JO([],map["a" := JNum(2000000000000000000000000000000000000000000000000000000000000.0)]),"a")
{
}

method AssertSpec(p: J, fl: real -> real)
{
  hide *;
  var o := TwinCompute(p, fl);
  assert o.Outside? <==> TooBig(p);
  assert o.Done? ==> (o.d.jurisdiction == Str(Get(p,"jurisdiction")));
  assert o.Done? ==> (o.d.fiscal_year == (if Get(p,"fiscal_year").JNum? then Some(Get(p,"fiscal_year").r.Floor as real) else Nil));
  assert o.Done? ==> (o.d.parameter_set_version == Str(Get(Get(p,"de_minimis_parameters"),"parameter_set_version")));
  assert o.Done? ==> (o.d.averaging_window_years == (if Value(Get(Get(p,"de_minimis_parameters"),"averaging_window_years")).Some? then Some(Value(Get(Get(p,"de_minimis_parameters"),"averaging_window_years")).x.Floor as real) else Nil));
  assert o.Done? ==> (o.d.max_years_enforced == (if Get(p,"max_years").JNum? && 1 <= Get(p,"max_years").r.Floor <= 10 then Get(p,"max_years").r.Floor else 10));
  assert o.Done? ==> (o.d.thresholds_applied.revenue_threshold_eur == (if Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur").JNum? then Some(Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur").r) else if Get(Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur"),"value").JNum? then Some(Get(Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur"),"value").r) else Nil));
  assert o.Done? ==> (o.d.thresholds_applied.revenue_threshold_provenance == (if !Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur").JNum? && Get(Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur"),"value").JNum? then Some(Prov(Str(Get(Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur"),"effective_from")), Str(Get(Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur"),"effective_to")), Str(Get(Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur"),"source")), Str(Get(Get(Get(p,"de_minimis_parameters"),"revenue_threshold_eur"),"source_digest")))) else Nil));
  assert o.Done? ==> (o.d.thresholds_applied.income_threshold_eur == (if Get(Get(p,"de_minimis_parameters"),"income_threshold_eur").JNum? then Some(Get(Get(p,"de_minimis_parameters"),"income_threshold_eur").r) else if Get(Get(Get(p,"de_minimis_parameters"),"income_threshold_eur"),"value").JNum? then Some(Get(Get(Get(p,"de_minimis_parameters"),"income_threshold_eur"),"value").r) else Nil));
  assert o.Done? ==> (o.d.thresholds_applied.income_threshold_provenance == (if !Get(Get(p,"de_minimis_parameters"),"income_threshold_eur").JNum? && Get(Get(Get(p,"de_minimis_parameters"),"income_threshold_eur"),"value").JNum? then Some(Prov(Str(Get(Get(Get(p,"de_minimis_parameters"),"income_threshold_eur"),"effective_from")), Str(Get(Get(Get(p,"de_minimis_parameters"),"income_threshold_eur"),"effective_to")), Str(Get(Get(Get(p,"de_minimis_parameters"),"income_threshold_eur"),"source")), Str(Get(Get(Get(p,"de_minimis_parameters"),"income_threshold_eur"),"source_digest")))) else Nil));
  assert o.Done? ==> (|o.d.years_evaluated| == (if |Years(p)| > o.d.max_years_enforced then o.d.max_years_enforced else |Years(p)|));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.years_evaluated| && i < |Years(p)| ==> o.d.years_evaluated[i].fiscal_year == (if Get(Years(p)[i],"fiscal_year").JNum? then Some(Get(Years(p)[i],"fiscal_year").r.Floor as real) else Nil));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.years_evaluated| && i < |Years(p)| ==> (o.d.years_evaluated[i].status == "invalid_current_year_exclusion" <==> Get(Years(p)[i],"no_constituent_entities") == JB(true) && ((if Get(Years(p)[i],"fiscal_year").JNum? then Some(Get(Years(p)[i],"fiscal_year").r.Floor as real) else Nil).Some? && o.d.fiscal_year.Some? && (if Get(Years(p)[i],"fiscal_year").JNum? then Some(Get(Years(p)[i],"fiscal_year").r.Floor as real) else Nil) == o.d.fiscal_year)));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.years_evaluated| && i < |Years(p)| ==> (o.d.years_evaluated[i].status == "excluded_no_constituent_entities" <==> Get(Years(p)[i],"no_constituent_entities") == JB(true) && !((if Get(Years(p)[i],"fiscal_year").JNum? then Some(Get(Years(p)[i],"fiscal_year").r.Floor as real) else Nil).Some? && o.d.fiscal_year.Some? && (if Get(Years(p)[i],"fiscal_year").JNum? then Some(Get(Years(p)[i],"fiscal_year").r.Floor as real) else Nil) == o.d.fiscal_year)));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.years_evaluated| && i < |Years(p)| ==> (o.d.years_evaluated[i].status == "missing_data" <==> !(Get(Years(p)[i],"no_constituent_entities") == JB(true)) && !(Get(Years(p)[i],"globe_revenue_eur").JNum? && Get(Years(p)[i],"globe_income_or_loss_eur").JNum?)));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.years_evaluated| && i < |Years(p)| ==> (o.d.years_evaluated[i].status == "included" <==> !(Get(Years(p)[i],"no_constituent_entities") == JB(true)) && Get(Years(p)[i],"globe_revenue_eur").JNum? && Get(Years(p)[i],"globe_income_or_loss_eur").JNum?));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.years_evaluated| && i < |Years(p)| ==> o.d.years_evaluated[i].globe_revenue_eur == (if !(Get(Years(p)[i],"no_constituent_entities") == JB(true)) && Get(Years(p)[i],"globe_revenue_eur").JNum? then Some(Get(Years(p)[i],"globe_revenue_eur").r) else Nil));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.years_evaluated| && i < |Years(p)| ==> o.d.years_evaluated[i].globe_income_or_loss_eur == (if !(Get(Years(p)[i],"no_constituent_entities") == JB(true)) && Get(Years(p)[i],"globe_income_or_loss_eur").JNum? then Some(Get(Years(p)[i],"globe_income_or_loss_eur").r) else Nil));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.years_evaluated| && i < |Years(p)| ==> o.d.years_evaluated[i].is_loss_year == (if !(Get(Years(p)[i],"no_constituent_entities") == JB(true)) && Get(Years(p)[i],"globe_revenue_eur").JNum? && Get(Years(p)[i],"globe_income_or_loss_eur").JNum? then Some(Get(Years(p)[i],"globe_income_or_loss_eur").r < 0.0) else Nil));
  assert o.Done? ==> (o.d.years_included == Count(o.d.years_evaluated,"included"));
  assert o.Done? ==> (o.d.years_excluded_no_constituent_entities == Count(o.d.years_evaluated,"excluded_no_constituent_entities"));
  assert o.Done? ==> (o.d.partial_window_used <==> o.d.averaging_window_years.Some? && o.d.years_included > 0 && (o.d.years_included as real) < o.d.averaging_window_years.x);
  assert o.Done? ==> (o.d.average_globe_revenue_eur == (if o.d.years_included > 0 then Some(fl(Div(SumRev(o.d.years_evaluated,fl), o.d.years_included as real))) else Nil));
  assert o.Done? ==> (o.d.average_globe_income_eur == (if o.d.years_included > 0 then Some(fl(Div(SumInc(o.d.years_evaluated,fl), o.d.years_included as real))) else Nil));
  assert o.Done? ==> (o.d.revenue_test_met == (if o.d.average_globe_revenue_eur.Some? && o.d.thresholds_applied.revenue_threshold_eur.Some? then Some(o.d.average_globe_revenue_eur.x < o.d.thresholds_applied.revenue_threshold_eur.x) else Nil));
  assert o.Done? ==> (o.d.average_globe_income_is_loss == (if o.d.average_globe_income_eur.Some? && o.d.thresholds_applied.income_threshold_eur.Some? then Some(o.d.average_globe_income_eur.x < 0.0) else Nil));
  assert o.Done? ==> (o.d.income_test_met == (if o.d.average_globe_income_eur.Some? && o.d.thresholds_applied.income_threshold_eur.Some? then Some(o.d.average_globe_income_eur.x < 0.0 || o.d.average_globe_income_eur.x < o.d.thresholds_applied.income_threshold_eur.x) else Nil));
  assert o.Done? ==> (o.d.election_made == (if Get(p,"election_made").JB? then Some(Get(p,"election_made").b) else Nil));
  assert o.Done? ==> (o.d.manual_review_required <==> o.d.thresholds_applied.revenue_threshold_eur.Nil? || o.d.thresholds_applied.income_threshold_eur.Nil? || o.d.averaging_window_years.Nil? || !Get(Get(p,"de_minimis_parameters"),"parameter_set_version").JS? || !Get(p,"max_years").JNum? || (Get(p,"max_years").JNum? && (Get(p,"max_years").r.Floor < 1 || Get(p,"max_years").r.Floor > 10)) || (o.d.averaging_window_years.Some? && o.d.averaging_window_years.x > (o.d.max_years_enforced as real)) || !Get(p,"years").JA? || |Years(p)| > o.d.max_years_enforced || o.d.fiscal_year.Nil? || (exists i :: 0 <= i < |o.d.years_evaluated| && o.d.years_evaluated[i].status == "invalid_current_year_exclusion") || (exists i :: 0 <= i < |o.d.years_evaluated| && o.d.years_evaluated[i].status == "missing_data") || (exists i :: 0 <= i < |o.d.years_evaluated| && o.d.years_evaluated[i].fiscal_year.Nil?) || (o.d.fiscal_year.Some? && o.d.averaging_window_years.Some? && (exists i :: 0 <= i < |o.d.years_evaluated| && o.d.years_evaluated[i].fiscal_year.Some? && (o.d.years_evaluated[i].fiscal_year.x < fl(fl(o.d.fiscal_year.x - o.d.averaging_window_years.x) + 1.0) || o.d.years_evaluated[i].fiscal_year.x > o.d.fiscal_year.x))) || (exists i, j :: 0 <= i < j < |o.d.years_evaluated| && o.d.years_evaluated[i].fiscal_year.Some? && o.d.years_evaluated[i].fiscal_year == o.d.years_evaluated[j].fiscal_year) || (o.d.averaging_window_years.Some? && ((o.d.years_included + o.d.years_excluded_no_constituent_entities) as real) > o.d.averaging_window_years.x) || (o.d.fiscal_year.Some? && !(exists i :: 0 <= i < |o.d.years_evaluated| && o.d.years_evaluated[i].fiscal_year == o.d.fiscal_year)) || (o.d.averaging_window_years.Some? && ((o.d.years_included + o.d.years_excluded_no_constituent_entities) as real) < o.d.averaging_window_years.x) || (Get(p,"years_jurisdiction_in_scope").JNum? && Get(p,"years_jurisdiction_in_scope").r.Floor != o.d.years_included) || o.d.years_included == 0 || o.d.election_made.Nil? || Get(p,"stateless_and_investment_entities_excluded") != JB(true));
  assert o.Done? ==> (o.d.de_minimis_available <==> o.d.revenue_test_met == Some(true) && o.d.income_test_met == Some(true) && !o.d.manual_review_required);
  assert o.Done? ==> (o.d.deemed_zero_topup <==> o.d.de_minimis_available && Get(p,"election_made") == JB(true));
}
