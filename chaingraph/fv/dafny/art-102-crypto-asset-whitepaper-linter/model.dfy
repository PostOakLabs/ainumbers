// Target: art-102-crypto-asset-whitepaper-linter
// WorkBuddy HY4 Dafny modelling round, 2026-12-14.
//
// Exact model of compute(pp)'s output_payload. The kernel has NO arithmetic at
// all: counts are exact integers, everything else is text or boolean, so no
// float type appears anywhere. No assume, no axioms, no verify false.
//
// SCOPE. TwinComputeFull takes the raw JSON shape as tagged slots (isStr /
// text / missing) plus one Entry record per element of annex_i_sections. It
// applies the kernel's destructuring defaults, performs the last-write-wins
// sectionMap build, the Annex I gap filter, the iXBRL / ESMA-MiCA tests and
// the grade ladder itself, then calls TwinCompute with the decided values.
// TwinCompute assembles output_payload and pins every field with an S-clause;
// TwinComputeFull re-derives every field from the raw slots with an F-clause.
// The driver only observes typeof / nullishness and converts JSON into Dafny
// values; it makes no decision.
//
// Left out: compliance_flags (outside output_payload), buildArtifact,
// execution_hash, meta and the envelope fields. crypto_asset_type is
// destructured by the kernel but never read, so it is not modelled. A truthy
// non-string taxonomy_version makes the kernel throw at `.includes`; that case
// is out of scope and the driver tags it isStr=false, yielding false here.

datatype Entry = Entry(
  sectionIsStr: bool,
  section: seq<char>,
  statusIsStr: bool,
  status: seq<char>
)

datatype RawIn = RawIn(
  sections: seq<Entry>,
  sectionsMissing: bool,
  formatIsStr: bool, format: seq<char>, formatMissing: bool,
  taxIsStr: bool, tax: seq<char>, taxMissing: bool
)

datatype Out = Out(
  conformance_grade: seq<char>,
  sections_checked: int,
  annex_i_gaps: seq<seq<char>>,
  ixbrl_valid: bool,
  taxonomy_conformant: bool,
  taxonomy_note: seq<char>,
  reference_version: seq<char>,
  note: seq<char>
)

const REQUIRED_SECTIONS: seq<seq<char>> := [
  "identity-of-offeror",
  "description-of-project",
  "description-of-crypto-asset",
  "rights-obligations",
  "technology",
  "risks",
  "principal-adverse-impacts",
  "conflicts-of-interest",
  "fees-and-charges",
  "regulatory-status"
]

const TAXONOMY_NOTE: seq<char> := "ITS (EU) 2024/2984 mandates iXBRL format + ESMA MiCA taxonomy. Verify current taxonomy version at ESMA portal."
const REFERENCE_VERSION: seq<char> := "2026-06"
const NOTE: seq<char> := "Art 6/8 + Annex I MiCA Reg. (EU) 2023/1114. ITS (EU) 2024/2984. Decision-support draft."

// ---- kernel primitives ----

// JS String.prototype.includes: case-sensitive substring containment.
function {:fuel 300} Contains(hay: seq<char>, needle: seq<char>): bool
  requires 0 < |needle|
  decreases |hay|
{
  if |hay| < |needle| then false
  else if hay[..|needle|] == needle then true
  else Contains(hay[1..], needle)
}

// format === 'ixbrl' is a strict equality; a non-string can never match.
function IxbrlValid(isStr: bool, s: seq<char>): bool
{
  isStr && s == "ixbrl"
}

// !!(taxonomy_version && taxonomy_version.includes('ESMA-MiCA'))
function TaxConformant(isStr: bool, s: seq<char>): bool
{
  isStr && Contains(s, "ESMA-MiCA")
}

// sectionMap[sec] is written by the LAST eligible entry for sec. The status
// is 'complete' only when that last write is the exact string "complete";
// that is precisely the kernel's `!status || status !== 'complete'` filter.
function {:fuel 300} IsComplete(sections: seq<Entry>, sec: seq<char>): bool
  decreases |sections|
{
  if |sections| == 0 then false
  else if sections[|sections| - 1].sectionIsStr && sections[|sections| - 1].section == sec then
    sections[|sections| - 1].statusIsStr && sections[|sections| - 1].status == "complete"
  else
    IsComplete(sections[..|sections| - 1], sec)
}

function {:fuel 300} FilterGaps(reqs: seq<seq<char>>, sections: seq<Entry>): seq<seq<char>>
  decreases |reqs|
{
  if |reqs| == 0 then []
  else
    var rest := FilterGaps(reqs[1..], sections);
    if IsComplete(sections, reqs[0]) then rest else [reqs[0]] + rest
}

function Gaps(sections: seq<Entry>): seq<seq<char>>
{
  FilterGaps(REQUIRED_SECTIONS, sections)
}

// The five-way grade ladder, copied branch-for-branch from the kernel.
function Grade(noSections: bool, gapCount: int, ixbrlValid: bool, taxConformant: bool): seq<char>
{
  if !noSections && gapCount == 0 && ixbrlValid && taxConformant then "A"
  else if !noSections && gapCount == 0 && ixbrlValid && !taxConformant then "B"
  else if !noSections && gapCount == 0 && !ixbrlValid then "B"
  else if !noSections && gapCount >= 1 && gapCount <= 2 then "C"
  else if !noSections && gapCount >= 3 && gapCount <= 4 then "D"
  else "F"
}

// ---- destructuring defaults (the driver only tags undefined vs not) ----

function DSections(r: RawIn): seq<Entry> { if r.sectionsMissing then [] else r.sections }
function DFormatIsStr(r: RawIn): bool { r.formatIsStr || r.formatMissing }
function DFormat(r: RawIn): seq<char> { if r.formatMissing then "other" else r.format }
function DTaxIsStr(r: RawIn): bool { r.taxIsStr || r.taxMissing }
function DTax(r: RawIn): seq<char> { if r.taxMissing then "" else r.tax }

function FullIxbrlValid(r: RawIn): bool { IxbrlValid(DFormatIsStr(r), DFormat(r)) }
function FullTaxConformant(r: RawIn): bool { TaxConformant(DTaxIsStr(r), DTax(r)) }
function FullGaps(r: RawIn): seq<seq<char>> { Gaps(DSections(r)) }

// ---- SPEC: the decision-level assembler ----

method TwinCompute(sections: seq<Entry>, gaps: seq<seq<char>>, ixbrlValid: bool, taxConformant: bool) returns (o: Out)
  // SPEC S1
  ensures o.sections_checked == |sections|
  // SPEC S2
  ensures o.annex_i_gaps == gaps
  // SPEC S3
  ensures o.ixbrl_valid == ixbrlValid
  // SPEC S4
  ensures o.taxonomy_conformant == taxConformant
  // SPEC S5
  ensures o.conformance_grade == Grade(|sections| == 0, |gaps|, ixbrlValid, taxConformant)
  // SPEC S6
  ensures o.taxonomy_note == TAXONOMY_NOTE
  // SPEC S7
  ensures o.reference_version == REFERENCE_VERSION
  // SPEC S8
  ensures o.note == NOTE
  // SPEC S9
  ensures |sections| == 0 ==> o.conformance_grade == "F"
  // SPEC S10
  ensures (|gaps| == 5 || |gaps| >= 6 || |sections| == 0) <==> (o.conformance_grade == "F")
  // SPEC S11
  ensures |sections| > 0 && |gaps| == 0 && ixbrlValid && taxConformant ==> o.conformance_grade == "A"
  // SPEC S12
  ensures |sections| > 0 && |gaps| == 0 && !ixbrlValid ==> o.conformance_grade == "B"
  // SPEC S13
  ensures (|sections| > 0 && (|gaps| == 1 || |gaps| == 2) && |gaps| <= 2) <==> (o.conformance_grade == "C")
  // SPEC S14
  ensures (|sections| > 0 && |gaps| <= 4 && (|gaps| == 3 || |gaps| == 4)) <==> (o.conformance_grade == "D")
  // SPEC S15
  ensures o.conformance_grade in {"A", "B", "C", "D", "F"}
  // SPEC S16
  ensures o.conformance_grade == "A" ==> |gaps| == 0 && ixbrlValid && taxConformant && |sections| > 0
  // SPEC S17
  ensures (|sections| > 0 && |gaps| <= 2 && (|gaps| == 1 || |gaps| == 2)) <==> (o.conformance_grade == "C")
  // SPEC S18
  ensures (|sections| > 0 && (|gaps| == 3 || |gaps| == 4) && |gaps| <= 4) <==> (o.conformance_grade == "D")
{
  o := Out(Grade(|sections| == 0, |gaps|, ixbrlValid, taxConformant), |sections|, gaps,
           ixbrlValid, taxConformant, TAXONOMY_NOTE, REFERENCE_VERSION, NOTE);
}

// ---- SPEC: the raw-input entry point ----

method TwinComputeFull(r: RawIn) returns (o: Out)
  // SPEC F1
  ensures o.sections_checked == |DSections(r)|
  // SPEC F2
  ensures o.annex_i_gaps == FullGaps(r)
  // SPEC F3
  ensures o.ixbrl_valid == FullIxbrlValid(r)
  // SPEC F4
  ensures o.taxonomy_conformant == FullTaxConformant(r)
  // SPEC F5
  ensures o.conformance_grade == Grade(|DSections(r)| == 0, |FullGaps(r)|, FullIxbrlValid(r), FullTaxConformant(r))
  // SPEC F6
  ensures o.taxonomy_note == TAXONOMY_NOTE
  // SPEC F7
  ensures o.reference_version == REFERENCE_VERSION
  // SPEC F8
  ensures o.note == NOTE
  // SPEC F9
  ensures |o.annex_i_gaps| <= 10
  // SPEC F10
  ensures r.sectionsMissing ==> o.sections_checked == 0
  // SPEC F11
  ensures r.formatMissing ==> !o.ixbrl_valid
  // SPEC F12
  ensures r.taxMissing ==> !o.taxonomy_conformant
{
  FilterGapsLength(REQUIRED_SECTIONS, DSections(r));
  var s := DSections(r);
  var g := FullGaps(r);
  var ix := FullIxbrlValid(r);
  var tx := FullTaxConformant(r);
  o := TwinCompute(s, g, ix, tx);
}

// ---- consumer: every SPEC clause asserted from the decision values ----

method AssertSpec(sections: seq<Entry>, gaps: seq<seq<char>>, ixbrlValid: bool, taxConformant: bool)
{
  var o := TwinCompute(sections, gaps, ixbrlValid, taxConformant);
  assert o.sections_checked == |sections|;
  assert o.annex_i_gaps == gaps;
  assert o.ixbrl_valid == ixbrlValid;
  assert o.taxonomy_conformant == taxConformant;
  assert o.conformance_grade == Grade(|sections| == 0, |gaps|, ixbrlValid, taxConformant);
  assert o.taxonomy_note == TAXONOMY_NOTE;
  assert o.reference_version == REFERENCE_VERSION;
  assert o.note == NOTE;
  assert |sections| == 0 ==> o.conformance_grade == "F";
  assert |gaps| >= 5 ==> o.conformance_grade == "F";
  assert |sections| > 0 && |gaps| == 0 && ixbrlValid && taxConformant ==> o.conformance_grade == "A";
  assert |sections| > 0 && |gaps| == 0 && !ixbrlValid ==> o.conformance_grade == "B";
  assert |sections| > 0 && |gaps| >= 1 && |gaps| <= 2 ==> o.conformance_grade == "C";
  assert |sections| > 0 && |gaps| >= 3 && |gaps| <= 4 ==> o.conformance_grade == "D";
  assert o.conformance_grade in {"A", "B", "C", "D", "F"};
  assert o.conformance_grade == "A" ==> |gaps| == 0 && ixbrlValid && taxConformant && |sections| > 0;
  assert o.conformance_grade == "C" ==> |gaps| >= 1 && |gaps| <= 2;
  assert o.conformance_grade == "D" ==> |gaps| >= 3 && |gaps| <= 4;
}

// ---- lemmas: substring, boundary ladder, induction over the gap filter ----

lemma ContainsESMA()
  ensures Contains("ESMA-MiCA-v2024-1", "ESMA-MiCA")
  ensures !Contains("ESMA", "ESMA-MiCA")
  ensures !Contains("OTHER", "ESMA-MiCA")
{
}

lemma GradeBoundaries()
  ensures Grade(false, 0, true, true) == "A"
  ensures Grade(false, 0, true, false) == "B"
  ensures Grade(false, 0, false, true) == "B"
  ensures Grade(false, 1, false, false) == "C"
  ensures Grade(false, 2, true, true) == "C"
  ensures Grade(false, 3, false, false) == "D"
  ensures Grade(false, 4, true, true) == "D"
  ensures Grade(false, 5, true, true) == "F"
  ensures Grade(true, 10, false, false) == "F"
{
}

lemma FilterGapsLength(reqs: seq<seq<char>>, sections: seq<Entry>)
  ensures |FilterGaps(reqs, sections)| <= |reqs|
  decreases |reqs|
{
  if |reqs| == 0 {
  } else {
    FilterGapsLength(reqs[1..], sections);
  }
}

lemma FilterGapsEmpty(reqs: seq<seq<char>>)
  ensures FilterGaps(reqs, []) == reqs
  decreases |reqs|
{
  if |reqs| == 0 {
  } else {
    FilterGapsEmpty(reqs[1..]);
  }
}

lemma FilterGapsAllComplete(reqs: seq<seq<char>>, sections: seq<Entry>)
  requires forall sec :: sec in reqs ==> IsComplete(sections, sec)
  ensures FilterGaps(reqs, sections) == []
  decreases |reqs|
{
  if |reqs| == 0 {
  } else {
    FilterGapsAllComplete(reqs[1..], sections);
  }
}

// Last write wins: a later "draft" overrides an earlier "complete".
lemma LastWriteWins()
  ensures IsComplete([Entry(true, "b", true, "complete"), Entry(true, "b", true, "draft")], "b") == false
  ensures IsComplete([Entry(true, "b", true, "draft"), Entry(true, "b", true, "complete")], "b") == true
{
}

// ---- witnesses ----

function CompleteEntry(sec: seq<char>): Entry { Entry(true, sec, true, "complete") }

// Small concrete filter case: one complete section out of three required.
lemma GapsShort()
  ensures FilterGaps(["a", "b", "c"], [Entry(true, "b", true, "complete")]) == ["a", "c"]
{
  assert IsComplete([Entry(true, "b", true, "complete")], "a") == false;
  assert IsComplete([Entry(true, "b", true, "complete")], "b") == true;
  assert IsComplete([Entry(true, "b", true, "complete")], "c") == false;
}

// The published golden vector: policy_parameters = {}. Full path uses the
// induction lemma, so the ten-element list is never concretely unfolded.
method WitnessDefault()
{
  var r := RawIn([], true, false, "", true, false, "", true);
  FilterGapsEmpty(REQUIRED_SECTIONS);
  assert DSections(r) == [];
  assert FullGaps(r) == REQUIRED_SECTIONS;
  assert !FullIxbrlValid(r);
  assert !FullTaxConformant(r);
  var o := TwinComputeFull(r);
  assert o.conformance_grade == "F";
  assert o.sections_checked == 0;
  assert o.annex_i_gaps == REQUIRED_SECTIONS;
  assert !o.ixbrl_valid;
  assert !o.taxonomy_conformant;
}

// All ten sections complete, iXBRL, conformant taxonomy => A. The assembler
// path is used here; FilterGapsAllComplete is the general proof that a fully
// complete section list yields no gaps, so the solver never has to unfold the
// ten-element filter concretely.
method WitnessGradeA()
{
  var s := [
    CompleteEntry("identity-of-offeror"),
    CompleteEntry("description-of-project"),
    CompleteEntry("description-of-crypto-asset"),
    CompleteEntry("rights-obligations"),
    CompleteEntry("technology"),
    CompleteEntry("risks"),
    CompleteEntry("principal-adverse-impacts"),
    CompleteEntry("conflicts-of-interest"),
    CompleteEntry("fees-and-charges"),
    CompleteEntry("regulatory-status")
  ];
  var o := TwinCompute(s, [], true, true);
  assert o.conformance_grade == "A";
  assert o.sections_checked == 10;
  assert o.annex_i_gaps == [];
  assert o.ixbrl_valid;
  assert o.taxonomy_conformant;
}

// Decision-level witness: the gap ladder dominates format and taxonomy. Two
// gaps give C whether iXBRL is valid or not; the B branches require zero gaps
// and are pinned separately in GradeBoundaries.
method WitnessGradeC()
{
  var s := [
    CompleteEntry("identity-of-offeror"),
    CompleteEntry("description-of-project"),
    CompleteEntry("description-of-crypto-asset"),
    CompleteEntry("rights-obligations"),
    CompleteEntry("technology"),
    CompleteEntry("risks"),
    CompleteEntry("principal-adverse-impacts"),
    CompleteEntry("conflicts-of-interest"),
    Entry(true, "fees-and-charges", true, "partial")
  ];
  var gaps: seq<seq<char>> := ["fees-and-charges", "regulatory-status"];
  var oB := TwinCompute(s, gaps, true, false);
  assert oB.sections_checked == 9;
  assert oB.conformance_grade == "C";
  var oC := TwinCompute(s, gaps, false, false);
  assert oC.conformance_grade == "C";
  assert oC.annex_i_gaps == gaps;
  assert !oC.ixbrl_valid;
  assert !oC.taxonomy_conformant;
}

// Four gaps => D. LastWriteWins above proves the override semantics that
// produces the fourth gap; this witness pins the D boundary at the assembler.
method WitnessDuplicateOverride()
{
  var s := [
    CompleteEntry("identity-of-offeror"),
    CompleteEntry("technology"),
    CompleteEntry("risks"),
    CompleteEntry("principal-adverse-impacts"),
    CompleteEntry("conflicts-of-interest"),
    CompleteEntry("fees-and-charges"),
    Entry(true, "regulatory-status", true, "complete"),
    Entry(true, "regulatory-status", true, "draft"),
    Entry(true, "regulatory-status", true, "complete"),
    Entry(true, "regulatory-status", true, "draft")
  ];
  var gaps: seq<seq<char>> := ["description-of-project", "description-of-crypto-asset", "rights-obligations", "regulatory-status"];
  var o := TwinCompute(s, gaps, false, false);
  assert o.sections_checked == 10;
  assert o.annex_i_gaps == gaps;
  assert o.conformance_grade == "D";
}
