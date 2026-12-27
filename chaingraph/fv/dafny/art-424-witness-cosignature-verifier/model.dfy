// Dafny model of compute().output_payload for the witness cosignature verifier.
// Text is a sequence of UTF-16 code units. H is SHA-256 over bytes; E and M are the
// Ed25519 and ML-DSA-44 signature checks. All three are function parameters.

type str = seq<int>

datatype J =
  JNull | JBool(b: bool) | JNum(t: str) | JBig(big: str) | JStr(s: str) | JArr(a: seq<J>)
  | JObj(o: seq<(str, J)>) | JUndef | JNaN | JPosInf | JNegInf

datatype Opt = None | Some(v: J)
datatype MStr = SN | SS(s: str)
datatype MInt = IN | IS(v: int)
datatype NotProven = NotProven(item: str, detail: str)
datatype CosSig =
  CosSigErr(errName: J, errAlgorithm: str, errPresent: bool, errValid: bool, errKeyidMatch: bool, errText: str)
  | CosSigOk(okName: J, okAlgorithm: str, okPresent: bool, okKeyidMatch: bool, okTimestamp: str, okValid: bool, okSignatureType: str, okMessageForm: MStr)
datatype CosCore = CosCore(
  origin: MStr, noteSize: MInt, noteRootHash: MStr, anchoredHashMatch: bool, originMatch: bool,
  threshold: int, validWitnessCount: int, cosignatures: seq<CosSig>,
  witnessVerificationResult: str, structuralError: MStr, notProven: seq<NotProven>)
datatype ConCore = ConCore(
  mode: str, oldOrigin: MStr, oldSize: MInt, oldRootHash: MStr,
  newOrigin: MStr, newSize: MInt, newRootHash: MStr,
  originMatch: bool, sizeOrderValid: bool, consistencyVerified: bool,
  consistencyFailureReason: MStr, consistencyProofResult: str,
  structuralError: MStr, notProven: seq<NotProven>)
datatype Out = Threw | Outside | CosOut(cos: CosCore) | ConOut(con: ConCore)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

function Find(m: seq<(str, J)>, k: str): Opt decreases |m| {
  if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k)
}
function Field(m: seq<(str, J)>, k: str): J {
  var q := Find(m, k);
  if q.Some? then q.v else JUndef
}
function ObjParams(pp: Opt): seq<(str, J)> {
  if pp.Some? && pp.v.JObj? then pp.v.o else []
}
function FStr(m: seq<(str, J)>, k: str): str {
  var v := Field(m, k);
  if v.JStr? then v.s else []
}
function FArr(m: seq<(str, J)>, k: str): seq<J> {
  var v := Field(m, k);
  if v.JArr? then v.a else []
}
function JField(v: J, k: str): J {
  if v.JObj? then Field(v.o, k) else JUndef
}
function JStrField(v: J): str {
  if v.JStr? then v.s else []
}
function JArrField(v: J): seq<J> {
  if v.JArr? then v.a else []
}

// JavaScript String.prototype.trim white space set.
predicate Space(c: int) {
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: str): str decreases |s| { if |s| > 0 && Space(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: str): str decreases |s| { if |s| > 0 && Space(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: str): str { TrimR(TrimL(s)) }

function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
function Pow2Pos(e: nat): (r: int)
  ensures r > 0
  decreases e
{
  if e == 0 then 1 else 2 * Pow2Pos(e - 1)
}
function Pow10Pos(e: nat): (r: int)
  ensures r > 0
  decreases e
{
  if e == 0 then 1 else 10 * Pow10Pos(e - 1)
}
function MaxSafe(): int { 9007199254740991 }

function IsDigit(c: int): bool { 48 <= c <= 57 }
function ScanDigits(s: str, i: nat): (result: nat)
  ensures i <= result
  decreases |s| - i
{
  if i < |s| && IsDigit(s[i]) then ScanDigits(s, i + 1) else i
}
function AllDigitsFrom(s: str, i: nat): bool decreases |s| - i {
  if i >= |s| then true else IsDigit(s[i]) && AllDigitsFrom(s, i + 1)
}
function AllDigits(s: str): bool { AllDigitsFrom(s, 0) }
function AccumDigits(s: str, i: nat, e: nat, acc: int): int decreases |s| - i {
  if i >= e || i >= |s| then acc else AccumDigits(s, i + 1, e, acc * 10 + (s[i] - 48))
}
function DigitsValue(s: str): int { AccumDigits(s, 0, |s|, 0) }

function HexVal(c: int): int {
  if 48 <= c <= 57 then c - 48 else if 65 <= c <= 70 then c - 55 else if 97 <= c <= 102 then c - 87 else -1
}
function AllHexFrom(s: str, i: nat): bool decreases |s| - i {
  if i >= |s| then true else HexVal(s[i]) >= 0 && AllHexFrom(s, i + 1)
}
function AllHex(s: str): bool { AllHexFrom(s, 0) }
function HexAcc(s: str, i: nat, e: nat, acc: int): int decreases |s| - i {
  if i >= e || i >= |s| then acc else HexAcc(s, i + 1, e, acc * 16 + HexVal(s[i]))
}
function HexNib(n: int): int { if n < 10 then 48 + n else 87 + n }
function HexRec(bs: seq<int>, i: nat): str decreases |bs| - i {
  if i >= |bs| then [] else [HexNib(bs[i] / 16), HexNib(bs[i] % 16)] + HexRec(bs, i + 1)
}
function HexBytes(bs: seq<int>): str { HexRec(bs, 0) }
function LowerAscii(s: str): str {
  seq(|s|, i requires 0 <= i < |s| => if 65 <= s[i] <= 90 then s[i] + 32 else s[i])
}
function HasPrefix(s: str, p: str): bool { |s| >= |p| && s[..|p|] == p }
function JoinParts(parts: seq<str>, sep: str): str decreases |parts| {
  if |parts| == 0 then [] else if |parts| == 1 then parts[0] else parts[0] + sep + JoinParts(parts[1..], sep)
}
function Rep(s: str, n: nat): str decreases n { if n == 0 then [] else s + Rep(s, n - 1) }
function PadRight(s: str, n: nat): str { if |s| >= n then s else s + Rep([0], (n - |s|) as nat) }

// JavaScript truthiness, String(), and conversion exceptions for JSON-shaped values.
function JTruthy(v: J): bool {
  match v
  case JNull => false
  case JUndef => false
  case JBool(b) => b
  case JNum(t) => t != U("0")
  case JBig(t) => t != U("0")
  case JStr(s) => |s| != 0
  case JNaN => false
  case JPosInf => true
  case JNegInf => true
  case JArr(_) => true
  case JObj(_) => true
}
function ToStrJS(v: J): str decreases v {
  match v
  case JNull => U("null")
  case JUndef => U("undefined")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(t) => t
  case JBig(t) => t
  case JStr(s) => s
  case JNaN => U("NaN")
  case JPosInf => U("Infinity")
  case JNegInf => U("-Infinity")
  case JArr(a) => JoinParts(seq(|a|, i requires 0 <= i < |a| => if a[i].JNull? || a[i].JUndef? then [] else ToStrJS(a[i])), U(","))
  case JObj(_) => U("[object Object]")
}
function ThrowsStr(v: J): bool decreases v {
  match v
  case JObj(o) => Find(o, U("toString")).Some?
  case JArr(a) => exists i | 0 <= i < |a| :: ThrowsStr(a[i])
  case _ => false
}

// Exact encoded UTF-8 bytes of a JavaScript UTF-16 string.
function Utf8Cp(c: int): seq<int> {
  if c <= 127 then [c]
  else if c <= 2047 then [192 + c / 64, 128 + c % 64]
  else if c <= 65535 then [224 + c / 4096, 128 + (c / 64) % 64, 128 + c % 64]
  else [240 + c / 262144, 128 + (c / 4096) % 64, 128 + (c / 64) % 64, 128 + c % 64]
}
function Utf8From(s: str, i: nat): seq<int> decreases |s| - i {
  if i >= |s| then [] else
  var c := s[i];
  if 55296 <= c <= 56319 && i + 1 < |s| && 56320 <= s[i + 1] <= 57343 then
    Utf8Cp(65536 + (c - 55296) * 1024 + (s[i + 1] - 56320)) + Utf8From(s, i + 2)
  else if 55296 <= c <= 57343 then Utf8Cp(65533) + Utf8From(s, i + 1)
  else Utf8Cp(c) + Utf8From(s, i + 1)
}
function Utf8(s: str): seq<int> { Utf8From(s, 0) }
// TextEncoder.encode(undefined) uses its empty-string default.
function EncArg(v: J): str { if v.JUndef? then [] else ToStrJS(v) }

// ---- Base64: String(s || '').trim(), then the forgiving decoder used by atob ----

function IsAsciiWs(c: int): bool { c == 9 || c == 10 || c == 12 || c == 13 || c == 32 }
function RemoveAsciiWsFrom(s: str, i: nat): str decreases |s| - i {
  if i >= |s| then [] else
  var rest := RemoveAsciiWsFrom(s, i + 1);
  if IsAsciiWs(s[i]) then rest else [s[i]] + rest
}
function StripPad(s: str): str {
  if |s| % 4 == 0 then
    if |s| >= 2 && s[|s| - 1] == 61 && s[|s| - 2] == 61 then s[..|s| - 2]
    else if |s| >= 1 && s[|s| - 1] == 61 then s[..|s| - 1]
    else s
  else s
}
function B64Val(c: int): int {
  if 65 <= c <= 90 then c - 65
  else if 97 <= c <= 122 then c - 71
  else if 48 <= c <= 57 then c + 4
  else if c == 43 then 62
  else if c == 47 then 63
  else -1
}
function AllB64(s: str, i: nat): bool decreases |s| - i {
  if i >= |s| then true else B64Val(s[i]) >= 0 && AllB64(s, i + 1)
}
function DecB64(s: str, i: nat): seq<int> decreases |s| - i {
  if i + 4 <= |s| then
    var a := B64Val(s[i]); var b := B64Val(s[i + 1]); var c := B64Val(s[i + 2]); var d := B64Val(s[i + 3]);
    [a * 4 + b / 16, (b % 16) * 16 + c / 4, (c % 4) * 64 + d] + DecB64(s, i + 4)
  else if i + 2 == |s| then
    [(B64Val(s[i]) * 4 + B64Val(s[i + 1]) / 16)]
  else if i + 3 == |s| then
    [(B64Val(s[i]) * 4 + B64Val(s[i + 1]) / 16), ((B64Val(s[i + 1]) % 16) * 16 + B64Val(s[i + 2]) / 4)]
  else []
}
datatype B64 = B64Ok(bytes: seq<int>) | B64Bad
function Atob(s: str): B64 {
  var w := RemoveAsciiWsFrom(s, 0);
  var p := StripPad(w);
  if |p| % 4 == 1 || !AllB64(p, 0) then B64Bad else B64Ok(DecB64(p, 0))
}
function B64FromStr(s: str): B64 { Atob(Trim(s)) }
function B64FromVal(v: J): B64 {
  if !JTruthy(v) then B64FromStr([])
  else if ThrowsStr(v) then B64Bad
  else B64FromStr(ToStrJS(v))
}
function B64Bytes(b: B64): seq<int> { if b.B64Ok? then b.bytes else [] }

function BytesEqual(a: seq<int>, b: seq<int>): bool {
  |a| == |b| && forall i | 0 <= i < |a| :: a[i] == b[i]
}
function TakeFirst(s: seq<int>, n: nat): seq<int> { if |s| <= n then s else s[..n] }
function BigEndian64(s: seq<int>): nat {
  if |s| < 8 then 0 else
  NonNeg(s[0] * 72057594037927936 + s[1] * 281474976710656 + s[2] * 1099511627776 + s[3] * 4294967296 +
  s[4] * 16777216 + s[5] * 65536 + s[6] * 256 + s[7])
}
function U64Byte(n: int, i: nat): int
  requires i < 8
{
  (n / Pow2Pos(8 * (7 - i))) % 256
}
function U64Bytes(n: int): seq<int> { seq(8, i requires 0 <= i < 8 => U64Byte(n, i)) }

// ---- JavaScript Number(text) for the checkpoint size line ----

datatype ExpParse = ExpParse(ok: bool, val: int)
function ParseExpPart(t: str, after: nat): ExpParse {
  if after < |t| && (t[after] == 101 || t[after] == 69) then
    var es := after + 1;
    if es >= |t| then ExpParse(false, 0) else
    var eneg := t[es] == 45;
    var eplus := t[es] == 43;
    var ds := if eneg || eplus then es + 1 else es;
    var de := ScanDigits(t, ds);
    if de == ds || de != |t| then ExpParse(false, 0) else
    var raw := AccumDigits(t, ds, de, 0);
    ExpParse(true, if eneg then -raw else raw)
  else ExpParse(true, 0)
}
function NonNeg(n: int): nat { if n < 0 then 0 else n as nat }
function DecDigits(n: nat): nat decreases n {
  if n < 10 then 1 else 1 + DecDigits(n / 10)
}
datatype SizeR = SizeOk(n: int) | SizeBad | SizeOutside
function SizeFromMant(signNeg: bool, mant: int, netExp: int): SizeR {
  if mant == 0 then SizeOk(0)
  else if netExp > 400 then SizeBad
  else if netExp < -1000 then SizeOk(0)
  else
    var ord := (DecDigits(NonNeg(mant)) as int) - 1 + netExp;
    if ord > 309 then SizeBad
    else if ord < -325 then SizeOk(0)
    else if ord >= 16 then SizeOutside
    else
      var d := if netExp >= 0 then 1 else Pow10Pos((-netExp) as nat);
      var integral := netExp >= 0 || mant % d == 0;
      var val := if netExp >= 0 then mant * Pow10Pos(netExp as nat) else if integral then mant / d else 0;
      if !integral then SizeBad
      else if signNeg && val != 0 then SizeBad
      else if val > MaxSafe() then SizeOutside
      else SizeOk(val)
}
function ParseSizeStr(t0: str): SizeR {
  var t := Trim(t0);
  if |t| == 0 then SizeOk(0)
  else if t == U("Infinity") || t == U("+Infinity") || t == U("-Infinity") then SizeBad
  else if |t| >= 2 && t[0] == 48 && (t[1] == 120 || t[1] == 88) then
    if |t| > 2 && AllHexFrom(t, 2) then
      var v := HexAcc(t, 2, |t|, 0);
      if v > MaxSafe() then SizeOutside else SizeOk(v)
    else SizeBad
  else if |t| >= 2 && t[0] == 48 && (t[1] == 98 || t[1] == 66) then
    if |t| > 2 && AllBinFrom(t, 2) then
      var v := BaseAcc(t, 2, |t|, 2, 0);
      if v > MaxSafe() then SizeOutside else SizeOk(v)
    else SizeBad
  else if |t| >= 2 && t[0] == 48 && (t[1] == 111 || t[1] == 79) then
    if |t| > 2 && AllOctFrom(t, 2) then
      var v := BaseAcc(t, 2, |t|, 8, 0);
      if v > MaxSafe() then SizeOutside else SizeOk(v)
    else SizeBad
  else
    var neg := |t| > 0 && t[0] == 45;
    var pos := |t| > 0 && t[0] == 43;
    var st := if neg || pos then 1 else 0;
    var iEnd := ScanDigits(t, st);
    var dot := iEnd < |t| && t[iEnd] == 46;
    var fStart := if dot then iEnd + 1 else iEnd;
    var fEnd := ScanDigits(t, fStart);
    if iEnd == st && fEnd == fStart then SizeBad
    else if fEnd < |t| && t[fEnd] != 101 && t[fEnd] != 69 then SizeBad
    else
      var ep := ParseExpPart(t, fEnd);
      if !ep.ok then SizeBad
      else
        var fl: nat := if dot then fEnd - fStart else 0;
        var iv := AccumDigits(t, st, iEnd, 0);
        var fv := AccumDigits(t, fStart, fEnd, 0);
        var mant := iv * Pow10Pos(fl) + fv;
        SizeFromMant(neg, mant, ep.val - (fl as int))
}
function AllBinFrom(s: str, i: nat): bool decreases |s| - i {
  if i >= |s| then true else (s[i] == 48 || s[i] == 49) && AllBinFrom(s, i + 1)
}
function AllOctFrom(s: str, i: nat): bool decreases |s| - i {
  if i >= |s| then true else 48 <= s[i] <= 55 && AllOctFrom(s, i + 1)
}
function BaseAcc(s: str, i: nat, e: nat, base: int, acc: int): int decreases |s| - i {
  if i >= e || i >= |s| then acc else BaseAcc(s, i + 1, e, base, acc * base + (s[i] - 48))
}

// ---- Note parsing ----

datatype SigLine = SigLine(name: str, blob: str)
datatype SigOpt = NoSig | HasSig(blob: str)
datatype PNote =
  PNoteOk(origin: str, size: int, rootHex: str, rootBytes: seq<int>, noteText: str, sigLines: seq<SigLine>)
  | PNoteErr(error: str)
  | PNoteOutside

function FindSep(s: str, i: nat): (result: int)
  requires i <= |s|
  ensures result < 0 || (i <= result && result + 2 <= |s|)
  decreases |s| - i
{
  if i + 1 >= |s| then -1 else if s[i] == 10 && s[i + 1] == 10 then i as int else FindSep(s, i + 1)
}
function FindNL(s: str, i: nat): (result: nat)
  requires i <= |s|
  ensures i <= result && result <= |s|
  decreases |s| - i
{
  if i >= |s| then |s| else if s[i] == 10 then i else FindNL(s, i + 1)
}
function HeaderLines(s: str, start: nat): seq<str>
  requires start <= |s|
  decreases |s| - start
{
  var e := FindNL(s, start);
  var seg := s[start..e];
  var here := if |seg| > 0 then [seg] else [];
  if e >= |s| then here else here + HeaderLines(s, e + 1)
}
function RawLines(s: str, start: nat): seq<str>
  requires start <= |s|
  decreases |s| - start
{
  var e := FindNL(s, start);
  var seg := s[start..e];
  if e >= |s| then [seg] else [seg] + RawLines(s, e + 1)
}
function FindSpace(s: str, i: nat): (result: int)
  requires i <= |s|
  ensures result < 0 || (i <= result && result < |s|)
  decreases |s| - i
{
  if i >= |s| then -1 else if s[i] == 32 then i as int else FindSpace(s, i + 1)
}
function ParseSigLine(l: str): SigOpt {
  if |l| < 2 || !(HasPrefix(l, U("— ")) || HasPrefix(l, U("- "))) then NoSig
  else
    var body := l[2..];
    var sp := FindSpace(body, 0);
    if sp < 0 then NoSig else HasSig(Trim(body[(sp as nat) + 1..]))
}
function SigLineName(l: str): str {
  if |l| < 2 then [] else
  var body := l[2..];
  var sp := FindSpace(body, 0);
  if sp < 0 then [] else body[..(sp as nat)]
}
function ParseSigLines(lines: seq<str>, i: nat): seq<SigLine> decreases |lines| - i {
  if i >= |lines| then [] else
  var o := ParseSigLine(lines[i]);
  if o.HasSig? then [SigLine(SigLineName(lines[i]), o.blob)] + ParseSigLines(lines, i + 1)
  else ParseSigLines(lines, i + 1)
}
function ParseNote(text: str): PNote {
  var sep := FindSep(text, 0);
  if sep < 0 || sep + 2 > |text| then PNoteErr(U("note has no header/signature separator (blank line)"))
  else
    var h := text[..(sep as nat)];
    var sb := text[(sep as nat) + 2..];
    var lines := HeaderLines(h, 0);
    if |lines| < 3 then PNoteErr(U("note header needs origin, size, and root lines"))
    else
      var sz := ParseSizeStr(lines[1]);
      if sz.SizeOutside? then PNoteOutside
      else if sz.SizeBad? then PNoteErr(U("note size line is not a non-negative integer"))
      else
        var rb := B64FromStr(lines[2]);
        if rb.B64Bad? then PNoteErr(U("note root line is not valid base64"))
        else
          var bytes := B64Bytes(rb);
          PNoteOk(lines[0], sz.n, HexBytes(bytes), bytes, h + [10], ParseSigLines(RawLines(sb, 0), 0))
}
function PNoteOrigin(p: PNote): str {
  match p
  case PNoteOk(origin, size, rootHex, rootBytes, noteText, sigLines) => origin
  case _ => []
}
function PNoteSize(p: PNote): int {
  match p
  case PNoteOk(origin, size, rootHex, rootBytes, noteText, sigLines) => size
  case _ => 0
}
function PNoteRootHex(p: PNote): str {
  match p
  case PNoteOk(origin, size, rootHex, rootBytes, noteText, sigLines) => rootHex
  case _ => []
}
function PNoteRootBytes(p: PNote): seq<int> {
  match p
  case PNoteOk(origin, size, rootHex, rootBytes, noteText, sigLines) => rootBytes
  case _ => []
}
function PNoteText(p: PNote): str {
  match p
  case PNoteOk(origin, size, rootHex, rootBytes, noteText, sigLines) => noteText
  case _ => []
}
function PNoteSigLines(p: PNote): seq<SigLine> {
  match p
  case PNoteOk(origin, size, rootHex, rootBytes, noteText, sigLines) => sigLines
  case _ => []
}
function PNoteOriginOpt(p: PNote): MStr { if p.PNoteOk? then SS(PNoteOrigin(p)) else SN }
function PNoteSizeOpt(p: PNote): MInt { if p.PNoteOk? then IS(PNoteSize(p)) else IN }
function PNoteRootOpt(p: PNote): MStr { if p.PNoteOk? then SS(PNoteRootHex(p)) else SN }
function PNoteErrText(p: PNote): MStr {
  match p
  case PNoteErr(error) => SS(error)
  case _ => SN
}

// ---- Witness keys, signature blob parsing and message encodings ----

function StripSha(pre: str, s: str): str { if |s| >= |pre| && s[..|pre|] == pre then s[|pre|..] else s }
function AnchoredNorm(pp: Opt): str {
  LowerAscii(StripSha(U("sha256:"), Trim(FStr(ObjParams(pp), U("anchored_hash")))))
}
function AnchoredValid(pp: Opt): bool {
  var a := AnchoredNorm(pp);
  |a| == 64 && AllHexFrom(a, 0)
}
function ParseNumInt(t: str): MInt {
  var neg := |t| > 0 && t[0] == 45;
  var pos := |t| > 0 && t[0] == 43;
  var st := if neg || pos then 1 else 0;
  var iEnd := ScanDigits(t, st);
  var dot := iEnd < |t| && t[iEnd] == 46;
  var fStart := if dot then iEnd + 1 else iEnd;
  var fEnd := ScanDigits(t, fStart);
  if (iEnd == st && fEnd == fStart) then IN
  else if fEnd < |t| && t[fEnd] != 101 && t[fEnd] != 69 then IN
  else
    var ep := ParseExpPart(t, fEnd);
    if !ep.ok then IN
    else
      var fl: nat := if dot then fEnd - fStart else 0;
      var iv := AccumDigits(t, st, iEnd, 0);
      var fv := AccumDigits(t, fStart, fEnd, 0);
      var mant := iv * Pow10Pos(fl) + fv;
      var net := ep.val - (fl as int);
      var sign := if neg then -1 else 1;
      if mant == 0 then IS(0)
      else if net >= 0 then IS(sign * mant * Pow10Pos(net as nat))
      else if net < -20 then IN
      else
        var d := Pow10Pos((-net) as nat);
        if mant % d == 0 then IS(sign * (mant / d)) else IN
}
function TIntValue(v: J): MInt {
  if v.JNum? then ParseNumInt(v.t) else IN
}
function Threshold(pp: Opt): int {
  var m := TIntValue(Field(ObjParams(pp), U("threshold")));
  if m.IS? then m.v else 1
}
function ThresholdOutside(pp: Opt): bool {
  var m := TIntValue(Field(ObjParams(pp), U("threshold")));
  m.IS? && (m.v > MaxSafe() || m.v < -MaxSafe())
}
function LogOriginTrim(pp: Opt): str { Trim(FStr(ObjParams(pp), U("log_origin"))) }
function ConMode(pp: Opt): bool { FStr(ObjParams(pp), U("mode")) == U("consistency_proof") }
function CosMode(pp: Opt): bool { !ConMode(pp) }
function NoteOutside(text: str): bool { ParseNote(text).PNoteOutside? }
function IsOutside(pp: Opt): bool {
  if ConMode(pp) then
    NoteOutside(FStr(ObjParams(pp), U("old_checkpoint_note"))) || NoteOutside(FStr(ObjParams(pp), U("new_checkpoint_note")))
  else
    ThresholdOutside(pp) || NoteOutside(FStr(ObjParams(pp), U("checkpoint_note")))
}

function WitnessAlg(wk: J): str {
  var v := JField(wk, U("algorithm"));
  if v.JStr? then LowerAscii(v.s) else []
}
function WitnessName(wk: J): J { JField(wk, U("name")) }
function WitnessPub(wk: J): J { JField(wk, U("public_key_b64")) }
function AlgByteOf(alg: str): int { if alg == U("ml-dsa-44") then 6 else if alg == U("ed25519") then 4 else 0 }
function KeyIdMsg(name: J, algByte: int, rawPub: seq<int>): seq<int> {
  Utf8(ToStrJS(name) + [10]) + [algByte] + rawPub
}
function FindLastSig(sigs: seq<SigLine>, name: str, i: nat, found: SigOpt): SigOpt decreases |sigs| - i {
  if i >= |sigs| then found
  else if sigs[i].name == name then FindLastSig(sigs, name, i + 1, HasSig(sigs[i].blob))
  else FindLastSig(sigs, name, i + 1, found)
}
function WitnessKeys(pp: Opt): seq<J> { FArr(ObjParams(pp), U("witness_keys")) }
function WitnessAt(pp: Opt, i: nat): J {
  var keys := WitnessKeys(pp);
  if i < |keys| then keys[i] else JUndef
}
function BlobBytesOf(pp: Opt, sigs: seq<SigLine>, i: nat): seq<int> {
  var wk := WitnessAt(pp, i);
  var sg := FindLastSig(sigs, JStrField(WitnessName(wk)), 0, NoSig);
  if sg.HasSig? then B64Bytes(B64FromStr(sg.blob)) else []
}
function KeyIdOf(pp: Opt, sigs: seq<SigLine>, i: nat, H: seq<int> -> seq<int>): seq<int> {
  var wk := WitnessAt(pp, i);
  var raw := B64Bytes(B64FromVal(WitnessPub(wk)));
  TakeFirst(H(KeyIdMsg(WitnessName(wk), AlgByteOf(WitnessAlg(wk)), raw)), 4)
}
function WitnessReachesKeyId(wk: J, sigs: seq<SigLine>): bool {
  var alg := WitnessAlg(wk);
  if alg != U("ed25519") && alg != U("ml-dsa-44") then false
  else
    var pub := B64FromVal(WitnessPub(wk));
    if pub.B64Bad? then false
    else
      var sg := FindLastSig(sigs, JStrField(WitnessName(wk)), 0, NoSig);
      if sg.NoSig? then false
      else
        var blob := B64FromStr(sg.blob);
        !blob.B64Bad? && |blob.bytes| >= 13
}
function WitnessNullish(wk: J): bool { wk.JNull? || wk.JUndef? }
function WitnessNameThrows(wk: J, sigs: seq<SigLine>): bool {
  !WitnessNullish(wk) && WitnessReachesKeyId(wk, sigs) && ThrowsStr(WitnessName(wk))
}
function WitnessMlDsaRootThrows(pp: Opt, p: PNote, i: nat, H: seq<int> -> seq<int>): bool {
  if !p.PNoteOk? then false else
  var wk := WitnessAt(pp, i);
  var sigs := PNoteSigLines(p);
  !WitnessNullish(wk) && WitnessAlg(wk) == U("ml-dsa-44") && WitnessReachesKeyId(wk, sigs) &&
  !ThrowsStr(WitnessName(wk)) &&
  (var bb := BlobBytesOf(pp, sigs, i);
   |bb| >= 13 && BytesEqual(bb[..4], KeyIdOf(pp, sigs, i, H)) && |PNoteRootBytes(p)| > 32)
}
function AnyThrowCos(pp: Opt, p: PNote, H: seq<int> -> seq<int>): bool {
  var keys := WitnessKeys(pp);
  exists i | 0 <= i < |keys| ::
    WitnessNullish(keys[i]) ||
    WitnessNameThrows(keys[i], PNoteSigLines(p)) ||
    WitnessMlDsaRootThrows(pp, p, i, H)
}

datatype Resolved = Resolved(
  err: MStr, name: J, algorithm: str, present: bool, keyid_match: bool,
  timestamp: str, sig: seq<int>, algByte: int, rawPub: seq<int>)

function ResolveWitness(pp: Opt, sigs: seq<SigLine>, i: nat, H: seq<int> -> seq<int>): Resolved {
  var wk := WitnessAt(pp, i);
  var name := WitnessName(wk);
  var alg := WitnessAlg(wk);
  if alg != U("ed25519") && alg != U("ml-dsa-44") then
    Resolved(SS(U("unsupported algorithm (expected ed25519 or ml-dsa-44)")), name, alg, false, false, [], [], AlgByteOf(alg), [])
  else
    var pub := B64FromVal(WitnessPub(wk));
    if pub.B64Bad? then
      Resolved(SS(U("public_key_b64 is not valid base64")), name, alg, false, false, [], [], AlgByteOf(alg), [])
    else
      var sg := FindLastSig(sigs, JStrField(name), 0, NoSig);
      if sg.NoSig? then
        Resolved(SN, name, alg, false, false, [], [], AlgByteOf(alg), [])
      else
        var blob := B64FromStr(sg.blob);
        if blob.B64Bad? then
          Resolved(SS(U("signature blob is not valid base64")), name, alg, true, false, [], [], AlgByteOf(alg), [])
        else if |blob.bytes| < 13 then
          Resolved(SS(U("cosignature/v1 blob too short (need keyid[4] + timestamp[8] + signature)")), name, alg, true, false, [], [], AlgByteOf(alg), [])
        else
          var bb := blob.bytes;
          var keyId := bb[..4];
          var tsBytes := bb[4..12];
          var sig := bb[12..];
          var raw := B64Bytes(pub);
          var expected := TakeFirst(H(KeyIdMsg(name, AlgByteOf(alg), raw)), 4);
          Resolved(SN, name, alg, true, BytesEqual(keyId, expected), NatStr(BigEndian64(tsBytes)), sig, AlgByteOf(alg), raw)
}
function EncodeSubtree(name: J, timestampDec: str, origin: str, size: int, rootBytes: seq<int>): seq<int> {
  var nameB := Utf8(EncArg(name));
  var originB := Utf8(origin);
  [115, 117, 98, 116, 114, 101, 101, 47, 118, 49, 10, 0] +
  [|nameB| % 256] + nameB + U64Bytes(DigitsValue(timestampDec)) +
  [|originB| % 256] + originB + U64Bytes(0) + U64Bytes(size) + PadRight(rootBytes, 32)
}
function EdMsg(timestamp: str, noteText: str): seq<int> {
  Utf8(U("cosignature/v1\ntime ") + timestamp + [10] + noteText)
}
function SigValidOf(r: Resolved, p: PNote, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool): bool {
  if r.err.SS? || !r.present || !r.keyid_match then false
  else if r.algorithm == U("ml-dsa-44") then
    M(r.sig, EncodeSubtree(r.name, r.timestamp, PNoteOrigin(p), PNoteSize(p), PNoteRootBytes(p)), r.rawPub)
  else if r.algorithm == U("ed25519") then
    E(r.sig, EdMsg(r.timestamp, PNoteText(p)), r.rawPub)
  else false
}
function SigTypeStr(r: Resolved): str {
  if r.algorithm == U("ml-dsa-44") then U("0x06") else U("0x04")
}
function MsgForm(r: Resolved): MStr {
  if !r.keyid_match then SN
  else if r.algorithm == U("ml-dsa-44") then SS(U("cosigned-subtree/v1"))
  else SS(U("cosignature/v1-text"))
}
function SameJ(a: J, b: J): bool {
  (a.JNull? && b.JNull?) || (a.JUndef? && b.JUndef?) || (a.JNaN? && b.JNaN?) ||
  (a.JBool? && b.JBool? && a.b == b.b) || (a.JNum? && b.JNum? && a.t == b.t) || (a.JBig? && b.JBig? && a.big == b.big) ||
  (a.JStr? && b.JStr? && a.s == b.s) || (a.JPosInf? && b.JPosInf?) || (a.JNegInf? && b.JNegInf?)
}
function NameInList(v: J, seen: seq<J>): bool { exists i | 0 <= i < |seen| :: SameJ(v, seen[i]) }
function CountValidFrom(pp: Opt, p: PNote, i: nat, seen: seq<J>, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool): int
  decreases |WitnessKeys(pp)| - i
{
  var keys := WitnessKeys(pp);
  if i >= |keys| then 0 else
  var r := ResolveWitness(pp, PNoteSigLines(p), i, H);
  var v := SigValidOf(r, p, H, E, M);
  if v && !NameInList(r.name, seen) then
    1 + CountValidFrom(pp, p, i + 1, seen + [r.name], H, E, M)
  else CountValidFrom(pp, p, i + 1, seen, H, E, M)
}
function CosEntryAt(pp: Opt, p: PNote, i: nat, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool): CosSig {
  var r := ResolveWitness(pp, PNoteSigLines(p), i, H);
  if r.err.SS? || !r.present then
    CosSigErr(r.name, r.algorithm, r.present, false, r.keyid_match, if r.err.SS? then r.err.s else U("no cosignature line matched this witness name"))
  else
    CosSigOk(r.name, r.algorithm, true, r.keyid_match, r.timestamp, SigValidOf(r, p, H, E, M), SigTypeStr(r), MsgForm(r))
}
function CosListFrom(pp: Opt, p: PNote, i: nat, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool): seq<CosSig>
  decreases |WitnessKeys(pp)| - i
{
  var keys := WitnessKeys(pp);
  if i >= |keys| then [] else [CosEntryAt(pp, p, i, H, E, M)] + CosListFrom(pp, p, i + 1, H, E, M)
}
function CosListOf(pp: Opt, p: PNote, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool): seq<CosSig> {
  CosListFrom(pp, p, 0, H, E, M)
}
function ValidCountOf(pp: Opt, p: PNote, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool): int {
  CountValidFrom(pp, p, 0, [], H, E, M)
}


function CosNotProvenRule(): seq<NotProven> {
  [NotProven(U("Log honesty or completeness"), U("A witness cosignature closes anchor equivocation (one root shown to two verifiers) but says nothing about whether the log operator omitted entries or is otherwise dishonest.")),
   NotProven(U("Witness key ownership"), U("This tool verifies signatures against the pinned public keys supplied by the caller. It does not establish that those keys belong to the parties they claim to be — that trust decision is made before pinning, not by this verification.")),
   NotProven(U("Inclusion of any specific artifact leaf"), U("This tool verifies the checkpoint root and its witness cosignatures only. It does not recompute or verify a Merkle inclusion path for any individual leaf (see SPEC.md §20.1 for that check)."))]
}
function ConNotProvenRule(): seq<NotProven> {
  [NotProven(U("Log honesty before the old checkpoint"), U("A consistency proof shows the new tree is an append-only extension of the old tree. It says nothing about whether entries older than the old checkpoint were ever honestly logged.")),
   NotProven(U("Authenticity of either checkpoint"), U("This mode assumes both checkpoint notes are ones you already trust (e.g. each independently verified via its own witness cosignatures — see this tool's cosignature mode). It does not re-verify signatures over either checkpoint here.")),
   NotProven(U("Inclusion of any specific artifact leaf"), U("This mode verifies only that the new tree extends the old tree without rewriting it. It does not verify a Merkle inclusion path for any individual leaf (see SPEC.md §20.1 for that check)."))]
}
function ResolveWitnessRule(pp: Opt, sigs: seq<SigLine>, i: nat, H: seq<int> -> seq<int>): Resolved {
  var wk := WitnessAt(pp, i);
  var name := WitnessName(wk);
  var alg := WitnessAlg(wk);
  if alg != U("ed25519") && alg != U("ml-dsa-44") then
    Resolved(SS(U("unsupported algorithm (expected ed25519 or ml-dsa-44)")), name, alg, false, false, [], [], AlgByteOf(alg), [])
  else
    var pub := B64FromVal(WitnessPub(wk));
    if pub.B64Bad? then
      Resolved(SS(U("public_key_b64 is not valid base64")), name, alg, false, false, [], [], AlgByteOf(alg), [])
    else
      var sg := FindLastSig(sigs, JStrField(name), 0, NoSig);
      if sg.NoSig? then
        Resolved(SN, name, alg, false, false, [], [], AlgByteOf(alg), [])
      else
        var blob := B64FromStr(sg.blob);
        if blob.B64Bad? then
          Resolved(SS(U("signature blob is not valid base64")), name, alg, true, false, [], [], AlgByteOf(alg), [])
        else if |blob.bytes| < 13 then
          Resolved(SS(U("cosignature/v1 blob too short (need keyid[4] + timestamp[8] + signature)")), name, alg, true, false, [], [], AlgByteOf(alg), [])
        else
          var bb := blob.bytes;
          var keyId := bb[..4];
          var tsBytes := bb[4..12];
          var sig := bb[12..];
          var raw := B64Bytes(pub);
          var expected := TakeFirst(H(KeyIdMsg(name, AlgByteOf(alg), raw)), 4);
          Resolved(SN, name, alg, true, BytesEqual(keyId, expected), NatStr(BigEndian64(tsBytes)), sig, AlgByteOf(alg), raw)
}
function SigValidRule(r: Resolved, p: PNote, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool): bool {
  if r.err.SS? || !r.present || !r.keyid_match then false
  else if r.algorithm == U("ml-dsa-44") then
    M(r.sig, EncodeSubtree(r.name, r.timestamp, PNoteOrigin(p), PNoteSize(p), PNoteRootBytes(p)), r.rawPub)
  else if r.algorithm == U("ed25519") then
    E(r.sig, EdMsg(r.timestamp, PNoteText(p)), r.rawPub)
  else false
}
function CountValidRuleFrom(pp: Opt, p: PNote, i: nat, seen: seq<J>, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool): int
  decreases |WitnessKeys(pp)| - i
{
  var keys := WitnessKeys(pp);
  if i >= |keys| then 0 else
  var r := ResolveWitnessRule(pp, PNoteSigLines(p), i, H);
  var v := SigValidRule(r, p, H, E, M);
  if v && !NameInList(r.name, seen) then
    1 + CountValidRuleFrom(pp, p, i + 1, seen + [r.name], H, E, M)
  else CountValidRuleFrom(pp, p, i + 1, seen, H, E, M)
}
function ValidCountRule(pp: Opt, p: PNote, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool): int {
  CountValidRuleFrom(pp, p, 0, [], H, E, M)
}
function CosEntryRuleAt(pp: Opt, p: PNote, i: nat, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool): CosSig {
  var r := ResolveWitnessRule(pp, PNoteSigLines(p), i, H);
  if r.err.SS? || !r.present then
    CosSigErr(r.name, r.algorithm, r.present, false, r.keyid_match, if r.err.SS? then r.err.s else U("no cosignature line matched this witness name"))
  else
    CosSigOk(r.name, r.algorithm, true, r.keyid_match, r.timestamp, SigValidRule(r, p, H, E, M), if r.algorithm == U("ml-dsa-44") then U("0x06") else U("0x04"), if !r.keyid_match then SN else if r.algorithm == U("ml-dsa-44") then SS(U("cosigned-subtree/v1")) else SS(U("cosignature/v1-text")))
}
function CosListRuleFrom(pp: Opt, p: PNote, i: nat, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool): seq<CosSig>
  decreases |WitnessKeys(pp)| - i
{
  var keys := WitnessKeys(pp);
  if i >= |keys| then [] else [CosEntryRuleAt(pp, p, i, H, E, M)] + CosListRuleFrom(pp, p, i + 1, H, E, M)
}
function CosListRule(pp: Opt, p: PNote, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool): seq<CosSig> {
  CosListRuleFrom(pp, p, 0, H, E, M)
}

// ---- RFC 6962 consistency-proof verification ----

datatype ProofRes = ProofRes(ok: bool, reason: MStr)
datatype NodePair = NodePair(n: int, m: int)
datatype StepRes = StepRes(idx: nat, oldHash: seq<int>, newHash: seq<int>) | StepErr(reason: str)
datatype TailRes = TailRes(idx: nat, newHash: seq<int>) | TailErr(reason: str)

function StripPair(n: int, m: int): NodePair decreases (if n < 0 then 0 else n) as nat {
  if n > 0 && n % 2 == 1 then StripPair(n / 2, m / 2) else NodePair(n, m)
}
function HashChildren(H: seq<int> -> seq<int>, left: seq<int>, right: seq<int>): seq<int> {
  H([1] + left + right)
}
function LoopNode(proof: seq<seq<int>>, idx: nat, oldHash: seq<int>, newHash: seq<int>, node: int, lastNode: int, H: seq<int> -> seq<int>): StepRes
  decreases (if node < 0 then 0 else node) as nat
{
  if node <= 0 then StepRes(idx, oldHash, newHash)
  else if node % 2 == 1 then
    if idx >= |proof| then StepErr(U("consistency proof is too short"))
    else
      var h := proof[idx];
      LoopNode(proof, idx + 1, HashChildren(H, h, oldHash), HashChildren(H, h, newHash), node / 2, lastNode / 2, H)
  else if node < lastNode then
    if idx >= |proof| then StepErr(U("consistency proof is too short"))
    else
      var h := proof[idx];
      LoopNode(proof, idx + 1, oldHash, HashChildren(H, newHash, h), node / 2, lastNode / 2, H)
  else LoopNode(proof, idx, oldHash, newHash, node / 2, lastNode / 2, H)
}
function TailNode(proof: seq<seq<int>>, idx: nat, newHash: seq<int>, lastNode: int, H: seq<int> -> seq<int>): TailRes
  decreases (if lastNode < 0 then 0 else lastNode) as nat
{
  if lastNode <= 0 then TailRes(idx, newHash)
  else if idx >= |proof| then TailErr(U("consistency proof is too short"))
  else
    var h := proof[idx];
    TailNode(proof, idx + 1, HashChildren(H, newHash, h), lastNode / 2, H)
}
function VerifyProof(proof: seq<seq<int>>, n1: int, n2: int, r1: seq<int>, r2: seq<int>, H: seq<int> -> seq<int>): ProofRes {
  if n1 == n2 then
    if |proof| != 0 then ProofRes(false, SS(U("equal-size checkpoints must carry an empty consistency proof")))
    else if !BytesEqual(r1, r2) then ProofRes(false, SS(U("equal-size checkpoints have different roots")))
    else ProofRes(true, SN)
  else if n1 == 0 then
    if |proof| != 0 then ProofRes(false, SS(U("a consistency proof from an empty log must be empty")))
    else ProofRes(true, SN)
  else
    var np := StripPair(n1 - 1, n2 - 1);
    if |proof| == 0 then ProofRes(false, SS(U("consistency proof is empty")))
    else
      var idx0: nat := if np.n > 0 then 1 else 0;
      var nh0: seq<int> := if np.n > 0 then proof[0] else r1;
      var oh0: seq<int> := if np.n > 0 then proof[0] else r1;
      var lr := LoopNode(proof, idx0, oh0, nh0, np.n, np.m, H);
      if lr.StepErr? then ProofRes(false, SS(lr.reason))
      else if !BytesEqual(lr.oldHash, r1) then ProofRes(false, SS(U("proof does not reconstruct the old checkpoint root (the old tree was not a prefix of the new tree)")))
      else
        var tr := TailNode(proof, lr.idx, lr.newHash, np.m, H);
        if tr.TailErr? then ProofRes(false, SS(tr.reason))
        else if !BytesEqual(tr.newHash, r2) then ProofRes(false, SS(U("proof does not reconstruct the new checkpoint root")))
        else if tr.idx != |proof| then ProofRes(false, SS(U("consistency proof has unused trailing elements")))
        else ProofRes(true, SN)
}
function LoopNodeRule(proof: seq<seq<int>>, idx: nat, oldHash: seq<int>, newHash: seq<int>, node: int, lastNode: int, H: seq<int> -> seq<int>): StepRes
  decreases (if node < 0 then 0 else node) as nat
{
  if node <= 0 then StepRes(idx, oldHash, newHash)
  else if node % 2 == 1 then
    if idx >= |proof| then StepErr(U("consistency proof is too short"))
    else
      var h := proof[idx];
      LoopNodeRule(proof, idx + 1, H([1] + h + oldHash), H([1] + h + newHash), node / 2, lastNode / 2, H)
  else if node < lastNode then
    if idx >= |proof| then StepErr(U("consistency proof is too short"))
    else
      var h := proof[idx];
      LoopNodeRule(proof, idx + 1, oldHash, H([1] + newHash + h), node / 2, lastNode / 2, H)
  else LoopNodeRule(proof, idx, oldHash, newHash, node / 2, lastNode / 2, H)
}
function TailNodeRule(proof: seq<seq<int>>, idx: nat, newHash: seq<int>, lastNode: int, H: seq<int> -> seq<int>): TailRes
  decreases (if lastNode < 0 then 0 else lastNode) as nat
{
  if lastNode <= 0 then TailRes(idx, newHash)
  else if idx >= |proof| then TailErr(U("consistency proof is too short"))
  else
    var h := proof[idx];
    TailNodeRule(proof, idx + 1, H([1] + newHash + h), lastNode / 2, H)
}
function VerifyProofRule(proof: seq<seq<int>>, n1: int, n2: int, r1: seq<int>, r2: seq<int>, H: seq<int> -> seq<int>): ProofRes {
  if n1 == n2 then
    if |proof| != 0 then ProofRes(false, SS(U("equal-size checkpoints must carry an empty consistency proof")))
    else if !BytesEqual(r1, r2) then ProofRes(false, SS(U("equal-size checkpoints have different roots")))
    else ProofRes(true, SN)
  else if n1 == 0 then
    if |proof| != 0 then ProofRes(false, SS(U("a consistency proof from an empty log must be empty")))
    else ProofRes(true, SN)
  else
    var np := StripPair(n1 - 1, n2 - 1);
    if |proof| == 0 then ProofRes(false, SS(U("consistency proof is empty")))
    else
      var idx0: nat := if np.n > 0 then 1 else 0;
      var nh0: seq<int> := if np.n > 0 then proof[0] else r1;
      var oh0: seq<int> := if np.n > 0 then proof[0] else r1;
      var lr := LoopNodeRule(proof, idx0, oh0, nh0, np.n, np.m, H);
      if lr.StepErr? then ProofRes(false, SS(lr.reason))
      else if !BytesEqual(lr.oldHash, r1) then ProofRes(false, SS(U("proof does not reconstruct the old checkpoint root (the old tree was not a prefix of the new tree)")))
      else
        var tr := TailNodeRule(proof, lr.idx, lr.newHash, np.m, H);
        if tr.TailErr? then ProofRes(false, SS(tr.reason))
        else if !BytesEqual(tr.newHash, r2) then ProofRes(false, SS(U("proof does not reconstruct the new checkpoint root")))
        else if tr.idx != |proof| then ProofRes(false, SS(U("consistency proof has unused trailing elements")))
        else ProofRes(true, SN)
}

// ---- Consistency proof input parsing and preconditions ----

function ProofDecodeError(entries: seq<J>): MStr {
  var firstBad := FirstBadProof(entries, 0);
  if firstBad < |entries| then SS(U("consistency_proof contains a non-base64 entry")) else SN
}
function FirstBadProof(entries: seq<J>, i: nat): nat decreases |entries| - i {
  if i >= |entries| then |entries|
  else
    var b := B64FromVal(entries[i]);
    if b.B64Bad? then i else FirstBadProof(entries, i + 1)
}
function ProofBytesUpTo(entries: seq<J>, i: nat, stop: nat): seq<seq<int>> decreases |entries| - i {
  if i >= |entries| || i >= stop then [] else [B64Bytes(B64FromVal(entries[i]))] + ProofBytesUpTo(entries, i + 1, stop)
}
function ProofBytes(entries: seq<J>): seq<seq<int>> {
  ProofBytesUpTo(entries, 0, FirstBadProof(entries, 0))
}
function OldNote(pp: Opt): PNote { ParseNote(FStr(ObjParams(pp), U("old_checkpoint_note"))) }
function NewNote(pp: Opt): PNote { ParseNote(FStr(ObjParams(pp), U("new_checkpoint_note"))) }
function ConPreOk(pp: Opt): bool {
  var o := OldNote(pp); var n := NewNote(pp);
  o.PNoteOk? && n.PNoteOk? && !ProofDecodeError(FArr(ObjParams(pp), U("consistency_proof"))).SS?
}
function ConStructuralError(pp: Opt): MStr {
  var o := OldNote(pp); var n := NewNote(pp);
  var pe := ProofDecodeError(FArr(ObjParams(pp), U("consistency_proof")));
  if o.PNoteErr? then PNoteErrText(o)
  else if n.PNoteErr? then PNoteErrText(n)
  else if pe.SS? then pe
  else if !o.PNoteOk? || !n.PNoteOk? then SS(U("input validation failed"))
  else SN
}
function ConStructuralErrorRule(pp: Opt): MStr {
  var o := ParseNote(FStr(ObjParams(pp), U("old_checkpoint_note")));
  var n := ParseNote(FStr(ObjParams(pp), U("new_checkpoint_note")));
  var e := ProofDecodeError(FArr(ObjParams(pp), U("consistency_proof")));
  if o.PNoteErr? then PNoteErrText(o)
  else if n.PNoteErr? then PNoteErrText(n)
  else if e.SS? then e
  else if !o.PNoteOk? || !n.PNoteOk? then SS(U("input validation failed"))
  else SN
}
function ConPreOkRule(pp: Opt): bool {
  var o := ParseNote(FStr(ObjParams(pp), U("old_checkpoint_note")));
  var n := ParseNote(FStr(ObjParams(pp), U("new_checkpoint_note")));
  o.PNoteOk? && n.PNoteOk? && !ProofDecodeError(FArr(ObjParams(pp), U("consistency_proof"))).SS?
}
function ConOriginsMatchRule(pp: Opt): bool {
  var o := ParseNote(FStr(ObjParams(pp), U("old_checkpoint_note")));
  var n := ParseNote(FStr(ObjParams(pp), U("new_checkpoint_note")));
  var lo := Trim(FStr(ObjParams(pp), U("log_origin")));
  ConPreOkRule(pp) && PNoteOrigin(o) == PNoteOrigin(n) && (|lo| == 0 || PNoteOrigin(o) == lo)
}
function ConSizeOrderRule(pp: Opt): bool {
  var o := ParseNote(FStr(ObjParams(pp), U("old_checkpoint_note")));
  var n := ParseNote(FStr(ObjParams(pp), U("new_checkpoint_note")));
  ConPreOkRule(pp) && PNoteSize(n) >= PNoteSize(o)
}
function ConProofResultRule(pp: Opt, H: seq<int> -> seq<int>): ProofRes {
  var o := ParseNote(FStr(ObjParams(pp), U("old_checkpoint_note")));
  var n := ParseNote(FStr(ObjParams(pp), U("new_checkpoint_note")));
  VerifyProofRule(ProofBytes(FArr(ObjParams(pp), U("consistency_proof"))), PNoteSize(o), PNoteSize(n), PNoteRootBytes(o), PNoteRootBytes(n), H)
}
function ConVerifiedRule(pp: Opt, H: seq<int> -> seq<int>): bool {
  ConSizeOrderRule(pp) && ConProofResultRule(pp, H).ok
}
function ConFailureReasonRule(pp: Opt, H: seq<int> -> seq<int>): MStr {
  if !ConPreOkRule(pp) then SN
  else if !ConSizeOrderRule(pp) then SS(U("new checkpoint size must be >= old checkpoint size"))
  else var r := ConProofResultRule(pp, H); if r.ok then SN else r.reason
}
function ConProofStatusRule(pp: Opt, H: seq<int> -> seq<int>): str {
  if ConOriginsMatchRule(pp) && ConVerifiedRule(pp, H) then U("PASS") else U("FAIL")
}

// ---- Cosignature output construction ----

function CosPreOkP(pp: Opt, p: PNote): bool {
  var keys := WitnessKeys(pp);
  var th := Threshold(pp);
  p.PNoteOk? && AnchoredValid(pp) && |keys| > 0 && th >= 1 && th <= |keys|
}
function CosPreOk(pp: Opt): bool { CosPreOkP(pp, ParseNote(FStr(ObjParams(pp), U("checkpoint_note")))) }
function CosPreOkRuleP(pp: Opt, p: PNote): bool {
  var keys := WitnessKeys(pp);
  var th := ThresholdRule(pp);
  p.PNoteOk? && AnchoredValid(pp) && |keys| > 0 && th >= 1 && th <= |keys|
}
function CosPreOkRule(pp: Opt): bool { CosPreOkRuleP(pp, ParseNote(FStr(ObjParams(pp), U("checkpoint_note")))) }
function ThresholdRule(pp: Opt): int {
  var m := TIntValue(Field(ObjParams(pp), U("threshold")));
  if m.IS? then m.v else 1
}
function CosStructuralError(pp: Opt): MStr {
  var p := ParseNote(FStr(ObjParams(pp), U("checkpoint_note")));
  if p.PNoteErr? then PNoteErrText(p)
  else if !CosPreOkP(pp, p) then SS(U("input validation failed"))
  else SN
}
function CosStructuralErrorRule(pp: Opt): MStr {
  var p := ParseNote(FStr(ObjParams(pp), U("checkpoint_note")));
  if p.PNoteErr? then PNoteErrText(p)
  else if !CosPreOkRuleP(pp, p) then SS(U("input validation failed"))
  else SN
}
function CosFailCore(pp: Opt, p: PNote): CosCore {
  CosCore(PNoteOriginOpt(p), PNoteSizeOpt(p), PNoteRootOpt(p), false, false, Threshold(pp), 0, [], U("FAIL"), CosStructuralError(pp), CosNotProvenRule())
}
function CosOkCore(pp: Opt, p: PNote, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool): CosCore {
  var am := PNoteRootHex(p) == AnchoredNorm(pp);
  var lo := Trim(FStr(ObjParams(pp), U("log_origin")));
  var om := |lo| == 0 || PNoteOrigin(p) == lo;
  var vc := ValidCountOf(pp, p, H, E, M);
  var pass := am && om && vc >= Threshold(pp);
  CosCore(SS(PNoteOrigin(p)), IS(PNoteSize(p)), SS(PNoteRootHex(p)), am, om, Threshold(pp), vc, CosListOf(pp, p, H, E, M), if pass then U("PASS") else U("FAIL"), SN, CosNotProvenRule())
}
function CosCompute(pp: Opt, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool): Out {
  var p := ParseNote(FStr(ObjParams(pp), U("checkpoint_note")));
  if !CosPreOkP(pp, p) then CosOut(CosFailCore(pp, p))
  else CosOut(CosOkCore(pp, p, H, E, M))
}

function CosOriginRule(pp: Opt): MStr { PNoteOriginOpt(ParseNote(FStr(ObjParams(pp), U("checkpoint_note")))) }
function CosSizeRule(pp: Opt): MInt { PNoteSizeOpt(ParseNote(FStr(ObjParams(pp), U("checkpoint_note")))) }
function CosRootRule(pp: Opt): MStr { PNoteRootOpt(ParseNote(FStr(ObjParams(pp), U("checkpoint_note")))) }
function CosAnchoredMatchRule(pp: Opt): bool {
  var p := ParseNote(FStr(ObjParams(pp), U("checkpoint_note")));
  CosPreOkRuleP(pp, p) && PNoteRootHex(p) == AnchoredNorm(pp)
}
function CosOriginMatchRule(pp: Opt): bool {
  var p := ParseNote(FStr(ObjParams(pp), U("checkpoint_note")));
  var lo := Trim(FStr(ObjParams(pp), U("log_origin")));
  CosPreOkRuleP(pp, p) && (|lo| == 0 || PNoteOrigin(p) == lo)
}
function CosValidCountRule(pp: Opt, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool): int {
  var p := ParseNote(FStr(ObjParams(pp), U("checkpoint_note")));
  if CosPreOkRuleP(pp, p) then ValidCountRule(pp, p, H, E, M) else 0
}
function CosCosListRule(pp: Opt, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool): seq<CosSig> {
  var p := ParseNote(FStr(ObjParams(pp), U("checkpoint_note")));
  if CosPreOkRuleP(pp, p) then CosListRule(pp, p, H, E, M) else []
}
function CosWitnessResultRule(pp: Opt, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool): str {
  var p := ParseNote(FStr(ObjParams(pp), U("checkpoint_note")));
  var lo := Trim(FStr(ObjParams(pp), U("log_origin")));
  if CosPreOkRuleP(pp, p) && PNoteRootHex(p) == AnchoredNorm(pp) && (|lo| == 0 || PNoteOrigin(p) == lo) && ValidCountRule(pp, p, H, E, M) >= ThresholdRule(pp) then U("PASS") else U("FAIL")
}

// ---- Consistency output construction ----

function ConOldOriginRule(pp: Opt): MStr { PNoteOriginOpt(ParseNote(FStr(ObjParams(pp), U("old_checkpoint_note")))) }
function ConOldSizeRule(pp: Opt): MInt { PNoteSizeOpt(ParseNote(FStr(ObjParams(pp), U("old_checkpoint_note")))) }
function ConOldRootRule(pp: Opt): MStr { PNoteRootOpt(ParseNote(FStr(ObjParams(pp), U("old_checkpoint_note")))) }
function ConNewOriginRule(pp: Opt): MStr { PNoteOriginOpt(ParseNote(FStr(ObjParams(pp), U("new_checkpoint_note")))) }
function ConNewSizeRule(pp: Opt): MInt { PNoteSizeOpt(ParseNote(FStr(ObjParams(pp), U("new_checkpoint_note")))) }
function ConNewRootRule(pp: Opt): MStr { PNoteRootOpt(ParseNote(FStr(ObjParams(pp), U("new_checkpoint_note")))) }
function ConCompute(pp: Opt, H: seq<int> -> seq<int>): Out {
  var o := OldNote(pp);
  var n := NewNote(pp);
  var entries := FArr(ObjParams(pp), U("consistency_proof"));
  if !ConPreOk(pp) then
    ConOut(ConCore(U("consistency_proof"), PNoteOriginOpt(o), PNoteSizeOpt(o), PNoteRootOpt(o),
      PNoteOriginOpt(n), PNoteSizeOpt(n), PNoteRootOpt(n), false, false, false, SN, U("FAIL"),
      ConStructuralError(pp), ConNotProvenRule()))
  else
    var lo := Trim(FStr(ObjParams(pp), U("log_origin")));
    var om := PNoteOrigin(o) == PNoteOrigin(n) && (|lo| == 0 || PNoteOrigin(o) == lo);
    var so := PNoteSize(n) >= PNoteSize(o);
    var res := if so then VerifyProof(ProofBytes(entries), PNoteSize(o), PNoteSize(n), PNoteRootBytes(o), PNoteRootBytes(n), H) else ProofRes(false, SN);
    var cv := so && res.ok;
    var reason := if !so then SS(U("new checkpoint size must be >= old checkpoint size")) else if res.ok then SN else res.reason;
    var pass := om && so && cv;
    ConOut(ConCore(U("consistency_proof"), SS(PNoteOrigin(o)), IS(PNoteSize(o)), SS(PNoteRootHex(o)),
      SS(PNoteOrigin(n)), IS(PNoteSize(n)), SS(PNoteRootHex(n)), om, so, cv, reason,
      if pass then U("PASS") else U("FAIL"), SN, ConNotProvenRule()))
}

// ---- Equivalence lemmas between recursive implementation and rule forms ----

lemma CountValidEq(pp: Opt, p: PNote, i: nat, seen: seq<J>, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool)
  ensures CountValidFrom(pp, p, i, seen, H, E, M) == CountValidRuleFrom(pp, p, i, seen, H, E, M)
  decreases |WitnessKeys(pp)| - i
{
  var keys := WitnessKeys(pp);
  if i < |keys| {
    assert ResolveWitness(pp, PNoteSigLines(p), i, H) == ResolveWitnessRule(pp, PNoteSigLines(p), i, H);
    var r := ResolveWitness(pp, PNoteSigLines(p), i, H);
    var v := SigValidOf(r, p, H, E, M);
    assert v == SigValidRule(r, p, H, E, M);
    if v && !NameInList(r.name, seen) {
      CountValidEq(pp, p, i + 1, seen + [r.name], H, E, M);
    } else {
      CountValidEq(pp, p, i + 1, seen, H, E, M);
    }
  }
}

lemma CosListEq(pp: Opt, p: PNote, i: nat, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool)
  ensures CosListFrom(pp, p, i, H, E, M) == CosListRuleFrom(pp, p, i, H, E, M)
  decreases |WitnessKeys(pp)| - i
{
  var keys := WitnessKeys(pp);
  if i < |keys| {
    assert ResolveWitness(pp, PNoteSigLines(p), i, H) == ResolveWitnessRule(pp, PNoteSigLines(p), i, H);
    assert CosEntryAt(pp, p, i, H, E, M) == CosEntryRuleAt(pp, p, i, H, E, M);
    CosListEq(pp, p, i + 1, H, E, M);
  }
}

lemma LoopNodeEq(proof: seq<seq<int>>, idx: nat, oldHash: seq<int>, newHash: seq<int>, node: int, lastNode: int, H: seq<int> -> seq<int>)
  ensures LoopNode(proof, idx, oldHash, newHash, node, lastNode, H) == LoopNodeRule(proof, idx, oldHash, newHash, node, lastNode, H)
  decreases (if node < 0 then 0 else node) as nat
{
  if node > 0 {
    if node % 2 == 1 {
      if idx < |proof| {
        var h := proof[idx];
        LoopNodeEq(proof, idx + 1, HashChildren(H, h, oldHash), HashChildren(H, h, newHash), node / 2, lastNode / 2, H);
      }
    } else if node < lastNode {
      if idx < |proof| {
        var h := proof[idx];
        LoopNodeEq(proof, idx + 1, oldHash, HashChildren(H, newHash, h), node / 2, lastNode / 2, H);
      }
    } else {
      LoopNodeEq(proof, idx, oldHash, newHash, node / 2, lastNode / 2, H);
    }
  }
}

lemma TailNodeEq(proof: seq<seq<int>>, idx: nat, newHash: seq<int>, lastNode: int, H: seq<int> -> seq<int>)
  ensures TailNode(proof, idx, newHash, lastNode, H) == TailNodeRule(proof, idx, newHash, lastNode, H)
  decreases (if lastNode < 0 then 0 else lastNode) as nat
{
  if lastNode > 0 && idx < |proof| {
    var h := proof[idx];
    TailNodeEq(proof, idx + 1, HashChildren(H, newHash, h), lastNode / 2, H);
  }
}

lemma VerifyProofEq(proof: seq<seq<int>>, n1: int, n2: int, r1: seq<int>, r2: seq<int>, H: seq<int> -> seq<int>)
  ensures VerifyProof(proof, n1, n2, r1, r2, H) == VerifyProofRule(proof, n1, n2, r1, r2, H)
{
  if n1 != n2 && n1 != 0 && |proof| != 0 {
    var np := StripPair(n1 - 1, n2 - 1);
    var idx0: nat := if np.n > 0 then 1 else 0;
    var nh0: seq<int> := if np.n > 0 then proof[0] else r1;
    var oh0: seq<int> := if np.n > 0 then proof[0] else r1;
    LoopNodeEq(proof, idx0, oh0, nh0, np.n, np.m, H);
    var lr := LoopNode(proof, idx0, oh0, nh0, np.n, np.m, H);
    if lr.StepRes? && BytesEqual(lr.oldHash, r1) {
      TailNodeEq(proof, lr.idx, lr.newHash, np.m, H);
    }
  }
}

// ---- Entry point and properties ----

method TwinCompute(pp: Opt, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool) returns (o: Out)
  ensures o.Outside? <==> IsOutside(pp)
  ensures o.Threw? <==> (!IsOutside(pp) && CosMode(pp) && CosPreOk(pp) && AnyThrowCos(pp, ParseNote(FStr(ObjParams(pp), U("checkpoint_note"))), H))
  ensures o.CosOut? <==> (!IsOutside(pp) && CosMode(pp) && !o.Threw?)
  ensures o.CosOut? ==> o.cos.origin == CosOriginRule(pp)
  ensures o.CosOut? ==> o.cos.noteSize == CosSizeRule(pp)
  ensures o.CosOut? ==> o.cos.noteRootHash == CosRootRule(pp)
  ensures o.CosOut? ==> o.cos.anchoredHashMatch == CosAnchoredMatchRule(pp)
  ensures o.CosOut? ==> o.cos.originMatch == CosOriginMatchRule(pp)
  ensures o.CosOut? ==> o.cos.threshold == ThresholdRule(pp)
  ensures o.CosOut? ==> o.cos.validWitnessCount == CosValidCountRule(pp, H, E, M)
  ensures o.CosOut? ==> o.cos.cosignatures == CosCosListRule(pp, H, E, M)
  ensures o.CosOut? ==> o.cos.witnessVerificationResult == CosWitnessResultRule(pp, H, E, M)
  ensures o.CosOut? ==> o.cos.structuralError == CosStructuralErrorRule(pp)
  ensures o.CosOut? ==> o.cos.notProven == CosNotProvenRule()
  ensures o.ConOut? ==> o.con.mode == U("consistency_proof")
  ensures o.ConOut? ==> o.con.oldOrigin == ConOldOriginRule(pp)
  ensures o.ConOut? ==> o.con.oldSize == ConOldSizeRule(pp)
  ensures o.ConOut? ==> o.con.oldRootHash == ConOldRootRule(pp)
  ensures o.ConOut? ==> o.con.newOrigin == ConNewOriginRule(pp)
  ensures o.ConOut? ==> o.con.newSize == ConNewSizeRule(pp)
  ensures o.ConOut? ==> o.con.newRootHash == ConNewRootRule(pp)
  ensures o.ConOut? ==> o.con.originMatch == ConOriginsMatchRule(pp)
  ensures o.ConOut? ==> o.con.sizeOrderValid == ConSizeOrderRule(pp)
  ensures o.ConOut? ==> o.con.consistencyVerified == ConVerifiedRule(pp, H)
  ensures o.ConOut? ==> o.con.consistencyFailureReason == ConFailureReasonRule(pp, H)
  ensures o.ConOut? ==> o.con.consistencyProofResult == ConProofStatusRule(pp, H)
  ensures o.ConOut? ==> o.con.structuralError == ConStructuralErrorRule(pp)
  ensures o.ConOut? ==> o.con.notProven == ConNotProvenRule()
{
  if IsOutside(pp) {
    o := Outside;
  } else if CosMode(pp) && CosPreOk(pp) && AnyThrowCos(pp, ParseNote(FStr(ObjParams(pp), U("checkpoint_note"))), H) {
    o := Threw;
  } else if CosMode(pp) {
    var p := ParseNote(FStr(ObjParams(pp), U("checkpoint_note")));
    if CosPreOkP(pp, p) {
      CountValidEq(pp, p, 0, [], H, E, M);
      CosListEq(pp, p, 0, H, E, M);
    }
    o := CosCompute(pp, H, E, M);
  } else {
    if ConPreOk(pp) {
      var oldN := OldNote(pp);
      var newN := NewNote(pp);
      var entries := FArr(ObjParams(pp), U("consistency_proof"));
      if PNoteSize(newN) >= PNoteSize(oldN) {
        VerifyProofEq(ProofBytes(entries), PNoteSize(oldN), PNoteSize(newN), PNoteRootBytes(oldN), PNoteRootBytes(newN), H);
      }
    }
    o := ConCompute(pp, H);
  }
}

method TwinComputeFull(pp: Opt, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool) returns (o: Out) {
  o := TwinCompute(pp, H, E, M);
}

method AssertSpec(pp: Opt, H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool) {
  hide *;
  var o := TwinCompute(pp, H, E, M);
  assert o.Outside? <==> IsOutside(pp);
  assert o.Threw? <==> (!IsOutside(pp) && CosMode(pp) && CosPreOk(pp) && AnyThrowCos(pp, ParseNote(FStr(ObjParams(pp), U("checkpoint_note"))), H));
  assert o.CosOut? <==> (!IsOutside(pp) && CosMode(pp) && !o.Threw?);
  assert o.CosOut? ==> o.cos.origin == CosOriginRule(pp);
  assert o.CosOut? ==> o.cos.noteSize == CosSizeRule(pp);
  assert o.CosOut? ==> o.cos.noteRootHash == CosRootRule(pp);
  assert o.CosOut? ==> o.cos.anchoredHashMatch == CosAnchoredMatchRule(pp);
  assert o.CosOut? ==> o.cos.originMatch == CosOriginMatchRule(pp);
  assert o.CosOut? ==> o.cos.threshold == ThresholdRule(pp);
  assert o.CosOut? ==> o.cos.validWitnessCount == CosValidCountRule(pp, H, E, M);
  assert o.CosOut? ==> o.cos.cosignatures == CosCosListRule(pp, H, E, M);
  assert o.CosOut? ==> o.cos.witnessVerificationResult == CosWitnessResultRule(pp, H, E, M);
  assert o.CosOut? ==> o.cos.structuralError == CosStructuralErrorRule(pp);
  assert o.CosOut? ==> o.cos.notProven == CosNotProvenRule();
  assert o.ConOut? ==> o.con.mode == U("consistency_proof");
  assert o.ConOut? ==> o.con.oldOrigin == ConOldOriginRule(pp);
  assert o.ConOut? ==> o.con.oldSize == ConOldSizeRule(pp);
  assert o.ConOut? ==> o.con.oldRootHash == ConOldRootRule(pp);
  assert o.ConOut? ==> o.con.newOrigin == ConNewOriginRule(pp);
  assert o.ConOut? ==> o.con.newSize == ConNewSizeRule(pp);
  assert o.ConOut? ==> o.con.newRootHash == ConNewRootRule(pp);
  assert o.ConOut? ==> o.con.originMatch == ConOriginsMatchRule(pp);
  assert o.ConOut? ==> o.con.sizeOrderValid == ConSizeOrderRule(pp);
  assert o.ConOut? ==> o.con.consistencyVerified == ConVerifiedRule(pp, H);
  assert o.ConOut? ==> o.con.consistencyFailureReason == ConFailureReasonRule(pp, H);
  assert o.ConOut? ==> o.con.consistencyProofResult == ConProofStatusRule(pp, H);
  assert o.ConOut? ==> o.con.structuralError == ConStructuralErrorRule(pp);
  assert o.ConOut? ==> o.con.notProven == ConNotProvenRule();
}

lemma ExampleEmptyCosignature(H: seq<int> -> seq<int>, E: (seq<int>, seq<int>, seq<int>) -> bool, M: (seq<int>, seq<int>, seq<int>) -> bool)
  ensures !IsOutside(Some(JObj([])))
  ensures CosMode(Some(JObj([])))
  ensures !CosPreOk(Some(JObj([])))
  ensures CosCompute(Some(JObj([])), H, E, M) == CosOut(CosCore(SN, IN, SN, false, false, 1, 0, [], U("FAIL"), SS(U("note has no header/signature separator (blank line)")), CosNotProvenRule()))
{
  var pp := Some(JObj([]));
  assert ObjParams(pp) == [];
  assert Find([], U("mode")) == None;
  assert Field([], U("mode")) == JUndef;
  assert FStr([], U("mode")) == [];
  assert Find([], U("threshold")) == None;
  assert Find([], U("checkpoint_note")) == None;
  assert FindSep([], 0) == -1;
  assert ParseNote([]) == PNoteErr(U("note has no header/signature separator (blank line)"));
}

lemma ExampleEmptyConsistency(H: seq<int> -> seq<int>)
  ensures !IsOutside(Some(JObj([(U("mode"), JStr(U("consistency_proof")))])))
  ensures ConMode(Some(JObj([(U("mode"), JStr(U("consistency_proof")))])))
  ensures !ConPreOk(Some(JObj([(U("mode"), JStr(U("consistency_proof")))])))
  ensures ConCompute(Some(JObj([(U("mode"), JStr(U("consistency_proof")))])), H) == ConOut(ConCore(U("consistency_proof"), SN, IN, SN, SN, IN, SN, false, false, false, SN, U("FAIL"), SS(U("note has no header/signature separator (blank line)")), ConNotProvenRule()))
{
  var m := [(U("mode"), JStr(U("consistency_proof")))];
  var pp := Some(JObj(m));
  assert ObjParams(pp) == m;
  assert Find(m, U("mode")) == Some(JStr(U("consistency_proof")));
  assert FStr(m, U("mode")) == U("consistency_proof");
  assert Find(m, U("old_checkpoint_note")) == None;
  assert Find(m, U("new_checkpoint_note")) == None;
  assert Find(m, U("consistency_proof")) == None;
  assert FindSep([], 0) == -1;
  assert ParseNote([]) == PNoteErr(U("note has no header/signature separator (blank line)"));
  assert FirstBadProof([], 0) == 0;
}

lemma ExampleTrimAndBase64()
  ensures Trim([160]) == []
  ensures Trim([160, 49, 160]) == [49]
  ensures B64FromStr(U("AB==")) == B64Ok([0])
  ensures B64FromStr(U("AA=")) == B64Bad
{
  var s := U("AB==");
  assert s == [65, 66, 61, 61];
  assert Trim(s) == [65, 66, 61, 61];
  assert RemoveAsciiWsFrom(s, 4) == [];
  assert RemoveAsciiWsFrom(s, 3) == [61];
  assert RemoveAsciiWsFrom(s, 2) == [61, 61];
  assert RemoveAsciiWsFrom(s, 1) == [66, 61, 61];
  assert RemoveAsciiWsFrom(s, 0) == [65, 66, 61, 61];
  assert StripPad(s) == [65, 66];
  var bad := U("AA=");
  assert bad == [65, 65, 61];
  assert Trim(bad) == [65, 65, 61];
  assert RemoveAsciiWsFrom(bad, 3) == [];
  assert RemoveAsciiWsFrom(bad, 2) == [61];
  assert RemoveAsciiWsFrom(bad, 1) == [65, 61];
  assert RemoveAsciiWsFrom(bad, 0) == [65, 65, 61];
  assert StripPad(bad) == [65, 65, 61];
  assert !AllB64(bad, 2);
  assert !AllB64(bad, 1);
  assert !AllB64(bad, 0);
}
