# Proven properties

1. The model guarantees `o.parse_error == (if parse_err == "" then NoStr else Str(parse_err))`. Pins output_payload.parse_error; empty parse_err means the document parsed.
2. The model guarantees `o.format == (if parse_err == "" then Str(format_in) else NoStr)`. Pins output_payload.format.
3. The model guarantees `o.rule_set_version == (if parse_err == "" then Str(rule_ver_in) else NoStr)`. Pins output_payload.rule_set_version.
4. The model guarantees `o.missing_count == (if parse_err == "" then (required_count - present_count) + (if currency_ok then 0 else 1) + (if has_lines then 0 else 1) + vat_bad_count else 0)`. This internal count includes VAT errors reported separately by the tool (see the claim).
5. The model guarantees `o.line_item_count == (if parse_err == "" then line_count else 0)`. Pins output_payload.line_item_count.
6. The model guarantees `o.structural_completeness == (if parse_err == "" then (present_count == required_count && currency_ok && has_lines && vat_bad_count == 0) else false)`. Pins output_payload.structural_completeness.
7. The model guarantees `o.parse_error == NoStr ==> (o.structural_completeness == (o.missing_count == 0))`. Completeness iff no missing field; survives if gates keep it.
