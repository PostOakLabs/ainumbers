// art-247-prevalidation-readiness-scorer: exact model of compute(), the pacs.008 pre-validation readiness check.
// The raw input arrives tagged; a number carries its JavaScript string form.
// Out of domain: non-ASCII text left after trimming in iban, bic, lei or country, or in the street, town and
// address lines when the hybrid duplicate check reads them; an 8-unit cut of the UETR that splits a surrogate
// pair; and text with an unpaired surrogate.

datatype J = JUndef | JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JOdd
           | JArr(items: seq<J>) | JObj(keys: seq<seq<char>>, vals: seq<J>)

datatype MaybeBool = NoBool | JustBool(b: bool)
datatype MaybeStr = NoStr | JustStr(s: seq<char>)
datatype Check = Check(provided: bool, valid: MaybeBool, error: MaybeStr)
datatype Address = Address(kind: seq<char>, valid: bool, error: MaybeStr)

datatype Out = Out(ready: bool, checks_passed: int, checks_total: int, readiness_pct: int,
  iban: Check, bic: Check, lei: Check, uetr: Check, address: Address, remediation_actions: seq<seq<char>>,
  cbpr_plus_deadline_status: seq<char>, chain_gate_note: seq<char>, pii_note: seq<char>, table_version: seq<char>,
  table_source: seq<char>, regulatory_basis: seq<char>, indeterminate: bool, missing_required_fields: seq<seq<char>>)

const DeadlineStatus: seq<char> := "deferred by Swift on 27 Aug 2026; no new date published"
const GateNote: seq<char> := "ready=true means this payment instruction passes CBPR+ pre-validation for STP; ready=false means one or more checks failed and remediation is required before submission."
const PiiNote: seq<char> := "IBAN, BIC, and LEI are structural payment identifiers, not personal data. All checks are format/structure only. No real party PII processed -- use synthetic identifiers for testing."
const TableVersion: seq<char> := "CBPR-PLUS-PREVALIDATION-COMPOSITE-V1"
const TableSource: seq<char> := "SWIFT CBPR+ Structured Address Migration Bulletin (swift.com/cbpr-plus-migration); BIS CPMI d218; ISO 13616:2020 IBAN; ISO 9362:2022 BIC; ISO 17442:2020 LEI; ISO 20022 pacs.008.001.10 (iso20022.org)"
const Basis: seq<char> := "SWIFT CBPR+ Structured Address Migration Bulletin; BIS CPMI d218; ISO 13616 IBAN; ISO 9362 BIC; ISO 17442 LEI; ISO 20022 pacs.008.001.10"
const UetrAction: seq<char> := "Generate a new UUIDv4 UETR for this payment instruction (use RFC 4122 version 4 format)."
const RequiredAddress: seq<seq<char>> := ["address_building_number", "address_post_code", "address_street_name", "address_town_name"]

function Lookup(ks: seq<seq<char>>, vs: seq<J>, k: seq<char>): J
  decreases |ks|
{
  if |ks| == 0 || |vs| == 0 then JUndef else if ks[0] == k then vs[0] else Lookup(ks[1..], vs[1..], k)
}

function Get(o: J, k: seq<char>): J
{
  if o.JObj? then Lookup(o.keys, o.vals, k) else JUndef
}

predicate Space(c: char)
{
  var n := c as int;
  (9 <= n <= 13) || n == 32 || n == 160 || n == 5760 || (8192 <= n <= 8202) || n == 8232 || n == 8233 || n == 8239 || n == 8287 || n == 12288 || n == 65279
}

function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && Space(s[0]) then TrimLeft(s[1..]) else s
}

function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && Space(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}

function SafeStr(v: J): seq<char>
{
  if v.JStr? then TrimRight(TrimLeft(v.s)) else ""
}

predicate Ascii(s: seq<char>)
{
  forall i :: 0 <= i < |s| ==> s[i] as int < 128
}

function Digit(d: int): char
  requires 0 <= d <= 9
{
  "0123456789"[d]
}

function NatStr(n: nat): seq<char>
  decreases n
{
  if n < 10 then [Digit(n)] else NatStr(n / 10) + [Digit(n % 10)]
}

function UpChar(c: char): char
{
  if 'a' <= c <= 'z' then (c as int - 32) as char else c
}

function LoChar(c: char): char
{
  if 'A' <= c <= 'Z' then (c as int + 32) as char else c
}

function Upper(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => UpChar(s[i]))
}

function Lower(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => LoChar(s[i]))
}

predicate Clean(v: J)
  decreases v
{
  match v
  case JOdd => false
  case JArr(xs) => forall i :: 0 <= i < |xs| ==> Clean(xs[i])
  case JObj(_, vs) => forall i :: 0 <= i < |vs| ==> Clean(vs[i])
  case _ => true
}

predicate IsCap(c: char)
{
  'A' <= c <= 'Z'
}

predicate IsDigit(c: char)
{
  '0' <= c <= '9'
}

predicate Alnum(s: seq<char>)
{
  forall i :: 0 <= i < |s| ==> IsCap(s[i]) || IsDigit(s[i])
}

function NoSpace(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then "" else (if Space(s[0]) then "" else [s[0]]) + NoSpace(s[1..])
}

const Lengths: map<seq<char>, int> := map["AD" := 24, "AE" := 23, "AL" := 28, "AT" := 20, "AZ" := 28, "BA" := 20, "BE" := 16, "BG" := 22, "BH" := 22, "BR" := 29,
  "BY" := 28, "CH" := 21, "CR" := 22, "CY" := 28, "CZ" := 24, "DE" := 22, "DK" := 18, "DO" := 28, "EE" := 20, "EG" := 29,
  "ES" := 24, "FI" := 18, "FK" := 18, "FR" := 27, "GB" := 22, "GE" := 22, "GI" := 23, "GL" := 18, "GR" := 27, "GT" := 28,
  "HR" := 21, "HU" := 28, "IE" := 22, "IL" := 23, "IQ" := 23, "IS" := 26, "IT" := 27, "JO" := 30, "KW" := 30, "KZ" := 20,
  "LB" := 28, "LC" := 32, "LI" := 21, "LT" := 20, "LU" := 20, "LV" := 21, "MC" := 27, "MD" := 24, "ME" := 22, "MK" := 19,
  "MR" := 27, "MT" := 31, "MU" := 30, "NL" := 18, "NO" := 15, "PK" := 24, "PL" := 28, "PS" := 29, "PT" := 25, "QA" := 29,
  "RO" := 24, "RS" := 22, "SA" := 24, "SC" := 31, "SD" := 18, "SE" := 24, "SI" := 19, "SK" := 24, "SM" := 27, "ST" := 25,
  "SV" := 28, "TL" := 23, "TN" := 24, "TR" := 26, "UA" := 29, "VA" := 22, "VG" := 24, "XK" := 20]

// remainder of the digit expansion modulo 97, a letter standing for its two digits
function Mod97(s: seq<char>, rem: int): int
  decreases |s|
{
  if |s| == 0 then rem
  else if IsDigit(s[0]) then Mod97(s[1..], (rem * 10 + (s[0] as int - '0' as int)) % 97)
  else Mod97(s[1..], (rem * 100 + (s[0] as int - 55)) % 97)
}

predicate IbanShape(c: seq<char>)
{
  |c| >= 5 && IsCap(c[0]) && IsCap(c[1]) && IsDigit(c[2]) && IsDigit(c[3]) && Alnum(c[4..])
}

function IbanClean(iban: seq<char>): seq<char>
{
  Upper(NoSpace(iban))
}

function Remainder(c: seq<char>): int
  requires |c| >= 4
{
  Mod97(c[4..] + c[..4], 0)
}

function NatOf(n: int): seq<char>
{
  if n < 0 then "-" + NatStr(-n) else NatStr(n)
}

function IbanCheck(iban: seq<char>): Check
{
  if iban == "" then Check(false, NoBool, JustStr("Not provided"))
  else
    var c := IbanClean(iban);
    if !IbanShape(c) then Check(true, JustBool(false), JustStr("IBAN \"" + c[..(if |c| < 8 then |c| else 8)] + "...\" malformed (must start with 2-letter country code + 2 check digits)."))
    else if c[..2] in Lengths && |c| != Lengths[c[..2]] then Check(true, JustBool(false), JustStr("IBAN country " + c[..2] + " requires " + NatOf(Lengths[c[..2]]) + " chars; got " + NatStr(|c|) + "."))
    else if Remainder(c) != 1 then Check(true, JustBool(false), JustStr("IBAN mod-97 check failed (remainder " + NatOf(Remainder(c)) + ", expected 1). Check digits invalid."))
    else Check(true, JustBool(true), NoStr)
}

predicate BicShape(c: seq<char>)
{
  (|c| == 8 || |c| == 11) && (forall i :: 0 <= i < 6 ==> IsCap(c[i])) && Alnum(c[6..])
}

function BicCheck(c: seq<char>): Check
{
  if c == "" then Check(false, NoBool, JustStr("Not provided"))
  else if BicShape(c) then Check(true, JustBool(true), NoStr)
  else Check(true, JustBool(false), JustStr("BIC \"" + c + "\" not valid ISO 9362 format (4-letter institution + 2-letter country + 2-char location + optional 3-char branch)."))
}

function LeiCheck(c: seq<char>): Check
{
  if c == "" then Check(false, NoBool, JustStr("Not provided"))
  else if |c| == 20 && Alnum(c) then Check(true, JustBool(true), NoStr)
  else Check(true, JustBool(false), JustStr("LEI must be exactly 20 alphanumeric chars (ISO 17442 format). Got " + NatStr(|c|) + " chars."))
}

predicate Hex(c: char)
{
  IsDigit(c) || 'a' <= c <= 'f' || 'A' <= c <= 'F'
}

predicate UuidAt(u: seq<char>, i: int)
  requires |u| == 36 && 0 <= i < 36
{
  if i == 8 || i == 13 || i == 18 || i == 23 then u[i] == '-'
  else if i == 14 then u[i] == '4'
  else if i == 19 then u[i] == '8' || u[i] == '9' || u[i] == 'a' || u[i] == 'b' || u[i] == 'A' || u[i] == 'B'
  else Hex(u[i])
}

predicate Uuid4(u: seq<char>)
{
  |u| == 36 && forall i :: 0 <= i < 36 ==> UuidAt(u, i)
}

function Width(c: char): int
{
  if c as int >= 0x10000 then 2 else 1
}

function Units(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0 else Width(s[0]) + Units(s[1..])
}

function Fit(s: seq<char>, room: int): (n: nat)
  decreases |s|
  ensures n <= |s|
{
  if |s| == 0 || Width(s[0]) > room then 0 else 1 + Fit(s[1..], room - Width(s[0]))
}

function UetrCheck(u: seq<char>): Check
{
  if u == "" then Check(false, JustBool(false), JustStr("UETR absent -- required for SWIFT GPI."))
  else if Uuid4(u) then Check(true, JustBool(true), NoStr)
  else Check(true, JustBool(false), JustStr("UETR \"" + u[..Fit(u, 8)] + "...\" is not a valid UUIDv4 (8-4-4-4-12 hex, version nibble=4, variant nibble in {8,9,a,b})."))
}

function Lines(pp: J): seq<J>
{
  var v := Get(pp, "address_lines");
  if v.JArr? then v.items else []
}

function Field(pp: J, k: seq<char>): seq<char>
{
  SafeStr(Get(pp, k))
}

function Country(pp: J): seq<char>
{
  Upper(Field(pp, "address_country"))
}

predicate HasCountry(pp: J)
{
  |Country(pp)| == 2 && IsCap(Country(pp)[0]) && IsCap(Country(pp)[1])
}

function StructuredCount(pp: J): int
{
  (if Field(pp, "address_street_name") != "" then 1 else 0) + (if Field(pp, "address_building_number") != "" then 1 else 0) + (if Field(pp, "address_post_code") != "" then 1 else 0)
}

predicate FullyStructured(pp: J)
{
  |Lines(pp)| == 0 && StructuredCount(pp) >= 1 && HasCountry(pp)
}

predicate HybridShape(pp: J)
{
  Field(pp, "address_town_name") != "" && HasCountry(pp) && |Lines(pp)| <= 2
}

predicate Contains(s: seq<char>, t: seq<char>)
  decreases |s|
{
  |t| <= |s| && (s[..|t|] == t || (|s| > 0 && Contains(s[1..], t)))
}

// the structured value that line i repeats: street first, then town; "" when none
function Repeats(pp: J, i: int): seq<char>
  requires 0 <= i < |Lines(pp)|
{
  var l := Lower(SafeStr(Lines(pp)[i]));
  var street := Field(pp, "address_street_name");
  var town := Field(pp, "address_town_name");
  if |street| >= 3 && Contains(l, Lower(street)) then street
  else if |town| >= 3 && Contains(l, Lower(town)) then town
  else ""
}

function SilentFail(i: int, value: seq<char>): Address
  requires 0 <= i
{
  Address("HYBRID_SILENT_FAIL", false, JustStr("CBPR+ hybrid address: AdrLine[" + NatStr(i) + "] duplicates structured value \"" + value + "\" (silent-fail STP rejection). Remove duplicated component from AdrLine."))
}

function Hybrid(pp: J): Address
  requires |Lines(pp)| <= 2
{
  if |Lines(pp)| >= 1 && Repeats(pp, 0) != "" then SilentFail(0, Repeats(pp, 0))
  else if |Lines(pp)| >= 2 && Repeats(pp, 1) != "" then SilentFail(1, Repeats(pp, 1))
  else Address("HYBRID", true, NoStr)
}

function AddressCheck(pp: J): Address
{
  var lines := |Lines(pp)| > 0;
  var n := StructuredCount(pp);
  var town := Field(pp, "address_town_name") != "";
  if FullyStructured(pp) then Address("FULLY_STRUCTURED", true, NoStr)
  else if HybridShape(pp) then Hybrid(pp)
  else if lines && n == 0 && !town then Address("UNSTRUCTURED", false, JustStr("Unstructured address will be prohibited once the structured-address requirement takes effect (deferred by Swift on 27 Aug 2026, new date not published). CBPR+ mandate: migrate to hybrid or fully-structured format."))
  else if !lines && !HasCountry(pp) && n == 0 && !town then Address("EMPTY", false, JustStr("No address fields populated."))
  else Address("MIXED_INVALID", false, JustStr("Address mix of structured and unstructured fields is invalid. Use fully-structured or hybrid format."))
}

predicate Supplied(v: J)
{
  !v.JUndef? && !v.JNull? && (v.JStr? ==> SafeStr(v) != "")
}

function Missing(pp: J, fields: seq<seq<char>>): seq<seq<char>>
  decreases |fields|
{
  if |fields| == 0 then [] else (if Supplied(Get(pp, fields[0])) then [] else [fields[0]]) + Missing(pp, fields[1..])
}

predicate InModel(pp: J)
{
  Clean(pp) && Ascii(Field(pp, "iban")) && Ascii(Field(pp, "bic")) && Ascii(Field(pp, "lei")) && Ascii(Field(pp, "address_country")) &&
  Units(Field(pp, "uetr")[..Fit(Field(pp, "uetr"), 8)]) == (if Units(Field(pp, "uetr")) < 8 then Units(Field(pp, "uetr")) else 8) &&
  (!FullyStructured(pp) && HybridShape(pp) ==>
     Ascii(Field(pp, "address_street_name")) && Ascii(Field(pp, "address_town_name")) && forall i :: 0 <= i < |Lines(pp)| ==> Ascii(SafeStr(Lines(pp)[i])))
}

function Failed(c: Check): bool
{
  c.valid == JustBool(false)
}

function ErrorOr(e: MaybeStr, other: seq<char>): seq<char>
{
  if e.JustStr? && e.s != "" then e.s else other
}

function Actions(iban: Check, bic: Check, lei: Check, uetr: Check, addr: Address): seq<seq<char>>
{
  (if uetr.valid != JustBool(true) then [UetrAction] else []) +
  (if !addr.valid then ["Fix address structure: " + ErrorOr(addr.error, "see check_details.address")] else []) +
  (if Failed(iban) then ["Correct IBAN: " + ErrorOr(iban.error, "invalid")] else []) +
  (if Failed(bic) then ["Correct BIC: " + ErrorOr(bic.error, "invalid")] else []) +
  (if Failed(lei) then ["Correct LEI: " + ErrorOr(lei.error, "invalid. For full mod-97 check use lint_lei_payment_binding (art-246)")] else [])
}

function One(b: bool): int
{
  if b then 1 else 0
}

method TwinCompute(pp: J) returns (ood: bool, o: Out)
  ensures o.iban == IbanCheck(Field(pp, "iban"))
  ensures o.bic == BicCheck(Upper(Field(pp, "bic")))
  ensures o.lei == LeiCheck(Upper(Field(pp, "lei")))
  ensures o.uetr == UetrCheck(Field(pp, "uetr"))
  ensures o.address == AddressCheck(pp)
  ensures o.checks_passed == One(!Failed(o.iban)) + One(!Failed(o.bic)) + One(!Failed(o.lei)) + One(o.uetr.valid == JustBool(true)) + One(o.address.valid)
  ensures o.checks_total == 5
  ensures o.readiness_pct == 20 * o.checks_passed
  ensures 0 <= o.readiness_pct <= 100
  ensures o.indeterminate == (o.checks_passed == 5 && |Missing(pp, if |Lines(pp)| > 0 then ["address_town_name"] else RequiredAddress)| > 0)
  ensures o.ready == (o.checks_passed == 5 && !o.indeterminate)
  ensures o.missing_required_fields == Missing(pp, if |Lines(pp)| > 0 then ["address_town_name"] else RequiredAddress)
  ensures o.remediation_actions == Actions(o.iban, o.bic, o.lei, o.uetr, o.address)
  ensures o.cbpr_plus_deadline_status == DeadlineStatus && o.chain_gate_note == GateNote && o.pii_note == PiiNote
  ensures o.table_version == TableVersion && o.table_source == TableSource && o.regulatory_basis == Basis
{
  ood := !InModel(pp);
  var iban := IbanCheck(Field(pp, "iban"));
  var bic := BicCheck(Upper(Field(pp, "bic")));
  var lei := LeiCheck(Upper(Field(pp, "lei")));
  var uetr := UetrCheck(Field(pp, "uetr"));
  var addr := AddressCheck(pp);
  var passed := One(!Failed(iban)) + One(!Failed(bic)) + One(!Failed(lei)) + One(uetr.valid == JustBool(true)) + One(addr.valid);
  var missing := Missing(pp, if |Lines(pp)| > 0 then ["address_town_name"] else RequiredAddress);
  var indeterminate := passed == 5 && |missing| > 0;
  o := Out(passed == 5 && !indeterminate, passed, 5, 20 * passed, iban, bic, lei, uetr, addr, Actions(iban, bic, lei, uetr, addr),
    DeadlineStatus, GateNote, PiiNote, TableVersion, TableSource, Basis, indeterminate, missing);
}

method TwinComputeFull(pp: J) returns (ood: bool, o: Out)
{
  ood, o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var ood, o := TwinCompute(pp);
  assert o.iban == IbanCheck(Field(pp, "iban"));
  assert o.bic == BicCheck(Upper(Field(pp, "bic")));
  assert o.lei == LeiCheck(Upper(Field(pp, "lei")));
  assert o.uetr == UetrCheck(Field(pp, "uetr"));
  assert o.address == AddressCheck(pp);
  assert o.checks_passed == One(!Failed(o.iban)) + One(!Failed(o.bic)) + One(!Failed(o.lei)) + One(o.uetr.valid == JustBool(true)) + One(o.address.valid);
  assert o.checks_total == 5;
  assert o.readiness_pct == 20 * o.checks_passed;
  assert 0 <= o.readiness_pct <= 100;
  assert o.indeterminate == (o.checks_passed == 5 && |Missing(pp, if |Lines(pp)| > 0 then ["address_town_name"] else RequiredAddress)| > 0);
  assert o.ready == (o.checks_passed == 5 && !o.indeterminate);
  assert o.missing_required_fields == Missing(pp, if |Lines(pp)| > 0 then ["address_town_name"] else RequiredAddress);
  assert o.remediation_actions == Actions(o.iban, o.bic, o.lei, o.uetr, o.address);
  assert o.cbpr_plus_deadline_status == DeadlineStatus && o.chain_gate_note == GateNote && o.pii_note == PiiNote;
  assert o.table_version == TableVersion && o.table_source == TableSource && o.regulatory_basis == Basis;
}

lemma FormatCases()
  ensures BicCheck("DEUTDEFF").valid == JustBool(true)
  ensures LeiCheck("ABC").valid == JustBool(false)
  ensures UetrCheck("").valid == JustBool(false)
  ensures IbanCheck("").valid == NoBool
{
}
