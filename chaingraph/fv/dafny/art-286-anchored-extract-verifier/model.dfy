// Dafny model of compute() for art-286-anchored-extract-verifier (output_payload and compliance_flags).
// Text is a sequence of UTF-16 code units. A JSON number carries the text JavaScript prints for it.
// sha is SHA-256 (hex of the tool's UTF-8 bytes) and is a parameter.

type str = seq<int>
datatype J = JNull | JBool(b: bool) | JNum(t: str) | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
datatype Item = Item(item: str, detail: str)
datatype Escalation = NoEscalation | Escalation(raised: bool, reason: str, severity: str)
datatype Out = Threw | Result(determination: str, anchored: bool, rootMatch: bool, sourceClass: J, computedRoot: J, claimedRoot: J,
  structuralError: J, anchorNote: str, escalation: Escalation, notProven: seq<Item>, framework: str, flags: seq<str>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
function Prop(v: Opt, k: str): Opt { if v.Some? && v.v.JObj? then Find(v.v.o, k) else None }
// x ?? fallback: undefined (None) and null fall through.
predicate Nullish(v: Opt) { v.None? || v.v.JNull? }
function Or(v: Opt, d: J): J { if Nullish(v) then d else v.v }
predicate Truthy(v: Opt) {
  v.Some? && match v.v {
    case JNull => false
    case JBool(b) => b
    case JNum(t) => t != U("0")
    case JStr(s) => |s| != 0
    case JArr(_) => true
    case JObj(_) => true
  }
}

// String(x) throws a TypeError for an object with its own "toString" member, also inside an array.
predicate Throws(v: J) {
  match v
  case JObj(o) => Find(o, U("toString")).Some?
  case JArr(a) => exists i | 0 <= i < |a| :: Throws(a[i])
  case _ => false
}
function Join(parts: seq<str>, sep: str): str {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + Join(parts[1..], sep)
}
function ToStr(v: J): str {
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(t) => t
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
function Nat(n: nat): str { if n < 10 then [48 + n] else Nat(n / 10) + [48 + n % 10] }

const MAX_DEPTH: int := 40

// ---- Merkle walk (RFC 6962 style, over hex text) ----

function LeafHash(content: J, sha: str -> str): str { sha(U("leaf:") + ToStr(content)) }
function Combine(l: str, r: str, sha: str -> str): str { sha(U("node:") + l + U(":") + r) }
// step.hash ?? ''
function Sibling(step: J): J { Or(Prop(Some(step), U("hash")), JStr([])) }
predicate OnLeft(step: J) { Prop(Some(step), U("position")) == Some(JStr(U("left"))) }
function Walk(current: str, path: seq<J>, sha: str -> str): str
  decreases |path|
{
  if |path| == 0 then current
  else
    var sib := ToStr(Sibling(path[0]));
    Walk(if OnLeft(path[0]) then Combine(sib, current, sha) else Combine(current, sib, sha), path[1..], sha)
}
// Reading .hash of null throws; so does String() of an object with its own "toString".
predicate StepThrows(step: J) { step.JNull? || Throws(Sibling(step)) }

// ---- Anchor classes ----

datatype Anchor = Anchor(anchored: bool, note: str, pending: bool, throws: bool)
const NO_ANCHOR: str := U("No external anchor of a recognized class was supplied; a self-produced root is not verifiable by this kernel.")

function Dispatch(source: J, evidence: J): Anchor {
  var ev := Some(evidence);
  if source == JStr(U("ocg_artifact")) then
    Anchor(true, U("Recognized as an OCG artifact/chain envelope (dogfood: our own receipt format), not an ad-hoc self-produced claim."), false, false)
  else if source == JStr(U("rfc3161")) then
    var r := Prop(ev, U("rfc3161"));
    if Truthy(r) && Truthy(Prop(r, U("tsa_message_imprint"))) then
      var time := Or(Prop(r, U("tsa_time")), JStr(U("unspecified")));
      Anchor(true, U("RFC 3161 timestamp token present (TSA time: ") + ToStr(time) + U(")."), false, Throws(time))
    else Anchor(false, U("source_class declared rfc3161 but no rfc3161 anchor_evidence (tsa_message_imprint) was supplied."), false, false)
  else if source == JStr(U("ots")) then
    var o := Prop(ev, U("ots"));
    var att := Prop(o, U("attestation"));
    if Truthy(o) && (att == Some(JStr(U("pending"))) || att == Some(JStr(U("bitcoin_confirmed")))) then
      Anchor(true, U("OpenTimestamps proof present (attestation: ") + att.v.s + U(")."), att == Some(JStr(U("pending"))), false)
    else Anchor(false, U("source_class declared ots but no valid ots anchor_evidence (attestation) was supplied."), false, false)
  else if source == JStr(U("sigstore")) then
    var g := Prop(ev, U("sigstore"));
    if Truthy(g) && !Nullish(Prop(g, U("rekor_uuid"))) && !Nullish(Prop(g, U("rekor_log_index"))) then
      var index := Prop(g, U("rekor_log_index")).v;
      Anchor(true, U("Sigstore Rekor transparency-log entry present (log index: ") + ToStr(index) + U(")."), false, Throws(index))
    else Anchor(false, U("source_class declared sigstore but no valid sigstore anchor_evidence (rekor_uuid/rekor_log_index) was supplied."), false, false)
  else if source == JStr(U("vr1_onchain")) then
    var c := Prop(ev, U("vr1_onchain"));
    if Truthy(c) && Prop(c, U("verified")) == Some(JBool(true)) then
      var from := Or(Prop(c, U("source")), JStr(U("vr-1")));
      Anchor(true, U("Composed with an on-chain storage-proof result (VR-1 State-Proof Verifier, source: ") + ToStr(from) + U(")."), false, Throws(from))
    else Anchor(false, U("source_class declared vr1_onchain but no verified on-chain storage-proof result was supplied (compose with VR-1 / verify_eth_state_proof to establish this anchor)."), false, false)
  else Anchor(false, NO_ANCHOR, false, false)
}

// ---- compute ----

const NOT_PROVEN: seq<Item> := [
  Item(U("Extract contents beyond the leaf"), U("This kernel verifies inclusion of a leaf hash under a root; it does not inspect or validate the extract's underlying content beyond that hash.")),
  Item(U("Completeness of the committed set"), U("Inclusion of one leaf does not prove the root commits to a complete or unaltered set of records; items could be omitted from what the root represents.")),
  Item(U("Freshness beyond the anchor's own time semantics"), U("An RFC 3161/OTS/Sigstore/on-chain anchor proves the root existed no later than the anchor's own timestamp; it does not prove the extract is currently accurate or unchanged since.")),
  Item(U("Universal chain-explorer equivalence"), U("A self-produced hash chain with no external anchor is explicitly refused by this kernel (anchored:false): it is not treated as verified evidence."))]
const FRAMEWORK: str := U("Voluntary anchored-extract verification aligned with amended AS 1105 (FY2026) and the AICPA practice aid on not relying on unanchored chain explorers; not a PCAOB audit.")
const MISMATCH_REASON: str := U("Computed root does not match the claimed root for an otherwise-recognized anchor class.")

function Extract(pp: Opt): J { Or(Prop(pp, U("extract")), JObj([])) }
function Claimed(pp: Opt): J { Or(Prop(pp, U("claimed_root")), JStr([])) }
function Source(pp: Opt): J { Or(Prop(pp, U("source_class")), JNull) }
function Evidence(pp: Opt): J { Or(Prop(pp, U("anchor_evidence")), JObj([])) }
function Path(pp: Opt): seq<J> { var p := Prop(Some(Extract(pp)), U("merkle_path")); if p.Some? && p.v.JArr? then p.v.a else [] }
function Content(pp: Opt): J { Or(Prop(Some(Extract(pp)), U("leaf_content_hash")), JStr([])) }
predicate TooDeep(pp: Opt) { |Path(pp)| > MAX_DEPTH }
predicate WalkThrows(pp: Opt) { !TooDeep(pp) && (Throws(Content(pp)) || exists i | 0 <= i < |Path(pp)| :: StepThrows(Path(pp)[i])) }

function Compute(pp: Opt, sha: str -> str): Out {
  if Nullish(pp) || Throws(Claimed(pp)) || WalkThrows(pp) || Dispatch(Source(pp), Evidence(pp)).throws then Threw
  else
    var claimed := ToStr(Claimed(pp));
    var path := Path(pp);
    var err := |path| > MAX_DEPTH;
    var root := if err then [] else Walk(LeafHash(Content(pp), sha), path, sha);
    var an := Dispatch(Source(pp), Evidence(pp));
    var matched := an.anchored && !err && claimed != [] && root == claimed;
    var determination := if err then U("STRUCTURAL_ERROR") else if !an.anchored then U("REFUSED_UNANCHORED") else if !matched then U("MISMATCH") else U("VERIFIED");
    var flags := (if err then [U("ANCHORED_EXTRACT_STRUCTURAL_ERROR")]
                  else if !an.anchored then [U("ANCHORED_EXTRACT_REFUSED_UNANCHORED")]
                  else if !matched then [U("ANCHORED_EXTRACT_MISMATCH"), U("ESCALATION_RAISED")]
                  else [U("ANCHORED_EXTRACT_VERIFIED")])
                 + (if an.pending then [U("OTS_ATTESTATION_PENDING")] else []);
    Result(determination, an.anchored, matched, Source(pp),
      if err then JNull else JStr(root),
      if claimed == [] then JNull else JStr(claimed),
      if err then JStr(U("Merkle path depth ") + Nat(|path|) + U(" exceeds the 40-level bound.")) else JNull,
      an.note,
      if determination == U("MISMATCH") then Escalation(true, MISMATCH_REASON, U("high")) else NoEscalation,
      NOT_PROVEN, FRAMEWORK, flags)
}

// ---- Specification ----

// The root defined from the far end of the path: the last step is applied to the root of the steps before it.
function SRoot(content: J, path: seq<J>, sha: str -> str): str
  decreases |path|
{
  if |path| == 0 then sha(U("leaf:") + ToStr(content))
  else
    var below := SRoot(content, path[..|path| - 1], sha);
    var last := path[|path| - 1];
    var sib := ToStr(Sibling(last));
    if OnLeft(last) then sha(U("node:") + sib + U(":") + below) else sha(U("node:") + below + U(":") + sib)
}
predicate SClass(pp: Opt, name: string) { Source(pp) == JStr(U(name)) }
function SEv(pp: Opt, cls: string, field: string): Opt { Prop(Prop(Some(Evidence(pp)), U(cls)), U(field)) }
predicate SBlock(pp: Opt, cls: string) { Truthy(Prop(Some(Evidence(pp)), U(cls))) }
predicate SAnchored(pp: Opt) {
  SClass(pp, "ocg_artifact")
  || (SClass(pp, "rfc3161") && SBlock(pp, "rfc3161") && Truthy(SEv(pp, "rfc3161", "tsa_message_imprint")))
  || (SClass(pp, "ots") && SBlock(pp, "ots") && (SEv(pp, "ots", "attestation") == Some(JStr(U("pending"))) || SEv(pp, "ots", "attestation") == Some(JStr(U("bitcoin_confirmed")))))
  || (SClass(pp, "sigstore") && SBlock(pp, "sigstore") && !Nullish(SEv(pp, "sigstore", "rekor_uuid")) && !Nullish(SEv(pp, "sigstore", "rekor_log_index")))
  || (SClass(pp, "vr1_onchain") && SBlock(pp, "vr1_onchain") && SEv(pp, "vr1_onchain", "verified") == Some(JBool(true)))
}
predicate SMatch(pp: Opt, sha: str -> str) {
  SAnchored(pp) && |Path(pp)| <= 40 && ToStr(Claimed(pp)) != [] && SRoot(Content(pp), Path(pp), sha) == ToStr(Claimed(pp))
}
predicate SPending(pp: Opt) { SClass(pp, "ots") && SBlock(pp, "ots") && SEv(pp, "ots", "attestation") == Some(JStr(U("pending"))) }
predicate SKnownClass(pp: Opt) { SClass(pp, "ocg_artifact") || SClass(pp, "rfc3161") || SClass(pp, "ots") || SClass(pp, "sigstore") || SClass(pp, "vr1_onchain") }

lemma WalkStep(current: str, path: seq<J>, sha: str -> str)
  requires |path| > 0
  ensures Walk(current, path, sha) == (var below := Walk(current, path[..|path| - 1], sha); var last := path[|path| - 1];
    if OnLeft(last) then Combine(ToStr(Sibling(last)), below, sha) else Combine(below, ToStr(Sibling(last)), sha))
  decreases |path|
{
  if |path| > 1 {
    var next := if OnLeft(path[0]) then Combine(ToStr(Sibling(path[0])), current, sha) else Combine(current, ToStr(Sibling(path[0])), sha);
    WalkStep(next, path[1..], sha);
    assert path[1..][..|path| - 2] == path[..|path| - 1][1..];
    assert path[..|path| - 1][0] == path[0];
  } else {
    assert path[..0] == [];
    assert path[1..] == [];
  }
}
lemma WalkIsRoot(content: J, path: seq<J>, sha: str -> str)
  ensures Walk(LeafHash(content, sha), path, sha) == SRoot(content, path, sha)
  decreases |path|
{
  if |path| > 0 {
    WalkIsRoot(content, path[..|path| - 1], sha);
    WalkStep(LeafHash(content, sha), path, sha);
  }
}
// The five class names are different texts, so at most one branch of the dispatch applies.
lemma ClassNames()
  ensures U("ocg_artifact") != U("rfc3161") && U("ocg_artifact") != U("ots") && U("ocg_artifact") != U("sigstore") && U("ocg_artifact") != U("vr1_onchain")
  ensures U("rfc3161") != U("ots") && U("rfc3161") != U("sigstore") && U("rfc3161") != U("vr1_onchain")
  ensures U("ots") != U("sigstore") && U("ots") != U("vr1_onchain") && U("sigstore") != U("vr1_onchain")
{
  assert |U("ocg_artifact")| == 12 && |U("rfc3161")| == 7 && |U("ots")| == 3 && |U("sigstore")| == 8 && |U("vr1_onchain")| == 11;
}
lemma Anchors(pp: Opt)
  ensures var a := Dispatch(Source(pp), Evidence(pp)); a.anchored == SAnchored(pp) && a.pending == SPending(pp) && (!SKnownClass(pp) ==> a.note == NO_ANCHOR)
{ ClassNames(); }

lemma Facts(pp: Opt, sha: str -> str)
  requires Compute(pp, sha).Result?
  ensures var o := Compute(pp, sha); o.anchored == SAnchored(pp) && o.rootMatch == SMatch(pp, sha)
  ensures var o := Compute(pp, sha); o.computedRoot == if |Path(pp)| > 40 then JNull else JStr(SRoot(Content(pp), Path(pp), sha))
{
  Anchors(pp);
  WalkIsRoot(Content(pp), Path(pp), sha);
}

method TwinCompute(pp: Opt, sha: str -> str) returns (o: Out)
  ensures o.Threw? <==> Nullish(pp) || Throws(Claimed(pp)) || (|Path(pp)| <= 40 && (Throws(Content(pp)) || exists i | 0 <= i < |Path(pp)| :: Path(pp)[i].JNull? || Throws(Sibling(Path(pp)[i])))) || Dispatch(Source(pp), Evidence(pp)).throws
  ensures o.Result? ==> o.anchored == SAnchored(pp) && o.rootMatch == SMatch(pp, sha)
  ensures o.Result? ==> o.sourceClass == Source(pp)
  ensures o.Result? ==> o.computedRoot == (if |Path(pp)| > 40 then JNull else JStr(SRoot(Content(pp), Path(pp), sha)))
  ensures o.Result? ==> o.claimedRoot == (if ToStr(Claimed(pp)) == [] then JNull else JStr(ToStr(Claimed(pp))))
  ensures o.Result? ==> o.structuralError == (if |Path(pp)| > 40 then JStr(U("Merkle path depth ") + Nat(|Path(pp)|) + U(" exceeds the 40-level bound.")) else JNull)
  ensures o.Result? ==> o.determination == (if |Path(pp)| > 40 then U("STRUCTURAL_ERROR") else if !SAnchored(pp) then U("REFUSED_UNANCHORED") else if !SMatch(pp, sha) then U("MISMATCH") else U("VERIFIED"))
  ensures o.Result? ==> o.anchorNote == Dispatch(Source(pp), Evidence(pp)).note && (!SKnownClass(pp) ==> o.anchorNote == NO_ANCHOR)
  ensures o.Result? ==> o.escalation == (if |Path(pp)| <= 40 && SAnchored(pp) && !SMatch(pp, sha) then Escalation(true, MISMATCH_REASON, U("high")) else NoEscalation)
  ensures o.Result? ==> o.flags == (if |Path(pp)| > 40 then [U("ANCHORED_EXTRACT_STRUCTURAL_ERROR")] else if !SAnchored(pp) then [U("ANCHORED_EXTRACT_REFUSED_UNANCHORED")] else if !SMatch(pp, sha) then [U("ANCHORED_EXTRACT_MISMATCH"), U("ESCALATION_RAISED")] else [U("ANCHORED_EXTRACT_VERIFIED")]) + (if SPending(pp) then [U("OTS_ATTESTATION_PENDING")] else [])
  ensures o.Result? ==> o.notProven == NOT_PROVEN && |o.notProven| == 4 && o.framework == FRAMEWORK
{
  o := Compute(pp, sha);
  if o.Result? {
    Anchors(pp);
    Facts(pp, sha);
    var a := U("MISMATCH"); var b := U("STRUCTURAL_ERROR"); var c := U("REFUSED_UNANCHORED"); var d := U("VERIFIED");
    assert |a| == 8 && |b| == 16 && |c| == 18 && |d| == 8 && a[0] != d[0];
  }
}
method TwinComputeFull(pp: Opt, sha: str -> str) returns (o: Out) { o := TwinCompute(pp, sha); }

method AssertSpec(pp: Opt, sha: str -> str) {
  var o := TwinCompute(pp, sha);
  assert o.Threw? <==> Nullish(pp) || Throws(Claimed(pp)) || (|Path(pp)| <= 40 && (Throws(Content(pp)) || exists i | 0 <= i < |Path(pp)| :: Path(pp)[i].JNull? || Throws(Sibling(Path(pp)[i])))) || Dispatch(Source(pp), Evidence(pp)).throws;
  assert o.Result? ==> o.anchored == SAnchored(pp) && o.rootMatch == SMatch(pp, sha);
  assert o.Result? ==> o.sourceClass == Source(pp);
  assert o.Result? ==> o.computedRoot == (if |Path(pp)| > 40 then JNull else JStr(SRoot(Content(pp), Path(pp), sha)));
  assert o.Result? ==> o.claimedRoot == (if ToStr(Claimed(pp)) == [] then JNull else JStr(ToStr(Claimed(pp))));
  assert o.Result? ==> o.structuralError == (if |Path(pp)| > 40 then JStr(U("Merkle path depth ") + Nat(|Path(pp)|) + U(" exceeds the 40-level bound.")) else JNull);
  assert o.Result? ==> o.determination == (if |Path(pp)| > 40 then U("STRUCTURAL_ERROR") else if !SAnchored(pp) then U("REFUSED_UNANCHORED") else if !SMatch(pp, sha) then U("MISMATCH") else U("VERIFIED"));
  assert o.Result? ==> o.anchorNote == Dispatch(Source(pp), Evidence(pp)).note && (!SKnownClass(pp) ==> o.anchorNote == NO_ANCHOR);
  assert o.Result? ==> o.escalation == (if |Path(pp)| <= 40 && SAnchored(pp) && !SMatch(pp, sha) then Escalation(true, MISMATCH_REASON, U("high")) else NoEscalation);
  assert o.Result? ==> o.flags == (if |Path(pp)| > 40 then [U("ANCHORED_EXTRACT_STRUCTURAL_ERROR")] else if !SAnchored(pp) then [U("ANCHORED_EXTRACT_REFUSED_UNANCHORED")] else if !SMatch(pp, sha) then [U("ANCHORED_EXTRACT_MISMATCH"), U("ESCALATION_RAISED")] else [U("ANCHORED_EXTRACT_VERIFIED")]) + (if SPending(pp) then [U("OTS_ATTESTATION_PENDING")] else []);
  assert o.Result? ==> o.notProven == NOT_PROVEN && |o.notProven| == 4 && o.framework == FRAMEWORK;
}

// ---- Witnesses ----

lemma WitnessRules()
  ensures !Truthy(Some(JStr([]))) && !Truthy(Some(JNum(U("0")))) && !Truthy(Some(JBool(false))) && !Truthy(Some(JNull)) && !Truthy(None) && Truthy(Some(JArr([])))
  ensures Nullish(Some(JNull)) && Nullish(None) && !Nullish(Some(JBool(false)))
  ensures Throws(JArr([JObj([(U("toString"), JNull)])])) && !Throws(JObj([]))
  ensures Nat(0) == [48] && Nat(41) == [52, 49]
  ensures ToStr(JNull) == U("null") && ToStr(JBool(true)) == U("true") && ToStr(JBool(false)) == U("false")
{
  assert JArr([JObj([(U("toString"), JNull)])]).a[0] == JObj([(U("toString"), JNull)]);
}
// Added after a first mistake-test pass showed gaps.
lemma WitnessDefaults()
  ensures OnLeft(JObj([(U("position"), JStr(U("left")))])) && !OnLeft(JObj([(U("position"), JStr(U("right")))])) && !OnLeft(JObj([]))
  ensures Sibling(JObj([])) == JStr([])
  ensures Dispatch(JStr(U("rfc3161")), JObj([(U("rfc3161"), JObj([(U("tsa_message_imprint"), JBool(true))]))])).note
    == U("RFC 3161 timestamp token present (TSA time: ") + U("unspecified") + U(").")
{
  assert |U("left")| == 4 && |U("right")| == 5;
  var r := JObj([(U("tsa_message_imprint"), JBool(true))]);
  var ev := Some(JObj([(U("rfc3161"), r)]));
  assert Prop(ev, U("rfc3161")) == Some(r);
  assert Prop(Some(r), U("tsa_message_imprint")) == Some(JBool(true));
  assert U("tsa_time")[4] != U("tsa_message_imprint")[4];
  assert U("tsa_time") != U("tsa_message_imprint");
  assert Prop(Some(r), U("tsa_time")) == None;
  ClassNames();
}
lemma WitnessJoin()
  ensures ToStr(JArr([JNull, JStr([98])])) == [44, 98]
{
  var a := [JNull, JStr([98])];
  assert seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? then [] else ToStr(a[i])) == [[], [98]];
  assert U(",") == [44];
  assert Join([[], [98]], [44]) == [44, 98];
}
