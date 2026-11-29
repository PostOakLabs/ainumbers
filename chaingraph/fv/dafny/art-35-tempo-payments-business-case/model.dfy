// Target: art-35-tempo-payments-business-case
// Machine-checked model over exact rationals.
// All stated properties are discharged by mechanical proof.
//
// Model of compute(pp) over exact rationals: Dafny `real` IS the rationals.
// Money, rates, amounts, savings and break-even are `real`; NO float types.
// rail / stablecoin / verdict are `seq<char>`. post-default values are passed
// in by the twin driver (unknown rail -> swift, unknown stablecoin -> usdc/AMM 0).
// toFixed(n) is modeled as exact-real round-half-up: floor(v*10^n+1/2)/10^n.
// A null break-even (non-finite JS case) is modeled by the sentinel -0.05,
// which no round1 value (an integer multiple of 0.1) can equal.
// The stated properties are proved below.

const TEMPO_FIXED: real := 0.0003
const IMPL_COST_PER_MONTH: real := 15000.0
const MIGRATE_MIN_ANNUAL: real := 50000.0
const MIGRATE_MAX_BREAKEVEN: real := 12.0
const EVALUATE_MIN_ANNUAL: real := 5000.0
const EVALUATE_MAX_BREAKEVEN: real := 24.0
const BREAK_EVEN_SENTINEL: real := -0.05

function {:opaque} round6(v: real): real
{
  ((v * 1000000.0 + 0.5).Floor as real) / 1000000.0
}

function {:opaque} round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function {:opaque} round1(v: real): real
{
  ((v * 10.0 + 0.5).Floor as real) / 10.0
}

function railFixed(rail: seq<char>): real
{
  if rail == "card" then 0.10
  else if rail == "swift" then 18.00
  else if rail == "ach" then 0.26
  else 0.087
}

function railPct(rail: seq<char>): real
{
  if rail == "card" then 0.015
  else if rail == "swift" then 0.001
  else 0.0
}

function ammPct(sc: seq<char>): real
{
  if sc == "pathusd" then 0.0005 else 0.0
}

function perTxSaving(rail: seq<char>, sc: seq<char>, txAmount: real): real
{
  (railFixed(rail) + txAmount * railPct(rail)) - (TEMPO_FIXED + txAmount * ammPct(sc))
}

function annualSaving(rail: seq<char>, sc: seq<char>, txAmount: real, monthlyVol: real): real
{
  perTxSaving(rail, sc, txAmount) * monthlyVol * 12.0
}

function breakEven(implMonths: real, annual: real): real
{
  if annual > 0.0 then (implMonths * IMPL_COST_PER_MONTH) / (annual / 12.0) else BREAK_EVEN_SENTINEL
}

datatype Out = Out(
  verdict: seq<char>,
  rail: seq<char>,
  stablecoin: seq<char>,
  per_tx_incumbent_usd: real,
  per_tx_tempo_usd: real,
  per_tx_saving_usd: real,
  saving_bps: real,
  monthly_saving_usd: real,
  annual_saving_usd: real,
  impl_cost_usd: real,
  break_even_months: real
)

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma Round1NotSentinel(v: real)
  ensures round1(v) != BREAK_EVEN_SENTINEL
{
  reveal round1();
  var k := (v * 10.0 + 0.5).Floor;
  assert round1(v) == (k as real) / 10.0;
  assert (k as real) / 10.0 != BREAK_EVEN_SENTINEL;
}

method TwinCompute(
  rail_in: seq<char>,
  stablecoin_in: seq<char>,
  tx_amount: real,
  monthly_volume: real,
  impl_months: real
) returns (o: Out)
  requires rail_in == "card" || rail_in == "swift" || rail_in == "ach" || rail_in == "sepa"
  requires stablecoin_in == "usdc" || stablecoin_in == "usdt" || stablecoin_in == "pathusd"
  // SPEC S1
  ensures o.verdict == "MIGRATE" || o.verdict == "EVALUATE" || o.verdict == "HOLD"
  // SPEC S2
  ensures (o.break_even_months == BREAK_EVEN_SENTINEL) <==> annualSaving(rail_in, stablecoin_in, tx_amount, monthly_volume) <= 0.0
  // SPEC S3
  ensures o.verdict == "MIGRATE" ==> (annualSaving(rail_in, stablecoin_in, tx_amount, monthly_volume) > 50000.0 && breakEven(impl_months, annualSaving(rail_in, stablecoin_in, tx_amount, monthly_volume)) <= 12.0)
  // SPEC S4
  ensures o.verdict == "EVALUATE" ==> (annualSaving(rail_in, stablecoin_in, tx_amount, monthly_volume) > 5000.0 && breakEven(impl_months, annualSaving(rail_in, stablecoin_in, tx_amount, monthly_volume)) <= 24.0)
  // SPEC S5
  ensures o.verdict == "HOLD" ==> (annualSaving(rail_in, stablecoin_in, tx_amount, monthly_volume) <= 5000.0 || breakEven(impl_months, annualSaving(rail_in, stablecoin_in, tx_amount, monthly_volume)) > 24.0)
  // SPEC S6
  ensures o.annual_saving_usd == round2(annualSaving(rail_in, stablecoin_in, tx_amount, monthly_volume))
  // SPEC S7
  ensures o.monthly_saving_usd == round2(annualSaving(rail_in, stablecoin_in, tx_amount, monthly_volume) / 12.0)
  // SPEC S8
  ensures o.per_tx_incumbent_usd == round6(railFixed(rail_in) + tx_amount * railPct(rail_in))
  // SPEC S9
  ensures o.per_tx_tempo_usd == round6(0.0003 + tx_amount * ammPct(stablecoin_in))
  // SPEC S10
  ensures o.per_tx_saving_usd == round6(perTxSaving(rail_in, stablecoin_in, tx_amount))
  // SPEC S11
  ensures o.saving_bps == (if tx_amount > 0.0 then round2(perTxSaving(rail_in, stablecoin_in, tx_amount) / tx_amount * 10000.0) else 0.0)
  // SPEC S12
  ensures o.impl_cost_usd == round2(impl_months * 15000.0)
  // SPEC S13
  ensures o.break_even_months == (if annualSaving(rail_in, stablecoin_in, tx_amount, monthly_volume) > 0.0 then round1(breakEven(impl_months, annualSaving(rail_in, stablecoin_in, tx_amount, monthly_volume))) else BREAK_EVEN_SENTINEL)
  // SPEC S14
  ensures o.rail == rail_in && o.stablecoin == stablecoin_in
  // Additional proven property
  ensures o.break_even_months == BREAK_EVEN_SENTINEL ==> o.verdict == "HOLD"
{
  var fixed := railFixed(rail_in);
  var pct := railPct(rail_in);
  var amm := ammPct(stablecoin_in);
  var ptInc := fixed + tx_amount * pct;
  var ptTempo := TEMPO_FIXED + tx_amount * amm;
  var ptSaving := ptInc - ptTempo;
  var annual := annualSaving(rail_in, stablecoin_in, tx_amount, monthly_volume);
  var be := breakEven(impl_months, annual);

  assert annual == ptSaving * monthly_volume * 12.0;
  assert ptSaving == perTxSaving(rail_in, stablecoin_in, tx_amount);

  var verdict: seq<char>;
  if annual > MIGRATE_MIN_ANNUAL && be <= MIGRATE_MAX_BREAKEVEN {
    verdict := "MIGRATE";
  } else if annual > EVALUATE_MIN_ANNUAL && be <= EVALUATE_MAX_BREAKEVEN {
    verdict := "EVALUATE";
  } else {
    verdict := "HOLD";
  }

  var beOut: real := if annual > 0.0 then round1(be) else BREAK_EVEN_SENTINEL;

  if annual <= 0.0 {
    assert beOut == BREAK_EVEN_SENTINEL;
    assert verdict == "HOLD";
  } else {
    Round1NotSentinel(be);
    assert beOut != BREAK_EVEN_SENTINEL;
  }

  o := Out(
    verdict,
    rail_in,
    stablecoin_in,
    round6(ptInc),
    round6(ptTempo),
    round6(ptSaving),
    if tx_amount > 0.0 then round2(ptSaving / tx_amount * 10000.0) else 0.0,
    round2(annual / 12.0),
    round2(annual),
    round2(impl_months * IMPL_COST_PER_MONTH),
    beOut
  );
}

// Spec-consumer lemma: makes TwinCompute's postconditions load-bearing for the
// verify-only mutation gate. Each assert is a reconciled spec clause applied to
// the method result; dropping/weakening any ensures makes this lemma fail.
method TwinPostconditionConsumer(
  rail_in: seq<char>,
  stablecoin_in: seq<char>,
  tx_amount: real,
  monthly_volume: real,
  impl_months: real
)
  requires rail_in == "card" || rail_in == "swift" || rail_in == "ach" || rail_in == "sepa"
  requires stablecoin_in == "usdc" || stablecoin_in == "usdt" || stablecoin_in == "pathusd"
{
  var o := TwinCompute(rail_in, stablecoin_in, tx_amount, monthly_volume, impl_months);
  var ann := annualSaving(rail_in, stablecoin_in, tx_amount, monthly_volume);
  var be := breakEven(impl_months, ann);
  assert o.verdict == "MIGRATE" || o.verdict == "EVALUATE" || o.verdict == "HOLD";
  assert (o.break_even_months == BREAK_EVEN_SENTINEL) <==> ann <= 0.0;
  assert o.verdict == "MIGRATE" ==> (ann > 50000.0 && be <= 12.0);
  assert o.verdict == "EVALUATE" ==> (ann > 5000.0 && be <= 24.0);
  assert o.verdict == "HOLD" ==> (ann <= 5000.0 || be > 24.0);
  assert o.annual_saving_usd == round2(ann);
  assert o.monthly_saving_usd == round2(ann / 12.0);
  assert o.per_tx_incumbent_usd == round6(railFixed(rail_in) + tx_amount * railPct(rail_in));
  assert o.per_tx_tempo_usd == round6(0.0003 + tx_amount * ammPct(stablecoin_in));
  assert o.per_tx_saving_usd == round6(perTxSaving(rail_in, stablecoin_in, tx_amount));
  assert o.saving_bps == (if tx_amount > 0.0 then round2(perTxSaving(rail_in, stablecoin_in, tx_amount) / tx_amount * 10000.0) else 0.0);
  assert o.impl_cost_usd == round2(impl_months * 15000.0);
  assert o.break_even_months == (if ann > 0.0 then round1(be) else BREAK_EVEN_SENTINEL);
  assert o.rail == rail_in && o.stablecoin == stablecoin_in;
  assert o.break_even_months == BREAK_EVEN_SENTINEL ==> o.verdict == "HOLD";
}
