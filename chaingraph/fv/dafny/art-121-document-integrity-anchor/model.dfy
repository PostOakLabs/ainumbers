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

// Document integrity anchor: hash form, timestamp presence and the echoed
// timestamp claim.
datatype TimestampClaim = TimestampClaim(
  standard: seq<char>,
  timestamp: J,
  algorithm: J
)

datatype Out = Out(
  anchored: bool,
  document_hash: J,
  document_type: J,
  timestamp_claim: TimestampClaim
)

const EidasStandard: seq<char> := "eIDAS Art.41 / RFC 3161-aligned"
const Sha256AlgoDefault: string := "sha256"
const Sha256Prefix: string := "sha256:"

predicate IsLowerHex(c: int)
{
  (48 <= c <= 57) || (97 <= c <= 102)
}

predicate WellFormedHashString(h: seq<int>)
{
  |h| == 71 && h[0..7] == U(Sha256Prefix) && (forall i | 7 <= i < 71 :: IsLowerHex(h[i]))
}

predicate WellFormedHash(v: J)
{
  v.JStr? && WellFormedHashString(v.s)
}

predicate TimestampPresent(v: J)
{
  v.JStr? && |v.s| > 0
}

predicate AnchoredFor(document_hash: J, claimed_timestamp: J)
{
  WellFormedHash(document_hash) && TimestampPresent(claimed_timestamp)
}

function Echo(v: J): J
{
  if v.JUndef? then JNull else v
}

function AlgorithmFor(v: J): J
{
  if v.JUndef? then JStr(U(Sha256AlgoDefault)) else v
}

lemma WellFormedTailLength(h: seq<int>)
  requires WellFormedHashString(h)
  ensures |h[7..]| == 64
{
}

lemma ShortNotWellFormed(h: seq<int>)
  requires |h| < 8
  ensures !WellFormedHashString(h)
{
}

lemma WellFormedTailHex(h: seq<int>, i: int)
  requires WellFormedHashString(h) && 7 <= i < 71
  ensures IsLowerHex(h[i])
{
}

lemma EmptyStringNotPresent(s: seq<int>)
  requires |s| == 0
  ensures !TimestampPresent(JStr(s))
{
}

lemma AnchoredNeedsHash(document_hash: J, claimed_timestamp: J)
  requires AnchoredFor(document_hash, claimed_timestamp)
  ensures WellFormedHash(document_hash)
{
}

lemma AnchoredNeedsTimestamp(document_hash: J, claimed_timestamp: J)
  requires AnchoredFor(document_hash, claimed_timestamp)
  ensures TimestampPresent(claimed_timestamp)
{
}

method TwinCompute(
  document_hash: J,
  claimed_timestamp: J,
  document_type: J,
  hash_algorithm: J
) returns (o: Out)
  ensures o.anchored == AnchoredFor(document_hash, claimed_timestamp)
  ensures o.document_hash == Echo(document_hash)
  ensures o.document_type == Echo(document_type)
  ensures o.timestamp_claim.standard == EidasStandard
  ensures o.timestamp_claim.timestamp == Echo(claimed_timestamp)
  ensures o.timestamp_claim.algorithm == AlgorithmFor(hash_algorithm)
{
  var wf := WellFormedHash(document_hash);
  var ts_present := TimestampPresent(claimed_timestamp);
  o := Out(
    wf && ts_present,
    Echo(document_hash),
    Echo(document_type),
    TimestampClaim(
      EidasStandard,
      Echo(claimed_timestamp),
      AlgorithmFor(hash_algorithm)
    )
  );
}

method TwinComputeFull(document_hash: J, claimed_timestamp: J, document_type: J, hash_algorithm: J) returns (o: Out)
{
  o := TwinCompute(document_hash, claimed_timestamp, document_type, hash_algorithm);
}

method AssertSpec(document_hash: J, claimed_timestamp: J, document_type: J, hash_algorithm: J)
{
  var o := TwinCompute(document_hash, claimed_timestamp, document_type, hash_algorithm);
  assert o.anchored == AnchoredFor(document_hash, claimed_timestamp);
  assert o.document_hash == Echo(document_hash);
  assert o.document_type == Echo(document_type);
  assert o.timestamp_claim.standard == EidasStandard;
  assert o.timestamp_claim.timestamp == Echo(claimed_timestamp);
  assert o.timestamp_claim.algorithm == AlgorithmFor(hash_algorithm);
}
