// did:webvh DID log verifier model.
// Models per-entry self-hash integrity, sequential versionId numbering,
// Base58 did:key Ed25519 public key decoding, Base64 proof decoding,
// update-key authorization and rotation, deactivation handling,
// entry-count bounding, and expected-document comparison.
// SHA-256 digest and Ed25519 signature verification are passed as function parameters.

datatype StrInput =
  | SStr(s: seq<char>)
  | SMissing
  | SNull
  | SWrongType

datatype NumInput =
  | NFinite(v: real, raw: seq<char>)
  | NPosInf
  | NNegInf
  | NNaN
  | NMissing
  | NNull

datatype OptInt =
  | NoInt
  | SomeInt(v: int)

datatype OptStr =
  | NoStr
  | SomeStr(s: seq<char>)

datatype OptBytes =
  | NoBytes
  | SomeBytes(b: seq<int>)

datatype DidOut =
  | DidStr(s: seq<char>)
  | DidWrongType

datatype FailureIdx =
  | FIdxInt(n: int)
  | FIdxReal(v: real)
  | FIdxNegInf

datatype Failure = Failure(
  entry_index: FailureIdx,
  code: seq<char>,
  detail: seq<char>
)

datatype VersionIdInput =
  | VStr(s: seq<char>)
  | VMissing
  | VNull
  | VOther(raw: seq<char>)

datatype KeyItem =
  | KeyStr(s: seq<char>)
  | KeyNonStr

datatype OptKeyList =
  | NoKeyList
  | SomeKeyList(keys: seq<KeyItem>)

datatype ProofInput = ProofInput(
  vm_is_str: bool,
  vm_str: seq<char>,
  proof_value: seq<char>
)

datatype EntryInput = EntryInput(
  version_id: VersionIdInput,
  version_time_canon: seq<char>,
  parameters_canon: seq<char>,
  scid_truthy: bool,
  scid_canon: seq<char>,
  update_keys: OptKeyList,
  deactivate_true: bool,
  state_truthy: bool,
  state_canon: seq<char>,
  proofs: seq<ProofInput>
)

datatype LogInput =
  | LogMissing
  | LogArray(entries: seq<EntryInput>)

datatype MaxEntriesVal =
  | MaxReal(v: real, raw: seq<char>)
  | MaxNegInf

datatype LogState = LogState(
  active_keys: seq<KeyItem>,
  prior_version_id: OptStr,
  deactivated: bool,
  current_version_id: OptStr,
  entries_checked: int,
  last_state_truthy: bool,
  last_state_canon: seq<char>,
  failures: seq<Failure>
)

datatype Out = Out(
  did: DidOut,
  valid: bool,
  entries_checked: int,
  current_version_id: OptStr,
  deactivated: bool,
  failures: seq<Failure>
)

const DEFAULT_MAX_ENTRIES: int := 100
const HARD_MAX_ENTRIES: int := 500
const B58_ALPHABET: seq<char> := "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
const B64_ALPHABET: seq<char> := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

function DigitChar(d: int): char
  requires 0 <= d <= 9
{
  (('0' as int) + d) as char
}

function NatToStr(n: int): seq<char>
  requires n >= 0
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else NatToStr(n / 10) + [DigitChar(n % 10)]
}

function IntToStr(n: int): seq<char>
{
  if n < 0 then "-" + NatToStr(-n)
  else NatToStr(n)
}

function IsDigit(c: char): bool
{
  '0' <= c <= '9'
}

function IsLowerHex(c: char): bool
{
  ('0' <= c <= '9') || ('a' <= c <= 'f')
}

function AllDigits(s: seq<char>): bool
{
  forall i :: 0 <= i < |s| ==> IsDigit(s[i])
}

function AllLowerHex(s: seq<char>): bool
{
  forall i :: 0 <= i < |s| ==> IsLowerHex(s[i])
}

function IsValidVersionId(s: seq<char>): bool
{
  |s| >= 66 &&
  s[|s| - 65] == '-' &&
  AllDigits(s[..|s| - 65]) &&
  AllLowerHex(s[|s| - 64..])
}

function ParseDigitsAcc(s: seq<char>, acc: int): int
  decreases |s|
{
  if |s| == 0 then acc
  else if IsDigit(s[0]) then ParseDigitsAcc(s[1..], acc * 10 + ((s[0] as int) - ('0' as int)))
  else acc
}

function ParseDigits(s: seq<char>): int
{
  ParseDigitsAcc(s, 0)
}

function HexNibble(n: int): char
  requires 0 <= n < 16
{
  if n < 10 then (('0' as int) + n) as char
  else (('a' as int) + (n - 10)) as char
}

function ByteToHex(b: int): seq<char>
{
  var v := b % 256;
  [HexNibble(v / 16), HexNibble(v % 16)]
}

function BytesToHex(bytes: seq<int>): seq<char>
  decreases |bytes|
{
  if |bytes| == 0 then ""
  else ByteToHex(bytes[0]) + BytesToHex(bytes[1..])
}

function CharToUtf8(c: char): seq<int>
{
  var cp := c as int;
  if cp < 0x80 then
    [cp]
  else if cp < 0x800 then
    [0xc0 + (cp / 64), 0x80 + (cp % 64)]
  else if cp < 0x10000 then
    [0xe0 + (cp / 4096), 0x80 + ((cp / 64) % 64), 0x80 + (cp % 64)]
  else
    [0xf0 + (cp / 262144), 0x80 + ((cp / 4096) % 64), 0x80 + ((cp / 64) % 64), 0x80 + (cp % 64)]
}

function Utf8Bytes(s: seq<char>): seq<int>
  decreases |s|
{
  if |s| == 0 then []
  else CharToUtf8(s[0]) + Utf8Bytes(s[1..])
}

function IndexOfChar(alphabet: seq<char>, c: char, i: int): int
  requires 0 <= i <= |alphabet|
  decreases |alphabet| - i
{
  if i == |alphabet| then -1
  else if alphabet[i] == c then i
  else IndexOfChar(alphabet, c, i + 1)
}

function {:opaque} CountLeadingOnes(s: seq<char>): int
  decreases |s|
  ensures 0 <= CountLeadingOnes(s) <= |s|
{
  if |s| == 0 || s[0] != '1' then 0
  else 1 + CountLeadingOnes(s[1..])
}

function ZeroBytes(n: int): seq<int>
  requires n >= 0
  decreases n
{
  if n == 0 then []
  else [0] + ZeroBytes(n - 1)
}

function {:opaque} B58ToNat(s: seq<char>, acc: int): OptInt
  requires acc >= 0
  decreases |s|
  ensures B58ToNat(s, acc).SomeInt? ==> B58ToNat(s, acc).v >= 0
{
  if |s| == 0 then SomeInt(acc)
  else
    var idx := IndexOfChar(B58_ALPHABET, s[0], 0);
    if idx < 0 then NoInt
    else B58ToNat(s[1..], acc * 58 + idx)
}

function NatToBigEndianBytes(n: int): seq<int>
  requires n >= 0
  decreases n
{
  if n == 0 then []
  else NatToBigEndianBytes(n / 256) + [n % 256]
}

function B58Decode(s: seq<char>): OptBytes
{
  var z := CountLeadingOnes(s);
  var numOpt := B58ToNat(s[z..], 0);
  match numOpt {
    case NoInt => NoBytes
    case SomeInt(num) => SomeBytes(ZeroBytes(z) + NatToBigEndianBytes(num))
  }
}

function DidKeyToPublicKey(did: seq<char>): OptBytes
{
  if |did| < 9 || did[..9] != "did:key:z" then NoBytes
  else
    var prefOpt := B58Decode(did[9..]);
    match prefOpt {
      case NoBytes => NoBytes
      case SomeBytes(prefixed) =>
        if |prefixed| == 34 && prefixed[0] == 0xed && prefixed[1] == 0x01 then
          SomeBytes(prefixed[2..])
        else
          NoBytes
    }
}

function StripTrailingEq(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else if s[|s| - 1] == '=' then StripTrailingEq(s[..|s| - 1])
  else s
}

function B64DecodeLoop(s: seq<char>, buf: int, bits: int, acc: seq<int>): OptBytes
  requires bits == 0 || bits == 2 || bits == 4 || bits == 6
  decreases |s|
{
  if |s| == 0 then SomeBytes(acc)
  else
    var idx := IndexOfChar(B64_ALPHABET, s[0], 0);
    if idx < 0 then NoBytes
    else
      var nextBuf := buf * 64 + idx;
      var nextBits := bits + 6;
      if nextBits >= 8 then
        var remBits := nextBits - 8;
        var div := if remBits == 4 then 16 else if remBits == 2 then 4 else 1;
        var b := (nextBuf / div) % 256;
        B64DecodeLoop(s[1..], nextBuf % div, remBits, acc + [b])
      else
        B64DecodeLoop(s[1..], nextBuf, nextBits, acc)
}

function B64ToBytes(s: seq<char>): OptBytes
{
  var stripped := StripTrailingEq(s);
  if |stripped| % 4 == 1 then NoBytes
  else B64DecodeLoop(stripped, 0, 0, [])
}

function SplitBeforeHash(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else if s[0] == '#' then ""
  else [s[0]] + SplitBeforeHash(s[1..])
}

function KeyInList(k: seq<char>, keys: seq<KeyItem>): bool
  decreases |keys|
{
  if |keys| == 0 then false
  else if keys[0] == KeyStr(k) then true
  else KeyInList(k, keys[1..])
}

function VerifyOneProof(
  msgBytes: seq<int>,
  proof: ProofInput,
  activeKeys: seq<KeyItem>,
  ed25519VerifyFn: (seq<int>, seq<int>, seq<int>) -> bool
): bool
{
  if !proof.vm_is_str then false
  else
    var vm := SplitBeforeHash(proof.vm_str);
    if !KeyInList(vm, activeKeys) then false
    else
      var pubOpt := DidKeyToPublicKey(vm);
      var sigOpt := B64ToBytes(proof.proof_value);
      if pubOpt.SomeBytes? && sigOpt.SomeBytes? then
        |pubOpt.b| == 32 && |sigOpt.b| == 64 && ed25519VerifyFn(sigOpt.b, msgBytes, pubOpt.b)
      else
        false
}

function AnyProofAuthorized(
  msgBytes: seq<int>,
  proofs: seq<ProofInput>,
  activeKeys: seq<KeyItem>,
  ed25519VerifyFn: (seq<int>, seq<int>, seq<int>) -> bool
): bool
  decreases |proofs|
{
  if |proofs| == 0 then false
  else if VerifyOneProof(msgBytes, proofs[0], activeKeys, ed25519VerifyFn) then true
  else AnyProofAuthorized(msgBytes, proofs[1..], activeKeys, ed25519VerifyFn)
}

function EffectiveMaxEntries(x: NumInput): MaxEntriesVal
{
  match x {
    case NMissing => MaxReal(DEFAULT_MAX_ENTRIES as real, "100")
    case NNull => MaxReal(DEFAULT_MAX_ENTRIES as real, "100")
    case NNaN => MaxReal(DEFAULT_MAX_ENTRIES as real, "100")
    case NPosInf => MaxReal(HARD_MAX_ENTRIES as real, "500")
    case NNegInf => MaxNegInf
    case NFinite(v, raw) =>
      if v == 0.0 then MaxReal(DEFAULT_MAX_ENTRIES as real, "100")
      else if v >= (HARD_MAX_ENTRIES as real) then MaxReal(HARD_MAX_ENTRIES as real, "500")
      else if (v.Floor as real) == v then MaxReal(v, IntToStr(v.Floor))
      else MaxReal(v, raw)
  }
}

function TruncReal(v: real): int
{
  if v >= 0.0 then v.Floor else -((-v).Floor)
}

function {:opaque} BoundedLen(logLen: int, m: MaxEntriesVal): int
  requires logLen >= 0
  ensures 0 <= BoundedLen(logLen, m) <= logLen
{
  match m {
    case MaxNegInf => 0
    case MaxReal(v, _) =>
      if (logLen as real) > v then
        var t := TruncReal(v);
        if t < 0 then (if logLen + t > 0 then logLen + t else 0)
        else if t < logLen then t else logLen
      else logLen
  }
}

function DidFailure(did_in: StrInput): seq<Failure>
{
  match did_in {
    case SStr(s) =>
      if |s| == 0 then [Failure(FIdxInt(-1), "DID_MISSING", "did is required")]
      else []
    case _ => [Failure(FIdxInt(-1), "DID_MISSING", "did is required")]
  }
}

function MaxEntriesFailure(logLen: int, m: MaxEntriesVal): seq<Failure>
{
  match m {
    case MaxNegInf =>
      [Failure(FIdxNegInf, "MAX_ENTRIES_EXCEEDED", "log has " + IntToStr(logLen) + " entries, bound is -Infinity")]
    case MaxReal(v, raw) =>
      if (logLen as real) > v then
        var fidx := if (v.Floor as real) == v then FIdxInt(v.Floor) else FIdxReal(v);
        [Failure(fidx, "MAX_ENTRIES_EXCEEDED", "log has " + IntToStr(logLen) + " entries, bound is " + raw)]
      else []
  }
}

function DocMismatchFailure(
  boundedLen: int,
  expectedDocTruthy: bool,
  expectedDocCanon: seq<char>,
  lastStateTruthy: bool,
  lastStateCanon: seq<char>
): seq<Failure>
{
  if expectedDocTruthy && lastStateTruthy && lastStateCanon != expectedDocCanon then
    [Failure(FIdxInt(boundedLen - 1), "DOCUMENT_MISMATCH", "resolved state does not match expected_document")]
  else []
}

function VersionIdRawStr(v: VersionIdInput): seq<char>
{
  match v {
    case VStr(s) => s
    case VMissing => "undefined"
    case VNull => "null"
    case VOther(raw) => raw
  }
}

function InitState(): LogState
{
  LogState([], NoStr, false, NoStr, 0, false, "null", [])
}

function StepEntry(
  e: EntryInput,
  idx: int,
  st: LogState,
  sha256Fn: seq<int> -> seq<int>,
  ed25519VerifyFn: (seq<int>, seq<int>, seq<int>) -> bool
): LogState
{
  if !e.version_id.VStr? || !IsValidVersionId(e.version_id.s) then
    st.(
      entries_checked := st.entries_checked + 1,
      failures := st.failures + [Failure(FIdxInt(idx), "VERSION_ID_MALFORMED", VersionIdRawStr(e.version_id))]
    )
  else
    var vid := e.version_id.s;
    var numPart := vid[..|vid| - 65];
    var hashPart := vid[|vid| - 64..];
    var entryNumber := ParseDigits(numPart);
    var fSeq := if entryNumber != idx + 1 then
      [Failure(FIdxInt(idx), "SEQUENCE_BROKEN", "expected entry number " + IntToStr(idx + 1) + ", got " + IntToStr(entryNumber))]
      else [];
    var priorRefCanon := if idx == 0 then e.scid_canon
      else match st.prior_version_id {
        case NoStr => "null"
        case SomeStr(p) => "\"" + p + "\""
      };
    var fScid := if idx == 0 && !e.scid_truthy then
      [Failure(FIdxInt(idx), "SCID_MISSING", "first entry must declare parameters.scid")]
      else [];
    var entryInputJson := "{\"parameters\":" + e.parameters_canon + ",\"state\":" + e.state_canon + ",\"versionId\":" + priorRefCanon + ",\"versionTime\":" + e.version_time_canon + "}";
    var msgBytes := Utf8Bytes(entryInputJson);
    var computedHash := BytesToHex(sha256Fn(msgBytes));
    var fHash := if computedHash != hashPart then
      [Failure(FIdxInt(idx), "ENTRY_HASH_MISMATCH", "expected " + hashPart + ", computed " + computedHash)]
      else [];
    var hasKeys := e.update_keys.SomeKeyList? && |e.update_keys.keys| > 0;
    var fKeys := if idx == 0 && !hasKeys then
      [Failure(FIdxInt(idx), "UPDATE_KEYS_MISSING", "first entry must declare parameters.updateKeys")]
      else [];
    var keysForCheck := if idx == 0 && hasKeys then e.update_keys.keys else st.active_keys;
    var fProof := if |e.proofs| == 0 then
      [Failure(FIdxInt(idx), "PROOF_MISSING", "entry has no proof")]
      else if !AnyProofAuthorized(msgBytes, e.proofs, keysForCheck, ed25519VerifyFn) then
        [Failure(FIdxInt(idx), "UNAUTHORIZED_OR_INVALID_SIGNATURE", "no proof from an active updateKey verified")]
      else [];
    var nextKeys := if idx > 0 && hasKeys then e.update_keys.keys else keysForCheck;
    var nextDeactivated := st.deactivated || e.deactivate_true;
    LogState(
      nextKeys,
      SomeStr(vid),
      nextDeactivated,
      SomeStr(vid),
      st.entries_checked + 1,
      e.state_truthy,
      e.state_canon,
      st.failures + fSeq + fScid + fHash + fKeys + fProof
    )
}

function RunEntries(
  entries: seq<EntryInput>,
  idx: int,
  st: LogState,
  sha256Fn: seq<int> -> seq<int>,
  ed25519VerifyFn: (seq<int>, seq<int>, seq<int>) -> bool
): LogState
  requires 0 <= idx <= |entries|
  decreases |entries| - idx
{
  if idx == |entries| then st
  else if st.deactivated then
    st.(failures := st.failures + [Failure(FIdxInt(idx), "DEACTIVATED_LOG_CONTINUED", "entries present after deactivation")])
  else
    RunEntries(entries, idx + 1, StepEntry(entries[idx], idx, st, sha256Fn, ed25519VerifyFn), sha256Fn, ed25519VerifyFn)
}

method TwinCompute(
  did_in: StrInput,
  log_in: LogInput,
  max_entries_in: NumInput,
  expected_doc_truthy: bool,
  expected_doc_canon: seq<char>,
  sha256Fn: seq<int> -> seq<int>,
  ed25519VerifyFn: (seq<int>, seq<int>, seq<int>) -> bool
) returns (o: Out)
  ensures o.did == (match did_in { case SStr(s) => DidStr(s) case SMissing => DidStr("") case SNull => DidStr("") case SWrongType => DidWrongType })
  ensures o.entries_checked == (match log_in { case LogMissing => 0 case LogArray(entries) => RunEntries(entries[..BoundedLen(|entries|, EffectiveMaxEntries(max_entries_in))], 0, InitState(), sha256Fn, ed25519VerifyFn).entries_checked })
  ensures o.current_version_id == (match log_in { case LogMissing => NoStr case LogArray(entries) => RunEntries(entries[..BoundedLen(|entries|, EffectiveMaxEntries(max_entries_in))], 0, InitState(), sha256Fn, ed25519VerifyFn).current_version_id })
  ensures o.deactivated == (match log_in { case LogMissing => false case LogArray(entries) => RunEntries(entries[..BoundedLen(|entries|, EffectiveMaxEntries(max_entries_in))], 0, InitState(), sha256Fn, ed25519VerifyFn).deactivated })
  ensures o.failures == (match log_in { case LogMissing => DidFailure(did_in) + [Failure(FIdxInt(-1), "LOG_NOT_ARRAY", "did_log must be an array")] case LogArray(entries) => var m := EffectiveMaxEntries(max_entries_in); var bLen := BoundedLen(|entries|, m); var st := RunEntries(entries[..bLen], 0, InitState(), sha256Fn, ed25519VerifyFn); DidFailure(did_in) + MaxEntriesFailure(|entries|, m) + st.failures + DocMismatchFailure(bLen, expected_doc_truthy, expected_doc_canon, st.last_state_truthy, st.last_state_canon) })
  ensures o.valid == (|o.failures| == 0)
{
  var didOut := match did_in {
    case SStr(s) => DidStr(s)
    case SMissing => DidStr("")
    case SNull => DidStr("")
    case SWrongType => DidWrongType
  };

  var prefixFailures := DidFailure(did_in);

  match log_in {
    case LogMissing =>
      var allFailures := prefixFailures + [Failure(FIdxInt(-1), "LOG_NOT_ARRAY", "did_log must be an array")];
      o := Out(didOut, |allFailures| == 0, 0, NoStr, false, allFailures);
    case LogArray(entries) =>
      var m := EffectiveMaxEntries(max_entries_in);
      var bLen := BoundedLen(|entries|, m);
      var boundedLog := entries[..bLen];
      prefixFailures := prefixFailures + MaxEntriesFailure(|entries|, m);

      var st := InitState();
      var idx := 0;
      var stopped := false;
      while idx < |boundedLog| && !stopped
        invariant 0 <= idx <= |boundedLog|
        invariant if stopped then
            st == RunEntries(boundedLog, 0, InitState(), sha256Fn, ed25519VerifyFn)
          else
            RunEntries(boundedLog, idx, st, sha256Fn, ed25519VerifyFn) == RunEntries(boundedLog, 0, InitState(), sha256Fn, ed25519VerifyFn)
        decreases |boundedLog| - idx
      {
        if st.deactivated {
          st := st.(failures := st.failures + [Failure(FIdxInt(idx), "DEACTIVATED_LOG_CONTINUED", "entries present after deactivation")]);
          stopped := true;
          idx := |boundedLog|;
        } else {
          var e := boundedLog[idx];
          if !e.version_id.VStr? || !IsValidVersionId(e.version_id.s) {
            st := st.(
              entries_checked := st.entries_checked + 1,
              failures := st.failures + [Failure(FIdxInt(idx), "VERSION_ID_MALFORMED", VersionIdRawStr(e.version_id))]
            );
          } else {
            var vid := e.version_id.s;
            var numPart := vid[..|vid| - 65];
            var hashPart := vid[|vid| - 64..];
            var entryNumber := ParseDigits(numPart);
            var fSeq := if entryNumber != idx + 1 then
              [Failure(FIdxInt(idx), "SEQUENCE_BROKEN", "expected entry number " + IntToStr(idx + 1) + ", got " + IntToStr(entryNumber))]
              else [];
            var priorRefCanon := if idx == 0 then e.scid_canon
              else match st.prior_version_id {
                case NoStr => "null"
                case SomeStr(p) => "\"" + p + "\""
              };
            var fScid := if idx == 0 && !e.scid_truthy then
              [Failure(FIdxInt(idx), "SCID_MISSING", "first entry must declare parameters.scid")]
              else [];
            var entryInputJson := "{\"parameters\":" + e.parameters_canon + ",\"state\":" + e.state_canon + ",\"versionId\":" + priorRefCanon + ",\"versionTime\":" + e.version_time_canon + "}";
            var msgBytes := Utf8Bytes(entryInputJson);
            var computedHash := BytesToHex(sha256Fn(msgBytes));
            var fHash := if computedHash != hashPart then
              [Failure(FIdxInt(idx), "ENTRY_HASH_MISMATCH", "expected " + hashPart + ", computed " + computedHash)]
              else [];
            var hasKeys := e.update_keys.SomeKeyList? && |e.update_keys.keys| > 0;
            var fKeys := if idx == 0 && !hasKeys then
              [Failure(FIdxInt(idx), "UPDATE_KEYS_MISSING", "first entry must declare parameters.updateKeys")]
              else [];
            var keysForCheck := if idx == 0 && hasKeys then e.update_keys.keys else st.active_keys;
            var fProof := if |e.proofs| == 0 then
              [Failure(FIdxInt(idx), "PROOF_MISSING", "entry has no proof")]
              else if !AnyProofAuthorized(msgBytes, e.proofs, keysForCheck, ed25519VerifyFn) then
                [Failure(FIdxInt(idx), "UNAUTHORIZED_OR_INVALID_SIGNATURE", "no proof from an active updateKey verified")]
              else [];
            var nextKeys := if idx > 0 && hasKeys then e.update_keys.keys else keysForCheck;
            var nextDeactivated := st.deactivated || e.deactivate_true;
            st := LogState(
              nextKeys,
              SomeStr(vid),
              nextDeactivated,
              SomeStr(vid),
              st.entries_checked + 1,
              e.state_truthy,
              e.state_canon,
              st.failures + fSeq + fScid + fHash + fKeys + fProof
            );
          }
          idx := idx + 1;
        }
      }

      var docFail := DocMismatchFailure(bLen, expected_doc_truthy, expected_doc_canon, st.last_state_truthy, st.last_state_canon);
      var allFailures := prefixFailures + st.failures + docFail;
      o := Out(didOut, |allFailures| == 0, st.entries_checked, st.current_version_id, st.deactivated, allFailures);
  }
}

method TwinComputeFull(
  did_in: StrInput,
  log_in: LogInput,
  max_entries_in: NumInput,
  expected_doc_truthy: bool,
  expected_doc_canon: seq<char>,
  sha256Fn: seq<int> -> seq<int>,
  ed25519VerifyFn: (seq<int>, seq<int>, seq<int>) -> bool
) returns (o: Out)
{
  o := TwinCompute(did_in, log_in, max_entries_in, expected_doc_truthy, expected_doc_canon, sha256Fn, ed25519VerifyFn);
}

method AssertSpec(
  did_in: StrInput,
  log_in: LogInput,
  max_entries_in: NumInput,
  expected_doc_truthy: bool,
  expected_doc_canon: seq<char>,
  sha256Fn: seq<int> -> seq<int>,
  ed25519VerifyFn: (seq<int>, seq<int>, seq<int>) -> bool
)
{
  hide *;
  var o := TwinCompute(did_in, log_in, max_entries_in, expected_doc_truthy, expected_doc_canon, sha256Fn, ed25519VerifyFn);
  assert o.did == (match did_in { case SStr(s) => DidStr(s) case SMissing => DidStr("") case SNull => DidStr("") case SWrongType => DidWrongType });
  assert o.entries_checked == (match log_in { case LogMissing => 0 case LogArray(entries) => RunEntries(entries[..BoundedLen(|entries|, EffectiveMaxEntries(max_entries_in))], 0, InitState(), sha256Fn, ed25519VerifyFn).entries_checked });
  assert o.current_version_id == (match log_in { case LogMissing => NoStr case LogArray(entries) => RunEntries(entries[..BoundedLen(|entries|, EffectiveMaxEntries(max_entries_in))], 0, InitState(), sha256Fn, ed25519VerifyFn).current_version_id });
  assert o.deactivated == (match log_in { case LogMissing => false case LogArray(entries) => RunEntries(entries[..BoundedLen(|entries|, EffectiveMaxEntries(max_entries_in))], 0, InitState(), sha256Fn, ed25519VerifyFn).deactivated });
  assert o.failures == (match log_in { case LogMissing => DidFailure(did_in) + [Failure(FIdxInt(-1), "LOG_NOT_ARRAY", "did_log must be an array")] case LogArray(entries) => var m := EffectiveMaxEntries(max_entries_in); var bLen := BoundedLen(|entries|, m); var st := RunEntries(entries[..bLen], 0, InitState(), sha256Fn, ed25519VerifyFn); DidFailure(did_in) + MaxEntriesFailure(|entries|, m) + st.failures + DocMismatchFailure(bLen, expected_doc_truthy, expected_doc_canon, st.last_state_truthy, st.last_state_canon) });
  assert o.valid == (|o.failures| == 0);
}

lemma WitnessMaxEntriesBoundHit()
  ensures EffectiveMaxEntries(NFinite(2.0, "2")) == MaxReal(2.0, "2")
  ensures BoundedLen(3, MaxReal(2.0, "2")) == 2
  ensures MaxEntriesFailure(3, MaxReal(2.0, "2")) == [Failure(FIdxInt(2), "MAX_ENTRIES_EXCEEDED", "log has 3 entries, bound is 2")]
{
  reveal BoundedLen;
  assert (2.0).Floor == 2;
  assert IntToStr(2) == "2";
  assert IntToStr(3) == "3";
  assert "log has " + "3" == "log has 3";
  assert "log has 3" + " entries, bound is " == "log has 3 entries, bound is ";
  assert "log has 3 entries, bound is " + "2" == "log has 3 entries, bound is 2";
}

lemma WitnessDeactivatedLogContinued(
  e0: EntryInput,
  e1: EntryInput,
  e2: EntryInput,
  e3: EntryInput,
  sha256Fn: seq<int> -> seq<int>,
  ed25519VerifyFn: (seq<int>, seq<int>, seq<int>) -> bool
)
  ensures
    var vid3 := "3-764d849c55e855697a3e763cf929c2208b4fe921d902341cbaf7ad7c933cc289";
    var st3 := LogState([], SomeStr(vid3), true, SomeStr(vid3), 3, false, "null", []);
    var res := RunEntries([e0, e1, e2, e3], 3, st3, sha256Fn, ed25519VerifyFn);
    res.entries_checked == 3 &&
    res.deactivated == true &&
    res.current_version_id == SomeStr(vid3) &&
    res.failures == [Failure(FIdxInt(3), "DEACTIVATED_LOG_CONTINUED", "entries present after deactivation")]
{
}

lemma WitnessDidAndEdgeCases()
  ensures DidFailure(SMissing) == [Failure(FIdxInt(-1), "DID_MISSING", "did is required")]
  ensures DidFailure(SStr("")) == [Failure(FIdxInt(-1), "DID_MISSING", "did is required")]
  ensures DidFailure(SStr("did:webvh:{SCID}:example.com:agents:alpha")) == []
  ensures EffectiveMaxEntries(NMissing) == MaxReal(100.0, "100")
  ensures EffectiveMaxEntries(NPosInf) == MaxReal(500.0, "500")
  ensures EffectiveMaxEntries(NNaN) == MaxReal(100.0, "100")
  ensures EffectiveMaxEntries(NFinite(0.0, "0")) == MaxReal(100.0, "100")
  ensures EffectiveMaxEntries(NFinite(1000.0, "1000")) == MaxReal(500.0, "500")
  ensures ParseDigits("1") == 1
  ensures ParseDigits("2") == 2
  ensures BytesToHex([0xe4, 0x2e]) == "e42e"
{
}
