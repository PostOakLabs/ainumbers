// Model of the attribution generator: required fields, the seven Creative Commons
// licences, the plain-text line, the linked-data record and the HTML snippet.

datatype Option<T> = None | Some(value: T)
  datatype JsonLd = JsonLd(
    id: Option<seq<char>>,
    typ: seq<char>,
    title: seq<char>,
    creator: seq<char>,
    source: Option<seq<char>>,
    license: seq<char>,
    attributionURL: Option<seq<char>>,
    attributionName: seq<char>
  )
  datatype Out = Out(
    tasl_line: seq<char>,
    json_ld: Option<JsonLd>,
    rdfa_html: seq<char>,
    license_name: seq<char>,
    license_spdx: seq<char>,
    license_url: seq<char>,
    valid: bool,
    errors: seq<seq<char>>,
    disclaimer: seq<char>,
    compliance_flags: seq<seq<char>>,
    context: seq<seq<char>>
  )
  datatype License = License(name: seq<char>, url: seq<char>, spdx: seq<char>, short: seq<char>)
  function INVALID_DISCLAIMER(): seq<char> {
    "Not legal advice. This output formats attribution metadata only. Consult a licensed attorney for your jurisdiction."
  }
  function VALID_DISCLAIMER(): seq<char> {
    "Not legal advice. This output formats attribution metadata only. Verify against the current CC ccREL specification before relying on it for commercial or legal purposes. Consult a licensed attorney for your jurisdiction."
  }
  function CC0(): seq<char> { "CC0-1.0" }
  function CCBY(): seq<char> { "CC-BY-4.0" }
  function CCBYSA(): seq<char> { "CC-BY-SA-4.0" }
  function CCBYND(): seq<char> { "CC-BY-ND-4.0" }
  function CCBYNC(): seq<char> { "CC-BY-NC-4.0" }
  function CCBYNCSA(): seq<char> { "CC-BY-NC-SA-4.0" }
  function CCBYNCND(): seq<char> { "CC-BY-NC-ND-4.0" }
  predicate IsKnownLicense(id: seq<char>) {
    id == CC0() || id == CCBY() || id == CCBYSA() || id == CCBYND() || id == CCBYNC() || id == CCBYNCSA() || id == CCBYNCND()
  }
  function LicenseOf(id: seq<char>): License
    requires IsKnownLicense(id)
  {
    if id == CC0() then License("CC0 1.0 Universal", "https://creativecommons.org/publicdomain/zero/1.0/", "CC0-1.0", "CC0 1.0")
    else if id == CCBY() then License("Creative Commons Attribution 4.0 International", "https://creativecommons.org/licenses/by/4.0/", "CC-BY-4.0", "CC BY 4.0")
    else if id == CCBYSA() then License("Creative Commons Attribution-ShareAlike 4.0 International", "https://creativecommons.org/licenses/by-sa/4.0/", "CC-BY-SA-4.0", "CC BY-SA 4.0")
    else if id == CCBYND() then License("Creative Commons Attribution-NoDerivatives 4.0 International", "https://creativecommons.org/licenses/by-nd/4.0/", "CC-BY-ND-4.0", "CC BY-ND 4.0")
    else if id == CCBYNC() then License("Creative Commons Attribution-NonCommercial 4.0 International", "https://creativecommons.org/licenses/by-nc/4.0/", "CC-BY-NC-4.0", "CC BY-NC 4.0")
    else if id == CCBYNCSA() then License("Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International", "https://creativecommons.org/licenses/by-nc-sa/4.0/", "CC-BY-NC-SA-4.0", "CC BY-NC-SA 4.0")
    else License("Creative Commons Attribution-NonCommercial-NoDerivatives 4.0 International", "https://creativecommons.org/licenses/by-nc-nd/4.0/", "CC-BY-NC-ND-4.0", "CC BY-NC-ND 4.0")
  }
  function LicenseError(): seq<char> {
    "license must be one of: CC0-1.0, CC-BY-4.0, CC-BY-SA-4.0, CC-BY-ND-4.0, CC-BY-NC-4.0, CC-BY-NC-SA-4.0, CC-BY-NC-ND-4.0"
  }
  function AttrUrl(workUrl: seq<char>, sourceUrl: seq<char>): seq<char> {
    if |workUrl| > 0 then workUrl else sourceUrl
  }
  function Tasl(title: seq<char>, creator: seq<char>, attrUrl: seq<char>, lic: License, licenseId: seq<char>): seq<char> {
    if licenseId == CC0() then
      if |attrUrl| > 0 then
        "\"" + title + "\" (" + attrUrl + ") by " + creator + " is marked with " + lic.short + " (" + lic.url + ")."
      else
        "\"" + title + "\" by " + creator + " is marked with " + lic.short + "."
    else
      var base := "\"" + title + "\" by " + creator;
      var withUrl := if |attrUrl| > 0 then base + " (" + attrUrl + ")" else base;
      withUrl + " is licensed under " + lic.short + " (" + lic.url + ")."
  }
  function Rdfa(title: seq<char>, creator: seq<char>, attrUrl: seq<char>, sourceUrl: seq<char>, lic: License, licenseId: seq<char>): seq<char> {
    var about := if |attrUrl| > 0 then " about=\"" + attrUrl + "\"" else "";
    if licenseId == CC0() then
      "<p xmlns:cc=\"https://creativecommons.org/ns#\" xmlns:dct=\"http://purl.org/dc/terms/\"" + about + ">\n" +
      "  <span property=\"dct:title\">" + title + "</span>\n" +
      "  by <span property=\"cc:attributionName\">" + creator + "</span>\n" +
      "  is marked with\n" +
      "  <a rel=\"license\" href=\"" + lic.url + "\">" + lic.short + "</a>.\n" +
      "</p>"
    else
      "<p xmlns:cc=\"https://creativecommons.org/ns#\" xmlns:dct=\"http://purl.org/dc/terms/\"" + about + ">\n" +
      "  <span property=\"dct:title\">" + title + "</span> by\n" +
      "  <a rel=\"cc:attributionURL\" href=\"" + (if |attrUrl| > 0 then attrUrl else sourceUrl) + "\" property=\"cc:attributionName\">" + creator + "</a>\n" +
      "  is licensed under\n" +
      "  <a rel=\"license\" href=\"" + lic.url + "\">" + lic.short + "</a>.\n" +
      "</p>"
  }
  function JsonLdOut(title: seq<char>, creator: seq<char>, sourceUrl: seq<char>, workUrl: seq<char>, lic: License): JsonLd {
    var attr := AttrUrl(workUrl, sourceUrl);
    JsonLd(
      if |attr| > 0 then Some(attr) else None,
      "cc:Work",
      title,
      creator,
      if |sourceUrl| > 0 then Some(sourceUrl) else None,
      lic.url,
      if |attr| > 0 then Some(attr) else None,
      creator
    )
  }
  function ValidFlags(): seq<seq<char>> {
    ["ATTRIBUTION_GENERATED", "CCREL_VALID", "TASL_FORMATTED", "JSON_LD_EMITTED", "RDFA_EMITTED"]
  }
  lemma ValidFlagsLen()
    ensures |ValidFlags()| == 5
  {}
  lemma KnownLicenseNonEmpty(id: seq<char>)
    requires IsKnownLicense(id)
    ensures LicenseOf(id).url != "" && LicenseOf(id).short != "" && LicenseOf(id).spdx != "" && LicenseOf(id).name != ""
  {}
  predicate isSpace(c: char)
{
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 160 || n == 5760 || (8192 <= n <= 8202) || n == 8232 || n == 8233 || n == 8239 || n == 8287 || n == 12288 || n == 65279
}
function trimStart(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && isSpace(s[0]) then trimStart(s[1..]) else s
}
function trimEnd(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && isSpace(s[|s| - 1]) then trimEnd(s[..|s| - 1]) else s
}
function Context(): seq<seq<char>> { ["https://creativecommons.org/ns#", "http://purl.org/dc/elements/1.1/", "http://purl.org/dc/terms/"] }
function San(v: Option<seq<char>>): seq<char> { if v.Some? then trimEnd(trimStart(v.value)) else "" }
// The licence table, as the tool reads it.
predicate Listed(id: seq<char>) { IsKnownLicense(id) }
function Lic(id: seq<char>): License
  requires Listed(id)
{
  LicenseOf(id)
}
function OutUrl(id: seq<char>): seq<char>
  requires Listed(id)
{
  LicenseOf(id).url
}
function ErrorsOf(title: seq<char>, creator: seq<char>, sourceUrl: seq<char>, licenseId: seq<char>): seq<seq<char>>
{
  (if |title| == 0 then ["title is required"] else []) + (if |creator| == 0 then ["creator is required"] else [])
  + (if |sourceUrl| == 0 then ["source_url is required"] else []) + (if !Listed(licenseId) then [LicenseError()] else [])
}
method TwinCompute(t: Option<seq<char>>, c: Option<seq<char>>, s: Option<seq<char>>, l: Option<seq<char>>, w: Option<seq<char>>) returns (o: Out)
  ensures !o.valid ==> o.tasl_line == "" && o.json_ld == None && o.rdfa_html == "" && |o.errors| > 0
  ensures !o.valid ==> o.disclaimer == INVALID_DISCLAIMER()
  ensures o.valid ==> o.disclaimer == VALID_DISCLAIMER()
  ensures o.valid ==> o.license_name != "" && o.license_spdx != "" && o.license_url != ""
  ensures o.valid ==> o.tasl_line != "" && o.rdfa_html != "" && o.json_ld != None
  ensures o.valid && San(l) == CC0() ==> o.tasl_line == Tasl(San(t), San(c), AttrUrl(San(w), San(s)), LicenseOf(CC0()), CC0())
  ensures o.valid && San(l) != CC0() && Listed(San(l)) ==> o.tasl_line == Tasl(San(t), San(c), AttrUrl(San(w), San(s)), Lic(San(l)), San(l))
  ensures o.valid ==> o.json_ld.value.typ == "cc:Work"
  ensures o.valid ==> o.json_ld.value.title == San(t)
  ensures o.valid ==> o.json_ld.value.creator == San(c)
  ensures o.valid ==> o.json_ld.value.source == Some(San(s))
  ensures o.valid ==> o.json_ld.value.license == o.license_url
  ensures o.valid ==> o.json_ld.value.attributionName == San(c)
  ensures o.valid ==> o.json_ld.value.id == (if |AttrUrl(San(w), San(s))| > 0 then Some(AttrUrl(San(w), San(s))) else None)
  ensures o.valid ==> o.json_ld.value.attributionURL == (if |AttrUrl(San(w), San(s))| > 0 then Some(AttrUrl(San(w), San(s))) else None)
  ensures o.valid ==> o.compliance_flags == ValidFlags()
  ensures !o.valid ==> o.compliance_flags == []
  ensures o.valid ==> o.context == Context()
  ensures o.valid <==> ErrorsOf(San(t), San(c), San(s), San(l)) == []
  ensures o.errors == ErrorsOf(San(t), San(c), San(s), San(l))
  ensures o.valid ==> Listed(San(l)) && o.rdfa_html == Rdfa(San(t), San(c), AttrUrl(San(w), San(s)), San(s), Lic(San(l)), San(l))
  ensures o.valid ==> Listed(San(l)) && o.license_name == Lic(San(l)).name && o.license_spdx == Lic(San(l)).spdx && o.license_url == OutUrl(San(l))
{
  var title := San(t);
  var creator := San(c);
  var sourceUrl := San(s);
  var licenseId := San(l);
  var workUrl := San(w);
  var errs := ErrorsOf(title, creator, sourceUrl, licenseId);
  if |errs| > 0 || !Listed(licenseId) {
    o := Out("", None, "", "", "", "", false, errs, INVALID_DISCLAIMER(), [], []);
  } else {
    var lic := Lic(licenseId);
    var attr := AttrUrl(workUrl, sourceUrl);
    var tasl := Tasl(title, creator, attr, lic, licenseId);
    var j := JsonLdOut(title, creator, sourceUrl, workUrl, lic).(license := OutUrl(licenseId));
    var rdfa := Rdfa(title, creator, attr, sourceUrl, lic, licenseId);
    o := Out(tasl, Some(j), rdfa, lic.name, lic.spdx, OutUrl(licenseId), true, [], VALID_DISCLAIMER(), ValidFlags(), Context());
  }
}

method TwinComputeFull(t: Option<seq<char>>, c: Option<seq<char>>, s: Option<seq<char>>, l: Option<seq<char>>, w: Option<seq<char>>) returns (o: Out)
{
  o := TwinCompute(t, c, s, l, w);
}

method AssertSpec(t: Option<seq<char>>, c: Option<seq<char>>, s: Option<seq<char>>, l: Option<seq<char>>, w: Option<seq<char>>)
{
  var o := TwinCompute(t, c, s, l, w);
  assert !o.valid ==> o.tasl_line == "" && o.json_ld == None && o.rdfa_html == "" && |o.errors| > 0;
  assert !o.valid ==> o.disclaimer == INVALID_DISCLAIMER();
  assert o.valid ==> o.disclaimer == VALID_DISCLAIMER();
  assert o.valid ==> o.license_name != "" && o.license_spdx != "" && o.license_url != "";
  assert o.valid ==> o.tasl_line != "" && o.rdfa_html != "" && o.json_ld != None;
  assert o.valid && San(l) == CC0() ==> o.tasl_line == Tasl(San(t), San(c), AttrUrl(San(w), San(s)), LicenseOf(CC0()), CC0());
  assert o.valid && San(l) != CC0() && Listed(San(l)) ==> o.tasl_line == Tasl(San(t), San(c), AttrUrl(San(w), San(s)), Lic(San(l)), San(l));
  assert o.valid ==> o.json_ld.value.typ == "cc:Work";
  assert o.valid ==> o.json_ld.value.title == San(t);
  assert o.valid ==> o.json_ld.value.creator == San(c);
  assert o.valid ==> o.json_ld.value.source == Some(San(s));
  assert o.valid ==> o.json_ld.value.license == o.license_url;
  assert o.valid ==> o.json_ld.value.attributionName == San(c);
  assert o.valid ==> o.json_ld.value.id == (if |AttrUrl(San(w), San(s))| > 0 then Some(AttrUrl(San(w), San(s))) else None);
  assert o.valid ==> o.json_ld.value.attributionURL == (if |AttrUrl(San(w), San(s))| > 0 then Some(AttrUrl(San(w), San(s))) else None);
  assert o.valid ==> o.compliance_flags == ValidFlags();
  assert !o.valid ==> o.compliance_flags == [];
  assert o.valid ==> o.context == Context();
  assert o.valid <==> ErrorsOf(San(t), San(c), San(s), San(l)) == [];
  assert o.errors == ErrorsOf(San(t), San(c), San(s), San(l));
  assert o.valid ==> Listed(San(l)) && o.rdfa_html == Rdfa(San(t), San(c), AttrUrl(San(w), San(s)), San(s), Lic(San(l)), San(l));
  assert o.valid ==> Listed(San(l)) && o.license_name == Lic(San(l)).name && o.license_spdx == Lic(San(l)).spdx && o.license_url == OutUrl(San(l));
}
