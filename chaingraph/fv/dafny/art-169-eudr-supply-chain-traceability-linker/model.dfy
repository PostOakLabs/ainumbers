// Target: art-169-eudr-supply-chain-traceability-linker
// Exact-rational twin of compute(). See SPEC.md for ref-array classification.

datatype Out = Out(
  chain_integrity: bool,
  single_dds_rule_met: bool,
  operator_is_first: bool,
  linked_dds_count: int,
  refs_valid_present: bool,
  refs_valid: bool,
  plot_geolocation_present: bool,
  custody_chain_complete: bool,
  traceability_gaps: seq<seq<char>>,
  flags: seq<seq<char>>
)

method TwinCompute(operator_is_first: bool, n: int, refsValid: bool, plot_geo: bool, custody: bool) returns (o: Out)
  requires 0 <= n
  // R1
  ensures o.operator_is_first == operator_is_first
  // R2
  ensures o.linked_dds_count == n
  // R3
  ensures o.refs_valid_present == (n > 0)
  // R4
  ensures o.refs_valid == refsValid
  // R5
  ensures o.plot_geolocation_present == plot_geo
  // R6
  ensures o.custody_chain_complete == custody
  // R7
  ensures o.traceability_gaps == (if !operator_is_first && n == 0 then ["downstream_operator_must_reference_upstream_dds"] else []) + (if operator_is_first && n > 0 then ["first_operator_should_not_reference_upstream_dds"] else []) + (if !operator_is_first && !refsValid && n > 0 then ["upstream_dds_ref_format_invalid"] else []) + (if !plot_geo then ["plot_geolocation_missing"] else []) + (if !custody then ["custody_chain_incomplete"] else [])
  // R8
  ensures o.chain_integrity == (o.traceability_gaps == [])
  // R9
  ensures o.single_dds_rule_met == ((operator_is_first && n == 0) || (!operator_is_first && n > 0 && refsValid))
  // R10
  ensures o.flags == ["EUDR_TRACEABILITY_ASSESSED"] + (if o.chain_integrity then ["EUDR_CHAIN_INTEGRITY_VERIFIED"] else ["EUDR_TRACEABILITY_GAPS_FOUND"]) + (if !o.single_dds_rule_met then ["EUDR_SINGLE_DDS_RULE_VIOLATION"] else [])
{
  var gaps: seq<seq<char>> := [];
  if !operator_is_first && n == 0 { gaps := gaps + ["downstream_operator_must_reference_upstream_dds"]; }
  if operator_is_first && n > 0 { gaps := gaps + ["first_operator_should_not_reference_upstream_dds"]; }
  if !operator_is_first && !refsValid && n > 0 { gaps := gaps + ["upstream_dds_ref_format_invalid"]; }
  if !plot_geo { gaps := gaps + ["plot_geolocation_missing"]; }
  if !custody { gaps := gaps + ["custody_chain_incomplete"]; }
  var integrity: bool := gaps == [];
  var rule: bool := (operator_is_first && n == 0) || (!operator_is_first && n > 0 && refsValid);
  var fl: seq<seq<char>> := ["EUDR_TRACEABILITY_ASSESSED"];
  if integrity { fl := fl + ["EUDR_CHAIN_INTEGRITY_VERIFIED"]; } else { fl := fl + ["EUDR_TRACEABILITY_GAPS_FOUND"]; }
  if !rule { fl := fl + ["EUDR_SINGLE_DDS_RULE_VIOLATION"]; }
  o := Out(integrity, rule, operator_is_first, n, n > 0, refsValid, plot_geo, custody, gaps, fl);
}

method TwinPostconditionConsumer(operator_is_first: bool, n: int, refsValid: bool, plot_geo: bool, custody: bool)
  requires 0 <= n
{
  var o := TwinCompute(operator_is_first, n, refsValid, plot_geo, custody);
  assert o.operator_is_first == operator_is_first;
  assert o.linked_dds_count == n;
  assert o.refs_valid_present == (n > 0);
  assert o.refs_valid == refsValid;
  assert o.plot_geolocation_present == plot_geo;
  assert o.custody_chain_complete == custody;
  assert o.traceability_gaps == (if !operator_is_first && n == 0 then ["downstream_operator_must_reference_upstream_dds"] else []) + (if operator_is_first && n > 0 then ["first_operator_should_not_reference_upstream_dds"] else []) + (if !operator_is_first && !refsValid && n > 0 then ["upstream_dds_ref_format_invalid"] else []) + (if !plot_geo then ["plot_geolocation_missing"] else []) + (if !custody then ["custody_chain_incomplete"] else []);
  assert o.chain_integrity == (o.traceability_gaps == []);
  assert o.single_dds_rule_met == ((operator_is_first && n == 0) || (!operator_is_first && n > 0 && refsValid));
  assert o.flags == ["EUDR_TRACEABILITY_ASSESSED"] + (if o.chain_integrity then ["EUDR_CHAIN_INTEGRITY_VERIFIED"] else ["EUDR_TRACEABILITY_GAPS_FOUND"]) + (if !o.single_dds_rule_met then ["EUDR_SINGLE_DDS_RULE_VIOLATION"] else []);
}

method ConcreteConsumer()
{
  var a := TwinCompute(true, 0, true, true, true);
  assert a.chain_integrity && a.single_dds_rule_met && a.traceability_gaps == [];
  assert !a.refs_valid_present;
  assert a.flags == ["EUDR_TRACEABILITY_ASSESSED", "EUDR_CHAIN_INTEGRITY_VERIFIED"];

  var b := TwinCompute(false, 2, true, true, true);
  assert b.chain_integrity && b.single_dds_rule_met && b.traceability_gaps == [];
  assert b.refs_valid_present && b.linked_dds_count == 2;

  var c := TwinCompute(true, 1, true, true, true);
  assert !c.single_dds_rule_met && !c.chain_integrity;
  assert c.traceability_gaps == ["first_operator_should_not_reference_upstream_dds"];
  assert c.flags == ["EUDR_TRACEABILITY_ASSESSED", "EUDR_TRACEABILITY_GAPS_FOUND", "EUDR_SINGLE_DDS_RULE_VIOLATION"];

  var d := TwinCompute(false, 0, true, true, true);
  assert !d.single_dds_rule_met;
  assert d.traceability_gaps == ["downstream_operator_must_reference_upstream_dds"];

  var e := TwinCompute(false, 1, false, true, true);
  assert !d.single_dds_rule_met && !e.single_dds_rule_met;
  assert e.traceability_gaps == ["upstream_dds_ref_format_invalid"];
  assert e.flags == ["EUDR_TRACEABILITY_ASSESSED", "EUDR_TRACEABILITY_GAPS_FOUND", "EUDR_SINGLE_DDS_RULE_VIOLATION"];
}

function isTrimChar(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

function trimStr(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if isTrimChar(s[0]) then trimStr(s[1..])
  else if isTrimChar(s[|s| - 1]) then trimStr(s[..|s| - 1])
  else s
}

function isDdsChar(c: char): bool
{
  ('A' <= c <= 'Z') || ('0' <= c <= '9') || c == '-'
}

function allDdsChars(t: seq<char>, i: int): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then true else isDdsChar(t[i]) && allDdsChars(t, i + 1)
}

function ddsRefValid(s: seq<char>): bool
{
  var t := trimStr(s);
  4 <= |t| && |t| <= 40 && allDdsChars(t, 0)
}

function refsValidOf(refs: seq<seq<char>>, i: int): bool
  requires 0 <= i <= |refs|
  decreases |refs| - i
{
  if i == |refs| then true else ddsRefValid(refs[i]) && refsValidOf(refs, i + 1)
}

function rawCount(refs: seq<seq<char>>): int
{
  |refs|
}

function rawRefsValid(refs: seq<seq<char>>): bool
{
  refsValidOf(refs, 0)
}

function gapsOf(first: bool, n: int, refsValid: bool, plotGeo: bool, custody: bool): seq<seq<char>>
{
  (if !first && n == 0 then ["downstream_operator_must_reference_upstream_dds"] else []) + (if first && n > 0 then ["first_operator_should_not_reference_upstream_dds"] else []) + (if !first && !refsValid && n > 0 then ["upstream_dds_ref_format_invalid"] else []) + (if !plotGeo then ["plot_geolocation_missing"] else []) + (if !custody then ["custody_chain_incomplete"] else [])
}

function integrityOf(gaps: seq<seq<char>>): bool
{
  gaps == []
}

function ruleMetOf(first: bool, n: int, refsValid: bool): bool
{
  (first && n == 0) || (!first && n > 0 && refsValid)
}

function flagsOf(integrity: bool, ruleMet: bool): seq<seq<char>>
{
  ["EUDR_TRACEABILITY_ASSESSED"] + (if integrity then ["EUDR_CHAIN_INTEGRITY_VERIFIED"] else ["EUDR_TRACEABILITY_GAPS_FOUND"]) + (if !ruleMet then ["EUDR_SINGLE_DDS_RULE_VIOLATION"] else [])
}

lemma GapsEmptyIffRuleMetWhenTraceabilityInputsPresent(first: bool, n: int, refsValid: bool, plotGeo: bool, custody: bool)
  requires 0 <= n && plotGeo && custody
  ensures (gapsOf(first, n, refsValid, plotGeo, custody) == []) == ruleMetOf(first, n, refsValid)
{
  if first {
    if n == 0 {
    } else {
    }
  } else {
    if n == 0 {
    } else {
      if refsValid {
      } else {
      }
    }
  }
}

lemma FlagsExactWhenIntegrityHolds(gaps: seq<seq<char>>, ruleMet: bool)
  requires integrityOf(gaps)
  ensures flagsOf(integrityOf(gaps), ruleMet) == (if ruleMet then ["EUDR_TRACEABILITY_ASSESSED", "EUDR_CHAIN_INTEGRITY_VERIFIED"] else ["EUDR_TRACEABILITY_ASSESSED", "EUDR_CHAIN_INTEGRITY_VERIFIED", "EUDR_SINGLE_DDS_RULE_VIOLATION"])
{
  if ruleMet {
  } else {
  }
}

lemma DdsRefValidTrimLengthBounded(s: seq<char>)
  requires ddsRefValid(s)
  ensures 4 <= |trimStr(s)| && |trimStr(s)| <= 40
{ }

lemma RawRefsValidFirstRefValid(refs: seq<seq<char>>)
  requires 0 < |refs|
  requires rawRefsValid(refs)
  ensures ddsRefValid(refs[0])
{ }

method TwinComputeRaw(rawFirst: bool, rawRefs: seq<seq<char>>, rawPlotGeo: bool, rawCustody: bool) returns (o: Out)
  // SPEC R1
  ensures o.operator_is_first == rawFirst
  // SPEC R2
  ensures o.linked_dds_count == rawCount(rawRefs)
  // SPEC R3
  ensures o.refs_valid_present == (rawCount(rawRefs) > 0)
  // SPEC R4
  ensures o.refs_valid == rawRefsValid(rawRefs)
  // SPEC R5
  ensures o.plot_geolocation_present == rawPlotGeo
  // SPEC R6
  ensures o.custody_chain_complete == rawCustody
  // SPEC R7
  ensures o.traceability_gaps == gapsOf(rawFirst, rawCount(rawRefs), rawRefsValid(rawRefs), rawPlotGeo, rawCustody)
  // SPEC R8
  ensures o.chain_integrity == integrityOf(o.traceability_gaps)
  // SPEC R9
  ensures o.single_dds_rule_met == ruleMetOf(rawFirst, rawCount(rawRefs), rawRefsValid(rawRefs))
  // SPEC R10
  ensures o.flags == flagsOf(o.chain_integrity, o.single_dds_rule_met)
{
  var n := rawCount(rawRefs);
  var rv := rawRefsValid(rawRefs);
  o := TwinCompute(rawFirst, n, rv, rawPlotGeo, rawCustody);
}
