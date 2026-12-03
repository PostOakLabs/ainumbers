// Target: art-224-fha-mip-eligibility
// Dafny model. Model of compute(pp) over exact reals and ints.
// NO float types anywhere. safeNum defaults and the term >= 1 floor are
// resolved by the driver; MIP rates, amounts, LTV/credit gates, DTI gates and
// duration are decided here. r2/r4 are Math.round(v*s)/s as floor(v*s+1/2)/s.

function r2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function r4(v: real): real
{
  ((v * 10000.0 + 0.5).Floor as real) / 10000.0
}

function annualRate(base: real, ltv: real, term: int): real
{
  if term <= 15 then
    (if ltv <= 90.0 then (if base <= 726200.0 then 0.0015 else 0.0040)
     else (if base <= 726200.0 then 0.0040 else 0.0065))
  else
    (if ltv <= 90.0 then (if base <= 726200.0 then 0.0050 else 0.0070)
     else if ltv <= 95.0 then (if base <= 726200.0 then 0.0050 else 0.0070)
     else (if base <= 726200.0 then 0.0055 else 0.0075))
}

function maxLtv(fico: int): real
{
  if fico >= 580 then 96.5 else (if fico >= 500 then 90.0 else 0.0)
}

lemma R2OfCents(k: int)
  ensures r2((k as real) / 100.0) == (k as real) / 100.0
{
  assert ((((k as real) / 100.0) * 100.0 + 0.5).Floor) == k;
}

lemma R4OfScaled(k: int)
  ensures r4((k as real) / 10000.0) == (k as real) / 10000.0
{
  assert ((((k as real) / 10000.0) * 10000.0 + 0.5).Floor) == k;
}

lemma MaxLtvFloor(fico: int)
  ensures maxLtv(fico) >= 0.0
{
}

datatype Out = Out(
  fha_eligible: bool,
  fico_eligible: bool,
  ltv_eligible: bool,
  max_ltv: real,
  ufmip_amount: real,
  ufmip_rate_pct: real,
  annual_rate_pct: real,
  annual_amount: real,
  monthly_amount: real,
  duration: seq<char>,
  front_ok: bool,
  back_ok: bool,
  comp_factors: bool,
  front_actual: real,
  back_actual: real,
  rate: real,
  base: real,
  ltv: real,
  term: int,
  fico: int
)

method TwinCompute(
  base: real, ltv: real, term: int, fico: int, front: real, back: real
) returns (o: Out)
  // SPEC S1
  ensures o.fico_eligible == (fico >= 500)
  // SPEC S2
  ensures o.max_ltv == maxLtv(fico)
  // SPEC S3
  ensures o.ltv_eligible == (base == 0.0 || ltv <= o.max_ltv)
  // SPEC S4
  ensures o.fha_eligible == (o.fico_eligible && o.ltv_eligible)
  // SPEC S5
  ensures o.ufmip_amount == r2(base * 0.0175)
  // SPEC S6
  ensures o.ufmip_rate_pct == 1.75
  // SPEC S7
  ensures o.rate == annualRate(base, ltv, term)
  // SPEC S8
  ensures o.annual_rate_pct == r4(o.rate * 100.0)
  // SPEC S9
  ensures o.annual_amount == r2(base * o.rate)
  // SPEC S10
  ensures o.monthly_amount == r4(o.annual_amount / 12.0)
  // SPEC S11
  ensures o.duration == (if ltv <= 90.0 then "11_years" else "life_of_loan")
  // SPEC S12
  ensures o.front_ok == ((front == 0.0 || front <= 31.0) || (front > 31.0 && front <= 40.0))
  // SPEC S13
  ensures o.back_ok == ((back == 0.0 || back <= 43.0) || (back > 43.0 && back <= 57.0))
  // SPEC S14
  ensures o.comp_factors == ((!(front == 0.0 || front <= 31.0) && (front > 31.0 && front <= 40.0)) ||
                             (!(back == 0.0 || back <= 43.0) && (back > 43.0 && back <= 57.0)))
  // SPEC S15
  ensures o.front_actual == r2(front)
  // SPEC S16
  ensures o.back_actual == r2(back)
  // SPEC S17
  ensures o.base == base
  // SPEC S18
  ensures o.ltv == ltv
  // SPEC S19
  ensures o.term == term
  // SPEC S20
  ensures o.fico == fico
{
  var fe := fico >= 500;
  var ml := maxLtv(fico);
  var le := base == 0.0 || ltv <= ml;
  var rate := annualRate(base, ltv, term);
  var aa := r2(base * rate);
  var fok := front == 0.0 || front <= 31.0;
  var bok := back == 0.0 || back <= 43.0;
  var fcf := front > 31.0 && front <= 40.0;
  var bcf := back > 43.0 && back <= 57.0;
  o := Out(fe && le, fe, le, ml, r2(base * 0.0175), 1.75, r4(rate * 100.0), aa,
           r4(aa / 12.0), (if ltv <= 90.0 then "11_years" else "life_of_loan"),
           fok || fcf, bok || bcf, (!fok && fcf) || (!bok && bcf), r2(front), r2(back),
           rate, base, ltv, term, fico);
}

method AssertSpec(base: real, ltv: real, term: int, fico: int, front: real, back: real)
{
  var o := TwinCompute(base, ltv, term, fico, front, back);
  assert o.fico_eligible == (fico >= 500);
  assert o.max_ltv == maxLtv(fico);
  assert o.ltv_eligible == (base == 0.0 || ltv <= o.max_ltv);
  assert o.fha_eligible == (o.fico_eligible && o.ltv_eligible);
  assert o.ufmip_amount == r2(base * 0.0175);
  assert o.ufmip_rate_pct == 1.75;
  assert o.rate == annualRate(base, ltv, term);
  assert o.annual_rate_pct == r4(o.rate * 100.0);
  assert o.annual_amount == r2(base * o.rate);
  assert o.monthly_amount == r4(o.annual_amount / 12.0);
  assert o.duration == (if ltv <= 90.0 then "11_years" else "life_of_loan");
  assert o.front_ok == ((front == 0.0 || front <= 31.0) || (front > 31.0 && front <= 40.0));
  assert o.back_ok == ((back == 0.0 || back <= 43.0) || (back > 43.0 && back <= 57.0));
  assert o.comp_factors == ((!(front == 0.0 || front <= 31.0) && (front > 31.0 && front <= 40.0)) ||
                            (!(back == 0.0 || back <= 43.0) && (back > 43.0 && back <= 57.0)));
  assert o.front_actual == r2(front);
  assert o.back_actual == r2(back);
  assert o.base == base;
  assert o.ltv == ltv;
  assert o.term == term;
  assert o.fico == fico;
  MaxLtvFloor(fico);
  var hi := TwinCompute(base, ltv, term, 620, front, back);
  assert hi.fico_eligible == true;
  assert hi.max_ltv == 96.5;
  var lo := TwinCompute(base, ltv, term, 480, front, back);
  assert lo.fico_eligible == false;
  assert lo.max_ltv == 0.0;
}
