// Target: art-517-audit-trail-completeness
// Mechanical proof model; no human wrote the spec.
// and seq<char>. NO float types anywhere.
// The driver resolves bounded string input, count parsing and the
// user_activity echo. Dafny decides gaps, verdict, coverage, retention and
// declared-candidate reconciliation.

const MAX_SEQ_RANGE: int := 20000

datatype CandidateOut = CandidateOut(position: int, detected: bool)

datatype Out = Out(
  continuity_verdict: seq<char>,
  window_start: seq<char>,
  window_end: seq<char>,
  continuity_mechanism: seq<char>,
  gaps: seq<int>,
  gap_count: int,
  undecidable: seq<seq<char>>,
  transaction_events_logged: int,
  privileged_events_logged: int,
  covered: bool,
  declared_days: int,
  required_days: int,
  retention_conforms: bool,
  known_gap_candidates_reconciled: seq<CandidateOut>
)

function containsInt(s: seq<int>, x: int): bool
  decreases |s|
{
  if |s| == 0 then false else s[0] == x || containsInt(s[1..], x)
}

function gapsFrom(i: int, end: int, observed: seq<int>): seq<int>
  requires i <= end + 1
  decreases end - i + 1
{
  if i > end then []
  else if containsInt(observed, i) then gapsFrom(i + 1, end, observed)
  else [i] + gapsFrom(i + 1, end, observed)
}

function verdictFor(gaps: seq<int>): seq<char>
{
  if |gaps| == 0 then "CONTINUOUS" else "GAP_DETECTED"
}

function detectCandidates(candidates: seq<int>, gaps: seq<int>): seq<CandidateOut>
  decreases |candidates|
{
  if |candidates| == 0 then []
  else [CandidateOut(candidates[0], containsInt(gaps, candidates[0]))] + detectCandidates(candidates[1..], gaps)
}

lemma GapBasics()
  ensures containsInt([1003], 1003)
  ensures !containsInt([1003], 1004)
  ensures verdictFor([]) == "CONTINUOUS"
  ensures verdictFor([1003]) == "GAP_DETECTED"
{
}

method TwinCompute(
  window_start_in: seq<char>, window_end_in: seq<char>, mechanism_in: seq<char>,
  sequence_start: int, sequence_end: int, observed: seq<int>,
  transaction_events_logged: int, privileged_events_logged: int,
  declared_retention_days: int, required_retention_days: int,
  candidates: seq<int>
) returns (o: Out)
  requires sequence_start <= sequence_end
  requires sequence_end - sequence_start + 1 <= MAX_SEQ_RANGE
  requires mechanism_in == "sequence_number"
  requires transaction_events_logged >= 0 && privileged_events_logged >= 0
  // SPEC S1
  ensures o.continuity_verdict == verdictFor(o.gaps)
  // SPEC S2
  ensures o.window_start == window_start_in && o.window_end == window_end_in
  // SPEC S3
  ensures o.continuity_mechanism == mechanism_in
  // SPEC S4
  ensures o.gaps == gapsFrom(sequence_start, sequence_end, observed)
  // SPEC S5
  ensures o.gap_count == |o.gaps|
  // SPEC S6
  ensures o.undecidable == []
  // SPEC S7
  ensures o.covered == !(o.transaction_events_logged > 0 && o.privileged_events_logged == 0)
  // SPEC S8
  ensures o.retention_conforms == (o.declared_days >= o.required_days)
  // SPEC S9
  ensures o.known_gap_candidates_reconciled == detectCandidates(candidates, o.gaps)
{
  var gs := gapsFrom(sequence_start, sequence_end, observed);
  var cs := detectCandidates(candidates, gs);
  o := Out(verdictFor(gs), window_start_in, window_end_in, mechanism_in,
    gs, |gs|, [], transaction_events_logged, privileged_events_logged,
    !(transaction_events_logged > 0 && privileged_events_logged == 0),
    declared_retention_days, required_retention_days,
    declared_retention_days >= required_retention_days, cs);
}

method AssertSpec(
  window_start_in: seq<char>, window_end_in: seq<char>, mechanism_in: seq<char>,
  sequence_start: int, sequence_end: int, observed: seq<int>,
  transaction_events_logged: int, privileged_events_logged: int,
  declared_retention_days: int, required_retention_days: int,
  candidates: seq<int>
)
  requires sequence_start <= sequence_end
  requires sequence_end - sequence_start + 1 <= MAX_SEQ_RANGE
  requires mechanism_in == "sequence_number"
  requires transaction_events_logged >= 0 && privileged_events_logged >= 0
{
  var o := TwinCompute(window_start_in, window_end_in, mechanism_in,
    sequence_start, sequence_end, observed, transaction_events_logged,
    privileged_events_logged, declared_retention_days, required_retention_days,
    candidates);
  assert o.continuity_verdict == verdictFor(o.gaps);
  assert o.window_start == window_start_in && o.window_end == window_end_in;
  assert o.continuity_mechanism == mechanism_in;
  assert o.gaps == gapsFrom(sequence_start, sequence_end, observed);
  assert o.gap_count == |o.gaps|;
  assert o.undecidable == [];
  assert o.covered == !(o.transaction_events_logged > 0 && o.privileged_events_logged == 0);
  assert o.retention_conforms == (o.declared_days >= o.required_days);
  assert o.known_gap_candidates_reconciled == detectCandidates(candidates, o.gaps);
  GapBasics();
}
