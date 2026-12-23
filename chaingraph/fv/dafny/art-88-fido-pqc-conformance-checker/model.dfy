// Target: art-88-fido-pqc-conformance-checker (FIDO PQC Conformance Checker)
//
// Model of compute(pp) over the raw input, tagged as JVal. No float types.
// Numbers arrive as their JavaScript String(x) form ("-0" for negative zero).
// The driver only tags and untags: defaults, matching, comparison, string
// building and coercion are all decided here.
// The int-valued core (supportedIds, gapCodes, ...) sees a cose element that
// matches no registry/legacy id as 0, and a null or non-registry target id as 0.
// Gap codes 1=target, 2=ctap, 3=attestation; gap_text is the payload.
// Known difference: the CTAP version check is a text comparison and can be wrong in either direction. The model follows the code.
// Known difference: some target_pqc values that are not COSE algorithms do not give a null target_cose_id. The model follows the code.

function knownTarget(t: seq<char>): bool
{
  t == "ML-DSA-44" || t == "ML-DSA-65" || t == "ML-DSA-87"
}

function targetCoseId(t: seq<char>): int
{
  if t == "ML-DSA-44" then -48
  else if t == "ML-DSA-65" then -49
  else if t == "ML-DSA-87" then -50
  else 0
}

function isPqcId(id: int): bool
{
  id == -48 || id == -49 || id == -50
}

function isLegacyId(id: int): bool
{
  id == -7 || id == -35 || id == -36 || id == -257 || id == -258 || id == -259
}

function containsId(xs: seq<int>, id: int): bool
  decreases |xs|
{
  if |xs| == 0 then false else xs[0] == id || containsId(xs[1..], id)
}

function supportedIds(xs: seq<int>): seq<int>
  decreases |xs|
{
  if |xs| == 0 then []
  else if isPqcId(xs[0]) then [xs[0]] + supportedIds(xs[1..])
  else supportedIds(xs[1..])
}

function legacyPresent(xs: seq<int>): bool
  decreases |xs|
{
  if |xs| == 0 then false else isLegacyId(xs[0]) || legacyPresent(xs[1..])
}

function seqGe(a: seq<char>, b: seq<char>): bool
  decreases |a|
{
  if |a| == 0 then |b| == 0
  else if |b| == 0 then true
  else if a[0] == b[0] then seqGe(a[1..], b[1..])
  else a[0] > b[0]
}

function ctapReady(v: seq<char>): bool
{
  seqGe(v, "2.3")
}

function {:opaque} targetSupported(t: seq<char>, cose: seq<int>): bool
{
  knownTarget(t) && containsId(supportedIds(cose), targetCoseId(t))
}

function {:opaque} conformantOf(t: seq<char>, cose: seq<int>, v: seq<char>): bool
{
  targetSupported(t, cose) && ctapReady(v)
}

function {:opaque} hybridOf(cose: seq<int>): seq<char>
{
  if |supportedIds(cose)| > 0 && legacyPresent(cose) then "hybrid"
  else if |supportedIds(cose)| > 0 then "pqc_only"
  else "legacy_only"
}

function {:opaque} gapCodes(t: seq<char>, cose: seq<int>, v: seq<char>, att: seq<char>): seq<int>
{
  (if !targetSupported(t, cose) then [1] else []) +
  (if !ctapReady(v) then [2] else []) +
  (if att == "none" then [3] else [])
}

lemma SeqGeRefl(a: seq<char>)
  decreases |a|
  ensures seqGe(a, a)
{
  if |a| > 0 {
    SeqGeRefl(a[1..]);
  }
}

lemma SeqGeTrans(a: seq<char>, b: seq<char>, c: seq<char>)
  decreases |a|
  requires seqGe(a, b) && seqGe(b, c)
  ensures seqGe(a, c)
{
  if |a| == 0 {
    assert |b| == 0;
    assert |c| == 0;
  } else if |b| == 0 {
    assert |c| == 0;
  } else if |c| == 0 {
    assert true;
  } else if a[0] == b[0] {
    if b[0] == c[0] {
      assert seqGe(a[1..], b[1..]);
      assert seqGe(b[1..], c[1..]);
      SeqGeTrans(a[1..], b[1..], c[1..]);
    } else {
      assert b[0] > c[0];
      assert a[0] > c[0];
    }
  } else {
    assert a[0] > b[0];
    if b[0] == c[0] {
      assert a[0] > c[0];
    } else {
      assert b[0] > c[0];
      assert a[0] > c[0];
    }
  }
}

// SPEC M6 (lemma): readiness is monotone in the lexicographic version order
lemma CtapReadyMono(a: seq<char>, b: seq<char>)
  requires seqGe(a, b)
  ensures ctapReady(b) ==> ctapReady(a)
{
  if ctapReady(b) {
    SeqGeTrans(a, b, "2.3");
  }
}

lemma ContainsConcatHead(xs: seq<int>, x: int, id: int)
  ensures containsId([x] + xs, id) <==> (x == id || containsId(xs, id))
{
}

lemma SupportedContains(xs: seq<int>, id: int)
  decreases |xs|
  ensures containsId(supportedIds(xs), id) <==> (isPqcId(id) && containsId(xs, id))
{
  if |xs| == 0 {
  } else if isPqcId(xs[0]) {
    SupportedContains(xs[1..], id);
    ContainsConcatHead(supportedIds(xs[1..]), xs[0], id);
  } else {
    SupportedContains(xs[1..], id);
  }
}

lemma ConformantPins(t: seq<char>, cose: seq<int>, v: seq<char>)
  requires conformantOf(t, cose, v)
  ensures targetCoseId(t) != 0 && containsId(supportedIds(cose), targetCoseId(t)) && ctapReady(v)
{
  reveal conformantOf();
  reveal targetSupported();
  assert knownTarget(t);
  assert targetCoseId(t) != 0;
}

lemma ConformantEquiv(t: seq<char>, cose: seq<int>, v: seq<char>)
  requires knownTarget(t)
  ensures conformantOf(t, cose, v) == (targetCoseId(t) != 0 && containsId(supportedIds(cose), targetCoseId(t)) && ctapReady(v))
{
  reveal conformantOf();
  reveal targetSupported();
  if targetCoseId(t) != 0 && containsId(supportedIds(cose), targetCoseId(t)) && ctapReady(v) {
    assert targetSupported(t, cose);
  }
}

// SPEC M3 (lemma): hybrid status implies both a PQC id and a legacy id
lemma HybridImpliesLegacy(cose: seq<int>)
  ensures hybridOf(cose) == "hybrid" ==> legacyPresent(cose) && |supportedIds(cose)| > 0
{
  reveal hybridOf();
}

// SPEC M4 (lemma): a non-conformant decision always emits at least one gap
lemma GapCodesNonemptyIfNotConformant(t: seq<char>, cose: seq<int>, v: seq<char>, att: seq<char>)
  requires !conformantOf(t, cose, v)
  ensures |gapCodes(t, cose, v, att)| >= 1
{
  reveal conformantOf();
  reveal targetSupported();
  reveal gapCodes();
  if targetSupported(t, cose) {
    assert !ctapReady(v);
  }
}

datatype JVal = JUndef | JNull | JBool(b: bool) | JNum(n: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<JVal>) | JObj(keys: seq<seq<char>>, vals: seq<JVal>) | JProto(name: seq<char>) | JOther

datatype Str = Str(s: seq<char>) | Throws

function Lookup(ks: seq<seq<char>>, vs: seq<JVal>, k: seq<char>): JVal
  decreases |ks|
{
  if |ks| == 0 || |vs| == 0 then JUndef else if ks[0] == k then vs[0] else Lookup(ks[1..], vs[1..], k)
}

function Get(v: JVal, k: seq<char>): JVal
{
  if v.JObj? then Lookup(v.keys, v.vals, k) else JUndef
}

function Def(v: JVal, d: JVal): JVal
{
  if v.JUndef? then d else v
}

function NumStr(n: seq<char>): seq<char>
{
  if n == "-0" then "0" else n
}

// String(v) for JSON-like values; an object with own "toString" throws
function ToStr(v: JVal): Str
  decreases v
{
  match v
  case JUndef => Str("undefined")
  case JNull => Str("null")
  case JBool(b) => Str(if b then "true" else "false")
  case JNum(n) => Str(NumStr(n))
  case JStr(s) => Str(s)
  case JArr(items) => Join(items)
  case JObj(keys, _) => if "toString" in keys then Throws else Str("[object Object]")
  case JProto(_) => Throws
  case JOther => Throws
}

// Array.prototype.join(",")
function Join(xs: seq<JVal>): Str
  decreases xs
{
  if |xs| == 0 then Str("")
  else
    var h := if xs[0].JUndef? || xs[0].JNull? then Str("") else ToStr(xs[0]);
    if |xs| == 1 then h
    else
      var t := Join(xs[1..]);
      if h.Throws? || t.Throws? then Throws else Str(h.s + "," + t.s)
}

function Text(v: JVal): seq<char>
{
  var r := ToStr(v);
  if r.Str? then r.s else ""
}

// Number(n) >= 2.3, read off the shortest round-trip decimal form
function NumReady(n: seq<char>): bool
{
  if |n| == 0 || n == "NaN" || n[0] == '-' then false
  else if n == "Infinity" then true
  else if 'e' in n then '+' in n
  else if |n| >= 2 && n[1] != '.' then true
  else if n[0] != '2' then n[0] > '2'
  else |n| > 2 && n[2] >= '3'
}

// a string with the same ">= 2.3" outcome as the raw value (the value itself when it compares as a string)
function CmpKey(v: JVal): seq<char>
{
  if v.JStr? || v.JArr? || v.JObj? then Text(v)
  else if v.JNum? && NumReady(v.n) then "2.3"
  else ""
}

function Cid(v: JVal): int
{
  if !v.JNum? then 0
  else if v.n == "-48" then -48
  else if v.n == "-49" then -49
  else if v.n == "-50" then -50
  else if v.n == "-7" then -7
  else if v.n == "-35" then -35
  else if v.n == "-36" then -36
  else if v.n == "-257" then -257
  else if v.n == "-258" then -258
  else if v.n == "-259" then -259
  else 0
}

function Cids(xs: seq<JVal>): seq<int>
  decreases |xs|
{
  if |xs| == 0 then [] else [Cid(xs[0])] + Cids(xs[1..])
}

function Auth(pp: JVal): JVal
{
  Get(pp, "authenticator")
}

function {:opaque} CoseOf(pp: JVal): seq<int>
{
  var c := Get(Auth(pp), "cose_algorithms");
  if c.JArr? then Cids(c.items) else []
}

function {:opaque} AttVal(pp: JVal): JVal
{
  Def(Get(Auth(pp), "attestation_format"), JStr("packed"))
}

function {:opaque} CtapVal(pp: JVal): JVal
{
  Def(Get(Auth(pp), "ctap_version"), JStr("2.0"))
}

function {:opaque} TargetVal(pp: JVal): JVal
{
  Def(Get(pp, "target_pqc"), JStr("ML-DSA-65"))
}

function {:opaque} AttKey(v: JVal): seq<char>
{
  if v.JStr? then v.s else ""
}

predicate ProtoKey(t: seq<char>)
{
  t == "constructor" || t == "__defineGetter__" || t == "__defineSetter__" || t == "hasOwnProperty" || t == "__lookupGetter__" || t == "__lookupSetter__" || t == "isPrototypeOf" || t == "propertyIsEnumerable" || t == "toString" || t == "valueOf" || t == "__proto__" || t == "toLocaleString"
}

// COSE_PQC_IDS[key] ?? null, including inherited Object.prototype members
function {:opaque} TidOf(t: seq<char>): JVal
{
  if t == "ML-DSA-44" then JNum("-48")
  else if t == "ML-DSA-65" then JNum("-49")
  else if t == "ML-DSA-87" then JNum("-50")
  else if ProtoKey(t) then JProto(t)
  else JNull
}

function {:opaque} TidText(t: seq<char>): seq<char>
{
  var v := TidOf(t);
  if v.JNum? then v.n
  else if !v.JProto? then "null"
  else if t == "__proto__" then "[object Object]"
  else "function " + (if t == "constructor" then "Object" else t) + "() { [native code] }"
}

function GapText(c: int, t: seq<char>, id: seq<char>, v: seq<char>): seq<char>
{
  if c == 1 then "Target COSE algorithm (" + t + ", ID " + id + ") not in supported list"
  else if c == 2 then "CTAP version " + v + " < 2.3 \U{2014} CTAP2.3 required for native PQC support"
  else "Attestation format \"none\" \U{2014} cannot verify PQC algorithm support chain"
}

function {:opaque} GapTexts(cs: seq<int>, t: seq<char>, id: seq<char>, v: seq<char>): seq<seq<char>>
  decreases |cs|
{
  if |cs| == 0 then [] else [GapText(cs[0], t, id, v)] + GapTexts(cs[1..], t, id, v)
}

function {:opaque} Registry(): JVal
{
  JObj(["ML-DSA-44", "ML-DSA-65", "ML-DSA-87"], [JNum("-48"), JNum("-49"), JNum("-50")])
}

function {:opaque} RefVersion(): seq<char>
{
  "2026-06"
}

function {:opaque} Note(): seq<char>
{
  "DECISION-SUPPORT DRAFT. COSE PQC algorithm IDs from IANA COSE Algorithms Registry \U{2014} verify current assignments. CTAP2.3 PQC requirement from FIDO Alliance CTAP2.3 specification \U{2014} verify current version. ML-DSA COSE IDs may be updated as IANA registration progresses."
}

// values this model cannot carry (functions, symbols, bigints, non-plain objects)
function HasOther(v: JVal): bool
  decreases v
{
  match v
  case JOther => true
  case JArr(items) => exists x :: x in items && HasOther(x)
  case JObj(_, vals) => exists x :: x in vals && HasOther(x)
  case _ => false
}

datatype Out = Out(
  conformant: bool,
  target_cose_id: int,
  target_id_value: JVal,
  supported_pqc_cose_ids: seq<int>,
  gaps: seq<int>,
  gap_text: seq<seq<char>>,
  hybrid_status: seq<char>,
  ctap_pqc_ready: bool,
  target_pqc: JVal,
  attestation_format: JVal,
  ctap_version: JVal,
  cose_pqc_registry: JVal,
  reference_version: seq<char>,
  note: seq<char>,
  out_of_domain: bool
)

method TwinCompute(pp: JVal) returns (o: Out)
  // SPEC S1
  ensures o.target_cose_id == targetCoseId(Text(TargetVal(pp)))
  // SPEC S2
  ensures o.supported_pqc_cose_ids == supportedIds(CoseOf(pp))
  // SPEC S3
  ensures o.ctap_pqc_ready == ctapReady(CmpKey(CtapVal(pp)))
  // SPEC S4
  ensures o.conformant == (targetSupported(Text(TargetVal(pp)), CoseOf(pp)) && ctapReady(CmpKey(CtapVal(pp))))
  // SPEC S5
  ensures o.hybrid_status == hybridOf(CoseOf(pp))
  // SPEC S6
  ensures o.gaps == gapCodes(Text(TargetVal(pp)), CoseOf(pp), CmpKey(CtapVal(pp)), AttKey(AttVal(pp)))
  // SPEC S7
  ensures o.target_pqc == TargetVal(pp)
  // SPEC S8
  ensures o.attestation_format == AttVal(pp)
  // SPEC S9
  ensures o.ctap_version == CtapVal(pp)
  // SPEC M1
  ensures o.conformant ==> o.target_cose_id != 0 && containsId(o.supported_pqc_cose_ids, o.target_cose_id)
  // SPEC M2
  ensures o.conformant ==> o.ctap_pqc_ready
  // SPEC M3
  ensures o.hybrid_status == "hybrid" ==> legacyPresent(CoseOf(pp)) && |o.supported_pqc_cose_ids| > 0
  // SPEC M4
  ensures !o.conformant ==> |o.gaps| >= 1
  // SPEC M5
  ensures o.conformant == (o.target_cose_id != 0 && containsId(o.supported_pqc_cose_ids, o.target_cose_id) && o.ctap_pqc_ready)
  // S10
  ensures o.hybrid_status == "hybrid" || o.hybrid_status == "pqc_only" || o.hybrid_status == "legacy_only"
  // SPEC P1
  ensures o.target_id_value == TidOf(Text(TargetVal(pp)))
  // SPEC P2
  ensures o.gap_text == GapTexts(o.gaps, Text(TargetVal(pp)), TidText(Text(TargetVal(pp))), Text(CtapVal(pp)))
  // SPEC P3
  ensures o.cose_pqc_registry == Registry()
  // SPEC P4
  ensures o.reference_version == RefVersion()
  // SPEC P5
  ensures o.note == Note()
  // SPEC P6
  ensures o.out_of_domain == HasOther(pp)
  // SPEC I1
  ensures o.hybrid_status == "legacy_only" <==> |o.supported_pqc_cose_ids| == 0
  // SPEC I2
  ensures o.conformant ==> |o.gaps| <= 1
  // SPEC I3
  ensures o.target_cose_id != 0 <==> o.target_id_value.JNum?
{
  var target := TargetVal(pp);
  var key := Text(target);
  var cose := CoseOf(pp);
  var ctap := CtapVal(pp);
  var cmp := CmpKey(ctap);
  var att := AttVal(pp);
  var codes := gapCodes(key, cose, cmp, AttKey(att));
  var tid := TidOf(key);
  reveal TidOf();
  reveal conformantOf();
  reveal targetSupported();
  reveal hybridOf();
  reveal gapCodes();
  o := Out(
    conformantOf(key, cose, cmp),
    targetCoseId(key),
    tid,
    supportedIds(cose),
    codes,
    GapTexts(codes, key, TidText(key), Text(ctap)),
    hybridOf(cose),
    ctapReady(cmp),
    target,
    att,
    ctap,
    Registry(),
    RefVersion(),
    Note(),
    HasOther(pp)
  );
  if o.conformant {
    ConformantPins(key, cose, cmp);
  }
  if knownTarget(key) {
    ConformantEquiv(key, cose, cmp);
  }
  if o.hybrid_status == "hybrid" {
    HybridImpliesLegacy(cose);
  }
  if !o.conformant {
    GapCodesNonemptyIfNotConformant(key, cose, cmp, AttKey(att));
  }
}

method TwinComputeFull(pp: JVal) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: JVal)
{
  var o := TwinCompute(pp);
  assert o.target_cose_id == targetCoseId(Text(TargetVal(pp)));
  assert o.supported_pqc_cose_ids == supportedIds(CoseOf(pp));
  assert o.ctap_pqc_ready == ctapReady(CmpKey(CtapVal(pp)));
  assert o.conformant == (targetSupported(Text(TargetVal(pp)), CoseOf(pp)) && ctapReady(CmpKey(CtapVal(pp))));
  assert o.hybrid_status == hybridOf(CoseOf(pp));
  assert o.gaps == gapCodes(Text(TargetVal(pp)), CoseOf(pp), CmpKey(CtapVal(pp)), AttKey(AttVal(pp)));
  assert o.target_pqc == TargetVal(pp);
  assert o.attestation_format == AttVal(pp);
  assert o.ctap_version == CtapVal(pp);
  assert o.conformant ==> o.target_cose_id != 0 && containsId(o.supported_pqc_cose_ids, o.target_cose_id);
  assert o.conformant ==> o.ctap_pqc_ready;
  assert o.hybrid_status == "hybrid" ==> legacyPresent(CoseOf(pp)) && |o.supported_pqc_cose_ids| > 0;
  assert !o.conformant ==> |o.gaps| >= 1;
  assert o.conformant == (o.target_cose_id != 0 && containsId(o.supported_pqc_cose_ids, o.target_cose_id) && o.ctap_pqc_ready);
  assert o.hybrid_status == "hybrid" || o.hybrid_status == "pqc_only" || o.hybrid_status == "legacy_only";
  assert o.target_id_value == TidOf(Text(TargetVal(pp)));
  assert o.gap_text == GapTexts(o.gaps, Text(TargetVal(pp)), TidText(Text(TargetVal(pp))), Text(CtapVal(pp)));
  assert o.cose_pqc_registry == Registry();
  assert o.reference_version == RefVersion();
  assert o.note == Note();
  assert o.out_of_domain == HasOther(pp);
  assert o.hybrid_status == "legacy_only" <==> |o.supported_pqc_cose_ids| == 0;
  assert o.conformant ==> |o.gaps| <= 1;
  assert o.target_cose_id != 0 <==> o.target_id_value.JNum?;
}

method AssertSpecLemmas()
{
  reveal conformantOf();
  reveal targetSupported();
  SeqGeRefl("2.3");
  SeqGeTrans("2.5", "2.3", "2.0");
  CtapReadyMono("2.5", "2.3");
  SupportedContains([-48, -7, -49], -49);
  ContainsConcatHead([-48], -49, -49);
  HybridImpliesLegacy([-48, -7]);
  GapCodesNonemptyIfNotConformant("ML-DSA-65", [], "2.0", "packed");
}
