// art-648-record-model-input-lineage — strengthened Dafny model.
// IMPORTANT: On a missing field_name at attributes[i], compute() breaks out of
// the loop and KEEPS attributes[0..i-1] already accumulated (does NOT reset to []).

datatype AttrInput = AttrInput(
  is_object: bool,
  field_name: string,
  source_system: string,
  source_field: string,
  transformation_applied: string,
  sensitivity_tier: string
)

datatype AttrOutput = AttrOutput(
  field_name: string,
  source_system: string,
  source_field: string,
  transformation_applied: string,
  sensitivity_tier: string
)

datatype RawRunRef = RawRunRef(is_object: bool, execution_hash: string, tool_id: string)
datatype RunRef = RunRef(present: bool, execution_hash: string, tool_id: string)
datatype NotProvenEntry = NotProvenEntry(item: string, detail: string)

datatype Input = Input(
  model_id: string,
  as_of_date: string,
  raw_attributes: seq<AttrInput>,
  run_ref: RawRunRef
)

datatype Output = Output(
  model_id: string,
  as_of_date: string,
  structural_error: string,
  run_ref: RunRef,
  attributes: seq<AttrOutput>,
  attribute_count: nat,
  unmapped_attribute_count: nat,
  not_proven: seq<NotProvenEntry>,
  fence: string,
  regulatory_framework: string
)

const FENCE: string := "Attributes are supplied and asserted by the caller. This kernel never fetches or validates against a live data warehouse or source system (zero-egress). An attribute declared without a source_system is a legitimate finding (unmapped_attribute_count), never silently dropped or treated as an error."
const REG_FRAMEWORK: string := "ECB Guide on effective risk data aggregation and risk reporting (May 2024) §3.4(3) requires complete, up-to-date data lineages on data attribute level for risk indicators and their critical data elements; this receipt evidences one such lineage assertion. SR 26-2 (effective 2026-04-17) scopes the model-risk context this attribute set feeds to conventional quantitative models only."

const NP_0_ITEM: string := "Source-system accuracy"
const NP_0_DETAIL: string := "Every attribute (source_system, source_field, transformation_applied) is caller-supplied and asserted. This kernel performs no lookup against a live data warehouse, catalog, or source system (zero-egress) and does not verify these values against any external source."
const NP_1_ITEM: string := "Model-run correctness"
const NP_1_DETAIL: string := "This node attests attribute-level lineage only. Whether the model run that consumed these attributes computed correctly is scored separately by art-451-model-outcome-analysis / art-488-model-replication-diff, never by this receipt."
const NP_2_ITEM: string := "Referenced-artifact authenticity"
const NP_2_DETAIL: string := "run_ref, when supplied, is a caller-supplied {tool_id, execution_hash} pair, asserted and digested into this receipt. This node performs no lookup against a live artifact store and does not itself verify that the cited hash corresponds to a real, still-valid upstream artifact."
const NP_3_ITEM: string := "RDARR / BCBS 239 compliance"
const NP_3_DETAIL: string := "This receipt evidences one attribute-lineage assertion. It has no bearing on whether the underlying model is fit for use and does not itself satisfy RDARR or BCBS 239 -- those are firm-level governance obligations this document evidences a piece of, never fulfills."

function NatToStr(n: nat): string
{
  if n < 10 then ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"][n]
  else NatToStr(n / 10) + ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"][n % 10]
}

function NormalizeRunRef(r: RawRunRef): RunRef
{
  if r.is_object && r.execution_hash != "" then RunRef(true, r.execution_hash, r.tool_id)
  else RunRef(false, "", "")
}

function MapAttr(a: AttrInput): AttrOutput
{
  AttrOutput(
    a.field_name,
    a.source_system,
    a.source_field,
    if a.transformation_applied == "" then "as-is" else a.transformation_applied,
    a.sensitivity_tier
  )
}

function FirstBadAttrIdx(xs: seq<AttrInput>): nat
  ensures FirstBadAttrIdx(xs) <= |xs|
  ensures forall k :: 0 <= k < FirstBadAttrIdx(xs) ==> xs[k].is_object && xs[k].field_name != ""
  ensures FirstBadAttrIdx(xs) < |xs| ==> (!xs[FirstBadAttrIdx(xs)].is_object || xs[FirstBadAttrIdx(xs)].field_name == "")
{
  if |xs| == 0 then 0
  else if !xs[0].is_object || xs[0].field_name == "" then 0
  else 1 + FirstBadAttrIdx(xs[1..])
}

function ExpectedAttrs(xs: seq<AttrInput>): seq<AttrOutput>
  ensures |ExpectedAttrs(xs)| == FirstBadAttrIdx(xs)
  ensures forall k :: 0 <= k < |ExpectedAttrs(xs)| ==> ExpectedAttrs(xs)[k] == MapAttr(xs[k])
{
  if |xs| == 0 then []
  else if !xs[0].is_object || xs[0].field_name == "" then []
  else [MapAttr(xs[0])] + ExpectedAttrs(xs[1..])
}

function ExpectedErr(inp: Input): string
{
  if inp.model_id == "" then "model_id is required."
  else if inp.as_of_date == "" then "as_of_date is required."
  else if |inp.raw_attributes| == 0 then "attributes must be a non-empty array."
  else if FirstBadAttrIdx(inp.raw_attributes) < |inp.raw_attributes| then "attributes[" + NatToStr(FirstBadAttrIdx(inp.raw_attributes)) + "] is missing required field_name."
  else ""
}

function CountUnmapped(xs: seq<AttrOutput>): nat
{
  if |xs| == 0 then 0
  else (if xs[0].source_system == "" then 1 else 0) + CountUnmapped(xs[1..])
}

lemma CountUnmappedAppend(xs: seq<AttrOutput>, a: AttrOutput)
  ensures CountUnmapped(xs + [a]) == CountUnmapped(xs) + (if a.source_system == "" then 1 else 0)
{
  if |xs| == 0 {
  } else {
    assert (xs + [a])[1..] == xs[1..] + [a];
    CountUnmappedAppend(xs[1..], a);
  }
}

lemma LemmaFirstBadEq(xs: seq<AttrInput>, i: nat)
  requires i <= |xs|
  requires forall k :: 0 <= k < i ==> xs[k].is_object && xs[k].field_name != ""
  requires i == |xs| || !xs[i].is_object || xs[i].field_name == ""
  ensures FirstBadAttrIdx(xs) == i
{
  if i == 0 {
  } else {
    LemmaFirstBadEq(xs[1..], i - 1);
  }
}

method TwinCompute(inp: Input) returns (o: Output)
  ensures o.model_id == inp.model_id && o.as_of_date == inp.as_of_date
  ensures o.structural_error == ExpectedErr(inp)
  ensures o.run_ref == (if ExpectedErr(inp) == "" then NormalizeRunRef(inp.run_ref) else RunRef(false, "", ""))
  ensures o.attributes == (if inp.model_id == "" || inp.as_of_date == "" || |inp.raw_attributes| == 0 then [] else ExpectedAttrs(inp.raw_attributes))
  ensures o.attribute_count == |o.attributes|
  ensures o.unmapped_attribute_count == CountUnmapped(o.attributes)
  ensures 0 <= o.unmapped_attribute_count <= o.attribute_count
  ensures forall i :: 0 <= i < |o.attributes| ==> o.attributes[i].field_name != ""
  ensures forall i :: 0 <= i < |o.attributes| ==> o.attributes[i].transformation_applied != ""
  ensures |o.not_proven| == 4
  ensures o.not_proven[0] == NotProvenEntry("Source-system accuracy", "Every attribute (source_system, source_field, transformation_applied) is caller-supplied and asserted. This kernel performs no lookup against a live data warehouse, catalog, or source system (zero-egress) and does not verify these values against any external source.")
  ensures o.not_proven[1] == NotProvenEntry("Model-run correctness", "This node attests attribute-level lineage only. Whether the model run that consumed these attributes computed correctly is scored separately by art-451-model-outcome-analysis / art-488-model-replication-diff, never by this receipt.")
  ensures o.not_proven[2] == NotProvenEntry("Referenced-artifact authenticity", "run_ref, when supplied, is a caller-supplied {tool_id, execution_hash} pair, asserted and digested into this receipt. This node performs no lookup against a live artifact store and does not itself verify that the cited hash corresponds to a real, still-valid upstream artifact.")
  ensures o.not_proven[3] == NotProvenEntry("RDARR / BCBS 239 compliance", "This receipt evidences one attribute-lineage assertion. It has no bearing on whether the underlying model is fit for use and does not itself satisfy RDARR or BCBS 239 -- those are firm-level governance obligations this document evidences a piece of, never fulfills.")
  ensures o.fence == "Attributes are supplied and asserted by the caller. This kernel never fetches or validates against a live data warehouse or source system (zero-egress). An attribute declared without a source_system is a legitimate finding (unmapped_attribute_count), never silently dropped or treated as an error."
  ensures o.regulatory_framework == "ECB Guide on effective risk data aggregation and risk reporting (May 2024) §3.4(3) requires complete, up-to-date data lineages on data attribute level for risk indicators and their critical data elements; this receipt evidences one such lineage assertion. SR 26-2 (effective 2026-04-17) scopes the model-risk context this attribute set feeds to conventional quantitative models only."
{
  var err := "";
  if inp.model_id == "" {
    err := "model_id is required.";
  } else if inp.as_of_date == "" {
    err := "as_of_date is required.";
  } else if |inp.raw_attributes| == 0 {
    err := "attributes must be a non-empty array.";
  }

  var attrs: seq<AttrOutput> := [];
  var unmapped: nat := 0;
  if err == "" {
    var i: nat := 0;
    while i < |inp.raw_attributes|
      invariant 0 <= i <= |inp.raw_attributes|
      invariant |attrs| == i
      invariant unmapped == CountUnmapped(attrs)
      invariant unmapped <= i
      invariant forall k :: 0 <= k < i ==> inp.raw_attributes[k].is_object && inp.raw_attributes[k].field_name != ""
      invariant forall k :: 0 <= k < i ==> attrs[k] == MapAttr(inp.raw_attributes[k])
      invariant forall k :: 0 <= k < i ==> attrs[k].field_name != "" && attrs[k].transformation_applied != ""
    {
      var a := inp.raw_attributes[i];
      if !a.is_object || a.field_name == "" {
        err := "attributes[" + NatToStr(i) + "] is missing required field_name.";
        break;
      }
      var tr := if a.transformation_applied == "" then "as-is" else a.transformation_applied;
      var outAttr := AttrOutput(a.field_name, a.source_system, a.source_field, tr, a.sensitivity_tier);
      CountUnmappedAppend(attrs, outAttr);
      attrs := attrs + [outAttr];
      if a.source_system == "" {
        unmapped := unmapped + 1;
      }
      i := i + 1;
    }
    LemmaFirstBadEq(inp.raw_attributes, i);
    assert attrs == ExpectedAttrs(inp.raw_attributes);
  }

  var rref := if err == "" then NormalizeRunRef(inp.run_ref) else RunRef(false, "", "");
  var np := [
    NotProvenEntry(NP_0_ITEM, NP_0_DETAIL),
    NotProvenEntry(NP_1_ITEM, NP_1_DETAIL),
    NotProvenEntry(NP_2_ITEM, NP_2_DETAIL),
    NotProvenEntry(NP_3_ITEM, NP_3_DETAIL)
  ];
  o := Output(inp.model_id, inp.as_of_date, err, rref, attrs, |attrs|, unmapped, np, FENCE, REG_FRAMEWORK);
}

method TwinComputeFull(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
  assert o.structural_error == ExpectedErr(inp);
  assert o.attribute_count == |o.attributes|;
  assert o.unmapped_attribute_count == CountUnmapped(o.attributes);
  assert 0 <= o.unmapped_attribute_count <= o.attribute_count;
  assert (o.structural_error == "") ==> (o.run_ref == NormalizeRunRef(inp.run_ref));
  assert (o.structural_error != "") ==> (o.run_ref == RunRef(false, "", ""));
  assert |o.not_proven| == 4;
}

lemma WitnessPartialAttributesKept()
  ensures CountUnmapped([AttrOutput("a", "", "", "as-is", "")]) == 1
  ensures FirstBadAttrIdx([AttrInput(true, "a", "", "", "", ""), AttrInput(true, "", "core", "c1", "", "")]) == 1
  ensures NatToStr(0) == "0" && NatToStr(1) == "1"
  ensures ExpectedErr(Input("m", "2026-01-01", [AttrInput(true, "a", "", "", "", ""), AttrInput(true, "", "core", "c1", "", "")], RawRunRef(false, "", ""))) == "attributes[" + "1" + "] is missing required field_name."
{
}

lemma WitnessAllMapped()
  ensures CountUnmapped([AttrOutput("a", "core", "col1", "as-is", "low"), AttrOutput("b", "crm", "col2", "hash", "high")]) == 0
{
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(inp: Input)
{
  var o := TwinCompute(inp);
  assert o.model_id == inp.model_id && o.as_of_date == inp.as_of_date;
  assert o.structural_error == ExpectedErr(inp);
  assert o.run_ref == (if ExpectedErr(inp) == "" then NormalizeRunRef(inp.run_ref) else RunRef(false, "", ""));
  assert o.attributes == (if inp.model_id == "" || inp.as_of_date == "" || |inp.raw_attributes| == 0 then [] else ExpectedAttrs(inp.raw_attributes));
  assert o.attribute_count == |o.attributes|;
  assert o.unmapped_attribute_count == CountUnmapped(o.attributes);
  assert 0 <= o.unmapped_attribute_count <= o.attribute_count;
  assert forall i :: 0 <= i < |o.attributes| ==> o.attributes[i].field_name != "";
  assert forall i :: 0 <= i < |o.attributes| ==> o.attributes[i].transformation_applied != "";
  assert |o.not_proven| == 4;
  assert o.not_proven[0] == NotProvenEntry("Source-system accuracy", "Every attribute (source_system, source_field, transformation_applied) is caller-supplied and asserted. This kernel performs no lookup against a live data warehouse, catalog, or source system (zero-egress) and does not verify these values against any external source.");
  assert o.not_proven[1] == NotProvenEntry("Model-run correctness", "This node attests attribute-level lineage only. Whether the model run that consumed these attributes computed correctly is scored separately by art-451-model-outcome-analysis / art-488-model-replication-diff, never by this receipt.");
  assert o.not_proven[2] == NotProvenEntry("Referenced-artifact authenticity", "run_ref, when supplied, is a caller-supplied {tool_id, execution_hash} pair, asserted and digested into this receipt. This node performs no lookup against a live artifact store and does not itself verify that the cited hash corresponds to a real, still-valid upstream artifact.");
  assert o.not_proven[3] == NotProvenEntry("RDARR / BCBS 239 compliance", "This receipt evidences one attribute-lineage assertion. It has no bearing on whether the underlying model is fit for use and does not itself satisfy RDARR or BCBS 239 -- those are firm-level governance obligations this document evidences a piece of, never fulfills.");
  assert o.fence == "Attributes are supplied and asserted by the caller. This kernel never fetches or validates against a live data warehouse or source system (zero-egress). An attribute declared without a source_system is a legitimate finding (unmapped_attribute_count), never silently dropped or treated as an error.";
  assert o.regulatory_framework == "ECB Guide on effective risk data aggregation and risk reporting (May 2024) §3.4(3) requires complete, up-to-date data lineages on data attribute level for risk indicators and their critical data elements; this receipt evidences one such lineage assertion. SR 26-2 (effective 2026-04-17) scopes the model-risk context this attribute set feeds to conventional quantitative models only.";
}
