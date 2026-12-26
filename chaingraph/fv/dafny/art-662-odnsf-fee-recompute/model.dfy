// Dafny model of compute() for art-662-odnsf-fee-recompute (output_payload).
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// All amounts are exact integers (the kernel's numbers are doubles; see the notes on rounding).

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MS = NS | S(s: seq<int>)
datatype MI = NI | I(i: int)
datatype Rej = Rej(where: seq<int>, reason: seq<int>, sup: J)
// A ledger row after normalisation; idx is its place in the input ledger.
datatype Row = Row(idx: int, id: seq<int>, pd: seq<int>, ed: seq<int>, tt: MS, amt: int, settle: bool, sdef: bool, rep: MS)
// One processed row: balances, event type, fee charged, fee type, fee amount, deduped, cap reached.
datatype Ev = Ev(row: Row, pre: int, post: int, et: MS, charged: bool, ft: MS, fee: int, dd: bool, cap: bool)
datatype Bk = Bk(pd: seq<int>, ft: seq<int>, n: int, amt: int)
datatype Df = Df(pd: seq<int>, ft: seq<int>, rn: int, ra: int, cn: int, ca: int, dif: int, agrees: bool)
datatype Out = Out(acct: seq<int>, period: seq<int>, cur: seq<int>, open: int, pol: seq<int>, pdef: bool,
  nsf: int, od: int, cap: MI, ddays: MI, xdays: MI, xfee: MI, xact: bool, nrows: int, evs: seq<Ev>, xdates: seq<seq<int>>,
  rec: seq<Bk>, total: int, coreSup: bool, core: seq<Bk>, diff: seq<Df>, verdict: seq<int>, ind: MS, rej: seq<Rej>, rat: seq<seq<int>>)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const MAXSAFE: int := 9007199254740991
const TXN_TYPES: seq<seq<int>> := [U("debit_check"), U("debit_ach"), U("debit_card_pos"), U("debit_atm"), U("credit_deposit"), U("credit_transfer"), U("fee"), U("other")]
const POLICIES: seq<seq<int>> := [U("as_supplied"), U("high_to_low_amount"), U("low_to_high_amount"), U("chronological_by_effective_date")]
const FEE_TYPES: seq<seq<int>> := [U("NSF"), U("OD"), U("EXTENDED_OD")]

// ---- JSON access ----
function Lookup(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps|
{
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else Lookup(ps[1..], key)
}
function F(x: Opt, k: string): Opt { if x.Some? && x.v.JObj? then Lookup(x.v.o, U(k)) else None }
// obj(v): the object itself, or an empty object.
function Obj(x: Opt): Opt { if x.Some? && x.v.JObj? then x else Some(JObj([])) }
function Arr(x: Opt): seq<J> { if x.Some? && x.v.JArr? then x.v.a else [] }

// ---- Text ----
predicate IsWs(c: int) {
  c == 9 || c == 10 || c == 11 || c == 12 || c == 13 || c == 32 || c == 160 || c == 5760 || (8192 <= c <= 8202) ||
  c == 8232 || c == 8233 || c == 8239 || c == 8287 || c == 12288 || c == 65279
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }
predicate NES(x: Opt) { x.Some? && x.v.JStr? && |Trim(x.v.s)| > 0 }
function Str(x: Opt, fb: seq<int>): seq<int> { if NES(x) then Trim(x.v.s) else fb }
function Upper(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => if 97 <= s[i] <= 122 then s[i] - 32 else s[i]) }
predicate IsDigit(c: int) { 48 <= c <= 57 }
predicate IsDate(x: Opt) {
  x.Some? && x.v.JStr? && |x.v.s| == 10 && x.v.s[4] == 45 && x.v.s[7] == 45 &&
  forall i :: 0 <= i < 10 && i != 4 && i != 7 ==> IsDigit(x.v.s[i])
}
predicate LexLess(a: seq<int>, b: seq<int>) decreases |a| {
  if |a| == 0 then |b| > 0 else if |b| == 0 then false else if a[0] != b[0] then a[0] < b[0] else LexLess(a[1..], b[1..])
}
function IntText(n: int): seq<int> { if n < 0 then [45] + DecStr(-n) else DecStr(n) }
function Plural(n: int): seq<int> { if n == 1 then [] else U("s") }
// display(): sign, whole units, ".", two digits.
function Disp(m: int): seq<int>
{
  var a := if m < 0 then -m else m;
  (if m < 0 then U("-") else []) + DecStr(a / 100) + U(".") + (if a % 100 < 10 then U("0") else []) + DecStr(a % 100)
}
function JoinC(xs: seq<seq<int>>): seq<int> decreases |xs| { if |xs| == 0 then [] else if |xs| == 1 then xs[0] else xs[0] + U(", ") + JoinC(xs[1..]) }
// String(v) for a JSON value (an array joins its elements with ",", null as "").
function ToS(v: J): seq<int> decreases v
{
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(r) => NumText(r)
  case JStr(s) => s
  case JArr(a) => JoinS(seq(|a|, i requires 0 <= i < |a| => if a[i] == JNull then [] else ToS(a[i])))
  case JObj(_) => U("[object Object]")
}
function JoinS(xs: seq<seq<int>>): seq<int> decreases |xs| { if |xs| == 0 then [] else if |xs| == 1 then xs[0] else xs[0] + U(",") + JoinS(xs[1..]) }
function TypeOf(v: J): seq<int> { match v case JBool(_) => U("boolean") case JNum(_) => U("number") case JStr(_) => U("string") case _ => U("object") }

// ---- Amounts ----
predicate SafeInt(v: J) { v.JNum? && v.r == v.r.Floor as real && -MAXSAFE <= v.r.Floor <= MAXSAFE }
// toSignedMinorUnits: the value and the rejection it adds, if any.
function Signed(x: Opt, w: seq<int>): (int, seq<Rej>)
{
  if x.Some? && SafeInt(x.v) then (x.v.r.Floor, [])
  else if x.None? || x.v == JNull || x.v == JStr([]) then (0, [Rej(w, U("absent"), JNull)])
  else if x.v.JNum? then (0, [Rej(w, U("not a safe integer number of minor units"), x.v)])
  else (0, [Rej(w, U("expected an integer number of minor units, got ") + TypeOf(x.v), JStr(ToS(x.v)))])
}
function NonNeg(x: Opt, w: seq<int>): (int, seq<Rej>)
{
  var p := Signed(x, w);
  if p.0 < 0 then (0, p.1 + [Rej(w, U("negative value where a non-negative fee/cap amount was expected; treated as 0"), JNum(p.0 as real))]) else p
}
function Count(x: Opt): MI { if x.Some? && SafeInt(x.v) && x.v.r >= 0.0 then I(x.v.r.Floor) else NI }
predicate Given(x: Opt) { x.Some? && x.v != JNull }

// ---- Ledger rows ----
function RowW(i: int, f: string): seq<int> { U("ledger[") + IntText(i) + U("].") + U(f) }
function NormRow(raw: J, i: int): (Row, seq<Rej>)
{
  var r := Obj(Some(raw));
  var tts := Str(F(r, "txn_type"), []);
  var tt := if tts in TXN_TYPES then S(tts) else NS;
  var rj1 := if tt.NS? then [Rej(RowW(i, "txn_type"), if tts == [] then U("absent") else U("not one of ") + JoinC(TXN_TYPES), if tts == [] then JNull else JStr(tts))] else [];
  var pdx := F(r, "post_date");
  var pd := if IsDate(pdx) then pdx.v.s else [];
  var rj2 := if !IsDate(pdx) then [Rej(RowW(i, "post_date"), U("absent or not YYYY-MM-DD; row excluded from recompute"), if pdx.None? then JNull else JStr(ToS(pdx.v)))] else [];
  var ed := if IsDate(F(r, "effective_date")) then F(r, "effective_date").v.s else pd;
  var st := F(r, "settle_negative_allowed");
  var sdef := !(st.Some? && st.v.JBool?);
  var rj3 := if sdef then [Rej(RowW(i, "settle_negative_allowed"), U("absent; defaulted to false (item returned/NSF rather than paid-overdrawn)"), JNull)] else [];
  var am := Signed(F(r, "amount"), RowW(i, "amount"));
  var rep := if NES(F(r, "representment_of")) then S(Trim(F(r, "representment_of").v.s)) else NS;
  (Row(i, Str(F(r, "txn_id"), U("TXN-") + IntText(i + 1)), pd, ed, tt, am.0, st == Some(JBool(true)), sdef, rep), rj1 + rj2 + rj3 + am.1)
}
// Rows kept (those with a post_date) and the rejections, in ledger order.
function Norm(a: seq<J>, i: nat): (seq<Row>, seq<Rej>) decreases |a| - i
{
  if i >= |a| then ([], []) else
  var h := NormRow(a[i], i);
  var t := Norm(a, i + 1);
  (if IsDate(F(Obj(Some(a[i])), "post_date")) then [h.0] + t.0 else t.0, h.1 + t.1)
}

// ---- Posting order ----
function Abs(x: int): int { if x < 0 then -x else x }
predicate Before(pol: seq<int>, a: Row, b: Row)
{
  if a.pd != b.pd then LexLess(a.pd, b.pd)
  else if pol == U("high_to_low_amount") then (if Abs(a.amt) != Abs(b.amt) then Abs(a.amt) > Abs(b.amt) else a.idx < b.idx)
  else if pol == U("low_to_high_amount") then (if Abs(a.amt) != Abs(b.amt) then Abs(a.amt) < Abs(b.amt) else a.idx < b.idx)
  else if pol == U("chronological_by_effective_date") then (if a.ed != b.ed then LexLess(a.ed, b.ed) else a.idx < b.idx)
  else a.idx < b.idx
}
function Ins(pol: seq<int>, r: Row, s: seq<Row>): seq<Row> decreases |s|
{
  if |s| == 0 then [r] else if Before(pol, r, s[0]) then [r] + s else [s[0]] + Ins(pol, r, s[1..])
}
function Sort(pol: seq<int>, s: seq<Row>): seq<Row> decreases |s|
{
  if |s| == 0 then [] else Ins(pol, s[0], Sort(pol, s[1..]))
}

// ---- Dates as V8's Date.parse reads them (month 1 to 12, day 1 to 31, a day past month end rolls over) ----
function DaysFromCivil(y0: int, m: int, d: int): int
{
  var y := if m <= 2 then y0 - 1 else y0;
  var era := (if y >= 0 then y else y - 399) / 400;
  var yoe := y - era * 400;
  var mp := (m + 9) % 12;
  var doy := (153 * mp + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}
function D2(s: seq<int>, i: int): int requires 0 <= i && i + 1 < |s| { (s[i] - 48) * 10 + (s[i + 1] - 48) }
predicate V8Ok(s: seq<int>) { |s| == 10 && 1 <= D2(s, 5) <= 12 && 1 <= D2(s, 8) <= 31 }
function DayNo(s: seq<int>): int requires |s| == 10 { DaysFromCivil(D2(s, 0) * 100 + D2(s, 2), D2(s, 5), 1) + D2(s, 8) - 1 }

// ---- The walk ----
// Fee-charged events so far on this post_date (dailyFeeCount).
function DayCount(es: seq<Ev>, pd: seq<int>): int decreases |es|
{
  if |es| == 0 then 0 else DayCount(es[..|es| - 1], pd) + (if es[|es| - 1].charged && es[|es| - 1].row.pd == pd then 1 else 0)
}
// The post_date stored for this txn_id by the last fee-charged NSF event so far (nsfFeeByTxnId).
function LastNsf(es: seq<Ev>, id: seq<int>): MS decreases |es|
{
  if |es| == 0 then NS
  else if es[|es| - 1].charged && es[|es| - 1].ft == S(U("NSF")) && es[|es| - 1].row.id == id then S(es[|es| - 1].row.pd)
  else LastNsf(es[..|es| - 1], id)
}
function Step(es: seq<Ev>, r: Row, pre: int, nsf: int, od: int, cap: MI, dd: MI): Ev
{
  if r.amt >= 0 || pre + r.amt >= 0 then Ev(r, pre, pre + r.amt, NS, false, NS, 0, false, false)
  else
    var ft := if r.settle then U("OD") else U("NSF");
    var post := if r.settle then pre + r.amt else pre;
    var capR := cap.I? && DayCount(es, r.pd) >= cap.i;
    var prior := if r.rep.S? && r.rep.s != U("__proto__") then LastNsf(es, r.rep.s) else NS;
    var dedup := !capR && !r.settle && r.rep.S? && dd.I? && prior.S? && V8Ok(r.pd) && V8Ok(prior.s) &&
      0 <= DayNo(r.pd) - DayNo(prior.s) <= dd.i;
    var ch := !capR && !dedup;
    Ev(r, pre, post, S(ft), ch, if ch then S(ft) else NS, if ch then (if r.settle then od else nsf) else 0, dedup, capR)
}
function Walk(rows: seq<Row>, es: seq<Ev>, bal: int, nsf: int, od: int, cap: MI, dd: MI): seq<Ev> decreases |rows|
{
  if |rows| == 0 then es else
  var e := Step(es, rows[0], bal, nsf, od, cap, dd);
  Walk(rows[1..], es + [e], e.post, nsf, od, cap, dd)
}

// ---- Extended-overdrawn dates ----
// Distinct post_dates in walk order with the last post-balance on each.
function Eod(es: seq<Ev>): seq<(seq<int>, int)> decreases |es|
{
  if |es| == 0 then [] else
  var t := Eod(es[..|es| - 1]);
  var e := es[|es| - 1];
  if |t| > 0 && t[|t| - 1].0 == e.row.pd then t[..|t| - 1] + [(e.row.pd, e.post)] else t + [(e.row.pd, e.post)]
}
function Streak(ds: seq<(seq<int>, int)>, k: int, n: int): seq<seq<int>> decreases |ds|
{
  if |ds| == 0 then [] else if ds[0].1 < 0 then (if k + 1 > n then [ds[0].0] else []) + Streak(ds[1..], k + 1, n) else Streak(ds[1..], 0, n)
}

// ---- Buckets keyed by post_date "|" fee type, in key order ----
function Key(pd: seq<int>, ft: seq<int>): seq<int> { pd + U("|") + ft }
function Add(bs: seq<Bk>, pd: seq<int>, ft: seq<int>, a: int): seq<Bk> decreases |bs|
{
  if |bs| == 0 then [Bk(pd, ft, 1, a)]
  else if Key(bs[0].pd, bs[0].ft) == Key(pd, ft) then [Bk(pd, ft, bs[0].n + 1, bs[0].amt + a)] + bs[1..]
  else if LexLess(Key(pd, ft), Key(bs[0].pd, bs[0].ft)) then [Bk(pd, ft, 1, a)] + bs
  else [bs[0]] + Add(bs[1..], pd, ft, a)
}
function AddEvs(bs: seq<Bk>, es: seq<Ev>): seq<Bk> decreases |es|
{
  if |es| == 0 then bs else AddEvs(if es[0].charged && es[0].ft.S? then Add(bs, es[0].row.pd, es[0].ft.s, es[0].fee) else bs, es[1..])
}
function AddDates(bs: seq<Bk>, ds: seq<seq<int>>, a: int): seq<Bk> decreases |ds|
{
  if |ds| == 0 then bs else AddDates(Add(bs, ds[0], U("EXTENDED_OD"), a), ds[1..], a)
}
function SumB(bs: seq<Bk>): int decreases |bs| { if |bs| == 0 then 0 else bs[0].amt + SumB(bs[1..]) }

// ---- Core-charged fees ----
function CoreW(i: int, f: string): seq<int> { U("core_charged_fees[") + IntText(i) + U("].") + U(f) }
function NormCore(a: seq<J>, i: nat): (seq<(seq<int>, seq<int>, int)>, seq<Rej>) decreases |a| - i
{
  if i >= |a| then ([], []) else
  var r := Obj(Some(a[i]));
  var pdx := F(r, "post_date");
  var rj1 := if !IsDate(pdx) then [Rej(CoreW(i, "post_date"), U("absent or not YYYY-MM-DD; row excluded from diff"), if pdx.None? then JNull else JStr(ToS(pdx.v)))] else [];
  var fts := Str(F(r, "fee_type"), []);
  var rj2 := if fts !in FEE_TYPES then [Rej(CoreW(i, "fee_type"), if fts == [] then U("absent") else U("not one of ") + JoinC(FEE_TYPES), if fts == [] then JNull else JStr(fts))] else [];
  var am := NonNeg(F(r, "amount_minor_units"), CoreW(i, "amount_minor_units"));
  var t := NormCore(a, i + 1);
  (if IsDate(pdx) && fts in FEE_TYPES then [(pdx.v.s, fts, am.0)] + t.0 else t.0, rj1 + rj2 + am.1 + t.1)
}
function AddCore(bs: seq<Bk>, cs: seq<(seq<int>, seq<int>, int)>): seq<Bk> decreases |cs|
{
  if |cs| == 0 then bs else AddCore(Add(bs, cs[0].0, cs[0].1, cs[0].2), cs[1..])
}
// Merge of the two key-ordered bucket lists, by key.
function Merge(a: seq<Bk>, b: seq<Bk>): seq<Df> decreases |a| + |b|
{
  if |a| == 0 && |b| == 0 then []
  else if |b| == 0 || (|a| > 0 && LexLess(Key(a[0].pd, a[0].ft), Key(b[0].pd, b[0].ft))) then
    [Df(a[0].pd, a[0].ft, a[0].n, a[0].amt, 0, 0, a[0].amt, a[0].amt == 0 && a[0].n == 0)] + Merge(a[1..], b)
  else if |a| == 0 || LexLess(Key(b[0].pd, b[0].ft), Key(a[0].pd, a[0].ft)) then
    [Df(b[0].pd, b[0].ft, 0, 0, b[0].n, b[0].amt, -b[0].amt, b[0].amt == 0 && b[0].n == 0)] + Merge(a, b[1..])
  else [Df(a[0].pd, a[0].ft, a[0].n, a[0].amt, b[0].n, b[0].amt, a[0].amt - b[0].amt, a[0].amt == b[0].amt && a[0].n == b[0].n)] + Merge(a[1..], b[1..])
}
function NDis(ds: seq<Df>): int decreases |ds| { if |ds| == 0 then 0 else (if ds[0].agrees then 0 else 1) + NDis(ds[1..]) }
function CountE(es: seq<Ev>, k: int): int decreases |es|
{
  if |es| == 0 then 0 else
  (if (k == 0 && es[0].charged && es[0].ft == S(U("OD"))) || (k == 1 && es[0].charged && es[0].ft == S(U("NSF"))) || (k == 2 && es[0].cap) || (k == 3 && es[0].dd) then 1 else 0) + CountE(es[1..], k)
}

const MINOR_EXP: int := 2
const DETAIL_AGREE: seq<int> := U("The independently recomputed fee total for this date and fee type equals the core-charged figure supplied.")
const DETAIL_DIVERGE: seq<int> := U("The independently recomputed fee total for this date and fee type diverges from the core-charged figure supplied.")
const IND1: seq<int> := U("No usable ledger rows were supplied, so no fee events could be recomputed.")
const IND2: seq<int> := U("The fee schedule did not declare both nsf_fee_minor_units and od_fee_minor_units, so recomputed fee amounts cannot be established.")
const IND3: seq<int> := U("No core-charged fees were supplied, so the recomputed fee events have nothing to compare against.")
const LAST: seq<int> := U("This tool independently recomputes and receipts fee arithmetic given the caller's own declared posting-order policy and fee schedule. It is not a core alternative, does not audit or find bugs in any vendor's system, and makes no claim of endorsement by or determination of legality about any core platform or posting-order policy.")

function Rationale(acct: seq<int>, period: seq<int>, cur: seq<int>, open: int, pol: seq<int>, pdef: bool, es: seq<Ev>, cap: MI, dd: MI,
  xact: bool, xn: int, xdays: MI, total: int, nb: int, verdict: seq<int>, ind: seq<int>, nd: int, ndis: int, nrej: int): seq<seq<int>>
{
  var odc := CountE(es, 0); var nsc := CountE(es, 1); var cc := CountE(es, 2); var dc := CountE(es, 3);
  [U("OD/NSF fee events recomputed for account ") + acct + U(", period ") + period + U(", opening balance ") + Disp(open) + U(" ") + cur + U("."),
   U("Same-post_date items were re-sequenced per the declared posting_order_policy \"") + pol + U("\"") + (if pdef then U(" (defaulted -- none was validly declared)") else []) + U(". Posting order is a caller-declared input; this kernel infers no default beyond as_supplied and makes no claim about the policy's permissibility."),
   IntText(odc) + U(" item") + Plural(odc) + U(" were paid into a negative balance (OD) and ") + IntText(nsc) + U(" item") + Plural(nsc) + U(" were returned unpaid (NSF), each per its own settle_negative_allowed declaration.")]
  + (if cc > 0 then [IntText(cc) + U(" otherwise fee-eligible event") + Plural(cc) + U(" were not fee-charged because the declared daily_fee_cap_count of ") + (if cap.I? then IntText(cap.i) else U("null")) + U(" had already been reached that day.")] else [])
  + (if dc > 0 then [IntText(dc) + U(" representment") + Plural(dc) + U(" were not fee-charged under the declared ") + (if dd.I? then IntText(dd.i) else U("null")) + U("-day representment-dedup rule.")] else [])
  + [if xact then IntText(xn) + U(" extended-overdrawn fee") + Plural(xn) + U(" were charged under the declared ") + (if xdays.I? then IntText(xdays.i) else U("null")) + U("-day threshold, counted over consecutive ledger post_dates with a negative end-of-day balance (a ledger-date proxy, not true calendar days -- see not_proven).")
     else U("No extended-overdrawn fee tier was declared (both extended_overdrawn_days and extended_overdrawn_fee_minor_units are required to activate it), so none was modelled."),
     U("Total recomputed fees for the period: ") + Disp(total) + U(" ") + cur + U(" across ") + IntText(nb) + U(" date/fee-type bucket") + Plural(nb) + U("."),
     if verdict == U("INDETERMINATE") then U("Verdict is INDETERMINATE: ") + ind
     else if verdict == U("MATCHES") then U("The independently recomputed fee totals agree with the core-charged figures on every one of the ") + IntText(nd) + U(" date/fee-type bucket") + Plural(nd) + U(" compared. The recomputed side was derived here from the ledger and fee schedule, not lifted from the core-charged figures.")
     else U("The independently recomputed fee totals diverge from the core-charged figures on ") + IntText(ndis) + U(" of ") + IntText(nd) + U(" date/fee-type bucket") + Plural(nd) + U(". Each divergence is listed with both figures. A divergence is an arithmetic finding about the ledger, fee schedule, and figures supplied here -- not a determination that any fee was charged incorrectly or impermissibly.")]
  + (if nrej > 0 then [IntText(nrej) + U(" supplied value") + (if nrej == 1 then U(" was") else U("s were")) + U(" not usable and ") + (if nrej == 1 then U("was") else U("were")) + U(" treated as zero, defaulted, or excluded. Each one is named in rejected_inputs rather than silently dropped.")] else [])
  + [LAST]
}

function Falsy(x: Opt): bool { x.None? || x.v == JNull || x.v == JBool(false) || x.v == JNum(0.0) || x.v == JStr([]) }

opaque function Compute(pp0: Opt): Out
{
  var pp := if Falsy(pp0) then Some(JObj([])) else pp0;
  var acct := Str(F(pp, "account_token"), U("UNSTATED"));
  var period := Str(F(pp, "period_label"), U("UNSTATED"));
  var cur := if NES(F(pp, "currency")) then Upper(Trim(F(pp, "currency").v.s)) else U("USD");
  var ob := Signed(F(pp, "opening_balance_minor_units"), U("opening_balance_minor_units"));
  var px := F(pp, "posting_order_policy");
  var pol := if NES(px) && Trim(px.v.s) in POLICIES then Trim(px.v.s) else U("as_supplied");
  var pdef := !(NES(px) && Trim(px.v.s) in POLICIES);
  var rjp := if NES(px) && pdef then [Rej(U("posting_order_policy"), U("not one of ") + JoinC(POLICIES) + U("; defaulted to as_supplied"), px.v)] else [];
  var fs := Obj(F(pp, "fee_schedule"));
  var nsfS := Given(F(fs, "nsf_fee_minor_units"));
  var odS := Given(F(fs, "od_fee_minor_units"));
  var nsf := if nsfS then NonNeg(F(fs, "nsf_fee_minor_units"), U("fee_schedule.nsf_fee_minor_units")) else (0, []);
  var od := if odS then NonNeg(F(fs, "od_fee_minor_units"), U("fee_schedule.od_fee_minor_units")) else (0, []);
  var cap := Count(F(fs, "daily_fee_cap_count"));
  var dd := Count(F(fs, "representment_dedup_days"));
  var xd := Count(F(fs, "extended_overdrawn_days"));
  var xfp := if Given(F(fs, "extended_overdrawn_fee_minor_units")) then NonNeg(F(fs, "extended_overdrawn_fee_minor_units"), U("fee_schedule.extended_overdrawn_fee_minor_units")) else (0, []);
  var xf := if Given(F(fs, "extended_overdrawn_fee_minor_units")) then I(xfp.0) else NI;
  var xact := xd.I? && xf.I?;
  var lg := Norm(Arr(F(pp, "ledger")), 0);
  var es := Walk(Sort(pol, lg.0), [], ob.0, nsf.0, od.0, cap, dd);
  var xdates := if xact then Streak(Eod(es), 0, xd.i) else [];
  var rec := AddDates(AddEvs([], es), xdates, xfp.0);
  var total := SumB(rec);
  var cf := Arr(F(pp, "core_charged_fees"));
  var nc := NormCore(cf, 0);
  var core := AddCore([], nc.0);
  var coreSup := |cf| > 0;
  var diff := if coreSup then Merge(rec, core) else [];
  var verdict := if |lg.0| == 0 || !nsfS || !odS || !coreSup then U("INDETERMINATE") else if NDis(diff) == 0 then U("MATCHES") else U("DIVERGES");
  var ind := if |lg.0| == 0 then S(IND1) else if !nsfS || !odS then S(IND2) else if !coreSup then S(IND3) else NS;
  var rej := ob.1 + rjp + nsf.1 + od.1 + xfp.1 + lg.1 + nc.1;
  var rat := Rationale(acct, period, cur, ob.0, pol, pdef, es, cap, dd, xact, |xdates|, xd, total, |rec|, verdict, if ind.S? then ind.s else [], |diff|, NDis(diff), |rej|);
  Out(acct, period, cur, ob.0, pol, pdef, nsf.0, od.0, cap, dd, xd, xf, xact, |lg.0|, es, xdates, rec, total, coreSup, core, diff, verdict, ind, rej, rat)
}

// ==== Shared library: number text, JSON text, canonical form, UTF-8 ====
// Number::toString for a finite double x given exactly: the shortest decimal that rounds back to x (closest, then even),
// written as JavaScript writes it (plain up to 21 digits, "0.000001" down to 1e-6, else exponent form).
function Pw(b: real, n: nat): real decreases n
{
  if n == 0 then 1.0 else if n % 2 == 0 then (var h := Pw(b, n / 2); h * h) else b * Pw(b, n - 1)
}
function Inv(x: real): real
{
  if x == 0.0 then 0.0 else 1.0 / x
}
function PB(b: real, e: int): real
{
  if e >= 0 then Pw(b, e) else Inv(Pw(b, -e))
}
function BS(x: real, b: real, lo: int, hi: int): int decreases hi - lo
{
  if hi - lo <= 1 then lo else (var m := (lo + hi) / 2; if PB(b, m) <= x then BS(x, b, m, hi) else BS(x, b, lo, m))
}
function DecStr(n: nat): seq<int> ensures |DecStr(n)| >= 1 decreases n
{
  if n < 10 then [48 + n] else DecStr(n / 10) + [48 + n % 10]
}
function Zeros(n: int): seq<int>
{
  seq(if n > 0 then n else 0, _ => 48)
}
predicate InI(v: real, lo: real, hi: real, even: bool)
{
  (lo < v && v < hi) || (even && (v == lo || v == hi))
}
function Shortest(x: real, lo: real, hi: real, even: bool, t: int, k: nat): (int, int) decreases 18 - k
{
  if k >= 18 then (0, 0)
  else
    var step := PB(10.0, t + 1 - k);
    var sl := (x * Inv(step)).Floor;
    var vlo := sl as real * step;
    var vhi := (sl + 1) as real * step;
    var inLo := InI(vlo, lo, hi, even);
    var inHi := InI(vhi, lo, hi, even);
    if !inLo && !inHi then Shortest(x, lo, hi, even, t, k + 1)
    else if inHi && (!inLo || vhi - x < x - vlo || (vhi - x == x - vlo && (sl + 1) % 2 == 0)) then
      (if (sl + 1) as real == Pw(10.0, k) then (1, t + 2) else (sl + 1, t + 1))
    else (sl, t + 1)
}
function Format(ds: seq<int>, n: int): seq<int> requires |ds| >= 1 ensures |Format(ds, n)| >= 1
{
  var k := |ds|;
  if k <= n <= 21 then ds + Zeros(n - k)
  else if 0 < n <= 21 then ds[..n] + [46] + ds[n..]
  else if -6 < n <= 0 then [48, 46] + Zeros(-n) + ds
  else
    var e := n - 1;
    var es := (if e >= 0 then [43] else [45]) + DecStr(if e >= 0 then e else -e);
    if k <= 1 then ds + [101] + es else ds[..1] + [46] + ds[1..] + [101] + es
}
function NumPos(x: real): seq<int> requires x > 0.0
{
  var e2 := BS(x, 2.0, -1100, 1100);
  var q := if e2 - 52 > -1074 then e2 - 52 else -1074;
  var ulp := PB(2.0, q);
  var lowgap := if x == PB(2.0, e2) && e2 > -1022 then ulp / 2.0 else ulp;
  var even := (x * Inv(ulp)).Floor % 2 == 0;
  var t := BS(x, 10.0, -400, 400);
  var sn := Shortest(x, x - lowgap / 2.0, x + ulp / 2.0, even, t, 1);
  Format(DecStr(if sn.0 >= 0 then sn.0 else 0), sn.1)
}
opaque function NumText(r: real): seq<int> ensures |NumText(r)| >= 1
{
  if r == 0.0 then [48] else if r < 0.0 then [45] + NumPos(-r) else NumPos(r)
}


// ---- Fixed texts of output_payload ----
const C_CITATIONS: J := JObj([(U("reg_dd_fee_disclosure"), JObj([(U("source"), JStr(U("Truth in Savings Act / Regulation DD, 12 CFR Part 1030"))), (U("detail"), JStr(U("Requires disclosure of fees that may be imposed on an account, including overdraft and NSF fee amounts. Re-verify against primary text before relying on it (research findings, not facts).")))])), (U("reg_e_authorization_hold"), JObj([(U("source"), JStr(U("Regulation E, 12 CFR Part 1005"))), (U("detail"), JStr(U("Governs authorization-hold and electronic-transfer dispute-resolution treatment referenced by the APSN (authorize-positive-settle-negative) fee pattern this kernel recomputes given a declared posting policy -- cited for the authorization-hold concept, not as a determination of any institution's compliance.")))]))])
const C_NOT_PROVEN: J := JArr([JObj([(U("item"), JStr(U("Not a legality determination"))), (U("detail"), JStr(U("This kernel recomputes fee arithmetic given a caller-declared posting-order policy and fee schedule. It makes no claim about whether that policy or schedule is lawful, disclosed correctly, or matches the account agreement.")))]), JObj([(U("item"), JStr(U("Extended-overdrawn day counting is ledger-date-based, not calendar-based"))), (U("detail"), JStr(U("The extended-overdrawn streak counts consecutive DISTINCT post_date values present in the supplied ledger, not true consecutive calendar days. A ledger with gaps (no transactions on some calendar days) will undercount calendar days negative.")))]), JObj([(U("item"), JStr(U("Diff aggregation is by (post_date, fee_type), not by individual transaction"))), (U("detail"), JStr(U("core_charged_fees is compared against recomputed fees aggregated per day and fee type, not matched one-to-one against a specific triggering item, unless the caller-supplied txn_id happens to align.")))]), JObj([(U("item"), JStr(U("No per-core export adapter"))), (U("detail"), JStr(U("This kernel consumes only the Sec0 generic ledger CSV shape. It does not read any core's native export format (Episys, SilverLake, DNA, Premier, or otherwise) and makes no claim about those formats.")))]), JObj([(U("item"), JStr(U("Input accuracy"))), (U("detail"), JStr(U("The posted ledger, fee schedule, and core-charged fees are caller-supplied and asserted, not independently verified against source records.")))])])
const C_COMPARISON_BASIS: seq<int> := U("The recomputed side of every comparison is derived here from the posted ledger, the declared opening balance, and the declared fee schedule, aggregated by post_date and fee type. It is not read from the core-charged figures. A comparison is only meaningful because the two sides have independent provenance.")
const C_FENCE: seq<int> := U("This is an independent recompute and receipt, not a core alternative, not a vendor audit, and not an endorsement claim by any core vendor or platform. Posting order and the fee schedule are caller-declared inputs, never chosen or inferred. A divergence is an arithmetic finding, never a determination that a fee was charged incorrectly or impermissibly, or is owed back -- interpretation belongs to the caller.")
const C_NOTE: seq<int> := U("Deterministic OD/NSF fee-event recomputation for one stated period. Single-run and stateless: it holds no records, runs on no schedule, and retains nothing. It performs no core posting integration of any kind (batch, caller-pasted export only).")

// ==== Specification helpers: separate copies of the kernel's formulas, proved equal to the model's functions ====
function SpDisp(m: int): seq<int>
{
  var a := if m < 0 then -m else m;
  (if m < 0 then U("-") else []) + DecStr(a / 100) + U(".") + (if a % 100 < 10 then U("0") else []) + DecStr(a % 100)
}
function SpSigned(x: Opt, w: seq<int>): (int, seq<Rej>)
{
  if x.Some? && SafeInt(x.v) then (x.v.r.Floor, [])
  else if x.None? || x.v == JNull || x.v == JStr([]) then (0, [Rej(w, U("absent"), JNull)])
  else if x.v.JNum? then (0, [Rej(w, U("not a safe integer number of minor units"), x.v)])
  else (0, [Rej(w, U("expected an integer number of minor units, got ") + TypeOf(x.v), JStr(ToS(x.v)))])
}
function SpNonNeg(x: Opt, w: seq<int>): (int, seq<Rej>)
{
  var p := SpSigned(x, w);
  if p.0 < 0 then (0, p.1 + [Rej(w, U("negative value where a non-negative fee/cap amount was expected; treated as 0"), JNum(p.0 as real))]) else p
}
function SpRowW(i: int, f: string): seq<int> { U("ledger[") + IntText(i) + U("].") + U(f) }
function SpNormRow(raw: J, i: int): (Row, seq<Rej>)
{
  var r := Obj(Some(raw));
  var tts := Str(F(r, "txn_type"), []);
  var tt := if tts in TXN_TYPES then S(tts) else NS;
  var rj1 := if tt.NS? then [Rej(SpRowW(i, "txn_type"), if tts == [] then U("absent") else U("not one of ") + JoinC(TXN_TYPES), if tts == [] then JNull else JStr(tts))] else [];
  var pdx := F(r, "post_date");
  var pd := if IsDate(pdx) then pdx.v.s else [];
  var rj2 := if !IsDate(pdx) then [Rej(SpRowW(i, "post_date"), U("absent or not YYYY-MM-DD; row excluded from recompute"), if pdx.None? then JNull else JStr(ToS(pdx.v)))] else [];
  var ed := if IsDate(F(r, "effective_date")) then F(r, "effective_date").v.s else pd;
  var st := F(r, "settle_negative_allowed");
  var sdef := !(st.Some? && st.v.JBool?);
  var rj3 := if sdef then [Rej(SpRowW(i, "settle_negative_allowed"), U("absent; defaulted to false (item returned/NSF rather than paid-overdrawn)"), JNull)] else [];
  var am := SpSigned(F(r, "amount"), SpRowW(i, "amount"));
  var rep := if NES(F(r, "representment_of")) then S(Trim(F(r, "representment_of").v.s)) else NS;
  (Row(i, Str(F(r, "txn_id"), U("TXN-") + IntText(i + 1)), pd, ed, tt, am.0, st == Some(JBool(true)), sdef, rep), rj1 + rj2 + rj3 + am.1)
}
function SpNorm(a: seq<J>, i: nat): (seq<Row>, seq<Rej>) decreases |a| - i
{
  if i >= |a| then ([], []) else
  var h := SpNormRow(a[i], i);
  var t := SpNorm(a, i + 1);
  (if IsDate(F(Obj(Some(a[i])), "post_date")) then [h.0] + t.0 else t.0, h.1 + t.1)
}
predicate SpBefore(pol: seq<int>, a: Row, b: Row)
{
  if a.pd != b.pd then LexLess(a.pd, b.pd)
  else if pol == U("high_to_low_amount") then (if Abs(a.amt) != Abs(b.amt) then Abs(a.amt) > Abs(b.amt) else a.idx < b.idx)
  else if pol == U("low_to_high_amount") then (if Abs(a.amt) != Abs(b.amt) then Abs(a.amt) < Abs(b.amt) else a.idx < b.idx)
  else if pol == U("chronological_by_effective_date") then (if a.ed != b.ed then LexLess(a.ed, b.ed) else a.idx < b.idx)
  else a.idx < b.idx
}
function SpIns(pol: seq<int>, r: Row, s: seq<Row>): seq<Row> decreases |s|
{
  if |s| == 0 then [r] else if SpBefore(pol, r, s[0]) then [r] + s else [s[0]] + SpIns(pol, r, s[1..])
}
function SpSort(pol: seq<int>, s: seq<Row>): seq<Row> decreases |s|
{
  if |s| == 0 then [] else SpIns(pol, s[0], SpSort(pol, s[1..]))
}
function SpDaysFromCivil(y0: int, m: int, d: int): int
{
  var y := if m <= 2 then y0 - 1 else y0;
  var era := (if y >= 0 then y else y - 399) / 400;
  var yoe := y - era * 400;
  var mp := (m + 9) % 12;
  var doy := (153 * mp + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}
predicate SpV8Ok(s: seq<int>) { |s| == 10 && 1 <= D2(s, 5) <= 12 && 1 <= D2(s, 8) <= 31 }
function SpDayNo(s: seq<int>): int requires |s| == 10 { SpDaysFromCivil(D2(s, 0) * 100 + D2(s, 2), D2(s, 5), 1) + D2(s, 8) - 1 }
function SpDayCount(es: seq<Ev>, pd: seq<int>): int decreases |es|
{
  if |es| == 0 then 0 else SpDayCount(es[..|es| - 1], pd) + (if es[|es| - 1].charged && es[|es| - 1].row.pd == pd then 1 else 0)
}
function SpLastNsf(es: seq<Ev>, id: seq<int>): MS decreases |es|
{
  if |es| == 0 then NS
  else if es[|es| - 1].charged && es[|es| - 1].ft == S(U("NSF")) && es[|es| - 1].row.id == id then S(es[|es| - 1].row.pd)
  else SpLastNsf(es[..|es| - 1], id)
}
function SpStep(es: seq<Ev>, r: Row, pre: int, nsf: int, od: int, cap: MI, dd: MI): Ev
{
  if r.amt >= 0 || pre + r.amt >= 0 then Ev(r, pre, pre + r.amt, NS, false, NS, 0, false, false)
  else
    var ft := if r.settle then U("OD") else U("NSF");
    var post := if r.settle then pre + r.amt else pre;
    var capR := cap.I? && SpDayCount(es, r.pd) >= cap.i;
    var prior := if r.rep.S? && r.rep.s != U("__proto__") then SpLastNsf(es, r.rep.s) else NS;
    var dedup := !capR && !r.settle && r.rep.S? && dd.I? && prior.S? && SpV8Ok(r.pd) && SpV8Ok(prior.s) &&
      0 <= SpDayNo(r.pd) - SpDayNo(prior.s) <= dd.i;
    var ch := !capR && !dedup;
    Ev(r, pre, post, S(ft), ch, if ch then S(ft) else NS, if ch then (if r.settle then od else nsf) else 0, dedup, capR)
}
function SpWalk(rows: seq<Row>, es: seq<Ev>, bal: int, nsf: int, od: int, cap: MI, dd: MI): seq<Ev> decreases |rows|
{
  if |rows| == 0 then es else
  var e := SpStep(es, rows[0], bal, nsf, od, cap, dd);
  SpWalk(rows[1..], es + [e], e.post, nsf, od, cap, dd)
}
function SpEod(es: seq<Ev>): seq<(seq<int>, int)> decreases |es|
{
  if |es| == 0 then [] else
  var t := SpEod(es[..|es| - 1]);
  var e := es[|es| - 1];
  if |t| > 0 && t[|t| - 1].0 == e.row.pd then t[..|t| - 1] + [(e.row.pd, e.post)] else t + [(e.row.pd, e.post)]
}
function SpStreak(ds: seq<(seq<int>, int)>, k: int, n: int): seq<seq<int>> decreases |ds|
{
  if |ds| == 0 then [] else if ds[0].1 < 0 then (if k + 1 > n then [ds[0].0] else []) + SpStreak(ds[1..], k + 1, n) else SpStreak(ds[1..], 0, n)
}
function SpAdd(bs: seq<Bk>, pd: seq<int>, ft: seq<int>, a: int): seq<Bk> decreases |bs|
{
  if |bs| == 0 then [Bk(pd, ft, 1, a)]
  else if Key(bs[0].pd, bs[0].ft) == Key(pd, ft) then [Bk(pd, ft, bs[0].n + 1, bs[0].amt + a)] + bs[1..]
  else if LexLess(Key(pd, ft), Key(bs[0].pd, bs[0].ft)) then [Bk(pd, ft, 1, a)] + bs
  else [bs[0]] + SpAdd(bs[1..], pd, ft, a)
}
function SpAddEvs(bs: seq<Bk>, es: seq<Ev>): seq<Bk> decreases |es|
{
  if |es| == 0 then bs else SpAddEvs(if es[0].charged && es[0].ft.S? then SpAdd(bs, es[0].row.pd, es[0].ft.s, es[0].fee) else bs, es[1..])
}
function SpAddDates(bs: seq<Bk>, ds: seq<seq<int>>, a: int): seq<Bk> decreases |ds|
{
  if |ds| == 0 then bs else SpAddDates(SpAdd(bs, ds[0], U("EXTENDED_OD"), a), ds[1..], a)
}
function SpSumB(bs: seq<Bk>): int decreases |bs| { if |bs| == 0 then 0 else bs[0].amt + SpSumB(bs[1..]) }
function SpCoreW(i: int, f: string): seq<int> { U("core_charged_fees[") + IntText(i) + U("].") + U(f) }
function SpNormCore(a: seq<J>, i: nat): (seq<(seq<int>, seq<int>, int)>, seq<Rej>) decreases |a| - i
{
  if i >= |a| then ([], []) else
  var r := Obj(Some(a[i]));
  var pdx := F(r, "post_date");
  var rj1 := if !IsDate(pdx) then [Rej(SpCoreW(i, "post_date"), U("absent or not YYYY-MM-DD; row excluded from diff"), if pdx.None? then JNull else JStr(ToS(pdx.v)))] else [];
  var fts := Str(F(r, "fee_type"), []);
  var rj2 := if fts !in FEE_TYPES then [Rej(SpCoreW(i, "fee_type"), if fts == [] then U("absent") else U("not one of ") + JoinC(FEE_TYPES), if fts == [] then JNull else JStr(fts))] else [];
  var am := SpNonNeg(F(r, "amount_minor_units"), SpCoreW(i, "amount_minor_units"));
  var t := SpNormCore(a, i + 1);
  (if IsDate(pdx) && fts in FEE_TYPES then [(pdx.v.s, fts, am.0)] + t.0 else t.0, rj1 + rj2 + am.1 + t.1)
}
function SpAddCore(bs: seq<Bk>, cs: seq<(seq<int>, seq<int>, int)>): seq<Bk> decreases |cs|
{
  if |cs| == 0 then bs else SpAddCore(SpAdd(bs, cs[0].0, cs[0].1, cs[0].2), cs[1..])
}
function SpMerge(a: seq<Bk>, b: seq<Bk>): seq<Df> decreases |a| + |b|
{
  if |a| == 0 && |b| == 0 then []
  else if |b| == 0 || (|a| > 0 && LexLess(Key(a[0].pd, a[0].ft), Key(b[0].pd, b[0].ft))) then
    [Df(a[0].pd, a[0].ft, a[0].n, a[0].amt, 0, 0, a[0].amt, a[0].amt == 0 && a[0].n == 0)] + SpMerge(a[1..], b)
  else if |a| == 0 || LexLess(Key(b[0].pd, b[0].ft), Key(a[0].pd, a[0].ft)) then
    [Df(b[0].pd, b[0].ft, 0, 0, b[0].n, b[0].amt, -b[0].amt, b[0].amt == 0 && b[0].n == 0)] + SpMerge(a, b[1..])
  else [Df(a[0].pd, a[0].ft, a[0].n, a[0].amt, b[0].n, b[0].amt, a[0].amt - b[0].amt, a[0].amt == b[0].amt && a[0].n == b[0].n)] + SpMerge(a[1..], b[1..])
}
function SpCountE(es: seq<Ev>, k: int): int decreases |es|
{
  if |es| == 0 then 0 else
  (if (k == 0 && es[0].charged && es[0].ft == S(U("OD"))) || (k == 1 && es[0].charged && es[0].ft == S(U("NSF"))) || (k == 2 && es[0].cap) || (k == 3 && es[0].dd) then 1 else 0) + SpCountE(es[1..], k)
}
function SpRationale(acct: seq<int>, period: seq<int>, cur: seq<int>, open: int, pol: seq<int>, pdef: bool, es: seq<Ev>, cap: MI, dd: MI,
  xact: bool, xn: int, xdays: MI, total: int, nb: int, verdict: seq<int>, ind: seq<int>, nd: int, ndis: int, nrej: int): seq<seq<int>>
{
  var odc := SpCountE(es, 0); var nsc := SpCountE(es, 1); var cc := SpCountE(es, 2); var dc := SpCountE(es, 3);
  [U("OD/NSF fee events recomputed for account ") + acct + U(", period ") + period + U(", opening balance ") + SpDisp(open) + U(" ") + cur + U("."),
   U("Same-post_date items were re-sequenced per the declared posting_order_policy \"") + pol + U("\"") + (if pdef then U(" (defaulted -- none was validly declared)") else []) + U(". Posting order is a caller-declared input; this kernel infers no default beyond as_supplied and makes no claim about the policy's permissibility."),
   IntText(odc) + U(" item") + Plural(odc) + U(" were paid into a negative balance (OD) and ") + IntText(nsc) + U(" item") + Plural(nsc) + U(" were returned unpaid (NSF), each per its own settle_negative_allowed declaration.")]
  + (if cc > 0 then [IntText(cc) + U(" otherwise fee-eligible event") + Plural(cc) + U(" were not fee-charged because the declared daily_fee_cap_count of ") + (if cap.I? then IntText(cap.i) else U("null")) + U(" had already been reached that day.")] else [])
  + (if dc > 0 then [IntText(dc) + U(" representment") + Plural(dc) + U(" were not fee-charged under the declared ") + (if dd.I? then IntText(dd.i) else U("null")) + U("-day representment-dedup rule.")] else [])
  + [if xact then IntText(xn) + U(" extended-overdrawn fee") + Plural(xn) + U(" were charged under the declared ") + (if xdays.I? then IntText(xdays.i) else U("null")) + U("-day threshold, counted over consecutive ledger post_dates with a negative end-of-day balance (a ledger-date proxy, not true calendar days -- see not_proven).")
     else U("No extended-overdrawn fee tier was declared (both extended_overdrawn_days and extended_overdrawn_fee_minor_units are required to activate it), so none was modelled."),
     U("Total recomputed fees for the period: ") + SpDisp(total) + U(" ") + cur + U(" across ") + IntText(nb) + U(" date/fee-type bucket") + Plural(nb) + U("."),
     if verdict == U("INDETERMINATE") then U("Verdict is INDETERMINATE: ") + ind
     else if verdict == U("MATCHES") then U("The independently recomputed fee totals agree with the core-charged figures on every one of the ") + IntText(nd) + U(" date/fee-type bucket") + Plural(nd) + U(" compared. The recomputed side was derived here from the ledger and fee schedule, not lifted from the core-charged figures.")
     else U("The independently recomputed fee totals diverge from the core-charged figures on ") + IntText(ndis) + U(" of ") + IntText(nd) + U(" date/fee-type bucket") + Plural(nd) + U(". Each divergence is listed with both figures. A divergence is an arithmetic finding about the ledger, fee schedule, and figures supplied here -- not a determination that any fee was charged incorrectly or impermissibly.")]
  + (if nrej > 0 then [IntText(nrej) + U(" supplied value") + (if nrej == 1 then U(" was") else U("s were")) + U(" not usable and ") + (if nrej == 1 then U("was") else U("were")) + U(" treated as zero, defaulted, or excluded. Each one is named in rejected_inputs rather than silently dropped.")] else [])
  + [LAST]
}
function SpCount(x: Opt): MI { if x.Some? && SafeInt(x.v) && x.v.r >= 0.0 then I(x.v.r.Floor) else NI }
function SpNDis(ds: seq<Df>): int decreases |ds| { if |ds| == 0 then 0 else (if ds[0].agrees then 0 else 1) + SpNDis(ds[1..]) }
// fee amounts: a safe non-negative integer, else 0
function SpFeeAmt(x: Opt): int { if x.Some? && SafeInt(x.v) && x.v.r >= 0.0 then x.v.r.Floor else 0 }
function Pp(pp: Opt): Opt { if Falsy(pp) then Some(JObj([])) else pp }
function FS(pp: Opt): Opt { Obj(F(Pp(pp), "fee_schedule")) }
function Led(pp: Opt): seq<J> { Arr(F(Pp(pp), "ledger")) }
function CF(pp: Opt): seq<J> { Arr(F(Pp(pp), "core_charged_fees")) }
predicate PolOk(pp: Opt) { NES(F(Pp(pp), "posting_order_policy")) && Trim(F(Pp(pp), "posting_order_policy").v.s) in POLICIES }

// ==== Lemmas: each specification copy equals the model's function ====
lemma LSigned(x: Opt, w: seq<int>) ensures SpSigned(x, w) == Signed(x, w) { }
lemma LNonNeg(x: Opt, w: seq<int>) ensures SpNonNeg(x, w) == NonNeg(x, w) { LSigned(x, w); }
lemma LNormRow(raw: J, i: int) ensures SpNormRow(raw, i) == NormRow(raw, i) { }
lemma LNorm(a: seq<J>, i: nat) ensures SpNorm(a, i) == Norm(a, i) decreases |a| - i { if i < |a| { LNormRow(a[i], i); LNorm(a, i + 1); } }
lemma LIns(pol: seq<int>, r: Row, s: seq<Row>) ensures SpIns(pol, r, s) == Ins(pol, r, s) decreases |s| { if |s| > 0 { LIns(pol, r, s[1..]); } }
lemma LSort(pol: seq<int>, s: seq<Row>) ensures SpSort(pol, s) == Sort(pol, s) decreases |s| { if |s| > 0 { LSort(pol, s[1..]); LIns(pol, s[0], Sort(pol, s[1..])); } }
lemma LDayCount(es: seq<Ev>, pd: seq<int>) ensures SpDayCount(es, pd) == DayCount(es, pd) decreases |es| { if |es| > 0 { LDayCount(es[..|es| - 1], pd); } }
lemma LLastNsf(es: seq<Ev>, id: seq<int>) ensures SpLastNsf(es, id) == LastNsf(es, id) decreases |es| { if |es| > 0 { LLastNsf(es[..|es| - 1], id); } }
lemma LStep(es: seq<Ev>, r: Row, pre: int, nsf: int, od: int, cap: MI, dd: MI) ensures SpStep(es, r, pre, nsf, od, cap, dd) == Step(es, r, pre, nsf, od, cap, dd)
{
  LDayCount(es, r.pd);
  if r.rep.S? { LLastNsf(es, r.rep.s); }
}
lemma LWalk(rows: seq<Row>, es: seq<Ev>, bal: int, nsf: int, od: int, cap: MI, dd: MI) ensures SpWalk(rows, es, bal, nsf, od, cap, dd) == Walk(rows, es, bal, nsf, od, cap, dd) decreases |rows|
{
  if |rows| > 0 {
    LStep(es, rows[0], bal, nsf, od, cap, dd);
    var e := Step(es, rows[0], bal, nsf, od, cap, dd);
    LWalk(rows[1..], es + [e], e.post, nsf, od, cap, dd);
  }
}
lemma LEod(es: seq<Ev>) ensures SpEod(es) == Eod(es) decreases |es| { if |es| > 0 { LEod(es[..|es| - 1]); } }
lemma LStreak(ds: seq<(seq<int>, int)>, k: int, n: int) ensures SpStreak(ds, k, n) == Streak(ds, k, n) decreases |ds| { if |ds| > 0 { LStreak(ds[1..], k + 1, n); LStreak(ds[1..], 0, n); } }
lemma LAdd(bs: seq<Bk>, pd: seq<int>, ft: seq<int>, a: int) ensures SpAdd(bs, pd, ft, a) == Add(bs, pd, ft, a) decreases |bs| { if |bs| > 0 { LAdd(bs[1..], pd, ft, a); } }
lemma LAddEvs(bs: seq<Bk>, es: seq<Ev>) ensures SpAddEvs(bs, es) == AddEvs(bs, es) decreases |es|
{
  if |es| > 0 {
    if es[0].charged && es[0].ft.S? { LAdd(bs, es[0].row.pd, es[0].ft.s, es[0].fee); }
    LAddEvs(if es[0].charged && es[0].ft.S? then Add(bs, es[0].row.pd, es[0].ft.s, es[0].fee) else bs, es[1..]);
  }
}
lemma LAddDates(bs: seq<Bk>, ds: seq<seq<int>>, a: int) ensures SpAddDates(bs, ds, a) == AddDates(bs, ds, a) decreases |ds|
{
  if |ds| > 0 { LAdd(bs, ds[0], U("EXTENDED_OD"), a); LAddDates(Add(bs, ds[0], U("EXTENDED_OD"), a), ds[1..], a); }
}
lemma LSumB(bs: seq<Bk>) ensures SpSumB(bs) == SumB(bs) decreases |bs| { if |bs| > 0 { LSumB(bs[1..]); } }
lemma LNormCore(a: seq<J>, i: nat) ensures SpNormCore(a, i) == NormCore(a, i) decreases |a| - i { if i < |a| { LNormCore(a, i + 1); } }
lemma LAddCore(bs: seq<Bk>, cs: seq<(seq<int>, seq<int>, int)>) ensures SpAddCore(bs, cs) == AddCore(bs, cs) decreases |cs|
{
  if |cs| > 0 { LAdd(bs, cs[0].0, cs[0].1, cs[0].2); LAddCore(Add(bs, cs[0].0, cs[0].1, cs[0].2), cs[1..]); }
}
lemma LMerge(a: seq<Bk>, b: seq<Bk>) ensures SpMerge(a, b) == Merge(a, b) decreases |a| + |b|
{
  if |a| == 0 && |b| == 0 { }
  else if |b| == 0 || (|a| > 0 && LexLess(Key(a[0].pd, a[0].ft), Key(b[0].pd, b[0].ft))) { LMerge(a[1..], b); }
  else if |a| == 0 || LexLess(Key(b[0].pd, b[0].ft), Key(a[0].pd, a[0].ft)) { LMerge(a, b[1..]); }
  else { LMerge(a[1..], b[1..]); }
}
lemma LCountE(es: seq<Ev>, k: int) ensures SpCountE(es, k) == CountE(es, k) decreases |es| { if |es| > 0 { LCountE(es[1..], k); } }
lemma LNDis(ds: seq<Df>) ensures SpNDis(ds) == NDis(ds) && NDis(ds) >= 0 && (NDis(ds) == 0 <==> forall d :: d in ds ==> d.agrees) decreases |ds|
{
  if |ds| > 0 { LNDis(ds[1..]); assert forall d :: d in ds ==> d == ds[0] || d in ds[1..]; }
}
lemma LRationale(acct: seq<int>, period: seq<int>, cur: seq<int>, open: int, pol: seq<int>, pdef: bool, es: seq<Ev>, cap: MI, dd: MI,
  xact: bool, xn: int, xdays: MI, total: int, nb: int, verdict: seq<int>, ind: seq<int>, nd: int, ndis: int, nrej: int)
  ensures SpRationale(acct, period, cur, open, pol, pdef, es, cap, dd, xact, xn, xdays, total, nb, verdict, ind, nd, ndis, nrej) == Rationale(acct, period, cur, open, pol, pdef, es, cap, dd, xact, xn, xdays, total, nb, verdict, ind, nd, ndis, nrej)
{
  LCountE(es, 0); LCountE(es, 1); LCountE(es, 2); LCountE(es, 3);
}

// ==== One lemma per clause, each revealing Compute ====
lemma C1(pp: Opt) ensures var o := Compute(pp); o.acct == Str(F(Pp(pp), "account_token"), U("UNSTATED")) && o.period == Str(F(Pp(pp), "period_label"), U("UNSTATED"))
{
  var o := Compute(pp);
  reveal Compute();
}
lemma C2(pp: Opt) ensures var o := Compute(pp); o.cur == (if NES(F(Pp(pp), "currency")) then Upper(Trim(F(Pp(pp), "currency").v.s)) else U("USD"))
{
  var o := Compute(pp);
  reveal Compute();
}
lemma C3(pp: Opt) ensures var o := Compute(pp); o.open == (if F(Pp(pp), "opening_balance_minor_units").Some? && SafeInt(F(Pp(pp), "opening_balance_minor_units").v) then F(Pp(pp), "opening_balance_minor_units").v.r.Floor else 0)
{
  var o := Compute(pp);
  reveal Compute();
}
lemma C4(pp: Opt) ensures var o := Compute(pp); o.pol == (if PolOk(pp) then Trim(F(Pp(pp), "posting_order_policy").v.s) else U("as_supplied")) && o.pdef == !PolOk(pp)
{
  var o := Compute(pp);
  reveal Compute();
}
lemma C5(pp: Opt) ensures var o := Compute(pp); o.nsf == SpFeeAmt(F(FS(pp), "nsf_fee_minor_units")) && o.od == SpFeeAmt(F(FS(pp), "od_fee_minor_units"))
{
  var o := Compute(pp);
  reveal Compute();
}
lemma C6(pp: Opt) ensures var o := Compute(pp); o.cap == SpCount(F(FS(pp), "daily_fee_cap_count")) && o.ddays == SpCount(F(FS(pp), "representment_dedup_days")) && o.xdays == SpCount(F(FS(pp), "extended_overdrawn_days"))
{
  var o := Compute(pp);
  reveal Compute();
}
lemma C7(pp: Opt) ensures var o := Compute(pp); o.xfee == (if Given(F(FS(pp), "extended_overdrawn_fee_minor_units")) then I(SpFeeAmt(F(FS(pp), "extended_overdrawn_fee_minor_units"))) else NI) && o.xact == (o.xdays.I? && o.xfee.I?)
{
  var o := Compute(pp);
  reveal Compute();
}
lemma C8(pp: Opt) ensures var o := Compute(pp); o.nrows == |SpNorm(Led(pp), 0).0| && o.evs == SpWalk(SpSort(o.pol, SpNorm(Led(pp), 0).0), [], o.open, o.nsf, o.od, o.cap, o.ddays)
{
  var o := Compute(pp);
  reveal Compute();
  LNorm(Led(pp), 0);
  LSort(o.pol, Norm(Led(pp), 0).0);
  LWalk(Sort(o.pol, Norm(Led(pp), 0).0), [], o.open, o.nsf, o.od, o.cap, o.ddays);
}
lemma C9(pp: Opt) ensures var o := Compute(pp); o.xdates == (if o.xact && o.xdays.I? then SpStreak(SpEod(o.evs), 0, o.xdays.i) else [])
{
  var o := Compute(pp);
  reveal Compute();
  LEod(o.evs);
  if o.xact { LStreak(Eod(o.evs), 0, o.xdays.i); }
}
lemma C10(pp: Opt) ensures var o := Compute(pp); o.rec == SpAddDates(SpAddEvs([], o.evs), o.xdates, if o.xfee.I? then o.xfee.i else 0) && o.total == SpSumB(o.rec)
{
  var o := Compute(pp);
  reveal Compute();
  LAddEvs([], o.evs);
  LAddDates(AddEvs([], o.evs), o.xdates, if o.xfee.I? then o.xfee.i else 0);
  LSumB(o.rec);
}
lemma C11(pp: Opt) ensures var o := Compute(pp); o.coreSup == (|CF(pp)| > 0) && o.core == SpAddCore([], SpNormCore(CF(pp), 0).0) && o.diff == (if o.coreSup then SpMerge(o.rec, o.core) else [])
{
  var o := Compute(pp);
  reveal Compute();
  LNormCore(CF(pp), 0);
  LAddCore([], NormCore(CF(pp), 0).0);
  LMerge(o.rec, o.core);
}
lemma C12(pp: Opt) ensures var o := Compute(pp); o.verdict == (if o.nrows == 0 || !Given(F(FS(pp), "nsf_fee_minor_units")) || !Given(F(FS(pp), "od_fee_minor_units")) || !o.coreSup then U("INDETERMINATE") else if forall d :: d in o.diff ==> d.agrees then U("MATCHES") else U("DIVERGES"))
{
  var o := Compute(pp);
  reveal Compute();
  LNDis(o.diff);
}
lemma C13(pp: Opt) ensures var o := Compute(pp); o.ind == (if o.nrows == 0 then S(IND1) else if !Given(F(FS(pp), "nsf_fee_minor_units")) || !Given(F(FS(pp), "od_fee_minor_units")) then S(IND2) else if !o.coreSup then S(IND3) else NS)
{
  var o := Compute(pp);
  reveal Compute();
}
lemma C14(pp: Opt) ensures var o := Compute(pp); o.rej == SpSigned(F(Pp(pp), "opening_balance_minor_units"), U("opening_balance_minor_units")).1 + (if NES(F(Pp(pp), "posting_order_policy")) && !PolOk(pp) then [Rej(U("posting_order_policy"), U("not one of ") + JoinC(POLICIES) + U("; defaulted to as_supplied"), F(Pp(pp), "posting_order_policy").v)] else []) + (if Given(F(FS(pp), "nsf_fee_minor_units")) then SpNonNeg(F(FS(pp), "nsf_fee_minor_units"), U("fee_schedule.nsf_fee_minor_units")).1 else []) + (if Given(F(FS(pp), "od_fee_minor_units")) then SpNonNeg(F(FS(pp), "od_fee_minor_units"), U("fee_schedule.od_fee_minor_units")).1 else []) + (if Given(F(FS(pp), "extended_overdrawn_fee_minor_units")) then SpNonNeg(F(FS(pp), "extended_overdrawn_fee_minor_units"), U("fee_schedule.extended_overdrawn_fee_minor_units")).1 else []) + SpNorm(Led(pp), 0).1 + SpNormCore(CF(pp), 0).1
{
  var o := Compute(pp);
  reveal Compute();
  LNorm(Led(pp), 0);
  LNormCore(CF(pp), 0);
  LSigned(F(Pp(pp), "opening_balance_minor_units"), U("opening_balance_minor_units"));
  LNonNeg(F(FS(pp), "nsf_fee_minor_units"), U("fee_schedule.nsf_fee_minor_units"));
  LNonNeg(F(FS(pp), "od_fee_minor_units"), U("fee_schedule.od_fee_minor_units"));
  LNonNeg(F(FS(pp), "extended_overdrawn_fee_minor_units"), U("fee_schedule.extended_overdrawn_fee_minor_units"));
}
lemma C15(pp: Opt) ensures var o := Compute(pp); o.rat == SpRationale(o.acct, o.period, o.cur, o.open, o.pol, o.pdef, o.evs, o.cap, o.ddays, o.xact, |o.xdates|, o.xdays, o.total, |o.rec|, o.verdict, if o.ind.S? then o.ind.s else [], |o.diff|, SpNDis(o.diff), |o.rej|)
{
  var o := Compute(pp);
  reveal Compute();
  LNDis(o.diff);
  LRationale(o.acct, o.period, o.cur, o.open, o.pol, o.pdef, o.evs, o.cap, o.ddays, o.xact, |o.xdates|, o.xdays, o.total, |o.rec|, o.verdict, if o.ind.S? then o.ind.s else [], |o.diff|, NDis(o.diff), |o.rej|);
}

// ==== The twin ====
method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.acct == Str(F(Pp(pp), "account_token"), U("UNSTATED")) && o.period == Str(F(Pp(pp), "period_label"), U("UNSTATED"))
  ensures o.cur == (if NES(F(Pp(pp), "currency")) then Upper(Trim(F(Pp(pp), "currency").v.s)) else U("USD"))
  ensures o.open == (if F(Pp(pp), "opening_balance_minor_units").Some? && SafeInt(F(Pp(pp), "opening_balance_minor_units").v) then F(Pp(pp), "opening_balance_minor_units").v.r.Floor else 0)
  ensures o.pol == (if PolOk(pp) then Trim(F(Pp(pp), "posting_order_policy").v.s) else U("as_supplied")) && o.pdef == !PolOk(pp)
  ensures o.nsf == SpFeeAmt(F(FS(pp), "nsf_fee_minor_units")) && o.od == SpFeeAmt(F(FS(pp), "od_fee_minor_units"))
  ensures o.cap == SpCount(F(FS(pp), "daily_fee_cap_count")) && o.ddays == SpCount(F(FS(pp), "representment_dedup_days")) && o.xdays == SpCount(F(FS(pp), "extended_overdrawn_days"))
  ensures o.xfee == (if Given(F(FS(pp), "extended_overdrawn_fee_minor_units")) then I(SpFeeAmt(F(FS(pp), "extended_overdrawn_fee_minor_units"))) else NI) && o.xact == (o.xdays.I? && o.xfee.I?)
  ensures o.nrows == |SpNorm(Led(pp), 0).0| && o.evs == SpWalk(SpSort(o.pol, SpNorm(Led(pp), 0).0), [], o.open, o.nsf, o.od, o.cap, o.ddays)
  ensures o.xdates == (if o.xact && o.xdays.I? then SpStreak(SpEod(o.evs), 0, o.xdays.i) else [])
  ensures o.rec == SpAddDates(SpAddEvs([], o.evs), o.xdates, if o.xfee.I? then o.xfee.i else 0) && o.total == SpSumB(o.rec)
  ensures o.coreSup == (|CF(pp)| > 0) && o.core == SpAddCore([], SpNormCore(CF(pp), 0).0) && o.diff == (if o.coreSup then SpMerge(o.rec, o.core) else [])
  ensures o.verdict == (if o.nrows == 0 || !Given(F(FS(pp), "nsf_fee_minor_units")) || !Given(F(FS(pp), "od_fee_minor_units")) || !o.coreSup then U("INDETERMINATE") else if forall d :: d in o.diff ==> d.agrees then U("MATCHES") else U("DIVERGES"))
  ensures o.ind == (if o.nrows == 0 then S(IND1) else if !Given(F(FS(pp), "nsf_fee_minor_units")) || !Given(F(FS(pp), "od_fee_minor_units")) then S(IND2) else if !o.coreSup then S(IND3) else NS)
  ensures o.rej == SpSigned(F(Pp(pp), "opening_balance_minor_units"), U("opening_balance_minor_units")).1 + (if NES(F(Pp(pp), "posting_order_policy")) && !PolOk(pp) then [Rej(U("posting_order_policy"), U("not one of ") + JoinC(POLICIES) + U("; defaulted to as_supplied"), F(Pp(pp), "posting_order_policy").v)] else []) + (if Given(F(FS(pp), "nsf_fee_minor_units")) then SpNonNeg(F(FS(pp), "nsf_fee_minor_units"), U("fee_schedule.nsf_fee_minor_units")).1 else []) + (if Given(F(FS(pp), "od_fee_minor_units")) then SpNonNeg(F(FS(pp), "od_fee_minor_units"), U("fee_schedule.od_fee_minor_units")).1 else []) + (if Given(F(FS(pp), "extended_overdrawn_fee_minor_units")) then SpNonNeg(F(FS(pp), "extended_overdrawn_fee_minor_units"), U("fee_schedule.extended_overdrawn_fee_minor_units")).1 else []) + SpNorm(Led(pp), 0).1 + SpNormCore(CF(pp), 0).1
  ensures o.rat == SpRationale(o.acct, o.period, o.cur, o.open, o.pol, o.pdef, o.evs, o.cap, o.ddays, o.xact, |o.xdates|, o.xdays, o.total, |o.rec|, o.verdict, if o.ind.S? then o.ind.s else [], |o.diff|, SpNDis(o.diff), |o.rej|)
{
  o := Compute(pp);
  C1(pp);
  C2(pp);
  C3(pp);
  C4(pp);
  C5(pp);
  C6(pp);
  C7(pp);
  C8(pp);
  C9(pp);
  C10(pp);
  C11(pp);
  C12(pp);
  C13(pp);
  C14(pp);
  C15(pp);
}
method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

// Uses every clause, so that a clause cannot be dropped without notice.
method AssertSpec(pp: Opt)
{
  var o := TwinCompute(pp);
  assert o.acct == Str(F(Pp(pp), "account_token"), U("UNSTATED")) && o.period == Str(F(Pp(pp), "period_label"), U("UNSTATED"));
  assert o.cur == (if NES(F(Pp(pp), "currency")) then Upper(Trim(F(Pp(pp), "currency").v.s)) else U("USD"));
  assert o.open == (if F(Pp(pp), "opening_balance_minor_units").Some? && SafeInt(F(Pp(pp), "opening_balance_minor_units").v) then F(Pp(pp), "opening_balance_minor_units").v.r.Floor else 0);
  assert o.pol == (if PolOk(pp) then Trim(F(Pp(pp), "posting_order_policy").v.s) else U("as_supplied")) && o.pdef == !PolOk(pp);
  assert o.nsf == SpFeeAmt(F(FS(pp), "nsf_fee_minor_units")) && o.od == SpFeeAmt(F(FS(pp), "od_fee_minor_units"));
  assert o.cap == SpCount(F(FS(pp), "daily_fee_cap_count")) && o.ddays == SpCount(F(FS(pp), "representment_dedup_days")) && o.xdays == SpCount(F(FS(pp), "extended_overdrawn_days"));
  assert o.xfee == (if Given(F(FS(pp), "extended_overdrawn_fee_minor_units")) then I(SpFeeAmt(F(FS(pp), "extended_overdrawn_fee_minor_units"))) else NI) && o.xact == (o.xdays.I? && o.xfee.I?);
  assert o.nrows == |SpNorm(Led(pp), 0).0| && o.evs == SpWalk(SpSort(o.pol, SpNorm(Led(pp), 0).0), [], o.open, o.nsf, o.od, o.cap, o.ddays);
  assert o.xdates == (if o.xact && o.xdays.I? then SpStreak(SpEod(o.evs), 0, o.xdays.i) else []);
  assert o.rec == SpAddDates(SpAddEvs([], o.evs), o.xdates, if o.xfee.I? then o.xfee.i else 0) && o.total == SpSumB(o.rec);
  assert o.coreSup == (|CF(pp)| > 0) && o.core == SpAddCore([], SpNormCore(CF(pp), 0).0) && o.diff == (if o.coreSup then SpMerge(o.rec, o.core) else []);
  assert o.verdict == (if o.nrows == 0 || !Given(F(FS(pp), "nsf_fee_minor_units")) || !Given(F(FS(pp), "od_fee_minor_units")) || !o.coreSup then U("INDETERMINATE") else if forall d :: d in o.diff ==> d.agrees then U("MATCHES") else U("DIVERGES"));
  assert o.ind == (if o.nrows == 0 then S(IND1) else if !Given(F(FS(pp), "nsf_fee_minor_units")) || !Given(F(FS(pp), "od_fee_minor_units")) then S(IND2) else if !o.coreSup then S(IND3) else NS);
  assert o.rej == SpSigned(F(Pp(pp), "opening_balance_minor_units"), U("opening_balance_minor_units")).1 + (if NES(F(Pp(pp), "posting_order_policy")) && !PolOk(pp) then [Rej(U("posting_order_policy"), U("not one of ") + JoinC(POLICIES) + U("; defaulted to as_supplied"), F(Pp(pp), "posting_order_policy").v)] else []) + (if Given(F(FS(pp), "nsf_fee_minor_units")) then SpNonNeg(F(FS(pp), "nsf_fee_minor_units"), U("fee_schedule.nsf_fee_minor_units")).1 else []) + (if Given(F(FS(pp), "od_fee_minor_units")) then SpNonNeg(F(FS(pp), "od_fee_minor_units"), U("fee_schedule.od_fee_minor_units")).1 else []) + (if Given(F(FS(pp), "extended_overdrawn_fee_minor_units")) then SpNonNeg(F(FS(pp), "extended_overdrawn_fee_minor_units"), U("fee_schedule.extended_overdrawn_fee_minor_units")).1 else []) + SpNorm(Led(pp), 0).1 + SpNormCore(CF(pp), 0).1;
  assert o.rat == SpRationale(o.acct, o.period, o.cur, o.open, o.pol, o.pdef, o.evs, o.cap, o.ddays, o.xact, |o.xdates|, o.xdays, o.total, |o.rec|, o.verdict, if o.ind.S? then o.ind.s else [], |o.diff|, SpNDis(o.diff), |o.rej|);
}
