
datatype OptReal = NoReal | SomeReal(v: real)
datatype OptTexts = NoTexts | SomeTexts(v: seq<seq<char>>)
datatype OptText = NoText | SomeText(v: seq<char>)

datatype Ven = Ven(
  isobj: bool,
  name: seq<char>,
  nametext: bool,
  fills: int,
  fillsreal: real,
  fillstext: bool,
  fillsfinite: bool,
  imp: real,
  imptext: bool,
  impfinite: bool
)

const E_VEN: seq<char> := "INVALID_VENUES"
const E_NAME: seq<char> := "INVALID_VENUE_NAME"
const E_FILL: seq<char> := "INVALID_FILLS"
const E_IMP: seq<char> := "INVALID_IMPROVEMENT"

const P_VEN: seq<char> := "venues must be a non-empty array of declared venue records"
const P_NAME: seq<char> := "each venue.venue must be a non-empty string"
const P_FILL: seq<char> := "each venue.fills must be an integer greater than 0"
const P_IMP: seq<char> := "each venue.avg_improvement_bps must be a finite number"
const FAIL_TAIL: seq<char> := "; no evidence pack computed -- correct the named inputs and resubmit. Best-execution monitoring arithmetic over caller-declared synthetic inputs only: not investment advice, not a best-execution determination, and not a regulatory submission. Rounding declaration: emitted numbers are 2dp half-up."

function isSpace(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

function allSpaces(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true else isSpace(s[0]) && allSpaces(s[1..])
}

function nameGood(v: Ven): bool
{
  v.isobj && v.nametext && !allSpaces(v.name)
}

function fillsGood(v: Ven): bool
{
  v.isobj && v.fillstext && v.fillsfinite && v.fills > 0 && (v.fills as real) == v.fillsreal
}

function impGood(v: Ven): bool
{
  v.isobj && v.imptext && v.impfinite
}

function venueErrors(v: Ven): seq<seq<char>>
{
  (if nameGood(v) then [] else [E_NAME]) +
  (if fillsGood(v) then [] else [E_FILL]) +
  (if impGood(v) then [] else [E_IMP])
}

function errorsTail(vs: seq<Ven>): seq<seq<char>>
  decreases |vs|
{
  if |vs| == 0 then [] else venueErrors(vs[0]) + errorsTail(vs[1..])
}

function errorsOf(hasarray: bool, vs: seq<Ven>): seq<seq<char>>
  decreases |vs|
{
  if !hasarray then [E_VEN]
  else if |vs| == 0 then [E_VEN]
  else venueErrors(vs[0]) + errorsTail(vs[1..])
}

function mem(cs: seq<seq<char>>, x: seq<char>): bool
  decreases |cs|
{
  if |cs| == 0 then false else cs[0] == x || mem(cs[1..], x)
}

function dedup(cs: seq<seq<char>>): seq<seq<char>>
  decreases |cs|
{
  if |cs| == 0 then []
  else if mem(dedup(cs[1..]), cs[0]) then dedup(cs[1..])
  else [cs[0]] + dedup(cs[1..])
}

function phraseOf(c: seq<char>): seq<char>
{
  if c == E_VEN then P_VEN
  else if c == E_NAME then P_NAME
  else if c == E_FILL then P_FILL
  else P_IMP
}

function phrasesOf(cs: seq<seq<char>>): seq<char>
  decreases |cs|
{
  if |cs| == 0 then ""
  else phraseOf(cs[0]) + (if |cs| == 1 then "" else "; " + phrasesOf(cs[1..]))
}

function failTrace(cs: seq<seq<char>>): seq<char>
{
  "fail-closed: " + phrasesOf(cs) + FAIL_TAIL
}

function lastPhrase(cs: seq<seq<char>>): seq<char>
{
  if |cs| == 0 then "" else phraseOf(cs[|cs| - 1])
}

function secondLastPhrase(cs: seq<seq<char>>): seq<char>
{
  if |cs| < 2 then "" else phraseOf(cs[|cs| - 2])
}

function prefixCodes(cs: seq<seq<char>>): seq<seq<char>>
{
  if |cs| == 0 then [] else cs[..|cs| - 1]
}

function totalOf(vs: seq<Ven>): int
  decreases |vs|
{
  if |vs| == 0 then 0 else vs[0].fills + totalOf(vs[1..])
}

function productsOf(vs: seq<Ven>): seq<real>
  decreases |vs|
{
  if |vs| == 0 then [] else [(vs[0].fills as real) * vs[0].imp] + productsOf(vs[1..])
}

function sumOf(xs: seq<real>): real
  decreases |xs|
{
  if |xs| == 0 then 0.0 else xs[0] + sumOf(xs[1..])
}

function divR(x: real, d: real): real
{
  if d == 0.0 then 0.0 else x / d
}

function rawOf(vs: seq<Ven>): real
{
  divR(sumOf(productsOf(vs)), totalOf(vs) as real)
}

function round2(x: real): real
{
  var a: real := if x < 0.0 then -x else x;
  var s: real := if x < 0.0 then -1.0 else 1.0;
  s * (((a * 100.0 + 0.5).Floor) as real) / 100.0
}

function negOf(vs: seq<Ven>): seq<seq<char>>
  decreases |vs|
{
  if |vs| == 0 then [] else (if vs[0].imp < 0.0 then [vs[0].name] else []) + negOf(vs[1..])
}

function verdictForNeg(ns: seq<seq<char>>): seq<char>
{
  if |ns| == 0 then "WITHIN_POLICY" else "REVIEW_ITEM_FLAGGED"
}

function verdictOf(vs: seq<Ven>): seq<char>
{
  verdictForNeg(negOf(vs))
}

const DIGITS: seq<char> := "0123456789"

function digit(n: nat): char
  requires n < 10
{
  DIGITS[n]
}

function digits(n: nat): seq<char>
  decreases n
{
  if n < 10 then [digit(n)] else digits(n / 10) + [digit(n % 10)]
}

function digitsI(n: int): seq<char>
{
  if n < 0 then ['-'] + digits((-n) as nat) else digits(n as nat)
}

function frac6(k: nat, v: nat): seq<char>
  decreases k
{
  if k == 0 then "" else frac6(k - 1, v / 10) + [digit(v % 10)]
}

function stripZeros(s: seq<char>): seq<char>
  requires |s| > 0
  decreases |s|
{
  if |s| > 1 && s[|s| - 1] == '0' then stripZeros(s[..|s| - 1]) else s
}

function fmtScaled(n: nat): seq<char>
{
  var q: nat := n / 1000000;
  var r: nat := n % 1000000;
  if r == 0 then digits(q) else digits(q) + "." + stripZeros(frac6(6, r))
}

function fmtReal(x: real): seq<char>
{
  var a: real := if x < 0.0 then -x else x;
  var n: nat := (a * 1000000.0).Floor;
  var body: seq<char> := fmtScaled(n);
  if x < 0.0 then ['-'] + body else body
}

function termOf(v: Ven): seq<char>
{
  digitsI(v.fills) + "*" + fmtReal(v.imp)
}

function termsOf(vs: seq<Ven>): seq<char>
  decreases |vs|
{
  if |vs| == 0 then ""
  else termOf(vs[0]) + (if |vs| == 1 then "" else " + " + termsOf(vs[1..]))
}

function renderTerm(acc: seq<char>, p: real): seq<char>
{
  if |acc| == 0 then fmtReal(p)
  else if p < 0.0 then acc + fmtReal(p)
  else acc + "+" + fmtReal(p)
}

function productsText(xs: seq<real>): seq<char>
  decreases |xs|
{
  if |xs| == 0 then ""
  else renderTerm(productsText(xs[..|xs| - 1]), xs[|xs| - 1])
}

function okTrace(vs: seq<Ven>, total: int, weighted: real): seq<char>
{
  var t: seq<char> := digitsI(total);
  "(" + termsOf(vs) + ")/" + t + " = (" + productsText(productsOf(vs)) + ")/" + t + " = " + fmtReal(weighted)
}

datatype Out = Out(
  weighted: real,
  weightedOpt: OptReal,
  negativeVenues: OptTexts,
  trace: seq<char>,
  overall: OptText,
  failed: bool,
  codes: seq<seq<char>>,
  total: int,
  raw: real
)

lemma DivSelf(x: real)
  requires x > 0.0
  ensures divR(x, x) == 1.0
{
}

lemma FloorNonNeg(a: real)
  requires 0.0 <= a
  ensures 0 <= (a * 1000000.0).Floor
{
}

lemma OkTraceNonEmpty(vs: seq<Ven>, total: int, weighted: real)
  ensures okTrace(vs, total, weighted) != ""
{
}

lemma VerdictOfEq(vs: seq<Ven>)
  ensures verdictOf(vs) == verdictForNeg(negOf(vs))
{
}

lemma PairErrors()
  ensures errorsOf(true, [Ven(true, "V1", true, 60, 60.0, true, true, 2.1, true, true),
                           Ven(true, "V2", true, 40, 40.0, true, true, -0.4, true, true)]) == []
{
  assert allSpaces("V1") == false;
  assert allSpaces("V2") == false;
  assert nameGood(Ven(true, "V1", true, 60, 60.0, true, true, 2.1, true, true));
  assert nameGood(Ven(true, "V2", true, 40, 40.0, true, true, -0.4, true, true));
  assert fillsGood(Ven(true, "V1", true, 60, 60.0, true, true, 2.1, true, true));
  assert fillsGood(Ven(true, "V2", true, 40, 40.0, true, true, -0.4, true, true));
  assert impGood(Ven(true, "V1", true, 60, 60.0, true, true, 2.1, true, true));
  assert impGood(Ven(true, "V2", true, 40, 40.0, true, true, -0.4, true, true));
  assert errorsOf(true, [Ven(true, "V2", true, 40, 40.0, true, true, -0.4, true, true)]) == [];
}

lemma PairTotal()
  ensures totalOf([Ven(true, "V1", true, 60, 60.0, true, true, 2.1, true, true),
                   Ven(true, "V2", true, 40, 40.0, true, true, -0.4, true, true)]) == 100
{
}

lemma PairNegatives()
  ensures negOf([Ven(true, "V1", true, 60, 60.0, true, true, 2.1, true, true),
                 Ven(true, "V2", true, 40, 40.0, true, true, -0.4, true, true)]) == ["V2"]
{
}

lemma PhraseLenAtLeast(c: seq<char>)
  ensures |phraseOf(c)| >= 43
{
  if c == E_VEN { assert phraseOf(c) == P_VEN; }
  else if c == E_NAME { assert phraseOf(c) == P_NAME; }
  else if c == E_FILL { assert phraseOf(c) == P_FILL; }
  else { assert phraseOf(c) == P_IMP; }
}

lemma PhraseLenAtMost(c: seq<char>)
  ensures |phraseOf(c)| <= 58
{
  if c == E_VEN { assert phraseOf(c) == P_VEN; }
  else if c == E_NAME { assert phraseOf(c) == P_NAME; }
  else if c == E_FILL { assert phraseOf(c) == P_FILL; }
  else { assert phraseOf(c) == P_IMP; }
}

lemma PhrasesMinLen(cs: seq<seq<char>>)
  ensures |phrasesOf(cs)| >= 43 * |cs|
  decreases |cs|
{
  if |cs| != 0 {
    PhraseLenAtLeast(cs[0]);
    if |cs| > 1 { PhrasesMinLen(cs[1..]); }
  }
}

lemma PhrasesMaxLen(cs: seq<seq<char>>)
  ensures |phrasesOf(cs)| <= 60 * |cs|
  decreases |cs|
{
  if |cs| != 0 {
    PhraseLenAtMost(cs[0]);
    if |cs| > 1 { PhrasesMaxLen(cs[1..]); }
  }
}

lemma PhrasesLastLen(cs: seq<seq<char>>)
  requires |cs| > 0
  ensures |phrasesOf(cs)| >= |lastPhrase(cs)|
  decreases |cs|
{
  if |cs| > 1 {
    PhrasesLastLen(cs[1..]);
    assert lastPhrase(cs[1..]) == lastPhrase(cs);
  }
}

lemma PhrasesLastTwoLen(cs: seq<seq<char>>)
  ensures |cs| >= 2 ==> |phrasesOf(cs)| >= |secondLastPhrase(cs)| + 2 + |lastPhrase(cs)|
  decreases |cs|
{
  if |cs| >= 2 {
    if |cs| == 2 {
      assert cs[1..] == [cs[1]];
      assert phrasesOf(cs) == phraseOf(cs[0]) + "; " + phrasesOf(cs[1..]);
      assert phrasesOf(cs[1..]) == phraseOf(cs[1]) + "";
      assert secondLastPhrase(cs) == phraseOf(cs[0]);
      assert lastPhrase(cs) == phraseOf(cs[1]);
    } else {
      PhrasesLastTwoLen(cs[1..]);
      assert secondLastPhrase(cs[1..]) == secondLastPhrase(cs);
      assert lastPhrase(cs[1..]) == lastPhrase(cs);
    }
  }
}

lemma PhrasesAppendLower(cs: seq<seq<char>>)
  requires |cs| > 0
  ensures |phrasesOf(cs)| >= |phrasesOf(prefixCodes(cs))| + 43
  decreases |cs|
{
  if |cs| == 1 {
    assert prefixCodes(cs) == [];
    assert phrasesOf(cs) == phraseOf(cs[0]) + "";
    PhraseLenAtLeast(cs[0]);
  } else if |cs| == 2 {
    assert prefixCodes(cs) == [cs[0]];
    assert phrasesOf(cs) == phraseOf(cs[0]) + "; " + phrasesOf(cs[1..]);
    assert phrasesOf(cs[1..]) == phraseOf(cs[1]) + "";
    assert phrasesOf(prefixCodes(cs)) == phraseOf(cs[0]) + "";
    PhraseLenAtLeast(cs[1]);
  } else {
    PhrasesAppendLower(cs[1..]);
    assert prefixCodes(cs) == [cs[0]] + prefixCodes(cs[1..]);
    assert phrasesOf(cs) == phraseOf(cs[0]) + "; " + phrasesOf(cs[1..]);
    assert phrasesOf(prefixCodes(cs)) == phraseOf(cs[0]) + "; " + phrasesOf(prefixCodes(cs[1..]));
  }
}

lemma PhrasesAppendUpper(cs: seq<seq<char>>)
  requires |cs| > 0
  ensures |phrasesOf(cs)| <= |phrasesOf(prefixCodes(cs))| + 60
  decreases |cs|
{
  if |cs| == 1 {
    assert prefixCodes(cs) == [];
    assert phrasesOf(cs) == phraseOf(cs[0]) + "";
    PhraseLenAtMost(cs[0]);
  } else if |cs| == 2 {
    assert prefixCodes(cs) == [cs[0]];
    assert phrasesOf(cs) == phraseOf(cs[0]) + "; " + phrasesOf(cs[1..]);
    assert phrasesOf(cs[1..]) == phraseOf(cs[1]) + "";
    assert phrasesOf(prefixCodes(cs)) == phraseOf(cs[0]) + "";
    PhraseLenAtMost(cs[1]);
  } else {
    PhrasesAppendUpper(cs[1..]);
    assert prefixCodes(cs) == [cs[0]] + prefixCodes(cs[1..]);
    assert phrasesOf(cs) == phraseOf(cs[0]) + "; " + phrasesOf(cs[1..]);
    assert phrasesOf(prefixCodes(cs)) == phraseOf(cs[0]) + "; " + phrasesOf(prefixCodes(cs[1..]));
  }
}

method TwinCompute(
  codes: seq<seq<char>>,
  total: int,
  raw: real,
  weighted: real,
  negatives: seq<seq<char>>,
  verdict: seq<char>,
  trc: seq<char>
) returns (o: Out)
  requires codes == [] ==> trc != ""
  requires codes != [] ==> trc == failTrace(codes)
  requires verdict == verdictForNeg(negatives)
  // SPEC S1
  ensures o.codes == codes
  // SPEC S2
  ensures o.failed == (codes != [])
  // SPEC S3
  ensures o.total == total
  // SPEC S4
  ensures o.raw == (if codes == [] then raw else 0.0)
  // SPEC S5
  ensures o.weighted == (if codes == [] then weighted else 0.0)
  // SPEC S6
  ensures o.weightedOpt == (if codes == [] then SomeReal(weighted) else NoReal)
  // SPEC S7
  ensures o.negativeVenues == (if codes == [] then SomeTexts(negatives) else NoTexts)
  // SPEC S8
  ensures o.overall == (if codes == [] then SomeText(verdict) else NoText)
  // SPEC S9
  ensures o.trace == trc
  // SPEC S10
  ensures o.failed ==> (trc == failTrace(codes) && o.weightedOpt == NoReal)
  // SPEC S11
  ensures !o.failed ==> (trc != "" && o.negativeVenues == SomeTexts(negatives))
  // SPEC S12
  ensures (!o.failed && |negatives| == 0) ==> verdict == "WITHIN_POLICY"
  // SPEC S13
  ensures (!o.failed && |negatives| > 0) ==> verdict == "REVIEW_ITEM_FLAGGED"
  // SPEC S14
  ensures o.failed ==> |o.trace| >= |failTrace([])| + 43 * |o.codes|
  // SPEC S15
  ensures o.failed ==> |o.trace| <= |failTrace([])| + 60 * |o.codes|
  // SPEC S16
  ensures o.failed ==> |o.trace| >= |failTrace([])| + |lastPhrase(o.codes)|
  // SPEC S17
  ensures o.failed && |o.codes| >= 2 ==> |o.trace| >= |failTrace([])| + |secondLastPhrase(o.codes)| + 2 + |lastPhrase(o.codes)|
  // SPEC S18
  ensures o.failed ==> |o.trace| <= |failTrace(prefixCodes(o.codes))| + 60
  // SPEC S19
  ensures o.failed ==> |o.trace| >= |failTrace(prefixCodes(o.codes))| + 43
{
  var d: seq<seq<char>> := codes;
  var bad: bool := d != [];
  var w: real := if bad then 0.0 else weighted;
  var r: real := if bad then 0.0 else raw;
  var wo: OptReal := if bad then NoReal else SomeReal(weighted);
  var nv: OptTexts := if bad then NoTexts else SomeTexts(negatives);
  var ov: OptText := if bad then NoText else SomeText(verdict);
  o := Out(w, wo, nv, trc, ov, bad, d, total, r);
  if bad {
    PhrasesMinLen(codes);
    PhrasesMaxLen(codes);
    PhrasesLastLen(codes);
    PhrasesLastTwoLen(codes);
    PhrasesAppendLower(codes);
    PhrasesAppendUpper(codes);
  }
}

method TwinComputeFull(hasarray: bool, vs: seq<Ven>) returns (o: Out)
  ensures o.codes == dedup(errorsOf(hasarray, vs))
  ensures o.failed == (dedup(errorsOf(hasarray, vs)) != [])
  ensures o.total == totalOf(vs)
  ensures o.negativeVenues == (if dedup(errorsOf(hasarray, vs)) == [] then SomeTexts(negOf(vs)) else NoTexts)
  ensures o.overall == (if dedup(errorsOf(hasarray, vs)) == [] then SomeText(verdictOf(vs)) else NoText)
{
  o := TwinCompute(dedup(errorsOf(hasarray, vs)), totalOf(vs), rawOf(vs), round2(rawOf(vs)), negOf(vs), verdictOf(vs), if dedup(errorsOf(hasarray, vs)) == [] then okTrace(vs, totalOf(vs), round2(rawOf(vs))) else failTrace(dedup(errorsOf(hasarray, vs))));
}

method AssertSpec(
  codes: seq<seq<char>>,
  total: int,
  raw: real,
  weighted: real,
  negatives: seq<seq<char>>,
  verdict: seq<char>,
  trc: seq<char>
)
  requires codes == [] ==> trc != ""
  requires codes != [] ==> trc == failTrace(codes)
  requires verdict == verdictForNeg(negatives)
{
  var o := TwinCompute(codes, total, raw, weighted, negatives, verdict, trc);
  assert o.codes == codes;
  assert o.failed == (codes != []);
  assert o.total == total;
  assert o.raw == (if codes == [] then raw else 0.0);
  assert o.weighted == (if codes == [] then weighted else 0.0);
  assert o.weightedOpt == (if codes == [] then SomeReal(weighted) else NoReal);
  assert o.negativeVenues == (if codes == [] then SomeTexts(negatives) else NoTexts);
  assert o.overall == (if codes == [] then SomeText(verdict) else NoText);
  assert o.trace == trc;
  assert o.failed ==> (trc == failTrace(codes) && o.weightedOpt == NoReal);
  assert !o.failed ==> (trc != "" && o.negativeVenues == SomeTexts(negatives));
  assert (!o.failed && |negatives| == 0) ==> verdict == "WITHIN_POLICY";
  assert (!o.failed && |negatives| > 0) ==> verdict == "REVIEW_ITEM_FLAGGED";
  assert o.failed ==> |o.trace| >= |failTrace([])| + 43 * |o.codes|;
  assert o.failed ==> |o.trace| <= |failTrace([])| + 60 * |o.codes|;
  assert o.failed ==> |o.trace| >= |failTrace([])| + |lastPhrase(o.codes)|;
  assert o.failed && |o.codes| >= 2 ==> |o.trace| >= |failTrace([])| + |secondLastPhrase(o.codes)| + 2 + |lastPhrase(o.codes)|;
  assert o.failed ==> |o.trace| <= |failTrace(prefixCodes(o.codes))| + 60;
  assert o.failed ==> |o.trace| >= |failTrace(prefixCodes(o.codes))| + 43;
}

method Witness()
{
  var v0 := Ven(true, "V1", true, 60, 60.0, true, true, 2.1, true, true);
  var v1 := Ven(true, "V2", true, 40, 40.0, true, true, -0.4, true, true);
  var vs := [v0, v1];
  var o := TwinComputeFull(true, vs);
  PairErrors();
  PairTotal();
  PairNegatives();
  assert o.codes == [];
  assert o.total == 100;
  assert o.negativeVenues == SomeTexts(["V2"]);
  assert o.overall == SomeText("REVIEW_ITEM_FLAGGED");
  assert round2(1.1) == 1.1;
}
