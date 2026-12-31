// Input values arrive tagged by JavaScript type; strings are UTF-16 code units.
datatype J = JUndef | JNull | JBool(b: bool) | JNum(txt: seq<int>, h: int) | JStr(s: seq<int>) | JArr(h: int) | JObj(h: int)

function U(t: string): seq<int>
{
  seq(|t|, i requires 0 <= i < |t| => t[i] as int)
}

predicate Truthy(v: J)
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(t, _) => t != U("0") && t != U("NaN")
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

// The === operator: values by content, objects by reference, NaN never equal.
predicate StrictEq(a: J, b: J)
{
  match a
  case JNum(t, _) => b.JNum? && b.txt == t && t != U("NaN")
  case JArr(h) => b.JArr? && b.h == h
  case JObj(h) => b.JObj? && b.h == h
  case _ => a == b
}


// Identity verification session receipt record: digest shape checks and field completeness.

predicate IsWs(c: int)
{
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}

function TrimLeft(s: seq<int>): seq<int>
  decreases |s|
{
  if |s| == 0 || !IsWs(s[0]) then s else TrimLeft(s[1..])
}

function TrimRight(s: seq<int>): seq<int>
  decreases |s|
{
  if |s| == 0 || !IsWs(s[|s| - 1]) then s else TrimRight(s[..|s| - 1])
}

function SafeStr(v: J): seq<int>
{
  if v.JStr? then TrimRight(TrimLeft(v.s)) else []
}

function SafeBool(v: J): J
{
  if v.JBool? then v else JNull
}

function SafeNum(v: J): J
{
  if v.JNum? && v.txt != U("NaN") && v.txt != U("Infinity") && v.txt != U("-Infinity") then v else JNull
}

predicate IsHex(c: int) { 48 <= c <= 57 || 97 <= c <= 102 || 65 <= c <= 70 }

predicate IsLowerHex(c: int) { 48 <= c <= 57 || 97 <= c <= 102 }

predicate IsUrlSafe(c: int) { 48 <= c <= 57 || 65 <= c <= 90 || 97 <= c <= 122 || c == 95 || c == 45 }

predicate HexRun(s: seq<int>)
{
  16 <= |s| <= 128 && forall i :: 0 <= i < |s| ==> IsHex(s[i])
}

predicate LooksLikeDigest(v: J)
{
  v.JStr? &&
  var s := SafeStr(v);
  0 < |s| <= 128 &&
  (HexRun(s) || (|s| >= 7 && s[..7] == U("sha256:") && HexRun(s[7..])) || (|s| >= 16 && forall i :: 0 <= i < |s| ==> IsUrlSafe(s[i])))
}

predicate IsCommitment(s: seq<int>)
{
  |s| == 71 && s[..7] == U("sha256:") && forall i :: 7 <= i < |s| ==> IsLowerHex(s[i])
}

predicate Present(v: J) { !v.JUndef? && !v.JNull? }

predicate BadDigest(v: J) { Present(v) && !LooksLikeDigest(v) }

datatype In = In(
  documentImage: J, faceImage: J, selfie: J, biometricTemplate: J, rawCapture: J,
  sessionId: J, verifierId: J, verifierVersion: J, timestamp: J,
  manifestDigest: J,
  injVendor: J, injVersion: J, injVerdict: J, injConfidence: J,
  liveMethod: J, liveVerdict: J, liveScore: J,
  digest: J, docVerdict: J, scheme: J,
  devSummary: J, devRisk: J
)

function Flag(bad: bool, name: string): seq<seq<int>>
{
  if bad then [U(name)] else []
}

function Violations(i: In): seq<seq<int>>
{
  Flag(Present(i.documentImage), "document_image") + Flag(Present(i.faceImage), "face_image") + Flag(Present(i.selfie), "selfie")
  + Flag(Present(i.biometricTemplate), "biometric_template") + Flag(Present(i.rawCapture), "raw_capture")
  + Flag(BadDigest(i.manifestDigest), "capture_chain.manifest_digest") + Flag(BadDigest(i.digest), "document_check.digest")
}

function MissingFields(i: In): seq<seq<int>>
{
  Flag(|SafeStr(i.sessionId)| == 0, "session_id") + Flag(|SafeStr(i.verifierId)| == 0, "verifier_id") + Flag(|SafeStr(i.timestamp)| == 0, "timestamp")
}

datatype Rejection = Rejection(where_: seq<int>, reason: seq<int>, supplied: seq<int>)

function Rejections(i: In): seq<Rejection>
{
  var scheme := SafeStr(i.scheme);
  var digest := SafeStr(i.digest);
  if |scheme| == 0 then []
  else if scheme != U("sha256-salted@1") then
    [Rejection(U("document_check.digest_commitment_scheme"), U("unknown commitment scheme -- \"sha256-salted@1\" is the sole scheme accepted (SPEC.md §25.1); the declared document_check.digest is excluded rather than trusted as opaque"), scheme)]
  else if Truthy(i.digest) && !IsCommitment(digest) then
    [Rejection(U("document_check.digest"), U("declared commitment_scheme \"sha256-salted@1\" but the value is not a well-formed sha256: commitment (^sha256:[0-9a-f]{64}$)"), digest)]
  else []
}

datatype Text = NoText | Some(s: seq<int>)

function Digest(i: In): Text
{
  if !Truthy(i.digest) || |Rejections(i)| > 0 then NoText else Some(SafeStr(i.digest))
}

predicate IsCommitted(i: In)
{
  |SafeStr(i.scheme)| > 0 && Digest(i).Some?
}

datatype Out = Out(
  rejected: bool,
  violations: seq<seq<int>>,
  sessionId: seq<int>,
  verifierId: seq<int>,
  verifierVersion: seq<int>,
  timestamp: seq<int>,
  manifestPresent: bool,
  manifest: Text,
  injVendor: seq<int>,
  injVersion: seq<int>,
  injVerdict: J,
  injConfidence: J,
  liveMethod: seq<int>,
  liveVerdict: J,
  liveScore: J,
  digest: Text,
  docVerdict: J,
  scheme: seq<int>,
  rejections: seq<Rejection>,
  committed: bool,
  devSummary: seq<int>,
  devRisk: J,
  complete: bool,
  missing: seq<seq<int>>
)

lemma TextSeparates(s: seq<int>)
  ensures Some(s) != NoText
{
}

lemma DigestNullOnRejection(i: In)
  ensures |Rejections(i)| > 0 ==> Digest(i) == NoText
{
}

method TwinCompute(i: In) returns (o: Out)
  ensures o.violations == Flag(Present(i.documentImage), "document_image") + Flag(Present(i.faceImage), "face_image") + Flag(Present(i.selfie), "selfie") + Flag(Present(i.biometricTemplate), "biometric_template") + Flag(Present(i.rawCapture), "raw_capture") + Flag(Present(i.manifestDigest) && !LooksLikeDigest(i.manifestDigest), "capture_chain.manifest_digest") + Flag(Present(i.digest) && !LooksLikeDigest(i.digest), "document_check.digest")
  ensures o.rejected == (o.violations != [])
  ensures o.sessionId == SafeStr(i.sessionId)
  ensures o.verifierId == SafeStr(i.verifierId)
  ensures o.verifierVersion == SafeStr(i.verifierVersion)
  ensures o.timestamp == SafeStr(i.timestamp)
  ensures o.manifestPresent == Truthy(i.manifestDigest)
  ensures o.manifest == (if Truthy(i.manifestDigest) then Some(SafeStr(i.manifestDigest)) else NoText)
  ensures o.injVendor == SafeStr(i.injVendor)
  ensures o.injVersion == SafeStr(i.injVersion)
  ensures o.injVerdict == SafeBool(i.injVerdict)
  ensures o.injConfidence == SafeNum(i.injConfidence)
  ensures o.liveMethod == SafeStr(i.liveMethod)
  ensures o.liveVerdict == SafeBool(i.liveVerdict)
  ensures o.liveScore == SafeNum(i.liveScore)
  ensures o.digest == (if !Truthy(i.digest) || (|SafeStr(i.scheme)| > 0 && (SafeStr(i.scheme) != U("sha256-salted@1") || !IsCommitment(SafeStr(i.digest)))) then NoText else Some(SafeStr(i.digest)))
  ensures o.docVerdict == SafeBool(i.docVerdict)
  ensures o.scheme == SafeStr(i.scheme)
  ensures o.rejections == Rejections(i)
  ensures o.committed == (|SafeStr(i.scheme)| > 0 && o.digest.Some?)
  ensures o.devSummary == SafeStr(i.devSummary)
  ensures o.devRisk == SafeNum(i.devRisk)
  ensures o.missing == Flag(|SafeStr(i.sessionId)| == 0, "session_id") + Flag(|SafeStr(i.verifierId)| == 0, "verifier_id") + Flag(|SafeStr(i.timestamp)| == 0, "timestamp")
  ensures o.complete == (o.missing == [])
{
  var v := Violations(i);
  var m := MissingFields(i);
  o := Out(v != [], v, SafeStr(i.sessionId), SafeStr(i.verifierId), SafeStr(i.verifierVersion), SafeStr(i.timestamp),
    Truthy(i.manifestDigest), if Truthy(i.manifestDigest) then Some(SafeStr(i.manifestDigest)) else NoText,
    SafeStr(i.injVendor), SafeStr(i.injVersion), SafeBool(i.injVerdict), SafeNum(i.injConfidence),
    SafeStr(i.liveMethod), SafeBool(i.liveVerdict), SafeNum(i.liveScore),
    Digest(i), SafeBool(i.docVerdict), SafeStr(i.scheme), Rejections(i), IsCommitted(i),
    SafeStr(i.devSummary), SafeNum(i.devRisk), m == [], m);
}

method TwinComputeFull(i: In) returns (o: Out)
{
  o := TwinCompute(i);
}

method AssertSpec(i: In)
{
  var o := TwinCompute(i);
  assert o.violations == Flag(Present(i.documentImage), "document_image") + Flag(Present(i.faceImage), "face_image") + Flag(Present(i.selfie), "selfie") + Flag(Present(i.biometricTemplate), "biometric_template") + Flag(Present(i.rawCapture), "raw_capture") + Flag(Present(i.manifestDigest) && !LooksLikeDigest(i.manifestDigest), "capture_chain.manifest_digest") + Flag(Present(i.digest) && !LooksLikeDigest(i.digest), "document_check.digest");
  assert o.rejected == (o.violations != []);
  assert o.sessionId == SafeStr(i.sessionId);
  assert o.verifierId == SafeStr(i.verifierId);
  assert o.verifierVersion == SafeStr(i.verifierVersion);
  assert o.timestamp == SafeStr(i.timestamp);
  assert o.manifestPresent == Truthy(i.manifestDigest);
  assert o.manifest == (if Truthy(i.manifestDigest) then Some(SafeStr(i.manifestDigest)) else NoText);
  assert o.injVendor == SafeStr(i.injVendor);
  assert o.injVersion == SafeStr(i.injVersion);
  assert o.injVerdict == SafeBool(i.injVerdict);
  assert o.injConfidence == SafeNum(i.injConfidence);
  assert o.liveMethod == SafeStr(i.liveMethod);
  assert o.liveVerdict == SafeBool(i.liveVerdict);
  assert o.liveScore == SafeNum(i.liveScore);
  assert o.digest == (if !Truthy(i.digest) || (|SafeStr(i.scheme)| > 0 && (SafeStr(i.scheme) != U("sha256-salted@1") || !IsCommitment(SafeStr(i.digest)))) then NoText else Some(SafeStr(i.digest)));
  assert o.docVerdict == SafeBool(i.docVerdict);
  assert o.scheme == SafeStr(i.scheme);
  assert o.rejections == Rejections(i);
  assert o.committed == (|SafeStr(i.scheme)| > 0 && o.digest.Some?);
  assert o.devSummary == SafeStr(i.devSummary);
  assert o.devRisk == SafeNum(i.devRisk);
  assert o.missing == Flag(|SafeStr(i.sessionId)| == 0, "session_id") + Flag(|SafeStr(i.verifierId)| == 0, "verifier_id") + Flag(|SafeStr(i.timestamp)| == 0, "timestamp");
  assert o.complete == (o.missing == []);
}
