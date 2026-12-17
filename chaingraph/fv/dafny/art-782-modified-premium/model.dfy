// Target: art-782-modified-premium
// Mechanical proof model; no human wrote the spec.
// Model of compute(pp) over exact values. Money and the mod are reals.
// NO float types anywhere. All decisions live in pure functions, and
// TwinComputeFull performs the finite, negative, nonpositive and rounding
// decisions itself on the raw converted inputs before assembling the payload.
// Mechanical proof model; no human wrote the spec.
//
// INPUT DOMAIN. Each raw JSON number is converted to MaybeReal: a finite
// number becomes RealVal(rat(v)), anything else becomes NoReal. That is
// conversion of JSON into the input type, not a decision. The finite test,
// the sign tests, the priority of the three flags, the product, the
// cents-first half-up rounding and the gate label are all decided here.

datatype MaybeReal = NoReal | RealVal(v: real)
datatype OptInt = NoInt | IntVal(n: int)

const REG_BASIS: seq<char> := "NCCI Basic Manual premium algorithm as published by the Indiana Compensation Rating Bureau (Premium Algorithms): add to manual premium all premium items subject to experience rating to get total subject premium, then apply the experience modification to arrive at the modified premium; premiums shown to the nearest dollar, a remainder of $0.50 or more rounded to the next higher dollar (WCRB Wisconsin Workers Compensation and Employers Liability Basic Manual, Whole Dollars - Premiums)."
const NOTE: seq<char> := "Subject premium composition is the caller's responsibility -- this kernel does not compute manual premium from payrolls and rates, and never vendors or reproduces NCCI or state rate tables. Out of scope: premium discount, expense constant, terrorism/catastrophe surcharges, state taxes, schedule rating and assigned-risk surcharge. The NCCI algorithm does not apply in the monopolistic state funds (Ohio, North Dakota, Washington, Wyoming) or the Puerto Rico and USVI funds."

function finiteOf(x: MaybeReal): bool
{
  x.RealVal?
}

function negOf(x: MaybeReal): bool
{
  x.RealVal? && x.v < 0.0
}

function nonPosOf(x: MaybeReal): bool
{
  x.RealVal? && x.v <= 0.0
}

function successOf(m: MaybeReal, s: MaybeReal): bool
{
  finiteOf(m) && finiteOf(s) && !negOf(s) && !nonPosOf(m)
}

// Math.round(v * 100) / 100 then Math.round, half-up on non-negative dollars.
function cents(v: real): int
{
  (v * 100.0 + 0.5).Floor
}

function r2(v: real): real
{
  (cents(v) as real) / 100.0
}

function wholeDollars(v: real): int
{
  (r2(v) + 0.5).Floor
}

function premiumOf(m: MaybeReal, s: MaybeReal): OptInt
{
  if !successOf(m, s) then NoInt else IntVal(wholeDollars(s.v * m.v))
}

function gateOf(m: MaybeReal, s: MaybeReal): seq<char>
{
  if successOf(m, s) then "computed" else "flagged"
}

function errorsOf(m: MaybeReal, s: MaybeReal): seq<seq<char>>
{
  if !finiteOf(m) || !finiteOf(s) then ["INPUT_NOT_FINITE"]
  else if negOf(s) then ["NEGATIVE_SUBJECT_PREMIUM"]
  else if nonPosOf(m) then ["NONPOSITIVE_MOD"]
  else []
}

datatype Out = Out(
  modified_premium: OptInt,
  mod: MaybeReal,
  subject_premium: MaybeReal,
  regulatory_basis: seq<char>,
  note: seq<char>,
  gate: seq<char>,
  errors: seq<seq<char>>
)

// Verdict and echo assembly layer. Takes the decided fields and mirrors the
// output_payload shape. TwinComputeFull supplies every decided field.
method TwinCompute(premium: OptInt, gate: seq<char>, errs: seq<seq<char>>,
                   m: MaybeReal, s: MaybeReal) returns (o: Out)
  ensures o.modified_premium == premium
  ensures o.gate == gate
  ensures o.errors == errs
  ensures o.mod == m
  ensures o.subject_premium == s
  ensures o.regulatory_basis == REG_BASIS
  ensures o.note == NOTE
{
  o := Out(premium, m, s, REG_BASIS, NOTE, gate, errs);
}

method TwinComputeFull(m: MaybeReal, s: MaybeReal) returns (o: Out)
  // SPEC S1
  ensures o.modified_premium == premiumOf(m, s)
  // SPEC S2
  ensures o.gate == gateOf(m, s)
  // SPEC S3
  ensures o.errors == errorsOf(m, s)
  // SPEC S4
  ensures (errorsOf(m, s) == ["NEGATIVE_SUBJECT_PREMIUM"]) ==> negOf(s)
  // SPEC S5
  ensures (errorsOf(m, s) == ["NONPOSITIVE_MOD"]) ==> nonPosOf(m)
  // SPEC S6
  ensures errorsOf(m, s) == [] <==> successOf(m, s)
  // SPEC S7
  ensures o.mod == m
  // SPEC S8
  ensures o.subject_premium == s
  // SPEC S9
  ensures o.regulatory_basis == REG_BASIS
  // SPEC S10
  ensures o.note == NOTE
  // SPEC S11
  ensures gateOf(m, s) == "computed" ==> premiumOf(m, s) != NoInt
  // SPEC S12
  ensures premiumOf(m, s) == NoInt <==> !successOf(m, s)
{
  var p := premiumOf(m, s);
  var g := gateOf(m, s);
  var e := errorsOf(m, s);
  o := TwinCompute(p, g, e, m, s);
}

lemma GatePremiumAgree(m: MaybeReal, s: MaybeReal)
  ensures gateOf(m, s) == "computed" ==> premiumOf(m, s) != NoInt
  ensures premiumOf(m, s) == NoInt <==> !successOf(m, s)
  ensures errorsOf(m, s) == [] <==> successOf(m, s)
{
}

lemma RoundingOnVectors()
  ensures wholeDollars(10000.0 * 0.9) == 9000
  ensures wholeDollars(50000.0 * 2.38) == 119000
{
  assert cents(10000.0 * 0.9) == 900000;
  assert cents(50000.0 * 2.38) == 11900000;
}

method TwinWitness()
{
  var m := RealVal(0.9);
  var s := RealVal(10000.0);
  var o := TwinComputeFull(m, s);
  assert finiteOf(m);
  assert finiteOf(s);
  assert !negOf(s);
  assert !nonPosOf(m);
  assert successOf(m, s);
  RoundingOnVectors();
  assert o.modified_premium == IntVal(9000);
  assert o.gate == "computed";
  assert o.errors == [];
  assert o.mod == m;
  assert o.subject_premium == s;
  var m2 := RealVal(2.38);
  var s2 := RealVal(50000.0);
  var o2 := TwinComputeFull(m2, s2);
  assert o2.modified_premium == IntVal(119000);
  assert o2.gate == "computed";
  var zero := RealVal(0.0);
  var o3 := TwinComputeFull(zero, s);
  assert !successOf(zero, s);
  assert o3.modified_premium == NoInt;
  assert o3.errors == ["NONPOSITIVE_MOD"];
  assert o3.gate == "flagged";
  var o4 := TwinComputeFull(m, NoReal);
  assert o4.errors == ["INPUT_NOT_FINITE"];
  assert o4.subject_premium == NoReal;
}
