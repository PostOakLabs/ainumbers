// Target: art-551-mt101-coexistence-readiness-diff. Model of compute(pp).output_payload.
// compliance_flags, buildArtifact and the hash are not modelled.
// JSON values as the driver tags them. Every test on a value is made in this model.
// A number is carried as its JavaScript String() form: exact, and only compared or echoed.
datatype KV = KV(k: string, v: J)
datatype J = JU | JN | JB(b: bool) | JNum(s: string) | JS(s: string) | JA(xs: seq<J>) | JO(kvs: seq<KV>)

function Lookup(kvs: seq<KV>, k: string): J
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
function NatStr(n: nat): string
  decreases n
{
  if n < 10 then [Digit(n)] else NatStr(n / 10) + [Digit(n % 10)]
}

predicate Ws(c: char)
{
  c == '\t' || c == '\n' || c == '\U{000B}' || c == '\U{000C}' || c == '\r' || c == ' ' || c == '\U{00A0}' || c == '\U{1680}' || ('\U{2000}' <= c <= '\U{200A}') || c == '\U{2028}' || c == '\U{2029}' || c == '\U{202F}' || c == '\U{205F}' || c == '\U{3000}' || c == '\U{FEFF}'
}
function TrimStart(s: string): string
  decreases |s|
{
  if |s| > 0 && Ws(s[0]) then TrimStart(s[1..]) else s
}
function TrimEnd(s: string): string
  decreases |s|
{
  if |s| > 0 && Ws(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
}
function Trim(s: string): string { TrimEnd(TrimStart(s)) }

datatype Out = Out(refused: bool, mt101_coexistence_deadline: string, current_message_format: J, as_of_date: J, days_to_deadline: J, days: int, past_deadline: J, ready: J, readiness_gaps: seq<string>, structural_issues: seq<string>, emits_pain001v9_bulk: bool, fallback_path_staged: bool, correspondent_confirmed_receipt: bool, table_version: string, table_source: string, disambiguation: string, pii_note: string, regulatory_basis: string)
const DEADLINE: string := "2026-11-14"
const VERSION: string := "SWIFT-CBPR-MT101-COEXISTENCE-2026-V1"
const SOURCE: string := "Swift CBPR+ MT101 to pain.001 migration guidance -- FI-to-FI bulk/multiple payment initiation coexistence window closes 2026-11-14, after which only ISO 20022 pain.001v9 is accepted for this message type (swift.com/standards/iso-20022/iso-20022-programme)."
const DISAMB: string := "check_mt101_coexistence_readiness evaluates Swift CBPR+ MT101 message-type retirement readiness (deadline 2026-11-14) from a caller-declared current message format and a structural self-declared checklist. It is distinct from fedwire_remediation_diff_receipt (art-548), which diffs Fedwire/CHIPS structured-address remediation (deadline 2026-11-16) -- a different sub-mandate, one day apart."
const PII: string := "All fields are structural/operational declarations about a payment-system configuration. No party PII enters this kernel."
const REG: string := "Swift CBPR+ / ISO 20022 programme: FIN MT101 to pain.001v9 migration, FI-to-FI bulk/multiple payment initiation coexistence window closes 2026-11-14."
const PAIN: string := "PAIN.001V9"
const MT: string := "MT101"
const G1: string := "DECLARED_PAIN001V9_BUT_BULK_EMISSION_NOT_CONFIRMED"
const G2: string := "NO_FALLBACK_PATH_STAGED"
const G3: string := "CORRESPONDENT_RECEIPT_NOT_CONFIRMED"
const G4: string := "COEXISTENCE_WINDOW_ALREADY_CLOSED_STILL_ON_MT101"
// Upper case for comparison with the two format names. Outside a-z only dotless i
// upper cases to a letter those names contain, so this decides equality as toUpperCase does.
function Up(c: char): char { if 'a' <= c <= 'z' then (c as int - 32) as char else if c == '\U{0131}' then 'I' else c }
function Upper(s: string): string
  decreases |s|
{
  if |s| == 0 then "" else [Up(s[0])] + Upper(s[1..])
}
function Declared(pp: J): string { var v := Get(pp, "current_message_format"); if v.JS? then Upper(Trim(v.s)) else "" }
function Format(pp: J): J { if Declared(pp) == PAIN then JS(PAIN) else if Declared(pp) == MT then JS(MT) else JN }
predicate D(c: char) { '0' <= c <= '9' }
function V(c: char): int requires D(c) { c as int - '0' as int }
predicate Shape(s: string) { |s| == 10 && D(s[0]) && D(s[1]) && D(s[2]) && D(s[3]) && s[4] == '-' && D(s[5]) && D(s[6]) && s[7] == '-' && D(s[8]) && D(s[9]) }
function Year(s: string): int requires Shape(s) { V(s[0]) * 1000 + V(s[1]) * 100 + V(s[2]) * 10 + V(s[3]) }
function Month(s: string): int requires Shape(s) { V(s[5]) * 10 + V(s[6]) }
function Day(s: string): int requires Shape(s) { V(s[8]) * 10 + V(s[9]) }
// The JavaScript Date parser takes months 1-12 and days 1-31; a day past the month end rolls over
predicate Parses(v: J) { v.JS? && Shape(v.s) && 1 <= Month(v.s) <= 12 && 1 <= Day(v.s) <= 31 }
function Days(y0: int, m: int, d: int): int
  requires 1 <= m <= 12
{
  var y := if m <= 2 then y0 - 1 else y0;
  var era := if y >= 0 then y / 400 else -((399 - y) / 400);
  var yoe := y - era * 400;
  var doy := (153 * (m + (if m > 2 then -3 else 9)) + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}
function ToDeadline(pp: J): int
  requires Parses(Get(pp, "as_of_date"))
{
  var s := Get(pp, "as_of_date").s;
  Days(2026, 11, 14) - Days(Year(s), Month(s), Day(s))
}
predicate HasDate(pp: J) { Parses(Get(pp, "as_of_date")) }
predicate Declares(pp: J) { Format(pp) != JN }
function List(pp: J): J { var c := Get(pp, "readiness_checklist"); if c.JO? then c else JO([]) }
predicate Emits(pp: J) { Get(List(pp), "emits_pain001v9_bulk") == JB(true) }
predicate Staged(pp: J) { Get(List(pp), "fallback_path_staged") == JB(true) }
predicate Confirmed(pp: J) { Get(List(pp), "correspondent_confirmed_receipt") == JB(true) }
predicate Past(pp: J) { HasDate(pp) && ToDeadline(pp) < 0 }
predicate Closed(pp: J) { Past(pp) && Format(pp) == JS(MT) }
predicate Ready(pp: J) { if Format(pp) == JS(PAIN) then Emits(pp) else (Staged(pp) && Confirmed(pp) && !Past(pp)) }
function ReadyOut(pp: J): J { if Declares(pp) && HasDate(pp) then JB(Ready(pp)) else JN }
function PainGaps(e: bool): seq<string> { if e then [] else [G1] }
function MtGaps(f: bool, c: bool, closed: bool): seq<string> { (if f then [] else [G2]) + (if c then [] else [G3]) + (if closed then [G4] else []) }
function Gaps(pp: J): seq<string>
{
  if !(Declares(pp) && HasDate(pp)) then [] else if Format(pp) == JS(PAIN) then PainGaps(Emits(pp)) else MtGaps(Staged(pp), Confirmed(pp), Closed(pp))
}
function Issues(pp: J): seq<string> { (if Declares(pp) then [] else ["CURRENT_MESSAGE_FORMAT_UNDECLARED"]) + (if HasDate(pp) then [] else ["AS_OF_DATE_UNDECLARED"]) }
function Num(n: int): J { if n < 0 then JNum("-" + NatStr(-n)) else JNum(NatStr(n)) }
function DaysOut(pp: J): J { if HasDate(pp) then Num(ToDeadline(pp)) else JN }
function PastOut(pp: J): J { if HasDate(pp) then JB(ToDeadline(pp) < 0) else JN }
predicate NeverRefused(o: Out) { !o.refused }
predicate FormatRule(pp: J, o: Out) { o.current_message_format == Format(pp) }
predicate DateRule(pp: J, o: Out) { o.as_of_date == (if HasDate(pp) then Get(pp, "as_of_date") else JN) }
predicate DaysRule(pp: J, o: Out) { o.days_to_deadline == DaysOut(pp) }
predicate PastRule(pp: J, o: Out) { o.past_deadline == PastOut(pp) }
predicate ReadyRule(pp: J, o: Out) { o.ready == ReadyOut(pp) }
predicate EmitsRule(pp: J, o: Out) { o.emits_pain001v9_bulk <==> Emits(pp) }
predicate StagedRule(pp: J, o: Out) { o.fallback_path_staged <==> Staged(pp) }
predicate ConfirmedRule(pp: J, o: Out) { o.correspondent_confirmed_receipt <==> Confirmed(pp) }
predicate NoContradiction(o: Out) { o.ready == JB(true) ==> |o.readiness_gaps| == 0 && |o.structural_issues| == 0 }

lemma WitnessDeadline()
  ensures Days(1970, 1, 1) == 0
  ensures Days(2026, 11, 14) - Days(2026, 11, 13) == 1
{ }
lemma WitnessUpper()
  ensures Up('p') == 'P' && Up('.') == '.' && Up('\U{0131}') == 'I'
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures !o.refused
  ensures o.mt101_coexistence_deadline == DEADLINE
  ensures o.current_message_format == Format(pp)
  ensures o.as_of_date == (if HasDate(pp) then Get(pp, "as_of_date") else JN)
  ensures o.days_to_deadline == DaysOut(pp)
  ensures o.past_deadline == PastOut(pp)
  ensures o.ready == ReadyOut(pp)
  ensures o.readiness_gaps == Gaps(pp)
  ensures o.structural_issues == Issues(pp)
  ensures o.emits_pain001v9_bulk <==> Emits(pp)
  ensures o.fallback_path_staged <==> Staged(pp)
  ensures o.correspondent_confirmed_receipt <==> Confirmed(pp)
  ensures o.table_version == VERSION
  ensures o.table_source == SOURCE
  ensures o.disambiguation == DISAMB
  ensures o.pii_note == PII
  ensures o.regulatory_basis == REG
  ensures o.ready == JB(true) ==> |o.readiness_gaps| == 0 && |o.structural_issues| == 0
{
  var days := 0;
  if HasDate(pp) { days := ToDeadline(pp); }
  o := Out(false, DEADLINE, Format(pp), if HasDate(pp) then Get(pp, "as_of_date") else JN, DaysOut(pp), days, PastOut(pp), ReadyOut(pp), Gaps(pp), Issues(pp), Emits(pp), Staged(pp), Confirmed(pp), VERSION, SOURCE, DISAMB, PII, REG);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert NeverRefused(o);
  assert o.mt101_coexistence_deadline == DEADLINE;
  assert FormatRule(pp, o);
  assert DateRule(pp, o);
  assert DaysRule(pp, o);
  assert PastRule(pp, o);
  assert ReadyRule(pp, o);
  assert o.readiness_gaps == Gaps(pp);
  assert o.structural_issues == Issues(pp);
  assert EmitsRule(pp, o);
  assert StagedRule(pp, o);
  assert ConfirmedRule(pp, o);
  assert o.table_version == VERSION;
  assert o.table_source == SOURCE;
  assert o.disambiguation == DISAMB;
  assert o.pii_note == PII;
  assert o.regulatory_basis == REG;
  assert NoContradiction(o);
}
