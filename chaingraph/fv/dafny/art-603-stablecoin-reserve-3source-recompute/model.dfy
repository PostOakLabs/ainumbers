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
predicate Given(x: J) { !x.JU? && !x.JN? }
function In(v: J, f: real, number: J -> Opt<real>): real { var n := number(v); if n.Some? then n.x else f }
function Value(o: J,k: string,f: real,number: J -> Opt<real>): real { var j := Get(o,k); if Given(j) then In(j,f,number) else f }
function OptVal(o: J,k: string,number: J -> Opt<real>): Opt<real> { var j := Get(o,k); if Given(j) then number(j) else Nil }
function A(p: J): J { Get(p,"leg_a") }
function B(p: J): J { Get(p,"leg_b") }
function C(p: J): J { Get(p,"leg_c") }
function Lines(p: J): seq<J> { var l := Get(A(p),"asset_breakdown"); if l.JA? then l.a else [] }
function Active(p: J): seq<J> { if |Lines(p)| > 64 then [] else Lines(p) }
function SkewMax(p: J, number: J -> Opt<real>): real { In(Get(p,"max_as_of_skew_days"),10.0,number) }
function Fixed(x: real,d: real,fl: real -> real): real
  requires d > 0.0
{
  var r := fl((Abs(x)*d+0.5).Floor as real / d);
  if x < 0.0 then -r else r
}
function Pct(x: real,y: real,fl: real -> real): Opt<real> { if y == 0.0 then Nil else Some(fl(fl(Div(x,y))*100.0)) }
function Delta(x: real,y: real,fl: real -> real): Opt<real> { if y > 0.0 then Pct(Abs(fl(x-y)),y,fl) else if x == 0.0 then Some(0.0) else Nil }
function ValFixed(x: Opt<real>, d: real, fl: real -> real): Opt<real>
  requires d > 0.0
{ if x.Some? then Some(Fixed(x.x,d,fl)) else Nil }
function Tokens(p: J, number: J -> Opt<real>): real { Value(A(p),"outstanding_tokens_reported",0.0,number) }
function Liability(p: J, number: J -> Opt<real>,fl: real -> real): real { fl(fl(Mul(Tokens(p,number),Value(A(p),"token_price",1.0,number)))+0.0) }
function Largest(a: Opt<real>,b: Opt<real>): Opt<real> { if a.Nil? then b else if b.Some? && b.x > a.x then b else a }
function Skew(a: J,b: J,date: J -> Opt<real>,fl: real -> real): Opt<real> {
  var x := date(Get(a,"as_of")); var y := date(Get(b,"as_of"));
  if x.Some? && y.Some? then Some(Abs((fl(fl(y.x-x.x)/86400000.0)+0.5).Floor as real)) else Nil
}
function Amount(l: J, number: J -> Opt<real>): real { Value(l,"amount_usd",0.0,number) }
predicate Excluded(l: J) { Get(l,"asset_class") == JS("non_eligible") }
predicate Exempt(l: J) { Get(l,"asset_class") in [JS("treasury_bill_93d_or_less"),JS("treasury_bill_note_or_bond_93d_or_less"),JS("us_coin_and_currency")] }
function Key(l: J): string { var i := Get(l,"institution"); var a := Get(l,"asset_class"); if i.JS? then i.s else if a.JS? then a.s else "unspecified" }
function Sum(ls: seq<J>, eligible: bool, number: J -> Opt<real>, fl: real -> real): real
  decreases |ls|
{
  if |ls| == 0 then 0.0 else (
    var l := ls[|ls|-1]; var a := Sum(ls[..|ls|-1],eligible,number,fl);
    fl(a+(if eligible && Excluded(l) then 0.0 else Amount(l,number))))
}
function Weighted(ls: seq<J>, number: J -> Opt<real>, fl: real -> real): real
  decreases |ls|
{
  if |ls| == 0 then 0.0 else (var l := ls[|ls|-1]; fl(Weighted(ls[..|ls|-1],number,fl) + fl(Mul(Amount(l,number),Value(l,"maturity_bucket_days",0.0,number)))))
}
function MissingMaturity(ls: seq<J>, number: J -> Opt<real>): bool
  decreases |ls|
{
  |ls| > 0 && (OptVal(ls[0],"maturity_bucket_days",number).Nil? || MissingMaturity(ls[1..],number))
}
function Keys(ls: seq<J>): seq<string>
  decreases |ls|
{
  if |ls| == 0 then [] else (
    var earlier := Keys(ls[..|ls|-1]); var l := ls[|ls|-1]; var k := Key(l);
    if Excluded(l) || k in earlier then earlier else earlier+[k])
}
function Holding(ls: seq<J>,k: string,exempt: bool,number: J -> Opt<real>,fl: real -> real): real
  decreases |ls|
{
  if |ls| == 0 then 0.0 else (
    var a := Holding(ls[..|ls|-1],k,exempt,number,fl); var l := ls[|ls|-1];
    if !Excluded(l) && Key(l) == k && Exempt(l) == exempt then fl(a+Amount(l,number)) else a)
}
function Exceeds(x: real, den: real, fl: real -> real): bool { fl(x*100.0) > fl(40.0*den) }
datatype Concentration = Concentration(counterparty: string, amount_usd: real, pct_of_recomputed_reserves: Opt<real>, exceeds_concentration_limit: Opt<bool>, limit_pct: real)
function ConcRow(ls: seq<J>,k: string,den: real,number: J -> Opt<real>,fl: real -> real): Concentration {
  var tested := Holding(ls,k,false,number,fl);
  var amt := if tested == 0.0 then Holding(ls,k,true,number,fl) else tested;
  Concentration(k,Fixed(amt,100.0,fl),ValFixed(Pct(amt,den,fl),10000.0,fl),if tested == 0.0 then Nil else Some(Exceeds(tested,den,fl)),40.0)
}
function ConcRows(ls: seq<J>,keys: seq<string>,den: real,number: J -> Opt<real>,fl: real -> real): seq<Concentration>
  decreases |keys|
{
  if |keys| == 0 then [] else [ConcRow(ls,keys[0],den,number,fl)] + ConcRows(ls,keys[1..],den,number,fl)
}
function CovVerdict(n: nat,tokens: real, eligible: real, liabs: real): string {
  if n == 0 || tokens <= 0.0 then "INDETERMINATE" else if eligible >= liabs then "MET" else "NOT_MET"
}
function Compare(a: Opt<real>, b: Opt<real>, ab: Opt<real>, threshold: real, fl: real -> real): string {
  if (ab.Some? && ab.x > threshold) || a.Nil? || b.Nil? then "INDETERMINATE"
  else if Abs(fl(a.x-b.x)) <= 2.0 then "RECONCILED" else "DISCREPANT"
}
predicate Size(v: Opt<real>) { v.Some? && (Abs(v.x) > 1000000000000000000.0 || (v.x != 0.0 && Abs(v.x) < 0.000000000000000000000000000001)) }
predicate OutsideInput(p: J, number: J -> Opt<real>) {
  Size(OptVal(A(p),"total_reserves_usd",number)) || Size(OptVal(A(p),"outstanding_tokens_reported",number)) || Size(OptVal(A(p),"token_price",number)) || Size(OptVal(B(p),"wam_days",number)) ||
  Size(OptVal(B(p),"total_net_assets",number)) || Size(OptVal(A(p),"reserves_in_fund_fraction",number)) || Size(OptVal(C(p),"onchain_supply",number)) ||
  (exists k :: k in ["total_reserves_usd","outstanding_tokens_reported","token_price"] && Given(Get(A(p),k)) && OptVal(A(p),k,number).Nil?) ||
  (exists i :: 0 <= i < |Active(p)| && (var l := Active(p)[i];
    (Given(Get(l,"amount_usd")) && OptVal(l,"amount_usd",number).Nil?) || Size(OptVal(l,"amount_usd",number)) || Size(OptVal(l,"maturity_bucket_days",number)) ||
    (Given(Get(l,"institution")) && !Get(l,"institution").JS?) || (Given(Get(l,"asset_class")) && !Get(l,"asset_class").JS?)))
}
// Names every JavaScript object inherits; the tool's class table lookup is truthy for them.
opaque predicate Builtin(s: string) {
  s == "constructor" || s == "toString" || s == "toLocaleString" || s == "valueOf" || s == "hasOwnProperty" || s == "isPrototypeOf" ||
  s == "propertyIsEnumerable" || s == "__proto__" || s == "__defineGetter__" || s == "__defineSetter__" || s == "__lookupGetter__" || s == "__lookupSetter__"
}
function Cls(l: J): string { var a := Get(l,"asset_class"); if a.JS? then a.s else "" }
predicate Listed(c: string) {
  c == "us_coin_and_currency" || c == "federal_reserve_account_balance" || c == "insured_demand_deposit" || c == "treasury_bill_93d_or_less" ||
  c == "short_term_repo_collateralized_treasuries" || c == "treasury_bill_note_or_bond_93d_or_less" || c == "overnight_repo_collateralized_treasuries" ||
  c == "government_mmf_solely_foregoing" || c == "tokenized_foregoing"
}
function ItemOf(c: string): J {
  if c == "us_coin_and_currency" then JNum(1.0) else if c == "federal_reserve_account_balance" then JNum(2.0) else if c == "insured_demand_deposit" then JNum(3.0)
  else if c == "treasury_bill_93d_or_less" || c == "treasury_bill_note_or_bond_93d_or_less" then JNum(4.0)
  else if c == "short_term_repo_collateralized_treasuries" || c == "overnight_repo_collateralized_treasuries" then JNum(5.0)
  else if c == "government_mmf_solely_foregoing" then JNum(6.0) else if c == "other_occ_approved" then JNum(7.0) else if c == "tokenized_foregoing" then JNum(8.0)
  else if Builtin(c) then JU else JN
}
predicate Over(l: J, days: real, number: J -> Opt<real>) { var m := OptVal(l,"maturity_bucket_days",number); m.Some? && m.x > days }
predicate TooLong(l: J, number: J -> Opt<real>) {
  (Cls(l) == "treasury_bill_note_or_bond_93d_or_less" && Over(l,93.0,number)) || (Cls(l) == "overnight_repo_collateralized_treasuries" && Over(l,1.0,number))
}
function FlagVerdict(l: J, number: J -> Opt<real>): string {
  if Cls(l) == "non_eligible" then "DOES_NOT_MATCH"
  else if !Listed(Cls(l)) && !Builtin(Cls(l)) then "INDETERMINATE"
  else if TooLong(l,number) then "DOES_NOT_MATCH" else "MATCHES_CRITERION"
}
datatype Flag = Flag(line_index: nat, verdict: string, statutory_item: J)
datatype Rec = Rec(check: string, verdict: string)
predicate Present(x: J) { x.JO? || x.JA? }
predicate Skewed(skew: Opt<real>, threshold: real) { skew.Some? && skew.x > threshold }
function Fund(p: J, total: Opt<real>, skew: Opt<real>, threshold: real, number: J -> Opt<real>, fl: real -> real): string {
  var net := Get(B(p),"total_net_assets"); var frac := Get(A(p),"reserves_in_fund_fraction");
  if Skewed(skew,threshold) || !Present(A(p)) || !Present(B(p)) || total.Nil? || !Given(net) || !Given(frac) then "INDETERMINATE"
  else var n := number(net); var f := number(frac);
  if n.Some? && f.Some? && n.x > 0.0 && fl(fl(Div(Abs(fl(fl(Mul(total.x,f.x)) - n.x)),n.x))*100.0) <= 0.5 then "RECONCILED" else "DISCREPANT"
}
function Chain(p: J, skew: Opt<real>, threshold: real, number: J -> Opt<real>, fl: real -> real): string {
  var on := Get(C(p),"onchain_supply");
  if Skewed(skew,threshold) || !Present(A(p)) || !Present(C(p)) || !Given(on) then "INDETERMINATE"
  else var n := number(on); var rep := Tokens(p,number);
  if n.Some? && (if rep > 0.0 then fl(fl(Div(Abs(fl(n.x-rep)),rep))*100.0) <= 0.5 else n.x == 0.0) then "RECONCILED" else "DISCREPANT"
}
predicate Bad(v: string) { v == "NOT_MET" || v == "DISCREPANT" || v == "DOES_NOT_MATCH" }
predicate AnyBad(reserve: string, rows: seq<Flag>, recs: seq<Rec>) {
  Bad(reserve) || (exists i :: 0 <= i < |rows| && Bad(rows[i].verdict)) || (exists j :: 0 <= j < |recs| && Bad(recs[j].verdict))
}
predicate AnyOpen(reserve: string, rows: seq<Flag>, recs: seq<Rec>) {
  reserve == "INDETERMINATE" || (exists i :: 0 <= i < |rows| && rows[i].verdict == "INDETERMINATE") || (exists j :: 0 <= j < |recs| && recs[j].verdict == "INDETERMINATE")
}
function Overall(reserve: string, rows: seq<Flag>, recs: seq<Rec>): string {
  if AnyBad(reserve,rows,recs) then "NOT_MET" else if AnyOpen(reserve,rows,recs) then "INDETERMINATE" else "MET"
}
function Flags(ls: seq<J>, number: J -> Opt<real>): seq<Flag> {
  seq(|ls|, i requires 0 <= i < |ls| => Flag(i, FlagVerdict(ls[i],number), ItemOf(Cls(ls[i]))))
}
datatype Pair = Pair(leg_a_vs_leg_b: Opt<real>,leg_a_vs_leg_c: Opt<real>,leg_b_vs_leg_c: Opt<real>)
datatype Consistency = Consistency(stated_total_reserves_usd: real,recomputed_from_breakdown_usd: real,delta_pct: Opt<real>,within_tolerance: bool)
datatype Reserve = Reserve(verdict: string,total_reserves_usd_recomputed: Opt<real>,breakdown_sum_consistency: Opt<Consistency>,total_liabilities_usd: Opt<real>,coverage_ratio_pct: Opt<real>)
datatype Wam = Wam(disclosure: Opt<real>,edgar: Opt<real>,cross_check: string)
datatype Out = Out(overall_determination: string, max_as_of_skew_days_global: Opt<real>, as_of_skew_pairs: Pair, as_of_skew_threshold_days: real,reserve_ratio: Reserve,wam: Wam,genius_eligible_holdings: seq<Flag>,counterparty_concentration: seq<Concentration>,reconciles: seq<Rec>)
datatype Result = Outside | Done(d: Out)
lemma RollUp(reserve: string, rows: seq<Flag>, recs: seq<Rec>)
  requires reserve in ["MET","NOT_MET","INDETERMINATE"]
  requires forall i :: 0 <= i < |rows| ==> rows[i].verdict in ["MATCHES_CRITERION","DOES_NOT_MATCH","INDETERMINATE"]
  requires forall j :: 0 <= j < |recs| ==> recs[j].verdict in ["RECONCILED","DISCREPANT","INDETERMINATE"]
  ensures AnyBad(reserve,rows,recs) <==> reserve == "NOT_MET" || (exists i :: 0 <= i < |rows| && rows[i].verdict == "DOES_NOT_MATCH") || (exists j :: 0 <= j < |recs| && recs[j].verdict == "DISCREPANT")
  ensures AnyOpen(reserve,rows,recs) <==> reserve == "INDETERMINATE" || (exists i :: 0 <= i < |rows| && rows[i].verdict == "INDETERMINATE") || (exists j :: 0 <= j < |recs| && recs[j].verdict == "INDETERMINATE")
  ensures !AnyBad(reserve,rows,recs) && !AnyOpen(reserve,rows,recs) <==> reserve == "MET" && (forall i :: 0 <= i < |rows| ==> rows[i].verdict == "MATCHES_CRITERION") && (forall j :: 0 <= j < |recs| ==> recs[j].verdict == "RECONCILED")
{
}
method Grade(p: J, ls: seq<J>, verdict: string, total: Opt<real>, ab: Opt<real>, ac: Opt<real>, threshold: real, cross: string, number: J -> Opt<real>, fl: real -> real) returns (rows: seq<Flag>, recs: seq<Rec>, overall: string)
  requires verdict in ["MET","NOT_MET","INDETERMINATE"]
  requires cross in ["RECONCILED","DISCREPANT","INDETERMINATE"]
  ensures (|rows| == |ls|)
  ensures (forall i :: 0 <= i < |rows| ==> rows[i].line_index == i)
  ensures (forall i :: 0 <= i < |rows| && i < |ls| ==> (rows[i].verdict == "DOES_NOT_MATCH" <==> Cls(ls[i]) == "non_eligible" || (Cls(ls[i]) == "treasury_bill_note_or_bond_93d_or_less" && OptVal(ls[i],"maturity_bucket_days",number).Some? && OptVal(ls[i],"maturity_bucket_days",number).x > 93.0) || (Cls(ls[i]) == "overnight_repo_collateralized_treasuries" && OptVal(ls[i],"maturity_bucket_days",number).Some? && OptVal(ls[i],"maturity_bucket_days",number).x > 1.0)))
  ensures (forall i :: 0 <= i < |rows| && i < |ls| ==> (rows[i].verdict == "INDETERMINATE" <==> Cls(ls[i]) != "non_eligible" && !Listed(Cls(ls[i])) && !Builtin(Cls(ls[i]))))
  ensures (forall i :: 0 <= i < |rows| && i < |ls| ==> (rows[i].verdict == "MATCHES_CRITERION" <==> (Listed(Cls(ls[i])) || Builtin(Cls(ls[i]))) && Cls(ls[i]) != "non_eligible" && !TooLong(ls[i],number)))
  ensures (forall i :: 0 <= i < |rows| && i < |ls| ==> rows[i].statutory_item == ItemOf(Cls(ls[i])))
  ensures (|recs| == 3 && recs[0].check == "reserves_vs_mmf_assets" && recs[1].check == "liabilities_vs_onchain_supply" && recs[2].check == "wam_cross_check")
  ensures (|recs| == 3 ==> recs[0].verdict == (if (ab.Some? && ab.x > threshold) || !Present(A(p)) || !Present(B(p)) || total.Nil? || !Given(Get(B(p),"total_net_assets")) || !Given(Get(A(p),"reserves_in_fund_fraction")) then "INDETERMINATE" else if number(Get(B(p),"total_net_assets")).Some? && number(Get(A(p),"reserves_in_fund_fraction")).Some? && number(Get(B(p),"total_net_assets")).x > 0.0 && fl(fl(Div(Abs(fl(fl(Mul(total.x,number(Get(A(p),"reserves_in_fund_fraction")).x)) - number(Get(B(p),"total_net_assets")).x)),number(Get(B(p),"total_net_assets")).x))*100.0) <= 0.5 then "RECONCILED" else "DISCREPANT"))
  ensures (|recs| == 3 ==> recs[1].verdict == (if (ac.Some? && ac.x > threshold) || !Present(A(p)) || !Present(C(p)) || !Given(Get(C(p),"onchain_supply")) then "INDETERMINATE" else if number(Get(C(p),"onchain_supply")).Some? && (if Tokens(p,number) > 0.0 then fl(fl(Div(Abs(fl(number(Get(C(p),"onchain_supply")).x-Tokens(p,number))),Tokens(p,number)))*100.0) <= 0.5 else number(Get(C(p),"onchain_supply")).x == 0.0) then "RECONCILED" else "DISCREPANT"))
  ensures (|recs| == 3 ==> recs[2].verdict == cross)
  ensures ((verdict == "NOT_MET" || (exists i :: 0 <= i < |rows| && rows[i].verdict == "DOES_NOT_MATCH") || (exists j :: 0 <= j < |recs| && recs[j].verdict == "DISCREPANT")) ==> overall == "NOT_MET")
  ensures (!(verdict == "NOT_MET" || (exists i :: 0 <= i < |rows| && rows[i].verdict == "DOES_NOT_MATCH") || (exists j :: 0 <= j < |recs| && recs[j].verdict == "DISCREPANT")) && (verdict == "INDETERMINATE" || (exists i :: 0 <= i < |rows| && rows[i].verdict == "INDETERMINATE") || (exists j :: 0 <= j < |recs| && recs[j].verdict == "INDETERMINATE")) ==> overall == "INDETERMINATE")
  ensures (verdict == "MET" && (forall i :: 0 <= i < |rows| ==> rows[i].verdict == "MATCHES_CRITERION") && (forall j :: 0 <= j < |recs| ==> recs[j].verdict == "RECONCILED") ==> overall == "MET")
  ensures (overall == "MET" ==> verdict == "MET" && (forall i :: 0 <= i < |rows| ==> rows[i].verdict == "MATCHES_CRITERION") && (forall j :: 0 <= j < |recs| ==> recs[j].verdict == "RECONCILED"))
  ensures forall i :: 0 <= i < |rows| && i < |ls| ==> ((Cls(ls[i]) == "us_coin_and_currency" ==> rows[i].statutory_item == JNum(1.0)) && (Cls(ls[i]) == "federal_reserve_account_balance" ==> rows[i].statutory_item == JNum(2.0)) && (Cls(ls[i]) == "insured_demand_deposit" ==> rows[i].statutory_item == JNum(3.0)) && (Cls(ls[i]) == "treasury_bill_93d_or_less" ==> rows[i].statutory_item == JNum(4.0)) && (Cls(ls[i]) == "treasury_bill_note_or_bond_93d_or_less" ==> rows[i].statutory_item == JNum(4.0)) && (Cls(ls[i]) == "short_term_repo_collateralized_treasuries" ==> rows[i].statutory_item == JNum(5.0)) && (Cls(ls[i]) == "overnight_repo_collateralized_treasuries" ==> rows[i].statutory_item == JNum(5.0)) && (Cls(ls[i]) == "government_mmf_solely_foregoing" ==> rows[i].statutory_item == JNum(6.0)) && (Cls(ls[i]) == "other_occ_approved" ==> rows[i].statutory_item == JNum(7.0)) && (Cls(ls[i]) == "tokenized_foregoing" ==> rows[i].statutory_item == JNum(8.0)))
  ensures forall i :: 0 <= i < |rows| && i < |ls| ==> (Builtin(Cls(ls[i])) ==> rows[i].statutory_item == JU)
  ensures forall i :: 0 <= i < |rows| && i < |ls| ==> (!Builtin(Cls(ls[i])) && !Listed(Cls(ls[i])) && Cls(ls[i]) != "other_occ_approved" ==> rows[i].statutory_item == JN)
{
  rows := Flags(ls,number);
  recs := [Rec("reserves_vs_mmf_assets",Fund(p,total,ab,threshold,number,fl)), Rec("liabilities_vs_onchain_supply",Chain(p,ac,threshold,number,fl)), Rec("wam_cross_check",cross)];
  overall := Overall(verdict,rows,recs);
  reveal Builtin();
  RollUp(verdict,rows,recs);
}
method TwinCompute(p: J, number: J -> Opt<real>, date: J -> Opt<real>, fl: real -> real) returns (o: Result)
  ensures o.Outside? <==> OutsideInput(p,number)
  ensures o.Done? ==> o.d.as_of_skew_pairs.leg_a_vs_leg_b == Skew(A(p),B(p),date,fl)
  ensures o.Done? ==> o.d.as_of_skew_pairs.leg_a_vs_leg_c == Skew(A(p),C(p),date,fl)
  ensures o.Done? ==> o.d.as_of_skew_pairs.leg_b_vs_leg_c == Skew(B(p),C(p),date,fl)
  ensures o.Done? ==> o.d.as_of_skew_threshold_days == SkewMax(p,number)
  ensures o.Done? ==> o.d.max_as_of_skew_days_global == Largest(Largest(o.d.as_of_skew_pairs.leg_a_vs_leg_b,o.d.as_of_skew_pairs.leg_a_vs_leg_c),o.d.as_of_skew_pairs.leg_b_vs_leg_c)
  ensures o.Done? ==> o.d.reserve_ratio.total_reserves_usd_recomputed == (if |Active(p)| == 0 then Nil else Some(Fixed(Sum(Active(p),false,number,fl),100.0,fl)))
  ensures o.Done? ==> o.d.reserve_ratio.total_liabilities_usd == (if |Active(p)| == 0 then Nil else Some(Fixed(Liability(p,number,fl),100.0,fl)))
  ensures o.Done? ==> o.d.reserve_ratio.coverage_ratio_pct == (if |Active(p)| == 0 || Tokens(p,number) <= 0.0 then Nil else ValFixed(Pct(Sum(Active(p),true,number,fl),Liability(p,number,fl),fl),10000.0,fl))
  ensures o.Done? ==> o.d.reserve_ratio.verdict == (if |Active(p)| == 0 || Tokens(p,number) <= 0.0 then "INDETERMINATE" else if Sum(Active(p),true,number,fl) >= Liability(p,number,fl) then "MET" else "NOT_MET")
  ensures o.Done? ==> o.d.reserve_ratio.breakdown_sum_consistency == (if !o.d.reserve_ratio.total_reserves_usd_recomputed.Some? || !OptVal(A(p),"total_reserves_usd",number).Some? then Nil else (var d := Delta(OptVal(A(p),"total_reserves_usd",number).x,o.d.reserve_ratio.total_reserves_usd_recomputed.x,fl); Some(Consistency(OptVal(A(p),"total_reserves_usd",number).x,o.d.reserve_ratio.total_reserves_usd_recomputed.x,ValFixed(d,10000.0,fl),d.Some? && d.x <= 0.5))))
  ensures o.Done? ==> o.d.wam.disclosure == (if |Active(p)| == 0 || Sum(Active(p),false,number,fl) <= 0.0 || MissingMaturity(Active(p),number) then Nil else Some(Fixed(fl(Div(Weighted(Active(p),number,fl),Sum(Active(p),false,number,fl))),10000.0,fl)))
  ensures o.Done? ==> o.d.wam.edgar == OptVal(B(p),"wam_days",number)
  ensures o.Done? ==> o.d.wam.cross_check == (if (!o.d.as_of_skew_pairs.leg_a_vs_leg_b.Some? || o.d.as_of_skew_pairs.leg_a_vs_leg_b.x <= o.d.as_of_skew_threshold_days) && o.d.wam.disclosure.Some? && o.d.wam.edgar.Some? then (if Abs(fl(o.d.wam.disclosure.x-o.d.wam.edgar.x)) <= 2.0 then "RECONCILED" else "DISCREPANT") else "INDETERMINATE")
  ensures o.Done? ==> o.d.counterparty_concentration == (if o.d.reserve_ratio.total_reserves_usd_recomputed.Some? && o.d.reserve_ratio.total_reserves_usd_recomputed.x > 0.0 then ConcRows(Active(p),Keys(Active(p)),Sum(Active(p),true,number,fl),number,fl) else [])
  ensures o.Done? ==> (|o.d.genius_eligible_holdings| == |Active(p)|)
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.genius_eligible_holdings| ==> o.d.genius_eligible_holdings[i].line_index == i)
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.genius_eligible_holdings| && i < |Active(p)| ==> (o.d.genius_eligible_holdings[i].verdict == "DOES_NOT_MATCH" <==> Cls(Active(p)[i]) == "non_eligible" || (Cls(Active(p)[i]) == "treasury_bill_note_or_bond_93d_or_less" && OptVal(Active(p)[i],"maturity_bucket_days",number).Some? && OptVal(Active(p)[i],"maturity_bucket_days",number).x > 93.0) || (Cls(Active(p)[i]) == "overnight_repo_collateralized_treasuries" && OptVal(Active(p)[i],"maturity_bucket_days",number).Some? && OptVal(Active(p)[i],"maturity_bucket_days",number).x > 1.0)))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.genius_eligible_holdings| && i < |Active(p)| ==> (o.d.genius_eligible_holdings[i].verdict == "INDETERMINATE" <==> Cls(Active(p)[i]) != "non_eligible" && !Listed(Cls(Active(p)[i])) && !Builtin(Cls(Active(p)[i]))))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.genius_eligible_holdings| && i < |Active(p)| ==> (o.d.genius_eligible_holdings[i].verdict == "MATCHES_CRITERION" <==> (Listed(Cls(Active(p)[i])) || Builtin(Cls(Active(p)[i]))) && Cls(Active(p)[i]) != "non_eligible" && !TooLong(Active(p)[i],number)))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.genius_eligible_holdings| && i < |Active(p)| ==> o.d.genius_eligible_holdings[i].statutory_item == ItemOf(Cls(Active(p)[i])))
  ensures o.Done? ==> (|o.d.reconciles| == 3 && o.d.reconciles[0].check == "reserves_vs_mmf_assets" && o.d.reconciles[1].check == "liabilities_vs_onchain_supply" && o.d.reconciles[2].check == "wam_cross_check")
  ensures o.Done? ==> (|o.d.reconciles| == 3 ==> o.d.reconciles[0].verdict == (if (o.d.as_of_skew_pairs.leg_a_vs_leg_b.Some? && o.d.as_of_skew_pairs.leg_a_vs_leg_b.x > o.d.as_of_skew_threshold_days) || !Present(A(p)) || !Present(B(p)) || o.d.reserve_ratio.total_reserves_usd_recomputed.Nil? || !Given(Get(B(p),"total_net_assets")) || !Given(Get(A(p),"reserves_in_fund_fraction")) then "INDETERMINATE" else if number(Get(B(p),"total_net_assets")).Some? && number(Get(A(p),"reserves_in_fund_fraction")).Some? && number(Get(B(p),"total_net_assets")).x > 0.0 && fl(fl(Div(Abs(fl(fl(Mul(o.d.reserve_ratio.total_reserves_usd_recomputed.x,number(Get(A(p),"reserves_in_fund_fraction")).x)) - number(Get(B(p),"total_net_assets")).x)),number(Get(B(p),"total_net_assets")).x))*100.0) <= 0.5 then "RECONCILED" else "DISCREPANT"))
  ensures o.Done? ==> (|o.d.reconciles| == 3 ==> o.d.reconciles[1].verdict == (if (o.d.as_of_skew_pairs.leg_a_vs_leg_c.Some? && o.d.as_of_skew_pairs.leg_a_vs_leg_c.x > o.d.as_of_skew_threshold_days) || !Present(A(p)) || !Present(C(p)) || !Given(Get(C(p),"onchain_supply")) then "INDETERMINATE" else if number(Get(C(p),"onchain_supply")).Some? && (if Tokens(p,number) > 0.0 then fl(fl(Div(Abs(fl(number(Get(C(p),"onchain_supply")).x-Tokens(p,number))),Tokens(p,number)))*100.0) <= 0.5 else number(Get(C(p),"onchain_supply")).x == 0.0) then "RECONCILED" else "DISCREPANT"))
  ensures o.Done? ==> (|o.d.reconciles| == 3 ==> o.d.reconciles[2].verdict == o.d.wam.cross_check)
  ensures o.Done? ==> ((o.d.reserve_ratio.verdict == "NOT_MET" || (exists i :: 0 <= i < |o.d.genius_eligible_holdings| && o.d.genius_eligible_holdings[i].verdict == "DOES_NOT_MATCH") || (exists j :: 0 <= j < |o.d.reconciles| && o.d.reconciles[j].verdict == "DISCREPANT")) ==> o.d.overall_determination == "NOT_MET")
  ensures o.Done? ==> (!(o.d.reserve_ratio.verdict == "NOT_MET" || (exists i :: 0 <= i < |o.d.genius_eligible_holdings| && o.d.genius_eligible_holdings[i].verdict == "DOES_NOT_MATCH") || (exists j :: 0 <= j < |o.d.reconciles| && o.d.reconciles[j].verdict == "DISCREPANT")) && (o.d.reserve_ratio.verdict == "INDETERMINATE" || (exists i :: 0 <= i < |o.d.genius_eligible_holdings| && o.d.genius_eligible_holdings[i].verdict == "INDETERMINATE") || (exists j :: 0 <= j < |o.d.reconciles| && o.d.reconciles[j].verdict == "INDETERMINATE")) ==> o.d.overall_determination == "INDETERMINATE")
  ensures o.Done? ==> (o.d.reserve_ratio.verdict == "MET" && (forall i :: 0 <= i < |o.d.genius_eligible_holdings| ==> o.d.genius_eligible_holdings[i].verdict == "MATCHES_CRITERION") && (forall j :: 0 <= j < |o.d.reconciles| ==> o.d.reconciles[j].verdict == "RECONCILED") ==> o.d.overall_determination == "MET")
  ensures o.Done? ==> (o.d.overall_determination == "MET" ==> o.d.reserve_ratio.verdict == "MET" && (forall i :: 0 <= i < |o.d.genius_eligible_holdings| ==> o.d.genius_eligible_holdings[i].verdict == "MATCHES_CRITERION") && (forall j :: 0 <= j < |o.d.reconciles| ==> o.d.reconciles[j].verdict == "RECONCILED"))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.genius_eligible_holdings| && i < |Active(p)| ==> ((Cls(Active(p)[i]) == "us_coin_and_currency" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(1.0)) && (Cls(Active(p)[i]) == "federal_reserve_account_balance" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(2.0)) && (Cls(Active(p)[i]) == "insured_demand_deposit" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(3.0)) && (Cls(Active(p)[i]) == "treasury_bill_93d_or_less" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(4.0)) && (Cls(Active(p)[i]) == "treasury_bill_note_or_bond_93d_or_less" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(4.0)) && (Cls(Active(p)[i]) == "short_term_repo_collateralized_treasuries" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(5.0)) && (Cls(Active(p)[i]) == "overnight_repo_collateralized_treasuries" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(5.0)) && (Cls(Active(p)[i]) == "government_mmf_solely_foregoing" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(6.0)) && (Cls(Active(p)[i]) == "other_occ_approved" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(7.0)) && (Cls(Active(p)[i]) == "tokenized_foregoing" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(8.0))))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.genius_eligible_holdings| && i < |Active(p)| ==> (Builtin(Cls(Active(p)[i])) ==> o.d.genius_eligible_holdings[i].statutory_item == JU))
  ensures o.Done? ==> (forall i :: 0 <= i < |o.d.genius_eligible_holdings| && i < |Active(p)| ==> (!Builtin(Cls(Active(p)[i])) && !Listed(Cls(Active(p)[i])) && Cls(Active(p)[i]) != "other_occ_approved" ==> o.d.genius_eligible_holdings[i].statutory_item == JN))
  ensures o.Done? ==> (|o.d.genius_eligible_holdings| == (if |Lines(p)| > 64 then 0 else |Lines(p)|))
{
  hide *;
  reveal CovVerdict;
  reveal Compare;
  reveal Active;
  if OutsideInput(p,number) { return Outside; }
  var ls := Active(p);
  var size := |ls|;
  var ab := Skew(A(p),B(p),date,fl);
  var ac := Skew(A(p),C(p),date,fl);
  var bc := Skew(B(p),C(p),date,fl);
  var threshold := SkewMax(p,number);
  var gross := Sum(ls,false,number,fl);
  var eligible := Sum(ls,true,number,fl);
  var total := if size == 0 then Nil else Some(Fixed(gross,100.0,fl));
  var toks := Tokens(p,number);
  var liabs := Liability(p,number,fl);
  var liability := if size == 0 then Nil else Some(Fixed(liabs,100.0,fl));
  var coverage := if size == 0 || toks <= 0.0 then Nil else ValFixed(Pct(eligible,liabs,fl),10000.0,fl);
  var verdict := CovVerdict(size,toks,eligible,liabs);
  var top := OptVal(A(p),"total_reserves_usd",number);
  var consistent := if total.Nil? || top.Nil? then Nil else (
    var d := Delta(top.x,total.x,fl); Some(Consistency(top.x,total.x,ValFixed(d,10000.0,fl),d.Some? && d.x <= 0.5)));
  var wa := if size == 0 || gross <= 0.0 || MissingMaturity(ls,number) then Nil else Some(Fixed(fl(Div(Weighted(ls,number,fl),gross)),10000.0,fl));
  var wb := OptVal(B(p),"wam_days",number);
  var con := if total.Some? && total.x > 0.0 then ConcRows(ls,Keys(ls),eligible,number,fl) else [];
  var cross := Compare(wa,wb,ab,threshold,fl);
  var rows, recs, overall := Grade(p,ls,verdict,total,ab,ac,threshold,cross,number,fl);
  o := Done(Out(overall,Largest(Largest(ab,ac),bc),Pair(ab,ac,bc),threshold,Reserve(verdict,total,consistent,liability,coverage),Wam(wa,wb,cross),rows,con,recs));
}
lemma ExampleLimits()
  ensures CovVerdict(1,100.0,100.0,100.0) == "MET" && CovVerdict(1,100.0,99.999,100.0) == "NOT_MET" && CovVerdict(1,0.0,100.0,0.0) == "INDETERMINATE"
  ensures !Exceeds(40.0,100.0,x=>x) && Exceeds(40.0001,100.0,x=>x)
  ensures Compare(Some(12.0),Some(10.0),Some(10.0),10.0,x=>x) == "RECONCILED" && Compare(Some(12.001),Some(10.0),Nil,10.0,x=>x) == "DISCREPANT"
  ensures Compare(Some(12.0),Some(10.0),Some(11.0),10.0,x=>x) == "INDETERMINATE"
{
}
lemma ExampleMoney()
  ensures Fixed(99.999,100.0,x=>x) == 100.0 && Fixed(-0.015,100.0,x=>x) == -0.02
  ensures Pct(40.0,100.0,x=>x) == Some(40.0) && Pct(0.0,0.0,x=>x) == Nil
  ensures Delta(0.0,0.0,x=>x) == Some(0.0) && Delta(0.5,0.0,x=>x) == Nil
{
  reveal Div();
}

lemma ExampleFlags()
  ensures FlagVerdict(JO(["asset_class"],map["asset_class" := JS("non_eligible")]), v => Nil) == "DOES_NOT_MATCH"
  ensures Overall("MET",[Flag(0,"MATCHES_CRITERION",JNum(1.0))],[Rec("a","RECONCILED")]) == "MET"
{
}
lemma ExampleBuiltin()
  ensures Builtin("toString") && !Builtin("cash")
{
  reveal Builtin();
}

method AssertSpec(p: J, number: J -> Opt<real>, date: J -> Opt<real>, fl: real -> real)
{
  hide *;
  var o := TwinCompute(p, number, date, fl);
  assert o.Outside? <==> OutsideInput(p,number);
  assert o.Done? ==> o.d.as_of_skew_pairs.leg_a_vs_leg_b == Skew(A(p),B(p),date,fl);
  assert o.Done? ==> o.d.as_of_skew_pairs.leg_a_vs_leg_c == Skew(A(p),C(p),date,fl);
  assert o.Done? ==> o.d.as_of_skew_pairs.leg_b_vs_leg_c == Skew(B(p),C(p),date,fl);
  assert o.Done? ==> o.d.as_of_skew_threshold_days == SkewMax(p,number);
  assert o.Done? ==> o.d.max_as_of_skew_days_global == Largest(Largest(o.d.as_of_skew_pairs.leg_a_vs_leg_b,o.d.as_of_skew_pairs.leg_a_vs_leg_c),o.d.as_of_skew_pairs.leg_b_vs_leg_c);
  assert o.Done? ==> o.d.reserve_ratio.total_reserves_usd_recomputed == (if |Active(p)| == 0 then Nil else Some(Fixed(Sum(Active(p),false,number,fl),100.0,fl)));
  assert o.Done? ==> o.d.reserve_ratio.total_liabilities_usd == (if |Active(p)| == 0 then Nil else Some(Fixed(Liability(p,number,fl),100.0,fl)));
  assert o.Done? ==> o.d.reserve_ratio.coverage_ratio_pct == (if |Active(p)| == 0 || Tokens(p,number) <= 0.0 then Nil else ValFixed(Pct(Sum(Active(p),true,number,fl),Liability(p,number,fl),fl),10000.0,fl));
  assert o.Done? ==> o.d.reserve_ratio.verdict == (if |Active(p)| == 0 || Tokens(p,number) <= 0.0 then "INDETERMINATE" else if Sum(Active(p),true,number,fl) >= Liability(p,number,fl) then "MET" else "NOT_MET");
  assert o.Done? ==> o.d.reserve_ratio.breakdown_sum_consistency == (if !o.d.reserve_ratio.total_reserves_usd_recomputed.Some? || !OptVal(A(p),"total_reserves_usd",number).Some? then Nil else (var d := Delta(OptVal(A(p),"total_reserves_usd",number).x,o.d.reserve_ratio.total_reserves_usd_recomputed.x,fl); Some(Consistency(OptVal(A(p),"total_reserves_usd",number).x,o.d.reserve_ratio.total_reserves_usd_recomputed.x,ValFixed(d,10000.0,fl),d.Some? && d.x <= 0.5))));
  assert o.Done? ==> o.d.wam.disclosure == (if |Active(p)| == 0 || Sum(Active(p),false,number,fl) <= 0.0 || MissingMaturity(Active(p),number) then Nil else Some(Fixed(fl(Div(Weighted(Active(p),number,fl),Sum(Active(p),false,number,fl))),10000.0,fl)));
  assert o.Done? ==> o.d.wam.edgar == OptVal(B(p),"wam_days",number);
  assert o.Done? ==> o.d.wam.cross_check == (if (!o.d.as_of_skew_pairs.leg_a_vs_leg_b.Some? || o.d.as_of_skew_pairs.leg_a_vs_leg_b.x <= o.d.as_of_skew_threshold_days) && o.d.wam.disclosure.Some? && o.d.wam.edgar.Some? then (if Abs(fl(o.d.wam.disclosure.x-o.d.wam.edgar.x)) <= 2.0 then "RECONCILED" else "DISCREPANT") else "INDETERMINATE");
  assert o.Done? ==> o.d.counterparty_concentration == (if o.d.reserve_ratio.total_reserves_usd_recomputed.Some? && o.d.reserve_ratio.total_reserves_usd_recomputed.x > 0.0 then ConcRows(Active(p),Keys(Active(p)),Sum(Active(p),true,number,fl),number,fl) else []);
  assert o.Done? ==> (|o.d.genius_eligible_holdings| == |Active(p)|);
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.genius_eligible_holdings| ==> o.d.genius_eligible_holdings[i].line_index == i);
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.genius_eligible_holdings| && i < |Active(p)| ==> (o.d.genius_eligible_holdings[i].verdict == "DOES_NOT_MATCH" <==> Cls(Active(p)[i]) == "non_eligible" || (Cls(Active(p)[i]) == "treasury_bill_note_or_bond_93d_or_less" && OptVal(Active(p)[i],"maturity_bucket_days",number).Some? && OptVal(Active(p)[i],"maturity_bucket_days",number).x > 93.0) || (Cls(Active(p)[i]) == "overnight_repo_collateralized_treasuries" && OptVal(Active(p)[i],"maturity_bucket_days",number).Some? && OptVal(Active(p)[i],"maturity_bucket_days",number).x > 1.0)));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.genius_eligible_holdings| && i < |Active(p)| ==> (o.d.genius_eligible_holdings[i].verdict == "INDETERMINATE" <==> Cls(Active(p)[i]) != "non_eligible" && !Listed(Cls(Active(p)[i])) && !Builtin(Cls(Active(p)[i]))));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.genius_eligible_holdings| && i < |Active(p)| ==> (o.d.genius_eligible_holdings[i].verdict == "MATCHES_CRITERION" <==> (Listed(Cls(Active(p)[i])) || Builtin(Cls(Active(p)[i]))) && Cls(Active(p)[i]) != "non_eligible" && !TooLong(Active(p)[i],number)));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.genius_eligible_holdings| && i < |Active(p)| ==> o.d.genius_eligible_holdings[i].statutory_item == ItemOf(Cls(Active(p)[i])));
  assert o.Done? ==> (|o.d.reconciles| == 3 && o.d.reconciles[0].check == "reserves_vs_mmf_assets" && o.d.reconciles[1].check == "liabilities_vs_onchain_supply" && o.d.reconciles[2].check == "wam_cross_check");
  assert o.Done? ==> (|o.d.reconciles| == 3 ==> o.d.reconciles[0].verdict == (if (o.d.as_of_skew_pairs.leg_a_vs_leg_b.Some? && o.d.as_of_skew_pairs.leg_a_vs_leg_b.x > o.d.as_of_skew_threshold_days) || !Present(A(p)) || !Present(B(p)) || o.d.reserve_ratio.total_reserves_usd_recomputed.Nil? || !Given(Get(B(p),"total_net_assets")) || !Given(Get(A(p),"reserves_in_fund_fraction")) then "INDETERMINATE" else if number(Get(B(p),"total_net_assets")).Some? && number(Get(A(p),"reserves_in_fund_fraction")).Some? && number(Get(B(p),"total_net_assets")).x > 0.0 && fl(fl(Div(Abs(fl(fl(Mul(o.d.reserve_ratio.total_reserves_usd_recomputed.x,number(Get(A(p),"reserves_in_fund_fraction")).x)) - number(Get(B(p),"total_net_assets")).x)),number(Get(B(p),"total_net_assets")).x))*100.0) <= 0.5 then "RECONCILED" else "DISCREPANT"));
  assert o.Done? ==> (|o.d.reconciles| == 3 ==> o.d.reconciles[1].verdict == (if (o.d.as_of_skew_pairs.leg_a_vs_leg_c.Some? && o.d.as_of_skew_pairs.leg_a_vs_leg_c.x > o.d.as_of_skew_threshold_days) || !Present(A(p)) || !Present(C(p)) || !Given(Get(C(p),"onchain_supply")) then "INDETERMINATE" else if number(Get(C(p),"onchain_supply")).Some? && (if Tokens(p,number) > 0.0 then fl(fl(Div(Abs(fl(number(Get(C(p),"onchain_supply")).x-Tokens(p,number))),Tokens(p,number)))*100.0) <= 0.5 else number(Get(C(p),"onchain_supply")).x == 0.0) then "RECONCILED" else "DISCREPANT"));
  assert o.Done? ==> (|o.d.reconciles| == 3 ==> o.d.reconciles[2].verdict == o.d.wam.cross_check);
  assert o.Done? ==> ((o.d.reserve_ratio.verdict == "NOT_MET" || (exists i :: 0 <= i < |o.d.genius_eligible_holdings| && o.d.genius_eligible_holdings[i].verdict == "DOES_NOT_MATCH") || (exists j :: 0 <= j < |o.d.reconciles| && o.d.reconciles[j].verdict == "DISCREPANT")) ==> o.d.overall_determination == "NOT_MET");
  assert o.Done? ==> (!(o.d.reserve_ratio.verdict == "NOT_MET" || (exists i :: 0 <= i < |o.d.genius_eligible_holdings| && o.d.genius_eligible_holdings[i].verdict == "DOES_NOT_MATCH") || (exists j :: 0 <= j < |o.d.reconciles| && o.d.reconciles[j].verdict == "DISCREPANT")) && (o.d.reserve_ratio.verdict == "INDETERMINATE" || (exists i :: 0 <= i < |o.d.genius_eligible_holdings| && o.d.genius_eligible_holdings[i].verdict == "INDETERMINATE") || (exists j :: 0 <= j < |o.d.reconciles| && o.d.reconciles[j].verdict == "INDETERMINATE")) ==> o.d.overall_determination == "INDETERMINATE");
  assert o.Done? ==> (o.d.reserve_ratio.verdict == "MET" && (forall i :: 0 <= i < |o.d.genius_eligible_holdings| ==> o.d.genius_eligible_holdings[i].verdict == "MATCHES_CRITERION") && (forall j :: 0 <= j < |o.d.reconciles| ==> o.d.reconciles[j].verdict == "RECONCILED") ==> o.d.overall_determination == "MET");
  assert o.Done? ==> (o.d.overall_determination == "MET" ==> o.d.reserve_ratio.verdict == "MET" && (forall i :: 0 <= i < |o.d.genius_eligible_holdings| ==> o.d.genius_eligible_holdings[i].verdict == "MATCHES_CRITERION") && (forall j :: 0 <= j < |o.d.reconciles| ==> o.d.reconciles[j].verdict == "RECONCILED"));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.genius_eligible_holdings| && i < |Active(p)| ==> ((Cls(Active(p)[i]) == "us_coin_and_currency" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(1.0)) && (Cls(Active(p)[i]) == "federal_reserve_account_balance" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(2.0)) && (Cls(Active(p)[i]) == "insured_demand_deposit" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(3.0)) && (Cls(Active(p)[i]) == "treasury_bill_93d_or_less" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(4.0)) && (Cls(Active(p)[i]) == "treasury_bill_note_or_bond_93d_or_less" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(4.0)) && (Cls(Active(p)[i]) == "short_term_repo_collateralized_treasuries" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(5.0)) && (Cls(Active(p)[i]) == "overnight_repo_collateralized_treasuries" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(5.0)) && (Cls(Active(p)[i]) == "government_mmf_solely_foregoing" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(6.0)) && (Cls(Active(p)[i]) == "other_occ_approved" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(7.0)) && (Cls(Active(p)[i]) == "tokenized_foregoing" ==> o.d.genius_eligible_holdings[i].statutory_item == JNum(8.0))));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.genius_eligible_holdings| && i < |Active(p)| ==> (Builtin(Cls(Active(p)[i])) ==> o.d.genius_eligible_holdings[i].statutory_item == JU));
  assert o.Done? ==> (forall i :: 0 <= i < |o.d.genius_eligible_holdings| && i < |Active(p)| ==> (!Builtin(Cls(Active(p)[i])) && !Listed(Cls(Active(p)[i])) && Cls(Active(p)[i]) != "other_occ_approved" ==> o.d.genius_eligible_holdings[i].statutory_item == JN));
  assert o.Done? ==> (|o.d.genius_eligible_holdings| == (if |Lines(p)| > 64 then 0 else |Lines(p)|));
}
