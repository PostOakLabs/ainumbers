// Target: art-244-gpi-tracker-lifecycle-simulator. Model of compute(pp).output_payload.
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

function Digit(d: int): char requires 0 <= d < 10 { "0123456789"[d] }
function NatStr(n: nat): string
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
function Nat(s: string): int
  decreases |s|
{
  if |s| == 0 then 0 else Nat(s[..|s| - 1]) * 10 + (if '0' <= s[|s| - 1] <= '9' then s[|s| - 1] as int - '0' as int else 0)
}
function Dot(s: string): int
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
function FracText(r: nat, places: nat): string
  decreases places
{
  if places == 0 || r == 0 then "" else
  var p := Pow10(places - 1);
  if p == 0 then "" else [Digit2(r / p)] + FracText(r % p, places - 1)
}
function Pow10(n: nat): nat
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

datatype Issue = Issue(code: string, severity: string, field: string, message: string)
datatype Out = Out(refused: bool, unmodelled: bool, current: string, next: string, stage: string, terminal: bool, settled: bool, rejected: bool, transition: J, reason: string, breached: bool, limit: int, note: string, allowed: seq<string>, hours: J, amount: J, issues: seq<Issue>, states: seq<string>, texts: seq<string>)
const STATES: seq<string> := ["PDNG", "ACSP", "ACSP/ACWC", "ACCC", "RJCT"]
const TEXTS: seq<string> := ["Payment amount used only for context. No party PII processed. Use synthetic amounts and UETR values for testing.", "SWIFT-GPI-STATUS-LIFECYCLE-V1", "SWIFT GPI Tracker specification (swift.com/our-solutions/global-financial-messaging/swift-gpi); SWIFT Innotribe GPI Universal Confirmation SLA rules; ISO 20022 pacs.002 ExternalPaymentTransactionStatus1Code", "SWIFT GPI Universal Confirmation rules; ISO 20022 pacs.002 ExternalPaymentTransactionStatus1Code; SWIFT GPI Tracker service description"]
function Text(v: J): string { if v.JS? then Trim(v.s) else "" }
// upper case for ASCII letters only; status text with other letters is outside the model
function Up(c: char): char { if 'a' <= c <= 'z' then (c as int - 32) as char else c }
function Status(v: J): string { var s := Text(v); seq(|s|, i requires 0 <= i < |s| => Up(s[i])) }
predicate Foreign(s: string) { exists i :: 0 <= i < |s| && s[i] as int > 127 }
function Current(pp: J): string { Status(Get(pp, "current_status")) }
function Next(pp: J): string { Status(Get(pp, "next_status")) }
function Allowed(s: string): seq<string>
{
  if s == "PDNG" then ["ACSP", "RJCT"]
  else if s == "ACSP" then ["ACSP", "ACSP/ACWC", "ACCC", "RJCT"]
  else if s == "ACSP/ACWC" then ["ACSP", "ACCC", "RJCT"]
  else []
}
function Description(s: string): string
{
  if s == "PDNG" then "Payment is pending -- instruction received and awaiting processing by correspondent."
  else if s == "ACSP" then "Accepted and in settlement process -- correspondent acknowledged the payment, settlement underway."
  else if s == "ACSP/ACWC" then "Accepted and in settlement process, additional information awaited -- hold applied pending compliance or documentation."
  else if s == "ACCC" then "Accepted and credit completed -- funds credited to beneficiary account. Terminal state."
  else if s == "RJCT" then "Rejected -- payment could not be processed. Terminal state. Rejection reason (TxSts/StsRsnInf) required."
  else "Unknown status."
}
predicate Known(pp: J) { Current(pp) in STATES }
predicate Terminal(pp: J) { Current(pp) == "ACCC" || Current(pp) == "RJCT" }
predicate Asked(pp: J) { Known(pp) && |Next(pp)| > 0 }
predicate Permitted(pp: J) { Asked(pp) && !Terminal(pp) && Next(pp) in Allowed(Current(pp)) }
// hours in hundredths; only one decimal place is modelled
function Hours(pp: J): int { Cents(Get(pp, "hours_elapsed"), 0) }
function HoursText(h: int): string requires h >= 0 { NatStr(h / 100) + "." + [Digit2((h % 100) / 10)] }
predicate Confirmation(pp: J) { Current(pp) == "ACSP" && Next(pp) == "ACCC" && Hours(pp) > 0 }
predicate Breached(pp: J) { Confirmation(pp) && Hours(pp) > 2400 }
predicate AtRisk(pp: J) { !Confirmation(pp) && Current(pp) == "ACSP" && Hours(pp) > 2400 }
function Reason(pp: J): string
{
  if !Asked(pp) then ""
  else if Terminal(pp) then Current(pp) + " is a terminal state. No further status transitions are allowed."
  else if Next(pp) !in Allowed(Current(pp)) then
    Current(pp) + " -> " + Next(pp) + " is not a valid GPI lifecycle transition. Allowed from " + Current(pp) + ": " + Joined(Allowed(Current(pp))) + "."
  else Current(pp) + " -> " + Next(pp) + " is a valid GPI lifecycle transition."
}
function Joined(l: seq<string>): string
  decreases |l|
{
  if |l| == 0 then "none" else if |l| == 1 then l[0] else l[0] + ", " + Joined(l[1..])
}
function Note(pp: J): string
{
  var h := Hours(pp);
  if h < 0 then ""
  else if Breached(pp) then "Universal Confirmation SLA breached: " + HoursText(h) + "h elapsed; ACCC must be sent within 24h of ACSP under SWIFT GPI Universal Confirmation rules."
  else if Confirmation(pp) then "Universal Confirmation SLA met: ACCC sent " + HoursText(h) + "h after ACSP (limit 24h)."
  else if AtRisk(pp) then "Warning: " + HoursText(h) + "h elapsed in ACSP state without ACCC. Universal Confirmation SLA (24h) may be at risk."
  else ""
}
function CurrentIssues(pp: J): seq<Issue>
{
  if |Current(pp)| == 0 then [Issue("CURRENT_STATUS_ABSENT", "ERROR", "current_status", "current_status is required. Valid GPI status codes: PDNG, ACSP, ACSP/ACWC, ACCC, RJCT.")]
  else if !Known(pp) then [Issue("CURRENT_STATUS_INVALID", "ERROR", "current_status", "\"" + Current(pp) + "\" is not a recognised GPI status code. Valid: PDNG, ACSP, ACSP/ACWC, ACCC, RJCT.")]
  else []
}
function NextIssues(pp: J): seq<Issue> { if |Next(pp)| > 0 && Next(pp) !in STATES then [Issue("NEXT_STATUS_INVALID", "ERROR", "next_status", "\"" + Next(pp) + "\" is not a recognised GPI status code.")] else [] }
function TransitionIssues(pp: J): seq<Issue>
{
  if Asked(pp) && Terminal(pp) then [Issue("INVALID_TRANSITION_FROM_TERMINAL", "ERROR", "next_status", Reason(pp))]
  else if Asked(pp) && !Permitted(pp) then [Issue("INVALID_TRANSITION", "ERROR", "next_status", Reason(pp))]
  else []
}
function SlaIssues(pp: J): seq<Issue>
{
  if Breached(pp) then [Issue("SLA_BREACH_UNIVERSAL_CONFIRMATION", "ERROR", "hours_elapsed", Note(pp))]
  else if AtRisk(pp) then [Issue("SLA_AT_RISK", "WARNING", "hours_elapsed", Note(pp))]
  else []
}
predicate Outside(pp: J)
{
  Foreign(Text(Get(pp, "current_status"))) || Foreign(Text(Get(pp, "next_status"))) || Odd(Get(pp, "hours_elapsed")) || Odd(Get(pp, "amount_usd")) || Hours(pp) % 10 != 0
}
function Positive(c: int): J { if c > 0 then M(c) else JN }
function OrNullText(s: string): J { if s == "" then JN else JS(s) }
function IssueJson(i: Issue): J { JO([F("code", T(i.code)), F("severity", T(i.severity)), F("field", T(i.field)), F("message", T(i.message))]) }
function TextAt(l: seq<string>, i: nat): J { if i < |l| then JS(l[i]) else JU }
function Payload(o: Out): J
{
  JO([F("current_status", OrNullText(o.current)), F("next_status", OrNullText(o.next)), F("stage_description", T(o.stage)), F("is_terminal", B(o.terminal)), F("is_settled", B(o.settled)), F("is_rejected", B(o.rejected)), F("transition_valid", o.transition), F("transition_reason", T(o.reason)), F("sla_breached", B(o.breached)), F("sla_hours_limit", N(o.limit)), F("sla_note", T(o.note)), F("allowed_next_statuses", Texts(o.allowed)), F("hours_elapsed", o.hours), F("amount_usd", o.amount), F("issues", JA(seq(|o.issues|, i requires 0 <= i < |o.issues| => IssueJson(o.issues[i])))), F("lifecycle_states", Texts(o.states)), F("pii_note", TextAt(o.texts, 0)), F("table_version", TextAt(o.texts, 1)), F("table_source", TextAt(o.texts, 2)), F("regulatory_basis", TextAt(o.texts, 3))])
}
predicate Clause01(o: Out) { !o.refused }
predicate Clause02(pp: J, o: Out) { o.unmodelled <==> Outside(pp) }
predicate Clause03(pp: J, o: Out) { o.current == Current(pp) }
predicate Clause04(pp: J, o: Out) { o.next == Next(pp) }
predicate Clause05(pp: J, o: Out) { o.stage == Description(Current(pp)) }
predicate Clause06(pp: J, o: Out) { o.terminal <==> Terminal(pp) }
predicate Clause07(pp: J, o: Out) { o.settled <==> Current(pp) == "ACCC" }
predicate Clause08(pp: J, o: Out) { o.rejected <==> Current(pp) == "RJCT" }
predicate Clause09(pp: J, o: Out) { o.transition == (if Asked(pp) then B(Permitted(pp)) else JN) }
predicate Clause10(pp: J, o: Out) { o.reason == Reason(pp) }
predicate Clause11(pp: J, o: Out) { o.breached <==> Breached(pp) }
predicate Clause12(o: Out) { o.limit == 24 }
predicate Clause13(pp: J, o: Out) { o.note == Note(pp) }
predicate Clause14(pp: J, o: Out) { o.allowed == Allowed(Current(pp)) }
predicate Clause15(pp: J, o: Out) { o.hours == Positive(Hours(pp)) }
predicate Clause16(pp: J, o: Out) { o.amount == Positive(Cents(Get(pp, "amount_usd"), 0)) }
predicate Clause17(pp: J, o: Out) { o.issues == CurrentIssues(pp) + NextIssues(pp) + TransitionIssues(pp) + SlaIssues(pp) }
predicate Clause18(o: Out) { o.states == STATES }
predicate Clause19(o: Out) { o.texts == TEXTS }
predicate Clause20(o: Out) { o.transition == JB(true) ==> o.next in o.allowed }
predicate Clause21(o: Out) { o.terminal ==> o.transition != JB(true) && |o.allowed| == 0 }
predicate Clause22(o: Out) { o.breached ==> o.current == "ACSP" && o.next == "ACCC" }
predicate Clause23(o: Out) { o.settled ==> o.terminal }
predicate Clause24(o: Out) { o.transition == JB(false) ==> |o.issues| > 0 }

lemma WitnessAllowed()
  ensures "RJCT" in Allowed("PDNG") && Allowed("ACCC") == [] && Joined([]) == "none"
{ }
lemma WitnessHours()
  ensures Positive(0) == JN && Description("x") == "Unknown status."
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures !o.refused
  ensures o.unmodelled <==> Outside(pp)
  ensures o.current == Current(pp)
  ensures o.next == Next(pp)
  ensures o.stage == Description(Current(pp))
  ensures o.terminal <==> Terminal(pp)
  ensures o.settled <==> Current(pp) == "ACCC"
  ensures o.rejected <==> Current(pp) == "RJCT"
  ensures o.transition == (if Asked(pp) then B(Permitted(pp)) else JN)
  ensures o.reason == Reason(pp)
  ensures o.breached <==> Breached(pp)
  ensures o.limit == 24
  ensures o.note == Note(pp)
  ensures o.allowed == Allowed(Current(pp))
  ensures o.hours == Positive(Hours(pp))
  ensures o.amount == Positive(Cents(Get(pp, "amount_usd"), 0))
  ensures o.issues == CurrentIssues(pp) + NextIssues(pp) + TransitionIssues(pp) + SlaIssues(pp)
  ensures o.states == STATES
  ensures o.texts == TEXTS
  ensures o.transition == JB(true) ==> o.next in o.allowed
  ensures o.terminal ==> o.transition != JB(true) && |o.allowed| == 0
  ensures o.breached ==> o.current == "ACSP" && o.next == "ACCC"
  ensures o.settled ==> o.terminal
  ensures o.transition == JB(false) ==> |o.issues| > 0
{
  var c := Current(pp);
  var issues := CurrentIssues(pp) + NextIssues(pp) + TransitionIssues(pp) + SlaIssues(pp);
  if Asked(pp) && !Permitted(pp) { assert |TransitionIssues(pp)| == 1; }
  o := Out(false, Outside(pp), c, Next(pp), Description(c), Terminal(pp), c == "ACCC", c == "RJCT", if Asked(pp) then B(Permitted(pp)) else JN, Reason(pp), Breached(pp), 24, Note(pp), Allowed(c), Positive(Hours(pp)), Positive(Cents(Get(pp, "amount_usd"), 0)), issues, STATES, TEXTS);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert Clause01(o);
  assert Clause02(pp, o);
  assert Clause03(pp, o);
  assert Clause04(pp, o);
  assert Clause05(pp, o);
  assert Clause06(pp, o);
  assert Clause07(pp, o);
  assert Clause08(pp, o);
  assert Clause09(pp, o);
  assert Clause10(pp, o);
  assert Clause11(pp, o);
  assert Clause12(o);
  assert Clause13(pp, o);
  assert Clause14(pp, o);
  assert Clause15(pp, o);
  assert Clause16(pp, o);
  assert Clause17(pp, o);
  assert Clause18(o);
  assert Clause19(o);
  assert Clause20(o);
  assert Clause21(o);
  assert Clause22(o);
  assert Clause23(o);
  assert Clause24(o);
}
