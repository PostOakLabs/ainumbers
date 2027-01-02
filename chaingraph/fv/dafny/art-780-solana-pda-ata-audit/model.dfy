// Exact model of the Solana PDA and ATA audit. It parses base58 addresses, decodes seeds
// (utf8 or hex), checks the seed limits, builds the derivation preimage, scans bumps 255 down
// to 1 for the first off-curve result, and reports the ATA addresses side by side.
// SHA-256 and the on-curve test are function parameters. Base58 encode and decode, UTF-8
// encoding, JSON text rendering and every check are modelled here with exact arithmetic.

// Text is a sequence of UTF-16 code units.
type str = seq<int>
// A JSON value: missing (absent or undefined), null, wrong type, true/false, a finite number
// with its exact value m * 10^-e and the text JavaScript prints for it, the non-finite numbers,
// a string, an array and an object with its members in property order.
datatype J = JMissing | JNull | JWrong | JBool(b: bool) | JNum(m: int, e: int, t: str) | JNaN | JInf | JNegInf | JStr(s: str) | JArr(a: seq<J>) | JObj(o: seq<(str, J)>)
datatype Opt = None | Some(v: J)
// Output values, converted to JavaScript by the driver.
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function Find(m: seq<(str, J)>, k: str): Opt { if |m| == 0 then None else if m[0].0 == k then Some(m[0].1) else Find(m[1..], k) }
// Member lookup of an object. An absent member and an undefined value both give JMissing.
function Prop(pp: Opt, k: str): Opt {
  if pp.Some? && pp.v.JObj? then Find(pp.v.o, k) else None
}
// Member lookup of an object that gives JMissing when the member is absent (null stays null).
function PropJ(o: seq<(str, J)>, k: str): J { var f := Find(o, k); if f.Some? then f.v else JMissing }
// Top-level parameter object: any value that is not an object (null, array, number and so on) gives an empty object.
function Params(pp: Opt): Opt { if pp.Some? && pp.v.JObj? then pp else Some(JObj([])) }
// Top-level member after null removal: null becomes absent; absent stays absent.
function Top(pp: Opt, k: str): J {
  var f := Prop(Params(pp), k);
  if f.Some? then (if f.v.JNull? then JMissing else f.v) else JMissing
}
// Value that the nullish operator turns into null: absent or null gives JNull, else the value.
function NullOf(v: J): J { if v.JMissing? then JNull else v }
function NonEmptyStr(v: J): bool { v.JStr? && |v.s| > 0 }

function NatStr(n: nat): str decreases n { if n < 10 then [48 + n] else NatStr(n / 10) + [48 + n % 10] }
function IntStr(n: int): str { if n < 0 then [45] + NatStr(-n) else NatStr(n) }
function Pow10(k: nat): int { if k == 0 then 1 else 10 * Pow10(k - 1) }
predicate IntNum(m: int, e: int) { e <= 0 || (Pow10(e) > 0 && m % Pow10(e) == 0) }
function IntVal(m: int, e: int): int { if e <= 0 then m * Pow10(-e) else if Pow10(e) > 0 then m / Pow10(e) else 0 }

predicate HexDig(c: int) { 48 <= c <= 57 || 65 <= c <= 70 || 97 <= c <= 102 }
function HexAllFrom(s: str, i: nat): bool decreases |s| - i requires i <= |s| { if i >= |s| then true else HexDig(s[i]) && HexAllFrom(s, i + 1) }
function HexAll(s: str): bool { HexAllFrom(s, 0) }
function HexVal(c: int): int { if 48 <= c <= 57 then c - 48 else if 65 <= c <= 70 then c - 55 else if 97 <= c <= 102 then c - 87 else 0 }
// Hex text to bytes, two characters per byte. Callers pass normalized even-length hex only.
function HexBytes(s: str): seq<int> { seq(|s| / 2, i requires 0 <= i < |s| / 2 => HexVal(s[2 * i]) * 16 + HexVal(s[2 * i + 1])) }
function FlattenSeq(parts: seq<seq<int>>): seq<int> decreases |parts| { if |parts| == 0 then [] else parts[0] + FlattenSeq(parts[1..]) }
// UTF-8 encoding of UTF-16 text: surrogate pairs become four bytes, lone surrogates become U+FFFD.
function Utf8(s: str): seq<int> { Utf8From(s, 0) }
function Utf8From(s: str, i: nat): seq<int> decreases |s| - i
  requires i <= |s|
{
  if i >= |s| then [] else
  var code := s[i];
  if 0xD800 <= code <= 0xDBFF then
    (if i + 1 < |s| && 0xDC00 <= s[i + 1] <= 0xDFFF then
      var cp := (code - 0xD800) * 0x400 + (s[i + 1] - 0xDC00) + 0x10000;
      [240 + cp / 262144, 128 + (cp / 4096) % 64, 128 + (cp / 64) % 64, 128 + cp % 64] + Utf8From(s, i + 2)
    else [0xEF, 0xBF, 0xBD] + Utf8From(s, i + 1))
  else if 0xDC00 <= code <= 0xDFFF then [0xEF, 0xBF, 0xBD] + Utf8From(s, i + 1)
  else if code < 0x80 then [code] + Utf8From(s, i + 1)
  else if code < 0x800 then [192 + code / 64, 128 + code % 64] + Utf8From(s, i + 1)
  else [224 + code / 4096, 128 + (code / 64) % 64, 128 + code % 64] + Utf8From(s, i + 1)
}

// ---- small output wrappers ----
datatype MS = MSNo | MSYes(s: str)
datatype MB = MBNo | MBYes(b: bool)
datatype MI = MINo | MIYes(v: int)
function MSO(m: MS): O { if m.MSYes? then OStr(m.s) else ONull }
function MBO(m: MB): O { if m.MBYes? then OBool(m.b) else ONull }
function MIO(m: MI): O { if m.MIYes? then OInt(m.v) else ONull }
function SOf(m: MS): str { if m.MSYes? then m.s else [] }
function JStrOf(v: J): str { if v.JStr? then v.s else [] }

// ---- JSON.stringify text ----
function HexC(d: int): int { if d < 10 then 48 + d else 87 + d }
function FourHex(c: int): str { [HexC((c / 4096) % 16), HexC((c / 256) % 16), HexC((c / 16) % 16), HexC(c % 16)] }
// JSON string body: quote, backslash and control characters are escaped; a surrogate pair stays
// as written (two code units); a lone surrogate is written as a \u escape.
function EscFrom(s: str, i: nat): str decreases |s| - i
  requires i <= |s|
{
  if i >= |s| then [] else
  var c := s[i];
  if c == 34 then [92, 34] + EscFrom(s, i + 1)
  else if c == 92 then [92, 92] + EscFrom(s, i + 1)
  else if c == 8 then [92, 98] + EscFrom(s, i + 1)
  else if c == 9 then [92, 116] + EscFrom(s, i + 1)
  else if c == 10 then [92, 110] + EscFrom(s, i + 1)
  else if c == 12 then [92, 102] + EscFrom(s, i + 1)
  else if c == 13 then [92, 114] + EscFrom(s, i + 1)
  else if c < 0x20 then [92, 117, 48, 48, HexC(c / 16), HexC(c % 16)] + EscFrom(s, i + 1)
  else if 0xD800 <= c <= 0xDBFF then
    (if i + 1 < |s| && 0xDC00 <= s[i + 1] <= 0xDFFF then [c, s[i + 1]] + EscFrom(s, i + 2)
     else [92, 117] + FourHex(c) + EscFrom(s, i + 1))
  else if 0xDC00 <= c <= 0xDFFF then [92, 117] + FourHex(c) + EscFrom(s, i + 1)
  else [c] + EscFrom(s, i + 1)
}
function JsonStr(s: str): str { [34] + EscFrom(s, 0) + [34] }
// Join text parts with a separator; empty parts are skipped.
function JoinNonEmpty(parts: seq<str>, sep: str): str decreases |parts| {
  if |parts| == 0 then [] else
  var rest := JoinNonEmpty(parts[1..], sep);
  if parts[0] == [] then rest else if rest == [] then parts[0] else parts[0] + sep + rest
}
// Text of a value as JSON.stringify prints it: strings quoted, non-finite numbers and absent
// values as null, booleans true/false, arrays and objects with their members (members whose
// value is undefined are left out).
function JsonValue(v: J): str {
  match v
  case JStr(s) => JsonStr(s)
  case JNum(m, e, t) => t
  case JBool(b) => if b then U("true") else U("false")
  case JArr(a) => [91] + JoinNonEmpty(seq(|a|, i requires 0 <= i < |a| => JsonValue(a[i])), [44]) + [93]
  case JObj(o) => [123] + JoinNonEmpty(seq(|o|, i requires 0 <= i < |o| => if o[i].1.JMissing? || o[i].1.JWrong? then [] else JsonStr(o[i].0) + [58] + JsonValue(o[i].1)), [44]) + [125]
  case _ => U("null")
}

// ---- base58 ----
// Base58 alphabet: the character at digit position k (a digit is 0 to 57).
function B58Chr(k: int): int {
  if (k == 0) then 49
  else if (k == 1) then 50
  else if (k == 2) then 51
  else if (k == 3) then 52
  else if (k == 4) then 53
  else if (k == 5) then 54
  else if (k == 6) then 55
  else if (k == 7) then 56
  else if (k == 8) then 57
  else if (k == 9) then 65
  else if (k == 10) then 66
  else if (k == 11) then 67
  else if (k == 12) then 68
  else if (k == 13) then 69
  else if (k == 14) then 70
  else if (k == 15) then 71
  else if (k == 16) then 72
  else if (k == 17) then 74
  else if (k == 18) then 75
  else if (k == 19) then 76
  else if (k == 20) then 77
  else if (k == 21) then 78
  else if (k == 22) then 80
  else if (k == 23) then 81
  else if (k == 24) then 82
  else if (k == 25) then 83
  else if (k == 26) then 84
  else if (k == 27) then 85
  else if (k == 28) then 86
  else if (k == 29) then 87
  else if (k == 30) then 88
  else if (k == 31) then 89
  else if (k == 32) then 90
  else if (k == 33) then 97
  else if (k == 34) then 98
  else if (k == 35) then 99
  else if (k == 36) then 100
  else if (k == 37) then 101
  else if (k == 38) then 102
  else if (k == 39) then 103
  else if (k == 40) then 104
  else if (k == 41) then 105
  else if (k == 42) then 106
  else if (k == 43) then 107
  else if (k == 44) then 109
  else if (k == 45) then 110
  else if (k == 46) then 111
  else if (k == 47) then 112
  else if (k == 48) then 113
  else if (k == 49) then 114
  else if (k == 50) then 115
  else if (k == 51) then 116
  else if (k == 52) then 117
  else if (k == 53) then 118
  else if (k == 54) then 119
  else if (k == 55) then 120
  else if (k == 56) then 121
  else if (k == 57) then 122
  else 49
}
function B58IdxFrom(c: int, i: nat): int decreases 58 - i { if i >= 58 then -1 else if B58Chr(i) == c then i else B58IdxFrom(c, i + 1) }
function B58Dig(c: int): int { B58IdxFrom(c, 0) }
function B58AllFrom(s: str, i: nat): bool decreases |s| - i requires i <= |s| { if i >= |s| then true else B58Dig(s[i]) >= 0 && B58AllFrom(s, i + 1) }
function B58Valid(s: str): bool { B58AllFrom(s, 0) }
function PowInt(a: int, k: nat): int { if k == 0 then 1 else a * PowInt(a, k - 1) }
// Number of leading '1' characters.
function Zeros(s: str, i: nat): nat decreases |s| - i requires i <= |s| ensures Zeros(s, i) <= |s| { if i < |s| && s[i] == 49 then Zeros(s, i + 1) else i }
// Base58 value of the suffix from index i.
function B58Val(s: str, i: nat): int decreases |s| - i requires i <= |s| { if i >= |s| then 0 else B58Dig(s[i]) * PowInt(58, |s| - 1 - i) + B58Val(s, i + 1) }
// Minimal big-endian bytes of a non-negative integer; zero gives no bytes.
function BEmin(n: int): seq<int> decreases n { if n <= 0 then [] else if n < 256 then [n % 256] else BEmin(n / 256) + [n % 256] }
// Decode: one zero byte per leading '1', then the minimal big-endian bytes of the remaining value.
function B58Dec(s: str): seq<int> { var z := Zeros(s, 0); seq(z, i requires 0 <= i < z => 0) + BEmin(B58Val(s, z)) }
function Ones(k: nat): str { seq(k, i requires 0 <= i < k => 49) }
// Little-endian base58 digits of a positive integer.
function B58Digits(v: int): seq<int> decreases v { if v < 58 then [v] else [v % 58] + B58Digits(v / 58) }
function RDigits(d: seq<int>, i: int): str decreases i { if i < 0 || i >= |d| then [] else [if 0 <= d[i] < 58 then B58Chr(d[i]) else 48] + RDigits(d, i - 1) }
// Big-endian value of bytes from index i.
function BEVal(b: seq<int>, i: nat): int decreases |b| - i requires i <= |b| { if i >= |b| then 0 else b[i] * PowInt(256, |b| - 1 - i) + BEVal(b, i + 1) }
// Leading zero bytes of a byte string.
function LeadZeros(b: seq<int>, i: nat): nat decreases |b| - i requires i <= |b| ensures LeadZeros(b, i) <= |b| { if i < |b| && b[i] == 0 then LeadZeros(b, i + 1) else i }
// Encode: one '1' per leading zero byte, then the base58 digits of the remaining value;
// a value of zero still prints its one zero digit.
function B58Enc(b: seq<int>): str {
  var z := LeadZeros(b, 0);
  var v := BEVal(b, z);
  var d := if v == 0 then [0] else B58Digits(v);
  Ones(z) + RDigits(d, |d| - 1)
}

// A parsed Solana address: 32 bytes or nothing.
datatype Addr = AddrNo | AddrYes(bytes: seq<int>)
function ABytes(a: Addr): seq<int> { if a.AddrYes? then a.bytes else [] }
// A base58 string of 1 to 64 characters that decodes to exactly 32 bytes.
function ParseAddr(v: J): Addr {
  if v.JStr? && |v.s| > 0 && |v.s| <= 64 && B58Valid(v.s) then
    var d := B58Dec(v.s);
    if |d| == 32 then AddrYes(d) else AddrNo
  else AddrNo
}

// ---- constants of the derivation ----
const MARKER := U("ProgramDerivedAddress")
const ATA_ID := U("ATokenGPvbdGVxr1b2hvZbsiqW5xWH25efTNsLJA8knL")
const CLASSIC_ID := U("TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA")
const T22_ID := U("TokenzQdBNbLqP5VEhdkAS6EPFLC1PHnBqCXEpPxuEb")
const SEEDS_TYPE_MSG := U("seeds must be an array of { data, encoding } objects, encoding \"utf8\" or \"hex\", in derivation order; an empty array is valid.")
const ATA_SHAPE_MSG := U("ATA mode needs all three of wallet, mint and token_program_id as non-empty base58 strings (token_program_id is the token program the mint lives under, classic or Token-2022).")
const NOTE := U("Derivation per the pinned Solana sources: SHA-256 over seeds (declared order) then the bump byte then the program id then the bytes \"ProgramDerivedAddress\" (solana-labs/solana sdk/program/src/pubkey.rs at 7700cb3128c1f19820de67b81aa45d18f73d2ac0, create_program_address L585-L616); a result that decompresses to an Ed25519 curve point can never be a program-derived address, reported as on_curve. The canonical bump scan follows try_find_program_address (L510-L545) and its successor (anza-xyz/solana-sdk address/src/derive.rs): candidate bumps run 255 down to 1 and the first off-curve result wins, so bump 0 is outside the search space and a claimed bump of 0 is non-canonical even when its recomputed address matches; the row gloss that said 255 to 0 is corrected here per the primary text. Limits: at most 16 seeds including the bump seed, each seed at most 32 bytes (MAX_SEEDS 16, MAX_SEED_LEN 32), restated as facts, never silently dropped. ATA derivation uses seeds [wallet, token program id, mint] under program ATokenGPvbdGVxr1b2hvZbsiqW5xWH25efTNsLJA8knL (solana-program/associated-token-account at 4004274dfb861e09570af873b46cb0b0919e8df0, interface/src/address.rs L67-L74); the classic-program side by side uses TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA, and token_program_mismatch is true exactly when the mint is declared under Token-2022 (TokenzQdBNbLqP5VEhdkAS6EPFLC1PHnBqCXEpPxuEb, spl-token-2022-interface 3.1.2 src/lib.rs L29) and the two addresses differ, the wrong-derivation class the pinned ATA source itself deprecates. Off-curve testing is @noble/curves ed25519 point decompression. All comparisons are string equality on pasted values; this kernel reads nothing on-chain.")

// ---- parameter reads ----
function ProgId(pp: Opt): J { Top(pp, U("program_id")) }
function SeedsJ(pp: Opt): J { Top(pp, U("seeds")) }
function BumpJ(pp: Opt): J { Top(pp, U("bump")) }
function ClaimJ(pp: Opt): J { Top(pp, U("claimed_address")) }
function Wallet(pp: Opt): J { Top(pp, U("wallet")) }
function Mint(pp: Opt): J { Top(pp, U("mint")) }
function TokenProg(pp: Opt): J { Top(pp, U("token_program_id")) }

// ---- seeds ----
// One declared seed object: data must be a string, encoding "utf8" or "hex"; hex data must be even hex.
// Failure kinds: 1 not an object, 2 data is not a string, 3 encoding is not utf8 or hex, 4 bad hex data.
datatype SeedR = SeedOk(b: seq<int>) | SeedBad(kind: int)
function SeedOf(e: J): SeedR {
  if !e.JObj? then SeedBad(1) else
  var dv := PropJ(e.o, U("data"));
  var ev := PropJ(e.o, U("encoding"));
  if !dv.JStr? then SeedBad(2)
  else if !(ev.JStr? && (ev.s == U("utf8") || ev.s == U("hex"))) then SeedBad(3)
  else if ev.s == U("utf8") then SeedOk(Utf8(dv.s))
  else if |dv.s| % 2 == 0 && HexAll(dv.s) then SeedOk(HexBytes(dv.s))
  else SeedBad(4)
}
datatype SeedsR = SeedsOk(bs: seq<seq<int>>) | SeedsFail(kind: int, idx: nat, data: J, enc: J)
// Read the seeds in order and keep the first failing seed with its kind and values.
function ReadSeedsWith(a: seq<J>, i: nat): SeedsR decreases |a| - i {
  if i >= |a| then SeedsOk([]) else
  var e := a[i];
  var r := SeedOf(e);
  if r.SeedBad? then PickFail(r.kind, i, e)
  else
    var rest := ReadSeedsWith(a, i + 1);
    if rest.SeedsFail? then rest else SeedsOk([r.b] + rest.bs)
}
function PickFail(kind: int, i: nat, e: J): SeedsR {
  if e.JObj? then SeedsFail(kind, i, PropJ(e.o, U("data")), PropJ(e.o, U("encoding")))
  else SeedsFail(kind, i, JMissing, JMissing)
}
function SRKind(r: SeedsR): int { if r.SeedsFail? then r.kind else 0 }
function SRIdx(r: SeedsR): nat { if r.SeedsFail? then r.idx else 0 }
function SRData(r: SeedsR): J { if r.SeedsFail? then r.data else JMissing }
function SREnc(r: SeedsR): J { if r.SeedsFail? then r.enc else JMissing }
// Seeds record: ok with the bytes, or the first failing seed.
function SeedRes(pp: Opt): SeedsR {
  var sv := SeedsJ(pp);
  if sv.JArr? then ReadSeedsWith(sv.a, 0) else SeedsFail(0, 0, JMissing, JMissing)
}
// Seed byte strings in declared order (empty when seeds are absent or malformed).
function SeedList(pp: Opt): seq<seq<int>> { var r := SeedRes(pp); if r.SeedsOk? then r.bs else [] }

// ---- validation stages, in the order the tool checks them ----
predicate ProgShapeOk(pp: Opt) { NonEmptyStr(ProgId(pp)) }
// A valid address: non-empty string, 1 to 64 base58 characters, 32 decoded bytes.
predicate ProgOk(pp: Opt) { NonEmptyStr(ProgId(pp)) && ParseAddr(ProgId(pp)).AddrYes? }
predicate SeedsTypeOk(pp: Opt) { SeedsJ(pp).JArr? }
predicate SeedsOkP(pp: Opt) { SeedsTypeOk(pp) && SeedRes(pp).SeedsOk? }
predicate SeedFailP(pp: Opt, kd: int) { SeedRes(pp).SeedsFail? && SRKind(SeedRes(pp)) == kd }
// A number is a valid bump when it is a finite integer 0..255.
predicate GoodBump(v: J) { v.JNum? && IntNum(v.m, v.e) && 0 <= IntVal(v.m, v.e) && IntVal(v.m, v.e) <= 255 }
function BumpOf(pp: Opt): int { var v := BumpJ(pp); if GoodBump(v) then IntVal(v.m, v.e) else 0 }
predicate ClaimOk(pp: Opt) { NonEmptyStr(ClaimJ(pp)) && ParseAddr(ClaimJ(pp)).AddrYes? }
// The optional wallet, mint and token program triple is used when at least one of the three members is present.
predicate HasAta(pp: Opt) { !Wallet(pp).JMissing? || !Mint(pp).JMissing? || !TokenProg(pp).JMissing? }
predicate AtaAllStr(pp: Opt) { NonEmptyStr(Wallet(pp)) && NonEmptyStr(Mint(pp)) && NonEmptyStr(TokenProg(pp)) }
predicate AtaOk(pp: Opt) { !HasAta(pp) || (AtaAllStr(pp) && ParseAddr(Wallet(pp)).AddrYes? && ParseAddr(Mint(pp)).AddrYes? && ParseAddr(TokenProg(pp)).AddrYes?) }

// Which refusal the input earns, or none. Checked in this order: program_id presence, program_id
// parse, seeds array, each seed in order, bump, claimed_address presence, claimed_address parse,
// ATA triple presence, wallet parse, mint parse, token_program_id parse.
datatype RefK = RKNone | RKProgShape | RKProgDecode | RKSeedsType | RKSeed(kind: int, idx: nat, data: J, enc: J) | RKBump | RKClaimShape | RKClaimDecode | RKAtaShape | RKAtaWallet | RKAtaMint | RKAtaProg
function RefOf(pp: Opt): RefK {
  if !ProgShapeOk(pp) then RKProgShape
  else if !ProgOk(pp) then RKProgDecode
  else if !SeedsTypeOk(pp) then RKSeedsType
  else if SeedRes(pp).SeedsFail? then RKSeed(SRKind(SeedRes(pp)), SRIdx(SeedRes(pp)), SRData(SeedRes(pp)), SREnc(SeedRes(pp)))
  else if !GoodBump(BumpJ(pp)) then RKBump
  else if !NonEmptyStr(ClaimJ(pp)) then RKClaimShape
  else if !ClaimOk(pp) then RKClaimDecode
  else if HasAta(pp) && !AtaAllStr(pp) then RKAtaShape
  else if HasAta(pp) && ParseAddr(Wallet(pp)).AddrNo? then RKAtaWallet
  else if HasAta(pp) && ParseAddr(Mint(pp)).AddrNo? then RKAtaMint
  else if HasAta(pp) && ParseAddr(TokenProg(pp)).AddrNo? then RKAtaProg
  else RKNone
}
function RefCode(k: RefK): str {
  if k == RKNone then []
  else if k == RKProgShape || k == RKProgDecode then U("program_id_invalid")
  else if k == RKSeedsType || k.RKSeed? then U("seeds_malformed")
  else if k == RKBump then U("bump_invalid")
  else if k == RKClaimShape || k == RKClaimDecode then U("claimed_address_invalid")
  else U("ata_triple_malformed")
}
function RefUpper(k: RefK): str {
  if k == RKNone then []
  else if k == RKProgShape || k == RKProgDecode then U("PROGRAM_ID_INVALID")
  else if k == RKSeedsType || k.RKSeed? then U("SEEDS_MALFORMED")
  else if k == RKBump then U("BUMP_INVALID")
  else if k == RKClaimShape || k == RKClaimDecode then U("CLAIMED_ADDRESS_INVALID")
  else U("ATA_TRIPLE_MALFORMED")
}
function RefDetail(pp: Opt, k: RefK): str {
  if k == RKProgShape then U("program_id must be a non-empty base58 string (the claimed owning program address); got ") + JsonValue(NullOf(ProgId(pp))) + U(".")
  else if k == RKProgDecode then U("program_id must decode as base58 to 32 bytes (a Solana address); got ") + JsonValue(ProgId(pp)) + U(".")
  else if k == RKSeedsType then SEEDS_TYPE_MSG
  else if k.RKSeed? then
    (if k.kind == 1 then U("seeds[") + NatStr(k.idx) + U("] must be an object { data, encoding }.")
     else if k.kind == 2 then U("seeds[") + NatStr(k.idx) + U("].data must be a string (empty string is a valid seed); got ") + JsonValue(NullOf(k.data)) + U(".")
     else if k.kind == 3 then U("seeds[") + NatStr(k.idx) + U("].encoding must be \"utf8\" or \"hex\" (declared per seed); got ") + JsonValue(NullOf(k.enc)) + U(".")
     else U("seeds[") + NatStr(k.idx) + U("].data with encoding \"hex\" must be an even-length hex string; got ") + JsonValue(k.data) + U("."))
  else if k == RKBump then U("bump must be an integer 0..255 (a single seed byte); got ") + JsonValue(NullOf(BumpJ(pp))) + U(".")
  else if k == RKClaimShape then U("claimed_address must be a non-empty base58 string; got ") + JsonValue(NullOf(ClaimJ(pp))) + U(".")
  else if k == RKClaimDecode then U("claimed_address must decode as base58 to 32 bytes (a Solana address); got ") + JsonValue(ClaimJ(pp)) + U(".")
  else if k == RKAtaShape then ATA_SHAPE_MSG
  else if k == RKAtaWallet then U("ATA wallet must decode as base58 to 32 bytes; got ") + JsonValue(Wallet(pp)) + U(".")
  else if k == RKAtaMint then U("ATA mint must decode as base58 to 32 bytes; got ") + JsonValue(Mint(pp)) + U(".")
  else if k == RKAtaProg then U("ATA token_program_id must decode as base58 to 32 bytes; got ") + JsonValue(TokenProg(pp)) + U(".")
  else []
}

// ---- derivation, around the two function parameters ----
// Preimage = seeds in order, then the bump byte, then the 32-byte program id, then the marker.
function Preimage(sb: seq<seq<int>>, bump: int, prog: seq<int>): seq<int> { FlattenSeq(sb) + [bump] + prog + Utf8(MARKER) }
// S256 is SHA-256 over a byte string; C is the Ed25519 on-curve test of a 32-byte string.
function Derive(S256: seq<int> -> seq<int>, sb: seq<seq<int>>, bump: int, prog: seq<int>): seq<int> { S256(Preimage(sb, bump, prog)) }

// Limits: at most 16 seeds including the bump (so at most 15 declared seeds), each declared seed at most 32 bytes.
function OverLenFrom(sb: seq<seq<int>>, i: nat): seq<(int, int)> decreases |sb| - i {
  if i >= |sb| then [] else (if |sb[i]| > 32 then [(i, |sb[i]|)] else []) + OverLenFrom(sb, i + 1)
}
function OverLen(sb: seq<seq<int>>): seq<(int, int)> { OverLenFrom(sb, 0) }
function AllLenOk(sb: seq<seq<int>>, i: nat): bool decreases |sb| - i { if i >= |sb| then true else |sb[i]| <= 32 && AllLenOk(sb, i + 1) }
predicate LimitsOk(sb: seq<seq<int>>) { |sb| + 1 <= 16 && AllLenOk(sb, 0) }
function CountExceeds(sb: seq<seq<int>>): bool { |sb| + 1 > 16 }

// Canonical bump scan: bump b down to 1; the first off-curve result wins. Bump 0 is never tried.
datatype Canon = CanonNo | CanonYes(bump: int, addr: str)
function CanBump(c: Canon): MI { if c.CanonYes? then MIYes(c.bump) else MINo }
function CanAddr(c: Canon): MS { if c.CanonYes? then MSYes(c.addr) else MSNo }
opaque function FindCan(S256: seq<int> -> seq<int>, C: seq<int> -> bool, sb: seq<seq<int>>, prog: seq<int>, b: int): Canon
  requires 1 <= b <= 255
  decreases b
{
  if !C(Derive(S256, sb, b, prog)) then CanonYes(b, B58Enc(Derive(S256, sb, b, prog)))
  else if b == 1 then CanonNo
  else FindCan(S256, C, sb, prog, b - 1)
}
lemma FindCanOk(S256: seq<int> -> seq<int>, C: seq<int> -> bool, sb: seq<seq<int>>, prog: seq<int>, b: int)
  requires 1 <= b <= 255
  ensures var c := FindCan(S256, C, sb, prog, b); c.CanonYes? ==> 1 <= c.bump <= b && !C(Derive(S256, sb, c.bump, prog)) && c.addr == B58Enc(Derive(S256, sb, c.bump, prog)) && forall k | c.bump < k <= b :: C(Derive(S256, sb, k, prog))
  ensures var c := FindCan(S256, C, sb, prog, b); c.CanonNo? ==> forall k | 1 <= k <= b :: C(Derive(S256, sb, k, prog))
  decreases b
{
  reveal FindCan();
  if !C(Derive(S256, sb, b, prog)) {
  } else if b > 1 {
    FindCanOk(S256, C, sb, prog, b - 1);
  }
}

// Byte helpers for the ATA triple.
function ProgBytes(pp: Opt): seq<int> { ABytes(ParseAddr(ProgId(pp))) }
function WalletBytes(pp: Opt): seq<int> { ABytes(ParseAddr(Wallet(pp))) }
function MintBytes(pp: Opt): seq<int> { ABytes(ParseAddr(Mint(pp))) }
function TokenProgBytes(pp: Opt): seq<int> { ABytes(ParseAddr(TokenProg(pp))) }
function AtaProgBytes(): seq<int> { ABytes(ParseAddr(JStr(ATA_ID))) }
function ClassicBytes(): seq<int> { ABytes(ParseAddr(JStr(CLASSIC_ID))) }

// ---- the core result ----
datatype Core = Core(refused: bool, err: str, detail: str, code: str, programId: str, seedCount: int, seedCountBump: int, overLen: seq<(int, int)>, countExceeds: bool,
  derived: MS, onCurve: MB, verdict: str, bump: int, claimedAddress: str, matches: MB, canonBump: MI, canonAddr: MS, canonIsClaimed: MB,
  hasAta: bool, wallet: str, mint: str, tokenProg: str, declaredT22: bool, declaredClassic: bool,
  declAtaBump: MI, declAtaAddr: MS, clasAtaBump: MI, clasAtaAddr: MS, ataDiffer: MB, ataMismatch: MB, note: str)

function RefusalCore(code: str, upper: str, detail: str): Core {
  Core(true, code, detail, upper, [], 0, 0, [], false, MSNo, MBNo, [], 0, [], MBNo, MINo, MSNo, MBNo, false, [], [], [], false, false, MINo, MSNo, MINo, MSNo, MBNo, MBNo, [])
}

function AcceptedCore(pp: Opt, S256: seq<int> -> seq<int>, C: seq<int> -> bool): Core {
  var sb := SeedList(pp);
  var prog := ProgBytes(pp);
  var bump := BumpOf(pp);
  var claimedStr := JStrOf(ClaimJ(pp));
  var limOk := LimitsOk(sb);
  var can := if limOk then FindCan(S256, C, sb, prog, 255) else CanonNo;
  var over := OverLen(sb);
  var h := Derive(S256, sb, bump, prog);
  var addr := B58Enc(h);
  var onC := C(h);
  if HasAta(pp) then
    (var decl := FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255);
     var clas := FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255);
     var tpStr := JStrOf(TokenProg(pp));
     var t22 := tpStr == T22_ID;
     var classic := tpStr == CLASSIC_ID;
     var both := decl.CanonYes? && clas.CanonYes?;
     var differ := both && decl.addr != clas.addr;
     Core(false, [], [], [], JStrOf(ProgId(pp)), |sb|, |sb| + 1, over, CountExceeds(sb),
       if limOk then MSYes(addr) else MSNo, if limOk then MBYes(onC) else MBNo,
       if !limOk then U("max_seed_length_exceeded") else if onC then U("on_curve") else U("off_curve"),
       bump, claimedStr, if limOk then MBYes(addr == claimedStr) else MBNo, CanBump(can), CanAddr(can), if can.CanonYes? then MBYes(can.bump == bump) else MBNo,
       true, JStrOf(Wallet(pp)), JStrOf(Mint(pp)), tpStr, t22, classic,
       CanBump(decl), CanAddr(decl), CanBump(clas), CanAddr(clas),
       if both then MBYes(decl.addr != clas.addr) else MBNo,
       MBYes(t22 && differ), NOTE))
  else
    Core(false, [], [], [], JStrOf(ProgId(pp)), |sb|, |sb| + 1, over, CountExceeds(sb),
      if limOk then MSYes(addr) else MSNo, if limOk then MBYes(onC) else MBNo,
      if !limOk then U("max_seed_length_exceeded") else if onC then U("on_curve") else U("off_curve"),
      bump, claimedStr, if limOk then MBYes(addr == claimedStr) else MBNo, CanBump(can), CanAddr(can), if can.CanonYes? then MBYes(can.bump == bump) else MBNo,
      false, [], [], [], false, false, MINo, MSNo, MINo, MSNo, MBNo, MBNo, NOTE)
}

opaque function Compute(pp: Opt, S256: seq<int> -> seq<int>, C: seq<int> -> bool): Core {
  var k := RefOf(pp);
  if k != RKNone then RefusalCore(RefCode(k), RefUpper(k), RefDetail(pp, k))
  else AcceptedCore(pp, S256, C)
}

// ---- specification ----

lemma RefusalProps(pp: Opt, S256: seq<int> -> seq<int>, C: seq<int> -> bool)
  ensures Compute(pp, S256, C).refused <==> !(ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && ClaimOk(pp) && AtaOk(pp))
  ensures !ProgShapeOk(pp) ==> Compute(pp, S256, C).refused && Compute(pp, S256, C).err == U("program_id_invalid") && Compute(pp, S256, C).code == U("PROGRAM_ID_INVALID") && Compute(pp, S256, C).detail == U("program_id must be a non-empty base58 string (the claimed owning program address); got ") + JsonValue(NullOf(ProgId(pp))) + U(".")
  ensures ProgShapeOk(pp) && !ProgOk(pp) ==> Compute(pp, S256, C).refused && Compute(pp, S256, C).err == U("program_id_invalid") && Compute(pp, S256, C).code == U("PROGRAM_ID_INVALID") && Compute(pp, S256, C).detail == U("program_id must decode as base58 to 32 bytes (a Solana address); got ") + JsonValue(ProgId(pp)) + U(".")
  ensures ProgOk(pp) && !SeedsTypeOk(pp) ==> Compute(pp, S256, C).refused && Compute(pp, S256, C).err == U("seeds_malformed") && Compute(pp, S256, C).code == U("SEEDS_MALFORMED") && Compute(pp, S256, C).detail == U("seeds must be an array of { data, encoding } objects, encoding \"utf8\" or \"hex\", in derivation order; an empty array is valid.")
  ensures ProgOk(pp) && SeedFailP(pp, 1) ==> Compute(pp, S256, C).refused && Compute(pp, S256, C).err == U("seeds_malformed") && Compute(pp, S256, C).code == U("SEEDS_MALFORMED") && Compute(pp, S256, C).detail == U("seeds[") + NatStr(SRIdx(SeedRes(pp))) + U("] must be an object { data, encoding }.")
  ensures ProgOk(pp) && SeedFailP(pp, 2) ==> Compute(pp, S256, C).refused && Compute(pp, S256, C).err == U("seeds_malformed") && Compute(pp, S256, C).code == U("SEEDS_MALFORMED") && Compute(pp, S256, C).detail == U("seeds[") + NatStr(SRIdx(SeedRes(pp))) + U("].data must be a string (empty string is a valid seed); got ") + JsonValue(NullOf(SRData(SeedRes(pp)))) + U(".")
  ensures ProgOk(pp) && SeedFailP(pp, 3) ==> Compute(pp, S256, C).refused && Compute(pp, S256, C).err == U("seeds_malformed") && Compute(pp, S256, C).code == U("SEEDS_MALFORMED") && Compute(pp, S256, C).detail == U("seeds[") + NatStr(SRIdx(SeedRes(pp))) + U("].encoding must be \"utf8\" or \"hex\" (declared per seed); got ") + JsonValue(NullOf(SREnc(SeedRes(pp)))) + U(".")
  ensures ProgOk(pp) && SeedFailP(pp, 4) ==> Compute(pp, S256, C).refused && Compute(pp, S256, C).err == U("seeds_malformed") && Compute(pp, S256, C).code == U("SEEDS_MALFORMED") && Compute(pp, S256, C).detail == U("seeds[") + NatStr(SRIdx(SeedRes(pp))) + U("].data with encoding \"hex\" must be an even-length hex string; got ") + JsonValue(SRData(SeedRes(pp))) + U(".")
  ensures ProgOk(pp) && SeedsOkP(pp) && !GoodBump(BumpJ(pp)) ==> Compute(pp, S256, C).refused && Compute(pp, S256, C).err == U("bump_invalid") && Compute(pp, S256, C).code == U("BUMP_INVALID") && Compute(pp, S256, C).detail == U("bump must be an integer 0..255 (a single seed byte); got ") + JsonValue(NullOf(BumpJ(pp))) + U(".")
  ensures ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && !NonEmptyStr(ClaimJ(pp)) ==> Compute(pp, S256, C).refused && Compute(pp, S256, C).err == U("claimed_address_invalid") && Compute(pp, S256, C).code == U("CLAIMED_ADDRESS_INVALID") && Compute(pp, S256, C).detail == U("claimed_address must be a non-empty base58 string; got ") + JsonValue(NullOf(ClaimJ(pp))) + U(".")
  ensures ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && NonEmptyStr(ClaimJ(pp)) && !ClaimOk(pp) ==> Compute(pp, S256, C).refused && Compute(pp, S256, C).err == U("claimed_address_invalid") && Compute(pp, S256, C).code == U("CLAIMED_ADDRESS_INVALID") && Compute(pp, S256, C).detail == U("claimed_address must decode as base58 to 32 bytes (a Solana address); got ") + JsonValue(ClaimJ(pp)) + U(".")
  ensures ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && ClaimOk(pp) && HasAta(pp) && !AtaAllStr(pp) ==> Compute(pp, S256, C).refused && Compute(pp, S256, C).err == U("ata_triple_malformed") && Compute(pp, S256, C).code == U("ATA_TRIPLE_MALFORMED") && Compute(pp, S256, C).detail == U("ATA mode needs all three of wallet, mint and token_program_id as non-empty base58 strings (token_program_id is the token program the mint lives under, classic or Token-2022).")
  ensures ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && ClaimOk(pp) && HasAta(pp) && AtaAllStr(pp) && ParseAddr(Wallet(pp)).AddrNo? ==> Compute(pp, S256, C).refused && Compute(pp, S256, C).err == U("ata_triple_malformed") && Compute(pp, S256, C).code == U("ATA_TRIPLE_MALFORMED") && Compute(pp, S256, C).detail == U("ATA wallet must decode as base58 to 32 bytes; got ") + JsonValue(Wallet(pp)) + U(".")
  ensures ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && ClaimOk(pp) && HasAta(pp) && AtaAllStr(pp) && ParseAddr(Wallet(pp)).AddrYes? && ParseAddr(Mint(pp)).AddrNo? ==> Compute(pp, S256, C).refused && Compute(pp, S256, C).err == U("ata_triple_malformed") && Compute(pp, S256, C).code == U("ATA_TRIPLE_MALFORMED") && Compute(pp, S256, C).detail == U("ATA mint must decode as base58 to 32 bytes; got ") + JsonValue(Mint(pp)) + U(".")
  ensures ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && ClaimOk(pp) && HasAta(pp) && AtaAllStr(pp) && ParseAddr(Wallet(pp)).AddrYes? && ParseAddr(Mint(pp)).AddrYes? && ParseAddr(TokenProg(pp)).AddrNo? ==> Compute(pp, S256, C).refused && Compute(pp, S256, C).err == U("ata_triple_malformed") && Compute(pp, S256, C).code == U("ATA_TRIPLE_MALFORMED") && Compute(pp, S256, C).detail == U("ATA token_program_id must decode as base58 to 32 bytes; got ") + JsonValue(TokenProg(pp)) + U(".")
  ensures Compute(pp, S256, C).refused ==> Compute(pp, S256, C).programId == [] && Compute(pp, S256, C).seedCount == 0 && Compute(pp, S256, C).seedCountBump == 0 && Compute(pp, S256, C).overLen == [] && !Compute(pp, S256, C).countExceeds && Compute(pp, S256, C).derived == MSNo && Compute(pp, S256, C).onCurve == MBNo && Compute(pp, S256, C).verdict == [] && Compute(pp, S256, C).bump == 0 && Compute(pp, S256, C).claimedAddress == [] && Compute(pp, S256, C).matches == MBNo && Compute(pp, S256, C).canonBump == MINo && Compute(pp, S256, C).canonAddr == MSNo && Compute(pp, S256, C).canonIsClaimed == MBNo && !Compute(pp, S256, C).hasAta && Compute(pp, S256, C).wallet == [] && Compute(pp, S256, C).mint == [] && Compute(pp, S256, C).tokenProg == [] && !Compute(pp, S256, C).declaredT22 && !Compute(pp, S256, C).declaredClassic && Compute(pp, S256, C).declAtaBump == MINo && Compute(pp, S256, C).declAtaAddr == MSNo && Compute(pp, S256, C).clasAtaBump == MINo && Compute(pp, S256, C).clasAtaAddr == MSNo && Compute(pp, S256, C).ataDiffer == MBNo && Compute(pp, S256, C).ataMismatch == MBNo && Compute(pp, S256, C).note == []
{
  reveal Compute();
}

lemma AcceptedProps(pp: Opt, S256: seq<int> -> seq<int>, C: seq<int> -> bool)
  ensures !Compute(pp, S256, C).refused ==> Compute(pp, S256, C).programId == JStrOf(ProgId(pp)) && Compute(pp, S256, C).claimedAddress == JStrOf(ClaimJ(pp))
  ensures !Compute(pp, S256, C).refused ==> Compute(pp, S256, C).seedCount == |SeedList(pp)| && Compute(pp, S256, C).seedCountBump == |SeedList(pp)| + 1 && Compute(pp, S256, C).bump == BumpOf(pp)
  ensures !Compute(pp, S256, C).refused ==> Compute(pp, S256, C).overLen == OverLen(SeedList(pp)) && (Compute(pp, S256, C).countExceeds <==> |SeedList(pp)| + 1 > 16)
  ensures !Compute(pp, S256, C).refused ==> Compute(pp, S256, C).derived == (if LimitsOk(SeedList(pp)) then MSYes(B58Enc(Derive(S256, SeedList(pp), BumpOf(pp), ProgBytes(pp)))) else MSNo)
  ensures !Compute(pp, S256, C).refused ==> Compute(pp, S256, C).onCurve == (if LimitsOk(SeedList(pp)) then MBYes(C(Derive(S256, SeedList(pp), BumpOf(pp), ProgBytes(pp)))) else MBNo)
  ensures !Compute(pp, S256, C).refused ==> Compute(pp, S256, C).verdict == (if !LimitsOk(SeedList(pp)) then U("max_seed_length_exceeded") else if C(Derive(S256, SeedList(pp), BumpOf(pp), ProgBytes(pp))) then U("on_curve") else U("off_curve"))
  ensures !Compute(pp, S256, C).refused ==> Compute(pp, S256, C).matches == (if LimitsOk(SeedList(pp)) then MBYes(B58Enc(Derive(S256, SeedList(pp), BumpOf(pp), ProgBytes(pp))) == JStrOf(ClaimJ(pp))) else MBNo)
  ensures !Compute(pp, S256, C).refused ==> Compute(pp, S256, C).note == NOTE && (Compute(pp, S256, C).hasAta <==> HasAta(pp))
{
  reveal Compute();
}

lemma CanonProps(pp: Opt, S256: seq<int> -> seq<int>, C: seq<int> -> bool)
  ensures !Compute(pp, S256, C).refused ==> Compute(pp, S256, C).canonBump == (if LimitsOk(SeedList(pp)) then CanBump(FindCan(S256, C, SeedList(pp), ProgBytes(pp), 255)) else MINo)
  ensures !Compute(pp, S256, C).refused ==> Compute(pp, S256, C).canonAddr == (if LimitsOk(SeedList(pp)) then CanAddr(FindCan(S256, C, SeedList(pp), ProgBytes(pp), 255)) else MSNo)
  ensures !Compute(pp, S256, C).refused ==> Compute(pp, S256, C).canonIsClaimed == (if LimitsOk(SeedList(pp)) && FindCan(S256, C, SeedList(pp), ProgBytes(pp), 255).CanonYes? then MBYes(FindCan(S256, C, SeedList(pp), ProgBytes(pp), 255).bump == BumpOf(pp)) else MBNo)
  ensures !Compute(pp, S256, C).refused && LimitsOk(SeedList(pp)) && FindCan(S256, C, SeedList(pp), ProgBytes(pp), 255).CanonYes? ==> (var f := FindCan(S256, C, SeedList(pp), ProgBytes(pp), 255); 1 <= f.bump <= 255 && !C(Derive(S256, SeedList(pp), f.bump, ProgBytes(pp))) && Compute(pp, S256, C).canonAddr == MSYes(B58Enc(Derive(S256, SeedList(pp), f.bump, ProgBytes(pp)))) && forall k | f.bump < k <= 255 :: C(Derive(S256, SeedList(pp), k, ProgBytes(pp))))
{
  reveal Compute();
  if !Compute(pp, S256, C).refused && LimitsOk(SeedList(pp)) {
    FindCanOk(S256, C, SeedList(pp), ProgBytes(pp), 255);
  }
}

lemma AtaProps(pp: Opt, S256: seq<int> -> seq<int>, C: seq<int> -> bool)
  ensures !Compute(pp, S256, C).refused && !HasAta(pp) ==> Compute(pp, S256, C).wallet == [] && Compute(pp, S256, C).mint == [] && Compute(pp, S256, C).tokenProg == [] && !Compute(pp, S256, C).declaredT22 && !Compute(pp, S256, C).declaredClassic && Compute(pp, S256, C).declAtaBump == MINo && Compute(pp, S256, C).declAtaAddr == MSNo && Compute(pp, S256, C).clasAtaBump == MINo && Compute(pp, S256, C).clasAtaAddr == MSNo && Compute(pp, S256, C).ataDiffer == MBNo && Compute(pp, S256, C).ataMismatch == MBNo
  ensures !Compute(pp, S256, C).refused && HasAta(pp) ==> Compute(pp, S256, C).wallet == JStrOf(Wallet(pp)) && Compute(pp, S256, C).mint == JStrOf(Mint(pp)) && Compute(pp, S256, C).tokenProg == JStrOf(TokenProg(pp)) && (Compute(pp, S256, C).declaredT22 <==> JStrOf(TokenProg(pp)) == T22_ID) && (Compute(pp, S256, C).declaredClassic <==> JStrOf(TokenProg(pp)) == CLASSIC_ID)
  ensures !Compute(pp, S256, C).refused && HasAta(pp) ==> Compute(pp, S256, C).declAtaBump == CanBump(FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255)) && Compute(pp, S256, C).declAtaAddr == CanAddr(FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255))
  ensures !Compute(pp, S256, C).refused && HasAta(pp) ==> Compute(pp, S256, C).clasAtaBump == CanBump(FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255)) && Compute(pp, S256, C).clasAtaAddr == CanAddr(FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255))
  ensures !Compute(pp, S256, C).refused && HasAta(pp) ==> Compute(pp, S256, C).ataDiffer == (if FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255).CanonYes? && FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255).CanonYes? then MBYes(FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255).addr != FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255).addr) else MBNo)
  ensures !Compute(pp, S256, C).refused && HasAta(pp) ==> Compute(pp, S256, C).ataMismatch == MBYes(JStrOf(TokenProg(pp)) == T22_ID && FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255).CanonYes? && FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255).CanonYes? && FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255).addr != FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255).addr)
{
  reveal Compute();
}

method TwinCompute(pp: Opt, S256: seq<int> -> seq<int>, C: seq<int> -> bool) returns (c: Core)
  ensures c.refused <==> !(ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && ClaimOk(pp) && AtaOk(pp))
  ensures !ProgShapeOk(pp) ==> c.refused && c.err == U("program_id_invalid") && c.code == U("PROGRAM_ID_INVALID") && c.detail == U("program_id must be a non-empty base58 string (the claimed owning program address); got ") + JsonValue(NullOf(ProgId(pp))) + U(".")
  ensures ProgShapeOk(pp) && !ProgOk(pp) ==> c.refused && c.err == U("program_id_invalid") && c.code == U("PROGRAM_ID_INVALID") && c.detail == U("program_id must decode as base58 to 32 bytes (a Solana address); got ") + JsonValue(ProgId(pp)) + U(".")
  ensures ProgOk(pp) && !SeedsTypeOk(pp) ==> c.refused && c.err == U("seeds_malformed") && c.code == U("SEEDS_MALFORMED") && c.detail == U("seeds must be an array of { data, encoding } objects, encoding \"utf8\" or \"hex\", in derivation order; an empty array is valid.")
  ensures ProgOk(pp) && SeedFailP(pp, 1) ==> c.refused && c.err == U("seeds_malformed") && c.code == U("SEEDS_MALFORMED") && c.detail == U("seeds[") + NatStr(SRIdx(SeedRes(pp))) + U("] must be an object { data, encoding }.")
  ensures ProgOk(pp) && SeedFailP(pp, 2) ==> c.refused && c.err == U("seeds_malformed") && c.code == U("SEEDS_MALFORMED") && c.detail == U("seeds[") + NatStr(SRIdx(SeedRes(pp))) + U("].data must be a string (empty string is a valid seed); got ") + JsonValue(NullOf(SRData(SeedRes(pp)))) + U(".")
  ensures ProgOk(pp) && SeedFailP(pp, 3) ==> c.refused && c.err == U("seeds_malformed") && c.code == U("SEEDS_MALFORMED") && c.detail == U("seeds[") + NatStr(SRIdx(SeedRes(pp))) + U("].encoding must be \"utf8\" or \"hex\" (declared per seed); got ") + JsonValue(NullOf(SREnc(SeedRes(pp)))) + U(".")
  ensures ProgOk(pp) && SeedFailP(pp, 4) ==> c.refused && c.err == U("seeds_malformed") && c.code == U("SEEDS_MALFORMED") && c.detail == U("seeds[") + NatStr(SRIdx(SeedRes(pp))) + U("].data with encoding \"hex\" must be an even-length hex string; got ") + JsonValue(SRData(SeedRes(pp))) + U(".")
  ensures ProgOk(pp) && SeedsOkP(pp) && !GoodBump(BumpJ(pp)) ==> c.refused && c.err == U("bump_invalid") && c.code == U("BUMP_INVALID") && c.detail == U("bump must be an integer 0..255 (a single seed byte); got ") + JsonValue(NullOf(BumpJ(pp))) + U(".")
  ensures ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && !NonEmptyStr(ClaimJ(pp)) ==> c.refused && c.err == U("claimed_address_invalid") && c.code == U("CLAIMED_ADDRESS_INVALID") && c.detail == U("claimed_address must be a non-empty base58 string; got ") + JsonValue(NullOf(ClaimJ(pp))) + U(".")
  ensures ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && NonEmptyStr(ClaimJ(pp)) && !ClaimOk(pp) ==> c.refused && c.err == U("claimed_address_invalid") && c.code == U("CLAIMED_ADDRESS_INVALID") && c.detail == U("claimed_address must decode as base58 to 32 bytes (a Solana address); got ") + JsonValue(ClaimJ(pp)) + U(".")
  ensures ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && ClaimOk(pp) && HasAta(pp) && !AtaAllStr(pp) ==> c.refused && c.err == U("ata_triple_malformed") && c.code == U("ATA_TRIPLE_MALFORMED") && c.detail == U("ATA mode needs all three of wallet, mint and token_program_id as non-empty base58 strings (token_program_id is the token program the mint lives under, classic or Token-2022).")
  ensures ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && ClaimOk(pp) && HasAta(pp) && AtaAllStr(pp) && ParseAddr(Wallet(pp)).AddrNo? ==> c.refused && c.err == U("ata_triple_malformed") && c.code == U("ATA_TRIPLE_MALFORMED") && c.detail == U("ATA wallet must decode as base58 to 32 bytes; got ") + JsonValue(Wallet(pp)) + U(".")
  ensures ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && ClaimOk(pp) && HasAta(pp) && AtaAllStr(pp) && ParseAddr(Wallet(pp)).AddrYes? && ParseAddr(Mint(pp)).AddrNo? ==> c.refused && c.err == U("ata_triple_malformed") && c.code == U("ATA_TRIPLE_MALFORMED") && c.detail == U("ATA mint must decode as base58 to 32 bytes; got ") + JsonValue(Mint(pp)) + U(".")
  ensures ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && ClaimOk(pp) && HasAta(pp) && AtaAllStr(pp) && ParseAddr(Wallet(pp)).AddrYes? && ParseAddr(Mint(pp)).AddrYes? && ParseAddr(TokenProg(pp)).AddrNo? ==> c.refused && c.err == U("ata_triple_malformed") && c.code == U("ATA_TRIPLE_MALFORMED") && c.detail == U("ATA token_program_id must decode as base58 to 32 bytes; got ") + JsonValue(TokenProg(pp)) + U(".")
  ensures c.refused ==> c.programId == [] && c.seedCount == 0 && c.seedCountBump == 0 && c.overLen == [] && !c.countExceeds && c.derived == MSNo && c.onCurve == MBNo && c.verdict == [] && c.bump == 0 && c.claimedAddress == [] && c.matches == MBNo && c.canonBump == MINo && c.canonAddr == MSNo && c.canonIsClaimed == MBNo && !c.hasAta && c.wallet == [] && c.mint == [] && c.tokenProg == [] && !c.declaredT22 && !c.declaredClassic && c.declAtaBump == MINo && c.declAtaAddr == MSNo && c.clasAtaBump == MINo && c.clasAtaAddr == MSNo && c.ataDiffer == MBNo && c.ataMismatch == MBNo && c.note == []
  ensures !c.refused ==> c.programId == JStrOf(ProgId(pp)) && c.claimedAddress == JStrOf(ClaimJ(pp))
  ensures !c.refused ==> c.seedCount == |SeedList(pp)| && c.seedCountBump == |SeedList(pp)| + 1 && c.bump == BumpOf(pp)
  ensures !c.refused ==> c.overLen == OverLen(SeedList(pp)) && (c.countExceeds <==> |SeedList(pp)| + 1 > 16)
  ensures !c.refused ==> c.derived == (if LimitsOk(SeedList(pp)) then MSYes(B58Enc(Derive(S256, SeedList(pp), BumpOf(pp), ProgBytes(pp)))) else MSNo)
  ensures !c.refused ==> c.onCurve == (if LimitsOk(SeedList(pp)) then MBYes(C(Derive(S256, SeedList(pp), BumpOf(pp), ProgBytes(pp)))) else MBNo)
  ensures !c.refused ==> c.verdict == (if !LimitsOk(SeedList(pp)) then U("max_seed_length_exceeded") else if C(Derive(S256, SeedList(pp), BumpOf(pp), ProgBytes(pp))) then U("on_curve") else U("off_curve"))
  ensures !c.refused ==> c.matches == (if LimitsOk(SeedList(pp)) then MBYes(B58Enc(Derive(S256, SeedList(pp), BumpOf(pp), ProgBytes(pp))) == JStrOf(ClaimJ(pp))) else MBNo)
  ensures !c.refused ==> c.note == NOTE && (c.hasAta <==> HasAta(pp))
  ensures !c.refused ==> c.canonBump == (if LimitsOk(SeedList(pp)) then CanBump(FindCan(S256, C, SeedList(pp), ProgBytes(pp), 255)) else MINo)
  ensures !c.refused ==> c.canonAddr == (if LimitsOk(SeedList(pp)) then CanAddr(FindCan(S256, C, SeedList(pp), ProgBytes(pp), 255)) else MSNo)
  ensures !c.refused ==> c.canonIsClaimed == (if LimitsOk(SeedList(pp)) && FindCan(S256, C, SeedList(pp), ProgBytes(pp), 255).CanonYes? then MBYes(FindCan(S256, C, SeedList(pp), ProgBytes(pp), 255).bump == BumpOf(pp)) else MBNo)
  ensures !c.refused && !HasAta(pp) ==> c.wallet == [] && c.mint == [] && c.tokenProg == [] && !c.declaredT22 && !c.declaredClassic && c.declAtaBump == MINo && c.declAtaAddr == MSNo && c.clasAtaBump == MINo && c.clasAtaAddr == MSNo && c.ataDiffer == MBNo && c.ataMismatch == MBNo
  ensures !c.refused && HasAta(pp) ==> c.wallet == JStrOf(Wallet(pp)) && c.mint == JStrOf(Mint(pp)) && c.tokenProg == JStrOf(TokenProg(pp)) && (c.declaredT22 <==> JStrOf(TokenProg(pp)) == T22_ID) && (c.declaredClassic <==> JStrOf(TokenProg(pp)) == CLASSIC_ID)
  ensures !c.refused && HasAta(pp) ==> c.declAtaBump == CanBump(FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255)) && c.declAtaAddr == CanAddr(FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255))
  ensures !c.refused && HasAta(pp) ==> c.clasAtaBump == CanBump(FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255)) && c.clasAtaAddr == CanAddr(FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255))
  ensures !c.refused && HasAta(pp) ==> c.ataDiffer == (if FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255).CanonYes? && FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255).CanonYes? then MBYes(FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255).addr != FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255).addr) else MBNo)
  ensures !c.refused && HasAta(pp) ==> c.ataMismatch == MBYes(JStrOf(TokenProg(pp)) == T22_ID && FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255).CanonYes? && FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255).CanonYes? && FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255).addr != FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255).addr)
{
  c := Compute(pp, S256, C);
  RefusalProps(pp, S256, C);
  AcceptedProps(pp, S256, C);
  CanonProps(pp, S256, C);
  AtaProps(pp, S256, C);
}

// ---- Rendering to the tool's output shape ----

function S(s: str): O { OStr(s) }
function F(k: string, v: O): (str, O) { (U(k), v) }
function OverO(o: seq<(int, int)>): O { OArr(seq(|o|, i requires 0 <= i < |o| => OObj([F("index", OInt(o[i].0)), F("byte_length", OInt(o[i].1))]))) }
function AtaPart(b: MI, a: MS): O { if a.MSYes? then OObj([F("address", OStr(a.s)), F("bump", MIO(b))]) else ONull }
function AtaO(c: Core): O {
  OObj([F("wallet", S(c.wallet)), F("mint", S(c.mint)), F("token_program_id", S(c.tokenProg)),
    F("declared_token_program_is_token_2022", OBool(c.declaredT22)), F("declared_token_program_is_classic", OBool(c.declaredClassic)),
    F("ata_under_declared_token_program", AtaPart(c.declAtaBump, c.declAtaAddr)), F("ata_under_classic_token_program", AtaPart(c.clasAtaBump, c.clasAtaAddr)),
    F("ata_addresses_differ", MBO(c.ataDiffer)), F("token_program_mismatch", MBO(c.ataMismatch))])
}
function RefusalO(c: Core): O {
  OObj([F("error", S(c.err)), F("detail", S(c.detail)), F("domain_errors", OArr([OObj([F("code", S(c.code)), F("text", S(c.detail))])])),
    F("program_id", ONull), F("seed_count", ONull), F("seed_count_with_bump", ONull), F("seeds_exceeding_max_len", ONull),
    F("seed_count_with_bump_exceeds_max", ONull), F("derived_hash_base58", ONull), F("on_curve", ONull), F("create_program_address_verdict", ONull),
    F("claimed_bump", ONull), F("claimed_address", ONull), F("claimed_matches", ONull), F("canonical_bump", ONull), F("canonical_address", ONull),
    F("claimed_bump_is_canonical", ONull), F("ata_derivation", ONull), F("note", ONull)])
}
function Render(c: Core): O {
  if c.refused then RefusalO(c) else
  OObj([F("program_id", S(c.programId)), F("seed_count", OInt(c.seedCount)), F("seed_count_with_bump", OInt(c.seedCountBump)),
    F("seeds_exceeding_max_len", OverO(c.overLen)), F("seed_count_with_bump_exceeds_max", OBool(c.countExceeds)),
    F("derived_hash_base58", MSO(c.derived)), F("on_curve", MBO(c.onCurve)), F("create_program_address_verdict", S(c.verdict)),
    F("claimed_bump", OInt(c.bump)), F("claimed_address", S(c.claimedAddress)), F("claimed_matches", MBO(c.matches)),
    F("canonical_bump", MIO(c.canonBump)), F("canonical_address", MSO(c.canonAddr)), F("claimed_bump_is_canonical", MBO(c.canonIsClaimed)),
    F("ata_derivation", if c.hasAta then AtaO(c) else ONull), F("note", S(c.note))])
}
method TwinComputeFull(pp: Opt, S256: seq<int> -> seq<int>, C: seq<int> -> bool) returns (o: Core)
{
  o := TwinCompute(pp, S256, C);
}

method AssertSpec(pp: Opt, S256: seq<int> -> seq<int>, C: seq<int> -> bool) {
  hide *;
  var c := TwinCompute(pp, S256, C);
  assert c.refused <==> !(ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && ClaimOk(pp) && AtaOk(pp));
  assert !ProgShapeOk(pp) ==> c.refused && c.err == U("program_id_invalid") && c.code == U("PROGRAM_ID_INVALID") && c.detail == U("program_id must be a non-empty base58 string (the claimed owning program address); got ") + JsonValue(NullOf(ProgId(pp))) + U(".");
  assert ProgShapeOk(pp) && !ProgOk(pp) ==> c.refused && c.err == U("program_id_invalid") && c.code == U("PROGRAM_ID_INVALID") && c.detail == U("program_id must decode as base58 to 32 bytes (a Solana address); got ") + JsonValue(ProgId(pp)) + U(".");
  assert ProgOk(pp) && !SeedsTypeOk(pp) ==> c.refused && c.err == U("seeds_malformed") && c.code == U("SEEDS_MALFORMED") && c.detail == U("seeds must be an array of { data, encoding } objects, encoding \"utf8\" or \"hex\", in derivation order; an empty array is valid.");
  assert ProgOk(pp) && SeedFailP(pp, 1) ==> c.refused && c.err == U("seeds_malformed") && c.code == U("SEEDS_MALFORMED") && c.detail == U("seeds[") + NatStr(SRIdx(SeedRes(pp))) + U("] must be an object { data, encoding }.");
  assert ProgOk(pp) && SeedFailP(pp, 2) ==> c.refused && c.err == U("seeds_malformed") && c.code == U("SEEDS_MALFORMED") && c.detail == U("seeds[") + NatStr(SRIdx(SeedRes(pp))) + U("].data must be a string (empty string is a valid seed); got ") + JsonValue(NullOf(SRData(SeedRes(pp)))) + U(".");
  assert ProgOk(pp) && SeedFailP(pp, 3) ==> c.refused && c.err == U("seeds_malformed") && c.code == U("SEEDS_MALFORMED") && c.detail == U("seeds[") + NatStr(SRIdx(SeedRes(pp))) + U("].encoding must be \"utf8\" or \"hex\" (declared per seed); got ") + JsonValue(NullOf(SREnc(SeedRes(pp)))) + U(".");
  assert ProgOk(pp) && SeedFailP(pp, 4) ==> c.refused && c.err == U("seeds_malformed") && c.code == U("SEEDS_MALFORMED") && c.detail == U("seeds[") + NatStr(SRIdx(SeedRes(pp))) + U("].data with encoding \"hex\" must be an even-length hex string; got ") + JsonValue(SRData(SeedRes(pp))) + U(".");
  assert ProgOk(pp) && SeedsOkP(pp) && !GoodBump(BumpJ(pp)) ==> c.refused && c.err == U("bump_invalid") && c.code == U("BUMP_INVALID") && c.detail == U("bump must be an integer 0..255 (a single seed byte); got ") + JsonValue(NullOf(BumpJ(pp))) + U(".");
  assert ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && !NonEmptyStr(ClaimJ(pp)) ==> c.refused && c.err == U("claimed_address_invalid") && c.code == U("CLAIMED_ADDRESS_INVALID") && c.detail == U("claimed_address must be a non-empty base58 string; got ") + JsonValue(NullOf(ClaimJ(pp))) + U(".");
  assert ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && NonEmptyStr(ClaimJ(pp)) && !ClaimOk(pp) ==> c.refused && c.err == U("claimed_address_invalid") && c.code == U("CLAIMED_ADDRESS_INVALID") && c.detail == U("claimed_address must decode as base58 to 32 bytes (a Solana address); got ") + JsonValue(ClaimJ(pp)) + U(".");
  assert ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && ClaimOk(pp) && HasAta(pp) && !AtaAllStr(pp) ==> c.refused && c.err == U("ata_triple_malformed") && c.code == U("ATA_TRIPLE_MALFORMED") && c.detail == U("ATA mode needs all three of wallet, mint and token_program_id as non-empty base58 strings (token_program_id is the token program the mint lives under, classic or Token-2022).");
  assert ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && ClaimOk(pp) && HasAta(pp) && AtaAllStr(pp) && ParseAddr(Wallet(pp)).AddrNo? ==> c.refused && c.err == U("ata_triple_malformed") && c.code == U("ATA_TRIPLE_MALFORMED") && c.detail == U("ATA wallet must decode as base58 to 32 bytes; got ") + JsonValue(Wallet(pp)) + U(".");
  assert ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && ClaimOk(pp) && HasAta(pp) && AtaAllStr(pp) && ParseAddr(Wallet(pp)).AddrYes? && ParseAddr(Mint(pp)).AddrNo? ==> c.refused && c.err == U("ata_triple_malformed") && c.code == U("ATA_TRIPLE_MALFORMED") && c.detail == U("ATA mint must decode as base58 to 32 bytes; got ") + JsonValue(Mint(pp)) + U(".");
  assert ProgOk(pp) && SeedsOkP(pp) && GoodBump(BumpJ(pp)) && ClaimOk(pp) && HasAta(pp) && AtaAllStr(pp) && ParseAddr(Wallet(pp)).AddrYes? && ParseAddr(Mint(pp)).AddrYes? && ParseAddr(TokenProg(pp)).AddrNo? ==> c.refused && c.err == U("ata_triple_malformed") && c.code == U("ATA_TRIPLE_MALFORMED") && c.detail == U("ATA token_program_id must decode as base58 to 32 bytes; got ") + JsonValue(TokenProg(pp)) + U(".");
  assert c.refused ==> c.programId == [] && c.seedCount == 0 && c.seedCountBump == 0 && c.overLen == [] && !c.countExceeds && c.derived == MSNo && c.onCurve == MBNo && c.verdict == [] && c.bump == 0 && c.claimedAddress == [] && c.matches == MBNo && c.canonBump == MINo && c.canonAddr == MSNo && c.canonIsClaimed == MBNo && !c.hasAta && c.wallet == [] && c.mint == [] && c.tokenProg == [] && !c.declaredT22 && !c.declaredClassic && c.declAtaBump == MINo && c.declAtaAddr == MSNo && c.clasAtaBump == MINo && c.clasAtaAddr == MSNo && c.ataDiffer == MBNo && c.ataMismatch == MBNo && c.note == [];
  assert !c.refused ==> c.programId == JStrOf(ProgId(pp)) && c.claimedAddress == JStrOf(ClaimJ(pp));
  assert !c.refused ==> c.seedCount == |SeedList(pp)| && c.seedCountBump == |SeedList(pp)| + 1 && c.bump == BumpOf(pp);
  assert !c.refused ==> c.overLen == OverLen(SeedList(pp)) && (c.countExceeds <==> |SeedList(pp)| + 1 > 16);
  assert !c.refused ==> c.derived == (if LimitsOk(SeedList(pp)) then MSYes(B58Enc(Derive(S256, SeedList(pp), BumpOf(pp), ProgBytes(pp)))) else MSNo);
  assert !c.refused ==> c.onCurve == (if LimitsOk(SeedList(pp)) then MBYes(C(Derive(S256, SeedList(pp), BumpOf(pp), ProgBytes(pp)))) else MBNo);
  assert !c.refused ==> c.verdict == (if !LimitsOk(SeedList(pp)) then U("max_seed_length_exceeded") else if C(Derive(S256, SeedList(pp), BumpOf(pp), ProgBytes(pp))) then U("on_curve") else U("off_curve"));
  assert !c.refused ==> c.matches == (if LimitsOk(SeedList(pp)) then MBYes(B58Enc(Derive(S256, SeedList(pp), BumpOf(pp), ProgBytes(pp))) == JStrOf(ClaimJ(pp))) else MBNo);
  assert !c.refused ==> c.note == NOTE && (c.hasAta <==> HasAta(pp));
  assert !c.refused ==> c.canonBump == (if LimitsOk(SeedList(pp)) then CanBump(FindCan(S256, C, SeedList(pp), ProgBytes(pp), 255)) else MINo);
  assert !c.refused ==> c.canonAddr == (if LimitsOk(SeedList(pp)) then CanAddr(FindCan(S256, C, SeedList(pp), ProgBytes(pp), 255)) else MSNo);
  assert !c.refused ==> c.canonIsClaimed == (if LimitsOk(SeedList(pp)) && FindCan(S256, C, SeedList(pp), ProgBytes(pp), 255).CanonYes? then MBYes(FindCan(S256, C, SeedList(pp), ProgBytes(pp), 255).bump == BumpOf(pp)) else MBNo);
  assert !c.refused && !HasAta(pp) ==> c.wallet == [] && c.mint == [] && c.tokenProg == [] && !c.declaredT22 && !c.declaredClassic && c.declAtaBump == MINo && c.declAtaAddr == MSNo && c.clasAtaBump == MINo && c.clasAtaAddr == MSNo && c.ataDiffer == MBNo && c.ataMismatch == MBNo;
  assert !c.refused && HasAta(pp) ==> c.wallet == JStrOf(Wallet(pp)) && c.mint == JStrOf(Mint(pp)) && c.tokenProg == JStrOf(TokenProg(pp)) && (c.declaredT22 <==> JStrOf(TokenProg(pp)) == T22_ID) && (c.declaredClassic <==> JStrOf(TokenProg(pp)) == CLASSIC_ID);
  assert !c.refused && HasAta(pp) ==> c.declAtaBump == CanBump(FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255)) && c.declAtaAddr == CanAddr(FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255));
  assert !c.refused && HasAta(pp) ==> c.clasAtaBump == CanBump(FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255)) && c.clasAtaAddr == CanAddr(FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255));
  assert !c.refused && HasAta(pp) ==> c.ataDiffer == (if FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255).CanonYes? && FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255).CanonYes? then MBYes(FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255).addr != FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255).addr) else MBNo);
  assert !c.refused && HasAta(pp) ==> c.ataMismatch == MBYes(JStrOf(TokenProg(pp)) == T22_ID && FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255).CanonYes? && FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255).CanonYes? && FindCan(S256, C, [WalletBytes(pp), TokenProgBytes(pp), MintBytes(pp)], AtaProgBytes(), 255).addr != FindCan(S256, C, [WalletBytes(pp), ClassicBytes(), MintBytes(pp)], AtaProgBytes(), 255).addr);
}

// ---- Witnesses ----

function S256Zero(b: seq<int>): seq<int> { seq(32, i requires 0 <= i < 32 => 0) }
function CFalse(b: seq<int>): bool { false }
function CTrue(b: seq<int>): bool { true }

lemma WitnessBase58()
  ensures B58Dec(U("2")) == [1] && B58Enc([1]) == U("2") && B58Enc([]) == U("1") && B58Enc([0, 0]) == U("111")
  ensures ParseAddr(JStr(U("2"))).AddrNo? && ParseAddr(JStr(U(""))).AddrNo? && ParseAddr(JNum(1, 0, U("1"))).AddrNo?
{ }

lemma WitnessJson()
  ensures JsonValue(JNum(256, 0, U("256"))) == U("256")
  ensures JsonValue(JNaN) == U("null") && JsonValue(JMissing) == U("null") && JsonValue(JNull) == U("null")
  ensures JsonValue(JStr(U("a\"b"))) == U("\"a\\\"b\"")
  ensures JsonValue(JBool(true)) == U("true") && JsonValue(JBool(false)) == U("false") && JsonValue(JArr([])) == U("[]")
{ }

lemma WitnessSeeds()
  ensures SeedOf(JObj([(U("data"), JStr([])), (U("encoding"), JStr(U("utf8")))])) == SeedOk([])
  ensures SeedOf(JObj([(U("data"), JStr(U("vault"))), (U("encoding"), JStr(U("utf8")))])) == SeedOk(Utf8(U("vault")))
  ensures SeedOf(JObj([(U("data"), JStr(U("0ff"))), (U("encoding"), JStr(U("hex")))])) == SeedBad(4)
  ensures SeedOf(JObj([(U("data"), JStr(U("0fA1"))), (U("encoding"), JStr(U("hex")))])) == SeedOk([15, 161])
  ensures SeedOf(JNull) == SeedBad(1) && SeedOf(JArr([])) == SeedBad(1)
  ensures SeedOf(JObj([(U("encoding"), JStr(U("utf8")))])) == SeedBad(2)
{ }

lemma WitnessLimits()
  ensures LimitsOk([]) && LimitsOk([seq(32, i requires 0 <= i < 32 => 1)])
  ensures LimitsOk([[1], [1, 2]]) && OverLen([[1], [1, 2]]) == []
  ensures CountExceeds(seq(16, i requires 0 <= i < 16 => [1])) && !CountExceeds(seq(15, i requires 0 <= i < 15 => [1]))
{ }

lemma WitnessRefusalOrder()
  ensures RefOf(None) == RKProgShape
  ensures RefOf(Some(JObj([]))) == RKProgShape
  ensures RefOf(Some(JObj([(U("program_id"), JStr([]))]))) == RKProgShape
  ensures RefOf(Some(JObj([(U("program_id"), JNum(1, 0, U("1")))]))) == RKProgShape
{ }

lemma WitnessFindCan()
  ensures FindCan(S256Zero, CFalse, [[1]], [2], 255) == CanonYes(255, B58Enc(Derive(S256Zero, [[1]], 255, [2])))
  ensures FindCan(S256Zero, CFalse, [[1]], [2], 1) == CanonYes(1, B58Enc(Derive(S256Zero, [[1]], 1, [2])))
{
  reveal FindCan();
}
