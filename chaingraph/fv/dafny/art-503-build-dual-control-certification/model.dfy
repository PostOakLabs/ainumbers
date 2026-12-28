datatype Opt<T> = Nil | Some(x: T)
// A JSON value. JU is JavaScript undefined (a missing key).
datatype J = JU | JN | JB(b: bool) | JNum(r: real) | JS(s: string) | JA(a: seq<J>) | JO(keys: seq<string>, v: map<string, J>)
function Get(j: J, k: string): J { if j.JO? && k in j.v then j.v[k] else JU }
// ---------- JavaScript string helpers the tool uses ----------
predicate IsWs(c: char) {
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 160 || n == 5760 || (8192 <= n <= 8202) || n == 8232 || n == 8233 || n == 8239 || n == 8287 || n == 12288 || n == 65279
}
function TrimL(s: string): string { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: string): string { if |s| > 0 && IsWs(s[|s|-1]) then TrimR(s[..|s|-1]) else s }
function Trim(s: string): string { TrimR(TrimL(s)) }
function Digit(d: nat): string requires d < 10 { "0123456789"[d..d+1] }
function IntStr(n: nat): string decreases n { if n < 10 then Digit(n) else IntStr(n / 10) + Digit(n % 10) }
predicate NonEmpty(v: J) { v.JS? && |Trim(v.s)| > 0 }
function Str(v: J, fallback: string): string { if NonEmpty(v) then Trim(v.s) else fallback }
function StrOrNull(v: J): Opt<string> { if NonEmpty(v) then Some(Trim(v.s)) else Nil }
function Arr(v: J): seq<J> { if v.JA? then v.a else [] }
predicate IsDigit(c: char) { '0' <= c <= '9' }
function IsoDate(v: J): Opt<string> {
  if v.JS? && |v.s| >= 10 && IsDigit(v.s[0]) && IsDigit(v.s[1]) && IsDigit(v.s[2]) && IsDigit(v.s[3]) && v.s[4] == '-' && IsDigit(v.s[5]) && IsDigit(v.s[6]) && v.s[7] == '-' && IsDigit(v.s[8]) && IsDigit(v.s[9]) then Some(v.s[..10]) else Nil
}
// JavaScript string comparison, code unit by code unit.
predicate Less(a: string, b: string) decreases |a| {
  if |b| == 0 then false else if |a| == 0 then true else if a[0] != b[0] then a[0] < b[0] else Less(a[1..], b[1..])
}

// ---------- output shapes (field names are the tool's) ----------
datatype Regime = Regime(regime_label: string, regime_label_is_free_text: bool, certification_ref: string, basis: string)
datatype Subject = Subject(subject_hash: Opt<string>, subject_present: bool, subject_class: string, subject_recomputed_here: bool, subject_binding_source: string, subject_limit: string)
datatype RolePolicy = RolePolicy(required_role: string, role_known: bool, role_read_only: bool, role_eligible: bool, permitted_roles: seq<string>, read_only_roles: seq<string>, reason: string)
datatype ThresholdPolicy = ThresholdPolicy(threshold_n: Opt<int>, threshold_valid: bool, threshold_construction: string, dual_control: bool, reason: string)
datatype Counted = Counted(record_ref: string, identity_id: string, record_hash: Opt<string>, actor_type: string, verification_method: Opt<string>)
datatype Duplicate = Duplicate(identity_id: string, records_supplied: int, counted_as: int, record_refs: seq<string>, distinct_verification_methods: seq<string>, key_rotation_observed: bool, finding: string)
datatype Unsigned = Unsigned(record_ref: string, identity_id: Opt<string>, role: string, declared_signed: bool, reason: string)
datatype Foreign = Foreign(record_ref: string, identity_id: Opt<string>, role: string, record_type: string, stated_subject_hash: string, reason: string)
datatype OffRole = OffRole(record_ref: string, identity_id: Opt<string>, role: string, record_type: string, reason: string)
datatype Carried = Carried(record_ref: string, identity_id: Opt<string>, reason: string)
datatype Finding = Finding(code: string, record_ref: string, identity_id: string, mandate_hash: J, detail: string)
datatype Prepared = Prepared(identity_id: Opt<string>, actor_type: string)
datatype Summary = Summary(supplied_count: int, counted_record_count: int, distinct_identities_counted: int, duplicate_identity_count: int, unsigned_rejected_count: int, foreign_subject_rejected_count: int, off_role_ignored_count: int, rejection_record_count: int, override_record_count: int, agent_finding_count: int)
datatype Result = Result(regime: Regime, as_of_date: Opt<string>, subject: Subject, role_policy: RolePolicy, threshold_policy: ThresholdPolicy,
  threshold_satisfied: bool, distinct_identities_counted: int, threshold_shortfall: Opt<int>, counted_identities: seq<string>, counted_records: seq<Counted>,
  duplicate_identities_collapsed: seq<Duplicate>, unsigned_records_rejected: seq<Unsigned>, foreign_subject_records_rejected: seq<Foreign>,
  off_role_records_ignored: seq<OffRole>, rejection_records: seq<Carried>, override_records: seq<Carried>, agent_parity_findings: seq<Finding>,
  prepared_by: Prepared, records_summary: Summary, verdict_reason: string)

// ---------- the tool's rules ----------
const Roles: seq<string> := ["preparer", "reviewer", "approver", "attestor", "submitter", "model_owner", "compliance_officer", "examiner"]
function Proof(rec: J): J { Get(Get(rec, "audit_signature"), "proof") }
predicate Conformant(rec: J, id: string) {
  var p := Proof(rec);
  var vm := if Get(p, "verificationMethod").JS? then Get(p, "verificationMethod").s else "";
  p.JO? && |id| > 0 && Get(p, "cryptosuite") == JS("eddsa-jcs-2022") && id <= vm
}
predicate IsAgent(r: J) { Str(Get(r, "actor_type"), "human") == "agent" }

datatype Mandate = Mandate(accepted: bool, code: string, detail: string, hash: J)
function H(o: Opt<string>): J { if o.Some? then JS(o.x) else JN }
function MandateVerdict(rec: J, role: string, asOf: Opt<string>): Mandate {
  var m := Get(rec, "delegation_mandate");
  if m.JU? || m.JN? then Mandate(false, "HA_AGENT_WITHOUT_HUMAN_ROLE_MANDATE", "An agent identity filed this approval and carries no section 22 delegation mandate. Under SPEC.md section 27.8 the gate requires a named human, so the record is carried and is not counted.", JN)
  else
  var granted := StrOrNull(Get(m, "granted_role"));
  var principal := StrOrNull(Get(m, "principal_identity_id"));
  var ptype := Str(Get(m, "principal_actor_type"), "unstated");
  var from_ := IsoDate(Get(m, "valid_from"));
  var until := IsoDate(Get(m, "valid_until"));
  var h := H(StrOrNull(Get(m, "mandate_hash")));
  if granted.Nil? then Mandate(false, "HA_AGENT_MANDATE_ROLE_UNSTATED", "The delegation mandate names no granted role, so it cannot delegate the role this threshold requires. The record is not counted.", h)
  else if granted.x != role then Mandate(false, "HA_AGENT_MANDATE_ROLE_MISMATCH", "The delegation mandate grants the role " + granted.x + ", which is not the role " + role + " this threshold requires. Section 27.8 requires that exact role, so the record is not counted.", h)
  else if principal.Nil? || ptype != "human" then Mandate(false, "HA_AGENT_MANDATE_PRINCIPAL_NOT_HUMAN", "The delegation mandate does not name a human principal. Section 27.8 requires a human principal to have delegated the role, so the record is not counted.", h)
  else if !Conformant(m, principal.x) then Mandate(false, "HA_AGENT_MANDATE_UNSIGNED", "The delegation mandate carries no section 16 proof bound to the principal who granted it. An unsigned mandate is not evidence that a human delegated anything, so the record is not counted.", h)
  else if from_.Nil? || until.Nil? then Mandate(false, "HA_AGENT_MANDATE_WINDOW_UNBOUNDED", "The delegation mandate does not state both bounds of its validity window. Section 27.8 requires the delegation to hold within a validity window, and an unbounded delegation cannot be tested, so the record is not counted.", h)
  else if asOf.Nil? then Mandate(false, "HA_AGENT_MANDATE_WINDOW_UNTESTABLE", "No as-of date was supplied, and this surface reads no clock, so the mandate validity window cannot be evaluated. Absent evidence holds, so the record is not counted.", h)
  else if Less(asOf.x, from_.x) || Less(until.x, asOf.x) then Mandate(false, "HA_AGENT_MANDATE_EXPIRED_OR_NOT_YET_VALID", "The as-of date " + asOf.x + " falls outside the mandate validity window " + from_.x + " to " + until.x + ". A delegation that has lapsed or has not begun cannot carry a role, so the record is not counted.", h)
  else Mandate(true, "HA_AGENT_COUNTED_UNDER_HUMAN_MANDATE", "A human principal delegated the role " + role + " to this agent in a signed mandate valid from " + from_.x + " to " + until.x + ", and the as-of date " + asOf.x + " falls inside it, so the record counts toward the threshold.", h)
}

// What the loop does with one record.
datatype Kind = KForeign | KOffRole | KRejection | KOverride | KOtherType | KNoIdentity | KUnsigned | KAgentPreparer | KAgentRefused | KAgentCounted | KHuman
datatype Ctx = Ctx(subject: Opt<string>, role: string, asOf: Opt<string>, preparer: Opt<string>)
function KindOf(c: Ctx, r: J): Kind {
  var stated := StrOrNull(Get(r, "subject_hash"));
  var rtype := Str(Get(r, "record_type"), "approval");
  var id := StrOrNull(Get(r, "identity_id"));
  if stated.Some? && c.subject.Some? && stated.x != c.subject.x then KForeign
  else if Str(Get(r, "role"), "unstated") != c.role then KOffRole
  else if rtype == "rejection" then KRejection
  else if rtype == "override" then KOverride
  else if rtype != "approval" then KOtherType
  else if id.Nil? then KNoIdentity
  else if !Conformant(r, id.x) then KUnsigned
  else if IsAgent(r) && c.preparer.Some? && id.x == c.preparer.x then KAgentPreparer
  else if IsAgent(r) then (if MandateVerdict(r, c.role, c.asOf).accepted then KAgentCounted else KAgentRefused)
  else KHuman
}
function Ref(r: J, i: nat): string { var h := StrOrNull(Get(r, "record_hash")); if h.Some? then h.x else "RECORD-" + IntStr(i + 1) }

function ForeignOf(c: Ctx, r: J, i: nat): Opt<Foreign> {
  if KindOf(c, r) == KForeign then Some(Foreign(Ref(r, i), StrOrNull(Get(r, "identity_id")), Str(Get(r, "role"), "unstated"), Str(Get(r, "record_type"), "approval"), Str(Get(r, "subject_hash"), ""), "This record names a different subject from the one being certified, so it is rejected rather than counted. A record about another artifact is not evidence about this one.")) else Nil
}
function OffRoleOf(c: Ctx, r: J, i: nat): Opt<OffRole> {
  var role := Str(Get(r, "role"), "unstated"); var rtype := Str(Get(r, "record_type"), "approval");
  if KindOf(c, r) == KOffRole then Some(OffRole(Ref(r, i), StrOrNull(Get(r, "identity_id")), role, rtype, "This record names the role " + role + ", not the required role " + c.role + ", so it is not relevant to this threshold."))
  else if KindOf(c, r) == KOtherType then Some(OffRole(Ref(r, i), StrOrNull(Get(r, "identity_id")), role, rtype, "Only an approval record can satisfy a threshold. A record of type " + rtype + " is carried and is not counted."))
  else Nil
}
const OverrideText: string := "A section 27.5 override changes which gate policy applies. It does not produce a distinct human approver, so it never satisfies a threshold here. Override records are carried and counted separately and are never folded into the distinct-identity count, which is what stops a time-boxed record resolving to a silent permanent pass."
function RejectionOf(c: Ctx, r: J, i: nat): Opt<Carried> {
  if KindOf(c, r) == KRejection then Some(Carried(Ref(r, i), StrOrNull(Get(r, "identity_id")), "A rejection record is present for this role over this subject, which blocks the gate outright (SPEC.md section 27.2).")) else Nil
}
function OverrideOf(c: Ctx, r: J, i: nat): Opt<Carried> {
  if KindOf(c, r) == KOverride then Some(Carried(Ref(r, i), StrOrNull(Get(r, "identity_id")), OverrideText)) else Nil
}
function UnsignedOf(c: Ctx, r: J, i: nat): Opt<Unsigned> {
  var signed := Get(r, "signed") == JB(true);
  if KindOf(c, r) == KNoIdentity then Some(Unsigned(Ref(r, i), Nil, c.role, signed, "The record names no identity, so there is nobody for a signature to bind to and nobody to count. An anonymous approval is not conformant section 27 evidence."))
  else if KindOf(c, r) == KUnsigned then Some(Unsigned(Ref(r, i), StrOrNull(Get(r, "identity_id")), c.role, signed,
    if signed then "The record declares signed true but carries no section 16 eddsa-jcs-2022 proof bound to the named identity. The declaration is not the evidence, so the record is rejected and the disagreement is reported here."
    else "The record carries no section 16 eddsa-jcs-2022 proof bound to the named identity. An unsigned approval record is not conformant section 27 evidence, so it is rejected rather than counted."))
  else Nil
}
function FindingOf(c: Ctx, r: J, i: nat): Opt<Finding> {
  if KindOf(c, r) == KAgentPreparer then Some(Finding("HA_AGENT_PREPARER_CANNOT_APPROVE", Ref(r, i), Str(Get(r, "identity_id"), ""), JU, "This agent identity prepared the subject and also filed an approval over it. An autonomous agent must never be both preparer and approver of its own output (SPEC.md section 27.8), so the record is carried and is not counted. No mandate can cure this."))
  else if KindOf(c, r) == KAgentCounted || KindOf(c, r) == KAgentRefused then
    var v := MandateVerdict(r, c.role, c.asOf);
    Some(Finding(v.code, Ref(r, i), Str(Get(r, "identity_id"), ""), v.hash, v.detail))
  else Nil
}
function CountedOf(c: Ctx, r: J, i: nat): Opt<Counted> {
  if KindOf(c, r) == KHuman || KindOf(c, r) == KAgentCounted then Some(Counted(Ref(r, i), Str(Get(r, "identity_id"), ""), StrOrNull(Get(r, "record_hash")), Str(Get(r, "actor_type"), "human"), StrOrNull(Get(Proof(r), "verificationMethod")))) else Nil
}
// Keep, in order, what the loop pushes for the first n records.
function Collect<T(==)>(rs: seq<J>, f: (J, nat) -> Opt<T>, n: nat): (out: seq<T>)
  requires n <= |rs|
{
  if n == 0 then [] else Collect(rs, f, n - 1) + (if f(rs[n-1], n-1).Some? then [f(rs[n-1], n-1).x] else [])
}
function Count<T>(rs: seq<J>, f: (J, nat) -> Opt<T>, n: nat): nat
  requires n <= |rs|
{
  if n == 0 then 0 else Count(rs, f, n - 1) + (if f(rs[n-1], n-1).Some? then 1 else 0)
}
lemma CollectLength<T>(rs: seq<J>, f: (J, nat) -> Opt<T>, n: nat)
  requires n <= |rs|
  ensures |Collect(rs, f, n)| == Count(rs, f, n)
{
  if n > 0 {
    CollectLength(rs, f, n - 1);
  }
}
lemma CollectHas<T>(rs: seq<J>, f: (J, nat) -> Opt<T>, n: nat, i: nat)
  requires 0 <= i < n <= |rs|
  ensures f(rs[i], i).Some? ==> f(rs[i], i).x in Collect(rs, f, n)
  decreases n
{
  if n > 0 {
    if i < n - 1 {
      CollectHas(rs, f, n - 1, i);
    }
  }
}
lemma CollectOnly<T>(rs: seq<J>, f: (J, nat) -> Opt<T>, n: nat, x: T)
  requires n <= |rs|
  ensures x in Collect(rs, f, n) ==> exists i :: 0 <= i < n && f(rs[i], i) == Some(x)
  decreases n
{
  if n > 0 {
    if x in Collect(rs, f, n - 1) {
      CollectOnly(rs, f, n - 1, x);
    }
  }
}

function Distinct(xs: seq<string>): seq<string>
{
  if |xs| == 0 then [] else
    var p := Distinct(xs[..|xs|-1]); var x := xs[|xs|-1];
    assert xs == xs[..|xs|-1] + [x];
    if x in p then p else p + [x]
}
function Ids(cs: seq<Counted>): seq<string>
{ if |cs| == 0 then [] else Ids(cs[..|cs|-1]) + [cs[|cs|-1].identity_id] }
lemma DistinctHas(xs: seq<string>, x: string)
  ensures x in Distinct(xs) <==> x in xs
  decreases |xs|
{
  if |xs| > 0 {
    DistinctHas(xs[..|xs|-1], x);
  }
}
lemma DistinctNodup(xs: seq<string>)
  ensures forall i, j :: 0 <= i < j < |Distinct(xs)| ==> Distinct(xs)[i] != Distinct(xs)[j]
  decreases |xs|
{
  if |xs| > 0 {
    var pre := Distinct(xs[..|xs|-1]);
    var x := xs[|xs|-1];
    DistinctNodup(xs[..|xs|-1]);
    DistinctHas(xs[..|xs|-1], x);
    if x !in pre {
      assert Distinct(xs) == pre + [x];
      forall i, j | 0 <= i < j < |pre + [x]| ensures (pre + [x])[i] != (pre + [x])[j] {
        if j == |pre| {
          assert (pre + [x])[j] == x;
        }
      }
    }
  }
}
lemma IdsLen(cs: seq<Counted>)
  ensures |Ids(cs)| == |cs|
  decreases |cs|
{
  if |cs| > 0 {
    IdsLen(cs[..|cs|-1]);
  }
}
lemma IdsMem(cs: seq<Counted>, x: string)
  ensures x in Ids(cs) <==> exists i :: 0 <= i < |cs| && cs[i].identity_id == x
  decreases |cs|
{
  if |cs| > 0 {
    var pre := cs[..|cs|-1];
    var last := cs[|cs|-1];
    IdsMem(pre, x);
    assert Ids(cs) == Ids(pre) + [last.identity_id];
    assert (x in Ids(cs)) <==> (x in Ids(pre) || x == last.identity_id);
    assert (exists i :: 0 <= i < |cs| && cs[i].identity_id == x) <==> ((exists i :: 0 <= i < |pre| && pre[i].identity_id == x) || x == last.identity_id);
  }
}
function ForId(cs: seq<Counted>, id: string): seq<Counted> {
  if |cs| == 0 then [] else ForId(cs[..|cs|-1], id) + (if cs[|cs|-1].identity_id == id then [cs[|cs|-1]] else [])
}
function Refs(cs: seq<Counted>): seq<string> { if |cs| == 0 then [] else Refs(cs[..|cs|-1]) + [cs[|cs|-1].record_ref] }
function Methods(cs: seq<Counted>): seq<string> {
  if |cs| == 0 then [] else
    var p := Methods(cs[..|cs|-1]); var m := cs[|cs|-1].verification_method;
    if m.Some? && m.x !in p then p + [m.x] else p
}
function DupEntry(id: string, mine: seq<Counted>): Duplicate {
  var k := |mine|; var ms := Methods(mine);
  Duplicate(id, k, 1, Refs(mine), ms, |ms| > 1,
    if |ms| > 1 then "This identity signed " + IntStr(k) + " times using " + IntStr(|ms|) + " different verification methods. Different keys are still one person, so the identity counts once toward the threshold."
    else "This identity filed " + IntStr(k) + " approval records over this subject. One human signing twice is still one approver, so the identity counts once toward the threshold.")
}
function Dups(ids: seq<string>, cs: seq<Counted>): seq<Duplicate> {
  if |ids| == 0 then [] else
    var mine := ForId(cs, ids[|ids|-1]);
    Dups(ids[..|ids|-1], cs) + (if |mine| < 2 then [] else [DupEntry(ids[|ids|-1], mine)])
}

// ---------- the verdict arithmetic ----------
function RoleEligible(role: string): bool { role in Roles && !(role in ["examiner"]) }
function Satisfied(present: bool, eligible: bool, valid: bool, blocked: bool, d: int, th: int): bool { present && eligible && valid && !blocked && d >= th }
function Shortfall(valid: bool, d: int, th: int): Opt<int> { if valid then Some(if th - d > 0 then th - d else 0) else Nil }
function Blocked(rejections: int): bool { rejections > 0 }
function Dual(valid: bool, th: int): bool { valid && th == 2 }

// ---------- input readings used in the statements ----------
function Records(pp: J): seq<J> { Arr(Get(pp, "signatory_records")) }
function Context(pp: J): Ctx { Ctx(StrOrNull(Get(pp, "subject_hash")), Str(Get(pp, "required_role"), "UNSTATED"), IsoDate(Get(pp, "as_of_date")), StrOrNull(Get(Get(pp, "prepared_by"), "identity_id"))) }
predicate ThresholdOk(v: J) { v.JNum? && v.r.Floor as real == v.r && 1.0 <= v.r <= 9007199254740991.0 }
// The threshold value as a natural number, zero when it is not a valid threshold.
function ThN(v: J): nat { if v.JNum? && v.r.Floor as real == v.r && 1.0 <= v.r <= 9007199254740991.0 then v.r.Floor as nat else 0 }
predicate SignedProofFor(rec: J, id: string) {
  Proof(rec).JO? && Get(Proof(rec), "cryptosuite") == JS("eddsa-jcs-2022") && Get(Proof(rec), "verificationMethod").JS? && id <= Get(Proof(rec), "verificationMethod").s
}
// The six conditions every counted record meets, and the extra ones for an agent.
predicate CountsHuman(c: Ctx, r: J) {
  (!NonEmpty(Get(r, "subject_hash")) || c.subject.Nil? || Trim(Get(r, "subject_hash").s) == c.subject.x)
  && Str(Get(r, "role"), "unstated") == c.role
  && Str(Get(r, "record_type"), "approval") == "approval"
  && NonEmpty(Get(r, "identity_id")) && SignedProofFor(r, Trim(Get(r, "identity_id").s))
}
predicate MandateHolds(m: J, role: string, asOf: Opt<string>) {
  !m.JU? && !m.JN?
  && NonEmpty(Get(m, "granted_role")) && Trim(Get(m, "granted_role").s) == role
  && NonEmpty(Get(m, "principal_identity_id")) && Str(Get(m, "principal_actor_type"), "unstated") == "human"
  && SignedProofFor(m, Trim(Get(m, "principal_identity_id").s))
  && IsoDate(Get(m, "valid_from")).Some? && IsoDate(Get(m, "valid_until")).Some? && asOf.Some?
  && !Less(asOf.x, IsoDate(Get(m, "valid_from")).x) && !Less(IsoDate(Get(m, "valid_until")).x, asOf.x)
}
predicate CountsAgent(c: Ctx, r: J) {
  CountsHuman(c, r) && !(c.preparer.Some? && Trim(Get(r, "identity_id").s) == c.preparer.x) && MandateHolds(Get(r, "delegation_mandate"), c.role, c.asOf)
}
lemma KindRule(c: Ctx, r: J)
  ensures (KindOf(c, r) == KHuman) <==> CountsHuman(c, r) && !IsAgent(r)
  ensures (KindOf(c, r) == KAgentCounted) <==> IsAgent(r) && CountsAgent(c, r)
{
}


// Named rule predicates for the quantified properties; they stay hidden in AssertSpec.
ghost predicate AsOfShape(pp: J, o: Result) {
  o.as_of_date.Some? <==> (var v := Get(pp, "as_of_date"); v.JS? && |v.s| >= 10 && (forall k :: k in [0, 1, 2, 3, 5, 6, 8, 9] ==> '0' <= v.s[k] <= '9') && v.s[4] == '-' && v.s[7] == '-')
}
ghost predicate CountedHumanIn(pp: J, o: Result) {
  forall i :: 0 <= i < |Records(pp)| && CountsHuman(Context(pp), Records(pp)[i]) && !IsAgent(Records(pp)[i]) ==> exists x :: x in o.counted_records && x.record_ref == Ref(Records(pp)[i], i) && x.identity_id == Str(Get(Records(pp)[i], "identity_id"), "")
}
ghost predicate CountedAgentIn(pp: J, o: Result) {
  forall i :: 0 <= i < |Records(pp)| && IsAgent(Records(pp)[i]) && CountsAgent(Context(pp), Records(pp)[i]) ==> exists x :: x in o.counted_records && x.record_ref == Ref(Records(pp)[i], i) && x.actor_type == "agent"
}
ghost predicate CountedFromRecords(pp: J, o: Result) {
  forall x :: x in o.counted_records ==> exists i :: 0 <= i < |Records(pp)| && x.record_ref == Ref(Records(pp)[i], i) && (if IsAgent(Records(pp)[i]) then CountsAgent(Context(pp), Records(pp)[i]) else CountsHuman(Context(pp), Records(pp)[i]))
}
ghost predicate IdsFromCounted(pp: J, o: Result) {
  forall id :: id in o.counted_identities <==> exists x :: x in o.counted_records && x.identity_id == id
}
ghost predicate IdsDistinct(o: Result) {
  forall i, j :: 0 <= i < j < |o.counted_identities| ==> o.counted_identities[i] != o.counted_identities[j]
}
ghost predicate RejectionEmpty(pp: J, o: Result) {
  |o.rejection_records| == 0 <==> forall i :: 0 <= i < |Records(pp)| ==> KindOf(Context(pp), Records(pp)[i]) != KRejection
}
ghost predicate ForeignRejected(pp: J, o: Result) {
  forall i :: 0 <= i < |Records(pp)| && NonEmpty(Get(Records(pp)[i], "subject_hash")) && NonEmpty(Get(pp, "subject_hash")) && Str(Get(Records(pp)[i], "subject_hash"), "") != Str(Get(pp, "subject_hash"), "") ==> exists x :: x in o.foreign_subject_records_rejected && x.record_ref == Ref(Records(pp)[i], i)
}
method TwinCompute(pp: J) returns (o: Result)
  ensures AsOfShape(pp, o)
  ensures o.as_of_date.Some? ==> Get(pp, "as_of_date").JS? && |Get(pp, "as_of_date").s| >= 10 && o.as_of_date.x == Get(pp, "as_of_date").s[0..10]
  ensures o.regime.regime_label == Str(Get(pp, "regime_label"), "UNSTATED") && o.regime.certification_ref == Str(Get(pp, "certification_ref"), "UNSTATED") && o.regime.regime_label_is_free_text
  ensures o.regime.basis == "regime_label is free text supplied by the caller and is never interpreted. Nothing in this computation branches on it, no statute is matched against it, and no citation is emitted for it. It records which certification the evidence was assembled for so a reader is not left guessing."
  ensures o.subject.subject_hash == Context(pp).subject && (o.subject.subject_present <==> NonEmpty(Get(pp, "subject_hash")))
  ensures o.subject.subject_class == Str(Get(pp, "subject_class"), "unstated") && !o.subject.subject_recomputed_here
  ensures o.subject.subject_binding_source == (if Str(Get(pp, "subject_class"), "unstated") == "attested_artifact" then "art-502-bind-attested-subject" else "the producing node")
  ensures o.subject.subject_limit == (if Str(Get(pp, "subject_class"), "unstated") == "attested_artifact" then "This subject is a section 27.4 attested artifact. It evidences producer pinning, input binding and content integrity, and it carries no section 18 compute proof and no section 16 or 17 re-execution claim. It never evidences that the arithmetic inside the producer output is correct." else "The subject identifier is taken as supplied and is not recomputed here. Whether the subject artifact itself verifies is decided where it was sealed, not on this surface.")
  ensures o.role_policy.required_role == Context(pp).role
  ensures (o.role_policy.role_known <==> Context(pp).role in Roles) && (o.role_policy.role_read_only <==> Context(pp).role == "examiner") && (o.role_policy.role_eligible <==> (Context(pp).role in ["preparer", "reviewer", "approver", "attestor", "submitter", "model_owner", "compliance_officer"]))
  ensures o.role_policy.permitted_roles == ["preparer", "reviewer", "approver", "attestor", "submitter", "model_owner", "compliance_officer", "examiner"] && o.role_policy.read_only_roles == ["examiner"]
  ensures o.role_policy.reason == (if Context(pp).role == "examiner" then "A read-only role grants inspection and never approval authority (SPEC.md section 27.1), so it cannot satisfy a threshold. The gate is unsatisfied." else if Context(pp).role in Roles then "The required role is one of the closed section 27.1 roles and can carry approval authority." else "The required role is outside the closed section 27.1 role vocabulary. An unrecognised role holds the gate rather than falling through to a pass.")
  ensures o.threshold_policy.threshold_valid <==> ThresholdOk(Get(pp, "threshold_n"))
  ensures Get(pp, "threshold_n").JNum? && ThresholdOk(Get(pp, "threshold_n")) ==> o.threshold_policy.threshold_n == Some(Get(pp, "threshold_n").r.Floor) && (!(Get(pp, "threshold_n").JNum? && ThresholdOk(Get(pp, "threshold_n"))) ==> o.threshold_policy.threshold_n.Nil?)
  ensures o.threshold_policy.dual_control <==> (Get(pp, "threshold_n").JNum? && ThresholdOk(Get(pp, "threshold_n")) && Get(pp, "threshold_n").r == 2.0)
  ensures o.threshold_policy.threshold_construction == "in-toto integer threshold, applied per SPEC.md section 27.3: satisfied when at least N distinct identities have each filed a signed approval record naming this role and this subject."
  ensures o.threshold_policy.reason == (if Get(pp, "threshold_n").JNum? && ThresholdOk(Get(pp, "threshold_n")) then "A threshold of " + IntStr(ThN(Get(pp, "threshold_n"))) + " distinct " + Context(pp).role + " identities is required over this subject." else "No usable integer threshold of one or more was supplied. A threshold that cannot be read is unsatisfied; it never falls through to a pass.")
  ensures o.threshold_satisfied <==> NonEmpty(Get(pp, "subject_hash")) && Context(pp).role in ["preparer", "reviewer", "approver", "attestor", "submitter", "model_owner", "compliance_officer"] && Get(pp, "threshold_n").JNum? && ThresholdOk(Get(pp, "threshold_n")) && |o.rejection_records| == 0 && |o.counted_identities| as real >= Get(pp, "threshold_n").r
  ensures o.distinct_identities_counted == |o.counted_identities|
  ensures (Get(pp, "threshold_n").JNum? && ThresholdOk(Get(pp, "threshold_n")) ==> o.threshold_shortfall.Some? && o.threshold_shortfall.x == (if Get(pp, "threshold_n").r.Floor > |o.counted_identities| then Get(pp, "threshold_n").r.Floor - |o.counted_identities| else 0)) && (!(Get(pp, "threshold_n").JNum? && ThresholdOk(Get(pp, "threshold_n"))) ==> o.threshold_shortfall.Nil?)
  ensures CountedHumanIn(pp, o)
  ensures CountedAgentIn(pp, o)
  ensures CountedFromRecords(pp, o)
  ensures IdsFromCounted(pp, o)
  ensures IdsDistinct(o)
  ensures RejectionEmpty(pp, o)
  ensures ForeignRejected(pp, o)
  ensures o.records_summary.supplied_count == |Records(pp)|
  ensures o.records_summary.counted_record_count == |o.counted_records|
  ensures o.records_summary.distinct_identities_counted == |o.counted_identities|
  ensures o.records_summary.duplicate_identity_count == |o.duplicate_identities_collapsed|
  ensures o.records_summary.unsigned_rejected_count == |o.unsigned_records_rejected|
  ensures o.records_summary.foreign_subject_rejected_count == |o.foreign_subject_records_rejected|
  ensures o.records_summary.off_role_ignored_count == |o.off_role_records_ignored|
  ensures o.records_summary.rejection_record_count == |o.rejection_records|
  ensures o.records_summary.override_record_count == |o.override_records|
  ensures o.records_summary.agent_finding_count == |o.agent_parity_findings|
  ensures |o.counted_records| + |o.unsigned_records_rejected| + |o.foreign_subject_records_rejected| + |o.off_role_records_ignored| + |o.rejection_records| + |o.override_records| <= |Records(pp)|
  ensures o.duplicate_identities_collapsed == Dups(o.counted_identities, o.counted_records)
  ensures o.prepared_by.identity_id == StrOrNull(Get(Get(pp, "prepared_by"), "identity_id")) && o.prepared_by.actor_type == Str(Get(Get(pp, "prepared_by"), "actor_type"), "unstated")
  ensures o.verdict_reason == (if !NonEmpty(Get(pp, "subject_hash")) then "No subject hash was supplied, so there is nothing for an approval record to be about. The gate is unsatisfied." else if !(Context(pp).role in ["preparer", "reviewer", "approver", "attestor", "submitter", "model_owner", "compliance_officer"]) then o.role_policy.reason else if !(Get(pp, "threshold_n").JNum? && ThresholdOk(Get(pp, "threshold_n"))) then o.threshold_policy.reason else if |o.rejection_records| > 0 then "A rejection record is present for the role " + Context(pp).role + " over this subject. A rejection blocks the gate outright regardless of how many approvals were filed." else if o.threshold_satisfied then IntStr(|o.counted_identities|) + " distinct " + Context(pp).role + " identities each filed a signed approval record over this subject, which meets the required threshold of " + IntStr(ThN(Get(pp, "threshold_n"))) + "." else "Only " + IntStr(|o.counted_identities|) + " distinct " + Context(pp).role + " " + (if |o.counted_identities| == 1 then "identity" else "identities") + " can be counted against a required threshold of " + IntStr(ThN(Get(pp, "threshold_n"))) + ". A threshold over fewer than N distinct approvers is unsatisfied and does not auto-pass.")
{
  var c := Context(pp);
  var rs := Records(pp);
  var n := |rs|;
  var foreignF := (r: J, i: nat) => ForeignOf(c, r, i);
  var offF := (r: J, i: nat) => OffRoleOf(c, r, i);
  var rejF := (r: J, i: nat) => RejectionOf(c, r, i);
  var ovrF := (r: J, i: nat) => OverrideOf(c, r, i);
  var unsF := (r: J, i: nat) => UnsignedOf(c, r, i);
  var findF := (r: J, i: nat) => FindingOf(c, r, i);
  var cntF := (r: J, i: nat) => CountedOf(c, r, i);
  var foreign := Collect(rs, foreignF, n);
  var off := Collect(rs, offF, n);
  var rej := Collect(rs, rejF, n);
  var ovr := Collect(rs, ovrF, n);
  var uns := Collect(rs, unsF, n);
  var finds := Collect(rs, findF, n);
  var counted := Collect(rs, cntF, n);

  var subjectHash := c.subject;
  var sclass := Str(Get(pp, "subject_class"), "unstated");
  var attested := sclass == "attested_artifact";
  var subject := Subject(subjectHash, subjectHash.Some?, sclass, false,
    if attested then "art-502-bind-attested-subject" else "the producing node",
    if attested then "This subject is a section 27.4 attested artifact. It evidences producer pinning, input binding and content integrity, and it carries no section 18 compute proof and no section 16 or 17 re-execution claim. It never evidences that the arithmetic inside the producer output is correct."
    else "The subject identifier is taken as supplied and is not recomputed here. Whether the subject artifact itself verifies is decided where it was sealed, not on this surface.");

  var role := c.role;
  var known := role in Roles;
  var readOnly := role in ["examiner"];
  var eligible := RoleEligible(role);
  var rolePolicy := RolePolicy(role, known, readOnly, eligible, Roles, ["examiner"],
    if readOnly then "A read-only role grants inspection and never approval authority (SPEC.md section 27.1), so it cannot satisfy a threshold. The gate is unsatisfied."
    else if known then "The required role is one of the closed section 27.1 roles and can carry approval authority."
    else "The required role is outside the closed section 27.1 role vocabulary. An unrecognised role holds the gate rather than falling through to a pass.");

  var raw := Get(pp, "threshold_n");
  var valid := ThresholdOk(raw);
  var th: nat := if valid then raw.r.Floor else 0;
  var policy := ThresholdPolicy(if valid then Some(th) else Nil, valid,
    "in-toto integer threshold, applied per SPEC.md section 27.3: satisfied when at least N distinct identities have each filed a signed approval record naming this role and this subject.",
    Dual(valid, th),
    if valid then "A threshold of " + IntStr(th) + " distinct " + role + " identities is required over this subject."
    else "No usable integer threshold of one or more was supplied. A threshold that cannot be read is unsatisfied; it never falls through to a pass.");

  var ids := Distinct(Ids(counted));
  var dups := Dups(ids, counted);
  var d: nat := |ids|;
  var blocked := Blocked(|rej|);
  var satisfied := Satisfied(subject.subject_present, eligible, valid, blocked, d, th);
  var shortfall := Shortfall(valid, d, th);
  var reason :=
    if !subject.subject_present then "No subject hash was supplied, so there is nothing for an approval record to be about. The gate is unsatisfied."
    else if !eligible then rolePolicy.reason
    else if !valid then policy.reason
    else if blocked then "A rejection record is present for the role " + role + " over this subject. A rejection blocks the gate outright regardless of how many approvals were filed."
    else if satisfied then IntStr(d) + " distinct " + role + " identities each filed a signed approval record over this subject, which meets the required threshold of " + IntStr(th) + "."
    else "Only " + IntStr(d) + " distinct " + role + " " + (if d == 1 then "identity" else "identities") + " can be counted against a required threshold of " + IntStr(th) + ". A threshold over fewer than N distinct approvers is unsatisfied and does not auto-pass.";

  var summary := Summary(n, |counted|, d, |dups|, |uns|, |foreign|, |off|, |rej|, |ovr|, |finds|);
  o := Result(Regime(Str(Get(pp, "regime_label"), "UNSTATED"), true, Str(Get(pp, "certification_ref"), "UNSTATED"), "regime_label is free text supplied by the caller and is never interpreted. Nothing in this computation branches on it, no statute is matched against it, and no citation is emitted for it. It records which certification the evidence was assembled for so a reader is not left guessing."),
    c.asOf, subject, rolePolicy, policy, satisfied, d, shortfall, ids, counted, dups, uns, foreign, off, rej, ovr, finds,
    Prepared(c.preparer, Str(Get(Get(pp, "prepared_by"), "actor_type"), "unstated")), summary, reason);

  CountedFacts(c, rs, cntF);
  RejectionFacts(c, rs, rejF);
  ForeignFacts(c, rs, foreignF);
  SizeFacts(c, rs, n);
  DistinctNodup(Ids(counted));
  forall id: string {:trigger id in ids} ensures id in ids <==> exists x :: x in counted && x.identity_id == id {
    IdsMem(counted, id);
    DistinctHas(Ids(counted), id);
  }
}

method TwinComputeFull(pp: J) returns (o: Result)
{
  o := TwinCompute(pp);
}

lemma CountedFacts(c: Ctx, rs: seq<J>, f: (J, nat) -> Opt<Counted>)
  requires forall r: J, i: nat :: f(r, i) == CountedOf(c, r, i)
  ensures forall i :: 0 <= i < |rs| && CountsHuman(c, rs[i]) && !IsAgent(rs[i]) ==> exists x :: x in Collect(rs, f, |rs|) && x.record_ref == Ref(rs[i], i) && x.identity_id == Trim(Get(rs[i], "identity_id").s)
  ensures forall i :: 0 <= i < |rs| && IsAgent(rs[i]) && CountsAgent(c, rs[i]) ==> exists x :: x in Collect(rs, f, |rs|) && x.record_ref == Ref(rs[i], i) && x.actor_type == "agent"
  ensures forall x :: x in Collect(rs, f, |rs|) ==> exists i :: 0 <= i < |rs| && x.record_ref == Ref(rs[i], i) && (if IsAgent(rs[i]) then CountsAgent(c, rs[i]) else CountsHuman(c, rs[i]))
{
  var all := Collect(rs, f, |rs|);
  forall i | 0 <= i < |rs| && CountsHuman(c, rs[i]) && !IsAgent(rs[i])
    ensures exists x :: x in all && x.record_ref == Ref(rs[i], i) && x.identity_id == Trim(Get(rs[i], "identity_id").s)
  { KindRule(c, rs[i]); assert f(rs[i], i).Some?; CollectHas(rs, f, |rs|, i); assert f(rs[i], i).x in all; }
  forall i | 0 <= i < |rs| && IsAgent(rs[i]) && CountsAgent(c, rs[i])
    ensures exists x :: x in all && x.record_ref == Ref(rs[i], i) && x.actor_type == "agent"
  { KindRule(c, rs[i]); assert f(rs[i], i).Some?; CollectHas(rs, f, |rs|, i); assert f(rs[i], i).x in all; }
  forall x | x in all
    ensures exists i :: 0 <= i < |rs| && x.record_ref == Ref(rs[i], i) && (if IsAgent(rs[i]) then CountsAgent(c, rs[i]) else CountsHuman(c, rs[i]))
  { CollectOnly(rs, f, |rs|, x); var i :| 0 <= i < |rs| && f(rs[i], i) == Some(x); KindRule(c, rs[i]); }
}
lemma RejectionFacts(c: Ctx, rs: seq<J>, f: (J, nat) -> Opt<Carried>)
  requires forall r: J, i: nat :: f(r, i) == RejectionOf(c, r, i)
  ensures |Collect(rs, f, |rs|)| == 0 <==> forall i :: 0 <= i < |rs| ==> KindOf(c, rs[i]) != KRejection
{
  var all := Collect(rs, f, |rs|);
  if |all| == 0 {
    forall i | 0 <= i < |rs| ensures KindOf(c, rs[i]) != KRejection {
      if KindOf(c, rs[i]) == KRejection { CollectHas(rs, f, |rs|, i); assert f(rs[i], i).x in all; }
    }
  } else {
    assert all[0] in all;
    CollectOnly(rs, f, |rs|, all[0]);
    var i :| 0 <= i < |rs| && f(rs[i], i) == Some(all[0]);
  }
}
lemma ForeignFacts(c: Ctx, rs: seq<J>, f: (J, nat) -> Opt<Foreign>)
  requires forall r: J, i: nat :: f(r, i) == ForeignOf(c, r, i)
  ensures forall i :: 0 <= i < |rs| && NonEmpty(Get(rs[i], "subject_hash")) && c.subject.Some? && Trim(Get(rs[i], "subject_hash").s) != c.subject.x ==> exists x :: x in Collect(rs, f, |rs|) && x.record_ref == Ref(rs[i], i)
{
  forall i | 0 <= i < |rs| && NonEmpty(Get(rs[i], "subject_hash")) && c.subject.Some? && Trim(Get(rs[i], "subject_hash").s) != c.subject.x
    ensures exists x :: x in Collect(rs, f, |rs|) && x.record_ref == Ref(rs[i], i)
  { assert KindOf(c, rs[i]) == KForeign; CollectHas(rs, f, |rs|, i); assert f(rs[i], i).x in Collect(rs, f, |rs|); }
}
lemma SizeFacts(c: Ctx, rs: seq<J>, n: nat)
  requires n <= |rs|
  ensures |Collect(rs, (r: J, i: nat) => CountedOf(c, r, i), n)| + |Collect(rs, (r: J, i: nat) => UnsignedOf(c, r, i), n)| + |Collect(rs, (r: J, i: nat) => ForeignOf(c, r, i), n)| + |Collect(rs, (r: J, i: nat) => OffRoleOf(c, r, i), n)| + |Collect(rs, (r: J, i: nat) => RejectionOf(c, r, i), n)| + |Collect(rs, (r: J, i: nat) => OverrideOf(c, r, i), n)| <= n
{
  if n > 0 {
    SizeFacts(c, rs, n - 1);
  }
}

// ---------- examples ----------
function Sig(id: string, key: string): J { JO(["proof"], map["proof" := JO(["cryptosuite", "verificationMethod"], map["cryptosuite" := JS("eddsa-jcs-2022"), "verificationMethod" := JS(key)])]) }
lemma ExampleSignature()
  ensures Conformant(JO([], map["audit_signature" := Sig("a", "a#1")]), "a")
  ensures !Conformant(JO([], map["audit_signature" := Sig("a", "b#1")]), "a")
  ensures !Conformant(JO([], map[]), "a")
{
  assert "b#1"[0] != "a"[0];
  assert "a" <= "a#1";
}
lemma ExampleWindowEdges()
  ensures !Less("2027-01-01", "2027-01-01") && Less("2027-01-01", "2027-01-02") && !Less("2027-01-02", "2027-01-01")
  ensures IsoDate(JS("2027-01-09T00:00")) == Some("2027-01-09")
  ensures IsoDate(JS("2027-1-9")) == Nil
{
  assert "2027-01-09T00:00"[..10] == "2027-01-09";
}
lemma ExampleText()
  ensures IntStr(12) == "12" && Trim(" a ") == "a" && !NonEmpty(JS("  "))
{
}
lemma ExampleVerdictArithmetic()
  ensures RoleEligible("attestor") && !RoleEligible("examiner") && !RoleEligible("intern")
  ensures Satisfied(true, true, true, false, 2, 2) && !Satisfied(true, true, true, false, 1, 2) && !Satisfied(true, true, true, true, 2, 2) && !Satisfied(true, false, true, false, 2, 2)
  ensures Shortfall(true, 1, 2) == Some(1) && Shortfall(true, 3, 2) == Some(0) && Shortfall(false, 0, 0) == Nil
  ensures !Blocked(0) && Blocked(1)
  ensures Dual(true, 2) && !Dual(true, 3) && !Dual(true, 1)
  ensures IntStr(9) == "9" && IntStr(10) == "10"
{
}
lemma ExampleDates()
  ensures IsoDate(JS("2027-01-09")) == Some("2027-01-09")
  ensures IsoDate(JS("2027x01-09")) == Nil && IsoDate(JS("2027-01x09")) == Nil && IsoDate(JS("2027-01-0")) == Nil
{
  assert "2027-01-09"[..10] == "2027-01-09";
  assert "2027x01-09"[4] == 'x'; assert "2027-01x09"[7] == 'x';
}
lemma ExampleRecordKinds()
  ensures KindOf(Ctx(Nil, "attestor", Nil, Nil), JO([], map["role" := JS("attestor"), "record_type" := JS("rejection")])) == KRejection
  ensures KindOf(Ctx(Nil, "attestor", Nil, Nil), JO([], map["role" := JS("attestor"), "record_type" := JS("override")])) == KOverride
  ensures KindOf(Ctx(Nil, "attestor", Nil, Nil), JO([], map["role" := JS("attestor"), "record_type" := JS("note")])) == KOtherType
  ensures KindOf(Ctx(Nil, "attestor", Nil, Nil), JO([], map["role" := JS("attestor")])) == KNoIdentity
{
  assert Trim("attestor") == "attestor"; assert Trim("rejection") == "rejection"; assert Trim("override") == "override"; assert Trim("note") == "note";
}
lemma ExampleDuplicateThreshold()
  ensures |Dups(["a"], [Counted("1", "a", Nil, "human", Nil), Counted("2", "a", Nil, "human", Nil)])| == 1
  ensures |Dups(["a"], [Counted("1", "a", Nil, "human", Nil)])| == 0
{
  var one := Counted("1", "a", Nil, "human", Nil); var two := Counted("2", "a", Nil, "human", Nil);
  assert [one, two][..1] == [one]; assert [one][..0] == [];
  assert ForId([one], "a") == [one];
  assert ForId([one, two], "a") == [one, two];
  assert ["a"][..0] == [];
}

method AssertSpec(pp: J)
{
  hide *;
  var o := TwinCompute(pp);
  assert AsOfShape(pp, o);
  assert o.as_of_date.Some? ==> Get(pp, "as_of_date").JS? && |Get(pp, "as_of_date").s| >= 10 && o.as_of_date.x == Get(pp, "as_of_date").s[0..10];
  assert o.regime.regime_label == Str(Get(pp, "regime_label"), "UNSTATED") && o.regime.certification_ref == Str(Get(pp, "certification_ref"), "UNSTATED") && o.regime.regime_label_is_free_text;
  assert o.regime.basis == "regime_label is free text supplied by the caller and is never interpreted. Nothing in this computation branches on it, no statute is matched against it, and no citation is emitted for it. It records which certification the evidence was assembled for so a reader is not left guessing.";
  assert o.subject.subject_hash == Context(pp).subject && (o.subject.subject_present <==> NonEmpty(Get(pp, "subject_hash")));
  assert o.subject.subject_class == Str(Get(pp, "subject_class"), "unstated") && !o.subject.subject_recomputed_here;
  assert o.subject.subject_binding_source == (if Str(Get(pp, "subject_class"), "unstated") == "attested_artifact" then "art-502-bind-attested-subject" else "the producing node");
  assert o.subject.subject_limit == (if Str(Get(pp, "subject_class"), "unstated") == "attested_artifact" then "This subject is a section 27.4 attested artifact. It evidences producer pinning, input binding and content integrity, and it carries no section 18 compute proof and no section 16 or 17 re-execution claim. It never evidences that the arithmetic inside the producer output is correct." else "The subject identifier is taken as supplied and is not recomputed here. Whether the subject artifact itself verifies is decided where it was sealed, not on this surface.");
  assert o.role_policy.required_role == Context(pp).role;
  assert (o.role_policy.role_known <==> Context(pp).role in Roles) && (o.role_policy.role_read_only <==> Context(pp).role == "examiner") && (o.role_policy.role_eligible <==> (Context(pp).role in ["preparer", "reviewer", "approver", "attestor", "submitter", "model_owner", "compliance_officer"]));
  assert o.role_policy.permitted_roles == ["preparer", "reviewer", "approver", "attestor", "submitter", "model_owner", "compliance_officer", "examiner"] && o.role_policy.read_only_roles == ["examiner"];
  assert o.role_policy.reason == (if Context(pp).role == "examiner" then "A read-only role grants inspection and never approval authority (SPEC.md section 27.1), so it cannot satisfy a threshold. The gate is unsatisfied." else if Context(pp).role in Roles then "The required role is one of the closed section 27.1 roles and can carry approval authority." else "The required role is outside the closed section 27.1 role vocabulary. An unrecognised role holds the gate rather than falling through to a pass.");
  assert o.threshold_policy.threshold_valid <==> ThresholdOk(Get(pp, "threshold_n"));
  assert Get(pp, "threshold_n").JNum? && ThresholdOk(Get(pp, "threshold_n")) ==> o.threshold_policy.threshold_n == Some(Get(pp, "threshold_n").r.Floor) && (!(Get(pp, "threshold_n").JNum? && ThresholdOk(Get(pp, "threshold_n"))) ==> o.threshold_policy.threshold_n.Nil?);
  assert o.threshold_policy.dual_control <==> (Get(pp, "threshold_n").JNum? && ThresholdOk(Get(pp, "threshold_n")) && Get(pp, "threshold_n").r == 2.0);
  assert o.threshold_policy.threshold_construction == "in-toto integer threshold, applied per SPEC.md section 27.3: satisfied when at least N distinct identities have each filed a signed approval record naming this role and this subject.";
  assert o.threshold_policy.reason == (if Get(pp, "threshold_n").JNum? && ThresholdOk(Get(pp, "threshold_n")) then "A threshold of " + IntStr(ThN(Get(pp, "threshold_n"))) + " distinct " + Context(pp).role + " identities is required over this subject." else "No usable integer threshold of one or more was supplied. A threshold that cannot be read is unsatisfied; it never falls through to a pass.");
  assert o.threshold_satisfied <==> NonEmpty(Get(pp, "subject_hash")) && Context(pp).role in ["preparer", "reviewer", "approver", "attestor", "submitter", "model_owner", "compliance_officer"] && Get(pp, "threshold_n").JNum? && ThresholdOk(Get(pp, "threshold_n")) && |o.rejection_records| == 0 && |o.counted_identities| as real >= Get(pp, "threshold_n").r;
  assert o.distinct_identities_counted == |o.counted_identities|;
  assert (Get(pp, "threshold_n").JNum? && ThresholdOk(Get(pp, "threshold_n")) ==> o.threshold_shortfall.Some? && o.threshold_shortfall.x == (if Get(pp, "threshold_n").r.Floor > |o.counted_identities| then Get(pp, "threshold_n").r.Floor - |o.counted_identities| else 0)) && (!(Get(pp, "threshold_n").JNum? && ThresholdOk(Get(pp, "threshold_n"))) ==> o.threshold_shortfall.Nil?);
  assert CountedHumanIn(pp, o);
  assert CountedAgentIn(pp, o);
  assert CountedFromRecords(pp, o);
  assert IdsFromCounted(pp, o);
  assert IdsDistinct(o);
  assert RejectionEmpty(pp, o);
  assert ForeignRejected(pp, o);
  assert o.records_summary.supplied_count == |Records(pp)|;
  assert o.records_summary.counted_record_count == |o.counted_records|;
  assert o.records_summary.distinct_identities_counted == |o.counted_identities|;
  assert o.records_summary.duplicate_identity_count == |o.duplicate_identities_collapsed|;
  assert o.records_summary.unsigned_rejected_count == |o.unsigned_records_rejected|;
  assert o.records_summary.foreign_subject_rejected_count == |o.foreign_subject_records_rejected|;
  assert o.records_summary.off_role_ignored_count == |o.off_role_records_ignored|;
  assert o.records_summary.rejection_record_count == |o.rejection_records|;
  assert o.records_summary.override_record_count == |o.override_records|;
  assert o.records_summary.agent_finding_count == |o.agent_parity_findings|;
  assert |o.counted_records| + |o.unsigned_records_rejected| + |o.foreign_subject_records_rejected| + |o.off_role_records_ignored| + |o.rejection_records| + |o.override_records| <= |Records(pp)|;
  assert o.duplicate_identities_collapsed == Dups(o.counted_identities, o.counted_records);
  assert o.prepared_by.identity_id == StrOrNull(Get(Get(pp, "prepared_by"), "identity_id")) && o.prepared_by.actor_type == Str(Get(Get(pp, "prepared_by"), "actor_type"), "unstated");
  assert o.verdict_reason == (if !NonEmpty(Get(pp, "subject_hash")) then "No subject hash was supplied, so there is nothing for an approval record to be about. The gate is unsatisfied." else if !(Context(pp).role in ["preparer", "reviewer", "approver", "attestor", "submitter", "model_owner", "compliance_officer"]) then o.role_policy.reason else if !(Get(pp, "threshold_n").JNum? && ThresholdOk(Get(pp, "threshold_n"))) then o.threshold_policy.reason else if |o.rejection_records| > 0 then "A rejection record is present for the role " + Context(pp).role + " over this subject. A rejection blocks the gate outright regardless of how many approvals were filed." else if o.threshold_satisfied then IntStr(|o.counted_identities|) + " distinct " + Context(pp).role + " identities each filed a signed approval record over this subject, which meets the required threshold of " + IntStr(ThN(Get(pp, "threshold_n"))) + "." else "Only " + IntStr(|o.counted_identities|) + " distinct " + Context(pp).role + " " + (if |o.counted_identities| == 1 then "identity" else "identities") + " can be counted against a required threshold of " + IntStr(ThN(Get(pp, "threshold_n"))) + ". A threshold over fewer than N distinct approvers is unsatisfied and does not auto-pass.");
}
