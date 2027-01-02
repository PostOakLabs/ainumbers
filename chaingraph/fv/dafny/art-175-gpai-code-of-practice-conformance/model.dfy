// Model of compute(pp) for the GPAI code-of-practice conformance checker, over
// exact reals and integers. Scores are integer percentages: Math.round(v) is
// the exact floor(v + 1/2) with S = 1, via roundScore. A null systemic field in
// the kernel is modelled by systemic_applicable plus a -1 score sentinel, and
// the driver maps the sentinel back to null. Strings are seq<char>.
// No proof escape hatches are used anywhere in this file.

function {:opaque} roundScore(v: real): int
{
  (v + 1.0 / 2.0).Floor
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma RoundScoreMono(a: real, b: real)
  requires a <= b
  ensures roundScore(a) <= roundScore(b)
{
  reveal roundScore();
  FloorMono(a + 1.0 / 2.0, b + 1.0 / 2.0);
}

function count4(a: bool, b: bool, c: bool, d: bool): int
{
  (if a then 1 else 0) + (if b then 1 else 0) + (if c then 1 else 0) + (if d then 1 else 0)
}

lemma Count4Bounds(a: bool, b: bool, c: bool, d: bool)
  ensures 0 <= count4(a, b, c, d) <= 4
{
}

function scoreOf(k: int): int
{
  roundScore((k as real / 4.0) * 100.0)
}

function overallOf(base: int, sys: int): int
{
  roundScore(((base + sys) as real) / 2.0)
}

lemma ScoreBound(k: int)
  requires 0 <= k <= 4
  ensures 0 <= scoreOf(k) <= 100
{
  reveal roundScore();
  var y := (k as real / 4.0) * 100.0 + 1.0 / 2.0;
  assert 0.0 <= y;
  assert y <= 100.5;
  FloorMono(0.0, y);
  FloorMono(y, 100.5);
  assert 0 <= y.Floor <= 100;
}

lemma OverallBound(base: int, sys: int)
  requires 0 <= base <= 100
  requires 0 <= sys <= 100
  ensures 0 <= overallOf(base, sys) <= 100
{
  reveal roundScore();
  var y := ((base + sys) as real) / 2.0 + 1.0 / 2.0;
  assert 0.0 <= y;
  assert y <= 100.5;
  FloorMono(0.0, y);
  FloorMono(y, 100.5);
  assert 0 <= y.Floor <= 100;
}

// SPEC M1
lemma ScoreMono(a: int, b: int)
  requires a <= b
  ensures scoreOf(a) <= scoreOf(b)
{
  assert (a as real) <= (b as real);
  assert (a as real / 4.0) * 100.0 <= (b as real / 4.0) * 100.0;
  RoundScoreMono((a as real / 4.0) * 100.0, (b as real / 4.0) * 100.0);
}

// SPEC M2
lemma OverallMonoLeft(baseA: int, baseB: int, sys: int)
  requires baseA <= baseB
  ensures overallOf(baseA, sys) <= overallOf(baseB, sys)
{
  assert ((baseA + sys) as real) <= ((baseB + sys) as real);
  RoundScoreMono(((baseA + sys) as real) / 2.0, ((baseB + sys) as real) / 2.0);
}

// SPEC M3
lemma OverallMonoRight(base: int, sysA: int, sysB: int)
  requires sysA <= sysB
  ensures overallOf(base, sysA) <= overallOf(base, sysB)
{
  assert ((base + sysA) as real) <= ((base + sysB) as real);
  RoundScoreMono(((base + sysA) as real) / 2.0, ((base + sysB) as real) / 2.0);
}

const GAP_TD: seq<char> := "technical_documentation"
const GAP_TS: seq<char> := "training_data_summary"
const GAP_CP: seq<char> := "copyright_policy"
const GAP_MC: seq<char> := "model_card_published"
const GAP_SE: seq<char> := "systemic_risk_eval_conducted"
const GAP_AT: seq<char> := "adversarial_testing_done"
const GAP_IR: seq<char> := "incident_reporting_active"
const GAP_CS: seq<char> := "cybersecurity_measures"

function baseGapSeq(t: bool, tr: bool, c: bool, m: bool): seq<seq<char>>
{
  (if t then [] else [GAP_TD]) + (if tr then [] else [GAP_TS]) +
  (if c then [] else [GAP_CP]) + (if m then [] else [GAP_MC])
}

function systemicGapSeq(s: bool, a: bool, i: bool, c: bool): seq<seq<char>>
{
  (if s then [] else [GAP_SE]) + (if a then [] else [GAP_AT]) +
  (if i then [] else [GAP_IR]) + (if c then [] else [GAP_CS])
}

datatype Out = Out(
  not_applicable: bool,
  reason: seq<char>,
  is_gpai_provider: bool,
  is_systemic_risk: bool,
  base_conformant: bool,
  base_score: int,
  systemic_applicable: bool,
  systemic_risk_conformant: bool,
  systemic_score: int,
  overall_score: int,
  code_of_practice_signed: bool,
  base_gaps: seq<seq<char>>,
  systemic_gaps: seq<seq<char>>
)

// The whole decision as a pure function, so witness lemmas can call it.
function Compute(
  p_is_gpai_provider: bool,
  p_is_systemic_risk: bool,
  p_code_of_practice_signed: bool,
  p_tech_doc: bool,
  p_training_summary: bool,
  p_copyright_policy: bool,
  p_model_card: bool,
  p_sys_eval: bool,
  p_adversarial: bool,
  p_incident_reporting: bool,
  p_cybersecurity: bool
): Out
{
  if !p_is_gpai_provider then
    Out(true, "not_a_gpai_provider", false, false, false, 0, false, false, -1, 0, false, [], [])
  else Out(false, "", true, p_is_systemic_risk,
    count4(p_tech_doc, p_training_summary, p_copyright_policy, p_model_card) == 4,
    scoreOf(count4(p_tech_doc, p_training_summary, p_copyright_policy, p_model_card)),
    p_is_systemic_risk,
    if p_is_systemic_risk then count4(p_sys_eval, p_adversarial, p_incident_reporting, p_cybersecurity) == 4 else false,
    if p_is_systemic_risk then scoreOf(count4(p_sys_eval, p_adversarial, p_incident_reporting, p_cybersecurity)) else -1,
    if p_is_systemic_risk then overallOf(scoreOf(count4(p_tech_doc, p_training_summary, p_copyright_policy, p_model_card)), scoreOf(count4(p_sys_eval, p_adversarial, p_incident_reporting, p_cybersecurity))) else scoreOf(count4(p_tech_doc, p_training_summary, p_copyright_policy, p_model_card)),
    p_code_of_practice_signed,
    baseGapSeq(p_tech_doc, p_training_summary, p_copyright_policy, p_model_card),
    if p_is_systemic_risk then systemicGapSeq(p_sys_eval, p_adversarial, p_incident_reporting, p_cybersecurity) else [])
}

method TwinCompute(
  p_is_gpai_provider: bool,
  p_is_systemic_risk: bool,
  p_code_of_practice_signed: bool,
  p_tech_doc: bool,
  p_training_summary: bool,
  p_copyright_policy: bool,
  p_model_card: bool,
  p_sys_eval: bool,
  p_adversarial: bool,
  p_incident_reporting: bool,
  p_cybersecurity: bool
) returns (o: Out)
  // SPEC S1
  ensures o.not_applicable == !p_is_gpai_provider
  // SPEC S2
  ensures o.reason == (if p_is_gpai_provider then "" else "not_a_gpai_provider")
  // SPEC S3
  ensures o.is_gpai_provider == p_is_gpai_provider
  // SPEC S4
  ensures o.is_systemic_risk == (p_is_gpai_provider && p_is_systemic_risk)
  // SPEC S5
  ensures o.code_of_practice_signed == (p_is_gpai_provider && p_code_of_practice_signed)
  // SPEC S6
  ensures o.base_score == (if p_is_gpai_provider then scoreOf(count4(p_tech_doc, p_training_summary, p_copyright_policy, p_model_card)) else 0)
  // SPEC S7
  ensures o.base_conformant == (if p_is_gpai_provider then count4(p_tech_doc, p_training_summary, p_copyright_policy, p_model_card) == 4 else false)
  // SPEC S8
  ensures o.base_gaps == (if p_is_gpai_provider then baseGapSeq(p_tech_doc, p_training_summary, p_copyright_policy, p_model_card) else [])
  // SPEC S9
  ensures o.systemic_applicable == (p_is_gpai_provider && p_is_systemic_risk)
  // SPEC S10
  ensures o.systemic_score == (if o.systemic_applicable then scoreOf(count4(p_sys_eval, p_adversarial, p_incident_reporting, p_cybersecurity)) else -1)
  // SPEC S11
  ensures o.systemic_risk_conformant == (if o.systemic_applicable then count4(p_sys_eval, p_adversarial, p_incident_reporting, p_cybersecurity) == 4 else false)
  // SPEC S12
  ensures o.systemic_gaps == (if o.systemic_applicable then systemicGapSeq(p_sys_eval, p_adversarial, p_incident_reporting, p_cybersecurity) else [])
  // SPEC S13
  ensures o.overall_score == (if p_is_gpai_provider then (if o.systemic_applicable then overallOf(o.base_score, o.systemic_score) else o.base_score) else 0)
{
  o := Compute(p_is_gpai_provider, p_is_systemic_risk, p_code_of_practice_signed,
    p_tech_doc, p_training_summary, p_copyright_policy, p_model_card,
    p_sys_eval, p_adversarial, p_incident_reporting, p_cybersecurity);
}

// The whole decision in one call: the raw values in, the output record out.
method TwinComputeFull(
  p_is_gpai_provider: bool,
  p_is_systemic_risk: bool,
  p_code_of_practice_signed: bool,
  p_tech_doc: bool,
  p_training_summary: bool,
  p_copyright_policy: bool,
  p_model_card: bool,
  p_sys_eval: bool,
  p_adversarial: bool,
  p_incident_reporting: bool,
  p_cybersecurity: bool
) returns (o: Out)
{
  o := TwinCompute(p_is_gpai_provider, p_is_systemic_risk, p_code_of_practice_signed,
    p_tech_doc, p_training_summary, p_copyright_policy, p_model_card,
    p_sys_eval, p_adversarial, p_incident_reporting, p_cybersecurity);
}

// Every property restated on the result of one call.
method AssertSpec(
  p_is_gpai_provider: bool,
  p_is_systemic_risk: bool,
  p_code_of_practice_signed: bool,
  p_tech_doc: bool,
  p_training_summary: bool,
  p_copyright_policy: bool,
  p_model_card: bool,
  p_sys_eval: bool,
  p_adversarial: bool,
  p_incident_reporting: bool,
  p_cybersecurity: bool
)
{
  var o := TwinCompute(p_is_gpai_provider, p_is_systemic_risk, p_code_of_practice_signed,
    p_tech_doc, p_training_summary, p_copyright_policy, p_model_card,
    p_sys_eval, p_adversarial, p_incident_reporting, p_cybersecurity);
  assert o.not_applicable == !p_is_gpai_provider;
  assert o.reason == (if p_is_gpai_provider then "" else "not_a_gpai_provider");
  assert o.is_gpai_provider == p_is_gpai_provider;
  assert o.is_systemic_risk == (p_is_gpai_provider && p_is_systemic_risk);
  assert o.code_of_practice_signed == (p_is_gpai_provider && p_code_of_practice_signed);
  assert o.base_score == (if p_is_gpai_provider then scoreOf(count4(p_tech_doc, p_training_summary, p_copyright_policy, p_model_card)) else 0);
  assert o.base_conformant == (if p_is_gpai_provider then count4(p_tech_doc, p_training_summary, p_copyright_policy, p_model_card) == 4 else false);
  assert o.base_gaps == (if p_is_gpai_provider then baseGapSeq(p_tech_doc, p_training_summary, p_copyright_policy, p_model_card) else []);
  assert o.systemic_applicable == (p_is_gpai_provider && p_is_systemic_risk);
  assert o.systemic_score == (if o.systemic_applicable then scoreOf(count4(p_sys_eval, p_adversarial, p_incident_reporting, p_cybersecurity)) else -1);
  assert o.systemic_risk_conformant == (if o.systemic_applicable then count4(p_sys_eval, p_adversarial, p_incident_reporting, p_cybersecurity) == 4 else false);
  assert o.systemic_gaps == (if o.systemic_applicable then systemicGapSeq(p_sys_eval, p_adversarial, p_incident_reporting, p_cybersecurity) else []);
  assert o.overall_score == (if p_is_gpai_provider then (if o.systemic_applicable then overallOf(o.base_score, o.systemic_score) else o.base_score) else 0);
}

// Concrete examples: not a provider, fully conformant, partial base with no
// systemic risk, and systemic risk with a partial systemic score.
lemma NonGpai()
{
  var o := Compute(false, false, false, false, false, false, false, false, false, false, false);
  assert o.not_applicable;
  assert o.reason == "not_a_gpai_provider";
  assert !o.is_gpai_provider;
  assert o.base_score == 0;
  assert o.systemic_score == -1;
  assert o.overall_score == 0;
  assert o.base_gaps == [];
  assert o.systemic_gaps == [];
}

lemma GpaiFull()
{
  reveal roundScore();
  var o := Compute(true, true, true, true, true, true, true, true, true, true, true);
  assert !o.not_applicable;
  assert o.base_score == 100;
  assert o.base_conformant;
  assert o.base_gaps == [];
  assert o.systemic_applicable;
  assert o.systemic_score == 100;
  assert o.systemic_risk_conformant;
  assert o.systemic_gaps == [];
  assert o.overall_score == 100;
}

lemma GpaiBasePartialNoSystemic()
{
  reveal roundScore();
  var o := Compute(true, false, false, true, false, true, false, false, false, false, false);
  assert o.base_score == 50;
  assert !o.base_conformant;
  assert o.base_gaps == ["training_data_summary", "model_card_published"];
  assert !o.systemic_applicable;
  assert o.systemic_score == -1;
  assert !o.systemic_risk_conformant;
  assert o.systemic_gaps == [];
  assert o.overall_score == 50;
}

lemma GpaiSystemicPartial()
{
  reveal roundScore();
  var o := Compute(true, true, false, true, true, true, true, true, true, false, false);
  assert o.base_score == 100;
  assert o.systemic_applicable;
  assert o.systemic_score == 50;
  assert !o.systemic_risk_conformant;
  assert o.systemic_gaps == ["incident_reporting_active", "cybersecurity_measures"];
  assert o.overall_score == 75;
}