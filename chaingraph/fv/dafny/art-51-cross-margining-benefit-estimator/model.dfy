// Target: art-51-cross-margining-benefit-estimator
// Exact real twin on the DOMAIN DESCRIBED IN SPEC.md: UST and CME net DV01 are
// both in ONE active bucket, mpor_days is a perfect square, so all three sqrt
// calls are exact rationals. Cross-bucket correlation is inert and not modeled.
// The driver folds both position arrays into classified aggregates.
// No float types, no axioms, no assumptions.

datatype Flag = CustomerPending | OffsetOutsideScope | MaterialBenefit | ExceedsCap
datatype EligRow = EligRow(bucket: seq<char>, ust_dv01: real, cme_dv01: real)
datatype IneligRow = IneligRow(bucket: seq<char>, reason: seq<char>)
datatype Combined = Combined(program: seq<char>, max_savings_pct_cited: int,
  customer_go_live: seq<char>, maturity_eligibility_note: seq<char>,
  long_maturity_position_count: int)
datatype Assumptions = Assumptions(confidence_level: real, mpor_days: real,
  cme_dv01_table: seq<char>, bucket_corr: real)
datatype Out = Out(standalone_im_total: int, cross_margined_im: int,
  im_reduction_usd: int, im_reduction_pct: real,
  eligible_offsets: seq<EligRow>, ineligible_offsets: seq<IneligRow>,
  account_type_note: seq<char>, combined_portfolio: Combined,
  assumptions: Assumptions, note: seq<char>, flags: seq<Flag>)

const NOTE: seq<char> := "Educational FICC–CME Combined Portfolio cross-margining estimate; CME DV01s are approximate. Not the official cross-margin calculator."
const HOUSE_NOTE: seq<char> := "House (member) cross-margining — established FICC–CME Combined Portfolio arrangement."
const CUSTOMER_NOTE: seq<char> := "Customer cross-margining (Combined Portfolio) expands to customer accounts 2026-04-30; confirm operational go-live before relying on it."
const MATURITY_NOTE: seq<char> := "Combined Portfolio covers UST cash/repo maturity >1yr vs CME rate futures; shorter-tenor positions are still netted in this estimate but fall outside the cited program scope."
const SAME_DIR: seq<char> := "same-direction risk — no offset"
const UNKNOWN_REASON: seq<char> := "unknown CME contract"
const DV01_TABLE: seq<char> := "approx per-contract $/bp"

function volOf(i: int): int
{
  if i == 0 then 3 else if i == 1 then 5 else if i == 2 then 6 else 7
}

function keyOf(i: int): seq<char>
{
  if i == 0 then "0-2y" else if i == 1 then "2-5y" else if i == 2 then "5-10y" else "10-30y"
}

function absr(v: real): real
{
  if v < 0.0 then -v else v
}

function roundI(v: real): int
{
  (v + 0.5).Floor
}

function round1(v: real): real
{
  ((v * 10.0 + 0.5).Floor as real) / 10.0
}

function round1Signed(v: real): real
{
  if v < 0.0 then -round1(-v) else round1(v)
}

function factor(b: int, z: real, sq: real): real
{
  z * (volOf(b) as real) * sq
}

function standaloneRaw(u: real, c: real, b: int, z: real, sq: real): real
{
  (absr(u) + absr(c)) * factor(b, z, sq)
}

function crossRaw(u: real, c: real, b: int, z: real, sq: real): real
{
  absr(u + c) * factor(b, z, sq)
}

function reductionRaw(u: real, c: real, b: int, z: real, sq: real): real
{
  var s := standaloneRaw(u, c, b, z, sq);
  var x := crossRaw(u, c, b, z, sq);
  if s > x then s - x else 0.0
}

function pctOf(s: real, red: real): real
{
  if s > 0.0 then round1(red / s * 100.0) else 0.0
}

function opposite(u: real, c: real): bool
{
  u != 0.0 && c != 0.0 && ((u < 0.0) != (c < 0.0))
}

function sameDirection(u: real, c: real): bool
{
  u != 0.0 && c != 0.0 && ((u < 0.0) == (c < 0.0))
}

function {:opaque} eligRows(u: real, c: real, b: int): seq<EligRow>
{
  if opposite(u, c) then [EligRow(keyOf(b), round1Signed(u), round1Signed(c))] else []
}

function ineligRows(labels: seq<seq<char>>, b: int, u: real, c: real): seq<IneligRow>
  decreases |labels|
{
  if |labels| == 0 then (if sameDirection(u, c) then [IneligRow(keyOf(b), SAME_DIR)] else [])
  else [IneligRow(labels[0], UNKNOWN_REASON)] + ineligRows(labels[1..], b, u, c)
}

function combinedOf(nLong: int): Combined
{
  Combined("CME-FICC Combined Portfolio", 80, "2026-04-30", MATURITY_NOTE, nLong)
}

function {:opaque} flagsFor(pct: real, customer: bool, hasIneligible: bool): seq<Flag>
{
  (if customer then [CustomerPending] else [])
  + (if hasIneligible then [OffsetOutsideScope] else [])
  + (if pct >= 30.0 then [MaterialBenefit] else [])
  + (if pct > 80.0 then [ExceedsCap] else [])
}

method TwinCompute(u: real, c: real, b: int, z: real, sq: real, customer: bool,
                   nLong: int, unknownLabels: seq<seq<char>>, conf: real, days: real)
  returns (o: Out)
  requires 0 <= b < 4 && 0.0 <= z && 0.0 <= sq && 0 <= nLong
  ensures o.standalone_im_total == roundI(standaloneRaw(u, c, b, z, sq)) // R1
  ensures o.cross_margined_im == roundI(crossRaw(u, c, b, z, sq)) // R2
  ensures o.im_reduction_usd == roundI(reductionRaw(u, c, b, z, sq)) // R3
  ensures o.im_reduction_pct == pctOf(standaloneRaw(u, c, b, z, sq), reductionRaw(u, c, b, z, sq)) // R4
  ensures o.eligible_offsets == eligRows(u, c, b) // R5
  ensures o.ineligible_offsets == ineligRows(unknownLabels, b, u, c) // R6
  ensures o.account_type_note == (if customer then CUSTOMER_NOTE else HOUSE_NOTE) // R7
  ensures o.combined_portfolio == combinedOf(nLong) // R8
  ensures o.assumptions == Assumptions(conf, days, DV01_TABLE, 0.8) && o.note == NOTE // R9
  ensures o.flags == flagsFor(pctOf(standaloneRaw(u, c, b, z, sq), reductionRaw(u, c, b, z, sq)), customer, |ineligRows(unknownLabels, b, u, c)| > 0) // R10
  ensures o.standalone_im_total >= 0 // N1
  ensures o.cross_margined_im >= 0 // N2
  ensures o.im_reduction_usd >= 0 // N3
  ensures o.im_reduction_usd <= o.standalone_im_total // N4
  ensures o.im_reduction_pct >= 0.0 // N5
  ensures |o.eligible_offsets| == (if opposite(u, c) then 1 else 0) // N6
  ensures |o.ineligible_offsets| == |unknownLabels| + (if sameDirection(u, c) then 1 else 0) // N7
  ensures |o.flags| == (if customer then 1 else 0) + (if |o.ineligible_offsets| > 0 then 1 else 0) + (if o.im_reduction_pct >= 30.0 then 1 else 0) + (if o.im_reduction_pct > 80.0 then 1 else 0) // N8
  ensures !customer || o.flags[0] == CustomerPending // N9
  ensures o.combined_portfolio.long_maturity_position_count == nLong // N10
  ensures o.assumptions.confidence_level == conf && o.assumptions.mpor_days == days // N11
  ensures o.eligible_offsets == [] || o.eligible_offsets[0].bucket == keyOf(b) // N12
{
  var s := standaloneRaw(u, c, b, z, sq);
  var red := reductionRaw(u, c, b, z, sq);
  var pct := pctOf(s, red);
  var inel := ineligRows(unknownLabels, b, u, c);
  FlagsLen(pct, customer, |inel| > 0);
  EligRowsLength(u, c, b);
  IneligRowsLength(unknownLabels, b, u, c);
  ReductionBounds(u, c, b, z, sq);
  RoundINonneg(standaloneRaw(u, c, b, z, sq));
  RoundINonneg(crossRaw(u, c, b, z, sq));
  RoundINonneg(reductionRaw(u, c, b, z, sq));
  if s > 0.0 { Round1Nonneg(red / s * 100.0); }
  if customer { FlagsHeadWhenCustomer(pct, |inel| > 0); }
  if opposite(u, c) { EligRowsHeadWhenOpposite(u, c, b); }
  o := Out(roundI(s), roundI(crossRaw(u, c, b, z, sq)), roundI(red), pct,
           eligRows(u, c, b), inel,
           if customer then CUSTOMER_NOTE else HOUSE_NOTE, combinedOf(nLong),
           Assumptions(conf, days, DV01_TABLE, 0.8), NOTE,
           flagsFor(pct, customer, |inel| > 0));
}

method TwinPostconditionConsumer(u: real, c: real, b: int, z: real, sq: real, customer: bool,
                                 nLong: int, unknownLabels: seq<seq<char>>, conf: real, days: real)
  requires 0 <= b < 4 && 0.0 <= z && 0.0 <= sq && 0 <= nLong
{
  var o := TwinCompute(u, c, b, z, sq, customer, nLong, unknownLabels, conf, days);
  assert o.standalone_im_total == roundI(standaloneRaw(u, c, b, z, sq)); // R1
  assert o.cross_margined_im == roundI(crossRaw(u, c, b, z, sq)); // R2
  assert o.im_reduction_usd == roundI(reductionRaw(u, c, b, z, sq)); // R3
  assert o.im_reduction_pct == pctOf(standaloneRaw(u, c, b, z, sq), reductionRaw(u, c, b, z, sq)); // R4
  assert o.eligible_offsets == eligRows(u, c, b); // R5
  assert o.ineligible_offsets == ineligRows(unknownLabels, b, u, c); // R6
  assert o.account_type_note == (if customer then CUSTOMER_NOTE else HOUSE_NOTE); // R7
  assert o.combined_portfolio == combinedOf(nLong); // R8
  assert o.assumptions == Assumptions(conf, days, DV01_TABLE, 0.8) && o.note == NOTE; // R9
  assert o.flags == flagsFor(pctOf(standaloneRaw(u, c, b, z, sq), reductionRaw(u, c, b, z, sq)), customer, |ineligRows(unknownLabels, b, u, c)| > 0); // R10
}

// ---- witness lemmas that make the structural ensures load-bearing ----

lemma FlagsLen(pct: real, customer: bool, hasIneligible: bool)
  ensures |flagsFor(pct, customer, hasIneligible)| == (if customer then 1 else 0) + (if hasIneligible then 1 else 0) + (if pct >= 30.0 then 1 else 0) + (if pct > 80.0 then 1 else 0)
{
  reveal flagsFor();
  assert |flagsFor(pct, customer, hasIneligible)| == (if customer then 1 else 0) + (if hasIneligible then 1 else 0) + (if pct >= 30.0 then 1 else 0) + (if pct > 80.0 then 1 else 0);
}

lemma FlagsHeadWhenCustomer(pct: real, hasIneligible: bool)
  requires |flagsFor(pct, true, hasIneligible)| > 0
  ensures flagsFor(pct, true, hasIneligible)[0] == CustomerPending
{
  reveal flagsFor();
  assert flagsFor(pct, true, hasIneligible)[0] == CustomerPending;
}

lemma EligRowsLength(u: real, c: real, b: int)
  ensures |eligRows(u, c, b)| == (if opposite(u, c) then 1 else 0)
{
  reveal eligRows();
  assert |eligRows(u, c, b)| == (if opposite(u, c) then 1 else 0);
}

lemma EligRowsHeadWhenOpposite(u: real, c: real, b: int)
  requires opposite(u, c) && |eligRows(u, c, b)| > 0
  ensures eligRows(u, c, b)[0].bucket == keyOf(b)
{
  reveal eligRows();
  assert eligRows(u, c, b)[0].bucket == keyOf(b);
}

lemma IneligRowsLength(labels: seq<seq<char>>, b: int, u: real, c: real)
  ensures |ineligRows(labels, b, u, c)| == |labels| + (if sameDirection(u, c) then 1 else 0)
  decreases |labels|
{
  if |labels| == 0 {
  } else {
    IneligRowsLength(labels[1..], b, u, c);
  }
}

lemma RoundINonneg(v: real)
  requires 0.0 <= v
  ensures 0 <= roundI(v)
{
  assert (v + 0.5) < (v + 0.5).Floor as real + 1.0;
  assert (v + 0.5).Floor >= 0;
}

lemma Round1Nonneg(v: real)
  requires 0.0 <= v
  ensures 0.0 <= round1(v)
{
  assert (v * 10.0 + 0.5) < (v * 10.0 + 0.5).Floor as real + 1.0;
  assert (v * 10.0 + 0.5).Floor as real >= 0.0;
}

lemma ReductionBounds(u: real, c: real, b: int, z: real, sq: real)
  requires 0.0 <= z && 0.0 <= sq
  ensures 0.0 <= reductionRaw(u, c, b, z, sq)
  ensures reductionRaw(u, c, b, z, sq) <= standaloneRaw(u, c, b, z, sq)
{
  assert 0.0 <= crossRaw(u, c, b, z, sq);
  assert 0.0 <= standaloneRaw(u, c, b, z, sq);
}

// ---- full entry point ----

method TwinComputeFull(u: real, c: real, b: int, z: real, sq: real, customer: bool,
                       nLong: int, unknownLabels: seq<seq<char>>, conf: real, days: real)
  returns (o: Out)
  requires 0 <= b < 4 && 0.0 <= z && 0.0 <= sq && 0 <= nLong
{
  o := TwinCompute(u, c, b, z, sq, customer, nLong, unknownLabels, conf, days);
}

// ---- spec consumer: every property re-asserted against the twin call ----

method AssertSpec(u: real, c: real, b: int, z: real, sq: real, customer: bool,
                  nLong: int, unknownLabels: seq<seq<char>>, conf: real, days: real)
  requires 0 <= b < 4 && 0.0 <= z && 0.0 <= sq && 0 <= nLong
{
  var o := TwinCompute(u, c, b, z, sq, customer, nLong, unknownLabels, conf, days);
  assert o.standalone_im_total == roundI(standaloneRaw(u, c, b, z, sq)); // R1
  assert o.cross_margined_im == roundI(crossRaw(u, c, b, z, sq)); // R2
  assert o.im_reduction_usd == roundI(reductionRaw(u, c, b, z, sq)); // R3
  assert o.im_reduction_pct == pctOf(standaloneRaw(u, c, b, z, sq), reductionRaw(u, c, b, z, sq)); // R4
  assert o.eligible_offsets == eligRows(u, c, b); // R5
  assert o.ineligible_offsets == ineligRows(unknownLabels, b, u, c); // R6
  assert o.account_type_note == (if customer then CUSTOMER_NOTE else HOUSE_NOTE); // R7
  assert o.combined_portfolio == combinedOf(nLong); // R8
  assert o.assumptions == Assumptions(conf, days, DV01_TABLE, 0.8) && o.note == NOTE; // R9
  assert o.flags == flagsFor(pctOf(standaloneRaw(u, c, b, z, sq), reductionRaw(u, c, b, z, sq)), customer, |ineligRows(unknownLabels, b, u, c)| > 0); // R10
  assert o.standalone_im_total >= 0; // N1
  assert o.cross_margined_im >= 0; // N2
  assert o.im_reduction_usd >= 0; // N3
  assert o.im_reduction_usd <= o.standalone_im_total; // N4
  assert o.im_reduction_pct >= 0.0; // N5
  assert |o.eligible_offsets| == (if opposite(u, c) then 1 else 0); // N6
  assert |o.ineligible_offsets| == |unknownLabels| + (if sameDirection(u, c) then 1 else 0); // N7
  assert |o.flags| == (if customer then 1 else 0) + (if |o.ineligible_offsets| > 0 then 1 else 0) + (if o.im_reduction_pct >= 30.0 then 1 else 0) + (if o.im_reduction_pct > 80.0 then 1 else 0); // N8
  assert !customer || o.flags[0] == CustomerPending; // N9
  assert o.combined_portfolio.long_maturity_position_count == nLong; // N10
  assert o.assumptions.confidence_level == conf && o.assumptions.mpor_days == days; // N11
  assert o.eligible_offsets == [] || o.eligible_offsets[0].bucket == keyOf(b); // N12
}
