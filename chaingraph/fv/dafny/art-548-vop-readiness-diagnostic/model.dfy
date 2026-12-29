// Model of a Verification-of-Payee readiness diagnostic with private payee figures.
// Text is a sequence of UTF-16 code units. Numbers are read from the decimal text
// JavaScript prints for them and compared as exact rationals.
// Two parts: the public recompute (no private figures) echoes only the public shape;
// the artifact recompute checks the salt strings, classifies the declared match score
// against the declared thresholds with JavaScript >= coercion, maps the declared
// response code to the classification it asserts, and reports whether they agree.
// The commitments, salts and the hash are not modelled.

type str = seq<int>

datatype J =
  | JUndef
  | JNull
  | JBool(b: bool)
  | JNum(r: real, t: str)
  | JStr(s: str)
  | JArr(a: seq<J>)
  | JObj(ks: seq<str>, vs: seq<J>)
  | JNaN
  | JPosInf
  | JNegInf

datatype Parsed = PBad | PNum(num: int, exp10: int)
datatype ExpRes = EBad | EOk(value: int)
datatype NV = NVNaN | NVFin(r: real) | NVPosInf | NVNegInf

datatype O =
  | ORefused
  | OPub(pub_classification: str, pub_score_provided: bool, pub_maps_to: str, pub_consistent: J, pub_code: J, pub_scope_note: str, pub_note: str)
  | OArt(art_classification: str, art_score_provided: bool, art_code: str, art_maps_to: str, art_consistent: bool, art_scope_note: str, art_regulatory_basis: str, art_pii_note: str, art_not_legal_advice: str)

function U(t: string): str
  decreases |t|
{
  if |t| == 0 then [] else [t[0] as int] + U(t[1..])
}

const SCOPE_NOTE: str := U("This is a readiness/consistency diagnostic over caller-declared inputs, not a claim that this node performed IBAN or payee-name verification. It does not query any IBAN or account-holder directory and does not implement the EPC VoP fuzzy name-matching algorithm.")
const REG_BASIS: str := U("EU Instant Payments Regulation (Regulation (EU) 2024/886), Verification-of-Payee obligation — in force 2025-10-09 for euro-area PSPs, 2027-07-09 for non-euro-area PSPs. The EPC VoP Rulebook leaves the fuzzy name-matching algorithm to vendor-selected engines with EBA-suggested, not mandated, thresholds; this diagnostic only recomputes the deterministic threshold classification and cross-checks it against the PSP-declared response code.")
const PII_NOTE: str := U("ZERO plaintext PII disclosed: the IBAN, payee name, and account-holder identifier (if collected) are private witnesses, committed via sha256-salted@1 (OCG Standard §25 ocg-private-input@1) and never present in policy_parameters or output_payload in the clear. Only the threshold classification and consistency verdict are public.")
const NOT_LEGAL: str := U("Not legal advice. A Verification-of-Payee readiness determination requires review by a qualified payments-compliance officer against the applicable PSP VoP Rulebook implementation.")
const NOTE_PUB: str := U("Private-input node: verdict is not recomputable from policy_parameters alone (SPEC.md §18.3). Call buildArtifact with the private witness.")

// Short keys and response codes as exact code-unit lists.
const K_SCORE: str := [109, 97, 116, 99, 104, 95, 115, 99, 111, 114, 101]
const K_EXACT: str := [109, 97, 116, 99, 104, 95, 116, 104, 114, 101, 115, 104, 111, 108, 100, 95, 101, 120, 97, 99, 116]
const K_CLOSE: str := [109, 97, 116, 99, 104, 95, 116, 104, 114, 101, 115, 104, 111, 108, 100, 95, 99, 108, 111, 115, 101]
const K_CODE: str := [112, 115, 112, 95, 118, 111, 112, 95, 114, 101, 115, 112, 111, 110, 115, 101, 95, 99, 111, 100, 101]
const K_IBAN_SALT: str := [105, 98, 97, 110, 95, 115, 97, 108, 116]
const K_NAME_SALT: str := [112, 97, 121, 101, 101, 95, 110, 97, 109, 101, 95, 115, 97, 108, 116]
const K_AH_ID: str := [97, 99, 99, 111, 117, 110, 116, 95, 104, 111, 108, 100, 101, 114, 95, 105, 100]
const K_AH_SALT: str := [97, 99, 99, 111, 117, 110, 116, 95, 104, 111, 108, 100, 101, 114, 95, 105, 100, 95, 115, 97, 108, 116]
const C_MTCH: str := [77, 84, 67, 72]
const C_CMTCH: str := [67, 77, 84, 67, 72]
const C_NMTCH: str := [78, 77, 84, 67, 72]
const C_NVRF: str := [78, 86, 82, 70]
const S_INFINITY: str := [73, 110, 102, 105, 110, 105, 116, 121]

// ---- JSON helpers ----
function {:fuel 4} FindKey(ks: seq<str>, vs: seq<J>, k: str): J
  decreases |ks|
{
  if |ks| == 0 then JUndef
  else if ks[0] == k then (if |vs| > 0 then vs[0] else JUndef)
  else FindKey(ks[1..], if |vs| > 0 then vs[1..] else [], k)
}
function P(v: J, k: str): J {
  match v
  case JObj(ks, vs) => FindKey(ks, vs, k)
  case _ => JUndef
}

// ---- JavaScript trim set ----
function Space(c: int): bool {
  c == 9 || (10 <= c <= 13) || c == 32 || c == 160 || c == 0x1680 || (0x2000 <= c <= 0x200A) ||
  c == 0x2028 || c == 0x2029 || c == 0x202F || c == 0x205F || c == 0x3000 || c == 0xFEFF
}
function TrimL(s: str, i: int): int
  requires 0 <= i <= |s|
  ensures 0 <= TrimL(s, i) <= |s|
  decreases |s| - i
{
  if i < |s| && Space(s[i]) then TrimL(s, i + 1) else i
}
function TrimR(s: str, i: int): int
  requires 0 <= i <= |s|
  ensures 0 <= TrimR(s, i) <= i
  decreases i
{
  if i > 0 && Space(s[i - 1]) then TrimR(s, i - 1) else i
}
function TrimS(s: str): str {
  var a := TrimL(s, 0);
  var b := TrimR(s, |s|);
  if a <= b then s[a..b] else []
}

// ---- JavaScript String(value) ----
function ElemToStr(v: J): str
  decreases v
{
  match v
  case JUndef => []
  case JNull => []
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => ArrJoin(a, 0)
  case JObj(_, _) => U("[object Object]")
  case JNaN => U("NaN")
  case JPosInf => U("Infinity")
  case JNegInf => U("-Infinity")
}
function ArrJoin(a: seq<J>, i: int): str
  requires 0 <= i
  decreases a, |a| - i
{
  if i >= |a| then []
  else ElemToStr(a[i]) + (if i + 1 < |a| then U(",") else []) + ArrJoin(a, i + 1)
}
function ToStrJS(v: J): str {
  match v
  case JUndef => U("undefined")
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => s
  case JArr(a) => ArrJoin(a, 0)
  case JObj(_, _) => U("[object Object]")
  case JNaN => U("NaN")
  case JPosInf => U("Infinity")
  case JNegInf => U("-Infinity")
}

// ---- JavaScript ToNumber for strings and other values ----
function IsDigit(c: int): bool {
  48 <= c <= 57
}
function IsHexC(c: int): bool {
  48 <= c <= 57 || 97 <= c <= 102 || 65 <= c <= 70
}
function CharVal(c: int): int
  ensures CharVal(c) >= 0
{
  if 48 <= c <= 57 then c - 48
  else if 97 <= c <= 102 then c - 87
  else if 65 <= c <= 70 then c - 55
  else 0
}
function Pow10(n: int): int
  requires n >= 0
  ensures Pow10(n) >= 1
  decreases n
{
  if n == 0 then 1 else 10 * Pow10(n - 1)
}
function DigitsVal(s: str, i: int, j: int, base: int): int
  requires 0 <= i <= j <= |s|
  requires base >= 2
  ensures DigitsVal(s, i, j, base) >= 0
  decreases j - i
{
  if i >= j then 0
  else DigitsVal(s, i, j - 1, base) * base + CharVal(s[j - 1])
}
function Mantissa(iPart: str, fPart: str): int
  ensures Mantissa(iPart, fPart) >= 0
{
  DigitsVal(iPart, 0, |iPart|, 10) * Pow10(|fPart|) + DigitsVal(fPart, 0, |fPart|, 10)
}
function AllDigits(s: str, i: int, j: int): bool
  requires 0 <= i <= j <= |s|
  decreases j - i
{
  if i >= j then true else IsDigit(s[i]) && AllDigits(s, i + 1, j)
}
function IsBaseDigit(c: int, base: int): bool {
  if base == 2 then c == 48 || c == 49
  else if base == 8 then 48 <= c <= 55
  else IsHexC(c)
}
function AllBaseDigits(s: str, i: int, j: int, base: int): bool
  requires 0 <= i <= j <= |s|
  decreases j - i
{
  if i >= j then true else IsBaseDigit(s[i], base) && AllBaseDigits(s, i + 1, j, base)
}
function FindCh(s: str, ch: int, i: int, j: int): int
  requires 0 <= i <= j <= |s|
  ensures i <= FindCh(s, ch, i, j) <= j
  decreases j - i
{
  if i >= j then j
  else if s[i] == ch then i
  else FindCh(s, ch, i + 1, j)
}
function FindE(s: str, i: int, j: int): int
  requires 0 <= i <= j <= |s|
  ensures i <= FindE(s, i, j) <= j
  decreases j - i
{
  if i >= j then j
  else if s[i] == 101 || s[i] == 69 then i
  else FindE(s, i + 1, j)
}
function ExpDigitsVal(s: str, i: int, j: int, acc: int): int
  requires 0 <= i <= j <= |s|
  requires acc >= 0
  ensures ExpDigitsVal(s, i, j, acc) >= 0
  decreases j - i
{
  if i >= j then acc
  else if acc > 1000000 then 1000001
  else ExpDigitsVal(s, i + 1, j, acc * 10 + (if IsDigit(s[i]) then s[i] - 48 else 0))
}
function ParseExpDigits(s: str, i: int, j: int): ExpRes
  requires 0 <= i <= j <= |s|
{
  if i >= j || !AllDigits(s, i, j) then EBad
  else EOk(ExpDigitsVal(s, i, j, 0))
}
function ParseExp(s: str, i: int, j: int): ExpRes
  requires 0 <= i <= j <= |s|
{
  if i >= j then EBad
  else if s[i] == 43 then ParseExpDigits(s, i + 1, j)
  else if s[i] == 45 then
    match ParseExpDigits(s, i + 1, j)
    case EBad => EBad
    case EOk(v) => EOk(-v)
  else ParseExpDigits(s, i, j)
}
function ParseDecimal(rest: str): Parsed {
  var n := |rest|;
  var ep := FindE(rest, 0, n);
  var mEnd := if ep < n then ep else n;
  var dp := FindCh(rest, 46, 0, mEnd);
  var iPart := if dp < mEnd then rest[0..dp] else rest[0..mEnd];
  var fPart := if dp < mEnd then rest[dp + 1..mEnd] else rest[mEnd..mEnd];
  if !AllDigits(iPart, 0, |iPart|) || !AllDigits(fPart, 0, |fPart|) || |iPart| + |fPart| == 0 then PBad
  else if ep >= n then PNum(Mantissa(iPart, fPart), -|fPart|)
  else
    match ParseExp(rest, ep + 1, n)
    case EBad => PBad
    case EOk(ev) => PNum(Mantissa(iPart, fPart), ev - |fPart|)
}
function ParseUnsigned(t: str): Parsed {
  if |t| >= 2 && t[0] == 48 && (t[1] == 120 || t[1] == 88) then
    if |t| > 2 && AllBaseDigits(t, 2, |t|, 16) then PNum(DigitsVal(t, 2, |t|, 16), 0) else PBad
  else if |t| >= 2 && t[0] == 48 && (t[1] == 98 || t[1] == 66) then
    if |t| > 2 && AllBaseDigits(t, 2, |t|, 2) then PNum(DigitsVal(t, 2, |t|, 2), 0) else PBad
  else if |t| >= 2 && t[0] == 48 && (t[1] == 111 || t[1] == 79) then
    if |t| > 2 && AllBaseDigits(t, 2, |t|, 8) then PNum(DigitsVal(t, 2, |t|, 8), 0) else PBad
  else ParseDecimal(t)
}
function DigitCount(n: int): int
  requires n >= 1
  ensures DigitCount(n) >= 1
  decreases n
{
  if n < 10 then 1 else 1 + DigitCount(n / 10)
}
function MakeNum(neg: bool, num: int, exp10: int): NV
  requires num >= 0
{
  if num == 0 then NVFin(0.0)
  else
    var lead := DigitCount(num) - 1 + exp10;
    if lead > 308 then (if neg then NVNegInf else NVPosInf)
    else if lead < -325 then NVFin(0.0)
    else
      var mag := if exp10 >= 0 then (num * Pow10(exp10)) as real else (num as real) / (Pow10(-exp10) as real);
      NVFin(if neg then -mag else mag)
}
function ParseStr(s: str): NV {
  var t := TrimS(s);
  if |t| == 0 then NVFin(0.0)
  else if t[0] == 43 || t[0] == 45 then
    var neg := t[0] == 45;
    var rest := t[1..];
    if rest == S_INFINITY then (if neg then NVNegInf else NVPosInf)
    else
      match ParseDecimal(rest)
      case PBad => NVNaN
      case PNum(num, ex) => MakeNum(neg, num, ex)
  else if t == S_INFINITY then NVPosInf
  else
    match ParseUnsigned(t)
    case PBad => NVNaN
    case PNum(num, ex) => MakeNum(false, num, ex)
}
function ToNum(v: J): NV {
  match v
  case JUndef => NVNaN
  case JNull => NVFin(0.0)
  case JBool(b) => if b then NVFin(1.0) else NVFin(0.0)
  case JNum(r, _) => NVFin(r)
  case JStr(s) => ParseStr(s)
  case JArr(a) => ParseStr(ArrJoin(a, 0))
  case JObj(_, _) => NVNaN
  case JNaN => NVNaN
  case JPosInf => NVPosInf
  case JNegInf => NVNegInf
}
function GeScore(score: real, th: J): bool {
  match ToNum(th)
  case NVNaN => false
  case NVFin(t) => score >= t
  case NVPosInf => false
  case NVNegInf => true
}

// ---- classification over declared inputs ----
function ScoreProvided(raw: J): bool {
  P(raw, K_SCORE).JNum?
}
function Classification(raw: J): str {
  var s := P(raw, K_SCORE);
  match s
  case JNum(r, _) =>
    if GeScore(r, P(raw, K_EXACT)) then U("match")
    else if GeScore(r, P(raw, K_CLOSE)) then U("close_match")
    else U("no_match")
  case _ => U("not_verifiable")
}
function PspCodeStr(raw: J): str {
  var v := P(raw, K_CODE);
  if v.JUndef? || v.JNull? then [] else ToStrJS(v)
}
function MapsTo(raw: J): str {
  var c := PspCodeStr(raw);
  if c == C_MTCH then U("match")
  else if c == C_CMTCH then U("close_match")
  else if c == C_NMTCH then U("no_match")
  else if c == C_NVRF then U("not_verifiable")
  else U("unrecognized_code")
}
function Consistent(raw: J): bool {
  MapsTo(raw) == Classification(raw)
}
function PubCode(raw: J): J {
  var v := P(raw, K_CODE);
  if v.JUndef? || v.JNull? then JNull else v
}

// ---- salt check ----
function AllHex(s: str, i: int): bool
  requires 0 <= i
  decreases |s| - i
{
  if i >= |s| then true else IsHexC(s[i]) && AllHex(s, i + 1)
}
function ValidSaltAt(raw: J, key: str): bool {
  match P(raw, key)
  case JStr(s) => |s| >= 64 && AllHex(s, 0)
  case _ => false
}
function HasAccountHolderId(raw: J): bool {
  var v := P(raw, K_AH_ID);
  match v
  case JUndef => false
  case JNull => false
  case JStr(s) => |s| != 0
  case _ => true
}
function ValidPrivate(raw: J): bool {
  ValidSaltAt(raw, K_IBAN_SALT) && ValidSaltAt(raw, K_NAME_SALT) &&
  (!HasAccountHolderId(raw) || ValidSaltAt(raw, K_AH_SALT))
}

// ---- results ----
function BuildArt(raw: J): O {
  OArt(
    Classification(raw),
    ScoreProvided(raw),
    PspCodeStr(raw),
    MapsTo(raw),
    Consistent(raw),
    SCOPE_NOTE,
    REG_BASIS,
    PII_NOTE,
    NOT_LEGAL
  )
}
function ComputeAll(raw: J, priv: bool): O {
  if priv then (if ValidPrivate(raw) then BuildArt(raw) else ORefused)
  else OPub(U("not_verifiable"), false, U("unrecognized_code"), JNull, PubCode(raw), SCOPE_NOTE, NOTE_PUB)
}

// ---- specification ----
method TwinCompute(raw: J, priv: bool) returns (o: O)
  ensures o.ORefused? <==> (priv && !ValidPrivate(raw))
  ensures o.OPub? <==> !priv
  ensures o.OPub? ==> o.pub_classification == U("not_verifiable")
  ensures o.OPub? ==> o.pub_score_provided == false
  ensures o.OPub? ==> o.pub_maps_to == U("unrecognized_code")
  ensures o.OPub? ==> o.pub_consistent == JNull
  ensures o.OPub? ==> o.pub_code == PubCode(raw)
  ensures o.OPub? ==> o.pub_scope_note == SCOPE_NOTE
  ensures o.OPub? ==> o.pub_note == NOTE_PUB
  ensures o.OArt? ==> o.art_classification == Classification(raw)
  ensures o.OArt? ==> o.art_score_provided == ScoreProvided(raw)
  ensures o.OArt? ==> o.art_code == PspCodeStr(raw)
  ensures o.OArt? ==> o.art_maps_to == MapsTo(raw)
  ensures o.OArt? ==> o.art_consistent == Consistent(raw)
  ensures o.OArt? ==> o.art_scope_note == SCOPE_NOTE
  ensures o.OArt? ==> o.art_regulatory_basis == REG_BASIS
  ensures o.OArt? ==> o.art_pii_note == PII_NOTE
  ensures o.OArt? ==> o.art_not_legal_advice == NOT_LEGAL
{
  o := ComputeAll(raw, priv);
}

method TwinComputeFull(raw: J, priv: bool) returns (o: O) {
  o := TwinCompute(raw, priv);
}

method AssertSpec(raw: J, priv: bool) {
  hide *;
  var o := TwinCompute(raw, priv);
  assert o.ORefused? <==> (priv && !ValidPrivate(raw));
  assert o.OPub? <==> !priv;
  assert o.OPub? ==> o.pub_classification == U("not_verifiable");
  assert o.OPub? ==> o.pub_score_provided == false;
  assert o.OPub? ==> o.pub_maps_to == U("unrecognized_code");
  assert o.OPub? ==> o.pub_consistent == JNull;
  assert o.OPub? ==> o.pub_code == PubCode(raw);
  assert o.OPub? ==> o.pub_scope_note == SCOPE_NOTE;
  assert o.OPub? ==> o.pub_note == NOTE_PUB;
  assert o.OArt? ==> o.art_classification == Classification(raw);
  assert o.OArt? ==> o.art_score_provided == ScoreProvided(raw);
  assert o.OArt? ==> o.art_code == PspCodeStr(raw);
  assert o.OArt? ==> o.art_maps_to == MapsTo(raw);
  assert o.OArt? ==> o.art_consistent == Consistent(raw);
  assert o.OArt? ==> o.art_scope_note == SCOPE_NOTE;
  assert o.OArt? ==> o.art_regulatory_basis == REG_BASIS;
  assert o.OArt? ==> o.art_pii_note == PII_NOTE;
  assert o.OArt? ==> o.art_not_legal_advice == NOT_LEGAL;
}

// ---- witness lemmas on real example inputs ----
function ExampleRaw(score: J, code: str): J {
  JObj(
    [K_SCORE, K_CODE, K_EXACT, K_CLOSE],
    [score, JStr(code), JNum(0.9, U("0.9")), JNum(0.7, U("0.7"))]
  )
}
lemma WitnessExactMatch()
  ensures Classification(ExampleRaw(JNum(0.97, U("0.97")), C_MTCH)) == U("match")
  ensures MapsTo(ExampleRaw(JNum(0.97, U("0.97")), C_MTCH)) == U("match")
  ensures Consistent(ExampleRaw(JNum(0.97, U("0.97")), C_MTCH))
{
}
lemma WitnessMismatch()
  ensures Classification(ExampleRaw(JNum(0.55, U("0.55")), C_MTCH)) == U("no_match")
  ensures MapsTo(ExampleRaw(JNum(0.55, U("0.55")), C_MTCH)) == U("match")
  ensures !Consistent(ExampleRaw(JNum(0.55, U("0.55")), C_MTCH))
{
}
lemma WitnessNoScore()
  ensures Classification(ExampleRaw(JUndef, C_NVRF)) == U("not_verifiable")
  ensures MapsTo(ExampleRaw(JUndef, C_NVRF)) == U("not_verifiable")
  ensures Consistent(ExampleRaw(JUndef, C_NVRF))
{
}
