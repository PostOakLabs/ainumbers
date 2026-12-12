// Target: art-68-carbon-compliance-fit-diagnostic
// Mechanical proof model; no human wrote the spec.
// The driver resolves the public pick tables and string inputs. Dafny decides
// dimension scores, grades, weighted composite, checklist membership and
// primary chain route.

datatype Out = Out(
  cbam_required: bool,
  taxonomy_scope: seq<char>,
  climate_applicable: bool,
  eugb_readiness: seq<char>,
  cbam_score: int,
  taxonomy_score: int,
  eugb_score: int,
  climate_score: int,
  cbam_grade: seq<char>,
  taxonomy_grade: seq<char>,
  eugb_grade: seq<char>,
  climate_grade: seq<char>,
  overall_tenths: int,
  overall_score: real,
  overall_grade: seq<char>,
  cbam_now: bool,
  taxonomy_now: bool,
  eugb_now: bool,
  climate_now: bool,
  prepare_declaration: bool,
  prepare_embedded: bool,
  primary_recommendation: seq<char>
)

function grade(score: int): seq<char>
{
  if score >= 85 then "A"
  else if score >= 70 then "B"
  else if score >= 55 then "C"
  else if score >= 40 then "D"
  else "F"
}

function gradeFromTenths(tenths: int): seq<char>
{
  if tenths >= 850 then "A"
  else if tenths >= 700 then "B"
  else if tenths >= 550 then "C"
  else if tenths >= 400 then "D"
  else "F"
}

function roundTenths(cbam: int, tax: int, eugb: int, climate: int): int
{
  var weighted := cbam * 35 + tax * 25 + eugb * 20 + climate * 20;
  (2 * weighted + 10) / 20
}

function asReal(tenths: int): real
{
  (tenths as real) / 10.0
}

function readinessFor(intent: seq<char>): seq<char>
{
  if intent == "issuing" then "ACTIVE"
  else if intent == "considering" then "PREPARING"
  else "N/A"
}

function primaryFor(
  cbam_required: bool, status: seq<char>, tax_scope: seq<char>,
  intent: seq<char>, climate_on: bool
): seq<char>
{
  if cbam_required && status != "authorised" then "cbm-liability"
  else if tax_scope == "non-financial" then "taxonomy-align"
  else if tax_scope == "financial" then "taxonomy-kpi"
  else if intent == "issuing" || intent == "considering" then "eugb-conformance"
  else if climate_on then "climate-scenario"
  else "carbon-audit-pack"
}

lemma ScoreBasics()
  ensures grade(100) == "A"
  ensures grade(61) == "C"
  ensures gradeFromTenths(613) == "C"
  ensures roundTenths(25, 50, 100, 100) == 613
  ensures asReal(613) == 61.3
  ensures readinessFor("none") == "N/A"
  ensures primaryFor(false, "none", "out", "none", false) == "carbon-audit-pack"
{
}

lemma OverallTenthsScoreLink(tenths: int)
  ensures asReal(tenths) * 10.0 == tenths as real
{
}

method TwinCompute(
  cbam_points: int, taxonomy_points: int, eugb_points: int, climate_points: int,
  cbam_required: bool, declarant_status: seq<char>, taxonomy_scope_in: seq<char>,
  eugb_intent: seq<char>, climate_on: bool, has_categories: bool
) returns (o: Out)
  requires 0 <= cbam_points <= 16
  requires 0 <= taxonomy_points <= 8
  requires 0 <= eugb_points <= 4
  requires 0 <= climate_points <= 4
  // SPEC S1
  ensures o.cbam_required == cbam_required
  // SPEC S2
  ensures o.taxonomy_scope == taxonomy_scope_in && o.climate_applicable == climate_on
  // SPEC S11
  ensures o.taxonomy_scope == taxonomy_scope_in ==> (o.taxonomy_now == (o.taxonomy_scope != "out") && o.climate_now == o.climate_applicable)
  // SPEC S3
  ensures o.eugb_readiness == readinessFor(eugb_intent)
  // SPEC S12
  ensures o.eugb_readiness == "ACTIVE" <==> eugb_intent == "issuing"
  // SPEC S13
  ensures o.eugb_readiness == "PREPARING" <==> eugb_intent == "considering"
  // SPEC S4
  ensures o.cbam_score == cbam_points * 25 && o.taxonomy_score == taxonomy_points * 50
  // SPEC S5
  ensures o.eugb_score == eugb_points * 25 && o.climate_score == climate_points * 25
  // SPEC S6
  ensures o.overall_tenths == roundTenths(o.cbam_score, o.taxonomy_score, o.eugb_score, o.climate_score)
  // SPEC S7
  ensures o.overall_score == asReal(o.overall_tenths) && o.overall_grade == gradeFromTenths(o.overall_tenths)
  // SPEC S14
  ensures o.overall_score * 10.0 == o.overall_tenths as real
  // SPEC S15
  ensures (o.overall_grade == "A") == (o.overall_tenths >= 850)
  // SPEC S8
  ensures o.cbam_now == cbam_required && o.taxonomy_now == (taxonomy_scope_in != "out") && o.eugb_now == (eugb_intent == "issuing") && o.climate_now == climate_on
  // SPEC S9
  ensures o.prepare_declaration == cbam_required && o.prepare_embedded == (cbam_required && has_categories)
  // SPEC S10
  ensures o.primary_recommendation == primaryFor(cbam_required, declarant_status, taxonomy_scope_in, eugb_intent, climate_on)
  // SPEC S16
  ensures (o.primary_recommendation == "cbm-liability") <==> (cbam_required && declarant_status != "authorised")
{
  var cb := cbam_points * 25;
  var tx := taxonomy_points * 50;
  var eg := eugb_points * 25;
  var cl := climate_points * 25;
  var tenths := roundTenths(cb, tx, eg, cl);
  OverallTenthsScoreLink(tenths);
  o := Out(cbam_required, taxonomy_scope_in, climate_on, readinessFor(eugb_intent),
    cb, tx, eg, cl, grade(cb), grade(tx), grade(eg), grade(cl), tenths,
    asReal(tenths), gradeFromTenths(tenths),
    cbam_required, taxonomy_scope_in != "out", eugb_intent == "issuing", climate_on,
    cbam_required, cbam_required && has_categories,
    primaryFor(cbam_required, declarant_status, taxonomy_scope_in, eugb_intent, climate_on));
}

method AssertSpec(
  cbam_points: int, taxonomy_points: int, eugb_points: int, climate_points: int,
  cbam_required: bool, declarant_status: seq<char>, taxonomy_scope_in: seq<char>,
  eugb_intent: seq<char>, climate_on: bool, has_categories: bool
)
  requires 0 <= cbam_points <= 16
  requires 0 <= taxonomy_points <= 8
  requires 0 <= eugb_points <= 4
  requires 0 <= climate_points <= 4
{
  var o := TwinCompute(cbam_points, taxonomy_points, eugb_points, climate_points,
    cbam_required, declarant_status, taxonomy_scope_in, eugb_intent, climate_on,
    has_categories);
  assert o.cbam_required == cbam_required;
  assert o.taxonomy_scope == taxonomy_scope_in && o.climate_applicable == climate_on;
  assert o.eugb_readiness == readinessFor(eugb_intent);
  assert o.cbam_score == cbam_points * 25 && o.taxonomy_score == taxonomy_points * 50;
  assert o.eugb_score == eugb_points * 25 && o.climate_score == climate_points * 25;
  assert o.overall_tenths == roundTenths(o.cbam_score, o.taxonomy_score, o.eugb_score, o.climate_score);
  assert o.overall_score == asReal(o.overall_tenths) && o.overall_grade == gradeFromTenths(o.overall_tenths);
  assert o.cbam_now == cbam_required && o.taxonomy_now == (taxonomy_scope_in != "out") && o.eugb_now == (eugb_intent == "issuing") && o.climate_now == climate_on;
  assert o.prepare_declaration == cbam_required && o.prepare_embedded == (cbam_required && has_categories);
  assert o.primary_recommendation == primaryFor(cbam_required, declarant_status, taxonomy_scope_in, eugb_intent, climate_on);
  ScoreBasics();
}
