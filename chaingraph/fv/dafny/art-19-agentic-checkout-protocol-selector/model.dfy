// Agentic checkout protocol selector.
// Scores four payment protocols against a merchant profile, ranks them by
// score (stable on ties), derives recommendation labels and protocol lists,
// and echoes the normalized profile. All scoring arithmetic is exact integer.
// Defaults, truthiness and strict string comparisons follow JavaScript rules.

datatype JVal =
  JNull
  | JBool(b: bool)
  | JNum(s: seq<char>)
  | JStr(s: seq<char>)
  | JArr(xs: seq<JVal>)
  | JObj(ps: seq<JPair>)
  | JExotic

datatype JPair = JPair(k: seq<char>, v: JVal)

datatype Profile = Profile(
  platform: JVal,
  buyer_type: JVal,
  aov: JVal,
  agent_appetite: JVal,
  geo: JVal,
  tech_cap: JVal,
  stack_card: JVal,
  stack_crypto: JVal
)

datatype Row = Row(
  protocol: seq<char>,
  name: seq<char>,
  score: int,
  lbl: seq<char>,
  bestFor: seq<char>,
  notFor: seq<char>
)

datatype Out = Out(
  primary_recommendation: seq<char>,
  primary_name: seq<char>,
  primary_score: int,
  protocol_scores: seq<Row>,
  viable_protocols: seq<seq<char>>,
  recommended_protocols: seq<seq<char>>,
  profile: Profile,
  outOfDomain: bool
)

datatype Pick = Pick(k: seq<char>, score: int)
datatype Bunch = Bunch(hi: Pick, lo: Pick)
datatype Four = Four(a: Pick, b: Pick, c: Pick, d: Pick)

const UCP_NAME: seq<char> := "UCP (Universal Checkout Protocol)"
const ACP_NAME: seq<char> := "ACP (Agent Commerce Protocol / AP2)"
const X402_NAME: seq<char> := "x402 (HTTP 402 Micropayment Protocol)"
const TAP_NAME: seq<char> := "Visa TAP / VIC (Trusted Agent Protocol)"

const UCP_BEST: seq<char> := "Platform merchants, broad agent interop, standardized checkout across agent surfaces"
const UCP_NOT: seq<char> := "Micropayments < $1, custom API-only merchants needing sub-cent settlement"
const ACP_BEST: seq<char> := "AI-native merchants, ChatGPT / Gemini checkout integration, structured mandate flows"
const ACP_NOT: seq<char> := "Merchants with no AI agent traffic or no API integration capability"
const X402_BEST: seq<char> := "API/content micropayments, per-call AI agent billing, developer tools, sub-$10 transactions"
const X402_NOT: seq<char> := "Consumer checkout flows, merchants needing fiat settlement, high-AOV merchandise"
const TAP_BEST: seq<char> := "Card-first merchants, backward compat with existing Visa acquiring, high-value B2C/B2B"
const TAP_NOT: seq<char> := "Crypto-native merchants, micropayments, merchants without Visa acquiring"

function FieldL(ps: seq<JPair>, k: seq<char>): JVal
  decreases |ps|
{
  if |ps| == 0 then JNull
  else if ps[|ps| - 1].k == k then ps[|ps| - 1].v
  else FieldL(ps[..|ps| - 1], k)
}

function Field(pp: JVal, k: seq<char>): JVal {
  match pp
  case JObj(ps) => FieldL(ps, k)
  case _ => JNull
}

function {:opaque} OrDefault(pp: JVal, k: seq<char>, d: JVal): JVal
  ensures OrDefault(pp, k, d) == (if Field(pp, k) == JNull then d else Field(pp, k))
{
  var v := Field(pp, k);
  if v == JNull then d else v
}

function Truthy(v: JVal): bool {
  match v
  case JNull => false
  case JBool(b) => b
  case JNum(s) => s != "" && s != "0" && s != "-0" && s != "NaN"
  case JStr(s) => s != ""
  case JArr(_) => true
  case JObj(_) => true
  case JExotic => false
}

function IsStr(v: JVal, s: seq<char>): bool {
  match v
  case JStr(t) => t == s
  case _ => false
}

function HasExotic(j: JVal): bool
  decreases j
{
  match j
  case JExotic => true
  case JArr(xs) => exists i :: 0 <= i < |xs| && HasExotic(xs[i])
  case JObj(ps) => exists i :: 0 <= i < |ps| && HasExotic(ps[i].v)
  case _ => false
}

function NameFor(k: seq<char>): seq<char> {
  if k == "UCP" then UCP_NAME
  else if k == "ACP" then ACP_NAME
  else if k == "x402" then X402_NAME
  else if k == "TAP" then TAP_NAME
  else ""
}

function BestFor(k: seq<char>): seq<char> {
  if k == "UCP" then UCP_BEST
  else if k == "ACP" then ACP_BEST
  else if k == "x402" then X402_BEST
  else if k == "TAP" then TAP_BEST
  else ""
}

function NotFor(k: seq<char>): seq<char> {
  if k == "UCP" then UCP_NOT
  else if k == "ACP" then ACP_NOT
  else if k == "x402" then X402_NOT
  else if k == "TAP" then TAP_NOT
  else ""
}

function {:opaque} ScoreUCP(p: Profile): int
  ensures ScoreUCP(p) >= 20 && ScoreUCP(p) < 101
{
  var a := if !IsStr(p.platform, "saas") then 20 else 0;
  var b := a + (if IsStr(p.buyer_type, "consumer") || IsStr(p.buyer_type, "mixed") || IsStr(p.buyer_type, "agent") then 15 else 0);
  var c := b + 20;
  var d := c + (if IsStr(p.agent_appetite, "moderate") || IsStr(p.agent_appetite, "high") then 25 else 0);
  var e := d + (if IsStr(p.platform, "shopify") then 15 else 0);
  var f := e + (if IsStr(p.geo, "global") then 5 else 0);
  var g := f + (if !IsStr(p.tech_cap, "nocode") then 10 else 0);
  if g > 100 then 100 else g
}

function {:opaque} ScoreACP(p: Profile): int
  ensures ScoreACP(p) >= 0 && ScoreACP(p) < 101
{
  var a := if IsStr(p.buyer_type, "agent") || IsStr(p.buyer_type, "mixed") then 30 else 0;
  var b := a + (if IsStr(p.agent_appetite, "high") then 30 else if IsStr(p.agent_appetite, "moderate") then 18 else 0);
  var c := b + (if IsStr(p.tech_cap, "api") then 20 else 0);
  var d := c + (if IsStr(p.aov, "mid") || IsStr(p.aov, "high") || IsStr(p.aov, "enterprise") then 10 else 0);
  var e := d + (if !IsStr(p.platform, "nocode") then 10 else 0);
  if e > 100 then 100 else e
}

function {:opaque} ScoreX402(p: Profile): int
  ensures ScoreX402(p) >= 0 && ScoreX402(p) < 101
{
  var a := if IsStr(p.aov, "micro") || IsStr(p.aov, "low") then 35 else 0;
  var b := a + (if IsStr(p.buyer_type, "agent") then 25 else 0);
  var c := b + (if IsStr(p.tech_cap, "api") then 20 else 0);
  var d := c + (if Truthy(p.stack_crypto) then 15 else 0);
  var e := d + (if IsStr(p.platform, "saas") then 10 else 0);
  var f := e + (if !IsStr(p.agent_appetite, "none") then 10 else 0);
  if f > 100 then 100 else f
}

function {:opaque} ScoreTAP(p: Profile): int
  ensures ScoreTAP(p) >= 0 && ScoreTAP(p) < 101
{
  var a := if Truthy(p.stack_card) then 30 else 0;
  var b := a + (if IsStr(p.aov, "mid") || IsStr(p.aov, "high") || IsStr(p.aov, "enterprise") then 25 else 0);
  var c := b + (if IsStr(p.buyer_type, "consumer") || IsStr(p.buyer_type, "mixed") then 15 else 0);
  var d := c + (if !IsStr(p.platform, "saas") then 10 else 0);
  var e := d + (if IsStr(p.agent_appetite, "moderate") || IsStr(p.agent_appetite, "high") then 15 else 0);
  var f := e + (if IsStr(p.geo, "us") || IsStr(p.geo, "global") then 5 else 0);
  if f > 100 then 100 else f
}

function {:opaque} ScoreLabel(s: int): seq<char>
  ensures ScoreLabel(s) == (if s >= 70 then "recommended" else if s >= 45 then "viable" else if s >= 25 then "marginal" else "not_recommended")
{
  if s >= 70 then "recommended" else if s >= 45 then "viable" else if s >= 25 then "marginal" else "not_recommended"
}

// Tie-break order for equal scores: UCP, ACP, x402, TAP.
function Rank(k: seq<char>): int {
  if k == "UCP" then 0
  else if k == "ACP" then 1
  else if k == "x402" then 2
  else if k == "TAP" then 3
  else 4
}

predicate Before(a: Pick, b: Pick) {
  a.score > b.score || (a.score == b.score && Rank(a.k) < Rank(b.k))
}

function Cmp(a: Pick, b: Pick): Bunch {
  if Before(a, b) then Bunch(a, b) else Bunch(b, a)
}

function {:opaque} Sort4(r0: Pick, r1: Pick, r2: Pick, r3: Pick): Four
  requires r0.k == "UCP" && r1.k == "ACP" && r2.k == "x402" && r3.k == "TAP"
  requires r0.score >= 0 && r0.score < 101 && r1.score >= 0 && r1.score < 101 && r2.score >= 0 && r2.score < 101 && r3.score >= 0 && r3.score < 101
  ensures (Sort4(r0, r1, r2, r3).a.score > Sort4(r0, r1, r2, r3).b.score || (Sort4(r0, r1, r2, r3).a.score == Sort4(r0, r1, r2, r3).b.score && Rank(Sort4(r0, r1, r2, r3).a.k) < Rank(Sort4(r0, r1, r2, r3).b.k))) && (Sort4(r0, r1, r2, r3).b.score > Sort4(r0, r1, r2, r3).c.score || (Sort4(r0, r1, r2, r3).b.score == Sort4(r0, r1, r2, r3).c.score && Rank(Sort4(r0, r1, r2, r3).b.k) < Rank(Sort4(r0, r1, r2, r3).c.k))) && (Sort4(r0, r1, r2, r3).c.score > Sort4(r0, r1, r2, r3).d.score || (Sort4(r0, r1, r2, r3).c.score == Sort4(r0, r1, r2, r3).d.score && Rank(Sort4(r0, r1, r2, r3).c.k) < Rank(Sort4(r0, r1, r2, r3).d.k)))
  ensures (Sort4(r0, r1, r2, r3).a == r0 || Sort4(r0, r1, r2, r3).a == r1 || Sort4(r0, r1, r2, r3).a == r2 || Sort4(r0, r1, r2, r3).a == r3) && (Sort4(r0, r1, r2, r3).b == r0 || Sort4(r0, r1, r2, r3).b == r1 || Sort4(r0, r1, r2, r3).b == r2 || Sort4(r0, r1, r2, r3).b == r3) && (Sort4(r0, r1, r2, r3).c == r0 || Sort4(r0, r1, r2, r3).c == r1 || Sort4(r0, r1, r2, r3).c == r2 || Sort4(r0, r1, r2, r3).c == r3) && (Sort4(r0, r1, r2, r3).d == r0 || Sort4(r0, r1, r2, r3).d == r1 || Sort4(r0, r1, r2, r3).d == r2 || Sort4(r0, r1, r2, r3).d == r3)
  ensures Sort4(r0, r1, r2, r3).a.k != Sort4(r0, r1, r2, r3).b.k && Sort4(r0, r1, r2, r3).a.k != Sort4(r0, r1, r2, r3).c.k && Sort4(r0, r1, r2, r3).a.k != Sort4(r0, r1, r2, r3).d.k && Sort4(r0, r1, r2, r3).b.k != Sort4(r0, r1, r2, r3).c.k && Sort4(r0, r1, r2, r3).b.k != Sort4(r0, r1, r2, r3).d.k && Sort4(r0, r1, r2, r3).c.k != Sort4(r0, r1, r2, r3).d.k
{
  var q01 := Cmp(r0, r1);
  var x0 := q01.hi;
  var x1 := q01.lo;
  var q12a := Cmp(x1, r2);
  var x1b := q12a.hi;
  var x2 := q12a.lo;
  var q23 := Cmp(x2, r3);
  var x2b := q23.hi;
  var x3 := q23.lo;
  var q01b := Cmp(x0, x1b);
  var y0 := q01b.hi;
  var y1 := q01b.lo;
  var q12b := Cmp(y1, x2b);
  var y1b := q12b.hi;
  var y2 := q12b.lo;
  var q01c := Cmp(y0, y1b);
  Four(q01c.hi, q01c.lo, y2, x3)
}

lemma ScoreUCPValue(p: Profile, s: int)
  requires s == ScoreUCP(p)
  ensures s == (var z := (if p.platform != JStr("saas") then 20 else 0) + (if p.buyer_type == JStr("consumer") || p.buyer_type == JStr("mixed") || p.buyer_type == JStr("agent") then 15 else 0) + 20 + (if p.agent_appetite == JStr("moderate") || p.agent_appetite == JStr("high") then 25 else 0) + (if p.platform == JStr("shopify") then 15 else 0) + (if p.geo == JStr("global") then 5 else 0) + (if p.tech_cap != JStr("nocode") then 10 else 0); if z > 100 then 100 else z)
{
  reveal ScoreUCP();
}

lemma ScoreACPValue(p: Profile, s: int)
  requires s == ScoreACP(p)
  ensures s == (var z := (if p.buyer_type == JStr("agent") || p.buyer_type == JStr("mixed") then 30 else 0) + (if p.agent_appetite == JStr("high") then 30 else if p.agent_appetite == JStr("moderate") then 18 else 0) + (if p.tech_cap == JStr("api") then 20 else 0) + (if p.aov == JStr("mid") || p.aov == JStr("high") || p.aov == JStr("enterprise") then 10 else 0) + (if p.platform != JStr("nocode") then 10 else 0); if z > 100 then 100 else z)
{
  reveal ScoreACP();
}

lemma ScoreX402Value(p: Profile, s: int)
  requires s == ScoreX402(p)
  ensures s == (var z := (if p.aov == JStr("micro") || p.aov == JStr("low") then 35 else 0) + (if p.buyer_type == JStr("agent") then 25 else 0) + (if p.tech_cap == JStr("api") then 20 else 0) + (if Truthy(p.stack_crypto) then 15 else 0) + (if p.platform == JStr("saas") then 10 else 0) + (if p.agent_appetite != JStr("none") then 10 else 0); if z > 100 then 100 else z)
{
  reveal ScoreX402();
}

lemma ScoreTAPValue(p: Profile, s: int)
  requires s == ScoreTAP(p)
  ensures s == (var z := (if Truthy(p.stack_card) then 30 else 0) + (if p.aov == JStr("mid") || p.aov == JStr("high") || p.aov == JStr("enterprise") then 25 else 0) + (if p.buyer_type == JStr("consumer") || p.buyer_type == JStr("mixed") then 15 else 0) + (if p.platform != JStr("saas") then 10 else 0) + (if p.agent_appetite == JStr("moderate") || p.agent_appetite == JStr("high") then 15 else 0) + (if p.geo == JStr("us") || p.geo == JStr("global") then 5 else 0); if z > 100 then 100 else z)
{
  reveal ScoreTAP();
}

method TwinComputeCore(pp: JVal) returns (o: Out)
  ensures |o.protocol_scores| == 4
  ensures o.primary_recommendation == o.protocol_scores[0].protocol
  ensures o.primary_name == o.protocol_scores[0].name
  ensures o.primary_score == o.protocol_scores[0].score
  ensures o.protocol_scores[0].score >= o.protocol_scores[1].score && o.protocol_scores[1].score >= o.protocol_scores[2].score && o.protocol_scores[2].score >= o.protocol_scores[3].score
  ensures (o.protocol_scores[0].score == o.protocol_scores[1].score) ==> (Rank(o.protocol_scores[0].protocol) < Rank(o.protocol_scores[1].protocol))
  ensures (o.protocol_scores[1].score == o.protocol_scores[2].score) ==> (Rank(o.protocol_scores[1].protocol) < Rank(o.protocol_scores[2].protocol))
  ensures (o.protocol_scores[2].score == o.protocol_scores[3].score) ==> (Rank(o.protocol_scores[2].protocol) < Rank(o.protocol_scores[3].protocol))
  ensures (if o.protocol_scores[0].protocol == "UCP" then 1 else 0) + (if o.protocol_scores[1].protocol == "UCP" then 1 else 0) + (if o.protocol_scores[2].protocol == "UCP" then 1 else 0) + (if o.protocol_scores[3].protocol == "UCP" then 1 else 0) == 1
  ensures (if o.protocol_scores[0].protocol == "ACP" then 1 else 0) + (if o.protocol_scores[1].protocol == "ACP" then 1 else 0) + (if o.protocol_scores[2].protocol == "ACP" then 1 else 0) + (if o.protocol_scores[3].protocol == "ACP" then 1 else 0) == 1
  ensures (if o.protocol_scores[0].protocol == "x402" then 1 else 0) + (if o.protocol_scores[1].protocol == "x402" then 1 else 0) + (if o.protocol_scores[2].protocol == "x402" then 1 else 0) + (if o.protocol_scores[3].protocol == "x402" then 1 else 0) == 1
  ensures (if o.protocol_scores[0].protocol == "TAP" then 1 else 0) + (if o.protocol_scores[1].protocol == "TAP" then 1 else 0) + (if o.protocol_scores[2].protocol == "TAP" then 1 else 0) + (if o.protocol_scores[3].protocol == "TAP" then 1 else 0) == 1
  ensures o.protocol_scores[0].lbl == (if o.protocol_scores[0].score >= 70 then "recommended" else if o.protocol_scores[0].score >= 45 then "viable" else if o.protocol_scores[0].score >= 25 then "marginal" else "not_recommended")
  ensures o.protocol_scores[1].lbl == (if o.protocol_scores[1].score >= 70 then "recommended" else if o.protocol_scores[1].score >= 45 then "viable" else if o.protocol_scores[1].score >= 25 then "marginal" else "not_recommended")
  ensures o.protocol_scores[2].lbl == (if o.protocol_scores[2].score >= 70 then "recommended" else if o.protocol_scores[2].score >= 45 then "viable" else if o.protocol_scores[2].score >= 25 then "marginal" else "not_recommended")
  ensures o.protocol_scores[3].lbl == (if o.protocol_scores[3].score >= 70 then "recommended" else if o.protocol_scores[3].score >= 45 then "viable" else if o.protocol_scores[3].score >= 25 then "marginal" else "not_recommended")
  ensures o.protocol_scores[0].name == NameFor(o.protocol_scores[0].protocol) && o.protocol_scores[0].bestFor == BestFor(o.protocol_scores[0].protocol) && o.protocol_scores[0].notFor == NotFor(o.protocol_scores[0].protocol)
  ensures o.protocol_scores[1].name == NameFor(o.protocol_scores[1].protocol) && o.protocol_scores[1].bestFor == BestFor(o.protocol_scores[1].protocol) && o.protocol_scores[1].notFor == NotFor(o.protocol_scores[1].protocol)
  ensures o.protocol_scores[2].name == NameFor(o.protocol_scores[2].protocol) && o.protocol_scores[2].bestFor == BestFor(o.protocol_scores[2].protocol) && o.protocol_scores[2].notFor == NotFor(o.protocol_scores[2].protocol)
  ensures o.protocol_scores[3].name == NameFor(o.protocol_scores[3].protocol) && o.protocol_scores[3].bestFor == BestFor(o.protocol_scores[3].protocol) && o.protocol_scores[3].notFor == NotFor(o.protocol_scores[3].protocol)
  ensures o.viable_protocols == (if o.protocol_scores[0].score >= 45 then [o.protocol_scores[0].protocol] else []) + (if o.protocol_scores[1].score >= 45 then [o.protocol_scores[1].protocol] else []) + (if o.protocol_scores[2].score >= 45 then [o.protocol_scores[2].protocol] else []) + (if o.protocol_scores[3].score >= 45 then [o.protocol_scores[3].protocol] else [])
  ensures o.recommended_protocols == (if o.protocol_scores[0].score >= 70 then [o.protocol_scores[0].protocol] else []) + (if o.protocol_scores[1].score >= 70 then [o.protocol_scores[1].protocol] else []) + (if o.protocol_scores[2].score >= 70 then [o.protocol_scores[2].protocol] else []) + (if o.protocol_scores[3].score >= 70 then [o.protocol_scores[3].protocol] else [])
  ensures o.profile.platform == (if Field(pp, "platform") == JNull then JStr("custom") else Field(pp, "platform"))
  ensures o.profile.buyer_type == (if Field(pp, "buyer_type") == JNull then JStr("mixed") else Field(pp, "buyer_type"))
  ensures o.profile.aov == (if Field(pp, "aov") == JNull then JStr("mid") else Field(pp, "aov"))
  ensures o.profile.agent_appetite == (if Field(pp, "agent_appetite") == JNull then JStr("moderate") else Field(pp, "agent_appetite"))
  ensures o.profile.geo == (if Field(pp, "geo") == JNull then JStr("global") else Field(pp, "geo"))
  ensures o.profile.tech_cap == (if Field(pp, "tech_cap") == JNull then JStr("api") else Field(pp, "tech_cap"))
  ensures o.profile.stack_card == (if Field(pp, "stack_card") == JNull then JBool(false) else Field(pp, "stack_card"))
  ensures o.profile.stack_crypto == (if Field(pp, "stack_crypto") == JNull then JBool(false) else Field(pp, "stack_crypto"))
  ensures o.outOfDomain == ((pp == JNull) || HasExotic(pp))
  ensures (o.protocol_scores[0].protocol == "UCP" ==> o.protocol_scores[0].score == ScoreUCP(o.profile)) && (o.protocol_scores[0].protocol == "ACP" ==> o.protocol_scores[0].score == ScoreACP(o.profile)) && (o.protocol_scores[0].protocol == "x402" ==> o.protocol_scores[0].score == ScoreX402(o.profile)) && (o.protocol_scores[0].protocol == "TAP" ==> o.protocol_scores[0].score == ScoreTAP(o.profile))
  ensures (o.protocol_scores[1].protocol == "UCP" ==> o.protocol_scores[1].score == ScoreUCP(o.profile)) && (o.protocol_scores[1].protocol == "ACP" ==> o.protocol_scores[1].score == ScoreACP(o.profile)) && (o.protocol_scores[1].protocol == "x402" ==> o.protocol_scores[1].score == ScoreX402(o.profile)) && (o.protocol_scores[1].protocol == "TAP" ==> o.protocol_scores[1].score == ScoreTAP(o.profile))
  ensures (o.protocol_scores[2].protocol == "UCP" ==> o.protocol_scores[2].score == ScoreUCP(o.profile)) && (o.protocol_scores[2].protocol == "ACP" ==> o.protocol_scores[2].score == ScoreACP(o.profile)) && (o.protocol_scores[2].protocol == "x402" ==> o.protocol_scores[2].score == ScoreX402(o.profile)) && (o.protocol_scores[2].protocol == "TAP" ==> o.protocol_scores[2].score == ScoreTAP(o.profile))
  ensures (o.protocol_scores[3].protocol == "UCP" ==> o.protocol_scores[3].score == ScoreUCP(o.profile)) && (o.protocol_scores[3].protocol == "ACP" ==> o.protocol_scores[3].score == ScoreACP(o.profile)) && (o.protocol_scores[3].protocol == "x402" ==> o.protocol_scores[3].score == ScoreX402(o.profile)) && (o.protocol_scores[3].protocol == "TAP" ==> o.protocol_scores[3].score == ScoreTAP(o.profile))
{
  var prof := Profile(
    OrDefault(pp, "platform", JStr("custom")),
    OrDefault(pp, "buyer_type", JStr("mixed")),
    OrDefault(pp, "aov", JStr("mid")),
    OrDefault(pp, "agent_appetite", JStr("moderate")),
    OrDefault(pp, "geo", JStr("global")),
    OrDefault(pp, "tech_cap", JStr("api")),
    OrDefault(pp, "stack_card", JBool(false)),
    OrDefault(pp, "stack_crypto", JBool(false))
  );
  var sU := ScoreUCP(prof);
  var sA := ScoreACP(prof);
  var sX := ScoreX402(prof);
  var sT := ScoreTAP(prof);
  var pU := Pick("UCP", sU);
  var pA := Pick("ACP", sA);
  var pX := Pick("x402", sX);
  var pT := Pick("TAP", sT);
  var sorted := Sort4(pU, pA, pX, pT);
  var r0 := Row(sorted.a.k, NameFor(sorted.a.k), sorted.a.score, ScoreLabel(sorted.a.score), BestFor(sorted.a.k), NotFor(sorted.a.k));
  var r1 := Row(sorted.b.k, NameFor(sorted.b.k), sorted.b.score, ScoreLabel(sorted.b.score), BestFor(sorted.b.k), NotFor(sorted.b.k));
  var r2 := Row(sorted.c.k, NameFor(sorted.c.k), sorted.c.score, ScoreLabel(sorted.c.score), BestFor(sorted.c.k), NotFor(sorted.c.k));
  var r3 := Row(sorted.d.k, NameFor(sorted.d.k), sorted.d.score, ScoreLabel(sorted.d.score), BestFor(sorted.d.k), NotFor(sorted.d.k));
  var rows := [r0, r1, r2, r3];
  var viable := (if r0.score >= 45 then [r0.protocol] else []) + (if r1.score >= 45 then [r1.protocol] else []) + (if r2.score >= 45 then [r2.protocol] else []) + (if r3.score >= 45 then [r3.protocol] else []);
  var recommended := (if r0.score >= 70 then [r0.protocol] else []) + (if r1.score >= 70 then [r1.protocol] else []) + (if r2.score >= 70 then [r2.protocol] else []) + (if r3.score >= 70 then [r3.protocol] else []);
  var odd := (pp == JNull) || HasExotic(pp);
  o := Out(r0.protocol, r0.name, r0.score, rows, viable, recommended, prof, odd);
  assert o.protocol_scores[0] == r0 && o.protocol_scores[1] == r1 && o.protocol_scores[2] == r2 && o.protocol_scores[3] == r3;
  assert o.profile == prof;
  assert r0.score == (if r0.protocol == "UCP" then sU else if r0.protocol == "ACP" then sA else if r0.protocol == "x402" then sX else sT);
  assert r1.score == (if r1.protocol == "UCP" then sU else if r1.protocol == "ACP" then sA else if r1.protocol == "x402" then sX else sT);
  assert r2.score == (if r2.protocol == "UCP" then sU else if r2.protocol == "ACP" then sA else if r2.protocol == "x402" then sX else sT);
  assert r3.score == (if r3.protocol == "UCP" then sU else if r3.protocol == "ACP" then sA else if r3.protocol == "x402" then sX else sT);
}

method TwinCompute(pp: JVal) returns (o: Out)
  ensures |o.protocol_scores| == 4
  ensures o.primary_recommendation == o.protocol_scores[0].protocol
  ensures o.primary_name == o.protocol_scores[0].name
  ensures o.primary_score == o.protocol_scores[0].score
  ensures o.protocol_scores[0].score >= o.protocol_scores[1].score && o.protocol_scores[1].score >= o.protocol_scores[2].score && o.protocol_scores[2].score >= o.protocol_scores[3].score
  ensures (o.protocol_scores[0].score == o.protocol_scores[1].score) ==> (Rank(o.protocol_scores[0].protocol) < Rank(o.protocol_scores[1].protocol))
  ensures (o.protocol_scores[1].score == o.protocol_scores[2].score) ==> (Rank(o.protocol_scores[1].protocol) < Rank(o.protocol_scores[2].protocol))
  ensures (o.protocol_scores[2].score == o.protocol_scores[3].score) ==> (Rank(o.protocol_scores[2].protocol) < Rank(o.protocol_scores[3].protocol))
  ensures (if o.protocol_scores[0].protocol == "UCP" then 1 else 0) + (if o.protocol_scores[1].protocol == "UCP" then 1 else 0) + (if o.protocol_scores[2].protocol == "UCP" then 1 else 0) + (if o.protocol_scores[3].protocol == "UCP" then 1 else 0) == 1
  ensures (if o.protocol_scores[0].protocol == "ACP" then 1 else 0) + (if o.protocol_scores[1].protocol == "ACP" then 1 else 0) + (if o.protocol_scores[2].protocol == "ACP" then 1 else 0) + (if o.protocol_scores[3].protocol == "ACP" then 1 else 0) == 1
  ensures (if o.protocol_scores[0].protocol == "x402" then 1 else 0) + (if o.protocol_scores[1].protocol == "x402" then 1 else 0) + (if o.protocol_scores[2].protocol == "x402" then 1 else 0) + (if o.protocol_scores[3].protocol == "x402" then 1 else 0) == 1
  ensures (if o.protocol_scores[0].protocol == "TAP" then 1 else 0) + (if o.protocol_scores[1].protocol == "TAP" then 1 else 0) + (if o.protocol_scores[2].protocol == "TAP" then 1 else 0) + (if o.protocol_scores[3].protocol == "TAP" then 1 else 0) == 1
  ensures forall i :: 0 <= i < 4 && o.protocol_scores[i].protocol == "UCP" ==> o.protocol_scores[i].score == (var s := (if o.profile.platform != JStr("saas") then 20 else 0) + (if o.profile.buyer_type == JStr("consumer") || o.profile.buyer_type == JStr("mixed") || o.profile.buyer_type == JStr("agent") then 15 else 0) + 20 + (if o.profile.agent_appetite == JStr("moderate") || o.profile.agent_appetite == JStr("high") then 25 else 0) + (if o.profile.platform == JStr("shopify") then 15 else 0) + (if o.profile.geo == JStr("global") then 5 else 0) + (if o.profile.tech_cap != JStr("nocode") then 10 else 0); if s > 100 then 100 else s)
  ensures forall i :: 0 <= i < 4 && o.protocol_scores[i].protocol == "ACP" ==> o.protocol_scores[i].score == (var s := (if o.profile.buyer_type == JStr("agent") || o.profile.buyer_type == JStr("mixed") then 30 else 0) + (if o.profile.agent_appetite == JStr("high") then 30 else if o.profile.agent_appetite == JStr("moderate") then 18 else 0) + (if o.profile.tech_cap == JStr("api") then 20 else 0) + (if o.profile.aov == JStr("mid") || o.profile.aov == JStr("high") || o.profile.aov == JStr("enterprise") then 10 else 0) + (if o.profile.platform != JStr("nocode") then 10 else 0); if s > 100 then 100 else s)
  ensures forall i :: 0 <= i < 4 && o.protocol_scores[i].protocol == "x402" ==> o.protocol_scores[i].score == (var s := (if o.profile.aov == JStr("micro") || o.profile.aov == JStr("low") then 35 else 0) + (if o.profile.buyer_type == JStr("agent") then 25 else 0) + (if o.profile.tech_cap == JStr("api") then 20 else 0) + (if Truthy(o.profile.stack_crypto) then 15 else 0) + (if o.profile.platform == JStr("saas") then 10 else 0) + (if o.profile.agent_appetite != JStr("none") then 10 else 0); if s > 100 then 100 else s)
  ensures forall i :: 0 <= i < 4 && o.protocol_scores[i].protocol == "TAP" ==> o.protocol_scores[i].score == (var s := (if Truthy(o.profile.stack_card) then 30 else 0) + (if o.profile.aov == JStr("mid") || o.profile.aov == JStr("high") || o.profile.aov == JStr("enterprise") then 25 else 0) + (if o.profile.buyer_type == JStr("consumer") || o.profile.buyer_type == JStr("mixed") then 15 else 0) + (if o.profile.platform != JStr("saas") then 10 else 0) + (if o.profile.agent_appetite == JStr("moderate") || o.profile.agent_appetite == JStr("high") then 15 else 0) + (if o.profile.geo == JStr("us") || o.profile.geo == JStr("global") then 5 else 0); if s > 100 then 100 else s)
  ensures o.protocol_scores[0].lbl == (if o.protocol_scores[0].score >= 70 then "recommended" else if o.protocol_scores[0].score >= 45 then "viable" else if o.protocol_scores[0].score >= 25 then "marginal" else "not_recommended")
  ensures o.protocol_scores[1].lbl == (if o.protocol_scores[1].score >= 70 then "recommended" else if o.protocol_scores[1].score >= 45 then "viable" else if o.protocol_scores[1].score >= 25 then "marginal" else "not_recommended")
  ensures o.protocol_scores[2].lbl == (if o.protocol_scores[2].score >= 70 then "recommended" else if o.protocol_scores[2].score >= 45 then "viable" else if o.protocol_scores[2].score >= 25 then "marginal" else "not_recommended")
  ensures o.protocol_scores[3].lbl == (if o.protocol_scores[3].score >= 70 then "recommended" else if o.protocol_scores[3].score >= 45 then "viable" else if o.protocol_scores[3].score >= 25 then "marginal" else "not_recommended")
  ensures o.protocol_scores[0].name == NameFor(o.protocol_scores[0].protocol) && o.protocol_scores[0].bestFor == BestFor(o.protocol_scores[0].protocol) && o.protocol_scores[0].notFor == NotFor(o.protocol_scores[0].protocol)
  ensures o.protocol_scores[1].name == NameFor(o.protocol_scores[1].protocol) && o.protocol_scores[1].bestFor == BestFor(o.protocol_scores[1].protocol) && o.protocol_scores[1].notFor == NotFor(o.protocol_scores[1].protocol)
  ensures o.protocol_scores[2].name == NameFor(o.protocol_scores[2].protocol) && o.protocol_scores[2].bestFor == BestFor(o.protocol_scores[2].protocol) && o.protocol_scores[2].notFor == NotFor(o.protocol_scores[2].protocol)
  ensures o.protocol_scores[3].name == NameFor(o.protocol_scores[3].protocol) && o.protocol_scores[3].bestFor == BestFor(o.protocol_scores[3].protocol) && o.protocol_scores[3].notFor == NotFor(o.protocol_scores[3].protocol)
  ensures o.viable_protocols == (if o.protocol_scores[0].score >= 45 then [o.protocol_scores[0].protocol] else []) + (if o.protocol_scores[1].score >= 45 then [o.protocol_scores[1].protocol] else []) + (if o.protocol_scores[2].score >= 45 then [o.protocol_scores[2].protocol] else []) + (if o.protocol_scores[3].score >= 45 then [o.protocol_scores[3].protocol] else [])
  ensures o.recommended_protocols == (if o.protocol_scores[0].score >= 70 then [o.protocol_scores[0].protocol] else []) + (if o.protocol_scores[1].score >= 70 then [o.protocol_scores[1].protocol] else []) + (if o.protocol_scores[2].score >= 70 then [o.protocol_scores[2].protocol] else []) + (if o.protocol_scores[3].score >= 70 then [o.protocol_scores[3].protocol] else [])
  ensures o.profile.platform == (if Field(pp, "platform") == JNull then JStr("custom") else Field(pp, "platform"))
  ensures o.profile.buyer_type == (if Field(pp, "buyer_type") == JNull then JStr("mixed") else Field(pp, "buyer_type"))
  ensures o.profile.aov == (if Field(pp, "aov") == JNull then JStr("mid") else Field(pp, "aov"))
  ensures o.profile.agent_appetite == (if Field(pp, "agent_appetite") == JNull then JStr("moderate") else Field(pp, "agent_appetite"))
  ensures o.profile.geo == (if Field(pp, "geo") == JNull then JStr("global") else Field(pp, "geo"))
  ensures o.profile.tech_cap == (if Field(pp, "tech_cap") == JNull then JStr("api") else Field(pp, "tech_cap"))
  ensures o.profile.stack_card == (if Field(pp, "stack_card") == JNull then JBool(false) else Field(pp, "stack_card"))
  ensures o.profile.stack_crypto == (if Field(pp, "stack_crypto") == JNull then JBool(false) else Field(pp, "stack_crypto"))
  ensures o.outOfDomain == ((pp == JNull) || HasExotic(pp))
{
  o := TwinComputeCore(pp);
  ScoreUCPValue(o.profile, ScoreUCP(o.profile));
  ScoreACPValue(o.profile, ScoreACP(o.profile));
  ScoreX402Value(o.profile, ScoreX402(o.profile));
  ScoreTAPValue(o.profile, ScoreTAP(o.profile));
  forall i | 0 <= i < 4
    ensures o.protocol_scores[i].protocol == "UCP" ==> o.protocol_scores[i].score == (var s := (if o.profile.platform != JStr("saas") then 20 else 0) + (if o.profile.buyer_type == JStr("consumer") || o.profile.buyer_type == JStr("mixed") || o.profile.buyer_type == JStr("agent") then 15 else 0) + 20 + (if o.profile.agent_appetite == JStr("moderate") || o.profile.agent_appetite == JStr("high") then 25 else 0) + (if o.profile.platform == JStr("shopify") then 15 else 0) + (if o.profile.geo == JStr("global") then 5 else 0) + (if o.profile.tech_cap != JStr("nocode") then 10 else 0); if s > 100 then 100 else s)
  {
    if i == 0 {
      assert o.protocol_scores[i] == o.protocol_scores[0];
    } else if i == 1 {
      assert o.protocol_scores[i] == o.protocol_scores[1];
    } else if i == 2 {
      assert o.protocol_scores[i] == o.protocol_scores[2];
    } else {
      assert o.protocol_scores[i] == o.protocol_scores[3];
    }
  }
  forall i | 0 <= i < 4
    ensures o.protocol_scores[i].protocol == "ACP" ==> o.protocol_scores[i].score == (var s := (if o.profile.buyer_type == JStr("agent") || o.profile.buyer_type == JStr("mixed") then 30 else 0) + (if o.profile.agent_appetite == JStr("high") then 30 else if o.profile.agent_appetite == JStr("moderate") then 18 else 0) + (if o.profile.tech_cap == JStr("api") then 20 else 0) + (if o.profile.aov == JStr("mid") || o.profile.aov == JStr("high") || o.profile.aov == JStr("enterprise") then 10 else 0) + (if o.profile.platform != JStr("nocode") then 10 else 0); if s > 100 then 100 else s)
  {
    if i == 0 {
      assert o.protocol_scores[i] == o.protocol_scores[0];
    } else if i == 1 {
      assert o.protocol_scores[i] == o.protocol_scores[1];
    } else if i == 2 {
      assert o.protocol_scores[i] == o.protocol_scores[2];
    } else {
      assert o.protocol_scores[i] == o.protocol_scores[3];
    }
  }
  forall i | 0 <= i < 4
    ensures o.protocol_scores[i].protocol == "x402" ==> o.protocol_scores[i].score == (var s := (if o.profile.aov == JStr("micro") || o.profile.aov == JStr("low") then 35 else 0) + (if o.profile.buyer_type == JStr("agent") then 25 else 0) + (if o.profile.tech_cap == JStr("api") then 20 else 0) + (if Truthy(o.profile.stack_crypto) then 15 else 0) + (if o.profile.platform == JStr("saas") then 10 else 0) + (if o.profile.agent_appetite != JStr("none") then 10 else 0); if s > 100 then 100 else s)
  {
    if i == 0 {
      assert o.protocol_scores[i] == o.protocol_scores[0];
    } else if i == 1 {
      assert o.protocol_scores[i] == o.protocol_scores[1];
    } else if i == 2 {
      assert o.protocol_scores[i] == o.protocol_scores[2];
    } else {
      assert o.protocol_scores[i] == o.protocol_scores[3];
    }
  }
  forall i | 0 <= i < 4
    ensures o.protocol_scores[i].protocol == "TAP" ==> o.protocol_scores[i].score == (var s := (if Truthy(o.profile.stack_card) then 30 else 0) + (if o.profile.aov == JStr("mid") || o.profile.aov == JStr("high") || o.profile.aov == JStr("enterprise") then 25 else 0) + (if o.profile.buyer_type == JStr("consumer") || o.profile.buyer_type == JStr("mixed") then 15 else 0) + (if o.profile.platform != JStr("saas") then 10 else 0) + (if o.profile.agent_appetite == JStr("moderate") || o.profile.agent_appetite == JStr("high") then 15 else 0) + (if o.profile.geo == JStr("us") || o.profile.geo == JStr("global") then 5 else 0); if s > 100 then 100 else s)
  {
    if i == 0 {
      assert o.protocol_scores[i] == o.protocol_scores[0];
    } else if i == 1 {
      assert o.protocol_scores[i] == o.protocol_scores[1];
    } else if i == 2 {
      assert o.protocol_scores[i] == o.protocol_scores[2];
    } else {
      assert o.protocol_scores[i] == o.protocol_scores[3];
    }
  }
}


method TwinComputeFull(pp: JVal) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: JVal) returns (o: Out)
{
  o := TwinCompute(pp);
  assert |o.protocol_scores| == 4;
  assert o.primary_recommendation == o.protocol_scores[0].protocol;
  assert o.primary_name == o.protocol_scores[0].name;
  assert o.primary_score == o.protocol_scores[0].score;
  assert o.protocol_scores[0].score >= o.protocol_scores[1].score && o.protocol_scores[1].score >= o.protocol_scores[2].score && o.protocol_scores[2].score >= o.protocol_scores[3].score;
  assert (o.protocol_scores[0].score == o.protocol_scores[1].score) ==> (Rank(o.protocol_scores[0].protocol) < Rank(o.protocol_scores[1].protocol));
  assert (o.protocol_scores[1].score == o.protocol_scores[2].score) ==> (Rank(o.protocol_scores[1].protocol) < Rank(o.protocol_scores[2].protocol));
  assert (o.protocol_scores[2].score == o.protocol_scores[3].score) ==> (Rank(o.protocol_scores[2].protocol) < Rank(o.protocol_scores[3].protocol));
  assert (if o.protocol_scores[0].protocol == "UCP" then 1 else 0) + (if o.protocol_scores[1].protocol == "UCP" then 1 else 0) + (if o.protocol_scores[2].protocol == "UCP" then 1 else 0) + (if o.protocol_scores[3].protocol == "UCP" then 1 else 0) == 1;
  assert (if o.protocol_scores[0].protocol == "ACP" then 1 else 0) + (if o.protocol_scores[1].protocol == "ACP" then 1 else 0) + (if o.protocol_scores[2].protocol == "ACP" then 1 else 0) + (if o.protocol_scores[3].protocol == "ACP" then 1 else 0) == 1;
  assert (if o.protocol_scores[0].protocol == "x402" then 1 else 0) + (if o.protocol_scores[1].protocol == "x402" then 1 else 0) + (if o.protocol_scores[2].protocol == "x402" then 1 else 0) + (if o.protocol_scores[3].protocol == "x402" then 1 else 0) == 1;
  assert (if o.protocol_scores[0].protocol == "TAP" then 1 else 0) + (if o.protocol_scores[1].protocol == "TAP" then 1 else 0) + (if o.protocol_scores[2].protocol == "TAP" then 1 else 0) + (if o.protocol_scores[3].protocol == "TAP" then 1 else 0) == 1;
  assert forall i :: 0 <= i < 4 && o.protocol_scores[i].protocol == "UCP" ==> o.protocol_scores[i].score == (var s := (if o.profile.platform != JStr("saas") then 20 else 0) + (if o.profile.buyer_type == JStr("consumer") || o.profile.buyer_type == JStr("mixed") || o.profile.buyer_type == JStr("agent") then 15 else 0) + 20 + (if o.profile.agent_appetite == JStr("moderate") || o.profile.agent_appetite == JStr("high") then 25 else 0) + (if o.profile.platform == JStr("shopify") then 15 else 0) + (if o.profile.geo == JStr("global") then 5 else 0) + (if o.profile.tech_cap != JStr("nocode") then 10 else 0); if s > 100 then 100 else s);
  assert forall i :: 0 <= i < 4 && o.protocol_scores[i].protocol == "ACP" ==> o.protocol_scores[i].score == (var s := (if o.profile.buyer_type == JStr("agent") || o.profile.buyer_type == JStr("mixed") then 30 else 0) + (if o.profile.agent_appetite == JStr("high") then 30 else if o.profile.agent_appetite == JStr("moderate") then 18 else 0) + (if o.profile.tech_cap == JStr("api") then 20 else 0) + (if o.profile.aov == JStr("mid") || o.profile.aov == JStr("high") || o.profile.aov == JStr("enterprise") then 10 else 0) + (if o.profile.platform != JStr("nocode") then 10 else 0); if s > 100 then 100 else s);
  assert forall i :: 0 <= i < 4 && o.protocol_scores[i].protocol == "x402" ==> o.protocol_scores[i].score == (var s := (if o.profile.aov == JStr("micro") || o.profile.aov == JStr("low") then 35 else 0) + (if o.profile.buyer_type == JStr("agent") then 25 else 0) + (if o.profile.tech_cap == JStr("api") then 20 else 0) + (if Truthy(o.profile.stack_crypto) then 15 else 0) + (if o.profile.platform == JStr("saas") then 10 else 0) + (if o.profile.agent_appetite != JStr("none") then 10 else 0); if s > 100 then 100 else s);
  assert forall i :: 0 <= i < 4 && o.protocol_scores[i].protocol == "TAP" ==> o.protocol_scores[i].score == (var s := (if Truthy(o.profile.stack_card) then 30 else 0) + (if o.profile.aov == JStr("mid") || o.profile.aov == JStr("high") || o.profile.aov == JStr("enterprise") then 25 else 0) + (if o.profile.buyer_type == JStr("consumer") || o.profile.buyer_type == JStr("mixed") then 15 else 0) + (if o.profile.platform != JStr("saas") then 10 else 0) + (if o.profile.agent_appetite == JStr("moderate") || o.profile.agent_appetite == JStr("high") then 15 else 0) + (if o.profile.geo == JStr("us") || o.profile.geo == JStr("global") then 5 else 0); if s > 100 then 100 else s);
  assert o.protocol_scores[0].lbl == (if o.protocol_scores[0].score >= 70 then "recommended" else if o.protocol_scores[0].score >= 45 then "viable" else if o.protocol_scores[0].score >= 25 then "marginal" else "not_recommended");
  assert o.protocol_scores[1].lbl == (if o.protocol_scores[1].score >= 70 then "recommended" else if o.protocol_scores[1].score >= 45 then "viable" else if o.protocol_scores[1].score >= 25 then "marginal" else "not_recommended");
  assert o.protocol_scores[2].lbl == (if o.protocol_scores[2].score >= 70 then "recommended" else if o.protocol_scores[2].score >= 45 then "viable" else if o.protocol_scores[2].score >= 25 then "marginal" else "not_recommended");
  assert o.protocol_scores[3].lbl == (if o.protocol_scores[3].score >= 70 then "recommended" else if o.protocol_scores[3].score >= 45 then "viable" else if o.protocol_scores[3].score >= 25 then "marginal" else "not_recommended");
  assert o.protocol_scores[0].name == NameFor(o.protocol_scores[0].protocol) && o.protocol_scores[0].bestFor == BestFor(o.protocol_scores[0].protocol) && o.protocol_scores[0].notFor == NotFor(o.protocol_scores[0].protocol);
  assert o.protocol_scores[1].name == NameFor(o.protocol_scores[1].protocol) && o.protocol_scores[1].bestFor == BestFor(o.protocol_scores[1].protocol) && o.protocol_scores[1].notFor == NotFor(o.protocol_scores[1].protocol);
  assert o.protocol_scores[2].name == NameFor(o.protocol_scores[2].protocol) && o.protocol_scores[2].bestFor == BestFor(o.protocol_scores[2].protocol) && o.protocol_scores[2].notFor == NotFor(o.protocol_scores[2].protocol);
  assert o.protocol_scores[3].name == NameFor(o.protocol_scores[3].protocol) && o.protocol_scores[3].bestFor == BestFor(o.protocol_scores[3].protocol) && o.protocol_scores[3].notFor == NotFor(o.protocol_scores[3].protocol);
  assert o.viable_protocols == (if o.protocol_scores[0].score >= 45 then [o.protocol_scores[0].protocol] else []) + (if o.protocol_scores[1].score >= 45 then [o.protocol_scores[1].protocol] else []) + (if o.protocol_scores[2].score >= 45 then [o.protocol_scores[2].protocol] else []) + (if o.protocol_scores[3].score >= 45 then [o.protocol_scores[3].protocol] else []);
  assert o.recommended_protocols == (if o.protocol_scores[0].score >= 70 then [o.protocol_scores[0].protocol] else []) + (if o.protocol_scores[1].score >= 70 then [o.protocol_scores[1].protocol] else []) + (if o.protocol_scores[2].score >= 70 then [o.protocol_scores[2].protocol] else []) + (if o.protocol_scores[3].score >= 70 then [o.protocol_scores[3].protocol] else []);
  assert o.profile.platform == (if Field(pp, "platform") == JNull then JStr("custom") else Field(pp, "platform"));
  assert o.profile.buyer_type == (if Field(pp, "buyer_type") == JNull then JStr("mixed") else Field(pp, "buyer_type"));
  assert o.profile.aov == (if Field(pp, "aov") == JNull then JStr("mid") else Field(pp, "aov"));
  assert o.profile.agent_appetite == (if Field(pp, "agent_appetite") == JNull then JStr("moderate") else Field(pp, "agent_appetite"));
  assert o.profile.geo == (if Field(pp, "geo") == JNull then JStr("global") else Field(pp, "geo"));
  assert o.profile.tech_cap == (if Field(pp, "tech_cap") == JNull then JStr("api") else Field(pp, "tech_cap"));
  assert o.profile.stack_card == (if Field(pp, "stack_card") == JNull then JBool(false) else Field(pp, "stack_card"));
  assert o.profile.stack_crypto == (if Field(pp, "stack_crypto") == JNull then JBool(false) else Field(pp, "stack_crypto"));
  assert o.outOfDomain == ((pp == JNull) || HasExotic(pp));
}

lemma WitnessDefaultScores()
  ensures ScoreUCP(Profile(JStr("custom"), JStr("mixed"), JStr("mid"), JStr("moderate"), JStr("global"), JStr("api"), JBool(false), JBool(false))) == 95
  ensures ScoreACP(Profile(JStr("custom"), JStr("mixed"), JStr("mid"), JStr("moderate"), JStr("global"), JStr("api"), JBool(false), JBool(false))) == 88
  ensures ScoreX402(Profile(JStr("custom"), JStr("mixed"), JStr("mid"), JStr("moderate"), JStr("global"), JStr("api"), JBool(false), JBool(false))) == 30
  ensures ScoreTAP(Profile(JStr("custom"), JStr("mixed"), JStr("mid"), JStr("moderate"), JStr("global"), JStr("api"), JBool(false), JBool(false))) == 70
{
  reveal ScoreUCP();
  reveal ScoreACP();
  reveal ScoreX402();
  reveal ScoreTAP();
}

lemma WitnessTiesAndLabels()
  ensures Sort4(Pick("UCP", 50), Pick("ACP", 50), Pick("x402", 70), Pick("TAP", 50)).a.k == "x402"
  ensures Sort4(Pick("UCP", 50), Pick("ACP", 50), Pick("x402", 70), Pick("TAP", 50)).b.k == "UCP"
  ensures Sort4(Pick("UCP", 50), Pick("ACP", 50), Pick("x402", 70), Pick("TAP", 50)).c.k == "ACP"
  ensures Sort4(Pick("UCP", 50), Pick("ACP", 50), Pick("x402", 70), Pick("TAP", 50)).d.k == "TAP"
  ensures ScoreLabel(70) == "recommended"
  ensures ScoreLabel(45) == "viable"
  ensures ScoreLabel(25) == "marginal"
  ensures ScoreLabel(24) == "not_recommended"
  ensures OrDefault(JObj([JPair("platform", JNull)]), "platform", JStr("custom")) == JStr("custom")
{
  reveal Sort4();
  reveal ScoreLabel();
  reveal OrDefault();
}
