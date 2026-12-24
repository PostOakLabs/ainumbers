// Model of the agent incident record composer: declared identity, incident,
// session evidence, remediation and cross-link fields are copied into a record,
// with severity and status coerced to their allowed values, malformed evidence
// counted and dropped, and hash fields checked for shape.
//
// A field is either a string or absent: any value that is not a string is treated
// as absent, as the record does.

datatype OptStr = NoStr | YesStr(v: seq<char>)
datatype EvidenceIn = EvidenceIn(etype: OptStr, digest: OptStr)
datatype EvidenceOut = EvidenceOut(etype: seq<char>, digest: seq<char>)

datatype Out = Out(
  agent_id: OptStr,
  agent_version: OptStr,
  mandate_hash: OptStr,
  incident_id: OptStr,
  description: OptStr,
  severity_class: seq<char>,
  severity_coerced: bool,
  detected_at: OptStr,
  session_evidence: seq<EvidenceOut>,
  evidence_count: int,
  invalid_evidence_count: int,
  remediation_status: seq<char>,
  remediation_coerced: bool,
  remediation_notes: OptStr,
  escalation_record_hash: OptStr,
  escalation_record_hash_well_formed: bool,
  failure_receipt_hash: OptStr,
  failure_receipt_hash_well_formed: bool,
  cross_linked: bool,
  record_claim_strength: seq<char>,
  record_note: seq<char>
)

const RECORD_NOTE: seq<char> := "This is an incident evidence record for an incident the caller declares; not an incident-detection system, not a determination of fault, and not an insurance adjudication."

function OptVal(o: OptStr): seq<char>
{
  match o
  case NoStr => []
  case YesStr(s) => s
}

function NonEmpty(o: OptStr): bool
{
  match o
  case NoStr => false
  case YesStr(s) => |s| > 0
}

function InSet(t: seq<char>): bool
{
  t == "otel_span" || t == "in_toto_link"
}

function IsValidEvidence(e: EvidenceIn): bool
{
  match e.etype
  case NoStr => false
  case YesStr(t) => InSet(t) && NonEmpty(e.digest)
}

function FilterEvidence(es: seq<EvidenceIn>, i: int): seq<EvidenceOut>
  requires 0 <= i <= |es|
  decreases |es| - i
{
  if i == |es| then []
  else if IsValidEvidence(es[i])
    then [EvidenceOut(OptVal(es[i].etype), OptVal(es[i].digest))] + FilterEvidence(es, i + 1)
    else FilterEvidence(es, i + 1)
}

function InvalidCount(es: seq<EvidenceIn>, i: int): int
  requires 0 <= i <= |es|
  decreases |es| - i
{
  if i == |es| then 0
  else (if IsValidEvidence(es[i]) then 0 else 1) + InvalidCount(es, i + 1)
}

function ValidSeverity(t: seq<char>): bool
{
  t == "affirming" || t == "warning" || t == "contraindicated"
}

function SeverityOf(o: OptStr): seq<char>
{
  match o
  case NoStr => "warning"
  case YesStr(s) => if ValidSeverity(s) then s else "warning"
}

function SeverityCoerced(o: OptStr): bool
{
  match o
  case NoStr => true
  case YesStr(s) => !ValidSeverity(s)
}

function ValidStatus(t: seq<char>): bool
{
  t == "open" || t == "in_progress" || t == "resolved"
}

function StatusOf(o: OptStr): seq<char>
{
  match o
  case NoStr => "open"
  case YesStr(s) => if ValidStatus(s) then s else "open"
}

function StatusCoerced(o: OptStr): bool
{
  match o
  case NoStr => true
  case YesStr(s) => !ValidStatus(s)
}

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then (c as int + 32) as char else c
}

function LowerSeq(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else [LowerChar(s[0])] + LowerSeq(s[1..])
}

function IsHex(c: char): bool
{
  ('0' <= c <= '9') || ('a' <= c <= 'f') || ('A' <= c <= 'F')
}

function AllHex(s: seq<char>, i: int): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i == |s| then true else IsHex(s[i]) && AllHex(s, i + 1)
}

function IsHashShaped(s: seq<char>): bool
{
  if 7 <= |s| && LowerSeq(s[0..7]) == "sha256:"
    then 23 <= |s| && AllHex(s, 7)
    else 16 <= |s| && AllHex(s, 0)
}

function WellFormed(o: OptStr): bool
{
  match o
  case NoStr => false
  case YesStr(s) => IsHashShaped(s)
}

function CrossLinked(a: OptStr, b: OptStr): bool
{
  a.YesStr? || b.YesStr?
}

function ClaimStrength(a: OptStr, n: int): seq<char>
{
  match a
  case NoStr => "insufficient"
  case YesStr(s) => if |s| == 0 then "insufficient" else (if n == 0 then "declared-only" else "evidence-backed")
}

lemma InvalidCountNonneg(es: seq<EvidenceIn>, i: int)
  requires 0 <= i <= |es|
  ensures InvalidCount(es, i) >= 0
  decreases |es| - i
{
  if i < |es| {
    InvalidCountNonneg(es, i + 1);
    assert InvalidCount(es, i) == (if IsValidEvidence(es[i]) then 0 else 1) + InvalidCount(es, i + 1);
  }
}

lemma FilterCounts(es: seq<EvidenceIn>, i: int)
  requires 0 <= i <= |es|
  ensures |FilterEvidence(es, i)| + InvalidCount(es, i) == |es| - i
  decreases |es| - i
{
  if i < |es| {
    FilterCounts(es, i + 1);
    if IsValidEvidence(es[i]) {
      assert FilterEvidence(es, i) == [EvidenceOut(OptVal(es[i].etype), OptVal(es[i].digest))] + FilterEvidence(es, i + 1);
      assert |FilterEvidence(es, i)| == 1 + |FilterEvidence(es, i + 1)|;
    } else {
      assert FilterEvidence(es, i) == FilterEvidence(es, i + 1);
      assert InvalidCount(es, i) == 1 + InvalidCount(es, i + 1);
    }
  }
}
lemma FilterKeptValid(es: seq<EvidenceIn>, i: int)
  requires 0 <= i <= |es|
  ensures forall k :: 0 <= k < |FilterEvidence(es, i)| ==> InSet(FilterEvidence(es, i)[k].etype) && |FilterEvidence(es, i)[k].digest| > 0
  decreases |es| - i
{
  if i < |es| {
    FilterKeptValid(es, i + 1);
    if IsValidEvidence(es[i]) {
      var x := EvidenceOut(OptVal(es[i].etype), OptVal(es[i].digest));
      assert FilterEvidence(es, i) == [x] + FilterEvidence(es, i + 1);
      assert InSet(x.etype) && |x.digest| > 0;
      forall k | 0 <= k < |FilterEvidence(es, i)|
        ensures InSet(FilterEvidence(es, i)[k].etype) && |FilterEvidence(es, i)[k].digest| > 0
      {
        if k == 0 {
          assert FilterEvidence(es, i)[0] == x;
        } else {
          assert FilterEvidence(es, i)[k] == FilterEvidence(es, i + 1)[k - 1];
        }
      }
    } else {
      assert FilterEvidence(es, i) == FilterEvidence(es, i + 1);
    }
  }
}

method TwinCompute(
  agent_id: OptStr, agent_version: OptStr, mandate_hash: OptStr,
  incident_id: OptStr, description: OptStr, declared_severity: OptStr, detected_at: OptStr,
  evidence_in: seq<EvidenceIn>,
  declared_status: OptStr, remediation_notes: OptStr,
  escalation_record_hash: OptStr, failure_receipt_hash: OptStr
) returns (o: Out)
  ensures o.agent_id == agent_id
  ensures o.agent_version == agent_version
  ensures o.mandate_hash == mandate_hash
  ensures o.incident_id == incident_id
  ensures o.description == description
  ensures o.severity_class == SeverityOf(declared_severity)
  ensures o.severity_coerced == SeverityCoerced(declared_severity)
  ensures o.detected_at == detected_at
  ensures o.session_evidence == FilterEvidence(evidence_in, 0)
  ensures o.evidence_count == |o.session_evidence|
  ensures o.invalid_evidence_count >= 0
  ensures o.evidence_count <= |evidence_in|
  ensures o.evidence_count + o.invalid_evidence_count == |evidence_in|
  ensures o.remediation_status == StatusOf(declared_status)
  ensures o.remediation_coerced == StatusCoerced(declared_status)
  ensures o.remediation_notes == remediation_notes
  ensures o.escalation_record_hash == escalation_record_hash
  ensures o.escalation_record_hash_well_formed == WellFormed(escalation_record_hash)
  ensures o.failure_receipt_hash == failure_receipt_hash
  ensures o.failure_receipt_hash_well_formed == WellFormed(failure_receipt_hash)
  ensures o.cross_linked == CrossLinked(escalation_record_hash, failure_receipt_hash)
  ensures o.record_claim_strength == ClaimStrength(agent_id, o.evidence_count)
  ensures o.record_note == RECORD_NOTE
  ensures o.invalid_evidence_count <= |evidence_in|
{
  var kept := FilterEvidence(evidence_in, 0);
  var bad := InvalidCount(evidence_in, 0);
  InvalidCountNonneg(evidence_in, 0);
  FilterCounts(evidence_in, 0);
  var n := |kept|;
  o := Out(agent_id, agent_version, mandate_hash, incident_id, description,
    SeverityOf(declared_severity), SeverityCoerced(declared_severity), detected_at,
    kept, n, bad, StatusOf(declared_status), StatusCoerced(declared_status),
    remediation_notes, escalation_record_hash, WellFormed(escalation_record_hash),
    failure_receipt_hash, WellFormed(failure_receipt_hash),
    CrossLinked(escalation_record_hash, failure_receipt_hash),
    ClaimStrength(agent_id, n), RECORD_NOTE);
}

datatype EvidenceList = NotAList | ListOf(items: seq<EvidenceIn>)

function Items(l: EvidenceList): seq<EvidenceIn>
{
  match l
  case NotAList => []
  case ListOf(x) => x
}

function PresentIfFilled(o: OptStr): OptStr
{
  if NonEmpty(o) then o else NoStr
}

method TwinComputeFull(
  agent_id: OptStr, agent_version: OptStr, mandate_hash: OptStr,
  incident_id: OptStr, description: OptStr, declared_severity: OptStr, detected_at: OptStr,
  evidence: EvidenceList,
  declared_status: OptStr, remediation_notes: OptStr,
  escalation_record_hash: OptStr, failure_receipt_hash: OptStr
) returns (o: Out)
{
  o := TwinCompute(PresentIfFilled(agent_id), agent_version, mandate_hash, incident_id, description, declared_severity, detected_at,
    Items(evidence), declared_status, remediation_notes, escalation_record_hash, failure_receipt_hash);
}

method AssertSpec(agent_id: OptStr, agent_version: OptStr, mandate_hash: OptStr, incident_id: OptStr, description: OptStr, declared_severity: OptStr, detected_at: OptStr, evidence_in: seq<EvidenceIn>, declared_status: OptStr, remediation_notes: OptStr, escalation_record_hash: OptStr, failure_receipt_hash: OptStr)
{
  var o := TwinCompute(agent_id, agent_version, mandate_hash, incident_id, description, declared_severity, detected_at, evidence_in, declared_status, remediation_notes, escalation_record_hash, failure_receipt_hash);
  assert o.agent_id == agent_id;
  assert o.agent_version == agent_version;
  assert o.mandate_hash == mandate_hash;
  assert o.incident_id == incident_id;
  assert o.description == description;
  assert o.severity_class == SeverityOf(declared_severity);
  assert o.severity_coerced == SeverityCoerced(declared_severity);
  assert o.detected_at == detected_at;
  assert o.session_evidence == FilterEvidence(evidence_in, 0);
  assert o.evidence_count == |o.session_evidence|;
  assert o.invalid_evidence_count >= 0;
  assert o.evidence_count <= |evidence_in|;
  assert o.evidence_count + o.invalid_evidence_count == |evidence_in|;
  assert o.remediation_status == StatusOf(declared_status);
  assert o.remediation_coerced == StatusCoerced(declared_status);
  assert o.remediation_notes == remediation_notes;
  assert o.escalation_record_hash == escalation_record_hash;
  assert o.escalation_record_hash_well_formed == WellFormed(escalation_record_hash);
  assert o.failure_receipt_hash == failure_receipt_hash;
  assert o.failure_receipt_hash_well_formed == WellFormed(failure_receipt_hash);
  assert o.cross_linked == CrossLinked(escalation_record_hash, failure_receipt_hash);
  assert o.record_claim_strength == ClaimStrength(agent_id, o.evidence_count);
  assert o.record_note == RECORD_NOTE;
  assert o.invalid_evidence_count <= |evidence_in|;
}
