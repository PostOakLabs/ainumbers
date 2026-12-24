// Target: art-25-a2a-agent-card-validator. Model of compute(pp).output_payload.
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

// String(v): arrays join their elements (null becomes empty), objects give [object Object],
// and an object with its own toString key (not callable after JSON.parse) throws.
predicate BadString(v: J)
  decreases v
{
  match v
  case JO(kvs) => exists i :: 0 <= i < |kvs| && kvs[i].k == "toString"
  case JA(xs) => exists i :: 0 <= i < |xs| && BadString(xs[i])
  case _ => false
}
function Str(v: J): string
  decreases v, 0
{
  match v
  case JU => "undefined"
  case JN => "null"
  case JB(b) => if b then "true" else "false"
  case JNum(s) => s
  case JS(s) => s
  case JA(xs) => Join(xs)
  case JO(_) => "[object Object]"
}
function Join(xs: seq<J>): string
  decreases xs, 1
{
  if |xs| == 0 then "" else
  var head := if Nullish(xs[0]) then "" else Str(xs[0]);
  if |xs| == 1 then head else head + "," + Join(xs[1..])
}

function Digit(d: int): char requires 0 <= d < 10 { "0123456789"[d] }
function NatStr(n: nat): string
  decreases n
{
  if n < 10 then [Digit(n)] else NatStr(n / 10) + [Digit(n % 10)]
}

predicate Has(v: J, k: string) { v.JO? && exists i :: 0 <= i < |v.kvs| && v.kvs[i].k == k }

function Push<T>(a: seq<T>, x: T): seq<T> { a + [x] }
predicate InRange(i: int, n: int) { 0 <= i <= n }

datatype F = F(level: string, msg: string)
datatype Out = Out(refused: bool, verdict: string, score: int, errors: int, warnings: int, passes: int, has_ap2_extension: bool, has_signed_card: bool, findings: seq<F>)
function Card(pp: J): J { var c := Get(pp, "agent_card"); if Nullish(c) then pp else c }
function Text(v: J): string { if BadString(v) then "" else Str(v) }
predicate IsText(v: J) { v.JS? && |v.s| > 0 }
// ASCII case folding only, as a regular expression without the u flag compares these letters
function Fold(c: char): char { if 'A' <= c <= 'Z' then (c as int + 32) as char else c }
predicate At(s: string, p: string, i: int) { 0 <= i <= |s| - |p| && forall k :: 0 <= k < |p| ==> Fold(s[i + k]) == p[k] }
predicate Mentions(s: string, p: string) { exists i :: 0 <= i <= |s| && At(s, p, i) }
predicate Https(v: J) { v.JS? && |v.s| >= 8 && v.s[..8] == "https://" }
function Missing(c: J, k: string): seq<F> { if IsText(Get(c, k)) then [] else [F("error", "Missing required \"" + k + "\" (string).")] }
function Core(c: J): seq<F>
{
  var m := Missing(c, "name") + Missing(c, "description") + Missing(c, "url") + Missing(c, "version");
  if |m| > 0 then m else [F("pass", "Core identity fields present (name, description, url, version).")]
}
function Protocol(c: J): seq<F>
{
  if !Has(c, "protocolVersion") then [F("warn", "No \"protocolVersion\" \U{2014} A2A v1.0 cards declare it (e.g. \"1.0\").")] else [F("pass", "protocolVersion = \"" + Text(Get(c, "protocolVersion")) + "\".")]
}
function Url(c: J): seq<F> { if Truthy(Get(c, "url")) && !Https(Get(c, "url")) then [F("warn", "\"url\" should be https for a production agent endpoint.")] else [] }
function Flag(v: J): string { if Truthy(v) then "true" else "false" }
function Exts(c: J): seq<J> { var e := Get(Get(c, "capabilities"), "extensions"); if e.JA? then e.xs else [] }
predicate HasUri(e: J) { Truthy(e) && Get(e, "uri").JS? }
function NoUri(es: seq<J>): seq<F>
  decreases |es|
{
  if |es| == 0 then [] else NoUri(es[..|es| - 1]) + (if HasUri(es[|es| - 1]) then [] else [F("warn", "capabilities.extensions[" + NatStr(|es| - 1) + "] has no \"uri\".")])
}
predicate IsAp2(u: string) { Mentions(u, "ap2") || Mentions(u, "payments") }
predicate Ap2At(es: seq<J>, i: int) { 0 <= i < |es| && HasUri(es[i]) && IsAp2(Get(es[i], "uri").s) }
predicate AnyX402(es: seq<J>) { exists i :: 0 <= i < |es| && HasUri(es[i]) && Mentions(Get(es[i], "uri").s, "x402") }
function FirstAp2(es: seq<J>): string
  decreases |es|
{
  if |es| == 0 then "" else if HasUri(es[0]) && IsAp2(Get(es[0], "uri").s) then Get(es[0], "uri").s else FirstAp2(es[1..])
}
predicate AnyAp2(es: seq<J>) { exists i :: 0 <= i < |es| && Ap2At(es, i) }
function Extensions(es: seq<J>): seq<F>
{
  if |es| == 0 then [F("info", "No capabilities.extensions \U{2014} declare AP2/x402 here if this agent transacts.")] else
  NoUri(es)
  + (if AnyAp2(es) then [F("pass", "AP2 payments extension declared (" + FirstAp2(es) + ").")] else [])
  + (if AnyX402(es) then [F("pass", "x402 extension declared.")] else [])
  + (if !AnyAp2(es) && !AnyX402(es) then [F("info", NatStr(|es|) + " extension(s) declared \U{2014} none recognised as AP2/x402.")] else [])
}
function Caps(c: J): seq<F>
{
  if !Has(c, "capabilities") then [F("warn", "No \"capabilities\" object \U{2014} declare streaming / pushNotifications support.")]
  else var k := Get(c, "capabilities");
  if !(k.JO? || k.JN?) then [F("error", "\"capabilities\" must be an object.")]
  else [F("pass", "capabilities present (streaming=" + Flag(Get(k, "streaming")) + ", pushNotifications=" + Flag(Get(k, "pushNotifications")) + ").")] + Extensions(Exts(c))
}
function Modes(c: J, k: string): seq<F> { if Get(c, k).JA? then [] else [F("warn", "\"" + k + "\" should be an array of media types.")] }
function Field(s: J, i: nat, k: string): seq<F> { if Truthy(s) && Truthy(Get(s, k)) then [] else [F("warn", "skills[" + NatStr(i) + "] missing \"" + k + "\".")] }
function Skill(s: J, i: nat): seq<F> { Field(s, i, "id") + Field(s, i, "name") + Field(s, i, "description") + (if Truthy(s) && !Get(s, "tags").JA? then [F("info", "skills[" + NatStr(i) + "] has no tags array (used for discovery).")] else []) }
function Each(ss: seq<J>): seq<F>
  decreases |ss|
{
  if |ss| == 0 then [] else Each(ss[..|ss| - 1]) + Skill(ss[|ss| - 1], |ss| - 1)
}
function Skills(c: J): seq<F>
{
  var s := Get(c, "skills");
  if !(s.JA? && |s.xs| > 0) then [F("error", "\"skills\" must be a non-empty array \U{2014} it is the agent's advertised capability surface.")]
  else [F("pass", NatStr(|s.xs|) + " skill(s) advertised.")] + Each(s.xs)
}
function Provider(c: J): seq<F> { if Truthy(Get(c, "provider")) && !Truthy(Get(Get(c, "provider"), "organization")) then [F("warn", "\"provider\" present but missing organization.")] else [] }
function Signatures(c: J): seq<J> { var s := Get(c, "signatures"); if s.JA? then s.xs else [] }
predicate Jws(s: J) { Truthy(s) && Truthy(Get(s, "protected")) && Truthy(Get(s, "signature")) }
function Signed(c: J): seq<F>
{
  var s := Signatures(c);
  if |s| == 0 then [F("info", "Unsigned card. A2A v1.0 supports Signed Agent Cards (a \"signatures\" JWS array).")]
  else if forall i :: 0 <= i < |s| ==> Jws(s[i]) then [F("pass", "Signed Agent Card \U{2014} " + NatStr(|s|) + " JWS signature(s) present (crypto verification out of scope).")]
  else [F("error", "signatures present but a JWS entry is missing \"protected\" or \"signature\".")]
}
function Lint(c: J): seq<F>
{
  if !c.JO? then [F("error", "Agent card must be a JSON object.")]
  else Core(c) + Protocol(c) + Url(c) + Caps(c) + Modes(c, "defaultInputModes") + Modes(c, "defaultOutputModes") + Skills(c) + Provider(c) + Signed(c) + [F("info", "Serve this document at /.well-known/agent-card.json for discovery.")]
}
predicate BadUri(e: J) { Truthy(e) && BadString(Get(e, "uri")) }
// the search for an AP2 extension stops at the first match, so later entries are never turned into text
predicate BadBeforeMatch(es: seq<J>) { exists i :: 0 <= i < |es| && BadUri(es[i]) && forall j :: 0 <= j < i ==> !Ap2Text(es[j]) }
predicate Throws(pp: J)
{
  Nullish(pp) || (Card(pp).JO? && ((Has(Card(pp), "protocolVersion") && BadString(Get(Card(pp), "protocolVersion"))) || (Has(Card(pp), "capabilities") && Get(Card(pp), "capabilities").JN?) || BadBeforeMatch(Exts(Card(pp)))))
}
predicate Ap2Text(e: J) { Truthy(e) && IsAp2(Text(OrEmpty(Get(e, "uri")))) }
function OrEmpty(v: J): J { if Nullish(v) then JS("") else v }
predicate HasAp2(c: J) { exists i :: 0 <= i < |Exts(c)| && Ap2Text(Exts(c)[i]) }
function Count(fs: seq<F>, l: string): int
  decreases |fs|
  ensures 0 <= Count(fs, l)
{
  if |fs| == 0 then 0 else (if fs[0].level == l then 1 else 0) + Count(fs[1..], l)
}
lemma ThreeAtMost(fs: seq<F>)
  ensures Count(fs, "error") + Count(fs, "warn") + Count(fs, "pass") <= |fs|
  decreases |fs|
{
  if |fs| > 0 { ThreeAtMost(fs[1..]); }
}
function Score(e: int, w: int): int { if 100 - e * 15 - w * 4 < 0 then 0 else if 100 - e * 15 - w * 4 > 100 then 100 else 100 - e * 15 - w * 4 }
function Verdict(e: int, w: int): string { if e > 0 then "invalid" else if w > 0 then "advisory" else "valid" }
predicate RefusalRule(pp: J, o: Out) { o.refused <==> Throws(pp) }
predicate FindingRule(pp: J, o: Out) { o.findings == Lint(Card(pp)) }
predicate ErrorRule(o: Out) { o.errors == Count(o.findings, "error") }
predicate WarnRule(o: Out) { o.warnings == Count(o.findings, "warn") }
predicate PassRule(o: Out) { o.passes == Count(o.findings, "pass") }
predicate ScoreRule(o: Out) { o.score == Score(o.errors, o.warnings) }
predicate Ap2Rule(pp: J, o: Out) { o.has_ap2_extension <==> HasAp2(Card(pp)) }
predicate SignedRule(pp: J, o: Out) { o.has_signed_card <==> |Signatures(Card(pp))| > 0 }
predicate InvalidIffErrors(o: Out) { o.verdict == "invalid" <==> o.errors > 0 }
predicate ValidIffClean(o: Out) { o.verdict == "valid" <==> (o.errors == 0 && o.warnings == 0) }
predicate ScoreRange(o: Out) { 0 <= o.score <= 100 }
predicate CountsWithin(o: Out) { o.errors + o.warnings + o.passes <= |o.findings| }

lemma WitnessScore()
  ensures Score(1, 0) == 85 && Score(7, 0) == 0 && Score(0, 1) == 96
{ }
lemma WitnessVerdict()
  ensures Verdict(1, 0) == "invalid" && Verdict(0, 1) == "advisory" && Verdict(0, 0) == "valid"
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures o.refused <==> Throws(pp)
  ensures o.findings == Lint(Card(pp))
  ensures o.errors == Count(o.findings, "error")
  ensures o.warnings == Count(o.findings, "warn")
  ensures o.passes == Count(o.findings, "pass")
  ensures o.score == Score(o.errors, o.warnings)
  ensures o.has_ap2_extension <==> HasAp2(Card(pp))
  ensures o.has_signed_card <==> |Signatures(Card(pp))| > 0
  ensures o.verdict == "invalid" <==> o.errors > 0
  ensures o.verdict == "valid" <==> (o.errors == 0 && o.warnings == 0)
  ensures 0 <= o.score <= 100
  ensures o.errors + o.warnings + o.passes <= |o.findings|
{
  var fs := Lint(Card(pp));
  ThreeAtMost(fs);
  var e := Count(fs, "error");
  var w := Count(fs, "warn");
  var p := Count(fs, "pass");
  o := Out(Throws(pp), Verdict(e, w), Score(e, w), e, w, p, HasAp2(Card(pp)), |Signatures(Card(pp))| > 0, fs);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert RefusalRule(pp, o);
  assert FindingRule(pp, o);
  assert ErrorRule(o);
  assert WarnRule(o);
  assert PassRule(o);
  assert ScoreRule(o);
  assert Ap2Rule(pp, o);
  assert SignedRule(pp, o);
  assert InvalidIffErrors(o);
  assert ValidIffClean(o);
  assert ScoreRange(o);
  assert CountsWithin(o);
}
