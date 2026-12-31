// Mechanical proof model; no human wrote the spec.
// Exact decision twin: seven pre-classified boolean checks over a fixed seq.
// No float types; score is an integer computed on exact rationals.

datatype Check = Check(name: seq<char>, pass: bool)
datatype Flag = Assessed | CompleteFlag | IncompleteFlag
datatype Out = Out(
  complete: bool, completeness_score: int, fields_checked: int,
  fields_passed: int, gaps: seq<seq<char>>, flags: seq<Flag>)

function ChecksOf(c1: bool, c2: bool, c3: bool, c4: bool, c5: bool, c6: bool, c7: bool): seq<Check>
{
  [Check("intended_use", c1), Check("affected_stakeholders", c2),
   Check("risk_treatment_defined", c3), Check("monitoring_plan", c4),
   Check("approval_documented", c5), Check("risk_categories", c6),
   Check("data_sources_listed", c7)]
}

function PassCount(s: seq<Check>, i: int): int
  decreases |s| - i
{
  if i < 0 || i >= |s| then 0
  else (if s[i].pass then 1 else 0) + PassCount(s, i + 1)
}

function GapSeq(s: seq<Check>, i: int): seq<seq<char>>
  decreases |s| - i
{
  if i < 0 || i >= |s| then []
  else (if s[i].pass then [] else [s[i].name]) + GapSeq(s, i + 1)
}

method TwinCompute(c1: bool, c2: bool, c3: bool, c4: bool, c5: bool, c6: bool, c7: bool)
  returns (o: Out)
  ensures o.fields_checked == 7 // R1
  ensures o.fields_passed == PassCount(ChecksOf(c1, c2, c3, c4, c5, c6, c7), 0) // R2
  ensures o.completeness_score == (((PassCount(ChecksOf(c1, c2, c3, c4, c5, c6, c7), 0) as real) * 100.0 / 7.0 + 0.5).Floor) // R3
  ensures o.complete == (PassCount(ChecksOf(c1, c2, c3, c4, c5, c6, c7), 0) == 7) // R4
  ensures o.gaps == GapSeq(ChecksOf(c1, c2, c3, c4, c5, c6, c7), 0) // R5
  ensures o.flags == [Assessed] + (if o.complete then [CompleteFlag] else [IncompleteFlag]) // R6
{
  var checks := ChecksOf(c1, c2, c3, c4, c5, c6, c7);
  var passed := PassCount(checks, 0);
  var score := (((passed as real) * 100.0 / 7.0 + 0.5).Floor);
  var gaps := GapSeq(checks, 0);
  var complete := passed == 7;
  var flags := [Assessed] + (if complete then [CompleteFlag] else [IncompleteFlag]);
  o := Out(complete, score, 7, passed, gaps, flags);
}

// Consumer pins every TwinCompute postcondition verbatim.
method TwinPostconditionConsumer(c1: bool, c2: bool, c3: bool, c4: bool, c5: bool, c6: bool, c7: bool)
{
  var o := TwinCompute(c1, c2, c3, c4, c5, c6, c7);
  assert o.fields_checked == 7; // R1
  assert o.fields_passed == PassCount(ChecksOf(c1, c2, c3, c4, c5, c6, c7), 0); // R2
  assert o.completeness_score == (((PassCount(ChecksOf(c1, c2, c3, c4, c5, c6, c7), 0) as real) * 100.0 / 7.0 + 0.5).Floor); // R3
  assert o.complete == (PassCount(ChecksOf(c1, c2, c3, c4, c5, c6, c7), 0) == 7); // R4
  assert o.gaps == GapSeq(ChecksOf(c1, c2, c3, c4, c5, c6, c7), 0); // R5
  assert o.flags == [Assessed] + (if o.complete then [CompleteFlag] else [IncompleteFlag]); // R6
}

// Raw wrappers. A missing field becomes NoStr, NoList or NoBool, matching the
// kernel's assessment = {} default. The driver only wraps after its JSON type
// conversion, so every check the kernel decides stays inside Dafny.
datatype RawStr = NoStr | SomeStr(s: seq<char>)
datatype RawList = NoList | SomeList(xs: seq<seq<char>>)
datatype RawBool = NoBool | SomeBool(b: bool)

function HasVisibleChar(c: char): bool
{
  c > ' '
}

function TextNonEmpty(r: RawStr): bool
{
  if r.SomeStr? then (exists i :: 0 <= i < |r.s| && HasVisibleChar(r.s[i])) else false
}

function ListNonEmpty(r: RawList): bool
{
  if r.SomeList? then |r.xs| >= 1 else false
}

function BoolTrue(r: RawBool): bool
{
  if r.SomeBool? then r.b else false
}

function RawChecks(
  intended_use: RawStr, affected_stakeholders: RawList,
  risk_treatment_defined: RawBool, monitoring_plan: RawStr,
  approval_documented: RawBool, risk_categories: RawList,
  data_sources_listed: RawBool): seq<Check>
{
  [Check("intended_use", TextNonEmpty(intended_use)),
   Check("affected_stakeholders", ListNonEmpty(affected_stakeholders)),
   Check("risk_treatment_defined", BoolTrue(risk_treatment_defined)),
   Check("monitoring_plan", TextNonEmpty(monitoring_plan)),
   Check("approval_documented", BoolTrue(approval_documented)),
   Check("risk_categories", ListNonEmpty(risk_categories)),
   Check("data_sources_listed", BoolTrue(data_sources_listed))]
}

lemma RawChecksBridge(
  intended_use: RawStr, affected_stakeholders: RawList,
  risk_treatment_defined: RawBool, monitoring_plan: RawStr,
  approval_documented: RawBool, risk_categories: RawList,
  data_sources_listed: RawBool)
  requires true
  ensures RawChecks(intended_use, affected_stakeholders, risk_treatment_defined, monitoring_plan, approval_documented, risk_categories, data_sources_listed) == ChecksOf(TextNonEmpty(intended_use), ListNonEmpty(affected_stakeholders), BoolTrue(risk_treatment_defined), TextNonEmpty(monitoring_plan), BoolTrue(approval_documented), ListNonEmpty(risk_categories), BoolTrue(data_sources_listed))
{
}

method TwinComputeRaw(
  intended_use: RawStr, affected_stakeholders: RawList,
  risk_treatment_defined: RawBool, monitoring_plan: RawStr,
  approval_documented: RawBool, risk_categories: RawList,
  data_sources_listed: RawBool)
  returns (o: Out)
  ensures o.fields_checked == 7 // SPEC R1
  ensures o.fields_passed == PassCount(RawChecks(intended_use, affected_stakeholders, risk_treatment_defined, monitoring_plan, approval_documented, risk_categories, data_sources_listed), 0) // SPEC R2
  ensures o.completeness_score == (((PassCount(RawChecks(intended_use, affected_stakeholders, risk_treatment_defined, monitoring_plan, approval_documented, risk_categories, data_sources_listed), 0) as real) * 100.0 / 7.0 + 0.5).Floor) // SPEC R3
  ensures o.complete == (PassCount(RawChecks(intended_use, affected_stakeholders, risk_treatment_defined, monitoring_plan, approval_documented, risk_categories, data_sources_listed), 0) == 7) // SPEC R4
  ensures o.gaps == GapSeq(RawChecks(intended_use, affected_stakeholders, risk_treatment_defined, monitoring_plan, approval_documented, risk_categories, data_sources_listed), 0) // SPEC R5
  ensures o.flags == [Assessed] + (if o.complete then [CompleteFlag] else [IncompleteFlag]) // SPEC R6
{
  var c1 := TextNonEmpty(intended_use);
  var c2 := ListNonEmpty(affected_stakeholders);
  var c3 := BoolTrue(risk_treatment_defined);
  var c4 := TextNonEmpty(monitoring_plan);
  var c5 := BoolTrue(approval_documented);
  var c6 := ListNonEmpty(risk_categories);
  var c7 := BoolTrue(data_sources_listed);
  assert RawChecks(intended_use, affected_stakeholders, risk_treatment_defined, monitoring_plan, approval_documented, risk_categories, data_sources_listed) == ChecksOf(c1, c2, c3, c4, c5, c6, c7);
  o := TwinCompute(c1, c2, c3, c4, c5, c6, c7);
}

// Consumer pins every TwinComputeRaw postcondition verbatim.
method RawPostconditionConsumer(
  intended_use: RawStr, affected_stakeholders: RawList,
  risk_treatment_defined: RawBool, monitoring_plan: RawStr,
  approval_documented: RawBool, risk_categories: RawList,
  data_sources_listed: RawBool)
{
  var o := TwinComputeRaw(intended_use, affected_stakeholders, risk_treatment_defined, monitoring_plan, approval_documented, risk_categories, data_sources_listed);
  assert o.fields_checked == 7; // RAW-R1
  assert o.fields_passed == PassCount(RawChecks(intended_use, affected_stakeholders, risk_treatment_defined, monitoring_plan, approval_documented, risk_categories, data_sources_listed), 0); // RAW-R2
  assert o.completeness_score == (((PassCount(RawChecks(intended_use, affected_stakeholders, risk_treatment_defined, monitoring_plan, approval_documented, risk_categories, data_sources_listed), 0) as real) * 100.0 / 7.0 + 0.5).Floor); // RAW-R3
  assert o.complete == (PassCount(RawChecks(intended_use, affected_stakeholders, risk_treatment_defined, monitoring_plan, approval_documented, risk_categories, data_sources_listed), 0) == 7); // RAW-R4
  assert o.gaps == GapSeq(RawChecks(intended_use, affected_stakeholders, risk_treatment_defined, monitoring_plan, approval_documented, risk_categories, data_sources_listed), 0); // RAW-R5
  assert o.flags == [Assessed] + (if o.complete then [CompleteFlag] else [IncompleteFlag]); // RAW-R6
}
