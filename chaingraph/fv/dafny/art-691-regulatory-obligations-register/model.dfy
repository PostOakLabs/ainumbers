// Target: art-691-regulatory-obligations-register
// Dafny model. Model of compute(pp)'s output_payload over exact values.
// Counts are int, percentages are exact integer tenths (no float types anywhere),
// rule ids are seq<char> and nullable owners are reduced by the driver to counts
// plus the unassigned rule-id list.
// The driver performs intake shape validation and passes one intake_valid flag;
// Dafny decides the zeroed fail-closed shape, the two percentages, the gated
// findings and the verdict. Finding detail strings are built in the driver from
// the counts and the finding code.

datatype Finding = Finding(code: int)

const STATUS_FAIL: seq<char> := "FAIL"
const COVERED: seq<char> := "COVERED"
const GAPS_FOUND: seq<char> := "GAPS_FOUND"
const OWNER_CODE: int := 1
const EVIDENCE_CODE: int := 2
const INTAKE_CODE: int := 3

datatype Out = Out(
  total: int,
  owner_assigned: int,
  owner_pct_tenths: int,
  control_linked: int,
  evidence_linked: int,
  evidence_pct_tenths: int,
  unassigned: seq<seq<char>>,
  findings: seq<Finding>,
  overall: seq<char>,
  has_errors: bool
)

// Math.round(1000 * n / d) for non-negative n and positive d, computed in
// integers so the result is exact. No ratio is ever evaluated as a float.
function pctTenths(n: int, d: int): int
  requires 0 <= n
  requires 0 <= d
{
  if d == 0 then 0 else (2000 * n + d) / (2 * d)
}

function gatedFindings(total: int, evidence_linked: int, unassigned: seq<seq<char>>): seq<Finding>
  requires 0 <= total
{
  (if |unassigned| > 0 then [Finding(OWNER_CODE)] else [])
  + (if total - evidence_linked > 0 then [Finding(EVIDENCE_CODE)] else [])
}

method TwinCompute(
  intake_valid: bool,
  total_in: int,
  owner_in: int,
  control_in: int,
  evidence_in: int,
  unassigned_in: seq<seq<char>>
) returns (o: Out)
  requires !intake_valid || (0 <= total_in && 0 <= owner_in <= total_in && 0 <= control_in <= total_in && 0 <= evidence_in <= total_in && |unassigned_in| == total_in - owner_in)
  // SPEC S1
  ensures o.total == (if intake_valid then total_in else 0)
  // SPEC S2
  ensures o.owner_assigned == (if intake_valid then owner_in else 0)
  // SPEC S3
  ensures o.owner_pct_tenths == (if intake_valid then pctTenths(owner_in, total_in) else 0)
  // SPEC S4
  ensures o.control_linked == (if intake_valid then control_in else 0)
  // SPEC S5
  ensures o.evidence_linked == (if intake_valid then evidence_in else 0)
  // SPEC S6
  ensures o.evidence_pct_tenths == (if intake_valid then pctTenths(evidence_in, total_in) else 0)
  // SPEC S7
  ensures o.unassigned == (if intake_valid then unassigned_in else [])
  // SPEC S8
  ensures o.findings == (if intake_valid then gatedFindings(total_in, evidence_in, unassigned_in) else [Finding(INTAKE_CODE)])
  // SPEC S9
  ensures o.overall == (if intake_valid then (if o.findings == [] then COVERED else GAPS_FOUND) else GAPS_FOUND)
  // SPEC S10
  ensures o.has_errors == !intake_valid
  // SPEC S11
  ensures intake_valid && owner_in == total_in && evidence_in == total_in ==> o.findings == []
{
  if !intake_valid {
    o := Out(0, 0, 0, 0, 0, 0, [], [Finding(INTAKE_CODE)], GAPS_FOUND, true);
  } else {
    var fs := gatedFindings(total_in, evidence_in, unassigned_in);
    var verdict := if fs == [] then COVERED else GAPS_FOUND;
    o := Out(total_in, owner_in, pctTenths(owner_in, total_in),
             control_in, evidence_in, pctTenths(evidence_in, total_in),
             unassigned_in, fs, verdict, false);
  }
}

method AssertSpec(
  intake_valid: bool,
  total_in: int,
  owner_in: int,
  control_in: int,
  evidence_in: int,
  unassigned_in: seq<seq<char>>
)
  requires !intake_valid || (0 <= total_in && 0 <= owner_in <= total_in && 0 <= control_in <= total_in && 0 <= evidence_in <= total_in && |unassigned_in| == total_in - owner_in)
{
  var o := TwinCompute(intake_valid, total_in, owner_in, control_in, evidence_in, unassigned_in);
  assert o.total == (if intake_valid then total_in else 0);
  assert o.owner_assigned == (if intake_valid then owner_in else 0);
  assert o.owner_pct_tenths == (if intake_valid then pctTenths(owner_in, total_in) else 0);
  assert o.control_linked == (if intake_valid then control_in else 0);
  assert o.evidence_linked == (if intake_valid then evidence_in else 0);
  assert o.evidence_pct_tenths == (if intake_valid then pctTenths(evidence_in, total_in) else 0);
  assert o.unassigned == (if intake_valid then unassigned_in else []);
  assert o.findings == (if intake_valid then gatedFindings(total_in, evidence_in, unassigned_in) else [Finding(INTAKE_CODE)]);
  assert o.overall == (if intake_valid then (if o.findings == [] then COVERED else GAPS_FOUND) else GAPS_FOUND);
  assert o.has_errors == !intake_valid;
  assert intake_valid && owner_in == total_in && evidence_in == total_in ==> o.findings == [];
}

// Worked example from the spec-pinned oracle: total 3, owner 2, control 2, evidence 1,
// one unassigned rule id. Exact tenths are 667 (66.7) and 333 (33.3); both gated checks fail.
lemma WorkedExample()
  ensures pctTenths(2, 3) == 667
  ensures pctTenths(1, 3) == 333
  ensures gatedFindings(3, 1, ["R-3"]) == [Finding(OWNER_CODE), Finding(EVIDENCE_CODE)]
  ensures (if gatedFindings(3, 1, ["R-3"]) == [] then COVERED else GAPS_FOUND) == GAPS_FOUND
{
}

// Fully covered case: total 2, owner 2, control 2, evidence 2, no unassigned rule id.
lemma WorkedExampleCovered()
  ensures pctTenths(2, 2) == 1000
  ensures gatedFindings(2, 2, []) == []
  ensures (if gatedFindings(2, 2, []) == [] then COVERED else GAPS_FOUND) == COVERED
{
}

// Witness that the TwinCompute contract is satisfiable on the spec-pinned worked example.
method TwinWitness()
{
  WorkedExample();
  var o := TwinCompute(true, 3, 2, 2, 1, ["R-3"]);
  assert o.total == 3;
  assert o.owner_assigned == 2;
  assert o.owner_pct_tenths == 667;
  assert o.evidence_pct_tenths == 333;
  assert o.findings == [Finding(OWNER_CODE), Finding(EVIDENCE_CODE)];
  assert o.overall == GAPS_FOUND;
}

// Witness that the TwinCompute contract is satisfiable on the fully covered case.
method TwinWitnessCovered()
{
  WorkedExampleCovered();
  var o := TwinCompute(true, 2, 2, 2, 2, []);
  assert o.owner_pct_tenths == 1000;
  assert o.evidence_pct_tenths == 1000;
  assert o.findings == [];
  assert o.overall == COVERED;
}
