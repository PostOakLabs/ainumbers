// Target: art-293-einvoice-format-validator
// Dafny model. Model of compute(pp) over exact int, bool and seq<char>.
// NO float types anywhere. Inputs are POST-RESOLUTION by the driver: format,
// parse_err and rule_ver_in are strings; parse_err == "" means the extract
// parsed. The driver also resolves enum/list membership and field presence and
// passes only counts and booleans here. Dafny decides the parse branch, the
// missing-field count, the line-item count and structural_completeness.
// Findings and missing_fields names are presentation text built by the driver.

datatype OptStr = NoStr | Str(s: seq<char>)

datatype Out = Out(
  format: OptStr,
  rule_set_version: OptStr,
  missing_count: int,
  line_item_count: int,
  structural_completeness: bool,
  parse_error: OptStr
)

lemma MissingZeroIffComplete(req: int, present: int, cur: bool, lines: bool, bad: int)
  requires 0 <= present && present <= req && 0 <= bad
  ensures ((req - present) + (if cur then 0 else 1) + (if lines then 0 else 1) + bad == 0)
          == (present == req && cur && lines && bad == 0)
{
  if cur {
    if lines {
      if bad == 0 {
      } else {
      }
    } else {
    }
  } else {
  }
}

lemma ParseErrorBranchIsRecognised()
  ensures (if "" == "" then NoStr else Str("")) == NoStr
  ensures (if "x" == "" then NoStr else Str("x")) == Str("x")
{
}

method TwinCompute(
  format_in: seq<char>, parse_err: seq<char>, rule_ver_in: seq<char>,
  required_count: int, present_count: int, currency_ok: bool,
  has_lines: bool, vat_bad_count: int, line_count: int
) returns (o: Out)
  requires 0 <= required_count && 0 <= present_count && present_count <= required_count
  requires 0 <= vat_bad_count && 0 <= line_count && vat_bad_count <= line_count
  // SPEC S1
  ensures o.parse_error == (if parse_err == "" then NoStr else Str(parse_err))
  // SPEC S2
  ensures o.format == (if parse_err == "" then Str(format_in) else NoStr)
  // SPEC S3
  ensures o.rule_set_version == (if parse_err == "" then Str(rule_ver_in) else NoStr)
  // SPEC S4
  ensures o.missing_count == (if parse_err == "" then (required_count - present_count) + (if currency_ok then 0 else 1) + (if has_lines then 0 else 1) + vat_bad_count else 0)
  // SPEC S5
  ensures o.line_item_count == (if parse_err == "" then line_count else 0)
  // SPEC S6
  ensures o.structural_completeness == (if parse_err == "" then (present_count == required_count && currency_ok && has_lines && vat_bad_count == 0) else false)
  // SPEC S7
  ensures o.parse_error == NoStr ==> (o.structural_completeness == (o.missing_count == 0))
{
  if parse_err == "" {
    var miss := (required_count - present_count) + (if currency_ok then 0 else 1) + (if has_lines then 0 else 1) + vat_bad_count;
    var comp := present_count == required_count && currency_ok && has_lines && vat_bad_count == 0;
    MissingZeroIffComplete(required_count, present_count, currency_ok, has_lines, vat_bad_count);
    o := Out(Str(format_in), Str(rule_ver_in), miss, line_count, comp, NoStr);
  } else {
    o := Out(NoStr, NoStr, 0, 0, false, Str(parse_err));
  }
}

method AssertSpec(
  format_in: seq<char>, parse_err: seq<char>, rule_ver_in: seq<char>,
  required_count: int, present_count: int, currency_ok: bool,
  has_lines: bool, vat_bad_count: int, line_count: int
)
  requires 0 <= required_count && 0 <= present_count && present_count <= required_count
  requires 0 <= vat_bad_count && 0 <= line_count && vat_bad_count <= line_count
{
  var o := TwinCompute(format_in, parse_err, rule_ver_in, required_count, present_count,
                       currency_ok, has_lines, vat_bad_count, line_count);
  assert o.parse_error == (if parse_err == "" then NoStr else Str(parse_err));
  assert o.format == (if parse_err == "" then Str(format_in) else NoStr);
  assert o.rule_set_version == (if parse_err == "" then Str(rule_ver_in) else NoStr);
  assert o.missing_count == (if parse_err == "" then (required_count - present_count) + (if currency_ok then 0 else 1) + (if has_lines then 0 else 1) + vat_bad_count else 0);
  assert o.line_item_count == (if parse_err == "" then line_count else 0);
  assert o.structural_completeness == (if parse_err == "" then (present_count == required_count && currency_ok && has_lines && vat_bad_count == 0) else false);
  assert o.parse_error == NoStr ==> (o.structural_completeness == (o.missing_count == 0));
  MissingZeroIffComplete(required_count, present_count, currency_ok, has_lines, vat_bad_count);
  assert ((required_count - present_count) + (if currency_ok then 0 else 1) + (if has_lines then 0 else 1) + vat_bad_count == 0)
         == (present_count == required_count && currency_ok && has_lines && vat_bad_count == 0);
  ParseErrorBranchIsRecognised();
  assert (if "" == "" then NoStr else Str("")) == NoStr;
  assert (if "x" == "" then NoStr else Str("x")) == Str("x");
  if parse_err == "" {
    assert o.structural_completeness == (o.missing_count == 0);
  }
}
