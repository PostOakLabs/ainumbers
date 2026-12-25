// Target: art-618-naic-clo-rbc-factor-calculator
//
// Model of compute(pp) over exact rationals: Dafny `real` IS the rationals.
// The LR002 Column (2) factors, the 0.11770 thin-tranche override and BACV are real;
// counts and the ROUND(...,0) dollar requirements are int; designations are seq<char>.
// Math.round(v) is floor(v + 1/2) = (v * S + 1/2).Floor / S at S = 1 (whole dollars).
// Nullable thickness/factor/error are carried as explicit presence booleans; the
// compiled twin maps them back to null. NO float types and no option<T> here.
// Clause ids: SPEC S1-S13 are AGREED; the verify_note candidate is presentation only.

// Current-kernel constant NAIC_CLO_RBC_FACTOR_VINTAGE (origin/main art-618 kernel).
// The upstream kernel expanded the vintage from the short 2026-12-IRE form to
// the full adoption-provenance string below; reproduced verbatim here.
function vintageString(): seq<char>
{
  "2026-12-IRE-MOD; Working Group adopted 2026-06-23, Task Force 2026-06-30, Financial Condition (E) Committee 2026-07-08, Executive Committee and Plenary 2026-08-14; YE2026 filing"
}

function roundDollar(v: real): int
{
  (v + 0.5).Floor
}

function rbcFormula(p: TrancheOut): int
{
  if !p.factor_valid then 0 else roundDollar(p.bacv * p.applied_factor)
}

function upperChar(c: char): char
{
  if 'a' <= c && c <= 'z' then (c as int - 32) as char else c
}

function upper(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s else [upperChar(s[0])] + upper(s[1..])
}

function valid(d: seq<char>): bool
{
  d == "1.A" || d == "1.B" || d == "1.C" || d == "1.D" || d == "1.E" || d == "1.F" || d == "1.G" ||
  d == "2.A" || d == "2.B" || d == "2.C" ||
  d == "3.A" || d == "3.B" || d == "3.C" ||
  d == "4.A" || d == "4.B" || d == "4.C" ||
  d == "5.A" || d == "5.B" || d == "5.C" ||
  d == "6"
}

function eligible(d: seq<char>): bool
{
  d == "2.C" || d == "3.A" || d == "3.B" || d == "3.C" ||
  d == "4.A" || d == "4.B" || d == "4.C" ||
  d == "5.A" || d == "5.B" || d == "5.C" ||
  d == "6"
}

function factorOf(d: seq<char>): real
{
  if d == "1.A" then 0.00040
  else if d == "1.B" then 0.00050
  else if d == "1.C" then 0.00050
  else if d == "1.D" then 0.00050
  else if d == "1.E" then 0.00170
  else if d == "1.F" then 0.00170
  else if d == "1.G" then 0.00970
  else if d == "2.A" then 0.02180
  else if d == "2.B" then 0.03240
  else if d == "2.C" then 0.03280
  else if d == "3.A" then 0.15140
  else if d == "3.B" then 0.25150
  else if d == "3.C" then 0.27990
  else if d == "4.A" then 0.31300
  else if d == "4.B" then 0.42310
  else if d == "4.C" then 0.56880
  else if d == "5.A" then 0.57840
  else if d == "5.B" then 0.66340
  else if d == "5.C" then 0.85120
  else if d == "6" then 0.92560
  else 0.0
}

datatype TrancheIn = TrancheIn(
  designation: seq<char>,
  thickness_present: bool,
  thickness_pct: real,
  bacv_raw: real,
  claimed_bsl: bool
)

datatype TrancheOut = TrancheOut(
  naic_designation: seq<char>,
  thickness_present: bool,
  thickness_pct: real,
  bacv: real,
  override_eligible: bool,
  override_applied: bool,
  factor_valid: bool,
  applied_factor: real,
  rbc_requirement: int,
  error_invalid: bool
)

datatype PortfolioOut = PortfolioOut(
  tranches: seq<TrancheOut>,
  total_bacv: real,
  total_rbc: int,
  count: int,
  vintage: seq<char>
)

function {:opaque} priceTranche(t: TrancheIn): TrancheOut
{
  var d := upper(t.designation);
  var v := valid(d);
  var el := eligible(d) && v;
  var ov := el && t.claimed_bsl && t.thickness_present && t.thickness_pct <= 4.0;
  var bv := if t.bacv_raw >= 0.0 then t.bacv_raw else 0.0;
  var fac := if !v then 0.0 else if ov then 0.11770 else factorOf(d);
  var rr := if !v then 0 else roundDollar(bv * fac);
  var dn := if v then d else t.designation;
  TrancheOut(dn, t.thickness_present, t.thickness_pct, bv, el, ov, v, fac, rr, !v)
}

function {:opaque} priceAll(ts: seq<TrancheIn>, i: int): seq<TrancheOut>
  requires 0 <= i <= |ts|
  decreases |ts| - i
{
  if i == |ts| then [] else [priceTranche(ts[i])] + priceAll(ts, i + 1)
}

function sumBacv(ts: seq<TrancheOut>, i: int): real
  requires 0 <= i <= |ts|
  decreases |ts| - i
{
  if i == |ts| then 0.0 else ts[i].bacv + sumBacv(ts, i + 1)
}

function sumRbc(ts: seq<TrancheOut>, i: int): int
  requires 0 <= i <= |ts|
  decreases |ts| - i
{
  if i == |ts| then 0 else ts[i].rbc_requirement + sumRbc(ts, i + 1)
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma RoundDollarMono(a: real, b: real)
  requires a <= b
  ensures roundDollar(a) <= roundDollar(b)
{
  assert a + 0.5 <= b + 0.5;
  FloorMono(a + 0.5, b + 0.5);
}

lemma RoundDollarNonneg(v: real)
  requires v >= 0.0
  ensures roundDollar(v) >= 0
{
  assert v + 0.5 >= 0.5;
  assert (0.5).Floor == 0;
  FloorMono(0.5, v + 0.5);
}

// SPEC M1 (pure algebra): ROUND(...,0) is monotone in BACV at a fixed factor.
lemma RbcMonoBacv(bacvA: real, bacvB: real, fac: real)
  requires 0.0 <= bacvA <= bacvB
  requires fac >= 0.0
  ensures roundDollar(bacvA * fac) <= roundDollar(bacvB * fac)
{
  assert fac * bacvA <= fac * bacvB;
  RoundDollarMono(fac * bacvA, fac * bacvB);
}

lemma PriceAllLen(ts: seq<TrancheIn>, k: int)
  requires 0 <= k <= |ts|
  ensures |priceAll(ts, k)| == |ts| - k
  decreases |ts| - k
{
  reveal priceAll();
  if k < |ts| {
    PriceAllLen(ts, k + 1);
  }
}

lemma PriceAllIndex(ts: seq<TrancheIn>, k: int, j: int)
  requires 0 <= k <= j < |ts|
  ensures |priceAll(ts, k)| == |ts| - k
  ensures priceAll(ts, k)[j - k] == priceTranche(ts[j])
  decreases j - k
{
  PriceAllLen(ts, k);
  reveal priceAll();
  if j > k {
    assert priceAll(ts, k) == [priceTranche(ts[k])] + priceAll(ts, k + 1);
    PriceAllIndex(ts, k + 1, j);
  }
}

lemma TrancheFieldsBasic(t: TrancheIn)
  ensures priceTranche(t).bacv == (if t.bacv_raw >= 0.0 then t.bacv_raw else 0.0)
  ensures priceTranche(t).thickness_present == t.thickness_present
  ensures priceTranche(t).factor_valid == valid(upper(t.designation))
  ensures priceTranche(t).error_invalid == !priceTranche(t).factor_valid
  ensures priceTranche(t).naic_designation == (if priceTranche(t).factor_valid then upper(t.designation) else t.designation)
{
  reveal priceTranche();
}

lemma TrancheFieldsFactor(t: TrancheIn)
  ensures priceTranche(t).override_eligible == (valid(upper(t.designation)) && eligible(upper(t.designation)))
  ensures priceTranche(t).override_applied == (priceTranche(t).override_eligible && t.claimed_bsl && t.thickness_present && t.thickness_pct <= 4.0)
  ensures priceTranche(t).applied_factor == (if !priceTranche(t).factor_valid then 0.0 else if priceTranche(t).override_applied then 0.11770 else factorOf(upper(t.designation)))
{
  reveal priceTranche();
}

lemma TrancheFieldsMoney(t: TrancheIn)
  ensures priceTranche(t).rbc_requirement == rbcFormula(priceTranche(t))
  ensures priceTranche(t).rbc_requirement >= 0
{
  reveal priceTranche();
  var d := upper(t.designation);
  var v := valid(d);
  var bv := if t.bacv_raw >= 0.0 then t.bacv_raw else 0.0;
  var fac := if !v then 0.0 else if (eligible(d) && v) && t.claimed_bsl && t.thickness_present && t.thickness_pct <= 4.0 then 0.11770 else factorOf(d);
  if v {
    assert factorOf(d) >= 0.0;
    assert bv * fac >= 0.0;
    RoundDollarNonneg(bv * fac);
  }
}

lemma PricedIndex(ts: seq<TrancheIn>)
  ensures |priceAll(ts, 0)| == |ts|
  ensures forall i :: 0 <= i < |ts| ==> priceAll(ts, 0)[i] == priceTranche(ts[i])
{
  PriceAllLen(ts, 0);
  forall i | 0 <= i < |ts|
    ensures priceAll(ts, 0)[i] == priceTranche(ts[i])
  {
    PriceAllIndex(ts, 0, i);
  }
}

lemma PricedScalars(ts: seq<TrancheIn>)
  ensures |priceAll(ts, 0)| == |ts|
  ensures forall i :: 0 <= i < |ts| ==> priceAll(ts, 0)[i].bacv == (if ts[i].bacv_raw >= 0.0 then ts[i].bacv_raw else 0.0)
  ensures forall i :: 0 <= i < |ts| ==> priceAll(ts, 0)[i].thickness_present == ts[i].thickness_present
  ensures forall i :: 0 <= i < |ts| ==> priceAll(ts, 0)[i].factor_valid == valid(upper(ts[i].designation))
  ensures forall i :: 0 <= i < |ts| ==> priceAll(ts, 0)[i].error_invalid == !priceAll(ts, 0)[i].factor_valid
  ensures forall i :: 0 <= i < |ts| ==> priceAll(ts, 0)[i].naic_designation == (if priceAll(ts, 0)[i].factor_valid then upper(ts[i].designation) else ts[i].designation)
{
  PriceAllLen(ts, 0);
  forall i | 0 <= i < |ts|
    ensures priceAll(ts, 0)[i].bacv == (if ts[i].bacv_raw >= 0.0 then ts[i].bacv_raw else 0.0)
    ensures priceAll(ts, 0)[i].thickness_present == ts[i].thickness_present
    ensures priceAll(ts, 0)[i].factor_valid == valid(upper(ts[i].designation))
    ensures priceAll(ts, 0)[i].error_invalid == !priceAll(ts, 0)[i].factor_valid
    ensures priceAll(ts, 0)[i].naic_designation == (if priceAll(ts, 0)[i].factor_valid then upper(ts[i].designation) else ts[i].designation)
  {
    PriceAllIndex(ts, 0, i);
    TrancheFieldsBasic(ts[i]);
  }
}

lemma PricedFactors(ts: seq<TrancheIn>)
  ensures |priceAll(ts, 0)| == |ts|
  ensures forall i :: 0 <= i < |ts| ==> priceAll(ts, 0)[i].override_eligible == (valid(upper(ts[i].designation)) && eligible(upper(ts[i].designation)))
  ensures forall i :: 0 <= i < |ts| ==> priceAll(ts, 0)[i].override_applied == (priceAll(ts, 0)[i].override_eligible && ts[i].claimed_bsl && ts[i].thickness_present && ts[i].thickness_pct <= 4.0)
  ensures forall i :: 0 <= i < |ts| ==> priceAll(ts, 0)[i].applied_factor == (if !priceAll(ts, 0)[i].factor_valid then 0.0 else if priceAll(ts, 0)[i].override_applied then 0.11770 else factorOf(upper(ts[i].designation)))
{
  PriceAllLen(ts, 0);
  forall i | 0 <= i < |ts|
    ensures priceAll(ts, 0)[i].override_eligible == (valid(upper(ts[i].designation)) && eligible(upper(ts[i].designation)))
    ensures priceAll(ts, 0)[i].override_applied == (priceAll(ts, 0)[i].override_eligible && ts[i].claimed_bsl && ts[i].thickness_present && ts[i].thickness_pct <= 4.0)
    ensures priceAll(ts, 0)[i].applied_factor == (if !priceAll(ts, 0)[i].factor_valid then 0.0 else if priceAll(ts, 0)[i].override_applied then 0.11770 else factorOf(upper(ts[i].designation)))
  {
    PriceAllIndex(ts, 0, i);
    TrancheFieldsFactor(ts[i]);
  }
}

lemma PricedDollars(ts: seq<TrancheIn>)
  ensures |priceAll(ts, 0)| == |ts|
  ensures forall i :: 0 <= i < |ts| ==> priceAll(ts, 0)[i].rbc_requirement == rbcFormula(priceAll(ts, 0)[i])
  ensures forall i :: 0 <= i < |ts| ==> priceAll(ts, 0)[i].rbc_requirement >= 0
{
  PriceAllLen(ts, 0);
  forall i | 0 <= i < |ts|
    ensures priceAll(ts, 0)[i].rbc_requirement == rbcFormula(priceAll(ts, 0)[i])
    ensures priceAll(ts, 0)[i].rbc_requirement >= 0
  {
    PriceAllIndex(ts, 0, i);
    TrancheFieldsMoney(ts[i]);
    var p := priceAll(ts, 0)[i];
    var t := ts[i];
    assert p == priceTranche(t);
    assert p.rbc_requirement == priceTranche(t).rbc_requirement;
    assert p.factor_valid == priceTranche(t).factor_valid;
    assert p.bacv == priceTranche(t).bacv;
    assert p.applied_factor == priceTranche(t).applied_factor;
    assert p.rbc_requirement == rbcFormula(p);
  }
}

method TwinCompute(inputs: seq<TrancheIn>) returns (o: PortfolioOut)
  // SPEC S1
  ensures o.tranches == priceAll(inputs, 0) && |o.tranches| == |inputs|
  // SPEC S2
  ensures o.count == |inputs|
  // SPEC S3
  ensures o.total_bacv == sumBacv(o.tranches, 0)
  // SPEC S4
  ensures o.total_rbc == sumRbc(o.tranches, 0)
  // SPEC S5
  ensures forall i :: 0 <= i < |o.tranches| ==> o.tranches[i].bacv == (if inputs[i].bacv_raw >= 0.0 then inputs[i].bacv_raw else 0.0)
  // SPEC S6
  ensures forall i :: 0 <= i < |o.tranches| ==> o.tranches[i].override_eligible == (valid(upper(inputs[i].designation)) && eligible(upper(inputs[i].designation)))
  // SPEC S7
  ensures forall i :: 0 <= i < |o.tranches| ==> o.tranches[i].override_applied == (o.tranches[i].override_eligible && inputs[i].claimed_bsl && inputs[i].thickness_present && inputs[i].thickness_pct <= 4.0)
  // SPEC S8
  ensures forall i :: 0 <= i < |o.tranches| ==> o.tranches[i].applied_factor == (if !o.tranches[i].factor_valid then 0.0 else if o.tranches[i].override_applied then 0.11770 else factorOf(upper(inputs[i].designation)))
  // SPEC S9
  ensures forall i :: 0 <= i < |o.tranches| ==> o.tranches[i].rbc_requirement == rbcFormula(o.tranches[i])
  // SPEC S10
  ensures forall i :: 0 <= i < |o.tranches| ==> o.tranches[i].rbc_requirement >= 0
  // SPEC S11
  ensures forall i :: 0 <= i < |o.tranches| ==> o.tranches[i].error_invalid == !o.tranches[i].factor_valid
  // SPEC S12
  ensures forall i :: 0 <= i < |o.tranches| ==> o.tranches[i].naic_designation == (if o.tranches[i].factor_valid then upper(inputs[i].designation) else inputs[i].designation)
  // SPEC S13
  ensures forall i :: 0 <= i < |o.tranches| ==> o.tranches[i].thickness_present == inputs[i].thickness_present
  // SPEC S16 (current-kernel NAIC_CLO_RBC_FACTOR_VINTAGE constant)
  ensures o.vintage == vintageString()
{
  PricedIndex(inputs);
  PricedScalars(inputs);
  PricedFactors(inputs);
  PricedDollars(inputs);
  var priced := priceAll(inputs, 0);
  o := PortfolioOut(priced, sumBacv(priced, 0), sumRbc(priced, 0), |inputs|, vintageString());
}

method AssertS1(inputs: seq<TrancheIn>) { var o := TwinCompute(inputs); assert o.tranches == priceAll(inputs, 0) && |o.tranches| == |inputs|; }
method AssertS2(inputs: seq<TrancheIn>) { var o := TwinCompute(inputs); assert o.count == |inputs|; }
method AssertS3(inputs: seq<TrancheIn>) { var o := TwinCompute(inputs); assert o.total_bacv == sumBacv(o.tranches, 0); }
method AssertS4(inputs: seq<TrancheIn>) { var o := TwinCompute(inputs); assert o.total_rbc == sumRbc(o.tranches, 0); }
method AssertS5(inputs: seq<TrancheIn>) { var o := TwinCompute(inputs); assert forall i :: 0 <= i < |o.tranches| ==> o.tranches[i].bacv == (if inputs[i].bacv_raw >= 0.0 then inputs[i].bacv_raw else 0.0); }
method AssertS6(inputs: seq<TrancheIn>) { var o := TwinCompute(inputs); assert forall i :: 0 <= i < |o.tranches| ==> o.tranches[i].override_eligible == (valid(upper(inputs[i].designation)) && eligible(upper(inputs[i].designation))); }
method AssertS7(inputs: seq<TrancheIn>) { var o := TwinCompute(inputs); assert forall i :: 0 <= i < |o.tranches| ==> o.tranches[i].override_applied == (o.tranches[i].override_eligible && inputs[i].claimed_bsl && inputs[i].thickness_present && inputs[i].thickness_pct <= 4.0); }
method AssertS8(inputs: seq<TrancheIn>) { var o := TwinCompute(inputs); assert forall i :: 0 <= i < |o.tranches| ==> o.tranches[i].applied_factor == (if !o.tranches[i].factor_valid then 0.0 else if o.tranches[i].override_applied then 0.11770 else factorOf(upper(inputs[i].designation))); }
method AssertS9(inputs: seq<TrancheIn>) { var o := TwinCompute(inputs); assert forall i :: 0 <= i < |o.tranches| ==> o.tranches[i].rbc_requirement == rbcFormula(o.tranches[i]); }
method AssertS10(inputs: seq<TrancheIn>) { var o := TwinCompute(inputs); assert forall i :: 0 <= i < |o.tranches| ==> o.tranches[i].rbc_requirement >= 0; }
method AssertS11(inputs: seq<TrancheIn>) { var o := TwinCompute(inputs); assert forall i :: 0 <= i < |o.tranches| ==> o.tranches[i].error_invalid == !o.tranches[i].factor_valid; }
method AssertS12(inputs: seq<TrancheIn>) { var o := TwinCompute(inputs); assert forall i :: 0 <= i < |o.tranches| ==> o.tranches[i].naic_designation == (if o.tranches[i].factor_valid then upper(inputs[i].designation) else inputs[i].designation); }
method AssertS13(inputs: seq<TrancheIn>) { var o := TwinCompute(inputs); assert forall i :: 0 <= i < |o.tranches| ==> o.tranches[i].thickness_present == inputs[i].thickness_present; }

// SPEC S14 (gating entry point): the full run is exactly the one scored contract call.
method TwinComputeFull(inputs: seq<TrancheIn>) returns (o: PortfolioOut)
{
  o := TwinCompute(inputs);
}

// SPEC S15 (gating entry point): consolidated assertions over the scored contract.
method AssertSpec(inputs: seq<TrancheIn>)
{
  var o := TwinCompute(inputs);
  assert o.count == |inputs|;
  assert o.tranches == priceAll(inputs, 0);
  assert o.total_bacv == sumBacv(o.tranches, 0);
  assert o.total_rbc == sumRbc(o.tranches, 0);
}
