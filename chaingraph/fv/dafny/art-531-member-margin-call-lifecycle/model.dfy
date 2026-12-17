// Target: art-531-member-margin-call-lifecycle
// Mechanical proof model; no human wrote the spec.
// Mechanical proof model; no human wrote the spec.
// Exact int/seq<char>/bool only: no float type, no assume/axiom/verify-false/extern.
// ISO timestamps are int minutes since Unix epoch; Display is exact integer digit formatting.
// Raw string and number handling now lives here; the driver only converts JSON.

module Art16Model {
  function ArtifactId(): int { 0 }
}

datatype MaybeInt = NoneI | SomeI(v: int)
datatype MaybeBool = NoneB | SomeB(v: bool)
datatype MaybeStr = NoneS | SomeS(v: seq<char>)

function CharOfDigit(d: nat): char
  requires d < 10
{
  if d == 0 then '0' else if d == 1 then '1' else if d == 2 then '2' else if d == 3 then '3' else if d == 4 then '4'
  else if d == 5 then '5' else if d == 6 then '6' else if d == 7 then '7' else if d == 8 then '8' else '9'
}

function Digits(n: nat): seq<char>
  decreases n
{
  if n < 10 then [CharOfDigit(n)] else Digits(n / 10) + [CharOfDigit(n % 10)]
}

function Display(minor: int): seq<char>
{
  var a := if minor < 0 then -minor else minor;
  (if minor < 0 then "-" else "") + Digits(a / 100) + "." + [CharOfDigit((a % 100) / 10)] + [CharOfDigit(a % 100 % 10)]
}

lemma FullWitnessFacts()
  ensures trimSpaces("usd") == "usd"
  ensures upperAscii("usd") == "USD"
  ensures Display(100) == "1.00"
{
  assert trimSpaces("usd") == "usd";
  assert upperAscii("usd") == "USD";
  assert Digits(1) == ['1'];
  assert CharOfDigit(1) == '1';
  assert CharOfDigit(0) == '0';
}

function isSpace(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

function trimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && isSpace(s[0]) then trimLeft(s[1..]) else s
}

function trimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && isSpace(s[|s| - 1]) then trimRight(s[..(|s| - 1)]) else s
}

function trimSpaces(s: seq<char>): seq<char>
{
  trimRight(trimLeft(s))
}

function upperChar(c: char): char
{
  if 'a' <= c <= 'z' then ((c as int) - 32) as char else c
}

function upperAscii(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else [upperChar(s[0])] + upperAscii(s[1..])
}

function isDig(c: char): bool
{
  '0' <= c <= '9'
}

function digitOf(c: char): int
{
  (c as int) - ('0' as int)
}

function allDigits(s: seq<char>, i: int, n: int): bool
  decreases n
{
  if n < 0 then false
  else if n == 0 then true
  else if i < 0 || i >= |s| then false
  else isDig(s[i]) && allDigits(s, i + 1, n - 1)
}

function digitsAt(s: seq<char>, i: int, n: int): int
  decreases n
{
  if n <= 0 || i < 0 || i + n > |s| then 0
  else digitsAt(s, i, n - 1) * 10 + digitOf(s[i + n - 1])
}

function atIs(s: seq<char>, i: int, c: char): bool
{
  0 <= i < |s| && s[i] == c
}

function isoCoreOk(s: seq<char>): bool
{
  |s| >= 19 && allDigits(s, 0, 4) && atIs(s, 4, '-') && allDigits(s, 5, 2) && atIs(s, 7, '-') &&
  allDigits(s, 8, 2) && atIs(s, 10, 'T') && allDigits(s, 11, 2) && atIs(s, 13, ':') &&
  allDigits(s, 14, 2) && atIs(s, 16, ':') && allDigits(s, 17, 2)
}

function digitsRun(s: seq<char>, i: int): int
  decreases |s| - i
{
  if i < 0 || i >= |s| then 0 else if isDig(s[i]) then 1 + digitsRun(s, i + 1) else 0
}

function fracLen(s: seq<char>): int
{
  if |s| > 19 && s[19] == '.' then 1 + digitsRun(s, 20) else 0
}

function fracOk(s: seq<char>): bool
{
  if |s| > 19 && s[19] == '.' then digitsRun(s, 20) >= 1 else true
}

function zoneStart(s: seq<char>): int
{
  19 + fracLen(s)
}

function zoneOk(s: seq<char>): bool
{
  var z := zoneStart(s);
  (0 <= z && z < |s| && s[z] == 'Z' && z + 1 == |s|) ||
  (0 <= z && z + 6 <= |s| && (s[z] == '+' || s[z] == '-') &&
   allDigits(s, z + 1, 2) && atIs(s, z + 3, ':') && allDigits(s, z + 4, 2) &&
   z + 6 == |s| && digitsAt(s, z + 1, 2) <= 23 && digitsAt(s, z + 4, 2) <= 59)
}

function floorDiv(a: int, b: int): int
{
  if b == 0 then 0
  else if a >= 0 then a / b else -((-a + b - 1) / b)
}

function isLeap(y: int): bool
{
  y % 4 == 0 && (y % 100 != 0 || y % 400 == 0)
}

function daysInMonth(y: int, m: int): int
{
  if m == 2 then (if isLeap(y) then 29 else 28)
  else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31
}

function daysFromCivil(y: int, m: int, d: int): int
{
  var yy := y - (if m <= 2 then 1 else 0);
  var era := floorDiv(yy, 400);
  var yoe := yy - era * 400;
  var mp := m + (if m > 2 then -3 else 9);
  var doy := (153 * mp + 2) / 5 + d - 1;
  era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468
}

function parseIsoCore(s: seq<char>): MaybeInt
{
  var y := digitsAt(s, 0, 4);
  var mo := digitsAt(s, 5, 2);
  var d := digitsAt(s, 8, 2);
  var hh := digitsAt(s, 11, 2);
  var mm := digitsAt(s, 14, 2);
  var ss := digitsAt(s, 17, 2);
  if mo < 1 || mo > 12 || d < 1 || d > daysInMonth(y, mo) || hh > 23 || mm > 59 || ss > 59 then NoneI
  else SomeI(daysFromCivil(y, mo, d) * 1440 + hh * 60 + mm)
}

function isoOffset(s: seq<char>): int
{
  var z := zoneStart(s);
  if z < 0 || z >= |s| then 0
  else if s[z] == 'Z' then 0
  else if z + 6 > |s| then 0
  else (digitsAt(s, z + 1, 2) * 60 + digitsAt(s, z + 4, 2)) * (if s[z] == '+' then 1 else -1)
}

function shiftIso(v: MaybeInt, off: int): MaybeInt
{
  if v.NoneI? then NoneI else SomeI(v.v - off)
}

function parseIso(s: seq<char>): MaybeInt
{
  if !isoCoreOk(s) || !fracOk(s) || !zoneOk(s) then NoneI
  else shiftIso(parseIsoCore(s), isoOffset(s))
}

predicate OrdI(later: MaybeInt, earlier: MaybeInt)
{
  later.NoneI? || earlier.NoneI? || later.v >= earlier.v
}

function SeqErrCount(confirmed: MaybeInt, funded: MaybeInt, disputed: MaybeInt, escalated: MaybeInt, asof: MaybeInt, issued: MaybeInt): int
{
  (if OrdI(confirmed, issued) then 0 else 1)
  + (if OrdI(funded, issued) then 0 else 1)
  + (if OrdI(funded, confirmed) then 0 else 1)
  + (if OrdI(disputed, issued) then 0 else 1)
  + (if OrdI(escalated, disputed) then 0 else 1)
  + (if OrdI(asof, issued) then 0 else 1)
}

datatype Out = Out(
  call_id: seq<char>,
  member_ref: MaybeStr,
  currency: seq<char>,
  amount_minor_units: int,
  amount_display: seq<char>,
  sla_minutes: MaybeInt,
  issued_at: MaybeInt,
  as_of: MaybeInt,
  confirmed_at: MaybeInt,
  funded_at: MaybeInt,
  disputed_at: MaybeInt,
  escalated_at: MaybeInt,
  dispute_reason: MaybeStr,
  current_state: seq<char>,
  elapsed_to_funded_minutes: MaybeInt,
  elapsed_to_asof_minutes: MaybeInt,
  met_within_sla: MaybeBool,
  overdue: bool,
  sequence_valid: bool,
  sequence_error_count: int,
  attested: bool,
  suggested_gate_route: seq<char>,
  rejected_input_count: int
)

lemma OrdZeroCount(confirmed: MaybeInt, funded: MaybeInt, disputed: MaybeInt, escalated: MaybeInt, asof: MaybeInt, issued: MaybeInt)
  requires OrdI(confirmed, issued)
  requires OrdI(funded, issued)
  requires OrdI(funded, confirmed)
  requires OrdI(disputed, issued)
  requires OrdI(escalated, disputed)
  requires OrdI(asof, issued)
  ensures SeqErrCount(confirmed, funded, disputed, escalated, asof, issued) == 0
{
}

lemma ViolationCountPositive(confirmed: MaybeInt, funded: MaybeInt, disputed: MaybeInt, escalated: MaybeInt, asof: MaybeInt, issued: MaybeInt)
  requires !OrdI(funded, issued)
  ensures SeqErrCount(confirmed, funded, disputed, escalated, asof, issued) >= 1
{
  assert (if OrdI(funded, issued) then 0 else 1) == 1;
  assert (if OrdI(confirmed, issued) then 0 else 1) >= 0;
  assert (if OrdI(funded, confirmed) then 0 else 1) >= 0;
  assert (if OrdI(disputed, issued) then 0 else 1) >= 0;
  assert (if OrdI(escalated, disputed) then 0 else 1) >= 0;
  assert (if OrdI(asof, issued) then 0 else 1) >= 0;
}

lemma MinuteGapNonneg(earlier: int, later: int)
  requires earlier <= later
  ensures later - earlier >= 0
{
}

lemma OverdueNotAttested(st: seq<char>, ea: MaybeInt, sla: MaybeInt, mws: MaybeBool, sv: bool, ov: bool, at: bool)
  requires at == (st == "funded" && mws == SomeB(true) && sv)
  requires ov == ((st == "issued" || st == "confirmed" || st == "disputed") && ea.SomeI? && sla.SomeI? && ea.v > sla.v)
  ensures ov ==> !at
{
}

method TwinCompute(
  call_id: seq<char>,
  member_ref: MaybeStr,
  currency: seq<char>,
  amount_minor_units: int,
  sla: MaybeInt,
  issued: MaybeInt,
  asof: MaybeInt,
  confirmed: MaybeInt,
  funded: MaybeInt,
  disputed: MaybeInt,
  escalated: MaybeInt,
  dispute_reason: MaybeStr
) returns (o: Out)
  requires sla.NoneI? || sla.v >= 0
  requires asof.SomeI? || issued.NoneI?
  // SPEC S1
  ensures o.current_state == (if funded.SomeI? then "funded" else if escalated.SomeI? then "escalated" else if disputed.SomeI? then "disputed" else if confirmed.SomeI? then "confirmed" else "issued")
  // SPEC S2
  ensures o.elapsed_to_funded_minutes == (if funded.SomeI? && issued.SomeI? then SomeI(funded.v - issued.v) else NoneI)
  // SPEC S3
  ensures o.elapsed_to_asof_minutes == (if asof.SomeI? && issued.SomeI? then SomeI(asof.v - issued.v) else NoneI)
  // SPEC S4
  ensures o.met_within_sla == (if o.current_state == "funded" && o.elapsed_to_funded_minutes.SomeI? && sla.SomeI? then SomeB(o.elapsed_to_funded_minutes.v <= sla.v) else NoneB)
  // SPEC S5
  ensures o.sequence_valid == ((confirmed.NoneI? || issued.NoneI? || confirmed.v >= issued.v) && (funded.NoneI? || issued.NoneI? || funded.v >= issued.v) && (funded.NoneI? || confirmed.NoneI? || funded.v >= confirmed.v) && (disputed.NoneI? || issued.NoneI? || disputed.v >= issued.v) && (escalated.NoneI? || disputed.NoneI? || escalated.v >= disputed.v) && (asof.NoneI? || issued.NoneI? || asof.v >= issued.v))
  // SPEC S7
  ensures o.overdue == ((o.current_state == "issued" || o.current_state == "confirmed" || o.current_state == "disputed") && o.elapsed_to_asof_minutes.SomeI? && sla.SomeI? && o.elapsed_to_asof_minutes.v > sla.v)
  // SPEC S8
  ensures o.attested == (o.current_state == "funded" && o.met_within_sla == SomeB(true) && o.sequence_valid)
  // SPEC S9
  ensures o.suggested_gate_route == (if o.attested then "end" else if o.current_state == "disputed" || o.current_state == "escalated" || o.overdue then "escalate" else "hold")
  // SPEC S10
  ensures o.amount_minor_units == amount_minor_units && o.amount_display == Display(amount_minor_units)
  // SPEC S11
  ensures o.call_id == call_id && o.member_ref == member_ref && o.currency == currency && o.sla_minutes == sla && o.issued_at == issued && o.as_of == asof && o.confirmed_at == confirmed && o.funded_at == funded && o.disputed_at == disputed && o.escalated_at == escalated && o.dispute_reason == dispute_reason && o.rejected_input_count == 0
  // CANDIDATE S6
  ensures (o.sequence_error_count == 0) == o.sequence_valid
  // CANDIDATE S11B
  ensures o.suggested_gate_route == "end" ==> o.attested
  // CANDIDATE S12B
  ensures o.overdue ==> !o.attested
{
  var st: seq<char> := if funded.SomeI? then "funded" else if escalated.SomeI? then "escalated" else if disputed.SomeI? then "disputed" else if confirmed.SomeI? then "confirmed" else "issued";
  var ef: MaybeInt := if funded.SomeI? && issued.SomeI? then SomeI(funded.v - issued.v) else NoneI;
  var ea: MaybeInt := if asof.SomeI? && issued.SomeI? then SomeI(asof.v - issued.v) else NoneI;
  var mws: MaybeBool := if st == "funded" && ef.SomeI? && sla.SomeI? then SomeB(ef.v <= sla.v) else NoneB;
  var sec: int := SeqErrCount(confirmed, funded, disputed, escalated, asof, issued);
  var sv: bool := sec == 0;
  var ov: bool := (st == "issued" || st == "confirmed" || st == "disputed") && ea.SomeI? && sla.SomeI? && ea.v > sla.v;
  var at: bool := st == "funded" && mws == SomeB(true) && sv;
  var rt: seq<char> := if at then "end" else if st == "disputed" || st == "escalated" || ov then "escalate" else "hold";
  o := Out(call_id, member_ref, currency, amount_minor_units, Display(amount_minor_units), sla, issued, asof, confirmed, funded, disputed, escalated, dispute_reason, st, ef, ea, mws, ov, sv, sec, at, rt, 0);
}

method TwinComputeFull(
  raw_call_id: seq<char>, call_id_given: bool,
  raw_member_ref: seq<char>, member_ref_given: bool,
  raw_currency: seq<char>, currency_given: bool,
  raw_amount: int, amount_valid: bool,
  raw_sla: int, sla_given: bool, sla_valid: bool,
  raw_issued: seq<char>, issued_given: bool,
  raw_asof: seq<char>, asof_given: bool,
  raw_confirmed: seq<char>, confirmed_given: bool,
  raw_funded: seq<char>, funded_given: bool,
  raw_disputed: seq<char>, disputed_given: bool,
  raw_escalated: seq<char>, escalated_given: bool,
  raw_dispute_reason: seq<char>, dispute_reason_given: bool
) returns (o: Out)
  // SPEC S20
  ensures o.call_id == (if call_id_given && |trimSpaces(raw_call_id)| > 0 then trimSpaces(raw_call_id) else "UNLABELLED-CALL")
  // SPEC S21
  ensures o.currency == (if currency_given && |trimSpaces(raw_currency)| > 0 then upperAscii(trimSpaces(raw_currency)) else "USD")
  ensures o.member_ref == (if member_ref_given && |trimSpaces(raw_member_ref)| > 0 then SomeS(trimSpaces(raw_member_ref)) else NoneS)
  ensures o.amount_minor_units == (if amount_valid then raw_amount else 0)
  ensures o.amount_display == Display(if amount_valid then raw_amount else 0)
  ensures o.sla_minutes == (if sla_given && sla_valid && raw_sla >= 0 then SomeI(raw_sla) else NoneI)
  ensures o.dispute_reason == (if dispute_reason_given && |trimSpaces(raw_dispute_reason)| > 0 then SomeS(trimSpaces(raw_dispute_reason)) else NoneS)
{
  var cid := if call_id_given && |trimSpaces(raw_call_id)| > 0 then trimSpaces(raw_call_id) else "UNLABELLED-CALL";
  var mref := if member_ref_given && |trimSpaces(raw_member_ref)| > 0 then SomeS(trimSpaces(raw_member_ref)) else NoneS;
  var cur := if currency_given && |trimSpaces(raw_currency)| > 0 then upperAscii(trimSpaces(raw_currency)) else "USD";
  var amt := if amount_valid then raw_amount else 0;
  var sla := if sla_given && sla_valid && raw_sla >= 0 then SomeI(raw_sla) else NoneI;
  var issued := if issued_given then parseIso(trimSpaces(raw_issued)) else NoneI;
  var declared := if asof_given then parseIso(trimSpaces(raw_asof)) else NoneI;
  var asof := if declared.SomeI? then declared else issued;
  var confirmed := if confirmed_given then parseIso(trimSpaces(raw_confirmed)) else NoneI;
  var funded := if funded_given then parseIso(trimSpaces(raw_funded)) else NoneI;
  var disputed := if disputed_given then parseIso(trimSpaces(raw_disputed)) else NoneI;
  var escalated := if escalated_given then parseIso(trimSpaces(raw_escalated)) else NoneI;
  var reason := if dispute_reason_given && |trimSpaces(raw_dispute_reason)| > 0 then SomeS(trimSpaces(raw_dispute_reason)) else NoneS;
  assert sla.NoneI? || sla.v >= 0;
  assert asof.SomeI? || issued.NoneI?;
  var r := TwinCompute(cid, mref, cur, amt, sla, issued, asof, confirmed, funded, disputed, escalated, reason);
  o := r;
}

method AssertStateAndEcho(
  call_id: seq<char>, member_ref: MaybeStr, currency: seq<char>, amount_minor_units: int,
  sla: MaybeInt, issued: MaybeInt, asof: MaybeInt, confirmed: MaybeInt, funded: MaybeInt,
  disputed: MaybeInt, escalated: MaybeInt, dispute_reason: MaybeStr
)
  requires sla.NoneI? || sla.v >= 0
  requires asof.SomeI? || issued.NoneI?
{
  var o := TwinCompute(call_id, member_ref, currency, amount_minor_units, sla, issued, asof, confirmed, funded, disputed, escalated, dispute_reason);
  assert o.current_state == (if funded.SomeI? then "funded" else if escalated.SomeI? then "escalated" else if disputed.SomeI? then "disputed" else if confirmed.SomeI? then "confirmed" else "issued");
  assert o.suggested_gate_route == (if o.attested then "end" else if o.current_state == "disputed" || o.current_state == "escalated" || o.overdue then "escalate" else "hold");
  assert o.amount_minor_units == amount_minor_units && o.amount_display == Display(amount_minor_units);
  assert o.call_id == call_id && o.member_ref == member_ref && o.currency == currency && o.sla_minutes == sla && o.issued_at == issued && o.as_of == asof && o.confirmed_at == confirmed && o.funded_at == funded && o.disputed_at == disputed && o.escalated_at == escalated && o.dispute_reason == dispute_reason && o.rejected_input_count == 0;
  assert o.suggested_gate_route == "end" ==> o.attested;
  assert o.overdue ==> !o.attested;
}

method AssertTimingAndAttestation(
  call_id: seq<char>, member_ref: MaybeStr, currency: seq<char>, amount_minor_units: int,
  sla: MaybeInt, issued: MaybeInt, asof: MaybeInt, confirmed: MaybeInt, funded: MaybeInt,
  disputed: MaybeInt, escalated: MaybeInt, dispute_reason: MaybeStr
)
  requires sla.NoneI? || sla.v >= 0
  requires asof.SomeI? || issued.NoneI?
{
  var o := TwinCompute(call_id, member_ref, currency, amount_minor_units, sla, issued, asof, confirmed, funded, disputed, escalated, dispute_reason);
  assert o.elapsed_to_funded_minutes == (if funded.SomeI? && issued.SomeI? then SomeI(funded.v - issued.v) else NoneI);
  assert o.elapsed_to_asof_minutes == (if asof.SomeI? && issued.SomeI? then SomeI(asof.v - issued.v) else NoneI);
  assert o.met_within_sla == (if o.current_state == "funded" && o.elapsed_to_funded_minutes.SomeI? && sla.SomeI? then SomeB(o.elapsed_to_funded_minutes.v <= sla.v) else NoneB);
  assert o.sequence_valid == ((confirmed.NoneI? || issued.NoneI? || confirmed.v >= issued.v) && (funded.NoneI? || issued.NoneI? || funded.v >= issued.v) && (funded.NoneI? || confirmed.NoneI? || funded.v >= confirmed.v) && (disputed.NoneI? || issued.NoneI? || disputed.v >= issued.v) && (escalated.NoneI? || disputed.NoneI? || escalated.v >= disputed.v) && (asof.NoneI? || issued.NoneI? || asof.v >= issued.v));
  assert o.overdue == ((o.current_state == "issued" || o.current_state == "confirmed" || o.current_state == "disputed") && o.elapsed_to_asof_minutes.SomeI? && sla.SomeI? && o.elapsed_to_asof_minutes.v > sla.v);
  assert o.attested == (o.current_state == "funded" && o.met_within_sla == SomeB(true) && o.sequence_valid);
  assert (o.sequence_error_count == 0) == o.sequence_valid;
}

method AssertFullWitness()
{
  FullWitnessFacts();
  var o := TwinComputeFull(
    "MC-1", true,
    "", false,
    "usd", true,
    100, true,
    60, true, true,
    "2026-07-31T14:00:00Z", true,
    "2026-07-31T15:00:00Z", true,
    "2026-07-31T14:10:00Z", true,
    "2026-07-31T14:45:00Z", true,
    "", false,
    "", false,
    "", false
  );
  assert o.call_id == "MC-1" && o.currency == "USD";
  assert o.member_ref == NoneS;
  assert o.amount_display == "1.00";
  assert o.amount_minor_units == 100;
  assert o.sla_minutes == SomeI(60);
  assert o.dispute_reason == NoneS;
}
