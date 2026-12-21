// Target: art-209-nft-metadata-validator
// Dafny Dafny full run, model-written, text-only (2026-12-12).
//
// Model of compute(pp)'s output_payload over exact values. No float types.
// mode 0 = object metadata, 1 = empty input, 2 = parse error.
// TwinCompute pins the decision values; TwinComputeFull performs every
// check, URI test, attribute scan and count itself.
// No assume, no axioms, no verify false, no ghost in compiled methods.

const DISCLAIMER_MAIN: seq<char> := "Not legal advice. Schema check only; no on-chain calls. Marketplace acceptance may vary. Consult a licensed attorney for rights and license matters."
const DISCLAIMER_EMPTY: seq<char> := "Not legal advice. Schema check only; no on-chain calls. Consult a licensed attorney for rights and license matters."

datatype Attr = Attr(
  is_obj: bool,
  trait_is_str: bool, trait_val: seq<char>,
  value_undef: bool, value_null: bool
)

datatype Raw = Raw(
  meta_is_str: bool,
  meta_str: seq<char>,
  meta_is_obj: bool,
  name_present: bool,
  name_is_str: bool,
  name_val: seq<char>,
  desc_present: bool,
  desc_is_str: bool,
  desc_val: seq<char>,
  image_present: bool,
  image_is_str: bool,
  image_val: seq<char>,
  ext_present: bool,
  ext_is_str: bool,
  ext_val: seq<char>,
  anim_present: bool,
  anim_is_str: bool,
  anim_val: seq<char>,
  attr_present: bool,
  attr_is_array: bool,
  attrs: seq<Attr>,
  lic_present: bool,
  lic_url_present: bool,
  lic_camel_present: bool,
  props_present: bool,
  props_is_obj: bool,
  props_lic_present: bool
)

datatype Dec = Dec(
  mode: int,
  name_ok: bool,
  desc_ok: bool,
  image_ok: bool,
  image_is_url: bool,
  ext_ok: bool,
  ext_is_url: bool,
  anim_ok: bool,
  anim_is_url: bool,
  attr_present: bool,
  attr_is_array: bool,
  structure_counted: bool,
  structure_ok: bool,
  license_found: bool,
  field_count: int
)

datatype Check = Check(group: seq<char>, field: seq<char>, pass: bool, warn: bool)

datatype Out = Out(
  valid: bool,
  required_pass: bool,
  all_pass: bool,
  fail_count: int,
  warn_count: int,
  field_count: int,
  checks: seq<Check>,
  disclaimer: seq<char>
)

function boolInt(b: bool): int
{
  if b then 1 else 0
}

function isSpace(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r'
}

function dropLead(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else if isSpace(s[0]) then dropLead(s[1..]) else s
}

function dropTrail(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else if isSpace(s[|s| - 1]) then dropTrail(s[..|s| - 1]) else s
}

function trim(s: seq<char>): seq<char>
{
  dropTrail(dropLead(s))
}

function nonEmptyTrim(isStr: bool, s: seq<char>): bool
{
  isStr && |trim(s)| > 0
}

function startsWith(s: seq<char>, p: seq<char>): bool
  decreases |p|
{
  if |p| == 0 then true
  else if |s| == 0 then false
  else s[0] == p[0] && startsWith(s[1..], p[1..])
}

// Mirrors the four URI alternatives of isUrl on the trimmed string.
function uriPrefix(t: seq<char>): bool
{
  (startsWith(t, "http://") && |t| > 7) ||
  (startsWith(t, "https://") && |t| > 8) ||
  (startsWith(t, "ipfs://") && |t| > 7) ||
  (startsWith(t, "ar://") && |t| > 5) ||
  (startsWith(t, "data:") && |t| > 5)
}

function isUrl(isStr: bool, s: seq<char>): bool
{
  if !nonEmptyTrim(isStr, s) then false else uriPrefix(trim(s))
}

function attrOk(a: Attr): bool
{
  a.is_obj && nonEmptyTrim(a.trait_is_str, a.trait_val) && !(a.value_undef || a.value_null)
}

function allAttrOk(xs: seq<Attr>): bool
  decreases |xs|
{
  if |xs| == 0 then true else attrOk(xs[0]) && allAttrOk(xs[1..])
}

function countKeys(r: Raw): int
{
  boolInt(r.name_present) + boolInt(r.desc_present) + boolInt(r.image_present) +
  boolInt(r.ext_present) + boolInt(r.anim_present) + boolInt(r.attr_present) +
  boolInt(r.lic_present) + boolInt(r.lic_url_present) + boolInt(r.lic_camel_present) +
  boolInt(r.props_present)
}

function decOf(r: Raw): Dec
{
  var mode: int := if r.meta_is_obj then 0 else if (r.meta_is_str && |trim(r.meta_str)| > 0) then 2 else 1;
  var attrArr: bool := r.attr_present && r.attr_is_array;
  var sc: bool := attrArr && |r.attrs| > 0;
  Dec(mode,
    nonEmptyTrim(r.name_is_str, r.name_val),
    r.desc_present && r.desc_is_str,
    nonEmptyTrim(r.image_is_str, r.image_val),
    isUrl(r.image_is_str, r.image_val),
    r.ext_present,
    r.ext_present && isUrl(r.ext_is_str, r.ext_val),
    r.anim_present,
    r.anim_present && isUrl(r.anim_is_str, r.anim_val),
    r.attr_present,
    attrArr,
    sc,
    if sc then allAttrOk(r.attrs) else true,
    r.lic_present || r.lic_url_present || r.lic_camel_present || (r.props_is_obj && r.props_lic_present),
    countKeys(r))
}

function validOf(d: Dec): bool
{
  d.mode == 0 && d.name_ok && d.desc_ok && d.image_ok && d.image_is_url
}

function allPassOf(d: Dec): bool
{
  d.mode == 0 && d.name_ok && d.desc_ok && d.image_ok && d.ext_ok &&
  (d.attr_is_array || !d.attr_present) && d.structure_ok && d.license_found
}

function failCountOf(d: Dec): int
{
  if d.mode == 0 then
    boolInt(!d.name_ok) + boolInt(!d.desc_ok) + boolInt(!d.image_ok) + boolInt(!d.ext_ok) +
    boolInt(d.attr_present && !d.attr_is_array) +
    (if d.structure_counted then boolInt(!d.structure_ok) else 0) +
    boolInt(!d.license_found)
  else if d.mode == 2 then 1
  else 0
}

function warnCountOf(d: Dec): int
{
  if d.mode == 0 then
    boolInt(d.image_ok && !d.image_is_url) + boolInt(d.ext_ok && !d.ext_is_url) +
    boolInt(d.anim_ok && !d.anim_is_url) + boolInt(d.attr_present && !d.attr_is_array) +
    boolInt(!d.license_found)
  else 0
}

function fieldCountOf(d: Dec): int
{
  if d.mode == 0 then d.field_count else 0
}

function disclaimerOf(d: Dec): seq<char>
{
  if d.mode == 0 then DISCLAIMER_MAIN else DISCLAIMER_EMPTY
}

function buildChecks(d: Dec): seq<Check>
{
  if d.mode == 1 then []
  else if d.mode == 2 then [Check("required", "parse", false, false)]
  else (
    [Check("required", "name", d.name_ok, false),
     Check("required", "description", d.desc_ok, false),
     Check("required", "image", d.image_ok, d.image_ok && !d.image_is_url),
     Check("recommended", "external_url", d.ext_ok, d.ext_ok && !d.ext_is_url),
     Check("recommended", "animation_url", true, d.anim_ok && !d.anim_is_url),
     Check("recommended", "attributes", d.attr_is_array || !d.attr_present, d.attr_present && !d.attr_is_array)]
    + (if d.structure_counted then [Check("recommended", "attributes[].structure", d.structure_ok, false)] else [])
    + [Check("license", "license", d.license_found, !d.license_found)]
  )
}

lemma BuildChecksLength(d: Dec)
  ensures |buildChecks(d)| == (if d.mode == 1 then 0 else if d.mode == 2 then 1 else 7 + boolInt(d.structure_counted))
{
  if d.mode == 0 {
    if d.structure_counted {
    } else {
    }
  } else if d.mode == 2 {
  } else {
  }
}

method TwinCompute(
  mode: int, name_ok: bool, desc_ok: bool, image_ok: bool, image_is_url: bool,
  ext_ok: bool, ext_is_url: bool, anim_ok: bool, anim_is_url: bool,
  attr_present: bool, attr_is_array: bool, structure_counted: bool, structure_ok: bool,
  license_found: bool, field_count: int
) returns (o: Out)
  // SPEC S1
  ensures o.valid == validOf(Dec(mode, name_ok, desc_ok, image_ok, image_is_url, ext_ok, ext_is_url, anim_ok, anim_is_url, attr_present, attr_is_array, structure_counted, structure_ok, license_found, field_count))
  // SPEC S2
  ensures o.required_pass == o.valid
  // SPEC S3
  ensures o.all_pass == allPassOf(Dec(mode, name_ok, desc_ok, image_ok, image_is_url, ext_ok, ext_is_url, anim_ok, anim_is_url, attr_present, attr_is_array, structure_counted, structure_ok, license_found, field_count))
  // SPEC S4
  ensures o.fail_count == failCountOf(Dec(mode, name_ok, desc_ok, image_ok, image_is_url, ext_ok, ext_is_url, anim_ok, anim_is_url, attr_present, attr_is_array, structure_counted, structure_ok, license_found, field_count))
  // SPEC S5
  ensures o.warn_count == warnCountOf(Dec(mode, name_ok, desc_ok, image_ok, image_is_url, ext_ok, ext_is_url, anim_ok, anim_is_url, attr_present, attr_is_array, structure_counted, structure_ok, license_found, field_count))
  // SPEC S6
  ensures o.field_count == fieldCountOf(Dec(mode, name_ok, desc_ok, image_ok, image_is_url, ext_ok, ext_is_url, anim_ok, anim_is_url, attr_present, attr_is_array, structure_counted, structure_ok, license_found, field_count))
  // SPEC S7
  ensures o.disclaimer == disclaimerOf(Dec(mode, name_ok, desc_ok, image_ok, image_is_url, ext_ok, ext_is_url, anim_ok, anim_is_url, attr_present, attr_is_array, structure_counted, structure_ok, license_found, field_count))
  // SPEC S8
  ensures mode != 0 ==> !o.valid
  // SPEC S9
  ensures !name_ok ==> !o.valid
  // SPEC S10
  ensures !desc_ok ==> !o.valid
  // SPEC S11
  ensures !image_is_url ==> !o.valid
  // SPEC S12
  ensures !license_found ==> !o.all_pass
  // SPEC S13
  ensures !ext_ok ==> !o.all_pass
  // SPEC S14
  ensures (attr_present && !attr_is_array) ==> !o.all_pass
  // SPEC S15
  ensures o.valid ==> (name_ok && desc_ok && image_is_url)
  // SPEC S16
  ensures o.all_pass ==> (mode == 0 && name_ok && desc_ok && image_ok && license_found)
  // SPEC S17
  ensures |o.checks| == (if mode == 1 then 0 else if mode == 2 then 1 else 7 + boolInt(structure_counted))
{
  var d := Dec(mode, name_ok, desc_ok, image_ok, image_is_url, ext_ok, ext_is_url,
    anim_ok, anim_is_url, attr_present, attr_is_array, structure_counted, structure_ok,
    license_found, field_count);
  var cs := buildChecks(d);
  BuildChecksLength(d);
  o := Out(validOf(d), validOf(d), allPassOf(d), failCountOf(d), warnCountOf(d),
    fieldCountOf(d), cs, disclaimerOf(d));
}

method TwinComputeFull(r: Raw) returns (o: Out)
  ensures o.valid == validOf(decOf(r))
  ensures o.all_pass == allPassOf(decOf(r))
  ensures o.fail_count == failCountOf(decOf(r))
  ensures o.warn_count == warnCountOf(decOf(r))
  ensures o.field_count == fieldCountOf(decOf(r))
  ensures o.valid ==> isUrl(r.image_is_str, r.image_val)
  ensures o.all_pass ==> (r.lic_present || r.lic_url_present || r.lic_camel_present || (r.props_is_obj && r.props_lic_present))
{
  var d := decOf(r);
  o := TwinCompute(d.mode, d.name_ok, d.desc_ok, d.image_ok, d.image_is_url,
    d.ext_ok, d.ext_is_url, d.anim_ok, d.anim_is_url,
    d.attr_present, d.attr_is_array, d.structure_counted, d.structure_ok,
    d.license_found, d.field_count);
}

method AssertSpec(
  mode: int, name_ok: bool, desc_ok: bool, image_ok: bool, image_is_url: bool,
  ext_ok: bool, ext_is_url: bool, anim_ok: bool, anim_is_url: bool,
  attr_present: bool, attr_is_array: bool, structure_counted: bool, structure_ok: bool,
  license_found: bool, field_count: int
)
{
  var o := TwinCompute(mode, name_ok, desc_ok, image_ok, image_is_url, ext_ok, ext_is_url,
    anim_ok, anim_is_url, attr_present, attr_is_array, structure_counted, structure_ok,
    license_found, field_count);
  assert o.valid == validOf(Dec(mode, name_ok, desc_ok, image_ok, image_is_url, ext_ok, ext_is_url, anim_ok, anim_is_url, attr_present, attr_is_array, structure_counted, structure_ok, license_found, field_count));
  assert o.required_pass == o.valid;
  assert o.all_pass == allPassOf(Dec(mode, name_ok, desc_ok, image_ok, image_is_url, ext_ok, ext_is_url, anim_ok, anim_is_url, attr_present, attr_is_array, structure_counted, structure_ok, license_found, field_count));
  assert o.fail_count == failCountOf(Dec(mode, name_ok, desc_ok, image_ok, image_is_url, ext_ok, ext_is_url, anim_ok, anim_is_url, attr_present, attr_is_array, structure_counted, structure_ok, license_found, field_count));
  assert o.warn_count == warnCountOf(Dec(mode, name_ok, desc_ok, image_ok, image_is_url, ext_ok, ext_is_url, anim_ok, anim_is_url, attr_present, attr_is_array, structure_counted, structure_ok, license_found, field_count));
  assert o.field_count == fieldCountOf(Dec(mode, name_ok, desc_ok, image_ok, image_is_url, ext_ok, ext_is_url, anim_ok, anim_is_url, attr_present, attr_is_array, structure_counted, structure_ok, license_found, field_count));
  assert o.disclaimer == disclaimerOf(Dec(mode, name_ok, desc_ok, image_ok, image_is_url, ext_ok, ext_is_url, anim_ok, anim_is_url, attr_present, attr_is_array, structure_counted, structure_ok, license_found, field_count));
  assert mode != 0 ==> !o.valid;
  assert !name_ok ==> !o.valid;
  assert !desc_ok ==> !o.valid;
  assert !image_is_url ==> !o.valid;
  assert !license_found ==> !o.all_pass;
  assert !ext_ok ==> !o.all_pass;
  assert (attr_present && !attr_is_array) ==> !o.all_pass;
  assert o.valid ==> (name_ok && desc_ok && image_is_url);
  assert o.all_pass ==> (mode == 0 && name_ok && desc_ok && image_ok && license_found);
  assert |o.checks| == (if mode == 1 then 0 else if mode == 2 then 1 else 7 + boolInt(structure_counted));
}

lemma TokenNonEmpty()
  ensures nonEmptyTrim(true, "Token")
{
}

lemma DescriptionNonEmpty()
  ensures nonEmptyTrim(true, "D")
{
}

lemma ImageUriOk()
  ensures isUrl(true, "https://a.co/x")
{
}

method Witness()
{
  TokenNonEmpty();
  DescriptionNonEmpty();
  ImageUriOk();
  var good := Raw(false, "", true,
    true, true, "Token",
    true, true, "D",
    true, true, "https://a.co/x",
    false, false, "",
    false, false, "",
    false, false, [],
    true, false, false,
    false, false, false);
  var a := TwinComputeFull(good);
  assert a.valid;
  assert a.field_count == 4;
  assert a.fail_count == 1;
  assert a.warn_count == 0;
  assert !a.all_pass;
  var empty := Raw(false, "", false,
    false, false, "",
    false, false, "",
    false, false, "",
    false, false, "",
    false, false, "",
    false, false, [],
    false, false, false,
    false, false, false);
  var b := TwinComputeFull(empty);
  assert !b.valid;
}
