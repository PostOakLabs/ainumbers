// Dafny model of compute() for art-09-dora-incident-classifier.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// JSON objects keep their key order (the driver passes each key once, as JavaScript holds it).
// Numbers are exact reals: every input number is a double, so comparing it exactly with a whole-number threshold is what the kernel's double comparison does.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)

// Text written in the model as a string literal, as UTF-16 code units.
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype Opt = None | Some(v: J)

datatype MText = NoText | AText(t: seq<int>)
datatype MBool = NoBool | ABool(b: bool)
datatype MNum = NoNum | ANum(r: real) | NaN
datatype MInt = NoInt | AnInt(n: int)

datatype Limb = Limb(name: seq<int>, met: bool)
datatype Criterion = Criterion(id: seq<int>, lbl: seq<int>, authority: seq<int>, met: bool, not_assessed: bool, limbs: seq<Limb>)
datatype MClock = NoClock | AClock(j: J)

datatype Out = Out(code: seq<int>, reasons: seq<seq<int>>, warnings: seq<seq<int>>, gateway_met: bool, gateway_assessed: bool, malicious_met: bool,
  other_count: int, two_other: bool, qualifying: seq<seq<int>>, criteria: seq<Criterion>,
  group_ref: MText, occurrences: MNum, same_root: MBool, exempt: bool, applied: bool,
  clock: MClock, notes: seq<seq<int>>, malformed: seq<seq<int>>, mismatch: bool, major_raw: bool,
  table_version: seq<int>, table_source: seq<int>, note: seq<int>, gateway_authority: seq<int>, malicious_authority: seq<int>, group_authority: seq<int>)

const LABEL1: seq<int> := U("DORA Art. 18(1)(a) \U{2014} clients, financial counterparts and transactions affected")
const AUTH1: seq<int> := U("2024/1772 Art. 9(1)")
const LABEL2: seq<int> := U("DORA Art. 18(1)(b) \U{2014} duration of the incident and service downtime")
const AUTH2: seq<int> := U("2024/1772 Art. 9(3)")
const LABEL3: seq<int> := U("DORA Art. 18(1)(c) \U{2014} geographical spread")
const AUTH3: seq<int> := U("2024/1772 Art. 9(4)")
const LABEL4: seq<int> := U("DORA Art. 18(1)(d) \U{2014} data losses")
const AUTH4: seq<int> := U("2024/1772 Art. 9(5)(a)")
const LABEL5: seq<int> := U("DORA Art. 18(1)(e) \U{2014} criticality of services affected (Art. 8(1) GATEWAY)")
const AUTH5: seq<int> := U("2024/1772 Art. 6 + Art. 8(1)")
const LABEL6: seq<int> := U("DORA Art. 18(1)(f) \U{2014} economic impact")
const AUTH6: seq<int> := U("2024/1772 Art. 9(6)")
const LABEL7: seq<int> := U("Reputational impact (materiality threshold; counted in the two-other branch)")
const AUTH7: seq<int> := U("2024/1772 Art. 9(2)")
const TABLE_VERSION: seq<int> := U("DORA-2024-1772-ART8-GATEWAY+ART9-LIMBS-2026-10")
const TABLE_SOURCE: seq<int> := U("DORA (EU) 2022/2554 Art. 18(1) (criteria, statutory order (a)-(f)) + Arts. 19-20 (reporting obligations); Commission Delegated Regulation (EU) 2024/1772 Art. 8(1) (critical-services gateway AND (9(5)(b) malicious access OR two or more other Art. 9 thresholds)) + Art. 9(1)-(6) (materiality thresholds with their absolute and relative limbs) + Art. 8(2) (recurring-incident aggregation); clock result consumed from art-467 (2025/301 Art. 5).")
const NOTE: seq<int> := U("DORA 2024/1772 Art. 8(1) classification over caller-declared threshold limbs. The 2025/301 reporting clock is NOT computed here: under the REVERSED D split this kernel consumes the art-467 clock result through the declared edge (art-467 feeds -> art-09) and marks it binding only on a major determination; a mismatch between declared timestamps and consumed origins yields not_evaluable stages, never silent precedence. A caller-declared clock result of the same shape keeps this kernel usable standalone. This kernel classifies only; it does not itself transmit, file, or submit any regulatory notification, and it is not legal advice.")
const NOTE_MISMATCH: seq<int> := U("Declared timestamps disagree with the consumed clock result origins \U{2014} stages marked not_evaluable; never silent precedence (DORA-CLOCK-REPAIR-1 step 4, REVERSED).")
const NOTE_NOT_MAJOR: seq<int> := U("Incident not major under 2024/1772 Art. 8(1): the 2025/301 stage clocks are informational only, not binding.")
const MALFORMED_ORDER: seq<seq<int>> := [U("critical_services_affected"), U("clients_affected_pct"), U("clients_affected_count"), U("financial_counterparts_affected_pct"), U("transactions_affected_number_pct"), U("transactions_affected_value_pct"), U("art_1_3_relevant_parties_affected"), U("reputational_impact"), U("duration_hours"), U("critical_function_downtime_minutes"), U("member_states_affected_count"), U("data_loss_adverse_impact"), U("malicious_access_successful"), U("economic_impact_eur"), U("recurring_occurrences_within_6_months"), U("recurring_same_root_cause"), U("recurring_exemption_applies"), U("awareness_at"), U("classification_at")]

function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else LookupPairs(ps[1..], key)
}

// A property read on the input: only an object has the named members.
function Get(x: Opt, key: seq<int>): Opt { if x.Some? && x.v.JObj? then LookupPairs(x.v.o, key) else None }

predicate IsNullish(v: Opt) { v.None? || v.v == JNull }

// Number(v) of a one-element array, as String then Number: a number comes back exactly, empty text is 0.
function ArrNum(a: seq<J>): MNum decreases a {
  if |a| == 0 then ANum(0.0)
  else if |a| > 1 then NaN
  else match a[0]
    case JNum(r) => ANum(r)
    case JNull => ANum(0.0)
    case JStr(s) => if |s| == 0 then ANum(0.0) else NaN
    case JArr(b) => ArrNum(b)
    case _ => NaN
}

// numOrNull: absent, null and empty text are null; Number() otherwise, and NaN is malformed.
function NumOf(v: Opt): MNum {
  if IsNullish(v) || v.v == JStr([]) then NoNum
  else match v.v
    case JNum(r) => ANum(r)
    case JBool(b) => ANum(if b then 1.0 else 0.0)
    case JArr(a) => ArrNum(a)
    case _ => NaN
}

// boolOrNull
function BoolOf(v: Opt): MBool { if v.Some? && v.v.JBool? then ABool(v.v.b) else NoBool }
predicate BoolBad(v: Opt) { !IsNullish(v) && !v.v.JBool? }

predicate IsDigit(c: int) { '0' as int <= c <= '9' as int }
predicate Digits(s: seq<int>, i: int, n: int) { 0 <= i && i + n <= |s| && forall k :: i <= k < i + n ==> IsDigit(s[k]) }
function Val(s: seq<int>, i: int, n: nat): int requires Digits(s, i, n) decreases n { if n == 0 then 0 else Val(s, i, n - 1) * 10 + (s[i + n - 1] - '0' as int) }

// The offset part: Z, or a sign with hh:mm or hhmm. Minutes of offset east of UTC.
function Zone(s: seq<int>, i: int): MInt requires 0 <= i <= |s| {
  if |s| - i == 1 && s[i] == 'Z' as int then AnInt(0)
  else if |s| - i >= 5 && (s[i] == '+' as int || s[i] == '-' as int) && Digits(s, i + 1, 2) then
    var sign := if s[i] == '+' as int then 1 else -1;
    if |s| - i == 6 && s[i + 3] == ':' as int && Digits(s, i + 4, 2) then (if Val(s, i + 1, 2) <= 23 && Val(s, i + 4, 2) <= 59 then AnInt(sign * (Val(s, i + 1, 2) * 60 + Val(s, i + 4, 2))) else NoInt)
    else if |s| - i == 5 && Digits(s, i + 3, 2) then (if Val(s, i + 1, 2) <= 23 && Val(s, i + 3, 2) <= 59 then AnInt(sign * (Val(s, i + 1, 2) * 60 + Val(s, i + 3, 2))) else NoInt)
    else NoInt
  else NoInt
}

predicate ZoneShape(s: seq<int>, i: int) requires 0 <= i <= |s| {
  (|s| - i == 1 && s[i] == 'Z' as int)
  || (|s| - i == 6 && (s[i] == '+' as int || s[i] == '-' as int) && Digits(s, i + 1, 2) && s[i + 3] == ':' as int && Digits(s, i + 4, 2))
  || (|s| - i == 5 && (s[i] == '+' as int || s[i] == '-' as int) && Digits(s, i + 1, 2) && Digits(s, i + 3, 2))
}

function FracLen(s: seq<int>, i: int): nat requires 0 <= i <= |s| decreases |s| - i { if i < |s| && IsDigit(s[i]) then 1 + FracLen(s, i + 1) else 0 }

datatype Parts = Parts(sec: int, ms: int, zi: int)

// After hh:mm: an optional :ss with an optional .f to .fff, then the offset starting at zi.
function Tail(s: seq<int>): MParts requires |s| >= 16 {
  if |s| > 16 && s[16] == ':' as int then
    if Digits(s, 17, 2) then
      if |s| > 19 && s[19] == '.' as int then
        var k := FracLen(s, 20);
        if 1 <= k <= 3 && Digits(s, 20, k) then AParts(Parts(Val(s, 17, 2), Val(s, 20, k) * (if k == 1 then 100 else if k == 2 then 10 else 1), 20 + k)) else NoParts
      else AParts(Parts(Val(s, 17, 2), 0, 19))
    else NoParts
  else AParts(Parts(0, 0, 16))
}
datatype MParts = NoParts | AParts(p: Parts)

// The days from 1970-01-01 to a proleptic Gregorian date (month 1 to 12).
function DaysFromCivil(y: int, m: int, d: int): int {
  var yy := if m <= 2 then y - 1 else y;
  var era := (if yy >= 0 then yy else yy - 399) / 400;
  var yoe := yy - era * 400;
  var doy := (153 * (if m > 2 then m - 3 else m + 9) + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}

// The ISO pattern the kernel checks, and Date.parse on it: milliseconds from the epoch, or NoInt where Date.parse gives NaN.
predicate IsoShape(s: seq<int>) {
  |s| >= 17 && Digits(s, 0, 4) && s[4] == '-' as int && Digits(s, 5, 2) && s[7] == '-' as int && Digits(s, 8, 2) && s[10] == 'T' as int
  && Digits(s, 11, 2) && s[13] == ':' as int && Digits(s, 14, 2) && Tail(s).AParts? && Tail(s).p.zi <= |s| && ZoneShape(s, Tail(s).p.zi)
}

function IsoMs(s: seq<int>): MInt requires IsoShape(s) {
  var y := Val(s, 0, 4); var mo := Val(s, 5, 2); var d := Val(s, 8, 2); var h := Val(s, 11, 2); var mi := Val(s, 14, 2);
  var p := Tail(s).p; var z := Zone(s, p.zi);
  if 1 <= mo <= 12 && 1 <= d <= 31 && h <= 24 && mi <= 59 && p.sec <= 59 && (h == 24 ==> mi == 0 && p.sec == 0 && p.ms == 0) && z.AnInt? then
    AnInt((((DaysFromCivil(y, mo, 1) + d - 1) * 24 + h) * 60 + mi - z.n) * 60000 + p.sec * 1000 + p.ms)
  else NoInt
}

// parseDeclared: null or empty text is null; text off the pattern or not a date is malformed.
function Declared(v: Opt): MInt { if IsNullish(v) || v.v == JStr([]) then NoInt else if v.v.JStr? && IsoShape(v.v.s) then IsoMs(v.v.s) else NoInt }
predicate DeclaredBad(v: Opt) { !IsNullish(v) && v.v != JStr([]) && !(v.v.JStr? && IsoShape(v.v.s) && IsoMs(v.v.s).AnInt?) }

predicate NumBad(m: MNum) { m.NaN? }
predicate Gt(m: MNum, t: real) { m.ANum? && m.r > t }

function Bad(names: seq<seq<int>>, flags: seq<bool>): seq<seq<int>> requires |names| == |flags| decreases |names| {
  if |names| == 0 then [] else (if flags[0] then [names[0]] else []) + Bad(names[1..], flags[1..])
}

function CountTrue(bs: seq<bool>): int decreases |bs| { if |bs| == 0 then 0 else (if bs[0] then 1 else 0) + CountTrue(bs[1..]) }

function Qual(cs: seq<Criterion>): seq<seq<int>> decreases |cs| {
  if |cs| == 0 then [] else (if cs[0].met && cs[0].id != U("criticality_of_services") then [cs[0].id] else []) + Qual(cs[1..])
}

// Object spread then one assignment: an existing key keeps its place, a new key goes last.
function SetKey(ps: seq<(seq<int>, J)>, k: seq<int>, v: J): seq<(seq<int>, J)> decreases |ps| {
  if |ps| == 0 then [(k, v)] else if ps[0].0 == k then [(k, v)] + ps[1..] else [ps[0]] + SetKey(ps[1..], k, v)
}

// The own members an object spread copies: an array's are its indexes.
function Members(j: J): seq<(seq<int>, J)> {
  match j
  case JObj(ps) => ps
  case JArr(a) => seq(|a|, i requires 0 <= i < |a| => (IntStr(i), a[i]))
  case _ => []
}

function IntStr(n: nat): seq<int> decreases n { if n < 10 then ['0' as int + n] else IntStr(n / 10) + ['0' as int + n % 10] }

predicate IsObjLike(v: Opt) { v.Some? && (v.v.JObj? || v.v.JArr?) }

function Stage(stagesIn: J, name: seq<int>, mismatch: bool): J {
  var g := if stagesIn.JObj? then LookupPairs(stagesIn.o, name) else None;
  var s := if IsObjLike(g) then g.v else JObj([]);
  if mismatch then JObj(SetKey(SetKey(Members(s), U("state"), JStr(U("not_evaluable"))), U("reason_code"), JStr(U("CONSUMED_CLOCK_ORIGIN_MISMATCH")))) else s
}

// Date.parse of a consumed clock origin: only text on the ISO pattern is modelled (the driver refuses other text there).
function Origin(v: Opt): MInt { if v.Some? && v.v.JStr? && IsoShape(v.v.s) then IsoMs(v.v.s) else NoInt }

predicate Differs(declared: MInt, origin: MInt) { declared.AnInt? && origin.AnInt? && declared.n != origin.n }

datatype In = In(g: Opt, cp: MNum, cc: MNum, fp: MNum, tn: MNum, tv: MNum, rp: Opt, re: Opt, dh: MNum, dm: MNum, ms: MNum, dl: Opt, ma: Opt, ec: MNum,
  gr: Opt, gc: MNum, gs: Opt, ge: Opt, aw: Opt, cl: Opt, rc: Opt)

function InOf(pp: Opt): In {
  In(Get(pp, U("critical_services_affected")), NumOf(Get(pp, U("clients_affected_pct"))), NumOf(Get(pp, U("clients_affected_count"))),
    NumOf(Get(pp, U("financial_counterparts_affected_pct"))), NumOf(Get(pp, U("transactions_affected_number_pct"))), NumOf(Get(pp, U("transactions_affected_value_pct"))),
    Get(pp, U("art_1_3_relevant_parties_affected")), Get(pp, U("reputational_impact")), NumOf(Get(pp, U("duration_hours"))), NumOf(Get(pp, U("critical_function_downtime_minutes"))),
    NumOf(Get(pp, U("member_states_affected_count"))), Get(pp, U("data_loss_adverse_impact")), Get(pp, U("malicious_access_successful")), NumOf(Get(pp, U("economic_impact_eur"))),
    Get(pp, U("recurring_incident_group_ref")), NumOf(Get(pp, U("recurring_occurrences_within_6_months"))), Get(pp, U("recurring_same_root_cause")),
    Get(pp, U("recurring_exemption_applies")), Get(pp, U("awareness_at")), Get(pp, U("classification_at")), Get(pp, U("reporting_clock")))
}

opaque function Malformed(i: In): seq<seq<int>> {
  Bad(MALFORMED_ORDER, [BoolBad(i.g), NumBad(i.cp), NumBad(i.cc), NumBad(i.fp), NumBad(i.tn), NumBad(i.tv), BoolBad(i.rp), BoolBad(i.re), NumBad(i.dh), NumBad(i.dm), NumBad(i.ms),
    BoolBad(i.dl), BoolBad(i.ma), NumBad(i.ec), NumBad(i.gc), BoolBad(i.gs), BoolBad(i.ge), DeclaredBad(i.aw), DeclaredBad(i.cl)])
}

predicate ClientsL(i: In) { Gt(i.cp, 10.0) || Gt(i.cc, 100000.0) || Gt(i.fp, 30.0) || Gt(i.tn, 10.0) || Gt(i.tv, 10.0) || BoolOf(i.rp) == ABool(true) }
predicate DurationL(i: In) { Gt(i.dh, 24.0) || Gt(i.dm, 120.0) }
predicate GeoL(i: In) { i.ms.ANum? && i.ms.r >= 2.0 }
predicate DataL(i: In) { BoolOf(i.dl) == ABool(true) }
predicate EconL(i: In) { Gt(i.ec, 100000.0) }
predicate RepL(i: In) { BoolOf(i.re) == ABool(true) }

function Other(i: In): int { CountTrue([ClientsL(i), RepL(i), DurationL(i), GeoL(i), DataL(i), EconL(i)]) }

opaque function Crits(i: In): seq<Criterion> {
  var gw := BoolOf(i.g);
  [Criterion(U("clients_counterparties_transactions"), LABEL1, AUTH1, ClientsL(i), !i.cp.ANum? && !i.cc.ANum? && !i.fp.ANum? && !i.tn.ANum? && !i.tv.ANum? && BoolOf(i.rp).NoBool?,
      [Limb(U("clients_over_10pct"), Gt(i.cp, 10.0)), Limb(U("clients_over_100000"), Gt(i.cc, 100000.0)), Limb(U("counterparts_over_30pct"), Gt(i.fp, 30.0)),
       Limb(U("transactions_number_over_10pct"), Gt(i.tn, 10.0)), Limb(U("transactions_value_over_10pct"), Gt(i.tv, 10.0)), Limb(U("art_1_3_relevant_parties"), BoolOf(i.rp) == ABool(true))]),
    Criterion(U("duration"), LABEL2, AUTH2, DurationL(i), !i.dh.ANum? && !i.dm.ANum?, [Limb(U("duration_over_24h"), Gt(i.dh, 24.0)), Limb(U("downtime_over_2h_critical_important_fn"), Gt(i.dm, 120.0))]),
    Criterion(U("geographical_spread"), LABEL3, AUTH3, GeoL(i), !i.ms.ANum?, [Limb(U("member_states_two_or_more"), GeoL(i))]),
    Criterion(U("data_losses"), LABEL4, AUTH4, DataL(i), BoolOf(i.dl).NoBool?, [Limb(U("adverse_impact_9_5_a"), DataL(i))]),
    Criterion(U("criticality_of_services"), LABEL5, AUTH5, gw == ABool(true), gw.NoBool?, [Limb(U("critical_services_affected"), gw == ABool(true))]),
    Criterion(U("economic_impact"), LABEL6, AUTH6, EconL(i), !i.ec.ANum?, [Limb(U("costs_over_eur_100000"), EconL(i))]),
    Criterion(U("reputational_impact"), LABEL7, AUTH7, RepL(i), BoolOf(i.re).NoBool?, [Limb(U("art_2_conditions_declared"), RepL(i))])]
}

predicate Assessed(i: In) { BoolOf(i.g).ABool? }
predicate GMet(i: In) { BoolOf(i.g) == ABool(true) }
predicate Single(i: In) { BoolOf(i.ma) == ABool(true) }
predicate Two(i: In) { Other(i) >= 2 }
function GroupRef(i: In): MText { if i.gr.Some? && i.gr.v.JStr? && i.gr.v.s != [] then AText(i.gr.v.s) else NoText }
predicate Partial(i: In) { GroupRef(i).AText? && (!i.gc.ANum? || BoolOf(i.gs).NoBool?) }
predicate Branch(i: In) { Assessed(i) && GMet(i) && (Single(i) || Two(i)) }
predicate Complete(i: In) { GroupRef(i).AText? && i.gc.ANum? && i.gc.r >= 2.0 && BoolOf(i.gs) == ABool(true) }
predicate Applied(i: In) { Complete(i) && BoolOf(i.ge) != ABool(true) && Branch(i) }
predicate ExemptAgg(i: In) { Complete(i) && BoolOf(i.ge) == ABool(true) }
predicate Major(i: In) { if Complete(i) then Applied(i) else Branch(i) }

function Code(i: In): seq<int> {
  if |Malformed(i)| > 0 then U("malformed") else if !Assessed(i) || Partial(i) then U("not_evaluable") else if Major(i) then U("major") else U("not_major")
}

function Reasons(i: In): seq<seq<int>> {
  var code := Code(i);
  (if code == U("not_evaluable") then (if !Assessed(i) then [U("GATEWAY_NOT_ASSESSED")] else []) + (if Partial(i) then [U("RECURRING_GROUP_PARTIALLY_DECLARED")] else []) else [])
  + (if code == U("not_major") && ExemptAgg(i) then [U("RECURRING_AGGREGATION_EXEMPT_ART_8_2")] else [])
  + (if code == U("major") then [if Applied(i) then U("MAJOR_RECURRING_AGGREGATION_ART_8_2") else if Single(i) then U("MAJOR_GATEWAY_PLUS_9_5_B_MALICIOUS_ACCESS") else U("MAJOR_GATEWAY_PLUS_TWO_OTHER_THRESHOLDS")] else [])
  + (if code == U("malformed") then [U("MALFORMED_INPUTS")] else [])
}

predicate HasClock(i: In) { i.rc.Some? && i.rc.v.JObj? }

predicate Mismatch(i: In) {
  HasClock(i) && (Differs(Declared(i.cl), Origin(Get(i.rc, U("classification_at")))) || Differs(Declared(i.aw), Origin(Get(i.rc, U("awareness_at")))))
}

// The three stages, each from the consumed clock's stages when it is an object.
function StagesOf(i: In): J requires HasClock(i) {
  var m := Mismatch(i);
  var stIn := Get(i.rc, U("stages"));
  var stagesIn := if IsObjLike(stIn) then stIn.v else JObj([]);
  JObj([(U("initial_notification"), Stage(stagesIn, U("initial_notification"), m)), (U("intermediate_report"), Stage(stagesIn, U("intermediate_report"), m)),
    (U("final_report"), Stage(stagesIn, U("final_report"), m))])
}

function Clock(i: In): MClock {
  if HasClock(i) then
    AClock(JObj(SetKey(SetKey(SetKey(i.rc.v.o, U("consumed_from"), JStr(U("art-467-dora-incident-classifier"))), U("binding"), JBool(Major(i) && !Mismatch(i))), U("stages"), StagesOf(i))))
  else NoClock
}

function Notes(i: In): seq<seq<int>> { if HasClock(i) && Mismatch(i) then [NOTE_MISMATCH] else if HasClock(i) && !Major(i) then [NOTE_NOT_MAJOR] else [] }

opaque function Compute(pp: Opt): Out {
  var i := InOf(pp);
  Out(Code(i), Reasons(i), if Code(i) == U("major") then [U("REPORTING_OBLIGATION_TRIGGERED")] else [], GMet(i), Assessed(i), Single(i), Other(i), Two(i), Qual(Crits(i)), Crits(i),
    GroupRef(i), i.gc, BoolOf(i.gs), BoolOf(i.ge) == ABool(true), Applied(i), Clock(i), Notes(i), Malformed(i), Mismatch(i), Major(i), TABLE_VERSION, TABLE_SOURCE, NOTE,
    U("2024/1772 Art. 6 + Art. 8(1)"), U("2024/1772 Art. 9(5)(b)"), U("2024/1772 Art. 8(2)"))
}

lemma HA(pp: Opt)
  ensures var o := Compute(pp); o.code in SCODES && o.table_version == TABLE_VERSION && o.table_source == TABLE_SOURCE && o.note == NOTE
  ensures var o := Compute(pp); (o.code == U("malformed") <==> |o.malformed| > 0) && SSub(o.malformed, SNAMES)
  ensures var o := Compute(pp); o.warnings == (if o.code == U("major") then [U("REPORTING_OBLIGATION_TRIGGERED")] else [])
  ensures var o := Compute(pp); o.code == U("major") ==> o.gateway_met && o.gateway_assessed && o.major_raw && o.reasons == [if o.applied then U("MAJOR_RECURRING_AGGREGATION_ART_8_2") else if o.malicious_met then U("MAJOR_GATEWAY_PLUS_9_5_B_MALICIOUS_ACCESS") else U("MAJOR_GATEWAY_PLUS_TWO_OTHER_THRESHOLDS")]
  ensures var o := Compute(pp); o.code == U("not_evaluable") ==> o.reasons == (if !o.gateway_assessed then [U("GATEWAY_NOT_ASSESSED")] else []) + (if o.group_ref.AText? && (!o.occurrences.ANum? || o.same_root.NoBool?) then [U("RECURRING_GROUP_PARTIALLY_DECLARED")] else []) && |o.reasons| >= 1
  ensures var o := Compute(pp); o.code == U("malformed") ==> o.reasons == [U("MALFORMED_INPUTS")]
  ensures var o := Compute(pp); o.code == U("not_major") ==> o.gateway_assessed && !o.major_raw && o.reasons == (if SComplete(o) && o.exempt then [U("RECURRING_AGGREGATION_EXEMPT_ART_8_2")] else [])
{
  reveal Compute();
  reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey();
  var i := InOf(pp);
  var o := Compute(pp);
  assert o.code == Code(i) && o.reasons == Reasons(i) && o.malformed == Malformed(i) && o.applied == Applied(i) && o.major_raw == Major(i) && o.group_ref == GroupRef(i) && o.occurrences == i.gc && o.same_root == BoolOf(i.gs) && o.exempt == (BoolOf(i.ge) == ABool(true)) && o.gateway_met == GMet(i) && o.gateway_assessed == Assessed(i) && o.malicious_met == Single(i) && o.two_other == Two(i) && o.other_count == Other(i) && o.criteria == Crits(i) && o.qualifying == Qual(Crits(i)) && o.clock == Clock(i) && o.mismatch == Mismatch(i) && o.notes == Notes(i);
  CodesDiffer();
  MalSub(i);
  GetSame(pp, U("recurring_exemption_applies")); GetSame(pp, U("recurring_incident_group_ref"));
}

lemma HB(pp: Opt)
  ensures var o := Compute(pp); (o.gateway_met <==> SMem(pp, U("critical_services_affected")) == Some(JBool(true))) && (o.gateway_assessed <==> SMem(pp, U("critical_services_affected")).Some? && SMem(pp, U("critical_services_affected")).v.JBool?)
  ensures var o := Compute(pp); (o.malicious_met <==> SMem(pp, U("malicious_access_successful")) == Some(JBool(true))) && (SMem(pp, U("malicious_access_successful")).Some? && SMem(pp, U("malicious_access_successful")).v != JNull && !SMem(pp, U("malicious_access_successful")).v.JBool? ==> U("malicious_access_successful") in o.malformed)
  ensures var o := Compute(pp); SMem(pp, U("critical_services_affected")).Some? && SMem(pp, U("critical_services_affected")).v != JNull && !SMem(pp, U("critical_services_affected")).v.JBool? ==> o.code == U("malformed") && U("critical_services_affected") in o.malformed
  ensures var o := Compute(pp); o.group_ref == (match SMem(pp, U("recurring_incident_group_ref")) case Some(JStr(s)) => if s == [] then NoText else AText(s) case _ => NoText)
{
  reveal Compute();
  reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey();
  var i := InOf(pp);
  var o := Compute(pp);
  assert o.code == Code(i) && o.reasons == Reasons(i) && o.malformed == Malformed(i) && o.applied == Applied(i) && o.major_raw == Major(i) && o.group_ref == GroupRef(i) && o.occurrences == i.gc && o.same_root == BoolOf(i.gs) && o.exempt == (BoolOf(i.ge) == ABool(true)) && o.gateway_met == GMet(i) && o.gateway_assessed == Assessed(i) && o.malicious_met == Single(i) && o.two_other == Two(i) && o.other_count == Other(i) && o.criteria == Crits(i) && o.qualifying == Qual(Crits(i)) && o.clock == Clock(i) && o.mismatch == Mismatch(i) && o.notes == Notes(i);
  MalSub(i); CritsFacts(i);
  GetSame(pp, U("critical_services_affected")); GetSame(pp, U("malicious_access_successful")); GetSame(pp, U("recurring_incident_group_ref"));
  assert Malformed(i)[..0] == [] || true;
}

lemma HC(pp: Opt)
  ensures var o := Compute(pp); o.other_count == SOther(o.criteria) && 0 <= o.other_count <= 6 && o.two_other == (o.other_count >= 2)
  ensures var o := Compute(pp); o.qualifying == SQual(o.criteria) && |o.qualifying| == o.other_count
  ensures var o := Compute(pp); |o.criteria| == 7 && SIds(o.criteria) == SIDS
  ensures var o := Compute(pp); forall c :: c in o.criteria ==> (c.met <==> exists l :: l in c.limbs && l.met) && (c.not_assessed ==> !c.met) && |c.limbs| >= 1
  ensures var o := Compute(pp); |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> o.criteria[4].met == o.gateway_met && o.criteria[4].not_assessed == !o.gateway_assessed
{
  reveal Compute();
  reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey();
  var i := InOf(pp);
  var o := Compute(pp);
  assert o.code == Code(i) && o.reasons == Reasons(i) && o.malformed == Malformed(i) && o.applied == Applied(i) && o.major_raw == Major(i) && o.group_ref == GroupRef(i) && o.occurrences == i.gc && o.same_root == BoolOf(i.gs) && o.exempt == (BoolOf(i.ge) == ABool(true)) && o.gateway_met == GMet(i) && o.gateway_assessed == Assessed(i) && o.malicious_met == Single(i) && o.two_other == Two(i) && o.other_count == Other(i) && o.criteria == Crits(i) && o.qualifying == Qual(Crits(i)) && o.clock == Clock(i) && o.mismatch == Mismatch(i) && o.notes == Notes(i);
  CritsFacts(i); CountQual(Crits(i));
  assert |Qual(Crits(i))| == SOther(Crits(i)) == Other(i);
  assert o.qualifying == Qual(Crits(i)) && o.other_count == Other(i);
  assert |o.qualifying| == o.other_count;
}

lemma HD(pp: Opt)
  ensures var o := Compute(pp); |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("clients_affected_pct")).ANum? ==> (o.criteria[0].limbs[0].met <==> SNumIn(pp, U("clients_affected_pct")).r > 10.0)
  ensures var o := Compute(pp); |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("clients_affected_count")).ANum? ==> (o.criteria[0].limbs[1].met <==> SNumIn(pp, U("clients_affected_count")).r > 100000.0)
  ensures var o := Compute(pp); |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("duration_hours")).ANum? ==> (o.criteria[1].limbs[0].met <==> SNumIn(pp, U("duration_hours")).r > 24.0)
  ensures var o := Compute(pp); |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("critical_function_downtime_minutes")).ANum? ==> (o.criteria[1].limbs[1].met <==> SNumIn(pp, U("critical_function_downtime_minutes")).r > 120.0)
  ensures var o := Compute(pp); |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("member_states_affected_count")).ANum? ==> (o.criteria[2].met <==> SNumIn(pp, U("member_states_affected_count")).r >= 2.0) && (o.criteria[2].not_assessed ==> !SGiven(SMem(pp, U("member_states_affected_count"))))
  ensures var o := Compute(pp); |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("economic_impact_eur")).ANum? ==> (o.criteria[5].met <==> SNumIn(pp, U("economic_impact_eur")).r > 100000.0)
  ensures var o := Compute(pp); |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> (o.criteria[3].met <==> SMem(pp, U("data_loss_adverse_impact")) == Some(JBool(true))) && (o.criteria[6].met <==> SMem(pp, U("reputational_impact")) == Some(JBool(true)))
{
  reveal Compute();
  reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey();
  var i := InOf(pp);
  var o := Compute(pp);
  assert o.code == Code(i) && o.reasons == Reasons(i) && o.malformed == Malformed(i) && o.applied == Applied(i) && o.major_raw == Major(i) && o.group_ref == GroupRef(i) && o.occurrences == i.gc && o.same_root == BoolOf(i.gs) && o.exempt == (BoolOf(i.ge) == ABool(true)) && o.gateway_met == GMet(i) && o.gateway_assessed == Assessed(i) && o.malicious_met == Single(i) && o.two_other == Two(i) && o.other_count == Other(i) && o.criteria == Crits(i) && o.qualifying == Qual(Crits(i)) && o.clock == Clock(i) && o.mismatch == Mismatch(i) && o.notes == Notes(i);
  CritsFacts(i);
  GetSame(pp, U("clients_affected_pct")); GetSame(pp, U("clients_affected_count")); GetSame(pp, U("duration_hours")); GetSame(pp, U("critical_function_downtime_minutes"));
  GetSame(pp, U("member_states_affected_count")); GetSame(pp, U("economic_impact_eur")); GetSame(pp, U("data_loss_adverse_impact")); GetSame(pp, U("reputational_impact"));
}

lemma HE(pp: Opt)
  ensures var o := Compute(pp); o.clock.AClock? <==> SMem(pp, U("reporting_clock")).Some? && SMem(pp, U("reporting_clock")).v.JObj?
  ensures var o := Compute(pp); o.clock.AClock? ==> o.clock.j.JObj? && SKey(o.clock.j, U("consumed_from")) == Some(JStr(U("art-467-dora-incident-classifier"))) && SKey(o.clock.j, U("binding")) == Some(JBool(o.major_raw && !o.mismatch))
  ensures var o := Compute(pp); o.notes == (if o.clock.AClock? && o.mismatch then [NOTE_MISMATCH] else if o.clock.AClock? && !o.major_raw then [NOTE_NOT_MAJOR] else []) && (o.mismatch ==> o.clock.AClock?)
  ensures var o := Compute(pp); o.clock.AClock? && SMem(pp, U("reporting_clock")).Some? ==> forall kv :: kv in SPairs(SMem(pp, U("reporting_clock")).v) && kv.0 != U("consumed_from") && kv.0 != U("binding") && kv.0 != U("stages") ==> kv in SPairs(o.clock.j)
{
  reveal Compute();
  reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey();
  var i := InOf(pp);
  var o := Compute(pp);
  assert o.code == Code(i) && o.reasons == Reasons(i) && o.malformed == Malformed(i) && o.applied == Applied(i) && o.major_raw == Major(i) && o.group_ref == GroupRef(i) && o.occurrences == i.gc && o.same_root == BoolOf(i.gs) && o.exempt == (BoolOf(i.ge) == ABool(true)) && o.gateway_met == GMet(i) && o.gateway_assessed == Assessed(i) && o.malicious_met == Single(i) && o.two_other == Two(i) && o.other_count == Other(i) && o.criteria == Crits(i) && o.qualifying == Qual(Crits(i)) && o.clock == Clock(i) && o.mismatch == Mismatch(i) && o.notes == Notes(i);
  GetSame(pp, U("reporting_clock"));
  if HasClock(i) {
    var ps := i.rc.v.o;
    SetKeyFacts(ps, U("consumed_from"), JStr(U("art-467-dora-incident-classifier")));
    var p1 := SetKey(ps, U("consumed_from"), JStr(U("art-467-dora-incident-classifier")));
    SetKeyFacts(p1, U("binding"), JBool(Major(i) && !Mismatch(i)));
    var p2 := SetKey(p1, U("binding"), JBool(Major(i) && !Mismatch(i)));
    SetKeyFacts(p2, U("stages"), StagesOf(i));
  }
}

lemma HF(pp: Opt)
  ensures var o := Compute(pp); o.applied ==> SComplete(o) && !o.exempt && o.gateway_met && o.gateway_assessed && (o.malicious_met || o.two_other)
  ensures var o := Compute(pp); o.major_raw == (if SComplete(o) then o.applied else o.gateway_assessed && o.gateway_met && (o.malicious_met || o.two_other))
  ensures var o := Compute(pp); o.exempt == (SMem(pp, U("recurring_exemption_applies")) == Some(JBool(true))) && (o.code == U("major") ==> o.malicious_met || o.two_other || o.applied)
{
  reveal Compute();
  reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey();
  var i := InOf(pp);
  var o := Compute(pp);
  assert o.code == Code(i) && o.reasons == Reasons(i) && o.malformed == Malformed(i) && o.applied == Applied(i) && o.major_raw == Major(i) && o.group_ref == GroupRef(i) && o.occurrences == i.gc && o.same_root == BoolOf(i.gs) && o.exempt == (BoolOf(i.ge) == ABool(true)) && o.gateway_met == GMet(i) && o.gateway_assessed == Assessed(i) && o.malicious_met == Single(i) && o.two_other == Two(i) && o.other_count == Other(i) && o.criteria == Crits(i) && o.qualifying == Qual(Crits(i)) && o.clock == Clock(i) && o.mismatch == Mismatch(i) && o.notes == Notes(i);
  CodesDiffer();
  GetSame(pp, U("recurring_exemption_applies"));
}

lemma Fact0(pp: Opt)
  ensures var o := Compute(pp); o.code in SCODES && o.table_version == TABLE_VERSION && o.table_source == TABLE_SOURCE && o.note == NOTE
{
  HA(pp);
}

lemma Fact1(pp: Opt)
  ensures var o := Compute(pp); (o.code == U("malformed") <==> |o.malformed| > 0) && SSub(o.malformed, SNAMES)
{
  HA(pp);
}

lemma Fact2(pp: Opt)
  ensures var o := Compute(pp); o.warnings == (if o.code == U("major") then [U("REPORTING_OBLIGATION_TRIGGERED")] else [])
{
  HA(pp);
}

lemma Fact3(pp: Opt)
  ensures var o := Compute(pp); o.code == U("major") ==> o.gateway_met && o.gateway_assessed && o.major_raw && o.reasons == [if o.applied then U("MAJOR_RECURRING_AGGREGATION_ART_8_2") else if o.malicious_met then U("MAJOR_GATEWAY_PLUS_9_5_B_MALICIOUS_ACCESS") else U("MAJOR_GATEWAY_PLUS_TWO_OTHER_THRESHOLDS")]
{
  HA(pp);
}

lemma Fact4(pp: Opt)
  ensures var o := Compute(pp); o.code == U("not_evaluable") ==> o.reasons == (if !o.gateway_assessed then [U("GATEWAY_NOT_ASSESSED")] else []) + (if o.group_ref.AText? && (!o.occurrences.ANum? || o.same_root.NoBool?) then [U("RECURRING_GROUP_PARTIALLY_DECLARED")] else []) && |o.reasons| >= 1
{
  HA(pp);
}

lemma Fact5(pp: Opt)
  ensures var o := Compute(pp); o.code == U("malformed") ==> o.reasons == [U("MALFORMED_INPUTS")]
{
  HA(pp);
}

lemma Fact6(pp: Opt)
  ensures var o := Compute(pp); o.code == U("not_major") ==> o.gateway_assessed && !o.major_raw && o.reasons == (if SComplete(o) && o.exempt then [U("RECURRING_AGGREGATION_EXEMPT_ART_8_2")] else [])
{
  HA(pp);
}

lemma Fact7(pp: Opt)
  ensures var o := Compute(pp); (o.gateway_met <==> SMem(pp, U("critical_services_affected")) == Some(JBool(true))) && (o.gateway_assessed <==> SMem(pp, U("critical_services_affected")).Some? && SMem(pp, U("critical_services_affected")).v.JBool?)
{
  HB(pp);
}

lemma Fact8(pp: Opt)
  ensures var o := Compute(pp); (o.malicious_met <==> SMem(pp, U("malicious_access_successful")) == Some(JBool(true))) && (SMem(pp, U("malicious_access_successful")).Some? && SMem(pp, U("malicious_access_successful")).v != JNull && !SMem(pp, U("malicious_access_successful")).v.JBool? ==> U("malicious_access_successful") in o.malformed)
{
  HB(pp);
}

lemma Fact9(pp: Opt)
  ensures var o := Compute(pp); o.other_count == SOther(o.criteria) && 0 <= o.other_count <= 6 && o.two_other == (o.other_count >= 2)
{
  HC(pp);
}

lemma Fact10(pp: Opt)
  ensures var o := Compute(pp); o.qualifying == SQual(o.criteria) && |o.qualifying| == o.other_count
{
  HC(pp);
}

lemma Fact11(pp: Opt)
  ensures var o := Compute(pp); |o.criteria| == 7 && SIds(o.criteria) == SIDS
{
  HC(pp);
}

lemma Fact12(pp: Opt)
  ensures var o := Compute(pp); forall c :: c in o.criteria ==> (c.met <==> exists l :: l in c.limbs && l.met) && (c.not_assessed ==> !c.met) && |c.limbs| >= 1
{
  HC(pp);
}

lemma Fact13(pp: Opt)
  ensures var o := Compute(pp); |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> o.criteria[4].met == o.gateway_met && o.criteria[4].not_assessed == !o.gateway_assessed
{
  HC(pp);
}

lemma Fact14(pp: Opt)
  ensures var o := Compute(pp); |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("clients_affected_pct")).ANum? ==> (o.criteria[0].limbs[0].met <==> SNumIn(pp, U("clients_affected_pct")).r > 10.0)
{
  HD(pp);
}

lemma Fact15(pp: Opt)
  ensures var o := Compute(pp); |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("clients_affected_count")).ANum? ==> (o.criteria[0].limbs[1].met <==> SNumIn(pp, U("clients_affected_count")).r > 100000.0)
{
  HD(pp);
}

lemma Fact16(pp: Opt)
  ensures var o := Compute(pp); |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("duration_hours")).ANum? ==> (o.criteria[1].limbs[0].met <==> SNumIn(pp, U("duration_hours")).r > 24.0)
{
  HD(pp);
}

lemma Fact17(pp: Opt)
  ensures var o := Compute(pp); |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("critical_function_downtime_minutes")).ANum? ==> (o.criteria[1].limbs[1].met <==> SNumIn(pp, U("critical_function_downtime_minutes")).r > 120.0)
{
  HD(pp);
}

lemma Fact18(pp: Opt)
  ensures var o := Compute(pp); |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("member_states_affected_count")).ANum? ==> (o.criteria[2].met <==> SNumIn(pp, U("member_states_affected_count")).r >= 2.0) && (o.criteria[2].not_assessed ==> !SGiven(SMem(pp, U("member_states_affected_count"))))
{
  HD(pp);
}

lemma Fact19(pp: Opt)
  ensures var o := Compute(pp); |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("economic_impact_eur")).ANum? ==> (o.criteria[5].met <==> SNumIn(pp, U("economic_impact_eur")).r > 100000.0)
{
  HD(pp);
}

lemma Fact20(pp: Opt)
  ensures var o := Compute(pp); |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> (o.criteria[3].met <==> SMem(pp, U("data_loss_adverse_impact")) == Some(JBool(true))) && (o.criteria[6].met <==> SMem(pp, U("reputational_impact")) == Some(JBool(true)))
{
  HD(pp);
}

lemma Fact21(pp: Opt)
  ensures var o := Compute(pp); SMem(pp, U("critical_services_affected")).Some? && SMem(pp, U("critical_services_affected")).v != JNull && !SMem(pp, U("critical_services_affected")).v.JBool? ==> o.code == U("malformed") && U("critical_services_affected") in o.malformed
{
  HB(pp);
}

lemma Fact22(pp: Opt)
  ensures var o := Compute(pp); o.applied ==> SComplete(o) && !o.exempt && o.gateway_met && o.gateway_assessed && (o.malicious_met || o.two_other)
{
  HF(pp);
}

lemma Fact23(pp: Opt)
  ensures var o := Compute(pp); o.major_raw == (if SComplete(o) then o.applied else o.gateway_assessed && o.gateway_met && (o.malicious_met || o.two_other))
{
  HF(pp);
}

lemma Fact24(pp: Opt)
  ensures var o := Compute(pp); o.group_ref == (match SMem(pp, U("recurring_incident_group_ref")) case Some(JStr(s)) => if s == [] then NoText else AText(s) case _ => NoText)
{
  HB(pp);
}

lemma Fact25(pp: Opt)
  ensures var o := Compute(pp); o.clock.AClock? <==> SMem(pp, U("reporting_clock")).Some? && SMem(pp, U("reporting_clock")).v.JObj?
{
  HE(pp);
}

lemma Fact26(pp: Opt)
  ensures var o := Compute(pp); o.clock.AClock? ==> o.clock.j.JObj? && SKey(o.clock.j, U("consumed_from")) == Some(JStr(U("art-467-dora-incident-classifier"))) && SKey(o.clock.j, U("binding")) == Some(JBool(o.major_raw && !o.mismatch))
{
  HE(pp);
}

lemma Fact27(pp: Opt)
  ensures var o := Compute(pp); o.notes == (if o.clock.AClock? && o.mismatch then [NOTE_MISMATCH] else if o.clock.AClock? && !o.major_raw then [NOTE_NOT_MAJOR] else []) && (o.mismatch ==> o.clock.AClock?)
{
  HE(pp);
}

lemma Fact28(pp: Opt)
  ensures var o := Compute(pp); o.clock.AClock? && SMem(pp, U("reporting_clock")).Some? ==> forall kv :: kv in SPairs(SMem(pp, U("reporting_clock")).v) && kv.0 != U("consumed_from") && kv.0 != U("binding") && kv.0 != U("stages") ==> kv in SPairs(o.clock.j)
{
  HE(pp);
}

lemma Fact29(pp: Opt)
  ensures var o := Compute(pp); o.exempt == (SMem(pp, U("recurring_exemption_applies")) == Some(JBool(true))) && (o.code == U("major") ==> o.malicious_met || o.two_other || o.applied)
{
  HF(pp);
}

lemma Fact30(pp: Opt)
  ensures var o := Compute(pp); forall k | k in [0, 6, 7, 11, 12, 15, 16] :: SNAMES[k] in o.malformed <==> SMem(pp, SNAMES[k]).Some? && SMem(pp, SNAMES[k]).v != JNull && !SMem(pp, SNAMES[k]).v.JBool?
{ MalExact(pp); }

lemma Fact31(pp: Opt)
  ensures var o := Compute(pp); forall k | k in [1, 2, 3, 4, 5, 8, 9, 10, 13, 14] :: !SHasText(SMem(pp, SNAMES[k])) ==> (SNAMES[k] in o.malformed <==> SMem(pp, SNAMES[k]).Some? && SMem(pp, SNAMES[k]).v != JNull && SMem(pp, SNAMES[k]).v != JStr([]) && !SNumOk(SMem(pp, SNAMES[k]).v))
{ MalExact(pp); }

lemma Fact32(pp: Opt)
  ensures var o := Compute(pp); forall k | k in [17, 18] :: SNAMES[k] in o.malformed <==> SMem(pp, SNAMES[k]).Some? && SMem(pp, SNAMES[k]).v != JNull && SMem(pp, SNAMES[k]).v != JStr([]) && !(SMem(pp, SNAMES[k]).v.JStr? && IsoShape(SMem(pp, SNAMES[k]).v.s) && IsoMs(SMem(pp, SNAMES[k]).v.s).AnInt?)
{ MalExact(pp); }

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.code in SCODES && o.table_version == TABLE_VERSION && o.table_source == TABLE_SOURCE && o.note == NOTE
  ensures (o.code == U("malformed") <==> |o.malformed| > 0) && SSub(o.malformed, SNAMES)
  ensures forall k | k in [0, 6, 7, 11, 12, 15, 16] :: SNAMES[k] in o.malformed <==> SMem(pp, SNAMES[k]).Some? && SMem(pp, SNAMES[k]).v != JNull && !SMem(pp, SNAMES[k]).v.JBool?
  ensures forall k | k in [1, 2, 3, 4, 5, 8, 9, 10, 13, 14] :: !SHasText(SMem(pp, SNAMES[k])) ==> (SNAMES[k] in o.malformed <==> SMem(pp, SNAMES[k]).Some? && SMem(pp, SNAMES[k]).v != JNull && SMem(pp, SNAMES[k]).v != JStr([]) && !SNumOk(SMem(pp, SNAMES[k]).v))
  ensures forall k | k in [17, 18] :: SNAMES[k] in o.malformed <==> SMem(pp, SNAMES[k]).Some? && SMem(pp, SNAMES[k]).v != JNull && SMem(pp, SNAMES[k]).v != JStr([]) && !(SMem(pp, SNAMES[k]).v.JStr? && IsoShape(SMem(pp, SNAMES[k]).v.s) && IsoMs(SMem(pp, SNAMES[k]).v.s).AnInt?)
  ensures o.warnings == (if o.code == U("major") then [U("REPORTING_OBLIGATION_TRIGGERED")] else [])
  ensures o.code == U("major") ==> o.gateway_met && o.gateway_assessed && o.major_raw && o.reasons == [if o.applied then U("MAJOR_RECURRING_AGGREGATION_ART_8_2") else if o.malicious_met then U("MAJOR_GATEWAY_PLUS_9_5_B_MALICIOUS_ACCESS") else U("MAJOR_GATEWAY_PLUS_TWO_OTHER_THRESHOLDS")]
  ensures o.code == U("not_evaluable") ==> o.reasons == (if !o.gateway_assessed then [U("GATEWAY_NOT_ASSESSED")] else []) + (if o.group_ref.AText? && (!o.occurrences.ANum? || o.same_root.NoBool?) then [U("RECURRING_GROUP_PARTIALLY_DECLARED")] else []) && |o.reasons| >= 1
  ensures o.code == U("malformed") ==> o.reasons == [U("MALFORMED_INPUTS")]
  ensures o.code == U("not_major") ==> o.gateway_assessed && !o.major_raw && o.reasons == (if SComplete(o) && o.exempt then [U("RECURRING_AGGREGATION_EXEMPT_ART_8_2")] else [])
  ensures (o.gateway_met <==> SMem(pp, U("critical_services_affected")) == Some(JBool(true))) && (o.gateway_assessed <==> SMem(pp, U("critical_services_affected")).Some? && SMem(pp, U("critical_services_affected")).v.JBool?)
  ensures (o.malicious_met <==> SMem(pp, U("malicious_access_successful")) == Some(JBool(true)))
  ensures o.other_count == SOther(o.criteria) && 0 <= o.other_count <= 6 && o.two_other == (o.other_count >= 2)
  ensures o.qualifying == SQual(o.criteria) && |o.qualifying| == o.other_count
  ensures |o.criteria| == 7 && SIds(o.criteria) == SIDS
  ensures forall c :: c in o.criteria ==> (c.met <==> exists l :: l in c.limbs && l.met) && (c.not_assessed ==> !c.met) && |c.limbs| >= 1
  ensures |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> o.criteria[4].met == o.gateway_met && o.criteria[4].not_assessed == !o.gateway_assessed
  ensures |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("clients_affected_pct")).ANum? ==> (o.criteria[0].limbs[0].met <==> SNumIn(pp, U("clients_affected_pct")).r > 10.0)
  ensures |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("clients_affected_count")).ANum? ==> (o.criteria[0].limbs[1].met <==> SNumIn(pp, U("clients_affected_count")).r > 100000.0)
  ensures |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("duration_hours")).ANum? ==> (o.criteria[1].limbs[0].met <==> SNumIn(pp, U("duration_hours")).r > 24.0)
  ensures |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("critical_function_downtime_minutes")).ANum? ==> (o.criteria[1].limbs[1].met <==> SNumIn(pp, U("critical_function_downtime_minutes")).r > 120.0)
  ensures |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("member_states_affected_count")).ANum? ==> (o.criteria[2].met <==> SNumIn(pp, U("member_states_affected_count")).r >= 2.0) && (o.criteria[2].not_assessed ==> !SGiven(SMem(pp, U("member_states_affected_count"))))
  ensures |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("economic_impact_eur")).ANum? ==> (o.criteria[5].met <==> SNumIn(pp, U("economic_impact_eur")).r > 100000.0)
  ensures |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> (o.criteria[3].met <==> SMem(pp, U("data_loss_adverse_impact")) == Some(JBool(true))) && (o.criteria[6].met <==> SMem(pp, U("reputational_impact")) == Some(JBool(true)))
  ensures o.applied ==> SComplete(o) && !o.exempt && o.gateway_met && o.gateway_assessed && (o.malicious_met || o.two_other)
  ensures o.major_raw == (if SComplete(o) then o.applied else o.gateway_assessed && o.gateway_met && (o.malicious_met || o.two_other))
  ensures o.group_ref == (match SMem(pp, U("recurring_incident_group_ref")) case Some(JStr(s)) => if s == [] then NoText else AText(s) case _ => NoText)
  ensures o.clock.AClock? <==> SMem(pp, U("reporting_clock")).Some? && SMem(pp, U("reporting_clock")).v.JObj?
  ensures o.clock.AClock? ==> o.clock.j.JObj? && SKey(o.clock.j, U("consumed_from")) == Some(JStr(U("art-467-dora-incident-classifier"))) && SKey(o.clock.j, U("binding")) == Some(JBool(o.major_raw && !o.mismatch))
  ensures o.notes == (if o.clock.AClock? && o.mismatch then [NOTE_MISMATCH] else if o.clock.AClock? && !o.major_raw then [NOTE_NOT_MAJOR] else []) && (o.mismatch ==> o.clock.AClock?)
  ensures o.clock.AClock? && SMem(pp, U("reporting_clock")).Some? ==> forall kv :: kv in SPairs(SMem(pp, U("reporting_clock")).v) && kv.0 != U("consumed_from") && kv.0 != U("binding") && kv.0 != U("stages") ==> kv in SPairs(o.clock.j)
  ensures o.exempt == (SMem(pp, U("recurring_exemption_applies")) == Some(JBool(true))) && (o.code == U("major") ==> o.malicious_met || o.two_other || o.applied)
{
  Fact0(pp);
  Fact1(pp);
  Fact2(pp);
  Fact3(pp);
  Fact4(pp);
  Fact5(pp);
  Fact6(pp);
  Fact7(pp);
  Fact8(pp);
  Fact9(pp);
  Fact10(pp);
  Fact11(pp);
  Fact12(pp);
  Fact13(pp);
  Fact14(pp);
  Fact15(pp);
  Fact16(pp);
  Fact17(pp);
  Fact18(pp);
  Fact19(pp);
  Fact20(pp);
  Fact21(pp);
  Fact22(pp);
  Fact23(pp);
  Fact24(pp);
  Fact25(pp);
  Fact26(pp);
  Fact27(pp);
  Fact28(pp);
  Fact29(pp);
  Fact30(pp);
  Fact31(pp);
  Fact32(pp);
  o := Compute(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.code in SCODES && o.table_version == TABLE_VERSION && o.table_source == TABLE_SOURCE && o.note == NOTE;
  assert (o.code == U("malformed") <==> |o.malformed| > 0) && SSub(o.malformed, SNAMES);
  assert forall k | k in [0, 6, 7, 11, 12, 15, 16] :: SNAMES[k] in o.malformed <==> SMem(pp, SNAMES[k]).Some? && SMem(pp, SNAMES[k]).v != JNull && !SMem(pp, SNAMES[k]).v.JBool?;
  assert forall k | k in [1, 2, 3, 4, 5, 8, 9, 10, 13, 14] :: !SHasText(SMem(pp, SNAMES[k])) ==> (SNAMES[k] in o.malformed <==> SMem(pp, SNAMES[k]).Some? && SMem(pp, SNAMES[k]).v != JNull && SMem(pp, SNAMES[k]).v != JStr([]) && !SNumOk(SMem(pp, SNAMES[k]).v));
  assert forall k | k in [17, 18] :: SNAMES[k] in o.malformed <==> SMem(pp, SNAMES[k]).Some? && SMem(pp, SNAMES[k]).v != JNull && SMem(pp, SNAMES[k]).v != JStr([]) && !(SMem(pp, SNAMES[k]).v.JStr? && IsoShape(SMem(pp, SNAMES[k]).v.s) && IsoMs(SMem(pp, SNAMES[k]).v.s).AnInt?);
  assert o.warnings == (if o.code == U("major") then [U("REPORTING_OBLIGATION_TRIGGERED")] else []);
  assert o.code == U("major") ==> o.gateway_met && o.gateway_assessed && o.major_raw && o.reasons == [if o.applied then U("MAJOR_RECURRING_AGGREGATION_ART_8_2") else if o.malicious_met then U("MAJOR_GATEWAY_PLUS_9_5_B_MALICIOUS_ACCESS") else U("MAJOR_GATEWAY_PLUS_TWO_OTHER_THRESHOLDS")];
  assert o.code == U("not_evaluable") ==> o.reasons == (if !o.gateway_assessed then [U("GATEWAY_NOT_ASSESSED")] else []) + (if o.group_ref.AText? && (!o.occurrences.ANum? || o.same_root.NoBool?) then [U("RECURRING_GROUP_PARTIALLY_DECLARED")] else []) && |o.reasons| >= 1;
  assert o.code == U("malformed") ==> o.reasons == [U("MALFORMED_INPUTS")];
  assert o.code == U("not_major") ==> o.gateway_assessed && !o.major_raw && o.reasons == (if SComplete(o) && o.exempt then [U("RECURRING_AGGREGATION_EXEMPT_ART_8_2")] else []);
  assert (o.gateway_met <==> SMem(pp, U("critical_services_affected")) == Some(JBool(true))) && (o.gateway_assessed <==> SMem(pp, U("critical_services_affected")).Some? && SMem(pp, U("critical_services_affected")).v.JBool?);
  assert (o.malicious_met <==> SMem(pp, U("malicious_access_successful")) == Some(JBool(true)));
  assert o.other_count == SOther(o.criteria) && 0 <= o.other_count <= 6 && o.two_other == (o.other_count >= 2);
  assert o.qualifying == SQual(o.criteria) && |o.qualifying| == o.other_count;
  assert |o.criteria| == 7 && SIds(o.criteria) == SIDS;
  assert forall c :: c in o.criteria ==> (c.met <==> exists l :: l in c.limbs && l.met) && (c.not_assessed ==> !c.met) && |c.limbs| >= 1;
  assert |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> o.criteria[4].met == o.gateway_met && o.criteria[4].not_assessed == !o.gateway_assessed;
  assert |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("clients_affected_pct")).ANum? ==> (o.criteria[0].limbs[0].met <==> SNumIn(pp, U("clients_affected_pct")).r > 10.0);
  assert |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("clients_affected_count")).ANum? ==> (o.criteria[0].limbs[1].met <==> SNumIn(pp, U("clients_affected_count")).r > 100000.0);
  assert |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("duration_hours")).ANum? ==> (o.criteria[1].limbs[0].met <==> SNumIn(pp, U("duration_hours")).r > 24.0);
  assert |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("critical_function_downtime_minutes")).ANum? ==> (o.criteria[1].limbs[1].met <==> SNumIn(pp, U("critical_function_downtime_minutes")).r > 120.0);
  assert |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("member_states_affected_count")).ANum? ==> (o.criteria[2].met <==> SNumIn(pp, U("member_states_affected_count")).r >= 2.0) && (o.criteria[2].not_assessed ==> !SGiven(SMem(pp, U("member_states_affected_count"))));
  assert |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> SNumIn(pp, U("economic_impact_eur")).ANum? ==> (o.criteria[5].met <==> SNumIn(pp, U("economic_impact_eur")).r > 100000.0);
  assert |o.criteria| == 7 && |o.criteria[0].limbs| == 6 && |o.criteria[1].limbs| == 2 ==> (o.criteria[3].met <==> SMem(pp, U("data_loss_adverse_impact")) == Some(JBool(true))) && (o.criteria[6].met <==> SMem(pp, U("reputational_impact")) == Some(JBool(true)));
  assert o.applied ==> SComplete(o) && !o.exempt && o.gateway_met && o.gateway_assessed && (o.malicious_met || o.two_other);
  assert o.major_raw == (if SComplete(o) then o.applied else o.gateway_assessed && o.gateway_met && (o.malicious_met || o.two_other));
  assert o.group_ref == (match SMem(pp, U("recurring_incident_group_ref")) case Some(JStr(s)) => if s == [] then NoText else AText(s) case _ => NoText);
  assert o.clock.AClock? <==> SMem(pp, U("reporting_clock")).Some? && SMem(pp, U("reporting_clock")).v.JObj?;
  assert o.clock.AClock? ==> o.clock.j.JObj? && SKey(o.clock.j, U("consumed_from")) == Some(JStr(U("art-467-dora-incident-classifier"))) && SKey(o.clock.j, U("binding")) == Some(JBool(o.major_raw && !o.mismatch));
  assert o.notes == (if o.clock.AClock? && o.mismatch then [NOTE_MISMATCH] else if o.clock.AClock? && !o.major_raw then [NOTE_NOT_MAJOR] else []) && (o.mismatch ==> o.clock.AClock?);
  assert o.clock.AClock? && SMem(pp, U("reporting_clock")).Some? ==> forall kv :: kv in SPairs(SMem(pp, U("reporting_clock")).v) && kv.0 != U("consumed_from") && kv.0 != U("binding") && kv.0 != U("stages") ==> kv in SPairs(o.clock.j);
  assert o.exempt == (SMem(pp, U("recurring_exemption_applies")) == Some(JBool(true))) && (o.code == U("major") ==> o.malicious_met || o.two_other || o.applied);
}
// ---- Specification helpers, written independently of the functions above ----

opaque function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if ps == [] then None else if ps[0].0 != key then SFind(ps[1..], key) else Some(ps[0].1)
}

opaque function SMem(pp: Opt, key: seq<int>): Opt { match pp case Some(JObj(ps)) => SFind(ps, key) case _ => None }

// A number given as a JSON number (other shapes are left to the comparison).
opaque function SNumIn(pp: Opt, key: seq<int>): MNum { match SMem(pp, key) case Some(JNum(r)) => ANum(r) case _ => NoNum }

opaque predicate SGiven(v: Opt) { match v case None => false case Some(JNull) => false case _ => true }

opaque function SOther(cs: seq<Criterion>): int decreases |cs| { if cs == [] then 0 else (if cs[0].met && cs[0].id != U("criticality_of_services") then 1 else 0) + SOther(cs[1..]) }

opaque function SQual(cs: seq<Criterion>): seq<seq<int>> decreases |cs| { if cs == [] then [] else (if cs[0].met && cs[0].id != U("criticality_of_services") then [cs[0].id] else []) + SQual(cs[1..]) }

opaque function SIds(cs: seq<Criterion>): seq<seq<int>> decreases |cs| { if cs == [] then [] else [cs[0].id] + SIds(cs[1..]) }

const SIDS: seq<seq<int>> := [U("clients_counterparties_transactions"), U("duration"), U("geographical_spread"), U("data_losses"), U("criticality_of_services"), U("economic_impact"), U("reputational_impact")]

const SCODES: set<seq<int>> := {U("not_major"), U("major"), U("not_evaluable"), U("malformed")}

// a is b with some entries left out, the rest in b's order.
opaque predicate SSub(a: seq<seq<int>>, b: seq<seq<int>>) decreases |b| { a == [] || (b != [] && ((a[0] == b[0] && SSub(a[1..], b[1..])) || SSub(a, b[1..]))) }

const SNAMES: seq<seq<int>> := [U("critical_services_affected"), U("clients_affected_pct"), U("clients_affected_count"), U("financial_counterparts_affected_pct"),
  U("transactions_affected_number_pct"), U("transactions_affected_value_pct"), U("art_1_3_relevant_parties_affected"), U("reputational_impact"), U("duration_hours"),
  U("critical_function_downtime_minutes"), U("member_states_affected_count"), U("data_loss_adverse_impact"), U("malicious_access_successful"), U("economic_impact_eur"),
  U("recurring_occurrences_within_6_months"), U("recurring_same_root_cause"), U("recurring_exemption_applies"), U("awareness_at"), U("classification_at")]

opaque predicate SComplete(o: Out) { o.group_ref.AText? && o.occurrences.ANum? && o.occurrences.r >= 2.0 && o.same_root == ABool(true) }

opaque function SPairs(j: J): seq<(seq<int>, J)> { match j case JObj(ps) => ps case _ => [] }

opaque function SKey(j: J, key: seq<int>): Opt { SFind(SPairs(j), key) }
// ---- Lemmas tying the model's functions to the specification helpers ----

lemma FindSame(ps: seq<(seq<int>, J)>, key: seq<int>)
  ensures SFind(ps, key) == LookupPairs(ps, key)
  decreases |ps|
{ reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey(); 
  if ps != [] { FindSame(ps[1..], key); }
}

lemma BadSub(names: seq<seq<int>>, flags: seq<bool>)
  requires |names| == |flags|
  ensures SSub(Bad(names, flags), names)
  ensures forall i :: 0 <= i < |names| && flags[i] ==> names[i] in Bad(names, flags)
  ensures |Bad(names, flags)| > 0 <==> exists i :: 0 <= i < |flags| && flags[i]
  decreases |names|
{ reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey(); 
  if names != [] {
    BadSub(names[1..], flags[1..]);
    var rest0 := Bad(names[1..], flags[1..]);
    if flags[0] { assert Bad(names, flags) == [names[0]] + rest0; assert ([names[0]] + rest0)[1..] == rest0; assert SSub([names[0]] + rest0, names); }
    else { assert Bad(names, flags) == rest0; assert names != []; assert SSub(rest0, names[1..]); assert SSub(rest0, names); }
    forall i | 1 <= i < |names| && flags[i] ensures names[i] in Bad(names, flags) { assert names[1..][i - 1] == names[i] && flags[1..][i - 1] == flags[i]; }
    if exists i :: 0 <= i < |flags| && flags[i] { var i :| 0 <= i < |flags| && flags[i]; if i > 0 { assert flags[1..][i - 1]; } }
    if exists i :: 0 <= i < |flags[1..]| && flags[1..][i] { var i :| 0 <= i < |flags[1..]| && flags[1..][i]; assert flags[i + 1]; }
    var rest := Bad(names[1..], flags[1..]);
    if flags[0] { assert Bad(names, flags) == [names[0]] + rest; assert (Bad(names, flags))[1..] == rest; }
  }
}

lemma SetKeyFacts(ps: seq<(seq<int>, J)>, k: seq<int>, v: J)
  ensures SFind(SetKey(ps, k, v), k) == Some(v)
  ensures forall k2 :: k2 != k ==> SFind(SetKey(ps, k, v), k2) == SFind(ps, k2)
  ensures forall kv :: kv in ps && kv.0 != k ==> kv in SetKey(ps, k, v)
  decreases |ps|
{ reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey(); 
  if ps != [] && ps[0].0 != k {
    SetKeyFacts(ps[1..], k, v);
    assert SetKey(ps, k, v) == [ps[0]] + SetKey(ps[1..], k, v);
    forall k2 | k2 != k ensures SFind(SetKey(ps, k, v), k2) == SFind(ps, k2) { assert (SetKey(ps, k, v))[1..] == SetKey(ps[1..], k, v); }
    assert (SetKey(ps, k, v))[1..] == SetKey(ps[1..], k, v);
  } else if ps != [] {
    assert SetKey(ps, k, v) == [(k, v)] + ps[1..];
    assert (SetKey(ps, k, v))[1..] == ps[1..];
  }
}

lemma CountQual(cs: seq<Criterion>)
  ensures |SQual(cs)| == SOther(cs) && SQual(cs) == Qual(cs) && 0 <= SOther(cs) <= |cs|
  decreases |cs|
{ reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey(); 
  if cs != [] { CountQual(cs[1..]); }
}

lemma GetSame(pp: Opt, key: seq<int>)
  ensures SMem(pp, key) == Get(pp, key)
{ reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey(); 
  if pp.Some? && pp.v.JObj? { FindSame(pp.v.o, key); }
}

lemma MalSub(i: In)
  ensures SSub(Malformed(i), SNAMES) && (|Malformed(i)| > 0 <==> exists k :: 0 <= k < 19 && [BoolBad(i.g), NumBad(i.cp), NumBad(i.cc), NumBad(i.fp), NumBad(i.tn), NumBad(i.tv), BoolBad(i.rp), BoolBad(i.re), NumBad(i.dh), NumBad(i.dm), NumBad(i.ms),
    BoolBad(i.dl), BoolBad(i.ma), NumBad(i.ec), NumBad(i.gc), BoolBad(i.gs), BoolBad(i.ge), DeclaredBad(i.aw), DeclaredBad(i.cl)][k])
  ensures BoolBad(i.g) ==> U("critical_services_affected") in Malformed(i)
  ensures BoolBad(i.ma) ==> U("malicious_access_successful") in Malformed(i)
{ reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey(); 
  reveal Malformed();
  var fl := [BoolBad(i.g), NumBad(i.cp), NumBad(i.cc), NumBad(i.fp), NumBad(i.tn), NumBad(i.tv), BoolBad(i.rp), BoolBad(i.re), NumBad(i.dh), NumBad(i.dm), NumBad(i.ms),
    BoolBad(i.dl), BoolBad(i.ma), NumBad(i.ec), NumBad(i.gc), BoolBad(i.gs), BoolBad(i.ge), DeclaredBad(i.aw), DeclaredBad(i.cl)];
  assert MALFORMED_ORDER == SNAMES;
  BadSub(MALFORMED_ORDER, fl);
  assert MALFORMED_ORDER[0] == U("critical_services_affected") && MALFORMED_ORDER[12] == U("malicious_access_successful");
}

lemma COne(cs: seq<Criterion>)
  requires cs != []
  ensures SIds(cs) == [cs[0].id] + SIds(cs[1..])
  ensures SOther(cs) == (if cs[0].met && cs[0].id != U("criticality_of_services") then 1 else 0) + SOther(cs[1..])
{ reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey(); }

function OneC(c: Criterion): int { if c.met && c.id != U("criticality_of_services") then 1 else 0 }

lemma SevenC(cs: seq<Criterion>)
  requires |cs| == 7
  ensures SIds(cs) == [cs[0].id, cs[1].id, cs[2].id, cs[3].id, cs[4].id, cs[5].id, cs[6].id]
  ensures SOther(cs) == OneC(cs[0]) + OneC(cs[1]) + OneC(cs[2]) + OneC(cs[3]) + OneC(cs[4]) + OneC(cs[5]) + OneC(cs[6])
{ reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey(); 
  COne(cs); COne(cs[1..]); COne(cs[2..]); COne(cs[3..]); COne(cs[4..]); COne(cs[5..]); COne(cs[6..]);
  assert cs[1..][1..] == cs[2..] && cs[2..][1..] == cs[3..] && cs[3..][1..] == cs[4..] && cs[4..][1..] == cs[5..] && cs[5..][1..] == cs[6..] && cs[6..][1..] == [];
  assert cs[1..][0] == cs[1] && cs[2..][0] == cs[2] && cs[3..][0] == cs[3] && cs[4..][0] == cs[4] && cs[5..][0] == cs[5] && cs[6..][0] == cs[6];
  assert SIds([]) == [] && SOther([]) == 0;
}

lemma CTOne(bs: seq<bool>) requires bs != [] ensures CountTrue(bs) == (if bs[0] then 1 else 0) + CountTrue(bs[1..]) { reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey(); }

lemma CTSix(a: bool, b: bool, c: bool, d: bool, e: bool, f: bool)
  ensures CountTrue([a, b, c, d, e, f]) == (if a then 1 else 0) + (if b then 1 else 0) + (if c then 1 else 0) + (if d then 1 else 0) + (if e then 1 else 0) + (if f then 1 else 0)
{ reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey(); 
  var bs := [a, b, c, d, e, f];
  CTOne(bs); CTOne(bs[1..]); CTOne(bs[2..]); CTOne(bs[3..]); CTOne(bs[4..]); CTOne(bs[5..]);
  assert bs[1..][1..] == bs[2..] && bs[2..][1..] == bs[3..] && bs[3..][1..] == bs[4..] && bs[4..][1..] == bs[5..] && bs[5..][1..] == [];
}

lemma IdsDiffer()
  ensures U("clients_counterparties_transactions") != U("criticality_of_services") && U("duration") != U("criticality_of_services")
  ensures U("geographical_spread") != U("criticality_of_services") && U("data_losses") != U("criticality_of_services")
  ensures U("economic_impact") != U("criticality_of_services") && U("reputational_impact") != U("criticality_of_services")
{ reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey(); 
  assert |U("criticality_of_services")| == 23 && |U("duration")| == 8 && |U("data_losses")| == 11 && |U("economic_impact")| == 15 && |U("geographical_spread")| == 19 && |U("reputational_impact")| == 19;
  assert |U("clients_counterparties_transactions")| == 35;
}

lemma CodesDiffer()
  ensures U("malformed") != U("not_evaluable") && U("malformed") != U("major") && U("malformed") != U("not_major")
  ensures U("not_evaluable") != U("major") && U("not_evaluable") != U("not_major") && U("major") != U("not_major")
{ reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey(); 
  assert |U("malformed")| == 9 && |U("not_major")| == 9 && |U("major")| == 5 && |U("not_evaluable")| == 13;
  assert U("malformed")[0] == 'm' as int && U("not_major")[0] == 'n' as int;
}

lemma CritsFacts(i: In)
  ensures 0 <= Other(i) <= 6
  ensures var cs := Crits(i); |cs| == 7 && SIds(cs) == SIDS && SOther(cs) == Other(i) && |cs[0].limbs| == 6 && |cs[1].limbs| == 2
  ensures var cs := Crits(i); cs[4].met == GMet(i) && cs[4].not_assessed == !Assessed(i) && cs[2].met == GeoL(i) && cs[2].not_assessed == !i.ms.ANum? && cs[3].met == DataL(i) && cs[5].met == EconL(i) && cs[6].met == RepL(i)
  ensures var cs := Crits(i); cs[0].limbs[0].met == Gt(i.cp, 10.0) && cs[0].limbs[1].met == Gt(i.cc, 100000.0) && cs[1].limbs[0].met == Gt(i.dh, 24.0) && cs[1].limbs[1].met == Gt(i.dm, 120.0)
  ensures forall c :: c in Crits(i) ==> (c.met <==> exists l :: l in c.limbs && l.met) && (c.not_assessed ==> !c.met) && |c.limbs| >= 1
{ reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey(); 
  reveal Crits();
  var cs := Crits(i);
  SevenC(cs); IdsDiffer();
  CTSix(ClientsL(i), RepL(i), DurationL(i), GeoL(i), DataL(i), EconL(i));
  forall c | c in cs ensures (c.met <==> exists l :: l in c.limbs && l.met) && (c.not_assessed ==> !c.met) && |c.limbs| >= 1 {
    assert c == cs[0] || c == cs[1] || c == cs[2] || c == cs[3] || c == cs[4] || c == cs[5] || c == cs[6];
    if c == cs[0] { assert c.limbs[0] in c.limbs && c.limbs[1] in c.limbs && c.limbs[2] in c.limbs && c.limbs[3] in c.limbs && c.limbs[4] in c.limbs && c.limbs[5] in c.limbs; }
    else if c == cs[1] { assert c.limbs[0] in c.limbs && c.limbs[1] in c.limbs; }
    else { assert c.limbs[0] in c.limbs; }
  }
}

// ---- Witnesses ----

// An offset is written with or without its colon, and 24 hours of offset is not one.
lemma WitnessZone()
  ensures Zone(U("x+01:30"), 1) == AnInt(90) && Zone(U("x+0130"), 1) == AnInt(90) && Zone(U("x-01:30"), 1) == AnInt(-90) && Zone(U("x+24:00"), 1) == NoInt && Zone(U("xZ"), 1) == AnInt(0)
{ reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey(); 
  assert Val(U("x+01:30"), 2, 2) == 1 && Val(U("x+01:30"), 5, 2) == 30;
  assert Val(U("x+0130"), 2, 2) == 1 && Val(U("x+0130"), 4, 2) == 30;
  assert Val(U("x-01:30"), 2, 2) == 1 && Val(U("x-01:30"), 5, 2) == 30;
  assert Val(U("x+24:00"), 2, 2) == 24;
}

// Days are counted on the proleptic Gregorian calendar: 1970-01-01 is day 0, February 2024 has 29 days and February 2026 has 28.
lemma WitnessDays()
  ensures DaysFromCivil(1970, 1, 1) == 0 && DaysFromCivil(2024, 3, 1) - DaysFromCivil(2024, 2, 1) == 29 && DaysFromCivil(2026, 3, 1) - DaysFromCivil(2026, 2, 1) == 28
  ensures DaysFromCivil(2026, 2, 1) + 30 - 1 == DaysFromCivil(2026, 3, 1) + 2 - 1
{ reveal SFind(), SMem(), SNumIn(), SGiven(), SOther(), SQual(), SIds(), SSub(), SComplete(), SPairs(), SKey(); }

// ---- The malformed list entry by entry ----
// Text inside a number field (the driver refuses it: Number() of text is not modelled).
opaque predicate SHasText(v: Opt) { v.Some? && STextIn(v.v) }
predicate STextIn(j: J) { (j.JStr? && j.s != []) || (j.JArr? && exists e | e in j.a :: STextIn(e)) }
// Number() gives a number: a number, a boolean, or an array read as text that is empty or one number.
opaque predicate SNumOk(j: J) { j.JNum? || j.JBool? || (j.JArr? && SArrOk(j.a)) }
predicate SArrOk(a: seq<J>) decreases a { |a| == 0 || (|a| == 1 && (a[0].JNum? || a[0] == JNull || a[0] == JStr([]) || (a[0].JArr? && SArrOk(a[0].a)))) }

lemma SNamesDistinct()
  ensures forall a, b | 0 <= a < b < |SNAMES| :: SNAMES[a] != SNAMES[b]
{
  assert |SNAMES| == 19;
  assert |SNAMES[0]| == 26 && |SNAMES[1]| == 20 && |SNAMES[2]| == 22 && |SNAMES[3]| == 35 && |SNAMES[4]| == 32 && |SNAMES[5]| == 31 && |SNAMES[6]| == 33 && |SNAMES[7]| == 19 && |SNAMES[8]| == 14 && |SNAMES[9]| == 34;
  assert |SNAMES[10]| == 28 && |SNAMES[11]| == 24 && |SNAMES[12]| == 27 && |SNAMES[13]| == 19 && |SNAMES[14]| == 37 && |SNAMES[15]| == 25 && |SNAMES[16]| == 27 && |SNAMES[17]| == 12 && |SNAMES[18]| == 17;
  assert SNAMES[7][0] == 'r' as int && SNAMES[13][0] == 'e' as int && SNAMES[12][0] == 'm' as int && SNAMES[16][0] == 'r' as int;
}
lemma BadIn(names: seq<seq<int>>, flags: seq<bool>, x: seq<int>)
  requires |names| == |flags| && x in Bad(names, flags)
  ensures x in names
  decreases |names|
{ if |names| > 0 && !(flags[0] && x == names[0]) { BadIn(names[1..], flags[1..], x); } }
lemma BadExact(names: seq<seq<int>>, flags: seq<bool>, i: int)
  requires |names| == |flags| && 0 <= i < |names|
  requires forall a, b | 0 <= a < b < |names| :: names[a] != names[b]
  ensures names[i] in Bad(names, flags) <==> flags[i]
  decreases |names|
{
  var rest := Bad(names[1..], flags[1..]);
  assert Bad(names, flags) == (if flags[0] then [names[0]] else []) + rest;
  assert forall a, b | 0 <= a < b < |names[1..]| :: names[1..][a] != names[1..][b] by { forall a, b | 0 <= a < b < |names[1..]| ensures names[1..][a] != names[1..][b] { assert names[1..][a] == names[a + 1] && names[1..][b] == names[b + 1]; } }
  if i == 0 {
    if names[0] in rest { BadIn(names[1..], flags[1..], names[0]); var j :| 0 <= j < |names[1..]| && names[1..][j] == names[0]; assert names[j + 1] == names[0]; }
  } else {
    BadExact(names[1..], flags[1..], i - 1);
    assert names[1..][i - 1] == names[i] && flags[1..][i - 1] == flags[i];
  }
}
lemma ArrOkL(a: seq<J>) ensures ArrNum(a).NaN? <==> !SArrOk(a) decreases a { if |a| == 1 && a[0].JArr? { ArrOkL(a[0].a); } }
lemma NumBadL(v: Opt) ensures NumBad(NumOf(v)) <==> v.Some? && v.v != JNull && v.v != JStr([]) && !SNumOk(v.v)
{ reveal SGiven(), SNumOk(); if v.Some? && v.v.JArr? { ArrOkL(v.v.a); } }
lemma MalExact(pp: Opt)
  ensures var o := Compute(pp); forall k | k in [0, 6, 7, 11, 12, 15, 16] :: SNAMES[k] in o.malformed <==> SMem(pp, SNAMES[k]).Some? && SMem(pp, SNAMES[k]).v != JNull && !SMem(pp, SNAMES[k]).v.JBool?
  ensures var o := Compute(pp); forall k | k in [1, 2, 3, 4, 5, 8, 9, 10, 13, 14] :: SNAMES[k] in o.malformed <==> SMem(pp, SNAMES[k]).Some? && SMem(pp, SNAMES[k]).v != JNull && SMem(pp, SNAMES[k]).v != JStr([]) && !SNumOk(SMem(pp, SNAMES[k]).v)
  ensures var o := Compute(pp); forall k | k in [17, 18] :: SNAMES[k] in o.malformed <==> SMem(pp, SNAMES[k]).Some? && SMem(pp, SNAMES[k]).v != JNull && SMem(pp, SNAMES[k]).v != JStr([]) && !(SMem(pp, SNAMES[k]).v.JStr? && IsoShape(SMem(pp, SNAMES[k]).v.s) && IsoMs(SMem(pp, SNAMES[k]).v.s).AnInt?)
{
  MalCore(pp);
  forall k | 0 <= k < 19 ensures SMem(pp, SNAMES[k]) == Get(pp, SNAMES[k]) { GetSame(pp, SNAMES[k]); }
  MalBools(pp); MalNums(pp); MalDates(pp);
}
function FlagsOf(i: In): seq<bool> {
  [BoolBad(i.g), NumBad(i.cp), NumBad(i.cc), NumBad(i.fp), NumBad(i.tn), NumBad(i.tv), BoolBad(i.rp), BoolBad(i.re), NumBad(i.dh), NumBad(i.dm), NumBad(i.ms),
    BoolBad(i.dl), BoolBad(i.ma), NumBad(i.ec), NumBad(i.gc), BoolBad(i.gs), BoolBad(i.ge), DeclaredBad(i.aw), DeclaredBad(i.cl)]
}
lemma MalCore(pp: Opt)
  ensures forall k | 0 <= k < 19 :: SNAMES[k] in Compute(pp).malformed <==> FlagsOf(InOf(pp))[k]
{
  reveal Compute(); reveal Malformed();
  var fl := FlagsOf(InOf(pp));
  assert MALFORMED_ORDER == SNAMES;
  assert Compute(pp).malformed == Bad(SNAMES, fl);
  SNamesDistinct();
  forall k | 0 <= k < 19 ensures SNAMES[k] in Compute(pp).malformed <==> fl[k] { BadExact(SNAMES, fl, k); }
}
lemma MalBools(pp: Opt)
  ensures forall k | k in [0, 6, 7, 11, 12, 15, 16] :: FlagsOf(InOf(pp))[k] <==> Get(pp, SNAMES[k]).Some? && Get(pp, SNAMES[k]).v != JNull && !Get(pp, SNAMES[k]).v.JBool?
{}
lemma MalNums(pp: Opt)
  ensures forall k | k in [1, 2, 3, 4, 5, 8, 9, 10, 13, 14] :: FlagsOf(InOf(pp))[k] <==> Get(pp, SNAMES[k]).Some? && Get(pp, SNAMES[k]).v != JNull && Get(pp, SNAMES[k]).v != JStr([]) && !SNumOk(Get(pp, SNAMES[k]).v)
{ forall k | k in [1, 2, 3, 4, 5, 8, 9, 10, 13, 14] ensures FlagsOf(InOf(pp))[k] == NumBad(NumOf(Get(pp, SNAMES[k]))) {} forall k | 0 <= k < 19 { NumBadL(Get(pp, SNAMES[k])); } }
lemma MalDates(pp: Opt)
  ensures forall k | k in [17, 18] :: FlagsOf(InOf(pp))[k] <==> Get(pp, SNAMES[k]).Some? && Get(pp, SNAMES[k]).v != JNull && Get(pp, SNAMES[k]).v != JStr([]) && !(Get(pp, SNAMES[k]).v.JStr? && IsoShape(Get(pp, SNAMES[k]).v.s) && IsoMs(Get(pp, SNAMES[k]).v.s).AnInt?)
{}
