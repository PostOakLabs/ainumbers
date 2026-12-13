// Target: art-418-idv-verification-failure-incident-composer
// Dafny model. Model of compute(pp) over exact seq<char>, int and bool.
// NO float types anywhere. Nullable strings are OptStr. The kernel's hash
// shape regex /^(sha256:)?[0-9a-f]{16,}$/i is modelled as isHashShaped over
// seq<char>. Vocabulary membership and evidence-row checks are decided here;
// the driver only normalizes values to OptStr / parallel sequences.

datatype OptStr = NoStr | Str(s: seq<char>)

predicate isHexChar(c: char)
{
  ('0' <= c <= '9') || ('a' <= c <= 'f') || ('A' <= c <= 'F')
}

predicate allHex(s: seq<char>)
{
  forall i | 0 <= i < |s| :: isHexChar(s[i])
}

predicate shaPrefix(s: seq<char>)
{
  |s| >= 7 &&
  (s[0] == 's' || s[0] == 'S') &&
  (s[1] == 'h' || s[1] == 'H') &&
  (s[2] == 'a' || s[2] == 'A') &&
  s[3] == '2' && s[4] == '5' && s[5] == '6' && s[6] == ':'
}

predicate isHashShaped(s: seq<char>)
{
  (shaPrefix(s) && |s| - 7 >= 16 && allHex(s[7..])) ||
  (!shaPrefix(s) && |s| >= 16 && allHex(s))
}

function wf(o: OptStr): bool
{
  match o
  case NoStr => false
  case Str(s) => isHashShaped(s)
}

predicate isKnownType(s: seq<char>)
{
  s == "injection_detected" || s == "liveness_failed" || s == "document_mismatch" ||
  s == "device_anomaly" || s == "other"
}

predicate isKnownSeverity(s: seq<char>)
{
  s == "affirming" || s == "warning" || s == "contraindicated"
}

predicate isKnownStatus(s: seq<char>)
{
  s == "open" || s == "in_progress" || s == "resolved"
}

function knownType(o: OptStr): bool
{
  match o
  case NoStr => false
  case Str(s) => isKnownType(s)
}

function knownSeverity(o: OptStr): bool
{
  match o
  case NoStr => false
  case Str(s) => isKnownSeverity(s)
}

function knownStatus(o: OptStr): bool
{
  match o
  case NoStr => false
  case Str(s) => isKnownStatus(s)
}

function resolvedType(o: OptStr): seq<char>
{
  match o
  case NoStr => "other"
  case Str(s) => if isKnownType(s) then s else "other"
}

function resolvedSeverity(o: OptStr): seq<char>
{
  match o
  case NoStr => "warning"
  case Str(s) => if isKnownSeverity(s) then s else "warning"
}

function resolvedStatus(o: OptStr): seq<char>
{
  match o
  case NoStr => "open"
  case Str(s) => if isKnownStatus(s) then s else "open"
}

predicate validEvidence(t: seq<char>, digestPresent: bool)
{
  digestPresent && (t == "otel_span" || t == "in_toto_link")
}

function countValid(ts: seq<seq<char>>, dp: seq<bool>): int
  requires |ts| == |dp|
  decreases |ts|
{
  if |ts| == 0 then 0
  else (if validEvidence(ts[0], dp[0]) then 1 else 0) + countValid(ts[1..], dp[1..])
}

function countInvalid(ts: seq<seq<char>>, dp: seq<bool>): int
  requires |ts| == |dp|
  decreases |ts|
{
  if |ts| == 0 then 0
  else (if validEvidence(ts[0], dp[0]) then 0 else 1) + countInvalid(ts[1..], dp[1..])
}

function claimStrength(missing: bool, evCount: int): seq<char>
{
  if missing then "insufficient"
  else (if evCount == 0 then "declared-only" else "evidence-backed")
}

lemma CountBounds(ts: seq<seq<char>>, dp: seq<bool>)
  requires |ts| == |dp|
  ensures countValid(ts, dp) + countInvalid(ts, dp) == |ts|
  decreases |ts|
{
  if |ts| > 0 {
    CountBounds(ts[1..], dp[1..]);
  }
}

lemma HashShortNotShaped(s: seq<char>)
  requires |s| < 16
  ensures !isHashShaped(s)
{
}

datatype Out = Out(
  receipt_missing: bool,
  receipt_wf: bool,
  failure_type: seq<char>,
  failure_coerced: bool,
  severity: seq<char>,
  severity_coerced: bool,
  evidence_count: int,
  invalid_count: int,
  status: seq<char>,
  status_coerced: bool,
  esc_wf: bool,
  fail_wf: bool,
  cross_linked: bool,
  cross_malformed: bool,
  claim: seq<char>
)

method TwinCompute(
  sessionId: OptStr, verifierId: OptStr, receiptHash: OptStr,
  declType: OptStr, declSeverity: OptStr,
  evTypes: seq<seq<char>>, evDigest: seq<bool>,
  declStatus: OptStr, escHash: OptStr, failHash: OptStr
) returns (o: Out)
  requires |evTypes| == |evDigest|
  // SPEC S1
  ensures o.receipt_missing == (sessionId == NoStr || receiptHash == NoStr)
  // SPEC S2
  ensures o.receipt_wf == wf(receiptHash)
  // SPEC S3
  ensures o.failure_coerced == !knownType(declType)
  // SPEC S4
  ensures o.failure_type == resolvedType(declType)
  // SPEC S5
  ensures o.severity_coerced == !knownSeverity(declSeverity)
  // SPEC S6
  ensures o.severity == resolvedSeverity(declSeverity)
  // SPEC S7
  ensures o.evidence_count == countValid(evTypes, evDigest)
  // SPEC S8
  ensures o.invalid_count == countInvalid(evTypes, evDigest)
  // SPEC S9
  ensures o.status_coerced == !knownStatus(declStatus)
  // SPEC S10
  ensures o.status == resolvedStatus(declStatus)
  // SPEC S11
  ensures o.esc_wf == wf(escHash)
  // SPEC S12
  ensures o.fail_wf == wf(failHash)
  // SPEC S13
  ensures o.cross_linked == (escHash != NoStr || failHash != NoStr)
  // SPEC S14
  ensures o.cross_malformed == ((escHash != NoStr && !o.esc_wf) || (failHash != NoStr && !o.fail_wf))
  // SPEC S15
  ensures o.claim == claimStrength(o.receipt_missing, o.evidence_count)
  // CANDIDATE S16
  ensures o.evidence_count + o.invalid_count == |evTypes|
{
  var missing := sessionId == NoStr || receiptHash == NoStr;
  var ec := countValid(evTypes, evDigest);
  var ew := wf(escHash);
  var fw := wf(failHash);
  o := Out(missing, wf(receiptHash), resolvedType(declType), !knownType(declType),
           resolvedSeverity(declSeverity), !knownSeverity(declSeverity),
           ec, countInvalid(evTypes, evDigest), resolvedStatus(declStatus), !knownStatus(declStatus),
           ew, fw, escHash != NoStr || failHash != NoStr,
           (escHash != NoStr && !ew) || (failHash != NoStr && !fw),
           claimStrength(missing, ec));
  CountBounds(evTypes, evDigest);
}

method AssertSpec(
  sessionId: OptStr, verifierId: OptStr, receiptHash: OptStr,
  declType: OptStr, declSeverity: OptStr,
  evTypes: seq<seq<char>>, evDigest: seq<bool>,
  declStatus: OptStr, escHash: OptStr, failHash: OptStr
)
  requires |evTypes| == |evDigest|
{
  var o := TwinCompute(sessionId, verifierId, receiptHash, declType, declSeverity,
                       evTypes, evDigest, declStatus, escHash, failHash);
  assert o.receipt_missing == (sessionId == NoStr || receiptHash == NoStr);
  assert o.receipt_wf == wf(receiptHash);
  assert o.failure_coerced == !knownType(declType);
  assert o.failure_type == resolvedType(declType);
  assert o.severity_coerced == !knownSeverity(declSeverity);
  assert o.severity == resolvedSeverity(declSeverity);
  assert o.evidence_count == countValid(evTypes, evDigest);
  assert o.invalid_count == countInvalid(evTypes, evDigest);
  assert o.status_coerced == !knownStatus(declStatus);
  assert o.status == resolvedStatus(declStatus);
  assert o.esc_wf == wf(escHash);
  assert o.fail_wf == wf(failHash);
  assert o.cross_linked == (escHash != NoStr || failHash != NoStr);
  assert o.cross_malformed == ((escHash != NoStr && !o.esc_wf) || (failHash != NoStr && !o.fail_wf));
  assert o.claim == claimStrength(o.receipt_missing, o.evidence_count);
  assert o.evidence_count + o.invalid_count == |evTypes|;
  CountBounds(evTypes, evDigest);
  HashShortNotShaped("abc");
  var noReceipt := TwinCompute(NoStr, verifierId, NoStr, declType, declSeverity,
                               evTypes, evDigest, declStatus, escHash, failHash);
  assert noReceipt.receipt_missing == true;
  assert noReceipt.claim == "insufficient";
}
