// Dafny model of compute() for 796-payment-system-mi-pack.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Numbers are exact reals (the exact value of each JSON double); the model computes in exact arithmetic.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MReal = NoReal | AReal(x: real)
datatype MBool = NoBool | ABool(b: bool)
datatype Kpi = Kpi(id: seq<int>, value: MReal, unit: seq<int>, def: seq<int>, reason: MText, target: MReal, meets: MBool)
datatype Detail = DPair(k1: seq<int>, v1: real, k2: seq<int>, v2: real) | DFields(fields: seq<seq<int>>) | DEmpty
datatype DQ = DQ(flag: seq<int>, detail: Detail)
datatype Delta = Delta(id: seq<int>, cur: real, prior: real, abs: real, pct: MReal)
datatype Out = Refused(because: seq<int>, field: MText, allowed: seq<seq<int>>)
  | Completed(profile: seq<int>, period: MPeriod, kpis: seq<Kpi>, dq: seq<DQ>, deltas: seq<Delta>, notes: seq<seq<int>>, nulls: int, review: bool)
datatype MPeriod = NoPeriod | APeriod(start: MText, end: MText)

const MAXSAFE: real := 9007199254740991.0
const PROFILES: seq<seq<int>> := [U("generic"), U("g20_retail"), U("fast_payment_scheme"), U("gov_payments")]
function NatText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
function DecVal(s: seq<int>): int decreases |s| { if |s| == 0 then 0 else DecVal(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48) }
function Find(o: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |o| { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Find(o[1..], k) }
// JavaScript property read: only a plain object has these named members.
function Get(v: Opt, k: seq<int>): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }
predicate IsCount(v: Opt) { v.Some? && v.v.JNum? && v.v.r == v.v.r.Floor as real && v.v.r >= 0.0 }
predicate IsNum(v: Opt) { v.Some? && v.v.JNum? && v.v.r >= 0.0 }
predicate IsNeg(v: Opt) { v.Some? && v.v.JNum? && v.v.r < 0.0 }
predicate IsFin(v: Opt) { v.Some? && v.v.JNum? }
predicate FracBad(v: Opt) { v.Some? && v.v.JNum? && v.v.r != v.v.r.Floor as real }
function Num(v: Opt): real { if v.Some? && v.v.JNum? then v.v.r else 0.0 }
// Math.round: half-up.
function Round(x: real): int { (x + 0.5).Floor }
function Bps(r: real): real { Round(r * 10000.0) as real }
function Pct(r: real): real { Round(r * 10000.0) as real / 100.0 }
// A section read as `x && typeof x === 'object' ? x : {}`: arrays behave as empty here.
function Sec(v: Opt): Opt { if v.Some? && (v.v.JObj? || v.v.JArr?) then v else Some(JObj([])) }
function Truthy(v: J): bool { match v case JNull => false case JBool(b) => b case JNum(r) => r != 0.0 case JStr(s) => |s| > 0 case _ => true }


// The I-JSON scan: depth bound 512, value bound 1,000,000, integers beyond 2^53-1.
datatype SR = Hit(path: seq<int>, because: seq<int>) | Cnt(n: int)
function Scan(v: J, path: seq<int>, depth: int, n: int): SR decreases v, 2 {
  if depth > 512 then Hit(path, U("input_structure_too_deep"))
  else if n + 1 > 1000000 then Hit(path, U("input_too_many_values"))
  else match v
    case JNum(r) => if r == r.Floor as real && (r > MAXSAFE || r < -MAXSAFE) then Hit(path, U("unsafe_integer_in_declared_field")) else Cnt(n + 1)
    case JArr(a) => ScanArr(v, 0, path, depth + 1, n + 1)
    case JObj(o) => ScanObj(v, 0, path, depth + 1, n + 1)
    case _ => Cnt(n + 1)
}
function ScanArr(v: J, i: nat, path: seq<int>, depth: int, n: int): SR requires v.JArr? decreases v, 1, |v.a| - i {
  if i >= |v.a| then Cnt(n) else
  var r := Scan(v.a[i], path + U("[") + NatText(i) + U("]"), depth, n);
  if r.Hit? then r else ScanArr(v, i + 1, path, depth, r.n)
}
function ScanObj(v: J, i: nat, path: seq<int>, depth: int, n: int): SR requires v.JObj? decreases v, 1, |v.o| - i {
  if i >= |v.o| then Cnt(n) else
  var kv := v.o[i];
  assert kv in v.o;
  var r := Scan(kv.1, path + U(".") + kv.0, depth, n);
  if r.Hit? then r else ScanObj(v, i + 1, path, depth, r.n)
}

predicate DateOk(s: seq<int>) {
  |s| == 10 && s[4] == 45 && s[7] == 45 && (forall i :: 0 <= i < 10 && i != 4 && i != 7 ==> 48 <= s[i] <= 57) &&
  var y := DecVal(s[0..4]); var mo := DecVal(s[5..7]); var d := DecVal(s[8..10]);
  var leap := (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;
  1 <= mo <= 12 && d >= 1 && d <= [31, if leap then 29 else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][mo - 1]
}
datatype PV = PNone | PHit(field: seq<int>, because: seq<int>)
function MemberHit(prefix: seq<int>, pv: J, name: seq<int>): PV {
  var m := Get(Some(pv), name);
  if m.None? || m.v.JNull? || m.v == JStr([]) then PNone
  else if !m.v.JStr? then PHit(prefix + U(".") + name, prefix + U("_member_wrong_type"))
  else if !DateOk(m.v.s) then PHit(prefix + U(".") + name, prefix + U("_date_not_a_real_calendar_date"))
  else PNone
}
function PeriodHit(prefix: seq<int>, pv: Opt): PV {
  if pv.None? || pv.v.JNull? then PNone
  else if !pv.v.JObj? then PHit(prefix, prefix + U("_wrong_type"))
  else if MemberHit(prefix, pv.v, U("start")).PHit? then MemberHit(prefix, pv.v, U("start"))
  else MemberHit(prefix, pv.v, U("end"))
}
// The first malformed entry of a list (by_channel or failures).
function BadEntry(es: seq<J>, i: nat, name: seq<int>): MText decreases |es| - i {
  if i >= |es| then NoText
  else var e := es[i]; var at := name + U("[") + NatText(i) + U("]");
  if !e.JObj? then AText(at)
  else if !IsCount(Get(Some(e), U("count"))) then AText(at + U(".count"))
  else if Get(Some(e), U("value")).Some? && !Get(Some(e), U("value")).v.JNull? && !Get(Some(e), U("value")).v.JNum? then AText(at + U(".value"))
  else BadEntry(es, i + 1, name)
}
function ListOf(v: Opt): seq<J> { if v.Some? && v.v.JArr? then v.v.a else [] }
function SumCount(es: seq<J>): real decreases |es| { if |es| == 0 then 0.0 else SumCount(es[..|es| - 1]) + Num(Get(Some(es[|es| - 1]), U("count"))) }
function SumValue(es: seq<J>): real decreases |es| { if |es| == 0 then 0.0 else SumValue(es[..|es| - 1]) + (if IsNum(Get(Some(es[|es| - 1]), U("value"))) then Num(Get(Some(es[|es| - 1]), U("value"))) else 0.0) }
function ChanNegs(es: seq<J>, i: nat): seq<seq<int>> decreases |es| - i {
  if i >= |es| then [] else (if IsNeg(Get(Some(es[i]), U("value"))) then [U("by_channel[") + NatText(i) + U("].value")] else []) + ChanNegs(es, i + 1)
}
function K(id: string, value: MReal, unit: string, def: string, reason: string, target: MReal): Kpi {
  Kpi(U(id), value, U(unit), U(def), if value.NoReal? then AText(U(reason)) else NoText, target, if target.NoReal? || value.NoReal? then NoBool else ABool(value.x >= target.x))
}
// firstStringField: the first listed member that holds text (only a plain object has members).
opaque function FirstString(obj: Opt, fs: seq<string>, i: nat): MText decreases |fs| - i {
  if i >= |fs| then NoText else if Get(obj, U(fs[i])).Some? && Get(obj, U(fs[i])).v.JStr? then AText(U(fs[i])) else FirstString(obj, fs, i + 1)
}
function Norm(pp: Opt): Opt { if pp.Some? && Truthy(pp.v) then pp else Some(JObj([])) }
function Prof(p: Opt): seq<int> { var v := Get(p, U("profile")); if v.Some? && v.v.JStr? then v.v.s else [] }
// A declared member of a section, read as the kernel reads it.
function F(p: Opt, sec: string, k: string): Opt { Get(Sec(Get(p, U(sec))), U(k)) }
function Total(p: Opt): real { Num(F(p, "transactions", "count")) }
function StrHit(p: Opt): MText {
  var sf := FirstString(Get(p, U("transactions")), ["count", "value", "credited_within_1h_count", "credited_within_1bd_count"], 0);
  var sa := FirstString(Get(p, U("availability")), ["scheduled_minutes", "unplanned_downtime_minutes", "incidents"], 0);
  var sfr := FirstString(Get(p, U("fraud")), ["count", "value"], 0);
  var sc := FirstString(Get(p, U("complaints")), ["received", "resolved_within_sla"], 0);
  var sad := FirstString(Get(p, U("adoption")), ["active_users", "eligible_population", "accepting_merchants_or_agencies"], 0);
  var sco := FirstString(Get(p, U("cost")), ["fee_value"], 0);
  var str := FirstString(Get(p, U("transparency")), ["services_disclosing_cost_and_speed", "services_total"], 0);
  if sf.AText? then sf else if sa.AText? then sa else if sfr.AText? then sfr else if sc.AText? then sc else if sad.AText? then sad else if sco.AText? then sco else str
}
function PerHit(p: Opt): PV {
  if PeriodHit(U("period"), Get(p, U("period"))).PHit? then PeriodHit(U("period"), Get(p, U("period"))) else PeriodHit(U("prior_period"), Get(p, U("prior_period")))
}
datatype RR = NoRef | Ref(because: seq<int>, field: MText, allowed: seq<seq<int>>)
// The refusals, in the kernel's order.
opaque function Refusal(p: Opt, offset: int): RR {
  var profile := Get(p, U("profile"));
  if !(profile.Some? && profile.v.JStr? && profile.v.s in PROFILES) then Ref(U("profile_not_in_closed_set"), NoText, PROFILES)
  else if StrHit(p).AText? then Ref(U("identifier_or_free_text_value_in_declared_field"), StrHit(p), [])
  else
  var scan := Scan(p.v, U("policy_parameters"), 1, offset);
  if scan.Hit? then Ref(scan.because, AText(scan.path), [])
  else
  var bc := F(p, "transactions", "by_channel");
  if bc.Some? && !bc.v.JNull? && !bc.v.JArr? then Ref(U("by_channel_not_an_array"), AText(U("transactions.by_channel")), [])
  else if BadEntry(ListOf(bc), 0, U("by_channel")).AText? then Ref(U("malformed_channel_entry"), BadEntry(ListOf(bc), 0, U("by_channel")), [])
  else
  var fl := Get(p, U("failures"));
  if fl.Some? && !fl.v.JNull? && !fl.v.JArr? then Ref(U("failures_not_an_array"), AText(U("failures")), [])
  else if BadEntry(ListOf(fl), 0, U("failures")).AText? then Ref(U("malformed_failure_entry"), BadEntry(ListOf(fl), 0, U("failures")), [])
  else if PerHit(p).PHit? then Ref(PerHit(p).because, AText(PerHit(p).field), [])
  else if !IsCount(F(p, "transactions", "count")) then Ref(U("transactions_count_missing_or_not_nonnegative_integer"), NoText, [])
  else NoRef
}
function Chans(p: Opt): seq<J> { ListOf(F(p, "transactions", "by_channel")) }
opaque function NegF(p: Opt, sec: string, k: string, name: string): seq<seq<int>> { if IsNeg(F(p, sec, k)) then [U(name)] else [] }
function Negs(p: Opt): seq<seq<int>> {
  var chans := Chans(p);
  NegF(p, "transactions", "value", "transactions.value") + NegF(p, "transactions", "credited_within_1h_count", "transactions.credited_within_1h_count") + NegF(p, "transactions", "credited_within_1bd_count", "transactions.credited_within_1bd_count")
    + (if |chans| > 0 then ChanNegs(chans, 0) else [])
    + NegF(p, "availability", "scheduled_minutes", "availability.scheduled_minutes") + NegF(p, "availability", "unplanned_downtime_minutes", "availability.unplanned_downtime_minutes") + NegF(p, "availability", "incidents", "availability.incidents") + NegF(p, "fraud", "count", "fraud.count") + NegF(p, "fraud", "value", "fraud.value")
    + NegF(p, "complaints", "received", "complaints.received") + NegF(p, "complaints", "resolved_within_sla", "complaints.resolved_within_sla") + NegF(p, "adoption", "active_users", "adoption.active_users") + NegF(p, "adoption", "eligible_population", "adoption.eligible_population") + NegF(p, "adoption", "accepting_merchants_or_agencies", "adoption.accepting_merchants_or_agencies")
    + NegF(p, "cost", "fee_value", "cost.fee_value") + NegF(p, "transparency", "services_disclosing_cost_and_speed", "transparency.services_disclosing_cost_and_speed") + NegF(p, "transparency", "services_total", "transparency.services_total")
}
function FracF(p: Opt, k: string, name: string): seq<seq<int>> { if FracBad(F(p, "availability", k)) then [U(name)] else [] }
predicate DownAbove(p: Opt) { var s := F(p, "availability", "scheduled_minutes"); var d := F(p, "availability", "unplanned_downtime_minutes"); IsCount(s) && s.v.r > 0.0 && IsCount(d) && d.v.r > s.v.r }
predicate ResAbove(p: Opt) { var rc := F(p, "complaints", "received"); var rs := F(p, "complaints", "resolved_within_sla"); IsCount(rc) && rc.v.r > 0.0 && IsFin(rs) && rs.v.r > rc.v.r }
predicate ActAbove(p: Opt) { var au := F(p, "adoption", "active_users"); var ep := F(p, "adoption", "eligible_population"); IsCount(au) && IsCount(ep) && ep.v.r > 0.0 && au.v.r > ep.v.r }
predicate DiscAbove(p: Opt) { var sd := F(p, "transparency", "services_disclosing_cost_and_speed"); var st := F(p, "transparency", "services_total"); IsCount(sd) && IsCount(st) && st.v.r > 0.0 && sd.v.r > st.v.r }
function Pair(flag: string, k1: string, v1: real, k2: string, v2: real): DQ { DQ(U(flag), DPair(U(k1), v1, U(k2), v2)) }
// Data quality, the part that does not depend on the prior period, in the kernel's order.
opaque function DqCh(p: Opt): seq<DQ> {
  var chans := Chans(p); var total := Total(p); var tv := F(p, "transactions", "value");
  var c1h := F(p, "transactions", "credited_within_1h_count"); var c1bd := F(p, "transactions", "credited_within_1bd_count");
  var negs := Negs(p);
  var fracs := FracF(p, "scheduled_minutes", "availability.scheduled_minutes") + FracF(p, "unplanned_downtime_minutes", "availability.unplanned_downtime_minutes") + FracF(p, "incidents", "availability.incidents");
  var s := F(p, "availability", "scheduled_minutes"); var d := F(p, "availability", "unplanned_downtime_minutes");
  var rc := F(p, "complaints", "received"); var rs := F(p, "complaints", "resolved_within_sla");
  var au := F(p, "adoption", "active_users"); var ep := F(p, "adoption", "eligible_population");
  var sd := F(p, "transparency", "services_disclosing_cost_and_speed"); var st := F(p, "transparency", "services_total");
  (if |chans| > 0 && SumCount(chans) != total then [Pair("CHANNEL_COUNT_TOTALS_MISMATCH", "channel_sum", SumCount(chans), "declared_total", total)] else [])
  + (if |chans| > 0 && IsNum(tv) && (if SumValue(chans) >= tv.v.r then SumValue(chans) - tv.v.r else tv.v.r - SumValue(chans)) > 1.0 / 1000000000.0 then [Pair("CHANNEL_VALUE_TOTALS_MISMATCH", "channel_sum", SumValue(chans), "declared_total", tv.v.r)] else [])
  + (if IsCount(c1h) && c1h.v.r > total then [Pair("CREDITED_WITHIN_1H_ABOVE_TOTAL", "credited_within_1h_count", c1h.v.r, "declared_total", total)] else [])
  + (if IsCount(c1bd) && c1bd.v.r > total then [Pair("CREDITED_WITHIN_1BD_ABOVE_TOTAL", "credited_within_1bd_count", c1bd.v.r, "declared_total", total)] else [])
}
opaque function DqNeg(p: Opt): seq<DQ> {
  var chans := Chans(p); var total := Total(p); var tv := F(p, "transactions", "value");
  var c1h := F(p, "transactions", "credited_within_1h_count"); var c1bd := F(p, "transactions", "credited_within_1bd_count");
  var negs := Negs(p);
  var fracs := FracF(p, "scheduled_minutes", "availability.scheduled_minutes") + FracF(p, "unplanned_downtime_minutes", "availability.unplanned_downtime_minutes") + FracF(p, "incidents", "availability.incidents");
  var s := F(p, "availability", "scheduled_minutes"); var d := F(p, "availability", "unplanned_downtime_minutes");
  var rc := F(p, "complaints", "received"); var rs := F(p, "complaints", "resolved_within_sla");
  var au := F(p, "adoption", "active_users"); var ep := F(p, "adoption", "eligible_population");
  var sd := F(p, "transparency", "services_disclosing_cost_and_speed"); var st := F(p, "transparency", "services_total");
  (if |negs| > 0 then [DQ(U("NEGATIVE_DECLARED_VALUE"), DFields(negs))] else [])
  + (if |fracs| > 0 then [DQ(U("FRACTIONAL_DECLARED_COUNT"), DFields(fracs))] else [])
}
opaque function DqRel(p: Opt): seq<DQ> {
  var chans := Chans(p); var total := Total(p); var tv := F(p, "transactions", "value");
  var c1h := F(p, "transactions", "credited_within_1h_count"); var c1bd := F(p, "transactions", "credited_within_1bd_count");
  var negs := Negs(p);
  var fracs := FracF(p, "scheduled_minutes", "availability.scheduled_minutes") + FracF(p, "unplanned_downtime_minutes", "availability.unplanned_downtime_minutes") + FracF(p, "incidents", "availability.incidents");
  var s := F(p, "availability", "scheduled_minutes"); var d := F(p, "availability", "unplanned_downtime_minutes");
  var rc := F(p, "complaints", "received"); var rs := F(p, "complaints", "resolved_within_sla");
  var au := F(p, "adoption", "active_users"); var ep := F(p, "adoption", "eligible_population");
  var sd := F(p, "transparency", "services_disclosing_cost_and_speed"); var st := F(p, "transparency", "services_total");
  (if DownAbove(p) then [Pair("DOWNTIME_ABOVE_SCHEDULED_MINUTES", "unplanned_downtime_minutes", d.v.r, "scheduled_minutes", s.v.r)] else [])
  + (if ResAbove(p) then [Pair("COMPLAINTS_RESOLVED_ABOVE_RECEIVED", "resolved_within_sla", rs.v.r, "received", rc.v.r)] else [])
  + (if ActAbove(p) then [Pair("ADOPTION_ACTIVE_USERS_ABOVE_ELIGIBLE", "active_users", au.v.r, "eligible_population", ep.v.r)] else [])
  + (if DiscAbove(p) then [Pair("TRANSPARENCY_DISCLOSING_ABOVE_TOTAL", "services_disclosing_cost_and_speed", sd.v.r, "services_total", st.v.r)] else [])
}
function DqAB(p: Opt): seq<DQ> { DqCh(p) + DqNeg(p) + DqRel(p) }
// The eleven KPIs, each null with the first reason that applies.
opaque function K1h(p: Opt): Kpi {
  var c := F(p, "transactions", "credited_within_1h_count"); var total := Total(p);
  var t := if Prof(p) == U("g20_retail") || Prof(p) == U("fast_payment_scheme") then AReal(75.0) else NoReal;
  if IsNeg(c) then K("speed_pct_within_1h", NoReal, "percent", "g20_speed_target+fsb_speed_kpi1", "NEGATIVE_INPUT", t)
  else if !IsCount(c) then K("speed_pct_within_1h", NoReal, "percent", "g20_speed_target+fsb_speed_kpi1", "NOT_DECLARED", t)
  else if total == 0.0 then K("speed_pct_within_1h", NoReal, "percent", "g20_speed_target+fsb_speed_kpi1", "ZERO_DENOMINATOR", t)
  else K("speed_pct_within_1h", AReal(Pct(c.v.r / total)), "percent", "g20_speed_target+fsb_speed_kpi1", "", t)
}
opaque function K1bd(p: Opt): Kpi {
  var c := F(p, "transactions", "credited_within_1bd_count"); var total := Total(p);
  if IsNeg(c) then K("speed_pct_within_1bd", NoReal, "percent", "g20_speed_target+fsb_speed_kpi2", "NEGATIVE_INPUT", NoReal)
  else if !IsCount(c) then K("speed_pct_within_1bd", NoReal, "percent", "g20_speed_target+fsb_speed_kpi2", "NOT_DECLARED", NoReal)
  else if total == 0.0 then K("speed_pct_within_1bd", NoReal, "percent", "g20_speed_target+fsb_speed_kpi2", "ZERO_DENOMINATOR", NoReal)
  else K("speed_pct_within_1bd", AReal(Pct(c.v.r / total)), "percent", "g20_speed_target+fsb_speed_kpi2", "", NoReal)
}
opaque function KCost(p: Opt): Kpi {
  var fee := F(p, "cost", "fee_value"); var tv := F(p, "transactions", "value");
  if IsNeg(fee) then K("cost_avg_fee_bps", NoReal, "bps_of_transaction_value", "fsb_cost_kpi_family_adapted", "NEGATIVE_INPUT", NoReal)
  else if !IsNum(fee) then K("cost_avg_fee_bps", NoReal, "bps_of_transaction_value", "fsb_cost_kpi_family_adapted", "NOT_DECLARED", NoReal)
  else if !IsNum(tv) && !IsNeg(tv) then K("cost_avg_fee_bps", NoReal, "bps_of_transaction_value", "fsb_cost_kpi_family_adapted", "MISSING_DENOMINATOR", NoReal)
  else if tv.v.r == 0.0 then K("cost_avg_fee_bps", NoReal, "bps_of_transaction_value", "fsb_cost_kpi_family_adapted", "ZERO_DENOMINATOR", NoReal)
  else K("cost_avg_fee_bps", AReal(Bps(fee.v.r / tv.v.r)), "bps_of_transaction_value", "fsb_cost_kpi_family_adapted", "", NoReal)
}
opaque function KFail(p: Opt): Kpi {
  var fl := Get(p, U("failures")); var total := Total(p);
  if !(fl.Some? && fl.v.JArr?) then K("failure_rate_bps", NoReal, "bps_of_transactions", "design_convention", "NOT_DECLARED", NoReal)
  else if total == 0.0 then K("failure_rate_bps", NoReal, "bps_of_transactions", "design_convention", "ZERO_DENOMINATOR", NoReal)
  else K("failure_rate_bps", AReal(Bps(SumCount(fl.v.a) / total)), "bps_of_transactions", "design_convention", "", NoReal)
}
opaque function KAv(p: Opt): Kpi {
  var sched := F(p, "availability", "scheduled_minutes"); var down := F(p, "availability", "unplanned_downtime_minutes");
  var t := if Prof(p) == U("fast_payment_scheme") || Prof(p) == U("gov_payments") then AReal(999.0 / 10.0) else NoReal;
  if IsNeg(sched) || IsNeg(down) then K("availability_pct", NoReal, "percent", "pfmi_p17_anchor_design_convention", "NEGATIVE_INPUT", t)
  else if FracBad(sched) || FracBad(down) || DownAbove(p) then K("availability_pct", NoReal, "percent", "pfmi_p17_anchor_design_convention", "IMPOSSIBLE_INPUT", t)
  else if !IsFin(sched) || !IsFin(down) then K("availability_pct", NoReal, "percent", "pfmi_p17_anchor_design_convention", "NOT_DECLARED", t)
  else if sched.v.r == 0.0 then K("availability_pct", NoReal, "percent", "pfmi_p17_anchor_design_convention", "ZERO_DENOMINATOR", t)
  else K("availability_pct", AReal(Pct((sched.v.r - down.v.r) / sched.v.r)), "percent", "pfmi_p17_anchor_design_convention", "", t)
}
opaque function KFr(p: Opt): Kpi {
  var fv := F(p, "fraud", "value"); var tv := F(p, "transactions", "value");
  if IsNeg(fv) then K("fraud_rate_bps", NoReal, "bps_of_transaction_value", "design_convention", "NEGATIVE_INPUT", NoReal)
  else if !IsNum(fv) then K("fraud_rate_bps", NoReal, "bps_of_transaction_value", "design_convention", "NOT_DECLARED", NoReal)
  else if !IsNum(tv) && !IsNeg(tv) then K("fraud_rate_bps", NoReal, "bps_of_transaction_value", "design_convention", "MISSING_DENOMINATOR", NoReal)
  else if tv.v.r == 0.0 then K("fraud_rate_bps", NoReal, "bps_of_transaction_value", "design_convention", "ZERO_DENOMINATOR", NoReal)
  else K("fraud_rate_bps", AReal(Bps(fv.v.r / tv.v.r)), "bps_of_transaction_value", "design_convention", "", NoReal)
}
opaque function KFc(p: Opt): Kpi {
  var fc := F(p, "fraud", "count"); var total := Total(p);
  if IsNeg(fc) then K("fraud_count_share_bps", NoReal, "bps_of_transactions", "design_convention", "NEGATIVE_INPUT", NoReal)
  else if !IsCount(fc) then K("fraud_count_share_bps", NoReal, "bps_of_transactions", "design_convention", "NOT_DECLARED", NoReal)
  else if total == 0.0 then K("fraud_count_share_bps", NoReal, "bps_of_transactions", "design_convention", "ZERO_DENOMINATOR", NoReal)
  else K("fraud_count_share_bps", AReal(Bps(fc.v.r / total)), "bps_of_transactions", "design_convention", "", NoReal)
}
opaque function KCm(p: Opt): Kpi {
  var rcv := F(p, "complaints", "received"); var res := F(p, "complaints", "resolved_within_sla");
  if IsNeg(rcv) || IsNeg(res) then K("complaints_resolution_pct", NoReal, "percent", "design_convention", "NEGATIVE_INPUT", NoReal)
  else if ResAbove(p) then K("complaints_resolution_pct", NoReal, "percent", "design_convention", "IMPOSSIBLE_INPUT", NoReal)
  else if !IsCount(rcv) || !IsFin(res) then K("complaints_resolution_pct", NoReal, "percent", "design_convention", "NOT_DECLARED", NoReal)
  else if rcv.v.r == 0.0 then K("complaints_resolution_pct", NoReal, "percent", "design_convention", "ZERO_DENOMINATOR", NoReal)
  else K("complaints_resolution_pct", AReal(Pct(res.v.r / rcv.v.r)), "percent", "design_convention", "", NoReal)
}
opaque function KAu(p: Opt): Kpi {
  var au := F(p, "adoption", "active_users"); var ep := F(p, "adoption", "eligible_population");
  if IsNeg(au) || IsNeg(ep) then K("adoption_users_per_1000_eligible", NoReal, "users_per_1000_eligible", "fsb_access_kpi_family_adapted", "NEGATIVE_INPUT", NoReal)
  else if ActAbove(p) then K("adoption_users_per_1000_eligible", NoReal, "users_per_1000_eligible", "fsb_access_kpi_family_adapted", "IMPOSSIBLE_INPUT", NoReal)
  else if !IsCount(au) || !IsCount(ep) then K("adoption_users_per_1000_eligible", NoReal, "users_per_1000_eligible", "fsb_access_kpi_family_adapted", "NOT_DECLARED", NoReal)
  else if ep.v.r == 0.0 then K("adoption_users_per_1000_eligible", NoReal, "users_per_1000_eligible", "fsb_access_kpi_family_adapted", "ZERO_DENOMINATOR", NoReal)
  else K("adoption_users_per_1000_eligible", AReal(Pct(au.v.r / ep.v.r * 10.0)), "users_per_1000_eligible", "fsb_access_kpi_family_adapted", "", NoReal)
}
opaque function KLoc(p: Opt): Kpi {
  var am := F(p, "adoption", "accepting_merchants_or_agencies");
  if IsNeg(am) then K("adoption_accepting_locations", NoReal, "locations", "design_convention", "NEGATIVE_INPUT", NoReal)
  else if !IsCount(am) then K("adoption_accepting_locations", NoReal, "locations", "design_convention", "NOT_DECLARED", NoReal)
  else K("adoption_accepting_locations", AReal(am.v.r), "locations", "design_convention", "", NoReal)
}
opaque function KTr(p: Opt): Kpi {
  var sd := F(p, "transparency", "services_disclosing_cost_and_speed"); var st := F(p, "transparency", "services_total");
  if IsNeg(sd) || IsNeg(st) then K("transparency_disclosure_pct", NoReal, "percent", "fsb_transparency_kpi1_adapted", "NEGATIVE_INPUT", NoReal)
  else if DiscAbove(p) then K("transparency_disclosure_pct", NoReal, "percent", "fsb_transparency_kpi1_adapted", "IMPOSSIBLE_INPUT", NoReal)
  else if !IsCount(st) || !IsCount(sd) then K("transparency_disclosure_pct", NoReal, "percent", "fsb_transparency_kpi1_adapted", "NOT_DECLARED", NoReal)
  else if st.v.r == 0.0 then K("transparency_disclosure_pct", NoReal, "percent", "fsb_transparency_kpi1_adapted", "ZERO_DENOMINATOR", NoReal)
  else K("transparency_disclosure_pct", AReal(Pct(sd.v.r / st.v.r)), "percent", "fsb_transparency_kpi1_adapted", "", NoReal)
}
// Sorted by kpi_id.
function Kpis(p: Opt): seq<Kpi> { [KLoc(p), KAu(p), KAv(p), KCm(p), KCost(p), KFail(p), KFc(p), KFr(p), K1bd(p), K1h(p), KTr(p)] }
function Notes(prof: seq<int>): seq<seq<int>> {
  (if prof == U("g20_retail") || prof == U("fast_payment_scheme") then [U("speed_pct_within_1h is compared against the pinned 75-percent-within-one-hour speed target on this profile.")] else [])
  + (if prof == U("generic") then [U("No targets apply on the generic profile; the pinned speed target is profile-keyed and is not claimed for an unspecified scheme.")] else [])
  + (if prof == U("gov_payments") then [U("Government-payments profile: collections and disbursements channels are carried as declared channels; availability is compared against the 99.9-percent reference level, which is a design convention, not a published standard target.")] else [])
  + [U("All figures are computed from declared aggregate counts only; no transaction-level or personal data is accepted."), U("Definition sources for every KPI are carried in each KPI definition_ref and documented on the node page.")]
}
function Period(p: Opt): MPeriod { var per := Get(p, U("period")); if per.Some? && per.v.JObj? then APeriod(TruthyText(Get(per, U("start"))), TruthyText(Get(per, U("end")))) else NoPeriod }
opaque function Core(pp: Opt, offset: int, top: bool): Out decreases if top then 1 else 0 {
  var p := Norm(pp);
  var r := Refusal(p, offset);
  if r.Ref? then Refused(r.because, r.field, r.allowed)
  else
  var kpis := Kpis(p);
  var prior := Get(p, U("prior_period"));
  var hasPrior := prior.Some? && prior.v.JObj?;
  var pr := if hasPrior && top then Core(Some(JObj(PriorObj(Prof(p), prior.v))), 9 - |PriorObj(Prof(p), prior.v)|, false) else Refused([], NoText, []);
  var ok := hasPrior && top && pr.Completed? && |pr.kpis| == 11;
  var deltas := if ok then Deltas(kpis, pr.kpis, 0) else [];
  var dq := DqAB(p) + (if hasPrior && !ok then [DQ(U("PRIOR_PERIOD_NOT_COMPUTABLE"), DEmpty)] else []);
  Completed(Prof(p), Period(p), kpis, dq, deltas, Notes(Prof(p)), Nulls(kpis, 0), |dq| > 0)
}
function {:fuel 12, 13} Nulls(ks: seq<Kpi>, i: nat): int decreases |ks| - i { if i >= |ks| then 0 else (if ks[i].value.NoReal? then 1 else 0) + Nulls(ks, i + 1) }
function TruthyText(v: Opt): MText { if v.Some? && v.v.JStr? && |v.v.s| > 0 then AText(v.v.s) else NoText }
// The prior period's own object, as the kernel builds it: the profile and the eight sections, those present.
function PriorObj(prof: seq<int>, pv: J): seq<(seq<int>, J)> {
  var names := [U("transactions"), U("failures"), U("availability"), U("fraud"), U("complaints"), U("adoption"), U("cost"), U("transparency")];
  [(U("profile"), JStr(prof))] + Present(pv, names, 0)
}
function Present(pv: J, names: seq<seq<int>>, i: nat): seq<(seq<int>, J)> decreases |names| - i {
  if i >= |names| then [] else (if Get(Some(pv), names[i]).Some? then [(names[i], Get(Some(pv), names[i]).v)] else []) + Present(pv, names, i + 1)
}
function Deltas(cur: seq<Kpi>, pri: seq<Kpi>, i: nat): seq<Delta> requires |cur| == |pri| decreases |cur| - i {
  if i >= |cur| then []
  else (if cur[i].value.AReal? && pri[i].value.AReal? then [Delta(cur[i].id, cur[i].value.x, pri[i].value.x, Round((cur[i].value.x - pri[i].value.x) * 100.0) as real / 100.0,
    if pri[i].value.x == 0.0 then NoReal else AReal(Pct((cur[i].value.x - pri[i].value.x) / (if pri[i].value.x < 0.0 then -pri[i].value.x else pri[i].value.x))))] else []) + Deltas(cur, pri, i + 1)
}
function Compute(pp: Opt): Out { Core(pp, 0, true) }

// ---- specification helpers (written apart from the model) ----
ghost function SObj(pp: Opt): Opt { if pp.Some? && Truthy(pp.v) then pp else Some(JObj([])) }
ghost function SM(v: Opt, k: string): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, U(k)) else None }
ghost function SSec(pp: Opt, k: string): Opt { var v := SM(SObj(pp), k); if v.Some? && (v.v.JObj? || v.v.JArr?) then v else None }
ghost function SF(pp: Opt, sec: string, k: string): Opt { SM(SSec(pp, sec), k) }
ghost predicate SCount(v: Opt) { v.Some? && v.v.JNum? && v.v.r.Floor as real == v.v.r && 0.0 <= v.v.r }
ghost predicate SNeg(v: Opt) { v.Some? && v.v.JNum? && v.v.r < 0.0 }
ghost predicate SNonNeg(v: Opt) { v.Some? && v.v.JNum? && !(v.v.r < 0.0) }
ghost predicate SFrac(v: Opt) { v.Some? && v.v.JNum? && v.v.r.Floor as real != v.v.r }
ghost function SN(v: Opt): real { if v.Some? && v.v.JNum? then v.v.r else 0.0 }
// Half-up rounding to a whole number, and the percent and basis-point forms.
ghost function SHalfUp(x: real): int { if x - x.Floor as real < 0.5 then x.Floor else x.Floor + 1 }
ghost function SPct(r: real): real { SHalfUp(10000.0 * r) as real / 100.0 }
ghost function SBps(r: real): real { SHalfUp(10000.0 * r) as real }
ghost function STot(pp: Opt): real { SN(SF(pp, "transactions", "count")) }
ghost function SProf(pp: Opt): seq<int> { var v := SM(SObj(pp), "profile"); if v.Some? && v.v.JStr? then v.v.s else [] }
ghost function STV(pp: Opt): Opt { SF(pp, "transactions", "value") }
ghost function SAbs(x: real): real { if x < 0.0 then -x else x }
ghost function SChans(pp: Opt): seq<J> { var v := SF(pp, "transactions", "by_channel"); if v.Some? && v.v.JArr? then v.v.a else [] }
ghost function SFails(pp: Opt): seq<J> { var v := SM(SObj(pp), "failures"); if v.Some? && v.v.JArr? then v.v.a else [] }
ghost function SPair(flag: string, k1: string, v1: real, k2: string, v2: real): DQ { DQ(U(flag), DPair(U(k1), v1, U(k2), v2)) }

opaque ghost function SStrAt(pp: Opt, fs: seq<(string, string)>, i: nat): MText decreases |fs| - i {
  if i >= |fs| then NoText else var v := SF(pp, fs[i].0, fs[i].1); if v.Some? && v.v.JStr? then AText(U(fs[i].1)) else SStrAt(pp, fs, i + 1)
}
const SSTRS: seq<(string, string)> := [("transactions", "count"), ("transactions", "value"), ("transactions", "credited_within_1h_count"), ("transactions", "credited_within_1bd_count"),
  ("availability", "scheduled_minutes"), ("availability", "unplanned_downtime_minutes"), ("availability", "incidents"), ("fraud", "count"), ("fraud", "value"), ("complaints", "received"), ("complaints", "resolved_within_sla"),
  ("adoption", "active_users"), ("adoption", "eligible_population"), ("adoption", "accepting_merchants_or_agencies"), ("cost", "fee_value"), ("transparency", "services_disclosing_cost_and_speed"), ("transparency", "services_total")]
ghost predicate SNotList(v: Opt) { v.Some? && !v.v.JNull? && !v.v.JArr? }
ghost function SPeriod(pp: Opt): PV { var a := PeriodHit(U("period"), SM(SObj(pp), "period")); if a.PHit? then a else PeriodHit(U("prior_period"), SM(SObj(pp), "prior_period")) }
// The refusal reason, field and allowed profiles, in the kernel's order (NoRef when the input is accepted).
ghost function SRefusal(pp: Opt): RR {
  if !(SProf(pp) in PROFILES) then Ref(U("profile_not_in_closed_set"), NoText, PROFILES)
  else if SStrAt(pp, SSTRS, 0).AText? then Ref(U("identifier_or_free_text_value_in_declared_field"), SStrAt(pp, SSTRS, 0), [])
  else if Scan(SObj(pp).v, U("policy_parameters"), 1, 0).Hit? then Ref(Scan(SObj(pp).v, U("policy_parameters"), 1, 0).because, AText(Scan(SObj(pp).v, U("policy_parameters"), 1, 0).path), [])
  else if SNotList(SF(pp, "transactions", "by_channel")) then Ref(U("by_channel_not_an_array"), AText(U("transactions.by_channel")), [])
  else if BadEntry(SChans(pp), 0, U("by_channel")).AText? then Ref(U("malformed_channel_entry"), BadEntry(SChans(pp), 0, U("by_channel")), [])
  else if SNotList(SM(SObj(pp), "failures")) then Ref(U("failures_not_an_array"), AText(U("failures")), [])
  else if BadEntry(SFails(pp), 0, U("failures")).AText? then Ref(U("malformed_failure_entry"), BadEntry(SFails(pp), 0, U("failures")), [])
  else if SPeriod(pp).PHit? then Ref(SPeriod(pp).because, AText(SPeriod(pp).field), [])
  else if !SCount(SF(pp, "transactions", "count")) then Ref(U("transactions_count_missing_or_not_nonnegative_integer"), NoText, [])
  else NoRef
}
ghost function SSumP(es: seq<J>, k: string, onlyNonNeg: bool): real decreases |es| { if |es| == 0 then 0.0 else SSumP(es[..|es| - 1], k, onlyNonNeg) + (if onlyNonNeg && !SNonNeg(SM(Some(es[|es| - 1]), k)) then 0.0 else SN(SM(Some(es[|es| - 1]), k))) }
ghost function SChanNegs(es: seq<J>, i: nat): seq<seq<int>> decreases |es| - i { if i >= |es| then [] else (if SNeg(SM(Some(es[i]), "value")) then [U("by_channel[") + NatText(i) + U("].value")] else []) + SChanNegs(es, i + 1) }
// The negative declared fields, in the kernel's order.
// A negative declared field, by its name.
opaque ghost function SNegF(pp: Opt, sec: string, k: string, name: string): seq<seq<int>> { if SNeg(SF(pp, sec, k)) then [U(name)] else [] }
ghost function SNegs(pp: Opt): seq<seq<int>> {
  SNegF(pp, "transactions", "value", "transactions.value") + SNegF(pp, "transactions", "credited_within_1h_count", "transactions.credited_within_1h_count") + SNegF(pp, "transactions", "credited_within_1bd_count", "transactions.credited_within_1bd_count")
    + SChanNegs(SChans(pp), 0) + SNegF(pp, "availability", "scheduled_minutes", "availability.scheduled_minutes") + SNegF(pp, "availability", "unplanned_downtime_minutes", "availability.unplanned_downtime_minutes") + SNegF(pp, "availability", "incidents", "availability.incidents") + SNegF(pp, "fraud", "count", "fraud.count") + SNegF(pp, "fraud", "value", "fraud.value") + SNegF(pp, "complaints", "received", "complaints.received") + SNegF(pp, "complaints", "resolved_within_sla", "complaints.resolved_within_sla") + SNegF(pp, "adoption", "active_users", "adoption.active_users") + SNegF(pp, "adoption", "eligible_population", "adoption.eligible_population") + SNegF(pp, "adoption", "accepting_merchants_or_agencies", "adoption.accepting_merchants_or_agencies") + SNegF(pp, "cost", "fee_value", "cost.fee_value") + SNegF(pp, "transparency", "services_disclosing_cost_and_speed", "transparency.services_disclosing_cost_and_speed") + SNegF(pp, "transparency", "services_total", "transparency.services_total")
}
ghost function SDiv(a: real, b: real): real { if b == 0.0 then 0.0 else a / b }
// A KPI as the kernel defines it: null with the first reason that applies (negative, impossible, not declared, missing denominator, zero denominator), else its value; a target is met when the value is at least the target.
ghost function SK(id: string, unit: string, def: string, neg: bool, imp: bool, und: bool, und2: bool, zero: bool, x: real, target: MReal): Kpi {
  var isNull := neg || imp || und || und2 || zero;
  Kpi(U(id), if isNull then NoReal else AReal(x), U(unit), U(def),
    if neg then AText(U("NEGATIVE_INPUT")) else if imp then AText(U("IMPOSSIBLE_INPUT")) else if und then AText(U("NOT_DECLARED")) else if und2 then AText(U("MISSING_DENOMINATOR")) else if zero then AText(U("ZERO_DENOMINATOR")) else NoText,
    target, if target.NoReal? || isNull then NoBool else ABool(!(x < target.x)))
}
ghost predicate SFin(v: Opt) { v.Some? && v.v.JNum? }
ghost function SText(v: Opt): MText { if v.Some? && v.v.JStr? && v.v.s != [] then AText(v.v.s) else NoText }
ghost function SPriorObj(pp: Opt): Opt { var v := SM(SObj(pp), "prior_period"); if v.Some? && v.v.JObj? then v else None }
// The prior period is computed by the same model on the prior period's own sections (the kernel calls itself).
ghost function SPriorOut(pp: Opt): Out requires SPriorObj(pp).Some? { Core(Some(JObj(PriorObj(SProf(pp), SPriorObj(pp).v))), 9 - |PriorObj(SProf(pp), SPriorObj(pp).v)|, false) }
ghost predicate SPriorOk(pp: Opt) { SPriorObj(pp).Some? && SPriorOut(pp).Completed? && |SPriorOut(pp).kpis| == 11 }
ghost function SDeltas(cur: seq<Kpi>, pri: seq<Kpi>): seq<Delta> requires |cur| == |pri| decreases |cur| {
  if |cur| == 0 then [] else
  var c := cur[0].value; var p := pri[0].value;
  (if c.NoReal? || p.NoReal? then [] else [Delta(cur[0].id, c.x, p.x, SHalfUp(100.0 * (c.x - p.x)) as real / 100.0, if p.x == 0.0 then NoReal else AReal(SPct((c.x - p.x) / SAbs(p.x))))]) + SDeltas(cur[1..], pri[1..])
}
ghost function SChanValueOff(pp: Opt): bool { SAbs(SSumP(SChans(pp), "value", true) - SN(STV(pp))) > 0.000000001 }
// Data quality: channel totals and credited counts above the total.
ghost function SDQCh(pp: Opt): seq<DQ> {
  var ch := SChans(pp); var t := STot(pp);
  var c1 := SF(pp, "transactions", "credited_within_1h_count"); var c2 := SF(pp, "transactions", "credited_within_1bd_count");
  var s := SF(pp, "availability", "scheduled_minutes"); var d := SF(pp, "availability", "unplanned_downtime_minutes"); var inc := SF(pp, "availability", "incidents");
  var rc := SF(pp, "complaints", "received"); var rs := SF(pp, "complaints", "resolved_within_sla");
  var au := SF(pp, "adoption", "active_users"); var ep := SF(pp, "adoption", "eligible_population");
  var sd := SF(pp, "transparency", "services_disclosing_cost_and_speed"); var st := SF(pp, "transparency", "services_total");
  var fr := (if SFrac(s) then [U("availability.scheduled_minutes")] else []) + (if SFrac(d) then [U("availability.unplanned_downtime_minutes")] else []) + (if SFrac(inc) then [U("availability.incidents")] else []);
  (if ch != [] && SSumP(ch, "count", false) != t then [SPair("CHANNEL_COUNT_TOTALS_MISMATCH", "channel_sum", SSumP(ch, "count", false), "declared_total", t)] else [])
  + (if ch != [] && SNonNeg(STV(pp)) && SChanValueOff(pp) then [SPair("CHANNEL_VALUE_TOTALS_MISMATCH", "channel_sum", SSumP(ch, "value", true), "declared_total", SN(STV(pp)))] else [])
  + (if SCount(c1) && t < SN(c1) then [SPair("CREDITED_WITHIN_1H_ABOVE_TOTAL", "credited_within_1h_count", SN(c1), "declared_total", t)] else [])
  + (if SCount(c2) && t < SN(c2) then [SPair("CREDITED_WITHIN_1BD_ABOVE_TOTAL", "credited_within_1bd_count", SN(c2), "declared_total", t)] else [])
}
// Data quality: negative and fractional declared values.
ghost function SDQNeg(pp: Opt): seq<DQ> {
  var ch := SChans(pp); var t := STot(pp);
  var c1 := SF(pp, "transactions", "credited_within_1h_count"); var c2 := SF(pp, "transactions", "credited_within_1bd_count");
  var s := SF(pp, "availability", "scheduled_minutes"); var d := SF(pp, "availability", "unplanned_downtime_minutes"); var inc := SF(pp, "availability", "incidents");
  var rc := SF(pp, "complaints", "received"); var rs := SF(pp, "complaints", "resolved_within_sla");
  var au := SF(pp, "adoption", "active_users"); var ep := SF(pp, "adoption", "eligible_population");
  var sd := SF(pp, "transparency", "services_disclosing_cost_and_speed"); var st := SF(pp, "transparency", "services_total");
  var fr := (if SFrac(s) then [U("availability.scheduled_minutes")] else []) + (if SFrac(d) then [U("availability.unplanned_downtime_minutes")] else []) + (if SFrac(inc) then [U("availability.incidents")] else []);
  (if SNegs(pp) != [] then [DQ(U("NEGATIVE_DECLARED_VALUE"), DFields(SNegs(pp)))] else [])
  + (if fr != [] then [DQ(U("FRACTIONAL_DECLARED_COUNT"), DFields(fr))] else [])
}
// Data quality: a part above its whole.
ghost function SDQRel(pp: Opt): seq<DQ> {
  var ch := SChans(pp); var t := STot(pp);
  var c1 := SF(pp, "transactions", "credited_within_1h_count"); var c2 := SF(pp, "transactions", "credited_within_1bd_count");
  var s := SF(pp, "availability", "scheduled_minutes"); var d := SF(pp, "availability", "unplanned_downtime_minutes"); var inc := SF(pp, "availability", "incidents");
  var rc := SF(pp, "complaints", "received"); var rs := SF(pp, "complaints", "resolved_within_sla");
  var au := SF(pp, "adoption", "active_users"); var ep := SF(pp, "adoption", "eligible_population");
  var sd := SF(pp, "transparency", "services_disclosing_cost_and_speed"); var st := SF(pp, "transparency", "services_total");
  var fr := (if SFrac(s) then [U("availability.scheduled_minutes")] else []) + (if SFrac(d) then [U("availability.unplanned_downtime_minutes")] else []) + (if SFrac(inc) then [U("availability.incidents")] else []);
  (if SCount(s) && 0.0 < SN(s) && SCount(d) && SN(s) < SN(d) then [SPair("DOWNTIME_ABOVE_SCHEDULED_MINUTES", "unplanned_downtime_minutes", SN(d), "scheduled_minutes", SN(s))] else [])
  + (if SCount(rc) && 0.0 < SN(rc) && SFin(rs) && SN(rc) < SN(rs) then [SPair("COMPLAINTS_RESOLVED_ABOVE_RECEIVED", "resolved_within_sla", SN(rs), "received", SN(rc))] else [])
  + (if SCount(au) && SCount(ep) && 0.0 < SN(ep) && SN(ep) < SN(au) then [SPair("ADOPTION_ACTIVE_USERS_ABOVE_ELIGIBLE", "active_users", SN(au), "eligible_population", SN(ep))] else [])
  + (if SCount(sd) && SCount(st) && 0.0 < SN(st) && SN(st) < SN(sd) then [SPair("TRANSPARENCY_DISCLOSING_ABOVE_TOTAL", "services_disclosing_cost_and_speed", SN(sd), "services_total", SN(st))] else [])
}
// The data-quality list, in the kernel's order.
ghost function SDQ(pp: Opt): seq<DQ> { SDQCh(pp) + SDQNeg(pp) + SDQRel(pp) + (if SPriorObj(pp).Some? && !SPriorOk(pp) then [DQ(U("PRIOR_PERIOD_NOT_COMPUTABLE"), DEmpty)] else []) }
// ---- Lemmas tying the model's functions to the specification ----
lemma SumsOk(es: seq<J>) ensures SumCount(es) == SSumP(es, "count", false) && SumValue(es) == SSumP(es, "value", true) decreases |es| { if |es| > 0 { SumsOk(es[..|es| - 1]); } }
lemma ChanNegsOk(es: seq<J>, i: nat) ensures ChanNegs(es, i) == SChanNegs(es, i) decreases |es| - i { if i < |es| { ChanNegsOk(es, i + 1); } }
// Witness: 3 of 20,000 is exactly 1.5 basis points, which rounds half up to 2 (0.02 percent); 1 of 20,000 is half a basis point, which rounds to 1; 999 of 1,000 is 99.9 percent.
lemma Witness() ensures SPct(3.0 / 20000.0) == 0.02 && SBps(1.0 / 20000.0) == 1.0 && SPct(999.0 / 1000.0) == 99.9 {}
lemma RoundOk(y: real) ensures Round(y) == SHalfUp(y) {
  var f := y.Floor;
  if y - f as real < 0.5 { assert f as real <= y + 0.5 < f as real + 1.0; } else { assert (f + 1) as real <= y + 0.5 < (f + 1) as real + 1.0; }
}
lemma PctOk(r: real) ensures Pct(r) == SPct(r) && Bps(r) == SBps(r) { RoundOk(r * 10000.0); assert r * 10000.0 == 10000.0 * r; }
lemma StrStep(pp: Opt, i: nat, sec: string, k: string) requires i < |SSTRS| && SSTRS[i] == (sec, k) ensures SStrAt(pp, SSTRS, i) == (var v := Get(Get(Norm(pp), U(sec)), U(k)); if v.Some? && v.v.JStr? then AText(U(k)) else SStrAt(pp, SSTRS, i + 1)) { reveal SStrAt(); }
lemma FSStep(obj: Opt, fs: seq<string>, i: nat) requires i < |fs| ensures FirstString(obj, fs, i) == (if Get(obj, U(fs[i])).Some? && Get(obj, U(fs[i])).v.JStr? then AText(U(fs[i])) else FirstString(obj, fs, i + 1)) { reveal FirstString(); }
lemma StrOk(pp: Opt) ensures StrHit(Norm(pp)) == SStrAt(pp, SSTRS, 0) {
  var p := Norm(pp);
  var fs0: seq<string> := ["count", "value", "credited_within_1h_count", "credited_within_1bd_count"]; var o0 := Get(p, U("transactions"));
  StrStep(pp, 0, "transactions", "count"); FSStep(o0, fs0, 0);
  StrStep(pp, 1, "transactions", "value"); FSStep(o0, fs0, 1);
  StrStep(pp, 2, "transactions", "credited_within_1h_count"); FSStep(o0, fs0, 2);
  StrStep(pp, 3, "transactions", "credited_within_1bd_count"); FSStep(o0, fs0, 3);
  assert FirstString(o0, fs0, 4) == NoText by { reveal FirstString(); }
  assert SStrAt(pp, SSTRS, 0) == (if FirstString(o0, fs0, 0).AText? then FirstString(o0, fs0, 0) else SStrAt(pp, SSTRS, 4));
  var fs4: seq<string> := ["scheduled_minutes", "unplanned_downtime_minutes", "incidents"]; var o4 := Get(p, U("availability"));
  StrStep(pp, 4, "availability", "scheduled_minutes"); FSStep(o4, fs4, 0);
  StrStep(pp, 5, "availability", "unplanned_downtime_minutes"); FSStep(o4, fs4, 1);
  StrStep(pp, 6, "availability", "incidents"); FSStep(o4, fs4, 2);
  assert FirstString(o4, fs4, 3) == NoText by { reveal FirstString(); }
  assert SStrAt(pp, SSTRS, 4) == (if FirstString(o4, fs4, 0).AText? then FirstString(o4, fs4, 0) else SStrAt(pp, SSTRS, 7));
  var fs7: seq<string> := ["count", "value"]; var o7 := Get(p, U("fraud"));
  StrStep(pp, 7, "fraud", "count"); FSStep(o7, fs7, 0);
  StrStep(pp, 8, "fraud", "value"); FSStep(o7, fs7, 1);
  assert FirstString(o7, fs7, 2) == NoText by { reveal FirstString(); }
  assert SStrAt(pp, SSTRS, 7) == (if FirstString(o7, fs7, 0).AText? then FirstString(o7, fs7, 0) else SStrAt(pp, SSTRS, 9));
  var fs9: seq<string> := ["received", "resolved_within_sla"]; var o9 := Get(p, U("complaints"));
  StrStep(pp, 9, "complaints", "received"); FSStep(o9, fs9, 0);
  StrStep(pp, 10, "complaints", "resolved_within_sla"); FSStep(o9, fs9, 1);
  assert FirstString(o9, fs9, 2) == NoText by { reveal FirstString(); }
  assert SStrAt(pp, SSTRS, 9) == (if FirstString(o9, fs9, 0).AText? then FirstString(o9, fs9, 0) else SStrAt(pp, SSTRS, 11));
  var fs11: seq<string> := ["active_users", "eligible_population", "accepting_merchants_or_agencies"]; var o11 := Get(p, U("adoption"));
  StrStep(pp, 11, "adoption", "active_users"); FSStep(o11, fs11, 0);
  StrStep(pp, 12, "adoption", "eligible_population"); FSStep(o11, fs11, 1);
  StrStep(pp, 13, "adoption", "accepting_merchants_or_agencies"); FSStep(o11, fs11, 2);
  assert FirstString(o11, fs11, 3) == NoText by { reveal FirstString(); }
  assert SStrAt(pp, SSTRS, 11) == (if FirstString(o11, fs11, 0).AText? then FirstString(o11, fs11, 0) else SStrAt(pp, SSTRS, 14));
  var fs14: seq<string> := ["fee_value"]; var o14 := Get(p, U("cost"));
  StrStep(pp, 14, "cost", "fee_value"); FSStep(o14, fs14, 0);
  assert FirstString(o14, fs14, 1) == NoText by { reveal FirstString(); }
  assert SStrAt(pp, SSTRS, 14) == (if FirstString(o14, fs14, 0).AText? then FirstString(o14, fs14, 0) else SStrAt(pp, SSTRS, 15));
  var fs15: seq<string> := ["services_disclosing_cost_and_speed", "services_total"]; var o15 := Get(p, U("transparency"));
  StrStep(pp, 15, "transparency", "services_disclosing_cost_and_speed"); FSStep(o15, fs15, 0);
  StrStep(pp, 16, "transparency", "services_total"); FSStep(o15, fs15, 1);
  assert FirstString(o15, fs15, 2) == NoText by { reveal FirstString(); }
  assert SStrAt(pp, SSTRS, 15) == (if FirstString(o15, fs15, 0).AText? then FirstString(o15, fs15, 0) else SStrAt(pp, SSTRS, 17));
  assert SStrAt(pp, SSTRS, 17) == NoText by { reveal SStrAt(); }
}
lemma CoreShape(pp: Opt)
  ensures Compute(pp).Refused? <==> Refusal(Norm(pp), 0).Ref?
  ensures Compute(pp).Refused? ==> Compute(pp).because == Refusal(Norm(pp), 0).because && Compute(pp).field == Refusal(Norm(pp), 0).field && Compute(pp).allowed == Refusal(Norm(pp), 0).allowed
  ensures Compute(pp).Completed? ==> var o := Compute(pp); var p := Norm(pp); o.profile == Prof(p) && o.period == Period(p) && o.kpis == Kpis(p) && o.notes == Notes(Prof(p)) && o.nulls == Nulls(Kpis(p), 0) && o.review == (o.dq != []) && o.dq == DqAB(p) + (if SPriorObj(pp).Some? && !SPriorOk(pp) then [DQ(U("PRIOR_PERIOD_NOT_COMPUTABLE"), DEmpty)] else []) && o.deltas == (if SPriorOk(pp) then Deltas(Kpis(p), SPriorOut(pp).kpis, 0) else [])
{ reveal Core(); }
lemma RefOk(pp: Opt) ensures Refusal(Norm(pp), 0) == SRefusal(pp) { reveal Refusal(); StrOk(pp); }
lemma DqChOk(pp: Opt) ensures SDQCh(pp) == DqCh(Norm(pp)) { reveal DqCh(); SumsOk(SChans(pp)); }
lemma NegFOk(pp: Opt, sec: string, k: string, name: string) ensures SNegF(pp, sec, k, name) == NegF(Norm(pp), sec, k, name) { reveal SNegF(), NegF(); }
lemma NegsOk(pp: Opt) ensures SNegs(pp) == Negs(Norm(pp)) {
  ChanNegsOk(SChans(pp), 0);
  forall sec: string, k: string, name: string ensures SNegF(pp, sec, k, name) == NegF(Norm(pp), sec, k, name) { NegFOk(pp, sec, k, name); }
}
lemma DqNegOk(pp: Opt) ensures SDQNeg(pp) == DqNeg(Norm(pp)) { reveal DqNeg(); NegsOk(pp); }
lemma DqRelOk(pp: Opt) ensures SDQRel(pp) == DqRel(Norm(pp)) { reveal DqRel(); }
lemma DqOk(pp: Opt) ensures SDQ(pp) == DqAB(Norm(pp)) + (if SPriorObj(pp).Some? && !SPriorOk(pp) then [DQ(U("PRIOR_PERIOD_NOT_COMPUTABLE"), DEmpty)] else []) {
  DqChOk(pp); DqNegOk(pp); DqRelOk(pp);
}
lemma DeltasOk(cur: seq<Kpi>, pri: seq<Kpi>, i: nat) requires |cur| == |pri| && i <= |cur| ensures Deltas(cur, pri, i) == SDeltas(cur[i..], pri[i..]) decreases |cur| - i {
  if i < |cur| {
    DeltasOk(cur, pri, i + 1);
    assert cur[i..][0] == cur[i] && pri[i..][0] == pri[i] && cur[i..][1..] == cur[i + 1..] && pri[i..][1..] == pri[i + 1..];
    if cur[i].value.AReal? && pri[i].value.AReal? {
      var c := cur[i].value.x; var q := pri[i].value.x;
      RoundOk((c - q) * 100.0); assert (c - q) * 100.0 == 100.0 * (c - q);
      if q != 0.0 { PctOk((c - q) / SAbs(q)); }
    }
  }
}

lemma KLocOk(pp: Opt) ensures KLoc(Norm(pp)) == SK("adoption_accepting_locations", "locations", "design_convention", SNeg(SF(pp, "adoption", "accepting_merchants_or_agencies")), false, !SCount(SF(pp, "adoption", "accepting_merchants_or_agencies")), false, false, SN(SF(pp, "adoption", "accepting_merchants_or_agencies")), NoReal) { reveal KLoc(); }
lemma KAuOk(pp: Opt) ensures KAu(Norm(pp)) == SK("adoption_users_per_1000_eligible", "users_per_1000_eligible", "fsb_access_kpi_family_adapted", SNeg(SF(pp, "adoption", "active_users")) || SNeg(SF(pp, "adoption", "eligible_population")), SCount(SF(pp, "adoption", "active_users")) && SCount(SF(pp, "adoption", "eligible_population")) && 0.0 < SN(SF(pp, "adoption", "eligible_population")) && SN(SF(pp, "adoption", "eligible_population")) < SN(SF(pp, "adoption", "active_users")), !SCount(SF(pp, "adoption", "active_users")) || !SCount(SF(pp, "adoption", "eligible_population")), false, SN(SF(pp, "adoption", "eligible_population")) == 0.0, SPct(10.0 * SDiv(SN(SF(pp, "adoption", "active_users")), SN(SF(pp, "adoption", "eligible_population")))), NoReal) { var p := Norm(pp); reveal KAu(); if Num(F(p, "adoption", "eligible_population")) != 0.0 { PctOk(Num(F(p, "adoption", "active_users")) / Num(F(p, "adoption", "eligible_population")) * 10.0); } }
lemma KAvOk(pp: Opt) ensures KAv(Norm(pp)) == SK("availability_pct", "percent", "pfmi_p17_anchor_design_convention", SNeg(SF(pp, "availability", "scheduled_minutes")) || SNeg(SF(pp, "availability", "unplanned_downtime_minutes")), SFrac(SF(pp, "availability", "scheduled_minutes")) || SFrac(SF(pp, "availability", "unplanned_downtime_minutes")) || (SCount(SF(pp, "availability", "scheduled_minutes")) && 0.0 < SN(SF(pp, "availability", "scheduled_minutes")) && SCount(SF(pp, "availability", "unplanned_downtime_minutes")) && SN(SF(pp, "availability", "scheduled_minutes")) < SN(SF(pp, "availability", "unplanned_downtime_minutes"))), !SFin(SF(pp, "availability", "scheduled_minutes")) || !SFin(SF(pp, "availability", "unplanned_downtime_minutes")), false, SN(SF(pp, "availability", "scheduled_minutes")) == 0.0, SPct(SDiv(SN(SF(pp, "availability", "scheduled_minutes")) - SN(SF(pp, "availability", "unplanned_downtime_minutes")), SN(SF(pp, "availability", "scheduled_minutes")))), (if SProf(pp) == U("fast_payment_scheme") || SProf(pp) == U("gov_payments") then AReal(99.9) else NoReal)) { var p := Norm(pp); reveal KAv(); if Num(F(p, "availability", "scheduled_minutes")) != 0.0 { PctOk((Num(F(p, "availability", "scheduled_minutes")) - Num(F(p, "availability", "unplanned_downtime_minutes"))) / Num(F(p, "availability", "scheduled_minutes"))); } }
lemma KCmOk(pp: Opt) ensures KCm(Norm(pp)) == SK("complaints_resolution_pct", "percent", "design_convention", SNeg(SF(pp, "complaints", "received")) || SNeg(SF(pp, "complaints", "resolved_within_sla")), SCount(SF(pp, "complaints", "received")) && 0.0 < SN(SF(pp, "complaints", "received")) && SFin(SF(pp, "complaints", "resolved_within_sla")) && SN(SF(pp, "complaints", "received")) < SN(SF(pp, "complaints", "resolved_within_sla")), !SCount(SF(pp, "complaints", "received")) || !SFin(SF(pp, "complaints", "resolved_within_sla")), false, SN(SF(pp, "complaints", "received")) == 0.0, SPct(SDiv(SN(SF(pp, "complaints", "resolved_within_sla")), SN(SF(pp, "complaints", "received")))), NoReal) { var p := Norm(pp); reveal KCm(); if Num(F(p, "complaints", "received")) != 0.0 { PctOk(Num(F(p, "complaints", "resolved_within_sla")) / Num(F(p, "complaints", "received"))); } }
lemma KCostOk(pp: Opt) ensures KCost(Norm(pp)) == SK("cost_avg_fee_bps", "bps_of_transaction_value", "fsb_cost_kpi_family_adapted", SNeg(SF(pp, "cost", "fee_value")), false, !SNonNeg(SF(pp, "cost", "fee_value")), !SFin(STV(pp)), SN(STV(pp)) == 0.0, SBps(SDiv(SN(SF(pp, "cost", "fee_value")), SN(STV(pp)))), NoReal) { var p := Norm(pp); reveal KCost(); if Num(F(p, "transactions", "value")) != 0.0 { PctOk(Num(F(p, "cost", "fee_value")) / Num(F(p, "transactions", "value"))); } }
lemma KFailOk(pp: Opt) ensures KFail(Norm(pp)) == SK("failure_rate_bps", "bps_of_transactions", "design_convention", false, false, !(SM(SObj(pp), "failures").Some? && SM(SObj(pp), "failures").v.JArr?), false, STot(pp) == 0.0, SBps(SDiv(SSumP(SFails(pp), "count", false), STot(pp))), NoReal) { var p := Norm(pp); reveal KFail(); SumsOk(SFails(pp)); if Total(p) != 0.0 { PctOk(SumCount(ListOf(Get(p, U("failures")))) / Total(p)); } }
lemma KFcOk(pp: Opt) ensures KFc(Norm(pp)) == SK("fraud_count_share_bps", "bps_of_transactions", "design_convention", SNeg(SF(pp, "fraud", "count")), false, !SCount(SF(pp, "fraud", "count")), false, STot(pp) == 0.0, SBps(SDiv(SN(SF(pp, "fraud", "count")), STot(pp))), NoReal) { var p := Norm(pp); reveal KFc(); if Total(p) != 0.0 { PctOk(Num(F(p, "fraud", "count")) / Total(p)); } }
lemma KFrOk(pp: Opt) ensures KFr(Norm(pp)) == SK("fraud_rate_bps", "bps_of_transaction_value", "design_convention", SNeg(SF(pp, "fraud", "value")), false, !SNonNeg(SF(pp, "fraud", "value")), !SFin(STV(pp)), SN(STV(pp)) == 0.0, SBps(SDiv(SN(SF(pp, "fraud", "value")), SN(STV(pp)))), NoReal) { var p := Norm(pp); reveal KFr(); if Num(F(p, "transactions", "value")) != 0.0 { PctOk(Num(F(p, "fraud", "value")) / Num(F(p, "transactions", "value"))); } }
lemma K1bdOk(pp: Opt) ensures K1bd(Norm(pp)) == SK("speed_pct_within_1bd", "percent", "g20_speed_target+fsb_speed_kpi2", SNeg(SF(pp, "transactions", "credited_within_1bd_count")), false, !SCount(SF(pp, "transactions", "credited_within_1bd_count")), false, STot(pp) == 0.0, SPct(SDiv(SN(SF(pp, "transactions", "credited_within_1bd_count")), STot(pp))), NoReal) { var p := Norm(pp); reveal K1bd(); if Total(p) != 0.0 { PctOk(Num(F(p, "transactions", "credited_within_1bd_count")) / Total(p)); } }
lemma K1hOk(pp: Opt) ensures K1h(Norm(pp)) == SK("speed_pct_within_1h", "percent", "g20_speed_target+fsb_speed_kpi1", SNeg(SF(pp, "transactions", "credited_within_1h_count")), false, !SCount(SF(pp, "transactions", "credited_within_1h_count")), false, STot(pp) == 0.0, SPct(SDiv(SN(SF(pp, "transactions", "credited_within_1h_count")), STot(pp))), (if SProf(pp) == U("g20_retail") || SProf(pp) == U("fast_payment_scheme") then AReal(75.0) else NoReal)) { var p := Norm(pp); reveal K1h(); if Total(p) != 0.0 { PctOk(Num(F(p, "transactions", "credited_within_1h_count")) / Total(p)); } }
lemma KTrOk(pp: Opt) ensures KTr(Norm(pp)) == SK("transparency_disclosure_pct", "percent", "fsb_transparency_kpi1_adapted", SNeg(SF(pp, "transparency", "services_disclosing_cost_and_speed")) || SNeg(SF(pp, "transparency", "services_total")), SCount(SF(pp, "transparency", "services_disclosing_cost_and_speed")) && SCount(SF(pp, "transparency", "services_total")) && 0.0 < SN(SF(pp, "transparency", "services_total")) && SN(SF(pp, "transparency", "services_total")) < SN(SF(pp, "transparency", "services_disclosing_cost_and_speed")), !SCount(SF(pp, "transparency", "services_total")) || !SCount(SF(pp, "transparency", "services_disclosing_cost_and_speed")), false, SN(SF(pp, "transparency", "services_total")) == 0.0, SPct(SDiv(SN(SF(pp, "transparency", "services_disclosing_cost_and_speed")), SN(SF(pp, "transparency", "services_total")))), NoReal) { var p := Norm(pp); reveal KTr(); if Num(F(p, "transparency", "services_total")) != 0.0 { PctOk(Num(F(p, "transparency", "services_disclosing_cost_and_speed")) / Num(F(p, "transparency", "services_total"))); } }
method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Refused? <==> SRefusal(pp).Ref?
  ensures o.Refused? ==> o.because == SRefusal(pp).because && o.field == SRefusal(pp).field && o.allowed == SRefusal(pp).allowed
  ensures o.Completed? ==> o.profile == SProf(pp) && o.notes == (if SProf(pp) == U("g20_retail") || SProf(pp) == U("fast_payment_scheme") then [U("speed_pct_within_1h is compared against the pinned 75-percent-within-one-hour speed target on this profile.")] else if SProf(pp) == U("generic") then [U("No targets apply on the generic profile; the pinned speed target is profile-keyed and is not claimed for an unspecified scheme.")] else [U("Government-payments profile: collections and disbursements channels are carried as declared channels; availability is compared against the 99.9-percent reference level, which is a design convention, not a published standard target.")]) + [U("All figures are computed from declared aggregate counts only; no transaction-level or personal data is accepted."), U("Definition sources for every KPI are carried in each KPI definition_ref and documented on the node page.")]
  ensures o.Completed? ==> o.period == (if SM(SObj(pp), "period").Some? && SM(SObj(pp), "period").v.JObj? then APeriod(SText(SM(SM(SObj(pp), "period"), "start")), SText(SM(SM(SObj(pp), "period"), "end"))) else NoPeriod)
  ensures o.Completed? ==> |o.kpis| == 11 && o.review == (o.dq != []) && o.nulls == (if o.kpis[0].value.NoReal? then 1 else 0) + (if o.kpis[1].value.NoReal? then 1 else 0) + (if o.kpis[2].value.NoReal? then 1 else 0) + (if o.kpis[3].value.NoReal? then 1 else 0) + (if o.kpis[4].value.NoReal? then 1 else 0) + (if o.kpis[5].value.NoReal? then 1 else 0) + (if o.kpis[6].value.NoReal? then 1 else 0) + (if o.kpis[7].value.NoReal? then 1 else 0) + (if o.kpis[8].value.NoReal? then 1 else 0) + (if o.kpis[9].value.NoReal? then 1 else 0) + (if o.kpis[10].value.NoReal? then 1 else 0)
  ensures o.Completed? ==> o.kpis[0] == SK("adoption_accepting_locations", "locations", "design_convention", SNeg(SF(pp, "adoption", "accepting_merchants_or_agencies")), false, !SCount(SF(pp, "adoption", "accepting_merchants_or_agencies")), false, false, SN(SF(pp, "adoption", "accepting_merchants_or_agencies")), NoReal)
  ensures o.Completed? ==> o.kpis[1] == SK("adoption_users_per_1000_eligible", "users_per_1000_eligible", "fsb_access_kpi_family_adapted", SNeg(SF(pp, "adoption", "active_users")) || SNeg(SF(pp, "adoption", "eligible_population")), SCount(SF(pp, "adoption", "active_users")) && SCount(SF(pp, "adoption", "eligible_population")) && 0.0 < SN(SF(pp, "adoption", "eligible_population")) && SN(SF(pp, "adoption", "eligible_population")) < SN(SF(pp, "adoption", "active_users")), !SCount(SF(pp, "adoption", "active_users")) || !SCount(SF(pp, "adoption", "eligible_population")), false, SN(SF(pp, "adoption", "eligible_population")) == 0.0, SPct(10.0 * SDiv(SN(SF(pp, "adoption", "active_users")), SN(SF(pp, "adoption", "eligible_population")))), NoReal)
  ensures o.Completed? ==> o.kpis[2] == SK("availability_pct", "percent", "pfmi_p17_anchor_design_convention", SNeg(SF(pp, "availability", "scheduled_minutes")) || SNeg(SF(pp, "availability", "unplanned_downtime_minutes")), SFrac(SF(pp, "availability", "scheduled_minutes")) || SFrac(SF(pp, "availability", "unplanned_downtime_minutes")) || (SCount(SF(pp, "availability", "scheduled_minutes")) && 0.0 < SN(SF(pp, "availability", "scheduled_minutes")) && SCount(SF(pp, "availability", "unplanned_downtime_minutes")) && SN(SF(pp, "availability", "scheduled_minutes")) < SN(SF(pp, "availability", "unplanned_downtime_minutes"))), !SFin(SF(pp, "availability", "scheduled_minutes")) || !SFin(SF(pp, "availability", "unplanned_downtime_minutes")), false, SN(SF(pp, "availability", "scheduled_minutes")) == 0.0, SPct(SDiv(SN(SF(pp, "availability", "scheduled_minutes")) - SN(SF(pp, "availability", "unplanned_downtime_minutes")), SN(SF(pp, "availability", "scheduled_minutes")))), (if SProf(pp) == U("fast_payment_scheme") || SProf(pp) == U("gov_payments") then AReal(99.9) else NoReal))
  ensures o.Completed? ==> o.kpis[3] == SK("complaints_resolution_pct", "percent", "design_convention", SNeg(SF(pp, "complaints", "received")) || SNeg(SF(pp, "complaints", "resolved_within_sla")), SCount(SF(pp, "complaints", "received")) && 0.0 < SN(SF(pp, "complaints", "received")) && SFin(SF(pp, "complaints", "resolved_within_sla")) && SN(SF(pp, "complaints", "received")) < SN(SF(pp, "complaints", "resolved_within_sla")), !SCount(SF(pp, "complaints", "received")) || !SFin(SF(pp, "complaints", "resolved_within_sla")), false, SN(SF(pp, "complaints", "received")) == 0.0, SPct(SDiv(SN(SF(pp, "complaints", "resolved_within_sla")), SN(SF(pp, "complaints", "received")))), NoReal)
  ensures o.Completed? ==> o.kpis[4] == SK("cost_avg_fee_bps", "bps_of_transaction_value", "fsb_cost_kpi_family_adapted", SNeg(SF(pp, "cost", "fee_value")), false, !SNonNeg(SF(pp, "cost", "fee_value")), !SFin(STV(pp)), SN(STV(pp)) == 0.0, SBps(SDiv(SN(SF(pp, "cost", "fee_value")), SN(STV(pp)))), NoReal)
  ensures o.Completed? ==> o.kpis[5] == SK("failure_rate_bps", "bps_of_transactions", "design_convention", false, false, !(SM(SObj(pp), "failures").Some? && SM(SObj(pp), "failures").v.JArr?), false, STot(pp) == 0.0, SBps(SDiv(SSumP(SFails(pp), "count", false), STot(pp))), NoReal)
  ensures o.Completed? ==> o.kpis[6] == SK("fraud_count_share_bps", "bps_of_transactions", "design_convention", SNeg(SF(pp, "fraud", "count")), false, !SCount(SF(pp, "fraud", "count")), false, STot(pp) == 0.0, SBps(SDiv(SN(SF(pp, "fraud", "count")), STot(pp))), NoReal)
  ensures o.Completed? ==> o.kpis[7] == SK("fraud_rate_bps", "bps_of_transaction_value", "design_convention", SNeg(SF(pp, "fraud", "value")), false, !SNonNeg(SF(pp, "fraud", "value")), !SFin(STV(pp)), SN(STV(pp)) == 0.0, SBps(SDiv(SN(SF(pp, "fraud", "value")), SN(STV(pp)))), NoReal)
  ensures o.Completed? ==> o.kpis[8] == SK("speed_pct_within_1bd", "percent", "g20_speed_target+fsb_speed_kpi2", SNeg(SF(pp, "transactions", "credited_within_1bd_count")), false, !SCount(SF(pp, "transactions", "credited_within_1bd_count")), false, STot(pp) == 0.0, SPct(SDiv(SN(SF(pp, "transactions", "credited_within_1bd_count")), STot(pp))), NoReal)
  ensures o.Completed? ==> o.kpis[9] == SK("speed_pct_within_1h", "percent", "g20_speed_target+fsb_speed_kpi1", SNeg(SF(pp, "transactions", "credited_within_1h_count")), false, !SCount(SF(pp, "transactions", "credited_within_1h_count")), false, STot(pp) == 0.0, SPct(SDiv(SN(SF(pp, "transactions", "credited_within_1h_count")), STot(pp))), (if SProf(pp) == U("g20_retail") || SProf(pp) == U("fast_payment_scheme") then AReal(75.0) else NoReal))
  ensures o.Completed? ==> o.kpis[10] == SK("transparency_disclosure_pct", "percent", "fsb_transparency_kpi1_adapted", SNeg(SF(pp, "transparency", "services_disclosing_cost_and_speed")) || SNeg(SF(pp, "transparency", "services_total")), SCount(SF(pp, "transparency", "services_disclosing_cost_and_speed")) && SCount(SF(pp, "transparency", "services_total")) && 0.0 < SN(SF(pp, "transparency", "services_total")) && SN(SF(pp, "transparency", "services_total")) < SN(SF(pp, "transparency", "services_disclosing_cost_and_speed")), !SCount(SF(pp, "transparency", "services_total")) || !SCount(SF(pp, "transparency", "services_disclosing_cost_and_speed")), false, SN(SF(pp, "transparency", "services_total")) == 0.0, SPct(SDiv(SN(SF(pp, "transparency", "services_disclosing_cost_and_speed")), SN(SF(pp, "transparency", "services_total")))), NoReal)
  ensures o.Completed? ==> o.dq == SDQ(pp)
  ensures o.Completed? ==> o.deltas == (if SPriorOk(pp) then SDeltas(o.kpis, SPriorOut(pp).kpis) else [])
{
  o := Compute(pp);
  CoreShape(pp); RefOk(pp);
  if o.Completed? {
    assert SRefusal(pp).NoRef? && Prof(Norm(pp)) == SProf(pp) && SProf(pp) in PROFILES;
    assert o.kpis == Kpis(Norm(pp)) && o.nulls == Nulls(o.kpis, 0);
    KLocOk(pp); KAuOk(pp); KAvOk(pp); KCmOk(pp); KCostOk(pp); KFailOk(pp); KFcOk(pp); KFrOk(pp); K1bdOk(pp); K1hOk(pp); KTrOk(pp);
    DqOk(pp);
    if SPriorOk(pp) { DeltasOk(o.kpis, SPriorOut(pp).kpis, 0); assert o.kpis[0..] == o.kpis && SPriorOut(pp).kpis[0..] == SPriorOut(pp).kpis; }
  }
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.Refused? <==> SRefusal(pp).Ref?;
  assert o.Refused? ==> o.because == SRefusal(pp).because && o.field == SRefusal(pp).field && o.allowed == SRefusal(pp).allowed;
  assert o.Completed? ==> o.profile == SProf(pp) && o.notes == (if SProf(pp) == U("g20_retail") || SProf(pp) == U("fast_payment_scheme") then [U("speed_pct_within_1h is compared against the pinned 75-percent-within-one-hour speed target on this profile.")] else if SProf(pp) == U("generic") then [U("No targets apply on the generic profile; the pinned speed target is profile-keyed and is not claimed for an unspecified scheme.")] else [U("Government-payments profile: collections and disbursements channels are carried as declared channels; availability is compared against the 99.9-percent reference level, which is a design convention, not a published standard target.")]) + [U("All figures are computed from declared aggregate counts only; no transaction-level or personal data is accepted."), U("Definition sources for every KPI are carried in each KPI definition_ref and documented on the node page.")];
  assert o.Completed? ==> o.period == (if SM(SObj(pp), "period").Some? && SM(SObj(pp), "period").v.JObj? then APeriod(SText(SM(SM(SObj(pp), "period"), "start")), SText(SM(SM(SObj(pp), "period"), "end"))) else NoPeriod);
  assert o.Completed? ==> |o.kpis| == 11 && o.review == (o.dq != []) && o.nulls == (if o.kpis[0].value.NoReal? then 1 else 0) + (if o.kpis[1].value.NoReal? then 1 else 0) + (if o.kpis[2].value.NoReal? then 1 else 0) + (if o.kpis[3].value.NoReal? then 1 else 0) + (if o.kpis[4].value.NoReal? then 1 else 0) + (if o.kpis[5].value.NoReal? then 1 else 0) + (if o.kpis[6].value.NoReal? then 1 else 0) + (if o.kpis[7].value.NoReal? then 1 else 0) + (if o.kpis[8].value.NoReal? then 1 else 0) + (if o.kpis[9].value.NoReal? then 1 else 0) + (if o.kpis[10].value.NoReal? then 1 else 0);
  assert o.Completed? ==> o.kpis[0] == SK("adoption_accepting_locations", "locations", "design_convention", SNeg(SF(pp, "adoption", "accepting_merchants_or_agencies")), false, !SCount(SF(pp, "adoption", "accepting_merchants_or_agencies")), false, false, SN(SF(pp, "adoption", "accepting_merchants_or_agencies")), NoReal);
  assert o.Completed? ==> o.kpis[1] == SK("adoption_users_per_1000_eligible", "users_per_1000_eligible", "fsb_access_kpi_family_adapted", SNeg(SF(pp, "adoption", "active_users")) || SNeg(SF(pp, "adoption", "eligible_population")), SCount(SF(pp, "adoption", "active_users")) && SCount(SF(pp, "adoption", "eligible_population")) && 0.0 < SN(SF(pp, "adoption", "eligible_population")) && SN(SF(pp, "adoption", "eligible_population")) < SN(SF(pp, "adoption", "active_users")), !SCount(SF(pp, "adoption", "active_users")) || !SCount(SF(pp, "adoption", "eligible_population")), false, SN(SF(pp, "adoption", "eligible_population")) == 0.0, SPct(10.0 * SDiv(SN(SF(pp, "adoption", "active_users")), SN(SF(pp, "adoption", "eligible_population")))), NoReal);
  assert o.Completed? ==> o.kpis[2] == SK("availability_pct", "percent", "pfmi_p17_anchor_design_convention", SNeg(SF(pp, "availability", "scheduled_minutes")) || SNeg(SF(pp, "availability", "unplanned_downtime_minutes")), SFrac(SF(pp, "availability", "scheduled_minutes")) || SFrac(SF(pp, "availability", "unplanned_downtime_minutes")) || (SCount(SF(pp, "availability", "scheduled_minutes")) && 0.0 < SN(SF(pp, "availability", "scheduled_minutes")) && SCount(SF(pp, "availability", "unplanned_downtime_minutes")) && SN(SF(pp, "availability", "scheduled_minutes")) < SN(SF(pp, "availability", "unplanned_downtime_minutes"))), !SFin(SF(pp, "availability", "scheduled_minutes")) || !SFin(SF(pp, "availability", "unplanned_downtime_minutes")), false, SN(SF(pp, "availability", "scheduled_minutes")) == 0.0, SPct(SDiv(SN(SF(pp, "availability", "scheduled_minutes")) - SN(SF(pp, "availability", "unplanned_downtime_minutes")), SN(SF(pp, "availability", "scheduled_minutes")))), (if SProf(pp) == U("fast_payment_scheme") || SProf(pp) == U("gov_payments") then AReal(99.9) else NoReal));
  assert o.Completed? ==> o.kpis[3] == SK("complaints_resolution_pct", "percent", "design_convention", SNeg(SF(pp, "complaints", "received")) || SNeg(SF(pp, "complaints", "resolved_within_sla")), SCount(SF(pp, "complaints", "received")) && 0.0 < SN(SF(pp, "complaints", "received")) && SFin(SF(pp, "complaints", "resolved_within_sla")) && SN(SF(pp, "complaints", "received")) < SN(SF(pp, "complaints", "resolved_within_sla")), !SCount(SF(pp, "complaints", "received")) || !SFin(SF(pp, "complaints", "resolved_within_sla")), false, SN(SF(pp, "complaints", "received")) == 0.0, SPct(SDiv(SN(SF(pp, "complaints", "resolved_within_sla")), SN(SF(pp, "complaints", "received")))), NoReal);
  assert o.Completed? ==> o.kpis[4] == SK("cost_avg_fee_bps", "bps_of_transaction_value", "fsb_cost_kpi_family_adapted", SNeg(SF(pp, "cost", "fee_value")), false, !SNonNeg(SF(pp, "cost", "fee_value")), !SFin(STV(pp)), SN(STV(pp)) == 0.0, SBps(SDiv(SN(SF(pp, "cost", "fee_value")), SN(STV(pp)))), NoReal);
  assert o.Completed? ==> o.kpis[5] == SK("failure_rate_bps", "bps_of_transactions", "design_convention", false, false, !(SM(SObj(pp), "failures").Some? && SM(SObj(pp), "failures").v.JArr?), false, STot(pp) == 0.0, SBps(SDiv(SSumP(SFails(pp), "count", false), STot(pp))), NoReal);
  assert o.Completed? ==> o.kpis[6] == SK("fraud_count_share_bps", "bps_of_transactions", "design_convention", SNeg(SF(pp, "fraud", "count")), false, !SCount(SF(pp, "fraud", "count")), false, STot(pp) == 0.0, SBps(SDiv(SN(SF(pp, "fraud", "count")), STot(pp))), NoReal);
  assert o.Completed? ==> o.kpis[7] == SK("fraud_rate_bps", "bps_of_transaction_value", "design_convention", SNeg(SF(pp, "fraud", "value")), false, !SNonNeg(SF(pp, "fraud", "value")), !SFin(STV(pp)), SN(STV(pp)) == 0.0, SBps(SDiv(SN(SF(pp, "fraud", "value")), SN(STV(pp)))), NoReal);
  assert o.Completed? ==> o.kpis[8] == SK("speed_pct_within_1bd", "percent", "g20_speed_target+fsb_speed_kpi2", SNeg(SF(pp, "transactions", "credited_within_1bd_count")), false, !SCount(SF(pp, "transactions", "credited_within_1bd_count")), false, STot(pp) == 0.0, SPct(SDiv(SN(SF(pp, "transactions", "credited_within_1bd_count")), STot(pp))), NoReal);
  assert o.Completed? ==> o.kpis[9] == SK("speed_pct_within_1h", "percent", "g20_speed_target+fsb_speed_kpi1", SNeg(SF(pp, "transactions", "credited_within_1h_count")), false, !SCount(SF(pp, "transactions", "credited_within_1h_count")), false, STot(pp) == 0.0, SPct(SDiv(SN(SF(pp, "transactions", "credited_within_1h_count")), STot(pp))), (if SProf(pp) == U("g20_retail") || SProf(pp) == U("fast_payment_scheme") then AReal(75.0) else NoReal));
  assert o.Completed? ==> o.kpis[10] == SK("transparency_disclosure_pct", "percent", "fsb_transparency_kpi1_adapted", SNeg(SF(pp, "transparency", "services_disclosing_cost_and_speed")) || SNeg(SF(pp, "transparency", "services_total")), SCount(SF(pp, "transparency", "services_disclosing_cost_and_speed")) && SCount(SF(pp, "transparency", "services_total")) && 0.0 < SN(SF(pp, "transparency", "services_total")) && SN(SF(pp, "transparency", "services_total")) < SN(SF(pp, "transparency", "services_disclosing_cost_and_speed")), !SCount(SF(pp, "transparency", "services_total")) || !SCount(SF(pp, "transparency", "services_disclosing_cost_and_speed")), false, SN(SF(pp, "transparency", "services_total")) == 0.0, SPct(SDiv(SN(SF(pp, "transparency", "services_disclosing_cost_and_speed")), SN(SF(pp, "transparency", "services_total")))), NoReal);
  assert o.Completed? ==> o.dq == SDQ(pp);
  assert o.Completed? ==> o.deltas == (if SPriorOk(pp) then SDeltas(o.kpis, SPriorOut(pp).kpis) else []);
}
