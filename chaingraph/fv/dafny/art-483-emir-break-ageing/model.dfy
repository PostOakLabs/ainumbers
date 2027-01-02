// Model of the EMIR reconciliation break-ageing tool: compute(pp).output_payload.
// compliance_flags, buildArtifact and the hash are not modelled.
// JSON values as the driver tags them. Every test on a value is made in this model.
// A number is carried as its JavaScript String() form: exact, and only compared or echoed.
datatype KV = KV(k: string, v: J)
datatype J = JU | JN | JB(b: bool) | JNum(s: string) | JS(s: string) | JA(xs: seq<J>) | JO(kvs: seq<KV>)

function {:opaque} Lookup(kvs: seq<KV>, k: string): J
  decreases |kvs|
{
  if |kvs| == 0 then JU else if kvs[0].k == k then kvs[0].v else Lookup(kvs[1..], k)
}
function Get(v: J, k: string): J { if v.JO? then Lookup(v.kvs, k) else JU }
predicate Nullish(v: J) { v.JU? || v.JN? }
predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(s) => s != "0"
  case JS(s) => s != ""
  case JA(_) => true
  case JO(_) => true
}
// JavaScript ===: two objects or arrays parsed from JSON are never the same reference.
predicate SEq(a: J, b: J) { !a.JA? && !a.JO? && a == b }
// destructuring default: applies to undefined only
function Def(v: J, d: J): J { if v.JU? then d else v }
// the ?? null operator
function OrNull(v: J): J { if Nullish(v) then JN else v }

function Digit(d: int): char requires 0 <= d < 10 { "0123456789"[d] }
function {:opaque} NatStr(n: nat): string
  decreases n
{
  if n < 10 then [Digit(n)] else NatStr(n / 10) + [Digit(n % 10)]
}

function F(k: string, v: J): KV { KV(k, v) }
function IntStr(i: int): string { if i < 0 then "-" + NatStr(0 - i) else NatStr(i) }
function N(i: int): J { JNum(IntStr(i)) }
function T(s: string): J { JS(s) }
function B(b: bool): J { JB(b) }
function Texts(l: seq<string>): J { JA(seq(|l|, i requires 0 <= i < |l| => JS(l[i]))) }

function Digit2(d: int): char { if 0 <= d < 10 then "0123456789"[d] else '?' }
predicate Digits(s: string) { |s| > 0 && forall i :: 0 <= i < |s| ==> '0' <= s[i] <= '9' }
function {:opaque} Nat(s: string): int
  decreases |s|
{
  if |s| == 0 then 0 else Nat(s[..|s| - 1]) * 10 + (if '0' <= s[|s| - 1] <= '9' then s[|s| - 1] as int - '0' as int else 0)
}
function {:opaque} Dot(s: string): int
  decreases |s|
  ensures 0 <= Dot(s) <= |s|
{
  if |s| == 0 || s[0] == '.' then 0 else 1 + Dot(s[1..])
}
function Whole(s: string): string { s[..Dot(s)] }
function Frac(s: string): string { if Dot(s) < |s| then s[Dot(s) + 1..] else "" }
predicate Plain(s: string) { Digits(Whole(s)) && |Whole(s)| <= 12 && (Dot(s) == |s| || (Digits(Frac(s)) && |Frac(s)| <= 2)) }
function Unsigned(s: string): string { if |s| > 0 && s[0] == '-' then s[1..] else s }
function Magnitude(s: string): int { Nat(Whole(s)) * 100 + (if |Frac(s)| == 1 then Nat(Frac(s)) * 10 else Nat(Frac(s))) }
function Signed(s: string): int { if |s| > 0 && s[0] == '-' then 0 - Magnitude(Unsigned(s)) else Magnitude(Unsigned(s)) }
// shapes of Number(v) the model does not follow
predicate Odd(v: J)
{
  v.JA? || v.JO? || (v.JS? && v.s != "" && !Plain(Unsigned(v.s))) || (v.JNum? && v.s != "Infinity" && v.s != "-Infinity" && !Plain(Unsigned(v.s)))
}
// Number(v) in cents when it is finite, otherwise the default d
function Cents(v: J, d: int): int
{
  match v
  case JU => d
  case JN => 0
  case JB(b) => if b then 100 else 0
  case JNum(s) => if Plain(Unsigned(s)) then Signed(s) else d
  case JS(s) => if s == "" then 0 else if Plain(Unsigned(s)) then Signed(s) else d
  case _ => d
}
function Abs(x: int): int { if x < 0 then 0 - x else x }
// c / 10^places written as JavaScript writes it: trailing zeros dropped
function {:opaque} FracText(r: nat, places: nat): string
  decreases places
{
  if places == 0 || r == 0 then "" else
  var p := Pow10(places - 1);
  if p == 0 then "" else [Digit2(r / p)] + FracText(r % p, places - 1)
}
function {:opaque} Pow10(n: nat): nat
  decreases n
{
  if n == 0 then 1 else 10 * Pow10(n - 1)
}
function DecText(c: int, places: nat): string
{
  var a: nat := Abs(c);
  var p := Pow10(places);
  if p == 0 || a / p < 0 then "" else
  (if c < 0 then "-" else "") + NatStr(a / p) + (if a % p == 0 then "" else "." + FracText(a % p, places))
}
function M(c: int): J { JNum(DecText(c, 2)) }

datatype Clock = Clock(deadline: string, status: string)
datatype Brk = Brk(key: string, uti: J, field: J, status: string, first: J, age: J, bucket: string, recurrence: int, clock: J)
datatype Closed = Closed(key: string, uti: J, field: J, first: J)
datatype Out = Out(refused: bool, unmodelled: bool, evaluated: J, total: nat, fresh_count: nat, persisting: nat, closed_count: nat, escalated: nat, breaks: seq<Brk>, closed: seq<Closed>, note: string)
const NOTE: string := "Deterministic ageing of a current EMIR reconciliation break set diffed against a prior sealed break set by stable break_key. Ageing buckets and the escalation clock are policy-supplied per cycle, reusing the art-428-cyber-incident-clock deadline-vs-evaluated_at pattern (first_seen_at + policy limit vs evaluated_at)."
const DAY: int := 86400000
function Policy(pp: J): J { var p := Get(pp, "policy"); if Truthy(p) then p else JO([]) }
function List(v: J): seq<J> { if v.JA? then v.xs else [] }
function CurrentSet(pp: J): seq<J> { List(Get(pp, "current_break_set")) }
function PriorSet(pp: J): seq<J> { List(Get(pp, "prior_sealed_break_set")) }
function Limits(pp: J): seq<J> { List(Get(Policy(pp), "ageing_limits")) }
predicate IsStr(v: J) { v.JS? && v.s != "" }
function StrOrNull(v: J): J { if IsStr(v) then v else JN }
predicate Keyed(b: J) { Truthy(b) && IsStr(Get(b, "break_key")) }
// whole numbers only: absent, null, a boolean or an integer of at most six digits
predicate WholeOdd(v: J) { !(v.JU? || v.JN? || v.JB? || (v.JNum? && Plain(Unsigned(v.s)) && Dot(Unsigned(v.s)) == |Unsigned(v.s)| && |Unsigned(v.s)| <= 6)) }
function WholeOf(v: J, d: int): int { Cents(v, d * 100) / 100 }

// dates: only YYYY-MM-DD, YYYY-MM-DDTHH:MM:SSZ and YYYY-MM-DDTHH:MM:SS.sssZ, a real calendar day from 1970 on
predicate Dg(c: char) { '0' <= c <= '9' }
function V(c: char): int { if Dg(c) then c as int - '0' as int else 0 }
function Two(s: string, i: int): int requires 0 <= i && i + 2 <= |s| { V(s[i]) * 10 + V(s[i + 1]) }
predicate DateShape(s: string)
{
  |s| >= 10 && Dg(s[0]) && Dg(s[1]) && Dg(s[2]) && Dg(s[3]) && s[4] == '-' && Dg(s[5]) && Dg(s[6]) && s[7] == '-' && Dg(s[8]) && Dg(s[9]) &&
  (|s| == 10 || ((|s| == 20 || |s| == 24) && s[10] == 'T' && Dg(s[11]) && Dg(s[12]) && s[13] == ':' && Dg(s[14]) && Dg(s[15]) && s[16] == ':' && Dg(s[17]) && Dg(s[18]) && (if |s| == 20 then s[19] == 'Z' else s[19] == '.' && Dg(s[20]) && Dg(s[21]) && Dg(s[22]) && s[23] == 'Z')))
}
function Year(s: string): int requires |s| >= 4 { Two(s, 0) * 100 + Two(s, 2) }
predicate Leap(y: int) { y % 4 == 0 && (y % 100 != 0 || y % 400 == 0) }
function MonthDays(y: int, m: int): int { if m == 2 then (if Leap(y) then 29 else 28) else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31 }
function YearStart(y: int): int { 365 * (y - 1970) + (y - 1969) / 4 - (y - 1901) / 100 + (y - 1601) / 400 }
function {:opaque} BeforeMonth(y: int, m: int): int
  decreases m
{
  if m <= 1 then 0 else BeforeMonth(y, m - 1) + MonthDays(y, m - 1)
}
predicate Dated(s: string)
{
  DateShape(s) && 1970 <= Year(s) && 1 <= Two(s, 5) <= 12 && 1 <= Two(s, 8) <= MonthDays(Year(s), Two(s, 5)) && (|s| == 10 || (Two(s, 11) < 24 && Two(s, 14) < 60 && Two(s, 17) < 60))
}
function Ms(s: string): int requires Dated(s)
{
  (YearStart(Year(s)) + BeforeMonth(Year(s), Two(s, 5)) + Two(s, 8) - 1) * DAY + (if |s| == 10 then 0 else Two(s, 11) * 3600000 + Two(s, 14) * 60000 + Two(s, 17) * 1000 + (if |s| == 24 then V(s[20]) * 100 + Two(s, 21) else 0))
}
predicate Parses(v: J) { v.JS? && Dated(v.s) }
predicate DateOdd(v: J) { IsStr(v) && !Dated(v.s) }

// milliseconds back to a calendar string
function {:opaque} Pad(n: int, w: nat): string
  decreases w
{
  if w == 0 then "" else Pad(n / 10, w - 1) + [Digit2(n % 10)]
}
function {:opaque} FindYear(day: int, y: int): int
  decreases day - YearStart(y), 1000000 - y
{
  if y >= 1000000 || day < YearStart(y + 1) || day - YearStart(y + 1) >= day - YearStart(y) then y else FindYear(day, y + 1)
}
function {:opaque} FindMonth(rest: int, y: int, m: int): int
  decreases 12 - m
{
  if m >= 12 || rest < BeforeMonth(y, m + 1) then m else FindMonth(rest, y, m + 1)
}
function Iso(ms: int): string
{
  var day := ms / DAY;
  var t := ms % DAY;
  var y := FindYear(day, 1968 + day / 366);
  var rest := day - YearStart(y);
  var m := FindMonth(rest, y, 1);
  (if y > 9999 then "+" + Pad(y, 6) else Pad(y, 4)) + "-" + Pad(m, 2) + "-" + Pad(rest - BeforeMonth(y, m) + 1, 2) + "T" + Pad(t / 3600000, 2) + ":" + Pad(t / 60000 % 60, 2) + ":" + Pad(t / 1000 % 60, 2) + "." + Pad(t % 1000, 3) + "Z"
}

// the last prior entry with a key wins; keys keep the order of their first entry
function {:opaque} PriorOf(l: seq<J>, k: string): J
  decreases |l|
{
  if |l| == 0 then JN
  else if Keyed(l[|l| - 1]) && Get(l[|l| - 1], "break_key") == JS(k) then l[|l| - 1]
  else PriorOf(l[..|l| - 1], k)
}
function {:opaque} Keys(l: seq<J>): seq<string>
  decreases |l|
{
  if |l| == 0 then [] else
  var d := Keys(l[..|l| - 1]);
  var b := l[|l| - 1];
  if Keyed(b) && Get(b, "break_key").s !in d then d + [Get(b, "break_key").s] else d
}
function {:opaque} KeyedOnly(l: seq<J>): seq<J>
  decreases |l|
{
  if |l| == 0 then [] else (if Keyed(l[0]) then [l[0]] else []) + KeyedOnly(l[1..])
}
function Evaluated(pp: J): J { Get(Policy(pp), "evaluated_at") }
function EscalationRaw(pp: J): J { Get(Policy(pp), "escalation_days") }
predicate HasEscalation(pp: J) { !EscalationRaw(pp).JU? }
function BucketName(b: J): string { if IsStr(Get(b, "bucket_name")) then Get(b, "bucket_name").s else "unnamed" }
predicate Fits(b: J, age: int) { Truthy(b) && age >= WholeOf(Get(b, "min_days"), 0) && (Get(b, "max_days").JU? || age <= WholeOf(Get(b, "max_days"), 0)) }
function {:opaque} Bucket(l: seq<J>, age: int): string
  decreases |l|
{
  if |l| == 0 then "unbucketed" else if Fits(l[0], age) then BucketName(l[0]) else Bucket(l[1..], age)
}
function Recurrence(prior: J): int
{
  if !Truthy(prior) then 1 else
  var r := Get(prior, "recurrence_count");
  (if r.JU? then 1 else WholeOf(r, 1)) + 1
}
function FirstSeen(pp: J, prior: J): J
{
  if Truthy(prior) && Parses(Get(prior, "first_seen_at")) then Get(prior, "first_seen_at") else Evaluated(pp)
}
function AgeOf(pp: J, first: J): int
{
  if Parses(Evaluated(pp)) && Parses(first) then
    var d := (Ms(Evaluated(pp).s) - Ms(first.s)) / DAY;
    if d < 0 then 0 else d
  else 0
}
predicate Dates(pp: J, first: J) { Parses(Evaluated(pp)) && Parses(first) }
function Deadline(pp: J, first: J): int { if Parses(first) then Ms(first.s) + WholeOf(EscalationRaw(pp), 0) * DAY else 0 }
predicate Passed(pp: J, first: J) { HasEscalation(pp) && Parses(first) && Parses(Evaluated(pp)) && Ms(Evaluated(pp).s) >= Deadline(pp, first) }
function ClockOf(pp: J, first: J): J
{
  if HasEscalation(pp) && Parses(first) then
    JO([F("deadline_iso", T(Iso(Deadline(pp, first)))), F("escalation_status", T(if !Parses(Evaluated(pp)) then "unknown" else if Passed(pp, first) then "breached" else "on_track"))])
  else JN
}
function BreakOf(pp: J, b: J): Brk
{
  var k := if IsStr(Get(b, "break_key")) then Get(b, "break_key").s else "";
  var prior := PriorOf(PriorSet(pp), k);
  var first := FirstSeen(pp, prior);
  Brk(k, StrOrNull(Get(b, "uti")), StrOrNull(Get(b, "field_name")), if Truthy(prior) then "persisting" else "newly_opened",
    if Parses(first) then T(Iso(Ms(first.s))) else JN,
    if Dates(pp, first) then N(AgeOf(pp, first)) else JN,
    if Dates(pp, first) then Bucket(Limits(pp), AgeOf(pp, first)) else "unbucketed",
    Recurrence(prior), ClockOf(pp, first))
}
function BreaksOf(pp: J): seq<Brk> { var l := KeyedOnly(CurrentSet(pp)); seq(|l|, i requires 0 <= i < |l| => BreakOf(pp, l[i])) }
function {:opaque} CountStatus(l: seq<Brk>, s: string): nat
  decreases |l|
{
  if |l| == 0 then 0 else (if l[0].status == s then 1 else 0) + CountStatus(l[1..], s)
}
function {:opaque} CountPassed(pp: J, l: seq<J>): nat
  decreases |l|
{
  if |l| == 0 then 0 else
  var k := if IsStr(Get(l[0], "break_key")) then Get(l[0], "break_key").s else "";
  (if Passed(pp, FirstSeen(pp, PriorOf(PriorSet(pp), k))) then 1 else 0) + CountPassed(pp, l[1..])
}
predicate {:opaque} InCurrent(pp: J, k: string) { exists i :: 0 <= i < |CurrentSet(pp)| && Keyed(CurrentSet(pp)[i]) && Get(CurrentSet(pp)[i], "break_key") == JS(k) }
function {:opaque} ClosedKeys(pp: J, keys: seq<string>): seq<string>
  decreases |keys|
{
  if |keys| == 0 then [] else (if InCurrent(pp, keys[0]) then [] else [keys[0]]) + ClosedKeys(pp, keys[1..])
}
function ClosedOf(pp: J): seq<Closed>
{
  var k := ClosedKeys(pp, Keys(PriorSet(pp)));
  seq(|k|, i requires 0 <= i < |k| => var p := PriorOf(PriorSet(pp), k[i]); Closed(k[i], StrOrNull(Get(p, "uti")), StrOrNull(Get(p, "field_name")), StrOrNull(Get(p, "first_seen_at"))))
}
predicate LimitOdd(b: J) { Truthy(b) && (WholeOdd(Get(b, "min_days")) || WholeOdd(Get(b, "max_days"))) }
predicate EntryOdd(b: J) { Keyed(b) && (DateOdd(Get(b, "first_seen_at")) || WholeOdd(Get(b, "recurrence_count"))) }
predicate Outside(pp: J)
{
  WholeOdd(EscalationRaw(pp)) || WholeOf(EscalationRaw(pp), 0) < 0 || DateOdd(Evaluated(pp)) || (exists i :: 0 <= i < |Limits(pp)| && LimitOdd(Limits(pp)[i])) || (exists i :: 0 <= i < |PriorSet(pp)| && EntryOdd(PriorSet(pp)[i]))
}
function ClockJson(b: Brk): J { b.clock }
function BrkJson(b: Brk): J { JO([F("break_key", T(b.key)), F("uti", b.uti), F("field_name", b.field), F("status", T(b.status)), F("first_seen_at", b.first), F("age_days", b.age), F("ageing_bucket", T(b.bucket)), F("recurrence_count", N(b.recurrence)), F("escalation_clock", b.clock)]) }
function ClosedJson(c: Closed): J { JO([F("break_key", T(c.key)), F("uti", c.uti), F("field_name", c.field), F("first_seen_at", c.first)]) }
function Payload(o: Out): J
{
  JO([F("evaluated_at", o.evaluated), F("total_current", N(o.total)), F("newly_opened_count", N(o.fresh_count)), F("persisting_count", N(o.persisting)), F("newly_closed_count", N(o.closed_count)), F("escalation_breached_count", N(o.escalated)), F("breaks", JA(seq(|o.breaks|, i requires 0 <= i < |o.breaks| => BrkJson(o.breaks[i])))), F("newly_closed", JA(seq(|o.closed|, i requires 0 <= i < |o.closed| => ClosedJson(o.closed[i])))), F("note", T(o.note))])
}

lemma WitnessDates()
  ensures YearStart(1970) == 0 && YearStart(1971) == 365 && MonthDays(2024, 2) == 29 && MonthDays(2100, 2) == 28
{ }
lemma WitnessBucket()
  ensures Bucket([], 3) == "unbucketed" && Recurrence(JN) == 1
{ reveal Bucket(); }
lemma StatusSplit(l: seq<Brk>)
  requires forall i :: 0 <= i < |l| ==> l[i].status == "persisting" || l[i].status == "newly_opened"
  ensures CountStatus(l, "persisting") + CountStatus(l, "newly_opened") == |l|
  decreases |l|
{
  reveal CountStatus();
  if |l| > 0 { StatusSplit(l[1..]); }
}
lemma PassedBound(pp: J, l: seq<J>)
  ensures CountPassed(pp, l) <= |l|
  decreases |l|
{
  reveal CountPassed();
  if |l| > 0 { PassedBound(pp, l[1..]); }
}
lemma ClosedAbsent(pp: J, keys: seq<string>)
  ensures forall k :: k in ClosedKeys(pp, keys) ==> !InCurrent(pp, k)
  decreases |keys|
{
  reveal ClosedKeys(); reveal InCurrent();
  if |keys| > 0 { ClosedAbsent(pp, keys[1..]); }
}

method TwinCompute(pp: J) returns (o: Out)
  ensures !o.refused
  ensures o.unmodelled <==> Outside(pp)
  ensures WholeOf(EscalationRaw(pp), 0) < 0 ==> o.unmodelled
  ensures o.evaluated == StrOrNull(Evaluated(pp))
  ensures o.breaks == BreaksOf(pp)
  ensures o.total == |o.breaks|
  ensures o.fresh_count == CountStatus(o.breaks, "newly_opened")
  ensures o.persisting == CountStatus(o.breaks, "persisting")
  ensures o.closed == ClosedOf(pp)
  ensures o.closed_count == |o.closed|
  ensures o.escalated == CountPassed(pp, KeyedOnly(CurrentSet(pp)))
  ensures o.note == NOTE
  ensures o.total == o.fresh_count + o.persisting
  ensures o.escalated <= o.total
  ensures forall i :: 0 <= i < |o.closed| ==> !InCurrent(pp, o.closed[i].key)
  ensures forall i :: 0 <= i < |o.breaks| ==> (o.breaks[i].status == "newly_opened" ==> o.breaks[i].recurrence == 1)
{
  var breaks := BreaksOf(pp);
  var closed := ClosedOf(pp);
  StatusSplit(breaks);
  PassedBound(pp, KeyedOnly(CurrentSet(pp)));
  ClosedAbsent(pp, Keys(PriorSet(pp)));
  o := Out(false, Outside(pp), StrOrNull(Evaluated(pp)), |breaks|, CountStatus(breaks, "newly_opened"), CountStatus(breaks, "persisting"), |closed|, CountPassed(pp, KeyedOnly(CurrentSet(pp))), breaks, closed, NOTE);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

// Each condition is checked in its own small method so a failing check ends fast.
method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert !o.refused;
  CheckUnmodelled(pp);
  CheckNegativeEscalation(pp);
  CheckEvaluated(pp);
  CheckBreaks(pp);
  CheckTotal(pp);
  CheckFresh(pp);
  CheckPersisting(pp);
  CheckClosed(pp);
  CheckClosedCount(pp);
  CheckEscalated(pp);
  CheckNote(pp);
  CheckSum(pp);
  CheckEscalatedBound(pp);
  CheckClosedAbsent(pp);
  CheckOpenedRecurrence(pp);
}

method CheckUnmodelled(pp: J)
{
  var o := TwinCompute(pp);
  assert o.unmodelled <==> Outside(pp);
}
method CheckNegativeEscalation(pp: J)
{
  var o := TwinCompute(pp);
  assert WholeOf(EscalationRaw(pp), 0) < 0 ==> o.unmodelled;
}
method CheckEvaluated(pp: J)
{
  var o := TwinCompute(pp);
  assert o.evaluated == StrOrNull(Evaluated(pp));
}
method CheckBreaks(pp: J)
{
  var o := TwinCompute(pp);
  assert o.breaks == BreaksOf(pp);
}
method CheckTotal(pp: J)
{
  var o := TwinCompute(pp);
  assert o.total == |o.breaks|;
}
method CheckFresh(pp: J)
{
  var o := TwinCompute(pp);
  assert o.fresh_count == CountStatus(o.breaks, "newly_opened");
}
method CheckPersisting(pp: J)
{
  var o := TwinCompute(pp);
  assert o.persisting == CountStatus(o.breaks, "persisting");
}
method CheckClosed(pp: J)
{
  var o := TwinCompute(pp);
  assert o.closed == ClosedOf(pp);
}
method CheckClosedCount(pp: J)
{
  var o := TwinCompute(pp);
  assert o.closed_count == |o.closed|;
}
method CheckEscalated(pp: J)
{
  var o := TwinCompute(pp);
  assert o.escalated == CountPassed(pp, KeyedOnly(CurrentSet(pp)));
}
method CheckNote(pp: J)
{
  var o := TwinCompute(pp);
  assert o.note == NOTE;
}
method CheckSum(pp: J)
{
  var o := TwinCompute(pp);
  assert o.total == o.fresh_count + o.persisting;
}
method CheckEscalatedBound(pp: J)
{
  var o := TwinCompute(pp);
  assert o.escalated <= o.total;
}
method CheckClosedAbsent(pp: J)
{
  var o := TwinCompute(pp);
  assert forall i :: 0 <= i < |o.closed| ==> !InCurrent(pp, o.closed[i].key);
}
method CheckOpenedRecurrence(pp: J)
{
  var o := TwinCompute(pp);
  assert forall i :: 0 <= i < |o.breaks| ==> (o.breaks[i].status == "newly_opened" ==> o.breaks[i].recurrence == 1);
}
