// Target: art-265-amortize-asc606-commissions
// Exact-rational twin of compute(). Dafny 4.11. No include, no floats, no axioms.
// R1-R10 in SPEC.md; each ensures is tagged with its property number.

const TABLE_VERSION: seq<char> := "ASC340-40-COMMISSION-AMORTIZATION-V2023"
const TABLE_SOURCE: seq<char> := "ASC 340-40 (Other Assets and Deferred Costs -- Contracts with Customers): incremental cost of obtaining a contract, practical expedient <=12 months, renewal-commensurate test, impairment. ASC 606 (Revenue from Contracts with Customers)."
const REGULATORY_BASIS: seq<char> := "ASC 340-40-25-1: incremental costs to obtain a contract recognized as assets. ASC 340-40-25-4: practical expedient to expense if amortization period <=1 year. ASC 340-40-25-3: renewal-commensurate commissions amortize over original contract term. ASC 340-40-35-1: impairment test required. FASB ASU 2014-09. ZERO PII: cost amounts and contract terms only."
const PII_NOTE: seq<char> := "ZERO PII: numeric cost and term inputs only. No agent name, SSN, NPN, contract party, or personal data enters this kernel."
const NOT_LEGAL_ADVICE: seq<char> := "Not accounting or legal advice. ASC 340-40 amortization analysis must be reviewed by qualified CPAs and auditors. This output is for structural analysis only."

function Round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

datatype RenewalTreatment = OVERRIDE | EXPEDIENT | SEPARATE | COMBINED

datatype Out = Out(
  apply_expedient: bool,
  amortization_period_months: int,
  monthly_amortization: real,
  annual_amortization: real,
  total_amortization_periods: int,
  renewal_treatment: RenewalTreatment,
  incremental_cost_test_passed: bool,
  impairment_flag: bool,
  carrying_amount: real,
  asc340_40_compliant: bool,
  table_version: seq<char>,
  table_source: seq<char>,
  regulatory_basis: seq<char>,
  pii_note: seq<char>,
  not_legal_advice: seq<char>
)

lemma Round2Monotone(v: real, w: real)
  requires v <= w
  ensures Round2(v) <= Round2(w)
{
  assert v * 100.0 + 0.5 <= w * 100.0 + 0.5;
  var a := (v * 100.0 + 0.5).Floor;
  var b := (w * 100.0 + 0.5).Floor;
  assert a as real <= v * 100.0 + 0.5;
  assert w * 100.0 + 0.5 < (b + 1) as real;
  assert a <= b;
}

lemma Round2FixedOnCents(n: int)
  requires n >= 0
  ensures Round2(n as real / 100.0) == n as real / 100.0
{
  assert (n as real / 100.0) * 100.0 == n as real;
  assert (n as real + 0.5).Floor == n;
}

method TwinCompute(
  incremental_cost: real,
  contract_term_months: int,
  renewal_commensurate: bool,
  has_renewal_cost: bool,
  renewal_cost: real,
  has_override: bool,
  override_months: int,
  impairment_indicators: bool
) returns (o: Out)
  // R1
  ensures o.apply_expedient == (contract_term_months <= 12)
  // R2
  ensures o.amortization_period_months == (if has_override && override_months > 0 then override_months else contract_term_months)
  // R3
  ensures o.renewal_treatment == (if has_override && override_months > 0 then OVERRIDE else if contract_term_months <= 12 then EXPEDIENT else if renewal_commensurate && has_renewal_cost && renewal_cost > 0.0 then SEPARATE else if !renewal_commensurate then COMBINED else SEPARATE)
  // R4
  ensures o.monthly_amortization == (if o.amortization_period_months > 0 then Round2(incremental_cost / (o.amortization_period_months as real)) else 0.0)
  // R5
  ensures o.annual_amortization == Round2(o.monthly_amortization * 12.0)
  // R6
  ensures o.total_amortization_periods == o.amortization_period_months
  // R7
  ensures o.incremental_cost_test_passed == (incremental_cost >= 0.0)
  // R8
  ensures o.impairment_flag == impairment_indicators
  // R8
  ensures o.carrying_amount == incremental_cost
  // R9
  ensures o.asc340_40_compliant == (incremental_cost >= 0.0 && !impairment_indicators)
  // R10
  ensures o.table_version == TABLE_VERSION
  // R10
  ensures o.table_source == TABLE_SOURCE
  // R10
  ensures o.regulatory_basis == REGULATORY_BASIS
  // R10
  ensures o.pii_note == PII_NOTE
  // R10
  ensures o.not_legal_advice == NOT_LEGAL_ADVICE
{
  var period: int := if has_override && override_months > 0 then override_months else contract_term_months;
  var treatment: RenewalTreatment :=
    if has_override && override_months > 0 then OVERRIDE
    else if contract_term_months <= 12 then EXPEDIENT
    else if renewal_commensurate && has_renewal_cost && renewal_cost > 0.0 then SEPARATE
    else if !renewal_commensurate then COMBINED
    else SEPARATE;
  var monthly: real := if period > 0 then Round2(incremental_cost / (period as real)) else 0.0;
  var annual: real := Round2(monthly * 12.0);
  var compliant: bool := incremental_cost >= 0.0 && !impairment_indicators;
  o := Out(contract_term_months <= 12, period, monthly, annual, period, treatment,
           incremental_cost >= 0.0, impairment_indicators, incremental_cost, compliant,
           TABLE_VERSION, TABLE_SOURCE, REGULATORY_BASIS, PII_NOTE, NOT_LEGAL_ADVICE);
}

// Consumer: deleting or weakening any TwinCompute ensures breaks one of these asserts.
method TwinPostconditionConsumer(
  incremental_cost: real,
  contract_term_months: int,
  renewal_commensurate: bool,
  has_renewal_cost: bool,
  renewal_cost: real,
  has_override: bool,
  override_months: int,
  impairment_indicators: bool
)
{
  var o := TwinCompute(incremental_cost, contract_term_months, renewal_commensurate,
                       has_renewal_cost, renewal_cost, has_override, override_months,
                       impairment_indicators);
  assert o.apply_expedient == (contract_term_months <= 12);
  assert o.amortization_period_months == (if has_override && override_months > 0 then override_months else contract_term_months);
  assert o.renewal_treatment == (if has_override && override_months > 0 then OVERRIDE else if contract_term_months <= 12 then EXPEDIENT else if renewal_commensurate && has_renewal_cost && renewal_cost > 0.0 then SEPARATE else if !renewal_commensurate then COMBINED else SEPARATE);
  assert o.monthly_amortization == (if o.amortization_period_months > 0 then Round2(incremental_cost / (o.amortization_period_months as real)) else 0.0);
  assert o.annual_amortization == Round2(o.monthly_amortization * 12.0);
  assert o.total_amortization_periods == o.amortization_period_months;
  assert o.incremental_cost_test_passed == (incremental_cost >= 0.0);
  assert o.impairment_flag == impairment_indicators;
  assert o.carrying_amount == incremental_cost;
  assert o.asc340_40_compliant == (incremental_cost >= 0.0 && !impairment_indicators);
  assert o.table_version == TABLE_VERSION;
  assert o.table_source == TABLE_SOURCE;
  assert o.regulatory_basis == REGULATORY_BASIS;
  assert o.pii_note == PII_NOTE;
  assert o.not_legal_advice == NOT_LEGAL_ADVICE;
}

// Concrete witness calls: pin behaviour at each threshold and branch.
method ConcretePins()
{
  var a := TwinCompute(1200.0, 12, false, false, 0.0, false, 0, false);
  assert a.apply_expedient;
  assert a.renewal_treatment == EXPEDIENT;
  assert a.monthly_amortization == 100.0;
  assert a.annual_amortization == 1200.0;
  var b := TwinCompute(2400.0, 24, true, true, 500.0, false, 0, false);
  assert b.renewal_treatment == SEPARATE;
  var c := TwinCompute(3600.0, 36, false, false, 0.0, false, 0, false);
  assert c.renewal_treatment == COMBINED;
  var d := TwinCompute(1000.0, 36, true, true, 0.0, true, 6, false);
  assert d.renewal_treatment == OVERRIDE;
  assert d.amortization_period_months == 6;
  var e := TwinCompute(100.0, 0, false, false, 0.0, false, 0, false);
  assert e.monthly_amortization == 0.0;
  assert e.annual_amortization == 0.0;
  var f := TwinCompute(-1200.0, 12, false, false, 0.0, false, 0, true);
  assert !f.incremental_cost_test_passed;
  assert !f.asc340_40_compliant;
}

// Raw JSON carriers. A raw number arrives as its JSON type tag plus a real
// and an integer representation. A raw boolean arrives as its type tag plus
// its text. No presence flag or threshold is computed by the driver.
datatype RawNum = RawNum(tag: seq<char>, val: real, n: int)
datatype RawBool = RawBool(tag: seq<char>, text: seq<char>)

// SPEC R2 and R3: the two null tests the kernel performs on raw fields.
function RawHasRenewalCost(r: RawNum): bool
{
  r.tag != "null" && r.tag != "undefined"
}

function RawHasOverride(r: RawNum): bool
{
  r.tag != "null" && r.tag != "undefined"
}

// SPEC R1 and R2: destructuring defaults and raw to typed conversions.
function RawIncrementalCost(r: RawNum): real
{
  if r.tag == "undefined" || r.tag == "null" then 0.0 else r.val
}

function RawContractTermMonths(r: RawNum): int
{
  if r.tag == "undefined" then 12 else r.n
}

function RawRenewalCost(r: RawNum): real
{
  if RawHasRenewalCost(r) then r.val else 0.0
}

function RawOverrideMonths(r: RawNum): int
{
  if RawHasOverride(r) then r.n else 0
}

// SPEC R8: strict true coercion on the two raw boolean fields.
function RawFlag(r: RawBool): bool
{
  r.tag == "boolean" && r.text == "true"
}

method TwinComputeRaw(
  raw_incremental_cost: RawNum,
  raw_contract_term_months: RawNum,
  raw_renewal_commensurate: RawBool,
  raw_renewal_cost: RawNum,
  raw_override_months: RawNum,
  raw_impairment_indicators: RawBool
) returns (o: Out)
  // SPEC R1
  ensures o.apply_expedient == (RawContractTermMonths(raw_contract_term_months) <= 12)
  // SPEC R2
  ensures o.amortization_period_months == (if RawHasOverride(raw_override_months) && RawOverrideMonths(raw_override_months) > 0 then RawOverrideMonths(raw_override_months) else RawContractTermMonths(raw_contract_term_months))
  // SPEC R3
  ensures o.renewal_treatment == (if RawHasOverride(raw_override_months) && RawOverrideMonths(raw_override_months) > 0 then OVERRIDE else if RawContractTermMonths(raw_contract_term_months) <= 12 then EXPEDIENT else if RawFlag(raw_renewal_commensurate) && RawHasRenewalCost(raw_renewal_cost) && RawRenewalCost(raw_renewal_cost) > 0.0 then SEPARATE else if !RawFlag(raw_renewal_commensurate) then COMBINED else SEPARATE)
  // SPEC R4
  ensures o.monthly_amortization == (if o.amortization_period_months > 0 then Round2(RawIncrementalCost(raw_incremental_cost) / (o.amortization_period_months as real)) else 0.0)
  // SPEC R5
  ensures o.annual_amortization == Round2(o.monthly_amortization * 12.0)
  // SPEC R6
  ensures o.total_amortization_periods == o.amortization_period_months
  // SPEC R7
  ensures o.incremental_cost_test_passed == (RawIncrementalCost(raw_incremental_cost) >= 0.0)
  // SPEC R8
  ensures o.impairment_flag == RawFlag(raw_impairment_indicators)
  // SPEC R8
  ensures o.carrying_amount == RawIncrementalCost(raw_incremental_cost)
  // SPEC R9
  ensures o.asc340_40_compliant == (RawIncrementalCost(raw_incremental_cost) >= 0.0 && !RawFlag(raw_impairment_indicators))
  // SPEC R10
  ensures o.table_version == TABLE_VERSION
  // SPEC R10
  ensures o.table_source == TABLE_SOURCE
  // SPEC R10
  ensures o.regulatory_basis == REGULATORY_BASIS
  // SPEC R10
  ensures o.pii_note == PII_NOTE
  // SPEC R10
  ensures o.not_legal_advice == NOT_LEGAL_ADVICE
{
  var inc := RawIncrementalCost(raw_incremental_cost);
  var term := RawContractTermMonths(raw_contract_term_months);
  var comm := RawFlag(raw_renewal_commensurate);
  var hrc := RawHasRenewalCost(raw_renewal_cost);
  var rc := RawRenewalCost(raw_renewal_cost);
  var ho := RawHasOverride(raw_override_months);
  var ov := RawOverrideMonths(raw_override_months);
  var imp := RawFlag(raw_impairment_indicators);
  o := TwinCompute(inc, term, comm, hrc, rc, ho, ov, imp);
}

// Consumer: verbatim mirrors of every TwinComputeRaw postcondition.
method RawPostconditionConsumer(
  raw_incremental_cost: RawNum,
  raw_contract_term_months: RawNum,
  raw_renewal_commensurate: RawBool,
  raw_renewal_cost: RawNum,
  raw_override_months: RawNum,
  raw_impairment_indicators: RawBool
)
{
  var o := TwinComputeRaw(raw_incremental_cost, raw_contract_term_months, raw_renewal_commensurate,
                          raw_renewal_cost, raw_override_months, raw_impairment_indicators);
  assert o.apply_expedient == (RawContractTermMonths(raw_contract_term_months) <= 12);
  assert o.amortization_period_months == (if RawHasOverride(raw_override_months) && RawOverrideMonths(raw_override_months) > 0 then RawOverrideMonths(raw_override_months) else RawContractTermMonths(raw_contract_term_months));
  assert o.renewal_treatment == (if RawHasOverride(raw_override_months) && RawOverrideMonths(raw_override_months) > 0 then OVERRIDE else if RawContractTermMonths(raw_contract_term_months) <= 12 then EXPEDIENT else if RawFlag(raw_renewal_commensurate) && RawHasRenewalCost(raw_renewal_cost) && RawRenewalCost(raw_renewal_cost) > 0.0 then SEPARATE else if !RawFlag(raw_renewal_commensurate) then COMBINED else SEPARATE);
  assert o.monthly_amortization == (if o.amortization_period_months > 0 then Round2(RawIncrementalCost(raw_incremental_cost) / (o.amortization_period_months as real)) else 0.0);
  assert o.annual_amortization == Round2(o.monthly_amortization * 12.0);
  assert o.total_amortization_periods == o.amortization_period_months;
  assert o.incremental_cost_test_passed == (RawIncrementalCost(raw_incremental_cost) >= 0.0);
  assert o.impairment_flag == RawFlag(raw_impairment_indicators);
  assert o.carrying_amount == RawIncrementalCost(raw_incremental_cost);
  assert o.asc340_40_compliant == (RawIncrementalCost(raw_incremental_cost) >= 0.0 && !RawFlag(raw_impairment_indicators));
  assert o.table_version == TABLE_VERSION;
  assert o.table_source == TABLE_SOURCE;
  assert o.regulatory_basis == REGULATORY_BASIS;
  assert o.pii_note == PII_NOTE;
  assert o.not_legal_advice == NOT_LEGAL_ADVICE;
}

// Concrete raw pins: both kernel sample vectors and a non-null override vector.
method ConcreteRawConsumer()
{
  var a := TwinComputeRaw(RawNum("number", 12000.0, 12000), RawNum("number", 6.0, 6),
                          RawBool("boolean", "false"), RawNum("undefined", 0.0, 0),
                          RawNum("undefined", 0.0, 0), RawBool("undefined", "undefined"));
  assert a.apply_expedient;
  assert a.renewal_treatment == EXPEDIENT;
  assert a.monthly_amortization == 2000.0;
  assert a.annual_amortization == 24000.0;

  var b := TwinComputeRaw(RawNum("number", 48000.0, 48000), RawNum("number", 36.0, 36),
                          RawBool("boolean", "false"), RawNum("undefined", 0.0, 0),
                          RawNum("undefined", 0.0, 0), RawBool("undefined", "undefined"));
  assert !b.apply_expedient;
  assert b.renewal_treatment == COMBINED;
  assert b.monthly_amortization == 1333.33;
  assert b.annual_amortization == 15999.96;

  var c := TwinComputeRaw(RawNum("number", 1000.0, 1000), RawNum("number", 36.0, 36),
                          RawBool("boolean", "true"), RawNum("number", 500.0, 500),
                          RawNum("number", 6.0, 6), RawBool("boolean", "false"));
  assert c.renewal_treatment == OVERRIDE;
  assert c.amortization_period_months == 6;
}
