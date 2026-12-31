// Target: art-246-lei-payment-binding-linter. Model of compute(pp).output_payload.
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

// upper case for ASCII letters; other letters are outside the model
function Up(c: char): char { if 'a' <= c <= 'z' then (c as int - 32) as char else c }
function Upper(s: string): string
  decreases |s|
  ensures |Upper(s)| == |s|
{
  if |s| == 0 then "" else [Up(s[0])] + Upper(s[1..])
}
predicate Alnum(c: char) { 'A' <= c <= 'Z' || '0' <= c <= '9' }
predicate AllAlnum(s: string) { forall i :: 0 <= i < |s| ==> Alnum(s[i]) }
function Text(v: J): string { if v.JS? then Trim(v.s) else "" }

datatype Lei = Lei(lei: J, valid: J, error: J)
datatype Field = Field(label_: string, present: bool, weight: int)
datatype Issue = Issue(code: string, severity: string, field: string, message: J)
datatype Out = Out(refused: bool, lei_valid: bool, error_count: int, originator: Lei, beneficiary: Lei, score: int, tier: string, fields: seq<Field>, issues: seq<Issue>, pii_note: string, table_version: string, table_source: string, basis: string)
const PII: string := "LEIs are PUBLIC registry data (GLEIF global LEI database, gleif.org). Party names and account identifiers are processed structurally for presence/format only. No real PII processed -- use synthetic data for testing."
const VERSION: string := "ISO17442-LEI-CHECK-2024 + WOLFSBERG-PAYMENT-TRANSPARENCY-2023"
const SOURCE: string := "ISO 17442:2020 Legal Entity Identifier (iso.org/standard/78829.html); ISO 7064:2003 Mod 97-10 check digit algorithm; Wolfsberg Payment Transparency Standards 2023 (wolfsberg-principles.com/documents/wolfsberg-payment-transparency-standards)"
const BASIS: string := "ISO 17442:2020 Legal Entity Identifier; ISO 7064:2003 Mod 97-10; Wolfsberg Payment Transparency Standards 2023; CPMI d218 LEI mandate guidance"
function Digits(c: char): string { if '0' <= c <= '9' then [c] else if 'A' <= c <= 'Z' then NatStr(c as int - 55) else "" }
function Expand(s: string): string
  decreases |s|
{
  if |s| == 0 then "" else Digits(s[0]) + Expand(s[1..])
}
function Mod97(s: string, r: int): int
  requires 0 <= r < 97
  decreases |s|
  ensures 0 <= Mod97(s, r) < 97
{
  if |s| == 0 then r else Mod97(s[1..], (r * 10 + (s[0] as int - '0' as int)) % 97)
}
predicate Shape(s: string) { |s| == 20 && AllAlnum(s) }
predicate Passes(s: string) { Shape(s) && Mod97(Expand(s), 0) == 1 }
function Valid(s: string): J { if s == "" then JN else JB(Passes(s)) }
function Error(s: string): J
{
  if s == "" then JS("Not provided")
  else if !Shape(s) then JS("LEI must be exactly 20 alphanumeric characters (ISO 17442 format). Got " + NatStr(|s|) + " chars.")
  else if Mod97(Expand(s), 0) != 1 then JS("ISO 17442 mod-97 check failed (remainder " + NatStr(Mod97(Expand(s), 0)) + ", expected 1). LEI has invalid check digits.")
  else JN
}
function Result(s: string): Lei { Lei(if s == "" then JN else JS(s), Valid(s), Error(s)) }
function Code(pp: J, k: string): string { Upper(Text(Get(pp, k))) }
function Problems(a: string, b: string): seq<Issue>
{
  (if Valid(a) == JB(false) then [Issue("ORIGINATOR_LEI_INVALID", "ERROR", "Dbtr/Id/LEI", Error(a))] else [])
  + (if Valid(b) == JB(false) then [Issue("BENEFICIARY_LEI_INVALID", "ERROR", "Cdtr/Id/LEI", Error(b))] else [])
}
function Table(pp: J): seq<Field>
{
  [Field("Originator name", Text(Get(pp, "originator_name")) != "", 20), Field("Originator account", Text(Get(pp, "originator_account")) != "", 15), Field("Originator LEI", Code(pp, "originator_lei") != "", 20), Field("Beneficiary name", Text(Get(pp, "beneficiary_name")) != "", 20), Field("Beneficiary account", Text(Get(pp, "beneficiary_account")) != "", 15), Field("Beneficiary LEI", Code(pp, "beneficiary_lei") != "", 20)]
}
function W(f: Field): int { if f.present then f.weight else 0 }
function Achieved(t: seq<Field>): int requires |t| == 6 { W(t[0]) + W(t[1]) + W(t[2]) + W(t[3]) + W(t[4]) + W(t[5]) }
// Math.round(achieved / 110 * 100); the exact value is never halfway between two integers
function Percent(a: int): int { (20 * a + 11) / 22 }
function TierOf(s: int): string { if s >= 80 then "HIGH" else if s >= 50 then "MEDIUM" else "LOW" }
predicate OriginatorRule(pp: J, o: Out) { o.originator == Result(Code(pp, "originator_lei")) }
predicate BeneficiaryRule(pp: J, o: Out) { o.beneficiary == Result(Code(pp, "beneficiary_lei")) }
predicate IssueRule(pp: J, o: Out) { o.issues == Problems(Code(pp, "originator_lei"), Code(pp, "beneficiary_lei")) }
predicate FieldRule(pp: J, o: Out) { o.fields == Table(pp) }
predicate ScoreRule(o: Out) { |o.fields| == 6 && o.score == Percent(Achieved(o.fields)) }
predicate TierRule(o: Out) { o.tier == TierOf(o.score) }
predicate CountMatches(o: Out) { o.error_count == |o.issues| }
predicate ValidIffNoIssue(o: Out) { o.lei_valid <==> |o.issues| == 0 }
predicate ValidMeansNoFalse(o: Out) { o.lei_valid <==> o.originator.valid != JB(false) && o.beneficiary.valid != JB(false) }
predicate ScoreRange(o: Out) { 0 <= o.score <= 100 }

lemma WitnessPercent()
  ensures Percent(110) == 100 && Percent(0) == 0 && Percent(20) == 18
{ }
lemma WitnessShape()
  ensures !Shape("X") && Valid("") == JN && Digits('A') == "10"
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures !o.refused
  ensures o.originator == Result(Code(pp, "originator_lei"))
  ensures o.beneficiary == Result(Code(pp, "beneficiary_lei"))
  ensures o.issues == Problems(Code(pp, "originator_lei"), Code(pp, "beneficiary_lei"))
  ensures o.fields == Table(pp)
  ensures |o.fields| == 6 && o.score == Percent(Achieved(o.fields))
  ensures o.tier == TierOf(o.score)
  ensures o.error_count == |o.issues|
  ensures o.lei_valid <==> |o.issues| == 0
  ensures o.lei_valid <==> o.originator.valid != JB(false) && o.beneficiary.valid != JB(false)
  ensures 0 <= o.score <= 100
  ensures o.pii_note == PII
  ensures o.table_version == VERSION
  ensures o.table_source == SOURCE
  ensures o.basis == BASIS
{
  var a := Code(pp, "originator_lei");
  var b := Code(pp, "beneficiary_lei");
  var issues := Problems(a, b);
  var t := Table(pp);
  var score := Percent(Achieved(t));
  o := Out(false, |issues| == 0, |issues|, Result(a), Result(b), score, TierOf(score), t, issues, PII, VERSION, SOURCE, BASIS);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert !o.refused;
  assert OriginatorRule(pp, o);
  assert BeneficiaryRule(pp, o);
  assert IssueRule(pp, o);
  assert FieldRule(pp, o);
  assert ScoreRule(o);
  assert TierRule(o);
  assert CountMatches(o);
  assert ValidIffNoIssue(o);
  assert ValidMeansNoFalse(o);
  assert ScoreRange(o);
  assert o.pii_note == PII;
  assert o.table_version == VERSION;
  assert o.table_source == SOURCE;
  assert o.basis == BASIS;
}
