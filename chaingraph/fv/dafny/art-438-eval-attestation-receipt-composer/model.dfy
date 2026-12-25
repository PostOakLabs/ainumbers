// Target: art-438-eval-attestation-receipt-composer
//
// Model of compute(pp) over seq<char>. NO float types in compute.
// The twin driver only tags the raw input (string / not string, object / not object);
// every guard, the sha256 test, truthiness and defaulting are decided here.
// "object" means JavaScript: v !== null && typeof v === 'object' (arrays included).
// sha256 strings are ASCII, so code-point length and UTF-16 length agree on every
// string the regex can accept. The string fields of Out keep "" for a null value;
// the *_out / Opt / MandRef fields carry the real null and are what the driver returns.
// roundCents is a pure algebraic identity required by the run prompt; it is not an
// output field of this kernel.

function {:opaque} roundCents(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma RoundCentsMono(a: real, b: real)
  requires a <= b
  ensures roundCents(a) <= roundCents(b)
{
  reveal roundCents();
  var x := a * 100.0 + 0.5;
  var y := b * 100.0 + 0.5;
  assert x <= y;
  FloorMono(x, y);
  assert (x.Floor as real) <= (y.Floor as real);
}

datatype Val = VStr(s: seq<char>) | VNonStr
datatype Log = LogObj(hash: Val, format: Val, eval_id: Val) | LogNonObj
datatype Mandate = MandObj(work_mandate_hash: Val, policy_id: Val) | MandNonObj
datatype Params = PObj(eval_log: Log, mandate_reference: Mandate) | PNonObj

predicate IsHexLower(c: char) { ('0' <= c <= '9') || ('a' <= c <= 'f') }

predicate IsSha256(v: Val)
{
  v.VStr? && |v.s| == 71 && v.s[..7] == "sha256:" && forall i :: 7 <= i < 71 ==> IsHexLower(v.s[i])
}

function LogOf(pp: Params): Log { if pp.PObj? then pp.eval_log else LogNonObj }
function MandOf(pp: Params): Mandate { if pp.PObj? then pp.mandate_reference else MandNonObj }
predicate HashOk(pp: Params) { LogOf(pp).LogObj? && IsSha256(LogOf(pp).hash) }
function EvalHash(pp: Params): seq<char> { if HashOk(pp) then LogOf(pp).hash.s else "" }
function EvalFormat(pp: Params): seq<char>
{
  if LogOf(pp).LogObj? && LogOf(pp).format.VStr? && LogOf(pp).format.s != "" then LogOf(pp).format.s else "inspect_ai_eval_log"
}
predicate IdOk(pp: Params) { LogOf(pp).LogObj? && LogOf(pp).eval_id.VStr? }
function EvalId(pp: Params): seq<char> { if IdOk(pp) then LogOf(pp).eval_id.s else "" }
predicate MandateOk(pp: Params) { MandOf(pp).MandObj? && IsSha256(MandOf(pp).work_mandate_hash) }
function MandateHash(pp: Params): seq<char> { if MandateOk(pp) then MandOf(pp).work_mandate_hash.s else "" }
predicate PolicyOk(pp: Params) { MandOf(pp).MandObj? && MandOf(pp).policy_id.VStr? }
function PolicyId(pp: Params): seq<char> { if PolicyOk(pp) then MandOf(pp).policy_id.s else "" }

lemma Sha256Accepts(body: seq<char>)
  requires |body| == 64 && forall i :: 0 <= i < 64 ==> IsHexLower(body[i])
  ensures IsSha256(VStr("sha256:" + body))
{
  var t := "sha256:" + body;
  assert t[..7] == "sha256:";
  forall i | 7 <= i < 71 ensures IsHexLower(t[i]) { assert t[i] == body[i - 7]; }
}

lemma Sha256RejectsShort()
  ensures !IsSha256(VStr("sha256:"))
  ensures !IsSha256(VNonStr)
{
}

datatype Opt = Null | Some(v: seq<char>)
datatype MandRef = MRefNull | MRef(work_mandate_hash: seq<char>, policy_id: Opt)
datatype Item = Item(item: seq<char>, detail: seq<char>)

// The kernel's four fixed not_proven entries, opaque so no proof has to unfold them.
function {:opaque} Name0(): seq<char> { "Eval correctness or scoring validity" }
function {:opaque} Detail0(): seq<char> { "This receipt attests only that a specific eval log digest was produced; it does not re-run, re-score, or otherwise validate the underlying evaluation." }
function {:opaque} Name1(): seq<char> { "Eval log completeness" }
function {:opaque} Detail1(): seq<char> { "The hash covers exactly the log bytes supplied by the caller. A truncated, redacted, or cherry-picked log hashes correctly too." }
function {:opaque} Name2(): seq<char> { "Mandate satisfaction" }
function {:opaque} Detail2(): seq<char> { "mandate_reference records a pointer to a compiled Work Mandate (art-274); whether the eval actually satisfies that mandate's policy conditions is a separate judgment, not made by this kernel." }
function {:opaque} Name3(): seq<char> { "Currency beyond generation time" }
function {:opaque} Detail3(): seq<char> { "A \U{00A7}16 signature attests the artifact at generated_at; a \U{00A7}20 anchor (if attached) proves inclusion by a time. Neither proves the eval log is still current." }

datatype Out = Out(
  attestation: seq<char>,
  eval_log_hash: seq<char>,
  eval_format: seq<char>,
  eval_id: seq<char>,
  mandate_hash: seq<char>,
  policy_id: seq<char>,
  claim_strength: seq<char>,
  verify_instructions: seq<char>,
  not_proven_len: int,
  eval_log_hash_out: Opt,
  eval_id_out: Opt,
  mandate_reference: MandRef,
  verify_instructions_out: Opt,
  not_proven: seq<Item>
)

method TwinCompute(pp: Params) returns (o: Out)
  // SPEC S7
  ensures o.attestation == (if HashOk(pp) then "ATTESTED" else "INSUFFICIENT_EVIDENCE")
  // SPEC S1
  ensures o.eval_log_hash == (if HashOk(pp) then EvalHash(pp) else "")
  // SPEC S2
  ensures o.eval_format == EvalFormat(pp)
  // SPEC S3
  ensures o.eval_id == (if IdOk(pp) then EvalId(pp) else "")
  // SPEC S4
  ensures o.mandate_hash == (if MandateOk(pp) then MandateHash(pp) else "")
  // SPEC S5
  ensures o.policy_id == (if MandateOk(pp) then (if PolicyOk(pp) then PolicyId(pp) else "") else "")
  // SPEC S6
  ensures o.claim_strength == (if !HashOk(pp) then "missing" else if MandateOk(pp) then "mandate-bound" else "hash-only")
  // SPEC S8
  ensures o.verify_instructions == (if HashOk(pp) then "Recompute SHA-256 of the referenced " + EvalFormat(pp) + " eval log bytes and confirm it equals " + EvalHash(pp) + "; this receipt is VERIFY-ONLY and does not re-run, re-score, or grade the eval." else "")
  // SPEC S9
  ensures o.not_proven_len == 4
  // CANDIDATE S10
  ensures HashOk(pp) ==> o.claim_strength != "missing"
  // N1 nullable eval_log_hash
  ensures o.eval_log_hash_out == (if HashOk(pp) then Some(EvalHash(pp)) else Null)
  // N2 nullable eval_id (an empty string stays a string)
  ensures o.eval_id_out == (if IdOk(pp) then Some(EvalId(pp)) else Null)
  // N3 mandate_reference null iff not bound
  ensures o.mandate_reference.MRefNull? <==> !MandateOk(pp)
  // N4 bound mandate hash
  ensures o.mandate_reference.MRef? ==> o.mandate_reference.work_mandate_hash == MandateHash(pp)
  // N5 nullable policy_id
  ensures o.mandate_reference.MRef? ==> o.mandate_reference.policy_id == (if PolicyOk(pp) then Some(PolicyId(pp)) else Null)
  // N6 nullable verify_instructions
  ensures o.verify_instructions_out == (if HashOk(pp) then Some(o.verify_instructions) else Null)
  // N7 not_proven length
  ensures |o.not_proven| == o.not_proven_len
  // N not_proven 0 item
  ensures 0 < |o.not_proven| ==> o.not_proven[0].item == Name0()
  // N not_proven 0 detail
  ensures 0 < |o.not_proven| ==> o.not_proven[0].detail == Detail0()
  // N not_proven 1 item
  ensures 1 < |o.not_proven| ==> o.not_proven[1].item == Name1()
  // N not_proven 1 detail
  ensures 1 < |o.not_proven| ==> o.not_proven[1].detail == Detail1()
  // N not_proven 2 item
  ensures 2 < |o.not_proven| ==> o.not_proven[2].item == Name2()
  // N not_proven 2 detail
  ensures 2 < |o.not_proven| ==> o.not_proven[2].detail == Detail2()
  // N not_proven 3 item
  ensures 3 < |o.not_proven| ==> o.not_proven[3].item == Name3()
  // N not_proven 3 detail
  ensures 3 < |o.not_proven| ==> o.not_proven[3].detail == Detail3()
{
  var log: Log := if pp.PObj? then pp.eval_log else LogNonObj;
  var mand: Mandate := if pp.PObj? then pp.mandate_reference else MandNonObj;
  var hashOk: bool := log.LogObj? && IsSha256(log.hash);
  var evalHash: seq<char> := if hashOk then log.hash.s else "";
  var evalFormat: seq<char> := if log.LogObj? && log.format.VStr? && |log.format.s| > 0 then log.format.s else "inspect_ai_eval_log";
  var idOk: bool := log.LogObj? && log.eval_id.VStr?;
  var evalId: seq<char> := if idOk then log.eval_id.s else "";
  var mandateOk: bool := mand.MandObj? && IsSha256(mand.work_mandate_hash);
  var mandateHash: seq<char> := if mandateOk then mand.work_mandate_hash.s else "";
  var policyOk: bool := mand.MandObj? && mand.policy_id.VStr?;
  var policyId: seq<char> := if mandateOk && policyOk then mand.policy_id.s else "";
  var bound: bool := hashOk && mandateOk;
  var att: seq<char> := if hashOk then "ATTESTED" else "INSUFFICIENT_EVIDENCE";
  var vi: seq<char> := if hashOk then "Recompute SHA-256 of the referenced " + evalFormat + " eval log bytes and confirm it equals " + evalHash + "; this receipt is VERIFY-ONLY and does not re-run, re-score, or grade the eval." else "";
  var notProven: seq<Item> := [
    Item(Name0(), Detail0()),
    Item(Name1(), Detail1()),
    Item(Name2(), Detail2()),
    Item(Name3(), Detail3())
  ];
  var mref: MandRef := if mandateOk then MRef(mandateHash, if policyOk then Some(policyId) else Null) else MRefNull;
  o := Out(att,
           evalHash,
           evalFormat,
           evalId,
           mandateHash,
           policyId,
           if !hashOk then "missing" else if bound then "mandate-bound" else "hash-only",
           vi,
           4,
           if hashOk then Some(evalHash) else Null,
           if idOk then Some(evalId) else Null,
           mref,
           if hashOk then Some(vi) else Null,
           notProven);
}

method TwinComputeFull(pp: Params) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Params)
{
  var o := TwinCompute(pp);
  assert o.attestation == (if HashOk(pp) then "ATTESTED" else "INSUFFICIENT_EVIDENCE");
  assert o.eval_log_hash == (if HashOk(pp) then EvalHash(pp) else "");
  assert o.eval_format == EvalFormat(pp);
  assert o.eval_id == (if IdOk(pp) then EvalId(pp) else "");
  assert o.mandate_hash == (if MandateOk(pp) then MandateHash(pp) else "");
  assert o.policy_id == (if MandateOk(pp) then (if PolicyOk(pp) then PolicyId(pp) else "") else "");
  assert o.claim_strength == (if !HashOk(pp) then "missing" else if MandateOk(pp) then "mandate-bound" else "hash-only");
  assert o.verify_instructions == (if HashOk(pp) then "Recompute SHA-256 of the referenced " + EvalFormat(pp) + " eval log bytes and confirm it equals " + EvalHash(pp) + "; this receipt is VERIFY-ONLY and does not re-run, re-score, or grade the eval." else "");
  assert o.not_proven_len == 4;
  assert HashOk(pp) ==> o.claim_strength != "missing";
  assert o.eval_log_hash_out == (if HashOk(pp) then Some(EvalHash(pp)) else Null);
  assert o.eval_id_out == (if IdOk(pp) then Some(EvalId(pp)) else Null);
  assert o.mandate_reference.MRefNull? <==> !MandateOk(pp);
  assert o.mandate_reference.MRef? ==> o.mandate_reference.work_mandate_hash == MandateHash(pp);
  assert o.mandate_reference.MRef? ==> o.mandate_reference.policy_id == (if PolicyOk(pp) then Some(PolicyId(pp)) else Null);
  assert o.verify_instructions_out == (if HashOk(pp) then Some(o.verify_instructions) else Null);
  assert |o.not_proven| == o.not_proven_len;
  assert 0 < |o.not_proven| ==> o.not_proven[0].item == Name0();
  assert 0 < |o.not_proven| ==> o.not_proven[0].detail == Detail0();
  assert 1 < |o.not_proven| ==> o.not_proven[1].item == Name1();
  assert 1 < |o.not_proven| ==> o.not_proven[1].detail == Detail1();
  assert 2 < |o.not_proven| ==> o.not_proven[2].item == Name2();
  assert 2 < |o.not_proven| ==> o.not_proven[2].detail == Detail2();
  assert 3 < |o.not_proven| ==> o.not_proven[3].item == Name3();
  assert 3 < |o.not_proven| ==> o.not_proven[3].detail == Detail3();
}

method AssertOutputPins(pp: Params)
{
  var o := TwinCompute(pp);
  assert o.attestation == (if HashOk(pp) then "ATTESTED" else "INSUFFICIENT_EVIDENCE");
  assert o.eval_log_hash == (if HashOk(pp) then EvalHash(pp) else "");
  assert o.eval_format == EvalFormat(pp);
  assert o.eval_id == (if IdOk(pp) then EvalId(pp) else "");
  assert o.mandate_hash == (if MandateOk(pp) then MandateHash(pp) else "");
  assert o.policy_id == (if MandateOk(pp) then (if PolicyOk(pp) then PolicyId(pp) else "") else "");
  assert o.claim_strength == (if !HashOk(pp) then "missing" else if MandateOk(pp) then "mandate-bound" else "hash-only");
  assert o.verify_instructions == (if HashOk(pp) then "Recompute SHA-256 of the referenced " + EvalFormat(pp) + " eval log bytes and confirm it equals " + EvalHash(pp) + "; this receipt is VERIFY-ONLY and does not re-run, re-score, or grade the eval." else "");
  assert o.not_proven_len == 4;
}

method AssertWeakestLink(pp: Params)
{
  var o := TwinCompute(pp);
  assert HashOk(pp) ==> o.claim_strength != "missing";
  assert !HashOk(pp) ==> o.claim_strength == "missing";
  assert !HashOk(pp) ==> o.attestation == "INSUFFICIENT_EVIDENCE";
  assert HashOk(pp) && MandateOk(pp) ==> o.claim_strength == "mandate-bound";
}
