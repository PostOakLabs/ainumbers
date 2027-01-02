// Model of the sanctions screening evidence pack: the dataset reference is checked
// for completeness and digest form, and the caller's computed digest is compared
// with the published one, giving BOUND, UNBOUND or INDETERMINATE with a reason.
//
// Raw fields arrive as tagged values. Text conversion, trimming and lower-casing
// are modelled for ASCII; non-ASCII digest text or algorithm names, algorithm
// names that are inherited members of the length table, and objects carrying their
// own conversion members are outside the modelled domain. The match count is the
// text form of its numeric conversion, present only when finite.

datatype J = JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(ownConversion: bool)

function Elem(v: J): seq<char>
  decreases v
{
  match v
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => t
  case JStr(s) => s
  case JArr(xs) => Join(xs)
  case JObj(_) => "[object Object]"
}

function Join(xs: seq<J>): seq<char>
  decreases xs
{
  if |xs| == 0 then ""
  else if |xs| == 1 then Elem(xs[0])
  else Elem(xs[0]) + "," + Join(xs[1..])
}

predicate Converts(v: J)
  decreases v
{
  match v
  case JArr(xs) => forall i :: 0 <= i < |xs| ==> Converts(xs[i])
  case JObj(own) => !own
  case _ => true
}

predicate IsSpace(c: char)
{
  c == '\t' || c == '\n' || c == '\U{B}' || c == '\U{C}' || c == '\r' || c == ' ' || c == '\U{A0}' || c == '\U{1680}' ||
  '\U{2000}' <= c <= '\U{200A}' || c == '\U{2028}' || c == '\U{2029}' || c == '\U{202F}' || c == '\U{205F}' || c == '\U{3000}' || c == '\U{FEFF}'
}

function TrimStart(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[0]) then TrimStart(s[1..]) else s
}

function TrimEnd(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
}

function Trim(s: seq<char>): seq<char>
{
  TrimEnd(TrimStart(s))
}

function Lower(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => if 'A' <= s[i] <= 'Z' then (s[i] as int + 32) as char else s[i])
}

predicate Ascii(s: seq<char>)
{
  forall i :: 0 <= i < |s| ==> s[i] < '\U{80}'
}

function Text(v: J): seq<char>
{
  Trim(Elem(v))
}

function CallerDigest(v: J): OptSeq
{
  if v.JStr? && Trim(v.s) != "" then SomeSeq(Trim(v.s)) else NoneSeq
}

predicate InDomain(query: J, decision: J, count: J, datasetId: J, version: J, algo: J, published: J, caller: J)
{
  Converts(query) && Converts(decision) && Converts(count) && Converts(datasetId) && Converts(version) && Converts(algo) && Converts(published) &&
  Ascii(Text(algo)) && Lower(Text(algo)) != "constructor" && Lower(Text(algo)) != "__proto__" && Ascii(Text(published)) &&
  (caller.JStr? ==> Ascii(Trim(caller.s)))
}

datatype OptSeq = NoneSeq | SomeSeq(v: seq<char>)
datatype OptBool = NoneBool | SomeBool(v: bool)
datatype OptNum = NoneNum | SomeNum(text: seq<char>)

datatype Pack = Pack(
  datasetId: OptSeq,
  datasetVersion: OptSeq,
  digestAlgo: OptSeq,
  publishedDigest: OptSeq,
  callerComputedDigest: OptSeq,
  digestMatch: OptBool,
  screeningQuery: OptSeq,
  screeningDecision: OptSeq,
  screeningMatchCount: OptNum,
  verdict: seq<char>,
  reason: OptSeq
)

datatype Out = Out(
  verdict: seq<char>,
  reason: OptSeq,
  evidencePack: Pack,
  flags: seq<seq<char>>
)

function verdictEq(a: seq<char>, b: seq<char>): bool { a == b }
function reasonEq(a: OptSeq, b: OptSeq): bool { a == b }
function digestEq(a: seq<char>, b: seq<char>): bool { a == b }

function someValue(x: OptSeq): seq<char>
{
  match x
  case NoneSeq => ""
  case SomeSeq(v) => v
}

predicate isLowerAlnum(c: char)
{
  ('a' <= c <= 'z') || ('0' <= c <= '9')
}

predicate isHexChar(c: char)
{
  ('0' <= c <= '9') || ('a' <= c <= 'f')
}

predicate allHex(s: seq<char>)
{
  forall k: int :: 0 <= k < |s| ==> isHexChar(s[k])
}

function stripPrefix(s: seq<char>, seen: bool, original: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then original
  else if s[0] == ':' then (if seen then s[1..] else original)
  else if isLowerAlnum(s[0]) then stripPrefix(s[1..], true, original)
  else original
}

function normDigest(d: seq<char>): seq<char>
{
  stripPrefix(d, false, d)
}

function expectedLen(algo: seq<char>): int
{
  if algo == "sha1" then 40
  else if algo == "sha256" then 64
  else if algo == "sha512" then 128
  else if algo == "md5" then 32
  else 0
}

predicate refComplete(datasetId: seq<char>, datasetVersion: seq<char>, digestAlgo: seq<char>, publishedDigest: seq<char>)
{
  datasetId != "" && datasetVersion != "" && digestAlgo != "" && publishedDigest != ""
}

predicate digestWellFormed(algo: seq<char>, digest: seq<char>)
{
  |normDigest(digest)| >= 1 &&
  allHex(normDigest(digest)) &&
  (expectedLen(algo) == 0 ==> |normDigest(digest)| >= 8) &&
  (expectedLen(algo) > 0 ==> |normDigest(digest)| == expectedLen(algo))
}

lemma LowerAlnumOfHex(c: char)
  requires isHexChar(c)
  ensures isLowerAlnum(c)
{
}

lemma StripPrefixOfAllHex(s: seq<char>, seen: bool, original: seq<char>)
  requires allHex(s)
  ensures stripPrefix(s, seen, original) == original
  decreases |s|
{
  if |s| > 0 {
    LowerAlnumOfHex(s[0]);
    assert s[0] != ':';
    assert allHex(s[1..]);
    StripPrefixOfAllHex(s[1..], true, original);
  }
}

lemma NormDigestOfAllHex(d: seq<char>)
  requires allHex(d)
  ensures normDigest(d) == d
{
  StripPrefixOfAllHex(d, false, d);
}

lemma ExpectedLens()
  ensures expectedLen("sha1") == 40
  ensures expectedLen("sha256") == 64
  ensures expectedLen("sha512") == 128
  ensures expectedLen("md5") == 32
  ensures expectedLen("unknown") == 0
{
}

method TwinCompute(
  query: seq<char>,
  decision: seq<char>,
  matchCount: OptNum,
  datasetId: seq<char>,
  datasetVersion: seq<char>,
  digestAlgo: seq<char>,
  publishedDigest: seq<char>,
  callerDigest: OptSeq
) returns (o: Out)
  ensures verdictEq(o.verdict, "BOUND") <==> (refComplete(datasetId, datasetVersion, digestAlgo, publishedDigest) && digestWellFormed(digestAlgo, Lower(publishedDigest)) && callerDigest != NoneSeq && digestEq(normDigest(Lower(publishedDigest)), normDigest(Lower(someValue(callerDigest)))))
  ensures verdictEq(o.verdict, "UNBOUND") <==> (refComplete(datasetId, datasetVersion, digestAlgo, publishedDigest) && digestWellFormed(digestAlgo, Lower(publishedDigest)) && callerDigest != NoneSeq && !digestEq(normDigest(Lower(publishedDigest)), normDigest(Lower(someValue(callerDigest)))))
  ensures verdictEq(o.verdict, "INDETERMINATE") <==> (!refComplete(datasetId, datasetVersion, digestAlgo, publishedDigest) || !digestWellFormed(digestAlgo, Lower(publishedDigest)) || callerDigest == NoneSeq)
  ensures (o.reason == NoneSeq) <==> verdictEq(o.verdict, "BOUND")
  ensures (o.reason == SomeSeq("digest_mismatch")) <==> verdictEq(o.verdict, "UNBOUND")
  ensures (o.reason == SomeSeq("dataset_ref_incomplete")) <==> !refComplete(datasetId, datasetVersion, digestAlgo, publishedDigest)
  ensures (o.reason == SomeSeq("published_digest_malformed")) <==> (refComplete(datasetId, datasetVersion, digestAlgo, publishedDigest) && !digestWellFormed(digestAlgo, Lower(publishedDigest)))
  ensures (o.reason == SomeSeq("no_caller_computed_digest_declared")) <==> (refComplete(datasetId, datasetVersion, digestAlgo, publishedDigest) && digestWellFormed(digestAlgo, Lower(publishedDigest)) && callerDigest == NoneSeq)
  ensures (o.evidencePack.digestMatch == NoneBool) <==> verdictEq(o.verdict, "INDETERMINATE")
  ensures (o.evidencePack.digestMatch == SomeBool(true)) <==> verdictEq(o.verdict, "BOUND")
  ensures (o.evidencePack.digestMatch == SomeBool(false)) <==> verdictEq(o.verdict, "UNBOUND")
  ensures o.evidencePack.datasetId == (if datasetId == "" then NoneSeq else SomeSeq(datasetId))
  ensures o.evidencePack.datasetVersion == (if datasetVersion == "" then NoneSeq else SomeSeq(datasetVersion))
  ensures o.evidencePack.digestAlgo == (if digestAlgo == "" then NoneSeq else SomeSeq(digestAlgo))
  ensures o.evidencePack.publishedDigest == (if publishedDigest == "" then NoneSeq else SomeSeq(publishedDigest))
  ensures o.evidencePack.callerComputedDigest == callerDigest
  ensures o.evidencePack.screeningMatchCount == matchCount
  ensures o.evidencePack.screeningQuery == (if query == "" then NoneSeq else SomeSeq(query))
  ensures o.evidencePack.screeningDecision == (if decision == "" then NoneSeq else SomeSeq(decision))
  ensures reasonEq(o.evidencePack.reason, o.reason) && verdictEq(o.evidencePack.verdict, o.verdict)
  ensures |o.flags| >= 2 && verdictEq(o.flags[0], "SANCTIONS_SCREENING_EVIDENCE_PACK_EVALUATED")
{
  var complete := datasetId != "" && datasetVersion != "" && digestAlgo != "" && publishedDigest != "";
  var d := normDigest(Lower(publishedDigest));
  var need := expectedLen(digestAlgo);
  var wf := |d| >= 1 && allHex(d) && (need == 0 ==> |d| >= 8) && (need > 0 ==> |d| == need);
  var verdict: seq<char>;
  var reason: OptSeq;
  var dm: OptBool := NoneBool;
  var flag: seq<char>;
  if (complete && wf && callerDigest != NoneSeq) {
    var eq := digestEq(normDigest(Lower(publishedDigest)), normDigest(Lower(someValue(callerDigest))));
    dm := SomeBool(eq);
    verdict := if eq then "BOUND" else "UNBOUND";
    reason := if eq then NoneSeq else SomeSeq("digest_mismatch");
    flag := if eq then "DATASET_DIGEST_BOUND" else "DATASET_DIGEST_MISMATCH";
  } else if (!complete || !wf) {
    verdict := "INDETERMINATE";
    reason := if complete then SomeSeq("published_digest_malformed") else SomeSeq("dataset_ref_incomplete");
    flag := "DATASET_REF_INCOMPLETE_OR_MALFORMED";
  } else {
    verdict := "INDETERMINATE";
    reason := SomeSeq("no_caller_computed_digest_declared");
    flag := "NO_CALLER_COMPUTED_DIGEST";
  }
  var ep := Pack(
    if datasetId == "" then NoneSeq else SomeSeq(datasetId),
    if datasetVersion == "" then NoneSeq else SomeSeq(datasetVersion),
    if digestAlgo == "" then NoneSeq else SomeSeq(digestAlgo),
    if publishedDigest == "" then NoneSeq else SomeSeq(publishedDigest),
    callerDigest,
    dm,
    if query == "" then NoneSeq else SomeSeq(query),
    if decision == "" then NoneSeq else SomeSeq(decision),
    matchCount,
    verdict,
    reason
  );
  var flags := ["SANCTIONS_SCREENING_EVIDENCE_PACK_EVALUATED", flag];
  o := Out(verdict, reason, ep, flags);
}

method TwinComputeFull(query: J, decision: J, matchCount: OptNum, datasetId: J, version: J, algo: J, published: J, caller: J) returns (o: Out)
{
  o := TwinCompute(Text(query), Text(decision), matchCount, Text(datasetId), Text(version), Lower(Text(algo)), Text(published), CallerDigest(caller));
}

method AssertSpec(query: seq<char>, decision: seq<char>, matchCount: OptNum, datasetId: seq<char>, datasetVersion: seq<char>, digestAlgo: seq<char>, publishedDigest: seq<char>, callerDigest: OptSeq)
{
  var o := TwinCompute(query, decision, matchCount, datasetId, datasetVersion, digestAlgo, publishedDigest, callerDigest);
  assert verdictEq(o.verdict, "BOUND") <==> (refComplete(datasetId, datasetVersion, digestAlgo, publishedDigest) && digestWellFormed(digestAlgo, Lower(publishedDigest)) && callerDigest != NoneSeq && digestEq(normDigest(Lower(publishedDigest)), normDigest(Lower(someValue(callerDigest)))));
  assert verdictEq(o.verdict, "UNBOUND") <==> (refComplete(datasetId, datasetVersion, digestAlgo, publishedDigest) && digestWellFormed(digestAlgo, Lower(publishedDigest)) && callerDigest != NoneSeq && !digestEq(normDigest(Lower(publishedDigest)), normDigest(Lower(someValue(callerDigest)))));
  assert verdictEq(o.verdict, "INDETERMINATE") <==> (!refComplete(datasetId, datasetVersion, digestAlgo, publishedDigest) || !digestWellFormed(digestAlgo, Lower(publishedDigest)) || callerDigest == NoneSeq);
  assert (o.reason == NoneSeq) <==> verdictEq(o.verdict, "BOUND");
  assert (o.reason == SomeSeq("digest_mismatch")) <==> verdictEq(o.verdict, "UNBOUND");
  assert (o.reason == SomeSeq("dataset_ref_incomplete")) <==> !refComplete(datasetId, datasetVersion, digestAlgo, publishedDigest);
  assert (o.reason == SomeSeq("published_digest_malformed")) <==> (refComplete(datasetId, datasetVersion, digestAlgo, publishedDigest) && !digestWellFormed(digestAlgo, Lower(publishedDigest)));
  assert (o.reason == SomeSeq("no_caller_computed_digest_declared")) <==> (refComplete(datasetId, datasetVersion, digestAlgo, publishedDigest) && digestWellFormed(digestAlgo, Lower(publishedDigest)) && callerDigest == NoneSeq);
  assert (o.evidencePack.digestMatch == NoneBool) <==> verdictEq(o.verdict, "INDETERMINATE");
  assert (o.evidencePack.digestMatch == SomeBool(true)) <==> verdictEq(o.verdict, "BOUND");
  assert (o.evidencePack.digestMatch == SomeBool(false)) <==> verdictEq(o.verdict, "UNBOUND");
  assert o.evidencePack.datasetId == (if datasetId == "" then NoneSeq else SomeSeq(datasetId));
  assert o.evidencePack.datasetVersion == (if datasetVersion == "" then NoneSeq else SomeSeq(datasetVersion));
  assert o.evidencePack.digestAlgo == (if digestAlgo == "" then NoneSeq else SomeSeq(digestAlgo));
  assert o.evidencePack.publishedDigest == (if publishedDigest == "" then NoneSeq else SomeSeq(publishedDigest));
  assert o.evidencePack.callerComputedDigest == callerDigest;
  assert o.evidencePack.screeningMatchCount == matchCount;
  assert o.evidencePack.screeningQuery == (if query == "" then NoneSeq else SomeSeq(query));
  assert o.evidencePack.screeningDecision == (if decision == "" then NoneSeq else SomeSeq(decision));
  assert reasonEq(o.evidencePack.reason, o.reason) && verdictEq(o.evidencePack.verdict, o.verdict);
  assert |o.flags| >= 2 && verdictEq(o.flags[0], "SANCTIONS_SCREENING_EVIDENCE_PACK_EVALUATED");
}
