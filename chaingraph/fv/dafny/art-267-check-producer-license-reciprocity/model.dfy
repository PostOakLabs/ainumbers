// Target: art-267-check-producer-license-reciprocity. Model of compute(pp), whose result is the payload itself.
// State codes and LOA codes are seq<char>, target_state_count is int, verdicts are bool.
// The raw inputs arrive tagged; empty defaults and upper-casing are done in this model.
// buildArtifact and the hash are not modelled.

const NON_STANDARD_STATES: seq<seq<char>> := ["CA", "FL", "NJ", "NY", "HI", "MN", "WI"]

const VALID_LOA_CODES: seq<seq<char>> := [
  "L", "H", "A", "LTC", "VI", "CV", "P", "C", "HO", "CA", "LA", "MV", "WC",
  "SP", "PH", "FM", "OR", "SB", "MR", "PL", "LH", "PC", "VL"
]

const RECIP_NOTE: seq<char> := "Standard NAIC reciprocity applies; non-resident license available without exam"
const MANUAL_NOTE: seq<char> := "Manual filing required; verify current NAIC reciprocity matrix with NIPR before filing"

function Upper(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => if 'a' <= s[i] <= 'z' then (s[i] as int - 32) as char else s[i])
}

function InSeq(xs: seq<seq<char>>, x: seq<char>): bool
{
  exists i :: 0 <= i < |xs| && xs[i] == x
}

function InvalidLoasAux(loas: seq<seq<char>>, i: int): seq<seq<char>>
  decreases |loas| - i
{
  if i < 0 || i >= |loas| then []
  else if InSeq(VALID_LOA_CODES, Upper(loas[i])) then InvalidLoasAux(loas, i + 1)
  else [loas[i]] + InvalidLoasAux(loas, i + 1)
}

function InvalidLoas(loas: seq<seq<char>>): seq<seq<char>>
{
  InvalidLoasAux(loas, 0)
}

function NonStandardTargetAux(targets: seq<seq<char>>, i: int): seq<seq<char>>
  decreases |NON_STANDARD_STATES| - i
{
  if i < 0 || i >= |NON_STANDARD_STATES| then []
  else if InSeq(targets, NON_STANDARD_STATES[i]) then [NON_STANDARD_STATES[i]] + NonStandardTargetAux(targets, i + 1)
  else NonStandardTargetAux(targets, i + 1)
}

function NonStandardInTargets(targets: seq<seq<char>>): seq<seq<char>>
{
  NonStandardTargetAux(targets, 0)
}

datatype LoaGap = LoaGap(loa: seq<char>, note: seq<char>)

function LoaGapsAux(ts: seq<char>, loas: seq<seq<char>>, i: int): seq<LoaGap>
  decreases |loas| - i
{
  if i < 0 || i >= |loas| then []
  else [LoaGap(loas[i], ts + " requires independent filing or exam; verify with NIPR")] + LoaGapsAux(ts, loas, i + 1)
}

function LoaGaps(ts: seq<char>, loas: seq<seq<char>>): seq<LoaGap>
{
  LoaGapsAux(ts, loas, 0)
}

function FlagsFor(ts: seq<char>, resident: seq<char>): seq<seq<char>>
{
  (if InSeq(NON_STANDARD_STATES, ts) then [ts + "_NON_STANDARD_STATE"] else []) +
  (if InSeq(NON_STANDARD_STATES, resident) then ["RESIDENT_" + resident + "_NON_STANDARD"] else [])
}

datatype Coverage = Coverage(
  target_state: seq<char>,
  is_non_standard: bool,
  reciprocal: bool,
  loa_gaps: seq<LoaGap>,
  flags: seq<seq<char>>,
  note: seq<char>
)

function CoverageOf(ts: seq<char>, loas: seq<seq<char>>, resident: seq<char>): Coverage
{
  var nonStd := InSeq(NON_STANDARD_STATES, ts);
  var resNonStd := InSeq(NON_STANDARD_STATES, resident);
  var recip := !nonStd && !resNonStd;
  Coverage(ts, nonStd, recip,
           if nonStd then LoaGaps(ts, loas) else [],
           FlagsFor(ts, resident),
           if recip then RECIP_NOTE else MANUAL_NOTE)
}

function CoverageAux(targets: seq<seq<char>>, loas: seq<seq<char>>, resident: seq<char>, i: int): seq<Coverage>
  decreases |targets| - i
{
  if i < 0 || i >= |targets| then []
  else [CoverageOf(targets[i], loas, resident)] + CoverageAux(targets, loas, resident, i + 1)
}

lemma CoverageAuxShape(targets: seq<seq<char>>, loas: seq<seq<char>>, resident: seq<char>, i: int)
  requires 0 <= i <= |targets|
  ensures |CoverageAux(targets, loas, resident, i)| == |targets| - i
  ensures forall k :: 0 <= k < |targets| - i ==> CoverageAux(targets, loas, resident, i)[k] == CoverageOf(targets[i + k], loas, resident)
  decreases |targets| - i
{
  if i < |targets| {
    CoverageAuxShape(targets, loas, resident, i + 1);
    assert CoverageAux(targets, loas, resident, i) == [CoverageOf(targets[i], loas, resident)] + CoverageAux(targets, loas, resident, i + 1);
    assert |CoverageAux(targets, loas, resident, i)| == 1 + |CoverageAux(targets, loas, resident, i + 1)|;
    assert CoverageAux(targets, loas, resident, i)[0] == CoverageOf(targets[i], loas, resident);
    assert forall k :: 0 < k < |targets| - i ==> CoverageAux(targets, loas, resident, i)[k] == CoverageAux(targets, loas, resident, i + 1)[k - 1];
  }
}

function AllReciprocal(cov: seq<Coverage>): bool
{
  forall k :: 0 <= k < |cov| ==> cov[k].reciprocal
}

datatype Out = Out(
  resident_state: seq<char>,
  loa_codes: seq<seq<char>>,
  invalid_loa_codes: seq<seq<char>>,
  target_state_count: int,
  non_standard_states: seq<seq<char>>,
  all_reciprocal: bool,
  coverage_by_target: seq<Coverage>
)

method TwinCompute(
  resident_state: seq<char>,
  loa_codes: seq<seq<char>>,
  target_states: seq<seq<char>>
) returns (o: Out)
  // SPEC S1
  ensures o.resident_state == resident_state
  // SPEC S2
  ensures o.loa_codes == loa_codes
  // SPEC S3
  ensures o.invalid_loa_codes == InvalidLoas(loa_codes)
  // SPEC S4
  ensures o.target_state_count == |target_states|
  // SPEC S5
  ensures o.non_standard_states == NonStandardInTargets(target_states)
  // SPEC S6
  ensures o.all_reciprocal == (forall i :: 0 <= i < |o.coverage_by_target| ==> o.coverage_by_target[i].reciprocal)
  // SPEC S7
  ensures |o.coverage_by_target| == |target_states|
  // SPEC S8
  ensures forall i :: 0 <= i < |o.coverage_by_target| ==> o.coverage_by_target[i].target_state == target_states[i]
  // SPEC S9
  ensures forall i :: 0 <= i < |o.coverage_by_target| ==> o.coverage_by_target[i].is_non_standard == InSeq(NON_STANDARD_STATES, target_states[i])
  // SPEC S10
  ensures forall i :: 0 <= i < |o.coverage_by_target| ==> o.coverage_by_target[i].reciprocal == (!o.coverage_by_target[i].is_non_standard && !InSeq(NON_STANDARD_STATES, resident_state))
  // SPEC S11
  ensures forall i :: 0 <= i < |o.coverage_by_target| ==> o.coverage_by_target[i].loa_gaps == (if o.coverage_by_target[i].is_non_standard then LoaGaps(o.coverage_by_target[i].target_state, loa_codes) else [])
  // SPEC S12
  ensures forall i :: 0 <= i < |o.coverage_by_target| ==> o.coverage_by_target[i].flags == FlagsFor(o.coverage_by_target[i].target_state, resident_state)
  // SPEC S13
  ensures forall i :: 0 <= i < |o.coverage_by_target| ==> o.coverage_by_target[i].note == (if o.coverage_by_target[i].reciprocal then RECIP_NOTE else MANUAL_NOTE)
{
  var cov := CoverageAux(target_states, loa_codes, resident_state, 0);
  CoverageAuxShape(target_states, loa_codes, resident_state, 0);
  o := Out(resident_state, loa_codes, InvalidLoas(loa_codes), |target_states|, NonStandardInTargets(target_states), AllReciprocal(cov), cov);
}

method AssertSpec(resident_state: seq<char>, loa_codes: seq<seq<char>>, target_states: seq<seq<char>>)
{
  var o := TwinCompute(resident_state, loa_codes, target_states);
  assert o.resident_state == resident_state;
  assert o.loa_codes == loa_codes;
  assert o.invalid_loa_codes == InvalidLoas(loa_codes);
  assert o.target_state_count == |target_states|;
  assert o.non_standard_states == NonStandardInTargets(target_states);
  assert o.all_reciprocal == (forall i :: 0 <= i < |o.coverage_by_target| ==> o.coverage_by_target[i].reciprocal);
  assert |o.coverage_by_target| == |target_states|;
  assert forall i :: 0 <= i < |o.coverage_by_target| ==> o.coverage_by_target[i].target_state == target_states[i];
  assert forall i :: 0 <= i < |o.coverage_by_target| ==> o.coverage_by_target[i].is_non_standard == InSeq(NON_STANDARD_STATES, target_states[i]);
  assert forall i :: 0 <= i < |o.coverage_by_target| ==> o.coverage_by_target[i].reciprocal == (!o.coverage_by_target[i].is_non_standard && !InSeq(NON_STANDARD_STATES, resident_state));
  assert forall i :: 0 <= i < |o.coverage_by_target| ==> o.coverage_by_target[i].loa_gaps == (if o.coverage_by_target[i].is_non_standard then LoaGaps(o.coverage_by_target[i].target_state, loa_codes) else []);
  assert forall i :: 0 <= i < |o.coverage_by_target| ==> o.coverage_by_target[i].flags == FlagsFor(o.coverage_by_target[i].target_state, resident_state);
  assert forall i :: 0 <= i < |o.coverage_by_target| ==> o.coverage_by_target[i].note == (if o.coverage_by_target[i].reciprocal then RECIP_NOTE else MANUAL_NOTE);
}

// ---- raw tagged input ----

datatype Slot = Missing | Text(s: seq<char>) | Other

function textOf(v: Slot): seq<char>
{
  if v.Text? then v.s else ""
}

function Texts(v: seq<Slot>): seq<seq<char>>
{
  seq(|v|, i requires 0 <= i < |v| => textOf(v[i]))
}

function Uppers(v: seq<Slot>): seq<seq<char>>
{
  seq(|v|, i requires 0 <= i < |v| => Upper(textOf(v[i])))
}

// Upper-casing is modelled for ASCII text only.
predicate NonAscii(s: seq<char>)
{
  exists i :: 0 <= i < |s| && s[i] as int > 127
}

predicate Outside(resident: Slot, loas: seq<Slot>, targets: seq<Slot>)
{
  NonAscii(textOf(resident)) || (exists i :: 0 <= i < |loas| && NonAscii(textOf(loas[i]))) || (exists i :: 0 <= i < |targets| && NonAscii(textOf(targets[i])))
}

method TwinComputeFull(resident: Slot, loas: seq<Slot>, targets: seq<Slot>) returns (o: Out)
{
  o := TwinCompute(Upper(textOf(resident)), Texts(loas), Uppers(targets));
}
