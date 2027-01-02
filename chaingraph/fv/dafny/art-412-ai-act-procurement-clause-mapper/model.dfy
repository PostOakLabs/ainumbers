// Target: art-412-ai-act-procurement-clause-mapper. Model of compute(pp).output_payload.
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

datatype Out = Out(refused: bool, unmodelled: bool, tier: J, template: J, clauses: seq<string>, pass: bool, detail: string, lowered: string, context: string, source: string, mode: string, not_advice: bool, disclaimer: string)
const SOURCE: string := "https://digital-strategy.ec.europa.eu/en/policies/model-contractual-ai-clauses"
const DISCLAIMER: string := "Not legal advice. This tool selects the EU Model Contractual AI Clauses (MCC-AI) template and Chapter III clause set that corresponds to the supplied AI Act risk tier, and points to the official source. It does not vendor, draft, or advise on clause text. Consult a licensed attorney for your jurisdiction."
const INVALID: string := "risk_tier must be \"high-risk\" or \"light\" (derive from an upstream AI Act classifier)"
// ASCII letters and the Kelvin sign (which lower-cases to k) are the only letters the model lower-cases
function Low(c: char): char { if 'A' <= c <= 'Z' then (c as int + 32) as char else if c == '\U{212A}' then 'k' else c }
function Lower(s: string): string { seq(|s|, i requires 0 <= i < |s| => Low(s[i])) }
function Text(v: J): string { if v.JS? then Trim(v.s) else "" }
function Tier(pp: J): string { Lower(Text(Get(pp, "risk_tier"))) }
predicate Foreign(s: string) { exists i :: 0 <= i < |s| && s[i] as int > 127 && s[i] != '\U{212A}' }
predicate IsHigh(pp: J) { Tier(pp) == "high-risk" }
predicate IsLight(pp: J) { Tier(pp) == "light" }
function Payload(o: Out): J
{
  JO([F("risk_tier", o.tier), F("template", o.template), F("applicable_chapter_iii_clauses", Texts(o.clauses)), F("official_source_url", T(o.source)), F("checks", JA([JO([F("check", T("risk_tier_valid")), F("pass", B(o.pass)), F("detail", T(o.detail))])])), F("variable_map", JO([F("risk_tier", T(o.lowered)), F("deployment_context", T(o.context))])), F("license_mode", T(o.mode)), F("not_legal_advice", B(o.not_advice)), F("disclaimer", T(o.disclaimer))])
}
predicate Clause01(o: Out) { !o.refused }
predicate Clause02(pp: J, o: Out) { o.unmodelled <==> Foreign(Text(Get(pp, "risk_tier"))) }
predicate Clause03(pp: J, o: Out) { o.pass <==> IsHigh(pp) || IsLight(pp) }
predicate Clause04(pp: J, o: Out) { o.tier == (if IsHigh(pp) || IsLight(pp) then T(Tier(pp)) else JN) }
predicate Clause05(pp: J, o: Out) { IsHigh(pp) ==> o.template == T("High-Risk") }
predicate Clause06(pp: J, o: Out) { IsLight(pp) ==> o.template == T("Light") }
predicate Clause07(pp: J, o: Out) { !IsHigh(pp) && !IsLight(pp) ==> o.template == JN }
predicate Clause08(pp: J, o: Out) { IsHigh(pp) ==> o.clauses == ["transparency", "risk_management", "data_governance", "human_oversight", "cybersecurity"] }
predicate Clause09(pp: J, o: Out) { IsLight(pp) ==> o.clauses == ["transparency", "record_keeping"] }
predicate Clause10(pp: J, o: Out) { !IsHigh(pp) && !IsLight(pp) ==> o.clauses == [] }
predicate Clause11(pp: J, o: Out) { o.detail == (if IsHigh(pp) || IsLight(pp) then Tier(pp) else INVALID) }
predicate Clause12(pp: J, o: Out) { o.lowered == Tier(pp) }
predicate Clause13(pp: J, o: Out) { o.context == Text(Get(pp, "deployment_context")) }
predicate Clause14(o: Out) { o.source == SOURCE }
predicate Clause15(o: Out) { o.mode == "reference-only" }
predicate Clause16(o: Out) { o.not_advice }
predicate Clause17(o: Out) { o.disclaimer == DISCLAIMER }
predicate Clause18(o: Out) { o.template == JN <==> o.tier == JN }
predicate Clause19(o: Out) { |o.clauses| == 0 <==> o.template == JN }
predicate Clause20(o: Out) { |o.clauses| > 0 ==> o.clauses[0] == "transparency" }

lemma WitnessLower()
  ensures Low('A') == 'a' && Low('\U{212A}') == 'k' && Low('-') == '-'
{ }
lemma WitnessForeign()
  ensures !Foreign("") && Text(JN) == ""
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures !o.refused
  ensures o.unmodelled <==> Foreign(Text(Get(pp, "risk_tier")))
  ensures o.pass <==> IsHigh(pp) || IsLight(pp)
  ensures o.tier == (if IsHigh(pp) || IsLight(pp) then T(Tier(pp)) else JN)
  ensures IsHigh(pp) ==> o.template == T("High-Risk")
  ensures IsLight(pp) ==> o.template == T("Light")
  ensures !IsHigh(pp) && !IsLight(pp) ==> o.template == JN
  ensures IsHigh(pp) ==> o.clauses == ["transparency", "risk_management", "data_governance", "human_oversight", "cybersecurity"]
  ensures IsLight(pp) ==> o.clauses == ["transparency", "record_keeping"]
  ensures !IsHigh(pp) && !IsLight(pp) ==> o.clauses == []
  ensures o.detail == (if IsHigh(pp) || IsLight(pp) then Tier(pp) else INVALID)
  ensures o.lowered == Tier(pp)
  ensures o.context == Text(Get(pp, "deployment_context"))
  ensures o.source == SOURCE
  ensures o.mode == "reference-only"
  ensures o.not_advice
  ensures o.disclaimer == DISCLAIMER
  ensures o.template == JN <==> o.tier == JN
  ensures |o.clauses| == 0 <==> o.template == JN
  ensures |o.clauses| > 0 ==> o.clauses[0] == "transparency"
{
  var tier := Tier(pp);
  var valid := tier == "high-risk" || tier == "light";
  var template := if tier == "high-risk" then T("High-Risk") else if tier == "light" then T("Light") else JN;
  var clauses := if tier == "high-risk" then ["transparency", "risk_management", "data_governance", "human_oversight", "cybersecurity"] else if tier == "light" then ["transparency", "record_keeping"] else [];
  o := Out(false, Foreign(Text(Get(pp, "risk_tier"))), if valid then T(tier) else JN, template, clauses, valid, if valid then tier else INVALID, tier, Text(Get(pp, "deployment_context")), SOURCE, "reference-only", true, DISCLAIMER);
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
  assert Clause12(pp, o);
  assert Clause13(pp, o);
  assert Clause14(o);
  assert Clause15(o);
  assert Clause16(o);
  assert Clause17(o);
  assert Clause18(o);
  assert Clause19(o);
  assert Clause20(o);
}
