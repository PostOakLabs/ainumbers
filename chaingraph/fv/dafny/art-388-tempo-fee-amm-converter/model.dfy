// Integer-only Dafny 4.11.0 twin of art-388-tempo-fee-amm-converter.compute().
// Faithful port of compute(pp).output_payload: fixed-point BigInt arithmetic is
// int (arbitrary precision), the 30 bps LP fee is 9970/10000, the declared depth
// guard defaults to 3000 bps and is overridden only by an integer number in
// [0, 10000], and malformed inputs (unparseable or negative amounts) yield the
// 7-key MALFORMED_INPUT payload with no max_pool_utilization_bps/note keys.
// buildArtifact, execution_hash and compliance_flags are outside output_payload
// and are not modelled.
//
// The driver crosses each amount as a Tagged value: an AmountTag (BigIntTag,
// IntNumTag, OtherNumTag, StringTag, ElseTag) plus the text exactly as given
// (for BigIntTag/IntNumTag the canonical decimal String(BigInt(v)); for
// StringTag the original, untrimmed string; for OtherNumTag the JS String(v);
// for ElseTag the empty placeholder). All trimming, the all-digits test, the
// integer parse and every fallback live in this file: JSTrim reproduces the
// JavaScript String.prototype.trim whitespace set, IsAllDigits is the ASCII
// /^\d+$/ test, ParseAmount does the BigInt parse and the None fallbacks, and
// MaxUtilOf applies the max-utilization rule (only an integer-number tag in
// [0, 10000] is honored; every other tag and every out-of-range integer number
// falls back to the declared default 3000).

const LP_FEE_BPS: int := 30
const BPS_DENOM: int := 10000
const NUMERATOR: int := 9970
const DEFAULT_MAX_UTIL_BPS: int := 3000
const MAX_UTIL_BPS: int := 10000
const INSUFFICIENT: string := "INSUFFICIENT_LIQUIDITY"
const MALFORMED: string := "MALFORMED_INPUT"
const NOTE: string := "Fee-AMM rate (0.9970 / 30bps LP fee) per docs.tempo.xyz/protocol/fees/spec-fee. Pool-utilization guard is a declared calculator parameter, not a Tempo protocol constant."

datatype OptInt = NoInt | SomeInt(value: int)

datatype OptString = NoString | SomeString(value: string)

// The driver's representation-only tag for one input value. It says what kind
// of JavaScript value arrived and carries the text exactly as given; it does no
// cleaning. The model interprets the tag and the text.
datatype AmountTag = BigIntTag | IntNumTag | OtherNumTag | StringTag | ElseTag

datatype Tagged = Tagged(tag: AmountTag, text: string)

datatype In = In(
  feeToken: Tagged,
  validatorToken: Tagged,
  user: Tagged,
  feeReserve: Tagged,
  valReserve: Tagged,
  maxUtilization: Tagged
)

datatype Payload = Payload(
  feeToken: string,
  validatorToken: string,
  conversionOk: bool,
  validatorTokenOut: OptString,
  lpFeeAmount: OptString,
  poolUtilizationBps: OptInt,
  maxPoolUtilizationBps: OptInt,
  reason: OptString,
  note: OptString
)

function FeeToken(i: In): string {
  if i.feeToken.tag == StringTag then i.feeToken.text else ""
}

function ValidatorToken(i: In): string {
  if i.validatorToken.tag == StringTag then i.validatorToken.text else ""
}

function Val(x: OptInt, d: int): int {
  match x
  case SomeInt(v) => v
  case NoInt => d
}

function NonNeg(x: OptInt): bool {
  match x
  case SomeInt(v) => v >= 0
  case NoInt => false
}

// ---------------------------------------------------------------------------
// Input parsing, entirely in the model. JSTrim reproduces the whitespace set
// that JavaScript's String.prototype.trim removes (TAB, LF, VT, FF, CR, SP,
// NBSP, OGHAM SPACE MARK, EN QUAD through HAIR SPACE, LINE SEPARATOR,
// PARAGRAPH SEPARATOR, NARROW NO-BREAK SPACE, MEDIUM MATHEMATICAL SPACE,
// IDEOGRAPHIC SPACE, and ZWNBSP). IsAllDigits is the ASCII /^\d+$/ test.
// ---------------------------------------------------------------------------

function Ord(c: char): int {
  c as int
}

function {:opaque} IsJSWhitespace(c: char): bool {
  var o := Ord(c);
  o == 9 || o == 10 || o == 11 || o == 12 || o == 13 || o == 32
  || o == 160 || o == 5760
  || (o >= 8192 && o <= 8202)
  || o == 8232 || o == 8233 || o == 8239 || o == 8287 || o == 12288
  || o == 65279
}

function {:opaque} SkipLeading(s: string): string
  decreases |s|
{
  if s == "" || !IsJSWhitespace(s[0]) then s else SkipLeading(s[1..])
}

function {:opaque} SkipTrailing(s: string): string
  decreases |s|
{
  if s == "" || !IsJSWhitespace(s[|s|-1]) then s else SkipTrailing(s[0..|s|-1])
}

function {:opaque} JSTrim(s: string): string {
  SkipTrailing(SkipLeading(s))
}

function DigitVal(c: char): int {
  if c == '0' then 0 else if c == '1' then 1 else if c == '2' then 2 else if c == '3' then 3
  else if c == '4' then 4 else if c == '5' then 5 else if c == '6' then 6 else if c == '7' then 7
  else if c == '8' then 8 else if c == '9' then 9 else 0
}

function IsDigit(c: char): bool {
  c == '0' || c == '1' || c == '2' || c == '3' || c == '4'
  || c == '5' || c == '6' || c == '7' || c == '8' || c == '9'
}

function IsAllDigits(s: string): bool {
  if s == "" then false
  else forall i :: 0 <= i < |s| ==> IsDigit(s[i])
}

function {:opaque} ParseDigitsFromRight(s: string): int
  requires s != "" && IsAllDigits(s)
  decreases |s|
{
  if |s| == 1 then DigitVal(s[0])
  else ParseDigitsFromRight(s[0..|s|-1]) * 10 + DigitVal(s[|s|-1])
}

// Total parser for the canonical decimal text the driver attaches to
// BigIntTag/IntNumTag (optional leading '-', then ASCII digits). Malformed
// text yields 0; such text never occurs for those tags by construction.
function {:opaque} ParseCanonicalIntTotal(s: string): int {
  if s == "" then 0
  else if s[0] == '-' then
    if |s| == 1 then 0
    else if IsAllDigits(s[1..]) then -ParseDigitsFromRight(s[1..])
    else 0
  else if IsAllDigits(s) then ParseDigitsFromRight(s)
  else 0
}

function {:opaque} IsCanonicalIntText(s: string): bool {
  if s == "" then false
  else if s[0] == '-' then
    if |s| == 1 then false else IsAllDigits(s[1..])
  else IsAllDigits(s)
}

function ParseStringAmount(text: string): OptInt {
  var s := JSTrim(text);
  if IsAllDigits(s) then SomeInt(ParseDigitsFromRight(s)) else NoInt
}

function ParseAmount(t: Tagged): OptInt {
  match t.tag
  case BigIntTag => SomeInt(ParseCanonicalIntTotal(t.text))
  case IntNumTag => SomeInt(ParseCanonicalIntTotal(t.text))
  case StringTag => ParseStringAmount(t.text)
  case OtherNumTag => NoInt
  case ElseTag => NoInt
}

// The max-utilization rule: only an integer-number tag with canonical decimal
// text in [0, 10000] is honored; every other tag (including BigInt, string,
// other-number and anything-else) and every out-of-range integer number falls
// back to the declared default 3000.
function MaxUtilOpt(t: Tagged): OptInt {
  if t.tag == IntNumTag && IsCanonicalIntText(t.text) then
    if 0 <= ParseCanonicalIntTotal(t.text) <= MAX_UTIL_BPS then SomeInt(ParseCanonicalIntTotal(t.text)) else NoInt
  else NoInt
}

function MaxUtil(i: In): int {
  match MaxUtilOpt(i.maxUtilization)
  case SomeInt(n) => n
  case NoInt => DEFAULT_MAX_UTIL_BPS
}

function WellFormed(i: In): bool {
  NonNeg(ParseAmount(i.user)) && NonNeg(ParseAmount(i.feeReserve)) && NonNeg(ParseAmount(i.valReserve))
}

function OutOf(u: int): int {
  u * NUMERATOR / BPS_DENOM
}

function LpFof(u: int): int {
  u - OutOf(u)
}

function OutAmt(i: In): int {
  OutOf(Val(ParseAmount(i.user), 0))
}

function LpAmt(i: In): int {
  LpFof(Val(ParseAmount(i.user), 0))
}

function UtilOf(i: In): OptInt {
  if Val(ParseAmount(i.valReserve), 0) == 0 then NoInt
  else SomeInt(OutAmt(i) * BPS_DENOM / Val(ParseAmount(i.valReserve), 0))
}

function Exceeds(i: In): bool {
  Val(ParseAmount(i.valReserve), 0) == 0 || OutAmt(i) * BPS_DENOM > Val(ParseAmount(i.valReserve), 0) * MaxUtil(i)
}

function ConversionOk(i: In): bool {
  WellFormed(i) && !Exceeds(i)
}

function DigitStr(d: int): string {
  if d == 0 then "0" else if d == 1 then "1" else if d == 2 then "2" else if d == 3 then "3"
  else if d == 4 then "4" else if d == 5 then "5" else if d == 6 then "6" else if d == 7 then "7"
  else if d == 8 then "8" else "9"
}

function PosToStr(n: int): string
  requires n > 0
  decreases n
{
  if n < 10 then DigitStr(n) else PosToStr(n / 10) + DigitStr(n % 10)
}

function IntToStr(n: int): string {
  if n == 0 then "0" else if n < 0 then "-" + PosToStr(-n) else PosToStr(n)
}

function OptVal(x: OptInt, d: int): int {
  match x
  case SomeInt(v) => v
  case NoInt => d
}

function OptStr(x: OptString, d: string): string {
  match x
  case SomeString(v) => v
  case NoString => d
}

function Compute(i: In): Payload {
  var ok := ConversionOk(i);
  var out := OutAmt(i);
  var lp := LpAmt(i);
  if WellFormed(i) then
    Payload(
      FeeToken(i), ValidatorToken(i), ok,
      if ok then SomeString(IntToStr(out)) else NoString,
      SomeString(IntToStr(lp)),
      UtilOf(i),
      SomeInt(MaxUtil(i)),
      if ok then NoString else SomeString(INSUFFICIENT),
      SomeString(NOTE))
  else
    Payload(FeeToken(i), ValidatorToken(i), false, NoString, NoString, NoInt, NoInt,
      SomeString(MALFORMED), NoString)
}

// ---------------------------------------------------------------------------
// Witness lemmas: conversion never increases the amount, the utilization
// quotient is a floor division with the standard remainder bounds, and two
// concrete boundary values (the fixture's normal conversion and its
// insufficient-liquidity case).
// ---------------------------------------------------------------------------

lemma OutOfLe(u: int)
  requires u >= 0
  ensures OutOf(u) <= u
  ensures LpFof(u) >= 0
{
  assert OutOf(u) * BPS_DENOM <= u * NUMERATOR;
  assert u * NUMERATOR <= u * BPS_DENOM;
  assert OutOf(u) * BPS_DENOM <= u * BPS_DENOM;
  assert OutOf(u) <= u;
  assert LpFof(u) == u - OutOf(u);
}

lemma DivBound(a: int, b: int)
  requires b > 0
  ensures (a / b) * b <= a < ((a / b) + 1) * b
{
  assert a == (a / b) * b + a % b;
  assert 0 <= a % b < b;
}

lemma UtilDivBounds(i: In)
  ensures Val(ParseAmount(i.valReserve), 0) == 0 ==> UtilOf(i) == NoInt
  ensures Val(ParseAmount(i.valReserve), 0) > 0 ==> (OptVal(UtilOf(i), 0) * Val(ParseAmount(i.valReserve), 0) <= OutAmt(i) * BPS_DENOM
    && (OptVal(UtilOf(i), 0) + 1) * Val(ParseAmount(i.valReserve), 0) > OutAmt(i) * BPS_DENOM)
{
  if Val(ParseAmount(i.valReserve), 0) > 0 {
    assert UtilOf(i) == SomeInt(OutAmt(i) * BPS_DENOM / Val(ParseAmount(i.valReserve), 0));
    assert OptVal(UtilOf(i), 0) == OutAmt(i) * BPS_DENOM / Val(ParseAmount(i.valReserve), 0);
    assert (OutAmt(i) * BPS_DENOM / Val(ParseAmount(i.valReserve), 0)) * Val(ParseAmount(i.valReserve), 0) <= OutAmt(i) * BPS_DENOM;
    assert ((OutAmt(i) * BPS_DENOM / Val(ParseAmount(i.valReserve), 0)) + 1) * Val(ParseAmount(i.valReserve), 0) > OutAmt(i) * BPS_DENOM;
  }
}

lemma UtilLeMax(i: In)
  ensures Val(ParseAmount(i.valReserve), 0) == 0 ==> !ConversionOk(i)
  ensures WellFormed(i) && Val(ParseAmount(i.valReserve), 0) > 0 ==> (ConversionOk(i) ==> OptVal(UtilOf(i), 0) <= MaxUtil(i))
{
  if Val(ParseAmount(i.valReserve), 0) > 0 {
    UtilDivBounds(i);
    if ConversionOk(i) {
      assert OutAmt(i) * BPS_DENOM <= Val(ParseAmount(i.valReserve), 0) * MaxUtil(i);
      assert OptVal(UtilOf(i), 0) * Val(ParseAmount(i.valReserve), 0) <= OutAmt(i) * BPS_DENOM;
      assert OptVal(UtilOf(i), 0) * Val(ParseAmount(i.valReserve), 0) <= Val(ParseAmount(i.valReserve), 0) * MaxUtil(i);
      assert OptVal(UtilOf(i), 0) <= MaxUtil(i);
    }
  } else {
    assert !ConversionOk(i);
  }
}

lemma UtilGeMaxOnFail(i: In)
  ensures WellFormed(i) && Val(ParseAmount(i.valReserve), 0) > 0 ==> (!ConversionOk(i) ==> OptVal(UtilOf(i), 0) >= MaxUtil(i))
{
  if Val(ParseAmount(i.valReserve), 0) > 0 {
    if !ConversionOk(i) && WellFormed(i) {
      assert OutAmt(i) * BPS_DENOM > Val(ParseAmount(i.valReserve), 0) * MaxUtil(i);
      assert OptVal(UtilOf(i), 0) == OutAmt(i) * BPS_DENOM / Val(ParseAmount(i.valReserve), 0);
      assert (OptVal(UtilOf(i), 0) + 1) * Val(ParseAmount(i.valReserve), 0) > OutAmt(i) * BPS_DENOM;
      assert (OptVal(UtilOf(i), 0) + 1) * Val(ParseAmount(i.valReserve), 0) > Val(ParseAmount(i.valReserve), 0) * MaxUtil(i);
      assert OptVal(UtilOf(i), 0) + 1 > MaxUtil(i);
      assert OptVal(UtilOf(i), 0) >= MaxUtil(i);
    }
  }
}

lemma WitnessConversion()
  ensures OutOf(1000000000000000000000) == 997000000000000000000
  ensures LpFof(1000000000000000000000) == 3000000000000000000
  ensures OutOf(400000000000000000000000) * BPS_DENOM > 500000000000000000000000 * DEFAULT_MAX_UTIL_BPS
{
}

// ---------------------------------------------------------------------------
// TwinCompute: tight behavioural contract (branch conditions, cross-field
// relations, verbatim constants, input/output arithmetic) plus the parsing
// rules moved into the model. Every clause is one physical line; no comments
// between clauses.
// ---------------------------------------------------------------------------

method TwinCompute(i: In) returns (o: Payload)
  ensures o.feeToken == FeeToken(i)
  ensures o.validatorToken == ValidatorToken(i)
  ensures (WellFormed(i) ==> o.validatorTokenOut == (if ConversionOk(i) then SomeString(IntToStr(OutAmt(i))) else NoString))
  ensures (WellFormed(i) ==> o.lpFeeAmount == SomeString(IntToStr(LpAmt(i))))
  ensures (WellFormed(i) ==> o.poolUtilizationBps == UtilOf(i))
  ensures (WellFormed(i) ==> o.maxPoolUtilizationBps == SomeInt(MaxUtil(i)))
  ensures (WellFormed(i) ==> o.reason == (if ConversionOk(i) then NoString else SomeString(INSUFFICIENT)))
  ensures (WellFormed(i) ==> o.note == SomeString(NOTE))
  ensures o.conversionOk == (if WellFormed(i) then (Val(ParseAmount(i.valReserve), 0) != 0 && OutAmt(i) * BPS_DENOM <= Val(ParseAmount(i.valReserve), 0) * MaxUtil(i)) else false)
  ensures (!WellFormed(i)) ==> (o.validatorTokenOut == NoString && o.lpFeeAmount == NoString && o.poolUtilizationBps == NoInt && o.reason == SomeString(MALFORMED))
  ensures (!WellFormed(i)) ==> (o.maxPoolUtilizationBps == NoInt && o.note == NoString)
  ensures (WellFormed(i) && !o.conversionOk) ==> (o.validatorTokenOut == NoString && o.reason == SomeString(INSUFFICIENT) && o.lpFeeAmount == SomeString(IntToStr(LpAmt(i))) && o.maxPoolUtilizationBps == SomeInt(MaxUtil(i)) && o.poolUtilizationBps == UtilOf(i))
  ensures (WellFormed(i) && o.conversionOk) ==> (o.validatorTokenOut == SomeString(IntToStr(OutAmt(i))) && o.reason == NoString && o.lpFeeAmount == SomeString(IntToStr(LpAmt(i))) && o.maxPoolUtilizationBps == SomeInt(MaxUtil(i)) && o.note == SomeString(NOTE) && o.poolUtilizationBps == UtilOf(i))
  ensures (WellFormed(i) && Val(ParseAmount(i.valReserve), 0) > 0) ==> o.poolUtilizationBps == SomeInt(OutAmt(i) * BPS_DENOM / Val(ParseAmount(i.valReserve), 0))
  ensures (WellFormed(i) && Val(ParseAmount(i.valReserve), 0) > 0) ==> (match o.poolUtilizationBps case NoInt => false case SomeInt(v) => (v * Val(ParseAmount(i.valReserve), 0) <= (Val(ParseAmount(i.user), 0) * NUMERATOR / BPS_DENOM) * BPS_DENOM && (v + 1) * Val(ParseAmount(i.valReserve), 0) > (Val(ParseAmount(i.user), 0) * NUMERATOR / BPS_DENOM) * BPS_DENOM))
  ensures (WellFormed(i) && Val(ParseAmount(i.valReserve), 0) > 0) ==> (OptVal(o.poolUtilizationBps, 0) + 1) * Val(ParseAmount(i.valReserve), 0) > OutAmt(i) * 10000
  ensures (i.user.tag == StringTag && IsAllDigits(JSTrim(i.user.text))) ==> ParseAmount(i.user) == SomeInt(ParseDigitsFromRight(JSTrim(i.user.text)))
  ensures (i.feeReserve.tag == StringTag && IsAllDigits(JSTrim(i.feeReserve.text))) ==> ParseAmount(i.feeReserve) == SomeInt(ParseDigitsFromRight(JSTrim(i.feeReserve.text)))
  ensures (i.valReserve.tag == StringTag && IsAllDigits(JSTrim(i.valReserve.text))) ==> ParseAmount(i.valReserve) == SomeInt(ParseDigitsFromRight(JSTrim(i.valReserve.text)))
  ensures (i.user.tag == StringTag && !IsAllDigits(JSTrim(i.user.text))) ==> ParseAmount(i.user) == NoInt
  ensures (i.feeReserve.tag == StringTag && !IsAllDigits(JSTrim(i.feeReserve.text))) ==> ParseAmount(i.feeReserve) == NoInt
  ensures (i.valReserve.tag == StringTag && !IsAllDigits(JSTrim(i.valReserve.text))) ==> ParseAmount(i.valReserve) == NoInt
  ensures ((i.user.tag == BigIntTag || i.user.tag == IntNumTag) && IsCanonicalIntText(i.user.text)) ==> ParseAmount(i.user) == SomeInt(ParseCanonicalIntTotal(i.user.text))
  ensures ((i.feeReserve.tag == BigIntTag || i.feeReserve.tag == IntNumTag) && IsCanonicalIntText(i.feeReserve.text)) ==> ParseAmount(i.feeReserve) == SomeInt(ParseCanonicalIntTotal(i.feeReserve.text))
  ensures ((i.valReserve.tag == BigIntTag || i.valReserve.tag == IntNumTag) && IsCanonicalIntText(i.valReserve.text)) ==> ParseAmount(i.valReserve) == SomeInt(ParseCanonicalIntTotal(i.valReserve.text))
  ensures (i.user.tag == OtherNumTag || i.user.tag == ElseTag) ==> ParseAmount(i.user) == NoInt
  ensures (i.feeReserve.tag == OtherNumTag || i.feeReserve.tag == ElseTag) ==> ParseAmount(i.feeReserve) == NoInt
  ensures (i.valReserve.tag == OtherNumTag || i.valReserve.tag == ElseTag) ==> ParseAmount(i.valReserve) == NoInt
  ensures (i.maxUtilization.tag == IntNumTag && IsCanonicalIntText(i.maxUtilization.text) && 0 <= ParseCanonicalIntTotal(i.maxUtilization.text) <= MAX_UTIL_BPS) ==> MaxUtil(i) == ParseCanonicalIntTotal(i.maxUtilization.text)
  ensures (i.maxUtilization.tag != IntNumTag || !IsCanonicalIntText(i.maxUtilization.text) || ParseCanonicalIntTotal(i.maxUtilization.text) < 0 || ParseCanonicalIntTotal(i.maxUtilization.text) > MAX_UTIL_BPS) ==> MaxUtil(i) == DEFAULT_MAX_UTIL_BPS
  ensures (WellFormed(i) == (NonNeg(ParseAmount(i.user)) && NonNeg(ParseAmount(i.feeReserve)) && NonNeg(ParseAmount(i.valReserve))))
  ensures (i.user.tag == StringTag && !IsAllDigits(JSTrim(i.user.text))) ==> !WellFormed(i)
  ensures (i.feeReserve.tag == StringTag && !IsAllDigits(JSTrim(i.feeReserve.text))) ==> !WellFormed(i)
  ensures (i.valReserve.tag == StringTag && !IsAllDigits(JSTrim(i.valReserve.text))) ==> !WellFormed(i)
  {
  o := Compute(i);
  UtilDivBounds(i);
  UtilLeMax(i);
  UtilGeMaxOnFail(i);
}

// ---------------------------------------------------------------------------
// TwinComputeFull: the full entry point, no ensures, one call.
// ---------------------------------------------------------------------------

method TwinComputeFull(i: In) returns (o: Payload)
{
  o := TwinCompute(i);
}

// ---------------------------------------------------------------------------
// AssertSpec: contract consumer.
// ---------------------------------------------------------------------------

method AssertSpec(i: In)
{
  var o := TwinCompute(i);
  assert o.feeToken == FeeToken(i);
  assert o.validatorToken == ValidatorToken(i);
  assert o.conversionOk == ConversionOk(i);
  assert (WellFormed(i) ==> o.validatorTokenOut == (if ConversionOk(i) then SomeString(IntToStr(OutAmt(i))) else NoString));
  assert (WellFormed(i) ==> o.lpFeeAmount == SomeString(IntToStr(LpAmt(i))));
  assert (WellFormed(i) ==> o.poolUtilizationBps == UtilOf(i));
  assert (WellFormed(i) ==> o.maxPoolUtilizationBps == SomeInt(MaxUtil(i)));
  assert (WellFormed(i) ==> o.reason == (if ConversionOk(i) then NoString else SomeString(INSUFFICIENT)));
  assert (WellFormed(i) ==> o.note == SomeString(NOTE));
  assert o.conversionOk == (if WellFormed(i) then (Val(ParseAmount(i.valReserve), 0) != 0 && OutAmt(i) * BPS_DENOM <= Val(ParseAmount(i.valReserve), 0) * MaxUtil(i)) else false);
  assert (WellFormed(i) == (NonNeg(ParseAmount(i.user)) && NonNeg(ParseAmount(i.feeReserve)) && NonNeg(ParseAmount(i.valReserve))));
}
