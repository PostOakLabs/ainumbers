// Target: art-163-vida-oss-registration-router. Model of compute(pp).output_payload.
// Outputs are bool or seq<char>. A null recommended_scheme is the empty text; a bool flag
// marks a null scheme_rationale. The raw supply fields arrive tagged; the empty-text
// default, trimming and upper-casing are done in this model.
// compliance_flags, buildArtifact and the hash are outside output_payload and are not compared.

const NONE: seq<char> := ""
const UNION: seq<char> := "Union_OSS"
const DOMESTIC: seq<char> := "Domestic_VAT"
const NONUNION: seq<char> := "Non_Union_OSS"
const IOSS: seq<char> := "IOSS"

function Same(a: seq<char>, b: seq<char>): bool
{
  a == b
}

function MemberState(s: seq<char>): bool
{
  Same(s, "AT") || Same(s, "BE") || Same(s, "BG") || Same(s, "CY") ||
  Same(s, "CZ") || Same(s, "DE") || Same(s, "DK") || Same(s, "EE") ||
  Same(s, "ES") || Same(s, "FI") || Same(s, "FR") || Same(s, "GR") ||
  Same(s, "HR") || Same(s, "HU") || Same(s, "IE") || Same(s, "IT") ||
  Same(s, "LT") || Same(s, "LU") || Same(s, "LV") || Same(s, "MT") ||
  Same(s, "NL") || Same(s, "PL") || Same(s, "PT") || Same(s, "RO") ||
  Same(s, "SE") || Same(s, "SI") || Same(s, "SK")
}

function StartsB2C(s: seq<char>): bool
{
  |s| >= 3 && s[0] == 'B' && s[1] == '2' && s[2] == 'C'
}

function IsB2C(s: seq<char>): bool
{
  StartsB2C(s) || Same(s, "deemed_supplier") || Same(s, "stock_transfer")
}

function SchemeOf(raw: seq<char>, seller: seq<char>, dest: seq<char>): seq<char>
{
  if Same(raw, "stock_transfer") then UNION
  else if IsB2C(raw) && MemberState(seller) && MemberState(dest) && !Same(seller, dest) then UNION
  else if IsB2C(raw) && MemberState(seller) && Same(seller, dest) then DOMESTIC
  else if IsB2C(raw) && !MemberState(seller) && MemberState(dest) && (Same(raw, "B2C_digital") || Same(raw, "deemed_supplier")) then NONUNION
  else if IsB2C(raw) && !MemberState(seller) && MemberState(dest) then IOSS
  else NONE
}

function RationaleOf(raw: seq<char>, seller: seq<char>, dest: seq<char>): seq<char>
{
  if Same(raw, "stock_transfer") then "ViDA extends Union OSS to cover B2C stock transfers from 2028-07-01"
  else if IsB2C(raw) && MemberState(seller) && MemberState(dest) && !Same(seller, dest) then "EU-established supplier, cross-border B2C supply within EU"
  else if IsB2C(raw) && MemberState(seller) && Same(seller, dest) then "Same-MS supply: domestic VAT registration applies, not OSS"
  else if IsB2C(raw) && !MemberState(seller) && MemberState(dest) && (Same(raw, "B2C_digital") || Same(raw, "deemed_supplier")) then "Non-EU supplier: digital or platform-facilitated B2C services to EU consumers"
  else if IsB2C(raw) && !MemberState(seller) && MemberState(dest) then "Non-EU supplier importing goods (≤EUR 150) to EU B2C consumers via IOSS"
  else ""
}

function EligibleOf(scheme: seq<char>): bool
{
  scheme != NONE && scheme != DOMESTIC
}

function MatchedBranch(raw: seq<char>, seller: seq<char>, dest: seq<char>): bool
{
  Same(raw, "stock_transfer") ||
  (IsB2C(raw) && MemberState(seller) && MemberState(dest) && !Same(seller, dest)) ||
  (IsB2C(raw) && MemberState(seller) && Same(seller, dest)) ||
  (IsB2C(raw) && !MemberState(seller) && MemberState(dest))
}

datatype Out = Out(
  recommended_scheme: seq<char>,
  scheme_rationale: seq<char>,
  scheme_rationale_present: bool,
  eligible_for_oss: bool,
  supply_type: seq<char>,
  seller_establishment: seq<char>,
  destination_member_state: seq<char>,
  seller_in_eu: bool,
  dest_in_eu: bool,
  is_b2c: bool
)

method TwinCompute(raw_supply_type: seq<char>, seller_ms: seq<char>, dest_ms: seq<char>) returns (o: Out)
  // SPEC S0 (the scheme rule, with every case written out in its own conditions)
  ensures o.recommended_scheme == (if Same(raw_supply_type, "stock_transfer") then UNION else if IsB2C(raw_supply_type) && MemberState(seller_ms) && MemberState(dest_ms) && !Same(seller_ms, dest_ms) then UNION else if IsB2C(raw_supply_type) && MemberState(seller_ms) && Same(seller_ms, dest_ms) then DOMESTIC else if IsB2C(raw_supply_type) && !MemberState(seller_ms) && MemberState(dest_ms) && (Same(raw_supply_type, "B2C_digital") || Same(raw_supply_type, "deemed_supplier")) then NONUNION else if IsB2C(raw_supply_type) && !MemberState(seller_ms) && MemberState(dest_ms) then IOSS else NONE)
  // SPEC S14 (definitional mirror of scheme_rationale, an EXACT-pinned field)
  ensures o.scheme_rationale == RationaleOf(raw_supply_type, seller_ms, dest_ms)
  // SPEC S15 (scheme_rationale is JS null exactly when no routing branch matched)
  ensures o.scheme_rationale_present == MatchedBranch(raw_supply_type, seller_ms, dest_ms)
  // SPEC S1 to S6 (one per scheme) are covered by S0 above, which states each case in full.
  // SPEC S7
  ensures o.eligible_for_oss == (o.recommended_scheme != NONE && o.recommended_scheme != DOMESTIC)
  // SPEC S8
  ensures o.seller_in_eu == MemberState(seller_ms)
  // SPEC S9
  ensures o.dest_in_eu == MemberState(dest_ms)
  // SPEC S10
  ensures o.is_b2c == IsB2C(raw_supply_type)
  // SPEC S11
  ensures o.seller_establishment == seller_ms
  // SPEC S12
  ensures o.destination_member_state == dest_ms
  // SPEC S13
  ensures o.supply_type == raw_supply_type
{
  var scheme: seq<char> := NONE;
  var rationale: seq<char> := "";
  var rationale_present: bool := false;

  if (Same(raw_supply_type, "stock_transfer")) {
    scheme := UNION;
    rationale := "ViDA extends Union OSS to cover B2C stock transfers from 2028-07-01";
    rationale_present := true;
  } else if (IsB2C(raw_supply_type) && MemberState(seller_ms) && MemberState(dest_ms) && !Same(seller_ms, dest_ms)) {
    scheme := UNION;
    rationale := "EU-established supplier, cross-border B2C supply within EU";
    rationale_present := true;
  } else if (IsB2C(raw_supply_type) && MemberState(seller_ms) && Same(seller_ms, dest_ms)) {
    scheme := DOMESTIC;
    rationale := "Same-MS supply: domestic VAT registration applies, not OSS";
    rationale_present := true;
  } else if (IsB2C(raw_supply_type) && !MemberState(seller_ms) && MemberState(dest_ms) && (Same(raw_supply_type, "B2C_digital") || Same(raw_supply_type, "deemed_supplier"))) {
    scheme := NONUNION;
    rationale := "Non-EU supplier: digital or platform-facilitated B2C services to EU consumers";
    rationale_present := true;
  } else if (IsB2C(raw_supply_type) && !MemberState(seller_ms) && MemberState(dest_ms)) {
    scheme := IOSS;
    rationale := "Non-EU supplier importing goods (≤EUR 150) to EU B2C consumers via IOSS";
    rationale_present := true;
  }

  o := Out(scheme, rationale, rationale_present, EligibleOf(scheme), raw_supply_type, seller_ms, dest_ms, MemberState(seller_ms), MemberState(dest_ms), IsB2C(raw_supply_type));
}

lemma SameRefl(a: seq<char>)
  ensures Same(a, a)
{
}

lemma EligibleOfDef(scheme: seq<char>)
  ensures EligibleOf(scheme) == (scheme != NONE && scheme != DOMESTIC)
{
}

lemma SchemeOfStock(raw: seq<char>, seller: seq<char>, dest: seq<char>)
  requires Same(raw, "stock_transfer")
  ensures Same(SchemeOf(raw, seller, dest), UNION)
{
}

lemma SchemeOfExhaustive(raw: seq<char>, seller: seq<char>, dest: seq<char>)
  ensures Same(SchemeOf(raw, seller, dest), UNION) || Same(SchemeOf(raw, seller, dest), DOMESTIC) || Same(SchemeOf(raw, seller, dest), NONUNION) || Same(SchemeOf(raw, seller, dest), IOSS) || Same(SchemeOf(raw, seller, dest), NONE)
{
}

method AssertSpecOnFixtures()
{
  var o1 := TwinCompute("B2C_digital", "DE", "FR");
  assert Same(o1.recommended_scheme, UNION);
  assert o1.scheme_rationale_present;
  assert Same(o1.scheme_rationale, "EU-established supplier, cross-border B2C supply within EU");
  assert o1.eligible_for_oss;
  assert Same(o1.seller_establishment, "DE");
  assert Same(o1.destination_member_state, "FR");
  assert o1.seller_in_eu;
  assert o1.dest_in_eu;
  assert o1.is_b2c;

  var o2 := TwinCompute("B2C_digital", "US", "DE");
  assert Same(o2.recommended_scheme, NONUNION);
  assert Same(o2.scheme_rationale, "Non-EU supplier: digital or platform-facilitated B2C services to EU consumers");
  assert o2.eligible_for_oss;
  assert !o2.seller_in_eu;
  assert o2.dest_in_eu;

  var o3 := TwinCompute("B2C_digital", "DE", "DE");
  assert Same(o3.recommended_scheme, DOMESTIC);
  assert !o3.eligible_for_oss;

  var o4 := TwinCompute("stock_transfer", "DE", "DE");
  assert Same(o4.recommended_scheme, UNION);

  var o5 := TwinCompute("B2C_goods", "US", "FR");
  assert Same(o5.recommended_scheme, IOSS);
  assert o5.scheme_rationale_present;
  assert o5.eligible_for_oss;

  var o6 := TwinCompute("unknown", "US", "FR");
  assert Same(o6.recommended_scheme, NONE);
  assert !o6.scheme_rationale_present;
  assert !o6.eligible_for_oss;
  assert !o6.is_b2c;
}

// ---- raw tagged input ----

datatype Slot = Missing | Text(s: seq<char>) | Other

function textOf(v: Slot): seq<char>
{
  if v.Text? then v.s else ""
}

// The whitespace set of JavaScript trim().
predicate IsWs(c: char)
{
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 160 || n == 5760 || (8192 <= n <= 8202) || n == 8232 || n == 8233 || n == 8239 || n == 8287 || n == 12288 || n == 65279
}

function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWs(s[0]) then TrimLeft(s[1..]) else s
}

function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWs(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}

function Upper(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => if 'a' <= s[i] <= 'z' then (s[i] as int - 32) as char else s[i])
}

function Country(v: Slot): seq<char>
{
  Upper(TrimRight(TrimLeft(textOf(v))))
}

// Upper-casing is modelled for ASCII text only.
predicate NonAscii(s: seq<char>)
{
  exists i :: 0 <= i < |s| && s[i] as int > 127
}

predicate Outside(seller: Slot, dest: Slot)
{
  NonAscii(Country(seller)) || NonAscii(Country(dest))
}

method TwinComputeFull(supplyType: Slot, seller: Slot, dest: Slot) returns (o: Out)
{
  o := TwinCompute(textOf(supplyType), Country(seller), Country(dest));
}

method AssertSpec(raw_supply_type: seq<char>, seller_ms: seq<char>, dest_ms: seq<char>)
{
  var o := TwinCompute(raw_supply_type, seller_ms, dest_ms);
  assert NONE == "";
  assert UNION == "Union_OSS";
  assert DOMESTIC == "Domestic_VAT";
  assert NONUNION == "Non_Union_OSS";
  assert IOSS == "IOSS";
  assert o.recommended_scheme == (if Same(raw_supply_type, "stock_transfer") then UNION else if IsB2C(raw_supply_type) && MemberState(seller_ms) && MemberState(dest_ms) && !Same(seller_ms, dest_ms) then UNION else if IsB2C(raw_supply_type) && MemberState(seller_ms) && Same(seller_ms, dest_ms) then DOMESTIC else if IsB2C(raw_supply_type) && !MemberState(seller_ms) && MemberState(dest_ms) && (Same(raw_supply_type, "B2C_digital") || Same(raw_supply_type, "deemed_supplier")) then NONUNION else if IsB2C(raw_supply_type) && !MemberState(seller_ms) && MemberState(dest_ms) then IOSS else NONE);
  assert o.scheme_rationale == RationaleOf(raw_supply_type, seller_ms, dest_ms);
  assert o.scheme_rationale_present == MatchedBranch(raw_supply_type, seller_ms, dest_ms);
  assert o.eligible_for_oss == (o.recommended_scheme != NONE && o.recommended_scheme != DOMESTIC);
  assert o.seller_in_eu == MemberState(seller_ms);
  assert o.dest_in_eu == MemberState(dest_ms);
  assert o.is_b2c == IsB2C(raw_supply_type);
  assert o.seller_establishment == seller_ms;
  assert o.destination_member_state == dest_ms;
  assert o.supply_type == raw_supply_type;

  // Member-state table.
  assert MemberState("AT");
  assert MemberState("BE");
  assert MemberState("BG");
  assert MemberState("CY");
  assert MemberState("CZ");
  assert MemberState("DE");
  assert MemberState("DK");
  assert MemberState("EE");
  assert MemberState("ES");
  assert MemberState("FI");
  assert MemberState("FR");
  assert MemberState("GR");
  assert MemberState("HR");
  assert MemberState("HU");
  assert MemberState("IE");
  assert MemberState("IT");
  assert MemberState("LT");
  assert MemberState("LU");
  assert MemberState("LV");
  assert MemberState("MT");
  assert MemberState("NL");
  assert MemberState("PL");
  assert MemberState("PT");
  assert MemberState("RO");
  assert MemberState("SE");
  assert MemberState("SI");
  assert MemberState("SK");
  assert !MemberState("");
  assert !MemberState("GB");
  assert !MemberState("US");
  assert !MemberState("de");
  assert !MemberState("DE ");
  // Supply-type classifier.
  assert StartsB2C("B2C");
  assert StartsB2C("B2C_digital");
  assert !StartsB2C("B2");
  assert !StartsB2C("B2D");
  assert !StartsB2C("");
  assert !StartsB2C("b2c");
  assert IsB2C("B2C_goods");
  assert IsB2C("deemed_supplier");
  assert IsB2C("stock_transfer");
  assert !IsB2C("Transfer");
  // Tagged text extraction.
  assert textOf(Text("abc")) == "abc";
  assert textOf(Missing) == "";
  assert textOf(Other) == "";
  // Whitespace code points.
  assert IsWs(9 as char);
  assert IsWs(10 as char);
  assert IsWs(11 as char);
  assert IsWs(12 as char);
  assert IsWs(13 as char);
  assert IsWs(32 as char);
  assert IsWs(160 as char);
  assert IsWs(5760 as char);
  assert IsWs(8192 as char);
  assert IsWs(8202 as char);
  assert IsWs(8232 as char);
  assert IsWs(8233 as char);
  assert IsWs(8239 as char);
  assert IsWs(8287 as char);
  assert IsWs(12288 as char);
  assert IsWs(65279 as char);
  assert !IsWs(8 as char);
  assert !IsWs(14 as char);
  assert !IsWs(31 as char);
  assert !IsWs(33 as char);
  assert !IsWs(8191 as char);
  assert !IsWs(8203 as char);
  // Trimming.
  assert TrimLeft("  DE") == "DE";
  assert TrimLeft("DE") == "DE";
  assert TrimLeft("D E") == "D E";
  assert TrimLeft([9 as char] + "DE") == "DE";
  assert TrimLeft([10 as char] + "DE") == "DE";
  assert TrimRight("DE  ") == "DE";
  assert TrimRight("DE") == "DE";
  assert TrimRight("D E") == "D E";
  assert TrimRight("DE" + [9 as char]) == "DE";
  assert TrimRight("DE" + [10 as char]) == "DE";
  // Upper-casing ASCII letters.
  assert Upper("abcdefghijklmnopqrstuvwxyz") == "ABCDEFGHIJKLMNOPQRSTUVWXYZ";
  assert Upper("ABCXYZ") == "ABCXYZ";
  assert Upper("az09") == "AZ09";
  // Country normalisation.
  assert Country(Text(" de ")) == "DE";
  assert TrimLeft([9 as char] + "fr") == "fr";
  assert Upper(TrimRight("fr")) == "FR";
  assert Country(Text([9 as char] + "fr")) == "FR";
  assert TrimRight("fr" + [10 as char]) == "fr";
  assert Upper(TrimLeft("fr")) == "FR";
  assert Upper(TrimLeft(" fr")) == "FR";
  assert Upper(TrimRight("fr ")) == "FR";
  assert Country(Text("De")) == "DE";
  assert Country(Missing) == "";
  assert Country(Other) == "";
  // Non-ASCII detection and the out-of-domain test.
  var wide: char := 196 as char;
  assert wide as int > 127;
  assert [wide][0] == wide;
  assert 0 <= 0 < |[wide]| && [wide][0] as int > 127;
  assert NonAscii([wide]);
  assert !NonAscii("AZ");
  assert Country(Text([wide])) == [wide];
  assert Outside(Text([wide]), Text("DE"));
  assert !Outside(Text("DE"), Text("FR"));
  assert Country(Text("FR" + [wide])) == "FR" + [wide];
  assert Outside(Text("DE"), Text("FR" + [wide]));
}
