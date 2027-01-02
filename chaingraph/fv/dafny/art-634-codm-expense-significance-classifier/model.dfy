// Dafny model of art-634-codm-expense-significance-classifier (compute()).
// The kernel has no arithmetic. All decisions are boolean/string logic on the
// raw JSON inputs. RawB carries the JSON type tag and the String() text of each
// raw input value; the model owns every test, default and classification.
// No real, no quantifiers, no verification escapes.

const DUTIES: string := "This node classifies one candidate expense. ASC 280-10-50-26B separately requires an amount and a qualitative description of other segment items for each reportable segment, and ASC 280-10-50-26C requires that disclosure even when no significant expense categories are reported for a segment, together with an explanation of the nature of the expense information the chief operating decision maker uses to manage that segment (ASC 280-10-55-15G). Those are per-segment duties decided across all of a segment expenses, not from any single candidate, and are not decided here."

const BUCKET_C: string := "ASC 280-10-50-26B(c) covers a segment gains, losses or other amounts included in the reported measure of profit or loss rather than expense categories, so it is outside the subject of this node and is never returned."

const KEYS: seq<string> := [
  "revenues_from_external_customers",
  "intersegment_revenues",
  "interest_revenue",
  "interest_expense",
  "depreciation_depletion_amortization",
  "unusual_items",
  "equity_in_net_income_of_equity_method_investees",
  "income_tax_expense_or_benefit",
  "significant_noncash_items_other_than_dda"
]

datatype RawB = RawB(tag: string, text: string)

datatype Out = Out(
  included_in_segment_profit_measure: bool,
  regularly_provided_to_codm: bool,
  easily_computable_from_codm_information: bool,
  assessed_significant: bool,
  specified_item_50_22: string,
  input_outside_declared_domain: bool,
  evaluated_under_50_26A: bool,
  must_disclose_separately_50_26A: bool,
  folds_into_other_segment_items_50_26B: bool,
  other_segment_items_buckets: seq<string>,
  outside_significant_expense_principle: bool,
  separate_disclosure_required_50_22: bool,
  citation: string,
  basis: string,
  segment_level_duties_not_decided_here: string,
  bucket_c_scope_note: string,
  specified_item_defaulted: bool,
  echo_input: bool
)

// raw_item = pp.specified_item_50_22 ?? 'none'
function RawIsNullish(r: RawB): bool {
  r.tag == "null" || r.tag == "undefined"
}

// true when the effective raw_item value is the string 'none'
function IsStringNone(r: RawB): bool {
  RawIsNullish(r) || (r.tag == "string" && r.text == "none")
}

// SPECIFIED_ITEMS_50_22[raw_item], keyed by the coerced property text
function KeyCitation(t: string): string {
  if t == "revenues_from_external_customers" then "ASC 280-10-50-22(a)"
  else if t == "intersegment_revenues" then "ASC 280-10-50-22(b)"
  else if t == "interest_revenue" then "ASC 280-10-50-22(c)"
  else if t == "interest_expense" then "ASC 280-10-50-22(d)"
  else if t == "depreciation_depletion_amortization" then "ASC 280-10-50-22(e)"
  else if t == "unusual_items" then "ASC 280-10-50-22(f)"
  else if t == "equity_in_net_income_of_equity_method_investees" then "ASC 280-10-50-22(g)"
  else if t == "income_tax_expense_or_benefit" then "ASC 280-10-50-22(h)"
  else if t == "significant_noncash_items_other_than_dda" then "ASC 280-10-50-22(j)"
  else ""
}

// ASC 280-10-50-26B other segment items buckets, in push order
function Buckets(inc: bool, reg: bool, easy: bool, sig: bool, isItem: bool): seq<string> {
  if inc && !((reg || easy) && sig) then
    (if !reg then ["ASC 280-10-50-26B(a)"] else []) + ["ASC 280-10-50-26B(b)"] + (if isItem then ["ASC 280-10-50-26B(d)"] else [])
  else []
}

// citations.join('; ') in kernel push order
function Citation(inc: bool, reg: bool, easy: bool, sig: bool, isItem: bool, interest: bool, keyCit: string): string {
  "ASC 280-10-50-26A" + (if !reg && easy then "; ASC 280-10-55-15A; ASC 280-10-55-15B" else "") + (if inc && !((reg || easy) && sig) then (if !reg then "; ASC 280-10-50-26B(a)" else "") + "; ASC 280-10-50-26B(b)" + (if isItem then "; ASC 280-10-50-26B(d)" else "") else "") + (if isItem then "; " + keyCit else "") + (if interest then "; ASC 280-10-50-24" else "")
}

// basis text, branch order of the kernel
function Basis(inc: bool, reg: bool, easy: bool, sig: bool, isItem: bool): string {
  if inc && (reg || easy) && sig then
    "Disclosed separately for this reportable segment under ASC 280-10-50-26A: the expense is included in the reported measure of segment profit or loss, it "
      + (if reg then "is regularly provided to the chief operating decision maker" else "is easily computable from information regularly provided to the chief operating decision maker under ASC 280-10-55-15A and 55-15B")
      + ", and the entity has assessed the category as significant. This node did not compute that significance assessment and the Update states no benchmark for it."
  else if inc then
    "Included in other segment items under ASC 280-10-50-26B rather than disclosed separately. The expense sits inside the reported measure of segment profit or loss but "
      + (if !(reg || easy) then "is neither regularly provided to the chief operating decision maker nor easily computable from information that is, so ASC 280-10-50-26A never evaluates it" else "the entity has not assessed the category as significant")
      + ". Other segment items is a reconciling residual, so nothing inside the reported measure is excluded from disclosure entirely."
  else
    "Outside the significant expense principle: the expense is not included in the reported measure of segment profit or loss, so neither ASC 280-10-50-26A nor ASC 280-10-50-26B reaches it. "
      + (if isItem && reg then "It remains separately disclosable under ASC 280-10-50-22, which applies when a specified amount is included in the measure of segment profit or loss or is otherwise regularly provided to the chief operating decision maker even if not included in that measure." else "No ASC 280-10-50-22 specified-item duty arises on these inputs either.")
}

method TwinCompute(inc: RawB, reg: RawB, easy: RawB, sig: RawB, item: RawB) returns (o: Out)
  ensures o.included_in_segment_profit_measure == (inc.tag == "boolean" && inc.text == "true")
  ensures o.regularly_provided_to_codm == (reg.tag == "boolean" && reg.text == "true")
  ensures o.easily_computable_from_codm_information == (easy.tag == "boolean" && easy.text == "true")
  ensures o.assessed_significant == (sig.tag == "boolean" && sig.text == "true")
  ensures o.specified_item_50_22 == (if RawIsNullish(item) then "none" else item.text)
  ensures o.specified_item_defaulted == RawIsNullish(item)
  ensures o.echo_input == (!RawIsNullish(item) && item.tag != "string")
  ensures o.input_outside_declared_domain == !(IsStringNone(item) || item.text in KEYS)
  ensures o.evaluated_under_50_26A == (o.included_in_segment_profit_measure && (o.regularly_provided_to_codm || o.easily_computable_from_codm_information))
  ensures o.must_disclose_separately_50_26A == (o.evaluated_under_50_26A && o.assessed_significant)
  ensures o.folds_into_other_segment_items_50_26B == (o.included_in_segment_profit_measure && !o.must_disclose_separately_50_26A)
  ensures o.other_segment_items_buckets == Buckets(o.included_in_segment_profit_measure, o.regularly_provided_to_codm, o.easily_computable_from_codm_information, o.assessed_significant, o.specified_item_50_22 in KEYS)
  ensures o.outside_significant_expense_principle == !o.included_in_segment_profit_measure
  ensures o.separate_disclosure_required_50_22 == ((o.specified_item_50_22 in KEYS) && (o.included_in_segment_profit_measure || o.regularly_provided_to_codm))
  ensures o.citation == Citation(o.included_in_segment_profit_measure, o.regularly_provided_to_codm, o.easily_computable_from_codm_information, o.assessed_significant, o.specified_item_50_22 in KEYS, item.tag == "string" && item.text == "interest_expense", KeyCitation(o.specified_item_50_22))
  ensures o.basis == Basis(o.included_in_segment_profit_measure, o.regularly_provided_to_codm, o.easily_computable_from_codm_information, o.assessed_significant, o.specified_item_50_22 in KEYS)
  ensures o.segment_level_duties_not_decided_here == DUTIES
  ensures o.bucket_c_scope_note == BUCKET_C
{
  var incB := inc.tag == "boolean" && inc.text == "true";
  var regB := reg.tag == "boolean" && reg.text == "true";
  var easyB := easy.tag == "boolean" && easy.text == "true";
  var sigB := sig.tag == "boolean" && sig.text == "true";
  var defaulted := RawIsNullish(item);
  var echoIn := !defaulted && item.tag != "string";
  var isNoneStr := defaulted || (item.tag == "string" && item.text == "none");
  var inKeys := item.text in KEYS;
  var isItem := !isNoneStr && inKeys;
  var outDom := !(isNoneStr || inKeys);
  var effItem := if defaulted then "none" else item.text;
  var evald := incB && (regB || easyB);
  var mustD := evald && sigB;
  var foldsB := incB && !mustD;
  var buckets := Buckets(incB, regB, easyB, sigB, isItem);
  var sep := isItem && (incB || regB);
  var interest := item.tag == "string" && item.text == "interest_expense";
  var cit := Citation(incB, regB, easyB, sigB, isItem, interest, KeyCitation(effItem));
  var bas := Basis(incB, regB, easyB, sigB, isItem);
  o := Out(incB, regB, easyB, sigB, effItem, outDom, evald, mustD, foldsB, buckets, !incB, sep, cit, bas, DUTIES, BUCKET_C, defaulted, echoIn);
}

method TwinComputeFull(inc: RawB, reg: RawB, easy: RawB, sig: RawB, item: RawB) returns (o: Out)
{
  o := TwinCompute(inc, reg, easy, sig, item);
}

method AssertSpec(inc: RawB, reg: RawB, easy: RawB, sig: RawB, item: RawB)
{
  var o := TwinCompute(inc, reg, easy, sig, item);
  assert o.included_in_segment_profit_measure == (inc.tag == "boolean" && inc.text == "true");
  assert o.regularly_provided_to_codm == (reg.tag == "boolean" && reg.text == "true");
  assert o.easily_computable_from_codm_information == (easy.tag == "boolean" && easy.text == "true");
  assert o.assessed_significant == (sig.tag == "boolean" && sig.text == "true");
  assert o.specified_item_50_22 == (if RawIsNullish(item) then "none" else item.text);
  assert o.specified_item_defaulted == RawIsNullish(item);
  assert o.echo_input == (!RawIsNullish(item) && item.tag != "string");
  assert o.input_outside_declared_domain == !(IsStringNone(item) || item.text in KEYS);
  assert o.evaluated_under_50_26A == (o.included_in_segment_profit_measure && (o.regularly_provided_to_codm || o.easily_computable_from_codm_information));
  assert o.must_disclose_separately_50_26A == (o.evaluated_under_50_26A && o.assessed_significant);
  assert o.folds_into_other_segment_items_50_26B == (o.included_in_segment_profit_measure && !o.must_disclose_separately_50_26A);
  assert o.outside_significant_expense_principle == !o.included_in_segment_profit_measure;
  assert o.separate_disclosure_required_50_22 == ((o.specified_item_50_22 in KEYS) && (o.included_in_segment_profit_measure || o.regularly_provided_to_codm));
  assert o.citation == Citation(o.included_in_segment_profit_measure, o.regularly_provided_to_codm, o.easily_computable_from_codm_information, o.assessed_significant, o.specified_item_50_22 in KEYS, item.tag == "string" && item.text == "interest_expense", KeyCitation(o.specified_item_50_22));
  assert o.basis == Basis(o.included_in_segment_profit_measure, o.regularly_provided_to_codm, o.easily_computable_from_codm_information, o.assessed_significant, o.specified_item_50_22 in KEYS);
  assert o.segment_level_duties_not_decided_here == DUTIES;
  assert o.bucket_c_scope_note == BUCKET_C;
}

// ---- non-vacuous witness lemmas ----

lemma WitnessBuckets()
  ensures Buckets(true, false, false, false, true) == ["ASC 280-10-50-26B(a)", "ASC 280-10-50-26B(b)", "ASC 280-10-50-26B(d)"]
  ensures Buckets(true, false, false, false, false) == ["ASC 280-10-50-26B(a)", "ASC 280-10-50-26B(b)"]
  ensures Buckets(true, true, false, false, false) == ["ASC 280-10-50-26B(b)"]
  ensures Buckets(true, false, true, true, false) == []
  ensures Buckets(false, true, false, true, true) == []
{}

lemma WitnessRawInputs()
  ensures RawIsNullish(RawB("undefined", "undefined"))
  ensures RawIsNullish(RawB("null", "null"))
  ensures !RawIsNullish(RawB("string", "none"))
  ensures IsStringNone(RawB("undefined", "undefined"))
  ensures IsStringNone(RawB("string", "none"))
  ensures !IsStringNone(RawB("string", "interest_expense"))
  ensures KeyCitation("revenues_from_external_customers") == "ASC 280-10-50-22(a)"
  ensures KeyCitation("significant_noncash_items_other_than_dda") == "ASC 280-10-50-22(j)"
  ensures KeyCitation("not_a_key") == ""
{}

method ConcretePins()
{
  // ASC 280-10-55-15B cost of sales: easily computable route, significant.
  var a := TwinCompute(RawB("boolean", "true"), RawB("boolean", "false"), RawB("boolean", "true"), RawB("boolean", "true"), RawB("string", "none"));
  assert a.must_disclose_separately_50_26A;
  assert a.other_segment_items_buckets == [];
  assert !a.input_outside_declared_domain;
  assert !a.specified_item_defaulted;
  // ASC 280-10-50-26B(d): income tax expense in the measure, not provided, not significant.
  var b := TwinCompute(RawB("boolean", "true"), RawB("boolean", "false"), RawB("boolean", "false"), RawB("boolean", "false"), RawB("string", "income_tax_expense_or_benefit"));
  assert b.folds_into_other_segment_items_50_26B;
  assert b.other_segment_items_buckets == ["ASC 280-10-50-26B(a)", "ASC 280-10-50-26B(b)", "ASC 280-10-50-26B(d)"];
  assert b.separate_disclosure_required_50_22;
  // Outside the measure, specified item regularly provided, interest expense.
  var c := TwinCompute(RawB("boolean", "false"), RawB("boolean", "true"), RawB("boolean", "false"), RawB("boolean", "false"), RawB("string", "interest_expense"));
  assert c.outside_significant_expense_principle;
  assert c.separate_disclosure_required_50_22;
  assert c.other_segment_items_buckets == [];
  // Missing specified item defaults to none inside the model.
  var d := TwinCompute(RawB("boolean", "true"), RawB("boolean", "false"), RawB("boolean", "false"), RawB("boolean", "false"), RawB("undefined", "undefined"));
  assert d.specified_item_50_22 == "none";
  assert d.specified_item_defaulted;
  assert !d.input_outside_declared_domain;
  // Unknown string item is out of domain and echoed.
  var e := TwinCompute(RawB("string", "true"), RawB("boolean", "false"), RawB("boolean", "false"), RawB("boolean", "false"), RawB("string", "bogus"));
  assert !e.included_in_segment_profit_measure;
  assert e.input_outside_declared_domain;
  assert e.specified_item_50_22 == "bogus";
  // Property-key coercion: an array whose text is a declared key is a declared item.
  var f := TwinCompute(RawB("boolean", "true"), RawB("boolean", "true"), RawB("boolean", "false"), RawB("boolean", "true"), RawB("object", "interest_expense"));
  assert f.must_disclose_separately_50_26A;
  assert !f.input_outside_declared_domain;
  assert f.specified_item_50_22 == "interest_expense";
}
