// Target: art-162-vida-platform-deemed-supplier-classifier. Model of compute(pp).output_payload.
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

function Digit(d: int): char requires 0 <= d < 10 { "0123456789"[d] }
function NatStr(n: nat): string
  decreases n
{
  if n < 10 then [Digit(n)] else NatStr(n / 10) + [Digit(n % 10)]
}

function F(k: string, v: J): KV { KV(k, v) }
function IntStr(i: int): string { if i < 0 then "-" + NatStr(0 - i) else NatStr(i) }
function N(i: int): J { JNum(IntStr(i)) }
function T(s: string): J { JS(s) }
function B(b: bool): J { JB(b) }
function Texts(l: seq<string>): J { JA(seq(|l|, i requires 0 <= i < |l| => JS(l[i]))) }

function Digit2(d: int): char { if 0 <= d < 10 then "0123456789"[d] else '?' }
predicate Digits(s: string) { |s| > 0 && forall i :: 0 <= i < |s| ==> '0' <= s[i] <= '9' }
function Nat(s: string): int
  decreases |s|
{
  if |s| == 0 then 0 else Nat(s[..|s| - 1]) * 10 + (if '0' <= s[|s| - 1] <= '9' then s[|s| - 1] as int - '0' as int else 0)
}
function Dot(s: string): int
  decreases |s|
  ensures 0 <= Dot(s) <= |s|
{
  if |s| == 0 || s[0] == '.' then 0 else 1 + Dot(s[1..])
}
function Whole(s: string): string { s[..Dot(s)] }
function Frac(s: string): string { if Dot(s) < |s| then s[Dot(s) + 1..] else "" }
predicate Plain(s: string) { Digits(Whole(s)) && |Whole(s)| <= 12 && (Dot(s) == |s| || (Digits(Frac(s)) && |Frac(s)| <= 2)) }
function Unsigned(s: string): string { if |s| > 0 && s[0] == '-' then s[1..] else s }
function Magnitude(s: string): int { Nat(Whole(s)) * 100 + (if |Frac(s)| == 1 then Nat(Frac(s)) * 10 else Nat(Frac(s))) }
function Signed(s: string): int { if |s| > 0 && s[0] == '-' then 0 - Magnitude(Unsigned(s)) else Magnitude(Unsigned(s)) }
// shapes of Number(v) the model does not follow
predicate Odd(v: J)
{
  v.JA? || v.JO? || (v.JS? && v.s != "" && !Plain(Unsigned(v.s))) || (v.JNum? && v.s != "Infinity" && v.s != "-Infinity" && !Plain(Unsigned(v.s)))
}
// Number(v) in cents when it is finite, otherwise the default d
function Cents(v: J, d: int): int
{
  match v
  case JU => d
  case JN => 0
  case JB(b) => if b then 100 else 0
  case JNum(s) => if Plain(Unsigned(s)) then Signed(s) else d
  case JS(s) => if s == "" then 0 else if Plain(Unsigned(s)) then Signed(s) else d
  case _ => d
}
function Abs(x: int): int { if x < 0 then 0 - x else x }
// c / 10^places written as JavaScript writes it: trailing zeros dropped
function FracText(r: nat, places: nat): string
  decreases places
{
  if places == 0 || r == 0 then "" else
  var p := Pow10(places - 1);
  if p == 0 then "" else [Digit2(r / p)] + FracText(r % p, places - 1)
}
function Pow10(n: nat): nat
  decreases n
{
  if n == 0 then 1 else 10 * Pow10(n - 1)
}
function DecText(c: int, places: nat): string
{
  var a: nat := Abs(c);
  var p := Pow10(places);
  if p == 0 || a / p < 0 then "" else
  (if c < 0 then "-" else "") + NatStr(a / p) + (if a % p == 0 then "" else "." + FracText(a % p, places))
}
function M(c: int): J { JNum(DecText(c, 2)) }

datatype Out = Out(refused: bool, unmodelled: bool, deemed: bool, sector: J, eligible: bool, vat: J, intra: bool, nights: J, from_: string, ext: string)
function Platform(pp: J): J { Def(Get(pp, "platform"), JO([])) }
predicate Throws(pp: J) { Nullish(pp) || Platform(pp).JN? }
function Sector(pp: J): J { var s := Get(Platform(pp), "sector"); if Nullish(s) then JS("") else s }
function Raw(pp: J): J { Get(Platform(pp), "duration_nights") }
// Number.isFinite(Number(v)) for the modelled shapes
predicate Finite(v: J) { !v.JU? && !(v.JNum? && (v.s == "Infinity" || v.s == "-Infinity")) }
predicate Accommodation(pp: J) { Sector(pp) == JS("short_term_accommodation") }
predicate Road(pp: J) { Sector(pp) == JS("passenger_transport_road") }
predicate NightsInRange(pp: J) { Finite(Raw(pp)) && 100 <= Cents(Raw(pp), 0) <= 3000 }
predicate NoVatId(pp: J) { Get(Platform(pp), "supplier_has_valid_vat_id") != JB(true) }
predicate IntraEu(pp: J) { Get(Platform(pp), "intra_eu_supply") == JB(true) }
predicate Deemed(pp: J) { (Accommodation(pp) || Road(pp)) && (Accommodation(pp) ==> NightsInRange(pp)) && NoVatId(pp) && IntraEu(pp) }
function Payload(o: Out): J
{
  JO([F("deemed_supplier", B(o.deemed)), F("sector", o.sector), F("sector_eligible", B(o.eligible)), F("supplier_has_valid_vat_id", o.vat), F("intra_eu_supply", B(o.intra)), F("duration_nights", o.nights), F("mandatory_from", T(o.from_)), F("ms_extension_option", T(o.ext))])
}
predicate Clause01(pp: J, o: Out) { Nullish(pp) ==> o.refused }
predicate Clause02(pp: J, o: Out) { Platform(pp).JN? ==> o.refused }
predicate Clause03(pp: J, o: Out) { o.refused ==> Throws(pp) }
predicate Clause04(pp: J, o: Out) { o.unmodelled <==> Odd(Raw(pp)) }
predicate Clause05(pp: J, o: Out) { o.deemed <==> Deemed(pp) }
predicate Clause06(pp: J, o: Out) { o.sector == Sector(pp) }
predicate Clause07(pp: J, o: Out) { o.eligible <==> Accommodation(pp) || Road(pp) }
predicate Clause08(pp: J, o: Out) { o.vat == OrNull(Get(Platform(pp), "supplier_has_valid_vat_id")) }
predicate Clause09(pp: J, o: Out) { o.intra <==> IntraEu(pp) }
predicate Clause10(pp: J, o: Out) { o.nights == (if Finite(Raw(pp)) then M(Cents(Raw(pp), 0)) else JN) }
predicate Clause11(o: Out) { o.from_ == "2028-07-01" }
predicate Clause12(o: Out) { o.ext == "2030-01-01" }
predicate Clause13(o: Out) { o.deemed ==> o.eligible && o.intra }
predicate Clause14(o: Out) { o.deemed ==> o.vat != JB(true) }
predicate Clause15(o: Out) { o.deemed && o.sector == JS("short_term_accommodation") ==> o.nights != JN }

lemma WitnessFinite()
  ensures !Finite(JU) && Finite(JN) && Cents(JN, 5) == 0
{ }
lemma WitnessSector()
  ensures Sector(JO([])) == JS("")
{ }

method TwinCompute(pp: J) returns (o: Out)
  ensures Nullish(pp) ==> o.refused
  ensures Platform(pp).JN? ==> o.refused
  ensures o.refused ==> Throws(pp)
  ensures o.unmodelled <==> Odd(Raw(pp))
  ensures o.deemed <==> Deemed(pp)
  ensures o.sector == Sector(pp)
  ensures o.eligible <==> Accommodation(pp) || Road(pp)
  ensures o.vat == OrNull(Get(Platform(pp), "supplier_has_valid_vat_id"))
  ensures o.intra <==> IntraEu(pp)
  ensures o.nights == (if Finite(Raw(pp)) then M(Cents(Raw(pp), 0)) else JN)
  ensures o.from_ == "2028-07-01"
  ensures o.ext == "2030-01-01"
  ensures o.deemed ==> o.eligible && o.intra
  ensures o.deemed ==> o.vat != JB(true)
  ensures o.deemed && o.sector == JS("short_term_accommodation") ==> o.nights != JN
{
  var raw := Raw(pp);
  var sector := Sector(pp);
  var accommodation := sector == JS("short_term_accommodation");
  var eligible := accommodation || sector == JS("passenger_transport_road");
  var ok := !accommodation || (Finite(raw) && 100 <= Cents(raw, 0) <= 3000);
  var vat := Get(Platform(pp), "supplier_has_valid_vat_id");
  var intra := Get(Platform(pp), "intra_eu_supply") == JB(true);
  o := Out(Throws(pp), Odd(raw), eligible && ok && vat != JB(true) && intra, sector, eligible, OrNull(vat), intra, if Finite(raw) then M(Cents(raw, 0)) else JN, "2028-07-01", "2030-01-01");
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J)
{
  var o := TwinCompute(pp);
  assert Clause01(pp, o);
  assert Clause02(pp, o);
  assert Clause03(pp, o);
  assert Clause04(pp, o);
  assert Clause05(pp, o);
  assert Clause06(pp, o);
  assert Clause07(pp, o);
  assert Clause08(pp, o);
  assert Clause09(pp, o);
  assert Clause10(pp, o);
  assert Clause11(o);
  assert Clause12(o);
  assert Clause13(o);
  assert Clause14(o);
  assert Clause15(o);
}
