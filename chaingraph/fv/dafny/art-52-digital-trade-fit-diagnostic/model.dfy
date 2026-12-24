// Target: art-52-digital-trade-fit-diagnostic. Model of compute(pp).output_payload.
// Scores are exact `real`; round1(v) = Floor(v*10+1/2)/10. Enums and routes are seq<char>.
// The raw answers arrive tagged; defaults and every decision are made in this model.
// compliance_flags, buildArtifact and the hash are outside output_payload and are not compared.

function {:opaque} round1(v: real): real
{
  ((v * 10.0 + 0.5).Floor as real) / 10.0
}

function originPts(a: seq<char>): int
{
  if a == "mletr-adopted" then 4 else if a == "aligned" then 2 else 0
}

function destPts(a: seq<char>): int
{
  if a == "mletr-adopted" then 4 else if a == "aligned" then 2 else 0
}

function eblUsagePts(a: seq<char>): int
{
  if a == "routine" then 4 else if a == "pilot" then 2 else 0
}

function docScopePts(a: seq<char>): int
{
  if a == "full-set" then 4 else if a == "bl+invoice" then 2 else if a == "bl-only" then 1 else 0
}

function eblPlatformPts(a: seq<char>): int
{
  if a == "interoperable" then 4 else if a == "single" then 2 else 0
}

function apiPts(a: seq<char>): int
{
  if a == "full" then 4 else if a == "partial" then 2 else 0
}

function rulePts(a: seq<char>): int
{
  if a == "eUCP" then 4 else if a == "URDTT-open-account" then 4 else if a == "mixed" then 2 else 0
}

function financePts(a: seq<char>): int
{
  if a == "LC" then 4 else if a == "documentary-collection" then 3 else if a == "open-account-SCF" then 2 else 0
}

function tbmlPts(a: seq<char>): int
{
  if a == "strong" then 4 else if a == "adequate" then 2 else 0
}

function screeningPts(a: seq<char>): int
{
  if a == "LEI+sanctions+UBO" then 4 else if a == "partial" then 2 else 0
}

function legalityPct(o: seq<char>, d: seq<char>): real
{
  (((originPts(o) + destPts(d)) as real) / 2.0) / 4.0 * 100.0
}

function digitisationPct(u: seq<char>, s: seq<char>): real
{
  (((eblUsagePts(u) + docScopePts(s)) as real) / 2.0) / 4.0 * 100.0
}

function platformPct(p: seq<char>, a: seq<char>): real
{
  (((eblPlatformPts(p) + apiPts(a)) as real) / 2.0) / 4.0 * 100.0
}

function rulesPct(r: seq<char>): real
{
  (rulePts(r) as real) / 4.0 * 100.0
}

function financingPct(f: seq<char>): real
{
  (financePts(f) as real) / 4.0 * 100.0
}

function amlPct(t: seq<char>, s: seq<char>): real
{
  (((tbmlPts(t) + screeningPts(s)) as real) / 2.0) / 4.0 * 100.0
}

function letter(v: real): seq<char>
{
  if v >= 85.0 then "A" else if v >= 70.0 then "B" else if v >= 55.0 then "C" else if v >= 40.0 then "D" else "F"
}

datatype Key = Key(score: real, name: seq<char>)

function insertSorted(k: Key, ks: seq<Key>): seq<Key>
  decreases |ks|
{
  if |ks| == 0 then [k]
  else if k.score <= ks[0].score then [k] + ks
  else [ks[0]] + insertSorted(k, ks[1..])
}

function rankKeys(ks: seq<Key>): seq<Key>
  decreases |ks|
{
  if |ks| == 0 then [] else insertSorted(ks[0], rankKeys(ks[1..]))
}

function keysOf(l: real, d: real, p: real, r: real, f: real, a: real): seq<Key>
{
  [Key(l, "legality"), Key(d, "digitisation"), Key(p, "platform"), Key(r, "rules"), Key(f, "financing"), Key(a, "aml")]
}

function routeOf(k: seq<char>): seq<char>
{
  if k == "legality" || k == "platform" then "dtc-ebl-enforceability"
  else if k == "digitisation" then "dtc-doc-integrity"
  else if k == "rules" then "dtc-digital-lc"
  else if k == "financing" then "dtc-trade-finance"
  else "dtc-counterparty-aml"
}

function contains(xs: seq<seq<char>>, x: seq<char>): bool
{
  exists i :: 0 <= i < |xs| && xs[i] == x
}

function secondaryOf(tbml: seq<char>, finance: seq<char>, ranked: seq<Key>, prim: seq<char>): seq<seq<char>>
{
  var sec := if |ranked| >= 2 then routeOf(ranked[1].name) else "";
  var acc0: seq<seq<char>> := [];
  var acc1 := if tbml == "thin" then acc0 + ["dtc-tbml-surveillance"] else acc0;
  var acc2 := if finance != "none" && routeOf("financing") != prim && !contains(acc1, routeOf("financing"))
             then acc1 + [routeOf("financing")] else acc1;
  var acc3 := if !contains(acc2, sec) && sec != prim then acc2 + [sec] else acc2;
  if !contains(acc3, "dtc-audit-pack") then acc3 + ["dtc-audit-pack"] else acc3
}

function remediationOf(lg: seq<char>, dg: seq<char>, pg: seq<char>, rg: seq<char>, fg: seq<char>, ag: seq<char>): seq<seq<char>>
{
  var acc0: seq<seq<char>> := [];
  var acc1 := if lg == "D" || lg == "F" then acc0 + ["legality"] else acc0;
  var acc2 := if dg == "D" || dg == "F" then acc1 + ["digitisation"] else acc1;
  var acc3 := if pg == "D" || pg == "F" then acc2 + ["platform"] else acc2;
  var acc4 := if rg == "D" || rg == "F" then acc3 + ["rules"] else acc3;
  var acc5 := if fg == "D" || fg == "F" then acc4 + ["financing"] else acc4;
  if ag == "D" || ag == "F" then acc5 + ["aml"] else acc5
}

function corridorOf(o: seq<char>, d: seq<char>): seq<char>
{
  if o == "not-adopted" && d == "not-adopted" then "CORRIDOR_NOT_MLETR_ENFORCEABLE" else ""
}

datatype Out = Out(
  legality_score: real,
  digitisation_score: real,
  platform_score: real,
  rules_score: real,
  financing_score: real,
  aml_score: real,
  overall_score: real,
  legality_grade: seq<char>,
  digitisation_grade: seq<char>,
  platform_grade: seq<char>,
  rules_grade: seq<char>,
  financing_grade: seq<char>,
  aml_grade: seq<char>,
  overall_grade: seq<char>,
  primary_recommendation: seq<char>,
  secondary_recommendations: seq<seq<char>>,
  remediation_dimensions: seq<seq<char>>,
  corridor_flag: seq<char>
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
  reveal round1();
  assert a * 10.0 + 0.5 <= b * 10.0 + 0.5;
  FloorMono(a * 10.0 + 0.5, b * 10.0 + 0.5);
}

lemma Round1Nonneg(v: real)
  requires v >= 0.0
  ensures round1(v) >= 0.0
{
  reveal round1();
  assert 0.0 <= v * 10.0 + 0.5;
  FloorMono(0.0, v * 10.0 + 0.5);
  assert (0.0).Floor == 0;
}

lemma Round1Le100(v: real)
  requires v <= 100.0
  ensures round1(v) <= 100.0
{
  reveal round1();
  assert v * 10.0 + 0.5 <= 1000.5;
  FloorMono(v * 10.0 + 0.5, 1000.5);
  assert (1000.5).Floor == 1000;
}

lemma OriginPtsBound(a: seq<char>)
  ensures 0 <= originPts(a) <= 4
{
}

lemma DestPtsBound(a: seq<char>)
  ensures 0 <= destPts(a) <= 4
{
}

lemma UsagePtsBound(a: seq<char>)
  ensures 0 <= eblUsagePts(a) <= 4
{
}

lemma ScopePtsBound(a: seq<char>)
  ensures 0 <= docScopePts(a) <= 4
{
}

lemma PlatformPtsBound(a: seq<char>)
  ensures 0 <= eblPlatformPts(a) <= 4
{
}

lemma ApiPtsBound(a: seq<char>)
  ensures 0 <= apiPts(a) <= 4
{
}

lemma RulePtsBound(a: seq<char>)
  ensures 0 <= rulePts(a) <= 4
{
}

lemma FinancePtsBound(a: seq<char>)
  ensures 0 <= financePts(a) <= 4
{
}

lemma TbmlPtsBound(a: seq<char>)
  ensures 0 <= tbmlPts(a) <= 4
{
}

lemma ScreeningPtsBound(a: seq<char>)
  ensures 0 <= screeningPts(a) <= 4
{
}

lemma InsertLen(k: Key, ks: seq<Key>)
  ensures |insertSorted(k, ks)| == |ks| + 1
  decreases |ks|
{
  if |ks| == 0 {
  } else {
    InsertLen(k, ks[1..]);
    assert |[ks[0]] + insertSorted(k, ks[1..])| == 1 + |insertSorted(k, ks[1..])|;
  }
}

lemma RankLen(ks: seq<Key>)
  ensures |rankKeys(ks)| == |ks|
  decreases |ks|
{
  if |ks| == 0 {
  } else {
    RankLen(ks[1..]);
    InsertLen(ks[0], rankKeys(ks[1..]));
    assert |insertSorted(ks[0], rankKeys(ks[1..]))| == 1 + |rankKeys(ks[1..])|;
  }
}

lemma KeysLen(l: real, d: real, p: real, r: real, f: real, a: real)
  ensures |keysOf(l, d, p, r, f, a)| == 6
{
}

method TwinCompute(
  origin_jurisdiction: seq<char>,
  dest_jurisdiction: seq<char>,
  ebl_usage: seq<char>,
  doc_set_scope: seq<char>,
  ebl_platform: seq<char>,
  api_readiness: seq<char>,
  rule_basis: seq<char>,
  finance_mode: seq<char>,
  tbml_controls: seq<char>,
  party_screening: seq<char>
) returns (o: Out)
  requires true
  ensures o.legality_score == round1(legalityPct(origin_jurisdiction, dest_jurisdiction)) // SPEC S1
  ensures o.digitisation_score == round1(digitisationPct(ebl_usage, doc_set_scope)) // SPEC S2
  ensures o.platform_score == round1(platformPct(ebl_platform, api_readiness)) // SPEC S3
  ensures o.rules_score == round1(rulesPct(rule_basis)) // SPEC S4
  ensures o.financing_score == round1(financingPct(finance_mode)) // SPEC S5
  ensures o.aml_score == round1(amlPct(tbml_controls, party_screening)) // SPEC S6
  ensures 0.0 <= o.legality_score <= 100.0 // SPEC S1-range
  ensures 0.0 <= o.digitisation_score <= 100.0 // SPEC S2-range
  ensures 0.0 <= o.platform_score <= 100.0 // SPEC S3-range
  ensures 0.0 <= o.rules_score <= 100.0 // SPEC S4-range
  ensures 0.0 <= o.financing_score <= 100.0 // SPEC S5-range
  ensures 0.0 <= o.aml_score <= 100.0 // SPEC S6-range
  ensures o.overall_score == round1(o.legality_score * 0.25 + o.digitisation_score * 0.20 + o.platform_score * 0.15 + o.rules_score * 0.15 + o.financing_score * 0.15 + o.aml_score * 0.10) // SPEC S7
  ensures o.overall_grade == letter(o.overall_score) // SPEC S8
  ensures o.legality_grade == letter(legalityPct(origin_jurisdiction, dest_jurisdiction)) // SPEC S9
  ensures o.digitisation_grade == letter(digitisationPct(ebl_usage, doc_set_scope)) // SPEC S10
  ensures o.platform_grade == letter(platformPct(ebl_platform, api_readiness)) // SPEC S11
  ensures o.rules_grade == letter(rulesPct(rule_basis)) // SPEC S12
  ensures o.financing_grade == letter(financingPct(finance_mode)) // SPEC S13
  ensures o.aml_grade == letter(amlPct(tbml_controls, party_screening)) // SPEC S14
  ensures o.primary_recommendation == routeOf(rankKeys(keysOf(o.legality_score, o.digitisation_score, o.platform_score, o.rules_score, o.financing_score, o.aml_score))[0].name) // SPEC S15
  ensures o.secondary_recommendations == secondaryOf(tbml_controls, finance_mode, rankKeys(keysOf(o.legality_score, o.digitisation_score, o.platform_score, o.rules_score, o.financing_score, o.aml_score)), o.primary_recommendation) // SPEC S16
  ensures o.remediation_dimensions == remediationOf(o.legality_grade, o.digitisation_grade, o.platform_grade, o.rules_grade, o.financing_grade, o.aml_grade) // SPEC S17
  ensures o.corridor_flag == corridorOf(origin_jurisdiction, dest_jurisdiction) // SPEC S18
{
  reveal round1();
  OriginPtsBound(origin_jurisdiction);
  DestPtsBound(dest_jurisdiction);
  UsagePtsBound(ebl_usage);
  ScopePtsBound(doc_set_scope);
  PlatformPtsBound(ebl_platform);
  ApiPtsBound(api_readiness);
  RulePtsBound(rule_basis);
  FinancePtsBound(finance_mode);
  TbmlPtsBound(tbml_controls);
  ScreeningPtsBound(party_screening);

  var lraw := legalityPct(origin_jurisdiction, dest_jurisdiction);
  var draw := digitisationPct(ebl_usage, doc_set_scope);
  var praw := platformPct(ebl_platform, api_readiness);
  var rraw := rulesPct(rule_basis);
  var fraw := financingPct(finance_mode);
  var araw := amlPct(tbml_controls, party_screening);
  assert 0.0 <= lraw <= 100.0;
  assert 0.0 <= draw <= 100.0;
  assert 0.0 <= praw <= 100.0;
  assert 0.0 <= rraw <= 100.0;
  assert 0.0 <= fraw <= 100.0;
  assert 0.0 <= araw <= 100.0;

  var ls := round1(lraw);
  var ds := round1(draw);
  var ps := round1(praw);
  var rs := round1(rraw);
  var fs := round1(fraw);
  var ams := round1(araw);
  Round1Nonneg(lraw);
  Round1Le100(lraw);
  Round1Nonneg(draw);
  Round1Le100(draw);
  Round1Nonneg(praw);
  Round1Le100(praw);
  Round1Nonneg(rraw);
  Round1Le100(rraw);
  Round1Nonneg(fraw);
  Round1Le100(fraw);
  Round1Nonneg(araw);
  Round1Le100(araw);

  var lg := letter(lraw);
  var dg := letter(draw);
  var pg := letter(praw);
  var rg := letter(rraw);
  var fg := letter(fraw);
  var ag := letter(araw);

  var oraw := ls * 0.25 + ds * 0.20 + ps * 0.15 + rs * 0.15 + fs * 0.15 + ams * 0.10;
  var ov := round1(oraw);
  assert 0.0 <= oraw <= 100.0;
  Round1Nonneg(oraw);
  Round1Le100(oraw);
  var og := letter(ov);

  KeysLen(ls, ds, ps, rs, fs, ams);
  RankLen(keysOf(ls, ds, ps, rs, fs, ams));
  var ranked := rankKeys(keysOf(ls, ds, ps, rs, fs, ams));
  assert |ranked| == 6;
  var prim := routeOf(ranked[0].name);
  var seconds := secondaryOf(tbml_controls, finance_mode, ranked, prim);
  var rem := remediationOf(lg, dg, pg, rg, fg, ag);
  var cf := corridorOf(origin_jurisdiction, dest_jurisdiction);

  o := Out(ls, ds, ps, rs, fs, ams, ov, lg, dg, pg, rg, fg, ag, og, prim, seconds, rem, cf);
}

method AssertSpec(
  origin_jurisdiction: seq<char>,
  dest_jurisdiction: seq<char>,
  ebl_usage: seq<char>,
  doc_set_scope: seq<char>,
  ebl_platform: seq<char>,
  api_readiness: seq<char>,
  rule_basis: seq<char>,
  finance_mode: seq<char>,
  tbml_controls: seq<char>,
  party_screening: seq<char>
)
{
  var o := TwinCompute(origin_jurisdiction, dest_jurisdiction, ebl_usage, doc_set_scope, ebl_platform, api_readiness, rule_basis, finance_mode, tbml_controls, party_screening);
  assert o.legality_score == round1(legalityPct(origin_jurisdiction, dest_jurisdiction));
  assert o.digitisation_score == round1(digitisationPct(ebl_usage, doc_set_scope));
  assert o.platform_score == round1(platformPct(ebl_platform, api_readiness));
  assert o.rules_score == round1(rulesPct(rule_basis));
  assert o.financing_score == round1(financingPct(finance_mode));
  assert o.aml_score == round1(amlPct(tbml_controls, party_screening));
  assert 0.0 <= o.legality_score <= 100.0;
  assert 0.0 <= o.digitisation_score <= 100.0;
  assert 0.0 <= o.platform_score <= 100.0;
  assert 0.0 <= o.rules_score <= 100.0;
  assert 0.0 <= o.financing_score <= 100.0;
  assert 0.0 <= o.aml_score <= 100.0;
  assert o.overall_score == round1(o.legality_score * 0.25 + o.digitisation_score * 0.20 + o.platform_score * 0.15 + o.rules_score * 0.15 + o.financing_score * 0.15 + o.aml_score * 0.10);
  assert o.overall_grade == letter(o.overall_score);
  assert o.legality_grade == letter(legalityPct(origin_jurisdiction, dest_jurisdiction));
  assert o.digitisation_grade == letter(digitisationPct(ebl_usage, doc_set_scope));
  assert o.platform_grade == letter(platformPct(ebl_platform, api_readiness));
  assert o.rules_grade == letter(rulesPct(rule_basis));
  assert o.financing_grade == letter(financingPct(finance_mode));
  assert o.aml_grade == letter(amlPct(tbml_controls, party_screening));
  assert o.primary_recommendation == routeOf(rankKeys(keysOf(o.legality_score, o.digitisation_score, o.platform_score, o.rules_score, o.financing_score, o.aml_score))[0].name);
  assert o.secondary_recommendations == secondaryOf(tbml_controls, finance_mode, rankKeys(keysOf(o.legality_score, o.digitisation_score, o.platform_score, o.rules_score, o.financing_score, o.aml_score)), o.primary_recommendation);
  assert o.remediation_dimensions == remediationOf(o.legality_grade, o.digitisation_grade, o.platform_grade, o.rules_grade, o.financing_grade, o.aml_grade);
  assert o.corridor_flag == corridorOf(origin_jurisdiction, dest_jurisdiction);
}

// ---- raw tagged input ----

datatype Slot = Missing | Text(s: seq<char>) | Primitive | Other

// A non-string primitive matches no table entry and no strict comparison, like the empty text.
function answer(v: Slot, fallback: seq<char>): seq<char>
{
  if v.Missing? then fallback else if v.Text? then v.s else ""
}

predicate Unmodelled(v: Slot)
{
  v.Other? || (v.Text? && v.s in {"constructor", "__proto__", "toString", "valueOf", "hasOwnProperty", "isPrototypeOf", "propertyIsEnumerable", "toLocaleString", "__defineGetter__", "__defineSetter__", "__lookupGetter__", "__lookupSetter__"})
}

predicate Outside(a: seq<Slot>)
{
  |a| != 10 || exists i :: 0 <= i < |a| && Unmodelled(a[i])
}

method TwinComputeFull(a: seq<Slot>) returns (o: Out)
  requires |a| == 10
{
  o := TwinCompute(answer(a[0], "aligned"), answer(a[1], "aligned"), answer(a[2], "pilot"), answer(a[3], "bl-only"), answer(a[4], "none"),
    answer(a[5], "none"), answer(a[6], "paper-UCP600"), answer(a[7], "none"), answer(a[8], "thin"), answer(a[9], "manual"));
}

function gradeFor(o: Out, dimension: seq<char>): seq<char>
{
  if dimension == "legality" then o.legality_grade
  else if dimension == "digitisation" then o.digitisation_grade
  else if dimension == "platform" then o.platform_grade
  else if dimension == "rules" then o.rules_grade
  else if dimension == "financing" then o.financing_grade
  else o.aml_grade
}

function actionFor(dimension: seq<char>): seq<char>
{
  if dimension == "legality" then "Verify corridor MLETR adoption status (UNCITRAL table). Consider an MLETR-adopted governing-law choice — run dtc-ebl-enforceability."
  else if dimension == "digitisation" then "Upgrade from paper/single B/L to a DCSA-aligned interoperable eBL platform covering the full document set — run dtc-doc-integrity."
  else if dimension == "platform" then "Integrate a DCSA API/KTDDE-compliant eBL platform with interoperable routing — run dtc-ebl-enforceability."
  else if dimension == "rules" then "Switch from paper UCP 600 to eUCP v2.1 or URDTT v1.0; confirm electronic-record requirements with your bank — run dtc-digital-lc."
  else if dimension == "financing" then "Align financing mode with LC/eUCP or SCF rails that accept eBL as collateral — run dtc-trade-finance."
  else "Strengthen TBML controls and party screening (LEI + OFAC + UBO) — run dtc-counterparty-aml."
}
