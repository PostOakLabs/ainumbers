// Target: art-195-creative-commons-license-chooser. Model of compute(pp).output_payload.
// compliance_flags, buildArtifact and the hash are not modelled.
// JSON values as the driver tags them. Every test on a value is made in this model.
// A number is carried as its JavaScript String() form: exact, and only compared or echoed.
datatype KV = KV(k: string, v: J)
datatype J = JU | JN | JB(b: bool) | JNum(s: string) | JS(s: string) | JA(xs: seq<J>) | JO(kvs: seq<KV>)

function Lookup(kvs: seq<KV>, k: string): J
  decreases |kvs|
{
  if |kvs| == 0 then JU else if kvs[0].k == k then kvs[0].v else Lookup(kvs[1..], k)
}
function Get(v: J, k: string): J { if v.JO? then Lookup(v.kvs, k) else JU }
predicate Nullish(v: J) { v.JU? || v.JN? }
predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(s) => s != "0"
  case JS(s) => s != ""
  case JA(_) => true
  case JO(_) => true
}
// JavaScript ===: two objects or arrays parsed from JSON are never the same reference.
predicate SEq(a: J, b: J) { !a.JA? && !a.JO? && a == b }
// destructuring default: applies to undefined only
function Def(v: J, d: J): J { if v.JU? then d else v }
// the ?? null operator
function OrNull(v: J): J { if Nullish(v) then JN else v }

// String(v): arrays join their elements (null becomes empty), objects give [object Object],
// and an object with its own toString key (not callable after JSON.parse) throws.
predicate BadString(v: J)
  decreases v
{
  match v
  case JO(kvs) => exists i :: 0 <= i < |kvs| && kvs[i].k == "toString"
  case JA(xs) => exists i :: 0 <= i < |xs| && BadString(xs[i])
  case _ => false
}
function Str(v: J): string
  decreases v, 0
{
  match v
  case JU => "undefined"
  case JN => "null"
  case JB(b) => if b then "true" else "false"
  case JNum(s) => s
  case JS(s) => s
  case JA(xs) => Join(xs)
  case JO(_) => "[object Object]"
}
function Join(xs: seq<J>): string
  decreases xs, 1
{
  if |xs| == 0 then "" else
  var head := if Nullish(xs[0]) then "" else Str(xs[0]);
  if |xs| == 1 then head else head + "," + Join(xs[1..])
}

predicate Ws(c: char)
{
  c == '\t' || c == '\n' || c == '\U{000B}' || c == '\U{000C}' || c == '\r' || c == ' ' || c == '\U{00A0}' || c == '\U{1680}' || ('\U{2000}' <= c <= '\U{200A}') || c == '\U{2028}' || c == '\U{2029}' || c == '\U{202F}' || c == '\U{205F}' || c == '\U{3000}' || c == '\U{FEFF}'
}
function TrimStart(s: string): string
  decreases |s|
{
  if |s| > 0 && Ws(s[0]) then TrimStart(s[1..]) else s
}
function TrimEnd(s: string): string
  decreases |s|
{
  if |s| > 0 && Ws(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
}
function Trim(s: string): string { TrimEnd(TrimStart(s)) }

datatype Lic = Lic(id: string, name: string, url: string, elements: seq<string>, attribution: bool)
datatype Out = Out(refused: bool, license_id: string, license_name: string, license_url: string, spdx_id: string, required_elements: seq<string>, attribution_required: bool, source: string, disclaimer: string)
const SOURCE: string := "https://creativecommons.org/choose/"
const DISC: string := "Selection only. Not legal advice. Verify against the canonical CC deeds before relying on any output for commercial or legal decisions."
function Or(v: J, d: J): J { if Nullish(v) then d else v }
predicate Yes(v: J) { v == JB(true) || v == JS("yes") }
predicate Waive(pp: J) { Yes(Or(Get(pp, "waive_all_rights"), JB(false))) }
predicate Com(pp: J) { Yes(Or(Get(pp, "allow_commercial"), JB(true))) }
function Raw(pp: J): J { Or(Get(pp, "allow_adaptations"), JS("yes")) }
function Chosen(pp: J): J { if Truthy(Raw(pp)) then Raw(pp) else JS("yes") }
// lower case as far as the two compared words need it: A to Z, and the Kelvin sign which lower cases to k
function Low(c: char): char { if 'A' <= c <= 'Z' then (c as int + 32) as char else if c == '\U{212A}' then 'k' else c }
function Lower(s: string): string
  decreases |s|
{
  if |s| == 0 then "" else [Low(s[0])] + Lower(s[1..])
}
predicate Throws(pp: J) { !Waive(pp) && BadString(Chosen(pp)) }
function Adapt(pp: J): string { if BadString(Chosen(pp)) then "" else Trim(Lower(Str(Chosen(pp)))) }
function Select(waive: bool, com: bool, adapt: string): string
{
  if waive then "CC0-1.0"
  else if com then (if adapt == "share_alike" then "CC-BY-SA-4.0" else if adapt == "none" then "CC-BY-ND-4.0" else "CC-BY-4.0")
  else if adapt == "share_alike" then "CC-BY-NC-SA-4.0" else if adapt == "none" then "CC-BY-NC-ND-4.0" else "CC-BY-NC-4.0"
}
function Table(i: string): Lic
{
  if i == "CC-BY-4.0" then Lic(i, "CC BY 4.0 (Attribution)", "https://creativecommons.org/licenses/by/4.0/", ["BY"], true)
  else if i == "CC-BY-SA-4.0" then Lic(i, "CC BY-SA 4.0 (Attribution-ShareAlike)", "https://creativecommons.org/licenses/by-sa/4.0/", ["BY", "SA"], true)
  else if i == "CC-BY-ND-4.0" then Lic(i, "CC BY-ND 4.0 (Attribution-NoDerivatives)", "https://creativecommons.org/licenses/by-nd/4.0/", ["BY", "ND"], true)
  else if i == "CC-BY-NC-4.0" then Lic(i, "CC BY-NC 4.0 (Attribution-NonCommercial)", "https://creativecommons.org/licenses/by-nc/4.0/", ["BY", "NC"], true)
  else if i == "CC-BY-NC-SA-4.0" then Lic(i, "CC BY-NC-SA 4.0 (Attribution-NonCommercial-ShareAlike)", "https://creativecommons.org/licenses/by-nc-sa/4.0/", ["BY", "NC", "SA"], true)
  else if i == "CC-BY-NC-ND-4.0" then Lic(i, "CC BY-NC-ND 4.0 (Attribution-NonCommercial-NoDerivatives)", "https://creativecommons.org/licenses/by-nc-nd/4.0/", ["BY", "NC", "ND"], true)
  else Lic("CC0-1.0", "CC0 1.0 Universal (Public Domain Dedication)", "https://creativecommons.org/publicdomain/zero/1.0/", [], false)
}

predicate RefusalRule(pp: J, o: Out) { o.refused <==> Throws(pp) }
predicate ChoiceRule(pp: J, o: Out) { o.license_id == Select(Waive(pp), Com(pp), Adapt(pp)) }
predicate NameRule(o: Out) { o.license_name == Table(o.license_id).name }
predicate UrlRule(o: Out) { o.license_url == Table(o.license_id).url }
predicate ElementsRule(o: Out) { o.required_elements == Table(o.license_id).elements }
predicate AttributionRule(o: Out) { o.attribution_required == Table(o.license_id).attribution }
predicate SameId(o: Out) { o.spdx_id == o.license_id }
predicate NoElementsIffNoAttribution(o: Out) { o.attribution_required <==> |o.required_elements| > 0 }
predicate PublicDomainIffNoAttribution(o: Out) { !o.attribution_required <==> o.license_id == "CC0-1.0" }

lemma WitnessLower()
  ensures Low('N') == 'n' && Low('\U{212A}') == 'k'
{ }
lemma WitnessSelect()
  ensures Select(true, true, "") == "CC0-1.0" && Select(false, false, "none") == "CC-BY-NC-ND-4.0"
  ensures !Table("CC0-1.0").attribution && Table("CC-BY-4.0").attribution
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures o.refused <==> Throws(pp)
  ensures o.license_id == Select(Waive(pp), Com(pp), Adapt(pp))
  ensures o.license_name == Table(o.license_id).name
  ensures o.license_url == Table(o.license_id).url
  ensures o.required_elements == Table(o.license_id).elements
  ensures o.attribution_required == Table(o.license_id).attribution
  ensures o.spdx_id == o.license_id
  ensures o.source == SOURCE
  ensures o.disclaimer == DISC
  ensures o.attribution_required <==> |o.required_elements| > 0
  ensures !o.attribution_required <==> o.license_id == "CC0-1.0"
{
  var chosen := Select(Waive(pp), Com(pp), Adapt(pp));
  var l := Table(chosen);
  o := Out(Throws(pp), chosen, l.name, l.url, chosen, l.elements, l.attribution, SOURCE, DISC);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert RefusalRule(pp, o);
  assert ChoiceRule(pp, o);
  assert NameRule(o);
  assert UrlRule(o);
  assert ElementsRule(o);
  assert AttributionRule(o);
  assert SameId(o);
  assert o.source == SOURCE;
  assert o.disclaimer == DISC;
  assert NoElementsIffNoAttribution(o);
  assert PublicDomainIffNoAttribution(o);
}
