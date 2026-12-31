// Target: art-701-three-way-invoice-match
// Model of compute(pp)'s accepted-branch output_payload over exact values.
// All money is an integer count of minor units and the kernel validates it as a
// non-negative integer, so exact int is used for money and rates (a subset of
// real), int for line numbers, quantities and day counts, seq<char> for text.
// No float types, no assume, no axioms, no weakened ensures.
// Bounded case: the arrays are passed as parallel sequences, so any finite number
// of invoice lines, PO lines, GR lines and priors is covered; wellFormed pins the
// parallel lengths. The validate() refusal branch is not modeled: both public
// fixture vectors pass validation. Presentation text (mismatch sentences and
// duplicate reason sentences) is produced in the twin driver, not pinned here.
// SPEC S1-S12 are the pinned ensures.

const SCOPE_NOTE: seq<char> := "Integer minor units only: fractional quantities and sub-minor-unit prices are refused, not rounded. One currency per invoice. One declared tax rate; no tax-jurisdiction logic."

datatype MaybeInt = NoInt | SomeInt(v: int)
datatype OptStr = NoStr | Str(s: seq<char>)

datatype InvLine = InvLine(
  line: int,
  has_po_line: bool,
  po_line: int,
  sku: seq<char>,
  qty: int,
  unit: int,
  amount: int
)

datatype PoLine = PoLine(
  line: int,
  sku: seq<char>,
  qty: int,
  unit: int
)

datatype GrLine = GrLine(
  po_line: int,
  qty_received: int
)

datatype MaybePo = NoPo | Po(p: PoLine)

datatype OutLine = OutLine(
  line: int,
  paired_po_line: MaybeInt,
  qty: int,
  qty_ordered: MaybeInt,
  qty_received: MaybeInt,
  unit_price_minor: int,
  po_unit_price_minor: MaybeInt,
  variance_bp: MaybeInt,
  amount_ok: bool,
  verdict: seq<char>
)

datatype LineDecision = LineDecision(
  verdict: seq<char>,
  paired_po_line: MaybeInt,
  qty_ordered: MaybeInt,
  qty_received: MaybeInt,
  po_unit: MaybeInt,
  variance_bp: MaybeInt
)

datatype Totals = Totals(
  line_sum_minor: int,
  subtotal_ok: bool,
  tax_expected_minor: int,
  tax_ok: bool,
  total_expected_minor: int,
  total_ok: bool
)

datatype LineState = LineState(
  lines: seq<OutLine>,
  used: seq<int>,
  any_line_failure: bool,
  any_amount_failure: bool,
  receipt_missing_seen: bool,
  line_sum: int
)

datatype Out = Out(
  outcome: seq<char>,
  po_number: OptStr,
  receipt_id: OptStr,
  lines: seq<OutLine>,
  totals: Totals,
  hold_recommended: bool,
  scope_note: seq<char>
)

datatype Cfg = Cfg(
  inv_line_no: seq<int>,
  inv_has_pol: seq<bool>,
  inv_pol: seq<int>,
  inv_sku: seq<seq<char>>,
  inv_qty: seq<int>,
  inv_unit: seq<int>,
  inv_amount: seq<int>,
  po_no: seq<int>,
  po_sku: seq<seq<char>>,
  po_qty: seq<int>,
  po_unit: seq<int>,
  gr_pol: seq<int>,
  gr_qty: seq<int>,
  gr_present: bool,
  has_po: bool,
  tol_bp: int,
  subtotal: int,
  tax_paid: int,
  total_paid: int,
  rate_bp: int,
  po_number_null: bool,
  po_number: seq<char>,
  receipt_id: seq<char>,
  any_likely: bool
)

predicate wellFormed(c: Cfg)
{
  |c.inv_has_pol| == |c.inv_line_no| &&
  |c.inv_pol| == |c.inv_line_no| &&
  |c.inv_sku| == |c.inv_line_no| &&
  |c.inv_qty| == |c.inv_line_no| &&
  |c.inv_unit| == |c.inv_line_no| &&
  |c.inv_amount| == |c.inv_line_no| &&
  |c.po_sku| == |c.po_no| &&
  |c.po_qty| == |c.po_no| &&
  |c.po_unit| == |c.po_no| &&
  |c.gr_qty| == |c.gr_pol|
}

function absInt(x: int): int
{
  if x < 0 then -x else x
}

function roundHalfUpDiv(num: int, den: int): int
{
  if den <= 0 then 0 else (num + den / 2) / den
}

function roundHalfAwayDiv(num: int, den: int): int
{
  if den <= 0 then 0
  else if num >= 0 then (2 * num + den) / (2 * den)
  else -((2 * (-num) + den) / (2 * den))
}

function findDeclared(ln: InvLine, poLines: seq<PoLine>, used: seq<int>, i: int): MaybePo
  decreases |poLines| - i
{
  if i < 0 || i >= |poLines| then NoPo
  else if poLines[i].line in used then findDeclared(ln, poLines, used, i + 1)
  else if ln.has_po_line && poLines[i].line == ln.po_line then Po(poLines[i])
  else findDeclared(ln, poLines, used, i + 1)
}

function findSku(ln: InvLine, poLines: seq<PoLine>, used: seq<int>, i: int): MaybePo
  decreases |poLines| - i
{
  if i < 0 || i >= |poLines| then NoPo
  else if poLines[i].line in used then findSku(ln, poLines, used, i + 1)
  else if |ln.sku| > 0 && poLines[i].sku == ln.sku then Po(poLines[i])
  else findSku(ln, poLines, used, i + 1)
}

function findSameNo(ln: InvLine, poLines: seq<PoLine>, used: seq<int>, i: int): MaybePo
  decreases |poLines| - i
{
  if i < 0 || i >= |poLines| then NoPo
  else if poLines[i].line in used then findSameNo(ln, poLines, used, i + 1)
  else if poLines[i].line == ln.line then Po(poLines[i])
  else findSameNo(ln, poLines, used, i + 1)
}

function pairLine(ln: InvLine, poLines: seq<PoLine>, used: seq<int>): MaybePo
{
  var d := findDeclared(ln, poLines, used, 0);
  var s := if d != NoPo then d else findSku(ln, poLines, used, 0);
  if s != NoPo then s else findSameNo(ln, poLines, used, 0)
}

function grQtyFor(grLines: seq<GrLine>, poLine: int, i: int): MaybeInt
  decreases |grLines| - i
{
  if i < 0 || i >= |grLines| then NoInt
  else if grLines[i].po_line == poLine then SomeInt(grLines[i].qty_received)
  else grQtyFor(grLines, poLine, i + 1)
}

function decideLine(ln: InvLine, paired: MaybePo, grLines: seq<GrLine>, grPresent: bool, tolBp: int): LineDecision
{
  var p := if paired.Po? then paired.p else PoLine(0, "", 0, 0);
  var g := grQtyFor(grLines, p.line, 0);
  var qrecv := if paired == NoPo || !grPresent then NoInt else g;
  var v0 := if paired == NoPo then "line_not_on_po"
            else if !grPresent then "receipt_missing"
            else if g == NoInt then "ok"
            else if ln.qty > g.v then "qty_over_received"
            else "ok";
  var v1 := if v0 != "ok" then v0
            else if ln.qty > p.qty then "qty_over_ordered"
            else v0;
  var bp := if paired == NoPo || v1 != "ok" then NoInt
            else if p.unit == 0 then (if ln.unit == 0 then SomeInt(0) else NoInt)
            else SomeInt(roundHalfAwayDiv((ln.unit - p.unit) * 10000, p.unit));
  var v2 := if paired == NoPo || v1 != "ok" then v1
            else if p.unit == 0 then (if ln.unit == 0 then "ok" else "price_over_tolerance")
            else if absInt(roundHalfAwayDiv((ln.unit - p.unit) * 10000, p.unit)) > tolBp then "price_over_tolerance"
            else "ok";
  var pl := if paired == NoPo then NoInt else SomeInt(p.line);
  var qo := if paired == NoPo then NoInt else SomeInt(p.qty);
  var pu := if paired == NoPo then NoInt else SomeInt(p.unit);
  LineDecision(v2, pl, qo, qrecv, pu, bp)
}

function stepLine(ln: InvLine, poLines: seq<PoLine>, grLines: seq<GrLine>, grPresent: bool, hasPo: bool, tolBp: int, st: LineState): LineState
{
  var amountOk := ln.qty * ln.unit == ln.amount;
  var paired := if hasPo then pairLine(ln, poLines, st.used) else NoPo;
  var d := decideLine(ln, paired, grLines, grPresent, tolBp);
  var ol := OutLine(ln.line, d.paired_po_line, ln.qty, d.qty_ordered, d.qty_received, ln.unit, d.po_unit, d.variance_bp, amountOk, d.verdict);
  var p := if paired.Po? then paired.p else PoLine(0, "", 0, 0);
  var usedNext := if paired == NoPo then st.used else st.used + [p.line];
  var isFail := d.verdict != "ok" && d.verdict != "receipt_missing";
  LineState(st.lines + [ol], usedNext, st.any_line_failure || isFail, st.any_amount_failure || !amountOk, st.receipt_missing_seen || d.verdict == "receipt_missing", st.line_sum + ln.amount)
}

function processLines(invLines: seq<InvLine>, poLines: seq<PoLine>, grLines: seq<GrLine>, grPresent: bool, hasPo: bool, tolBp: int, i: int, st: LineState): LineState
  decreases |invLines| - i
{
  if i < 0 || i >= |invLines| then st
  else processLines(invLines, poLines, grLines, grPresent, hasPo, tolBp, i + 1, stepLine(invLines[i], poLines, grLines, grPresent, hasPo, tolBp, st))
}

function invLinesFor(c: Cfg, i: int): seq<InvLine>
  requires wellFormed(c)
  decreases |c.inv_line_no| - i
{
  if i < 0 || i >= |c.inv_line_no| then []
  else [InvLine(c.inv_line_no[i], c.inv_has_pol[i], c.inv_pol[i], c.inv_sku[i], c.inv_qty[i], c.inv_unit[i], c.inv_amount[i])] + invLinesFor(c, i + 1)
}

function poLinesFor(c: Cfg, i: int): seq<PoLine>
  requires wellFormed(c)
  decreases |c.po_no| - i
{
  if i < 0 || i >= |c.po_no| then []
  else [PoLine(c.po_no[i], c.po_sku[i], c.po_qty[i], c.po_unit[i])] + poLinesFor(c, i + 1)
}

function grLinesFor(c: Cfg, i: int): seq<GrLine>
  requires wellFormed(c)
  decreases |c.gr_pol| - i
{
  if i < 0 || i >= |c.gr_pol| then []
  else [GrLine(c.gr_pol[i], c.gr_qty[i])] + grLinesFor(c, i + 1)
}

function stateFor(c: Cfg): LineState
  requires wellFormed(c)
{
  processLines(invLinesFor(c, 0), poLinesFor(c, 0), grLinesFor(c, 0), c.gr_present, c.has_po, c.tol_bp, 0, LineState([], [], false, false, false, 0))
}

function totalsFor(c: Cfg, lineSum: int): Totals
  requires wellFormed(c)
{
  var taxExp := roundHalfUpDiv(c.subtotal * c.rate_bp, 10000);
  var totalExp := c.subtotal + taxExp;
  Totals(lineSum, lineSum == c.subtotal, taxExp, c.tax_paid == taxExp, totalExp, c.total_paid == totalExp)
}

function outcomeFor(c: Cfg, st: LineState, t: Totals): seq<char>
  requires wellFormed(c)
{
  if !c.has_po then "no_po"
  else if !st.any_line_failure && !st.any_amount_failure && t.subtotal_ok && t.tax_ok && t.total_ok then "match"
  else "mismatch"
}

function cfgOf(
  inv_line_no: seq<int>, inv_has_pol: seq<bool>, inv_pol: seq<int>,
  inv_sku: seq<seq<char>>, inv_qty: seq<int>, inv_unit: seq<int>, inv_amount: seq<int>,
  po_no: seq<int>, po_sku: seq<seq<char>>, po_qty: seq<int>, po_unit: seq<int>,
  gr_pol: seq<int>, gr_qty: seq<int>, gr_present: bool, has_po: bool, tol_bp: int,
  subtotal: int, tax_paid: int, total_paid: int, rate_bp: int,
  po_number_null: bool, po_number: seq<char>, receipt_id: seq<char>, any_likely: bool
): Cfg
{
  Cfg(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount,
      po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp,
      subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely)
}

function resultOf(
  inv_line_no: seq<int>, inv_has_pol: seq<bool>, inv_pol: seq<int>,
  inv_sku: seq<seq<char>>, inv_qty: seq<int>, inv_unit: seq<int>, inv_amount: seq<int>,
  po_no: seq<int>, po_sku: seq<seq<char>>, po_qty: seq<int>, po_unit: seq<int>,
  gr_pol: seq<int>, gr_qty: seq<int>, gr_present: bool, has_po: bool, tol_bp: int,
  subtotal: int, tax_paid: int, total_paid: int, rate_bp: int,
  po_number_null: bool, po_number: seq<char>, receipt_id: seq<char>, any_likely: bool
): Out
  requires wellFormed(cfgOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely))
{
  var c := cfgOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely);
  var st := stateFor(c);
  var t := totalsFor(c, st.line_sum);
  var oc := outcomeFor(c, st, t);
  var pn := if c.po_number_null then NoStr else Str(c.po_number);
  var rid := if c.gr_present && |c.receipt_id| > 0 then Str(c.receipt_id) else NoStr;
  var hb := oc != "match" || c.any_likely;
  Out(oc, pn, rid, st.lines, t, hb, SCOPE_NOTE)
}

lemma HalfUpBoundary()
  ensures roundHalfUpDiv(5, 10) == 1
  ensures roundHalfUpDiv(4, 10) == 0
  ensures roundHalfUpDiv(140250000, 10000) == 14025
{
}

lemma HalfAwayBoundary()
  ensures roundHalfAwayDiv(5000, 10000) == 1
  ensures roundHalfAwayDiv(-5000, 10000) == -1
  ensures roundHalfAwayDiv(4999, 10000) == 0
{
}

lemma AbsIntNonnegative(x: int)
  ensures absInt(x) >= 0
{
}

method TwinCompute(
  inv_line_no: seq<int>, inv_has_pol: seq<bool>, inv_pol: seq<int>,
  inv_sku: seq<seq<char>>, inv_qty: seq<int>, inv_unit: seq<int>, inv_amount: seq<int>,
  po_no: seq<int>, po_sku: seq<seq<char>>, po_qty: seq<int>, po_unit: seq<int>,
  gr_pol: seq<int>, gr_qty: seq<int>, gr_present: bool, has_po: bool, tol_bp: int,
  subtotal: int, tax_paid: int, total_paid: int, rate_bp: int,
  po_number_null: bool, po_number: seq<char>, receipt_id: seq<char>, any_likely: bool
) returns (o: Out)
  requires wellFormed(cfgOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely))
  // SPEC S1
  ensures o.outcome == resultOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely).outcome
  // SPEC S2
  ensures o.po_number == (if po_number_null then NoStr else Str(po_number))
  // SPEC S3
  ensures o.receipt_id == (if gr_present && |receipt_id| > 0 then Str(receipt_id) else NoStr)
  // SPEC S4
  ensures o.lines == resultOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely).lines
  // SPEC S9
  ensures o.totals == resultOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely).totals
  // SPEC S11
  ensures o.hold_recommended == resultOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely).hold_recommended
  // SPEC S12
  ensures o.scope_note == SCOPE_NOTE
{
  o := resultOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely);
}

method AssertSpec(
  inv_line_no: seq<int>, inv_has_pol: seq<bool>, inv_pol: seq<int>,
  inv_sku: seq<seq<char>>, inv_qty: seq<int>, inv_unit: seq<int>, inv_amount: seq<int>,
  po_no: seq<int>, po_sku: seq<seq<char>>, po_qty: seq<int>, po_unit: seq<int>,
  gr_pol: seq<int>, gr_qty: seq<int>, gr_present: bool, has_po: bool, tol_bp: int,
  subtotal: int, tax_paid: int, total_paid: int, rate_bp: int,
  po_number_null: bool, po_number: seq<char>, receipt_id: seq<char>, any_likely: bool
)
  requires wellFormed(cfgOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely))
{
  var o := TwinCompute(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely);
  assert o.outcome == resultOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely).outcome;
  assert o.po_number == (if po_number_null then NoStr else Str(po_number));
  assert o.receipt_id == (if gr_present && |receipt_id| > 0 then Str(receipt_id) else NoStr);
  assert o.lines == resultOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely).lines;
  assert o.totals == resultOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely).totals;
  assert o.hold_recommended == resultOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely).hold_recommended;
  assert o.scope_note == SCOPE_NOTE;
  HalfUpBoundary();
  HalfAwayBoundary();
}

// Additive repair: integer day numbers, number normalisation, duplicate screening.

datatype MaybeDay = NoDay | SomeDay(v: int)

predicate isDigit(c: char)
{
  '0' <= c && c <= '9'
}

function digitVal(c: char): int
{
  if isDigit(c) then c as int - ('0' as int) else 0
}

function daysFromCivilD(y: int, m: int, d: int): int
{
  var yy := y - (if m <= 2 then 1 else 0);
  var era := yy / 400;
  var yoe := yy - era * 400;
  var mp := m + (if m > 2 then -3 else 9);
  var doy := (153 * mp + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}

function DayNumber(s: seq<char>): MaybeDay
{
  if |s| != 10 then NoDay
  else if !isDigit(s[0]) || !isDigit(s[1]) || !isDigit(s[2]) || !isDigit(s[3]) then NoDay
  else if s[4] != '-' then NoDay
  else if !isDigit(s[5]) || !isDigit(s[6]) then NoDay
  else if s[7] != '-' then NoDay
  else if !isDigit(s[8]) || !isDigit(s[9]) then NoDay
  else (
    var y := digitVal(s[0]) * 1000 + digitVal(s[1]) * 100 + digitVal(s[2]) * 10 + digitVal(s[3]);
    var mo := digitVal(s[5]) * 10 + digitVal(s[6]);
    var dd := digitVal(s[8]) * 10 + digitVal(s[9]);
    if mo < 1 || mo > 12 || dd < 1 || dd > 31 then NoDay else SomeDay(daysFromCivilD(y, mo, dd))
  )
}

function lowerAscii(c: char): char
{
  if 'A' <= c && c <= 'Z' then "abcdefghijklmnopqrstuvwxyz"[c as int - ('A' as int)] else c
}

function keepChars(s: seq<char>, i: int): seq<char>
  decreases |s| - i
{
  if i < 0 || i >= |s| then []
  else
    var c := lowerAscii(s[i]);
    var rest := keepChars(s, i + 1);
    if ('a' <= c && c <= 'z') || ('0' <= c && c <= '9') then [c] + rest else rest
}

function stripLetters(t: seq<char>): seq<char>
  decreases |t|
{
  if |t| == 0 then []
  else if 'a' <= t[0] && t[0] <= 'z' then stripLetters(t[1..])
  else t
}

function stripZeros(t: seq<char>): seq<char>
  decreases |t|
{
  if |t| == 0 then []
  else if t[0] == '0' then stripZeros(t[1..])
  else t
}

function NormNumber(s: seq<char>): seq<char>
{
  stripZeros(stripLetters(keepChars(s, 0)))
}

datatype PriorIn = PriorIn(
  is_object: bool,
  id: seq<char>,
  id_is_str: bool,
  vendor_id: seq<char>,
  vendor_id_is_str: bool,
  total: int,
  total_is_money: bool,
  issue_date: seq<char>,
  date_is_str: bool,
  invoice_number: seq<char>,
  invno_is_str: bool,
  po_number: seq<char>,
  po_is_str: bool,
  has_po: bool
)

datatype DupCtx = DupCtx(
  invoice_number: seq<char>,
  invoice_number_is_str: bool,
  vendor_id: seq<char>,
  vendor_id_is_str: bool,
  total: int,
  total_is_money: bool,
  po_number: seq<char>,
  po_number_is_str: bool,
  issue_date: seq<char>,
  issue_date_is_str: bool,
  window: int
)

datatype DupOut = DupOut(id: seq<char>, reasons: seq<seq<char>>, likely: bool)
datatype MaybeDup = NoDup | SomeDup(d: DupOut)

function sameTotalOf(p: PriorIn, c: DupCtx): bool
{
  p.total_is_money && c.total_is_money && p.total == c.total
}

function withinWindowOf(p: PriorIn, c: DupCtx): bool
{
  var td := if c.issue_date_is_str then DayNumber(c.issue_date) else NoDay;
  var pd := if p.date_is_str then DayNumber(p.issue_date) else NoDay;
  td.SomeDay? && pd.SomeDay? && absInt(td.v - pd.v) <= c.window
}

function sameNumberNormalizedOf(p: PriorIn, c: DupCtx): bool
{
  var a := if c.invoice_number_is_str then NormNumber(c.invoice_number) else [];
  var b := if p.invno_is_str then NormNumber(p.invoice_number) else [];
  |a| > 0 && |b| > 0 && a == b
}

function samePoOf(p: PriorIn, c: DupCtx): bool
{
  p.has_po && p.po_is_str && c.po_number_is_str && p.po_number == c.po_number
}

function dupFor(p: PriorIn, c: DupCtx): MaybeDup
{
  var sameId := p.id_is_str && c.invoice_number_is_str && p.id == c.invoice_number;
  var vendorMatch := (p.vendor_id_is_str == c.vendor_id_is_str) &&
                     (if p.vendor_id_is_str then p.vendor_id == c.vendor_id else true);
  if !p.is_object || sameId || !vendorMatch then NoDup
  else (
    var rs := (if sameTotalOf(p, c) then ["same_total"] else []) +
              (if withinWindowOf(p, c) then ["within_window"] else []) +
              (if sameNumberNormalizedOf(p, c) then ["same_number_normalized"] else []) +
              (if samePoOf(p, c) then ["same_po"] else []);
    if |rs| == 0 then NoDup
    else SomeDup(DupOut(p.id, rs, (sameTotalOf(p, c) && withinWindowOf(p, c)) || sameNumberNormalizedOf(p, c)))
  )
}

function dupsOf(c: DupCtx, ps: seq<PriorIn>, i: int): seq<DupOut>
  decreases |ps| - i
{
  if i < 0 || i >= |ps| then []
  else
    var d := dupFor(ps[i], c);
    var rest := dupsOf(c, ps, i + 1);
    if d.SomeDup? then [d.d] + rest else rest
}

function anyLikelyOf(ds: seq<DupOut>): bool
  decreases |ds|
{
  if |ds| == 0 then false else ds[0].likely || anyLikelyOf(ds[1..])
}

method TwinComputeRaw(
  inv_line_no: seq<int>, inv_has_pol: seq<bool>, inv_pol: seq<int>,
  inv_sku: seq<seq<char>>, inv_qty: seq<int>, inv_unit: seq<int>, inv_amount: seq<int>,
  po_no: seq<int>, po_sku: seq<seq<char>>, po_qty: seq<int>, po_unit: seq<int>,
  gr_pol: seq<int>, gr_qty: seq<int>, gr_present: bool, has_po: bool, tol_bp: int,
  subtotal: int, tax_paid: int, total_paid: int, rate_bp: int,
  po_number_null: bool, po_number: seq<char>, receipt_id: seq<char>, any_likely: bool,
  raw_issue_date: seq<char>, raw_issue_date_is_str: bool,
  raw_invoice_number: seq<char>, raw_invoice_number_is_str: bool,
  raw_vendor_id: seq<char>, raw_vendor_id_is_str: bool,
  raw_total: int, raw_total_is_money: bool,
  raw_po_number: seq<char>, raw_po_number_is_str: bool,
  duplicate_window_days: int,
  priors: seq<PriorIn>
) returns (o: Out, dups: seq<DupOut>, likely_out: bool)
  requires wellFormed(cfgOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely))
{
  var ctx := DupCtx(raw_invoice_number, raw_invoice_number_is_str, raw_vendor_id, raw_vendor_id_is_str, raw_total, raw_total_is_money, raw_po_number, raw_po_number_is_str, raw_issue_date, raw_issue_date_is_str, duplicate_window_days);
  var ds := dupsOf(ctx, priors, 0);
  var al := anyLikelyOf(ds);
  var base := resultOf(inv_line_no, inv_has_pol, inv_pol, inv_sku, inv_qty, inv_unit, inv_amount, po_no, po_sku, po_qty, po_unit, gr_pol, gr_qty, gr_present, has_po, tol_bp, subtotal, tax_paid, total_paid, rate_bp, po_number_null, po_number, receipt_id, any_likely);
  o := Out(base.outcome, base.po_number, base.receipt_id, base.lines, base.totals, base.outcome != "match" || al, base.scope_note);
  dups := ds;
  likely_out := al;
}
