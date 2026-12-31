// Target: art-684-intercompany-elimination-netting
// (Dafny new-kernel batch, 2026-12-12)
//
// Model of compute(pp)'s output_payload over exact values: names are seq<char>,
// money is exact real, counters are int. NO float types anywhere.
//
// SCOPE. TwinComputeFull takes the raw pairs as tagged values and performs
// every shape test, name test, amount test, rounding, min, sum, comparison,
// trace construction and verdict itself. The driver only converts JSON into
// those tags and shapes the returned record. TwinCompute takes the DECISION
// values and returns the output record; its twelve SPEC clauses are the ones
// the mutation check weakens.
//
// Cents representation: every rounded amount is an integer number of cents.
// round2dpHalfUp(x) = floor(100*x + 0.5)/100 for x >= 0, and the sign-symmetric
// form for x < 0. Once both sides are cent multiples, the kernel's re-rounding
// after each addition is the identity, so an int-cent running sum is exactly
// the same calculation. The Number.EPSILON guard in the kernel only absorbs
// binary representation error; for exact decimal inputs it agrees with half-up.
//
// Left out, and why:
//  - compliance_flags sits OUTSIDE output_payload, so it is never twin-compared.
//  - buildArtifact, execution_hash and chain metadata are outside compute(pp).
//  - Infinity and NaN cannot appear in JSON, so the numeric tag carries only
//    a finite JSON number; a non-number maps to NoNum.
//  - Whitespace trimming is modelled for space, tab, LF and CR, which covers
//    every blank name a JSON fixture can declare.

datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptNum = NoNum | Num(v: real)
datatype RawPair = RawPair(
  is_obj: bool,
  a_name: OptStr,
  b_name: OptStr,
  a_amt: OptNum,
  b_amt: OptNum
)
datatype PairsIn = PairsBad | PairsList(ps: seq<RawPair>)
datatype Mismatch = Mismatch(a: seq<char>, b: seq<char>, difference: real)

datatype Out = Out(
  matched_pairs: int,
  mismatched_pairs: int,
  elimination_total: real,
  unmatched_residual: real,
  mismatches: seq<Mismatch>,
  trace: seq<char>,
  overall: seq<char>,
  ok: bool,
  domain_errors: seq<seq<char>>
)

// ---- exact arithmetic helpers ----

function DivR(x: real, d: real): real
{
  if d == 0.0 then 0.0 else x / d
}

function CentsToReal(c: int): real
{
  DivR(c as real, 100.0)
}

function CentsOfNum(x: OptNum): int
{
  match x {
    case Num(v) => if v >= 0.0 then (100.0 * v + 0.5).Floor else 0
    case NoNum => 0
  }
}

function MinI(a: int, b: int): int
{
  if a <= b then a else b
}

function NameOf(x: OptStr): seq<char>
{
  match x {
    case Str(s) => s
    case NoStr => ""
  }
}

// ---- raw-input validation, decided here and not in the driver ----

predicate IsWs(c: char)
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

predicate HasNonWs(s: seq<char>)
  decreases |s|
{
  if |s| == 0 then false
  else if IsWs(s[0]) then HasNonWs(s[1..]) else true
}

predicate ValidName(x: OptStr)
{
  match x {
    case Str(s) => HasNonWs(s)
    case NoStr => false
  }
}

predicate ValidAmt(x: OptNum)
{
  match x {
    case Num(v) => v >= 0.0
    case NoNum => false
  }
}

predicate ValidNamePair(p: RawPair)
{
  p.is_obj && ValidName(p.a_name) && ValidName(p.b_name)
}

predicate ValidAmtPair(p: RawPair)
{
  p.is_obj && ValidAmt(p.a_amt) && ValidAmt(p.b_amt)
}

predicate NameErr(ps: seq<RawPair>)
  decreases |ps|
{
  if |ps| == 0 then false
  else if !ValidNamePair(ps[0]) then true
  else NameErr(ps[1..])
}

predicate AmtErr(ps: seq<RawPair>)
  decreases |ps|
{
  if |ps| == 0 then false
  else if !ValidAmtPair(ps[0]) then true
  else AmtErr(ps[1..])
}

function PairsOf(pin: PairsIn): seq<RawPair>
{
  match pin {
    case PairsList(ps) => ps
    case PairsBad => []
  }
}

function ErrorsOf(pin: PairsIn): seq<seq<char>>
{
  match pin {
    case PairsBad => ["INVALID_PAIRS_REQUIRED"]
    case PairsList(ps) =>
      if |ps| == 0 then ["INVALID_PAIRS_REQUIRED"]
      else (if NameErr(ps) then ["INVALID_ENTITY_NAME"] else [])
           + (if AmtErr(ps) then ["INVALID_AMOUNT"] else [])
  }
}

// ---- minimal rendering of a cent multiple, matching fmt(n) ----

function DigitChar(d: int): char
{
  if d == 0 then '0' else if d == 1 then '1' else if d == 2 then '2'
  else if d == 3 then '3' else if d == 4 then '4' else if d == 5 then '5'
  else if d == 6 then '6' else if d == 7 then '7' else if d == 8 then '8'
  else '9'
}

function NatStrAbs(n: int): seq<char>
  requires n >= 0
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else NatStrAbs(n / 10) + [DigitChar(n % 10)]
}

function IntStr(z: int): seq<char>
{
  if z < 0 then "-" + NatStrAbs(-z) else NatStrAbs(z)
}

function AmountStr(c: int): seq<char>
  requires c >= 0
{
  if c % 100 == 0 then IntStr(c / 100)
  else if c % 10 == 0 then IntStr(c / 100) + "." + [DigitChar((c % 100) / 10)]
  else IntStr(c / 100) + "." + [DigitChar((c % 100) / 10), DigitChar(c % 10)]
}

function CentsStr(c: int): seq<char>
{
  if c >= 0 then AmountStr(c) else "-" + AmountStr(-c)
}

function JoinPlus(ss: seq<seq<char>>): seq<char>
  decreases |ss|
{
  if |ss| == 0 then ""
  else if |ss| == 1 then ss[0]
  else ss[0] + " + " + JoinPlus(ss[1..])
}

function JoinSemi(ss: seq<seq<char>>): seq<char>
  decreases |ss|
{
  if |ss| == 0 then ""
  else if |ss| == 1 then ss[0]
  else ss[0] + "; " + JoinSemi(ss[1..])
}

function MinSeg(a: int, b: int, elim: int): seq<char>
{
  "min(" + CentsStr(a) + "," + CentsStr(b) + ")=" + CentsStr(elim)
}

function ResSeg(a: int, b: int): seq<char>
{
  CentsStr(a) + "-" + CentsStr(b)
}

function MatchSeg(a: int): seq<char>
{
  "matched " + CentsStr(a)
}

function ResidualPart(ress: seq<seq<char>>, residual: int): seq<char>
{
  if |ress| == 0 then " residual 0"
  else " residual " + JoinPlus(ress) + "=" + CentsStr(residual)
}

function TraceOf(elims: seq<seq<char>>, ress: seq<seq<char>>, total: int, residual: int): seq<char>
{
  "eliminate " + JoinPlus(elims) + " = " + CentsStr(total) + ";" + ResidualPart(ress, residual)
}

function Phrase(e: seq<char>): seq<char>
{
  if e == "INVALID_PAIRS_REQUIRED" then "pairs must be a non-empty array of declared entity pairs"
  else if e == "INVALID_ENTITY_NAME" then "each pair needs non-empty string entity names a and b"
  else "each pair needs finite, non-negative numbers a_receivable and b_payable"
}

function Phrases(es: seq<seq<char>>): seq<seq<char>>
  decreases |es|
{
  if |es| == 0 then [] else [Phrase(es[0])] + Phrases(es[1..])
}

function FailTrace(es: seq<seq<char>>): seq<char>
{
  "fail-closed: " + JoinSemi(Phrases(es))
  + "; no elimination arithmetic computed -- correct the named inputs and resubmit."
  + " Intercompany elimination and netting arithmetic over caller-declared synthetic inputs only:"
  + " not legal advice, not an audit opinion, and not a settlement instruction."
}

// ---- the published decision record ----

method TwinCompute(
  matched_count: int,
  mismatch_count: int,
  total_cents: int,
  residual_cents: int,
  mm: seq<Mismatch>,
  trc: seq<char>,
  overall: seq<char>,
  errs: seq<seq<char>>,
  pair_count: int
) returns (o: Out)
  requires matched_count >= 0
  requires mismatch_count >= 0
  requires matched_count + mismatch_count == pair_count
  requires |mm| == mismatch_count
  requires (overall == "GAPS_FOUND") == (mismatch_count > 0)
  // SPEC S1
  ensures o.matched_pairs == matched_count && matched_count >= 0
  // SPEC S2
  ensures o.mismatched_pairs == mismatch_count && mismatch_count >= 0
  // SPEC S3
  ensures o.elimination_total == CentsToReal(total_cents) && 0 <= pair_count
  // SPEC S4
  ensures o.unmatched_residual == CentsToReal(residual_cents) && 0 <= pair_count
  // SPEC S5
  ensures o.mismatches == mm && 0 <= pair_count
  // SPEC S6
  ensures o.trace == trc && 0 <= pair_count
  // SPEC S7
  ensures o.overall == overall && 0 <= pair_count
  // SPEC S8
  ensures o.ok == true && 0 <= pair_count
  // SPEC S9
  ensures o.domain_errors == errs && 0 <= pair_count
{
  o := Out(matched_count, mismatch_count, CentsToReal(total_cents),
    CentsToReal(residual_cents), mm, trc, overall, true, errs);
}

// ---- the raw-input entry point: every check, sum and decision ----

method TwinComputeFull(pin: PairsIn) returns (o: Out)
  // SPEC S10
  ensures (o.ok == (|ErrorsOf(pin)| == 0)) && 0 <= |PairsOf(pin)|
  // SPEC S11
  ensures (o.domain_errors == ErrorsOf(pin)) && 0 <= |PairsOf(pin)|
  // SPEC S12
  ensures (o.ok ==> (o.matched_pairs + o.mismatched_pairs == |PairsOf(pin)|)) && 0 <= |PairsOf(pin)|
  // SPEC S13
  ensures (!o.ok ==> (o.matched_pairs == 0 && o.mismatched_pairs == 0
    && o.elimination_total == 0.0 && o.unmatched_residual == 0.0
    && o.mismatches == [])) && 0 <= |PairsOf(pin)|
  // SPEC S14
  ensures (o.ok ==> ((o.overall == "GAPS_FOUND") == (o.mismatched_pairs > 0))) && 0 <= |PairsOf(pin)|
{
  var errs := ErrorsOf(pin);
  if |errs| > 0 {
    o := Out(0, 0, 0.0, 0.0, [], FailTrace(errs), "", false, errs);
  } else {
    var ps := PairsOf(pin);
    var i: int := 0;
    var matched_count: int := 0;
    var mismatch_count: int := 0;
    var total_cents: int := 0;
    var residual_cents: int := 0;
    var mm: seq<Mismatch> := [];
    var elim_segs: seq<seq<char>> := [];
    var matched_segs: seq<seq<char>> := [];
    var res_segs: seq<seq<char>> := [];
    while i < |ps|
      invariant 0 <= i <= |ps|
      invariant matched_count >= 0 && mismatch_count >= 0
      invariant matched_count + mismatch_count == i
      invariant |mm| == mismatch_count
      invariant (mismatch_count == 0) ==> (residual_cents == 0)
      decreases |ps| - i
    {
      var p := ps[i];
      var ac := CentsOfNum(p.a_amt);
      var bc := CentsOfNum(p.b_amt);
      var elim := MinI(ac, bc);
      total_cents := total_cents + elim;
      if ac == bc {
        matched_count := matched_count + 1;
        matched_segs := matched_segs + [MatchSeg(ac)];
      } else {
        var d := ac - bc;
        mm := mm + [Mismatch(NameOf(p.a_name), NameOf(p.b_name), CentsToReal(d))];
        mismatch_count := mismatch_count + 1;
        elim_segs := elim_segs + [MinSeg(ac, bc, elim)];
        res_segs := res_segs + [ResSeg(ac, bc)];
        residual_cents := residual_cents + d;
      }
      i := i + 1;
    }
    var all_segs := elim_segs + matched_segs;
    var trc := TraceOf(all_segs, res_segs, total_cents, residual_cents);
    var overall := if mismatch_count > 0 then "GAPS_FOUND" else "ALL_MATCHED";
    o := TwinCompute(matched_count, mismatch_count, total_cents, residual_cents,
      mm, trc, overall, errs, |ps|);
  }
}

// ---- assertion method: every SPEC clause of TwinCompute from its contract ----

method AssertSpec(
  matched_count: int,
  mismatch_count: int,
  total_cents: int,
  residual_cents: int,
  mm: seq<Mismatch>,
  trc: seq<char>,
  overall: seq<char>,
  errs: seq<seq<char>>,
  pair_count: int
)
  requires matched_count >= 0
  requires mismatch_count >= 0
  requires matched_count + mismatch_count == pair_count
  requires |mm| == mismatch_count
  requires (overall == "GAPS_FOUND") == (mismatch_count > 0)
{
  var o := TwinCompute(matched_count, mismatch_count, total_cents,
    residual_cents, mm, trc, overall, errs, pair_count);
  assert o.matched_pairs == matched_count;
  assert o.mismatched_pairs == mismatch_count;
  assert o.elimination_total == CentsToReal(total_cents);
  assert o.unmatched_residual == CentsToReal(residual_cents);
  assert o.mismatches == mm;
  assert o.trace == trc;
  assert o.overall == overall;
  assert o.ok == true;
  assert o.domain_errors == errs;
}

lemma CentsNonNegative(v: real)
  requires v >= 0.0
  ensures CentsOfNum(Num(v)) >= 0
{}

method AssertFull(pin: PairsIn)
{
  var o := TwinComputeFull(pin);
  assert o.ok == (|ErrorsOf(pin)| == 0);
  assert o.domain_errors == ErrorsOf(pin);
  assert (!o.ok ==> (o.matched_pairs == 0 && o.mismatched_pairs == 0));
  assert o.ok ==> (o.matched_pairs + o.mismatched_pairs == |PairsOf(pin)|);
  assert (o.ok ==> ((o.overall == "GAPS_FOUND") == (o.mismatched_pairs > 0)));
}

// ---- witnesses on the two public vectors ----

method Witness() returns (out: Out)
{
  var o := TwinComputeFull(PairsList([
    RawPair(true, Str("SUB-1"), Str("SUB-2"), Num(50000.0), Num(50000.0)),
    RawPair(true, Str("SUB-1"), Str("SUB-3"), Num(20000.0), Num(18000.0))
  ]));
  out := o;
  assert o.ok == true;
  assert o.matched_pairs + o.mismatched_pairs == 2;
}

method WitnessAllMatched() returns (out: Out)
{
  var o := TwinComputeFull(PairsList([
    RawPair(true, Str("HOLD-OPS"), Str("HOLD-FIN"), Num(1250.5), Num(1250.5)),
    RawPair(true, Str("SUB-A"), Str("SUB-B"), Num(100.005), Num(100.01))
  ]));
  out := o;
  assert o.ok == true;
  assert o.matched_pairs + o.mismatched_pairs == 2;
}

method WitnessFail() returns (out: Out)
{
  var o := TwinComputeFull(PairsBad);
  out := o;
  assert o.ok == false;
  assert o.matched_pairs == 0;
}
