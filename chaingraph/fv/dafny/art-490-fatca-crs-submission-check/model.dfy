// Target: art-490-fatca-crs-submission-check
// Mechanical proof model; no human wrote the spec.
// The driver resolves the public structural checks and the caller-declared rule
// set, including suppression, then passes post-suppression finding flags.
// Dafny pins the record and finding population counts.

function countTrue(s: seq<bool>): int
  decreases |s|
{
  if |s| == 0 then 0 else (if s[0] then 1 else 0) + countTrue(s[1..])
}

datatype Out = Out(
  record_count: int,
  finding_count: int,
  fail_count: int,
  suppressed_finding_count: int,
  clean: bool
)

lemma CountBasics()
  ensures countTrue([]) == 0
  ensures countTrue([true, false, true]) == 2
{
}

method TwinCompute(record_count: int, finding_flags: seq<bool>, suppressed_count: int) returns (o: Out)
  requires record_count >= 0
  requires suppressed_count >= 0
  // SPEC S1
  ensures o.record_count == record_count
  // SPEC S2
  ensures o.finding_count == |finding_flags|
  // SPEC S3
  ensures o.fail_count == |finding_flags|
  // SPEC S4
  ensures o.suppressed_finding_count == suppressed_count
  // SPEC S5
  ensures o.clean == (o.finding_count == 0)
{
  o := Out(record_count, |finding_flags|, |finding_flags|, suppressed_count, |finding_flags| == 0);
}

method AssertSpec(record_count: int, finding_flags: seq<bool>, suppressed_count: int)
  requires record_count >= 0
  requires suppressed_count >= 0
{
  var o := TwinCompute(record_count, finding_flags, suppressed_count);
  assert o.record_count == record_count;
  assert o.finding_count == |finding_flags|;
  assert o.fail_count == |finding_flags|;
  assert o.suppressed_finding_count == suppressed_count;
  assert o.clean == (o.finding_count == 0);
  CountBasics();
}

