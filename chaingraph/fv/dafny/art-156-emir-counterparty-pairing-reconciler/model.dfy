// Emir counterparty pairing reconciler twin.
//
// Input: a policy-parameter object with report_a, report_b, matching_fields and
// numeric_tolerance_pct. A missing report or field reads as absent; a missing
// tolerance reads as zero. The kernel coerces every compared value and the
// tolerance with JavaScript Number(), accepts a finite result, and compares two
// finite numbers by the relative difference
// (|a-b| / max(|a|,|b|,1)) * 100 <= tolerance, otherwise falls back to strict
// equality of the original cells. Non-finite coercions therefore use strict
// equality. Numeric strings, hex/binary/octal strings, empty and whitespace
// strings, booleans, null and arrays (via their string join) all follow that
// coercion; plain objects coerce to NaN and never strictly equal another cell.
//
// A non-finite number (NaN, Infinity, minus infinity) is carried by SpecialNum;
// it coerces to no finite value and strictly equals only the same special value
// (NaN equals nothing).
//
// Output: the output_payload -- reconciled, uti_paired, fields_compared,
// break_count and the ordered breaks list. Every decision is in this file.

datatype NumResult = Finite(v: real) | NaNNum

// SpecialNum carries a non-finite number: 0 is NaN, 1 is Infinity, -1 is minus infinity.
datatype Cell = Missing | NullCell | Num(v: real) | Text(s: seq<char>)
              | BoolCell(b: bool) | ArrayCell(join: seq<char>, json: seq<char>) | ObjectCell(join: seq<char>, json: seq<char>)
              | SpecialNum(k: int)

datatype Entry = Entry(field: seq<char>, value: Cell)

datatype Break = Break(field: seq<char>, a: Cell, b: Cell)

datatype Out = Out(
  reconciled: bool,
  uti_paired: bool,
  fields_compared: int,
  break_count: int,
  breaks: seq<Break>
)

function absR(x: real): real
{
  if x < 0.0 then -x else x
}

function max3(a: real, b: real, c: real): real
{
  if a < b then (if b < c then c else b) else (if a < c then c else a)
}

function divR(x: real, d: real): real
{
  if d == 0.0 then 0.0 else x / d
}

// ---------- JavaScript Number() coercion of a text ----------
// JavaScript whitespace: U+0009 to U+000D, U+0020, U+00A0, U+1680, U+2000 to U+200A,
// U+2028, U+2029, U+202F, U+205F, U+3000 and U+FEFF.
function isWs(c: char): bool
{
  var x := c as int;
  (0x9 <= x && x <= 0xd) || x == 0x20 || x == 0xa0 || x == 0x1680
    || (0x2000 <= x && x <= 0x200a) || x == 0x2028 || x == 0x2029
    || x == 0x202f || x == 0x205f || x == 0x3000 || x == 0xfeff
}

function trimLead(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s else if isWs(s[0]) then trimLead(s[1..]) else s
}

function trimTrail(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s else if isWs(s[|s| - 1]) then trimTrail(s[..|s| - 1]) else s
}

function trimWs(s: seq<char>): seq<char>
{
  trimTrail(trimLead(s))
}

function isDigit(c: char): bool
{
  '0' <= c && c <= '9'
}

function digitVal(c: char, base: int): int
{
  if '0' <= c && c <= '9' then c as int - '0' as int
  else if base > 10 && 'a' <= c && c <= 'z' then c as int - 'a' as int + 10
  else if base > 10 && 'A' <= c && c <= 'Z' then c as int - 'A' as int + 10
  else -1
}

datatype IntParse = IntOk(v: int, rest: seq<char>) | IntBad

function parseBaseAcc(s: seq<char>, base: int, acc: int): IntParse
  decreases |s|
{
  if |s| == 0 then IntOk(acc, s)
  else if digitVal(s[0], base) < 0 then IntBad
  else parseBaseAcc(s[1..], base, acc * base + digitVal(s[0], base))
}

function parseBase(s: seq<char>, base: int): IntParse
{
  match parseBaseAcc(s, base, 0) {
    case IntOk(v, rest) => if |rest| == 0 then IntOk(v, rest) else IntBad
    case IntBad => IntBad
  }
}

datatype Mant = MantOk(v: int, frac: int) | MantBad

function mantAcc(s: seq<char>, dot: bool, id: int, fd: int, v: int): Mant
  decreases |s|
{
  if |s| == 0 then (if id + fd == 0 then MantBad else MantOk(v, fd))
  else if s[0] == '.' && !dot then mantAcc(s[1..], true, id, fd, v)
  else if isDigit(s[0]) && dot then mantAcc(s[1..], true, id, fd + 1, v * 10 + digitVal(s[0], 10))
  else if isDigit(s[0]) then mantAcc(s[1..], false, id + 1, fd, v * 10 + digitVal(s[0], 10))
  else MantBad
}

function parseMantissa(s: seq<char>): Mant
{
  mantAcc(s, false, 0, 0, 0)
}

datatype Exp = ExpOk(v: int) | ExpBad

function expAbs(s: seq<char>, v: int): Exp
  decreases |s|
{
  if |s| == 0 then ExpOk(v)
  else if isDigit(s[0]) then expAbs(s[1..], v * 10 + digitVal(s[0], 10))
  else ExpBad
}

function parseExpDigits(s: seq<char>): Exp
{
  if |s| == 0 then ExpBad
  else if s[0] == '+' || s[0] == '-' then
    match expAbs(s[1..], 0) {
      case ExpBad => ExpBad
      case ExpOk(v) => ExpOk(if s[0] == '-' then -v else v)
    }
  else expAbs(s, 0)
}

function pow10(k: int): real
  decreases k
{
  if k <= 0 then 1.0 else 10.0 * pow10(k - 1)
}

function pow10s(k: int): real
{
  if k >= 0 then pow10(k)
  else if pow10(-k) == 0.0 then 0.0
  else 1.0 / pow10(-k)
}

lemma Pow10Nonzero(k: int)
  ensures pow10(k) != 0.0
{
  if k <= 0 {
    assert pow10(k) == 1.0;
  } else {
    assert pow10(k) == 10.0 * pow10(k - 1);
    Pow10Nonzero(k - 1);
  }
}

function numValue(v: int, frac: int, e: int, neg: bool): NumResult
{
  if e - frac > 308 then NaNNum
  else if e - frac < -323 then Finite(0.0)
  else Finite(if neg then -((v as real) * pow10s(e - frac)) else (v as real) * pow10s(e - frac))
}

datatype ParseNum = ParseOk(v: real) | ParseBad

function parseRadix(t: seq<char>, base: int, neg: bool): NumResult
{
  if |t| == 0 then NaNNum
  else
    match parseBase(t, base) {
      case IntBad => NaNNum
      case IntOk(v, rest) => if |rest| == 0 then Finite(if neg then -(v as real) else v as real) else NaNNum
    }
}

// Splits a numeric text at the first 'e' or 'E': the part before it and the part after it.
datatype EeSplit = NoEe | EeAt(mant: seq<char>, exp: seq<char>)

function splitEe(s: seq<char>): EeSplit
  decreases |s|
{
  if |s| == 0 then NoEe
  else if s[0] == 'e' || s[0] == 'E' then EeAt([], s[1..])
  else
    match splitEe(s[1..]) {
      case NoEe => NoEe
      case EeAt(m, e) => EeAt([s[0]] + m, e)
    }
}

function parseMantResult(t: seq<char>, neg: bool): NumResult
{
  match parseMantissa(t) {
    case MantBad => NaNNum
    case MantOk(v, frac) => numValue(v, frac, 0, neg)
  }
}

function parseExpParts(mant: seq<char>, expStr: seq<char>, neg: bool): NumResult
{
  match parseMantissa(mant) {
    case MantBad => NaNNum
    case MantOk(v, frac) => match parseExpDigits(expStr) {
      case ExpBad => NaNNum
      case ExpOk(e) => numValue(v, frac, e, neg)
    }
  }
}

function parseDecimal(t: seq<char>, neg: bool): NumResult
{
  match splitEe(t) {
    case NoEe => parseMantResult(t, neg)
    case EeAt(mant, exp) => parseExpParts(mant, exp, neg)
  }
}

function parseUnsigned(t: seq<char>, neg: bool): NumResult
{
  if |t| > 1 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X') then parseRadix(t[2..], 16, neg)
  else if |t| > 1 && t[0] == '0' && (t[1] == 'b' || t[1] == 'B') then parseRadix(t[2..], 2, neg)
  else if |t| > 1 && t[0] == '0' && (t[1] == 'o' || t[1] == 'O') then parseRadix(t[2..], 8, neg)
  else parseDecimal(t, neg)
}

function parseSigned(t: seq<char>, neg: bool): NumResult
{
  if |t| == 0 then NaNNum else parseUnsigned(t, neg)
}

function parseSignedText(s: seq<char>): NumResult
  requires |s| > 0
{
  if s[0] == '-' || s[0] == '+' then parseSigned(s[1..], s[0] == '-') else parseUnsigned(s, false)
}

function parseJsNum(s0: seq<char>): NumResult
{
  if |trimWs(s0)| == 0 then Finite(0.0) else parseSignedText(trimWs(s0))
}

// ---------- cell coercion and matching ----------
function toNum(c: Cell): NumResult
{
  match c {
    case Missing => NaNNum
    case NullCell => Finite(0.0)
    case BoolCell(b) => Finite(if b then 1.0 else 0.0)
    case Num(v) => Finite(v)
    case Text(s) => parseJsNum(s)
    case ArrayCell(j, _) => parseJsNum(j)
    case ObjectCell(j, _) => parseJsNum(j)
    case SpecialNum(_) => NaNNum
  }
}

function cellEqual(a: Cell, b: Cell): bool
{
  match a {
    case Missing => match b { case Missing => true case _ => false }
    case NullCell => match b { case NullCell => true case _ => false }
    case Num(v) => match b { case Num(w) => v == w case _ => false }
    case Text(s) => match b { case Text(t) => s == t case _ => false }
    case BoolCell(x) => match b { case BoolCell(y) => x == y case _ => false }
    case ArrayCell(_, _) => false
    case ObjectCell(_, _) => false
    case SpecialNum(k) => match b { case SpecialNum(m) => k == m && k != 0 case _ => false }
  }
}

function tolOf(c: Cell): real
{
  match toNum(c) {
    case Finite(v) => absR(v)
    case NaNNum => 0.0
  }
}

function numericMatch(an: real, bn: real, tol: real): bool
{
  divR(absR(an - bn), max3(absR(an), absR(bn), 1.0)) * 100.0 <= tol
}

predicate fieldMatched(av: Cell, bv: Cell, tol: real)
{
  match toNum(av) {
    case Finite(an) =>
      match toNum(bv) {
        case Finite(bn) => numericMatch(an, bn, tol)
        case NaNNum => cellEqual(av, bv)
      }
    case NaNNum => cellEqual(av, bv)
  }
}

function lookup(entries: seq<Entry>, f: seq<char>): Cell
  decreases |entries|
{
  if |entries| == 0 then Missing
  else if entries[0].field == f then entries[0].value
  else lookup(entries[1..], f)
}

function utiPaired(esA: seq<Entry>, esB: seq<Entry>): bool
{
  match lookup(esA, "uti") {
    case Text(s) => lookup(esB, "uti") == Text(s)
    case _ => false
  }
}

function collectBreaks(fields: seq<seq<char>>, esA: seq<Entry>, esB: seq<Entry>, tol: real): seq<Break>
  decreases |fields|
{
  if |fields| == 0 then []
  else if fieldMatched(lookup(esA, fields[0]), lookup(esB, fields[0]), tol) then
    collectBreaks(fields[1..], esA, esB, tol)
  else
    [Break(fields[0], lookup(esA, fields[0]), lookup(esB, fields[0]))] + collectBreaks(fields[1..], esA, esB, tol)
}

function toChars(s: string): seq<char>
{
  s
}

lemma AbsNonneg(x: real)
  ensures 0.0 <= absR(x)
{
}

lemma Max3AtLeastOne(x: real, y: real)
  ensures 1.0 <= max3(absR(x), absR(y), 1.0)
{
  AbsNonneg(x);
  AbsNonneg(y);
}

lemma TolOfNonneg(c: Cell)
  ensures 0.0 <= tolOf(c)
{
  match toNum(c) {
    case Finite(v) => AbsNonneg(v);
    case NaNNum => assert 0.0 <= 0.0;
  }
}

lemma NumericMatchSelf(x: real, tol: real)
  requires 0.0 <= tol
  ensures numericMatch(x, x, tol)
{
  Max3AtLeastOne(x, x);
}

lemma LookupEmpty(f: seq<char>)
  ensures lookup([], f) == Missing
{
}

lemma LookupFirst(f: seq<char>, v: Cell, rest: seq<Entry>)
  ensures lookup([Entry(f, v)] + rest, f) == v
{
}

lemma CollectBreaksEmpty(esA: seq<Entry>, esB: seq<Entry>, tol: real)
  ensures collectBreaks([], esA, esB, tol) == []
{
}

lemma Pow10Values()
  ensures pow10(3) == 1000.0
  ensures pow10(2) == 100.0
  ensures pow10(1) == 10.0
{
  Pow10Nonzero(3);
}

lemma TrimWsExample()
  ensures trimWs(" 1000 ") == "1000"
  ensures trimWs("	5") == "5"
{
}

lemma AbsRNeg(x: real)
  ensures absR(-x) == absR(x)
{
  AbsNonneg(x);
  AbsNonneg(-x);
}

lemma Max3Sym(a: real, b: real, c: real)
  ensures max3(a, b, c) == max3(b, a, c)
{
}

lemma Max3Same(a: real, b: real)
  ensures max3(a, a, b) == max3(a, b, b)
{
}

lemma Pow10sInv(k: int)
  requires k != 0
  ensures pow10s(k) * pow10s(-k) == 1.0
{
  Pow10Nonzero(k);
  Pow10Nonzero(-k);
}

lemma CoerceDecimalExamples()
  ensures parseJsNum("1000") == Finite(1000.0)
  ensures parseJsNum("") == Finite(0.0)
  ensures parseJsNum("12abc") == NaNNum
  ensures parseJsNum("Infinity") == NaNNum
  ensures parseJsNum(".") == NaNNum
  ensures parseJsNum("1.") == Finite(1.0)
  ensures parseJsNum(".5") == Finite(0.5)
  ensures parseJsNum("-0") == Finite(0.0)
{
}

lemma CoerceTrimmed()
  ensures parseJsNum(" 1000 ") == Finite(1000.0)
  ensures parseJsNum("0x") == NaNNum
{
  TrimWsExample();
}

lemma WitnessRadixAndExponent()
  ensures parseJsNum("0x1f") == Finite(31.0)
  ensures parseJsNum("0b101") == Finite(5.0)
  ensures parseJsNum("0o17") == Finite(15.0)
  ensures parseJsNum("1e-2") == Finite(1.0 / 100.0)
  ensures parseJsNum("1e308").Finite?
{
}

lemma WitnessUnicodeSpace()
  ensures parseJsNum(" ") == Finite(0.0)
  ensures parseJsNum("1000 ") == Finite(1000.0)
  ensures trimWs(" 　﻿") == ""
{
}

method WitnessBreakRules()
{
  var r1 := TwinCompute([], [], ["x"], Num(0.0));
  assert r1.breaks == [];
  var r2 := TwinCompute([Entry("uti", Text("U1"))], [Entry("uti", Text("U1"))], [], NullCell);
  assert r2.uti_paired;
  var r3 := TwinCompute([Entry("a", Num(1.0)), Entry("b", Num(1.0))], [Entry("a", Num(2.0)), Entry("b", Num(2.0))], ["a", "b"], Num(0.0));
  assert |r3.breaks| == 2;
  assert r3.breaks[0].field == "a";
  assert r3.breaks[1].field == "b";
}

method TwinCompute(
  entriesA: seq<Entry>,
  entriesB: seq<Entry>,
  fields: seq<seq<char>>,
  tolerance: Cell
) returns (o: Out)
  // SPEC S1
  ensures o.breaks == collectBreaks(fields, entriesA, entriesB, tolOf(tolerance))
  // SPEC S2
  ensures o.fields_compared == |fields|
  // SPEC S3
  ensures o.uti_paired == utiPaired(entriesA, entriesB)
  // SPEC S4
  ensures o.break_count == |collectBreaks(fields, entriesA, entriesB, tolOf(tolerance))|
  // SPEC S5
  ensures o.reconciled == (o.uti_paired && o.break_count == 0)
{
  var tol := tolOf(tolerance);
  var brs := collectBreaks(fields, entriesA, entriesB, tol);
  var up := utiPaired(entriesA, entriesB);
  o := Out(up && |brs| == 0, up, |fields|, |brs|, brs);
}

method TwinComputeFull(
  entriesA: seq<Entry>,
  entriesB: seq<Entry>,
  fields: seq<seq<char>>,
  tolerance: Cell
) returns (o: Out)
{
  o := TwinCompute(entriesA, entriesB, fields, tolerance);
}

method AssertSpec(entriesA: seq<Entry>,
  entriesB: seq<Entry>,
  fields: seq<seq<char>>,
  tolerance: Cell)
{
  hide *;
  var o := TwinCompute(entriesA, entriesB, fields, tolerance);
  assert o.breaks == collectBreaks(fields, entriesA, entriesB, tolOf(tolerance));
  assert o.fields_compared == |fields|;
  assert o.uti_paired == utiPaired(entriesA, entriesB);
  assert o.break_count == |collectBreaks(fields, entriesA, entriesB, tolOf(tolerance))|;
  assert o.reconciled == (o.uti_paired && o.break_count == 0);
}
