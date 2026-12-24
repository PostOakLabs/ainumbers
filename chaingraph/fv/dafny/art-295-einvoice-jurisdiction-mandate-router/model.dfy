// Model of the e-invoicing mandate router: consumer sales outside Malaysia are out
// of scope; otherwise the buyer's country, then the supplier's, selects the row of
// the pinned mandate table, and the transaction date is compared with the row's
// mandatory date to give the phase status.
//
// The raw parameter object is tagged by value kind; a country or date that is not
// a string counts as empty. A non-ASCII buyer country on a consumer sale, which
// the tool echoes upper-cased, is outside the modelled domain.

datatype J = JNull | JBool(b: bool) | JNum(text: seq<char>) | JStr(s: seq<char>) | JArr(items: seq<J>) | JObj(entries: seq<Entry>)
datatype Entry = Entry(key: seq<char>, val: J)

function Find(es: seq<Entry>, k: seq<char>): J
  decreases |es|
{
  if |es| == 0 then JNull else if es[0].key == k then es[0].val else Find(es[1..], k)
}

function Get(v: J, k: seq<char>): J
{
  if v.JObj? then Find(v.entries, k) else JNull
}

predicate Has(v: J, k: seq<char>)
{
  v.JObj? && exists i :: 0 <= i < |v.entries| && v.entries[i].key == k
}

predicate Truthy(v: J)
{
  match v
  case JNull => false
  case JBool(b) => b
  case JNum(t) => t != "0" && t != "NaN"
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

predicate Converts(v: J)
  decreases v
{
  match v
  case JArr(xs) => forall i :: 0 <= i < |xs| ==> Converts(xs[i])
  case JObj(_) => !Has(v, "toString") && !Has(v, "valueOf")
  case _ => true
}

function Elem(v: J): seq<char>
  decreases v
{
  match v
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(t) => t
  case JStr(s) => s
  case JArr(xs) => Join(xs)
  case JObj(_) => "[object Object]"
}

function Join(xs: seq<J>): seq<char>
  decreases xs
{
  if |xs| == 0 then ""
  else if |xs| == 1 then Elem(xs[0])
  else Elem(xs[0]) + "," + Join(xs[1..])
}

function LowerChar(c: char): char
{
  if 'A' <= c <= 'Z' then (c as int + 32) as char else c
}

function Lower(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => LowerChar(s[i]))
}

predicate IsSpace(c: char)
{
  c == '\t' || c == '\n' || c == '\U{B}' || c == '\U{C}' || c == '\r' || c == ' ' || c == '\U{A0}' || c == '\U{1680}' ||
  '\U{2000}' <= c <= '\U{200A}' || c == '\U{2028}' || c == '\U{2029}' || c == '\U{202F}' || c == '\U{205F}' || c == '\U{3000}' || c == '\U{FEFF}'
}

function TrimStart(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[0]) then TrimStart(s[1..]) else s
}

function TrimEnd(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
}

function Trim(s: seq<char>): seq<char>
{
  TrimEnd(TrimStart(s))
}

datatype MaybeRegime = NoRegime | SomeRegime(format: seq<char>, mandatory: seq<char>, channel: seq<char>)

function inTable(c: seq<char>): bool {
  c == "FR" || c == "DE" || c == "AE" || c == "MY" || c == "BE" || c == "PL"
}

function lookup(c: seq<char>): MaybeRegime {
  if c == "FR" then SomeRegime("factur-x_or_ubl", "2026-09-01", "PDP")
  else if c == "DE" then SomeRegime("xrechnung", "DRAFT-PIN unconfirmed as of 2026-11-25", "direct")
  else if c == "AE" then SomeRegime("pint-ae", "2027-01-01", "direct")
  else if c == "MY" then SomeRegime("myinvois", "DRAFT-PIN unconfirmed as of 2026-11-25", "direct")
  else if c == "BE" then SomeRegime("peppol-bis3", "2026-01-01", "Peppol network")
  else if c == "PL" then SomeRegime("ksef-fa3", "2026-02-01", "KSeF")
  else NoRegime
}

function isDigit(c: char): bool {
  '0' <= c <= '9'
}

predicate isISO(s: seq<char>) {
  |s| == 10 && s[4] == '-' && s[7] == '-' &&
  isDigit(s[0]) && isDigit(s[1]) && isDigit(s[2]) && isDigit(s[3]) &&
  isDigit(s[5]) && isDigit(s[6]) && isDigit(s[8]) && isDigit(s[9])
}

function seqGe(a: seq<char>, b: seq<char>): bool
  decreases |a| + |b|
{
  if |a| == 0 then |b| == 0
  else if |b| == 0 then true
  else if a[0] != b[0] then a[0] > b[0]
  else seqGe(a[1..], b[1..])
}

function dateCmp(dateStr: seq<char>, mandatoryFrom: seq<char>): int {
  if !isISO(mandatoryFrom) || !isISO(dateStr) then -1
  else if seqGe(dateStr, mandatoryFrom) then 1
  else 0
}

function UpperChar(c: char): char
{
  if 'a' <= c <= 'z' then (c as int - 32) as char else c
}

function Upper(s: seq<char>): seq<char>
{
  seq(|s|, i requires 0 <= i < |s| => UpperChar(s[i]))
}

function Str(pp: J, k: seq<char>): seq<char>
{
  if Get(pp, k).JStr? then Get(pp, k).s else ""
}

function Supplier(pp: J): seq<char> { Upper(Trim(Str(pp, "supplier_country"))) }

function Buyer(pp: J): seq<char> { Upper(Trim(Str(pp, "buyer_country"))) }

function Date(pp: J): seq<char> { Str(pp, "transaction_date") }

predicate Consumer(pp: J)
{
  Get(pp, "transaction_type") == JStr("B2C") && Buyer(pp) != "MY"
}

predicate InDomain(pp: J)
{
  Consumer(pp) ==> forall i :: 0 <= i < |Buyer(pp)| ==> Buyer(pp)[i] < '\U{80}'
}

datatype Opt = None | Some(value: seq<char>)

datatype Out = Out(regime_country: Opt, applicable_format: Opt, mandatory_from: Opt, phase_status: seq<char>, transmission_channel: seq<char>, table_version: seq<char>)

method TwinCompute(pp: J) returns (o: Out)
  // SPEC S1
  ensures o.table_version == "einvoice-mandate-table-2027"
  // SPEC S2
  ensures Consumer(pp) ==> (o.phase_status == "consumer_out_of_scope" && o.applicable_format == None && o.mandatory_from == None && o.transmission_channel == "none" && o.regime_country == (if Buyer(pp) == "" then None else Some(Buyer(pp))))
  // SPEC S3
  ensures (!Consumer(pp) && !inTable(Buyer(pp)) && !inTable(Supplier(pp))) ==> (o.phase_status == "not_yet_mandated" && o.applicable_format == None && o.mandatory_from == None && o.transmission_channel == "none" && o.regime_country == None)
  // SPEC S4
  ensures (!Consumer(pp) && inTable(Buyer(pp))) ==> (o.regime_country == Some(Buyer(pp)))
  // SPEC S5
  ensures (!Consumer(pp) && !inTable(Buyer(pp)) && inTable(Supplier(pp))) ==> (o.regime_country == Some(Supplier(pp)))
  // SPEC S7
  ensures (!Consumer(pp) && o.regime_country == Some("FR")) ==> (o.applicable_format == Some("factur-x_or_ubl") && o.mandatory_from == Some("2026-09-01") && o.transmission_channel == "PDP")
  // SPEC S8
  ensures (!Consumer(pp) && o.regime_country == Some("DE")) ==> (o.applicable_format == Some("xrechnung") && o.mandatory_from == Some("DRAFT-PIN unconfirmed as of 2026-11-25") && o.transmission_channel == "direct")
  // SPEC S9
  ensures (!Consumer(pp) && o.regime_country == Some("AE")) ==> (o.applicable_format == Some("pint-ae") && o.mandatory_from == Some("2027-01-01") && o.transmission_channel == "direct")
  // SPEC S10
  ensures (!Consumer(pp) && o.regime_country == Some("MY")) ==> (o.applicable_format == Some("myinvois") && o.mandatory_from == Some("DRAFT-PIN unconfirmed as of 2026-11-25") && o.transmission_channel == "direct")
  // SPEC S11
  ensures (!Consumer(pp) && o.regime_country == Some("BE")) ==> (o.applicable_format == Some("peppol-bis3") && o.mandatory_from == Some("2026-01-01") && o.transmission_channel == "Peppol network")
  // SPEC S12
  ensures (!Consumer(pp) && o.regime_country == Some("PL")) ==> (o.applicable_format == Some("ksef-fa3") && o.mandatory_from == Some("2026-02-01") && o.transmission_channel == "KSeF")
  // SPEC S13
  ensures (o.regime_country.Some? && o.mandatory_from.Some? && isISO(o.mandatory_from.value) && isISO(Date(pp))) ==> (o.phase_status == "mandatory" || o.phase_status == "phase_in_pending")
  // SPEC S14
  ensures (!Consumer(pp) && o.regime_country.Some? && o.mandatory_from.Some? && !isISO(o.mandatory_from.value)) ==> (o.phase_status == "phase_unconfirmed")
  ensures (!Consumer(pp) && o.mandatory_from.Some? && isISO(o.mandatory_from.value) && isISO(Date(pp))) ==> (o.phase_status == (if seqGe(Date(pp), o.mandatory_from.value) then "mandatory" else "phase_in_pending"))
  ensures (!Consumer(pp) && o.regime_country.Some? && !isISO(Date(pp))) ==> (o.phase_status == "phase_unconfirmed")
{
  var supplier := Supplier(pp);
  var buyer := Buyer(pp);
  var version := "einvoice-mandate-table-2027";
  if Consumer(pp) {
    o := Out(if buyer == "" then None else Some(buyer), None, None, "consumer_out_of_scope", "none", version);
  } else {
    var buyerReg := lookup(buyer);
    var supplierReg := lookup(supplier);
    if buyerReg == NoRegime && supplierReg == NoRegime {
      o := Out(None, None, None, "not_yet_mandated", "none", version);
    } else {
      var reg := if buyerReg != NoRegime then buyerReg else supplierReg;
      var country := if buyerReg != NoRegime then buyer else supplier;
      var c := dateCmp(Date(pp), reg.mandatory);
      var status := if c == 1 then "mandatory" else if c == 0 then "phase_in_pending" else "phase_unconfirmed";
      o := Out(Some(country), Some(reg.format), Some(reg.mandatory), status, reg.channel, version);
    }
  }
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

lemma InTableLookupSound(c: seq<char>)
  requires inTable(c)
  ensures lookup(c) != NoRegime
{
}

lemma NotInTableLookupNone(c: seq<char>)
  requires !inTable(c)
  ensures lookup(c) == NoRegime
{
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert o.table_version == "einvoice-mandate-table-2027";
  assert Consumer(pp) ==> (o.phase_status == "consumer_out_of_scope" && o.applicable_format == None && o.mandatory_from == None && o.transmission_channel == "none" && o.regime_country == (if Buyer(pp) == "" then None else Some(Buyer(pp))));
  assert (!Consumer(pp) && !inTable(Buyer(pp)) && !inTable(Supplier(pp))) ==> (o.phase_status == "not_yet_mandated" && o.applicable_format == None && o.mandatory_from == None && o.transmission_channel == "none" && o.regime_country == None);
  assert (!Consumer(pp) && inTable(Buyer(pp))) ==> (o.regime_country == Some(Buyer(pp)));
  assert (!Consumer(pp) && !inTable(Buyer(pp)) && inTable(Supplier(pp))) ==> (o.regime_country == Some(Supplier(pp)));
  assert (!Consumer(pp) && o.regime_country == Some("FR")) ==> (o.applicable_format == Some("factur-x_or_ubl") && o.mandatory_from == Some("2026-09-01") && o.transmission_channel == "PDP");
  assert (!Consumer(pp) && o.regime_country == Some("DE")) ==> (o.applicable_format == Some("xrechnung") && o.mandatory_from == Some("DRAFT-PIN unconfirmed as of 2026-11-25") && o.transmission_channel == "direct");
  assert (!Consumer(pp) && o.regime_country == Some("AE")) ==> (o.applicable_format == Some("pint-ae") && o.mandatory_from == Some("2027-01-01") && o.transmission_channel == "direct");
  assert (!Consumer(pp) && o.regime_country == Some("MY")) ==> (o.applicable_format == Some("myinvois") && o.mandatory_from == Some("DRAFT-PIN unconfirmed as of 2026-11-25") && o.transmission_channel == "direct");
  assert (!Consumer(pp) && o.regime_country == Some("BE")) ==> (o.applicable_format == Some("peppol-bis3") && o.mandatory_from == Some("2026-01-01") && o.transmission_channel == "Peppol network");
  assert (!Consumer(pp) && o.regime_country == Some("PL")) ==> (o.applicable_format == Some("ksef-fa3") && o.mandatory_from == Some("2026-02-01") && o.transmission_channel == "KSeF");
  assert (o.regime_country.Some? && o.mandatory_from.Some? && isISO(o.mandatory_from.value) && isISO(Date(pp))) ==> (o.phase_status == "mandatory" || o.phase_status == "phase_in_pending");
  assert (!Consumer(pp) && o.regime_country.Some? && o.mandatory_from.Some? && !isISO(o.mandatory_from.value)) ==> (o.phase_status == "phase_unconfirmed");
  assert (!Consumer(pp) && o.mandatory_from.Some? && isISO(o.mandatory_from.value) && isISO(Date(pp))) ==> (o.phase_status == (if seqGe(Date(pp), o.mandatory_from.value) then "mandatory" else "phase_in_pending"));
  assert (!Consumer(pp) && o.regime_country.Some? && !isISO(Date(pp))) ==> (o.phase_status == "phase_unconfirmed");
}
