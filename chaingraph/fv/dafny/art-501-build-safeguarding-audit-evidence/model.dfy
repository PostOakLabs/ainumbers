// Model of compute() in art-501-build-safeguarding-audit-evidence: the output_payload.
// Text is a sequence of UTF-16 code units (seq<int>); JSON values are the datatype J.
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype Day = Day(ref: seq<int>, asof: MText, rtype: seq<int>, verdict: seq<int>, dir: seq<int>, diff: MText, req: MText, res: MText, cur: seq<int>, within: bool, dated: bool)
datatype Ctx = CDay(cref: seq<int>, casof: MText, cdiff: MText, ccur: seq<int>) | CRef(cref: seq<int>) | CRefDate(cref: seq<int>, casof: MText) | CStream(stream: seq<int>) | CPinned(pinned: bool)
datatype Raw = Raw(src: seq<int>, rule: seq<int>, matter: seq<int>, resolving: seq<int>, decided: seq<int>, ctx: Ctx)
datatype Ex = Ex(ref: seq<int>, raw: Raw, resp: MText, present: bool)
datatype Role = Role(name: seq<int>, records: int, approvals: int, unsigned: int, rejections: int, ids: seq<seq<int>>, satisfied: bool, reason: seq<int>)
datatype Finding = Finding(code: seq<int>, role: seq<int>, id: MText, detail: seq<int>)
datatype Out = Out(firm: seq<int>, pstart: MText, pend: MText, bounds: bool, order: bool,
  shash: MText, preimage: J, pinned: bool, complete: bool, idsrc: seq<int>,
  days: seq<Day>, nrec: int, nshort: int, nexcess: int, nunstated: int, noutside: int, nundated: int,
  msupplied: bool, mverdict: seq<int>, streams: int, coherent: int, incoherent: int, nopen: int, exemption: J,
  ex: seq<Ex>, roles: seq<Role>, nsat: int, trailOk: bool, over: int, foreign: int, overrides: int, findings: seq<Finding>,
  present: seq<bool>, missing: seq<seq<int>>, packOk: bool, rationale: seq<seq<int>>, fixed: J)

// ---- JSON access, trimming, dates and number text (shared with the clauses) ----
function Look(ps: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |ps| { if |ps| == 0 then None else if ps[0].0 == k then Some(ps[0].1) else Look(ps[1..], k) }
function Get(v: J, k: seq<int>): Opt { if v.JObj? then Look(v.o, k) else None }
function P(pp: Opt): J { if pp.Some? && pp.v.JObj? then pp.v else JObj([]) }
function ObjOr(x: Opt): J { if x.Some? && x.v.JObj? then x.v else JObj([]) }
function ArrOr(x: Opt): seq<J> { if x.Some? && x.v.JArr? then x.v.a else [] }
function EchoOf(x: Opt): J { if x.Some? then x.v else JNull }
predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }
predicate NES(x: Opt) { x.Some? && x.v.JStr? && |Trim(x.v.s)| > 0 }
function StrOr(x: Opt, fb: seq<int>): seq<int> { if NES(x) then Trim(x.v.s) else fb }
function StrN(x: Opt): MText { if NES(x) then AText(Trim(x.v.s)) else NoText }
predicate Dg(c: int) { 48 <= c <= 57 }
predicate IsoShape(s: seq<int>) { |s| == 10 && Dg(s[0]) && Dg(s[1]) && Dg(s[2]) && Dg(s[3]) && s[4] == 45 && Dg(s[5]) && Dg(s[6]) && s[7] == 45 && Dg(s[8]) && Dg(s[9]) }
function Iso(x: Opt): MText { if x.Some? && x.v.JStr? && IsoShape(x.v.s) then AText(x.v.s) else NoText }
predicate Lt(a: seq<int>, b: seq<int>) decreases |a| { if |a| == 0 then |b| > 0 else if |b| == 0 then false else if a[0] != b[0] then a[0] < b[0] else Lt(a[1..], b[1..]) }
function NatText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
function IntText(n: int): seq<int> { if n < 0 then [45] + NatText(-n) else NatText(n) }
function SafeInt(x: Opt): int { if x.Some? && x.v.JNum? && x.v.r == x.v.r.Floor as real && -9007199254740991.0 <= x.v.r <= 9007199254740991.0 then x.v.r.Floor else 0 }
function Plural(n: int): seq<int> { if n == 1 then [] else U("s") }
function Filter(xs: seq<J>, f: J -> bool): seq<J> decreases |xs| { if |xs| == 0 then [] else (if f(xs[0]) then [xs[0]] else []) + Filter(xs[1..], f) }

// ---- fixed texts ----
const AUD := U("The safeguarding auditor appointed for the engagement, on the firm's own books and records. This tool does not decide it.")
const FIRMD := U("The firm, from its own books and records. This tool does not decide it.")
const SRC499 := U("art-499-check-safeguarding-reconciliation")
const SRC500 := U("art-500-classify-safeguarding-method")
const SRC502 := U("art-502-bind-attested-subject")
const ASKED := U("The input the classifier named as resolving this question.")
const RJ := U("A rejection record is present for this role over this subject, which blocks the role outright.")
const RS := U("At least one signed approval record names a distinct identity in this role over this subject.")
const RU := U("Approval records were supplied for this role but none carries a §16 proof bound to the named identity. An unsigned approval record is not conformant §27 evidence, so the role is held rather than passed.")
const RN := U("No qualifying approval record for this role over this subject. Absent evidence holds; it is never a fall-through pass.")
const DAGENT := U("An agent identity filed this approval and carries no explicit human-role mandate, so under SPEC.md §27.8 it does not satisfy the role. The record is carried in the pack and is not counted toward the trail.")
const DSELF := U("The same identity appears as both preparer and approver of this subject. The records are counted as supplied, and the concentration is reported here as a matter for the auditor rather than resolved by this tool.")
// The fixed parts of the output: rule set, report vocabulary, citations, the two open opinion slots and fixed texts.
opaque function Fixed(): J {
  JObj([(U("ruleset"), JObj([(U("ruleset_id"), JStr(U("FCA-CASS15-PS25-12"))), (U("ruleset_label"), JStr(U("FCA CASS 15 safeguarding rules, as made by PS25/12"))), (U("in_force_from"), JStr(U("2026-05-07"))), (U("field_set_version"), JStr(U("1.0.0"))), (U("sourced_from"), JStr(U("handbook.fca.org.uk"))), (U("sourced_on"), JStr(U("2026-07-30")))])), (U("report_vocabulary"), JObj([(U("assurance_basis"), JStr(U("reasonable_assurance"))), (U("opinion_refs"), JArr([JStr(U("systems_adequacy_throughout_period")), JStr(U("compliance_at_period_end"))])), (U("permitted_opinion_outcomes"), JArr([JStr(U("unmodified")), JStr(U("qualified")), JStr(U("adverse"))])), (U("exception_schedule_key"), JStr(U("rule_reference"))), (U("management_response_required_per_item"), JBool(true)), (U("vocabulary_basis"), JStr(U("The safeguarding assurance report is a reasonable assurance engagement stating two opinions, systems adequacy throughout the period and compliance at the period end, with exceptions listed against the individual rule reference and a management response recorded against each item. This pack uses those names so its output pastes into the engagement rather than into a format we invented."))), (U("sourced_from"), JStr(U("handbook.fca.org.uk"))), (U("sourced_on"), JStr(U("2026-07-30")))])), (U("citations"), JObj([(U("safeguarding_audit"), JObj([(U("scheme"), JStr(U("fca-handbook"))), (U("id"), JStr(U("SUP 3A"))), (U("in_force_from"), JStr(U("2026-05-07"))), (U("mapped_by"), JStr(U("AINumbers CASS15-K-2"))), (U("mapped_at"), JStr(U("2026-07-30"))), (U("uri"), JStr(U("https://handbook.fca.org.uk/handbook/SUP/3A/")))])), (U("safeguarding_resource"), JObj([(U("scheme"), JStr(U("fca-handbook"))), (U("id"), JStr(U("CASS 15.8.26R"))), (U("in_force_from"), JStr(U("2026-05-07"))), (U("mapped_by"), JStr(U("AINumbers CASS15-K-2"))), (U("mapped_at"), JStr(U("2026-07-30"))), (U("uri"), JStr(U("https://handbook.fca.org.uk/handbook/cass15/cass15s8")))])), (U("safeguarding_requirement"), JObj([(U("scheme"), JStr(U("fca-handbook"))), (U("id"), JStr(U("CASS 15.8.29G"))), (U("in_force_from"), JStr(U("2026-05-07"))), (U("mapped_by"), JStr(U("AINumbers CASS15-K-2"))), (U("mapped_at"), JStr(U("2026-07-30"))), (U("uri"), JStr(U("https://handbook.fca.org.uk/handbook/cass15/cass15s8")))])), (U("internal_frequency"), JObj([(U("scheme"), JStr(U("fca-handbook"))), (U("id"), JStr(U("CASS 15.8.19R"))), (U("in_force_from"), JStr(U("2026-05-07"))), (U("mapped_by"), JStr(U("AINumbers CASS15-K-2"))), (U("mapped_at"), JStr(U("2026-07-30"))), (U("uri"), JStr(U("https://handbook.fca.org.uk/handbook/cass15/cass15s8")))])), (U("external_frequency"), JObj([(U("scheme"), JStr(U("fca-handbook"))), (U("id"), JStr(U("CASS 15.8.42R"))), (U("in_force_from"), JStr(U("2026-05-07"))), (U("mapped_by"), JStr(U("AINumbers CASS15-K-2"))), (U("mapped_at"), JStr(U("2026-07-30"))), (U("uri"), JStr(U("https://handbook.fca.org.uk/handbook/cass15/cass15s8")))])), (U("discrepancy_treatment"), JObj([(U("scheme"), JStr(U("fca-handbook"))), (U("id"), JStr(U("CASS 15.8.50R"))), (U("in_force_from"), JStr(U("2026-05-07"))), (U("mapped_by"), JStr(U("AINumbers CASS15-K-2"))), (U("mapped_at"), JStr(U("2026-07-30"))), (U("uri"), JStr(U("https://handbook.fca.org.uk/handbook/cass15/cass15s8")))]))])), (U("auditor_opinions"), JArr([JObj([(U("opinion_ref"), JStr(U("systems_adequacy_throughout_period"))), (U("opinion_question"), JStr(U("Whether the firm maintained systems adequate to enable it to comply with the safeguarding rules throughout the audit period."))), (U("outcome"), JStr(U("not_expressed_by_this_tool"))), (U("permitted_outcomes"), JArr([JStr(U("unmodified")), JStr(U("qualified")), JStr(U("adverse"))])), (U("assurance_basis"), JStr(U("reasonable_assurance"))), (U("decided_by"), JStr(U("The safeguarding auditor appointed for the engagement, on the firm's own books and records. This tool does not decide it."))), (U("citation_id"), JStr(U("SUP 3A")))]), JObj([(U("opinion_ref"), JStr(U("compliance_at_period_end"))), (U("opinion_question"), JStr(U("Whether the firm was in compliance with the safeguarding rules at the date as at which the report is made."))), (U("outcome"), JStr(U("not_expressed_by_this_tool"))), (U("permitted_outcomes"), JArr([JStr(U("unmodified")), JStr(U("qualified")), JStr(U("adverse"))])), (U("assurance_basis"), JStr(U("reasonable_assurance"))), (U("decided_by"), JStr(U("The safeguarding auditor appointed for the engagement, on the firm's own books and records. This tool does not decide it."))), (U("citation_id"), JStr(U("SUP 3A")))])])), (U("held_by"), JArr([JStr(U("The firm officer who prepared the reconciliation export.")), JStr(U("The qualified auditor engaged to review it.")), JStr(U("The firm officer with legally effective sign-off."))])), (U("override_handling"), JStr(U("A §27.5 override is time-boxed and its expiry can only be judged against an instant. This kernel reads no clock, so an override record NEVER satisfies a required role here and is reported instead. On expiry an override lapses and the underlying policy reverts; it can never become a silent permanent auto-pass through this surface."))), (U("distinctness_basis"), JStr(U("Roles count DISTINCT identity.id (SPEC.md §27.3), never records and never signing keys. One human rotating keys, or signing twice, counts once."))), (U("evidence_details"), JArr([JStr(U("A declared audit period with a start date and an end date in order.")), JStr(U("The §27.4 subject identifier for the firm's reconciliation export, computed by art-502.")), JStr(U("Reconciliation results across the audit period.")), JStr(U("The safeguarding method classification for the firm's funds streams.")), JStr(U("A signed preparer, reviewer and approver trail over the attested subject.")), JStr(U("A management response recorded against every item in the exception schedule."))])), (U("no_arithmetic_claim"), JStr(U("The attested-artifact subject this pack is bound to evidences producer pinning, input binding and content integrity. It carries no §18 compute proof and no §16/§17 re-execution claim, and it never evidences that the arithmetic inside the firm's reconciliation export is correct. This artifact deliberately omits replay_verified rather than setting it false, because no replay was attempted."))), (U("not_a_filing"), JStr(U("This is evidence assembled for a safeguarding audit engagement. It is not a regulatory filing, it is not submittable to the FCA, it does not reproduce the prescribed report as a fillable form, and it does not discharge the audit. An approval record inside it is evidence of a human act, never a claim that any regulator has accepted anything."))), (U("note"), JStr(U("Deterministic UK CASS 15 safeguarding audit evidence pack. Single-run and stateless: it holds no records, runs on no schedule, and retains nothing. It assembles reconciliation results, the safeguarding method classification, a schedule of matters for the auditor keyed by rule reference, and the §27 accountability trail over an attested-artifact subject computed by art-502 and echoed here rather than recomputed. It recomputes no safeguarding arithmetic, records no breach, and expresses neither of the two audit opinions, which belong to the safeguarding auditor. It is not a filing and not legal advice."))), (U("minor_unit_exponent"), JNum(2.0)), (U("subject_constants"), JObj([(U("binding_source_tool_id"), JStr(U("art-502-bind-attested-subject"))), (U("subject_recomputed_here"), JBool(false)), (U("subject_class"), JStr(U("attested_artifact")))])), (U("required_roles"), JArr([JStr(U("preparer")), JStr(U("reviewer")), JStr(U("approver"))])), (U("roles_required_count"), JNum(3.0)), (U("classification"), JStr(U("matter_for_the_auditor"))), (U("status_satisfied"), JStr(U("satisfied"))), (U("status_hold"), JStr(U("hold")))])
}

// ---- reconciliation results ----
predicate Within(d: MText, s: MText, e: MText) { d.AText? && !(s.AText? && Lt(d.t, s.t)) && !(e.AText? && Lt(e.t, d.t)) }
function DayOf(i: nat, raw: J, s: MText, e: MText): Day {
  var r := ObjOr(Some(raw));
  var a := Iso(Get(r, U("as_of_date")));
  Day(StrOr(Get(r, U("entry_ref")), U("RECON-") + NatText(i + 1)), a, StrOr(Get(r, U("reconciliation_type")), U("unstated")), StrOr(Get(r, U("verdict")), U("unstated")),
      StrOr(Get(r, U("difference_direction")), U("unstated")), StrN(Get(r, U("difference_display"))), StrN(Get(r, U("safeguarding_requirement_display"))),
      StrN(Get(r, U("safeguarding_resource_display"))), StrOr(Get(r, U("currency")), U("GBP")), Within(a, s, e), a.AText?)
}
opaque function Days(rs: seq<J>, s: MText, e: MText): seq<Day> { seq(|rs|, i requires 0 <= i < |rs| => DayOf(i, rs[i], s, e)) }
opaque function CountV(ds: seq<Day>, v: seq<int>): nat decreases |ds| { if |ds| == 0 then 0 else (if ds[0].verdict == v then 1 else 0) + CountV(ds[1..], v) }
opaque function CountOut(ds: seq<Day>): nat decreases |ds| { if |ds| == 0 then 0 else (if ds[0].dated && !ds[0].within then 1 else 0) + CountOut(ds[1..]) }
opaque function CountUndated(ds: seq<Day>): nat decreases |ds| { if |ds| == 0 then 0 else (if !ds[0].dated then 1 else 0) + CountUndated(ds[1..]) }

// ---- matters for the auditor ----
function DateOr(d: MText, fb: seq<int>): seq<int> { if d.AText? then d.t else fb }
function DayEx(d: Day, bounds: bool): seq<Raw> {
  (if d.verdict == U("shortfall") || d.verdict == U("excess") then [Raw(SRC499, U("CASS 15.8.50R"), U("A reconciliation on ") + DateOr(d.asof, U("an unstated date")) + U(" resolved to ") + d.verdict + U(" beyond the tolerance declared for it."), U("The firm's reconciliation working papers for that date, and the record of the action taken on the difference."), AUD, CDay(d.ref, d.asof, d.diff, d.cur))] else [])
  + (if !d.dated then [Raw(SRC499, U("CASS 15.8.19R"), U("A reconciliation result was supplied without an as-of date, so it cannot be placed inside or outside the audit period."), U("The as-of date of the reconciliation this result came from."), FIRMD, CRef(d.ref))]
     else if !d.within && bounds then [Raw(SRC499, U("CASS 15.8.19R"), U("A reconciliation result dated ") + DateOr(d.asof, U("null")) + U(" falls outside the declared audit period and is carried in the pack as supplied rather than dropped."), U("Either a corrected audit period, or confirmation that this result belongs to a different period."), FIRMD, CRefDate(d.ref, d.asof))] else [])
  + (if d.verdict == U("unstated") then [Raw(SRC499, U("CASS 15.8.29G"), U("A reconciliation entry was supplied without a verdict, so the pack carries no outcome for it."), U("The reconciliation verdict for that entry: reconciled, shortfall, or excess."), FIRMD, CRefDate(d.ref, d.asof))] else [])
}
opaque function DaysEx(ds: seq<Day>, bounds: bool): seq<Raw> decreases |ds| { if |ds| == 0 then [] else DayEx(ds[0], bounds) + DaysEx(ds[1..], bounds) }
function FindEx(sr: seq<int>, f: J): seq<Raw> {
  var x := ObjOr(Some(f));
  var oc := Get(x, U("outcome"));
  if oc == Some(JStr(U("incoherent"))) then [Raw(SRC500, StrOr(Get(x, U("citation_id")), U("CASS 15.8.26R")), Trim(U("Stream ") + sr + U(" carries facts that do not agree with the safeguarding method asserted for it. ") + StrOr(Get(x, U("basis")), [])), U("The account and instrument documentation for that stream."), AUD, CStream(sr))]
  else if oc == Some(JStr(U("judgment_required"))) then [Raw(SRC500, StrOr(Get(x, U("citation_id")), U("CASS 15.8.26R")), Trim(U("Stream ") + sr + U(" leaves a question undetermined on the facts supplied. ") + StrOr(Get(x, U("what_is_undetermined")), [])), StrOr(Get(x, U("resolving_input")), ASKED), StrOr(Get(x, U("decided_by")), AUD), CStream(sr))]
  else []
}
function FindsEx(sr: seq<int>, fs: seq<J>): seq<Raw> decreases |fs| { if |fs| == 0 then [] else FindEx(sr, fs[0]) + FindsEx(sr, fs[1..]) }
function DetEx(det: J): seq<Raw> {
  var d := ObjOr(Some(det));
  var sr := StrOr(Get(d, U("stream_ref")), U("UNLABELLED"));
  var rfd := ObjOr(Get(d, U("relevant_funds_determination")));
  FindsEx(sr, ArrOr(Get(d, U("method_findings"))))
  + (if Get(rfd, U("outcome")) == Some(JStr(U("judgment_required"))) then [Raw(SRC500, StrOr(Get(rfd, U("citation_id")), U("CASS 15.8.29G")), Trim(U("Whether stream ") + sr + U(" carries relevant funds is undetermined on the facts supplied. ") + StrOr(Get(rfd, U("what_is_undetermined")), [])), StrOr(Get(rfd, U("resolving_input")), ASKED), StrOr(Get(rfd, U("decided_by")), AUD), CStream(sr))] else [])
}
opaque function DetsEx(ds: seq<J>): seq<Raw> decreases |ds| { if |ds| == 0 then [] else DetEx(ds[0]) + DetsEx(ds[1..]) }
function SubjEx(complete: bool, pinned: bool, h: MText): seq<Raw> {
  if !complete then [Raw(SRC502, U("SUP 3A"), if h.NoText? then U("No attested-artifact subject was supplied, so the pack has nothing for the accountability records to name.") else U("The attested-artifact subject binding is incomplete, so the reconciliation export is bound less tightly than the subject class allows."), U("A complete art-502 binding over the firm's reconciliation export: a well-formed producer manifest_digest, an inputs digest, and the sealed output's content type and content digest."), FIRMD, CPinned(pinned))]
  else if !pinned then [Raw(SRC502, U("SUP 3A"), U("The producer of the reconciliation export is not pinned, so the binding covers the output but not the tool that made it."), U("A well-formed manifest_digest for the producer, supplied to art-502."), FIRMD, CPinned(false))]
  else []
}
opaque function Number(raws: seq<Raw>, resp: J): seq<Ex> {
  seq(|raws|, k requires 0 <= k < |raws| => var ref := U("EX-") + NatText(k + 1); var m := StrN(Get(resp, ref)); Ex(ref, raws[k], m, m.AText?))
}

// ---- accountability trail ----
function IdOf(r: J): MText { var idv := Get(r, U("identity")); if idv.Some? && idv.v.JObj? then StrN(Get(idv.v, U("id"))) else NoText }
predicate Conformant(r: J) {
  var sig := Get(r, U("audit_signature"));
  var proof := if sig.Some? && sig.v.JObj? then Get(sig.v, U("proof")) else None;
  var vmv := if proof.Some? then Get(proof.v, U("verificationMethod")) else None;
  var vm := if vmv.Some? && vmv.v.JStr? then vmv.v.s else [];
  var id := IdOf(r);
  proof.Some? && proof.v.JObj? && id.AText? && Get(proof.v, U("cryptosuite")) == Some(JStr(U("eddsa-jcs-2022"))) && |id.t| <= |vm| && vm[..|id.t|] == id.t
}
predicate Agent(r: J) { Get(ObjOr(Get(r, U("identity"))), U("actor_type")) == Some(JStr(U("agent"))) }
predicate Mandate(r: J) { Get(r, U("human_role_mandate")).Some? && Get(r, U("human_role_mandate")).v != JNull }
function IdsOf(rs: seq<J>): seq<seq<int>> decreases |rs| { if |rs| == 0 then [] else (if IdOf(rs[0]).AText? then [IdOf(rs[0]).t] else []) + IdsOf(rs[1..]) }
function Dedup(xs: seq<seq<int>>, seen: seq<seq<int>>): seq<seq<int>> decreases |xs| { if |xs| == 0 then seen else if xs[0] in seen then Dedup(xs[1..], seen) else Dedup(xs[1..], seen + [xs[0]]) }
function OfType(fs: seq<J>, t: seq<int>): seq<J> { Filter(fs, r => Get(r, U("record_type")) == Some(JStr(t))) }
function OfRole(fs: seq<J>, name: seq<int>): seq<J> { Filter(fs, r => Get(r, U("role")) == Some(JStr(name))) }
function Conf(fs: seq<J>): seq<J> { Filter(fs, r => Conformant(r)) }
function Counted(fs: seq<J>): seq<J> { Filter(fs, r => !(Agent(r) && !Mandate(r))) }
opaque function AgentF(name: seq<int>, fs: seq<J>): seq<Finding> decreases |fs| {
  if |fs| == 0 then [] else (if Agent(fs[0]) && !Mandate(fs[0]) then [Finding(U("HA_AGENT_WITHOUT_HUMAN_ROLE_MANDATE"), name, IdOf(fs[0]), DAGENT)] else []) + AgentF(name, fs[1..])
}
opaque function SelfF(pids: seq<seq<int>>, aids: seq<seq<int>>): seq<Finding> decreases |pids| {
  if |pids| == 0 then [] else (if pids[0] in aids then [Finding(U("HA_PREPARER_IS_ALSO_APPROVER"), U("approver"), AText(pids[0]), DSELF)] else []) + SelfF(pids[1..], aids)
}
opaque function RoleOf(name: seq<int>, fs: seq<J>): Role {
  var of := OfRole(fs, name);
  var ap := OfType(of, U("approval"));
  var rj := OfType(of, U("rejection"));
  var cf := Conf(ap);
  var ids := Dedup(IdsOf(Counted(cf)), []);
  var sat := |ids| >= 1 && |rj| == 0;
  var uns := |ap| - |cf|;
  Role(name, |of|, |ap|, uns, |rj|, ids, sat, if |rj| > 0 then RJ else if sat then RS else if uns > 0 then RU else RN)
}
opaque function ForSubj(recs: seq<J>, h: MText): seq<J> { if h.NoText? then [] else Filter(recs, r => StrN(Get(r, U("subject_hash"))) == h) }
opaque function Objs(xs: seq<J>): seq<J> { seq(|xs|, i requires 0 <= i < |xs| => ObjOr(Some(xs[i]))) }
opaque function AllPresent(ex: seq<Ex>): bool decreases |ex| { if |ex| == 0 then true else ex[0].present && AllPresent(ex[1..]) }
const NAMES := [U("audit_period"), U("attested_subject"), U("reconciliation_results"), U("method_classification"), U("accountability_trail"), U("management_responses")]
opaque function Missing(ps: seq<bool>, ns: seq<seq<int>>): seq<seq<int>> requires |ps| == |ns| decreases |ps| { if |ps| == 0 then [] else (if ps[0] then [] else [ns[0]]) + Missing(ps[1..], ns[1..]) }
function B(b: bool): int { if b then 1 else 0 }

function Rat0(o: Out): seq<int> { U("Evidence pack assembled for firm reference ") + o.firm + U(" against FCA CASS 15 safeguarding rules, as made by PS25/12, in force from 2026-05-07, for the audit period ") + DateOr(o.pstart, U("unstated start")) + U(" to ") + DateOr(o.pend, U("unstated end")) + U(".") }
function RatPer(o: Out): seq<seq<int>> {
  if !o.bounds then [U("The audit period is not fully bounded, so no reconciliation result can be placed inside or outside it. Each result is carried as supplied and named in the exception schedule.")]
  else if !o.order then [U("The declared period start falls after the declared period end. The dates are carried exactly as supplied and are not reordered, because silently repairing a period would change which results appear to belong to it.")] else []
}
function RatSubj(o: Out): seq<int> {
  if o.shash.NoText? then U("No attested-artifact subject was supplied. Nothing in the accountability trail can name a subject, so every role is held.")
  else U("The pack is bound to attested-artifact subject ") + o.shash.t + U(", computed by art-502-bind-attested-subject on the single canonical §27.4 path. This kernel echoes that identifier and deliberately does not recompute it: a second implementation of the preimage would be a second canon.")
}
function RatRec(o: Out): seq<int> { NatText(|o.days|) + U(" reconciliation result") + Plural(|o.days|) + U(" carried: ") + IntText(o.nrec) + U(" reconciled, ") + IntText(o.nshort) + U(" shortfall, ") + IntText(o.nexcess) + U(" excess. Every verdict is taken as supplied; no safeguarding arithmetic is recomputed here.") }
function RatMeth(o: Out): seq<int> {
  if o.msupplied then U("Method classification carried as supplied: ") + o.mverdict + U(" across ") + IntText(o.streams) + U(" stream") + Plural(o.streams) + U(", with ") + IntText(o.incoherent) + U(" incoherent and ") + IntText(o.nopen) + U(" question") + Plural(o.nopen) + U(" left open.")
  else U("No method classification was supplied, so the pack carries none.")
}
function RatEx(o: Out): seq<int> {
  if |o.ex| == 0 then U("The supplied results raised no matters for the auditor's attention. That is a statement about the figures supplied, not a finding that the firm complied with CASS 15.")
  else NatText(|o.ex|) + U(" matter") + Plural(|o.ex|) + U(" for the auditor's attention listed against the individual rule reference, each with a slot for the firm's management response. These are matters raised by the supplied results. None of them is recorded as a breach: whether any is a breach of CASS 15 is for the firm's records and its safeguarding auditor.")
}
function RatTrail(o: Out): seq<int> {
  if o.trailOk then U("Each of the preparer, reviewer and approver roles is named by at least one signed record over this subject, counted by distinct identity.")
  else U("The accountability trail is on hold: ") + IntText(o.nsat) + U(" of 3 required roles are satisfied. Absent or unsigned evidence holds and never passes by default.")
}
const R7 := U("Neither audit opinion is expressed here. The systems-adequacy and period-end compliance opinions belong to the safeguarding auditor, and this pack leaves both open with the question and the decider named.")
const R8 := U("This pack is evidence assembled for the engagement. It is not a filing, it is not submittable to the FCA, and it does not discharge the audit. An approval record inside it evidences that a named human acted and nothing more.")
opaque function Rationale(o: Out): seq<seq<int>> { [Rat0(o)] + RatPer(o) + [RatSubj(o), RatRec(o), RatMeth(o), RatEx(o), RatTrail(o), R7, R8] }

opaque function Compute(pp: Opt): Out {
  var p := P(pp);
  var per := ObjOr(Get(p, U("audit_period")));
  var s := Iso(Get(per, U("start_date")));
  var e := Iso(Get(per, U("end_date")));
  var bounds := s.AText? && e.AText?;
  var order := !bounds || !Lt(e.t, s.t);
  var subj := ObjOr(Get(p, U("attested_subject")));
  var h := StrN(Get(subj, U("subject_hash")));
  var pinned := Get(subj, U("producer_pinned")) == Some(JBool(true));
  var complete := Get(subj, U("binding_complete")) == Some(JBool(true));
  var days := Days(ArrOr(Get(p, U("reconciliation_results"))), s, e);
  var mraw := Get(p, U("method_classification"));
  var m := ObjOr(mraw);
  var raws := DaysEx(days, bounds) + DetsEx(ArrOr(Get(m, U("determinations")))) + SubjEx(complete, pinned, h);
  var ex := Number(raws, ObjOr(Get(p, U("management_responses"))));
  var recs := Objs(ArrOr(Get(p, U("accountability_records"))));
  var fs := ForSubj(recs, h);
  var roles := [RoleOf(U("preparer"), fs), RoleOf(U("reviewer"), fs), RoleOf(U("approver"), fs)];
  var nsat := B(roles[0].satisfied) + B(roles[1].satisfied) + B(roles[2].satisfied);
  var findings := AgentF(U("preparer"), Conf(OfType(OfRole(fs, U("preparer")), U("approval")))) + AgentF(U("reviewer"), Conf(OfType(OfRole(fs, U("reviewer")), U("approval"))))
    + AgentF(U("approver"), Conf(OfType(OfRole(fs, U("approver")), U("approval")))) + SelfF(roles[0].ids, roles[2].ids);
  var present := [bounds && order, h.AText?, |days| > 0, mraw.Some? && mraw.v != JNull, nsat == 3, AllPresent(ex)];
  var missing := Missing(present, NAMES);
  var o := Out(StrOr(Get(p, U("firm_ref")), U("UNSTATED")), s, e, bounds, order,
    h, EchoOf(Get(subj, U("subject_preimage"))), pinned, complete, StrOr(Get(subj, U("inputs_digest_source")), U("absent")),
    days, CountV(days, U("reconciled")), CountV(days, U("shortfall")), CountV(days, U("excess")), CountV(days, U("unstated")), CountOut(days), CountUndated(days),
    mraw.Some? && mraw.v != JNull, StrOr(Get(m, U("classification_verdict")), U("NOT_SUPPLIED")), SafeInt(Get(m, U("stream_count"))), SafeInt(Get(m, U("coherent_count"))),
    SafeInt(Get(m, U("incoherent_count"))), SafeInt(Get(m, U("open_judgment_count"))), EchoOf(Get(m, U("audit_exemption_indicator"))),
    ex, roles, nsat, nsat == 3, |fs|, |recs| - |fs|, |OfType(fs, U("override"))|, findings,
    present, missing, |missing| == 0, [], Fixed());
  o.(rationale := Rationale(o))
}

// ======== Proof: each clause in its own lemma about the opaque Compute ========
lemma NatEq(n: nat) ensures NatText(n) == SDigits(n) decreases n { if n >= 10 { NatEq(n / 10); } }
lemma IntEq(n: int) ensures IntText(n) == SN(n) { if n < 0 { NatEq(-n); } else { NatEq(n); } }
lemma CountEq(ds: seq<Day>, v: seq<int>) ensures CountV(ds, v) == SCount(ds, v) decreases |ds| { reveal CountV(); if |ds| > 0 { CountEq(ds[1..], v); } }
lemma CountOutEq(ds: seq<Day>) ensures CountOut(ds) == SCountOut(ds) && CountUndated(ds) == SCountUndated(ds) decreases |ds| { reveal CountOut(); reveal CountUndated(); if |ds| > 0 { CountOutEq(ds[1..]); } }
lemma DaysExEq(ds: seq<Day>, b: bool) ensures DaysEx(ds, b) == SDaysEx(ds, b) decreases |ds| { reveal DaysEx(); if |ds| > 0 { assert DayEx(ds[0], b) == SDayEx(ds[0], b); DaysExEq(ds[1..], b); } }
lemma FindsExEq(sr: seq<int>, fs: seq<J>) ensures FindsEx(sr, fs) == SFindsEx(sr, fs) decreases |fs| { if |fs| > 0 { assert FindEx(sr, fs[0]) == SFindEx(sr, fs[0]); FindsExEq(sr, fs[1..]); } }
lemma DetsExEq(ds: seq<J>) ensures DetsEx(ds) == SDetsEx(ds) decreases |ds| {
  reveal DetsEx();
  if |ds| > 0 { var d := ObjOr(Some(ds[0])); FindsExEq(StrOr(Get(d, U("stream_ref")), U("UNLABELLED")), ArrOr(Get(d, U("method_findings")))); assert DetEx(ds[0]) == SDetEx(ds[0]); DetsExEq(ds[1..]); }
}
lemma MatchEq(rs: seq<J>, h: MText) requires h.AText? ensures ForSubj(rs, h) == SMatch(rs, h.t) decreases |rs| { reveal ForSubj(); if |rs| > 0 { MatchEq(rs[1..], h); } }
lemma OfRoleEq(rs: seq<J>, n: seq<int>) ensures OfRole(rs, n) == SOfRole(rs, n) decreases |rs| { if |rs| > 0 { OfRoleEq(rs[1..], n); } }
lemma OfTypeEq(rs: seq<J>, t: seq<int>) ensures OfType(rs, t) == SOfType(rs, t) decreases |rs| { if |rs| > 0 { OfTypeEq(rs[1..], t); } }
lemma ConfEq(rs: seq<J>) ensures Conf(rs) == SConf(rs) decreases |rs| { if |rs| > 0 { assert Conformant(rs[0]) == SSigned(rs[0]); ConfEq(rs[1..]); } }
lemma CountedEq(rs: seq<J>) ensures Counted(rs) == SCounted(rs) decreases |rs| { if |rs| > 0 { CountedEq(rs[1..]); } }
lemma DedupEq(rs: seq<J>, seen: seq<seq<int>>) ensures Dedup(IdsOf(rs), seen) == SDistinctFrom(rs, seen) decreases |rs| {
  if |rs| > 0 {
    var rest := IdsOf(rs[1..]);
    if IdOf(rs[0]).AText? { var xs := [IdOf(rs[0]).t] + rest; assert IdsOf(rs) == xs; assert xs[0] == IdOf(rs[0]).t && xs[1..] == rest;
      if IdOf(rs[0]).t in seen { DedupEq(rs[1..], seen); } else { DedupEq(rs[1..], seen + [IdOf(rs[0]).t]); } }
    else { assert IdsOf(rs) == rest; DedupEq(rs[1..], seen); }
  }
}
lemma AgentFEq(n: seq<int>, rs: seq<J>) ensures AgentF(n, rs) == SAgentF(n, rs) decreases |rs| { reveal AgentF(); if |rs| > 0 { AgentFEq(n, rs[1..]); } }
lemma SelfEq(p: seq<seq<int>>, a: seq<seq<int>>) ensures SelfF(p, a) == SSelf(p, a) decreases |p| { reveal SelfF(); if |p| > 0 { SelfEq(p[1..], a); } }
lemma MissingEq(ps: seq<bool>, ns: seq<seq<int>>) requires |ps| == |ns| ensures Missing(ps, ns) == SMissing(ps, ns) && |Missing(ps, ns)| <= |ps| decreases |ps| { reveal Missing(); if |ps| > 0 { MissingEq(ps[1..], ns[1..]); } }
lemma AllPresentEq(ex: seq<Ex>) ensures AllPresent(ex) == SAllPresent(ex) decreases |ex| { reveal AllPresent(); if |ex| > 0 { AllPresentEq(ex[1..]); } }
lemma ObjsEq(pp: Opt) ensures Objs(ArrOr(Get(P(pp), U("accountability_records")))) == SRecords(pp) { reveal Objs(); }
lemma ForEq(pp: Opt, h: MText) ensures ForSubj(Objs(ArrOr(Get(P(pp), U("accountability_records")))), h) == SFor(pp, h) { ObjsEq(pp); if h.AText? { MatchEq(SRecords(pp), h); } else { reveal ForSubj(); } }
lemma RoleEq(n: seq<int>, fs: seq<J>)
  ensures var r := RoleOf(n, fs); var ap := SOfType(SOfRole(fs, n), U("approval")); r.name == n && r.records == |SOfRole(fs, n)| && r.approvals == |ap| && r.rejections == |SOfType(SOfRole(fs, n), U("rejection"))| && r.unsigned == r.approvals - |SConf(ap)| && r.ids == SDistinctFrom(SCounted(SConf(ap)), []) && r.satisfied == (|r.ids| > 0 && r.rejections == 0) && r.reason == (if r.rejections > 0 then RJ else if r.satisfied then RS else if r.unsigned > 0 then RU else RN)
  ensures Conf(OfType(OfRole(fs, n), U("approval"))) == SConf(SOfType(SOfRole(fs, n), U("approval")))
{
  reveal RoleOf(); OfRoleEq(fs, n); var of := SOfRole(fs, n); OfTypeEq(of, U("approval")); OfTypeEq(of, U("rejection"));
  var ap := SOfType(of, U("approval")); ConfEq(ap); CountedEq(SConf(ap)); DedupEq(SCounted(SConf(ap)), []);
}
lemma SizeL(ds: seq<Day>, b: bool)
  ensures CountV(ds, U("reconciled")) + CountV(ds, U("shortfall")) + CountV(ds, U("excess")) + CountV(ds, U("unstated")) <= |ds| && CountOut(ds) + CountUndated(ds) <= |ds|
  ensures CountV(ds, U("shortfall")) + CountV(ds, U("excess")) + CountUndated(ds) + CountV(ds, U("unstated")) <= |DaysEx(ds, b)|
  decreases |ds|
{
  reveal CountV(); reveal CountOut(); reveal CountUndated(); reveal DaysEx();
  if |ds| > 0 {
    assert |U("reconciled")| == 10 && |U("shortfall")| == 9 && |U("excess")| == 6 && |U("unstated")| == 8;
    SizeL(ds[1..], b);
  }
}
lemma NumberL(raws: seq<Raw>, resp: J) ensures |Number(raws, resp)| == |raws| && forall k :: 0 <= k < |raws| ==> Number(raws, resp)[k] == Ex(U("EX-") + SN(k + 1), raws[k], StrN(Get(resp, U("EX-") + SN(k + 1))), StrN(Get(resp, U("EX-") + SN(k + 1))).AText?) {
  reveal Number(); forall k | 0 <= k < |raws| ensures Number(raws, resp)[k] == Ex(U("EX-") + SN(k + 1), raws[k], StrN(Get(resp, U("EX-") + SN(k + 1))), StrN(Get(resp, U("EX-") + SN(k + 1))).AText?) { NatEq(k + 1); }
}
lemma RatRecEq(o: Out) ensures RatRec(o) == SRec(o) { NatEq(|o.days|); IntEq(o.nrec); IntEq(o.nshort); IntEq(o.nexcess); }
lemma RatMethEq(o: Out) ensures RatMeth(o) == SMeth(o) { IntEq(o.streams); IntEq(o.incoherent); IntEq(o.nopen); }
lemma RatExEq(o: Out) ensures RatEx(o) == SExs(o) { NatEq(|o.ex|); }
lemma RatTrailEq(o: Out) ensures RatTrail(o) == STrail(o) { IntEq(o.nsat); }
lemma RatEq(o: Out, r: seq<seq<int>>) ensures Rationale(o) == SRationale(o.(rationale := r)) {
  reveal Rationale(); var o2 := o.(rationale := r);
  assert Rat0(o) == SHead(o2) && RatPer(o) == SPer(o2) && RatSubj(o) == SSubj(o2);
  RatRecEq(o); RatMethEq(o); RatExEq(o); RatTrailEq(o);
  assert SRec(o) == SRec(o2) && SMeth(o) == SMeth(o2) && SExs(o) == SExs(o2) && STrail(o) == STrail(o2);
}
lemma NumSatL(a: Role, b: Role, c: Role) ensures SNumSat([a, b, c]) == B(a.satisfied) + B(b.satisfied) + B(c.satisfied) {
  assert [c][1..] == []; assert SNumSat([c]) == B(c.satisfied) + SNumSat([]);
  assert [b, c][1..] == [c]; assert SNumSat([b, c]) == B(b.satisfied) + SNumSat([c]);
  assert [a, b, c][1..] == [b, c]; assert SNumSat([a, b, c]) == B(a.satisfied) + SNumSat([b, c]);
}

lemma Group1(pp: Opt)
  ensures var o := Compute(pp); o.firm == StrOr(Get(P(pp), U("firm_ref")), U("UNSTATED")) && o.pstart == Iso(SAt(pp, U("audit_period"), U("start_date"))) && o.pend == Iso(SAt(pp, U("audit_period"), U("end_date"))) && o.bounds == (o.pstart.AText? && o.pend.AText?) && o.order == (!o.bounds || !Lt(o.pend.t, o.pstart.t))
  ensures var o := Compute(pp); o.shash == StrN(SAt(pp, U("attested_subject"), U("subject_hash"))) && o.preimage == SEcho(SAt(pp, U("attested_subject"), U("subject_preimage"))) && o.pinned == (SAt(pp, U("attested_subject"), U("producer_pinned")) == Some(JBool(true))) && o.complete == (SAt(pp, U("attested_subject"), U("binding_complete")) == Some(JBool(true))) && o.idsrc == StrOr(SAt(pp, U("attested_subject"), U("inputs_digest_source")), U("absent"))
  ensures var o := Compute(pp); var M := U("method_classification"); o.msupplied == (Get(P(pp), M) != None && Get(P(pp), M) != Some(JNull)) && o.mverdict == StrOr(SAt(pp, M, U("classification_verdict")), U("NOT_SUPPLIED")) && o.streams == SSafe(SAt(pp, M, U("stream_count"))) && o.coherent == SSafe(SAt(pp, M, U("coherent_count"))) && o.incoherent == SSafe(SAt(pp, M, U("incoherent_count"))) && o.nopen == SSafe(SAt(pp, M, U("open_judgment_count"))) && o.exemption == SEcho(SAt(pp, M, U("audit_exemption_indicator")))
{
  reveal Compute();
  var o := Compute(pp);
}
lemma Group2(pp: Opt)
  ensures var o := Compute(pp); |o.days| == |SRecs(pp)| && forall i :: 0 <= i < |o.days| ==> o.days[i] == SDay(i, SRecs(pp)[i], o.pstart, o.pend)
  ensures var o := Compute(pp); o.nrec == SCount(o.days, U("reconciled")) && o.nshort == SCount(o.days, U("shortfall")) && o.nexcess == SCount(o.days, U("excess")) && o.nunstated == SCount(o.days, U("unstated")) && o.noutside == SCountOut(o.days) && o.nundated == SCountUndated(o.days)
  ensures var o := Compute(pp); o.nrec + o.nshort + o.nexcess + o.nunstated <= |o.days| && o.noutside + o.nundated <= |o.days| && o.nshort + o.nexcess + o.nundated + o.nunstated <= |o.ex| && |o.missing| <= |o.present|
{
  reveal Compute();
  var o := Compute(pp);
  reveal Days();
  CountEq(o.days, U("reconciled"));
  CountEq(o.days, U("shortfall"));
  CountEq(o.days, U("excess"));
  CountEq(o.days, U("unstated"));
  CountOutEq(o.days);
  SizeL(o.days, o.bounds);
  MissingEq(o.present, NAMES);
  NumberL(DaysEx(o.days, o.bounds) + DetsEx(ArrOr(SAt(pp, U("method_classification"), U("determinations")))) + SubjEx(o.complete, o.pinned, o.shash), ObjOr(Get(P(pp), U("management_responses"))));
}
lemma Group3(pp: Opt)
  ensures var o := Compute(pp); |o.ex| == |SRaws(pp, o)| && forall k :: 0 <= k < |o.ex| ==> o.ex[k].raw == SRaws(pp, o)[k] && o.ex[k].ref == U("EX-") + SN(k + 1) && o.ex[k].resp == StrN(Get(ObjOr(Get(P(pp), U("management_responses"))), U("EX-") + SN(k + 1))) && o.ex[k].present == o.ex[k].resp.AText?
{
  reveal Compute();
  var o := Compute(pp);
  DaysExEq(o.days, o.bounds);
  DetsExEq(ArrOr(SAt(pp, U("method_classification"), U("determinations"))));
  NumberL(DaysEx(o.days, o.bounds) + DetsEx(ArrOr(SAt(pp, U("method_classification"), U("determinations")))) + SubjEx(o.complete, o.pinned, o.shash), ObjOr(Get(P(pp), U("management_responses"))));
}
lemma Group4(pp: Opt)
  ensures var o := Compute(pp); |o.roles| == 3 && forall r :: 0 <= r < 3 ==> o.roles[r].name == SROLES()[r] && o.roles[r].records == |SOf(pp, o, r)| && o.roles[r].approvals == |SOfType(SOf(pp, o, r), U("approval"))| && o.roles[r].rejections == |SOfType(SOf(pp, o, r), U("rejection"))| && o.roles[r].unsigned == o.roles[r].approvals - |SConf(SOfType(SOf(pp, o, r), U("approval")))|
{
  reveal Compute();
  var o := Compute(pp);
  var fs := SFor(pp, o.shash);
  ForEq(pp, o.shash);
  RoleEq(U("preparer"), fs);
  RoleEq(U("reviewer"), fs);
  RoleEq(U("approver"), fs);
}
lemma Group5(pp: Opt)
  ensures var o := Compute(pp); |o.roles| == 3 && forall r :: 0 <= r < |o.roles| ==> o.roles[r].ids == SDistinctFrom(SCounted(SConf(SOfType(SOf(pp, o, r), U("approval")))), []) && o.roles[r].satisfied == (|o.roles[r].ids| > 0 && o.roles[r].rejections == 0)
  ensures var o := Compute(pp); forall r :: 0 <= r < |o.roles| ==> o.roles[r].reason == (if o.roles[r].rejections > 0 then RJ else if o.roles[r].satisfied then RS else if o.roles[r].unsigned > 0 then RU else RN)
{
  reveal Compute();
  var o := Compute(pp);
  var fs := SFor(pp, o.shash);
  ForEq(pp, o.shash);
  RoleEq(U("preparer"), fs);
  RoleEq(U("reviewer"), fs);
  RoleEq(U("approver"), fs);
}
lemma Group6(pp: Opt)
  ensures var o := Compute(pp); o.over == |SFor(pp, o.shash)| && o.foreign == |SRecords(pp)| - o.over && o.overrides == |SOfType(SFor(pp, o.shash), U("override"))| && o.nsat == SNumSat(o.roles) && o.trailOk == (o.nsat == |o.roles|)
  ensures var o := Compute(pp); |o.roles| == 3 && o.findings == SAgentAll(pp, o) + SSelf(o.roles[0].ids, o.roles[2].ids)
{
  reveal Compute();
  var o := Compute(pp);
  ForEq(pp, o.shash);
  ObjsEq(pp);
  OfTypeEq(SFor(pp, o.shash), U("override"));
  NumSatL(o.roles[0], o.roles[1], o.roles[2]);
  var fs := SFor(pp, o.shash);
  RoleEq(U("preparer"), fs);
  RoleEq(U("reviewer"), fs);
  RoleEq(U("approver"), fs);
  AgentFEq(U("preparer"), SConf(SOfType(SOfRole(fs, U("preparer")), U("approval"))));
  AgentFEq(U("reviewer"), SConf(SOfType(SOfRole(fs, U("reviewer")), U("approval"))));
  AgentFEq(U("approver"), SConf(SOfType(SOfRole(fs, U("approver")), U("approval"))));
  SelfEq(o.roles[0].ids, o.roles[2].ids);
}
lemma Group7(pp: Opt)
  ensures var o := Compute(pp); o.present == [o.bounds && o.order, o.shash.AText?, |o.days| > 0, o.msupplied, o.trailOk, SAllPresent(o.ex)] && o.missing == SMissing(o.present, SNAMES()) && o.packOk == (o.missing == [])
  ensures var o := Compute(pp); o.rationale == SRationale(o)
{
  reveal Compute();
  var o := Compute(pp);
  AllPresentEq(o.ex);
  MissingEq(o.present, NAMES);
  RatEq(o.(rationale := []), o.rationale);
}

// ---- witness lemmas ----
lemma WitnessText()
  ensures Trim([32, 9, 97, 98, 32, 99, 32]) == [97, 98, 32, 99] && Trim([0xA0, 97, 0x3000]) == [97] && Trim([0x200B, 97]) == [0x200B, 97]
  ensures Iso(Some(JStr([50, 48, 50, 54, 45, 48, 53, 45, 48, 55]))) == AText([50, 48, 50, 54, 45, 48, 53, 45, 48, 55]) && Iso(Some(JStr([50, 48, 50, 54, 45, 53, 45, 48, 55]))) == NoText
  ensures Lt([50, 48, 55], [50, 48, 56]) && !Lt([50, 48, 56], [50, 48, 56]) && Lt([50, 48], [50, 48, 45])
  ensures NatText(120) == [49, 50, 48] && IntText(-7) == [45, 55] && SafeInt(Some(JNum(2.5))) == 0 && SafeInt(Some(JNum(-3.0))) == -3
{
  assert TrimL([32, 9, 97, 98, 32, 99, 32]) == [97, 98, 32, 99, 32] by { assert [32, 9, 97, 98, 32, 99, 32][1..] == [9, 97, 98, 32, 99, 32]; assert [9, 97, 98, 32, 99, 32][1..] == [97, 98, 32, 99, 32]; }
  assert [97, 98, 32, 99, 32][..4] == [97, 98, 32, 99];
  assert TrimL([0xA0, 97, 0x3000]) == [97, 0x3000] by { assert [0xA0, 97, 0x3000][1..] == [97, 0x3000]; }
  assert [97, 0x3000][..1] == [97];
  assert NatText(120) == NatText(12) + [48]; assert NatText(12) == NatText(1) + [50];
  assert Lt([50, 48, 55], [50, 48, 56]) by { assert [50, 48, 55][1..] == [48, 55] && [50, 48, 56][1..] == [48, 56]; assert [48, 55][1..] == [55] && [48, 56][1..] == [56]; }
  assert !Lt([50, 48, 56], [50, 48, 56]) by { assert [50, 48, 56][1..] == [48, 56]; assert [48, 56][1..] == [56]; assert [56][1..] == []; }
  assert Lt([50, 48], [50, 48, 45]) by { assert [50, 48][1..] == [48] && [50, 48, 45][1..] == [48, 45]; assert [48][1..] == [] && [48, 45][1..] == [45]; }
}
lemma WitnessMatters()
  ensures var d := Day(U("R1"), NoText, U("unstated"), U("shortfall"), U("unstated"), NoText, NoText, NoText, U("GBP"), false, false); |DayEx(d, true)| == 2 && DayEx(d, true)[0].rule == U("CASS 15.8.50R") && DayEx(d, true)[1].ctx == CRef(U("R1"))
  ensures var d := Day(U("R2"), AText(U("2025-01-01")), U("unstated"), U("unstated"), U("unstated"), NoText, NoText, NoText, U("GBP"), false, true); |DayEx(d, true)| == 2 && DayEx(d, false) == [DayEx(d, true)[1]]
  ensures |SubjEx(false, true, NoText)| == 1 && SubjEx(true, true, AText(U("h"))) == [] && SubjEx(true, false, NoText)[0].ctx == CPinned(false)
{
  assert |U("shortfall")| == 9 && |U("excess")| == 6 && |U("unstated")| == 8;
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.firm == StrOr(Get(P(pp), U("firm_ref")), U("UNSTATED")) && o.pstart == Iso(SAt(pp, U("audit_period"), U("start_date"))) && o.pend == Iso(SAt(pp, U("audit_period"), U("end_date"))) && o.bounds == (o.pstart.AText? && o.pend.AText?) && o.order == (!o.bounds || !Lt(o.pend.t, o.pstart.t))
  ensures o.shash == StrN(SAt(pp, U("attested_subject"), U("subject_hash"))) && o.preimage == SEcho(SAt(pp, U("attested_subject"), U("subject_preimage"))) && o.pinned == (SAt(pp, U("attested_subject"), U("producer_pinned")) == Some(JBool(true))) && o.complete == (SAt(pp, U("attested_subject"), U("binding_complete")) == Some(JBool(true))) && o.idsrc == StrOr(SAt(pp, U("attested_subject"), U("inputs_digest_source")), U("absent"))
  ensures |o.days| == |SRecs(pp)| && forall i :: 0 <= i < |o.days| ==> o.days[i] == SDay(i, SRecs(pp)[i], o.pstart, o.pend)
  ensures o.nrec == SCount(o.days, U("reconciled")) && o.nshort == SCount(o.days, U("shortfall")) && o.nexcess == SCount(o.days, U("excess")) && o.nunstated == SCount(o.days, U("unstated")) && o.noutside == SCountOut(o.days) && o.nundated == SCountUndated(o.days)
  ensures o.msupplied == (Get(P(pp), U("method_classification")) != None && Get(P(pp), U("method_classification")) != Some(JNull)) && o.mverdict == StrOr(SAt(pp, U("method_classification"), U("classification_verdict")), U("NOT_SUPPLIED")) && o.streams == SSafe(SAt(pp, U("method_classification"), U("stream_count"))) && o.coherent == SSafe(SAt(pp, U("method_classification"), U("coherent_count"))) && o.incoherent == SSafe(SAt(pp, U("method_classification"), U("incoherent_count"))) && o.nopen == SSafe(SAt(pp, U("method_classification"), U("open_judgment_count"))) && o.exemption == SEcho(SAt(pp, U("method_classification"), U("audit_exemption_indicator")))
  ensures |o.ex| == |SRaws(pp, o)| && forall k :: 0 <= k < |o.ex| ==> o.ex[k].raw == SRaws(pp, o)[k] && o.ex[k].ref == U("EX-") + SN(k + 1) && o.ex[k].resp == StrN(Get(ObjOr(Get(P(pp), U("management_responses"))), U("EX-") + SN(k + 1))) && o.ex[k].present == o.ex[k].resp.AText?
  ensures |o.roles| == 3 && forall r :: 0 <= r < 3 ==> o.roles[r].name == SROLES()[r] && o.roles[r].records == |SOf(pp, o, r)| && o.roles[r].approvals == |SOfType(SOf(pp, o, r), U("approval"))| && o.roles[r].rejections == |SOfType(SOf(pp, o, r), U("rejection"))| && o.roles[r].unsigned == o.roles[r].approvals - |SConf(SOfType(SOf(pp, o, r), U("approval")))|
  ensures forall r :: 0 <= r < |o.roles| ==> o.roles[r].ids == SDistinctFrom(SCounted(SConf(SOfType(SOf(pp, o, r), U("approval")))), []) && o.roles[r].satisfied == (|o.roles[r].ids| > 0 && o.roles[r].rejections == 0)
  ensures forall r :: 0 <= r < |o.roles| ==> o.roles[r].reason == (if o.roles[r].rejections > 0 then RJ else if o.roles[r].satisfied then RS else if o.roles[r].unsigned > 0 then RU else RN)
  ensures o.over == |SFor(pp, o.shash)| && o.foreign == |SRecords(pp)| - o.over && o.overrides == |SOfType(SFor(pp, o.shash), U("override"))| && o.nsat == SNumSat(o.roles) && o.trailOk == (o.nsat == |o.roles|)
  ensures o.findings == SAgentAll(pp, o) + SSelf(o.roles[0].ids, o.roles[2].ids)
  ensures o.present == [o.bounds && o.order, o.shash.AText?, |o.days| > 0, o.msupplied, o.trailOk, SAllPresent(o.ex)] && o.missing == SMissing(o.present, SNAMES()) && o.packOk == (o.missing == [])
  ensures o.rationale == SRationale(o)
  ensures o.nrec + o.nshort + o.nexcess + o.nunstated <= |o.days| && o.noutside + o.nundated <= |o.days| && o.nshort + o.nexcess + o.nundated + o.nunstated <= |o.ex| && |o.missing| <= |o.present|
{
  Group1(pp);
  Group2(pp);
  Group3(pp);
  Group4(pp);
  Group5(pp);
  Group6(pp);
  Group7(pp);
  o := Compute(pp);
}
method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}
method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.firm == StrOr(Get(P(pp), U("firm_ref")), U("UNSTATED")) && o.pstart == Iso(SAt(pp, U("audit_period"), U("start_date"))) && o.pend == Iso(SAt(pp, U("audit_period"), U("end_date"))) && o.bounds == (o.pstart.AText? && o.pend.AText?) && o.order == (!o.bounds || !Lt(o.pend.t, o.pstart.t));
  assert o.shash == StrN(SAt(pp, U("attested_subject"), U("subject_hash"))) && o.preimage == SEcho(SAt(pp, U("attested_subject"), U("subject_preimage"))) && o.pinned == (SAt(pp, U("attested_subject"), U("producer_pinned")) == Some(JBool(true))) && o.complete == (SAt(pp, U("attested_subject"), U("binding_complete")) == Some(JBool(true))) && o.idsrc == StrOr(SAt(pp, U("attested_subject"), U("inputs_digest_source")), U("absent"));
  assert |o.days| == |SRecs(pp)| && forall i :: 0 <= i < |o.days| ==> o.days[i] == SDay(i, SRecs(pp)[i], o.pstart, o.pend);
  assert o.nrec == SCount(o.days, U("reconciled")) && o.nshort == SCount(o.days, U("shortfall")) && o.nexcess == SCount(o.days, U("excess")) && o.nunstated == SCount(o.days, U("unstated")) && o.noutside == SCountOut(o.days) && o.nundated == SCountUndated(o.days);
  assert o.msupplied == (Get(P(pp), U("method_classification")) != None && Get(P(pp), U("method_classification")) != Some(JNull)) && o.mverdict == StrOr(SAt(pp, U("method_classification"), U("classification_verdict")), U("NOT_SUPPLIED")) && o.streams == SSafe(SAt(pp, U("method_classification"), U("stream_count"))) && o.coherent == SSafe(SAt(pp, U("method_classification"), U("coherent_count"))) && o.incoherent == SSafe(SAt(pp, U("method_classification"), U("incoherent_count"))) && o.nopen == SSafe(SAt(pp, U("method_classification"), U("open_judgment_count"))) && o.exemption == SEcho(SAt(pp, U("method_classification"), U("audit_exemption_indicator")));
  assert |o.ex| == |SRaws(pp, o)| && forall k :: 0 <= k < |o.ex| ==> o.ex[k].raw == SRaws(pp, o)[k] && o.ex[k].ref == U("EX-") + SN(k + 1) && o.ex[k].resp == StrN(Get(ObjOr(Get(P(pp), U("management_responses"))), U("EX-") + SN(k + 1))) && o.ex[k].present == o.ex[k].resp.AText?;
  assert |o.roles| == 3 && forall r :: 0 <= r < 3 ==> o.roles[r].name == SROLES()[r] && o.roles[r].records == |SOf(pp, o, r)| && o.roles[r].approvals == |SOfType(SOf(pp, o, r), U("approval"))| && o.roles[r].rejections == |SOfType(SOf(pp, o, r), U("rejection"))| && o.roles[r].unsigned == o.roles[r].approvals - |SConf(SOfType(SOf(pp, o, r), U("approval")))|;
  assert forall r :: 0 <= r < |o.roles| ==> o.roles[r].ids == SDistinctFrom(SCounted(SConf(SOfType(SOf(pp, o, r), U("approval")))), []) && o.roles[r].satisfied == (|o.roles[r].ids| > 0 && o.roles[r].rejections == 0);
  assert forall r :: 0 <= r < |o.roles| ==> o.roles[r].reason == (if o.roles[r].rejections > 0 then RJ else if o.roles[r].satisfied then RS else if o.roles[r].unsigned > 0 then RU else RN);
  assert o.over == |SFor(pp, o.shash)| && o.foreign == |SRecords(pp)| - o.over && o.overrides == |SOfType(SFor(pp, o.shash), U("override"))| && o.nsat == SNumSat(o.roles) && o.trailOk == (o.nsat == |o.roles|);
  assert o.findings == SAgentAll(pp, o) + SSelf(o.roles[0].ids, o.roles[2].ids);
  assert o.present == [o.bounds && o.order, o.shash.AText?, |o.days| > 0, o.msupplied, o.trailOk, SAllPresent(o.ex)] && o.missing == SMissing(o.present, SNAMES()) && o.packOk == (o.missing == []);
  assert o.rationale == SRationale(o);
  assert o.nrec + o.nshort + o.nexcess + o.nunstated <= |o.days| && o.noutside + o.nundated <= |o.days| && o.nshort + o.nexcess + o.nundated + o.nunstated <= |o.ex| && |o.missing| <= |o.present|;
}

// ======== Specification helpers used by the clauses (separate from the model's functions) ========
function SAt(pp: Opt, a: seq<int>, b: seq<int>): Opt { Get(ObjOr(Get(P(pp), a)), b) }
function SRecs(pp: Opt): seq<J> { ArrOr(Get(P(pp), U("reconciliation_results"))) }
predicate SWithin(d: MText, s: MText, e: MText) { d.AText? && (s.NoText? || !Lt(d.t, s.t)) && (e.NoText? || !Lt(e.t, d.t)) }
function SDay(i: nat, raw: J, s: MText, e: MText): Day {
  var r := ObjOr(Some(raw));
  var a := Iso(Get(r, U("as_of_date")));
  Day(StrOr(Get(r, U("entry_ref")), U("RECON-") + NatText(i + 1)), a, StrOr(Get(r, U("reconciliation_type")), U("unstated")), StrOr(Get(r, U("verdict")), U("unstated")),
      StrOr(Get(r, U("difference_direction")), U("unstated")), StrN(Get(r, U("difference_display"))), StrN(Get(r, U("safeguarding_requirement_display"))),
      StrN(Get(r, U("safeguarding_resource_display"))), StrOr(Get(r, U("currency")), U("GBP")), SWithin(a, s, e), a.AText?)
}
function SCount(ds: seq<Day>, v: seq<int>): nat decreases |ds| { if |ds| == 0 then 0 else SCount(ds[1..], v) + (if ds[0].verdict == v then 1 else 0) }
function SCountOut(ds: seq<Day>): nat decreases |ds| { if |ds| == 0 then 0 else SCountOut(ds[1..]) + (if ds[0].dated && !ds[0].within then 1 else 0) }
function SCountUndated(ds: seq<Day>): nat decreases |ds| { if |ds| == 0 then 0 else SCountUndated(ds[1..]) + (if ds[0].dated then 0 else 1) }
function SSafe(x: Opt): int { if x.Some? && x.v.JNum? && x.v.r.Floor as real == x.v.r && x.v.r.Floor <= 9007199254740991 && x.v.r.Floor >= -9007199254740991 then x.v.r.Floor else 0 }
function SEcho(x: Opt): J { match x case None => JNull case Some(v) => v }

function SDayEx(d: Day, bounds: bool): seq<Raw> {
  var a := if d.verdict in {U("shortfall"), U("excess")} then [Raw(SRC499, U("CASS 15.8.50R"), U("A reconciliation on ") + (if d.asof.NoText? then U("an unstated date") else d.asof.t) + U(" resolved to ") + d.verdict + U(" beyond the tolerance declared for it."), U("The firm's reconciliation working papers for that date, and the record of the action taken on the difference."), AUD, CDay(d.ref, d.asof, d.diff, d.cur))] else [];
  var b := if !d.dated then [Raw(SRC499, U("CASS 15.8.19R"), U("A reconciliation result was supplied without an as-of date, so it cannot be placed inside or outside the audit period."), U("The as-of date of the reconciliation this result came from."), FIRMD, CRef(d.ref))]
           else if bounds && !d.within then [Raw(SRC499, U("CASS 15.8.19R"), U("A reconciliation result dated ") + (if d.asof.AText? then d.asof.t else U("null")) + U(" falls outside the declared audit period and is carried in the pack as supplied rather than dropped."), U("Either a corrected audit period, or confirmation that this result belongs to a different period."), FIRMD, CRefDate(d.ref, d.asof))] else [];
  var c := if d.verdict == U("unstated") then [Raw(SRC499, U("CASS 15.8.29G"), U("A reconciliation entry was supplied without a verdict, so the pack carries no outcome for it."), U("The reconciliation verdict for that entry: reconciled, shortfall, or excess."), FIRMD, CRefDate(d.ref, d.asof))] else [];
  a + b + c
}
function SDaysEx(ds: seq<Day>, bounds: bool): seq<Raw> decreases |ds| { if |ds| == 0 then [] else SDayEx(ds[0], bounds) + SDaysEx(ds[1..], bounds) }
function SFindEx(sr: seq<int>, f: J): seq<Raw> {
  var x := ObjOr(Some(f));
  var cit := StrOr(Get(x, U("citation_id")), U("CASS 15.8.26R"));
  if Get(x, U("outcome")) == Some(JStr(U("incoherent"))) then [Raw(SRC500, cit, Trim(U("Stream ") + sr + U(" carries facts that do not agree with the safeguarding method asserted for it. ") + StrOr(Get(x, U("basis")), [])), U("The account and instrument documentation for that stream."), AUD, CStream(sr))]
  else if Get(x, U("outcome")) == Some(JStr(U("judgment_required"))) then [Raw(SRC500, cit, Trim(U("Stream ") + sr + U(" leaves a question undetermined on the facts supplied. ") + StrOr(Get(x, U("what_is_undetermined")), [])), StrOr(Get(x, U("resolving_input")), ASKED), StrOr(Get(x, U("decided_by")), AUD), CStream(sr))]
  else []
}
function SFindsEx(sr: seq<int>, fs: seq<J>): seq<Raw> decreases |fs| { if |fs| == 0 then [] else SFindEx(sr, fs[0]) + SFindsEx(sr, fs[1..]) }
function SDetEx(det: J): seq<Raw> {
  var d := ObjOr(Some(det));
  var sr := StrOr(Get(d, U("stream_ref")), U("UNLABELLED"));
  var rfd := ObjOr(Get(d, U("relevant_funds_determination")));
  var tail := if Get(rfd, U("outcome")) != Some(JStr(U("judgment_required"))) then [] else [Raw(SRC500, StrOr(Get(rfd, U("citation_id")), U("CASS 15.8.29G")), Trim(U("Whether stream ") + sr + U(" carries relevant funds is undetermined on the facts supplied. ") + StrOr(Get(rfd, U("what_is_undetermined")), [])), StrOr(Get(rfd, U("resolving_input")), ASKED), StrOr(Get(rfd, U("decided_by")), AUD), CStream(sr))];
  SFindsEx(sr, ArrOr(Get(d, U("method_findings")))) + tail
}
function SDetsEx(ds: seq<J>): seq<Raw> decreases |ds| { if |ds| == 0 then [] else SDetEx(ds[0]) + SDetsEx(ds[1..]) }
function SSubjEx(complete: bool, pinned: bool, h: MText): seq<Raw> {
  if complete && pinned then []
  else if complete then [Raw(SRC502, U("SUP 3A"), U("The producer of the reconciliation export is not pinned, so the binding covers the output but not the tool that made it."), U("A well-formed manifest_digest for the producer, supplied to art-502."), FIRMD, CPinned(false))]
  else [Raw(SRC502, U("SUP 3A"), if h.AText? then U("The attested-artifact subject binding is incomplete, so the reconciliation export is bound less tightly than the subject class allows.") else U("No attested-artifact subject was supplied, so the pack has nothing for the accountability records to name."), U("A complete art-502 binding over the firm's reconciliation export: a well-formed producer manifest_digest, an inputs digest, and the sealed output's content type and content digest."), FIRMD, CPinned(pinned))]
}
function SRaws(pp: Opt, o: Out): seq<Raw> { SDaysEx(o.days, o.bounds) + SDetsEx(ArrOr(SAt(pp, U("method_classification"), U("determinations")))) + SSubjEx(o.complete, o.pinned, o.shash) }

function SRecords(pp: Opt): seq<J> { var xs := ArrOr(Get(P(pp), U("accountability_records"))); seq(|xs|, i requires 0 <= i < |xs| => ObjOr(Some(xs[i]))) }
function SMatch(rs: seq<J>, h: seq<int>): seq<J> decreases |rs| { if |rs| == 0 then [] else (if StrN(Get(rs[0], U("subject_hash"))) == AText(h) then [rs[0]] else []) + SMatch(rs[1..], h) }
function SFor(pp: Opt, h: MText): seq<J> { if h.AText? then SMatch(SRecords(pp), h.t) else [] }
function SOfRole(rs: seq<J>, name: seq<int>): seq<J> decreases |rs| { if |rs| == 0 then [] else (if Get(rs[0], U("role")) == Some(JStr(name)) then [rs[0]] else []) + SOfRole(rs[1..], name) }
function SOfType(rs: seq<J>, t: seq<int>): seq<J> decreases |rs| { if |rs| == 0 then [] else (if Get(rs[0], U("record_type")) == Some(JStr(t)) then [rs[0]] else []) + SOfType(rs[1..], t) }
function SId(r: J): MText { var i := Get(r, U("identity")); if i.Some? && i.v.JObj? then StrN(Get(i.v, U("id"))) else NoText }
predicate SSigned(r: J) {
  var sig := Get(r, U("audit_signature"));
  var pr := if sig.Some? && sig.v.JObj? then Get(sig.v, U("proof")) else None;
  pr.Some? && pr.v.JObj? && Get(pr.v, U("cryptosuite")) == Some(JStr(U("eddsa-jcs-2022"))) && SId(r).AText?
  && Get(pr.v, U("verificationMethod")).Some? && Get(pr.v, U("verificationMethod")).v.JStr? && SPrefix(SId(r).t, Get(pr.v, U("verificationMethod")).v.s)
}
predicate SPrefix(a: seq<int>, b: seq<int>) { |a| <= |b| && b[..|a|] == a }
function SConf(rs: seq<J>): seq<J> decreases |rs| { if |rs| == 0 then [] else (if SSigned(rs[0]) then [rs[0]] else []) + SConf(rs[1..]) }
predicate SUnmandatedAgent(r: J) { Get(ObjOr(Get(r, U("identity"))), U("actor_type")) == Some(JStr(U("agent"))) && (Get(r, U("human_role_mandate")).None? || Get(r, U("human_role_mandate")) == Some(JNull)) }
function SCounted(rs: seq<J>): seq<J> decreases |rs| { if |rs| == 0 then [] else (if SUnmandatedAgent(rs[0]) then [] else [rs[0]]) + SCounted(rs[1..]) }
function SDistinctFrom(rs: seq<J>, seen: seq<seq<int>>): seq<seq<int>> decreases |rs| {
  if |rs| == 0 then seen else if SId(rs[0]).AText? && SId(rs[0]).t !in seen then SDistinctFrom(rs[1..], seen + [SId(rs[0]).t]) else SDistinctFrom(rs[1..], seen)
}
function SROLES(): seq<seq<int>> { [U("preparer"), U("reviewer"), U("approver")] }
function SOf(pp: Opt, o: Out, r: nat): seq<J> requires r < 3 { SOfRole(SFor(pp, o.shash), SROLES()[r]) }
function SAgentF(name: seq<int>, rs: seq<J>): seq<Finding> decreases |rs| { if |rs| == 0 then [] else (if SUnmandatedAgent(rs[0]) then [Finding(U("HA_AGENT_WITHOUT_HUMAN_ROLE_MANDATE"), name, SId(rs[0]), DAGENT)] else []) + SAgentF(name, rs[1..]) }
function SSelf(pids: seq<seq<int>>, aids: seq<seq<int>>): seq<Finding> decreases |pids| { if |pids| == 0 then [] else (if pids[0] in aids then [Finding(U("HA_PREPARER_IS_ALSO_APPROVER"), U("approver"), AText(pids[0]), DSELF)] else []) + SSelf(pids[1..], aids) }
function SAgentAll(pp: Opt, o: Out): seq<Finding> {
  SAgentF(U("preparer"), SConf(SOfType(SOf(pp, o, 0), U("approval")))) + SAgentF(U("reviewer"), SConf(SOfType(SOf(pp, o, 1), U("approval")))) + SAgentF(U("approver"), SConf(SOfType(SOf(pp, o, 2), U("approval"))))
}
function SNumSat(rs: seq<Role>): nat decreases |rs| { if |rs| == 0 then 0 else (if rs[0].satisfied then 1 else 0) + SNumSat(rs[1..]) }
predicate SAllPresent(ex: seq<Ex>) { forall k :: 0 <= k < |ex| ==> ex[k].present }
function SNAMES(): seq<seq<int>> { [U("audit_period"), U("attested_subject"), U("reconciliation_results"), U("method_classification"), U("accountability_trail"), U("management_responses")] }
function SMissing(ps: seq<bool>, ns: seq<seq<int>>): seq<seq<int>> requires |ps| == |ns| decreases |ps| { if |ps| == 0 then [] else (if ps[0] then [] else [ns[0]]) + SMissing(ps[1..], ns[1..]) }
function SN(n: int): seq<int> { if n < 0 then [45] + SDigits(-n) else SDigits(n) }
function SDigits(n: nat): seq<int> decreases n { if n >= 10 then SDigits(n / 10) + [48 + n % 10] else [48 + n] }
function SS(n: int): seq<int> { if n != 1 then U("s") else [] }
function SHead(o: Out): seq<int> { U("Evidence pack assembled for firm reference ") + o.firm + U(" against FCA CASS 15 safeguarding rules, as made by PS25/12, in force from 2026-05-07, for the audit period ") + (if o.pstart.AText? then o.pstart.t else U("unstated start")) + U(" to ") + (if o.pend.AText? then o.pend.t else U("unstated end")) + U(".") }
function SPer(o: Out): seq<seq<int>> {
  if o.bounds && o.order then [] else if o.bounds then [U("The declared period start falls after the declared period end. The dates are carried exactly as supplied and are not reordered, because silently repairing a period would change which results appear to belong to it.")]
  else [U("The audit period is not fully bounded, so no reconciliation result can be placed inside or outside it. Each result is carried as supplied and named in the exception schedule.")]
}
function SSubj(o: Out): seq<int> {
  if o.shash.AText? then U("The pack is bound to attested-artifact subject ") + o.shash.t + U(", computed by art-502-bind-attested-subject on the single canonical §27.4 path. This kernel echoes that identifier and deliberately does not recompute it: a second implementation of the preimage would be a second canon.")
  else U("No attested-artifact subject was supplied. Nothing in the accountability trail can name a subject, so every role is held.")
}
function SRec(o: Out): seq<int> { SN(|o.days|) + U(" reconciliation result") + SS(|o.days|) + U(" carried: ") + SN(o.nrec) + U(" reconciled, ") + SN(o.nshort) + U(" shortfall, ") + SN(o.nexcess) + U(" excess. Every verdict is taken as supplied; no safeguarding arithmetic is recomputed here.") }
function SMeth(o: Out): seq<int> {
  if !o.msupplied then U("No method classification was supplied, so the pack carries none.")
  else U("Method classification carried as supplied: ") + o.mverdict + U(" across ") + SN(o.streams) + U(" stream") + SS(o.streams) + U(", with ") + SN(o.incoherent) + U(" incoherent and ") + SN(o.nopen) + U(" question") + SS(o.nopen) + U(" left open.")
}
function SExs(o: Out): seq<int> {
  if |o.ex| > 0 then SN(|o.ex|) + U(" matter") + SS(|o.ex|) + U(" for the auditor's attention listed against the individual rule reference, each with a slot for the firm's management response. These are matters raised by the supplied results. None of them is recorded as a breach: whether any is a breach of CASS 15 is for the firm's records and its safeguarding auditor.")
  else U("The supplied results raised no matters for the auditor's attention. That is a statement about the figures supplied, not a finding that the firm complied with CASS 15.")
}
function STrail(o: Out): seq<int> {
  if !o.trailOk then U("The accountability trail is on hold: ") + SN(o.nsat) + U(" of 3 required roles are satisfied. Absent or unsigned evidence holds and never passes by default.")
  else U("Each of the preparer, reviewer and approver roles is named by at least one signed record over this subject, counted by distinct identity.")
}
function SRationale(o: Out): seq<seq<int>> {
  [SHead(o)] + SPer(o) + [SSubj(o), SRec(o), SMeth(o), SExs(o), STrail(o), U("Neither audit opinion is expressed here. The systems-adequacy and period-end compliance opinions belong to the safeguarding auditor, and this pack leaves both open with the question and the decider named."),
    U("This pack is evidence assembled for the engagement. It is not a filing, it is not submittable to the FCA, and it does not discharge the audit. An approval record inside it evidences that a named human acted and nothing more.")]
}
