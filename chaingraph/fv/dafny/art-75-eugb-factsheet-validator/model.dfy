// EU Green Bond (EuGB) factsheet and allocation report validator model over exact rationals.
// Models compute(pp) output_payload fields including Annex I gap detection,
// use-of-proceeds Taxonomy alignment, conformance scoring and grading,
// reference metadata, and fixed note text.

datatype ExtNum =
  | ENFinite(v: real)
  | ENPosInf
  | ENNegInf
  | ENNaN

datatype NumInput =
  | NFinite(v: real)
  | NPosInf
  | NNegInf
  | NNaN
  | NMissing
  | NNull

datatype StrInput =
  | SStr(s: seq<char>)
  | SMissing
  | SNull

datatype RawFactItem = RawFactItem(
  section: seq<char>,
  status: StrInput
)

datatype RawProceeds = RawProceeds(
  amount: NumInput,
  alignment_verdict: StrInput
)

datatype Gap = Gap(
  section: seq<char>,
  status: seq<char>
)

datatype Reference = Reference(
  regulation: seq<char>,
  annex_i_source: seq<char>,
  annex_ii_source: seq<char>,
  reviewer_rts: seq<char>
)

datatype Out = Out(
  conformance_grade: seq<char>,
  conformance_score: int,
  annex_i_gaps: seq<Gap>,
  annex_i_complete: bool,
  annex_ii_status: seq<char>,
  proceeds_aligned_pct: ExtNum,
  proceeds_threshold_pct: real,
  proceeds_threshold_met: bool,
  label_ready: bool,
  external_reviewer_status: seq<char>,
  total_proceeds: ExtNum,
  aligned_proceeds: ExtNum,
  reference: Reference,
  note: seq<char>
)

const PROCEEDS_THRESHOLD: real := 100.0
const REF_REG: seq<char> := "EuGB Reg. (EU) 2023/2631 — applies since 21 Dec 2024"
const REF_ANNEX_I: seq<char> := "EuGB Reg. Annex I — factsheet template"
const REF_ANNEX_II: seq<char> := "EuGB Reg. Annex II — allocation report template"
const REF_RTS: seq<char> := "External-reviewer RTS: Delegated Reg. 12 Mar 2026 — verify applicability date"
const NOTE_TEXT: seq<char> := "DECISION-SUPPORT DRAFT — not a reviewer attestation or official EuGB label approval. 100% Taxonomy-alignment of use-of-proceeds required for the EuGB label (EuGB Reg. Art 4). Annex I/II gap analysis is indicative; verify against current EuGB Reg. 2023/2631 template versions. External review appointment required before label use."

function AnnexISections(): seq<seq<char>>
{
  [
    "issuer_name_and_description",
    "bond_name_and_isin",
    "use_of_proceeds",
    "environmental_objective",
    "eligible_green_assets",
    "taxonomy_alignment_evidence",
    "external_review_information",
    "reporting_commitments"
  ]
}

function Round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function ExtRound2(a: ExtNum): ExtNum
{
  match a {
    case ENFinite(v) => ENFinite(Round2(v))
    case _ => a
  }
}

function ExtAdd(a: ExtNum, b: ExtNum): ExtNum
{
  match a {
    case ENNaN => ENNaN
    case ENPosInf => (match b {
      case ENNaN => ENNaN
      case ENNegInf => ENNaN
      case _ => ENPosInf
    })
    case ENNegInf => (match b {
      case ENNaN => ENNaN
      case ENPosInf => ENNaN
      case _ => ENNegInf
    })
    case ENFinite(x) => (match b {
      case ENFinite(y) => ENFinite(x + y)
      case _ => b
    })
  }
}

function ExtPos(a: ExtNum): bool
{
  match a {
    case ENFinite(x) => x > 0.0
    case ENPosInf => true
    case _ => false
  }
}

function ExtGeqReal(a: ExtNum, r: real): bool
{
  match a {
    case ENFinite(x) => x >= r
    case ENPosInf => true
    case _ => false
  }
}

function ToProceedsNum(x: NumInput): ExtNum
{
  match x {
    case NFinite(v) => ENFinite(v)
    case NPosInf => ENPosInf
    case NNegInf => ENNegInf
    case NNaN => ENNaN
    case NMissing => ENFinite(0.0)
    case NNull => ENFinite(0.0)
  }
}

function CalcAlignedPct(aligned: ExtNum, total: ExtNum): ExtNum
{
  if !ExtPos(total) then ENFinite(0.0)
  else match total {
    case ENPosInf => (match aligned {
      case ENFinite(_) => ENFinite(0.0)
      case _ => ENNaN
    })
    case ENFinite(t) => (match aligned {
      case ENFinite(a) => if t > 0.0 then ENFinite(Round2((a / t) * 100.0)) else ENFinite(0.0)
      case ENPosInf => ENPosInf
      case ENNegInf => ENNegInf
      case ENNaN => ENNaN
    })
    case _ => ENFinite(0.0)
  }
}

function StartsWithAligned(x: StrInput): bool
{
  match x {
    case SStr(s) => |s| >= 7 && s[..7] == "ALIGNED"
    case _ => false
  }
}

function ResolveStr(x: StrInput, dflt: seq<char>): seq<char>
{
  match x {
    case SMissing => dflt
    case SNull => "null"
    case SStr(s) => s
  }
}

function LookupSectionStatus(items: seq<RawFactItem>, sec: seq<char>, i: int): seq<char>
  decreases i + 1
{
  if i < 0 || i >= |items| then "missing"
  else if items[i].section == sec then
    match items[i].status {
      case SStr(s) => s
      case _ => "missing"
    }
  else LookupSectionStatus(items, sec, i - 1)
}

function GapsForSections(secs: seq<seq<char>>, items: seq<RawFactItem>): seq<Gap>
  decreases |secs|
{
  if |secs| == 0 then []
  else
    var st := LookupSectionStatus(items, secs[0], |items| - 1);
    (if st != "complete" then [Gap(secs[0], st)] else []) + GapsForSections(secs[1..], items)
}

function {:opaque} ExpectedGaps(items: seq<RawFactItem>): seq<Gap>
{
  GapsForSections(AnnexISections(), items)
}

function {:opaque} TotalProceeds(ps: seq<RawProceeds>): ExtNum
  decreases |ps|
{
  if |ps| == 0 then ENFinite(0.0)
  else ExtAdd(TotalProceeds(ps[..|ps| - 1]), ToProceedsNum(ps[|ps| - 1].amount))
}

function {:opaque} AlignedProceedsRaw(ps: seq<RawProceeds>): ExtNum
  decreases |ps|
{
  if |ps| == 0 then ENFinite(0.0)
  else if StartsWithAligned(ps[|ps| - 1].alignment_verdict) then
    ExtAdd(AlignedProceedsRaw(ps[..|ps| - 1]), ToProceedsNum(ps[|ps| - 1].amount))
  else AlignedProceedsRaw(ps[..|ps| - 1])
}

method TwinCompute(
  factsheet: seq<RawFactItem>,
  use_of_proceeds: seq<RawProceeds>,
  allocation_report_in: StrInput,
  external_reviewer_in: StrInput
) returns (o: Out)
  ensures o.annex_i_gaps == ExpectedGaps(factsheet)
  ensures o.annex_i_complete == (|o.annex_i_gaps| == 0)
  ensures o.annex_ii_status == ResolveStr(allocation_report_in, "missing")
  ensures o.external_reviewer_status == ResolveStr(external_reviewer_in, "none")
  ensures o.total_proceeds == TotalProceeds(use_of_proceeds)
  ensures o.aligned_proceeds == ExtRound2(AlignedProceedsRaw(use_of_proceeds))
  ensures o.proceeds_aligned_pct == CalcAlignedPct(AlignedProceedsRaw(use_of_proceeds), o.total_proceeds)
  ensures o.proceeds_threshold_pct == PROCEEDS_THRESHOLD
  ensures o.proceeds_threshold_met == ExtGeqReal(o.proceeds_aligned_pct, PROCEEDS_THRESHOLD)
  ensures o.label_ready == (o.annex_i_complete && o.proceeds_threshold_met && o.annex_ii_status == "complete" && o.external_reviewer_status == "appointed")
  ensures o.conformance_score == (if o.annex_i_complete then 30 else if |o.annex_i_gaps| <= 2 then 15 else 0) + (if o.proceeds_threshold_met then 40 else if ExtGeqReal(o.proceeds_aligned_pct, 85.0) then 20 else 0) + (if o.annex_ii_status == "complete" then 20 else if o.annex_ii_status == "partial" then 10 else 0) + (if o.external_reviewer_status == "appointed" then 10 else if o.external_reviewer_status == "pending" then 5 else 0)
  ensures o.conformance_grade == (if o.conformance_score >= 85 then "A" else if o.conformance_score >= 70 then "B" else if o.conformance_score >= 55 then "C" else if o.conformance_score >= 40 then "D" else "F")
  ensures o.reference == Reference(REF_REG, REF_ANNEX_I, REF_ANNEX_II, REF_RTS)
  ensures o.note == NOTE_TEXT
{
  var gaps := GapsForSections(AnnexISections(), factsheet);
  assert gaps == ExpectedGaps(factsheet) by { reveal ExpectedGaps; }
  var annexIComplete := |gaps| == 0;

  var total := ENFinite(0.0);
  var aligned := ENFinite(0.0);
  assert total == TotalProceeds(use_of_proceeds[..0]) by { reveal TotalProceeds; }
  assert aligned == AlignedProceedsRaw(use_of_proceeds[..0]) by { reveal AlignedProceedsRaw; }
  var i := 0;
  while i < |use_of_proceeds|
    invariant 0 <= i <= |use_of_proceeds|
    invariant total == TotalProceeds(use_of_proceeds[..i])
    invariant aligned == AlignedProceedsRaw(use_of_proceeds[..i])
  {
    reveal TotalProceeds, AlignedProceedsRaw;
    assert use_of_proceeds[..i + 1][..i] == use_of_proceeds[..i];
    assert use_of_proceeds[..i + 1][i] == use_of_proceeds[i];
    var amt := ToProceedsNum(use_of_proceeds[i].amount);
    total := ExtAdd(total, amt);
    if StartsWithAligned(use_of_proceeds[i].alignment_verdict) {
      aligned := ExtAdd(aligned, amt);
    }
    i := i + 1;
  }
  assert use_of_proceeds[..|use_of_proceeds|] == use_of_proceeds;

  var pct := CalcAlignedPct(aligned, total);
  var met := ExtGeqReal(pct, PROCEEDS_THRESHOLD);
  var annexII := ResolveStr(allocation_report_in, "missing");
  var reviewer := ResolveStr(external_reviewer_in, "none");
  var reviewerReady := reviewer == "appointed";
  var labelReady := annexIComplete && met && annexII == "complete" && reviewerReady;

  var s1 := if annexIComplete then 30 else if |gaps| <= 2 then 15 else 0;
  var s2 := if met then 40 else if ExtGeqReal(pct, 85.0) then 20 else 0;
  var s3 := if annexII == "complete" then 20 else if annexII == "partial" then 10 else 0;
  var s4 := if reviewerReady then 10 else if reviewer == "pending" then 5 else 0;
  var score := s1 + s2 + s3 + s4;
  var grade := if score >= 85 then "A" else if score >= 70 then "B" else if score >= 55 then "C" else if score >= 40 then "D" else "F";

  o := Out(
    grade,
    score,
    gaps,
    annexIComplete,
    annexII,
    pct,
    PROCEEDS_THRESHOLD,
    met,
    labelReady,
    reviewer,
    total,
    ExtRound2(aligned),
    Reference(REF_REG, REF_ANNEX_I, REF_ANNEX_II, REF_RTS),
    NOTE_TEXT
  );
}

method TwinComputeFull(
  factsheet: seq<RawFactItem>,
  use_of_proceeds: seq<RawProceeds>,
  allocation_report_in: StrInput,
  external_reviewer_in: StrInput
) returns (o: Out)
{
  o := TwinCompute(factsheet, use_of_proceeds, allocation_report_in, external_reviewer_in);
}

method AssertSpec(
  factsheet: seq<RawFactItem>,
  use_of_proceeds: seq<RawProceeds>,
  allocation_report_in: StrInput,
  external_reviewer_in: StrInput
)
{
  var o := TwinCompute(factsheet, use_of_proceeds, allocation_report_in, external_reviewer_in);
  assert o.annex_i_gaps == ExpectedGaps(factsheet);
  assert o.annex_i_complete == (|o.annex_i_gaps| == 0);
  assert o.annex_ii_status == ResolveStr(allocation_report_in, "missing");
  assert o.external_reviewer_status == ResolveStr(external_reviewer_in, "none");
  assert o.total_proceeds == TotalProceeds(use_of_proceeds);
  assert o.aligned_proceeds == ExtRound2(AlignedProceedsRaw(use_of_proceeds));
  assert o.proceeds_aligned_pct == CalcAlignedPct(AlignedProceedsRaw(use_of_proceeds), o.total_proceeds);
  assert o.proceeds_threshold_pct == PROCEEDS_THRESHOLD;
  assert o.proceeds_threshold_met == ExtGeqReal(o.proceeds_aligned_pct, PROCEEDS_THRESHOLD);
  assert o.label_ready == (o.annex_i_complete && o.proceeds_threshold_met && o.annex_ii_status == "complete" && o.external_reviewer_status == "appointed");
  assert o.conformance_score == (if o.annex_i_complete then 30 else if |o.annex_i_gaps| <= 2 then 15 else 0) + (if o.proceeds_threshold_met then 40 else if ExtGeqReal(o.proceeds_aligned_pct, 85.0) then 20 else 0) + (if o.annex_ii_status == "complete" then 20 else if o.annex_ii_status == "partial" then 10 else 0) + (if o.external_reviewer_status == "appointed" then 10 else if o.external_reviewer_status == "pending" then 5 else 0);
  assert o.conformance_grade == (if o.conformance_score >= 85 then "A" else if o.conformance_score >= 70 then "B" else if o.conformance_score >= 55 then "C" else if o.conformance_score >= 40 then "D" else "F");
  assert o.reference == Reference(REF_REG, REF_ANNEX_I, REF_ANNEX_II, REF_RTS);
  assert o.note == NOTE_TEXT;
}

lemma WitnessDefaultInputs()
  ensures |ExpectedGaps([])| == 8
  ensures TotalProceeds([]) == ENFinite(0.0)
  ensures AlignedProceedsRaw([]) == ENFinite(0.0)
{
  reveal ExpectedGaps, TotalProceeds, AlignedProceedsRaw;
}

lemma WitnessAlignedProceeds()
  ensures var ps := [RawProceeds(NFinite(100.0), SStr("ALIGNED_SUBSTANTIAL")), RawProceeds(NFinite(50.0), SStr("NOT_ALIGNED"))];
          TotalProceeds(ps) == ENFinite(150.0) &&
          AlignedProceedsRaw(ps) == ENFinite(100.0) &&
          CalcAlignedPct(ENFinite(100.0), ENFinite(150.0)) == ENFinite(66.67)
{
  reveal TotalProceeds, AlignedProceedsRaw;
  var p1 := RawProceeds(NFinite(100.0), SStr("ALIGNED_SUBSTANTIAL"));
  var p2 := RawProceeds(NFinite(50.0), SStr("NOT_ALIGNED"));
  var ps := [p1, p2];
  assert [p1][..0] == [];
  assert ps[..1] == [p1];
  assert TotalProceeds([p1]) == ENFinite(100.0);
  assert StartsWithAligned(p1.alignment_verdict);
  assert "NOT_ALIGNED"[0] != "ALIGNED"[0];
  assert !StartsWithAligned(p2.alignment_verdict);
  assert AlignedProceedsRaw([p1]) == ENFinite(100.0);
  assert ((100.0 / 150.0) * 100.0 * 100.0 + 0.5).Floor == 6667;
}
