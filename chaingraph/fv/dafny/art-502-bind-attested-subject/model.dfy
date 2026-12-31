// Dafny model of compute() for art-502-bind-attested-subject.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// The SHA-256 function is a parameter H from bytes to bytes: the model and its clauses hold for any such H.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MStr = Null | S(t: seq<int>)
// The ten findings, in the kernel's order of checks.
datatype Kind = MDA | MDM | CDA | CDM | IDA | IDM | TIA | TVA | ENA | CTA
datatype Out = Out(subject_hash: seq<int>, tool_id: MStr, tool_version: MStr, entry: MStr, manifest: MStr, inputs_digest: MStr,
                   content_type: MStr, content_digest: MStr, count: int, source: seq<int>, pinned: bool, complete: bool,
                   kinds: seq<Kind>, findings: seq<(seq<int>, seq<int>, seq<int>)>, rationale: seq<seq<int>>, no_arith: seq<int>, note: seq<int>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is in the BMP).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const R0: seq<int> := U("The subject identifier is sha256 over the JCS canonicalisation of exactly three members: tool_ref, inputs_digest and artifact. No wall clock, no run identifier and no host or session state enters it, so a verifier that never executed the producer recomputes the same value offline from subject_preimage alone.")
const R1P: seq<int> := U("The producer is pinned: tool_ref.manifest_digest is present and well formed, so a changed producer build yields a different subject identifier.")
const R1U: seq<int> := U("The producer is NOT pinned. Without a well-formed tool_ref.manifest_digest the binding covers the output but not the thing that made it.")
const R2D: seq<int> := U("inputs_digest was derived here from the supplied producer inputs through the one canonical JCS path.")
const R2C: seq<int> := U("inputs_digest was declared by the caller rather than derived, which is the correct route when the producer inputs are private and only their digest is shareable.")
const R2A: seq<int> := U("No inputs_digest was derived or declared, so the subject is not bound to any input set.")
const R3: seq<int> := U("This is a subject-identification result only. It evidences producer pinning, input binding and content integrity. It does NOT evidence that the producer's arithmetic is correct, and it is not a claim that any regulator has accepted the artifact.")
const NOARITH: seq<int> := U("An attested-artifact subject carries no §18 compute proof and no §16/§17 re-execution claim. It evidences producer pinning, input binding and content integrity, never that the producer's arithmetic is correct. This artifact deliberately omits replay_verified rather than setting it false, because no replay was attempted.")
const NOTE: seq<int> := U("Computes the SPEC.md §27.4 attested-artifact subject identifier for the sealed output of a pinned non-OCG producer, on the one canonical hash path: sha256(JCS({tool_ref, inputs_digest, artifact})), three members exhaustively. Digest strings are hashed verbatim as declared and are never rewritten, so a malformed digest is reported rather than silently normalised. This tool identifies a subject so that separately signed §27 approval records can name it; it neither signs anything itself nor asserts that any filing requirement is met.")
const D_MDA: seq<int> := U("The producer is NOT pinned: manifest_digest is the chainless analogue of the SPEC.md §17 kernel_digest and is what makes the producer tamper-evident, not merely its output.")
const D_MAL: seq<int> := U("Expected a \"sha256:\" prefix followed by 64 lowercase hex characters. The value was hashed verbatim as declared and was NOT rewritten.")
const D_CDA: seq<int> := U("Without a content digest the subject identifies no sealed output.")
const D_IDA: seq<int> := U("Supply producer_inputs (the digest is then derived through the one canonical JCS path) or declare inputs_digest directly.")
const D_TIA: seq<int> := U("The producer is unnamed, so the subject cannot be traced back to what produced it.")
const D_TVA: seq<int> := U("Without a producer version the manifest digest cannot be read against a released build.")
const D_ENA: seq<int> := U("entry names which callable of the producer sealed this output.")
const D_CTA: seq<int> := U("The media type of the sealed output is unstated.")
const ALL: seq<Kind> := [MDA, MDM, CDA, CDM, IDA, IDM, TIA, TVA, ENA, CTA]

function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps|
{
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Lookup(ps[1..], key)
}
// pp.key for pp = pp || {}: only an object has the member.
function Field(pp: Opt, key: seq<int>): Opt
{
  if pp.Some? && pp.v.JObj? then Lookup(pp.v.o, key) else None
}
// (pp.k1 is a non-null object ? pp.k1 : {}).k2; an array has no such member.
function Inner(pp: Opt, k1: seq<int>, k2: seq<int>): Opt
{
  var t := Field(pp, k1);
  if t.Some? && t.v.JObj? then Lookup(t.v.o, k2) else None
}

// String.prototype.trim(): white space and line terminators.
predicate IsWs(c: int)
{
  c == 9 || c == 10 || c == 11 || c == 12 || c == 13 || c == 32 || c == 160 || c == 5760 || (8192 <= c <= 8202) || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: seq<int>): seq<int> decreases |s|
{
  if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s
}
function TrimR(s: seq<int>): seq<int> decreases |s|
{
  if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s
}
// strOrNull(v): a text, trimmed, or null when it is not a text or trims to "".
function StrOrNull(x: Opt): MStr
{
  if x.Some? && x.v.JStr? then (var t := TrimR(TrimL(x.v.s)); if |t| == 0 then Null else S(t)) else Null
}

function HexDigit(d: int): int
{
  if d < 10 then 48 + d else 87 + d
}
// b.toString(16).padStart(2, '0') for each byte, joined.
function Hex(bs: seq<int>): seq<int> decreases |bs|
{
  if |bs| == 0 then [] else [HexDigit(bs[0] / 16), HexDigit(bs[0] % 16)] + Hex(bs[1..])
}
predicate AllHex(s: seq<int>) decreases |s|
{
  |s| == 0 || ((48 <= s[0] <= 57 || 97 <= s[0] <= 102) && AllHex(s[1..]))
}
// /^sha256:[0-9a-f]{64}$/
predicate Ref(s: seq<int>)
{
  |s| == 71 && s[..7] == U("sha256:") && AllHex(s[7..])
}

// _utf8Bytes: a high surrogate takes the next unit as its pair whatever it is (a missing one reads as 0).
function Utf8From(s: seq<int>, i: nat): seq<int> decreases |s| - i
{
  if i >= |s| then []
  else
    var c := s[i];
    if c < 128 then [c] + Utf8From(s, i + 1)
    else if c < 2048 then [192 + c / 64, 128 + c % 64] + Utf8From(s, i + 1)
    else if 55296 <= c <= 56319 then
      var c2 := if i + 1 < |s| then s[i + 1] else 0;
      var cp := 65536 + (c % 1024) * 1024 + c2 % 1024;
      [240 + cp / 262144, 128 + (cp / 4096) % 64, 128 + (cp / 64) % 64, 128 + cp % 64] + Utf8From(s, i + 2)
    else [224 + c / 4096, 128 + (c / 64) % 64, 128 + c % 64] + Utf8From(s, i + 1)
}
function Utf8(s: seq<int>): seq<int>
{
  Utf8From(s, 0)
}

// JSON.stringify of a text: the short escapes, \u00xx for other control units, \udxxx for a lone surrogate.
function U4(c: int): seq<int>
{
  [92, 117, HexDigit((c / 4096) % 16), HexDigit((c / 256) % 16), HexDigit((c / 16) % 16), HexDigit(c % 16)]
}
function Esc(s: seq<int>, i: int): seq<int> requires 0 <= i < |s|
{
  var c := s[i];
  if c == 34 then [92, 34]
  else if c == 92 then [92, 92]
  else if c == 8 then [92, 98]
  else if c == 12 then [92, 102]
  else if c == 10 then [92, 110]
  else if c == 13 then [92, 114]
  else if c == 9 then [92, 116]
  else if c < 32 then U4(c)
  else if 55296 <= c <= 56319 && !(i + 1 < |s| && 56320 <= s[i + 1] <= 57343) then U4(c)
  else if 56320 <= c <= 57343 && !(i > 0 && 55296 <= s[i - 1] <= 56319) then U4(c)
  else [c]
}
function QuoteFrom(s: seq<int>, i: nat): seq<int> decreases |s| - i
{
  if i >= |s| then [] else Esc(s, i) + QuoteFrom(s, i + 1)
}
function Quote(s: seq<int>): seq<int>
{
  [34] + QuoteFrom(s, 0) + [34]
}

// Sort order of the canonical object's members: array-index keys ("0" .. "4294967294", no leading zero) first in
// numeric order, then the rest by UTF-16 code units, as Object.keys().sort() and then enumeration order give.
predicate LexLess(a: seq<int>, b: seq<int>) decreases |a|
{
  if |a| == 0 then |b| > 0 else if |b| == 0 then false else if a[0] != b[0] then a[0] < b[0] else LexLess(a[1..], b[1..])
}
predicate AllDigits(k: seq<int>)
{
  forall i :: 0 <= i < |k| ==> 48 <= k[i] <= 57
}
predicate IsIndex(k: seq<int>)
{
  k == [48] || (1 <= |k| <= 10 && 49 <= k[0] <= 57 && AllDigits(k) && (|k| < 10 || LexLess(k, U("4294967295"))))
}
predicate KeyLess(a: seq<int>, b: seq<int>)
{
  if IsIndex(a) && IsIndex(b) then |a| < |b| || (|a| == |b| && LexLess(a, b))
  else if IsIndex(a) then true
  else if IsIndex(b) then false
  else LexLess(a, b)
}
// The tool's text step leaves out one special member name.
function NoProto(ps: seq<(seq<int>, seq<int>)>): seq<(seq<int>, seq<int>)> decreases |ps|
{
  if |ps| == 0 then [] else (if ps[0].0 == U("__proto__") then [] else [ps[0]]) + NoProto(ps[1..])
}
function Join(xs: seq<seq<int>>): seq<int> decreases |xs|
{
  if |xs| == 0 then [] else if |xs| == 1 then xs[0] else xs[0] + [44] + Join(xs[1..])
}
function Members(ps: seq<(seq<int>, seq<int>)>): seq<seq<int>>
{
  seq(|ps|, i requires 0 <= i < |ps| => Quote(ps[i].0) + [58] + ps[i].1)
}
// JSON.stringify(_cgCanon(v)).
function Json(v: J): seq<int> decreases v
{
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(r) => NumText(r)
  case JStr(s) => Quote(s)
  case JArr(a) => [91] + Join(seq(|a|, i requires 0 <= i < |a| => Json(a[i]))) + [93]
  case JObj(o) => [123] + Join(Members(SortPairs(NoProto(seq(|o|, i requires 0 <= i < |o| => (o[i].0, Json(o[i].1)))), KeyLess))) + [125]
}
// "sha256:" + hex of H over the UTF-8 bytes of the canonical JSON text.
function Digest(v: J, H: seq<int> -> seq<int>): seq<int>
{
  U("sha256:") + Hex(H(Utf8(Json(v))))
}
function MJ(m: MStr): J
{
  if m.S? then JStr(m.t) else JNull
}

function Pick(fs: seq<bool>, cs: seq<Kind>): seq<Kind> requires |fs| == |cs| decreases |fs|
{
  if |fs| == 0 then [] else (if fs[0] then [cs[0]] else []) + Pick(fs[1..], cs[1..])
}
function CodeText(k: Kind): seq<int>
{
  match k
  case MDA => U("MANIFEST_DIGEST_ABSENT") case MDM => U("MANIFEST_DIGEST_MALFORMED") case CDA => U("CONTENT_DIGEST_ABSENT")
  case CDM => U("CONTENT_DIGEST_MALFORMED") case IDA => U("INPUTS_DIGEST_ABSENT") case IDM => U("INPUTS_DIGEST_MALFORMED")
  case TIA => U("TOOL_ID_ABSENT") case TVA => U("TOOL_VERSION_ABSENT") case ENA => U("ENTRY_ABSENT") case CTA => U("CONTENT_TYPE_ABSENT")
}
function FieldText(k: Kind): seq<int>
{
  match k
  case MDA => U("tool_ref.manifest_digest") case MDM => U("tool_ref.manifest_digest") case CDA => U("artifact.content_digest")
  case CDM => U("artifact.content_digest") case IDA => U("inputs_digest") case IDM => U("inputs_digest")
  case TIA => U("tool_ref.tool_id") case TVA => U("tool_ref.tool_version") case ENA => U("tool_ref.entry") case CTA => U("artifact.content_type")
}
function DetailText(k: Kind): seq<int>
{
  match k
  case MDA => D_MDA case MDM => D_MAL case CDA => D_CDA case CDM => D_MAL case IDA => D_IDA case IDM => D_MAL
  case TIA => D_TIA case TVA => D_TVA case ENA => D_ENA case CTA => D_CTA
}
function Malformed(m: MStr): bool
{
  m.S? && !Ref(m.t)
}

opaque function Compute(pp: Opt, H: seq<int> -> seq<int>): Out
{
  var tid := StrOrNull(Inner(pp, U("tool_ref"), U("tool_id")));
  var tv := StrOrNull(Inner(pp, U("tool_ref"), U("tool_version")));
  var en := StrOrNull(Inner(pp, U("tool_ref"), U("entry")));
  var md := StrOrNull(Inner(pp, U("tool_ref"), U("manifest_digest")));
  var ct := StrOrNull(Inner(pp, U("artifact"), U("content_type")));
  var cd := StrOrNull(Inner(pp, U("artifact"), U("content_digest")));
  var pi := Field(pp, U("producer_inputs"));
  var hasIn := pi.Some? && pi.v != JNull;
  var idg := if hasIn then S(Digest(pi.v, H)) else StrOrNull(Field(pp, U("inputs_digest")));
  var src := if hasIn then U("derived") else if idg.S? then U("declared") else U("absent");
  var pre := JObj([(U("tool_ref"), JObj([(U("tool_id"), MJ(tid)), (U("tool_version"), MJ(tv)), (U("entry"), MJ(en)), (U("manifest_digest"), MJ(md))])),
                   (U("inputs_digest"), MJ(idg)), (U("artifact"), JObj([(U("content_type"), MJ(ct)), (U("content_digest"), MJ(cd))]))]);
  var flags := [md.Null?, Malformed(md), cd.Null?, Malformed(cd), idg.Null?, Malformed(idg), tid.Null?, tv.Null?, en.Null?, ct.Null?];
  var kinds := Pick(flags, ALL);
  var pinned := md.S? && Ref(md.t);
  Out(Digest(pre, H), tid, tv, en, md, idg, ct, cd, 3, src, pinned, |kinds| == 0, kinds,
      seq(|kinds|, i requires 0 <= i < |kinds| => (CodeText(kinds[i]), FieldText(kinds[i]), DetailText(kinds[i]))),
      [R0, if pinned then R1P else R1U, if hasIn then R2D else if idg.S? then R2C else R2A, R3], NOARITH, NOTE)
}

lemma G1(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); o.tool_id == STN(SG(pp, U("tool_ref"), U("tool_id"))) && o.tool_version == STN(SG(pp, U("tool_ref"), U("tool_version"))) && o.entry == STN(SG(pp, U("tool_ref"), U("entry"))) && o.manifest == STN(SG(pp, U("tool_ref"), U("manifest_digest")))
  ensures var o := Compute(pp, H); o.content_type == STN(SG(pp, U("artifact"), U("content_type"))) && o.content_digest == STN(SG(pp, U("artifact"), U("content_digest")))
  ensures var o := Compute(pp, H); !SHas(pp) ==> o.inputs_digest == STN(SF(pp, U("inputs_digest")))
  ensures var o := Compute(pp, H); o.source == (if SHas(pp) then U("derived") else if o.inputs_digest.S? then U("declared") else U("absent"))
  ensures var o := Compute(pp, H); o.pinned <==> o.manifest.S? && SRef(o.manifest.t)
  ensures var o := Compute(pp, H); o.complete <==> |o.findings| == 0
  ensures var o := Compute(pp, H); |o.findings| == |o.kinds| && forall k :: 0 <= k < |o.kinds| ==> o.findings[k] == (SCode(o.kinds[k]), SField(o.kinds[k]), SDetail(o.kinds[k]))
  ensures var o := Compute(pp, H); o.rationale == [R0, if o.pinned then R1P else R1U, if o.source == U("derived") then R2D else if o.source == U("declared") then R2C else R2A, R3]
  ensures var o := Compute(pp, H); o.no_arith == NOARITH && o.note == NOTE
{
  reveal Compute(), SHas();
  InnerEq(pp, U("tool_ref"), U("tool_id")); InnerEq(pp, U("tool_ref"), U("tool_version")); InnerEq(pp, U("tool_ref"), U("entry")); InnerEq(pp, U("tool_ref"), U("manifest_digest"));
  InnerEq(pp, U("artifact"), U("content_type")); InnerEq(pp, U("artifact"), U("content_digest"));
  STNEq(Inner(pp, U("tool_ref"), U("tool_id"))); STNEq(Inner(pp, U("tool_ref"), U("tool_version"))); STNEq(Inner(pp, U("tool_ref"), U("entry"))); STNEq(Inner(pp, U("tool_ref"), U("manifest_digest")));
  STNEq(Inner(pp, U("artifact"), U("content_type"))); STNEq(Inner(pp, U("artifact"), U("content_digest")));
  FieldEq(pp, U("producer_inputs")); FieldEq(pp, U("inputs_digest")); STNEq(Field(pp, U("inputs_digest")));
  var o := Compute(pp, H);
  if o.manifest.S? { RefEq(o.manifest.t); }
  forall k | 0 <= k < |o.kinds| ensures o.findings[k] == (SCode(o.kinds[k]), SField(o.kinds[k]), SDetail(o.kinds[k])) { TextsEq(o.kinds[k]); }
  assert |U("derived")| == 7 && |U("declared")| == 8 && |U("absent")| == 6;
}

lemma G2(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); SHas(pp) ==> o.inputs_digest == S(U("sha256:") + SHx(H(SU8(SJ(SPI(pp))))))
  ensures var o := Compute(pp, H); o.count == |SPreM(o)| && o.subject_hash == U("sha256:") + SHx(H(SU8(SJ(JObj(SPreM(o))))))
{
  reveal Compute(), SHas(), SPI(), SPreM();
  FieldEq(pp, U("producer_inputs"));
  var pi := Field(pp, U("producer_inputs"));
  if pi.Some? && pi.v != JNull { DigestEq(pi.v, H); }
  var o := Compute(pp, H);
  MJSM(o.tool_id); MJSM(o.tool_version); MJSM(o.entry); MJSM(o.manifest); MJSM(o.inputs_digest); MJSM(o.content_type); MJSM(o.content_digest);
  DigestEq(JObj(SPreM(o)), H);
}

lemma G3(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); forall i, j :: 0 <= i < j < |o.kinds| ==> SRank(o.kinds[i]) < SRank(o.kinds[j])
  ensures var o := Compute(pp, H); (MDA in o.kinds <==> o.manifest.Null?) && (MDM in o.kinds <==> o.manifest.S? && !SRef(o.manifest.t))
  ensures var o := Compute(pp, H); (CDA in o.kinds <==> o.content_digest.Null?) && (CDM in o.kinds <==> o.content_digest.S? && !SRef(o.content_digest.t))
  ensures var o := Compute(pp, H); (IDA in o.kinds <==> o.inputs_digest.Null?) && (IDM in o.kinds <==> o.inputs_digest.S? && !SRef(o.inputs_digest.t))
  ensures var o := Compute(pp, H); (TIA in o.kinds <==> o.tool_id.Null?) && (TVA in o.kinds <==> o.tool_version.Null?) && (ENA in o.kinds <==> o.entry.Null?) && (CTA in o.kinds <==> o.content_type.Null?)
{
  AllRank();
  KindsShape(pp, H);
  var o := Compute(pp, H);
  var fl := [o.manifest.Null?, Malformed(o.manifest), o.content_digest.Null?, Malformed(o.content_digest), o.inputs_digest.Null?, Malformed(o.inputs_digest),
             o.tool_id.Null?, o.tool_version.Null?, o.entry.Null?, o.content_type.Null?];
  PickRank(fl, ALL);
  if o.manifest.S? { RefEq(o.manifest.t); }
  if o.content_digest.S? { RefEq(o.content_digest.t); }
  if o.inputs_digest.S? { RefEq(o.inputs_digest.t); }
  PickAt(fl, ALL, 0); PickAt(fl, ALL, 1); PickAt(fl, ALL, 2); PickAt(fl, ALL, 3); PickAt(fl, ALL, 4);
  PickAt(fl, ALL, 5); PickAt(fl, ALL, 6); PickAt(fl, ALL, 7); PickAt(fl, ALL, 8); PickAt(fl, ALL, 9);
  assert ALL[0] == MDA && ALL[1] == MDM && ALL[2] == CDA && ALL[3] == CDM && ALL[4] == IDA && ALL[5] == IDM && ALL[6] == TIA && ALL[7] == TVA && ALL[8] == ENA && ALL[9] == CTA;
}

lemma G4(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); SHas(pp) && SB32(H(SU8(SJ(SPI(pp))))) ==> o.inputs_digest.S? && SRef(o.inputs_digest.t)
  ensures var o := Compute(pp, H); SB32(H(SU8(SJ(JObj(SPreM(o)))))) ==> SRef(o.subject_hash)
{
  G2(pp, H);
  var o := Compute(pp, H);
  if SHas(pp) && SB32(H(SU8(SJ(SPI(pp))))) { HexRef(H(SU8(SJ(SPI(pp))))); }
  if SB32(H(SU8(SJ(JObj(SPreM(o)))))) { HexRef(H(SU8(SJ(JObj(SPreM(o)))))); }
}

lemma PickAt(fs: seq<bool>, cs: seq<Kind>, n: int) requires |fs| == |cs| && 0 <= n < |cs| && forall i :: 0 <= i < |cs| ==> SRank(cs[i]) == i
  ensures cs[n] in Pick(fs, cs) <==> fs[n]
{
  PickMem(fs, cs, cs[n]);
  if cs[n] in Pick(fs, cs) { var j :| 0 <= j < |cs| && fs[j] && cs[j] == cs[n]; assert SRank(cs[j]) == j; }
}

lemma KindsShape(pp: Opt, H: seq<int> -> seq<int>)
  ensures var o := Compute(pp, H); o.kinds == Pick([o.manifest.Null?, Malformed(o.manifest), o.content_digest.Null?, Malformed(o.content_digest), o.inputs_digest.Null?, Malformed(o.inputs_digest), o.tool_id.Null?, o.tool_version.Null?, o.entry.Null?, o.content_type.Null?], ALL)
{
  reveal Compute();
}

lemma MJSM(m: MStr) ensures MJ(m) == SM(m)
{
}

method TwinCompute(pp: Opt, H: seq<int> -> seq<int>) returns (o: Out)
  ensures o.tool_id == STN(SG(pp, U("tool_ref"), U("tool_id"))) && o.tool_version == STN(SG(pp, U("tool_ref"), U("tool_version"))) && o.entry == STN(SG(pp, U("tool_ref"), U("entry"))) && o.manifest == STN(SG(pp, U("tool_ref"), U("manifest_digest")))
  ensures o.content_type == STN(SG(pp, U("artifact"), U("content_type"))) && o.content_digest == STN(SG(pp, U("artifact"), U("content_digest")))
  ensures SHas(pp) ==> o.inputs_digest == S(U("sha256:") + SHx(H(SU8(SJ(SPI(pp))))))
  ensures !SHas(pp) ==> o.inputs_digest == STN(SF(pp, U("inputs_digest")))
  ensures o.source == (if SHas(pp) then U("derived") else if o.inputs_digest.S? then U("declared") else U("absent"))
  ensures o.count == |SPreM(o)| && o.subject_hash == U("sha256:") + SHx(H(SU8(SJ(JObj(SPreM(o))))))
  ensures o.pinned <==> o.manifest.S? && SRef(o.manifest.t)
  ensures o.complete <==> |o.findings| == 0
  ensures forall i, j :: 0 <= i < j < |o.kinds| ==> SRank(o.kinds[i]) < SRank(o.kinds[j])
  ensures (MDA in o.kinds <==> o.manifest.Null?) && (MDM in o.kinds <==> o.manifest.S? && !SRef(o.manifest.t))
  ensures (CDA in o.kinds <==> o.content_digest.Null?) && (CDM in o.kinds <==> o.content_digest.S? && !SRef(o.content_digest.t))
  ensures (IDA in o.kinds <==> o.inputs_digest.Null?) && (IDM in o.kinds <==> o.inputs_digest.S? && !SRef(o.inputs_digest.t))
  ensures (TIA in o.kinds <==> o.tool_id.Null?) && (TVA in o.kinds <==> o.tool_version.Null?) && (ENA in o.kinds <==> o.entry.Null?) && (CTA in o.kinds <==> o.content_type.Null?)
  ensures |o.findings| == |o.kinds| && forall k :: 0 <= k < |o.kinds| ==> o.findings[k] == (SCode(o.kinds[k]), SField(o.kinds[k]), SDetail(o.kinds[k]))
  ensures o.rationale == [R0, if o.pinned then R1P else R1U, if o.source == U("derived") then R2D else if o.source == U("declared") then R2C else R2A, R3]
  ensures o.no_arith == NOARITH && o.note == NOTE
  ensures SHas(pp) && SB32(H(SU8(SJ(SPI(pp))))) ==> o.inputs_digest.S? && SRef(o.inputs_digest.t)
  ensures SB32(H(SU8(SJ(JObj(SPreM(o)))))) ==> SRef(o.subject_hash)
{
  o := Compute(pp, H);
  G1(pp, H);
  G2(pp, H);
  G3(pp, H);
  G4(pp, H);
}

method TwinComputeFull(pp: Opt, H: seq<int> -> seq<int>) returns (o: Out)
{
  o := TwinCompute(pp, H);
}

method AssertSpec(pp: Opt, H: seq<int> -> seq<int>)
{
  var o := TwinCompute(pp, H);
  assert o.tool_id == STN(SG(pp, U("tool_ref"), U("tool_id"))) && o.tool_version == STN(SG(pp, U("tool_ref"), U("tool_version"))) && o.entry == STN(SG(pp, U("tool_ref"), U("entry"))) && o.manifest == STN(SG(pp, U("tool_ref"), U("manifest_digest")));
  assert o.content_type == STN(SG(pp, U("artifact"), U("content_type"))) && o.content_digest == STN(SG(pp, U("artifact"), U("content_digest")));
  assert SHas(pp) ==> o.inputs_digest == S(U("sha256:") + SHx(H(SU8(SJ(SPI(pp))))));
  assert !SHas(pp) ==> o.inputs_digest == STN(SF(pp, U("inputs_digest")));
  assert o.source == (if SHas(pp) then U("derived") else if o.inputs_digest.S? then U("declared") else U("absent"));
  assert o.count == |SPreM(o)| && o.subject_hash == U("sha256:") + SHx(H(SU8(SJ(JObj(SPreM(o))))));
  assert o.pinned <==> o.manifest.S? && SRef(o.manifest.t);
  assert o.complete <==> |o.findings| == 0;
  assert forall i, j :: 0 <= i < j < |o.kinds| ==> SRank(o.kinds[i]) < SRank(o.kinds[j]);
  assert (MDA in o.kinds <==> o.manifest.Null?) && (MDM in o.kinds <==> o.manifest.S? && !SRef(o.manifest.t));
  assert (CDA in o.kinds <==> o.content_digest.Null?) && (CDM in o.kinds <==> o.content_digest.S? && !SRef(o.content_digest.t));
  assert (IDA in o.kinds <==> o.inputs_digest.Null?) && (IDM in o.kinds <==> o.inputs_digest.S? && !SRef(o.inputs_digest.t));
  assert (TIA in o.kinds <==> o.tool_id.Null?) && (TVA in o.kinds <==> o.tool_version.Null?) && (ENA in o.kinds <==> o.entry.Null?) && (CTA in o.kinds <==> o.content_type.Null?);
  assert |o.findings| == |o.kinds| && forall k :: 0 <= k < |o.kinds| ==> o.findings[k] == (SCode(o.kinds[k]), SField(o.kinds[k]), SDetail(o.kinds[k]));
  assert o.rationale == [R0, if o.pinned then R1P else R1U, if o.source == U("derived") then R2D else if o.source == U("declared") then R2C else R2A, R3];
  assert o.no_arith == NOARITH && o.note == NOTE;
  assert SHas(pp) && SB32(H(SU8(SJ(SPI(pp))))) ==> o.inputs_digest.S? && SRef(o.inputs_digest.t);
  assert SB32(H(SU8(SJ(JObj(SPreM(o)))))) ==> SRef(o.subject_hash);
}

// ---- Shared helpers (used by the model and by the clauses alike). ----

// A stable insertion sort of members by key under the order `less`.
function Insert(x: (seq<int>, seq<int>), ys: seq<(seq<int>, seq<int>)>, less: (seq<int>, seq<int>) -> bool): seq<(seq<int>, seq<int>)> decreases |ys|
{
  if |ys| == 0 then [x] else if less(ys[0].0, x.0) then [ys[0]] + Insert(x, ys[1..], less) else [x] + ys
}
function SortPairs(ps: seq<(seq<int>, seq<int>)>, less: (seq<int>, seq<int>) -> bool): seq<(seq<int>, seq<int>)> decreases |ps|
{
  if |ps| == 0 then [] else Insert(ps[0], SortPairs(ps[1..], less), less)
}

// Number::toString for a finite double x given exactly: the shortest decimal that rounds back to x (closest, then even),
// written as JavaScript writes it (plain up to 21 digits, "0.000001" down to 1e-6, else exponent form).
function Pw(b: real, n: nat): real decreases n
{
  if n == 0 then 1.0 else if n % 2 == 0 then (var h := Pw(b, n / 2); h * h) else b * Pw(b, n - 1)
}
function Inv(x: real): real
{
  if x == 0.0 then 0.0 else 1.0 / x
}
function PB(b: real, e: int): real
{
  if e >= 0 then Pw(b, e) else Inv(Pw(b, -e))
}
// The e with b^e <= x < b^(e+1), searched in [lo, hi).
function BS(x: real, b: real, lo: int, hi: int): int decreases hi - lo
{
  if hi - lo <= 1 then lo else (var m := (lo + hi) / 2; if PB(b, m) <= x then BS(x, b, m, hi) else BS(x, b, lo, m))
}
function DecStr(n: nat): seq<int> ensures |DecStr(n)| >= 1 decreases n
{
  if n < 10 then [48 + n] else DecStr(n / 10) + [48 + n % 10]
}
function Zeros(n: int): seq<int>
{
  seq(if n > 0 then n else 0, _ => 48)
}
predicate InI(v: real, lo: real, hi: real, even: bool)
{
  (lo < v && v < hi) || (even && (v == lo || v == hi))
}
// (s, n): the fewest digits s with s * 10^(n - digits) inside the rounding interval of x, where 10^t <= x < 10^(t+1).
function Shortest(x: real, lo: real, hi: real, even: bool, t: int, k: nat): (int, int) decreases 18 - k
{
  if k >= 18 then (0, 0)
  else
    var step := PB(10.0, t + 1 - k);
    var sl := (x * Inv(step)).Floor;
    var vlo := sl as real * step;
    var vhi := (sl + 1) as real * step;
    var inLo := InI(vlo, lo, hi, even);
    var inHi := InI(vhi, lo, hi, even);
    if !inLo && !inHi then Shortest(x, lo, hi, even, t, k + 1)
    else if inHi && (!inLo || vhi - x < x - vlo || (vhi - x == x - vlo && (sl + 1) % 2 == 0)) then
      (if (sl + 1) as real == Pw(10.0, k) then (1, t + 2) else (sl + 1, t + 1))
    else (sl, t + 1)
}
function Format(ds: seq<int>, n: int): seq<int>
{
  var k := |ds|;
  if k <= n <= 21 then ds + Zeros(n - k)
  else if 0 < n <= 21 then ds[..n] + [46] + ds[n..]
  else if -6 < n <= 0 then [48, 46] + Zeros(-n) + ds
  else
    var e := n - 1;
    var es := (if e >= 0 then [43] else [45]) + DecStr(if e >= 0 then e else -e);
    if k <= 1 then ds + [101] + es else ds[..1] + [46] + ds[1..] + [101] + es
}
function NumPos(x: real): seq<int> requires x > 0.0
{
  var e2 := BS(x, 2.0, -1100, 1100);
  var q := if e2 - 52 > -1074 then e2 - 52 else -1074;
  var ulp := PB(2.0, q);
  var lowgap := if x == PB(2.0, e2) && e2 > -1022 then ulp / 2.0 else ulp;
  var even := (x * Inv(ulp)).Floor % 2 == 0;
  var t := BS(x, 10.0, -400, 400);
  var sn := Shortest(x, x - lowgap / 2.0, x + ulp / 2.0, even, t, 1);
  Format(DecStr(if sn.0 >= 0 then sn.0 else 0), sn.1)
}
function NumText(r: real): seq<int>
{
  if r == 0.0 then [48] else if r < 0.0 then [45] + NumPos(-r) else NumPos(r)
}

// ---- Specification helpers, written separately from the model. ----

opaque function SFind(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps|
{
  if ps == [] then None else if ps[0].0 != key then SFind(ps[1..], key) else Some(ps[0].1)
}
opaque function SF(pp: Opt, key: seq<int>): Opt { match pp case None => None case Some(v) => if v.JObj? then SFind(v.o, key) else None }
opaque function SG(pp: Opt, k1: seq<int>, k2: seq<int>): Opt { var t := SF(pp, k1); if t.None? || !t.v.JObj? then None else SFind(t.v.o, k2) }
opaque predicate SHas(pp: Opt) { SF(pp, U("producer_inputs")).Some? && SF(pp, U("producer_inputs")).v != JNull }
// The producer_inputs value (null when absent).
opaque function SPI(pp: Opt): J { if SF(pp, U("producer_inputs")).Some? then SF(pp, U("producer_inputs")).v else JNull }
predicate SW(c: int) { c in {9, 10, 11, 12, 13, 32, 160, 5760, 8232, 8233, 8239, 8287, 12288, 65279} || (8192 <= c && c <= 8202) }
function SL(s: seq<int>): seq<int> decreases |s| { if s == [] || !SW(s[0]) then s else SL(s[1..]) }
function SR(s: seq<int>): seq<int> decreases |s| { if s == [] || !SW(s[|s| - 1]) then s else SR(s[..|s| - 1]) }
opaque function STN(x: Opt): MStr { match x case None => Null case Some(v) => if v.JStr? && SR(SL(v.s)) != [] then S(SR(SL(v.s))) else Null }
function SHD(d: int): int { if d < 10 then '0' as int + d else 'a' as int + (d - 10) }
opaque function SHx(bs: seq<int>): seq<int> decreases |bs| { if bs == [] then [] else [SHD(bs[0] / 16), SHD(bs[0] % 16)] + SHx(bs[1..]) }
opaque predicate SRef(s: seq<int>) { |s| == 71 && s[..7] == U("sha256:") && forall i :: 7 <= i < 71 ==> ('0' as int <= s[i] <= '9' as int || 'a' as int <= s[i] <= 'f' as int) }
opaque predicate SB32(b: seq<int>) { |b| == 32 && forall i :: 0 <= i < 32 ==> 0 <= b[i] < 256 }
function SEnc(cp: int): seq<int>
{
  if cp < 0x80 then [cp] else if cp < 0x800 then [0xC0 + cp / 0x40, 0x80 + cp % 0x40]
  else [0xE0 + cp / 0x1000, 0x80 + (cp / 0x40) % 0x40, 0x80 + cp % 0x40]
}
function SEnc4(cp: int): seq<int> { [0xF0 + cp / 0x40000, 0x80 + (cp / 0x1000) % 0x40, 0x80 + (cp / 0x40) % 0x40, 0x80 + cp % 0x40] }
// UTF-8 as the kernel writes it: a high surrogate is joined with whatever unit follows (0 at the end).
opaque function SU8(s: seq<int>): seq<int> decreases |s|
{
  if s == [] then []
  else if 0xD800 <= s[0] < 0xDC00 then SEnc4(0x10000 + (s[0] - 0xD800) * 0x400 + (if |s| > 1 then s[1] else 0) % 0x400) + (if |s| > 1 then SU8(s[2..]) else [])
  else SEnc(s[0]) + SU8(s[1..])
}
predicate SHi(c: int) { 0xD800 <= c && c < 0xDC00 }
predicate SLo(c: int) { 0xDC00 <= c && c < 0xE000 }
function SH4(c: int): seq<int> { [SHD((c / 0x1000) % 16), SHD((c / 0x100) % 16), SHD((c / 0x10) % 16), SHD(c % 16)] }
function SE(s: seq<int>, i: int): seq<int> requires 0 <= i < |s|
{
  var short := map[34 := 34, 92 := 92, 8 := 98, 12 := 102, 10 := 110, 13 := 114, 9 := 116];
  var c := s[i];
  if c in short then [92, short[c]]
  else if c < 32 || (SHi(c) && !(i + 1 < |s| && SLo(s[i + 1]))) || (SLo(c) && !(i > 0 && SHi(s[i - 1]))) then [92, 117] + SH4(c)
  else [c]
}
function SQB(s: seq<int>, n: int): seq<int> requires 0 <= n <= |s| decreases n { if n == 0 then [] else SQB(s, n - 1) + SE(s, n - 1) }
function SQ(s: seq<int>): seq<int> { U("\"") + SQB(s, |s|) + U("\"") }
predicate SLt(a: seq<int>, b: seq<int>) decreases |a| { |b| > 0 && (|a| == 0 || a[0] < b[0] || (a[0] == b[0] && SLt(a[1..], b[1..]))) }
predicate SIdx(k: seq<int>)
{
  (|k| == 1 && k[0] == '0' as int) || (1 <= |k| <= 10 && k[0] != '0' as int && (forall i :: 0 <= i < |k| ==> '0' as int <= k[i] <= '9' as int) && (|k| == 10 ==> SLt(k, U("4294967295"))))
}
predicate SKeyLess(a: seq<int>, b: seq<int>)
{
  (SIdx(a) && !SIdx(b)) || (SIdx(a) && SIdx(b) && (|a| < |b| || (|a| == |b| && SLt(a, b)))) || (!SIdx(a) && !SIdx(b) && SLt(a, b))
}
function SDrop(ps: seq<(seq<int>, seq<int>)>): seq<(seq<int>, seq<int>)> decreases |ps| { if ps == [] then [] else if ps[0].0 == U("__proto__") then SDrop(ps[1..]) else [ps[0]] + SDrop(ps[1..]) }
function SJoin(xs: seq<seq<int>>): seq<int> decreases |xs| { if xs == [] then [] else xs[0] + (if |xs| > 1 then U(",") + SJoin(xs[1..]) else []) }
// The canonical JSON text: sorted members, as JSON.stringify(_cgCanon(v)) writes it.
opaque function SJ(v: J): seq<int> decreases v
{
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(r) => NumText(r)
  case JStr(s) => SQ(s)
  case JArr(a) => U("[") + SJoin(seq(|a|, i requires 0 <= i < |a| => SJ(a[i]))) + U("]")
  case JObj(o) =>
    var ps := SortPairs(SDrop(seq(|o|, i requires 0 <= i < |o| => (o[i].0, SJ(o[i].1)))), SKeyLess);
    U("{") + SJoin(seq(|ps|, i requires 0 <= i < |ps| => SQ(ps[i].0) + U(":") + ps[i].1)) + U("}")
}
function SM(m: MStr): J { match m case Null => JNull case S(t) => JStr(t) }
// The preimage the clauses expect: exactly three members, built from the output's own fields.
opaque function SPreM(o: Out): seq<(seq<int>, J)>
{
  ([(U("tool_ref"), JObj([(U("tool_id"), SM(o.tool_id)), (U("tool_version"), SM(o.tool_version)), (U("entry"), SM(o.entry)), (U("manifest_digest"), SM(o.manifest))])),
        (U("inputs_digest"), SM(o.inputs_digest)), (U("artifact"), JObj([(U("content_type"), SM(o.content_type)), (U("content_digest"), SM(o.content_digest))]))])
}
opaque function SRank(k: Kind): int
{
  match k case MDA => 0 case MDM => 1 case CDA => 2 case CDM => 3 case IDA => 4 case IDM => 5 case TIA => 6 case TVA => 7 case ENA => 8 case CTA => 9
}
opaque function SCode(k: Kind): seq<int>
{
  match k
  case MDA => U("MANIFEST_DIGEST_ABSENT") case MDM => U("MANIFEST_DIGEST_MALFORMED") case CDA => U("CONTENT_DIGEST_ABSENT")
  case CDM => U("CONTENT_DIGEST_MALFORMED") case IDA => U("INPUTS_DIGEST_ABSENT") case IDM => U("INPUTS_DIGEST_MALFORMED")
  case TIA => U("TOOL_ID_ABSENT") case TVA => U("TOOL_VERSION_ABSENT") case ENA => U("ENTRY_ABSENT") case CTA => U("CONTENT_TYPE_ABSENT")
}
opaque function SField(k: Kind): seq<int>
{
  match k
  case MDA => U("tool_ref.manifest_digest") case MDM => U("tool_ref.manifest_digest") case CDA => U("artifact.content_digest")
  case CDM => U("artifact.content_digest") case IDA => U("inputs_digest") case IDM => U("inputs_digest")
  case TIA => U("tool_ref.tool_id") case TVA => U("tool_ref.tool_version") case ENA => U("tool_ref.entry") case CTA => U("artifact.content_type")
}
opaque function SDetail(k: Kind): seq<int>
{
  match k
  case MDA => D_MDA case MDM => D_MAL case CDA => D_CDA case CDM => D_MAL case IDA => D_IDA case IDM => D_MAL
  case TIA => D_TIA case TVA => D_TVA case ENA => D_ENA case CTA => D_CTA
}

// ---- Lemmas: the model's functions agree with the specification helpers. ----

lemma LookEq(ps: seq<(seq<int>, J)>, key: seq<int>) ensures Lookup(ps, key) == SFind(ps, key) decreases |ps|
{
  reveal SFind();
  if |ps| > 0 { LookEq(ps[1..], key); }
}
lemma FieldEq(pp: Opt, key: seq<int>) ensures Field(pp, key) == SF(pp, key)
{
  reveal SF();
  if pp.Some? && pp.v.JObj? { LookEq(pp.v.o, key); }
}
lemma InnerEq(pp: Opt, k1: seq<int>, k2: seq<int>) ensures Inner(pp, k1, k2) == SG(pp, k1, k2)
{
  reveal SG();
  FieldEq(pp, k1);
  var t := Field(pp, k1);
  if t.Some? && t.v.JObj? { LookEq(t.v.o, k2); }
}
lemma TLEq(s: seq<int>) ensures TrimL(s) == SL(s) decreases |s|
{
  if |s| > 0 { assert IsWs(s[0]) == SW(s[0]); TLEq(s[1..]); }
}
lemma TREq(s: seq<int>) ensures TrimR(s) == SR(s) decreases |s|
{
  if |s| > 0 { assert IsWs(s[|s| - 1]) == SW(s[|s| - 1]); TREq(s[..|s| - 1]); }
}
lemma STNEq(x: Opt) ensures StrOrNull(x) == STN(x)
{
  reveal STN();
  if x.Some? && x.v.JStr? { TLEq(x.v.s); TREq(TrimL(x.v.s)); }
}
lemma HexEq(bs: seq<int>) ensures Hex(bs) == SHx(bs) decreases |bs|
{
  reveal SHx();
  if |bs| > 0 { HexEq(bs[1..]); }
}
lemma AllHexEq(s: seq<int>) ensures AllHex(s) <==> forall i :: 0 <= i < |s| ==> (48 <= s[i] <= 57 || 97 <= s[i] <= 102) decreases |s|
{
  if |s| > 0 { AllHexEq(s[1..]); assert forall i :: 1 <= i < |s| ==> s[i] == s[1..][i - 1]; }
}
lemma RefEq(s: seq<int>) ensures Ref(s) == SRef(s)
{
  reveal SRef();
  if |s| == 71 { AllHexEq(s[7..]); assert forall i :: 7 <= i < 71 ==> s[i] == s[7..][i - 7]; }
}
lemma Utf8Eq(s: seq<int>, i: nat) requires i <= |s| ensures Utf8From(s, i) == SU8(s[i..]) decreases |s| - i
{
  reveal SU8();
  if i < |s| {
    var c := s[i];
    assert s[i..][0] == c;
    if 55296 <= c <= 56319 {
      assert c % 1024 == c - 55296;
      if i + 1 < |s| { assert s[i..][1] == s[i + 1]; Utf8Eq(s, i + 2); assert s[i..][2..] == s[i + 2..]; }
    } else { Utf8Eq(s, i + 1); assert s[i..][1..] == s[i + 1..]; }
  }
}
lemma EscEq(s: seq<int>, i: int) requires 0 <= i < |s| ensures Esc(s, i) == SE(s, i)
{
}
lemma QEq(s: seq<int>, n: int) requires 0 <= n <= |s| ensures SQB(s, n) + QuoteFrom(s, n) == QuoteFrom(s, 0) decreases n
{
  if n > 0 { QEq(s, n - 1); EscEq(s, n - 1); }
}
lemma QuoteEq(s: seq<int>) ensures Quote(s) == SQ(s)
{
  QEq(s, |s|);
  assert U("\"") == [34];
}
lemma LexEq(a: seq<int>, b: seq<int>) ensures LexLess(a, b) == SLt(a, b) decreases |a|
{
  if |a| > 0 && |b| > 0 { LexEq(a[1..], b[1..]); }
}
lemma KeyEq(a: seq<int>, b: seq<int>) ensures KeyLess(a, b) == SKeyLess(a, b)
{
  LexEq(a, U("4294967295"));
  LexEq(b, U("4294967295"));
  LexEq(a, b);
  assert IsIndex(a) == SIdx(a);
  assert IsIndex(b) == SIdx(b);
}
lemma InsEq(x: (seq<int>, seq<int>), ys: seq<(seq<int>, seq<int>)>, f: (seq<int>, seq<int>) -> bool, g: (seq<int>, seq<int>) -> bool)
  requires forall a, b :: f(a, b) == g(a, b) ensures Insert(x, ys, f) == Insert(x, ys, g) decreases |ys|
{
  if |ys| > 0 { InsEq(x, ys[1..], f, g); }
}
lemma SortEq(ps: seq<(seq<int>, seq<int>)>, f: (seq<int>, seq<int>) -> bool, g: (seq<int>, seq<int>) -> bool)
  requires forall a, b :: f(a, b) == g(a, b) ensures SortPairs(ps, f) == SortPairs(ps, g) decreases |ps|
{
  if |ps| > 0 { SortEq(ps[1..], f, g); InsEq(ps[0], SortPairs(ps[1..], f), f, g); }
}
lemma DropEq(ps: seq<(seq<int>, seq<int>)>) ensures NoProto(ps) == SDrop(ps) decreases |ps|
{
  if |ps| > 0 { DropEq(ps[1..]); }
}
lemma JoinEq(xs: seq<seq<int>>) ensures Join(xs) == SJoin(xs) decreases |xs|
{
  assert U(",") == [44];
  if |xs| > 1 { JoinEq(xs[1..]); }
}
lemma JsonEq(v: J) ensures Json(v) == SJ(v) decreases v
{
  reveal SJ();
  match v
  case JNull =>
  case JBool(b) =>
  case JNum(r) =>
  case JStr(s) => QuoteEq(s);
  case JArr(a) =>
    var xs := seq(|a|, i requires 0 <= i < |a| => Json(a[i]));
    var ys := seq(|a|, i requires 0 <= i < |a| => SJ(a[i]));
    forall i | 0 <= i < |a| ensures xs[i] == ys[i] { JsonEq(a[i]); }
    assert xs == ys;
    JoinEq(xs);
    assert U("[") == [91] && U("]") == [93];
  case JObj(o) =>
    var xs := seq(|o|, i requires 0 <= i < |o| => (o[i].0, Json(o[i].1)));
    var ys := seq(|o|, i requires 0 <= i < |o| => (o[i].0, SJ(o[i].1)));
    forall i | 0 <= i < |o| ensures xs[i] == ys[i] { JsonEq(o[i].1); }
    assert xs == ys;
    DropEq(xs);
    forall a, b ensures KeyLess(a, b) == SKeyLess(a, b) { KeyEq(a, b); }
    SortEq(SDrop(xs), KeyLess, SKeyLess);
    var ps := SortPairs(SDrop(xs), SKeyLess);
    var ms := Members(ps);
    var ns := seq(|ps|, i requires 0 <= i < |ps| => SQ(ps[i].0) + U(":") + ps[i].1);
    assert U(":") == [58];
    forall i | 0 <= i < |ps| ensures ms[i] == ns[i] { QuoteEq(ps[i].0); }
    assert ms == ns;
    JoinEq(ms);
    assert U("{") == [123] && U("}") == [125];
}
lemma DigestEq(v: J, H: seq<int> -> seq<int>) ensures Digest(v, H) == U("sha256:") + SHx(H(SU8(SJ(v))))
{
  JsonEq(v);
  Utf8Eq(Json(v), 0);
  assert Json(v)[0..] == Json(v);
  HexEq(H(Utf8(Json(v))));
}
lemma PickMem(fs: seq<bool>, cs: seq<Kind>, x: Kind) requires |fs| == |cs|
  ensures x in Pick(fs, cs) <==> exists j :: 0 <= j < |cs| && fs[j] && cs[j] == x decreases |fs|
{
  if |fs| > 0 {
    PickMem(fs[1..], cs[1..], x);
    if x in Pick(fs[1..], cs[1..]) { var j :| 0 <= j < |cs| - 1 && fs[1..][j] && cs[1..][j] == x; assert fs[j + 1] && cs[j + 1] == x; }
    if exists j :: 0 <= j < |cs| && fs[j] && cs[j] == x {
      var j :| 0 <= j < |cs| && fs[j] && cs[j] == x;
      if j > 0 { assert fs[1..][j - 1] && cs[1..][j - 1] == x; }
    }
  }
}
lemma PickRank(fs: seq<bool>, cs: seq<Kind>) requires |fs| == |cs| && forall i, j :: 0 <= i < j < |cs| ==> SRank(cs[i]) < SRank(cs[j])
  ensures forall i, j :: 0 <= i < j < |Pick(fs, cs)| ==> SRank(Pick(fs, cs)[i]) < SRank(Pick(fs, cs)[j]) decreases |fs|
{
  if |fs| > 0 {
    PickRank(fs[1..], cs[1..]);
    var r := Pick(fs[1..], cs[1..]);
    forall y | y in r ensures SRank(cs[0]) < SRank(y) {
      PickMem(fs[1..], cs[1..], y);
      var j :| 0 <= j < |cs| - 1 && fs[1..][j] && cs[1..][j] == y;
      assert cs[j + 1] == y;
    }
    if fs[0] {
      assert Pick(fs, cs) == [cs[0]] + r;
      forall i, j | 0 <= i < j < |Pick(fs, cs)| ensures SRank(Pick(fs, cs)[i]) < SRank(Pick(fs, cs)[j]) {
        if i == 0 { assert Pick(fs, cs)[j] == r[j - 1] && r[j - 1] in r; } else { assert Pick(fs, cs)[i] == r[i - 1] && Pick(fs, cs)[j] == r[j - 1]; }
      }
    } else { assert Pick(fs, cs) == r; }
  }
}
lemma AllRank() ensures |ALL| == 10 && forall i :: 0 <= i < 10 ==> SRank(ALL[i]) == i
{
  reveal SRank();
}
lemma HexShape(b: seq<int>) requires forall i :: 0 <= i < |b| ==> 0 <= b[i] < 256
  ensures |SHx(b)| == 2 * |b| && forall i :: 0 <= i < |SHx(b)| ==> (48 <= SHx(b)[i] <= 57 || 97 <= SHx(b)[i] <= 102) decreases |b|
{
  reveal SHx();
  if |b| > 0 {
    HexShape(b[1..]);
    var h := [SHD(b[0] / 16), SHD(b[0] % 16)];
    assert SHx(b) == h + SHx(b[1..]);
    forall i | 0 <= i < |SHx(b)| ensures (48 <= SHx(b)[i] <= 57 || 97 <= SHx(b)[i] <= 102) {
      if i >= 2 { assert SHx(b)[i] == SHx(b[1..])[i - 2]; }
    }
  }
}
lemma HexRef(b: seq<int>) requires SB32(b) ensures SRef(U("sha256:") + SHx(b))
{
  reveal SB32(), SRef();
  HexShape(b);
  var s := U("sha256:") + SHx(b);
  assert s[..7] == U("sha256:");
  assert forall i :: 7 <= i < 71 ==> s[i] == SHx(b)[i - 7];
}
lemma TextsEq(k: Kind) ensures CodeText(k) == SCode(k) && FieldText(k) == SField(k) && DetailText(k) == SDetail(k)
{
  reveal SCode(), SField(), SDetail();
}

// ---- Witness lemmas. ----

// The UTF-8 bytes the hash is given: a surrogate pair, a lone high surrogate at the end, and a two-byte letter.
lemma WitnessUtf8()
  ensures SU8([0xD83D, 0xDE00]) == [240, 159, 152, 128] && SU8([0xD800]) == [240, 144, 128, 128] && SU8([0xE9, 0x41]) == [195, 169, 65]
{
  reveal SU8();
  assert [0xD83D, 0xDE00][2..] == [];
  assert [0xE9, 0x41][1..] == [0x41];
  assert [0x41][1..] == [];
}
// A quote, a line feed and a lone high surrogate are escaped; a plain letter is not.
lemma WitnessQuote()
  ensures SQ([34, 10, 0xD800, 65]) == [34, 92, 34, 92, 110, 92, 117, 100, 56, 48, 48, 65, 34]
{
  var s := [34, 10, 0xD800, 65];
  assert SE(s, 0) == [92, 34];
  assert SE(s, 1) == [92, 110];
  assert SE(s, 2) == [92, 117, 100, 56, 48, 48];
  assert SE(s, 3) == [65];
  assert SQB(s, 1) == [92, 34];
  assert SQB(s, 2) == [92, 34, 92, 110];
  assert SQB(s, 3) == [92, 34, 92, 110, 92, 117, 100, 56, 48, 48];
  assert SQB(s, 4) == [92, 34, 92, 110, 92, 117, 100, 56, 48, 48, 65];
  assert U("\"") == [34];
}
// Members in canonical order: "9" before "10" (index keys by number, not by text). The tool's text step leaves out one special member name.
lemma WitnessOrder()
  ensures SJ(JObj([([49, 48], JBool(true)), ([57], JNull)])) == U("{\"9\":null,\"10\":true}")
{
  reveal SJ();
  var o := [([49, 48], JBool(true)), ([57], JNull)];
  var xs := seq(|o|, i requires 0 <= i < |o| => (o[i].0, SJ(o[i].1)));
  assert xs == [([49, 48], U("true")), ([57], U("null"))];
  assert |U("__proto__")| == 9;
  assert SDrop(xs[2..]) == [];
  assert SDrop(xs[1..]) == [xs[1]];
  assert SDrop(xs) == xs;
  assert SIdx([57]) && SIdx([49, 48]);
  assert SKeyLess([57], [49, 48]) && !SKeyLess([49, 48], [57]);
  var ps := [([57], U("null")), ([49, 48], U("true"))];
  assert SortPairs([xs[1]], SKeyLess) == [xs[1]];
  assert xs == [xs[0], xs[1]];
  assert xs[1..] == [xs[1]];
  assert Insert(xs[0], [xs[1]], SKeyLess) == [xs[1], xs[0]];
  assert SortPairs(SDrop(xs), SKeyLess) == ps;
  assert SQB([49, 48], 1) == [49];
  assert SQB([49, 48], 2) == [49, 48];
  assert SQ([57]) == [34, 57, 34] && SQ([49, 48]) == [34, 49, 48, 34];
  var ms := seq(|ps|, i requires 0 <= i < |ps| => SQ(ps[i].0) + U(":") + ps[i].1);
  assert U("null") == [110, 117, 108, 108] && U("true") == [116, 114, 117, 101] && U(":") == [58] && U(",") == [44] && U("{") == [123] && U("}") == [125];
  assert ps[0].0 == [57] && ps[0].1 == U("null") && ps[1].0 == [49, 48] && ps[1].1 == U("true");
  assert |ms| == 2;
  var m0 := [34, 57, 34, 58, 110, 117, 108, 108];
  var m1 := [34, 49, 48, 34, 58, 116, 114, 117, 101];
  assert ms[0] == m0;
  assert ms[1] == m1;
  assert ms[1..] == [m1];
  assert SJoin(ms[1..]) == m1;
  assert SJoin(ms) == m0 + [44] + m1;
  assert U("{\"9\":null,\"10\":true}") == [123, 34, 57, 34, 58, 110, 117, 108, 108, 44, 34, 49, 48, 34, 58, 116, 114, 117, 101, 125];
}
