// Target: art-635-rate-rec-5pct-threshold-classifier
// Dafny model. Model of the decided fields of compute(pp)'s
// output_payload. All comparisons are exact integer cross products over
// inputs scaled by SCALE = 1000000; there are NO float types anywhere.
// The driver performs domain validation, decimal scaling, display divisions
// and all standing text. Dafny decides the assessment branch, the inclusive
// 5 percent crossing, the disclosure consequence, the management review flag,
// the degenerate-base caveat and the category-driven disaggregation fields.

datatype MaybeStr = NoStr | JustStr(s: seq<char>)
datatype MaybeBool = NoBool | JustBool(b: bool)

datatype Out = Out(
  assessment_state: int,
  crosses: MaybeBool,
  must_disclose: MaybeBool,
  management_judgment_required: bool,
  denominator_caveat: bool,
  reconciling_item_category: MaybeStr,
  category_recognized: bool,
  entity_is_public_business_entity: bool,
  required_disaggregation: MaybeStr,
  disaggregation_citation: MaybeStr
)

const SCALE: int := 1000000
const DECIDE: int := 2
const ZERO_BASE: int := 1
const INVALID_INPUTS: int := 0

function absInt(n: int): int
{
  if n < 0 then -n else n
}

function disaggregationFor(category: MaybeStr): MaybeStr
{
  match category {
    case NoStr => NoStr
    case JustStr(c) =>
      if c == "foreign_tax_effects" then JustStr("by_jurisdiction_and_by_nature")
      else if c == "effect_of_cross_border_tax_laws" then JustStr("by_nature")
      else if c == "tax_credits" then JustStr("by_nature")
      else if c == "nontaxable_or_nondeductible_items" then JustStr("by_nature")
      else if c == "other_not_listed" then JustStr("by_nature")
      else NoStr
  }
}

function citationFor(category: MaybeStr): MaybeStr
{
  match category {
    case NoStr => NoStr
    case JustStr(c) =>
      if c == "foreign_tax_effects" then JustStr("ASC 740-10-50-12A(b)(2)")
      else if c == "effect_of_cross_border_tax_laws" then JustStr("ASC 740-10-50-12A(b)(1)")
      else if c == "tax_credits" then JustStr("ASC 740-10-50-12A(b)(1)")
      else if c == "nontaxable_or_nondeductible_items" then JustStr("ASC 740-10-50-12A(b)(1)")
      else if c == "other_not_listed" then JustStr("ASC 740-10-50-12A(b)(3)")
      else if c == "state_and_local_income_tax_net_of_federal" then JustStr("ASC 740-10-50-12A(b); ASC 740-10-50-12B")
      else JustStr("ASC 740-10-50-12A(b)")
  }
}

lemma AbsIntNonneg(n: int)
  ensures 0 <= absInt(n)
{
}

method TwinCompute(
  category_in: MaybeStr,
  category_recognized_in: bool,
  amount_scaled: int,
  pretax_scaled: int,
  rate_scaled: int,
  inputs_valid: bool,
  entity_is_public_business_entity_in: bool
) returns (o: Out)
  // SPEC S1
  ensures o.assessment_state == (if !inputs_valid then INVALID_INPUTS else (if pretax_scaled * rate_scaled == 0 then ZERO_BASE else DECIDE))
  // SPEC S2
  ensures o.crosses == (if o.assessment_state == DECIDE then JustBool(absInt(amount_scaled) * 2000 * SCALE >= absInt(pretax_scaled * rate_scaled)) else NoBool)
  // SPEC S3
  ensures o.must_disclose == (if entity_is_public_business_entity_in then o.crosses else JustBool(false))
  // SPEC S4
  ensures o.management_judgment_required == (o.assessment_state != DECIDE)
  // SPEC S5
  ensures o.denominator_caveat == (o.assessment_state == ZERO_BASE)
  // SPEC S6
  ensures o.reconciling_item_category == category_in && o.category_recognized == category_recognized_in
  // SPEC S7
  ensures o.entity_is_public_business_entity == entity_is_public_business_entity_in
  // SPEC S8
  ensures o.required_disaggregation == disaggregationFor(category_in)
  // SPEC S9
  ensures o.disaggregation_citation == citationFor(category_in)
  // SPEC S10
  ensures entity_is_public_business_entity_in && o.crosses == JustBool(true) ==> o.must_disclose == JustBool(true)
{
  AbsIntNonneg(amount_scaled);
  AbsIntNonneg(pretax_scaled * rate_scaled);
  var product := pretax_scaled * rate_scaled;
  var state := if !inputs_valid then INVALID_INPUTS else (if product == 0 then ZERO_BASE else DECIDE);
  var crosses: MaybeBool := if state == DECIDE then JustBool(absInt(amount_scaled) * 2000 * SCALE >= absInt(product)) else NoBool;
  var disclose: MaybeBool := if entity_is_public_business_entity_in then crosses else JustBool(false);
  o := Out(state, crosses, disclose,
           state != DECIDE, state == ZERO_BASE,
           category_in, category_recognized_in, entity_is_public_business_entity_in,
           disaggregationFor(category_in), citationFor(category_in));
}

method AssertSpec(
  category_in: MaybeStr,
  category_recognized_in: bool,
  amount_scaled: int,
  pretax_scaled: int,
  rate_scaled: int,
  inputs_valid: bool,
  entity_is_public_business_entity_in: bool
)
{
  var o := TwinCompute(category_in, category_recognized_in, amount_scaled,
                       pretax_scaled, rate_scaled, inputs_valid,
                       entity_is_public_business_entity_in);
  assert o.assessment_state == (if !inputs_valid then INVALID_INPUTS else (if pretax_scaled * rate_scaled == 0 then ZERO_BASE else DECIDE));
  assert o.crosses == (if o.assessment_state == DECIDE then JustBool(absInt(amount_scaled) * 2000 * SCALE >= absInt(pretax_scaled * rate_scaled)) else NoBool);
  assert o.must_disclose == (if entity_is_public_business_entity_in then o.crosses else JustBool(false));
  assert o.management_judgment_required == (o.assessment_state != DECIDE);
  assert o.denominator_caveat == (o.assessment_state == ZERO_BASE);
  assert o.reconciling_item_category == category_in && o.category_recognized == category_recognized_in;
  assert o.entity_is_public_business_entity == entity_is_public_business_entity_in;
  assert o.required_disaggregation == disaggregationFor(category_in);
  assert o.disaggregation_citation == citationFor(category_in);
  assert entity_is_public_business_entity_in && o.crosses == JustBool(true) ==> o.must_disclose == JustBool(true);
}
