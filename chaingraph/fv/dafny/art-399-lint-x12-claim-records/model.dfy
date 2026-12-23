// Target: art-399-lint-x12-claim-records. Model of compute(pp).output_payload.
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
datatype Out = Out(refused: bool, unmodelled: bool, remit: bool, compliant: bool, errors: nat, warnings: nat, claim_count: nat, charge: int, paid: J, sum: int, payments: nat, balances: J, issues: seq<Issue>, texts: seq<string>)
const TEXTS: seq<string> := ["lint_x12_claim_records checks X12 837/835 ENVELOPE control-number continuity and, for 835, payment-amount balancing (arithmetic only) -- a FORMAT-ONLY validator over identifiers and amounts, never claim content.", "This schema is structurally PHI-IMPOSSIBLE: it defines only envelope control numbers, claim/payment identifiers, and monetary amounts -- no patient name, DOB, diagnosis, or any clinical field exists in the input or output. See the HIPAA-Security WATCH row for the separate, un-triggered security-rule surface.", "This lints X12 837/835 ENVELOPE structure and 835 payment balancing only, from public CMS companion-guide summaries. It does not implement the full licensed X12 implementation guide, and defines no clinical/PHI fields whatsoever.", "X12-837-835-ENVELOPE-BALANCE-PUBLIC-SUBSET-V1", "CMS X12 837/835 Companion Guide public summaries (cms.gov); ASC X12 005010 envelope structure (public control-number continuity rules: ISA13/IEA02, GS06/GE02, ST02/SE02).", "ASC X12 005010 837/835 transaction sets; CMS companion-guide public summaries; HIPAA Administrative Simplification transaction-standard rule (45 CFR Part 162)."]
function Text(v: J): string { if v.JS? then Trim(v.s) else "" }
function Part(c: J, k: string): J { if Truthy(c) then Get(c, k) else c }
predicate Remit(pp: J) { Text(Get(pp, "message_type")) == "835" }
function E(code: string, field: string, message: string): Issue { Issue(code, "ERROR", field, message) }
function Pair(pp: J, a: string, b: string, missing: string, missingField: string, missingText: string, mismatch: string, head: string, mid: string, tail: string): seq<Issue>
{
  var x := Text(Get(Get(pp, "envelope"), a));
  var y := Text(Get(Get(pp, "envelope"), b));
  if x == "" || y == "" then [E(missing, missingField, missingText)]
  else if x != y then [E(mismatch, missingField, head + x + mid + y + tail)]
  else []
}
function Interchange(pp: J): seq<Issue> { Pair(pp, "isa13", "iea02", "INTERCHANGE_CONTROL_NUMBER_MISSING", "isa13/iea02", "Interchange control number (ISA13) or trailer (IEA02) missing.", "INTERCHANGE_CONTROL_MISMATCH", "ISA13 (", ") does not match IEA02 (", ") -- interchange control-number continuity broken.") }
function Group(pp: J): seq<Issue> { Pair(pp, "gs06", "ge02", "GROUP_CONTROL_NUMBER_MISSING", "gs06/ge02", "Group control number (GS06) or trailer (GE02) missing.", "GROUP_CONTROL_MISMATCH", "GS06 (", ") does not match GE02 (", ") -- group control-number continuity broken.") }
function Transaction(pp: J): seq<Issue> { Pair(pp, "st02", "se02", "TRANSACTION_CONTROL_NUMBER_MISSING", "st02/se02", "Transaction set control number (ST02) or trailer (SE02) missing.", "TRANSACTION_CONTROL_MISMATCH", "ST02 (", ") does not match SE02 (", ") -- transaction control-number continuity broken.") }
function Envelope(pp: J): seq<Issue> { Interchange(pp) + Group(pp) + Transaction(pp) }
function Claims(pp: J): seq<J> { if Get(pp, "claims").JA? then Get(pp, "claims").xs else [] }
function Remittance(pp: J): J { var r := Get(pp, "remittance"); if Truthy(r) then r else JO([]) }
function Payments(pp: J): seq<J> { var p := Get(Remittance(pp), "claim_payments"); if p.JA? then p.xs else [] }
predicate Finite(v: J) { !v.JU? && !(v.JNum? && (v.s == "Infinity" || v.s == "-Infinity")) }
predicate Good(c: J, k: string) { Finite(Part(c, k)) && Cents(Part(c, k), 0) >= 0 }
function ClaimIssues(c: J, i: nat): seq<Issue>
{
  (if Text(Part(c, "claim_id")) == "" then [E("CLAIM_ID_ABSENT", "claims[" + NatStr(i) + "].claim_id", "Claim " + NatStr(i) + " missing claim_id (CLM01).")] else []) +
  (if !Good(c, "charge_amount") then [E("CHARGE_AMOUNT_INVALID", "claims[" + NatStr(i) + "].charge_amount", "Claim " + NatStr(i) + " charge_amount (CLM02) absent, non-numeric, or negative.")] else [])
}
function PaymentIssues(c: J, i: nat): seq<Issue>
{
  (if Text(Part(c, "claim_id")) == "" then [E("CLAIM_ID_ABSENT", "remittance.claim_payments[" + NatStr(i) + "].claim_id", "Claim payment " + NatStr(i) + " missing claim_id (CLP01).")] else []) +
  (if !Good(c, "paid_amount") then [E("PAID_AMOUNT_INVALID", "remittance.claim_payments[" + NatStr(i) + "].paid_amount", "Claim payment " + NatStr(i) + " paid_amount (CLP04) absent, non-numeric, or negative.")] else [])
}
function AllClaimIssues(l: seq<J>): seq<Issue>
  decreases |l|
{
  if |l| == 0 then [] else AllClaimIssues(l[..|l| - 1]) + ClaimIssues(l[|l| - 1], |l| - 1)
}
function AllPaymentIssues(l: seq<J>): seq<Issue>
  decreases |l|
{
  if |l| == 0 then [] else AllPaymentIssues(l[..|l| - 1]) + PaymentIssues(l[|l| - 1], |l| - 1)
}
function GoodSum(l: seq<J>, k: string): int
  decreases |l|
{
  if |l| == 0 then 0 else GoodSum(l[..|l| - 1], k) + (if Good(l[|l| - 1], k) then Cents(Part(l[|l| - 1], k), 0) else 0)
}
function Total(pp: J): J { Get(Remittance(pp), "total_paid_amount") }
predicate Comparable(pp: J) { Finite(Total(pp)) && |Payments(pp)| > 0 }
function Gap(pp: J): int { Abs(Cents(Total(pp), 0) - GoodSum(Payments(pp), "paid_amount")) }
function RemitIssues(pp: J): seq<Issue>
{
  (if !Finite(Total(pp)) then [E("TOTAL_PAID_AMOUNT_ABSENT", "remittance.total_paid_amount", "Remittance total paid amount (BPR02) absent or non-numeric.")] else []) +
  (if |Payments(pp)| == 0 then [E("NO_CLAIM_PAYMENTS_PRESENT", "remittance.claim_payments", "835 transaction contains no claim-payment (CLP) loops.")] else []) +
  AllPaymentIssues(Payments(pp)) +
  (if Comparable(pp) && Gap(pp) > 1 then [E("REMITTANCE_BALANCE_MISMATCH", "remittance", "Remittance total_paid_amount (" + DecText(Cents(Total(pp), 0), 2) + ") does not equal sum of claim_payments (" + DecText(GoodSum(Payments(pp), "paid_amount"), 2) + ").")] else [])
}
function NoteIssues(pp: J): seq<Issue> { if |Claims(pp)| == 0 then [E("NO_CLAIMS_PRESENT", "claims", "837 transaction contains no claim loops.")] else AllClaimIssues(Claims(pp)) }
function IssuesOf(pp: J): seq<Issue> { Envelope(pp) + (if Remit(pp) then RemitIssues(pp) else NoteIssues(pp)) }
predicate TooBig(l: seq<J>, k: string) { exists i :: 0 <= i < |l| && (Odd(Part(l[i], k)) || Cents(Part(l[i], k), 0) >= 10000000000) }
// a difference of exactly one cent is left out: there floating point decides the tolerance test
predicate Outside(pp: J) { if Remit(pp) then Odd(Total(pp)) || TooBig(Payments(pp), "paid_amount") || |Payments(pp)| > 1000 || (Comparable(pp) && Gap(pp) == 1) else TooBig(Claims(pp), "charge_amount") || |Claims(pp)| > 1000 }
function IssueJson(i: Issue): J { JO([F("code", T(i.code)), F("severity", T(i.severity)), F("field", T(i.field)), F("message", T(i.message))]) }
function Mid(o: Out): seq<KV>
{
  if o.remit then [F("total_paid_amount", o.paid), F("sum_claim_payments", M(o.sum)), F("claim_payment_count", N(o.payments)), F("balances", o.balances)]
  else [F("claim_count", N(o.claim_count)), F("total_charge_amount", M(o.charge))]
}
function TextAt(l: seq<string>, i: nat): J { if i < |l| then JS(l[i]) else JU }
function Payload(o: Out): J
{
  JO([F("message_type", T(if o.remit then "835" else "837")), F("compliant", B(o.compliant)), F("error_count", N(o.errors)), F("warning_count", N(o.warnings))] + Mid(o) + [F("issues", JA(seq(|o.issues|, i requires 0 <= i < |o.issues| => IssueJson(o.issues[i])))), F("disambiguation", TextAt(o.texts, 0)), F("phi_note", TextAt(o.texts, 1)), F("subset_coverage_statement", TextAt(o.texts, 2)), F("table_version", TextAt(o.texts, 3)), F("table_source", TextAt(o.texts, 4)), F("regulatory_basis", TextAt(o.texts, 5))])
}
predicate Clause01(o: Out) { !o.refused }
predicate Clause02(pp: J, o: Out) { o.unmodelled <==> Outside(pp) }
predicate Clause03(pp: J, o: Out) { o.remit <==> Remit(pp) }
predicate Clause04(pp: J, o: Out) { o.issues == IssuesOf(pp) }
predicate Clause05(o: Out) { o.errors == |o.issues| }
predicate Clause06(o: Out) { o.warnings == 0 }
predicate Clause07(o: Out) { o.compliant <==> o.errors == 0 }
predicate Clause08(pp: J, o: Out) { !o.remit ==> o.claim_count == |Claims(pp)| }
predicate Clause09(pp: J, o: Out) { !o.remit ==> o.charge == GoodSum(Claims(pp), "charge_amount") }
predicate Clause10(pp: J, o: Out) { o.remit ==> o.paid == (if Finite(Total(pp)) then M(Cents(Total(pp), 0)) else JN) }
predicate Clause11(pp: J, o: Out) { o.remit ==> o.sum == GoodSum(Payments(pp), "paid_amount") }
predicate Clause12(pp: J, o: Out) { o.remit ==> o.payments == |Payments(pp)| }
predicate Clause13(pp: J, o: Out) { o.remit ==> o.balances == (if Comparable(pp) then B(Gap(pp) <= 1) else JN) }
predicate Clause14(o: Out) { o.texts == TEXTS }
predicate Clause15(o: Out) { o.charge >= 0 && o.sum >= 0 }
predicate Clause16(o: Out) { o.remit && o.balances == JB(false) ==> !o.compliant }

lemma WitnessSums()
  ensures GoodSum([], "paid_amount") == 0 && AllClaimIssues([]) == []
{ }
lemma WitnessText()
  ensures Text(JN) == "" && |TEXTS| == 6
{ }
lemma ClaimSumNonNegative(l: seq<J>, k: string)
  ensures GoodSum(l, k) >= 0
  decreases |l|
{
  if |l| > 0 { ClaimSumNonNegative(l[..|l| - 1], k); }
}

method TwinCompute(pp: J) returns (o: Out)
  ensures !o.refused
  ensures o.unmodelled <==> Outside(pp)
  ensures o.remit <==> Remit(pp)
  ensures o.issues == IssuesOf(pp)
  ensures o.errors == |o.issues|
  ensures o.warnings == 0
  ensures o.compliant <==> o.errors == 0
  ensures !o.remit ==> o.claim_count == |Claims(pp)|
  ensures !o.remit ==> o.charge == GoodSum(Claims(pp), "charge_amount")
  ensures o.remit ==> o.paid == (if Finite(Total(pp)) then M(Cents(Total(pp), 0)) else JN)
  ensures o.remit ==> o.sum == GoodSum(Payments(pp), "paid_amount")
  ensures o.remit ==> o.payments == |Payments(pp)|
  ensures o.remit ==> o.balances == (if Comparable(pp) then B(Gap(pp) <= 1) else JN)
  ensures o.texts == TEXTS
  ensures o.charge >= 0 && o.sum >= 0
  ensures o.remit && o.balances == JB(false) ==> !o.compliant
{
  var remit := Remit(pp);
  var issues := IssuesOf(pp);
  ClaimSumNonNegative(Claims(pp), "charge_amount");
  ClaimSumNonNegative(Payments(pp), "paid_amount");
  var paid := if Finite(Total(pp)) then M(Cents(Total(pp), 0)) else JN;
  var balances := if Comparable(pp) then B(Gap(pp) <= 1) else JN;
  if remit && Comparable(pp) && Gap(pp) > 1 {
    assert |RemitIssues(pp)| > 0;
  }
  o := Out(false, Outside(pp), remit, |issues| == 0, |issues|, 0, if remit then 0 else |Claims(pp)|, if remit then 0 else GoodSum(Claims(pp), "charge_amount"), if remit then paid else JN, if remit then GoodSum(Payments(pp), "paid_amount") else 0, if remit then |Payments(pp)| else 0, if remit then balances else JN, issues, TEXTS);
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
  assert Clause05(o);
  assert Clause06(o);
  assert Clause07(o);
  assert Clause08(pp, o);
  assert Clause09(pp, o);
  assert Clause10(pp, o);
  assert Clause11(pp, o);
  assert Clause12(pp, o);
  assert Clause13(pp, o);
  assert Clause14(o);
  assert Clause15(o);
  assert Clause16(o);
}
