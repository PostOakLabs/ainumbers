// art-660-compile-nav-error-evidence-pack — strengthened Dafny model.
// Pure citation-bundle kernel: cites nav_ref (art-373) and materiality_ref (art-374)
// plus optional supplementary_receipts, echoes materiality_ref.output_payload verbatim.

datatype CitedReceipt = CitedReceipt(role: string, tool_id: string, execution_hash: string)
datatype RawSupp = RawSupp(is_obj: bool, role: string, tool_id: string, execution_hash: string)
datatype NotProvenEntry = NotProvenEntry(item: string, detail: string)

datatype Input = Input(
  fund_id: string,
  detection_date: string,
  has_nav_ref: bool,
  nav_ref_hash: string,
  nav_ref_tool_id: string,
  has_mat_ref: bool,
  mat_ref_hash: string,
  mat_ref_tool_id: string,
  has_mat_payload: bool,
  mat_verdict_is_str: bool,
  mat_verdict: string,
  supplementary: seq<RawSupp>
)

datatype Output = Output(
  fund_id: string,
  detection_date: string,
  structural_error: string,
  has_mat_verdict: bool,
  materiality_verdict: string,
  cited_receipts: seq<CitedReceipt>,
  warnings: seq<string>,
  notif_min_weeks: int,
  notif_max_weeks: int,
  notif_basis: string,
  not_proven: seq<NotProvenEntry>,
  fence: string,
  regulatory_framework: string
)

const CANON_NAV_TOOL: string := "art-373-recompute-fund-nav"
const CANON_MAT_TOOL: string := "art-374-test-nav-error-materiality"
const NOTIF_BASIS: string := "CSSF Circular 24/856 point 158 (no-compensation case); informative citation only, not a computed deadline."
const FENCE: string := "This pack CITES the supplied nav_ref/materiality_ref receipts (execution_hash + tool_id) and ECHOES the materiality verdict/error/policy fields verbatim from the caller-supplied materiality_ref.output_payload; it performs zero NAV recomputation and zero materiality-threshold arithmetic of its own, and it makes no claim of CSSF Circular 24/856 compliance -- informative citation only."
const REGULATORY_FRAMEWORK: string := "CSSF Circular 24/856 (Luxembourg, \"Protection of investors in case of an NAV calculation error, an instance of non-compliance with the investment rules and other errors at UCI level\", in force from 1 January 2025) and its Version 1 FAQ (24 December 2024) are cited as informative context for this disclosure bundle's shape (see research/clause-snapshots/CSSF24-856-NAV-error-2026-08-27.excerpt.md and CSSF24-856-FAQ-2026-08-27.excerpt.md); this kernel makes no compliance claim under either."

const NOT_PROVEN_0_ITEM: string := "Underlying receipt re-verification"
const NOT_PROVEN_0_DETAIL: string := "This kernel cites the supplied nav_ref/materiality_ref execution_hash + tool_id pairs; it does not re-run art-373's NAV recomputation arithmetic or re-derive art-374's materiality verdict. See CSSF24-856-NAV-error-2026-08-27.excerpt.md E1/E2."
const NOT_PROVEN_1_ITEM: string := "Materiality verdict authenticity"
const NOT_PROVEN_1_DETAIL: string := "materiality_verdict, error and declared_policy/industry_convention fields are copied VERBATIM from the caller-supplied materiality_ref.output_payload. This kernel does not verify that the supplied output_payload actually corresponds to the cited execution_hash, and performs zero materiality-threshold arithmetic of its own (art-374 owns that computation)."
const NOT_PROVEN_2_ITEM: string := "CSSF 24/856 compliance / regulatory filing"
const NOT_PROVEN_2_DETAIL: string := "This bundle cites prior receipts' verdicts and caller-asserted correction/notification facts; it is not a regulatory filing, not a determination that a NAV error legally occurred under Circular CSSF 24/856, and not evidence the declared inputs were accurate. Never a compliance attestation."
const NOT_PROVEN_3_ITEM: string := "Correction/compensation/notification execution"
const NOT_PROVEN_3_DETAIL: string := "affected_period, correction and notification fields are caller-supplied and asserted. This kernel performs no verification that compensation was actually paid, that a notification was actually filed with the CSSF, or that the declared correction method was correctly applied (CSSF24-856-NAV-error-2026-08-27.excerpt.md E3-E7)."

function ExpectedNotProven(): seq<NotProvenEntry>
{
  [
    NotProvenEntry(NOT_PROVEN_0_ITEM, NOT_PROVEN_0_DETAIL),
    NotProvenEntry(NOT_PROVEN_1_ITEM, NOT_PROVEN_1_DETAIL),
    NotProvenEntry(NOT_PROVEN_2_ITEM, NOT_PROVEN_2_DETAIL),
    NotProvenEntry(NOT_PROVEN_3_ITEM, NOT_PROVEN_3_DETAIL)
  ]
}

function FilterSupp(rs: seq<RawSupp>): seq<CitedReceipt>
{
  if |rs| == 0 then []
  else
    var head := if rs[0].is_obj && rs[0].execution_hash != "" then
      [CitedReceipt(if rs[0].role == "" then "supplementary" else rs[0].role, rs[0].tool_id, rs[0].execution_hash)]
    else [];
    head + FilterSupp(rs[1..])
}

function ExpectedErr(inp: Input): string
{
  if inp.fund_id == "" then "fund_id is required."
  else if inp.detection_date == "" then "detection_date is required."
  else if !inp.has_nav_ref then "nav_ref.execution_hash is required (cite the art-373-recompute-fund-nav receipt)."
  else if !inp.has_mat_ref then "materiality_ref.execution_hash is required (cite the art-374-test-nav-error-materiality receipt)."
  else ""
}

function ExpectedCited(inp: Input): seq<CitedReceipt>
{
  (if inp.has_nav_ref then [CitedReceipt("nav_recompute", if inp.nav_ref_tool_id == "" then CANON_NAV_TOOL else inp.nav_ref_tool_id, inp.nav_ref_hash)] else []) +
  (if inp.has_mat_ref then [CitedReceipt("materiality_test", if inp.mat_ref_tool_id == "" then CANON_MAT_TOOL else inp.mat_ref_tool_id, inp.mat_ref_hash)] else []) +
  FilterSupp(inp.supplementary)
}

function ExpectedWarnings(inp: Input): seq<string>
{
  var err := ExpectedErr(inp);
  if err != "" then [err]
  else
    (if !(inp.has_mat_payload && inp.mat_verdict_is_str && inp.mat_verdict in {"MATERIAL", "IMMATERIAL", "INDETERMINATE"}) then ["materiality_ref.output_payload was not supplied; materiality_verdict/error/declared_policy could not be echoed."] else []) +
    (if |FilterSupp(inp.supplementary)| == 0 then ["no supplementary receipts (positions/pricing/prior-period NAV) were cited."] else [])
}

function {:opaque} ExpectedCitedCount(inp: Input): nat
{
  (if inp.has_nav_ref then 1 else 0) + (if inp.has_mat_ref then 1 else 0) + |FilterSupp(inp.supplementary)|
}

lemma FilterSuppAppend(a: seq<RawSupp>, b: RawSupp)
  ensures FilterSupp(a + [b]) == FilterSupp(a) + FilterSupp([b])
{
  if |a| == 0 {
    assert a + [b] == [b];
  } else {
    assert (a + [b])[0] == a[0];
    assert (a + [b])[1..] == a[1..] + [b];
    FilterSuppAppend(a[1..], b);
  }
}

method TwinCompute(inp: Input) returns (o: Output)
  ensures o.fund_id == inp.fund_id && o.detection_date == inp.detection_date
  ensures o.structural_error == ExpectedErr(inp)
  ensures o.has_mat_verdict <==> (ExpectedErr(inp) == "" && inp.has_mat_payload)
  ensures o.materiality_verdict == (if ExpectedErr(inp) == "" && inp.has_mat_payload then inp.mat_verdict else "")
  ensures o.cited_receipts == ExpectedCited(inp)
  ensures |o.cited_receipts| == ExpectedCitedCount(inp)
  ensures o.warnings == ExpectedWarnings(inp)
  ensures o.notif_min_weeks == 4 && o.notif_max_weeks == 8
  ensures o.notif_basis == "CSSF Circular 24/856 point 158 (no-compensation case); informative citation only, not a computed deadline."
  ensures |o.not_proven| == 4
  ensures o.not_proven[0] == NotProvenEntry("Underlying receipt re-verification", "This kernel cites the supplied nav_ref/materiality_ref execution_hash + tool_id pairs; it does not re-run art-373's NAV recomputation arithmetic or re-derive art-374's materiality verdict. See CSSF24-856-NAV-error-2026-08-27.excerpt.md E1/E2.")
  ensures o.not_proven[1] == NotProvenEntry("Materiality verdict authenticity", "materiality_verdict, error and declared_policy/industry_convention fields are copied VERBATIM from the caller-supplied materiality_ref.output_payload. This kernel does not verify that the supplied output_payload actually corresponds to the cited execution_hash, and performs zero materiality-threshold arithmetic of its own (art-374 owns that computation).")
  ensures o.not_proven[2] == NotProvenEntry("CSSF 24/856 compliance / regulatory filing", "This bundle cites prior receipts' verdicts and caller-asserted correction/notification facts; it is not a regulatory filing, not a determination that a NAV error legally occurred under Circular CSSF 24/856, and not evidence the declared inputs were accurate. Never a compliance attestation.")
  ensures o.not_proven[3] == NotProvenEntry("Correction/compensation/notification execution", "affected_period, correction and notification fields are caller-supplied and asserted. This kernel performs no verification that compensation was actually paid, that a notification was actually filed with the CSSF, or that the declared correction method was correctly applied (CSSF24-856-NAV-error-2026-08-27.excerpt.md E3-E7).")
  ensures o.fence == "This pack CITES the supplied nav_ref/materiality_ref receipts (execution_hash + tool_id) and ECHOES the materiality verdict/error/policy fields verbatim from the caller-supplied materiality_ref.output_payload; it performs zero NAV recomputation and zero materiality-threshold arithmetic of its own, and it makes no claim of CSSF Circular 24/856 compliance -- informative citation only."
  ensures o.regulatory_framework == "CSSF Circular 24/856 (Luxembourg, \"Protection of investors in case of an NAV calculation error, an instance of non-compliance with the investment rules and other errors at UCI level\", in force from 1 January 2025) and its Version 1 FAQ (24 December 2024) are cited as informative context for this disclosure bundle's shape (see research/clause-snapshots/CSSF24-856-NAV-error-2026-08-27.excerpt.md and CSSF24-856-FAQ-2026-08-27.excerpt.md); this kernel makes no compliance claim under either."
{
  reveal ExpectedCitedCount();

  var err := "";
  if inp.fund_id == "" {
    err := "fund_id is required.";
  } else if inp.detection_date == "" {
    err := "detection_date is required.";
  } else if !inp.has_nav_ref {
    err := "nav_ref.execution_hash is required (cite the art-373-recompute-fund-nav receipt).";
  } else if !inp.has_mat_ref {
    err := "materiality_ref.execution_hash is required (cite the art-374-test-nav-error-materiality receipt).";
  }

  var supp: seq<CitedReceipt> := [];
  var i := 0;
  while i < |inp.supplementary|
    invariant 0 <= i <= |inp.supplementary|
    invariant supp == FilterSupp(inp.supplementary[..i])
  {
    var item := inp.supplementary[i];
    FilterSuppAppend(inp.supplementary[..i], item);
    assert inp.supplementary[..i+1] == inp.supplementary[..i] + [item];
    if item.is_obj && item.execution_hash != "" {
      var role := if item.role == "" then "supplementary" else item.role;
      supp := supp + [CitedReceipt(role, item.tool_id, item.execution_hash)];
    }
    i := i + 1;
  }
  assert inp.supplementary[..|inp.supplementary|] == inp.supplementary;
  assert supp == FilterSupp(inp.supplementary);

  var cited: seq<CitedReceipt> := [];
  if inp.has_nav_ref {
    var nTool := if inp.nav_ref_tool_id == "" then CANON_NAV_TOOL else inp.nav_ref_tool_id;
    cited := cited + [CitedReceipt("nav_recompute", nTool, inp.nav_ref_hash)];
  }
  var c1 := if inp.has_nav_ref then [CitedReceipt("nav_recompute", if inp.nav_ref_tool_id == "" then CANON_NAV_TOOL else inp.nav_ref_tool_id, inp.nav_ref_hash)] else [];
  assert cited == c1;
  if inp.has_mat_ref {
    var mTool := if inp.mat_ref_tool_id == "" then CANON_MAT_TOOL else inp.mat_ref_tool_id;
    cited := cited + [CitedReceipt("materiality_test", mTool, inp.mat_ref_hash)];
  }
  var c2 := c1 + (if inp.has_mat_ref then [CitedReceipt("materiality_test", if inp.mat_ref_tool_id == "" then CANON_MAT_TOOL else inp.mat_ref_tool_id, inp.mat_ref_hash)] else []);
  assert cited == c2;
  cited := cited + supp;
  assert cited == ExpectedCited(inp);

  var hasVerd := err == "" && inp.has_mat_payload;
  var verd := if hasVerd then inp.mat_verdict else "";

  var warns: seq<string> := [];
  if err != "" {
    warns := [err];
  } else {
    if !(hasVerd && inp.mat_verdict_is_str && verd in {"MATERIAL", "IMMATERIAL", "INDETERMINATE"}) {
      warns := warns + ["materiality_ref.output_payload was not supplied; materiality_verdict/error/declared_policy could not be echoed."];
    }
    var w1 := if !(hasVerd && inp.mat_verdict_is_str && verd in {"MATERIAL", "IMMATERIAL", "INDETERMINATE"}) then ["materiality_ref.output_payload was not supplied; materiality_verdict/error/declared_policy could not be echoed."] else [];
    assert warns == w1;
    if |supp| == 0 {
      warns := warns + ["no supplementary receipts (positions/pricing/prior-period NAV) were cited."];
    }
    assert warns == ExpectedWarnings(inp);
  }

  var np := [
    NotProvenEntry(NOT_PROVEN_0_ITEM, NOT_PROVEN_0_DETAIL),
    NotProvenEntry(NOT_PROVEN_1_ITEM, NOT_PROVEN_1_DETAIL),
    NotProvenEntry(NOT_PROVEN_2_ITEM, NOT_PROVEN_2_DETAIL),
    NotProvenEntry(NOT_PROVEN_3_ITEM, NOT_PROVEN_3_DETAIL)
  ];

  o := Output(inp.fund_id, inp.detection_date, err, hasVerd, verd, cited, warns, 4, 8, NOTIF_BASIS, np, FENCE, REGULATORY_FRAMEWORK);
}

method TwinComputeFull(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
  assert o.structural_error == ExpectedErr(inp);
  assert o.cited_receipts == ExpectedCited(inp);
  assert o.warnings == ExpectedWarnings(inp);
  assert o.notif_min_weeks == 4 && o.notif_max_weeks == 8;
  assert o.notif_basis == NOTIF_BASIS;
  assert o.not_proven == ExpectedNotProven();
  assert o.fence == FENCE;
  assert o.regulatory_framework == REGULATORY_FRAMEWORK;
  assert |o.cited_receipts| == ExpectedCitedCount(inp);
}

lemma WitnessCitedCountComplete()
  ensures ExpectedCitedCount(Input("f", "2026-01-01", true, "h1", "", true, "h2", "", true, true, "MATERIAL", [RawSupp(true, "pos", "t", "h3")])) == 3
{
  reveal ExpectedCitedCount();
}

lemma WitnessCitedCountMissing()
  ensures ExpectedCitedCount(Input("f", "2026-01-01", false, "", "", true, "h2", "", false, false, "", [])) == 1
{
  reveal ExpectedCitedCount();
}
