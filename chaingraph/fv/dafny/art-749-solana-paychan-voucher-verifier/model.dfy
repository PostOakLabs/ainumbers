// Model of the payment-channel voucher checker: hex and base58 parsing, the
// 50-byte voucher layout, deposit, watermark and expiry checks, and comparison of
// an optional second voucher. The signature itself is not verified by the tool.

datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptBool = NoBool | SomeBool(b: bool)
datatype OptInt = NoI | SomeI(i: int)

const HEX: seq<char> := "0123456789abcdef"
const U64MAX: int := 18446744073709551615
const I64MIN: int := -9223372036854775808
const I64MAX: int := 9223372036854775807
const TWO64: int := 18446744073709551616
const VOUCHER: seq<char> := "56014f6c64000000000000000000000000000000000000000000000000000000a1b2e8030000000000000000000000000000"

datatype Checks = Checks(
  length_is_50: bool,
  magic_is_56_01: bool,
  channel_id_matches_pda: bool,
  cumulative_within_deposit_ceiling: bool,
  cumulative_above_settled_watermark: bool,
  not_expired: bool
)

datatype Second = Second(
  well_formed: bool,
  comparable: bool,
  superseded: OptBool,
  cumulative: OptInt,
  delta: OptInt,
  marker: seq<char>
)

datatype NoSecond = NoSecond

datatype SecondOut = NoSec | WithSec(sec: Second)

datatype Out = Out(
  checks: Checks,
  all_pass: bool,
  settle_delta: OptInt,
  cumulative_amount: OptInt,
  expires_at: OptInt,
  channel_id_hex: OptStr,
  voucher_length: int,
  second_voucher: SecondOut,
  refusal: OptStr,
  error: seq<char>,
  detail: seq<char>,
  second_note: seq<char>,
  pins: seq<int>,
  out_of_scope: seq<char>,
  note: seq<char>,
  deposit: OptInt,
  settled: OptInt,
  now: OptInt,
  mint: OptStr,
  signer: OptStr
)

function byteAt(bs: seq<int>, i: int): int
{
  if 0 <= i && i < |bs| && bs[i] >= 0 && bs[i] < 256 then bs[i] else 0
}

function hexVal(c: char): int
{
  if c >= '0' && c <= '9' then c as int - 48
  else if c >= 'a' && c <= 'f' then c as int - 87
  else if c >= 'A' && c <= 'F' then c as int - 55
  else -1
}

function allHexDigits(s: seq<char>, i: int): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then true else hexVal(s[i]) >= 0 && allHexDigits(s, i + 1)
}

function hexBody(s: seq<char>): seq<char>
{
  if |s| >= 2 && s[0] == '0' && (s[1] == 'x' || s[1] == 'X') then s[2..] else s
}

function validHex(s: seq<char>): bool
{
  var b := hexBody(s);
  |b| > 0 && |b| % 2 == 0 && allHexDigits(b, 0)
}

function hexDecodeLoop(s: seq<char>, i: int): seq<int>
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i + 1 >= |s| then [] else [hexVal(s[i]) * 16 + hexVal(s[i + 1])] + hexDecodeLoop(s, i + 2)
}

function hexDecode(s: seq<char>): seq<int>
{
  hexDecodeLoop(hexBody(s), 0)
}

function pow256(k: int): int
  requires 0 <= k
  decreases k
{
  if k == 0 then 1 else 256 * pow256(k - 1)
}

function foldLE(bs: seq<int>, from: int, count: int): int
  requires 0 <= count
  decreases count
{
  if count == 0 then 0 else byteAt(bs, from) + 256 * foldLE(bs, from + 1, count - 1)
}

function foldBE(bs: seq<int>, from: int, count: int): int
  requires 0 <= count
  decreases count
{
  if count == 0 then 0 else byteAt(bs, from) * pow256(count - 1) + foldBE(bs, from + 1, count - 1)
}

function signed64(v: int): int
{
  if v >= TWO64 / 2 then v - TWO64 else v
}

function hex32Loop(n: int, k: int): seq<char>
  requires 0 <= k
  decreases k
  requires 0 <= n
{
  if k == 0 then [] else hex32Loop(n / 256, k - 1) + [HEX[(n / 16) % 16], HEX[n % 16]]
}

function hex32(n: int): seq<char>
  requires 0 <= n
{
  hex32Loop(n, 32)
}

function digitsOpt(s: seq<char>, i: int, acc: int): OptInt
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then SomeI(acc)
  else if s[i] < '0' || s[i] > '9' then NoI
  else digitsOpt(s, i + 1, acc * 10 + (s[i] as int - 48))
}

function decimalOpt(s: seq<char>): OptInt
  ensures s == "-" ==> decimalOpt(s) == NoI
{
  if |s| == 0 then NoI
  else if s[0] == '-' then
    if |s| == 1 then NoI else
    (var v := digitsOpt(s, 1, 0); if v == NoI then NoI else SomeI(-v.i))
  else digitsOpt(s, 0, 0)
}

// An unsigned field admits no sign at all (kernel parseU64: ^[0-9]+$).
function u64Opt(s: seq<char>): OptInt
  ensures |s| > 0 && s[0] == '-' ==> u64Opt(s) == NoI
{
  var v := if |s| > 0 && s[0] == '-' then NoI else decimalOpt(s);
  if v == NoI then NoI else if v.i < 0 || v.i > U64MAX then NoI else v
}

function i64Opt(s: seq<char>): OptInt
{
  var v := decimalOpt(s);
  if v == NoI then NoI else if v.i < I64MIN || v.i > I64MAX then NoI else v
}

const B58ALPHABET: seq<char> := "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"

function B58IndexLoop(c: char, i: int): int
  requires 0 <= i <= |B58ALPHABET|
  decreases |B58ALPHABET| - i
{
  if i >= |B58ALPHABET| then -1
  else if B58ALPHABET[i] == c then i
  else B58IndexLoop(c, i + 1)
}

function B58Value(c: char): int
{
  B58IndexLoop(c, 0)
}

function B58ValidFrom(s: seq<char>, i: int): bool
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then true else B58Value(s[i]) >= 0 && B58ValidFrom(s, i + 1)
}

// A leading base58 '1' is a zero byte. The decoded length is the count of those
// leading zero bytes plus the byte length of the numeric value.
function B58OnesPrefix(s: seq<char>, i: int): int
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then 0
  else if s[i] == '1' then 1 + B58OnesPrefix(s, i + 1)
  else 0
}

function B58LeadingZeros(s: seq<char>): int
{
  B58OnesPrefix(s, 0)
}

function B58ValueBytes(n: int): int
  decreases n
{
  if n <= 0 then 0 else 1 + B58ValueBytes(n / 256)
}

function B58Valid(s: seq<char>): bool
{
  1 <= |s| <= 50 && B58ValidFrom(s, 0) &&
  B58LeadingZeros(s) + B58ValueBytes(B58Decode(s)) == 32
}

function B58DecodePrefix(s: seq<char>, i: int, n: int): int
  requires 0 <= i <= |s|
  decreases |s| - i
{
  if i >= |s| then n else B58DecodePrefix(s, i + 1, n * 58 + B58Value(s[i]))
}

function B58Decode(s: seq<char>): int
{
  B58DecodePrefix(s, 0, 0)
}

lemma B58DecodePrefixNonNeg(s: seq<char>, i: int, n: int)
  requires 0 <= i <= |s|
  requires 0 <= n
  requires B58ValidFrom(s, i)
  decreases |s| - i
  ensures B58DecodePrefix(s, i, n) >= 0
{
  if i < |s| {
    assert B58Value(s[i]) >= 0;
    assert B58ValidFrom(s, i + 1);
    assert 0 <= n * 58 + B58Value(s[i]);
    B58DecodePrefixNonNeg(s, i + 1, n * 58 + B58Value(s[i]));
  }
}

lemma B58DecodeNonNeg(s: seq<char>)
  requires B58Valid(s)
  ensures B58Decode(s) >= 0
{
  assert B58ValidFrom(s, 0);
  B58DecodePrefixNonNeg(s, 0, 0);
}

// The six checks TwinComputeFull decides, named so the postconditions can state them.
function twinChecks(voucher_hex: seq<char>, channel_num: int, deposit_ceiling: seq<char>,
                    settled_watermark: seq<char>, current_time: seq<char>): Checks
{
  var bs := hexDecode(voucher_hex);
  var lenOk := |bs| == 50;
  var dep := u64Opt(deposit_ceiling);
  var settled := u64Opt(settled_watermark);
  var now := i64Opt(current_time);
  var magicEval := byteAt(bs, 0) == 86 && byteAt(bs, 1) == 1;
  var cumVal := foldLE(bs, 34, 8);
  var expVal := signed64(foldLE(bs, 42, 8));
  Checks(lenOk,
         lenOk && magicEval,
         lenOk && foldBE(bs, 2, 32) == channel_num,
         lenOk && dep != NoI && cumVal <= dep.i,
         lenOk && settled != NoI && cumVal > settled.i,
         lenOk && (expVal == 0 || (now != NoI && now.i < expVal)))
}

// settle_delta, named for the same reason.
function twinDelta(voucher_hex: seq<char>, settled_watermark: seq<char>): OptInt
{
  var bs := hexDecode(voucher_hex);
  var lenOk := |bs| == 50;
  var settled := u64Opt(settled_watermark);
  var cumVal := foldLE(bs, 34, 8);
  if lenOk && settled != NoI && cumVal > settled.i then SomeI(cumVal - settled.i) else NoI
}

lemma HexDecodeKnown()
  ensures validHex("5601")
  ensures |hexDecode("5601")| == 2
  ensures hexDecode("5601")[0] == 86
  ensures hexDecode("5601")[1] == 1
  ensures !validHex("xyz")
{
}

lemma Signed64Zero()
  ensures signed64(0) == 0
  ensures signed64(18446744073709551615) == -1
{
}

lemma Pow256NonNeg(k: int)
  requires 0 <= k
  ensures 0 <= pow256(k)
  decreases k
{
  if k > 0 {
    Pow256NonNeg(k - 1);
  }
}

lemma FoldBENonNeg(bs: seq<int>, from: int, count: int)
  requires 0 <= count
  ensures 0 <= foldBE(bs, from, count)
  decreases count
{
  if count > 0 {
    Pow256NonNeg(count - 1);
    FoldBENonNeg(bs, from + 1, count - 1);
    assert 0 <= byteAt(bs, from);
    assert 0 <= byteAt(bs, from) * pow256(count - 1);
  }
}

function allPassOf(c: Checks): bool
{
  c.length_is_50 && c.magic_is_56_01 && c.channel_id_matches_pda &&
  c.cumulative_within_deposit_ceiling && c.cumulative_above_settled_watermark &&
  c.not_expired
}

function cumOutOf(voucher_hex: seq<char>): OptInt
{
  var bs := hexDecode(voucher_hex);
  if |bs| == 50 then SomeI(foldLE(bs, 34, 8)) else NoI
}

function expOutOf(voucher_hex: seq<char>): OptInt
{
  var bs := hexDecode(voucher_hex);
  if |bs| == 50 then SomeI(signed64(foldLE(bs, 42, 8))) else NoI
}

function hex32Clamped(n: int): seq<char>
{
  hex32(if 0 <= n then n else 0)
}

function chanHexOf(voucher_hex: seq<char>): OptStr
{
  var bs := hexDecode(voucher_hex);
  if |bs| == 50 then Str(hex32Clamped(foldBE(bs, 2, 32))) else NoStr
}

function magicEvalOf(voucher_hex: seq<char>): bool
{
  var bs := hexDecode(voucher_hex);
  byteAt(bs, 0) == 86 && byteAt(bs, 1) == 1
}

function refusalOf(voucher_hex: seq<char>, channel_ok: bool, deposit_ceiling: seq<char>,
                   settled_watermark: seq<char>, current_time: seq<char>, second_hex: OptStr): OptStr
{
  var dep := u64Opt(deposit_ceiling);
  var settled := u64Opt(settled_watermark);
  var now := i64Opt(current_time);
  if !validHex(voucher_hex) then Str("VOUCHER_MALFORMED")
  else if !channel_ok then Str("CHANNEL_PDA_INVALID")
  else if dep == NoI then Str("DEPOSIT_CEILING_INVALID")
  else if settled == NoI then Str("SETTLED_WATERMARK_INVALID")
  else if now == NoI then Str("CURRENT_TIME_INVALID")
  else if second_hex != NoStr && !validHex(second_hex.s) then Str("SECOND_VOUCHER_MALFORMED")
  else NoStr
}

function secondOutOf(voucher_hex: seq<char>, channel_num: int, channel_ok: bool,
                     deposit_ceiling: seq<char>, settled_watermark: seq<char>,
                     current_time: seq<char>, second_hex: OptStr): SecondOut
{
  var why := refusalOf(voucher_hex, channel_ok, deposit_ceiling, settled_watermark, current_time, second_hex);
  if why != NoStr || second_hex == NoStr then NoSec
  else
    var sbs := hexDecode(second_hex.s);
    var slen := |sbs|;
    var smagic := slen == 50 && byteAt(sbs, 0) == 86 && byteAt(sbs, 1) == 1;
    var schan := foldBE(sbs, 2, 32);
    var scum := foldLE(sbs, 34, 8);
    var bs := hexDecode(voucher_hex);
    var cumVal := foldLE(bs, 34, 8);
    if slen != 50 then WithSec(Second(false, false, NoBool, NoI, NoI, "SECOND_VOUCHER_BAD_LENGTH"))
    else if !smagic then WithSec(Second(false, false, NoBool, SomeI(scum), NoI, "SECOND_VOUCHER_BAD_MAGIC"))
    else if schan != channel_num then WithSec(Second(false, false, NoBool, SomeI(scum), NoI, "SECOND_VOUCHER_CHANNEL_MISMATCH"))
    // Current kernel: a well-formed second voucher is still not comparable when the
    // first voucher is not 50 bytes, because there is no first cumulative amount.
    else if |bs| != 50 then WithSec(Second(true, true, NoBool, SomeI(scum), NoI, "SECOND_VOUCHER_NOT_COMPARABLE"))
    else
      var sup := scum <= cumVal;
      var dlt := if scum >= cumVal then scum - cumVal else -(cumVal - scum);
      WithSec(Second(true, true, SomeBool(sup), SomeI(scum), SomeI(dlt), "COMPARABLE"))
}

// The raw input, tagged: each field as text when it is a string, plus its JSON text
// for refusal messages. second is NoStr when absent or null.
datatype Raw = Raw(voucher: OptStr, voucher_json: seq<char>, pda: OptStr, pda_json: seq<char>, deposit: OptStr, deposit_json: seq<char>, settled: OptStr, settled_json: seq<char>, now: OptStr, now_json: seq<char>, second: OptStr, second_json: seq<char>, mint: OptStr, signer: OptStr)

function textOf(v: OptStr): seq<char>
{
  if v.Str? then v.s else ""
}

predicate isSpace(c: char)
{
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 160 || n == 5760 || (8192 <= n <= 8202) || n == 8232 || n == 8233 || n == 8239 || n == 8287 || n == 12288 || n == 65279
}

function trimStart(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && isSpace(s[0]) then trimStart(s[1..]) else s
}

function trimEnd(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && isSpace(s[|s| - 1]) then trimEnd(s[..|s| - 1]) else s
}

function trim(s: seq<char>): seq<char>
{
  trimEnd(trimStart(s))
}

function vhexOf(r: Raw): seq<char>
{
  trim(textOf(r.voucher))
}

function secondOf(r: Raw): OptStr
{
  if r.second.Str? then Str(trim(r.second.s)) else NoStr
}

function chanOk(r: Raw): bool
{
  B58Valid(textOf(r.pda))
}

function chanNum(r: Raw): int
{
  if chanOk(r) && B58Decode(textOf(r.pda)) >= 0 then B58Decode(textOf(r.pda)) else 0
}

function refusalFor(r: Raw): OptStr
{
  refusalOf(vhexOf(r), chanOk(r), textOf(r.deposit), textOf(r.settled), textOf(r.now), secondOf(r))
}

function checksFor(r: Raw): Checks
{
  twinChecks(vhexOf(r), chanNum(r), textOf(r.deposit), textOf(r.settled), textOf(r.now))
}

function secondFor(r: Raw): SecondOut
{
  secondOutOf(vhexOf(r), chanNum(r), chanOk(r), textOf(r.deposit), textOf(r.settled), textOf(r.now), secondOf(r))
}

function lowerText(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => if 'A' <= s[i] <= 'Z' then (s[i] as int + 32) as char else s[i])
}

function detailFor(r: Raw): seq<char>
{
  var why := refusalFor(r);
  if why == NoStr then ""
  else if why.s == "VOUCHER_MALFORMED" then "voucher_hex must be a hex string (even length, 0..9 a..f, optional 0x prefix); got " + r.voucher_json + "."
  else if why.s == "CHANNEL_PDA_INVALID" then "channel_pda must be a base58 Solana address decoding to exactly 32 bytes; got " + r.pda_json + "."
  else if why.s == "DEPOSIT_CEILING_INVALID" then "deposit_ceiling must be a decimal string in u64 range; got " + r.deposit_json + "."
  else if why.s == "SETTLED_WATERMARK_INVALID" then "settled_watermark must be a decimal string in u64 range; got " + r.settled_json + "."
  else if why.s == "CURRENT_TIME_INVALID" then "current_time must be a decimal string unix time in i64 range; got " + r.now_json + "."
  else "second_voucher_hex, when supplied, must be a hex string (even length, 0..9 a..f, optional 0x prefix); got " + r.second_json + "."
}

function secondNote(s: SecondOut): seq<char>
{
  if s.NoSec? then ""
  else if s.sec.marker == "COMPARABLE" then (if s.sec.superseded == SomeBool(true) then "the second voucher moves the watermark no further than the first and is superseded by it." else "the second voucher has a strictly higher cumulative amount; it would advance the watermark beyond the first.")
  else if s.sec.marker == "SECOND_VOUCHER_BAD_LENGTH" then "second voucher is not 50 bytes; layout checks are undefined and it is treated as not comparable."
  else if s.sec.marker == "SECOND_VOUCHER_BAD_MAGIC" then "second voucher magic bytes are not 0x56 0x01; not comparable."
  else if s.sec.marker == "SECOND_VOUCHER_CHANNEL_MISMATCH" then "second voucher binds a different channel; not comparable."
  else "the first voucher is not 50 bytes, so there is no first cumulative amount to compare; not comparable."
}

method TwinCompute(r: Raw) returns (o: Out)
  ensures o.checks == checksFor(r)
  ensures o.all_pass == allPassOf(o.checks)
  ensures o.cumulative_amount == cumOutOf(vhexOf(r))
  ensures o.expires_at == expOutOf(vhexOf(r))
  ensures o.settle_delta == twinDelta(vhexOf(r), textOf(r.settled))
  ensures o.channel_id_hex == chanHexOf(vhexOf(r))
  ensures o.voucher_length == |hexDecode(vhexOf(r))|
  ensures o.second_voucher == secondFor(r)
  ensures o.refusal == refusalFor(r)
  ensures o.checks.length_is_50 <==> o.voucher_length == 50
  ensures o.refusal.NoStr? && o.all_pass ==> !o.settle_delta.NoI?
  ensures o.voucher_length == 50 ==> (o.checks.magic_is_56_01 <==> magicEvalOf(vhexOf(r)))
  ensures o.error == (if o.refusal.NoStr? then "" else lowerText(o.refusal.s))
  ensures o.detail == detailFor(r)
  ensures o.second_note == secondNote(o.second_voucher)
  ensures o.pins == [50, 86, 1, 2, 34, 42, 32, 8, 8, 1500]
  ensures o.out_of_scope == (if o.refusal.NoStr? then "the Ed25519 signature is NOT verified here (the authorized signer is a trusted claim) and nothing is read from chain" else "the Ed25519 signature is NOT verified here and nothing is read from chain")
  ensures o.note == "Checks mirror the program validator in its own order after the Ed25519 precompile has proven the signature: exact 50-byte layout, magic tag/version, channel-address binding, expiry (0 disables), deposit cap, strictly monotonic watermark. The program's final signer-pubkey comparison is not run here (no pubkey input). settle_delta is the amount a settle of this voucher would add to the channel."
  ensures o.deposit == u64Opt(textOf(r.deposit)) && o.settled == u64Opt(textOf(r.settled)) && o.now == i64Opt(textOf(r.now))
  ensures o.mint == r.mint && o.signer == r.signer
{
  var vhex := vhexOf(r);
  var why := refusalFor(r);
  var c := checksFor(r);
  var sec := secondFor(r);
  o := Out(c, allPassOf(c), twinDelta(vhex, textOf(r.settled)), cumOutOf(vhex), expOutOf(vhex), chanHexOf(vhex), |hexDecode(vhex)|, sec, why,
           if why == NoStr then "" else lowerText(why.s), detailFor(r), secondNote(sec),
           [50, 86, 1, 2, 34, 42, 32, 8, 8, 1500],
           if why == NoStr then "the Ed25519 signature is NOT verified here (the authorized signer is a trusted claim) and nothing is read from chain" else "the Ed25519 signature is NOT verified here and nothing is read from chain", "Checks mirror the program validator in its own order after the Ed25519 precompile has proven the signature: exact 50-byte layout, magic tag/version, channel-address binding, expiry (0 disables), deposit cap, strictly monotonic watermark. The program's final signer-pubkey comparison is not run here (no pubkey input). settle_delta is the amount a settle of this voucher would add to the channel.", u64Opt(textOf(r.deposit)), u64Opt(textOf(r.settled)), i64Opt(textOf(r.now)), r.mint, r.signer);
}

method TwinComputeFull(r: Raw) returns (o: Out)
{
  o := TwinCompute(r);
}

method AssertSpec(r: Raw)
{
  var o := TwinCompute(r);
  assert o.checks == checksFor(r);
  assert o.all_pass == allPassOf(o.checks);
  assert o.cumulative_amount == cumOutOf(vhexOf(r));
  assert o.expires_at == expOutOf(vhexOf(r));
  assert o.settle_delta == twinDelta(vhexOf(r), textOf(r.settled));
  assert o.channel_id_hex == chanHexOf(vhexOf(r));
  assert o.voucher_length == |hexDecode(vhexOf(r))|;
  assert o.second_voucher == secondFor(r);
  assert o.refusal == refusalFor(r);
  assert o.checks.length_is_50 <==> o.voucher_length == 50;
  assert o.refusal.NoStr? && o.all_pass ==> !o.settle_delta.NoI?;
  assert o.voucher_length == 50 ==> (o.checks.magic_is_56_01 <==> magicEvalOf(vhexOf(r)));
  assert o.error == (if o.refusal.NoStr? then "" else lowerText(o.refusal.s));
  assert o.detail == detailFor(r);
  assert o.second_note == secondNote(o.second_voucher);
  assert o.pins == [50, 86, 1, 2, 34, 42, 32, 8, 8, 1500];
  assert o.out_of_scope == (if o.refusal.NoStr? then "the Ed25519 signature is NOT verified here (the authorized signer is a trusted claim) and nothing is read from chain" else "the Ed25519 signature is NOT verified here and nothing is read from chain");
  assert o.note == "Checks mirror the program validator in its own order after the Ed25519 precompile has proven the signature: exact 50-byte layout, magic tag/version, channel-address binding, expiry (0 disables), deposit cap, strictly monotonic watermark. The program's final signer-pubkey comparison is not run here (no pubkey input). settle_delta is the amount a settle of this voucher would add to the channel.";
  assert o.deposit == u64Opt(textOf(r.deposit)) && o.settled == u64Opt(textOf(r.settled)) && o.now == i64Opt(textOf(r.now));
  assert o.mint == r.mint && o.signer == r.signer;
}

lemma SignWitness()
  ensures u64Opt("-0") == NoI
  ensures i64Opt("-") == NoI
  ensures i64Opt("-5") == SomeI(-5)
  ensures u64Opt("7") == SomeI(7)
{
}
