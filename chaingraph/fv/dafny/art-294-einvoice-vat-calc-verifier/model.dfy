// Exact-rational twin of the VAT calculator.
// Groups are emitted in first-appearance order over the line items.
// Driver normalisation: trim/upper-case, finite defaults, null -> MRNone.

datatype Method = MHalfUp | MHalfEven
datatype Gran = GPerLine | GPerSubtotal
datatype Line = Line(net: real, cat: seq<char>, rate: real)
datatype Key = Key(cat: seq<char>, rate: real)
datatype Asserted = Asserted(cat: seq<char>, rate: real, taxable: real, tax: real)
datatype MA = MANone | MASome(a: Asserted)
datatype MR = MRNone | MRSome(v: real)
datatype SubOut = SubOut(cat: seq<char>, rate: real, taxable: real, tax: real, taxable_delta: MR, tax_delta: MR, matched: bool)

function Round2(v: real, m: Method): real
{
  if m == MHalfUp then ((v * 100.0 + 0.5).Floor as real) / 100.0
  else
    var scaled := v * 100.0;
    var f := scaled.Floor;
    if scaled - (f as real) == 0.5 then
      ((if f % 2 == 0 then f else f + 1) as real) / 100.0
    else ((scaled + 0.5).Floor as real) / 100.0
}

function NoVat(cat: seq<char>): bool
{
  cat == "Z" || cat == "E" || cat == "AE" || cat == "O"
}

function EffectiveRate(l: Line): real { if NoVat(l.cat) then 0.0 else l.rate }
function KeyOf(l: Line): Key { Key(l.cat, EffectiveRate(l)) }
function LineVat(l: Line, m: Method): real { Round2(l.net * EffectiveRate(l) / 100.0, m) }

function ContainsKey(ks: seq<Key>, k: Key): bool
{
  exists i :: 0 <= i < |ks| && ks[i] == k
}

function AddKey(ks: seq<Key>, k: Key): seq<Key>
{
  if ContainsKey(ks, k) then ks else ks + [k]
}

function GroupsOfRev(ls: seq<Line>, acc: seq<Key>): seq<Key>
  decreases ls
{
  if |ls| == 0 then acc else GroupsOfRev(ls[1..], if ContainsKey(acc, KeyOf(ls[0])) then acc else acc + [KeyOf(ls[0])])
}

function GroupsOf(ls: seq<Line>): seq<Key>
{
  GroupsOfRev(ls, [])
}

function GroupNet(ls: seq<Line>, k: Key): real
  decreases ls
{
  if |ls| == 0 then 0.0 else (if KeyOf(ls[0]) == k then ls[0].net else 0.0) + GroupNet(ls[1..], k)
}

function GroupVat(ls: seq<Line>, k: Key, m: Method): real
  decreases ls
{
  if |ls| == 0 then 0.0 else (if KeyOf(ls[0]) == k then LineVat(ls[0], m) else 0.0) + GroupVat(ls[1..], k, m)
}

function FindAsserted(ast: seq<Asserted>, k: Key): MA
  decreases ast
{
  if |ast| == 0 then MANone
  else if ast[0].cat == k.cat && ast[0].rate == k.rate then MASome(ast[0])
  else FindAsserted(ast[1..], k)
}

function GetA(fa: MA): Asserted
{
  match fa
    case MANone => Asserted("", 0.0, 0.0, 0.0)
    case MASome(a) => a
}

function SubtotalOf(ls: seq<Line>, ast: seq<Asserted>, k: Key, m: Method, g: Gran): SubOut
{
  var taxable := Round2(GroupNet(ls, k), m);
  var tax := if g == GPerSubtotal then Round2(taxable * k.rate / 100.0, m) else Round2(GroupVat(ls, k, m), m);
  var fa := FindAsserted(ast, k);
  var a := GetA(fa);
  SubOut(k.cat, k.rate, taxable, tax,
         if fa == MANone then MRNone else MRSome(Round2(taxable - a.taxable, m)),
         if fa == MANone then MRNone else MRSome(Round2(tax - a.tax, m)),
         fa != MANone)
}

function SubtotalsOne(ks: seq<Key>, ls: seq<Line>, ast: seq<Asserted>, m: Method, g: Gran): seq<SubOut>
  decreases ks
{
  if |ks| == 0 then [] else [SubtotalOf(ls, ast, ks[0], m, g)] + SubtotalsOne(ks[1..], ls, ast, m, g)
}

function Subtotals(ls: seq<Line>, ast: seq<Asserted>, m: Method, g: Gran): seq<SubOut>
{
  SubtotalsOne(GroupsOf(ls), ls, ast, m, g)
}

function TaxSum(ss: seq<SubOut>): real
  decreases ss
{
  if |ss| == 0 then 0.0 else ss[0].tax + TaxSum(ss[1..])
}

function NetSum(ls: seq<Line>): real
  decreases ls
{
  if |ls| == 0 then 0.0 else ls[0].net + NetSum(ls[1..])
}

function TaxTotal(ss: seq<SubOut>, m: Method): real { Round2(TaxSum(ss), m) }
function GrandTotal(ls: seq<Line>, ss: seq<SubOut>, m: Method): real
{
  Round2(Round2(NetSum(ls), m) + TaxTotal(ss, m), m)
}

function SubOk(s: SubOut): bool
{
  s.matched && s.taxable_delta == MRSome(0.0) && s.tax_delta == MRSome(0.0)
}

function AllSubOk(ss: seq<SubOut>): bool
  decreases ss
{
  if |ss| == 0 then true else SubOk(ss[0]) && AllSubOk(ss[1..])
}

function Consistent(ss: seq<SubOut>, ttd: MR, gtd: MR): bool
{
  AllSubOk(ss) && ttd == MRSome(0.0) && gtd == MRSome(0.0)
}

function OutSubtotals(ls: seq<Line>, ast: seq<Asserted>, m: Method, g: Gran): seq<SubOut>
{
  if |ls| == 0 then [] else Subtotals(ls, ast, m, g)
}
function OutTax(ls: seq<Line>, ast: seq<Asserted>, m: Method, g: Gran): MR
{
  if |ls| == 0 then MRNone else MRSome(TaxTotal(Subtotals(ls, ast, m, g), m))
}
function OutGrand(ls: seq<Line>, ast: seq<Asserted>, m: Method, g: Gran): MR
{
  if |ls| == 0 then MRNone else MRSome(GrandTotal(ls, Subtotals(ls, ast, m, g), m))
}
function OutTTD(ls: seq<Line>, ast: seq<Asserted>, tta: MR, m: Method, g: Gran): MR
{
  if |ls| == 0 || tta == MRNone then MRNone
  else MRSome(Round2(TaxTotal(Subtotals(ls, ast, m, g), m) - GetMR(tta), m))
}
function OutGTD(ls: seq<Line>, ast: seq<Asserted>, gta: MR, m: Method, g: Gran): MR
{
  if |ls| == 0 || gta == MRNone then MRNone
  else MRSome(Round2(GrandTotal(ls, Subtotals(ls, ast, m, g), m) - GetMR(gta), m))
}
function GetMR(x: MR): real
{
  match x
    case MRNone => 0.0
    case MRSome(v) => v
}
function OutConsistent(ls: seq<Line>, ast: seq<Asserted>, tta: MR, gta: MR, m: Method, g: Gran): bool
{
  |ls| != 0 && Consistent(Subtotals(ls, ast, m, g), OutTTD(ls, ast, tta, m, g), OutGTD(ls, ast, gta, m, g))
}
function OutFlags(ls: seq<Line>, ast: seq<Asserted>, tta: MR, gta: MR, m: Method, g: Gran): seq<seq<char>>
{
  if |ls| == 0 then ["EINVOICE_VAT_NO_LINE_ITEMS"]
  else if OutConsistent(ls, ast, tta, gta, m, g) then ["EINVOICE_VAT_ASSESSED", "EINVOICE_VAT_CONSISTENT"]
  else ["EINVOICE_VAT_ASSESSED", "EINVOICE_VAT_INCONSISTENT"]
}

lemma NoVatLineHasZeroRateAndVat(l: Line, m: Method)
  requires NoVat(l.cat)
  ensures EffectiveRate(l) == 0.0
  ensures LineVat(l, m) == 0.0
{
  assert EffectiveRate(l) == 0.0;
  assert l.net * EffectiveRate(l) / 100.0 == 0.0;
  match m {
  case MHalfUp =>
    assert Round2(0.0, MHalfUp) == 0.0;
  case MHalfEven =>
    assert Round2(0.0, MHalfEven) == 0.0;
  }
}
lemma ConcreteZeroRateExample()
{
  var l := Line(1000.0, "AE", 19.0);
  assert EffectiveRate(l) == 0.0;
  assert LineVat(l, MHalfUp) == 0.0;
  var l2 := Line(1000.0, "S", 19.0);
  assert LineVat(l2, MHalfUp) == 190.0;
}
lemma UnmatchedSubtotalHasNoDeltas(ls: seq<Line>, ast: seq<Asserted>, k: Key, m: Method, g: Gran)
  requires FindAsserted(ast, k) == MANone
  ensures !SubtotalOf(ls, ast, k, m, g).matched
  ensures SubtotalOf(ls, ast, k, m, g).taxable_delta == MRNone
  ensures SubtotalOf(ls, ast, k, m, g).tax_delta == MRNone
  ensures !SubOk(SubtotalOf(ls, ast, k, m, g))
{
}
lemma AssessedFlagIsAlwaysPresent(ls: seq<Line>, ast: seq<Asserted>, tta: MR, gta: MR, m: Method, g: Gran)
  requires |ls| > 0
  ensures OutFlags(ls, ast, tta, gta, m, g) == ["EINVOICE_VAT_ASSESSED", "EINVOICE_VAT_CONSISTENT"] || OutFlags(ls, ast, tta, gta, m, g) == ["EINVOICE_VAT_ASSESSED", "EINVOICE_VAT_INCONSISTENT"]
{
  if OutConsistent(ls, ast, tta, gta, m, g) {
    assert OutFlags(ls, ast, tta, gta, m, g) == ["EINVOICE_VAT_ASSESSED", "EINVOICE_VAT_CONSISTENT"];
  } else {
    assert OutFlags(ls, ast, tta, gta, m, g) == ["EINVOICE_VAT_ASSESSED", "EINVOICE_VAT_INCONSISTENT"];
  }
}

datatype Out = Out(
  rounding_method: Method, gran: Gran, subtotal_deltas: seq<SubOut>,
  tax_total_delta: MR, grand_total_delta: MR, tax_total_computed: MR, grand_total_computed: MR,
  consistent: bool, parse_error: seq<char>, compliance_flags: seq<seq<char>>
)

method TwinComputeTyped(lines: seq<Line>, asserted: seq<Asserted>, tta: MR, gta: MR, m: Method, g: Gran) returns (o: Out)
  ensures o.rounding_method == m
  ensures o.gran == g
  ensures o.subtotal_deltas == OutSubtotals(lines, asserted, m, g)
  ensures o.tax_total_delta == OutTTD(lines, asserted, tta, m, g)
  ensures o.grand_total_delta == OutGTD(lines, asserted, gta, m, g)
  ensures o.tax_total_computed == OutTax(lines, asserted, m, g)
  ensures o.grand_total_computed == OutGrand(lines, asserted, m, g)
  ensures o.consistent == OutConsistent(lines, asserted, tta, gta, m, g)
  ensures o.parse_error == (if |lines| == 0 then "no_line_items" else "")
  ensures o.compliance_flags == OutFlags(lines, asserted, tta, gta, m, g)
{
  if |lines| == 0 {
    o := Out(m, g, [], MRNone, MRNone, MRNone, MRNone, false, "no_line_items", OutFlags(lines, asserted, tta, gta, m, g));
  } else {
    var ss := Subtotals(lines, asserted, m, g);
    var tt := TaxTotal(ss, m);
    var gt := GrandTotal(lines, ss, m);
    var ttd := if tta == MRNone then MRNone else MRSome(Round2(tt - GetMR(tta), m));
    var gtd := if gta == MRNone then MRNone else MRSome(Round2(gt - GetMR(gta), m));
    o := Out(m, g, ss, ttd, gtd, MRSome(tt), MRSome(gt), Consistent(ss, ttd, gtd), "", OutFlags(lines, asserted, tta, gta, m, g));
  }
}

method TwinPostconditionConsumer(lines: seq<Line>, asserted: seq<Asserted>, tta: MR, gta: MR, m: Method, g: Gran)
{
  var o := TwinComputeTyped(lines, asserted, tta, gta, m, g);
  assert o.rounding_method == m;
  assert o.gran == g;
  assert o.subtotal_deltas == OutSubtotals(lines, asserted, m, g);
  assert o.tax_total_delta == OutTTD(lines, asserted, tta, m, g);
  assert o.grand_total_delta == OutGTD(lines, asserted, gta, m, g);
  assert o.tax_total_computed == OutTax(lines, asserted, m, g);
  assert o.grand_total_computed == OutGrand(lines, asserted, m, g);
  assert o.consistent == OutConsistent(lines, asserted, tta, gta, m, g);
  assert o.parse_error == (if |lines| == 0 then "no_line_items" else "");
  assert o.compliance_flags == OutFlags(lines, asserted, tta, gta, m, g);
}

method ConcreteConsumer()
{
  var e := TwinComputeTyped([], [], MRNone, MRNone, MHalfUp, GPerLine);
  assert e.parse_error == "no_line_items" && e.subtotal_deltas == [];
  assert e.tax_total_computed == MRNone && !e.consistent;
  assert e.compliance_flags == ["EINVOICE_VAT_NO_LINE_ITEMS"];

  var a := TwinComputeTyped([Line(100.0, "S", 20.0)], [Asserted("S", 20.0, 100.0, 20.0)], MRSome(20.0), MRSome(120.0), MHalfUp, GPerLine);
  assert a.parse_error == "" && a.tax_total_computed == MRSome(20.0) && a.grand_total_computed == MRSome(120.0);
  assert a.compliance_flags == FlagsTrue();
}

function FlagsTrue(): seq<seq<char>> { ["EINVOICE_VAT_ASSESSED", "EINVOICE_VAT_CONSISTENT"] }

// Raw input layer: each scalar carries its JSON type tag and the String()
// rendering of the raw value. All value decisions are in the functions below.
datatype RawNum = RawNum(tag: seq<char>, text: seq<char>)
datatype RawLine = RawLine(net_amount: RawNum, vat_category: RawNum, vat_rate_pct: RawNum)
datatype RawAsserted = RawAsserted(vat_category: RawNum, vat_rate_pct: RawNum, taxable_amount: RawNum, tax_amount: RawNum)

function isWs(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == (12 as char) || c == (11 as char)
  || c as int == 160 || c as int == 5760 || (8192 <= c as int <= 8202)
  || c as int == 8232 || c as int == 8233 || c as int == 8239 || c as int == 8287
  || c as int == 12288 || c as int == 65279
}

function isDigit(c: char): bool
{
  '0' <= c <= '9'
}

function trimWs(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if isWs(s[0]) then trimWs(s[1..])
  else if isWs(s[|s| - 1]) then trimWs(s[..|s| - 1])
  else s
}

function upChar(c: char): char
{
  if 'a' <= c <= 'z' then (c as int - ('a' as int) + ('A' as int)) as char else c
}

function upper(s: seq<char>): seq<char>
  decreases s
{
  if |s| == 0 then [] else [upChar(s[0])] + upper(s[1..])
}

function digitVal(c: char): int
{
  if '0' <= c <= '9' then (c as int) - ('0' as int) else 0
}

function digitsToInt(t: seq<char>, i: int, end: int, acc: int): int
  requires 0 <= i <= end <= |t|
  decreases end - i
{
  if i == end then acc else digitsToInt(t, i + 1, end, acc * 10 + digitVal(t[i]))
}

function digitsToReal(t: seq<char>, i: int, end: int, acc: real): real
  requires 0 <= i <= end <= |t|
  decreases end - i
{
  if i == end then acc else digitsToReal(t, i + 1, end, acc * 10.0 + (digitVal(t[i]) as real))
}

function allDigits(t: seq<char>, i: int): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then true else isDigit(t[i]) && allDigits(t, i + 1)
}

function findMarker(t: seq<char>, marker: char, i: int): int
  requires 0 <= i <= |t|
  decreases |t| - i
  ensures 0 <= findMarker(t, marker, i) < |t| || findMarker(t, marker, i) == -1
{
  if i == |t| then -1
  else if t[i] == marker then i
  else findMarker(t, marker, i + 1)
}

function mantDigits(m: seq<char>, i: int, seenDot: bool, seenDigit: bool): bool
  requires 0 <= i <= |m|
  decreases |m| - i
{
  if i == |m| then seenDigit
  else if isDigit(m[i]) then mantDigits(m, i + 1, seenDot, true)
  else if m[i] == '.' && !seenDot then mantDigits(m, i + 1, true, seenDigit)
  else false
}

function validMantissa(m: seq<char>): bool
{
  if |m| == 0 then false
  else if m[0] == '+' || m[0] == '-' then mantDigits(m, 1, false, false)
  else mantDigits(m, 0, false, false)
}

function validExponent(e: seq<char>): bool
{
  if |e| == 0 then false
  else if e[0] == '+' || e[0] == '-' then |e| > 1 && allDigits(e, 1)
  else allDigits(e, 0)
}

function expValue(e: seq<char>): int
{
  var start := if |e| > 0 && (e[0] == '+' || e[0] == '-') then 1 else 0;
  var mag := digitsToInt(e, start, |e|, 0);
  if |e| > 0 && e[0] == '-' then -mag else mag
}

function pow10(n: nat): real
  decreases n
  ensures 1.0 <= pow10(n)
{
  if n == 0 then 1.0 else pow10(n - 1) * 10.0
}

function scale10(k: int): real
{
  if k >= 0 then pow10(k as nat) else 1.0 / pow10((-k) as nat)
}

function mantissaValue(m: seq<char>): real
{
  var neg := |m| > 0 && m[0] == '-';
  var body := if |m| > 0 && (m[0] == '+' || m[0] == '-') then m[1..] else m;
  var dot := findMarker(body, '.', 0);
  var ip := if dot < 0 then body else body[..dot];
  var fp: seq<char> := if dot < 0 then [] else body[dot + 1..];
  var v := digitsToReal(ip, 0, |ip|, 0.0) + digitsToReal(fp, 0, |fp|, 0.0) / pow10(|fp|);
  if neg then -v else v
}

function finiteDecimal(t: seq<char>): bool
{
  var e := findMarker(t, 'e', 0);
  var eUp := findMarker(t, 'E', 0);
  var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
  if mark < 0 then validMantissa(t)
  else validMantissa(t[..mark]) && mark + 1 < |t| && validExponent(t[mark + 1..]) && -308 <= expValue(t[mark + 1..]) <= 308
}

function decimalValue(t: seq<char>): real
{
  var e := findMarker(t, 'e', 0);
  var eUp := findMarker(t, 'E', 0);
  var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
  if mark < 0 then mantissaValue(t)
  else mantissaValue(t[..mark]) * scale10(expValue(t[mark + 1..]))
}

function isHexDigit(c: char): bool
{
  ('0' <= c <= '9') || ('a' <= c <= 'f') || ('A' <= c <= 'F')
}

function hexDigitVal(c: char): int
{
  if '0' <= c <= '9' then (c as int) - ('0' as int)
  else if 'a' <= c <= 'f' then (c as int) - ('a' as int) + 10
  else (c as int) - ('A' as int) + 10
}

function allHexDigits(t: seq<char>, i: int): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then true else isHexDigit(t[i]) && allHexDigits(t, i + 1)
}

function hexValueDigits(t: seq<char>, i: int, acc: real): real
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then acc else hexValueDigits(t, i + 1, acc * 16.0 + (hexDigitVal(t[i]) as real))
}

function isHexBody(t: seq<char>): bool
{
  |t| > 2 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X') && allHexDigits(t, 2) && |t| - 2 <= 13
}

function isHexText(t: seq<char>): bool
{
  var s := trimWs(t);
  if |s| < 3 then false
  else if s[0] == '-' || s[0] == '+' then isHexBody(s[1..])
  else isHexBody(s)
}

function hexValueOf(t: seq<char>): real
  requires isHexText(t)
{
  var neg := if |t| == 0 then false else t[0] == '-';
  var start := if |t| == 0 then 0 else (if t[0] == '-' || t[0] == '+' then 1 else 0);
  var i := if |t| == 0 then 0 else (if start + 2 <= |t| then start + 2 else |t|);
  var mag := hexValueDigits(t, i, 0.0);
  if |t| == 0 then 0.0 else (if neg then -mag else mag)
}

function numericFinite(t: seq<char>): bool
{
  var s := trimWs(t);
  if s == "" then true
  else if isHexText(s) then true
  else finiteDecimal(s)
}

function numericValue(t: seq<char>): real
{
  var s := trimWs(t);
  if s == "" then 0.0
  else if isHexText(s) then hexValueOf(s)
  else decimalValue(s)
}

function rawFinite(r: RawNum): bool
{
  if r.tag == "undefined" then false
  else if r.tag == "null" then true
  else if r.tag == "boolean" then true
  else if r.tag == "number" then numericFinite(r.text)
  else if r.tag == "string" then numericFinite(r.text)
  else if r.tag == "array" then numericFinite(r.text)
  else if r.tag == "object" then numericFinite(r.text)
  else false
}

function rawValue(r: RawNum): real
{
  if r.tag == "null" then 0.0
  else if r.tag == "boolean" then (if r.text == "true" then 1.0 else 0.0)
  else if r.tag == "undefined" then 0.0
  else numericValue(r.text)
}

function rawMR(r: RawNum): MR
{
  if rawFinite(r) then MRSome(rawValue(r)) else MRNone
}

function rawNum(r: RawNum): real
{
  if rawFinite(r) then rawValue(r) else 0.0
}

function rawTruthy(r: RawNum): bool
{
  if r.tag == "undefined" then false
  else if r.tag == "null" then false
  else if r.tag == "boolean" then r.text == "true"
  else if r.tag == "number" then rawFinite(r) && rawValue(r) != 0.0
  else if r.tag == "string" then |r.text| > 0
  else true
}

function rawOrZero(r: RawNum): real
{
  if rawTruthy(r) then rawNum(r) else 0.0
}

function normCat(r: RawNum): seq<char>
{
  if r.tag == "string" then upper(trimWs(r.text)) else ""
}

function normAssertedCat(r: RawNum): seq<char>
{
  upper(trimWs(r.text))
}

function rawMethod(r: RawNum): Method
{
  if r.tag == "string" && r.text == "half-even" then MHalfEven else MHalfUp
}

function rawGran(r: RawNum): Gran
{
  if r.tag == "string" && r.text == "per-subtotal" then GPerSubtotal else GPerLine
}

function rawLineOf(r: RawLine): Line
{
  Line(rawNum(r.net_amount), normCat(r.vat_category), rawNum(r.vat_rate_pct))
}

function rawLines(rs: seq<RawLine>): seq<Line>
  decreases rs
{
  if |rs| == 0 then [] else [rawLineOf(rs[0])] + rawLines(rs[1..])
}

function rawAssertedOf(r: RawAsserted): Asserted
{
  Asserted(normAssertedCat(r.vat_category), rawValue(r.vat_rate_pct), rawOrZero(r.taxable_amount), rawOrZero(r.tax_amount))
}

function rawAsserteds(rs: seq<RawAsserted>): seq<Asserted>
  decreases rs
{
  if |rs| == 0 then []
  else if rawFinite(rs[0].vat_rate_pct) then [rawAssertedOf(rs[0])] + rawAsserteds(rs[1..])
  else rawAsserteds(rs[1..])
}

lemma RawLinesLength(rs: seq<RawLine>)
  ensures |rawLines(rs)| == |rs|
  decreases rs
{
  if |rs| > 0 {
    RawLinesLength(rs[1..]);
  }
}

method TwinCompute(
  rawLineItems: seq<RawLine>,
  rawAsserted: seq<RawAsserted>,
  rawTTA: RawNum,
  rawGTA: RawNum,
  rawMethodValue: RawNum,
  rawGranValue: RawNum
) returns (o: Out)
  ensures o.rounding_method == rawMethod(rawMethodValue)
  ensures o.gran == rawGran(rawGranValue)
  ensures o.subtotal_deltas == OutSubtotals(rawLines(rawLineItems), rawAsserteds(rawAsserted), rawMethod(rawMethodValue), rawGran(rawGranValue))
  ensures o.tax_total_delta == OutTTD(rawLines(rawLineItems), rawAsserteds(rawAsserted), rawMR(rawTTA), rawMethod(rawMethodValue), rawGran(rawGranValue))
  ensures o.grand_total_delta == OutGTD(rawLines(rawLineItems), rawAsserteds(rawAsserted), rawMR(rawGTA), rawMethod(rawMethodValue), rawGran(rawGranValue))
  ensures o.tax_total_computed == OutTax(rawLines(rawLineItems), rawAsserteds(rawAsserted), rawMethod(rawMethodValue), rawGran(rawGranValue))
  ensures o.grand_total_computed == OutGrand(rawLines(rawLineItems), rawAsserteds(rawAsserted), rawMethod(rawMethodValue), rawGran(rawGranValue))
  ensures o.consistent == OutConsistent(rawLines(rawLineItems), rawAsserteds(rawAsserted), rawMR(rawTTA), rawMR(rawGTA), rawMethod(rawMethodValue), rawGran(rawGranValue))
  ensures o.parse_error == (if |rawLineItems| == 0 then "no_line_items" else "")
  ensures o.compliance_flags == OutFlags(rawLines(rawLineItems), rawAsserteds(rawAsserted), rawMR(rawTTA), rawMR(rawGTA), rawMethod(rawMethodValue), rawGran(rawGranValue))
{
  var lines := rawLines(rawLineItems);
  var ast := rawAsserteds(rawAsserted);
  var tta := rawMR(rawTTA);
  var gta := rawMR(rawGTA);
  var m := rawMethod(rawMethodValue);
  var g := rawGran(rawGranValue);
  RawLinesLength(rawLineItems);
  o := TwinComputeTyped(lines, ast, tta, gta, m, g);
}

method TwinComputeFull(
  rawLineItems: seq<RawLine>,
  rawAsserted: seq<RawAsserted>,
  rawTTA: RawNum,
  rawGTA: RawNum,
  rawMethodValue: RawNum,
  rawGranValue: RawNum
) returns (o: Out)
{
  o := TwinCompute(rawLineItems, rawAsserted, rawTTA, rawGTA, rawMethodValue, rawGranValue);
}

method AssertSpec(rawLineItems: seq<RawLine>,
  rawAsserted: seq<RawAsserted>,
  rawTTA: RawNum,
  rawGTA: RawNum,
  rawMethodValue: RawNum,
  rawGranValue: RawNum)
{
  hide *;
  var o := TwinCompute(rawLineItems, rawAsserted, rawTTA, rawGTA, rawMethodValue, rawGranValue);
  assert o.rounding_method == rawMethod(rawMethodValue);
  assert o.gran == rawGran(rawGranValue);
  assert o.subtotal_deltas == OutSubtotals(rawLines(rawLineItems), rawAsserteds(rawAsserted), rawMethod(rawMethodValue), rawGran(rawGranValue));
  assert o.tax_total_delta == OutTTD(rawLines(rawLineItems), rawAsserteds(rawAsserted), rawMR(rawTTA), rawMethod(rawMethodValue), rawGran(rawGranValue));
  assert o.grand_total_delta == OutGTD(rawLines(rawLineItems), rawAsserteds(rawAsserted), rawMR(rawGTA), rawMethod(rawMethodValue), rawGran(rawGranValue));
  assert o.tax_total_computed == OutTax(rawLines(rawLineItems), rawAsserteds(rawAsserted), rawMethod(rawMethodValue), rawGran(rawGranValue));
  assert o.grand_total_computed == OutGrand(rawLines(rawLineItems), rawAsserteds(rawAsserted), rawMethod(rawMethodValue), rawGran(rawGranValue));
  assert o.consistent == OutConsistent(rawLines(rawLineItems), rawAsserteds(rawAsserted), rawMR(rawTTA), rawMR(rawGTA), rawMethod(rawMethodValue), rawGran(rawGranValue));
  assert o.parse_error == (if |rawLineItems| == 0 then "no_line_items" else "");
  assert o.compliance_flags == OutFlags(rawLines(rawLineItems), rawAsserteds(rawAsserted), rawMR(rawTTA), rawMR(rawGTA), rawMethod(rawMethodValue), rawGran(rawGranValue));
}
