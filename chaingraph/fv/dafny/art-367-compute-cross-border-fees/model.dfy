// Model of the cross-border invoice cost stack over exact rationals.
// JSON values as the driver tags them. Numbers reach the model already exact.
datatype J = JU | JN | JB(b: bool) | JNum(x: real) | JS(s: seq<char>) | JA | JO

datatype Out = Out(
  out_of_domain: bool,
  origin_country: seq<char>,
  dest_country: seq<char>,
  invoice_amount: real,
  fx_spread_bps: real,
  fx_cost: real,
  method_fee: real,
  vat_rate: real,
  vat_cost: real,
  doc_cost: real,
  recon_cost: real,
  total_cost: real,
  pct_of_invoice: real,
  regulatory_basis: seq<char>,
  disambiguation: seq<char>
)

const BASIS: seq<char> := "VAT/reverse-charge treatment, documentary-credit fees, and correspondent/method fees are caller-supplied per their own treaty position and banking agreement -- this kernel never vendors a VAT-treaty or correspondent-fee table, only the published cost-stack formula."
const DISAMBIGUATION: seq<char> := "Itemizes one cross-border B2B invoice cost stack. For remittance-corridor benchmarking against World Bank RPW / SDG 10.c targets, see compare_corridor_cost."

// Math.round(v * 100) / 100 and the six-place form, over exact rationals.
function Round2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }
function Round6(v: real): real { ((v * 1000000.0 + 0.5).Floor as real) / 1000000.0 }

// Number(v) with a default for results that are not finite.
function SafeNum(v: J, d: real): real
{
  match v
  case JU => d
  case JN => 0.0
  case JB(b) => if b then 1.0 else 0.0
  case JNum(x) => x
  case JO => d
  case JS(_) => d
  case JA => d
}
// Text and lists are coerced by the tool in ways this model does not carry.
predicate Coerced(v: J) { v.JS? || v.JA? }
predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(x) => x != 0.0
  case JS(s) => s != []
  case JA => true
  case JO => true
}
predicate IsWs(c: char)
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c as int == 11 || c as int == 12 || c as int == 160 ||
  c as int == 5760 || (8192 <= c as int <= 8202) || c as int == 8232 || c as int == 8233 || c as int == 8239 ||
  c as int == 8287 || c as int == 12288 || c as int == 65279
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

function Round4(v: real): real { ((v * 10000.0 + 0.5).Floor as real) / 10000.0 }
// Upper-casing is carried for ASCII text only.
predicate Ascii(s: seq<char>) { forall i :: 0 <= i < |s| ==> s[i] as int < 128 }
predicate BadText(v: J) { (Truthy(v) && !v.JS?) || (v.JS? && !Ascii(TrimRight(TrimLeft(v.s)))) }
function Upper(s: seq<char>): seq<char> { seq(|s|, i requires 0 <= i < |s| => if 'a' <= s[i] <= 'z' then (s[i] as int - 32) as char else s[i]) }
function Country(v: J): seq<char> { if v.JS? then Upper(TrimRight(TrimLeft(v.s))) else [] }
predicate OutOfDomain(invoice: J, origin: J, dest: J, spread: J, fee: J, vat: J, doc: J, recon: J)
{
  Coerced(invoice) || Coerced(spread) || Coerced(fee) || Coerced(vat) || Coerced(doc) || Coerced(recon) || BadText(origin) || BadText(dest)
}
function Num(v: J): real { SafeNum(v, 0.0) }
function Fx(invoice: J, spread: J): real { Num(invoice) * (Num(spread) / 10000.0) }
function Total(invoice: J, spread: J, fee: J, vat: J, doc: J, recon: J): real
{
  Fx(invoice, spread) + Num(fee) + Num(invoice) * Num(vat) + Num(doc) + Num(recon)
}

// Rounding stays within half a unit of the exact value.
lemma Round2Bounds(v: real)
  ensures v - 0.005 < Round2(v) <= v + 0.005
{
  var m := (v * 100.0 + 0.5).Floor;
  assert m as real <= v * 100.0 + 0.5 < m as real + 1.0;
}

method TwinCompute(invoice: J, origin: J, dest: J, spread: J, fee: J, vat: J, doc: J, recon: J) returns (o: Out)
  ensures o.out_of_domain == OutOfDomain(invoice, origin, dest, spread, fee, vat, doc, recon)
  ensures o.origin_country == Country(origin)
  ensures o.dest_country == Country(dest)
  ensures o.invoice_amount == Round2(Num(invoice))
  ensures o.fx_spread_bps == Num(spread)
  ensures o.fx_cost == Round2(Fx(invoice, spread))
  ensures o.method_fee == Round2(Num(fee))
  ensures o.vat_rate == Num(vat)
  ensures o.vat_cost == Round2(Num(invoice) * Num(vat))
  ensures o.doc_cost == Round2(Num(doc))
  ensures o.recon_cost == Round2(Num(recon))
  ensures o.total_cost == Round2(Total(invoice, spread, fee, vat, doc, recon))
  ensures Num(invoice) <= 0.0 ==> o.pct_of_invoice == 0.0
  ensures Num(invoice) > 0.0 ==> o.pct_of_invoice == Round4(Total(invoice, spread, fee, vat, doc, recon) / Num(invoice) * 100.0)
  ensures o.regulatory_basis == BASIS
  ensures o.disambiguation == DISAMBIGUATION
{
  var total := Total(invoice, spread, fee, vat, doc, recon);
  var pct := if Num(invoice) > 0.0 then total / Num(invoice) * 100.0 else 0.0;
  Round2Bounds(Total(invoice, spread, fee, vat, doc, recon));
  o := Out(OutOfDomain(invoice, origin, dest, spread, fee, vat, doc, recon), Country(origin), Country(dest),
    Round2(Num(invoice)), Num(spread), Round2(Fx(invoice, spread)), Round2(Num(fee)), Num(vat), Round2(Num(invoice) * Num(vat)),
    Round2(Num(doc)), Round2(Num(recon)), Round2(total), Round4(pct), BASIS, DISAMBIGUATION);
}

method TwinComputeFull(invoice: J, origin: J, dest: J, spread: J, fee: J, vat: J, doc: J, recon: J) returns (o: Out)
{
  o := TwinCompute(invoice, origin, dest, spread, fee, vat, doc, recon);
}

method AssertSpec(invoice: J, origin: J, dest: J, spread: J, fee: J, vat: J, doc: J, recon: J)
{
  var o := TwinCompute(invoice, origin, dest, spread, fee, vat, doc, recon);
  assert o.out_of_domain == OutOfDomain(invoice, origin, dest, spread, fee, vat, doc, recon);
  assert o.origin_country == Country(origin);
  assert o.dest_country == Country(dest);
  assert o.invoice_amount == Round2(Num(invoice));
  assert o.fx_spread_bps == Num(spread);
  assert o.fx_cost == Round2(Fx(invoice, spread));
  assert o.method_fee == Round2(Num(fee));
  assert o.vat_rate == Num(vat);
  assert o.vat_cost == Round2(Num(invoice) * Num(vat));
  assert o.doc_cost == Round2(Num(doc));
  assert o.recon_cost == Round2(Num(recon));
  assert o.total_cost == Round2(Total(invoice, spread, fee, vat, doc, recon));
  assert Num(invoice) <= 0.0 ==> o.pct_of_invoice == 0.0;
  assert Num(invoice) > 0.0 ==> o.pct_of_invoice == Round4(Total(invoice, spread, fee, vat, doc, recon) / Num(invoice) * 100.0);
  assert o.regulatory_basis == BASIS;
  assert o.disambiguation == DISAMBIGUATION;
}

method Witness()
{
  var o := TwinCompute(JNum(1000.0), JU, JU, JNum(100.0), JNum(5.0), JNum(0.2), JNum(3.0), JNum(2.0));
  assert o.fx_cost == 10.0;
  assert o.vat_cost == 200.0;
  assert o.total_cost == 220.0;
  assert o.pct_of_invoice == 22.0;
}
