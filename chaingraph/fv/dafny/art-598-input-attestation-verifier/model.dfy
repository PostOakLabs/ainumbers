// Input attestation verifier model.
// Models compute(pp) output_payload fields: RFC 6901 JSON Pointer resolution,
// canonical JSON encoding and UTF-8 serialization, SHA-256 digest binding,
// RFC 3161 CMS DER messageImprint and GeneralizedTime checks, C2PA manifest
// structural checks, VC 2.0 eddsa-jcs-2022 structural and Ed25519 checks,
// zkTLS structural checks, and freshness evaluation.

datatype StrInput =
  | SStr(s: seq<char>)
  | SMissing
  | SNull
  | SWrongType

datatype OptStr =
  | NoStr
  | SomeStr(s: seq<char>)

datatype OptInt =
  | NoInt
  | SomeInt(v: int)

datatype OptBytes =
  | NoBytes
  | SomeBytes(bs: seq<int>)

datatype JField = JField(k: seq<char>, v: JVal)

datatype JVal =
  | JNull
  | JBool(b: bool)
  | JNum(raw: seq<char>)
  | JNaN
  | JPosInf
  | JNegInf
  | JStr(s: seq<char>)
  | JArr(items: seq<JVal>)
  | JObj(fields: seq<JField>)

datatype OptJVal =
  | NoJVal
  | SomeJVal(v: JVal)

datatype KeyJson = KeyJson(k: seq<char>, j: seq<char>)

datatype TargetInput =
  | JMissing
  | JPresent(v: JVal)

datatype FreshnessInput =
  | FAbsent
  | FObj(expires_at: StrInput)

datatype AttestEntryInput =
  | AbsentEntry(raw_type: JVal)
  | PresentEntry(
      pointer: StrInput,
      attest_type: JVal,
      proof: JVal,
      source_ref: StrInput,
      freshness: FreshnessInput
    )

datatype AttestListInput =
  | ANotArray
  | AList(items: seq<AttestEntryInput>)

datatype DerNode = DerNode(tag: int, start: int, end: int)

datatype OptDerNode =
  | NoDerNode
  | SomeDerNode(node: DerNode)

datatype OptDerNodes =
  | NoDerNodes
  | SomeDerNodes(nodes: seq<DerNode>)

datatype AttestationOut = AttestationOut(
  pointer: OptStr,
  attestation_type: JVal,
  structural: seq<char>,
  verifiable: seq<char>,
  freshness_status: seq<char>
)

datatype Out = Out(
  zero_attestation_caveat_shown: bool,
  attestation_count: int,
  attestations: seq<AttestationOut>
)

const DID_KEY_PREFIX: seq<char> := "did:key:z"

function IsJsSpace(c: char): bool
{
  var cp := c as int;
  (0x0009 <= cp <= 0x000D) ||
  cp == 0x0020 ||
  cp == 0x00A0 ||
  cp == 0x1680 ||
  (0x2000 <= cp <= 0x200A) ||
  cp == 0x2028 ||
  cp == 0x2029 ||
  cp == 0x202F ||
  cp == 0x205F ||
  cp == 0x3000 ||
  cp == 0xFEFF
}

function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else if IsJsSpace(s[0]) then TrimLeft(s[1..])
  else s
}

function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else if IsJsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1])
  else s
}

function {:opaque} JsTrim(s: seq<char>): seq<char>
{
  TrimRight(TrimLeft(s))
}

function StripJsSpaces(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else if IsJsSpace(s[0]) then StripJsSpaces(s[1..])
  else [s[0]] + StripJsSpaces(s[1..])
}

function StrLt(a: seq<char>, b: seq<char>): bool
  decreases |a|
{
  if |a| == 0 then |b| > 0
  else if |b| == 0 then false
  else if a[0] != b[0] then (a[0] as int) < (b[0] as int)
  else StrLt(a[1..], b[1..])
}

function IsKnownType(t: seq<char>): bool
{
  t == "vc-2.0" || t == "c2pa-manifest" || t == "rfc3161-snapshot" || t == "zktls"
}

function HexDigit(n: int): char
{
  if n == 0 then '0'
  else if n == 1 then '1'
  else if n == 2 then '2'
  else if n == 3 then '3'
  else if n == 4 then '4'
  else if n == 5 then '5'
  else if n == 6 then '6'
  else if n == 7 then '7'
  else if n == 8 then '8'
  else if n == 9 then '9'
  else if n == 10 then 'a'
  else if n == 11 then 'b'
  else if n == 12 then 'c'
  else if n == 13 then 'd'
  else if n == 14 then 'e'
  else 'f'
}

function ByteToHex(b: int): seq<char>
{
  var x := if 0 <= b < 256 then b else 0;
  [HexDigit(x / 16), HexDigit(x % 16)]
}

function {:opaque} BytesToHex(bs: seq<int>): seq<char>
  decreases |bs|
{
  if |bs| == 0 then ""
  else ByteToHex(bs[0]) + BytesToHex(bs[1..])
}

function JsonEscapeChar(c: char): seq<char>
{
  var cp := c as int;
  if c == '"' then "\\\""
  else if c == '\\' then "\\\\"
  else if cp == 0x08 then "\\b"
  else if cp == 0x0C then "\\f"
  else if cp == 0x0A then "\\n"
  else if cp == 0x0D then "\\r"
  else if cp == 0x09 then "\\t"
  else if 0 <= cp < 0x20 then ['\\', 'u', '0', '0', HexDigit(cp / 16), HexDigit(cp % 16)]
  else [c]
}

function JsonEscapeContent(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else JsonEscapeChar(s[0]) + JsonEscapeContent(s[1..])
}

function JsonEscapeStr(s: seq<char>): seq<char>
{
  "\"" + JsonEscapeContent(s) + "\""
}

function InsertKeyJson(x: KeyJson, sorted: seq<KeyJson>): seq<KeyJson>
  decreases |sorted|
{
  if |sorted| == 0 then [x]
  else if StrLt(x.k, sorted[0].k) then [x] + sorted
  else [sorted[0]] + InsertKeyJson(x, sorted[1..])
}

function SortKeyJson(xs: seq<KeyJson>): seq<KeyJson>
  decreases |xs|
{
  if |xs| == 0 then []
  else InsertKeyJson(xs[0], SortKeyJson(xs[1..]))
}

function JoinKeyJson(xs: seq<KeyJson>): seq<char>
  decreases |xs|
{
  if |xs| == 0 then ""
  else if |xs| == 1 then JsonEscapeStr(xs[0].k) + ":" + xs[0].j
  else JsonEscapeStr(xs[0].k) + ":" + xs[0].j + "," + JoinKeyJson(xs[1..])
}

function {:opaque} CanonicalJson(v: JVal): seq<char>
  decreases v
{
  match v {
    case JNull => "null"
    case JBool(b) => if b then "true" else "false"
    case JNum(raw) => raw
    case JNaN => "null"
    case JPosInf => "null"
    case JNegInf => "null"
    case JStr(s) => JsonEscapeStr(s)
    case JArr(items) => "[" + JoinJsonArr(items) + "]"
    case JObj(fields) => "{" + JoinKeyJson(SortKeyJson(CanonFields(fields))) + "}"
  }
}

function JoinJsonArr(items: seq<JVal>): seq<char>
  decreases items
{
  if |items| == 0 then ""
  else if |items| == 1 then CanonicalJson(items[0])
  else CanonicalJson(items[0]) + "," + JoinJsonArr(items[1..])
}

function CanonFields(fields: seq<JField>): seq<KeyJson>
  decreases fields
{
  if |fields| == 0 then []
  else [KeyJson(fields[0].k, CanonicalJson(fields[0].v))] + CanonFields(fields[1..])
}

function Utf8EncodeChar(c: char): seq<int>
{
  var cp := c as int;
  if cp < 0x80 then [cp]
  else if cp < 0x800 then [0xC0 + (cp / 64), 0x80 + (cp % 64)]
  else if cp < 0x10000 then [0xE0 + (cp / 4096), 0x80 + ((cp / 64) % 64), 0x80 + (cp % 64)]
  else [0xF0 + (cp / 262144), 0x80 + ((cp / 4096) % 64), 0x80 + ((cp / 64) % 64), 0x80 + (cp % 64)]
}

function {:opaque} Utf8Encode(s: seq<char>): seq<int>
  decreases |s|
{
  if |s| == 0 then []
  else Utf8EncodeChar(s[0]) + Utf8Encode(s[1..])
}

function FindSlash(s: seq<char>, i: nat): nat
  requires i <= |s|
  ensures i <= FindSlash(s, i) <= |s|
  decreases |s| - i
{
  if i == |s| || s[i] == '/' then i
  else FindSlash(s, i + 1)
}

function SplitSlashFrom(s: seq<char>, i: nat): seq<seq<char>>
  requires i <= |s|
  decreases |s| - i
{
  var j := FindSlash(s, i);
  if j == |s| then [s[i..]]
  else [s[i..j]] + SplitSlashFrom(s, j + 1)
}

function ReplaceTilde1(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else if |s| >= 2 && s[0] == '~' && s[1] == '1' then ['/'] + ReplaceTilde1(s[2..])
  else [s[0]] + ReplaceTilde1(s[1..])
}

function ReplaceTilde0(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else if |s| >= 2 && s[0] == '~' && s[1] == '0' then ['~'] + ReplaceTilde0(s[2..])
  else [s[0]] + ReplaceTilde0(s[1..])
}

function UnescapePointerPart(s: seq<char>): seq<char>
{
  ReplaceTilde0(ReplaceTilde1(s))
}

function LookupField(fields: seq<JField>, key: seq<char>): OptJVal
  decreases |fields|
{
  if |fields| == 0 then NoJVal
  else if fields[0].k == key then SomeJVal(fields[0].v)
  else LookupField(fields[1..], key)
}

function ParseDigitsAcc(s: seq<char>, acc: int): OptInt
  decreases |s|
{
  if |s| == 0 then SomeInt(acc)
  else if '0' <= s[0] <= '9' then ParseDigitsAcc(s[1..], acc * 10 + ((s[0] as int) - ('0' as int)))
  else NoInt
}

function ParseArrIndex(s: seq<char>): OptInt
{
  var t := JsTrim(s);
  if |t| == 0 then SomeInt(0)
  else ParseDigitsAcc(t, 0)
}

function ResolveParts(cur: JVal, parts: seq<seq<char>>): OptJVal
  decreases |parts|
{
  if |parts| == 0 then SomeJVal(cur)
  else
    var part := UnescapePointerPart(parts[0]);
    match cur {
      case JObj(fields) =>
        match LookupField(fields, part) {
          case NoJVal => NoJVal
          case SomeJVal(next) => ResolveParts(next, parts[1..])
        }
      case JArr(items) =>
        match ParseArrIndex(part) {
          case NoInt => NoJVal
          case SomeInt(idx) =>
            if 0 <= idx < |items| then ResolveParts(items[idx], parts[1..])
            else NoJVal
        }
      case _ => NoJVal
    }
}

function {:opaque} ResolvePointer(doc: JVal, pointer: seq<char>): OptJVal
{
  if |pointer| == 0 || pointer[0] != '/' then NoJVal
  else ResolveParts(doc, SplitSlashFrom(pointer[1..], 0))
}

function B64Val(c: char): int
{
  var cp := c as int;
  if 'A' <= c <= 'Z' then cp - ('A' as int)
  else if 'a' <= c <= 'z' then cp - ('a' as int) + 26
  else if '0' <= c <= '9' then cp - ('0' as int) + 52
  else if c == '+' then 62
  else if c == '/' then 63
  else -1
}

function B64DecodeGroups(s: seq<char>): OptBytes
  decreases |s|
{
  if |s| == 0 then SomeBytes([])
  else if |s| == 1 then NoBytes
  else if |s| == 2 then
    var a := B64Val(s[0]);
    var b := B64Val(s[1]);
    if a < 0 || b < 0 then NoBytes
    else SomeBytes([a * 4 + b / 16])
  else if |s| == 3 then
    var a := B64Val(s[0]);
    var b := B64Val(s[1]);
    var c := B64Val(s[2]);
    if a < 0 || b < 0 || c < 0 then NoBytes
    else SomeBytes([a * 4 + b / 16, (b % 16) * 16 + c / 4])
  else if |s| == 4 && s[2] == '=' && s[3] == '=' then
    var a := B64Val(s[0]);
    var b := B64Val(s[1]);
    if a < 0 || b < 0 then NoBytes
    else SomeBytes([a * 4 + b / 16])
  else if |s| == 4 && s[3] == '=' then
    var a := B64Val(s[0]);
    var b := B64Val(s[1]);
    var c := B64Val(s[2]);
    if a < 0 || b < 0 || c < 0 then NoBytes
    else SomeBytes([a * 4 + b / 16, (b % 16) * 16 + c / 4])
  else
    var a := B64Val(s[0]);
    var b := B64Val(s[1]);
    var c := B64Val(s[2]);
    var d := B64Val(s[3]);
    if a < 0 || b < 0 || c < 0 || d < 0 then NoBytes
    else
      match B64DecodeGroups(s[4..]) {
        case NoBytes => NoBytes
        case SomeBytes(rest) =>
          SomeBytes([a * 4 + b / 16, (b % 16) * 16 + c / 4, (c % 4) * 64 + d] + rest)
      }
}

function {:opaque} B64Decode(s: seq<char>): OptBytes
{
  B64DecodeGroups(StripJsSpaces(s))
}

function ReadBigEndianLen(buf: seq<int>, off: int, n: int, acc: int): int
  requires 0 <= off && 0 <= n && off + n <= |buf|
  decreases n
{
  if n == 0 then acc
  else ReadBigEndianLen(buf, off + 1, n - 1, acc * 256 + buf[off])
}

function DerRead(buf: seq<int>, off: int): OptDerNode
{
  if off < 0 || off + 2 > |buf| then NoDerNode
  else
    var tag := buf[off];
    var b1 := buf[off + 1];
    if b1 < 0 || b1 >= 256 then NoDerNode
    else if b1 < 128 then
      var s := off + 2;
      var e := s + b1;
      if s <= e <= |buf| then SomeDerNode(DerNode(tag, s, e)) else NoDerNode
    else
      var n := b1 - 128;
      if off + 2 + n > |buf| then NoDerNode
      else
        var len := ReadBigEndianLen(buf, off + 2, n, 0);
        var s := off + 2 + n;
        var e := s + len;
        if len >= 0 && s <= e <= |buf| then SomeDerNode(DerNode(tag, s, e)) else NoDerNode
}

function DerChildrenFrom(buf: seq<int>, off: int, limit: int): OptDerNodes
  requires 0 <= off <= limit <= |buf|
  decreases limit - off
{
  if off == limit then SomeDerNodes([])
  else
    match DerRead(buf, off) {
      case NoDerNode => NoDerNodes
      case SomeDerNode(c) =>
        if c.end <= off || c.end > limit then NoDerNodes
        else
          match DerChildrenFrom(buf, c.end, limit) {
            case NoDerNodes => NoDerNodes
            case SomeDerNodes(rest) => SomeDerNodes([c] + rest)
          }
    }
}

function DerChildrenOf(buf: seq<int>, node: DerNode): OptDerNodes
{
  if 0 <= node.start <= node.end <= |buf| then DerChildrenFrom(buf, node.start, node.end)
  else NoDerNodes
}

function IsAsciiDigitByte(b: int): bool
{
  48 <= b <= 57
}

function AllAsciiDigitBytes(bs: seq<int>): bool
  decreases |bs|
{
  if |bs| == 0 then true
  else IsAsciiDigitByte(bs[0]) && AllAsciiDigitBytes(bs[1..])
}

function IsGeneralizedTime(bs: seq<int>): bool
{
  |bs| >= 15 &&
  AllAsciiDigitBytes(bs[0..14]) &&
  bs[|bs| - 1] == 90 &&
  (|bs| == 15 || (|bs| >= 17 && bs[14] == 46 && AllAsciiDigitBytes(bs[15..|bs| - 1])))
}

function {:opaque} Rfc3161StructuralOk(proof: JVal, digestHex: seq<char>): bool
{
  match proof {
    case JStr(proofB64) =>
      if |proofB64| == 0 then false
      else
        match B64Decode(proofB64) {
          case NoBytes => false
          case SomeBytes(der) =>
            match DerRead(der, 0) {
              case NoDerNode => false
              case SomeDerNode(ci) =>
                match DerChildrenOf(der, ci) {
                  case NoDerNodes => false
                  case SomeDerNodes(ciKids) =>
                    if |ciKids| < 2 then false
                    else
                      match DerChildrenOf(der, ciKids[1]) {
                        case NoDerNodes => false
                        case SomeDerNodes(expKids) =>
                          if |expKids| < 1 then false
                          else
                            match DerChildrenOf(der, expKids[0]) {
                              case NoDerNodes => false
                              case SomeDerNodes(sdKids) =>
                                if |sdKids| < 3 then false
                                else
                                  match DerChildrenOf(der, sdKids[2]) {
                                    case NoDerNodes => false
                                    case SomeDerNodes(encapKids) =>
                                      if |encapKids| < 2 then false
                                      else
                                        match DerRead(der, encapKids[1].start) {
                                          case NoDerNode => false
                                          case SomeDerNode(tstInfoOctets) =>
                                            if !(0 <= tstInfoOctets.start <= tstInfoOctets.end <= |der|) then false
                                            else
                                              var tstInfoDer := der[tstInfoOctets.start..tstInfoOctets.end];
                                              match DerRead(tstInfoDer, 0) {
                                                case NoDerNode => false
                                                case SomeDerNode(tstRoot) =>
                                                  match DerChildrenOf(tstInfoDer, tstRoot) {
                                                    case NoDerNodes => false
                                                    case SomeDerNodes(t) =>
                                                      if |t| < 5 then false
                                                      else
                                                        match DerChildrenOf(tstInfoDer, t[2]) {
                                                          case NoDerNodes => false
                                                          case SomeDerNodes(imprintKids) =>
                                                            if |imprintKids| < 2 then false
                                                            else if !(0 <= imprintKids[1].start <= imprintKids[1].end <= |tstInfoDer|) then false
                                                            else if !(0 <= t[4].start <= t[4].end <= |tstInfoDer|) then false
                                                            else
                                                              var hashedMsg := tstInfoDer[imprintKids[1].start..imprintKids[1].end];
                                                              var genTimeBytes := tstInfoDer[t[4].start..t[4].end];
                                                              BytesToHex(hashedMsg) == digestHex && IsGeneralizedTime(genTimeBytes)
                                                        }
                                                  }
                                              }
                                        }
                                  }
                            }
                      }
                }
            }
        }
    case _ => false
  }
}

function FindHardBinding(items: seq<JVal>): OptJVal
  decreases |items|
{
  if |items| == 0 then NoJVal
  else
    match items[0] {
      case JObj(fields) =>
        match LookupField(fields, "label") {
          case SomeJVal(JStr(lbl)) =>
            if lbl == "c2pa.hash.data" || lbl == "c2pa.hash.bmff" then SomeJVal(items[0])
            else FindHardBinding(items[1..])
          case _ => FindHardBinding(items[1..])
        }
      case _ => FindHardBinding(items[1..])
    }
}

function {:opaque} C2paStructuralOk(proof: JVal, digestHex: seq<char>): bool
{
  match proof {
    case JObj(fields) =>
      var claimGenOk :=
        match LookupField(fields, "claim_generator") {
          case SomeJVal(JStr(cg)) => |cg| > 0
          case _ => false
        };
      var claimOk :=
        match LookupField(fields, "claim") {
          case SomeJVal(JObj(cfields)) =>
            LookupField(cfields, "format").SomeJVal? && LookupField(cfields, "format").v.JStr? &&
            LookupField(cfields, "instanceID").SomeJVal? && LookupField(cfields, "instanceID").v.JStr?
          case _ => false
        };
      var sigOk :=
        match LookupField(fields, "signature") {
          case SomeJVal(JObj(sfields)) =>
            (LookupField(sfields, "present") == SomeJVal(JBool(true))) ||
            (LookupField(sfields, "alg").SomeJVal? && LookupField(sfields, "alg").v.JStr?)
          case _ => false
        };
      var hardBindingOk :=
        match LookupField(fields, "assertions") {
          case SomeJVal(JArr(items)) =>
            match FindHardBinding(items) {
              case SomeJVal(JObj(hfields)) =>
                LookupField(hfields, "hash") == SomeJVal(JStr(digestHex))
              case _ => false
            }
          case _ => false
        };
      claimGenOk && claimOk && sigOk && hardBindingOk
    case _ => false
  }
}

function B58Digit(c: char): int
{
  var cp := c as int;
  if '1' <= c <= '9' then cp - ('1' as int)
  else if 'A' <= c <= 'H' then cp - ('A' as int) + 9
  else if 'J' <= c <= 'N' then cp - ('J' as int) + 17
  else if 'P' <= c <= 'Z' then cp - ('P' as int) + 22
  else if 'a' <= c <= 'k' then cp - ('a' as int) + 33
  else if 'm' <= c <= 'z' then cp - ('m' as int) + 44
  else -1
}

function CountLeadingOnes(s: seq<char>): nat
  ensures CountLeadingOnes(s) <= |s|
  decreases |s|
{
  if |s| == 0 || s[0] != '1' then 0
  else 1 + CountLeadingOnes(s[1..])
}

function ZeroBytes(n: nat): seq<int>
  decreases n
{
  if n == 0 then []
  else [0] + ZeroBytes(n - 1)
}

function B58ParseInt(s: seq<char>, acc: nat): OptInt
  decreases |s|
{
  if |s| == 0 then SomeInt(acc)
  else
    var d := B58Digit(s[0]);
    if d < 0 then NoInt
    else B58ParseInt(s[1..], acc * 58 + d)
}

function NatToBigEndianBytes(n: nat): seq<int>
  decreases n
{
  if n < 256 then [n]
  else NatToBigEndianBytes(n / 256) + [n % 256]
}

function {:opaque} B58Decode(s: seq<char>): OptBytes
{
  var zeros := CountLeadingOnes(s);
  match B58ParseInt(s[zeros..], 0) {
    case NoInt => NoBytes
    case SomeInt(v) =>
      if v < 0 then NoBytes
      else SomeBytes(ZeroBytes(zeros) + NatToBigEndianBytes(v))
  }
}

function DidKeyToEd25519Pub(did: seq<char>): OptBytes
{
  if |did| < |DID_KEY_PREFIX| || did[..|DID_KEY_PREFIX|] != DID_KEY_PREFIX then NoBytes
  else
    match B58Decode(did[|DID_KEY_PREFIX|..]) {
      case NoBytes => NoBytes
      case SomeBytes(prefixed) =>
        if |prefixed| == 34 && prefixed[0] == 0xED && prefixed[1] == 0x01 then
          SomeBytes(prefixed[2..])
        else
          NoBytes
    }
}

function RemoveField(fields: seq<JField>, key: seq<char>): seq<JField>
  decreases |fields|
{
  if |fields| == 0 then []
  else if fields[0].k == key then RemoveField(fields[1..], key)
  else [fields[0]] + RemoveField(fields[1..], key)
}

function {:opaque} Vc20StructuralOk(proof: JVal, digestHex: seq<char>): bool
{
  match proof {
    case JObj(fields) =>
      var digestBound :=
        match LookupField(fields, "credentialSubject") {
          case SomeJVal(JObj(csFields)) =>
            LookupField(csFields, "digest") == SomeJVal(JStr(digestHex))
          case _ => false
        };
      var proofOk :=
        match LookupField(fields, "proof") {
          case SomeJVal(JObj(pFields)) =>
            LookupField(pFields, "type") == SomeJVal(JStr("DataIntegrityProof")) &&
            LookupField(pFields, "cryptosuite") == SomeJVal(JStr("eddsa-jcs-2022")) &&
            LookupField(pFields, "proofPurpose") == SomeJVal(JStr("assertionMethod")) &&
            LookupField(pFields, "verificationMethod").SomeJVal? &&
            LookupField(pFields, "verificationMethod").v.JStr? &&
            LookupField(pFields, "proofValue").SomeJVal? &&
            LookupField(pFields, "proofValue").v.JStr? &&
            |LookupField(pFields, "proofValue").v.s| > 0 &&
            LookupField(pFields, "proofValue").v.s[0] == 'z'
          case _ => false
        };
      digestBound && proofOk
    case _ => false
  }
}

function {:opaque} Vc20CryptoOk(
  proof: JVal,
  sha256: seq<int> -> seq<int>,
  ed25519Verify: (seq<int>, seq<int>, seq<int>) -> bool
): bool
{
  match proof {
    case JObj(fields) =>
      match LookupField(fields, "proof") {
        case SomeJVal(JObj(pFields)) =>
          var vm := LookupField(pFields, "verificationMethod");
          var pv := LookupField(pFields, "proofValue");
          if vm.SomeJVal? && vm.v.JStr? && pv.SomeJVal? && pv.v.JStr? && |pv.v.s| > 0 && pv.v.s[0] == 'z' then
            match DidKeyToEd25519Pub(vm.v.s) {
              case NoBytes => false
              case SomeBytes(pub) =>
                match B58Decode(pv.v.s[1..]) {
                  case NoBytes => false
                  case SomeBytes(sig) =>
                    if |sig| != 64 then false
                    else
                      var bare := JObj(RemoveField(fields, "proof"));
                      var proofOpts := JObj(RemoveField(pFields, "proofValue"));
                      var optHash := sha256(Utf8Encode(CanonicalJson(proofOpts)));
                      var docHash := sha256(Utf8Encode(CanonicalJson(bare)));
                      var toSign := optHash + docHash;
                      ed25519Verify(sig, toSign, pub)
                }
            }
          else false
        case _ => false
      }
    case _ => false
  }
}

method TwinCompute(
  target_in: TargetInput,
  attestations_in: AttestListInput,
  verification_time_in: StrInput,
  sha256: seq<int> -> seq<int>,
  ed25519Verify: (seq<int>, seq<int>, seq<int>) -> bool
) returns (o: Out)
  ensures o.zero_attestation_caveat_shown == true
  ensures |o.attestations| == (if attestations_in.AList? then |attestations_in.items| else 0)
  ensures o.attestation_count == |o.attestations|
  ensures attestations_in.AList? ==> forall i :: 0 <= i < |o.attestations| && i < |attestations_in.items| ==> o.attestations[i].pointer == (if attestations_in.items[i].PresentEntry? && attestations_in.items[i].pointer.SStr? then SomeStr(attestations_in.items[i].pointer.s) else NoStr)
  ensures attestations_in.AList? ==> forall i :: 0 <= i < |o.attestations| && i < |attestations_in.items| ==> o.attestations[i].attestation_type == (if attestations_in.items[i].PresentEntry? then attestations_in.items[i].attest_type else attestations_in.items[i].raw_type)
  ensures attestations_in.AList? ==> forall i :: 0 <= i < |o.attestations| && i < |attestations_in.items| ==> o.attestations[i].freshness_status == (if !attestations_in.items[i].PresentEntry? || !attestations_in.items[i].freshness.FObj? then "undeclared" else if attestations_in.items[i].freshness.expires_at.SStr? && verification_time_in.SStr? && StrLt(attestations_in.items[i].freshness.expires_at.s, verification_time_in.s) then "stale" else "fresh")
  ensures attestations_in.AList? ==> forall i :: 0 <= i < |o.attestations| && i < |attestations_in.items| ==> var e := attestations_in.items[i]; var t := if e.PresentEntry? then e.attest_type else e.raw_type; var p := if e.PresentEntry? && e.pointer.SStr? then SomeStr(e.pointer.s) else NoStr; var target := if target_in.JPresent? then target_in.v else JObj([]); var resolved := if p.SomeStr? then ResolvePointer(target, p.s) else NoJVal; o.attestations[i].structural == (if !e.PresentEntry? || !t.JStr? || !IsKnownType(t.s) then "fail" else if !resolved.SomeJVal? then "fail" else var digestHex := BytesToHex(sha256(Utf8Encode(CanonicalJson(resolved.v)))); if t.s == "rfc3161-snapshot" then (if Rfc3161StructuralOk(e.proof, digestHex) then "pass" else "fail") else if t.s == "c2pa-manifest" then (if C2paStructuralOk(e.proof, digestHex) then "pass" else "fail") else if t.s == "vc-2.0" then (if Vc20StructuralOk(e.proof, digestHex) then "pass" else "fail") else (if e.source_ref.SStr? && |e.source_ref.s| > 0 && (e.proof.JStr? || e.proof.JObj? || e.proof.JArr?) then "pass" else "fail"))
  ensures attestations_in.AList? ==> forall i :: 0 <= i < |o.attestations| && i < |attestations_in.items| ==> var e := attestations_in.items[i]; var t := if e.PresentEntry? then e.attest_type else e.raw_type; var p := if e.PresentEntry? && e.pointer.SStr? then SomeStr(e.pointer.s) else NoStr; var target := if target_in.JPresent? then target_in.v else JObj([]); var resolved := if p.SomeStr? then ResolvePointer(target, p.s) else NoJVal; o.attestations[i].verifiable == (if !e.PresentEntry? || !t.JStr? || !IsKnownType(t.s) then "n/a" else if !resolved.SomeJVal? then "n/a" else if t.s == "rfc3161-snapshot" then "n/a" else if t.s == "c2pa-manifest" then "n/a" else if t.s == "zktls" then "external" else var digestHex := BytesToHex(sha256(Utf8Encode(CanonicalJson(resolved.v)))); if !Vc20StructuralOk(e.proof, digestHex) then "failed" else if Vc20CryptoOk(e.proof, sha256, ed25519Verify) then "verified" else "failed")
{
  var target := if target_in.JPresent? then target_in.v else JObj([]);
  var items := if attestations_in.AList? then attestations_in.items else [];
  var outList: seq<AttestationOut> := [];

  var idx := 0;
  while idx < |items|
    invariant 0 <= idx <= |items|
    invariant |outList| == idx
    invariant attestations_in.AList? ==> forall i :: 0 <= i < idx ==> outList[i].pointer == (if attestations_in.items[i].PresentEntry? && attestations_in.items[i].pointer.SStr? then SomeStr(attestations_in.items[i].pointer.s) else NoStr)
    invariant attestations_in.AList? ==> forall i :: 0 <= i < idx ==> outList[i].attestation_type == (if attestations_in.items[i].PresentEntry? then attestations_in.items[i].attest_type else attestations_in.items[i].raw_type)
    invariant attestations_in.AList? ==> forall i :: 0 <= i < idx ==> outList[i].freshness_status == (if !attestations_in.items[i].PresentEntry? || !attestations_in.items[i].freshness.FObj? then "undeclared" else if attestations_in.items[i].freshness.expires_at.SStr? && verification_time_in.SStr? && StrLt(attestations_in.items[i].freshness.expires_at.s, verification_time_in.s) then "stale" else "fresh")
    invariant attestations_in.AList? ==> forall i :: 0 <= i < idx ==> var e := attestations_in.items[i]; var t := if e.PresentEntry? then e.attest_type else e.raw_type; var p := if e.PresentEntry? && e.pointer.SStr? then SomeStr(e.pointer.s) else NoStr; var resolved := if p.SomeStr? then ResolvePointer(target, p.s) else NoJVal; outList[i].structural == (if !e.PresentEntry? || !t.JStr? || !IsKnownType(t.s) then "fail" else if !resolved.SomeJVal? then "fail" else var digestHex := BytesToHex(sha256(Utf8Encode(CanonicalJson(resolved.v)))); if t.s == "rfc3161-snapshot" then (if Rfc3161StructuralOk(e.proof, digestHex) then "pass" else "fail") else if t.s == "c2pa-manifest" then (if C2paStructuralOk(e.proof, digestHex) then "pass" else "fail") else if t.s == "vc-2.0" then (if Vc20StructuralOk(e.proof, digestHex) then "pass" else "fail") else (if e.source_ref.SStr? && |e.source_ref.s| > 0 && (e.proof.JStr? || e.proof.JObj? || e.proof.JArr?) then "pass" else "fail"))
    invariant attestations_in.AList? ==> forall i :: 0 <= i < idx ==> var e := attestations_in.items[i]; var t := if e.PresentEntry? then e.attest_type else e.raw_type; var p := if e.PresentEntry? && e.pointer.SStr? then SomeStr(e.pointer.s) else NoStr; var resolved := if p.SomeStr? then ResolvePointer(target, p.s) else NoJVal; outList[i].verifiable == (if !e.PresentEntry? || !t.JStr? || !IsKnownType(t.s) then "n/a" else if !resolved.SomeJVal? then "n/a" else if t.s == "rfc3161-snapshot" then "n/a" else if t.s == "c2pa-manifest" then "n/a" else if t.s == "zktls" then "external" else var digestHex := BytesToHex(sha256(Utf8Encode(CanonicalJson(resolved.v)))); if !Vc20StructuralOk(e.proof, digestHex) then "failed" else if Vc20CryptoOk(e.proof, sha256, ed25519Verify) then "verified" else "failed")
  {
    var e := items[idx];
    var ptr := if e.PresentEntry? && e.pointer.SStr? then SomeStr(e.pointer.s) else NoStr;
    var atype := if e.PresentEntry? then e.attest_type else e.raw_type;
    var freshStatus :=
      if !e.PresentEntry? || !e.freshness.FObj? then "undeclared"
      else if e.freshness.expires_at.SStr? && verification_time_in.SStr? && StrLt(e.freshness.expires_at.s, verification_time_in.s) then "stale"
      else "fresh";

    var structStatus := "fail";
    var verifStatus := "n/a";

    if e.PresentEntry? && atype.JStr? && IsKnownType(atype.s) {
      var resolved := if ptr.SomeStr? then ResolvePointer(target, ptr.s) else NoJVal;
      if resolved.SomeJVal? {
        var digestHex := BytesToHex(sha256(Utf8Encode(CanonicalJson(resolved.v))));
        if atype.s == "rfc3161-snapshot" {
          structStatus := if Rfc3161StructuralOk(e.proof, digestHex) then "pass" else "fail";
          verifStatus := "n/a";
        } else if atype.s == "c2pa-manifest" {
          structStatus := if C2paStructuralOk(e.proof, digestHex) then "pass" else "fail";
          verifStatus := "n/a";
        } else if atype.s == "vc-2.0" {
          if Vc20StructuralOk(e.proof, digestHex) {
            structStatus := "pass";
            verifStatus := if Vc20CryptoOk(e.proof, sha256, ed25519Verify) then "verified" else "failed";
          } else {
            structStatus := "fail";
            verifStatus := "failed";
          }
        } else {
          structStatus := if e.source_ref.SStr? && |e.source_ref.s| > 0 && (e.proof.JStr? || e.proof.JObj? || e.proof.JArr?) then "pass" else "fail";
          verifStatus := "external";
        }
      }
    }

    outList := outList + [AttestationOut(ptr, atype, structStatus, verifStatus, freshStatus)];
    idx := idx + 1;
  }

  o := Out(true, |outList|, outList);
}

method TwinComputeFull(
  target_in: TargetInput,
  attestations_in: AttestListInput,
  verification_time_in: StrInput,
  sha256: seq<int> -> seq<int>,
  ed25519Verify: (seq<int>, seq<int>, seq<int>) -> bool
) returns (o: Out)
{
  o := TwinCompute(target_in, attestations_in, verification_time_in, sha256, ed25519Verify);
}

method AssertSpec(
  target_in: TargetInput,
  attestations_in: AttestListInput,
  verification_time_in: StrInput,
  sha256: seq<int> -> seq<int>,
  ed25519Verify: (seq<int>, seq<int>, seq<int>) -> bool
)
{
  hide *;
  var o := TwinCompute(target_in, attestations_in, verification_time_in, sha256, ed25519Verify);
  assert o.zero_attestation_caveat_shown == true;
  assert |o.attestations| == (if attestations_in.AList? then |attestations_in.items| else 0);
  assert o.attestation_count == |o.attestations|;
  assert attestations_in.AList? ==> forall i :: 0 <= i < |o.attestations| && i < |attestations_in.items| ==> o.attestations[i].pointer == (if attestations_in.items[i].PresentEntry? && attestations_in.items[i].pointer.SStr? then SomeStr(attestations_in.items[i].pointer.s) else NoStr);
  assert attestations_in.AList? ==> forall i :: 0 <= i < |o.attestations| && i < |attestations_in.items| ==> o.attestations[i].attestation_type == (if attestations_in.items[i].PresentEntry? then attestations_in.items[i].attest_type else attestations_in.items[i].raw_type);
  assert attestations_in.AList? ==> forall i :: 0 <= i < |o.attestations| && i < |attestations_in.items| ==> o.attestations[i].freshness_status == (if !attestations_in.items[i].PresentEntry? || !attestations_in.items[i].freshness.FObj? then "undeclared" else if attestations_in.items[i].freshness.expires_at.SStr? && verification_time_in.SStr? && StrLt(attestations_in.items[i].freshness.expires_at.s, verification_time_in.s) then "stale" else "fresh");
  assert attestations_in.AList? ==> forall i :: 0 <= i < |o.attestations| && i < |attestations_in.items| ==> var e := attestations_in.items[i]; var t := if e.PresentEntry? then e.attest_type else e.raw_type; var p := if e.PresentEntry? && e.pointer.SStr? then SomeStr(e.pointer.s) else NoStr; var target := if target_in.JPresent? then target_in.v else JObj([]); var resolved := if p.SomeStr? then ResolvePointer(target, p.s) else NoJVal; o.attestations[i].structural == (if !e.PresentEntry? || !t.JStr? || !IsKnownType(t.s) then "fail" else if !resolved.SomeJVal? then "fail" else var digestHex := BytesToHex(sha256(Utf8Encode(CanonicalJson(resolved.v)))); if t.s == "rfc3161-snapshot" then (if Rfc3161StructuralOk(e.proof, digestHex) then "pass" else "fail") else if t.s == "c2pa-manifest" then (if C2paStructuralOk(e.proof, digestHex) then "pass" else "fail") else if t.s == "vc-2.0" then (if Vc20StructuralOk(e.proof, digestHex) then "pass" else "fail") else (if e.source_ref.SStr? && |e.source_ref.s| > 0 && (e.proof.JStr? || e.proof.JObj? || e.proof.JArr?) then "pass" else "fail"));
  assert attestations_in.AList? ==> forall i :: 0 <= i < |o.attestations| && i < |attestations_in.items| ==> var e := attestations_in.items[i]; var t := if e.PresentEntry? then e.attest_type else e.raw_type; var p := if e.PresentEntry? && e.pointer.SStr? then SomeStr(e.pointer.s) else NoStr; var target := if target_in.JPresent? then target_in.v else JObj([]); var resolved := if p.SomeStr? then ResolvePointer(target, p.s) else NoJVal; o.attestations[i].verifiable == (if !e.PresentEntry? || !t.JStr? || !IsKnownType(t.s) then "n/a" else if !resolved.SomeJVal? then "n/a" else if t.s == "rfc3161-snapshot" then "n/a" else if t.s == "c2pa-manifest" then "n/a" else if t.s == "zktls" then "external" else var digestHex := BytesToHex(sha256(Utf8Encode(CanonicalJson(resolved.v)))); if !Vc20StructuralOk(e.proof, digestHex) then "failed" else if Vc20CryptoOk(e.proof, sha256, ed25519Verify) then "verified" else "failed");
}

lemma WitnessFreshnessAndTypes()
  ensures StrLt("2026-08-01T00:00:00Z", "2026-08-11T00:00:00Z")
  ensures !IsKnownType("bogus-type")
  ensures IsKnownType("vc-2.0") && IsKnownType("c2pa-manifest") && IsKnownType("rfc3161-snapshot") && IsKnownType("zktls")
{
  var a := "2026-08-01T00:00:00Z";
  var b := "2026-08-11T00:00:00Z";
  assert a[8] == '0' && b[8] == '1';
  assert StrLt(a[8..], b[8..]);
  assert a[7] == b[7] && StrLt(a[7..], b[7..]);
  assert a[6] == b[6] && StrLt(a[6..], b[6..]);
  assert a[5] == b[5] && StrLt(a[5..], b[5..]);
  assert a[4] == b[4] && StrLt(a[4..], b[4..]);
  assert a[3] == b[3] && StrLt(a[3..], b[3..]);
  assert a[2] == b[2] && StrLt(a[2..], b[2..]);
  assert a[1] == b[1] && StrLt(a[1..], b[1..]);
  assert a[0] == b[0] && StrLt(a, b);
}

lemma WitnessC2paAndVc20Structural()
  ensures C2paStructuralOk(
    JObj([
      JField("claim_generator", JStr("Adobe Firefly 3.0")),
      JField("claim", JObj([JField("format", JStr("text/plain")), JField("instanceID", JStr("xmp:iid:0001"))])),
      JField("assertions", JArr([
        JObj([JField("label", JStr("c2pa.actions"))]),
        JObj([JField("label", JStr("c2pa.hash.data")), JField("hash", JStr("0f387c4de6bbb4a8eb80b4bc1265ae84f360e0ee9b88a05b206cc2b742d93caa"))])
      ])),
      JField("signature", JObj([JField("present", JBool(true)), JField("alg", JStr("ES256"))]))
    ]),
    "0f387c4de6bbb4a8eb80b4bc1265ae84f360e0ee9b88a05b206cc2b742d93caa"
  )
  ensures !Vc20StructuralOk(
    JObj([
      JField("credentialSubject", JObj([JField("digest", JStr("mismatch"))])),
      JField("proof", JObj([
        JField("type", JStr("DataIntegrityProof")),
        JField("cryptosuite", JStr("eddsa-jcs-2022")),
        JField("proofPurpose", JStr("assertionMethod")),
        JField("verificationMethod", JStr("did:key:z6Mk")),
        JField("proofValue", JStr("z2f11"))
      ]))
    ]),
    "ffc91223dd2131e4be434aa1afdc50e303708ee240046ad4e27e9766a4049804"
  )
{
  reveal C2paStructuralOk, Vc20StructuralOk;
  var digest := "0f387c4de6bbb4a8eb80b4bc1265ae84f360e0ee9b88a05b206cc2b742d93caa";
  var f0 := JField("claim_generator", JStr("Adobe Firefly 3.0"));
  var f1 := JField("claim", JObj([JField("format", JStr("text/plain")), JField("instanceID", JStr("xmp:iid:0001"))]));
  var a0 := JObj([JField("label", JStr("c2pa.actions"))]);
  var a1 := JObj([JField("label", JStr("c2pa.hash.data")), JField("hash", JStr(digest))]);
  var f2 := JField("assertions", JArr([a0, a1]));
  var f3 := JField("signature", JObj([JField("present", JBool(true)), JField("alg", JStr("ES256"))]));
  var fields := [f0, f1, f2, f3];
  assert LookupField([f2, f3], "assertions") == SomeJVal(f2.v);
  assert LookupField([f1, f2, f3], "assertions") == SomeJVal(f2.v);
  assert LookupField(fields, "assertions") == SomeJVal(f2.v);
  assert LookupField([f3], "signature") == SomeJVal(f3.v);
  assert LookupField([f2, f3], "signature") == SomeJVal(f3.v);
  assert LookupField([f1, f2, f3], "signature") == SomeJVal(f3.v);
  assert LookupField(fields, "signature") == SomeJVal(f3.v);
  assert FindHardBinding([a1]) == SomeJVal(a1);
  assert FindHardBinding([a0, a1]) == SomeJVal(a1);
}

lemma WitnessPointerAndTrim()
  ensures ResolvePointer(JObj([JField("a", JStr("ok"))]), "/a") == SomeJVal(JStr("ok"))
  ensures ResolvePointer(JObj([JField("a", JStr("ok"))]), "/b") == NoJVal
  ensures JsTrim([0x00A0 as char]) == ""
{
  reveal ResolvePointer, JsTrim;
  var sp := [0x00A0 as char];
  assert IsJsSpace(sp[0]);
  assert sp[1..] == "";
  assert TrimLeft(sp) == "";
}
