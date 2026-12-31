// Target: art-186-irrbb-standardised-approach-mapper
// Exact-rational twin of compute(). See SPEC.md for the category datatype.

datatype Category = RetailTransactional | RetailNonTransactional | Wholesale | Other

function catName(c: Category): seq<char>
{
  if c == Wholesale then "wholesale"
  else if c == RetailNonTransactional then "retail_non_transactional"
  else "retail_transactional"
}

function coreCap(c: Category): real
{
  if c == Wholesale then 50.0
  else if c == RetailNonTransactional then 70.0
  else 90.0
}

function maturityCap(c: Category): real
{
  if c == Wholesale then 4.0
  else if c == RetailNonTransactional then 4.5
  else 5.0
}

datatype Out = Out(
  deposit_category: seq<char>,
  core_deposit_pct_input: real,
  core_deposit_pct_applied: real,
  core_capped: bool,
  maturity_cap_years: real,
  behavioural_mortgage_prepay_pct: real,
  behavioural_option_addon_required: bool,
  flags: seq<seq<char>>
)

lemma CoreCapBounded(c: Category)
  requires c == Wholesale || c == RetailNonTransactional || c == RetailTransactional || c == Other
  ensures 50.0 <= coreCap(c) && coreCap(c) <= 90.0
{ }

lemma MaturityCapBounded(c: Category)
  requires c == Wholesale || c == RetailNonTransactional || c == RetailTransactional || c == Other
  ensures 4.0 <= maturityCap(c) && maturityCap(c) <= 5.0
{ }

lemma CatNameIsFixedName(c: Category)
  requires c == Wholesale || c == RetailNonTransactional || c == RetailTransactional || c == Other
  ensures catName(c) == "wholesale" || catName(c) == "retail_non_transactional" || catName(c) == "retail_transactional"
{ }

lemma OtherIsRetailTransactional(c: Category)
  requires c == Other
  ensures catName(c) == catName(RetailTransactional) && coreCap(c) == coreCap(RetailTransactional) && maturityCap(c) == maturityCap(RetailTransactional)
{ }

method TwinCompute(cat: Category, core_input: real, prepay: real) returns (o: Out)
  // R1
  ensures o.deposit_category == catName(cat)
  // R2
  ensures o.core_deposit_pct_input == core_input
  // R3
  ensures o.core_deposit_pct_applied == (if core_input > coreCap(cat) then coreCap(cat) else core_input)
  // R4
  ensures o.core_capped == (core_input > coreCap(cat))
  // R5
  ensures o.maturity_cap_years == maturityCap(cat)
  // R6
  ensures o.behavioural_mortgage_prepay_pct == prepay
  // R7
  ensures o.behavioural_option_addon_required == (prepay > 0.0)
  // R8
  ensures o.flags == ["IRRBB_STANDARDISED_MAPPED"] + (if o.core_capped then ["IRRBB_NMD_CORE_CAPPED"] else []) + (if o.behavioural_option_addon_required then ["IRRBB_BEHAVIOURAL_ADDON_REQUIRED"] else [])
{
  var capped: bool := core_input > coreCap(cat);
  var applied: real := if capped then coreCap(cat) else core_input;
  var addon: bool := prepay > 0.0;
  var fl: seq<seq<char>> := ["IRRBB_STANDARDISED_MAPPED"];
  if capped { fl := fl + ["IRRBB_NMD_CORE_CAPPED"]; }
  if addon { fl := fl + ["IRRBB_BEHAVIOURAL_ADDON_REQUIRED"]; }
  o := Out(catName(cat), core_input, applied, capped, maturityCap(cat), prepay, addon, fl);
}

method TwinPostconditionConsumer(cat: Category, core_input: real, prepay: real)
{
  var o := TwinCompute(cat, core_input, prepay);
  assert o.deposit_category == catName(cat);
  assert o.core_deposit_pct_input == core_input;
  assert o.core_deposit_pct_applied == (if core_input > coreCap(cat) then coreCap(cat) else core_input);
  assert o.core_capped == (core_input > coreCap(cat));
  assert o.maturity_cap_years == maturityCap(cat);
  assert o.behavioural_mortgage_prepay_pct == prepay;
  assert o.behavioural_option_addon_required == (prepay > 0.0);
  assert o.flags == ["IRRBB_STANDARDISED_MAPPED"] + (if o.core_capped then ["IRRBB_NMD_CORE_CAPPED"] else []) + (if o.behavioural_option_addon_required then ["IRRBB_BEHAVIOURAL_ADDON_REQUIRED"] else []);
}

method ConcreteConsumer()
{
  var a := TwinCompute(RetailTransactional, 90.0, 0.0);
  assert a.deposit_category == "retail_transactional";
  assert !a.core_capped && a.core_deposit_pct_applied == 90.0;
  assert a.maturity_cap_years == 5.0;
  assert a.flags == ["IRRBB_STANDARDISED_MAPPED"];

  var b := TwinCompute(RetailNonTransactional, 70.1, 1.0);
  assert b.deposit_category == "retail_non_transactional";
  assert b.core_capped && b.core_deposit_pct_applied == 70.0;
  assert b.maturity_cap_years == 4.5;
  assert b.behavioural_option_addon_required;
  assert b.flags == ["IRRBB_STANDARDISED_MAPPED", "IRRBB_NMD_CORE_CAPPED", "IRRBB_BEHAVIOURAL_ADDON_REQUIRED"];

  var c := TwinCompute(Wholesale, 50.1, -1.0);
  assert c.deposit_category == "wholesale";
  assert c.core_capped && c.core_deposit_pct_applied == 50.0;
  assert c.maturity_cap_years == 4.0;
  assert !c.behavioural_option_addon_required;

  var d := TwinCompute(Other, 95.0, 0.0);
  assert d.deposit_category == "retail_transactional";
  assert d.core_capped && d.maturity_cap_years == 5.0;
}
