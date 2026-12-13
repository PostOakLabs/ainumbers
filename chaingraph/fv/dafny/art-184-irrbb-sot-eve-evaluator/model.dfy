// Target: art-184-irrbb-sot-eve-evaluator
// Machine-checked model over exact rationals.
//
//
// Model of compute(pp) over exact rationals: Dafny `real` IS the rationals.
// Money, rates and amounts are `real`; counts are `int`. NO float types.
// g() NaN-defaulting and string classification happen in the twin driver;
// TwinCompute takes post-classification finite values as exact reals.
// round2(v) = floor(v*100+1/2)/100 is exact-real round-half-up, marked opaque
// so the rounding lemmas are load-bearing.
//

const SOT_EVE_THRESHOLD_PCT: real := 15.0

function {:opaque} round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function declineAbs(wde: real): real
{
  if wde < 0.0 then -wde else 0.0
}

datatype Out = Out(
  worst_delta_eve: real,
  tier1_capital: real,
  delta_eve_pct_of_tier1: real,
  sot_eve_threshold_pct: real,
  eve_outlier: bool
)

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma Round2Nonneg(x: real)
  requires 0.0 <= x
  ensures 0.0 <= round2(x)
{
  reveal round2();
  assert (x * 100.0 + 0.5).Floor >= 0;
}

method TwinCompute(wde: real, t1c: real) returns (o: Out)
  // SPEC S1
  ensures o.worst_delta_eve == wde
  // SPEC S2
  ensures o.tier1_capital == t1c
  // SPEC S3
  ensures o.delta_eve_pct_of_tier1 == (if t1c > 0.0 then ((((declineAbs(wde) / t1c) * 100.0) * 100.0 + 0.5).Floor as real) / 100.0 else 0.0)
  // SPEC S4
  ensures o.sot_eve_threshold_pct == 15.0
  // SPEC S5
  ensures o.eve_outlier == (t1c > 0.0 && declineAbs(wde) * 100.0 > SOT_EVE_THRESHOLD_PCT * t1c)
{
  reveal round2();
  var pct: real := if t1c > 0.0 then round2(declineAbs(wde) / t1c * 100.0) else 0.0;
  o := Out(wde, t1c, pct, SOT_EVE_THRESHOLD_PCT, t1c > 0.0 && declineAbs(wde) * 100.0 > SOT_EVE_THRESHOLD_PCT * t1c);
}

// Postcondition consumer: re-asserts every reconciled property from TwinCompute.
//
method TwinPostconditionConsumer(wde: real, t1c: real)
{
  var o := TwinCompute(wde, t1c);
  assert o.worst_delta_eve == wde;
  assert o.tier1_capital == t1c;
  assert o.delta_eve_pct_of_tier1 == (if t1c > 0.0 then ((((declineAbs(wde) / t1c) * 100.0) * 100.0 + 0.5).Floor as real) / 100.0 else 0.0);
  assert o.sot_eve_threshold_pct == 15.0;
  assert o.eve_outlier == (t1c > 0.0 && declineAbs(wde) * 100.0 > SOT_EVE_THRESHOLD_PCT * t1c);
}
