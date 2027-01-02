// Model of compute(pp)'s output_payload over int and text; no real type.
// Each text field arrives tagged: absent, text, or any other value (which
// matches no keyword). The screened-list value is a list or another value,
// or unusable. Out of domain: a list value without a
// substring or membership test, where the original code raises an error.
// Gap and recommendation text uses DASH (code point 8212).

const DASH: char := 8212 as char

datatype Tag = TUndef | TStr(s: seq<char>) | TOther
datatype Lists = LUndef | LArr(items: seq<Tag>) | LStr(s: seq<char>) | LBad

datatype Dates = Dates(bis_affiliates_rule: seq<char>, eu_20th_package: seq<char>, eu_dual_use_update: seq<char>, uk_sanctions_list: seq<char>)

datatype Out = Out(
  program_grade: seq<char>,
  raw_score: int,
  list_coverage: int,
  ownership_50pct: int,
  fuzzy_match: int,
  circumvention: int,
  screening_operations: int,
  gaps: seq<seq<char>>,
  primary_recommendation: seq<char>,
  secondary_routes: seq<seq<char>>,
  always_route: seq<seq<char>>,
  key_dates: Dates,
  reference_version: seq<char>,
  note: seq<char>
)

function eff(t: Tag, d: seq<char>): seq<char>
{
  match t
  case TUndef => d
  case TStr(s) => s
  case TOther => "?"
}

predicate Sub(s: seq<char>, x: seq<char>)
  decreases |s|
{
  x <= s || (|s| > 0 && Sub(s[1..], x))
}

predicate has(sl: Lists, x: seq<char>)
{
  match sl
  case LUndef => false
  case LArr(items) => TStr(x) in items
  case LStr(s) => Sub(s, x)
  case LBad => false
}

function countCovered(sl: Lists): int
{
  (if has(sl, "ofac_sdn") then 1 else 0) +
  (if has(sl, "eu_consolidated") then 1 else 0) +
  (if has(sl, "un") then 1 else 0) +
  (if has(sl, "uk_sanctions") then 1 else 0)
}

function listScore(sl: Lists): int
{
  (countCovered(sl) * 25 + 2) / 4
}

function ownerScore(s: seq<char>): int
{
  if s == "50pct-aware" then 20 else (if s == "partial" then 10 else 0)
}

function fuzzyScore(s: seq<char>): int
{
  if s == "calibrated" then 20 else (if s == "partial" then 10 else 0)
}

function circScore(s: seq<char>): int
{
  if s == "no-russia-clause" then 15 else (if s == "partial" then 7 else 0)
}

function freqScore(s: seq<char>): int
{
  if s == "real_time" then 8 else
  (if s == "daily" then 6 else
  (if s == "per_transaction" then 5 else
  (if s == "on_boarding" then 2 else 0)))
}

function slaScore(s: seq<char>): int
{
  if s == "defined" then 6 else (if s == "partial" then 3 else 0)
}

function mediaScore(s: seq<char>): int
{
  if s == "yes" then 3 else 0
}

function pepScore(s: seq<char>): int
{
  if s == "yes" then 3 else 0
}

function minInt(a: int, b: int): int
{
  if a <= b then a else b
}

function opsScore(f: seq<char>, sla: seq<char>, media: seq<char>, pep: seq<char>): int
{
  minInt(20, freqScore(f) + slaScore(sla) + mediaScore(media) + pepScore(pep))
}

function rawTotal(l: int, o: int, fz: int, c: int, op: int): int
{
  l + o + fz + c + op
}

function gradeScore(n: int): seq<char>
{
  if n >= 85 then "A" else
  (if n >= 70 then "B" else
  (if n >= 55 then "C" else
  (if n >= 40 then "D" else "F")))
}

function recommendation(g: seq<char>): seq<char>
{
  if g == "A" then "Program meets standards " + [DASH] + " schedule annual review and re-validate ownership screening against BIS Affiliates Rule"
  else if g == "B" then "Address ownership 50%-rule gaps and calibrate fuzzy-match engine"
  else if g == "C" then "Prioritise ownership screening, list coverage, and fuzzy-match calibration before next regulatory examination"
  else if g == "D" then "Launch emergency screening program review " + [DASH] + " material gaps across ownership, list coverage, and controls"
  else "Immediate escalation " + [DASH] + " screening program does not meet minimum standards under OFAC/EU/BIS requirements"
}

function routesOf(own: seq<char>, fuzzy: seq<char>, exp: seq<char>): seq<seq<char>>
{
  (if own != "50pct-aware" then ["sanctions-ownership"] else []) +
  ["sanctions-list-coverage"] +
  (if fuzzy != "calibrated" then ["sanctions-fuzzy-calibration"] else []) +
  (if exp != "none" then ["export-control-eccn", "export-control-circumvention"] else []) +
  ["sanctions-screening-quality"]
}

function missingOf(sl: Lists): seq<seq<char>>
{
  (if !has(sl, "ofac_sdn") then ["ofac_sdn"] else []) +
  (if !has(sl, "eu_consolidated") then ["eu_consolidated"] else []) +
  (if !has(sl, "un") then ["un"] else []) +
  (if !has(sl, "uk_sanctions") then ["uk_sanctions"] else [])
}

function joinComma(xs: seq<seq<char>>): seq<char>
  decreases |xs|
{
  if |xs| == 0 then ""
  else if |xs| == 1 then xs[0]
  else xs[0] + ", " + joinComma(xs[1..])
}

function gapsOf(sl: Lists, own: Tag, fuzzy: Tag, circ: Tag, exp: Tag, sla: Tag): seq<seq<char>>
{
  (if listScore(sl) < 25 then ["Incomplete sanctions list coverage " + [DASH] + " missing: " + joinComma(missingOf(sl))] else []) +
  (if ownerScore(eff(own, "none")) == 0 then ["No 50%-rule ownership screening " + [DASH] + " OFAC/EU/BIS constructive-blocking logic absent"] else []) +
  (if fuzzyScore(eff(fuzzy, "none")) == 0 then ["Fuzzy-match engine uncalibrated " + [DASH] + " FPR/recall not governed"] else []) +
  (if circScore(eff(circ, "none")) == 0 && eff(exp, "none") != "none" then ["No no-Russia clause or anti-circumvention due-diligence controls"] else []) +
  (if slaScore(eff(sla, "none")) == 0 then ["Alert review SLA not defined"] else [])
}

lemma CountCoveredBound(sl: Lists)
  ensures 0 <= countCovered(sl) <= 4
{
}

lemma ListScoreBound(sl: Lists)
  ensures 0 <= listScore(sl) <= 25
{
  CountCoveredBound(sl);
}

lemma OpsScoreBound(f: seq<char>, sla: seq<char>, media: seq<char>, pep: seq<char>)
  ensures opsScore(f, sla, media, pep) <= 20
{
}

lemma GradeBand(n: int)
  requires n >= 85
  ensures gradeScore(n) == "A"
{
}

lemma GradeFloor(n: int)
  requires n < 40
  ensures gradeScore(n) == "F"
{
}

method TwinCompute(
  sl: Lists, own: Tag, exp: Tag, fuzzy: Tag, circ: Tag,
  freq: Tag, media: Tag, pep: Tag, sla: Tag
) returns (o: Out)
  // SPEC S1
  ensures o.list_coverage == listScore(sl)
  // SPEC S2
  ensures o.ownership_50pct == ownerScore(eff(own, "none"))
  // SPEC S3
  ensures o.fuzzy_match == fuzzyScore(eff(fuzzy, "none"))
  // SPEC S4
  ensures o.circumvention == circScore(eff(circ, "none"))
  // SPEC S5
  ensures o.screening_operations == opsScore(eff(freq, "daily"), eff(sla, "none"), eff(media, "no"), eff(pep, "no"))
  // SPEC S6
  ensures o.raw_score == rawTotal(listScore(sl), ownerScore(eff(own, "none")), fuzzyScore(eff(fuzzy, "none")), circScore(eff(circ, "none")), opsScore(eff(freq, "daily"), eff(sla, "none"), eff(media, "no"), eff(pep, "no")))
  // SPEC S7
  ensures o.program_grade == gradeScore(o.raw_score)
  // SPEC S8
  ensures o.secondary_routes == routesOf(eff(own, "none"), eff(fuzzy, "none"), eff(exp, "none"))
  // SPEC S9
  ensures o.gaps == gapsOf(sl, own, fuzzy, circ, exp, sla)
  // SPEC S10
  ensures o.primary_recommendation == recommendation(o.program_grade)
  // SPEC S11
  ensures o.raw_score <= 100
  // SPEC S12
  ensures o.screening_operations <= 20
  // SPEC S13
  ensures (o.program_grade == "F") == (o.raw_score < 40)
  ensures o.always_route == ["sanctions-audit-pack"]
  ensures o.key_dates.bis_affiliates_rule == "2025-09-29"
  ensures o.key_dates.eu_20th_package == "2026-04-23"
  ensures o.key_dates.eu_dual_use_update == "2025-11-15"
  ensures o.key_dates.uk_sanctions_list == "2026-01-28"
  ensures o.reference_version == "2026-06"
  ensures o.note == "DECISION-SUPPORT DRAFT. Operates on program config only. No real customer data processed. Verify all regulatory citations against current OFAC/BIS/EU/OFSI publications."
{
  ListScoreBound(sl);
  OpsScoreBound(eff(freq, "daily"), eff(sla, "none"), eff(media, "no"), eff(pep, "no"));
  var lc := listScore(sl);
  var os := ownerScore(eff(own, "none"));
  var fs := fuzzyScore(eff(fuzzy, "none"));
  var cs := circScore(eff(circ, "none"));
  var oscore := opsScore(eff(freq, "daily"), eff(sla, "none"), eff(media, "no"), eff(pep, "no"));
  var rt := rawTotal(lc, os, fs, cs, oscore);
  var g := gradeScore(rt);
  o := Out(g, rt, lc, os, fs, cs, oscore,
           gapsOf(sl, own, fuzzy, circ, exp, sla),
           recommendation(g),
           routesOf(eff(own, "none"), eff(fuzzy, "none"), eff(exp, "none")),
           ["sanctions-audit-pack"],
           Dates("2025-09-29", "2026-04-23", "2025-11-15", "2026-01-28"),
           "2026-06",
           "DECISION-SUPPORT DRAFT. Operates on program config only. No real customer data processed. Verify all regulatory citations against current OFAC/BIS/EU/OFSI publications.");
}

method TwinComputeFull(sl: Lists, own: Tag, exp: Tag, fuzzy: Tag, circ: Tag,
  freq: Tag, media: Tag, pep: Tag, sla: Tag, nexus: Lists) returns (o: Out, out_of_domain: bool)
{
  out_of_domain := sl.LBad? || (!has(sl, "eu_consolidated") && nexus.LBad?);
  o := TwinCompute(sl, own, exp, fuzzy, circ, freq, media, pep, sla);
}

method AssertSpec(
  sl: Lists, own: Tag, exp: Tag, fuzzy: Tag, circ: Tag,
  freq: Tag, media: Tag, pep: Tag, sla: Tag
)
{
  var o := TwinCompute(sl, own, exp, fuzzy, circ, freq, media, pep, sla);
  assert o.list_coverage == listScore(sl);
  assert o.ownership_50pct == ownerScore(eff(own, "none"));
  assert o.fuzzy_match == fuzzyScore(eff(fuzzy, "none"));
  assert o.circumvention == circScore(eff(circ, "none"));
  assert o.screening_operations == opsScore(eff(freq, "daily"), eff(sla, "none"), eff(media, "no"), eff(pep, "no"));
  assert o.raw_score == rawTotal(listScore(sl), ownerScore(eff(own, "none")), fuzzyScore(eff(fuzzy, "none")), circScore(eff(circ, "none")), opsScore(eff(freq, "daily"), eff(sla, "none"), eff(media, "no"), eff(pep, "no")));
  assert o.program_grade == gradeScore(o.raw_score);
  assert o.secondary_routes == routesOf(eff(own, "none"), eff(fuzzy, "none"), eff(exp, "none"));
  assert o.gaps == gapsOf(sl, own, fuzzy, circ, exp, sla);
  assert o.primary_recommendation == recommendation(o.program_grade);
  assert o.raw_score <= 100;
  assert o.screening_operations <= 20;
  assert (o.program_grade == "F") == (o.raw_score < 40);
  assert o.always_route == ["sanctions-audit-pack"];
  assert o.key_dates.bis_affiliates_rule == "2025-09-29";
  assert o.key_dates.eu_20th_package == "2026-04-23";
  assert o.key_dates.eu_dual_use_update == "2025-11-15";
  assert o.key_dates.uk_sanctions_list == "2026-01-28";
  assert o.reference_version == "2026-06";
  assert o.note == "DECISION-SUPPORT DRAFT. Operates on program config only. No real customer data processed. Verify all regulatory citations against current OFAC/BIS/EU/OFSI publications.";
  CountCoveredBound(sl);
  ListScoreBound(sl);
  OpsScoreBound(eff(freq, "daily"), eff(sla, "none"), eff(media, "no"), eff(pep, "no"));
  GradeBand(85);
  GradeFloor(39);
}
