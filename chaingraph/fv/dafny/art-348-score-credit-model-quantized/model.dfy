// Target: art-348-score-credit-model-quantized
//
// Exact-integer model of compute(pp). The model receives the raw, tagged value of
// pp.normalized_fixp16 and performs the kernel's coercion itself (Number(), then
// Math.trunc, then the safe-integer guard, with 0 as the fallback).
// PROOF DOMAIN: every one of the 10 coerced features is within int32 (the kernel
// header documents them as int32). Within that range the kernel's doubles are exact.
// Clause ids S1-S6 are AGREED in spec-reconciled.md; D1 is the domain flag.

// Raw input tags. Strings are UTF-16 code units. JNum carries String(number).
datatype Val =
  | JUndef
  | JNull
  | JBool(b: bool)
  | JNum(digits: seq<int>)
  | JStr(units: seq<int>)
  | JArr(items: seq<Val>)
  | JObj(hooks: bool)
  | JOther

// ---- Number(string) followed by toInt ----

predicate IsWs(c: int)
{
  (9 <= c <= 13) || c == 32 || c == 160 || c == 5760 || (8192 <= c <= 8202) ||
  c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}

// The parser walks index ranges [i, j) with tail calls, so long texts neither
// copy the string nor grow the stack in the compiled code.
function SkipWsLeft(s: seq<int>, i: nat, j: nat): nat
  requires i <= j <= |s|
  ensures i <= SkipWsLeft(s, i, j) <= j
  decreases j - i
{
  if i < j && IsWs(s[i]) then SkipWsLeft(s, i + 1, j) else i
}

function SkipWsRight(s: seq<int>, i: nat, j: nat): nat
  requires i <= j <= |s|
  ensures i <= SkipWsRight(s, i, j) <= j
  decreases j - i
{
  if i < j && IsWs(s[j - 1]) then SkipWsRight(s, i, j - 1) else j
}

function DigitVal(c: int): int
{
  if 48 <= c <= 57 then c - 48
  else if 97 <= c <= 122 then c - 87
  else if 65 <= c <= 90 then c - 55
  else 99
}

predicate AllDigits(s: seq<int>, i: nat, j: nat, base: int)
  requires i <= j <= |s|
  decreases j - i
{
  if i == j then true
  else if DigitVal(s[i]) < base then AllDigits(s, i + 1, j, base)
  else false
}

function Value(s: seq<int>, i: nat, j: nat, base: nat, acc: nat): nat
  requires i <= j <= |s|
  decreases j - i
{
  if i == j then acc
  else Value(s, i + 1, j, base, acc * base + (if DigitVal(s[i]) >= 0 then DigitVal(s[i]) else 0))
}

function Pow(base: nat, n: nat, acc: nat): nat
  requires base > 0 && acc > 0
  ensures Pow(base, n, acc) > 0
  decreases n
{
  if n == 0 then acc else Pow(base, n - 1, acc * base)
}

function Log2(n: nat): nat
  decreases n
{
  if n <= 1 then 0 else 1 + Log2(n / 2)
}

// Math.trunc(x rounded to the nearest double, ties to even), x = num/den >= 0,
// with every result of 2^53 or more replaced by 0 (not a safe integer).
function RoundTrunc(num: nat, den: nat): nat
  requires den > 0
{
  var f := num / den;
  if f >= 9007199254740992 then 0
  else
    var k := f + 1;
    var e: int := if k == 1 then -1 else Log2(k - 1);
    var gap := (k * den - num) * Pow(2, if e <= 53 then 53 - e else 0, 1);
    var up := gap < den || (gap == den && (e <= 51 || k % 2 == 0));
    var r := if up then k else f;
    if r >= 9007199254740992 then 0 else r
}

// First index in [i, j) holding a or b, else j.
function Find(s: seq<int>, i: nat, j: nat, a: int, b: int): nat
  requires i <= j <= |s|
  ensures i <= Find(s, i, j, a, b) <= j
  decreases j - i
{
  if i < j && s[i] != a && s[i] != b then Find(s, i + 1, j, a, b) else i
}

function SkipZeros(s: seq<int>, i: nat, j: nat): nat
  requires i <= j <= |s|
  ensures i <= SkipZeros(s, i, j) <= j
  decreases j - i
{
  if i < j && s[i] == 48 then SkipZeros(s, i + 1, j) else i
}

predicate ValidExp(s: seq<int>, i: nat, j: nat)
  requires i <= j <= |s|
{
  var t := if i < j && (s[i] == 43 || s[i] == 45) then i + 1 else i;
  t < j && AllDigits(s, t, j, 10)
}

function ExpValue(s: seq<int>, i: nat, j: nat): int
  requires i <= j <= |s|
{
  if i < j && s[i] == 45 then 0 - Value(s, i + 1, j, 10, 0)
  else if i < j && s[i] == 43 then Value(s, i + 1, j, 10, 0)
  else Value(s, i, j, 10, 0)
}

// Unsigned decimal literal in [i, j). "Infinity" and every non-numeric text give 0.
function Decimal(s: seq<int>, i: nat, j: nat): nat
  requires i <= j <= |s|
{
  var ei := Find(s, i, j, 101, 69);
  var di := Find(s, i, ei, 46, 46);
  var fs: nat := if di < ei then di + 1 else ei;
  if !AllDigits(s, i, di, 10) || !AllDigits(s, fs, ei, 10) || (di - i) + (ei - fs) == 0 then 0
  else if ei < j && !ValidExp(s, ei + 1, j) then 0
  else
    var m := Value(s, fs, ei, 10, Value(s, i, di, 10, 0));
    var ex: int := (if ei < j then ExpValue(s, ei + 1, j) else 0) - (ei - fs);
    var z := SkipZeros(s, i, di);
    var len: int := if z < di then (di - z) + (ei - fs) else ei - SkipZeros(s, fs, ei);
    if m == 0 || ex + len > 16 || ex + len <= -1 then 0
    else if ex >= 0 then RoundTrunc(m * Pow(10, ex, 1), 1)
    else RoundTrunc(m, Pow(10, -ex, 1))
}

function Radix(s: seq<int>, i: nat, j: nat): nat
  requires i <= j <= |s|
{
  if j - i >= 2 && s[i] == 48 && (s[i + 1] == 120 || s[i + 1] == 88) then 16
  else if j - i >= 2 && s[i] == 48 && (s[i + 1] == 111 || s[i + 1] == 79) then 8
  else if j - i >= 2 && s[i] == 48 && (s[i + 1] == 98 || s[i + 1] == 66) then 2
  else 10
}

function StrToInt(s: seq<int>): int
{
  var i := SkipWsLeft(s, 0, |s|);
  var j := SkipWsRight(s, i, |s|);
  var base := Radix(s, i, j);
  if base != 10 then
    if j - i == 2 || !AllDigits(s, i + 2, j, base) then 0
    else
      var v := Value(s, i + 2, j, base, 0);
      if v >= 9007199254740992 then 0 else v
  else if i < j && s[i] == 45 then 0 - Decimal(s, i + 1, j)
  else if i < j && s[i] == 43 then Decimal(s, i + 1, j)
  else Decimal(s, i, j)
}

// ---- toInt on a tagged value ----

// A one-element array converts through the text of its element.
function ToInt(v: Val): int
  decreases v
{
  match v
  case JUndef => 0
  case JNull => 0
  case JBool(b) => if b then 1 else 0
  case JNum(s) => StrToInt(s)
  case JStr(s) => StrToInt(s)
  case JArr(a) => if |a| == 1 then (if a[0].JBool? then 0 else ToInt(a[0])) else 0
  case JObj(_) => 0
  case JOther => 0
}

// False for objects with their own conversion hooks, which the model cannot run.
predicate Plain(v: Val)
  decreases v
{
  match v
  case JObj(h) => !h
  case JArr(a) => |a| == 1 ==> Plain(a[0])
  case _ => true
}

function Elem(raw: Val, i: nat): Val
{
  if raw.JArr? && i < |raw.items| then raw.items[i] else JUndef
}

function X(raw: Val, i: nat): int
{
  ToInt(Elem(raw, i))
}

predicate FeatureOk(raw: Val, i: nat)
{
  -2147483648 <= X(raw, i) <= 2147483647 && Plain(Elem(raw, i))
}

predicate InDomain(raw: Val)
{
  FeatureOk(raw, 0) && FeatureOk(raw, 1) && FeatureOk(raw, 2) && FeatureOk(raw, 3) && FeatureOk(raw, 4) &&
  FeatureOk(raw, 5) && FeatureOk(raw, 6) && FeatureOk(raw, 7) && FeatureOk(raw, 8) && FeatureOk(raw, 9)
}

// ---- lemmas ----

lemma DecisionRange(acc: int)
  ensures (if acc > 0 then 1 else 0) == 0 || (if acc > 0 then 1 else 0) == 1
{
}

lemma DecisionImpliesPositive(acc: int, d: int)
  requires d == (if acc > 0 then 1 else 0)
  ensures d == 1 ==> acc > 0
{
  if d == 1 {
  }
}

lemma AccumulatorUnique(x0: int, x1: int, x2: int, x3: int, x4: int, x5: int, x6: int, x7: int, x8: int, x9: int, a: int, b: int)
  requires a == -2964619 + (x0*(-84) + x1*(-75) + x2*(-54) + x3*36 + x4*(-22) + x5*(-13) + x6*127 + x7*105 + x8*54 + x9*122)
  requires b == -2964619 + (x0*(-84) + x1*(-75) + x2*(-54) + x3*36 + x4*(-22) + x5*(-13) + x6*127 + x7*105 + x8*54 + x9*122)
  ensures a == b
{
}

lemma MissingIsZero(raw: Val, i: nat)
  requires !raw.JArr? || i >= |raw.items|
  ensures X(raw, i) == 0 && FeatureOk(raw, i)
{
}

lemma NonNumericTagsAreZero()
  ensures ToInt(JUndef) == 0 && ToInt(JNull) == 0 && ToInt(JObj(false)) == 0 && ToInt(JOther) == 0
  ensures ToInt(JBool(true)) == 1 && ToInt(JBool(false)) == 0 && ToInt(JArr([JBool(true)])) == 0
  ensures ToInt(JArr([])) == 0 && ToInt(JArr([JNull, JNull])) == 0
{
}

lemma PowAtLeastAcc(base: nat, n: nat, acc: nat)
  requires base > 0 && acc > 0
  ensures Pow(base, n, acc) >= acc
  decreases n
{
  if n > 0 {
    PowAtLeastAcc(base, n - 1, acc * base);
  }
}

// A small integer survives the double rounding unchanged.
lemma {:fuel Log2, 9} SmallIntegerExact(n: nat)
  requires n <= 100
  ensures RoundTrunc(n, 1) == n
{
  var e: int := if n == 0 then -1 else Log2(n);
  assert e <= 6;
  PowAtLeastAcc(2, 53 - e - 1, 2);
  assert Pow(2, 53 - e, 1) >= 2;
}

lemma {:fuel AllDigits, 4} {:fuel Value, 4} {:fuel Find, 4} {:fuel SkipZeros, 4} {:fuel Pow, 4} UnsignedLiterals()
  ensures Decimal([52, 50], 0, 2) == 42 && Decimal([45, 55], 1, 2) == 7 && Decimal([32, 51, 9], 1, 2) == 3
{
  SmallIntegerExact(42);
  SmallIntegerExact(7);
  SmallIntegerExact(3);
}

lemma {:fuel SkipWsLeft, 4} {:fuel SkipWsRight, 4} ParsesPlainAndSigned()
  ensures StrToInt([52, 50]) == 42 && StrToInt([45, 55]) == -7 && StrToInt([43, 55]) == 7
  ensures StrToInt([32, 51, 9]) == 3 && StrToInt([]) == 0 && StrToInt([120]) == 0
{
  UnsignedLiterals();
  assert Decimal([43, 55], 1, 2) == 7 by {
    SmallIntegerExact(7);
    assert AllDigits([43, 55], 1, 2, 10);
    assert Value([43, 55], 1, 2, 10, 0) == 7;
  }
}

lemma {:fuel AllDigits, 8} {:fuel Value, 8} {:fuel Find, 8} {:fuel SkipZeros, 8} {:fuel Pow, 8} FractionAndExponent()
  ensures Decimal([50, 46, 57], 0, 3) == 2 && Decimal([49, 101, 50], 0, 3) == 100
{
  SmallIntegerExact(100);
  var s: seq<int> := [50, 46, 57];
  assert Find(s, 0, 3, 101, 69) == 3;
  assert Find(s, 0, 3, 46, 46) == 1;
  assert Value(s, 2, 3, 10, Value(s, 0, 1, 10, 0)) == 29;
  assert Pow(10, 1, 1) == 10;
  assert RoundTrunc(29, 10) == 2 by {
    assert Log2(2) == 1;
    PowAtLeastAcc(2, 48, 16);
    assert Pow(2, 52, 1) >= 16;
  }
}

lemma {:fuel SkipWsLeft, 4} {:fuel SkipWsRight, 4} {:fuel AllDigits, 4} {:fuel Value, 4} ParsesFractionExponentRadix()
  ensures StrToInt([50, 46, 57]) == 2 && StrToInt([49, 101, 50]) == 100
  ensures StrToInt([48, 120, 102]) == 15 && StrToInt([48, 98, 49, 48]) == 2 && StrToInt([48, 111, 55]) == 7
{
  FractionAndExponent();
}

method TwinCompute(raw: Val) returns (
  decision: int,
  accumulator_fixp: int,
  threshold_fixp: int,
  n_features: int,
  quant_method: seq<char>,
  bits: int,
  in_domain: bool
)
  requires InDomain(raw)
  // SPEC S1
  ensures accumulator_fixp >= -2964619 + (X(raw,0)*(-84) + X(raw,1)*(-75) + X(raw,2)*(-54) + X(raw,3)*36 + X(raw,4)*(-22) + X(raw,5)*(-13) + X(raw,6)*127 + X(raw,7)*105 + X(raw,8)*54 + X(raw,9)*122) && accumulator_fixp <= -2964619 + (X(raw,0)*(-84) + X(raw,1)*(-75) + X(raw,2)*(-54) + X(raw,3)*36 + X(raw,4)*(-22) + X(raw,5)*(-13) + X(raw,6)*127 + X(raw,7)*105 + X(raw,8)*54 + X(raw,9)*122)
  // SPEC S2
  ensures decision >= (if accumulator_fixp > 0 then 1 else 0) && decision <= (if accumulator_fixp > 0 then 1 else 0)
  // SPEC S3
  ensures threshold_fixp >= 0 && threshold_fixp <= 0
  // SPEC S4
  ensures n_features >= 10 && n_features <= 10
  // SPEC S5
  ensures quant_method == "static-linear"
  // SPEC S6
  ensures bits >= 8 && bits <= 8
  // SPEC D1
  ensures in_domain <==> InDomain(raw)
{
  var acc: int := -2964619;
  acc := acc + X(raw, 0) * (-84);
  acc := acc + X(raw, 1) * (-75);
  acc := acc + X(raw, 2) * (-54);
  acc := acc + X(raw, 3) * 36;
  acc := acc + X(raw, 4) * (-22);
  acc := acc + X(raw, 5) * (-13);
  acc := acc + X(raw, 6) * 127;
  acc := acc + X(raw, 7) * 105;
  acc := acc + X(raw, 8) * 54;
  acc := acc + X(raw, 9) * 122;

  accumulator_fixp := acc;
  decision := if acc > 0 then 1 else 0;
  threshold_fixp := 0;
  n_features := 10;
  quant_method := "static-linear";
  bits := 8;
  in_domain := InDomain(raw);
}

method TwinComputeFull(raw: Val) returns (
  decision: int,
  accumulator_fixp: int,
  threshold_fixp: int,
  n_features: int,
  quant_method: seq<char>,
  bits: int,
  in_domain: bool
)
  requires InDomain(raw)
{
  decision, accumulator_fixp, threshold_fixp, n_features, quant_method, bits, in_domain := TwinCompute(raw);
}

method AssertSpec(raw: Val)
  requires InDomain(raw)
{
  var decision, accumulator_fixp, threshold_fixp, n_features, quant_method, bits, in_domain := TwinCompute(raw);
  assert accumulator_fixp >= -2964619 + (X(raw,0)*(-84) + X(raw,1)*(-75) + X(raw,2)*(-54) + X(raw,3)*36 + X(raw,4)*(-22) + X(raw,5)*(-13) + X(raw,6)*127 + X(raw,7)*105 + X(raw,8)*54 + X(raw,9)*122) && accumulator_fixp <= -2964619 + (X(raw,0)*(-84) + X(raw,1)*(-75) + X(raw,2)*(-54) + X(raw,3)*36 + X(raw,4)*(-22) + X(raw,5)*(-13) + X(raw,6)*127 + X(raw,7)*105 + X(raw,8)*54 + X(raw,9)*122);
  assert decision >= (if accumulator_fixp > 0 then 1 else 0) && decision <= (if accumulator_fixp > 0 then 1 else 0);
  assert threshold_fixp >= 0 && threshold_fixp <= 0;
  assert n_features >= 10 && n_features <= 10;
  assert quant_method == "static-linear";
  assert bits >= 8 && bits <= 8;
  assert in_domain <==> InDomain(raw);
}
