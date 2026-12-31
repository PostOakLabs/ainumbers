// Target: art-67-agentic-ai-risk-classifier
// The driver only tags, converts and shapes. Every default, type test, coercion
// and decision is made here. Real arithmetic is exact rationals.
// The strings are in module Text and hidden from the verifier.

module Text {
  export
    reveals Obl
    provides Tier1, Tier2, Tier3, VCritical, VHigh, VModerate, VLower, HrPre, HrPost, HrNone, RSystemic, RGpai, RDownstream, RHnp, RDefault, InForce, Note, Art4, Art50, Art53, Art54, Art55, ArtHigh, Art14

  datatype Obl = Obl(article: string, status: string, requirement: string)

  function Art4(): Obl { Obl("Art 4 (AI Literacy)", "IN FORCE — 2 Feb 2025", "Ensure all staff deploying or using the agent have adequate AI literacy (Art 4). Verify scope against consolidated text.") }
  function Art50(): Obl { Obl("Art 50 (Transparency — chatbots / AI interactions)", "IN FORCE target ~2 Aug 2026 (verify — Omnibus may have adjusted; check Official Journal)", "Disclose to users that they are interacting with an AI system (chatbot/agent). Art 50§1. Verify exact scope and any exceptions against consolidated text.") }
  function Art53(): Obl { Obl("Art 53 (GPAI provider obligations)", "IN FORCE — 2 Aug 2025", "Provider of GPAI model must: maintain technical documentation; make training data summary available; implement copyright policy; publish model card or register with EU AI Office. Verify against current GPAI Code of Practice and Art 53 text.") }
  function Art54(): Obl { Obl("Art 54 (GPAI compliance)", "IN FORCE — 2 Aug 2025", "Comply with harmonised standards or the GPAI Code of Practice (Art 54). Verify current Code of Practice status with EU AI Office.") }
  function Art55(): Obl { Obl("Art 55 (Systemic-risk GPAI — additional obligations)", "IN FORCE — 2 Aug 2025", "Systemic-risk GPAI (>10^25 FLOP training compute or designated by EU AI Office): adversarial testing, cybersecurity incident reporting, energy-efficiency disclosure (Art 55). Verify 10^25 FLOP threshold and current EU AI Office designation list against primary sources.") }
  function ArtHigh(): Obl { Obl("Arts 9-15 (High-risk AI system obligations — via Annex III downstream use)", "PREPARE-AHEAD — 2 Dec 2027 (verify Digital Omnibus adoption)", "When an agent is used in an Annex III financial-services use case (credit scoring, insurance pricing), the full Arts 9-15 high-risk regime applies to the deploying provider. Run aig-conformity chain for the provider and aig-fria-monitoring for the deployer.") }
  function Art14(): Obl { Obl("Art 14 (Human Oversight — special attention for HNP)", "PREPARE-AHEAD — 2 Dec 2027 for high-risk / IN FORCE under existing financial regulation for FS", "Autonomous Human-Not-Present (HNP) agents require meaningful human oversight (Art 14). For financial services, existing regulatory expectations (EBA, ECB) may already require human control over material AI-driven decisions — independent of the AI Act timeline.") }
  function Tier1(): string { "Tier 1 — Assistive (human final decision; limited GPAI obligations unless using GPAI model)" }
  function Tier2(): string { "Tier 2 — Supervised Autonomous (human review before action; GPAI obligations if using foundation model)" }
  function Tier3(): string { "Tier 3 — Human-Not-Present Autonomous (highest risk; GPAI + systemic-risk checks mandatory; Art 14 oversight design critical)" }
  function VCritical(): string { "CRITICAL — HNP autonomous agent with no human oversight. Highest risk configuration. AI Act Art 14 + existing FS regulatory expectations require meaningful oversight for material decisions. Immediate review required." }
  function VHigh(): string { "HIGH RISK — HNP autonomous agent. Ensure oversight is meaningful (documented escalation, authority to intervene) not nominal. Review against Art 14 and existing FS supervisory expectations." }
  function VModerate(): string { "MODERATE — Supervised autonomous agent. Human review before action is appropriate. Document oversight procedures." }
  function VLower(): string { "LOWER RISK — Assistive agent with human final decision. Ensure transparency obligations (Art 50) are met." }
  function HrPre(): string { "Downstream high-risk use detected (financial_use_case: " }
  function HrPost(): string { "). The agent's outputs feed an Annex III use case (credit scoring / insurance pricing / financial-standing). Arts 9-15 provider obligations and Art 27 FRIA deployer obligations apply (prepare-ahead, 2 Dec 2027 per Digital Omnibus — verify). Run aig-conformity + aig-fria-monitoring chains." }
  function HrNone(): string { "No downstream high-risk Annex III financial-services use case declared. If use case changes, re-assess." }
  function RSystemic(): string { "IMMEDIATE: Run aig-gpai-agentic chain to classify systemic-risk obligations and map Art 55 requirements. Systemic-risk obligations are IN FORCE (2 Aug 2025)." }
  function RGpai(): string { "RUN aig-gpai-agentic chain to map GPAI obligations (Arts 53-54, in force 2 Aug 2025). Register model with EU AI Office and comply with GPAI Code of Practice." }
  function RDownstream(): string { "Provider: run aig-conformity chain for Annex IV + CE/DoC. Deployer: run aig-fria-monitoring for FRIA + post-market monitoring (prepare-ahead, 2 Dec 2027 — verify)." }
  function RHnp(): string { "Review Art 14 human-oversight design for HNP agent. Run aig-audit-pack for a hash-anchored governance record." }
  function RDefault(): string { "Ensure Art 50 transparency (disclose AI interaction to users) and Art 4 AI literacy. Run aig-audit-pack for governance record." }
  function InForce(): string { "GPAI obligations (Arts 53-55) IN FORCE since 2 Aug 2025. AI literacy (Art 4) IN FORCE since 2 Feb 2025. Verify GPAI Code of Practice version against EU AI Office. Systemic-risk threshold (10^25 FLOP) — verify against current Art 55 text." }
  function Note(): string { "EDUCATIONAL — Decision-support draft. Outputs are not legal determinations. Verify all Art references against EU AI Act (Reg. 2024/1689) consolidated text at https://eur-lex.europa.eu/eli/reg/2024/1689/oj and current GPAI Code of Practice at EU AI Office." }
}

import T = Text

// The raw input. JNum kind: 0 finite (val is the exact double), 1 NaN,
// 2 +Infinity, 3 -Infinity; text is String(n). JObj.ownToString: the object has
// its own toString key. JOther: not a JSON value.
datatype JVal = JUndef | JNull | JBool(b: bool) | JNum(kind: int, val: real, text: string) | JStr(s: string) | JArr(items: seq<JVal>) | JObj(fields: seq<Field>, ownToString: bool) | JOther
datatype Field = Field(key: string, value: JVal)

opaque function Lookup(fs: seq<Field>, k: string): JVal
{
  if |fs| == 0 then JUndef else if fs[0].key == k then fs[0].value else Lookup(fs[1..], k)
}

opaque function Get(v: JVal, k: string): JVal
{
  if v.JObj? then Lookup(v.fields, k) else JUndef
}

// A property of pp[group]; def applies only when the whole group is undefined.
opaque function Prop(pp: JVal, group: string, name: string, def: JVal): JVal
{
  if Get(pp, group).JUndef? then def else Get(Get(pp, group), name)
}

opaque function Autonomy(pp: JVal): JVal { Prop(pp, "agent", "autonomy_level", JStr("supervised")) }
opaque function UseCase(pp: JVal): JVal { Prop(pp, "agent", "financial_use_case", JStr("other")) }
opaque function Oversight(pp: JVal): JVal { Prop(pp, "agent", "human_oversight", JStr("review-before-action")) }
opaque function ModelType(pp: JVal): JVal { Prop(pp, "model", "type", JStr("GPAI")) }
opaque function Flop(pp: JVal): JVal { Prop(pp, "model", "training_compute_flop", JNum(0, 0.0, "0")) }
opaque function Designation(pp: JVal): JVal { Prop(pp, "model", "systemic_designation", JStr("unknown")) }
opaque function Transparency(pp: JVal): JVal { Prop(pp, "obligations", "transparency", JStr("none")) }
opaque function GpaiDoc(pp: JVal): JVal { Prop(pp, "obligations", "gpai_documentation", JStr("none")) }
opaque function SysEval(pp: JVal): JVal { Prop(pp, "obligations", "systemic_risk_eval", JStr("not-started")) }

function Truthy(v: JVal): bool
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(k, x, _) => if k == 0 then x != 0.0 else k != 1
  case JStr(s) => |s| > 0
  case _ => true
}

// JavaScript String(v), also the property key used by `v in t` and t[v].
opaque function ToStr(v: JVal): string
  decreases v, 1
{
  match v
  case JUndef => "undefined"
  case JNull => "null"
  case JBool(b) => if b then "true" else "false"
  case JNum(_, _, t) => t
  case JStr(s) => s
  case JArr(items) => Join(v, 0)
  case JObj(_, _) => "[object Object]"
  case JOther => ""
}

// Array.prototype.join(",") from index i.
opaque function Join(v: JVal, i: nat): string
  requires v.JArr? && i <= |v.items|
  decreases v, 0, |v.items| - i
{
  if i == |v.items| then ""
  else (if i == 0 then "" else ",") + (if v.items[i].JUndef? || v.items[i].JNull? then "" else ToStr(v.items[i])) + Join(v, i + 1)
}

// String(v) throws a TypeError in JavaScript.
opaque predicate Unprintable(v: JVal)
{
  match v
  case JObj(_, own) => own
  case JArr(items) => exists i | 0 <= i < |items| :: Unprintable(items[i])
  case _ => false
}

opaque predicate HasOther(v: JVal)
{
  match v
  case JOther => true
  case JArr(items) => exists i | 0 <= i < |items| :: HasOther(items[i])
  case JObj(fs, _) => exists i | 0 <= i < |fs| :: HasOther(fs[i].value)
  case _ => false
}

// Names found by `in` through Object.prototype.
opaque predicate ProtoKey(s: string)
{
  s == "constructor" || s == "toString" || s == "toLocaleString" || s == "valueOf" || s == "hasOwnProperty" || s == "isPrototypeOf" || s == "propertyIsEnumerable" || s == "__proto__" || s == "__defineGetter__" || s == "__defineSetter__" || s == "__lookupGetter__" || s == "__lookupSetter__"
}

opaque function AutCode(pp: JVal): int
{
  var k := ToStr(Autonomy(pp));
  if k == "assistive" then 0 else if k == "supervised" then 1 else if k == "autonomous-HNP" then 2 else 3
}

opaque function OvCode(pp: JVal): int
{
  var k := ToStr(Oversight(pp));
  if k == "full-control" then 0 else if k == "review-before-action" then 1 else if k == "monitoring-only" then 2 else if k == "none" then 3 else 4
}

// pick() on model.type coerces to a property key; the GPAI test below is ===.
opaque function ModelKeyCode(pp: JVal): int
{
  var k := ToStr(ModelType(pp));
  if k == "bespoke" then 0 else if k == "fine-tuned-GPAI" then 1 else if k == "GPAI" then 2 else 3
}

opaque function GpaiCode(pp: JVal): int
{
  if ModelType(pp) == JStr("fine-tuned-GPAI") then 1 else if ModelType(pp) == JStr("GPAI") then 2 else 0
}

opaque function DesigCode(pp: JVal): int
{
  if Designation(pp) == JStr("yes") then 1 else 0
}

// The threshold is an integer, so flooring keeps the comparison exact.
opaque function FlopInt(pp: JVal): int
{
  var v := Flop(pp);
  if v.JNum? && v.kind == 0 then v.val.Floor else if v.JNum? && v.kind == 2 then THRESHOLD_FLOP else 0
}

opaque function PartialCode(v: JVal): int
{
  var k := ToStr(v);
  if k == "in-place" then 0 else if k == "partial" then 1 else if k == "none" then 2 else 3
}

opaque function SysCode(pp: JVal): int
{
  var k := ToStr(SysEval(pp));
  if k == "complete" then 0 else if k == "in-progress" then 1 else if k == "not-started" then 2 else if k == "n/a" then 3 else 4
}

opaque function Dhr(pp: JVal): bool { Truthy(Get(pp, "downstream_highrisk")) }
opaque function IsHnp(pp: JVal): bool { Autonomy(pp) == JStr("autonomous-HNP") }

// compute() throws on these inputs.
opaque predicate Throws(pp: JVal)
{
  pp.JUndef? || pp.JNull? || Get(pp, "agent").JNull? || Get(pp, "model").JNull? || Get(pp, "obligations").JNull?
  || Unprintable(Autonomy(pp)) || Unprintable(Oversight(pp)) || Unprintable(ModelType(pp)) || Unprintable(Transparency(pp))
  || (isGpai(GpaiCode(pp)) && Unprintable(GpaiDoc(pp)))
  || (isSystemic(GpaiCode(pp), DesigCode(pp), FlopInt(pp)) && Unprintable(SysEval(pp)))
  || (Dhr(pp) && Unprintable(UseCase(pp)))
}

// Out of domain: the payload would hold NaN or a function, or a value is not JSON.
opaque predicate Unmodelled(pp: JVal)
{
  HasOther(pp)
  || ProtoKey(ToStr(Autonomy(pp))) || ProtoKey(ToStr(Oversight(pp))) || ProtoKey(ToStr(ModelType(pp))) || ProtoKey(ToStr(Transparency(pp)))
  || (isGpai(GpaiCode(pp)) && ProtoKey(ToStr(GpaiDoc(pp))))
  || (isSystemic(GpaiCode(pp), DesigCode(pp), FlopInt(pp)) && ProtoKey(ToStr(SysEval(pp))))
}

const THRESHOLD_FLOP: int := 10000000000000000000000000

function round1(v: real): real
{
  ((v * 10.0 + 0.5).Floor as real) / 10.0
}

function letter(s: real): seq<char>
{
  if s >= 85.0 then "A"
  else if s >= 70.0 then "B"
  else if s >= 55.0 then "C"
  else if s >= 40.0 then "D"
  else "F"
}

function gradeRank(g: seq<char>): int
{
  if g == "A" then 4 else if g == "B" then 3 else if g == "C" then 2 else if g == "D" then 1 else 0
}

function autonomyVal(a: int): int
{
  if a == 0 then 4 else if a == 1 then 2 else 0
}

function oversightVal(o: int): int
{
  if o == 0 then 4 else if o == 1 then 3 else if o == 2 then 1 else 0
}

function modelTypeVal(m: int): int
{
  if m == 0 then 4 else if m == 1 then 2 else 0
}

function transparencyVal(t: int): int
{
  if t == 0 then 4 else if t == 1 then 2 else 0
}

function gpaiDocValRaw(g: int): int
{
  if g == 0 then 4 else if g == 1 then 2 else 0
}

function systemicEvalValRaw(s: int): int
{
  if s == 0 then 4 else if s == 1 then 2 else if s == 3 then 4 else 0
}

function isGpai(m: int): bool
{
  m == 1 || m == 2
}

function gpaiDocsVal(g: int, m: int): int
{
  if isGpai(m) then gpaiDocValRaw(g) else 4
}

function isSystemic(m: int, desig: int, flop: int): bool
{
  isGpai(m) && (desig == 1 || (flop > 0 && flop >= THRESHOLD_FLOP))
}

function systemicEvalVal(s: int, m: int, desig: int, flop: int): int
{
  if isSystemic(m, desig, flop) then systemicEvalValRaw(s) else 4
}

function sumDims(a: int, o: int, m: int, tr: int, gd: int, se: int, desig: int, flop: int): int
{
  autonomyVal(a) + oversightVal(o) + modelTypeVal(m) + transparencyVal(tr) + gpaiDocsVal(gd, m) + systemicEvalVal(se, m, desig, flop)
}

function gpaiClassOf(m: int, desig: int, flop: int): seq<char>
{
  if !isGpai(m) then "none"
  else if isSystemic(m, desig, flop) then "systemic-gpai"
  else "gpai"
}

function tierOf(a: int): seq<char>
{
  if a == 0 then T.Tier1()
  else if a == 1 then T.Tier2()
  else if a == 2 then T.Tier3()
  else "Unknown autonomy level"
}

function rawScore(sum: int): real
{
  (sum as real) / 24.0 * 100.0
}

datatype Out = Out(
  overall_score: real,
  overall_grade: seq<char>,
  governance_tier: seq<char>,
  gpai_class: seq<char>,
  d_autonomy: real,
  d_oversight: real,
  d_model_type: real,
  d_transparency: real,
  d_gpai_docs: real,
  d_systemic_eval: real,
  g_autonomy: seq<char>,
  g_oversight: seq<char>,
  g_model_type: seq<char>,
  g_transparency: seq<char>,
  g_gpai_docs: seq<char>,
  g_systemic_eval: seq<char>,
  obligations: seq<T.Obl>,
  verdict: string,
  highrisk: string,
  recommendation: string,
  in_force: string,
  note: string,
  rejects: bool,
  unmodelled: bool
)

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma Round1Mono(a: real, b: real)
  requires a <= b
  ensures round1(a) <= round1(b)
{
  assert a * 10.0 + 0.5 <= b * 10.0 + 0.5;
  FloorMono(a * 10.0 + 0.5, b * 10.0 + 0.5);
}

lemma LetterMono(s1: real, s2: real)
  requires s1 <= s2
  ensures gradeRank(letter(s1)) <= gradeRank(letter(s2))
{
  if s1 >= 85.0 {
    assert s2 >= 85.0;
    assert letter(s1) == "A";
    assert letter(s2) == "A";
  } else if s1 >= 70.0 {
    assert letter(s1) == "B";
    if s2 >= 85.0 {
      assert letter(s2) == "A";
    } else {
      assert s2 >= 70.0;
      assert letter(s2) == "B";
    }
  } else if s1 >= 55.0 {
    assert letter(s1) == "C";
    if s2 >= 70.0 {
      if s2 >= 85.0 {
        assert letter(s2) == "A";
      } else {
        assert letter(s2) == "B";
      }
    } else {
      assert s2 >= 55.0;
      assert letter(s2) == "C";
    }
  } else if s1 >= 40.0 {
    assert letter(s1) == "D";
    if s2 >= 55.0 {
      if s2 >= 70.0 {
        if s2 >= 85.0 {
          assert letter(s2) == "A";
        } else {
          assert letter(s2) == "B";
        }
      } else {
        assert letter(s2) == "C";
      }
    } else {
      assert s2 >= 40.0;
      assert letter(s2) == "D";
    }
  } else {
    assert letter(s1) == "F";
    if s2 >= 40.0 {
      if s2 >= 55.0 {
        if s2 >= 70.0 {
          if s2 >= 85.0 {
            assert letter(s2) == "A";
          } else {
            assert letter(s2) == "B";
          }
        } else {
          assert letter(s2) == "C";
        }
      } else {
        assert letter(s2) == "D";
      }
    } else {
      assert letter(s2) == "F";
    }
  }
}

// overall_score is 25 * sum / 6 rounded to a tenth.
lemma ScoreNear(n: int)
  ensures -0.2 <= 6.0 * round1(rawScore(n)) - (n as real) * 25.0 <= 0.2
{
  var q, r := n / 3, n % 3;
  var k := 125 * q + (if r == 0 then 0 else if r == 1 then 42 else 83);
  var y := rawScore(n) * 10.0 + 0.5;
  assert n == 3 * q + r;
  assert y == (q as real) * 125.0 + (r as real) * 125.0 / 3.0 + 0.5;
  assert k as real <= y < k as real + 1.0;
  assert y.Floor == k;
}

method TwinCompute(pp: JVal) returns (out: Out)
  ensures out.gpai_class == gpaiClassOf(GpaiCode(pp), DesigCode(pp), FlopInt(pp))
  ensures out.governance_tier == tierOf(AutCode(pp))
  ensures out.d_autonomy <= (autonomyVal(AutCode(pp)) as real) * 25.0
  ensures out.d_autonomy >= (autonomyVal(AutCode(pp)) as real) * 25.0
  ensures out.d_oversight <= (oversightVal(OvCode(pp)) as real) * 25.0
  ensures out.d_oversight >= (oversightVal(OvCode(pp)) as real) * 25.0
  ensures out.d_model_type <= (modelTypeVal(ModelKeyCode(pp)) as real) * 25.0
  ensures out.d_model_type >= (modelTypeVal(ModelKeyCode(pp)) as real) * 25.0
  ensures out.d_transparency <= (transparencyVal(PartialCode(Transparency(pp))) as real) * 25.0
  ensures out.d_transparency >= (transparencyVal(PartialCode(Transparency(pp))) as real) * 25.0
  ensures out.d_gpai_docs <= (gpaiDocsVal(PartialCode(GpaiDoc(pp)), GpaiCode(pp)) as real) * 25.0
  ensures out.d_gpai_docs >= (gpaiDocsVal(PartialCode(GpaiDoc(pp)), GpaiCode(pp)) as real) * 25.0
  ensures out.d_systemic_eval <= (systemicEvalVal(SysCode(pp), GpaiCode(pp), DesigCode(pp), FlopInt(pp)) as real) * 25.0
  ensures out.d_systemic_eval >= (systemicEvalVal(SysCode(pp), GpaiCode(pp), DesigCode(pp), FlopInt(pp)) as real) * 25.0
  ensures out.overall_score <= round1(rawScore(autonomyVal(AutCode(pp)) + oversightVal(OvCode(pp)) + modelTypeVal(ModelKeyCode(pp)) + transparencyVal(PartialCode(Transparency(pp))) + gpaiDocsVal(PartialCode(GpaiDoc(pp)), GpaiCode(pp)) + systemicEvalVal(SysCode(pp), GpaiCode(pp), DesigCode(pp), FlopInt(pp))))
  ensures out.overall_score >= round1(rawScore(autonomyVal(AutCode(pp)) + oversightVal(OvCode(pp)) + modelTypeVal(ModelKeyCode(pp)) + transparencyVal(PartialCode(Transparency(pp))) + gpaiDocsVal(PartialCode(GpaiDoc(pp)), GpaiCode(pp)) + systemicEvalVal(SysCode(pp), GpaiCode(pp), DesigCode(pp), FlopInt(pp))))
  ensures out.overall_grade == letter(out.overall_score)
  ensures out.g_autonomy == letter(out.d_autonomy)
  ensures out.g_oversight == letter(out.d_oversight)
  ensures out.g_model_type == letter(out.d_model_type)
  ensures out.g_transparency == letter(out.d_transparency)
  ensures out.g_gpai_docs == letter(out.d_gpai_docs)
  ensures out.g_systemic_eval == letter(out.d_systemic_eval)
  ensures -0.2 <= 6.0 * out.overall_score - (out.d_autonomy + out.d_oversight + out.d_model_type + out.d_transparency + out.d_gpai_docs + out.d_systemic_eval) <= 0.2
  ensures out.gpai_class == "none" ==> out.d_gpai_docs == 100.0
  ensures out.gpai_class != "systemic-gpai" ==> out.d_systemic_eval == 100.0
  ensures |out.obligations| == 2 + (if out.gpai_class == "none" then 0 else 2) + (if out.gpai_class == "systemic-gpai" then 1 else 0) + (if Dhr(pp) then 1 else 0) + (if IsHnp(pp) then 1 else 0)
  ensures |out.obligations| >= 2 && out.obligations[0] == T.Art4() && out.obligations[1] == T.Art50()
  ensures out.gpai_class != "none" ==> |out.obligations| >= 4 && out.obligations[2] == T.Art53() && out.obligations[3] == T.Art54()
  ensures out.gpai_class == "systemic-gpai" ==> |out.obligations| >= 5 && out.obligations[4] == T.Art55()
  ensures Dhr(pp) ==> |out.obligations| >= 3 && out.obligations[|out.obligations| - (if IsHnp(pp) then 2 else 1)] == T.ArtHigh()
  ensures IsHnp(pp) ==> |out.obligations| >= 3 && out.obligations[|out.obligations| - 1] == T.Art14()
  ensures out.verdict == (if IsHnp(pp) && Oversight(pp) == JStr("none") then T.VCritical() else if IsHnp(pp) then T.VHigh() else if Autonomy(pp) == JStr("supervised") then T.VModerate() else T.VLower())
  ensures Dhr(pp) ==> out.highrisk == T.HrPre() + ToStr(UseCase(pp)) + T.HrPost()
  ensures !Dhr(pp) ==> out.highrisk == T.HrNone()
  ensures out.recommendation == (if out.gpai_class == "systemic-gpai" then T.RSystemic() else if out.gpai_class == "gpai" then T.RGpai() else if Dhr(pp) then T.RDownstream() else if IsHnp(pp) then T.RHnp() else T.RDefault())
  ensures out.in_force == T.InForce()
  ensures out.note == T.Note()
  ensures out.rejects == Throws(pp)
  ensures out.unmodelled == Unmodelled(pp)
{
  var a := AutCode(pp);
  var m := GpaiCode(pp);
  var desig := DesigCode(pp);
  var flop := FlopInt(pp);
  var hnp := IsHnp(pp);
  var dhr := Dhr(pp);
  var cls := gpaiClassOf(m, desig, flop);
  var na := autonomyVal(a);
  var no := oversightVal(OvCode(pp));
  var nm := modelTypeVal(ModelKeyCode(pp));
  var nt := transparencyVal(PartialCode(Transparency(pp)));
  var ng := gpaiDocsVal(PartialCode(GpaiDoc(pp)), m);
  var ns := systemicEvalVal(SysCode(pp), m, desig, flop);
  var dat := (na as real) * 25.0;
  var dot := (no as real) * 25.0;
  var dmt := (nm as real) * 25.0;
  var dtr := (nt as real) * 25.0;
  var dgd := (ng as real) * 25.0;
  var dse := (ns as real) * 25.0;
  var sc := round1(rawScore(na + no + nm + nt + ng + ns));
  ScoreNear(na + no + nm + nt + ng + ns);
  var obl := [T.Art4(), T.Art50()];
  if isGpai(m) {
    obl := obl + [T.Art53(), T.Art54()];
  }
  if cls == "systemic-gpai" {
    obl := obl + [T.Art55()];
  }
  if dhr {
    obl := obl + [T.ArtHigh()];
  }
  if hnp {
    obl := obl + [T.Art14()];
  }
  var verdict := T.VLower();
  if hnp && Oversight(pp) == JStr("none") {
    verdict := T.VCritical();
  } else if hnp {
    verdict := T.VHigh();
  } else if Autonomy(pp) == JStr("supervised") {
    verdict := T.VModerate();
  }
  var hr := T.HrNone();
  if dhr {
    hr := T.HrPre() + ToStr(UseCase(pp)) + T.HrPost();
  }
  var rec := T.RDefault();
  if cls == "systemic-gpai" {
    rec := T.RSystemic();
  } else if cls == "gpai" {
    rec := T.RGpai();
  } else if dhr {
    rec := T.RDownstream();
  } else if hnp {
    rec := T.RHnp();
  }
  out := Out(sc, letter(sc), tierOf(a), cls, dat, dot, dmt, dtr, dgd, dse, letter(dat), letter(dot), letter(dmt), letter(dtr), letter(dgd), letter(dse), obl, verdict, hr, rec, T.InForce(), T.Note(), Throws(pp), Unmodelled(pp));
}

method TwinComputeFull(pp: JVal) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: JVal)
{
  var out := TwinCompute(pp);
  assert out.gpai_class == gpaiClassOf(GpaiCode(pp), DesigCode(pp), FlopInt(pp));
  assert out.governance_tier == tierOf(AutCode(pp));
  assert out.d_autonomy <= (autonomyVal(AutCode(pp)) as real) * 25.0;
  assert out.d_autonomy >= (autonomyVal(AutCode(pp)) as real) * 25.0;
  assert out.d_oversight <= (oversightVal(OvCode(pp)) as real) * 25.0;
  assert out.d_oversight >= (oversightVal(OvCode(pp)) as real) * 25.0;
  assert out.d_model_type <= (modelTypeVal(ModelKeyCode(pp)) as real) * 25.0;
  assert out.d_model_type >= (modelTypeVal(ModelKeyCode(pp)) as real) * 25.0;
  assert out.d_transparency <= (transparencyVal(PartialCode(Transparency(pp))) as real) * 25.0;
  assert out.d_transparency >= (transparencyVal(PartialCode(Transparency(pp))) as real) * 25.0;
  assert out.d_gpai_docs <= (gpaiDocsVal(PartialCode(GpaiDoc(pp)), GpaiCode(pp)) as real) * 25.0;
  assert out.d_gpai_docs >= (gpaiDocsVal(PartialCode(GpaiDoc(pp)), GpaiCode(pp)) as real) * 25.0;
  assert out.d_systemic_eval <= (systemicEvalVal(SysCode(pp), GpaiCode(pp), DesigCode(pp), FlopInt(pp)) as real) * 25.0;
  assert out.d_systemic_eval >= (systemicEvalVal(SysCode(pp), GpaiCode(pp), DesigCode(pp), FlopInt(pp)) as real) * 25.0;
  assert out.overall_score <= round1(rawScore(autonomyVal(AutCode(pp)) + oversightVal(OvCode(pp)) + modelTypeVal(ModelKeyCode(pp)) + transparencyVal(PartialCode(Transparency(pp))) + gpaiDocsVal(PartialCode(GpaiDoc(pp)), GpaiCode(pp)) + systemicEvalVal(SysCode(pp), GpaiCode(pp), DesigCode(pp), FlopInt(pp))));
  assert out.overall_score >= round1(rawScore(autonomyVal(AutCode(pp)) + oversightVal(OvCode(pp)) + modelTypeVal(ModelKeyCode(pp)) + transparencyVal(PartialCode(Transparency(pp))) + gpaiDocsVal(PartialCode(GpaiDoc(pp)), GpaiCode(pp)) + systemicEvalVal(SysCode(pp), GpaiCode(pp), DesigCode(pp), FlopInt(pp))));
  assert out.overall_grade == letter(out.overall_score);
  assert out.g_autonomy == letter(out.d_autonomy);
  assert out.g_oversight == letter(out.d_oversight);
  assert out.g_model_type == letter(out.d_model_type);
  assert out.g_transparency == letter(out.d_transparency);
  assert out.g_gpai_docs == letter(out.d_gpai_docs);
  assert out.g_systemic_eval == letter(out.d_systemic_eval);
  assert -0.2 <= 6.0 * out.overall_score - (out.d_autonomy + out.d_oversight + out.d_model_type + out.d_transparency + out.d_gpai_docs + out.d_systemic_eval) <= 0.2;
  assert out.gpai_class == "none" ==> out.d_gpai_docs == 100.0;
  assert out.gpai_class != "systemic-gpai" ==> out.d_systemic_eval == 100.0;
  assert |out.obligations| == 2 + (if out.gpai_class == "none" then 0 else 2) + (if out.gpai_class == "systemic-gpai" then 1 else 0) + (if Dhr(pp) then 1 else 0) + (if IsHnp(pp) then 1 else 0);
  assert |out.obligations| >= 2 && out.obligations[0] == T.Art4() && out.obligations[1] == T.Art50();
  assert out.gpai_class != "none" ==> |out.obligations| >= 4 && out.obligations[2] == T.Art53() && out.obligations[3] == T.Art54();
  assert out.gpai_class == "systemic-gpai" ==> |out.obligations| >= 5 && out.obligations[4] == T.Art55();
  assert Dhr(pp) ==> |out.obligations| >= 3 && out.obligations[|out.obligations| - (if IsHnp(pp) then 2 else 1)] == T.ArtHigh();
  assert IsHnp(pp) ==> |out.obligations| >= 3 && out.obligations[|out.obligations| - 1] == T.Art14();
  assert out.verdict == (if IsHnp(pp) && Oversight(pp) == JStr("none") then T.VCritical() else if IsHnp(pp) then T.VHigh() else if Autonomy(pp) == JStr("supervised") then T.VModerate() else T.VLower());
  assert Dhr(pp) ==> out.highrisk == T.HrPre() + ToStr(UseCase(pp)) + T.HrPost();
  assert !Dhr(pp) ==> out.highrisk == T.HrNone();
  assert out.recommendation == (if out.gpai_class == "systemic-gpai" then T.RSystemic() else if out.gpai_class == "gpai" then T.RGpai() else if Dhr(pp) then T.RDownstream() else if IsHnp(pp) then T.RHnp() else T.RDefault());
  assert out.in_force == T.InForce();
  assert out.note == T.Note();
  assert out.rejects == Throws(pp);
  assert out.unmodelled == Unmodelled(pp);
  Round1Mono(0.0, 100.0);
  LetterMono(0.0, 100.0);
}
