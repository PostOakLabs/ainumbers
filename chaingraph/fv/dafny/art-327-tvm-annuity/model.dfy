// Target: art-327-tvm-annuity
// Exact-rational twin of compute(). Domain: ratePct > -100, integer nper >= 0.
// The kernel's Taylor exp/ln power is modeled only on its exact closed-form
// integer-exponent branch; see SPEC.md. No float types.

datatype SolveFor = SolvePV | SolveFV | SolvePMT
datatype Flag = NperNotPositive | AnnuityFactorZeroCannotSolvePmt
datatype Out = Out(
  solved_for: SolveFor, pv: real, fv: real, pmt: real,
  rate_pct: real, nper: nat, due: bool, annuity_factor: real, flags: seq<Flag>)

function Pow(b: real, n: nat): real
  decreases n
{
  if n == 0 then 1.0 else b * Pow(b, n - 1)
}

lemma PowPos(b: real, n: nat)
  requires b > 0.0
  ensures Pow(b, n) > 0.0
  decreases n
{
  if n > 0 { PowPos(b, n - 1); }
}

function AbsR(v: real): real
{
  if v < 0.0 then -v else v
}

function Round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function Round6(v: real): real
{
  ((v * 1000000.0 + 0.5).Floor as real) / 1000000.0
}

function Growth(rate: real, n: nat): real
  requires rate > -1.0
{
  Pow(1.0 + rate, n)
}

function Disc(rate: real, n: nat): real
  requires rate > -1.0
{
  Pow(1.0 / (1.0 + rate), n)
}

function RawAf(rate: real, n: nat, ty: int): real
  requires rate > -1.0
  requires ty == 0 || ty == 1
{
  if AbsR(rate) < 1.0 / 1000000000000000.0 then (n as real)
  else ((1.0 - Disc(rate, n)) / rate) * (1.0 + rate * (ty as real))
}

function RawPv(fv0: real, pmt0: real, af: real, d: real): real
{
  -(fv0 * d + pmt0 * af)
}

function RawFv(pv0: real, pmt0: real, af: real, g: real): real
{
  -(pv0 * g + pmt0 * (af * g))
}

function RawPmt(pv0: real, fv0: real, af: real, d: real): real
{
  if af == 0.0 then 0.0 else -(pv0 + fv0 * d) / af
}

method TwinCompute(ratePct: real, nper: nat, pv0: real, fv0: real, pmt0: real,
                   ty: int, solve: SolveFor) returns (o: Out)
  requires ratePct > -100.0
  requires ty == 0 || ty == 1
  ensures o.solved_for == solve // R1
  ensures o.due == (ty == 1) // R1
  ensures o.rate_pct == ratePct && o.nper == nper // R2
  ensures o.annuity_factor == Round6(RawAf(ratePct / 100.0, nper, ty)) // R7
  ensures o.pv == (if solve == SolvePV
                   then Round2(RawPv(fv0, pmt0, RawAf(ratePct / 100.0, nper, ty), Disc(ratePct / 100.0, nper)))
                   else Round2(pv0)) // R4
  ensures o.fv == (if solve == SolveFV
                   then Round2(RawFv(pv0, pmt0, RawAf(ratePct / 100.0, nper, ty), Growth(ratePct / 100.0, nper)))
                   else Round2(fv0)) // R4
  ensures o.pmt == (if solve == SolvePMT
                    then Round2(RawPmt(pv0, fv0, RawAf(ratePct / 100.0, nper, ty), Disc(ratePct / 100.0, nper)))
                    else Round2(pmt0)) // R4
  ensures o.flags == (if nper == 0 then [NperNotPositive] else []) +
    (if solve == SolvePMT && RawAf(ratePct / 100.0, nper, ty) == 0.0
     then [AnnuityFactorZeroCannotSolvePmt] else []) // R5,R6
{
  var rate := ratePct / 100.0;
  var af := RawAf(rate, nper, ty);
  var g := Growth(rate, nper);
  var d := Disc(rate, nper);
  var flags: seq<Flag> := if nper == 0 then [NperNotPositive] else [];
  if solve == SolvePMT && af == 0.0 {
    flags := flags + [AnnuityFactorZeroCannotSolvePmt];
  }
  var p := if solve == SolvePV then Round2(RawPv(fv0, pmt0, af, d)) else Round2(pv0);
  var f := if solve == SolveFV then Round2(RawFv(pv0, pmt0, af, g)) else Round2(fv0);
  var m := if solve == SolvePMT then Round2(RawPmt(pv0, fv0, af, d)) else Round2(pmt0);
  o := Out(solve, p, f, m, ratePct, nper, ty == 1, Round6(af), flags);
}

// Consumer: verbatim mirrors of every TwinCompute postcondition.
method TwinPostconditionConsumer(ratePct: real, nper: nat, pv0: real, fv0: real, pmt0: real,
                                 ty: int, solve: SolveFor)
  requires ratePct > -100.0
  requires ty == 0 || ty == 1
{
  var o := TwinCompute(ratePct, nper, pv0, fv0, pmt0, ty, solve);
  assert o.solved_for == solve; // R1
  assert o.due == (ty == 1); // R1
  assert o.rate_pct == ratePct && o.nper == nper; // R2
  assert o.annuity_factor == Round6(RawAf(ratePct / 100.0, nper, ty)); // R7
  assert o.pv == (if solve == SolvePV
                  then Round2(RawPv(fv0, pmt0, RawAf(ratePct / 100.0, nper, ty), Disc(ratePct / 100.0, nper)))
                  else Round2(pv0)); // R4
  assert o.fv == (if solve == SolveFV
                  then Round2(RawFv(pv0, pmt0, RawAf(ratePct / 100.0, nper, ty), Growth(ratePct / 100.0, nper)))
                  else Round2(fv0)); // R4
  assert o.pmt == (if solve == SolvePMT
                   then Round2(RawPmt(pv0, fv0, RawAf(ratePct / 100.0, nper, ty), Disc(ratePct / 100.0, nper)))
                   else Round2(pmt0)); // R4
  assert o.flags == (if nper == 0 then [NperNotPositive] else []) +
    (if solve == SolvePMT && RawAf(ratePct / 100.0, nper, ty) == 0.0
     then [AnnuityFactorZeroCannotSolvePmt] else []); // R5,R6
}

// Additive raw repair, part 435. Each kernel input arrives as a supplied flag
// plus the raw value the driver was given. The defaults, the token check, the
// due flag, the rate threshold and the period clamp are all decided here.

function StrEq(a: seq<char>, b: seq<char>): bool
  decreases |a|
{
  if |a| != |b| then false
  else if |a| == 0 then true
  else a[0] == b[0] && StrEq(a[1..], b[1..])
}

function RatePctOf(hasRate: bool, rawRatePct: real): real
{
  if hasRate && rawRatePct > -100.0 then rawRatePct else 0.0
}

function NperOf(hasNper: bool, rawNper: int): nat
{
  var k := if hasNper then rawNper else 0;
  if k < 0 then 0 else (k as nat)
}

function NumOf(hasValue: bool, rawValue: real): real
{
  if hasValue then rawValue else 0.0
}

function DueOf(hasDue: bool, rawDue: bool): bool
{
  hasDue && rawDue
}

function TypeOf(hasDue: bool, rawDue: bool): int
{
  if DueOf(hasDue, rawDue) then 1 else 0
}

function SolveOf(hasSolve: bool, rawSolve: seq<char>): SolveFor
{
  if hasSolve && (StrEq(rawSolve, "fv") || StrEq(rawSolve, "pmt"))
  then (if StrEq(rawSolve, "fv") then SolveFV else SolvePMT)
  else SolvePV
}

lemma RatePctBridge(hasRate: bool, rawRatePct: real)
  ensures RatePctOf(hasRate, rawRatePct) > -100.0
  ensures RatePctOf(hasRate, rawRatePct) / 100.0 > -1.0
{
}

lemma TypeBridge(hasDue: bool, rawDue: bool)
  ensures TypeOf(hasDue, rawDue) == 0 || TypeOf(hasDue, rawDue) == 1
{
}

method TwinComputeRaw(hasRate: bool, rawRatePct: real,
                      hasNper: bool, rawNper: int,
                      hasPv: bool, rawPv: real,
                      hasFv: bool, rawFv: real,
                      hasPmt: bool, rawPmt: real,
                      hasDue: bool, rawDue: bool,
                      hasSolve: bool, rawSolve: seq<char>) returns (o: Out)
  requires RatePctOf(hasRate, rawRatePct) > -100.0
  requires RatePctOf(hasRate, rawRatePct) / 100.0 > -1.0
  requires TypeOf(hasDue, rawDue) == 0 || TypeOf(hasDue, rawDue) == 1
  // SPEC R1
  ensures o.solved_for == SolveOf(hasSolve, rawSolve)
  // SPEC R1
  ensures o.due == DueOf(hasDue, rawDue)
  // SPEC R2
  ensures o.rate_pct == RatePctOf(hasRate, rawRatePct) && o.nper == NperOf(hasNper, rawNper)
  // SPEC R7
  ensures o.annuity_factor == Round6(RawAf(RatePctOf(hasRate, rawRatePct) / 100.0, NperOf(hasNper, rawNper), TypeOf(hasDue, rawDue)))
  // SPEC R4
  ensures o.pv == (if SolveOf(hasSolve, rawSolve) == SolvePV
                   then Round2(RawPv(NumOf(hasFv, rawFv), NumOf(hasPmt, rawPmt),
                                     RawAf(RatePctOf(hasRate, rawRatePct) / 100.0, NperOf(hasNper, rawNper), TypeOf(hasDue, rawDue)),
                                     Disc(RatePctOf(hasRate, rawRatePct) / 100.0, NperOf(hasNper, rawNper))))
                   else Round2(NumOf(hasPv, rawPv)))
  // SPEC R4
  ensures o.fv == (if SolveOf(hasSolve, rawSolve) == SolveFV
                   then Round2(RawFv(NumOf(hasPv, rawPv), NumOf(hasPmt, rawPmt),
                                     RawAf(RatePctOf(hasRate, rawRatePct) / 100.0, NperOf(hasNper, rawNper), TypeOf(hasDue, rawDue)),
                                     Growth(RatePctOf(hasRate, rawRatePct) / 100.0, NperOf(hasNper, rawNper))))
                   else Round2(NumOf(hasFv, rawFv)))
  // SPEC R4
  ensures o.pmt == (if SolveOf(hasSolve, rawSolve) == SolvePMT
                    then Round2(RawPmt(NumOf(hasPv, rawPv), NumOf(hasFv, rawFv),
                                       RawAf(RatePctOf(hasRate, rawRatePct) / 100.0, NperOf(hasNper, rawNper), TypeOf(hasDue, rawDue)),
                                       Disc(RatePctOf(hasRate, rawRatePct) / 100.0, NperOf(hasNper, rawNper))))
                    else Round2(NumOf(hasPmt, rawPmt)))
  // SPEC R5,R6
  ensures o.flags == (if NperOf(hasNper, rawNper) == 0 then [NperNotPositive] else []) +
    (if SolveOf(hasSolve, rawSolve) == SolvePMT &&
        RawAf(RatePctOf(hasRate, rawRatePct) / 100.0, NperOf(hasNper, rawNper), TypeOf(hasDue, rawDue)) == 0.0
     then [AnnuityFactorZeroCannotSolvePmt] else [])
{
  var rp := RatePctOf(hasRate, rawRatePct);
  var nn := NperOf(hasNper, rawNper);
  var pv := NumOf(hasPv, rawPv);
  var fv := NumOf(hasFv, rawFv);
  var pmt := NumOf(hasPmt, rawPmt);
  var ty := TypeOf(hasDue, rawDue);
  var sv := SolveOf(hasSolve, rawSolve);
  o := TwinCompute(rp, nn, pv, fv, pmt, ty, sv);
}

// Consumer: verbatim mirrors of every TwinComputeRaw postcondition.
method RawPostconditionConsumer(hasRate: bool, rawRatePct: real,
                                hasNper: bool, rawNper: int,
                                hasPv: bool, rawPv: real,
                                hasFv: bool, rawFv: real,
                                hasPmt: bool, rawPmt: real,
                                hasDue: bool, rawDue: bool,
                                hasSolve: bool, rawSolve: seq<char>)
  requires RatePctOf(hasRate, rawRatePct) > -100.0
  requires RatePctOf(hasRate, rawRatePct) / 100.0 > -1.0
  requires TypeOf(hasDue, rawDue) == 0 || TypeOf(hasDue, rawDue) == 1
{
  RatePctBridge(hasRate, rawRatePct);
  TypeBridge(hasDue, rawDue);
  var o := TwinComputeRaw(hasRate, rawRatePct, hasNper, rawNper, hasPv, rawPv,
                          hasFv, rawFv, hasPmt, rawPmt, hasDue, rawDue, hasSolve, rawSolve);
  assert o.solved_for == SolveOf(hasSolve, rawSolve); // SPEC R1
  assert o.due == DueOf(hasDue, rawDue); // SPEC R1
  assert o.rate_pct == RatePctOf(hasRate, rawRatePct) && o.nper == NperOf(hasNper, rawNper); // SPEC R2
  assert o.annuity_factor == Round6(RawAf(RatePctOf(hasRate, rawRatePct) / 100.0, NperOf(hasNper, rawNper), TypeOf(hasDue, rawDue))); // SPEC R7
  assert o.pv == (if SolveOf(hasSolve, rawSolve) == SolvePV
                  then Round2(RawPv(NumOf(hasFv, rawFv), NumOf(hasPmt, rawPmt),
                                    RawAf(RatePctOf(hasRate, rawRatePct) / 100.0, NperOf(hasNper, rawNper), TypeOf(hasDue, rawDue)),
                                    Disc(RatePctOf(hasRate, rawRatePct) / 100.0, NperOf(hasNper, rawNper))))
                  else Round2(NumOf(hasPv, rawPv))); // SPEC R4
  assert o.fv == (if SolveOf(hasSolve, rawSolve) == SolveFV
                  then Round2(RawFv(NumOf(hasPv, rawPv), NumOf(hasPmt, rawPmt),
                                    RawAf(RatePctOf(hasRate, rawRatePct) / 100.0, NperOf(hasNper, rawNper), TypeOf(hasDue, rawDue)),
                                    Growth(RatePctOf(hasRate, rawRatePct) / 100.0, NperOf(hasNper, rawNper))))
                  else Round2(NumOf(hasFv, rawFv))); // SPEC R4
  assert o.pmt == (if SolveOf(hasSolve, rawSolve) == SolvePMT
                   then Round2(RawPmt(NumOf(hasPv, rawPv), NumOf(hasFv, rawFv),
                                      RawAf(RatePctOf(hasRate, rawRatePct) / 100.0, NperOf(hasNper, rawNper), TypeOf(hasDue, rawDue)),
                                      Disc(RatePctOf(hasRate, rawRatePct) / 100.0, NperOf(hasNper, rawNper))))
                   else Round2(NumOf(hasPmt, rawPmt))); // SPEC R4
  assert o.flags == (if NperOf(hasNper, rawNper) == 0 then [NperNotPositive] else []) +
    (if SolveOf(hasSolve, rawSolve) == SolvePMT &&
        RawAf(RatePctOf(hasRate, rawRatePct) / 100.0, NperOf(hasNper, rawNper), TypeOf(hasDue, rawDue)) == 0.0
     then [AnnuityFactorZeroCannotSolvePmt] else []); // SPEC R5,R6
}

method ConcreteRawConsumer()
{
  var a := TwinComputeRaw(true, 6.0, true, 12, true, -1000.0, true, 0.0, true, 100.0,
                          true, false, true, "pv");
  var b := TwinComputeRaw(false, 0.0, false, 0, false, 0.0, false, 0.0, false, 0.0,
                          false, false, false, "");
  var c := TwinComputeRaw(true, 0.0, true, 36, true, 500.0, true, -900.0, true, 0.0,
                          true, true, true, "pmt");
}
