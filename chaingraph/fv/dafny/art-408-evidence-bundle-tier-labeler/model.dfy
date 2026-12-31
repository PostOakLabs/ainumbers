// art-408-evidence-bundle-tier-labeler: exact model of compute() for the OCG tier label.
// Strings compared by the tool are sequences of UTF-16 code units; echoed values are returned by position.

datatype TierLabel = Unlabeled | OcgVerify | OcgExecute | OcgProve

datatype JStr = NoStr | Str(s: seq<int>)
datatype Val = Val(truthy: bool, key: seq<int>)
datatype Rec = Rec(subject: JStr, rtype: JStr, role: JStr, id: Val, reason: Val, decision: Val, ts: Val)
datatype Pick = Pick(idx: int, fromReason: bool)
datatype Bundle = Bundle(reviewers: seq<int>, approvers: seq<int>, annotations: seq<Pick>, timestamps: seq<int>, rationale: int)

const APPROVAL_TEXT: seq<int> := [97, 112, 112, 114, 111, 118, 97, 108]
const REVIEWER_TEXT: seq<int> := [114, 101, 118, 105, 101, 119, 101, 114]
const ANNOTATION_TEXT: seq<int> := [97, 110, 110, 111, 116, 97, 116, 105, 111, 110]
const OVERRIDE_TEXT: seq<int> := [111, 118, 101, 114, 114, 105, 100, 101]

predicate IsReviewer(r: Rec, h: seq<int>) { r.subject == Str(h) && r.rtype == Str(APPROVAL_TEXT) && r.role == Str(REVIEWER_TEXT) }
predicate IsApprover(r: Rec, h: seq<int>) { r.subject == Str(h) && r.rtype == Str(APPROVAL_TEXT) && r.role != Str(REVIEWER_TEXT) }
predicate IsAnnotation(r: Rec, h: seq<int>) { r.subject == Str(h) && r.rtype == Str(ANNOTATION_TEXT) }
predicate IsOverride(r: Rec, h: seq<int>) { r.subject == Str(h) && r.rtype == Str(OVERRIDE_TEXT) }
predicate Wanted(r: Rec, h: seq<int>, reviewer: bool) { (if reviewer then IsReviewer(r, h) else IsApprover(r, h)) && r.id.truthy }

// Indices of the first record per distinct identity, in record order.
function {:isolate_assertions} Ids(rs: seq<Rec>, h: seq<int>, reviewer: bool, i: int, seen: set<seq<int>>): seq<int>
  requires 0 <= i <= |rs|
  decreases |rs| - i
  ensures forall k :: k in Ids(rs, h, reviewer, i, seen) ==> i <= k < |rs| && Wanted(rs[k], h, reviewer) && rs[k].id.key !in seen
{
  if i == |rs| then []
  else if Wanted(rs[i], h, reviewer) && rs[i].id.key !in seen then
    var rest := Ids(rs, h, reviewer, i + 1, seen + {rs[i].id.key});
    [i] + rest
  else Ids(rs, h, reviewer, i + 1, seen)
}

function Annotations(rs: seq<Rec>, h: seq<int>, i: int): seq<Pick>
  requires 0 <= i <= |rs|
  decreases |rs| - i
  ensures forall p :: p in Annotations(rs, h, i) ==> i <= p.idx < |rs| && IsAnnotation(rs[p.idx], h) && p.fromReason == rs[p.idx].reason.truthy && (rs[p.idx].reason.truthy || rs[p.idx].decision.truthy)
{
  if i == |rs| then []
  else if IsAnnotation(rs[i], h) && (rs[i].reason.truthy || rs[i].decision.truthy) then [Pick(i, rs[i].reason.truthy)] + Annotations(rs, h, i + 1)
  else Annotations(rs, h, i + 1)
}

function Stamps(rs: seq<Rec>, h: seq<int>, i: int): seq<int>
  requires 0 <= i <= |rs|
  decreases |rs| - i
  ensures forall k :: k in Stamps(rs, h, i) ==> i <= k < |rs| && rs[k].subject == Str(h) && rs[k].ts.truthy
{
  if i == |rs| then []
  else if rs[i].subject == Str(h) && rs[i].ts.truthy then
    var rest := Stamps(rs, h, i + 1);
    [i] + rest
  else Stamps(rs, h, i + 1)
}

// Index of the first override record for the subject, -1 when none.
function FirstOverride(rs: seq<Rec>, h: seq<int>, i: int): int
  requires 0 <= i <= |rs|
  decreases |rs| - i
  ensures FirstOverride(rs, h, i) == -1 || (i <= FirstOverride(rs, h, i) < |rs| && IsOverride(rs[FirstOverride(rs, h, i)], h))
{
  if i == |rs| then -1
  else if IsOverride(rs[i], h) then i
  else FirstOverride(rs, h, i + 1)
}

function RationaleIndex(rs: seq<Rec>, h: seq<int>): int
{
  var k := FirstOverride(rs, h, 0);
  if k != -1 && rs[k].reason.truthy then k else -1
}

function BundleOf(rs: seq<Rec>, h: seq<int>): Bundle
{
  Bundle(Ids(rs, h, true, 0, {}), Ids(rs, h, false, 0, {}), Annotations(rs, h, 0), Stamps(rs, h, 0), RationaleIndex(rs, h))
}

datatype MaybeBundle = NoBundle | SomeBundle(subject: seq<int>, result: string, entries: Bundle)
datatype Inp = Inp(toolId: JStr, hash: JStr, proofRefs: seq<JStr>, ew: bool, eh: bool, ce: bool, mg: bool, cp: bool, records: seq<Rec>)
datatype Out = Out(
  tool_id_given: bool,
  hash_given: bool,
  envelope_well_formed: bool,
  execution_hash_recomputes: bool,
  chain_execution_valid: bool,
  mandate_gates_valid: bool,
  compute_integrity_proof_valid: bool,
  tier_label: string,
  eligible_tiers: seq<string>,
  proof_refs: seq<int>,
  proof_ref_count: int,
  ha: MaybeBundle,
  note: string,
  disambiguation: string
)

const NOTE: string := "The tiered label re-expresses existing §15 gate-pass results; it adds no new gate and mints no new trust claim (SPEC.md §SIDECAR.1)."
const DISAMBIGUATION: string := "This node does not re-run §1/§4/§18/§21/§22 gates itself -- gate_results is a caller declaration of prior gate outcomes for the referenced artifact, not independently re-verified here."

function VerifyOk(ew: bool, eh: bool): bool { ew && eh }
function ExecuteOk(ew: bool, eh: bool, ce: bool, mg: bool): bool
{
  VerifyOk(ew, eh) && ce && mg
}
function ProveOk(ew: bool, eh: bool, ce: bool, mg: bool, cp: bool): bool
{
  ExecuteOk(ew, eh, ce, mg) && cp
}
function TierOf(ew: bool, eh: bool, ce: bool, mg: bool, cp: bool): TierLabel
{
  if ProveOk(ew, eh, ce, mg, cp) then OcgProve
  else if ExecuteOk(ew, eh, ce, mg) then OcgExecute
  else if VerifyOk(ew, eh) then OcgVerify else Unlabeled
}
function EligibleCount(ew: bool, eh: bool, ce: bool, mg: bool, cp: bool): int
{
  (if VerifyOk(ew, eh) then 1 else 0) +
  (if ExecuteOk(ew, eh, ce, mg) then 1 else 0) +
  (if ProveOk(ew, eh, ce, mg, cp) then 1 else 0)
}

lemma TierCumulative(ew: bool, eh: bool, ce: bool, mg: bool, cp: bool)
  ensures VerifyOk(ew, eh) || !ExecuteOk(ew, eh, ce, mg)
  ensures ExecuteOk(ew, eh, ce, mg) || !ProveOk(ew, eh, ce, mg, cp)
{
}

lemma TierLabelCases(ew: bool, eh: bool, ce: bool, mg: bool, cp: bool)
  ensures (TierOf(ew, eh, ce, mg, cp) == OcgProve) == ProveOk(ew, eh, ce, mg, cp)
  ensures (TierOf(ew, eh, ce, mg, cp) == OcgExecute) == (ExecuteOk(ew, eh, ce, mg) && !ProveOk(ew, eh, ce, mg, cp))
  ensures (TierOf(ew, eh, ce, mg, cp) == OcgVerify) == (VerifyOk(ew, eh) && !ExecuteOk(ew, eh, ce, mg))
  ensures (TierOf(ew, eh, ce, mg, cp) == Unlabeled) == !VerifyOk(ew, eh)
{
}

lemma EligibleCountRange(ew: bool, eh: bool, ce: bool, mg: bool, cp: bool)
  ensures 0 <= EligibleCount(ew, eh, ce, mg, cp)
  ensures EligibleCount(ew, eh, ce, mg, cp) <= 3
{
}

function TierName(t: TierLabel): string
{
  match t
  case Unlabeled => "UNLABELED"
  case OcgVerify => "OCG-Verify"
  case OcgExecute => "OCG-Execute"
  case OcgProve => "OCG-Prove"
}

function Label(i: Inp): string
{
  TierName(TierOf(i.ew, i.eh, i.ce, i.mg, i.cp))
}

// positions of the non-empty text entries, in order
function KeptRefs(refs: seq<JStr>, i: nat): seq<int>
  decreases |refs| - i
{
  if i >= |refs| then []
  else if refs[i].Str? && |refs[i].s| > 0 then [i] + KeptRefs(refs, i + 1)
  else KeptRefs(refs, i + 1)
}

predicate HasHash(i: Inp)
{
  i.hash.Str? && |i.hash.s| > 0
}

method TwinCompute(i: Inp) returns (o: Out)
  ensures o.tool_id_given == i.toolId.Str?
  ensures o.hash_given == i.hash.Str?
  ensures o.envelope_well_formed == i.ew
  ensures o.execution_hash_recomputes == i.eh
  ensures o.chain_execution_valid == i.ce
  ensures o.mandate_gates_valid == i.mg
  ensures o.compute_integrity_proof_valid == i.cp
  ensures o.tier_label == (if i.ew && i.eh && i.ce && i.mg && i.cp then "OCG-Prove" else if i.ew && i.eh && i.ce && i.mg then "OCG-Execute" else if i.ew && i.eh then "OCG-Verify" else "UNLABELED")
  ensures o.eligible_tiers == (if i.ew && i.eh then ["OCG-Verify"] else []) + (if i.ew && i.eh && i.ce && i.mg then ["OCG-Execute"] else []) + (if i.ew && i.eh && i.ce && i.mg && i.cp then ["OCG-Prove"] else [])
  ensures o.proof_refs == KeptRefs(i.proofRefs, 0)
  ensures o.proof_ref_count == |o.proof_refs|
  ensures o.ha.SomeBundle? == (HasHash(i) && |i.records| > 0)
  ensures o.ha.SomeBundle? ==> o.ha.subject == i.hash.s
  ensures o.ha.SomeBundle? ==> o.ha.result == o.tier_label
  ensures o.ha.SomeBundle? ==> o.ha.entries.reviewers == Ids(i.records, i.hash.s, true, 0, {})
  ensures o.ha.SomeBundle? ==> o.ha.entries.approvers == Ids(i.records, i.hash.s, false, 0, {})
  ensures o.ha.SomeBundle? ==> o.ha.entries.annotations == Annotations(i.records, i.hash.s, 0)
  ensures o.ha.SomeBundle? ==> o.ha.entries.timestamps == Stamps(i.records, i.hash.s, 0)
  ensures o.ha.SomeBundle? ==> o.ha.entries.rationale == RationaleIndex(i.records, i.hash.s)
  ensures o.note == NOTE
  ensures o.disambiguation == DISAMBIGUATION
{
  var tiers := (if VerifyOk(i.ew, i.eh) then ["OCG-Verify"] else []) + (if ExecuteOk(i.ew, i.eh, i.ce, i.mg) then ["OCG-Execute"] else []) + (if ProveOk(i.ew, i.eh, i.ce, i.mg, i.cp) then ["OCG-Prove"] else []);
  var lbl := Label(i);
  var ha := NoBundle;
  if HasHash(i) && |i.records| > 0 {
    ha := SomeBundle(i.hash.s, lbl, BundleOf(i.records, i.hash.s));
  }
  var kept := KeptRefs(i.proofRefs, 0);
  o := Out(i.toolId.Str?, i.hash.Str?, i.ew, i.eh, i.ce, i.mg, i.cp, lbl, tiers, kept, |kept|, ha, NOTE, DISAMBIGUATION);
}

method TwinComputeFull(i: Inp) returns (o: Out)
{
  o := TwinCompute(i);
}

method AssertSpec(i: Inp)
{
  var o := TwinCompute(i);
  assert o.tool_id_given == i.toolId.Str?;
  assert o.hash_given == i.hash.Str?;
  assert o.envelope_well_formed == i.ew;
  assert o.execution_hash_recomputes == i.eh;
  assert o.chain_execution_valid == i.ce;
  assert o.mandate_gates_valid == i.mg;
  assert o.compute_integrity_proof_valid == i.cp;
  assert o.tier_label == (if i.ew && i.eh && i.ce && i.mg && i.cp then "OCG-Prove" else if i.ew && i.eh && i.ce && i.mg then "OCG-Execute" else if i.ew && i.eh then "OCG-Verify" else "UNLABELED");
  assert o.eligible_tiers == (if i.ew && i.eh then ["OCG-Verify"] else []) + (if i.ew && i.eh && i.ce && i.mg then ["OCG-Execute"] else []) + (if i.ew && i.eh && i.ce && i.mg && i.cp then ["OCG-Prove"] else []);
  assert o.proof_refs == KeptRefs(i.proofRefs, 0);
  assert o.proof_ref_count == |o.proof_refs|;
  assert o.ha.SomeBundle? == (HasHash(i) && |i.records| > 0);
  assert o.ha.SomeBundle? ==> o.ha.subject == i.hash.s;
  assert o.ha.SomeBundle? ==> o.ha.result == o.tier_label;
  assert o.ha.SomeBundle? ==> o.ha.entries.reviewers == Ids(i.records, i.hash.s, true, 0, {});
  assert o.ha.SomeBundle? ==> o.ha.entries.approvers == Ids(i.records, i.hash.s, false, 0, {});
  assert o.ha.SomeBundle? ==> o.ha.entries.annotations == Annotations(i.records, i.hash.s, 0);
  assert o.ha.SomeBundle? ==> o.ha.entries.timestamps == Stamps(i.records, i.hash.s, 0);
  assert o.ha.SomeBundle? ==> o.ha.entries.rationale == RationaleIndex(i.records, i.hash.s);
  assert o.note == NOTE;
  assert o.disambiguation == DISAMBIGUATION;
}
