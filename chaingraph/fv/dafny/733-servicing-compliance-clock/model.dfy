// Model of compute() for 733-servicing-compliance-clock.
// Text is a sequence of UTF-16 code units; dates are day numbers from 1970-01-01.

datatype Opt<T> = None | Some(v: T)
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

datatype St = Within | Met | Breached
datatype Rsn = NoKey | RNull | RText(t: seq<int>)
datatype Ob = Ob(rule: seq<int>, cite: seq<int>, bd: bool, cal: bool, trigger: seq<int>, dueDay: Opt<int>, due: Opt<seq<int>>, action: Opt<seq<int>>, state: St, reason: Rsn, extras: seq<(seq<int>, J)>)
datatype R = Bad(because: seq<int>, extras: seq<(seq<int>, J)>) | Good(ob: Ob)
datatype Out = Refused(because: seq<int>, extras: seq<(seq<int>, J)>) | Done(obs: seq<Ob>, computed: int, breached: int, refusalFree: bool, review: bool)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function N(i: int): J { JNum(i as real) }
function Val(o: Opt<int>): int { if o.Some? then o.v else 0 }
function NumV(x: Opt<J>): real { if x.Some? && x.v.JNum? then x.v.r else 0.0 }

// ---------------------------------------------------------------- JSON access
function Get(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> decreases |o| { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Get(o[1..], k) }
function F(v: J, k: string): Opt<J> { if v.JObj? then Get(v.o, U(k)) else None }
function Evs(pp: Opt<J>): Opt<seq<J>> { if pp.Some? && F(pp.v, "events").Some? && F(pp.v, "events").v.JArr? then Some(F(pp.v, "events").v.a) else None }
predicate Blank(x: Opt<J>) { x.None? || x.v.JNull? || x.v == JStr([]) }
predicate IsTrue(x: Opt<J>) { x == Some(JBool(true)) }
predicate IsIntJ(x: Opt<J>) { x.Some? && x.v.JNum? && x.v.r.Floor as real == x.v.r }
function Txt(x: Opt<J>): seq<int> { if x.Some? && x.v.JStr? then x.v.s else [] }
function RuleT(ev: J): Opt<seq<int>> { if F(ev, "rule").Some? && F(ev, "rule").v.JStr? then Some(F(ev, "rule").v.s) else None }

// ---------------------------------------------------------------- civil dates
function DaysFromCivil(y: int, m: int, d: int): int {
  var y2 := if m <= 2 then y - 1 else y;
  var era := y2 / 400;
  var yoe := y2 - era * 400;
  var doy := (153 * (m + (if m > 2 then -3 else 9)) + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}
function CivilFromDays(z: int): (int, int, int) {
  var z2 := z + 719468;
  var era := z2 / 146097;
  var doe := z2 - era * 146097;
  var yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
  var y := yoe + era * 400;
  var doy := doe - (365 * yoe + yoe / 4 - yoe / 100);
  var mp := (5 * doy + 2) / 153;
  var d := doy - (153 * mp + 2) / 5 + 1;
  var m := mp + (if mp < 10 then 3 else -9);
  (y + (if m <= 2 then 1 else 0), m, d)
}
function NatText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
function IntText(n: int): seq<int> { if n < 0 then [45] + NatText(-n) else NatText(n) }
function Pad(n: int): seq<int> { if n < 10 then [48] + IntText(n) else IntText(n) }
opaque function IsoOf(z: int): seq<int> { var c := CivilFromDays(z); IntText(c.0) + [45] + Pad(c.1) + [45] + Pad(c.2) }

predicate Dg(c: int) { 48 <= c <= 57 }
function Dim(y: int, m: int): int {
  if m == 2 then (if (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 then 29 else 28)
  else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31
}
opaque function ParseIsoS(s: seq<int>): Opt<int> {
  if |s| != 10 || s[4] != 45 || s[7] != 45 || !(Dg(s[0]) && Dg(s[1]) && Dg(s[2]) && Dg(s[3]) && Dg(s[5]) && Dg(s[6]) && Dg(s[8]) && Dg(s[9])) then None
  else
    var y := (s[0] - 48) * 1000 + (s[1] - 48) * 100 + (s[2] - 48) * 10 + (s[3] - 48);
    var m := (s[5] - 48) * 10 + (s[6] - 48);
    var d := (s[8] - 48) * 10 + (s[9] - 48);
    if y < 1970 || y > 2099 || m < 1 || m > 12 || d < 1 || d > Dim(y, m) then None else Some(DaysFromCivil(y, m, d))
}
function Iso(x: Opt<J>): Opt<int> { if x.Some? && x.v.JStr? then ParseIsoS(x.v.s) else None }

// JavaScript's % (sign of the dividend).
function JRem(a: int, b: int): int requires b > 0 { if a >= 0 then a % b else -((-a) % b) }
function Weekday(z: int): int { (JRem(z, 7) + 11) % 7 }

// ------------------------------------------------- U.S. federal holiday calendar
function NthWeekday(y: int, month: int, dow: int, n: int): int { var first := DaysFromCivil(y, month, 1); first + (dow - Weekday(first) + 7) % 7 + (n - 1) * 7 }
function LastWeekday(y: int, month: int, dow: int): int { var last := DaysFromCivil(y, month + 1, 1) - 1; last - (Weekday(last) - dow + 7) % 7 }
function FixedObserved(y: int, month: int, day: int): int { var z := DaysFromCivil(y, month, day); var w := Weekday(z); if w == 6 then z - 1 else if w == 0 then z + 1 else z }
function Holidays(y: int): seq<int> {
  [FixedObserved(y, 1, 1), NthWeekday(y, 1, 1, 3), NthWeekday(y, 2, 1, 3), LastWeekday(y, 5, 1), FixedObserved(y, 6, 19), FixedObserved(y, 7, 4),
   NthWeekday(y, 9, 1, 1), NthWeekday(y, 10, 1, 2), FixedObserved(y, 11, 11), NthWeekday(y, 11, 4, 4), FixedObserved(y, 12, 25)]
}
opaque predicate IsBD(z: int) { var w := Weekday(z); w != 0 && w != 6 && z !in Holidays(CivilFromDays(z).0) }

const GUARD := 400
function AddBDLoop(cur: int, left: int, guard: nat): Opt<int> requires guard <= GUARD decreases GUARD - guard {
  if guard == GUARD then None
  else if !IsBD(cur) then AddBDLoop(cur + 1, left, guard + 1)
  else if left == 0 then Some(cur)
  else AddBDLoop(cur + 1, left - 1, guard + 1)
}
function AddBD(z: int, n: int): Opt<int> { AddBDLoop(z, if n > 0 && !IsBD(z) then n - 1 else n, 0) }

// ---------------------------------------------------------------- rule catalog
function KnownRules(): seq<seq<int>> {
  [U("error_acknowledgment"), U("error_investigation"), U("info_request_acknowledgment"), U("info_request_response"), U("loss_mit_acknowledgment"), U("loss_mit_evaluation"),
   U("presale_37day_boundary"), U("foreclosure_referral_120day"), U("no_duplicate_processing"), U("fpi_initial_notice"), U("fpi_reminder_notice"), U("fpi_cancel_refund"),
   U("payment_credit_date_of_receipt"), U("nonconforming_payment_credit"), U("payoff_statement"), U("arm_payment_change_notice"), U("arm_initial_adjustment_notice")]
}
predicate Valid(ev: J) { RuleT(ev).Some? && RuleT(ev).v in KnownRules() && Iso(F(ev, "trigger_date")).Some? && (Blank(F(ev, "action_date")) || Iso(F(ev, "action_date")).Some?) }
function ActDay(ev: J): Opt<int> { if Blank(F(ev, "action_date")) then None else Iso(F(ev, "action_date")) }
function ActText(ev: J): Opt<seq<int>> { if Blank(F(ev, "action_date")) then None else Some(Txt(F(ev, "action_date"))) }

const EXPECT_DATE := "strict YYYY-MM-DD calendar date within 1970-2099"
function VRef(ev: J, i: int): Out {
  if RuleT(ev).None? then Refused(U("unknown_rule_id"), [(U("event_index"), N(i))])
  else if RuleT(ev).v == U("covid_forbearance_request") then Refused(U("rule_removed_from_regulation_by_2025_interim_final_rule"), [(U("event_index"), N(i)), (U("removed_rule"), JStr(U("covid_forbearance_request (former 12 CFR 1024.39(e), rescinded by 90 FR 20791/20792, effective 2025-07-15)")))])
  else if RuleT(ev).v !in KnownRules() then Refused(U("unknown_rule_id"), [(U("event_index"), N(i)), (U("rule_supplied"), JStr(RuleT(ev).v))])
  else if Iso(F(ev, "trigger_date")).None? then Refused(U("invalid_or_ambiguous_iso_date"), [(U("event_index"), N(i)), (U("rule"), JStr(RuleT(ev).v)), (U("field"), JStr(U("trigger_date"))), (U("expected"), JStr(U(EXPECT_DATE)))])
  else Refused(U("invalid_or_ambiguous_iso_date"), [(U("event_index"), N(i)), (U("rule"), JStr(RuleT(ev).v)), (U("field"), JStr(U("action_date"))), (U("expected"), JStr(U(EXPECT_DATE)))])
}

function Classify(due: Opt<int>, a: Opt<int>): St { if a.None? then Within else if a.v <= Val(due) then Met else Breached }
function ClassifyFloor(earliest: int, a: Opt<int>): St { if a.None? then Within else if a.v >= earliest then Met else Breached }
function Mk(rule: seq<int>, cite: string, bd: bool, trig: seq<int>, due: Opt<int>, act: Opt<seq<int>>, st: St, rsn: Rsn, extras: seq<(seq<int>, J)>): Ob {
  Ob(rule, U(cite), bd, bd, trig, due, if due.Some? then Some(IsoOf(due.v)) else None, act, st, rsn, extras)
}
function NeedRef(i: int, rule: seq<int>, name: string): R { Bad(U("missing_or_invalid_required_date_parameter"), [(U("event_index"), N(i)), (U("rule"), JStr(rule)), (U("parameter"), JStr(U(name)))]) }
function InvRef(i: int, rule: seq<int>, because: string, expected: string): R { Bad(U(because), [(U("event_index"), N(i)), (U("rule"), JStr(rule)), (U("expected"), JStr(U(expected)))]) }
function KV(k: string, v: J): (seq<int>, J) { (U(k), v) }
function DateJ(ev: J, k: string): J { JStr(Txt(F(ev, k))) }

function ErrInv(ev: J, i: int, rule: seq<int>, t: int, tiso: seq<int>, a: Opt<int>, act: Opt<seq<int>>): R {
  var cat := F(ev, "error_category");
  if !IsIntJ(cat) || cat.v.r < 1.0 || cat.v.r > 11.0 then InvRef(i, rule, "invalid_error_category", "integer 1-11 (the eleven enumerated categories)")
  else
    var c := cat.v.r;
    var sale := F(ev, "foreclosure_sale_date");
    var useSale := (c == 9.0 || c == 10.0) && !Blank(sale);
    if useSale && Iso(sale).None? then NeedRef(i, rule, "foreclosure_sale_date")
    else
      var days := if c == 6.0 then 7 else 30;
      var cite := if c == 6.0 then "12 CFR 1024.35(e)(3)(i)(A)" else if c == 9.0 || c == 10.0 then "12 CFR 1024.35(e)(3)(i)(B)" else "12 CFR 1024.35(e)(3)(i)(C)";
      var due0 := AddBD(t, days);
      var bound := useSale && Val(Iso(sale)) - 1 < Val(due0);
      var due1 := if bound then Some(Val(Iso(sale)) - 1) else due0;
      var extDue := AddBD(Val(due1), 15);
      var extended := c != 6.0 && c != 9.0 && c != 10.0 && IsTrue(F(ev, "extension_notice_given")) && extDue.Some?;
      var due := if extended then extDue else due1;
      Good(Mk(rule, if extended then "12 CFR 1024.35(e)(3)(ii)" else cite, true, tiso, due, act, Classify(due, a), NoKey,
        [KV("error_category", JNum(c)), KV("days_allowed", N(if extended then days + 15 else days)), KV("extension_notice_given", JBool(IsTrue(F(ev, "extension_notice_given")))), KV("deadline_bound_by_foreclosure_sale", JBool(bound))]))
}

function InfoResp(ev: J, i: int, rule: seq<int>, t: int, tiso: seq<int>, a: Opt<int>, act: Opt<seq<int>>): R {
  var ty := F(ev, "request_type");
  if ty != Some(JStr(U("owner_identity"))) && ty != Some(JStr(U("other"))) then InvRef(i, rule, "invalid_request_type", "owner_identity | other")
  else
    var owner := ty == Some(JStr(U("owner_identity")));
    var due0 := AddBD(t, if owner then 10 else 30);
    var extDue := AddBD(Val(due0), 15);
    var extended := !owner && IsTrue(F(ev, "extension_notice_given")) && extDue.Some?;
    var due := if extended then extDue else due0;
    Good(Mk(rule, if owner then "12 CFR 1024.36(d)(2)(i)(A)" else if extended then "12 CFR 1024.36(d)(2)(ii)" else "12 CFR 1024.36(d)(2)(i)(B)", true, tiso, due, act, Classify(due, a), NoKey,
      [KV("request_type", ty.v), KV("days_allowed", N(if extended then 45 else if owner then 10 else 30)), KV("extension_notice_given", JBool(IsTrue(F(ev, "extension_notice_given"))))]))
}

function LossAck(ev: J, i: int, rule: seq<int>, t: int, tiso: seq<int>, a: Opt<int>, act: Opt<seq<int>>): R {
  var sale := F(ev, "foreclosure_sale_date");
  if !Blank(sale) && Iso(sale).None? then NeedRef(i, rule, "foreclosure_sale_date")
  else if !Blank(sale) && Val(Iso(sale)) - t < 45 then
    Good(Mk(rule, "12 CFR 1024.41(b)(2)(i)", true, tiso, None, act, Met, RText(U("application_received_less_than_45_days_before_sale_no_acknowledgment_duty")),
      [KV("obligation_owed", JBool(false)), KV("days_before_sale", N(Val(Iso(sale)) - t))]))
  else
    var due := AddBD(t, 5);
    Good(Mk(rule, "12 CFR 1024.41(b)(2)(i)(B)", true, tiso, due, act, Classify(due, a), NoKey,
      [KV("obligation_owed", JBool(true)), KV("days_allowed", N(5)), KV("days_before_sale", if Blank(sale) then JNull else N(Val(Iso(sale)) - t))]))
}

function LossEval(ev: J, i: int, rule: seq<int>, t: int, tiso: seq<int>, a: Opt<int>, act: Opt<seq<int>>): R {
  var sale := F(ev, "foreclosure_sale_date");
  if !Blank(sale) && Iso(sale).None? then NeedRef(i, rule, "foreclosure_sale_date")
  else
    var dbs := if Blank(sale) then JNull else N(Val(Iso(sale)) - t);
    if !Blank(sale) && Val(Iso(sale)) - t <= 37 then
      Good(Mk(rule, "12 CFR 1024.41(c)(1)", false, tiso, None, act, Met, RText(U("complete_application_37_days_or_less_before_sale_outside_evaluation_duty")),
        [KV("obligation_owed", JBool(false)), KV("days_before_sale", dbs)]))
    else
      Good(Mk(rule, "12 CFR 1024.41(c)(1)", false, tiso, Some(t + 30), act, Classify(Some(t + 30), a), NoKey,
        [KV("obligation_owed", JBool(true)), KV("days_allowed", N(30)), KV("days_before_sale", dbs)]))
}

function Presale(ev: J, i: int, rule: seq<int>, t: int, tiso: seq<int>, act: Opt<seq<int>>): R {
  var sale := Iso(F(ev, "foreclosure_sale_date"));
  if sale.None? then NeedRef(i, rule, "foreclosure_sale_date")
  else
    var inScope := sale.v - t > 37;
    Good(Mk(rule, "12 CFR 1024.41(c)(1); 12 CFR 1024.41(g)", false, tiso, None, act, if inScope then Within else Breached,
      if inScope then NoKey else RText(U("complete_application_received_37_days_or_less_before_sale_outside_1024_41")),
      [KV("boundary_kind", JStr(U("37_day_presale_threshold"))), KV("days_before_sale", N(sale.v - t)), KV("obligation_owed", JBool(inScope))]))
}

function Foreclosure(rule: seq<int>, t: int, tiso: seq<int>, a: Opt<int>, act: Opt<seq<int>>): R {
  var earliest := t + 121;
  var st := ClassifyFloor(earliest, a);
  Good(Mk(rule, "12 CFR 1024.41(f)(1)(i)", false, tiso, Some(earliest), act, st,
    if st == Met then NoKey else if st == Within then RNull else RText(U("first_notice_or_filing_before_120_day_delinquency_bar_expired")),
    [KV("boundary_kind", JStr(U("120_day_pre_foreclosure_bar"))), KV("days_delinquent_required_more_than", N(120)), KV("earliest_lawful_first_notice_date", JStr(IsoOf(earliest)))]))
}

function NoDup(ev: J, i: int, rule: seq<int>, tiso: seq<int>, act: Opt<seq<int>>): R {
  var prior := F(ev, "prior_complete_application_date");
  var del := F(ev, "continuously_delinquent_since");
  if Iso(prior).None? || del.None? || !del.v.JBool? then InvRef(i, rule, "invalid_no_duplicate_parameters", "prior_complete_application_date (ISO) + continuously_delinquent_since (boolean)")
  else
    var dup := del.v.b;
    Good(Mk(rule, "12 CFR 1024.41(i)", false, tiso, None, act, if dup then Met else Within,
      if dup then RText(U("prior_complete_application_with_continuous_delinquency_duties_not_re_owed")) else NoKey,
      [KV("obligation_owed", JBool(!dup)), KV("prior_complete_application_date", prior.v), KV("continuously_delinquent_since", del.v)]))
}

function FpiInit(ev: J, i: int, rule: seq<int>, tiso: seq<int>, a: Opt<int>, act: Opt<seq<int>>): R {
  var c := Iso(F(ev, "charge_date"));
  if c.None? then NeedRef(i, rule, "charge_date")
  else
    var due := Some(c.v - 45);
    Good(Mk(rule, "12 CFR 1024.37(c)(1)(i)", false, tiso, due, act, Classify(due, a), NoKey, [KV("charge_date", DateJ(ev, "charge_date")), KV("days_before_charge_required", N(45))]))
}

function FpiRem(ev: J, i: int, rule: seq<int>, tiso: seq<int>, a: Opt<int>, act: Opt<seq<int>>): R {
  var c := Iso(F(ev, "charge_date"));
  var init := Iso(F(ev, "initial_notice_date"));
  if c.None? then NeedRef(i, rule, "charge_date")
  else if init.None? then NeedRef(i, rule, "initial_notice_date")
  else
    var latest := c.v - 15;
    var earliest := init.v + 30;
    var ok := a.Some? && a.v >= earliest && a.v <= latest;
    Good(Mk(rule, "12 CFR 1024.37(d)(1)", false, tiso, Some(latest), act, if a.None? then Within else if ok then Met else Breached,
      if a.None? || ok then NoKey else if a.v < earliest then RText(U("reminder_delivered_less_than_30_days_after_initial_notice")) else RText(U("reminder_delivered_less_than_15_days_before_charge")),
      [KV("charge_date", DateJ(ev, "charge_date")), KV("initial_notice_date", DateJ(ev, "initial_notice_date")), KV("window_start_date", JStr(IsoOf(earliest))), KV("days_before_charge_required", N(15))]))
}

function ArmChange(ev: J, i: int, rule: seq<int>, tiso: seq<int>, a: Opt<int>, act: Opt<seq<int>>): R {
  var p := Iso(F(ev, "first_adjusted_payment_date"));
  var freq := F(ev, "adjustment_frequency_days");
  if p.None? then NeedRef(i, rule, "first_adjusted_payment_date")
  else if !Blank2(freq) && (!IsIntJ(freq) || freq.v.r < 1.0) then InvRef(i, rule, "invalid_adjustment_frequency", "positive integer days")
  else
    var fast := (IsIntJ(freq) && freq.v.r <= 60.0) || (IsTrue(F(ev, "originated_before_2015_01_10")) && IsTrue(F(ev, "index_figure_lt_45_days")));
    var est := IsTrue(F(ev, "first_adjustment_within_60_days_of_consummation")) && IsTrue(F(ev, "disclosed_rate_was_estimate"));
    var latest := if est then p.v - 25 else if fast then p.v - 25 else p.v - 60;
    var earliest := p.v - 120;
    var ok := a.Some? && (if est then a.v <= latest else a.v >= earliest && a.v <= latest);
    Good(Mk(rule, "12 CFR 1026.20(c)(2)", false, tiso, Some(latest), act, if a.None? then Within else if ok then Met else Breached,
      if a.None? || ok then NoKey else if est then RText(U("disclosed_less_than_25_days_before_first_adjusted_payment")) else if a.v < earliest then RText(U("disclosed_more_than_120_days_before_first_adjusted_payment")) else RText(U("disclosed_after_window_closed")),
      [KV("first_adjusted_payment_date", DateJ(ev, "first_adjusted_payment_date")), KV("window_start_date", if est then JNull else JStr(IsoOf(earliest))),
       KV("window_variant", JStr(if est then U("estimated_rate_consummation_case") else if fast then U("fast_cycle_25_day_floor") else U("standard_60_120")))]))
}
// Null or missing (no empty-text exception).
predicate Blank2(x: Opt<J>) { x.None? || x.v.JNull? }

function ArmInit(ev: J, i: int, rule: seq<int>, tiso: seq<int>, a: Opt<int>, act: Opt<seq<int>>): R {
  var p := Iso(F(ev, "first_adjusted_payment_date"));
  var cons := Iso(F(ev, "consummation_date"));
  if p.None? then NeedRef(i, rule, "first_adjusted_payment_date")
  else if cons.None? then NeedRef(i, rule, "consummation_date")
  else
    var atCons := p.v - cons.v <= 210;
    var earliest := if atCons then cons.v else p.v - 240;
    var latest := if atCons then cons.v else p.v - 210;
    var ok := a.Some? && a.v >= earliest && a.v <= latest;
    Good(Mk(rule, "12 CFR 1026.20(d)", false, tiso, Some(latest), act, if a.None? then Within else if ok then Met else Breached,
      if a.None? || ok then NoKey else if a.v < earliest then RText(U("disclosed_more_than_240_days_before_first_adjusted_payment")) else if atCons then RText(U("not_disclosed_at_consummation")) else RText(U("disclosed_after_window_closed")),
      [KV("first_adjusted_payment_date", DateJ(ev, "first_adjusted_payment_date")), KV("consummation_date", DateJ(ev, "consummation_date")), KV("window_start_date", JStr(IsoOf(earliest))),
       KV("window_variant", JStr(if atCons then U("at_consummation_disclosure_case") else U("standard_210_240")))]))
}

function ObOf(ev: J, i: int): R {
  var rule := Val2(RuleT(ev));
  var t := Val(Iso(F(ev, "trigger_date")));
  var tiso := Txt(F(ev, "trigger_date"));
  var a := ActDay(ev);
  var act := ActText(ev);
  if rule == U("error_acknowledgment") then var due := AddBD(t, 5); Good(Mk(rule, "12 CFR 1024.35(d)", true, tiso, due, act, Classify(due, a), NoKey, [KV("days_allowed", N(5))]))
  else if rule == U("error_investigation") then ErrInv(ev, i, rule, t, tiso, a, act)
  else if rule == U("info_request_acknowledgment") then var due := AddBD(t, 5); Good(Mk(rule, "12 CFR 1024.36(c)", true, tiso, due, act, Classify(due, a), NoKey, [KV("days_allowed", N(5))]))
  else if rule == U("info_request_response") then InfoResp(ev, i, rule, t, tiso, a, act)
  else if rule == U("loss_mit_acknowledgment") then LossAck(ev, i, rule, t, tiso, a, act)
  else if rule == U("loss_mit_evaluation") then LossEval(ev, i, rule, t, tiso, a, act)
  else if rule == U("presale_37day_boundary") then Presale(ev, i, rule, t, tiso, act)
  else if rule == U("foreclosure_referral_120day") then Foreclosure(rule, t, tiso, a, act)
  else if rule == U("no_duplicate_processing") then NoDup(ev, i, rule, tiso, act)
  else if rule == U("fpi_initial_notice") then FpiInit(ev, i, rule, tiso, a, act)
  else if rule == U("fpi_reminder_notice") then FpiRem(ev, i, rule, tiso, a, act)
  else if rule == U("fpi_cancel_refund") then Good(Mk(rule, "12 CFR 1024.37(g)", false, tiso, Some(t + 15), act, Classify(Some(t + 15), a), NoKey, [KV("days_allowed", N(15))]))
  else if rule == U("payment_credit_date_of_receipt") then Good(Mk(rule, "12 CFR 1026.36(c)(1)(i)", false, tiso, Some(t), act, Classify(Some(t), a), NoKey, [KV("crediting_rule", JStr(U("as_of_date_of_receipt")))]))
  else if rule == U("nonconforming_payment_credit") then Good(Mk(rule, "12 CFR 1026.36(c)(1)(iii)", false, tiso, Some(t + 5), act, Classify(Some(t + 5), a), NoKey, [KV("days_after_receipt", N(5))]))
  else if rule == U("payoff_statement") then var due := AddBD(t, 7); Good(Mk(rule, "12 CFR 1026.36(c)(3)", true, tiso, due, act, Classify(due, a), NoKey, [KV("days_allowed", N(7))]))
  else if rule == U("arm_payment_change_notice") then ArmChange(ev, i, rule, tiso, a, act)
  else ArmInit(ev, i, rule, tiso, a, act)
}
function Val2(o: Opt<seq<int>>): seq<int> { if o.Some? then o.v else [] }
function GoodOb(r: R): Ob { if r.Good? then r.ob else Ob([], [], false, false, [], None, None, None, Within, NoKey, []) }

function FirstBadV(E: seq<J>, k: nat): nat decreases |E| - k { if k >= |E| then |E| else if !Valid(E[k]) then k else FirstBadV(E, k + 1) }
function FirstBadP(E: seq<J>, k: nat): nat decreases |E| - k { if k >= |E| then |E| else if ObOf(E[k], k).Bad? then k else FirstBadP(E, k + 1) }
function States(obs: seq<Ob>): seq<St> { seq(|obs|, k requires 0 <= k < |obs| => obs[k].state) }

opaque function Compute(pp: Opt<J>): Out {
  var Eo := Evs(pp);
  if Eo.None? || |Eo.v| == 0 then Refused(U("events_array_missing_or_empty"), [])
  else if |Eo.v| > 32 then Refused(U("events_exceed_bounded_32"), [(U("events_supplied"), N(|Eo.v|)), (U("max_events"), N(32))])
  else
    var E := Eo.v;
    var v := FirstBadV(E, 0);
    if v < |E| then VRef(E[v], v)
    else
      var p := FirstBadP(E, 0);
      if p < |E| then (match ObOf(E[p], p) case Bad(b, x) => Refused(b, x) case Good(_) => Refused([], []))
      else
        var obs := seq(|E|, k requires 0 <= k < |E| => GoodOb(ObOf(E[k], k)));
        var br := multiset(States(obs))[Breached];
        Done(obs, |obs|, br, |obs| > 0, br > 0)
}

// ================================================================ specification helpers
ghost function EvAt(pp: Opt<J>, i: int): J { if Evs(pp).Some? && 0 <= i < |Evs(pp).v| then Evs(pp).v[i] else JNull }
ghost function Tr(ev: J): int { Val(Iso(F(ev, "trigger_date"))) }
ghost function Dt(ev: J, k: string): int { Val(Iso(F(ev, k))) }
// Business days in (a, b].
opaque ghost function CountBD(a: int, b: int): nat decreases b - a { if b <= a then 0 else CountBD(a, b - 1) + (if IsBD(b) then 1 else 0) }
// The first day d in (z, z + 399] that is a business day with exactly n business days in (z, d].
opaque ghost function SearchBD(z: int, n: int, k: int): Opt<int> decreases 400 - k { if k > 399 then None else if IsBD(z + k) && CountBD(z, z + k) == n then Some(z + k) else SearchBD(z, n, k + 1) }
ghost function SpecAddBD(z: int, n: int): Opt<int> { SearchBD(z, n, 1) }
ghost function SCls(d: Opt<int>, a: Opt<int>): St { if a.None? then Within else if a.v > Val(d) then Breached else Met }
ghost predicate FirstInvalid(Eo: Opt<seq<J>>, i: int) { Eo.Some? && 1 <= |Eo.v| <= 32 && 0 <= i < |Eo.v| && (forall j :: 0 <= j < i ==> Valid(Eo.v[j])) && !Valid(Eo.v[i]) }
ghost predicate CatBad(ev: J) { var c := F(ev, "error_category"); !(c.Some? && c.v.JNum? && c.v.r.Floor as real == c.v.r && 1.0 <= c.v.r <= 11.0) }
ghost function MissingDate(ev: J): Opt<seq<int>> {
  var r := Val2(RuleT(ev));
  var sale := F(ev, "foreclosure_sale_date");
  var saleBad := !Blank(sale) && Iso(sale).None?;
  if r == U("error_investigation") then (if !CatBad(ev) && (F(ev, "error_category").v.r == 9.0 || F(ev, "error_category").v.r == 10.0) && saleBad then Some(U("foreclosure_sale_date")) else None)
  else if r == U("loss_mit_acknowledgment") || r == U("loss_mit_evaluation") then (if saleBad then Some(U("foreclosure_sale_date")) else None)
  else if r == U("presale_37day_boundary") then (if Iso(sale).None? then Some(U("foreclosure_sale_date")) else None)
  else if r == U("fpi_initial_notice") || r == U("fpi_reminder_notice") then (if Iso(F(ev, "charge_date")).None? then Some(U("charge_date")) else if r == U("fpi_reminder_notice") && Iso(F(ev, "initial_notice_date")).None? then Some(U("initial_notice_date")) else None)
  else if r == U("arm_payment_change_notice") || r == U("arm_initial_adjustment_notice") then (if Iso(F(ev, "first_adjusted_payment_date")).None? then Some(U("first_adjusted_payment_date")) else if r == U("arm_initial_adjustment_notice") && Iso(F(ev, "consummation_date")).None? then Some(U("consummation_date")) else None)
  else None
}
ghost function OtherBad(ev: J): Opt<(seq<int>, seq<int>)> {
  var r := Val2(RuleT(ev));
  var fq := F(ev, "adjustment_frequency_days");
  var del := F(ev, "continuously_delinquent_since");
  if r == U("error_investigation") && CatBad(ev) then Some((U("invalid_error_category"), U("integer 1-11 (the eleven enumerated categories)")))
  else if r == U("info_request_response") && F(ev, "request_type") != Some(JStr(U("owner_identity"))) && F(ev, "request_type") != Some(JStr(U("other"))) then Some((U("invalid_request_type"), U("owner_identity | other")))
  else if r == U("no_duplicate_processing") && (Iso(F(ev, "prior_complete_application_date")).None? || !(del.Some? && del.v.JBool?)) then Some((U("invalid_no_duplicate_parameters"), U("prior_complete_application_date (ISO) + continuously_delinquent_since (boolean)")))
  else if r == U("arm_payment_change_notice") && Iso(F(ev, "first_adjusted_payment_date")).Some? && fq.Some? && !fq.v.JNull? && !(fq.v.JNum? && fq.v.r.Floor as real == fq.v.r && fq.v.r >= 1.0) then Some((U("invalid_adjustment_frequency"), U("positive integer days")))
  else None
}
ghost function OB0(ev: J): seq<int> { if OtherBad(ev).Some? then OtherBad(ev).v.0 else [] }
ghost function OB1(ev: J): seq<int> { if OtherBad(ev).Some? then OtherBad(ev).v.1 else [] }
ghost predicate PBad(ev: J) { MissingDate(ev).Some? || OtherBad(ev).Some? }
ghost predicate FirstPBad(Eo: Opt<seq<J>>, i: int) { Eo.Some? && 1 <= |Eo.v| <= 32 && (forall j :: 0 <= j < |Eo.v| ==> Valid(Eo.v[j])) && 0 <= i < |Eo.v| && (forall j :: 0 <= j < i ==> !PBad(Eo.v[j])) && PBad(Eo.v[i]) }
ghost predicate AllGood(Eo: Opt<seq<J>>) { Eo.Some? && 1 <= |Eo.v| <= 32 && forall j :: 0 <= j < |Eo.v| ==> Valid(Eo.v[j]) && !PBad(Eo.v[j]) }
opaque ghost predicate RuleIs(pp: Opt<J>, i: int, name: string) { RuleT(EvAt(pp, i)) == Some(U(name)) }
ghost predicate IsRule(o: Out, pp: Opt<J>, i: int, name: string) { o.Done? && 0 <= i < |o.obs| && RuleIs(pp, i, name) }

ghost predicate S_error_acknowledgment(ev: J, b: Ob) { b.dueDay == SpecAddBD(Tr(ev), 5) && b.cite == U("12 CFR 1024.35(d)") && b.bd && b.state == SCls(b.dueDay, ActDay(ev)) && b.reason == NoKey && b.extras == [(U("days_allowed"), N(5))] }
ghost predicate S_info_request_acknowledgment(ev: J, b: Ob) { b.dueDay == SpecAddBD(Tr(ev), 5) && b.cite == U("12 CFR 1024.36(c)") && b.bd && b.state == SCls(b.dueDay, ActDay(ev)) && b.reason == NoKey && b.extras == [(U("days_allowed"), N(5))] }
ghost predicate S_payoff_statement(ev: J, b: Ob) { b.dueDay == SpecAddBD(Tr(ev), 7) && b.cite == U("12 CFR 1026.36(c)(3)") && b.bd && b.state == SCls(b.dueDay, ActDay(ev)) && b.reason == NoKey && b.extras == [(U("days_allowed"), N(7))] }
ghost predicate S_error_investigation(ev: J, b: Ob) { var c := NumV(F(ev, "error_category")); var sale := (c == 9.0 || c == 10.0) && !Blank(F(ev, "foreclosure_sale_date")); var d0 := SpecAddBD(Tr(ev), if c == 6.0 then 7 else 30); var bound := sale && Dt(ev, "foreclosure_sale_date") - 1 < Val(d0); var d1 := if bound then Some(Dt(ev, "foreclosure_sale_date") - 1) else d0; var ext := c != 6.0 && c != 9.0 && c != 10.0 && IsTrue(F(ev, "extension_notice_given")) && SpecAddBD(Val(d1), 15).Some?; b.dueDay == (if ext then SpecAddBD(Val(d1), 15) else d1) && b.bd && b.cite == U(if ext then "12 CFR 1024.35(e)(3)(ii)" else if c == 6.0 then "12 CFR 1024.35(e)(3)(i)(A)" else if c == 9.0 || c == 10.0 then "12 CFR 1024.35(e)(3)(i)(B)" else "12 CFR 1024.35(e)(3)(i)(C)") && b.state == SCls(b.dueDay, ActDay(ev)) && b.reason == NoKey && b.extras == [(U("error_category"), JNum(c)), (U("days_allowed"), N((if c == 6.0 then 7 else 30) + (if ext then 15 else 0))), (U("extension_notice_given"), JBool(IsTrue(F(ev, "extension_notice_given")))), (U("deadline_bound_by_foreclosure_sale"), JBool(bound))] }
ghost predicate S_info_request_response(ev: J, b: Ob) { var owner := F(ev, "request_type") == Some(JStr(U("owner_identity"))); var d0 := SpecAddBD(Tr(ev), if owner then 10 else 30); var ext := !owner && IsTrue(F(ev, "extension_notice_given")) && SpecAddBD(Val(d0), 15).Some?; b.dueDay == (if ext then SpecAddBD(Val(d0), 15) else d0) && b.bd && b.cite == U(if owner then "12 CFR 1024.36(d)(2)(i)(A)" else if ext then "12 CFR 1024.36(d)(2)(ii)" else "12 CFR 1024.36(d)(2)(i)(B)") && b.state == SCls(b.dueDay, ActDay(ev)) && b.reason == NoKey && b.extras == [(U("request_type"), JStr(U(if owner then "owner_identity" else "other"))), (U("days_allowed"), N(if owner then 10 else if ext then 45 else 30)), (U("extension_notice_given"), JBool(IsTrue(F(ev, "extension_notice_given"))))] }
ghost predicate S_loss_mit_acknowledgment(ev: J, b: Ob) { var hasSale := !Blank(F(ev, "foreclosure_sale_date")); var gap := Dt(ev, "foreclosure_sale_date") - Tr(ev); var owed := !hasSale || gap >= 45; b.bd && b.dueDay == (if owed then SpecAddBD(Tr(ev), 5) else None) && b.cite == U(if owed then "12 CFR 1024.41(b)(2)(i)(B)" else "12 CFR 1024.41(b)(2)(i)") && b.state == (if owed then SCls(b.dueDay, ActDay(ev)) else Met) && b.reason == (if owed then NoKey else RText(U("application_received_less_than_45_days_before_sale_no_acknowledgment_duty"))) && b.extras == [(U("obligation_owed"), JBool(owed))] + (if owed then [(U("days_allowed"), N(5))] else []) + [(U("days_before_sale"), if hasSale then N(gap) else JNull)] }
ghost predicate S_loss_mit_evaluation(ev: J, b: Ob) { var hasSale := !Blank(F(ev, "foreclosure_sale_date")); var gap := Dt(ev, "foreclosure_sale_date") - Tr(ev); var owed := !hasSale || gap > 37; !b.bd && b.dueDay == (if owed then Some(Tr(ev) + 30) else None) && b.cite == U("12 CFR 1024.41(c)(1)") && b.state == (if owed then SCls(b.dueDay, ActDay(ev)) else Met) && b.reason == (if owed then NoKey else RText(U("complete_application_37_days_or_less_before_sale_outside_evaluation_duty"))) && b.extras == [(U("obligation_owed"), JBool(owed))] + (if owed then [(U("days_allowed"), N(30))] else []) + [(U("days_before_sale"), if hasSale then N(gap) else JNull)] }
ghost predicate S_presale_37day_boundary(ev: J, b: Ob) { var gap := Dt(ev, "foreclosure_sale_date") - Tr(ev); !b.bd && b.dueDay == None && b.cite == U("12 CFR 1024.41(c)(1); 12 CFR 1024.41(g)") && b.state == (if gap > 37 then Within else Breached) && b.reason == (if gap > 37 then NoKey else RText(U("complete_application_received_37_days_or_less_before_sale_outside_1024_41"))) && b.extras == [(U("boundary_kind"), JStr(U("37_day_presale_threshold"))), (U("days_before_sale"), N(gap)), (U("obligation_owed"), JBool(gap > 37))] }
ghost predicate S_foreclosure_referral_120day(ev: J, b: Ob) { var e := Tr(ev) + 121; var a := ActDay(ev); !b.bd && b.dueDay == Some(e) && b.cite == U("12 CFR 1024.41(f)(1)(i)") && b.state == (if a.None? then Within else if a.v < e then Breached else Met) && b.reason == (if a.None? then RNull else if a.v < e then RText(U("first_notice_or_filing_before_120_day_delinquency_bar_expired")) else NoKey) && b.extras == [(U("boundary_kind"), JStr(U("120_day_pre_foreclosure_bar"))), (U("days_delinquent_required_more_than"), N(120)), (U("earliest_lawful_first_notice_date"), JStr(IsoOf(e)))] }
ghost predicate S_no_duplicate_processing(ev: J, b: Ob) { var dup := F(ev, "continuously_delinquent_since") == Some(JBool(true)); !b.bd && b.dueDay == None && b.cite == U("12 CFR 1024.41(i)") && b.state == (if dup then Met else Within) && b.reason == (if dup then RText(U("prior_complete_application_with_continuous_delinquency_duties_not_re_owed")) else NoKey) && b.extras == [(U("obligation_owed"), JBool(!dup)), (U("prior_complete_application_date"), JStr(Txt(F(ev, "prior_complete_application_date")))), (U("continuously_delinquent_since"), JBool(dup))] }
ghost predicate S_fpi_initial_notice(ev: J, b: Ob) { !b.bd && b.dueDay == Some(Dt(ev, "charge_date") - 45) && b.cite == U("12 CFR 1024.37(c)(1)(i)") && b.state == SCls(b.dueDay, ActDay(ev)) && b.reason == NoKey && b.extras == [(U("charge_date"), JStr(Txt(F(ev, "charge_date")))), (U("days_before_charge_required"), N(45))] }
ghost predicate S_fpi_reminder_notice(ev: J, b: Ob) { var hi := Dt(ev, "charge_date") - 15; var lo := Dt(ev, "initial_notice_date") + 30; var a := ActDay(ev); !b.bd && b.dueDay == Some(hi) && b.cite == U("12 CFR 1024.37(d)(1)") && b.state == (if a.None? then Within else if lo <= a.v <= hi then Met else Breached) && b.reason == (if a.None? || lo <= a.v <= hi then NoKey else if a.v < lo then RText(U("reminder_delivered_less_than_30_days_after_initial_notice")) else RText(U("reminder_delivered_less_than_15_days_before_charge"))) && b.extras == [(U("charge_date"), JStr(Txt(F(ev, "charge_date")))), (U("initial_notice_date"), JStr(Txt(F(ev, "initial_notice_date")))), (U("window_start_date"), JStr(IsoOf(lo))), (U("days_before_charge_required"), N(15))] }
ghost predicate S_fpi_cancel_refund(ev: J, b: Ob) { !b.bd && b.dueDay == Some(Tr(ev) + 15) && b.cite == U("12 CFR 1024.37(g)") && b.state == SCls(b.dueDay, ActDay(ev)) && b.reason == NoKey && b.extras == [(U("days_allowed"), N(15))] }
ghost predicate S_payment_credit_date_of_receipt(ev: J, b: Ob) { !b.bd && b.dueDay == Some(Tr(ev)) && b.cite == U("12 CFR 1026.36(c)(1)(i)") && b.state == SCls(b.dueDay, ActDay(ev)) && b.reason == NoKey && b.extras == [(U("crediting_rule"), JStr(U("as_of_date_of_receipt")))] }
ghost predicate S_nonconforming_payment_credit(ev: J, b: Ob) { !b.bd && b.dueDay == Some(Tr(ev) + 5) && b.cite == U("12 CFR 1026.36(c)(1)(iii)") && b.state == SCls(b.dueDay, ActDay(ev)) && b.reason == NoKey && b.extras == [(U("days_after_receipt"), N(5))] }
ghost predicate S_arm_payment_change_notice(ev: J, b: Ob) { var fq := F(ev, "adjustment_frequency_days"); var est := IsTrue(F(ev, "first_adjustment_within_60_days_of_consummation")) && IsTrue(F(ev, "disclosed_rate_was_estimate")); var fast := (fq.Some? && fq.v.JNum? && fq.v.r <= 60.0) || (IsTrue(F(ev, "originated_before_2015_01_10")) && IsTrue(F(ev, "index_figure_lt_45_days"))); var p := Dt(ev, "first_adjusted_payment_date"); var hi := p - (if est || fast then 25 else 60); var a := ActDay(ev); var ok := a.Some? && a.v <= hi && (est || a.v >= p - 120); !b.bd && b.dueDay == Some(hi) && b.cite == U("12 CFR 1026.20(c)(2)") && b.state == (if a.None? then Within else if ok then Met else Breached) && b.reason == (if a.None? || ok then NoKey else RText(U(if est then "disclosed_less_than_25_days_before_first_adjusted_payment" else if a.v < p - 120 then "disclosed_more_than_120_days_before_first_adjusted_payment" else "disclosed_after_window_closed"))) && b.extras == [(U("first_adjusted_payment_date"), JStr(Txt(F(ev, "first_adjusted_payment_date")))), (U("window_start_date"), if est then JNull else JStr(IsoOf(p - 120))), (U("window_variant"), JStr(U(if est then "estimated_rate_consummation_case" else if fast then "fast_cycle_25_day_floor" else "standard_60_120")))] }
ghost predicate S_arm_initial_adjustment_notice(ev: J, b: Ob) { var p := Dt(ev, "first_adjusted_payment_date"); var c := Dt(ev, "consummation_date"); var atC := p - c <= 210; var lo := if atC then c else p - 240; var hi := if atC then c else p - 210; var a := ActDay(ev); !b.bd && b.dueDay == Some(hi) && b.cite == U("12 CFR 1026.20(d)") && b.state == (if a.None? then Within else if lo <= a.v <= hi then Met else Breached) && b.reason == (if a.None? || lo <= a.v <= hi then NoKey else RText(U(if a.v < lo then "disclosed_more_than_240_days_before_first_adjusted_payment" else if atC then "not_disclosed_at_consummation" else "disclosed_after_window_closed"))) && b.extras == [(U("first_adjusted_payment_date"), JStr(Txt(F(ev, "first_adjusted_payment_date")))), (U("consummation_date"), JStr(Txt(F(ev, "consummation_date")))), (U("window_start_date"), JStr(IsoOf(lo))), (U("window_variant"), JStr(U(if atC then "at_consummation_disclosure_case" else "standard_210_240")))] }
lemma Ob_error_acknowledgment(ev: J, i: int) requires Valid(ev) && !PBad(ev) && RuleT(ev) == Some(U("error_acknowledgment")) ensures S_error_acknowledgment(ev, GoodOb(ObOf(ev, i))) { Distinct(); BDFacts(); }
lemma Ob_info_request_acknowledgment(ev: J, i: int) requires Valid(ev) && !PBad(ev) && RuleT(ev) == Some(U("info_request_acknowledgment")) ensures S_info_request_acknowledgment(ev, GoodOb(ObOf(ev, i))) { Distinct(); BDFacts(); }
lemma Ob_payoff_statement(ev: J, i: int) requires Valid(ev) && !PBad(ev) && RuleT(ev) == Some(U("payoff_statement")) ensures S_payoff_statement(ev, GoodOb(ObOf(ev, i))) { Distinct(); BDFacts(); }
lemma Ob_error_investigation(ev: J, i: int) requires Valid(ev) && !PBad(ev) && RuleT(ev) == Some(U("error_investigation")) ensures S_error_investigation(ev, GoodOb(ObOf(ev, i))) { Distinct(); BDFacts(); }
lemma Ob_info_request_response(ev: J, i: int) requires Valid(ev) && !PBad(ev) && RuleT(ev) == Some(U("info_request_response")) ensures S_info_request_response(ev, GoodOb(ObOf(ev, i))) { Distinct(); BDFacts(); }
lemma Ob_loss_mit_acknowledgment(ev: J, i: int) requires Valid(ev) && !PBad(ev) && RuleT(ev) == Some(U("loss_mit_acknowledgment")) ensures S_loss_mit_acknowledgment(ev, GoodOb(ObOf(ev, i))) { Distinct(); BDFacts(); }
lemma Ob_loss_mit_evaluation(ev: J, i: int) requires Valid(ev) && !PBad(ev) && RuleT(ev) == Some(U("loss_mit_evaluation")) ensures S_loss_mit_evaluation(ev, GoodOb(ObOf(ev, i))) { Distinct(); }
lemma Ob_presale_37day_boundary(ev: J, i: int) requires Valid(ev) && !PBad(ev) && RuleT(ev) == Some(U("presale_37day_boundary")) ensures S_presale_37day_boundary(ev, GoodOb(ObOf(ev, i))) { Distinct(); }
lemma Ob_foreclosure_referral_120day(ev: J, i: int) requires Valid(ev) && !PBad(ev) && RuleT(ev) == Some(U("foreclosure_referral_120day")) ensures S_foreclosure_referral_120day(ev, GoodOb(ObOf(ev, i))) { Distinct(); }
lemma Ob_no_duplicate_processing(ev: J, i: int) requires Valid(ev) && !PBad(ev) && RuleT(ev) == Some(U("no_duplicate_processing")) ensures S_no_duplicate_processing(ev, GoodOb(ObOf(ev, i))) { Distinct(); }
lemma Ob_fpi_initial_notice(ev: J, i: int) requires Valid(ev) && !PBad(ev) && RuleT(ev) == Some(U("fpi_initial_notice")) ensures S_fpi_initial_notice(ev, GoodOb(ObOf(ev, i))) { Distinct(); }
lemma Ob_fpi_reminder_notice(ev: J, i: int) requires Valid(ev) && !PBad(ev) && RuleT(ev) == Some(U("fpi_reminder_notice")) ensures S_fpi_reminder_notice(ev, GoodOb(ObOf(ev, i))) { Distinct(); }
lemma Ob_fpi_cancel_refund(ev: J, i: int) requires Valid(ev) && !PBad(ev) && RuleT(ev) == Some(U("fpi_cancel_refund")) ensures S_fpi_cancel_refund(ev, GoodOb(ObOf(ev, i))) { Distinct(); }
lemma Ob_payment_credit_date_of_receipt(ev: J, i: int) requires Valid(ev) && !PBad(ev) && RuleT(ev) == Some(U("payment_credit_date_of_receipt")) ensures S_payment_credit_date_of_receipt(ev, GoodOb(ObOf(ev, i))) { Distinct(); }
lemma Ob_nonconforming_payment_credit(ev: J, i: int) requires Valid(ev) && !PBad(ev) && RuleT(ev) == Some(U("nonconforming_payment_credit")) ensures S_nonconforming_payment_credit(ev, GoodOb(ObOf(ev, i))) { Distinct(); }
lemma Ob_arm_payment_change_notice(ev: J, i: int) requires Valid(ev) && !PBad(ev) && RuleT(ev) == Some(U("arm_payment_change_notice")) ensures S_arm_payment_change_notice(ev, GoodOb(ObOf(ev, i))) { Distinct(); }
lemma Ob_arm_initial_adjustment_notice(ev: J, i: int) requires Valid(ev) && !PBad(ev) && RuleT(ev) == Some(U("arm_initial_adjustment_notice")) ensures S_arm_initial_adjustment_notice(ev, GoodOb(ObOf(ev, i))) { Distinct(); }
lemma RulesLemma1(pp: Opt<J>)
  ensures forall i :: IsRule(Compute(pp), pp, i, "error_acknowledgment") ==> S_error_acknowledgment(EvAt(pp, i), Compute(pp).obs[i])
  ensures forall i :: IsRule(Compute(pp), pp, i, "info_request_acknowledgment") ==> S_info_request_acknowledgment(EvAt(pp, i), Compute(pp).obs[i])
  ensures forall i :: IsRule(Compute(pp), pp, i, "payoff_statement") ==> S_payoff_statement(EvAt(pp, i), Compute(pp).obs[i])
  ensures forall i :: IsRule(Compute(pp), pp, i, "error_investigation") ==> S_error_investigation(EvAt(pp, i), Compute(pp).obs[i])
  ensures forall i :: IsRule(Compute(pp), pp, i, "info_request_response") ==> S_info_request_response(EvAt(pp, i), Compute(pp).obs[i])
  ensures forall i :: IsRule(Compute(pp), pp, i, "loss_mit_acknowledgment") ==> S_loss_mit_acknowledgment(EvAt(pp, i), Compute(pp).obs[i])
  ensures forall i :: IsRule(Compute(pp), pp, i, "loss_mit_evaluation") ==> S_loss_mit_evaluation(EvAt(pp, i), Compute(pp).obs[i])
  ensures forall i :: IsRule(Compute(pp), pp, i, "presale_37day_boundary") ==> S_presale_37day_boundary(EvAt(pp, i), Compute(pp).obs[i])
  ensures forall i :: IsRule(Compute(pp), pp, i, "foreclosure_referral_120day") ==> S_foreclosure_referral_120day(EvAt(pp, i), Compute(pp).obs[i])
{
  reveal RuleIs();
  if Compute(pp).Done? {
    RefusalLemma(pp); ObsLemma(pp);
    forall i | IsRule(Compute(pp), pp, i, "error_acknowledgment") ensures S_error_acknowledgment(EvAt(pp, i), Compute(pp).obs[i]) { Ob_error_acknowledgment(Evs(pp).v[i], i); }
    forall i | IsRule(Compute(pp), pp, i, "info_request_acknowledgment") ensures S_info_request_acknowledgment(EvAt(pp, i), Compute(pp).obs[i]) { Ob_info_request_acknowledgment(Evs(pp).v[i], i); }
    forall i | IsRule(Compute(pp), pp, i, "payoff_statement") ensures S_payoff_statement(EvAt(pp, i), Compute(pp).obs[i]) { Ob_payoff_statement(Evs(pp).v[i], i); }
    forall i | IsRule(Compute(pp), pp, i, "error_investigation") ensures S_error_investigation(EvAt(pp, i), Compute(pp).obs[i]) { Ob_error_investigation(Evs(pp).v[i], i); }
    forall i | IsRule(Compute(pp), pp, i, "info_request_response") ensures S_info_request_response(EvAt(pp, i), Compute(pp).obs[i]) { Ob_info_request_response(Evs(pp).v[i], i); }
    forall i | IsRule(Compute(pp), pp, i, "loss_mit_acknowledgment") ensures S_loss_mit_acknowledgment(EvAt(pp, i), Compute(pp).obs[i]) { Ob_loss_mit_acknowledgment(Evs(pp).v[i], i); }
    forall i | IsRule(Compute(pp), pp, i, "loss_mit_evaluation") ensures S_loss_mit_evaluation(EvAt(pp, i), Compute(pp).obs[i]) { Ob_loss_mit_evaluation(Evs(pp).v[i], i); }
    forall i | IsRule(Compute(pp), pp, i, "presale_37day_boundary") ensures S_presale_37day_boundary(EvAt(pp, i), Compute(pp).obs[i]) { Ob_presale_37day_boundary(Evs(pp).v[i], i); }
    forall i | IsRule(Compute(pp), pp, i, "foreclosure_referral_120day") ensures S_foreclosure_referral_120day(EvAt(pp, i), Compute(pp).obs[i]) { Ob_foreclosure_referral_120day(Evs(pp).v[i], i); }
  }
}
lemma RulesLemma2(pp: Opt<J>)
  ensures forall i :: IsRule(Compute(pp), pp, i, "no_duplicate_processing") ==> S_no_duplicate_processing(EvAt(pp, i), Compute(pp).obs[i])
  ensures forall i :: IsRule(Compute(pp), pp, i, "fpi_initial_notice") ==> S_fpi_initial_notice(EvAt(pp, i), Compute(pp).obs[i])
  ensures forall i :: IsRule(Compute(pp), pp, i, "fpi_reminder_notice") ==> S_fpi_reminder_notice(EvAt(pp, i), Compute(pp).obs[i])
  ensures forall i :: IsRule(Compute(pp), pp, i, "fpi_cancel_refund") ==> S_fpi_cancel_refund(EvAt(pp, i), Compute(pp).obs[i])
  ensures forall i :: IsRule(Compute(pp), pp, i, "payment_credit_date_of_receipt") ==> S_payment_credit_date_of_receipt(EvAt(pp, i), Compute(pp).obs[i])
  ensures forall i :: IsRule(Compute(pp), pp, i, "nonconforming_payment_credit") ==> S_nonconforming_payment_credit(EvAt(pp, i), Compute(pp).obs[i])
  ensures forall i :: IsRule(Compute(pp), pp, i, "arm_payment_change_notice") ==> S_arm_payment_change_notice(EvAt(pp, i), Compute(pp).obs[i])
  ensures forall i :: IsRule(Compute(pp), pp, i, "arm_initial_adjustment_notice") ==> S_arm_initial_adjustment_notice(EvAt(pp, i), Compute(pp).obs[i])
{
  reveal RuleIs();
  if Compute(pp).Done? {
    RefusalLemma(pp); ObsLemma(pp);
    forall i | IsRule(Compute(pp), pp, i, "no_duplicate_processing") ensures S_no_duplicate_processing(EvAt(pp, i), Compute(pp).obs[i]) { Ob_no_duplicate_processing(Evs(pp).v[i], i); }
    forall i | IsRule(Compute(pp), pp, i, "fpi_initial_notice") ensures S_fpi_initial_notice(EvAt(pp, i), Compute(pp).obs[i]) { Ob_fpi_initial_notice(Evs(pp).v[i], i); }
    forall i | IsRule(Compute(pp), pp, i, "fpi_reminder_notice") ensures S_fpi_reminder_notice(EvAt(pp, i), Compute(pp).obs[i]) { Ob_fpi_reminder_notice(Evs(pp).v[i], i); }
    forall i | IsRule(Compute(pp), pp, i, "fpi_cancel_refund") ensures S_fpi_cancel_refund(EvAt(pp, i), Compute(pp).obs[i]) { Ob_fpi_cancel_refund(Evs(pp).v[i], i); }
    forall i | IsRule(Compute(pp), pp, i, "payment_credit_date_of_receipt") ensures S_payment_credit_date_of_receipt(EvAt(pp, i), Compute(pp).obs[i]) { Ob_payment_credit_date_of_receipt(Evs(pp).v[i], i); }
    forall i | IsRule(Compute(pp), pp, i, "nonconforming_payment_credit") ensures S_nonconforming_payment_credit(EvAt(pp, i), Compute(pp).obs[i]) { Ob_nonconforming_payment_credit(Evs(pp).v[i], i); }
    forall i | IsRule(Compute(pp), pp, i, "arm_payment_change_notice") ensures S_arm_payment_change_notice(EvAt(pp, i), Compute(pp).obs[i]) { Ob_arm_payment_change_notice(Evs(pp).v[i], i); }
    forall i | IsRule(Compute(pp), pp, i, "arm_initial_adjustment_notice") ensures S_arm_initial_adjustment_notice(EvAt(pp, i), Compute(pp).obs[i]) { Ob_arm_initial_adjustment_notice(Evs(pp).v[i], i); }
  }
}

// ================================================================ proofs
lemma Distinct()
  ensures U("error_investigation") != U("loss_mit_evaluation") && U("error_investigation") != U("fpi_reminder_notice") && U("loss_mit_evaluation") != U("fpi_reminder_notice")
  ensures U("info_request_acknowledgment") != U("foreclosure_referral_120day") && U("loss_mit_acknowledgment") != U("no_duplicate_processing") && U("covid_forbearance_request") != U("arm_payment_change_notice")
{
  assert U("error_investigation")[0] != U("loss_mit_evaluation")[0];
  assert U("error_investigation")[0] != U("fpi_reminder_notice")[0];
  assert U("loss_mit_evaluation")[0] != U("fpi_reminder_notice")[0];
  assert U("info_request_acknowledgment")[0] != U("foreclosure_referral_120day")[0];
  assert U("loss_mit_acknowledgment")[0] != U("no_duplicate_processing")[0];
  assert U("covid_forbearance_request")[0] != U("arm_payment_change_notice")[0];
}

lemma CovidNotKnown() ensures U("covid_forbearance_request") !in KnownRules() { Distinct(); }

lemma LoopSpec(t: int, n: int, cur: int, left: int, guard: nat)
  requires n >= 1 && 1 <= guard <= GUARD && cur == t + guard && left >= 0 && left + CountBD(t, cur - 1) == n - 1
  ensures AddBDLoop(cur, left, guard) == SearchBD(t, n, guard)
  decreases GUARD - guard
{
  reveal SearchBD(), CountBD();
  if guard < GUARD {
    assert CountBD(t, cur) == CountBD(t, cur - 1) + (if IsBD(cur) then 1 else 0);
    if !IsBD(cur) { LoopSpec(t, n, cur + 1, left, guard + 1); }
    else if left > 0 { LoopSpec(t, n, cur + 1, left - 1, guard + 1); }
  }
}
lemma AddBDEq(z: int, n: int) requires n >= 1 ensures AddBD(z, n) == SpecAddBD(z, n)
{
  reveal CountBD();
  assert CountBD(z, z) == 0;
  LoopSpec(z, n, z + 1, n - 1, 1);
}
lemma BDFacts() ensures forall z: int, n: int :: n >= 1 ==> AddBD(z, n) == SpecAddBD(z, n)
{
  forall z: int, n: int | n >= 1 ensures AddBD(z, n) == SpecAddBD(z, n) { AddBDEq(z, n); }
}

lemma FBV(E: seq<J>, k: nat) requires k <= |E|
  ensures k <= FirstBadV(E, k) <= |E| && (forall j :: k <= j < FirstBadV(E, k) ==> Valid(E[j])) && (FirstBadV(E, k) < |E| ==> !Valid(E[FirstBadV(E, k)]))
  decreases |E| - k
{ if k < |E| && Valid(E[k]) { FBV(E, k + 1); } }
lemma FBP(E: seq<J>, k: nat) requires k <= |E|
  ensures k <= FirstBadP(E, k) <= |E| && (forall j :: k <= j < FirstBadP(E, k) ==> ObOf(E[j], j).Good?) && (FirstBadP(E, k) < |E| ==> ObOf(E[FirstBadP(E, k)], FirstBadP(E, k)).Bad?)
  decreases |E| - k
{ if k < |E| && ObOf(E[k], k).Good? { FBP(E, k + 1); } }

lemma BadSpec(ev: J, i: int) requires Valid(ev)
  ensures ObOf(ev, i).Bad? <==> PBad(ev)
  ensures PBad(ev) ==> ObOf(ev, i) == (if MissingDate(ev).Some? then Bad(U("missing_or_invalid_required_date_parameter"), [(U("event_index"), N(i)), (U("rule"), JStr(RuleT(ev).v)), (U("parameter"), JStr(MissingDate(ev).v))]) else Bad(OB0(ev), [(U("event_index"), N(i)), (U("rule"), JStr(RuleT(ev).v)), (U("expected"), JStr(OB1(ev)))]))
{
  Distinct();
  var r := RuleT(ev).v;
  if r == U("error_acknowledgment") {} else if r == U("error_investigation") {} else if r == U("info_request_acknowledgment") {} else if r == U("info_request_response") {}
  else if r == U("loss_mit_acknowledgment") {} else if r == U("loss_mit_evaluation") {} else if r == U("presale_37day_boundary") {} else if r == U("foreclosure_referral_120day") {}
  else if r == U("no_duplicate_processing") {} else if r == U("fpi_initial_notice") {} else if r == U("fpi_reminder_notice") {} else if r == U("fpi_cancel_refund") {}
  else if r == U("payment_credit_date_of_receipt") {} else if r == U("nonconforming_payment_credit") {} else if r == U("payoff_statement") {} else if r == U("arm_payment_change_notice") {}
  else { assert r == U("arm_initial_adjustment_notice"); }
}

lemma CommonSpec(ev: J, i: int) requires Valid(ev) && ObOf(ev, i).Good?
  ensures var b := GoodOb(ObOf(ev, i)); b.rule == RuleT(ev).v && b.trigger == Txt(F(ev, "trigger_date")) && b.action == (if Blank(F(ev, "action_date")) then None else Some(Txt(F(ev, "action_date")))) && b.due == (if b.dueDay.Some? then Some(IsoOf(b.dueDay.v)) else None) && b.cal == b.bd
{
  Distinct();
  var r := RuleT(ev).v;
  if r == U("error_acknowledgment") {} else if r == U("error_investigation") {} else if r == U("info_request_acknowledgment") {} else if r == U("info_request_response") {}
  else if r == U("loss_mit_acknowledgment") {} else if r == U("loss_mit_evaluation") {} else if r == U("presale_37day_boundary") {} else if r == U("foreclosure_referral_120day") {}
  else if r == U("no_duplicate_processing") {} else if r == U("fpi_initial_notice") {} else if r == U("fpi_reminder_notice") {} else if r == U("fpi_cancel_refund") {}
  else if r == U("payment_credit_date_of_receipt") {} else if r == U("nonconforming_payment_credit") {} else if r == U("payoff_statement") {} else if r == U("arm_payment_change_notice") {}
  else { assert r == U("arm_initial_adjustment_notice"); }
}

lemma ObsLemma(pp: Opt<J>) requires AllGood(Evs(pp))
  ensures Compute(pp).Done? && |Compute(pp).obs| == |Evs(pp).v| && forall k :: 0 <= k < |Evs(pp).v| ==> ObOf(Evs(pp).v[k], k).Good? && Compute(pp).obs[k] == GoodOb(ObOf(Evs(pp).v[k], k))
{
  reveal Compute();
  var E := Evs(pp).v;
  FBV(E, 0);
  forall k | 0 <= k < |E| ensures ObOf(E[k], k).Good? { BadSpec(E[k], k); }
  FBP(E, 0);
}

lemma RefusalLemma(pp: Opt<J>)
  ensures var o := Compute(pp); Evs(pp).None? || |Evs(pp).v| == 0 ==> o == Refused(U("events_array_missing_or_empty"), [])
  ensures var o := Compute(pp); Evs(pp).Some? && |Evs(pp).v| > 32 ==> o == Refused(U("events_exceed_bounded_32"), [(U("events_supplied"), N(|Evs(pp).v|)), (U("max_events"), N(32))])
  ensures var o := Compute(pp); forall i :: FirstInvalid(Evs(pp), i) && RuleT(EvAt(pp, i)).None? ==> o == Refused(U("unknown_rule_id"), [(U("event_index"), N(i))])
  ensures var o := Compute(pp); forall i :: FirstInvalid(Evs(pp), i) && RuleT(EvAt(pp, i)) == Some(U("covid_forbearance_request")) ==> o == Refused(U("rule_removed_from_regulation_by_2025_interim_final_rule"), [(U("event_index"), N(i)), (U("removed_rule"), JStr(U("covid_forbearance_request (former 12 CFR 1024.39(e), rescinded by 90 FR 20791/20792, effective 2025-07-15)")))])
  ensures var o := Compute(pp); forall i :: FirstInvalid(Evs(pp), i) && RuleT(EvAt(pp, i)).Some? && Val2(RuleT(EvAt(pp, i))) != U("covid_forbearance_request") && Val2(RuleT(EvAt(pp, i))) !in KnownRules() ==> o == Refused(U("unknown_rule_id"), [(U("event_index"), N(i)), (U("rule_supplied"), JStr(Val2(RuleT(EvAt(pp, i)))))])
  ensures var o := Compute(pp); forall i :: FirstInvalid(Evs(pp), i) && RuleT(EvAt(pp, i)).Some? && Val2(RuleT(EvAt(pp, i))) in KnownRules() ==> o == Refused(U("invalid_or_ambiguous_iso_date"), [(U("event_index"), N(i)), (U("rule"), JStr(Val2(RuleT(EvAt(pp, i))))), (U("field"), JStr(if Iso(F(EvAt(pp, i), "trigger_date")).None? then U("trigger_date") else U("action_date"))), (U("expected"), JStr(U("strict YYYY-MM-DD calendar date within 1970-2099")))])
  ensures var o := Compute(pp); forall i :: FirstPBad(Evs(pp), i) && MissingDate(EvAt(pp, i)).Some? ==> o == Refused(U("missing_or_invalid_required_date_parameter"), [(U("event_index"), N(i)), (U("rule"), JStr(Val2(RuleT(EvAt(pp, i))))), (U("parameter"), JStr(MissingDate(EvAt(pp, i)).v))])
  ensures var o := Compute(pp); forall i :: FirstPBad(Evs(pp), i) && MissingDate(EvAt(pp, i)).None? ==> o == Refused(OB0(EvAt(pp, i)), [(U("event_index"), N(i)), (U("rule"), JStr(Val2(RuleT(EvAt(pp, i))))), (U("expected"), JStr(OB1(EvAt(pp, i))))])
  ensures AllGood(Evs(pp)) <==> Compute(pp).Done?
{
  reveal Compute();
  CovidNotKnown();
  var Eo := Evs(pp);
  if Eo.Some? && 1 <= |Eo.v| <= 32 {
    var E := Eo.v;
    FBV(E, 0);
    var v := FirstBadV(E, 0);
    if v < |E| {
      assert forall i :: FirstInvalid(Eo, i) ==> i == v;
      assert !AllGood(Eo);
    } else {
      assert forall i :: !FirstInvalid(Eo, i);
      FBP(E, 0);
      var p := FirstBadP(E, 0);
      forall j | 0 <= j < |E| ensures ObOf(E[j], j).Bad? <==> PBad(E[j]) { BadSpec(E[j], j); }
      if p < |E| {
        BadSpec(E[p], p);
        assert forall i :: FirstPBad(Eo, i) ==> i == p;
        assert !AllGood(Eo);
      } else {
        assert forall i :: !FirstPBad(Eo, i);
      }
    }
  }
}

lemma DoneLemma(pp: Opt<J>)
  ensures AllGood(Evs(pp)) <==> Compute(pp).Done?
  ensures var o := Compute(pp); o.Done? ==> |o.obs| == |Evs(pp).v| && o.computed == |o.obs| && o.refusalFree && o.breached == multiset(States(o.obs))[Breached] && o.review == (o.breached > 0)
  ensures var o := Compute(pp); o.Done? ==> forall i :: 0 <= i < |o.obs| ==> o.obs[i].rule == Val2(RuleT(EvAt(pp, i))) && o.obs[i].trigger == Txt(F(EvAt(pp, i), "trigger_date")) && o.obs[i].action == (if Blank(F(EvAt(pp, i), "action_date")) then None else Some(Txt(F(EvAt(pp, i), "action_date")))) && o.obs[i].due == (if o.obs[i].dueDay.Some? then Some(IsoOf(o.obs[i].dueDay.v)) else None) && o.obs[i].cal == o.obs[i].bd
{
  RefusalLemma(pp);
  if Compute(pp).Done? {
    ObsLemma(pp);
    reveal Compute();
    var E := Evs(pp).v;
    forall i | 0 <= i < |E| ensures var b := Compute(pp).obs[i]; b.rule == Val2(RuleT(EvAt(pp, i))) && b.trigger == Txt(F(EvAt(pp, i), "trigger_date")) && b.action == (if Blank(F(EvAt(pp, i), "action_date")) then None else Some(Txt(F(EvAt(pp, i), "action_date")))) && b.due == (if b.dueDay.Some? then Some(IsoOf(b.dueDay.v)) else None) && b.cal == b.bd
    { CommonSpec(E[i], i); }
  }
}

// ================================================================ witnesses
lemma WitnessDates()
  ensures DaysFromCivil(1970, 1, 1) == 0 && Weekday(0) == 4
  ensures ParseIsoS(U("2024-02-29")) == Some(DaysFromCivil(2024, 2, 29)) && ParseIsoS(U("2026-02-29")) == None && ParseIsoS(U("1969-12-31")) == None
{
  reveal ParseIsoS();
  assert U("2024-02-29") == [50, 48, 50, 52, 45, 48, 50, 45, 50, 57];
  assert U("2026-02-29") == [50, 48, 50, 54, 45, 48, 50, 45, 50, 57];
  assert U("1969-12-31") == [49, 57, 54, 57, 45, 49, 50, 45, 51, 49];
}
lemma WitnessRefusals()
  ensures Compute(Some(JObj([]))) == Refused(U("events_array_missing_or_empty"), [])
  ensures Compute(Some(JObj([(U("events"), JArr([JStr(U("x"))]))]))) == Refused(U("unknown_rule_id"), [(U("event_index"), N(0))])
{
  reveal Compute();
  assert U("events") != [];
  var E := [JStr(U("x"))];
  assert !Valid(E[0]);
  assert FirstBadV(E, 0) == 0;
}

// ================================================================ the twin
method TwinCompute(pp: Opt<J>) returns (o: Out)
  ensures Evs(pp).None? || |Evs(pp).v| == 0 ==> o == Refused(U("events_array_missing_or_empty"), [])
  ensures Evs(pp).Some? && |Evs(pp).v| > 32 ==> o == Refused(U("events_exceed_bounded_32"), [(U("events_supplied"), N(|Evs(pp).v|)), (U("max_events"), N(32))])
  ensures forall i :: FirstInvalid(Evs(pp), i) && RuleT(EvAt(pp, i)).None? ==> o == Refused(U("unknown_rule_id"), [(U("event_index"), N(i))])
  ensures forall i :: FirstInvalid(Evs(pp), i) && RuleT(EvAt(pp, i)) == Some(U("covid_forbearance_request")) ==> o == Refused(U("rule_removed_from_regulation_by_2025_interim_final_rule"), [(U("event_index"), N(i)), (U("removed_rule"), JStr(U("covid_forbearance_request (former 12 CFR 1024.39(e), rescinded by 90 FR 20791/20792, effective 2025-07-15)")))])
  ensures forall i :: FirstInvalid(Evs(pp), i) && RuleT(EvAt(pp, i)).Some? && Val2(RuleT(EvAt(pp, i))) != U("covid_forbearance_request") && Val2(RuleT(EvAt(pp, i))) !in KnownRules() ==> o == Refused(U("unknown_rule_id"), [(U("event_index"), N(i)), (U("rule_supplied"), JStr(Val2(RuleT(EvAt(pp, i)))))])
  ensures forall i :: FirstInvalid(Evs(pp), i) && RuleT(EvAt(pp, i)).Some? && Val2(RuleT(EvAt(pp, i))) in KnownRules() ==> o == Refused(U("invalid_or_ambiguous_iso_date"), [(U("event_index"), N(i)), (U("rule"), JStr(Val2(RuleT(EvAt(pp, i))))), (U("field"), JStr(if Iso(F(EvAt(pp, i), "trigger_date")).None? then U("trigger_date") else U("action_date"))), (U("expected"), JStr(U("strict YYYY-MM-DD calendar date within 1970-2099")))])
  ensures forall i :: FirstPBad(Evs(pp), i) && MissingDate(EvAt(pp, i)).Some? ==> o == Refused(U("missing_or_invalid_required_date_parameter"), [(U("event_index"), N(i)), (U("rule"), JStr(Val2(RuleT(EvAt(pp, i))))), (U("parameter"), JStr(MissingDate(EvAt(pp, i)).v))])
  ensures forall i :: FirstPBad(Evs(pp), i) && MissingDate(EvAt(pp, i)).None? ==> o == Refused(OB0(EvAt(pp, i)), [(U("event_index"), N(i)), (U("rule"), JStr(Val2(RuleT(EvAt(pp, i))))), (U("expected"), JStr(OB1(EvAt(pp, i))))])
  ensures AllGood(Evs(pp)) <==> o.Done?
  ensures o.Done? ==> |o.obs| == |Evs(pp).v| && o.computed == |o.obs| && o.refusalFree && o.breached == multiset(States(o.obs))[Breached] && o.review == (o.breached > 0)
  ensures o.Done? ==> forall i :: 0 <= i < |o.obs| ==> o.obs[i].rule == Val2(RuleT(EvAt(pp, i))) && o.obs[i].trigger == Txt(F(EvAt(pp, i), "trigger_date")) && o.obs[i].action == (if Blank(F(EvAt(pp, i), "action_date")) then None else Some(Txt(F(EvAt(pp, i), "action_date")))) && o.obs[i].due == (if o.obs[i].dueDay.Some? then Some(IsoOf(o.obs[i].dueDay.v)) else None) && o.obs[i].cal == o.obs[i].bd
  ensures forall i :: IsRule(o, pp, i, "error_acknowledgment") ==> o.obs[i].dueDay == SpecAddBD(Tr(EvAt(pp, i)), 5) && o.obs[i].cite == U("12 CFR 1024.35(d)") && o.obs[i].bd && o.obs[i].state == SCls(o.obs[i].dueDay, ActDay(EvAt(pp, i))) && o.obs[i].reason == NoKey && o.obs[i].extras == [(U("days_allowed"), N(5))]
  ensures forall i :: IsRule(o, pp, i, "info_request_acknowledgment") ==> o.obs[i].dueDay == SpecAddBD(Tr(EvAt(pp, i)), 5) && o.obs[i].cite == U("12 CFR 1024.36(c)") && o.obs[i].bd && o.obs[i].state == SCls(o.obs[i].dueDay, ActDay(EvAt(pp, i))) && o.obs[i].reason == NoKey && o.obs[i].extras == [(U("days_allowed"), N(5))]
  ensures forall i :: IsRule(o, pp, i, "payoff_statement") ==> o.obs[i].dueDay == SpecAddBD(Tr(EvAt(pp, i)), 7) && o.obs[i].cite == U("12 CFR 1026.36(c)(3)") && o.obs[i].bd && o.obs[i].state == SCls(o.obs[i].dueDay, ActDay(EvAt(pp, i))) && o.obs[i].reason == NoKey && o.obs[i].extras == [(U("days_allowed"), N(7))]
  ensures forall i :: IsRule(o, pp, i, "error_investigation") ==> var ev := EvAt(pp, i); var c := NumV(F(ev, "error_category")); var sale := (c == 9.0 || c == 10.0) && !Blank(F(ev, "foreclosure_sale_date")); var d0 := SpecAddBD(Tr(ev), if c == 6.0 then 7 else 30); var bound := sale && Dt(ev, "foreclosure_sale_date") - 1 < Val(d0); var d1 := if bound then Some(Dt(ev, "foreclosure_sale_date") - 1) else d0; var ext := c != 6.0 && c != 9.0 && c != 10.0 && IsTrue(F(ev, "extension_notice_given")) && SpecAddBD(Val(d1), 15).Some?; o.obs[i].dueDay == (if ext then SpecAddBD(Val(d1), 15) else d1) && o.obs[i].bd && o.obs[i].cite == U(if ext then "12 CFR 1024.35(e)(3)(ii)" else if c == 6.0 then "12 CFR 1024.35(e)(3)(i)(A)" else if c == 9.0 || c == 10.0 then "12 CFR 1024.35(e)(3)(i)(B)" else "12 CFR 1024.35(e)(3)(i)(C)") && o.obs[i].state == SCls(o.obs[i].dueDay, ActDay(ev)) && o.obs[i].reason == NoKey && o.obs[i].extras == [(U("error_category"), JNum(c)), (U("days_allowed"), N((if c == 6.0 then 7 else 30) + (if ext then 15 else 0))), (U("extension_notice_given"), JBool(IsTrue(F(ev, "extension_notice_given")))), (U("deadline_bound_by_foreclosure_sale"), JBool(bound))]
  ensures forall i :: IsRule(o, pp, i, "info_request_response") ==> var ev := EvAt(pp, i); var owner := F(ev, "request_type") == Some(JStr(U("owner_identity"))); var d0 := SpecAddBD(Tr(ev), if owner then 10 else 30); var ext := !owner && IsTrue(F(ev, "extension_notice_given")) && SpecAddBD(Val(d0), 15).Some?; o.obs[i].dueDay == (if ext then SpecAddBD(Val(d0), 15) else d0) && o.obs[i].bd && o.obs[i].cite == U(if owner then "12 CFR 1024.36(d)(2)(i)(A)" else if ext then "12 CFR 1024.36(d)(2)(ii)" else "12 CFR 1024.36(d)(2)(i)(B)") && o.obs[i].state == SCls(o.obs[i].dueDay, ActDay(ev)) && o.obs[i].reason == NoKey && o.obs[i].extras == [(U("request_type"), JStr(U(if owner then "owner_identity" else "other"))), (U("days_allowed"), N(if owner then 10 else if ext then 45 else 30)), (U("extension_notice_given"), JBool(IsTrue(F(ev, "extension_notice_given"))))]
  ensures forall i :: IsRule(o, pp, i, "loss_mit_acknowledgment") ==> var ev := EvAt(pp, i); var hasSale := !Blank(F(ev, "foreclosure_sale_date")); var gap := Dt(ev, "foreclosure_sale_date") - Tr(ev); var owed := !hasSale || gap >= 45; o.obs[i].bd && o.obs[i].dueDay == (if owed then SpecAddBD(Tr(ev), 5) else None) && o.obs[i].cite == U(if owed then "12 CFR 1024.41(b)(2)(i)(B)" else "12 CFR 1024.41(b)(2)(i)") && o.obs[i].state == (if owed then SCls(o.obs[i].dueDay, ActDay(ev)) else Met) && o.obs[i].reason == (if owed then NoKey else RText(U("application_received_less_than_45_days_before_sale_no_acknowledgment_duty"))) && o.obs[i].extras == [(U("obligation_owed"), JBool(owed))] + (if owed then [(U("days_allowed"), N(5))] else []) + [(U("days_before_sale"), if hasSale then N(gap) else JNull)]
  ensures forall i :: IsRule(o, pp, i, "loss_mit_evaluation") ==> var ev := EvAt(pp, i); var hasSale := !Blank(F(ev, "foreclosure_sale_date")); var gap := Dt(ev, "foreclosure_sale_date") - Tr(ev); var owed := !hasSale || gap > 37; !o.obs[i].bd && o.obs[i].dueDay == (if owed then Some(Tr(ev) + 30) else None) && o.obs[i].cite == U("12 CFR 1024.41(c)(1)") && o.obs[i].state == (if owed then SCls(o.obs[i].dueDay, ActDay(ev)) else Met) && o.obs[i].reason == (if owed then NoKey else RText(U("complete_application_37_days_or_less_before_sale_outside_evaluation_duty"))) && o.obs[i].extras == [(U("obligation_owed"), JBool(owed))] + (if owed then [(U("days_allowed"), N(30))] else []) + [(U("days_before_sale"), if hasSale then N(gap) else JNull)]
  ensures forall i :: IsRule(o, pp, i, "presale_37day_boundary") ==> var ev := EvAt(pp, i); var gap := Dt(ev, "foreclosure_sale_date") - Tr(ev); !o.obs[i].bd && o.obs[i].dueDay == None && o.obs[i].cite == U("12 CFR 1024.41(c)(1); 12 CFR 1024.41(g)") && o.obs[i].state == (if gap > 37 then Within else Breached) && o.obs[i].reason == (if gap > 37 then NoKey else RText(U("complete_application_received_37_days_or_less_before_sale_outside_1024_41"))) && o.obs[i].extras == [(U("boundary_kind"), JStr(U("37_day_presale_threshold"))), (U("days_before_sale"), N(gap)), (U("obligation_owed"), JBool(gap > 37))]
  ensures forall i :: IsRule(o, pp, i, "foreclosure_referral_120day") ==> var ev := EvAt(pp, i); var e := Tr(ev) + 121; var a := ActDay(ev); !o.obs[i].bd && o.obs[i].dueDay == Some(e) && o.obs[i].cite == U("12 CFR 1024.41(f)(1)(i)") && o.obs[i].state == (if a.None? then Within else if a.v < e then Breached else Met) && o.obs[i].reason == (if a.None? then RNull else if a.v < e then RText(U("first_notice_or_filing_before_120_day_delinquency_bar_expired")) else NoKey) && o.obs[i].extras == [(U("boundary_kind"), JStr(U("120_day_pre_foreclosure_bar"))), (U("days_delinquent_required_more_than"), N(120)), (U("earliest_lawful_first_notice_date"), JStr(IsoOf(e)))]
  ensures forall i :: IsRule(o, pp, i, "no_duplicate_processing") ==> var ev := EvAt(pp, i); var dup := F(ev, "continuously_delinquent_since") == Some(JBool(true)); !o.obs[i].bd && o.obs[i].dueDay == None && o.obs[i].cite == U("12 CFR 1024.41(i)") && o.obs[i].state == (if dup then Met else Within) && o.obs[i].reason == (if dup then RText(U("prior_complete_application_with_continuous_delinquency_duties_not_re_owed")) else NoKey) && o.obs[i].extras == [(U("obligation_owed"), JBool(!dup)), (U("prior_complete_application_date"), JStr(Txt(F(ev, "prior_complete_application_date")))), (U("continuously_delinquent_since"), JBool(dup))]
  ensures forall i :: IsRule(o, pp, i, "fpi_initial_notice") ==> var ev := EvAt(pp, i); !o.obs[i].bd && o.obs[i].dueDay == Some(Dt(ev, "charge_date") - 45) && o.obs[i].cite == U("12 CFR 1024.37(c)(1)(i)") && o.obs[i].state == SCls(o.obs[i].dueDay, ActDay(ev)) && o.obs[i].reason == NoKey && o.obs[i].extras == [(U("charge_date"), JStr(Txt(F(ev, "charge_date")))), (U("days_before_charge_required"), N(45))]
  ensures forall i :: IsRule(o, pp, i, "fpi_reminder_notice") ==> var ev := EvAt(pp, i); var hi := Dt(ev, "charge_date") - 15; var lo := Dt(ev, "initial_notice_date") + 30; var a := ActDay(ev); !o.obs[i].bd && o.obs[i].dueDay == Some(hi) && o.obs[i].cite == U("12 CFR 1024.37(d)(1)") && o.obs[i].state == (if a.None? then Within else if lo <= a.v <= hi then Met else Breached) && o.obs[i].reason == (if a.None? || lo <= a.v <= hi then NoKey else if a.v < lo then RText(U("reminder_delivered_less_than_30_days_after_initial_notice")) else RText(U("reminder_delivered_less_than_15_days_before_charge"))) && o.obs[i].extras == [(U("charge_date"), JStr(Txt(F(ev, "charge_date")))), (U("initial_notice_date"), JStr(Txt(F(ev, "initial_notice_date")))), (U("window_start_date"), JStr(IsoOf(lo))), (U("days_before_charge_required"), N(15))]
  ensures forall i :: IsRule(o, pp, i, "fpi_cancel_refund") ==> !o.obs[i].bd && o.obs[i].dueDay == Some(Tr(EvAt(pp, i)) + 15) && o.obs[i].cite == U("12 CFR 1024.37(g)") && o.obs[i].state == SCls(o.obs[i].dueDay, ActDay(EvAt(pp, i))) && o.obs[i].reason == NoKey && o.obs[i].extras == [(U("days_allowed"), N(15))]
  ensures forall i :: IsRule(o, pp, i, "payment_credit_date_of_receipt") ==> !o.obs[i].bd && o.obs[i].dueDay == Some(Tr(EvAt(pp, i))) && o.obs[i].cite == U("12 CFR 1026.36(c)(1)(i)") && o.obs[i].state == SCls(o.obs[i].dueDay, ActDay(EvAt(pp, i))) && o.obs[i].reason == NoKey && o.obs[i].extras == [(U("crediting_rule"), JStr(U("as_of_date_of_receipt")))]
  ensures forall i :: IsRule(o, pp, i, "nonconforming_payment_credit") ==> !o.obs[i].bd && o.obs[i].dueDay == Some(Tr(EvAt(pp, i)) + 5) && o.obs[i].cite == U("12 CFR 1026.36(c)(1)(iii)") && o.obs[i].state == SCls(o.obs[i].dueDay, ActDay(EvAt(pp, i))) && o.obs[i].reason == NoKey && o.obs[i].extras == [(U("days_after_receipt"), N(5))]
  ensures forall i :: IsRule(o, pp, i, "arm_payment_change_notice") ==> var ev := EvAt(pp, i); var fq := F(ev, "adjustment_frequency_days"); var est := IsTrue(F(ev, "first_adjustment_within_60_days_of_consummation")) && IsTrue(F(ev, "disclosed_rate_was_estimate")); var fast := (fq.Some? && fq.v.JNum? && fq.v.r <= 60.0) || (IsTrue(F(ev, "originated_before_2015_01_10")) && IsTrue(F(ev, "index_figure_lt_45_days"))); var p := Dt(ev, "first_adjusted_payment_date"); var hi := p - (if est || fast then 25 else 60); var a := ActDay(ev); var ok := a.Some? && a.v <= hi && (est || a.v >= p - 120); !o.obs[i].bd && o.obs[i].dueDay == Some(hi) && o.obs[i].cite == U("12 CFR 1026.20(c)(2)") && o.obs[i].state == (if a.None? then Within else if ok then Met else Breached) && o.obs[i].reason == (if a.None? || ok then NoKey else RText(U(if est then "disclosed_less_than_25_days_before_first_adjusted_payment" else if a.v < p - 120 then "disclosed_more_than_120_days_before_first_adjusted_payment" else "disclosed_after_window_closed"))) && o.obs[i].extras == [(U("first_adjusted_payment_date"), JStr(Txt(F(ev, "first_adjusted_payment_date")))), (U("window_start_date"), if est then JNull else JStr(IsoOf(p - 120))), (U("window_variant"), JStr(U(if est then "estimated_rate_consummation_case" else if fast then "fast_cycle_25_day_floor" else "standard_60_120")))]
  ensures forall i :: IsRule(o, pp, i, "arm_initial_adjustment_notice") ==> var ev := EvAt(pp, i); var p := Dt(ev, "first_adjusted_payment_date"); var c := Dt(ev, "consummation_date"); var atC := p - c <= 210; var lo := if atC then c else p - 240; var hi := if atC then c else p - 210; var a := ActDay(ev); !o.obs[i].bd && o.obs[i].dueDay == Some(hi) && o.obs[i].cite == U("12 CFR 1026.20(d)") && o.obs[i].state == (if a.None? then Within else if lo <= a.v <= hi then Met else Breached) && o.obs[i].reason == (if a.None? || lo <= a.v <= hi then NoKey else RText(U(if a.v < lo then "disclosed_more_than_240_days_before_first_adjusted_payment" else if atC then "not_disclosed_at_consummation" else "disclosed_after_window_closed"))) && o.obs[i].extras == [(U("first_adjusted_payment_date"), JStr(Txt(F(ev, "first_adjusted_payment_date")))), (U("consummation_date"), JStr(Txt(F(ev, "consummation_date")))), (U("window_start_date"), JStr(IsoOf(lo))), (U("window_variant"), JStr(U(if atC then "at_consummation_disclosure_case" else "standard_210_240")))]
{
  o := Compute(pp);
  RefusalLemma(pp);
  DoneLemma(pp);
  RulesLemma1(pp);
  RulesLemma2(pp);
}

method TwinComputeFull(pp: Opt<J>) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt<J>)
{
  hide *;
  reveal ActDay, Blank, Dt, EvAt, F, IsRule, N, SCls, SpecAddBD, Tr, Txt, U;
  var o := TwinCompute(pp);
  assert Evs(pp).None? || |Evs(pp).v| == 0 ==> o == Refused(U("events_array_missing_or_empty"), []);
  assert Evs(pp).Some? && |Evs(pp).v| > 32 ==> o == Refused(U("events_exceed_bounded_32"), [(U("events_supplied"), N(|Evs(pp).v|)), (U("max_events"), N(32))]);
  assert forall i :: FirstInvalid(Evs(pp), i) && RuleT(EvAt(pp, i)).None? ==> o == Refused(U("unknown_rule_id"), [(U("event_index"), N(i))]);
  assert forall i :: FirstInvalid(Evs(pp), i) && RuleT(EvAt(pp, i)) == Some(U("covid_forbearance_request")) ==> o == Refused(U("rule_removed_from_regulation_by_2025_interim_final_rule"), [(U("event_index"), N(i)), (U("removed_rule"), JStr(U("covid_forbearance_request (former 12 CFR 1024.39(e), rescinded by 90 FR 20791/20792, effective 2025-07-15)")))]);
  assert forall i :: FirstInvalid(Evs(pp), i) && RuleT(EvAt(pp, i)).Some? && Val2(RuleT(EvAt(pp, i))) != U("covid_forbearance_request") && Val2(RuleT(EvAt(pp, i))) !in KnownRules() ==> o == Refused(U("unknown_rule_id"), [(U("event_index"), N(i)), (U("rule_supplied"), JStr(Val2(RuleT(EvAt(pp, i)))))]);
  assert forall i :: FirstInvalid(Evs(pp), i) && RuleT(EvAt(pp, i)).Some? && Val2(RuleT(EvAt(pp, i))) in KnownRules() ==> o == Refused(U("invalid_or_ambiguous_iso_date"), [(U("event_index"), N(i)), (U("rule"), JStr(Val2(RuleT(EvAt(pp, i))))), (U("field"), JStr(if Iso(F(EvAt(pp, i), "trigger_date")).None? then U("trigger_date") else U("action_date"))), (U("expected"), JStr(U("strict YYYY-MM-DD calendar date within 1970-2099")))]);
  assert forall i :: FirstPBad(Evs(pp), i) && MissingDate(EvAt(pp, i)).Some? ==> o == Refused(U("missing_or_invalid_required_date_parameter"), [(U("event_index"), N(i)), (U("rule"), JStr(Val2(RuleT(EvAt(pp, i))))), (U("parameter"), JStr(MissingDate(EvAt(pp, i)).v))]);
  assert forall i :: FirstPBad(Evs(pp), i) && MissingDate(EvAt(pp, i)).None? ==> o == Refused(OB0(EvAt(pp, i)), [(U("event_index"), N(i)), (U("rule"), JStr(Val2(RuleT(EvAt(pp, i))))), (U("expected"), JStr(OB1(EvAt(pp, i))))]);
  assert AllGood(Evs(pp)) <==> o.Done?;
  assert o.Done? ==> |o.obs| == |Evs(pp).v| && o.computed == |o.obs| && o.refusalFree && o.breached == multiset(States(o.obs))[Breached] && o.review == (o.breached > 0);
  assert o.Done? ==> forall i :: 0 <= i < |o.obs| ==> o.obs[i].rule == Val2(RuleT(EvAt(pp, i))) && o.obs[i].trigger == Txt(F(EvAt(pp, i), "trigger_date")) && o.obs[i].action == (if Blank(F(EvAt(pp, i), "action_date")) then None else Some(Txt(F(EvAt(pp, i), "action_date")))) && o.obs[i].due == (if o.obs[i].dueDay.Some? then Some(IsoOf(o.obs[i].dueDay.v)) else None) && o.obs[i].cal == o.obs[i].bd;
  assert forall i :: IsRule(o, pp, i, "error_acknowledgment") ==> o.obs[i].dueDay == SpecAddBD(Tr(EvAt(pp, i)), 5) && o.obs[i].cite == U("12 CFR 1024.35(d)") && o.obs[i].bd && o.obs[i].state == SCls(o.obs[i].dueDay, ActDay(EvAt(pp, i))) && o.obs[i].reason == NoKey && o.obs[i].extras == [(U("days_allowed"), N(5))];
  assert forall i :: IsRule(o, pp, i, "info_request_acknowledgment") ==> o.obs[i].dueDay == SpecAddBD(Tr(EvAt(pp, i)), 5) && o.obs[i].cite == U("12 CFR 1024.36(c)") && o.obs[i].bd && o.obs[i].state == SCls(o.obs[i].dueDay, ActDay(EvAt(pp, i))) && o.obs[i].reason == NoKey && o.obs[i].extras == [(U("days_allowed"), N(5))];
  assert forall i :: IsRule(o, pp, i, "payoff_statement") ==> o.obs[i].dueDay == SpecAddBD(Tr(EvAt(pp, i)), 7) && o.obs[i].cite == U("12 CFR 1026.36(c)(3)") && o.obs[i].bd && o.obs[i].state == SCls(o.obs[i].dueDay, ActDay(EvAt(pp, i))) && o.obs[i].reason == NoKey && o.obs[i].extras == [(U("days_allowed"), N(7))];
  assert forall i :: IsRule(o, pp, i, "error_investigation") ==> var ev := EvAt(pp, i); var c := NumV(F(ev, "error_category")); var sale := (c == 9.0 || c == 10.0) && !Blank(F(ev, "foreclosure_sale_date")); var d0 := SpecAddBD(Tr(ev), if c == 6.0 then 7 else 30); var bound := sale && Dt(ev, "foreclosure_sale_date") - 1 < Val(d0); var d1 := if bound then Some(Dt(ev, "foreclosure_sale_date") - 1) else d0; var ext := c != 6.0 && c != 9.0 && c != 10.0 && IsTrue(F(ev, "extension_notice_given")) && SpecAddBD(Val(d1), 15).Some?; o.obs[i].dueDay == (if ext then SpecAddBD(Val(d1), 15) else d1) && o.obs[i].bd && o.obs[i].cite == U(if ext then "12 CFR 1024.35(e)(3)(ii)" else if c == 6.0 then "12 CFR 1024.35(e)(3)(i)(A)" else if c == 9.0 || c == 10.0 then "12 CFR 1024.35(e)(3)(i)(B)" else "12 CFR 1024.35(e)(3)(i)(C)") && o.obs[i].state == SCls(o.obs[i].dueDay, ActDay(ev)) && o.obs[i].reason == NoKey && o.obs[i].extras == [(U("error_category"), JNum(c)), (U("days_allowed"), N((if c == 6.0 then 7 else 30) + (if ext then 15 else 0))), (U("extension_notice_given"), JBool(IsTrue(F(ev, "extension_notice_given")))), (U("deadline_bound_by_foreclosure_sale"), JBool(bound))];
  assert forall i :: IsRule(o, pp, i, "info_request_response") ==> var ev := EvAt(pp, i); var owner := F(ev, "request_type") == Some(JStr(U("owner_identity"))); var d0 := SpecAddBD(Tr(ev), if owner then 10 else 30); var ext := !owner && IsTrue(F(ev, "extension_notice_given")) && SpecAddBD(Val(d0), 15).Some?; o.obs[i].dueDay == (if ext then SpecAddBD(Val(d0), 15) else d0) && o.obs[i].bd && o.obs[i].cite == U(if owner then "12 CFR 1024.36(d)(2)(i)(A)" else if ext then "12 CFR 1024.36(d)(2)(ii)" else "12 CFR 1024.36(d)(2)(i)(B)") && o.obs[i].state == SCls(o.obs[i].dueDay, ActDay(ev)) && o.obs[i].reason == NoKey && o.obs[i].extras == [(U("request_type"), JStr(U(if owner then "owner_identity" else "other"))), (U("days_allowed"), N(if owner then 10 else if ext then 45 else 30)), (U("extension_notice_given"), JBool(IsTrue(F(ev, "extension_notice_given"))))];
  assert forall i :: IsRule(o, pp, i, "loss_mit_acknowledgment") ==> var ev := EvAt(pp, i); var hasSale := !Blank(F(ev, "foreclosure_sale_date")); var gap := Dt(ev, "foreclosure_sale_date") - Tr(ev); var owed := !hasSale || gap >= 45; o.obs[i].bd && o.obs[i].dueDay == (if owed then SpecAddBD(Tr(ev), 5) else None) && o.obs[i].cite == U(if owed then "12 CFR 1024.41(b)(2)(i)(B)" else "12 CFR 1024.41(b)(2)(i)") && o.obs[i].state == (if owed then SCls(o.obs[i].dueDay, ActDay(ev)) else Met) && o.obs[i].reason == (if owed then NoKey else RText(U("application_received_less_than_45_days_before_sale_no_acknowledgment_duty"))) && o.obs[i].extras == [(U("obligation_owed"), JBool(owed))] + (if owed then [(U("days_allowed"), N(5))] else []) + [(U("days_before_sale"), if hasSale then N(gap) else JNull)];
  assert forall i :: IsRule(o, pp, i, "loss_mit_evaluation") ==> var ev := EvAt(pp, i); var hasSale := !Blank(F(ev, "foreclosure_sale_date")); var gap := Dt(ev, "foreclosure_sale_date") - Tr(ev); var owed := !hasSale || gap > 37; !o.obs[i].bd && o.obs[i].dueDay == (if owed then Some(Tr(ev) + 30) else None) && o.obs[i].cite == U("12 CFR 1024.41(c)(1)") && o.obs[i].state == (if owed then SCls(o.obs[i].dueDay, ActDay(ev)) else Met) && o.obs[i].reason == (if owed then NoKey else RText(U("complete_application_37_days_or_less_before_sale_outside_evaluation_duty"))) && o.obs[i].extras == [(U("obligation_owed"), JBool(owed))] + (if owed then [(U("days_allowed"), N(30))] else []) + [(U("days_before_sale"), if hasSale then N(gap) else JNull)];
  assert forall i :: IsRule(o, pp, i, "presale_37day_boundary") ==> var ev := EvAt(pp, i); var gap := Dt(ev, "foreclosure_sale_date") - Tr(ev); !o.obs[i].bd && o.obs[i].dueDay == None && o.obs[i].cite == U("12 CFR 1024.41(c)(1); 12 CFR 1024.41(g)") && o.obs[i].state == (if gap > 37 then Within else Breached) && o.obs[i].reason == (if gap > 37 then NoKey else RText(U("complete_application_received_37_days_or_less_before_sale_outside_1024_41"))) && o.obs[i].extras == [(U("boundary_kind"), JStr(U("37_day_presale_threshold"))), (U("days_before_sale"), N(gap)), (U("obligation_owed"), JBool(gap > 37))];
  assert forall i :: IsRule(o, pp, i, "foreclosure_referral_120day") ==> var ev := EvAt(pp, i); var e := Tr(ev) + 121; var a := ActDay(ev); !o.obs[i].bd && o.obs[i].dueDay == Some(e) && o.obs[i].cite == U("12 CFR 1024.41(f)(1)(i)") && o.obs[i].state == (if a.None? then Within else if a.v < e then Breached else Met) && o.obs[i].reason == (if a.None? then RNull else if a.v < e then RText(U("first_notice_or_filing_before_120_day_delinquency_bar_expired")) else NoKey) && o.obs[i].extras == [(U("boundary_kind"), JStr(U("120_day_pre_foreclosure_bar"))), (U("days_delinquent_required_more_than"), N(120)), (U("earliest_lawful_first_notice_date"), JStr(IsoOf(e)))];
  assert forall i :: IsRule(o, pp, i, "no_duplicate_processing") ==> var ev := EvAt(pp, i); var dup := F(ev, "continuously_delinquent_since") == Some(JBool(true)); !o.obs[i].bd && o.obs[i].dueDay == None && o.obs[i].cite == U("12 CFR 1024.41(i)") && o.obs[i].state == (if dup then Met else Within) && o.obs[i].reason == (if dup then RText(U("prior_complete_application_with_continuous_delinquency_duties_not_re_owed")) else NoKey) && o.obs[i].extras == [(U("obligation_owed"), JBool(!dup)), (U("prior_complete_application_date"), JStr(Txt(F(ev, "prior_complete_application_date")))), (U("continuously_delinquent_since"), JBool(dup))];
  assert forall i :: IsRule(o, pp, i, "fpi_initial_notice") ==> var ev := EvAt(pp, i); !o.obs[i].bd && o.obs[i].dueDay == Some(Dt(ev, "charge_date") - 45) && o.obs[i].cite == U("12 CFR 1024.37(c)(1)(i)") && o.obs[i].state == SCls(o.obs[i].dueDay, ActDay(ev)) && o.obs[i].reason == NoKey && o.obs[i].extras == [(U("charge_date"), JStr(Txt(F(ev, "charge_date")))), (U("days_before_charge_required"), N(45))];
  assert forall i :: IsRule(o, pp, i, "fpi_reminder_notice") ==> var ev := EvAt(pp, i); var hi := Dt(ev, "charge_date") - 15; var lo := Dt(ev, "initial_notice_date") + 30; var a := ActDay(ev); !o.obs[i].bd && o.obs[i].dueDay == Some(hi) && o.obs[i].cite == U("12 CFR 1024.37(d)(1)") && o.obs[i].state == (if a.None? then Within else if lo <= a.v <= hi then Met else Breached) && o.obs[i].reason == (if a.None? || lo <= a.v <= hi then NoKey else if a.v < lo then RText(U("reminder_delivered_less_than_30_days_after_initial_notice")) else RText(U("reminder_delivered_less_than_15_days_before_charge"))) && o.obs[i].extras == [(U("charge_date"), JStr(Txt(F(ev, "charge_date")))), (U("initial_notice_date"), JStr(Txt(F(ev, "initial_notice_date")))), (U("window_start_date"), JStr(IsoOf(lo))), (U("days_before_charge_required"), N(15))];
  assert forall i :: IsRule(o, pp, i, "fpi_cancel_refund") ==> !o.obs[i].bd && o.obs[i].dueDay == Some(Tr(EvAt(pp, i)) + 15) && o.obs[i].cite == U("12 CFR 1024.37(g)") && o.obs[i].state == SCls(o.obs[i].dueDay, ActDay(EvAt(pp, i))) && o.obs[i].reason == NoKey && o.obs[i].extras == [(U("days_allowed"), N(15))];
  assert forall i :: IsRule(o, pp, i, "payment_credit_date_of_receipt") ==> !o.obs[i].bd && o.obs[i].dueDay == Some(Tr(EvAt(pp, i))) && o.obs[i].cite == U("12 CFR 1026.36(c)(1)(i)") && o.obs[i].state == SCls(o.obs[i].dueDay, ActDay(EvAt(pp, i))) && o.obs[i].reason == NoKey && o.obs[i].extras == [(U("crediting_rule"), JStr(U("as_of_date_of_receipt")))];
  assert forall i :: IsRule(o, pp, i, "nonconforming_payment_credit") ==> !o.obs[i].bd && o.obs[i].dueDay == Some(Tr(EvAt(pp, i)) + 5) && o.obs[i].cite == U("12 CFR 1026.36(c)(1)(iii)") && o.obs[i].state == SCls(o.obs[i].dueDay, ActDay(EvAt(pp, i))) && o.obs[i].reason == NoKey && o.obs[i].extras == [(U("days_after_receipt"), N(5))];
  assert forall i :: IsRule(o, pp, i, "arm_payment_change_notice") ==> var ev := EvAt(pp, i); var fq := F(ev, "adjustment_frequency_days"); var est := IsTrue(F(ev, "first_adjustment_within_60_days_of_consummation")) && IsTrue(F(ev, "disclosed_rate_was_estimate")); var fast := (fq.Some? && fq.v.JNum? && fq.v.r <= 60.0) || (IsTrue(F(ev, "originated_before_2015_01_10")) && IsTrue(F(ev, "index_figure_lt_45_days"))); var p := Dt(ev, "first_adjusted_payment_date"); var hi := p - (if est || fast then 25 else 60); var a := ActDay(ev); var ok := a.Some? && a.v <= hi && (est || a.v >= p - 120); !o.obs[i].bd && o.obs[i].dueDay == Some(hi) && o.obs[i].cite == U("12 CFR 1026.20(c)(2)") && o.obs[i].state == (if a.None? then Within else if ok then Met else Breached) && o.obs[i].reason == (if a.None? || ok then NoKey else RText(U(if est then "disclosed_less_than_25_days_before_first_adjusted_payment" else if a.v < p - 120 then "disclosed_more_than_120_days_before_first_adjusted_payment" else "disclosed_after_window_closed"))) && o.obs[i].extras == [(U("first_adjusted_payment_date"), JStr(Txt(F(ev, "first_adjusted_payment_date")))), (U("window_start_date"), if est then JNull else JStr(IsoOf(p - 120))), (U("window_variant"), JStr(U(if est then "estimated_rate_consummation_case" else if fast then "fast_cycle_25_day_floor" else "standard_60_120")))];
  assert forall i :: IsRule(o, pp, i, "arm_initial_adjustment_notice") ==> var ev := EvAt(pp, i); var p := Dt(ev, "first_adjusted_payment_date"); var c := Dt(ev, "consummation_date"); var atC := p - c <= 210; var lo := if atC then c else p - 240; var hi := if atC then c else p - 210; var a := ActDay(ev); !o.obs[i].bd && o.obs[i].dueDay == Some(hi) && o.obs[i].cite == U("12 CFR 1026.20(d)") && o.obs[i].state == (if a.None? then Within else if lo <= a.v <= hi then Met else Breached) && o.obs[i].reason == (if a.None? || lo <= a.v <= hi then NoKey else RText(U(if a.v < lo then "disclosed_more_than_240_days_before_first_adjusted_payment" else if atC then "not_disclosed_at_consummation" else "disclosed_after_window_closed"))) && o.obs[i].extras == [(U("first_adjusted_payment_date"), JStr(Txt(F(ev, "first_adjusted_payment_date")))), (U("consummation_date"), JStr(Txt(F(ev, "consummation_date")))), (U("window_start_date"), JStr(IsoOf(lo))), (U("window_variant"), JStr(U(if atC then "at_consummation_disclosure_case" else "standard_210_240")))];
}

lemma WitnessDayNumbers()
  ensures DaysFromCivil(2024, 2, 28) == 19781 && DaysFromCivil(2024, 3, 1) == 19783 && DaysFromCivil(2000, 3, 1) == 11017 && DaysFromCivil(2099, 12, 31) == 47481
  ensures ParseIsoS(U("1970-01-01")) == Some(0) && ParseIsoS(U("2099-12-31")) == Some(47481) && ParseIsoS(U("2100-01-01")) == None
{
  reveal ParseIsoS();
  assert U("1970-01-01") == [49, 57, 55, 48, 45, 48, 49, 45, 48, 49];
  assert U("2099-12-31") == [50, 48, 57, 57, 45, 49, 50, 45, 51, 49];
  assert U("2100-01-01") == [50, 49, 48, 48, 45, 48, 49, 45, 48, 49];
}

lemma WitnessIsoText()
  ensures IsoOf(19781) == U("2024-02-28") && IsoOf(0) == U("1970-01-01")
{
  reveal IsoOf();
  assert CivilFromDays(19781) == (2024, 2, 28);
  assert CivilFromDays(0) == (1970, 1, 1);
  assert NatText(2) == [50]; assert NatText(20) == [50, 48]; assert NatText(202) == [50, 48, 50]; assert NatText(2024) == [50, 48, 50, 52];
  assert NatText(1) == [49]; assert NatText(19) == [49, 57]; assert NatText(197) == [49, 57, 55]; assert NatText(1970) == [49, 57, 55, 48];
  assert Pad(2) == [48, 50]; assert NatText(28) == [50, 56]; assert Pad(28) == [50, 56]; assert Pad(1) == [48, 49];
  assert U("2024-02-28") == [50, 48, 50, 52, 45, 48, 50, 45, 50, 56];
  assert U("1970-01-01") == [49, 57, 55, 48, 45, 48, 49, 45, 48, 49];
}
