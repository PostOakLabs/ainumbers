// Target: art-601-dora-roi-gleif-preflight-pack
// Dafny model. Model of compute(pp) over exact bool, int and seq<char>.
// NO float types anywhere. The driver decides the per-counterparty echoes and
// the two summary flags; the kernel decisions pinned here are the artifact
// link, the early-return branch, the four rollup fields, the error code and
// the named-human attestation closure.

datatype OptBool = NoB | YesB(v: bool)

const SCOPE_NOTE: seq<char> := "Assembles evidence a firm compiles when preparing its own DORA RoI submission. Not a submission, not a filing, not a determination that a submission is complete or accurate, and not a statement that any regulator has reviewed or would accept this output."
const ERR_MISSING_REF: seq<char> := "missing_dora_roi_artifact_reference"
const ERR_NO_CP: seq<char> := "no_counterparties_supplied"
const ATTEST_CLOSED: seq<char> := "closed"
const ATTEST_PENDING: seq<char> := "pending_named_human_closure"

function linkedOf(h: seq<char>, t: seq<char>): bool
{
  |h| > 0 && |t| > 0
}

function earlyExit(h: seq<char>, t: seq<char>, n: int): bool
{
  !linkedOf(h, t) || n == 0
}

function allCaptured(m: seq<bool>): bool
  decreases |m|
{
  if |m| == 0 then true else (!m[0] && allCaptured(m[1..]))
}

function anyViolation(p: seq<bool>): bool
  decreases |p|
{
  if |p| == 0 then false else (p[0] || anyViolation(p[1..]))
}

function missingIds(ids: seq<seq<char>>, m: seq<bool>): seq<seq<char>>
  requires |ids| == |m|
  decreases |m|
{
  if |m| == 0 then [] else (if m[0] then [ids[0]] else []) + missingIds(ids[1..], m[1..])
}

function violationIds(ids: seq<seq<char>>, p: seq<bool>): seq<seq<char>>
  requires |ids| == |p|
  decreases |p|
{
  if |p| == 0 then [] else (if p[0] then [ids[0]] else []) + violationIds(ids[1..], p[1..])
}

function attClosed(name: seq<char>, title: seq<char>, signedAt: seq<char>): bool
{
  |name| > 0 && |title| > 0 && |signedAt| > 0
}

lemma AllCapturedMatchesMissing(ids: seq<seq<char>>, m: seq<bool>)
  requires |ids| == |m|
  ensures allCaptured(m) == (|missingIds(ids, m)| == 0)
  decreases |m|
{
  if |m| > 0 {
    AllCapturedMatchesMissing(ids[1..], m[1..]);
    if m[0] {
    } else {
    }
  }
}

lemma AnyViolationMatchesList(ids: seq<seq<char>>, p: seq<bool>)
  requires |ids| == |p|
  ensures anyViolation(p) == (|violationIds(ids, p)| > 0)
  decreases |p|
{
  if |p| > 0 {
    AnyViolationMatchesList(ids[1..], p[1..]);
    if p[0] {
    } else {
    }
  }
}

datatype Out = Out(
  scope_note: seq<char>,
  roi_execution_hash: seq<char>,
  roi_tool_id: seq<char>,
  roi_linked: bool,
  counterparty_count: int,
  all_snapshots_captured: OptBool,
  any_relationship_violation: OptBool,
  counterparties_missing_snapshot: seq<seq<char>>,
  counterparties_with_violations: seq<seq<char>>,
  error: seq<char>,
  attestation_closed: bool,
  attestation_status: seq<char>
)

method TwinCompute(
  roi_hash: seq<char>, roi_tool_id: seq<char>,
  cp_ids: seq<seq<char>>, cp_missing: seq<bool>, cp_present: seq<bool>,
  att_name: seq<char>, att_title: seq<char>, att_signed_at: seq<char>
) returns (o: Out)
  requires |cp_ids| == |cp_missing|
  requires |cp_ids| == |cp_present|
  // SPEC S1
  ensures o.scope_note == SCOPE_NOTE
  // SPEC S2
  ensures o.roi_linked == linkedOf(roi_hash, roi_tool_id)
  // SPEC S3
  ensures o.roi_execution_hash == roi_hash
  // SPEC S4
  ensures o.roi_tool_id == roi_tool_id
  // SPEC S5
  ensures o.counterparty_count == |cp_ids|
  // SPEC S6
  ensures o.all_snapshots_captured == (if earlyExit(roi_hash, roi_tool_id, |cp_ids|) then NoB else YesB(allCaptured(cp_missing)))
  // SPEC S7
  ensures o.any_relationship_violation == (if earlyExit(roi_hash, roi_tool_id, |cp_ids|) then NoB else YesB(anyViolation(cp_present)))
  // SPEC S8
  ensures o.counterparties_missing_snapshot == (if earlyExit(roi_hash, roi_tool_id, |cp_ids|) then [] else missingIds(cp_ids, cp_missing))
  // SPEC S9
  ensures o.counterparties_with_violations == (if earlyExit(roi_hash, roi_tool_id, |cp_ids|) then [] else violationIds(cp_ids, cp_present))
  // SPEC S10
  ensures o.error == (if !linkedOf(roi_hash, roi_tool_id) then ERR_MISSING_REF else (if |cp_ids| == 0 then ERR_NO_CP else ""))
  // SPEC S11
  ensures o.attestation_closed == attClosed(att_name, att_title, att_signed_at)
  // SPEC S12
  ensures o.attestation_status == (if o.attestation_closed then ATTEST_CLOSED else ATTEST_PENDING)
  // SPEC S13
  ensures (o.error == "") == (!earlyExit(roi_hash, roi_tool_id, |cp_ids|))
  // SPEC S14
  ensures (o.any_relationship_violation == YesB(true)) ==> |o.counterparties_with_violations| > 0
  // SPEC S15
  ensures o.counterparty_count >= 0
{
  var lk := linkedOf(roi_hash, roi_tool_id);
  var ex := earlyExit(roi_hash, roi_tool_id, |cp_ids|);
  assert ERR_MISSING_REF != "";
  assert ERR_NO_CP != "";
  AllCapturedMatchesMissing(cp_ids, cp_missing);
  AnyViolationMatchesList(cp_ids, cp_present);
  var ac: OptBool := if ex then NoB else YesB(allCaptured(cp_missing));
  var av: OptBool := if ex then NoB else YesB(anyViolation(cp_present));
  var ms: seq<seq<char>> := if ex then [] else missingIds(cp_ids, cp_missing);
  var vs: seq<seq<char>> := if ex then [] else violationIds(cp_ids, cp_present);
  var er: seq<char> := if !lk then ERR_MISSING_REF else (if |cp_ids| == 0 then ERR_NO_CP else "");
  var closed := attClosed(att_name, att_title, att_signed_at);
  o := Out(SCOPE_NOTE, roi_hash, roi_tool_id, lk, |cp_ids|, ac, av, ms, vs, er, closed,
           if closed then ATTEST_CLOSED else ATTEST_PENDING);
}

method AssertSpec(
  roi_hash: seq<char>, roi_tool_id: seq<char>,
  cp_ids: seq<seq<char>>, cp_missing: seq<bool>, cp_present: seq<bool>,
  att_name: seq<char>, att_title: seq<char>, att_signed_at: seq<char>
)
  requires |cp_ids| == |cp_missing|
  requires |cp_ids| == |cp_present|
{
  var o := TwinCompute(roi_hash, roi_tool_id, cp_ids, cp_missing, cp_present,
                       att_name, att_title, att_signed_at);
  assert o.roi_execution_hash == roi_hash;
  assert o.roi_tool_id == roi_tool_id;
  assert o.counterparties_missing_snapshot == (if earlyExit(roi_hash, roi_tool_id, |cp_ids|) then [] else missingIds(cp_ids, cp_missing));
  assert o.counterparties_with_violations == (if earlyExit(roi_hash, roi_tool_id, |cp_ids|) then [] else violationIds(cp_ids, cp_present));
  assert o.error == (if !linkedOf(roi_hash, roi_tool_id) then ERR_MISSING_REF else (if |cp_ids| == 0 then ERR_NO_CP else ""));
  assert (o.any_relationship_violation == YesB(true)) ==> |o.counterparties_with_violations| > 0;
  assert o.scope_note == SCOPE_NOTE;
  assert o.roi_linked == linkedOf(roi_hash, roi_tool_id);
  assert o.counterparty_count == |cp_ids|;
  assert o.all_snapshots_captured == (if earlyExit(roi_hash, roi_tool_id, |cp_ids|) then NoB else YesB(allCaptured(cp_missing)));
  assert o.any_relationship_violation == (if earlyExit(roi_hash, roi_tool_id, |cp_ids|) then NoB else YesB(anyViolation(cp_present)));
  assert (o.error == "") == (!earlyExit(roi_hash, roi_tool_id, |cp_ids|));
  assert o.attestation_status == (if attClosed(att_name, att_title, att_signed_at) then ATTEST_CLOSED else ATTEST_PENDING);
  if !earlyExit(roi_hash, roi_tool_id, |cp_ids|) {
    AllCapturedMatchesMissing(cp_ids, cp_missing);
    AnyViolationMatchesList(cp_ids, cp_present);
    assert (o.all_snapshots_captured == YesB(true)) ==> |o.counterparties_missing_snapshot| == 0;
    assert (o.any_relationship_violation == YesB(true)) ==> |o.counterparties_with_violations| > 0;
  }
}
