// Target: art-205-license-terms-assembler
// Mechanical proof model; no human wrote the spec.
// Mechanical proof model; no human wrote the spec.
//
// Model of compute(pp) over exact values: strings are seq<char>, sequences are
// seq<T>, presence/pass flags are bool. NO float types anywhere. The ISO
// timestamp int-minutes idiom is not applicable (this kernel reads no dates).
// Presentation strings (template_name, template_version, license_family,
// template_source, disclaimer, checks[].detail) and compliance_flags are
// excluded per RUBRICS 1. Clause ids SPEC S1-S7 are AGREED.

datatype Field = Field(name: seq<char>, value: seq<char>)
datatype Check = Check(name: seq<char>, pass: bool)
datatype Out = Out(
  template_id: seq<char>,
  rendered_text: seq<char>,
  rendered_html: seq<char>,
  fields_used: seq<Field>,
  fields_missing: seq<seq<char>>,
  checks: seq<Check>,
  available_templates: seq<seq<char>>
)

const ID_CC: seq<char> := "CC-STANDARD-USE"
const ID_IP3: seq<char> := "IP3-RIGHTS-RECORD"
const ID_NFT: seq<char> := "NFT-EMBEDDED-LICENSE"

function out_available_templates(): seq<seq<char>> { [ID_CC, ID_IP3, ID_NFT] }

function is_ws(c: char): bool { c == ' ' || c == '\t' || c == '\n' || c == '\r' }

function trim_end(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then []
  else if is_ws(s[|s| - 1]) then trim_end(s[..|s| - 1])
  else s
}

function trim(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then []
  else if is_ws(s[0]) then trim(s[1..])
  else trim_end(s)
}

function known(id: seq<char>): bool { id == ID_CC || id == ID_IP3 || id == ID_NFT }
function template_id_of(raw: seq<char>): seq<char> { trim(raw) }

function required_fields(id: seq<char>): seq<seq<char>> {
  if id == ID_CC then ["licensor_name", "work_title", "license_id", "license_url"]
  else if id == ID_IP3 then ["licensor_name", "licensee_name", "work_title", "license_id", "territory", "term_years"]
  else if id == ID_NFT then ["creator_name", "nft_title", "tier_id", "tier_label"]
  else []
}

function optional_fields(id: seq<char>): seq<seq<char>> {
  if id == ID_CC then ["attribution_text", "effective_date"]
  else if id == ID_IP3 then ["royalty_rate", "effective_date", "renewal_option"]
  else if id == ID_NFT then ["collection_name", "effective_date"]
  else []
}

function has_field(fields: seq<Field>, key: seq<char>): bool
  decreases |fields|
{
  if |fields| == 0 then false
  else if fields[0].name == key then true
  else has_field(fields[1..], key)
}

function field_of(fields: seq<Field>, key: seq<char>): seq<char>
  decreases |fields|
{
  if |fields| == 0 then []
  else if fields[0].name == key then fields[0].value
  else field_of(fields[1..], key)
}

function missing_from(req: seq<seq<char>>, fields: seq<Field>): seq<seq<char>>
  decreases |req|
{
  if |req| == 0 then []
  else if !has_field(fields, req[0]) || trim(field_of(fields, req[0])) == [] then [req[0]] + missing_from(req[1..], fields)
  else missing_from(req[1..], fields)
}

function out_fields_missing(raw: seq<char>, fields: seq<Field>): seq<seq<char>> {
  missing_from(required_fields(template_id_of(raw)), fields)
}

function fields_met(raw: seq<char>, fields: seq<Field>): bool { |out_fields_missing(raw, fields)| == 0 }

function merged_required(req: seq<seq<char>>, fields: seq<Field>): seq<Field>
  decreases |req|
{
  if |req| == 0 then []
  else if has_field(fields, req[0]) then [Field(req[0], field_of(fields, req[0]))] + merged_required(req[1..], fields)
  else [Field(req[0], "[" + req[0] + ": required]")] + merged_required(req[1..], fields)
}

function merged_optional(opt: seq<seq<char>>, fields: seq<Field>): seq<Field>
  decreases |opt|
{
  if |opt| == 0 then []
  else if has_field(fields, opt[0]) then [Field(opt[0], field_of(fields, opt[0]))] + merged_optional(opt[1..], fields)
  else merged_optional(opt[1..], fields)
}

function out_fields_used(raw: seq<char>, fields: seq<Field>): seq<Field> {
  var id := template_id_of(raw);
  merged_required(required_fields(id), fields) + merged_optional(optional_fields(id), fields)
}

function default_for(key: seq<char>): seq<char> {
  if key == "effective_date" then "See execution hash timestamp"
  else if key == "attribution_text" then "Attribution required per license terms."
  else if key == "royalty_rate" then "As negotiated between parties."
  else if key == "renewal_option" then "No automatic renewal unless separately agreed."
  else if key == "collection_name" then "N/A"
  else "[" + key + ": not provided]"
}

function lookup_merged(merged: seq<Field>, key: seq<char>): seq<char>
  decreases |merged|
{
  if |merged| == 0 then default_for(key)
  else if merged[0].name == key then merged[0].value
  else lookup_merged(merged[1..], key)
}

function find_close(s: seq<char>, i: int): int
  decreases |s| - i
  requires 0 <= i <= |s|
{
  if i + 1 >= |s| then -1
  else if s[i] == '}' && s[i + 1] == '}' then i
  else find_close(s, i + 1)
}

function fill_template(body: seq<char>, merged: seq<Field>): seq<char>
  decreases |body|
{
  if |body| < 2 then body
  else if body[0] == '{' && body[1] == '{' then
    var rest := body[2..];
    var e := find_close(rest, 0);
    if e < 0 || e + 2 > |rest| then body
    else lookup_merged(merged, rest[..e]) + fill_template(rest[e + 2..], merged)
  else [body[0]] + fill_template(body[1..], merged)
}

function body_cc(): seq<char> {
  "# Creative Commons License Agreement\n\n**Work Title:** {{work_title}}\n**Licensor:** {{licensor_name}}\n**License:** {{license_id}}\n**Effective Date:** {{effective_date}}\n\n---\n\n## Grant of Rights\n\n{{licensor_name}} (the \"Licensor\") grants you a worldwide, royalty-free license to the work titled \"{{work_title}}\" under the terms of the {{license_id}} license.\n\nThe full license text is available at: {{license_url}}\n\n## Attribution\n\n{{attribution_text}}\n\n## Disclaimer\n\nThis agreement records the Licensor's stated election of the above Creative Commons license. It does not constitute legal advice. The published Creative Commons license terms govern. Consult a licensed attorney for your jurisdiction."
}

function body_ip3(): seq<char> {
  "# IP3 Rights Record\n\n**Work:** {{work_title}}\n**Licensor:** {{licensor_name}}\n**Licensee:** {{licensee_name}}\n**License:** {{license_id}}\n**Territory:** {{territory}}\n**Term:** {{term_years}} year(s)\n**Effective Date:** {{effective_date}}\n\n---\n\n## Rights Granted\n\n{{licensor_name}} grants {{licensee_name}} a license to use the work \"{{work_title}}\" under the {{license_id}} terms for the territory of {{territory}} for a period of {{term_years}} year(s).\n\n## Royalty\n\n{{royalty_rate}}\n\n## Renewal\n\n{{renewal_option}}\n\n## Disclaimer\n\nThis term sheet is a pre-approved template record only. It does not constitute legal advice and is not a binding contract without independent legal review. Consult a licensed attorney for your jurisdiction."
}

function body_nft(): seq<char> {
  "# NFT Embedded License Notice\n\n**NFT:** {{nft_title}}\n**Collection:** {{collection_name}}\n**Creator:** {{creator_name}}\n**License Tier:** {{tier_id}} - {{tier_label}}\n**Effective Date:** {{effective_date}}\n\n---\n\n## License Election\n\n{{creator_name}} elects the embedded license tier **{{tier_id}}** ({{tier_label}}) for the NFT titled \"{{nft_title}}\".\n\nThe elected tier determines permitted uses as published by SolSea/ALL.ART. The published license terms govern.\n\n## Disclaimer\n\nThis notice records the creator's stated license election. It does not constitute legal advice. Consult a licensed attorney for your jurisdiction."
}

function body_of(id: seq<char>): seq<char> {
  if id == ID_CC then body_cc()
  else if id == ID_IP3 then body_ip3()
  else body_nft()
}

function {:opaque} out_rendered_text(raw: seq<char>, fields: seq<Field>): seq<char> {
  var id := template_id_of(raw);
  if |id| == 0 || !known(id) then [] else fill_template(body_of(id), out_fields_used(raw, fields))
}

function find_char(s: seq<char>, c: char, i: int): int
  decreases |s| - i
  requires 0 <= i <= |s|
{
  if i >= |s| then -1
  else if s[i] == c then i
  else find_char(s, c, i + 1)
}

function split_lines(s: seq<char>): seq<seq<char>>
  decreases |s|
{
  if |s| == 0 then [""]
  else
    var e := find_char(s, '\n', 0);
    if e < 0 || e >= |s| then [s] else [s[..e]] + split_lines(s[e + 1..])
}

function esc_html(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then []
  else if s[0] == '&' then "&amp;" + esc_html(s[1..])
  else if s[0] == '<' then "&lt;" + esc_html(s[1..])
  else if s[0] == '>' then "&gt;" + esc_html(s[1..])
  else if s[0] == '"' then "&quot;" + esc_html(s[1..])
  else [s[0]] + esc_html(s[1..])
}

function find_stars(s: seq<char>, i: int): int
  decreases |s| - i
  requires 0 <= i <= |s|
{
  if i + 1 >= |s| then -1
  else if s[i] == '*' && s[i + 1] == '*' then i
  else find_stars(s, i + 1)
}

function bold(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| < 4 then s
  else if s[0] == '*' && s[1] == '*' then
    var e := find_stars(s, 2);
    if e < 2 || e + 2 > |s| then s else "<strong>" + s[2..e] + "</strong>" + bold(s[e + 2..])
  else [s[0]] + bold(s[1..])
}

function starts_with(s: seq<char>, p: seq<char>): bool { |p| <= |s| && s[..|p|] == p }
function is_h3(line: seq<char>): bool { starts_with(line, "### ") }
function is_h2(line: seq<char>): bool { starts_with(line, "## ") }
function is_h1(line: seq<char>): bool { starts_with(line, "# ") }
function is_list(line: seq<char>): bool { starts_with(line, "- ") || starts_with(line, "* ") }
function is_blank_line(line: seq<char>): bool { |trim(line)| == 0 }

function all_dashes(s: seq<char>, i: int): bool
  decreases |s| - i
  requires 0 <= i <= |s|
{
  if i >= |s| then true else s[i] == '-' && all_dashes(s, i + 1)
}

function is_hr(line: seq<char>): bool {
  var t := trim(line);
  |t| >= 3 && all_dashes(t, 0)
}

function md_lines(lines: seq<seq<char>>, in_list: bool): seq<seq<char>>
  decreases |lines|
{
  if |lines| == 0 then (if in_list then ["</ul>"] else [])
  else
    var line := lines[0];
    var close: seq<seq<char>> := if in_list then ["</ul>"] else [];
    if is_h3(line) then close + ["<h3>" + esc_html(line[4..]) + "</h3>"] + md_lines(lines[1..], false)
    else if is_h2(line) then close + ["<h2>" + esc_html(line[3..]) + "</h2>"] + md_lines(lines[1..], false)
    else if is_h1(line) then close + ["<h1>" + esc_html(line[2..]) + "</h1>"] + md_lines(lines[1..], false)
    else if is_list(line) then (if in_list then [] else ["<ul>"]) + ["<li>" + esc_html(line[2..]) + "</li>"] + md_lines(lines[1..], true)
    else if is_hr(line) then close + ["<hr>"] + md_lines(lines[1..], false)
    else if is_blank_line(line) then close + [""] + md_lines(lines[1..], false)
    else close + ["<p>" + bold(esc_html(line)) + "</p>"] + md_lines(lines[1..], false)
}

function join_lines(lines: seq<seq<char>>, sep: seq<char>): seq<char>
  decreases |lines|
{
  if |lines| == 0 then []
  else if |lines| == 1 then lines[0]
  else lines[0] + sep + join_lines(lines[1..], sep)
}

function md_to_html(text: seq<char>): seq<char> { join_lines(md_lines(split_lines(text), false), "\n") }

function {:opaque} out_rendered_html(raw: seq<char>, fields: seq<Field>): seq<char> { md_to_html(out_rendered_text(raw, fields)) }

function out_checks(raw: seq<char>, fields: seq<Field>): seq<Check> {
  var id := template_id_of(raw);
  if |id| == 0 then [Check("template_id_present", false)]
  else if !known(id) then [Check("template_known", false)]
  else [Check("template_known", true), Check("required_fields_present", fields_met(raw, fields))]
}

method TwinCompute(template_id_raw: seq<char>, fields: seq<Field>) returns (o: Out)
  // SPEC S1
  ensures o.template_id == template_id_of(template_id_raw)
  // SPEC S2
  ensures o.rendered_text == out_rendered_text(template_id_raw, fields)
  // SPEC S3
  ensures o.rendered_html == out_rendered_html(template_id_raw, fields)
  // SPEC S4
  ensures o.fields_used == out_fields_used(template_id_raw, fields)
  // SPEC S5
  ensures o.fields_missing == out_fields_missing(template_id_raw, fields)
  // SPEC S6
  ensures o.checks == out_checks(template_id_raw, fields)
  // SPEC S7
  ensures o.available_templates == out_available_templates()
{
  var id := template_id_of(template_id_raw);
  var txt: seq<char> := out_rendered_text(template_id_raw, fields);
  var htm: seq<char> := out_rendered_html(template_id_raw, fields);
  var used: seq<Field> := out_fields_used(template_id_raw, fields);
  var missing: seq<seq<char>> := out_fields_missing(template_id_raw, fields);
  var checks: seq<Check> := [Check("template_id_present", false)];
  if |id| != 0 && known(id) {
    checks := [Check("template_known", true), Check("required_fields_present", fields_met(template_id_raw, fields))];
  } else if |id| != 0 {
    checks := [Check("template_known", false)];
  }
  o := Out(id, txt, htm, used, missing, checks, out_available_templates());
}

lemma AvailableTemplatesLen()
  ensures |out_available_templates()| == 3
{
}

lemma KnownTemplatesDistinct()
  ensures ID_CC != ID_IP3 && ID_IP3 != ID_NFT && ID_CC != ID_NFT
{
}

lemma MissingFromBound(req: seq<seq<char>>, fields: seq<Field>)
  decreases |req|
  ensures |missing_from(req, fields)| <= |req|
{
  if |req| > 0 {
    if !has_field(fields, req[0]) || trim(field_of(fields, req[0])) == [] {
      assert missing_from(req, fields) == [req[0]] + missing_from(req[1..], fields);
    } else {
      assert missing_from(req, fields) == missing_from(req[1..], fields);
    }
    MissingFromBound(req[1..], fields);
  }
}

lemma OutMissingBound(raw: seq<char>, fields: seq<Field>)
  ensures |out_fields_missing(raw, fields)| <= |required_fields(template_id_of(raw))|
{
  MissingFromBound(required_fields(template_id_of(raw)), fields);
}

lemma MergedRequiredLen(req: seq<seq<char>>, fields: seq<Field>)
  decreases |req|
  ensures |merged_required(req, fields)| == |req|
{
  if |req| > 0 {
    assert |merged_required(req, fields)| == 1 + |merged_required(req[1..], fields)|;
    MergedRequiredLen(req[1..], fields);
  }
}

lemma FieldsMetEquiv(raw: seq<char>, fields: seq<Field>)
  ensures fields_met(raw, fields) == (|out_fields_missing(raw, fields)| == 0)
{
}

lemma MdToHtmlEmpty()
  ensures md_to_html([]) == []
{
}

lemma ChecksCount(raw: seq<char>, fields: seq<Field>)
  ensures |out_checks(raw, fields)| == 1 || |out_checks(raw, fields)| == 2
{
}

method AssertS1(template_id_raw: seq<char>, fields: seq<Field>) {
  var o := TwinCompute(template_id_raw, fields);
  assert o.template_id == template_id_of(template_id_raw);
}

method AssertS2(template_id_raw: seq<char>, fields: seq<Field>) {
  var o := TwinCompute(template_id_raw, fields);
  assert o.rendered_text == out_rendered_text(template_id_raw, fields);
}

method AssertS3(template_id_raw: seq<char>, fields: seq<Field>) {
  var o := TwinCompute(template_id_raw, fields);
  assert o.rendered_html == out_rendered_html(template_id_raw, fields);
}

method AssertS4(template_id_raw: seq<char>, fields: seq<Field>) {
  var o := TwinCompute(template_id_raw, fields);
  assert o.fields_used == out_fields_used(template_id_raw, fields);
}

method AssertS5(template_id_raw: seq<char>, fields: seq<Field>) {
  var o := TwinCompute(template_id_raw, fields);
  assert o.fields_missing == out_fields_missing(template_id_raw, fields);
}

method AssertS6(template_id_raw: seq<char>, fields: seq<Field>) {
  var o := TwinCompute(template_id_raw, fields);
  assert o.checks == out_checks(template_id_raw, fields);
}

method AssertS7(template_id_raw: seq<char>, fields: seq<Field>) {
  var o := TwinCompute(template_id_raw, fields);
  assert o.available_templates == out_available_templates();
}
