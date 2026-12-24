// Input values arrive tagged by JavaScript type; strings are UTF-16 code units.
datatype J = JUndef | JNull | JBool(b: bool) | JNum(txt: seq<int>, h: int) | JStr(s: seq<int>) | JArr(h: int) | JObj(h: int)

function U(t: string): seq<int>
{
  seq(|t|, i requires 0 <= i < |t| => t[i] as int)
}

predicate Truthy(v: J)
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(t, _) => t != U("0") && t != U("NaN")
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

// The === operator: values by content, objects by reference, NaN never equal.
predicate StrictEq(a: J, b: J)
{
  match a
  case JNum(t, _) => b.JNum? && b.txt == t && t != U("NaN")
  case JArr(h) => b.JArr? && b.h == h
  case JObj(h) => b.JObj? && b.h == h
  case _ => a == b
}


// EN 16931 e-invoice field conformance and ViDA syntax check.

predicate IsWs(c: int)
{
  9 <= c <= 13 || c == 32 || c == 160 || c == 5760 || 8192 <= c <= 8202 || c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}

predicate NonBlank(v: J)
{
  v.JStr? && exists i :: 0 <= i < |v.s| && !IsWs(v.s[i])
}

predicate IsDigit(c: int) { 48 <= c <= 57 }

predicate IsUpper(c: int) { 65 <= c <= 90 }

predicate IsDate(v: J)
{
  v.JStr? && |v.s| == 10 && IsDigit(v.s[0]) && IsDigit(v.s[1]) && IsDigit(v.s[2]) && IsDigit(v.s[3])
  && v.s[4] == 45 && IsDigit(v.s[5]) && IsDigit(v.s[6]) && v.s[7] == 45 && IsDigit(v.s[8]) && IsDigit(v.s[9])
}

predicate IsCcy(v: J)
{
  v.JStr? && |v.s| == 3 && IsUpper(v.s[0]) && IsUpper(v.s[1]) && IsUpper(v.s[2])
}

predicate IsVatCat(v: J)
{
  v.JStr? && (v.s == U("S") || v.s == U("Z") || v.s == U("E") || v.s == U("K") || v.s == U("G") || v.s == U("O") || v.s == U("L") || v.s == U("M"))
}

predicate IsSyntaxId(v: J)
{
  v.JStr? && (v.s == U("urn:cen.eu:en16931:2017")
    || v.s == U("urn:cen.eu:en16931:2017#compliant#urn:fdc:peppol.eu:2017:poacc:billing:3.0")
    || v.s == U("urn:cen.eu:en16931:2017#conformant#urn:UBL.BE:1.0.0.20180214"))
}

datatype Line = Line(item: J, category: J)

predicate AllVatCats(lines: seq<Line>)
{
  forall i :: 0 <= i < |lines| ==> (lines[i].item.JObj? || lines[i].item.JArr?) && IsVatCat(lines[i].category)
}

// total is the already converted number of the total_with_vat field.
predicate Finite(total: J)
{
  total.JNum? && total.txt != U("NaN") && total.txt != U("Infinity") && total.txt != U("-Infinity")
}

predicate TotalOk(total: J)
{
  Finite(total) && |total.txt| > 0 && total.txt[0] != 45
}

function Miss(ok: bool, name: string): seq<seq<int>>
{
  if ok then [] else [U(name)]
}

function Missing(num: J, date: J, ccy: J, seller: J, buyer: J, vatId: J, isArr: bool, lines: seq<Line>, total: J): seq<seq<int>>
{
  Miss(NonBlank(num), "invoice_number") + Miss(IsDate(date), "invoice_date") + Miss(IsCcy(ccy), "currency_code")
  + Miss(NonBlank(seller), "seller_name") + Miss(NonBlank(buyer), "buyer_name") + Miss(NonBlank(vatId), "seller_vat_id")
  + Miss(isArr && |lines| > 0, "vat_breakdown_present") + Miss(isArr && |lines| > 0 && AllVatCats(lines), "vat_category_valid")
  + Miss(TotalOk(total), "total_with_vat")
}

datatype Out = Out(
  outOfDomain: bool,
  missing: seq<seq<int>>,
  conformant: bool,
  vidaReady: bool,
  syntaxValid: bool,
  mandatoryCount: int,
  currency: J,
  total: J
)

lemma MissingEmpty(num: J, date: J, ccy: J, seller: J, buyer: J, vatId: J, isArr: bool, lines: seq<Line>, total: J)
  ensures |Missing(num, date, ccy, seller, buyer, vatId, isArr, lines, total)| == 0 <==> NonBlank(num) && IsDate(date) && IsCcy(ccy) && NonBlank(seller) && NonBlank(buyer) && NonBlank(vatId) && isArr && |lines| > 0 && AllVatCats(lines) && TotalOk(total)
{
}

lemma MissingBound(num: J, date: J, ccy: J, seller: J, buyer: J, vatId: J, isArr: bool, lines: seq<Line>, total: J)
  ensures |Missing(num, date, ccy, seller, buyer, vatId, isArr, lines, total)| <= 9
{
}

method TwinCompute(invoice: J, num: J, date: J, ccy: J, seller: J, buyer: J, vatId: J, syntaxId: J, isArr: bool, lines: seq<Line>, total: J, zero: J) returns (o: Out)
  ensures o.outOfDomain == invoice.JNull?
  ensures o.missing == Missing(num, date, ccy, seller, buyer, vatId, isArr, lines, total)
  ensures o.conformant == (|o.missing| == 0)
  ensures |o.missing| <= o.mandatoryCount
  ensures o.mandatoryCount == 9
  ensures o.vidaReady == (o.conformant && o.syntaxValid)
  ensures o.syntaxValid == IsSyntaxId(syntaxId)
  ensures o.total == (if Finite(total) then total else zero)
  ensures o.conformant ==> TotalOk(total)
  ensures o.currency == (if ccy.JUndef? then JNull else ccy)
{
  var mf := Missing(num, date, ccy, seller, buyer, vatId, isArr, lines, total);
  var syn := IsSyntaxId(syntaxId);
  var cur := if ccy.JUndef? then JNull else ccy;
  o := Out(invoice.JNull?, mf, |mf| == 0, |mf| == 0 && syn, syn, 9, cur, if Finite(total) then total else zero);
}

method TwinComputeFull(invoice: J, num: J, date: J, ccy: J, seller: J, buyer: J, vatId: J, syntaxId: J, isArr: bool, lines: seq<Line>, total: J, zero: J) returns (o: Out)
{
  o := TwinCompute(invoice, num, date, ccy, seller, buyer, vatId, syntaxId, isArr, lines, total, zero);
}

method AssertSpec(invoice: J, num: J, date: J, ccy: J, seller: J, buyer: J, vatId: J, syntaxId: J, isArr: bool, lines: seq<Line>, total: J, zero: J)
{
  var o := TwinCompute(invoice, num, date, ccy, seller, buyer, vatId, syntaxId, isArr, lines, total, zero);
  assert o.outOfDomain == invoice.JNull?;
  assert o.missing == Missing(num, date, ccy, seller, buyer, vatId, isArr, lines, total);
  assert o.conformant == (|o.missing| == 0);
  assert |o.missing| <= o.mandatoryCount;
  assert o.mandatoryCount == 9;
  assert o.vidaReady == (o.conformant && o.syntaxValid);
  assert o.syntaxValid == IsSyntaxId(syntaxId);
  assert o.total == (if Finite(total) then total else zero);
  assert o.conformant ==> TotalOk(total);
  assert o.currency == (if ccy.JUndef? then JNull else ccy);
}
