// Model of the agent traffic acceptance policy builder: missing settings take the
// stated defaults, six guardrail assessments produce findings, and the number of
// warnings gives the risk level and verdict. The settings are echoed.
//
// The raw parameter object is tagged by value kind. The single transaction limit
// also arrives as its numeric conversion, which decides the 1000 USD test. Rails
// or block rules that the tool cannot search, a rails string naming a commerce
// protocol (the tool throws), and printed values with their own conversion members
// are outside the modelled domain.

datatype J = JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<Entry>)
datatype Entry = Entry(key: seq<char>, val: J)

function Find(es: seq<Entry>, k: seq<char>): J
  decreases |es|
{
  if |es| == 0 then JNull else if es[0].key == k then es[0].val else Find(es[1..], k)
}

function Get(v: J, k: seq<char>): J
{
  if v.JObj? then Find(v.entries, k) else JNull
}

predicate Has(v: J, k: seq<char>)
{
  v.JObj? && exists i :: 0 <= i < |v.entries| && v.entries[i].key == k
}

predicate Truthy(v: J)
{
  match v
  case JNull => false
  case JBool(b) => b
  case JNum(t) => t != "0" && t != "NaN"
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

predicate Converts(v: J)
  decreases v
{
  match v
  case JArr(xs) => forall i :: 0 <= i < |xs| ==> Converts(xs[i])
  case JObj(_) => !Has(v, "toString") && !Has(v, "valueOf")
  case _ => true
}

function Elem(v: J): seq<char>
  decreases v
{
  match v
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => t
  case JStr(s) => s
  case JArr(xs) => Join(xs)
  case JObj(_) => "[object Object]"
}

function Join(xs: seq<J>): seq<char>
  decreases xs
{
  if |xs| == 0 then ""
  else if |xs| == 1 then Elem(xs[0])
  else Elem(xs[0]) + "," + Join(xs[1..])
}

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then (c as int + 32) as char else c
}

function Lower(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => LowerChar(s[i]))
}

datatype Num = NotANumber | PosInf | NegInf | Finite(value: real)

function roundCents(v: real, scale: real): real
  requires scale > 0.0
{
  ((v * scale + 0.5).Floor as real) / scale
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma MulLeMonoRightNonneg(a: real, b: real, c: real)
  requires a <= b
  requires c >= 0.0
  ensures a * c <= b * c
{
  assert b * c - a * c == (b - a) * c;
  assert (b - a) * c >= 0.0;
}

lemma RoundCentsMono(a: real, b: real, scale: real)
  requires a <= b
  requires scale > 0.0
  ensures roundCents(a, scale) <= roundCents(b, scale)
{
  MulLeMonoRightNonneg(a, b, scale);
  assert a * scale + 0.5 <= b * scale + 0.5;
  FloorMono(a * scale + 0.5, b * scale + 0.5);
  assert ((a * scale + 0.5).Floor as real) <= ((b * scale + 0.5).Floor as real);
}

function Def(pp: J, k: seq<char>, d: J): J
{
  if Get(pp, k).JNull? then d else Get(pp, k)
}

function AgentTypes(pp: J): J { Def(pp, "agent_types", JArr([JStr("openai"), JStr("google")])) }
function Level(pp: J): J { Def(pp, "verification_level", JStr("jwt")) }
function PerMin(pp: J): J { Def(pp, "max_tx_per_min", JNum("60")) }
function PerDay(pp: J): J { Def(pp, "max_tx_per_day", JNum("5000")) }
function Single(pp: J): J { Def(pp, "max_single_val_usd", JNum("250")) }
function Daily(pp: J): J { Def(pp, "max_daily_val_usd", JNum("2500")) }
function Rails(pp: J): J { Def(pp, "rails", JArr([JStr("x402"), JStr("acp")])) }
function Refund(pp: J): J { Def(pp, "refund_posture", JStr("standard")) }
function Retry(pp: J): J { Def(pp, "retry_policy", JStr("retry_1x")) }
function Blocks(pp: J): J { Def(pp, "block_rules", JArr([JStr("block_anon_high"), JStr("block_vpn"), JStr("block_burst")])) }

predicate Sub(hay: seq<char>, needle: seq<char>)
  decreases |hay|
{
  if |hay| < |needle| then false
  else if hay[0..|needle|] == needle then true
  else if |hay| == 0 then false
  else Sub(hay[1..], needle)
}

predicate Includes(v: J, s: seq<char>)
{
  match v
  case JArr(xs) => JStr(s) in xs
  case JStr(t) => Sub(t, s)
  case _ => false
}

predicate High(pp: J, converted: Num)
{
  if Get(pp, "max_single_val_usd").JNull? then false
  else converted.PosInf? || (converted.Finite? && converted.value >= 1000.0)
}

predicate Commerce(pp: J) { Includes(Rails(pp), "acp") || Includes(Rails(pp), "ucp") }

predicate Burst(pp: J) { Includes(Blocks(pp), "block_burst") }

predicate Anon(pp: J) { Includes(Blocks(pp), "block_anon_high") }

function WarnCount(level: J, high: bool, commerce: bool, burst: bool, refund: J): int
{
  (if level == JStr("none") then 1 else 0) +
  (if high then 1 else 0) +
  (if !commerce then 1 else 0) +
  (if !burst then 1 else 0) +
  (if refund == JStr("liberal") then 1 else 0)
}

function PassCount(level: J, high: bool, commerce: bool, burst: bool, refund: J, anon: bool): int
{
  (if level != JStr("none") then 1 else 0) +
  (if !high then 1 else 0) +
  (if commerce then 1 else 0) +
  (if burst then 1 else 0) +
  (if refund != JStr("liberal") && refund != JStr("strict") then 1 else 0) +
  (if anon then 1 else 0)
}

function RiskOf(w: int): seq<char>
{
  if w == 0 then "low" else if w == 1 then "moderate" else "high"
}

function VerdictOf(risk: seq<char>): seq<char>
{
  if risk == "low" then "POLICY_SOUND" else if risk == "moderate" then "POLICY_ADVISORY" else "POLICY_AT_RISK"
}

lemma WarnCountBounds(level: J, high: bool, commerce: bool, burst: bool, refund: J)
  ensures 0 <= WarnCount(level, high, commerce, burst, refund) <= 5
{
}

lemma PassCountBounds(level: J, high: bool, commerce: bool, burst: bool, refund: J, anon: bool)
  ensures 0 <= PassCount(level, high, commerce, burst, refund, anon) <= 6
{
}

lemma RiskOfLow(w: int)
  ensures (RiskOf(w) == "low") <==> (w == 0)
{
  if w == 0 { } else if w == 1 { } else { }
}

lemma RiskOfModerate(w: int)
  ensures (RiskOf(w) == "moderate") <==> (w == 1)
{
  if w == 0 { } else if w == 1 { } else { }
}

lemma RiskOfHigh(w: int)
  requires w >= 0
  ensures (RiskOf(w) == "high") <==> (w >= 2)
{
  if w == 0 { } else if w == 1 { } else { }
}

lemma VerdictOfSound(risk: seq<char>)
  ensures (VerdictOf(risk) == "POLICY_SOUND") <==> (risk == "low")
{
  if risk == "low" { } else if risk == "moderate" { } else { }
}

lemma VerdictOfAdvisory(risk: seq<char>)
  ensures (VerdictOf(risk) == "POLICY_ADVISORY") <==> (risk == "moderate")
{
  if risk == "low" { } else if risk == "moderate" { } else { }
}

lemma VerdictOfAtRisk(risk: seq<char>)
  ensures (VerdictOf(risk) == "POLICY_AT_RISK") <==> (risk != "low" && risk != "moderate")
{
  if risk == "low" { } else if risk == "moderate" { } else { }
}

function Labels(rs: seq<J>): seq<seq<char>>
  decreases |rs|
{
  if |rs| == 0 then []
  else (if rs[0] == JStr("acp") then ["ACP / AP2 mandate"] else if rs[0] == JStr("ucp") then ["UCP universal checkout"] else []) + Labels(rs[1..])
}

function JoinLabels(ls: seq<seq<char>>): seq<char>
  decreases |ls|
{
  if |ls| == 0 then "" else if |ls| == 1 then ls[0] else ls[0] + ", " + JoinLabels(ls[1..])
}

datatype Finding = Finding(cls: seq<char>, message: seq<char>)

function LevelFinding(level: J): Finding
{
  if level == JStr("none") then Finding("warn", "No verification required. Suitable only for free tiers. Add JWT for any paid access.")
  else if level == JStr("tap_sig") then Finding("pass", "Full TAP / RFC 9421 HTTP signature: strongest available identity attestation.")
  else if level == JStr("ap2_vdc") then Finding("pass", "AP2 Verifiable Digital Credential: agent identity cryptographically attested.")
  else Finding("pass", "Basic JWT: adequate for consumer-tier agents. Upgrade to AP2 VDC for financial-grade workflows.")
}

function SingleFinding(single: J, high: bool): Finding
{
  if high then Finding("warn", "Single transaction limit $" + Elem(single) + " is high for AI-agent traffic.")
  else Finding("pass", "Single transaction cap $" + Elem(single) + " limits blast radius.")
}

function RailFinding(rails: J, commerce: bool): Finding
{
  if !commerce then Finding("warn", "Neither ACP nor UCP accepted. Enable at least one for standardized agent-commerce interoperability.")
  else Finding("pass", "Standard agent commerce protocol(s) enabled: " + JoinLabels(Labels(if rails.JArr? then rails.items else [])) + ".")
}

function BurstFinding(burst: bool): Finding
{
  if !burst then Finding("warn", "Burst blocking not enabled. Agent runaway loops can exhaust daily quotas.")
  else Finding("pass", "Burst detection active: velocity anomaly threshold will block runaway agent loops.")
}

function RefundFindings(refund: J): seq<Finding>
{
  if refund == JStr("liberal") then [Finding("warn", "Liberal refund posture increases chargeback risk. Ensure velocity caps are tight.")]
  else if refund != JStr("strict") then [Finding("pass", "Standard refund / dispute window is a reasonable default for agent-commerce transactions.")]
  else []
}

function AnonFindings(anon: bool): seq<Finding>
{
  if anon then [Finding("pass", "Anonymous-agent high-value block active: identity required above $50 per transaction.")] else []
}

function Findings(pp: J, converted: Num): seq<Finding>
{
  [LevelFinding(Level(pp)), SingleFinding(Single(pp), High(pp, converted)), RailFinding(Rails(pp), Commerce(pp)), BurstFinding(Burst(pp))] +
  RefundFindings(Refund(pp)) + AnonFindings(Anon(pp))
}

predicate InDomain(pp: J)
{
  !pp.JNull? && Converts(Single(pp)) &&
  (Rails(pp).JArr? || (Rails(pp).JStr? && !Commerce(pp))) &&
  (Blocks(pp).JArr? || Blocks(pp).JStr?)
}

datatype Out = Out(
  verdict: seq<char>,
  overall_risk: seq<char>,
  accepted_agent_types: J,
  verification_level: J,
  max_single_transaction_usd: J,
  max_daily_spend_usd: J,
  max_tx_per_min: J,
  max_tx_per_day: J,
  accepted_payment_rails: J,
  refund_posture: J,
  retry_policy: J,
  block_rules: J,
  findings: seq<Finding>,
  guardrail_warnings: int,
  guardrail_passes: int
)

method TwinCompute(pp: J, converted: Num) returns (o: Out)
  // SPEC S1
  ensures o.guardrail_warnings == WarnCount(Level(pp), High(pp, converted), Commerce(pp), Burst(pp), Refund(pp))
  // SPEC S2
  ensures o.guardrail_passes == PassCount(Level(pp), High(pp, converted), Commerce(pp), Burst(pp), Refund(pp), Anon(pp))
  // SPEC S3
  ensures 0 <= o.guardrail_warnings && o.guardrail_warnings <= 5
  // SPEC S4
  ensures |o.findings| == o.guardrail_warnings + o.guardrail_passes
  // SPEC S5
  ensures o.overall_risk == "low" <==> o.guardrail_warnings == 0
  // SPEC S6
  ensures o.overall_risk == "moderate" <==> o.guardrail_warnings == 1
  // SPEC S7
  ensures o.overall_risk == "high" <==> o.guardrail_warnings >= 2
  // SPEC S8
  ensures o.verdict == "POLICY_SOUND" <==> o.overall_risk == "low"
  // SPEC S9
  ensures o.verdict == "POLICY_ADVISORY" <==> o.overall_risk == "moderate"
  // SPEC S10
  ensures o.verdict == "POLICY_AT_RISK" <==> o.overall_risk == "high"
  // SPEC S11
  ensures o.max_single_transaction_usd == Single(pp) && o.max_daily_spend_usd == Daily(pp)
  // SPEC S12
  ensures o.max_tx_per_min == PerMin(pp) && o.max_tx_per_day == PerDay(pp)
  // SPEC S13
  ensures o.verification_level == Level(pp) && o.refund_posture == Refund(pp) && o.retry_policy == Retry(pp)
  // SPEC S14
  ensures o.accepted_agent_types == AgentTypes(pp) && o.accepted_payment_rails == Rails(pp) && o.block_rules == Blocks(pp)
  // CANDIDATE S15
  ensures Level(pp) == JStr("none") ==> o.guardrail_warnings >= 1
  ensures o.findings == Findings(pp, converted)
{
  var high := High(pp, converted);
  var w := WarnCount(Level(pp), high, Commerce(pp), Burst(pp), Refund(pp));
  var p := PassCount(Level(pp), high, Commerce(pp), Burst(pp), Refund(pp), Anon(pp));
  WarnCountBounds(Level(pp), high, Commerce(pp), Burst(pp), Refund(pp));
  PassCountBounds(Level(pp), high, Commerce(pp), Burst(pp), Refund(pp), Anon(pp));
  var risk := RiskOf(w);
  var verdict := VerdictOf(risk);
  RiskOfLow(w);
  RiskOfModerate(w);
  RiskOfHigh(w);
  VerdictOfSound(risk);
  VerdictOfAdvisory(risk);
  VerdictOfAtRisk(risk);
  o := Out(verdict, risk, AgentTypes(pp), Level(pp), Single(pp), Daily(pp),
           PerMin(pp), PerDay(pp), Rails(pp), Refund(pp), Retry(pp), Blocks(pp),
           Findings(pp, converted), w, p);
}

method TwinComputeFull(pp: J, converted: Num) returns (o: Out)
{
  o := TwinCompute(pp, converted);
}

method AssertSpec(pp: J, converted: Num)
{
  var o := TwinCompute(pp, converted);
  assert o.guardrail_warnings == WarnCount(Level(pp), High(pp, converted), Commerce(pp), Burst(pp), Refund(pp));
  assert o.guardrail_passes == PassCount(Level(pp), High(pp, converted), Commerce(pp), Burst(pp), Refund(pp), Anon(pp));
  assert 0 <= o.guardrail_warnings && o.guardrail_warnings <= 5;
  assert |o.findings| == o.guardrail_warnings + o.guardrail_passes;
  assert o.overall_risk == "low" <==> o.guardrail_warnings == 0;
  assert o.overall_risk == "moderate" <==> o.guardrail_warnings == 1;
  assert o.overall_risk == "high" <==> o.guardrail_warnings >= 2;
  assert o.verdict == "POLICY_SOUND" <==> o.overall_risk == "low";
  assert o.verdict == "POLICY_ADVISORY" <==> o.overall_risk == "moderate";
  assert o.verdict == "POLICY_AT_RISK" <==> o.overall_risk == "high";
  assert o.max_single_transaction_usd == Single(pp) && o.max_daily_spend_usd == Daily(pp);
  assert o.max_tx_per_min == PerMin(pp) && o.max_tx_per_day == PerDay(pp);
  assert o.verification_level == Level(pp) && o.refund_posture == Refund(pp) && o.retry_policy == Retry(pp);
  assert o.accepted_agent_types == AgentTypes(pp) && o.accepted_payment_rails == Rails(pp) && o.block_rules == Blocks(pp);
  assert Level(pp) == JStr("none") ==> o.guardrail_warnings >= 1;
  assert o.findings == Findings(pp, converted);
}
