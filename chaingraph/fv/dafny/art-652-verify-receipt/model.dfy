// Evidence Envelope v0.1 offline receipt verification model.
// Models schema validation, sha256-tagged hash field format checks,
// UTF-8 encoding of canonical preimages, did:key Ed25519 base58 decoding,
// unpadded base64url signature decoding, signature verification,
// previous receipt chain-link verification, and verdict aggregation.

datatype StrInput =
  | SStr(s: seq<char>)
  | SMissing
  | SNull
  | SWrongType

datatype OptStr =
  | NoStr
  | SomeStr(s: seq<char>)

datatype CheckOk =
  | OkTrue
  | OkFalse
  | OkNull

datatype Check = Check(
  code: seq<char>,
  ok: CheckOk,
  detail: seq<char>
)

datatype PreimageResult =
  | PreimageOk(json: seq<char>)
  | PreimageErr(msg: seq<char>)

datatype BytesResult =
  | BytesOk(bytes: seq<int>)
  | BytesErr(msg: seq<char>)

datatype NatResult =
  | NatOk(v: nat)
  | NatErr(msg: seq<char>)

datatype SigEntry = SigEntry(
  is_truthy: bool,
  alg: StrInput,
  alg_json: seq<char>,
  kid_or_empty: seq<char>,
  kid_raw: seq<char>,
  value_str: seq<char>
)

datatype ReceiptInput =
  | ReceiptMissing
  | ReceiptPresent(
      schema: StrInput,
      schema_json: seq<char>,
      input_hash: OptStr,
      policy_digest: OptStr,
      execution_hash: OptStr,
      output_hash: OptStr,
      issuer_id_or_empty: seq<char>,
      issuer_id_raw: seq<char>,
      signatures: seq<SigEntry>,
      signing_preimage: PreimageResult,
      previous_receipt_hash: OptStr
    )

datatype PrevInput =
  | PrevMissing
  | PrevPresent(chain_preimage: PreimageResult)

datatype Out = Out(
  schema_checked: seq<char>,
  receipt_id: OptStr,
  valid: bool,
  checks: seq<Check>,
  failed_codes: seq<seq<char>>,
  errors: seq<seq<char>>
)

const SCHEMA_V01: seq<char> := "ainumbers.evidence.v0.1"
const B58_ALPHABET: seq<char> := "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
const B64URL_ALPHABET: seq<char> := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"

function DigitChar(d: int): char
  requires 0 <= d < 10
{
  (('0' as int) + d) as char
}

function NatToStr(n: nat): seq<char>
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else NatToStr(n / 10) + [DigitChar(n % 10)]
}

function HexNibble(n: int): char
  requires 0 <= n < 16
{
  if n < 10 then (('0' as int) + n) as char
  else (('a' as int) + (n - 10)) as char
}

function ByteToHex(b: int): seq<char>
{
  var u := b % 256;
  [HexNibble(u / 16), HexNibble(u % 16)]
}

function BytesToHex(bytes: seq<int>): seq<char>
  decreases |bytes|
{
  if |bytes| == 0 then ""
  else ByteToHex(bytes[0]) + BytesToHex(bytes[1..])
}

function Utf8Char(c: char): seq<int>
{
  var cp := c as int;
  if cp < 0x80 then
    [cp]
  else if cp < 0x800 then
    [0xc0 + cp / 64, 0x80 + cp % 64]
  else if 0xd800 <= cp <= 0xdfff then
    [0xef, 0xbf, 0xbd]
  else if cp < 0x10000 then
    [0xe0 + cp / 4096, 0x80 + (cp / 64) % 64, 0x80 + cp % 64]
  else
    [0xf0 + cp / 262144, 0x80 + (cp / 4096) % 64, 0x80 + (cp / 64) % 64, 0x80 + cp % 64]
}

function Utf8Encode(s: seq<char>): seq<int>
  decreases |s|
{
  if |s| == 0 then []
  else Utf8Char(s[0]) + Utf8Encode(s[1..])
}

function IsLowerHex(c: char): bool
{
  ('0' <= c <= '9') || ('a' <= c <= 'f')
}

function IsSha256Tagged(s: seq<char>): bool
{
  |s| == 71 &&
  s[..7] == "sha256:" &&
  forall i :: 7 <= i < 71 ==> IsLowerHex(s[i])
}

function JoinComma(xs: seq<seq<char>>): seq<char>
  decreases |xs|
{
  if |xs| == 0 then ""
  else if |xs| == 1 then xs[0]
  else xs[0] + "," + JoinComma(xs[1..])
}

function SplitBeforeHash(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else if s[0] == '#' then ""
  else [s[0]] + SplitBeforeHash(s[1..])
}

function StripSha256Prefix(s: seq<char>): seq<char>
{
  if |s| >= 7 && s[..7] == "sha256:" then s[7..] else s
}

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then ((c as int) + 32) as char else c
}

function ToLowerAscii(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else [LowerChar(s[0])] + ToLowerAscii(s[1..])
}

function IndexOfChar(alphabet: seq<char>, c: char, idx: nat): int
  requires idx <= |alphabet|
  decreases |alphabet| - idx
{
  if idx == |alphabet| then -1
  else if alphabet[idx] == c then idx as int
  else IndexOfChar(alphabet, c, idx + 1)
}

function CountLeadingOnes(s: seq<char>): nat
  ensures CountLeadingOnes(s) <= |s|
  decreases |s|
{
  if |s| == 0 || s[0] != '1' then 0
  else 1 + CountLeadingOnes(s[1..])
}

function B58Accum(s: seq<char>, acc: nat): NatResult
  decreases |s|
{
  if |s| == 0 then NatOk(acc)
  else
    var c := IndexOfChar(B58_ALPHABET, s[0], 0);
    if c < 0 then NatErr("bad base58")
    else B58Accum(s[1..], acc * 58 + (c as nat))
}

function NatToBeBytes(n: nat): seq<int>
  decreases n
{
  if n == 0 then []
  else NatToBeBytes(n / 256) + [n % 256]
}

function B58Decode(s: seq<char>): BytesResult
{
  var z := CountLeadingOnes(s);
  match B58Accum(s[z..], 0) {
    case NatErr(msg) => BytesErr(msg)
    case NatOk(num) => BytesOk(seq(z, _ => 0) + NatToBeBytes(num))
  }
}

function DidKeyToPublicKey(did: seq<char>): BytesResult
{
  if |did| < 9 || did[..9] != "did:key:z" then
    BytesErr("not a did:key (z-form)")
  else
    match B58Decode(did[9..]) {
      case BytesErr(msg) => BytesErr(msg)
      case BytesOk(prefixed) =>
        if |prefixed| < 2 || prefixed[0] != 0xed || prefixed[1] != 0x01 then
          BytesErr("did:key is not Ed25519")
        else
          var raw := prefixed[2..];
          if |raw| != 32 then
            BytesErr("Ed25519 public key must be 32 bytes")
          else
            BytesOk(raw)
    }
}

function HasDisallowedB64Char(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then false
  else s[0] == '+' || s[0] == '/' || s[0] == '=' || HasDisallowedB64Char(s[1..])
}

function B64UrlDecodeLoop(s: seq<char>, rem: nat, bits: nat): BytesResult
  requires bits == 0 || bits == 2 || bits == 4 || bits == 6
  decreases |s|
{
  if |s| == 0 then BytesOk([])
  else
    var idx := IndexOfChar(B64URL_ALPHABET, s[0], 0);
    if idx < 0 then BytesErr("invalid base64url character")
    else
      var buf: nat := rem * 64 + (idx as nat);
      var newBits: nat := bits + 6;
      if newBits >= 8 then
        var nextBits: nat := newBits - 8;
        var shift: nat := if nextBits == 4 then 16 else if nextBits == 2 then 4 else 1;
        var byteVal: int := (buf / shift) % 256;
        var nextRem: nat := buf % shift;
        match B64UrlDecodeLoop(s[1..], nextRem, nextBits) {
          case BytesErr(msg) => BytesErr(msg)
          case BytesOk(rest) => BytesOk([byteVal] + rest)
        }
      else
        B64UrlDecodeLoop(s[1..], buf, newBits)
}

function B64UrlToBytes(s: seq<char>): BytesResult
{
  if HasDisallowedB64Char(s) then
    BytesErr("base64url must be unpadded and use -_ (not +/=)")
  else if |s| % 4 == 1 then
    BytesErr("invalid base64url length")
  else
    B64UrlDecodeLoop(s, 0, 0)
}

function FilterFailedCodes(checks: seq<Check>): seq<seq<char>>
  decreases |checks|
{
  if |checks| == 0 then []
  else
    var rest := FilterFailedCodes(checks[..|checks| - 1]);
    if checks[|checks| - 1].ok == OkFalse then rest + [checks[|checks| - 1].code]
    else rest
}

method TwinCompute(
  receipt_id_in: OptStr,
  receipt: ReceiptInput,
  prev_receipt: PrevInput,
  Sha256: seq<int> -> seq<int>,
  Ed25519Verify: (seq<int>, seq<int>, seq<int>) -> bool
) returns (o: Out)
  ensures o.schema_checked == SCHEMA_V01
  ensures o.receipt_id == receipt_id_in
  ensures o.checks == (
    match receipt {
      case ReceiptMissing =>
        [Check("RECEIPT_MISSING", OkFalse, "no receipt object supplied")]
      case ReceiptPresent(schema, schema_json, input_hash, policy_digest, execution_hash, output_hash, issuer_id_or_empty, issuer_id_raw, signatures, signing_preimage, previous_receipt_hash) =>
        var schemaChecks :=
          if schema == SStr(SCHEMA_V01) then
            [Check("SCHEMA_OK", OkTrue, SCHEMA_V01)]
          else
            [Check("SCHEMA_INVALID", OkFalse, "schema=" + schema_json)];
        var badFields :=
          (if input_hash.SomeStr? && !IsSha256Tagged(input_hash.s) then ["input_hash"] else []) +
          (if policy_digest.SomeStr? && !IsSha256Tagged(policy_digest.s) then ["policy_digest"] else []) +
          (if execution_hash.SomeStr? && !IsSha256Tagged(execution_hash.s) then ["execution_hash"] else []) +
          (if output_hash.SomeStr? && !IsSha256Tagged(output_hash.s) then ["output_hash"] else []);
        var presentFields :=
          (if input_hash.SomeStr? then ["input_hash"] else []) +
          (if policy_digest.SomeStr? then ["policy_digest"] else []) +
          (if execution_hash.SomeStr? then ["execution_hash"] else []) +
          (if output_hash.SomeStr? then ["output_hash"] else []);
        var hashChecks :=
          if |badFields| > 0 then
            [Check("HASH_FIELD_FORMAT_INVALID", OkFalse, JoinComma(badFields))]
          else
            [Check("HASH_FIELD_FORMAT_OK", OkTrue, if |presentFields| == 0 then "(none present)" else JoinComma(presentFields))];
        var sigChecks :=
          if |signatures| == 0 then
            [Check("NO_SIGNATURES", OkFalse, "signatures[] empty or missing")]
          else
            match signing_preimage {
              case PreimageErr(preMsg) =>
                [Check("SIGNING_PREIMAGE_ERROR", OkFalse, preMsg)]
              case PreimageOk(json) =>
                var digest := Sha256(Utf8Encode(json));
                var issuerBase := SplitBeforeHash(issuer_id_or_empty);
                seq(|signatures|, i requires 0 <= i < |signatures| =>
                  var sig := signatures[i];
                  var lbl := "signatures[" + NatToStr(i) + "]";
                  if !sig.is_truthy || sig.alg != SStr("EdDSA") then
                    Check("ALG_UNSUPPORTED", OkFalse, lbl + " alg=" + sig.alg_json)
                  else
                    var kidBase := SplitBeforeHash(sig.kid_or_empty);
                    if |kidBase| == 0 || kidBase != issuerBase then
                      Check("KID_NOT_RESOLVABLE", OkFalse, lbl + " kid=" + sig.kid_raw + " issuer_id=" + issuer_id_raw)
                    else
                      match DidKeyToPublicKey(kidBase) {
                        case BytesErr(pubMsg) =>
                          Check("SIGNATURE_MALFORMED", OkFalse, lbl + " " + pubMsg)
                        case BytesOk(pub) =>
                          match B64UrlToBytes(sig.value_str) {
                            case BytesErr(sigMsg) =>
                              Check("SIGNATURE_MALFORMED", OkFalse, lbl + " " + sigMsg)
                            case BytesOk(sigBytes) =>
                              if |sigBytes| != 64 then
                                Check("SIGNATURE_MALFORMED", OkFalse, lbl + " signature must be 64 bytes, got " + NatToStr(|sigBytes|))
                              else if Ed25519Verify(sigBytes, digest, pub) then
                                Check("SIGNATURE_VALID", OkTrue, lbl + " kid=" + kidBase)
                              else
                                Check("SIGNATURE_INVALID", OkFalse, lbl + " kid=" + kidBase + " digest=sha256:" + BytesToHex(digest))
                          }
                      }
                )
            };
        var prevChecks :=
          match previous_receipt_hash {
            case NoStr => []
            case SomeStr(rawPrev) =>
              match prev_receipt {
                case PrevMissing =>
                  [Check("PREV_LINK_UNVERIFIED", OkNull, "previousReceiptHash present but no previous_receipt was supplied to check it against")]
                case PrevPresent(chain_preimage) =>
                  match chain_preimage {
                    case PreimageErr(prevMsg) =>
                      [Check("PREV_LINK_PREIMAGE_ERROR", OkFalse, prevMsg)]
                    case PreimageOk(prevJson) =>
                      var expectedHex := BytesToHex(Sha256(Utf8Encode(prevJson)));
                      var claimed := ToLowerAscii(StripSha256Prefix(rawPrev));
                      if claimed == expectedHex then
                        [Check("PREV_LINK_OK", OkTrue, "sha256:" + expectedHex)]
                      else
                        [Check("PREV_LINK_MISMATCH", OkFalse, "expected sha256:" + expectedHex + ", receipt claims " + rawPrev)]
                  }
              }
          };
        schemaChecks + hashChecks + sigChecks + prevChecks
    }
  )
  ensures o.valid == (forall i :: 0 <= i < |o.checks| ==> o.checks[i].ok != OkFalse)
  ensures o.failed_codes == FilterFailedCodes(o.checks)
  ensures o.errors == o.failed_codes
{
  var checks: seq<Check> := [];
  match receipt {
    case ReceiptMissing =>
      checks := [Check("RECEIPT_MISSING", OkFalse, "no receipt object supplied")];
    case ReceiptPresent(schema, schema_json, input_hash, policy_digest, execution_hash, output_hash, issuer_id_or_empty, issuer_id_raw, signatures, signing_preimage, previous_receipt_hash) =>
      var schemaChecks: seq<Check>;
      if schema == SStr(SCHEMA_V01) {
        schemaChecks := [Check("SCHEMA_OK", OkTrue, SCHEMA_V01)];
      } else {
        schemaChecks := [Check("SCHEMA_INVALID", OkFalse, "schema=" + schema_json)];
      }

      var badFields: seq<seq<char>> :=
        (if input_hash.SomeStr? && !IsSha256Tagged(input_hash.s) then ["input_hash"] else []) +
        (if policy_digest.SomeStr? && !IsSha256Tagged(policy_digest.s) then ["policy_digest"] else []) +
        (if execution_hash.SomeStr? && !IsSha256Tagged(execution_hash.s) then ["execution_hash"] else []) +
        (if output_hash.SomeStr? && !IsSha256Tagged(output_hash.s) then ["output_hash"] else []);
      var presentFields: seq<seq<char>> :=
        (if input_hash.SomeStr? then ["input_hash"] else []) +
        (if policy_digest.SomeStr? then ["policy_digest"] else []) +
        (if execution_hash.SomeStr? then ["execution_hash"] else []) +
        (if output_hash.SomeStr? then ["output_hash"] else []);
      var hashChecks: seq<Check>;
      if |badFields| > 0 {
        hashChecks := [Check("HASH_FIELD_FORMAT_INVALID", OkFalse, JoinComma(badFields))];
      } else {
        hashChecks := [Check("HASH_FIELD_FORMAT_OK", OkTrue, if |presentFields| == 0 then "(none present)" else JoinComma(presentFields))];
      }

      var sigChecks: seq<Check> := [];
      if |signatures| == 0 {
        sigChecks := [Check("NO_SIGNATURES", OkFalse, "signatures[] empty or missing")];
      } else {
        match signing_preimage {
          case PreimageErr(preMsg) =>
            sigChecks := [Check("SIGNING_PREIMAGE_ERROR", OkFalse, preMsg)];
          case PreimageOk(json) =>
            var digest := Sha256(Utf8Encode(json));
            var issuerBase := SplitBeforeHash(issuer_id_or_empty);
            var i := 0;
            while i < |signatures|
              invariant 0 <= i <= |signatures|
              invariant |sigChecks| == i
              invariant forall k :: 0 <= k < i ==>
                sigChecks[k] == (
                  var sig := signatures[k];
                  var lbl := "signatures[" + NatToStr(k) + "]";
                  if !sig.is_truthy || sig.alg != SStr("EdDSA") then
                    Check("ALG_UNSUPPORTED", OkFalse, lbl + " alg=" + sig.alg_json)
                  else
                    var kidBase := SplitBeforeHash(sig.kid_or_empty);
                    if |kidBase| == 0 || kidBase != issuerBase then
                      Check("KID_NOT_RESOLVABLE", OkFalse, lbl + " kid=" + sig.kid_raw + " issuer_id=" + issuer_id_raw)
                    else
                      match DidKeyToPublicKey(kidBase) {
                        case BytesErr(pubMsg) =>
                          Check("SIGNATURE_MALFORMED", OkFalse, lbl + " " + pubMsg)
                        case BytesOk(pub) =>
                          match B64UrlToBytes(sig.value_str) {
                            case BytesErr(sigMsg) =>
                              Check("SIGNATURE_MALFORMED", OkFalse, lbl + " " + sigMsg)
                            case BytesOk(sigBytes) =>
                              if |sigBytes| != 64 then
                                Check("SIGNATURE_MALFORMED", OkFalse, lbl + " signature must be 64 bytes, got " + NatToStr(|sigBytes|))
                              else if Ed25519Verify(sigBytes, digest, pub) then
                                Check("SIGNATURE_VALID", OkTrue, lbl + " kid=" + kidBase)
                              else
                                Check("SIGNATURE_INVALID", OkFalse, lbl + " kid=" + kidBase + " digest=sha256:" + BytesToHex(digest))
                          }
                      }
                )
            {
              var sig := signatures[i];
              var lbl := "signatures[" + NatToStr(i) + "]";
              var entry: Check;
              if !sig.is_truthy || sig.alg != SStr("EdDSA") {
                entry := Check("ALG_UNSUPPORTED", OkFalse, lbl + " alg=" + sig.alg_json);
              } else {
                var kidBase := SplitBeforeHash(sig.kid_or_empty);
                if |kidBase| == 0 || kidBase != issuerBase {
                  entry := Check("KID_NOT_RESOLVABLE", OkFalse, lbl + " kid=" + sig.kid_raw + " issuer_id=" + issuer_id_raw);
                } else {
                  match DidKeyToPublicKey(kidBase) {
                    case BytesErr(pubMsg) =>
                      entry := Check("SIGNATURE_MALFORMED", OkFalse, lbl + " " + pubMsg);
                    case BytesOk(pub) =>
                      match B64UrlToBytes(sig.value_str) {
                        case BytesErr(sigMsg) =>
                          entry := Check("SIGNATURE_MALFORMED", OkFalse, lbl + " " + sigMsg);
                        case BytesOk(sigBytes) =>
                          if |sigBytes| != 64 {
                            entry := Check("SIGNATURE_MALFORMED", OkFalse, lbl + " signature must be 64 bytes, got " + NatToStr(|sigBytes|));
                          } else if Ed25519Verify(sigBytes, digest, pub) {
                            entry := Check("SIGNATURE_VALID", OkTrue, lbl + " kid=" + kidBase);
                          } else {
                            entry := Check("SIGNATURE_INVALID", OkFalse, lbl + " kid=" + kidBase + " digest=sha256:" + BytesToHex(digest));
                          }
                      }
                  }
                }
              }
              sigChecks := sigChecks + [entry];
              i := i + 1;
            }
            assert sigChecks == seq(|signatures|, k requires 0 <= k < |signatures| =>
              var sig := signatures[k];
              var lbl := "signatures[" + NatToStr(k) + "]";
              if !sig.is_truthy || sig.alg != SStr("EdDSA") then
                Check("ALG_UNSUPPORTED", OkFalse, lbl + " alg=" + sig.alg_json)
              else
                var kidBase := SplitBeforeHash(sig.kid_or_empty);
                if |kidBase| == 0 || kidBase != issuerBase then
                  Check("KID_NOT_RESOLVABLE", OkFalse, lbl + " kid=" + sig.kid_raw + " issuer_id=" + issuer_id_raw)
                else
                  match DidKeyToPublicKey(kidBase) {
                    case BytesErr(pubMsg) =>
                      Check("SIGNATURE_MALFORMED", OkFalse, lbl + " " + pubMsg)
                    case BytesOk(pub) =>
                      match B64UrlToBytes(sig.value_str) {
                        case BytesErr(sigMsg) =>
                          Check("SIGNATURE_MALFORMED", OkFalse, lbl + " " + sigMsg)
                        case BytesOk(sigBytes) =>
                          if |sigBytes| != 64 then
                            Check("SIGNATURE_MALFORMED", OkFalse, lbl + " signature must be 64 bytes, got " + NatToStr(|sigBytes|))
                          else if Ed25519Verify(sigBytes, digest, pub) then
                            Check("SIGNATURE_VALID", OkTrue, lbl + " kid=" + kidBase)
                          else
                            Check("SIGNATURE_INVALID", OkFalse, lbl + " kid=" + kidBase + " digest=sha256:" + BytesToHex(digest))
                      }
                  }
            );
        }
      }

      var prevChecks: seq<Check> := [];
      match previous_receipt_hash {
        case NoStr =>
          prevChecks := [];
        case SomeStr(rawPrev) =>
          match prev_receipt {
            case PrevMissing =>
              prevChecks := [Check("PREV_LINK_UNVERIFIED", OkNull, "previousReceiptHash present but no previous_receipt was supplied to check it against")];
            case PrevPresent(chain_preimage) =>
              match chain_preimage {
                case PreimageErr(prevMsg) =>
                  prevChecks := [Check("PREV_LINK_PREIMAGE_ERROR", OkFalse, prevMsg)];
                case PreimageOk(prevJson) =>
                  var expectedHex := BytesToHex(Sha256(Utf8Encode(prevJson)));
                  var claimed := ToLowerAscii(StripSha256Prefix(rawPrev));
                  if claimed == expectedHex {
                    prevChecks := [Check("PREV_LINK_OK", OkTrue, "sha256:" + expectedHex)];
                  } else {
                    prevChecks := [Check("PREV_LINK_MISMATCH", OkFalse, "expected sha256:" + expectedHex + ", receipt claims " + rawPrev)];
                  }
              }
          }
      }

      checks := schemaChecks + hashChecks + sigChecks + prevChecks;
  }

  var allOk := true;
  var vi := 0;
  while vi < |checks|
    invariant 0 <= vi <= |checks|
    invariant allOk == (forall k :: 0 <= k < vi ==> checks[k].ok != OkFalse)
  {
    if checks[vi].ok == OkFalse {
      allOk := false;
    }
    vi := vi + 1;
  }

  var failedCodes: seq<seq<char>> := [];
  var fi := 0;
  while fi < |checks|
    invariant 0 <= fi <= |checks|
    invariant failedCodes == FilterFailedCodes(checks[..fi])
  {
    assert checks[..fi + 1][..fi] == checks[..fi];
    if checks[fi].ok == OkFalse {
      failedCodes := failedCodes + [checks[fi].code];
    }
    fi := fi + 1;
  }
  assert checks[..|checks|] == checks;

  o := Out(
    SCHEMA_V01,
    receipt_id_in,
    allOk,
    checks,
    failedCodes,
    failedCodes
  );
}

method TwinComputeFull(
  receipt_id_in: OptStr,
  receipt: ReceiptInput,
  prev_receipt: PrevInput,
  Sha256: seq<int> -> seq<int>,
  Ed25519Verify: (seq<int>, seq<int>, seq<int>) -> bool
) returns (o: Out)
{
  o := TwinCompute(receipt_id_in, receipt, prev_receipt, Sha256, Ed25519Verify);
}

method AssertSpec(
  receipt_id_in: OptStr,
  receipt: ReceiptInput,
  prev_receipt: PrevInput,
  Sha256: seq<int> -> seq<int>,
  Ed25519Verify: (seq<int>, seq<int>, seq<int>) -> bool
)
{
  hide *;
  var o := TwinCompute(receipt_id_in, receipt, prev_receipt, Sha256, Ed25519Verify);
  assert o.schema_checked == SCHEMA_V01;
  assert o.receipt_id == receipt_id_in;
  assert o.checks == (
    match receipt {
      case ReceiptMissing =>
        [Check("RECEIPT_MISSING", OkFalse, "no receipt object supplied")]
      case ReceiptPresent(schema, schema_json, input_hash, policy_digest, execution_hash, output_hash, issuer_id_or_empty, issuer_id_raw, signatures, signing_preimage, previous_receipt_hash) =>
        var schemaChecks :=
          if schema == SStr(SCHEMA_V01) then
            [Check("SCHEMA_OK", OkTrue, SCHEMA_V01)]
          else
            [Check("SCHEMA_INVALID", OkFalse, "schema=" + schema_json)];
        var badFields :=
          (if input_hash.SomeStr? && !IsSha256Tagged(input_hash.s) then ["input_hash"] else []) +
          (if policy_digest.SomeStr? && !IsSha256Tagged(policy_digest.s) then ["policy_digest"] else []) +
          (if execution_hash.SomeStr? && !IsSha256Tagged(execution_hash.s) then ["execution_hash"] else []) +
          (if output_hash.SomeStr? && !IsSha256Tagged(output_hash.s) then ["output_hash"] else []);
        var presentFields :=
          (if input_hash.SomeStr? then ["input_hash"] else []) +
          (if policy_digest.SomeStr? then ["policy_digest"] else []) +
          (if execution_hash.SomeStr? then ["execution_hash"] else []) +
          (if output_hash.SomeStr? then ["output_hash"] else []);
        var hashChecks :=
          if |badFields| > 0 then
            [Check("HASH_FIELD_FORMAT_INVALID", OkFalse, JoinComma(badFields))]
          else
            [Check("HASH_FIELD_FORMAT_OK", OkTrue, if |presentFields| == 0 then "(none present)" else JoinComma(presentFields))];
        var sigChecks :=
          if |signatures| == 0 then
            [Check("NO_SIGNATURES", OkFalse, "signatures[] empty or missing")]
          else
            match signing_preimage {
              case PreimageErr(preMsg) =>
                [Check("SIGNING_PREIMAGE_ERROR", OkFalse, preMsg)]
              case PreimageOk(json) =>
                var digest := Sha256(Utf8Encode(json));
                var issuerBase := SplitBeforeHash(issuer_id_or_empty);
                seq(|signatures|, i requires 0 <= i < |signatures| =>
                  var sig := signatures[i];
                  var lbl := "signatures[" + NatToStr(i) + "]";
                  if !sig.is_truthy || sig.alg != SStr("EdDSA") then
                    Check("ALG_UNSUPPORTED", OkFalse, lbl + " alg=" + sig.alg_json)
                  else
                    var kidBase := SplitBeforeHash(sig.kid_or_empty);
                    if |kidBase| == 0 || kidBase != issuerBase then
                      Check("KID_NOT_RESOLVABLE", OkFalse, lbl + " kid=" + sig.kid_raw + " issuer_id=" + issuer_id_raw)
                    else
                      match DidKeyToPublicKey(kidBase) {
                        case BytesErr(pubMsg) =>
                          Check("SIGNATURE_MALFORMED", OkFalse, lbl + " " + pubMsg)
                        case BytesOk(pub) =>
                          match B64UrlToBytes(sig.value_str) {
                            case BytesErr(sigMsg) =>
                              Check("SIGNATURE_MALFORMED", OkFalse, lbl + " " + sigMsg)
                            case BytesOk(sigBytes) =>
                              if |sigBytes| != 64 then
                                Check("SIGNATURE_MALFORMED", OkFalse, lbl + " signature must be 64 bytes, got " + NatToStr(|sigBytes|))
                              else if Ed25519Verify(sigBytes, digest, pub) then
                                Check("SIGNATURE_VALID", OkTrue, lbl + " kid=" + kidBase)
                              else
                                Check("SIGNATURE_INVALID", OkFalse, lbl + " kid=" + kidBase + " digest=sha256:" + BytesToHex(digest))
                          }
                      }
                )
            };
        var prevChecks :=
          match previous_receipt_hash {
            case NoStr => []
            case SomeStr(rawPrev) =>
              match prev_receipt {
                case PrevMissing =>
                  [Check("PREV_LINK_UNVERIFIED", OkNull, "previousReceiptHash present but no previous_receipt was supplied to check it against")]
                case PrevPresent(chain_preimage) =>
                  match chain_preimage {
                    case PreimageErr(prevMsg) =>
                      [Check("PREV_LINK_PREIMAGE_ERROR", OkFalse, prevMsg)]
                    case PreimageOk(prevJson) =>
                      var expectedHex := BytesToHex(Sha256(Utf8Encode(prevJson)));
                      var claimed := ToLowerAscii(StripSha256Prefix(rawPrev));
                      if claimed == expectedHex then
                        [Check("PREV_LINK_OK", OkTrue, "sha256:" + expectedHex)]
                      else
                        [Check("PREV_LINK_MISMATCH", OkFalse, "expected sha256:" + expectedHex + ", receipt claims " + rawPrev)]
                  }
              }
          };
        schemaChecks + hashChecks + sigChecks + prevChecks
    }
  );
  assert o.valid == (forall i :: 0 <= i < |o.checks| ==> o.checks[i].ok != OkFalse);
  assert o.failed_codes == FilterFailedCodes(o.checks);
  assert o.errors == o.failed_codes;
}

lemma WitnessHashAndEncoding()
  ensures IsSha256Tagged("sha256:" + seq(64, _ => '0'))
  ensures !IsSha256Tagged("sha256:short")
  ensures StripSha256Prefix("sha256:AB") == "AB"
  ensures ToLowerAscii("AB") == "ab"
  ensures BytesToHex([0x0a, 0xff]) == "0aff"
  ensures Utf8Encode("ab") == [97, 98]
{
  var zeroHash := "sha256:" + seq(64, _ => '0');
  assert |zeroHash| == 71;
  assert zeroHash[..7] == "sha256:";
  assert forall i :: 7 <= i < 71 ==> zeroHash[i] == '0';
  assert ToLowerAscii("") == "";
  assert ToLowerAscii("B") == "b";
  assert BytesToHex([]) == "";
  assert BytesToHex([0xff]) == "ff";
  assert Utf8Encode("") == [];
  assert Utf8Encode("b") == [98];
  assert JoinComma(["output_hash"]) == "output_hash";
  assert JoinComma(["execution_hash", "output_hash"]) == "execution_hash,output_hash";
  assert JoinComma(["policy_digest", "execution_hash", "output_hash"]) == "policy_digest,execution_hash,output_hash";
}

lemma WitnessKeyAndSignatureParsing()
  ensures SplitBeforeHash("ab#k") == "ab"
  ensures B64UrlToBytes("a=") == BytesErr("base64url must be unpadded and use -_ (not +/=)")
  ensures B64UrlToBytes("abcde") == BytesErr("invalid base64url length")
{
  assert SplitBeforeHash("#k") == "";
  assert SplitBeforeHash("b#k") == "b";
  assert HasDisallowedB64Char("=");
  assert HasDisallowedB64Char("a=");
  assert !HasDisallowedB64Char("");
  assert !HasDisallowedB64Char("e");
  assert !HasDisallowedB64Char("de");
  assert !HasDisallowedB64Char("cde");
  assert !HasDisallowedB64Char("bcde");
  assert !HasDisallowedB64Char("abcde");
}

lemma WitnessDidKey()
  ensures DidKeyToPublicKey("not-a-did") == BytesErr("not a did:key (z-form)")
{
  assert |"not-a-did"| == 9;
  assert "not-a-did"[..9] == "not-a-did";
  assert "not-a-did"[..9] != "did:key:z";
}

lemma WitnessFailedCodesAggregation()
  ensures FilterFailedCodes([
    Check("SCHEMA_OK", OkTrue, SCHEMA_V01),
    Check("HASH_FIELD_FORMAT_OK", OkTrue, "input_hash,policy_digest,execution_hash,output_hash"),
    Check("SIGNATURE_INVALID", OkFalse, "signatures[0]"),
    Check("PREV_LINK_MISMATCH", OkFalse, "mismatch")
  ]) == ["SIGNATURE_INVALID", "PREV_LINK_MISMATCH"]
  ensures FilterFailedCodes([
    Check("SCHEMA_OK", OkTrue, SCHEMA_V01),
    Check("HASH_FIELD_FORMAT_OK", OkTrue, "input_hash,policy_digest,execution_hash,output_hash"),
    Check("SIGNATURE_VALID", OkTrue, "signatures[0]"),
    Check("PREV_LINK_UNVERIFIED", OkNull, "unverified")
  ]) == []
{
  var c1 := [
    Check("SCHEMA_OK", OkTrue, SCHEMA_V01),
    Check("HASH_FIELD_FORMAT_OK", OkTrue, "input_hash,policy_digest,execution_hash,output_hash"),
    Check("SIGNATURE_INVALID", OkFalse, "signatures[0]"),
    Check("PREV_LINK_MISMATCH", OkFalse, "mismatch")
  ];
  assert c1[..1][..0] == [];
  assert FilterFailedCodes(c1[..1]) == [];
  assert c1[..2][..1] == c1[..1];
  assert FilterFailedCodes(c1[..2]) == [];
  assert c1[..3][..2] == c1[..2];
  assert FilterFailedCodes(c1[..3]) == ["SIGNATURE_INVALID"];
  assert c1[..4][..3] == c1[..3];
  assert c1[..4] == c1;

  var c2 := [
    Check("SCHEMA_OK", OkTrue, SCHEMA_V01),
    Check("HASH_FIELD_FORMAT_OK", OkTrue, "input_hash,policy_digest,execution_hash,output_hash"),
    Check("SIGNATURE_VALID", OkTrue, "signatures[0]"),
    Check("PREV_LINK_UNVERIFIED", OkNull, "unverified")
  ];
  assert c2[..1][..0] == [];
  assert FilterFailedCodes(c2[..1]) == [];
  assert c2[..2][..1] == c2[..1];
  assert FilterFailedCodes(c2[..2]) == [];
  assert c2[..3][..2] == c2[..2];
  assert FilterFailedCodes(c2[..3]) == [];
  assert c2[..4][..3] == c2[..3];
  assert c2[..4] == c2;
}
