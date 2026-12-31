// Dafny model of compute().output_payload for 825-reconcile-ucp-checkout-totals.
// Text is a sequence of UTF-16 code units (seq<int>); numbers are exact reals.
datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
function RV(ra: RA): seq<Viol> { if ra.RA? then ra.viols else [] }
function RI(ra: RA): seq<Ind> { if ra.RA? then ra.inds else [] }
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
datatype MText = NoText | AText(t: seq<int>)
datatype MInt = NoInt | AnInt(n: int)
datatype MBool = NoBool | ABool(b: bool)
datatype Viol = Viol(path: seq<int>, code: seq<int>, reason: seq<int>) | LinesViol(path: seq<int>, code: seq<int>, expected: int, observed: MInt, reason: seq<int>)
datatype Ind = Ind(code: seq<int>, reason: seq<int>)
datatype Skip = Skip(path: seq<int>, code: seq<int>, reason: seq<int>)
datatype LR = LR(idx: int, path: seq<int>, sdecl: MInt, scomp: MInt, pqok: MBool, rhere: MText, skip: MText)
datatype Row = Row(code: MText, title: MText, amount: int)
datatype DA = DANull | DAReason(status: seq<int>, reason: seq<int>) | DANote(status: seq<int>, note: seq<int>) | DAApplied(status: seq<int>, rows: seq<Row>, sum: MInt, note: seq<int>)
datatype Refunds = RNull | Refunds(net: MInt, paid: MInt, ok: MBool)
datatype Out = Out(verdict: seq<int>, mode: MText, currency: MText, rounding: MText, exercised: bool, idok: MBool, declared: MInt, computed: MInt, lineCount: int, lines: seq<LR>, viols: seq<Viol>, skipped: seq<Skip>, inds: seq<Ind>, negTotal: bool, da: DA, refunds: Refunds, evaluated: int, skippedCount: int, truncated: bool, refusal: MText, notes: seq<seq<int>>, specBasis: seq<int>, scope: seq<int>, warnings: seq<seq<int>>)

// ---- reading the input (shared by model and specification) ----
function Find(o: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |o| { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Find(o[1..], k) }
function Mem(j: J, k: seq<int>): Opt { if j.JObj? then Find(j.o, k) else None }
function MemO(v: Opt, k: seq<int>): Opt { if v.Some? then Mem(v.v, k) else None }
predicate IsObj(v: Opt) { v.Some? && v.v.JObj? }
predicate IsArr(v: Opt) { v.Some? && v.v.JArr? }
function Arr(v: Opt): seq<J> { if IsArr(v) then v.v.a else [] }
predicate IsInt(v: Opt) { v.Some? && v.v.JNum? && v.v.r.Floor as real == v.v.r }
function IntOf(v: Opt): int { if v.Some? && v.v.JNum? then v.v.r.Floor else 0 }
const MAXM: int := 9007199254740991
predicate IsSafe(v: Opt) { IsInt(v) && -MAXM <= IntOf(v) <= MAXM }
predicate StrOk(v: Opt, lo: int) { v.Some? && v.v.JStr? && lo <= |v.v.s| <= 4096 }
function NatText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
function IntText(n: int): seq<int> { if n < 0 then [45] + NatText(-n) else NatText(n) }
function IP(p: seq<int>, i: nat): seq<int> { p + [91] + NatText(i) + [93] }
function Flat<T>(s: seq<seq<T>>): seq<T> decreases |s| { if |s| == 0 then [] else s[0] + Flat(s[1..]) }
function Min(a: int, b: int): int { if a <= b then a else b }
function Abs(a: int): int { if a < 0 then -a else a }
function Pow10(n: nat): int ensures Pow10(n) >= 1 { if n == 0 then 1 else 10 * Pow10(n - 1) }
function Canon(): seq<seq<int>> { [U("subtotal"), U("items_discount"), U("discount"), U("fulfillment"), U("tax"), U("fee"), U("total")] }
function NonNegT(): seq<seq<int>> { [U("subtotal"), U("fulfillment"), U("tax"), U("fee")] }
function NegT(): seq<seq<int>> { [U("discount"), U("items_discount")] }
function Policies(): seq<seq<int>> { [U("half_even"), U("half_up"), U("half_down"), U("floor"), U("ceil")] }
function SpecBasis(): seq<int> { U("UCP 2026-08-25 schemas (tag v2026-08-25 of github.com/Universal-Commerce-Protocol/ucp, Apache-2.0): common/types/totals.json + total.json + amount.json + signed_amount.json, common/types/unit.json + quantity_unit.json, shopping/types/item.json + unit_price.json + adjustment.json, shopping/discount.json; issues #1025 (negative total) and #1026 (order discount attribution)") }
function ScopeNote(): seq<int> { U("Arithmetic-consistency reconcile only: the node recomputes identities (price x quantity steps / 10^scale, line-subtotal roll-up, totals breakdown sum, refund bound) and checks the schema sign rules; it never judges whether a tax, fee or discount AMOUNT itself was computed correctly, because UCP publishes no tax or rounding algorithm. At most one rounding happens per line, under the caller-declared policy (default half_even), and the output names the rule applied.") }
function IBE(): seq<int> { U("INPUT_BOUND_EXCEEDED") }
function NegNote(): seq<int> { U("NEGATIVE_TOTAL: the declared total is negative; UCP issue #1025 records that the total entry carries no sign bound and such documents pass schema validation. Reported informationally, not a mismatch.") }
function RNote(): seq<int> { U("rounding was exercised on at least one fractional line; the rule applied is recorded in rounding_applied and per line in line_results[].rounding_applied_here") }
function NENote(): seq<int> { U("NOT_EVALUATED: the order document carries no adjustments array; nothing to reconcile post-order") }
function DANoteText(): seq<int> { U("applied discounts come from the dev.ucp.shopping.discount extension; code is omitted for automatic discounts (discount.json). Reported, not judged.") }
function BoundReason(): seq<int> { U("input exceeds a resource bound; nothing was evaluated") }
function OrderDA(): DA { DAReason(U("NOT_EVALUATED"), U("the durable order record carries no applied-discount field, so a totals discount entry cannot be attributed to a code (UCP issue #1026)")) }
function NoDA(): DA { DANote(U("NOT_PRESENT"), U("the document carries no discounts.applied[] extension data")) }

// ---- the resource walk: pre-order, last child first, as the kernel's stack pops ----
datatype Nd = Nd(d: int, len: int)
function Pre(j: J, d: int): seq<Nd> decreases j {
  match j
  case JArr(a) => [Nd(d, -1)] + Flat(seq(|a|, i requires 0 <= i < |a| => Pre(a[|a| - 1 - i], d + 1)))
  case JObj(o) => [Nd(d, -1)] + Flat(seq(|o|, i requires 0 <= i < |o| => Pre(o[|o| - 1 - i].1, d + 1)))
  case JStr(s) => [Nd(d, |s|)]
  case _ => [Nd(d, -1)]
}
opaque function Scan(p: seq<Nd>, i: nat): MText decreases |p| - i {
  if i >= |p| then NoText else if i >= 20000 then AText(IBE()) else if p[i].d > 64 then AText(U("DEPTH_EXCEEDED")) else if p[i].len > 4096 then AText(IBE()) else Scan(p, i + 1)
}

// ---- exact sums: a left fold, as the kernel's loop accumulates ----
function SumAcc(s: seq<int>, acc: int): int decreases |s| { if |s| == 0 then acc else SumAcc(s[1..], acc + s[0]) }
function SumOf(s: seq<int>): int { SumAcc(s, 0) }

// ---- one totals entry ----
datatype TE = TRefuse(code: seq<int>) | TE(ttype: seq<int>, amount: int, known: bool, sv: bool, viols: seq<Viol>)
opaque function LinesCheck(e: J, path: seq<int>, a: int): (MText, seq<Viol>) {
  var l := Mem(e, U("lines"));
  if l.None? then (NoText, [])
  else if !l.v.JArr? then (AText(U("LINES_NOT_ARRAY")), [])
  else if exists i :: 0 <= i < |l.v.a| && !(l.v.a[i].JObj? && IsSafe(Mem(l.v.a[i], U("amount")))) then (AText(U("LINES_AMOUNT_NOT_INTEGER")), [])
  else
    var sum := SumOf(seq(|l.v.a|, i requires 0 <= i < |l.v.a| => IntOf(Mem(l.v.a[i], U("amount")))));
    var obs := if Abs(sum) <= MAXM then AnInt(sum) else NoInt;
    if obs == AnInt(a) then (NoText, [])
    else (NoText, [LinesViol(path + U(".lines"), U("LINES_SUM_MISMATCH"), a, obs, U("the itemized line amounts sum to ") + (if obs.NoInt? then U("a magnitude beyond 2^53-1 minor units") else IntText(sum)) + U(", not the parent entry amount ") + IntText(a) + U(" (totals.json: Sum of line amounts MUST equal the parent entry amount)"))])
}
opaque function ReadEntry(e: J, path: seq<int>): TE {
  if !e.JObj? then TRefuse(U("ENTRY_NOT_OBJECT"))
  else if !StrOk(Mem(e, U("type")), 1) then TRefuse(U("ENTRY_TYPE_MISSING"))
  else if Mem(e, U("amount")).None? then TRefuse(U("ENTRY_AMOUNT_MISSING"))
  else if !IsSafe(Mem(e, U("amount"))) then TRefuse(U("AMOUNT_NOT_INTEGER"))
  else
    var t := Mem(e, U("type")).v.s;
    var a := IntOf(Mem(e, U("amount")));
    var neg := t in NegT() && a >= 0;
    var pos := !neg && t in NonNegT() && a < 0;
    var sv := if neg then [Viol(path + U(".amount"), U("SIGN_VIOLATION"), t + U(" entries MUST be strictly negative (total.json: exclusiveMaximum 0)"))]
      else if pos then [Viol(path + U(".amount"), U("SIGN_VIOLATION"), t + U(" entries MUST be zero or positive (total.json: minimum 0)"))] else [];
    var lc := LinesCheck(e, path, a);
    if lc.0.AText? then TRefuse(lc.0.t) else TE(t, a, t in Canon(), neg || pos, sv + lc.1)
}
function Recs(es: seq<J>, pre: seq<int>, n: nat): seq<TE> requires n <= |es| { seq(n, i requires 0 <= i < n => ReadEntry(es[i], IP(pre, i))) }
function FirstRefuse(rs: seq<TE>): MText decreases |rs| { if |rs| == 0 then NoText else if rs[0].TRefuse? then AText(rs[0].code) else FirstRefuse(rs[1..]) }
function CountType(rs: seq<TE>, t: seq<int>): nat decreases |rs| { if |rs| == 0 then 0 else (if rs[0].TE? && rs[0].ttype == t then 1 else 0) + CountType(rs[1..], t) }
function LastOf(rs: seq<TE>, t: seq<int>): Option<TE> ensures LastOf(rs, t).Some'? ==> LastOf(rs, t).x.TE? decreases |rs| { if |rs| == 0 then None' else var rest := LastOf(rs[1..], t); if rest.Some'? then rest else if rs[0].TE? && rs[0].ttype == t then Some'(rs[0]) else None' }
datatype Option<T> = None' | Some'(x: T)
function Unknown(rs: seq<TE>, seen: seq<seq<int>>): seq<seq<int>> decreases |rs| { if |rs| == 0 then seen else Unknown(rs[1..], if rs[0].TE? && !rs[0].known && rs[0].ttype !in seen then seen + [rs[0].ttype] else seen) }
function KnownAmts(rs: seq<TE>): seq<int> decreases |rs| { if |rs| == 0 then [] else (if rs[0].TE? && rs[0].known && rs[0].ttype != U("total") then [rs[0].amount] else []) + KnownAmts(rs[1..]) }
function VFlat(rs: seq<TE>): seq<Viol> decreases |rs| { if |rs| == 0 then [] else (if rs[0].TE? then rs[0].viols else []) + VFlat(rs[1..]) }

// ---- one totals array (document or adjustment level) ----
datatype RA = RRefuse(code: seq<int>) | RA(viols: seq<Viol>, inds: seq<Ind>, trunc: bool, declared: MInt, idok: MBool, computed: MInt, sub: Option<TE>)
opaque function Reconcile(es: seq<J>, pre: seq<int>, strict: bool): RA ensures var r := Reconcile(es, pre, strict); r.RA? && r.sub.Some'? ==> r.sub.x.TE? {
  var n := Min(|es|, 100);
  var rs := Recs(es, pre, n);
  var fr := FirstRefuse(rs);
  if fr.AText? then RRefuse(fr.t)
  else
    var trunc := |es| > 100;
    var ind0 := if trunc then [Ind(IBE(), pre + U(" exceeds the declared bound of 100 entries; entries beyond it were not examined"))] else [];
    var vs := VFlat(rs);
    var tot := LastOf(rs, U("total"));
    var sub := LastOf(rs, U("subtotal"));
    var decl := if tot.Some'? then AnInt(tot.x.amount) else NoInt;
    var ta := if tot.Some'? then tot.x.amount else 0;
    if CountType(rs, U("subtotal")) != 1 || CountType(rs, U("total")) != 1 then
      if strict then RRefuse(U("TOTALS_CARDINALITY"))
      else RA(vs, ind0 + [Ind(U("TOTALS_CARDINALITY"), pre + U(" must contain exactly one subtotal and one total entry (totals.json); this breakdown was not evaluated"))], trunc, decl, NoBool, NoInt, sub)
    else
      var unk := Unknown(rs, []);
      if |unk| > 0 then
        RA(vs, ind0 + seq(|unk|, u requires 0 <= u < |unk| => Ind(U("UNKNOWN_TOTAL_TYPE"), U("totals entry type \"") + unk[u] + U("\" is a Business extension value whose sign semantics this node does not assert; the breakdown identity was not evaluated over it"))), trunc, decl, NoBool, NoInt, sub)
      else
        var s := SumOf(KnownAmts(rs));
        if Abs(s) > MAXM then RA(vs + [Viol(pre, U("TOTALS_SUM_OUT_OF_RANGE"), U("the canonical breakdown entries sum beyond 2^53-1 minor units, so they cannot equal the declared total entry"))], ind0, trunc, decl, ABool(false), NoInt, sub)
        else RA(vs + (if s == ta then [] else [Viol(pre, U("TOTALS_IDENTITY_MISMATCH"), U("the canonical breakdown entries sum to ") + IntText(s) + U(", not the declared total ") + IntText(ta) + U(" (subtotal + items_discount + discount + fulfillment + tax + fee = total, discounts negative per total.json)"))]), ind0, trunc, decl, ABool(s == ta), AnInt(s), sub)
}

// ---- price x quantity / 10^scale and the declared rounding ----
function Incr(q: int, r: int, den: int, pol: seq<int>): int {
  if r == 0 then 0 else if pol == U("floor") then 0 else if pol == U("ceil") then 1
  else if pol == U("half_up") then (if 2 * r >= den then 1 else 0)
  else if pol == U("half_down") then (if 2 * r > den then 1 else 0)
  else if 2 * r > den then 1 else if 2 * r < den then 0 else if q % 2 == 0 then 0 else 1
}

// ---- one line ----
datatype LE = LNotObj(i0: nat) | LRefuse(code: seq<int>) | LE(lr: LR, viols: seq<Viol>, skips: seq<Skip>, inds: seq<Ind>, push: MInt, ex: bool)
opaque function LineEval(line: J, i: nat, pol: seq<int>): LE {
  var p := IP(U("$.line_items"), i);
  if !line.JObj? then LNotObj(i)
  else
    var it := Mem(line, U("item"));
    var lt := Mem(line, U("totals"));
    var lr0 := LR(i, p, NoInt, NoInt, NoBool, NoText, NoText);
    if !IsArr(lt) then LRefuse(U("LINE_TOTALS_NOT_ARRAY"))
    else
      var rs := Recs(lt.v.a, p + U(".totals"), Min(|lt.v.a|, 100));
      var fr := FirstRefuse(rs);
      if fr.AText? then LRefuse(fr.t)
      else
        var vs := VFlat(rs);
        var sc := CountType(rs, U("subtotal"));
        if sc > 1 then LE(lr0.(skip := AText(U("LINE_SUBTOTAL_AMBIGUOUS"))), vs, [], [Ind(U("LINE_SUBTOTAL_AMBIGUOUS"), p + U(".totals carries more than one subtotal-typed entry; the line identity was not evaluated"))], NoInt, false)
        else if sc == 0 || LastOf(rs, U("subtotal")).None'? then LE(lr0.(skip := AText(U("LINE_SUBTOTAL_MISSING"))), vs, [Skip(p, U("LINE_SUBTOTAL_MISSING"), U("the line totals breakdown carries no subtotal entry; the price x quantity identity was not evaluated for this line"))], [], NoInt, false)
        else
          var sub := LastOf(rs, U("subtotal")).x;
          var lr1 := lr0.(sdecl := AnInt(sub.amount));
          var push := if sub.sv then NoInt else AnInt(sub.amount);
          var item := if IsObj(it) then it else None;
          var pr := MemO(item, U("price"));
          var qy := Mem(line, U("quantity"));
          if !IsInt(pr) || !IsInt(qy) then LE(lr1.(skip := AText(U("PRICE_OR_QUANTITY_MISSING"))), vs, [Skip(p, U("PRICE_OR_QUANTITY_MISSING"), U("item.price or line.quantity is missing or not an integer; the price x quantity identity was not evaluated"))], [], push, false)
          else
            var price, qty := IntOf(pr), IntOf(qy);
            if price < 0 || price > MAXM then LE(lr1.(skip := AText(U("PRICE_INVALID"))), vs + [Viol(p + U(".item.price"), if price > MAXM then U("AMOUNT_OUT_OF_RANGE") else U("SIGN_VIOLATION"), U("item.price must be a non-negative minor-unit integer within +/- 2^53-1 (amount.json)"))], [], [], push, false)
            else if qty < 1 || qty > MAXM then LE(lr1.(skip := AText(U("QUANTITY_INVALID"))), vs + [Viol(p + U(".quantity"), U("QUANTITY_OUT_OF_RANGE"), U("line.quantity is an integer step count with minimum 1 and maximum 2^53-1 (line_item.json)"))], [], [], push, false)
            else
              var qu := MemO(item, U("quantity_unit"));
              if qu.Some? && !(qu.v.JObj? && StrOk(Mem(qu.v, U("unit")), 1)) then LE(lr1.(skip := AText(U("QUANTITY_UNIT_MALFORMED"))), vs, [], [Ind(U("QUANTITY_UNIT_MALFORMED"), p + U(".item.quantity_unit is malformed; the line was not evaluated"))], push, false)
              else
                var scv := if qu.Some? then Mem(qu.v, U("scale")) else None;
                var scale := if scv.None? then 0 else IntOf(scv);
                if scv.Some? && (!IsInt(scv) || scale < 0 || scale > 15 || (Mem(qu.v, U("unit")).v.s == U("C62") && scale != 0)) then LRefuse(U("SCALE_INVALID"))
                else if MemO(item, U("unit_price")).Some? then LE(lr1.(skip := AText(U("PRICING_BASIS_DIFFERS"))), vs, [Skip(p, U("PRICING_BASIS_DIFFERS"), U("item.unit_price marks a pricing basis different from the sale basis; the Business rounds that comparator once per its own rules (unit_price.json), so the price x quantity identity is not protocol-asserted on this line"))], [], push, false)
                else
                  var den := Pow10(scale as nat);
                  var q, r := (price * qty) / den, (price * qty) % den;
                  if q > MAXM then LE(lr1.(skip := AText(U("LINE_TOTAL_OUT_OF_RANGE"))), vs + [Viol(p, U("LINE_TOTAL_OUT_OF_RANGE"), U("price x quantity exceeds 2^53-1 minor units; the line cannot be reconciled in the UCP integer domain"))], [], [], push, false)
                  else
                    var c := q + Incr(q, r, den, pol);
                    LE(lr1.(scomp := AnInt(c), pqok := ABool(c == sub.amount), rhere := if r != 0 then AText(pol) else NoText), vs + (if c == sub.amount then [] else [Viol(p + U(".totals"), U("LINE_SUBTOTAL_MISMATCH"), U("price x quantity steps / 10^scale (") + IntText(c) + U(") does not equal the declared line subtotal (") + IntText(sub.amount) + U(") under the ") + pol + U(" policy"))]), [], [], push, r != 0)
}
function LineEvals(ls: seq<J>, pol: seq<int>): seq<LE> { seq(Min(|ls|, 500), i requires 0 <= i < Min(|ls|, 500) => LineEval(ls[i], i, pol)) }
function LFirstRefuse(es: seq<LE>): MText decreases |es| { if |es| == 0 then NoText else if es[0].LRefuse? then AText(es[0].code) else LFirstRefuse(es[1..]) }
function LRs(es: seq<LE>): seq<LR> decreases |es| { if |es| == 0 then [] else (if es[0].LE? then [es[0].lr] else []) + LRs(es[1..]) }
function LViols(es: seq<LE>): seq<Viol> decreases |es| { if |es| == 0 then [] else (if es[0].LE? then es[0].viols else []) + LViols(es[1..]) }
function LSkips(es: seq<LE>): seq<Skip> decreases |es| { if |es| == 0 then [] else (if es[0].LE? then es[0].skips else []) + LSkips(es[1..]) }
function LInds(es: seq<LE>): seq<Ind> decreases |es| { if |es| == 0 then [] else (if es[0].LE? then es[0].inds else if es[0].LNotObj? then [Ind(U("LINE_NOT_OBJECT"), IP(U("$.line_items"), es[0].i0) + U(" is not an object; this line was not evaluated"))] else []) + LInds(es[1..]) }
function LPush(es: seq<LE>): seq<int> decreases |es| { if |es| == 0 then [] else (if es[0].LE? && es[0].push.AnInt? then [es[0].push.n] else []) + LPush(es[1..]) }
function LEx(es: seq<LE>): bool decreases |es| { if |es| == 0 then false else (es[0].LE? && es[0].ex) || LEx(es[1..]) }

// ---- order adjustments ----
datatype AE = ANotObj(i0: nat) | ANoTotals(i0: nat) | ARefuse(code: seq<int>) | AE(i0: nat, ra: RA)
opaque function AdjEval(a: J, i: nat): AE {
  var p := IP(U("$.adjustments"), i);
  if !a.JObj? then ANotObj(i)
  else if !IsArr(Mem(a, U("totals"))) then ANoTotals(i)
  else var ra := Reconcile(Mem(a, U("totals")).v.a, p + U(".totals"), false); if ra.RRefuse? then ARefuse(ra.code) else AE(i, ra)
}
function AdjEvals(xs: seq<J>): seq<AE> { seq(Min(|xs|, 200), i requires 0 <= i < Min(|xs|, 200) => AdjEval(xs[i], i)) }
function AFirstRefuse(es: seq<AE>): MText decreases |es| { if |es| == 0 then NoText else if es[0].ARefuse? then AText(es[0].code) else AFirstRefuse(es[1..]) }
function AViols(es: seq<AE>): seq<Viol> decreases |es| { if |es| == 0 then [] else (if es[0].AE? && es[0].ra.RA? then es[0].ra.viols else []) + AViols(es[1..]) }
function AInds(es: seq<AE>): seq<Ind> decreases |es| { if |es| == 0 then [] else (if es[0].AE? && es[0].ra.RA? then es[0].ra.inds else if es[0].ANotObj? then [Ind(U("ADJUSTMENT_NOT_OBJECT"), IP(U("$.adjustments"), es[0].i0) + U(" is not an object; this adjustment was not evaluated"))] else []) + AInds(es[1..]) }
function ASkips(es: seq<AE>): seq<Skip> decreases |es| {
  if |es| == 0 then []
  else (if es[0].ANoTotals? then [Skip(IP(U("$.adjustments"), es[0].i0), U("ADJUSTMENT_TOTALS_MISSING"), U("the adjustment carries no totals breakdown; it was not evaluated"))]
    else if es[0].AE? && es[0].ra.RA? && es[0].ra.idok.NoBool? && es[0].ra.declared.AnInt? then [Skip(IP(U("$.adjustments"), es[0].i0) + U(".totals"), U("ADJUSTMENT_IDENTITY_UNKNOWN"), U("this adjustment totals identity could not be evaluated; its net was not counted toward the refund bound"))] else []) + ASkips(es[1..])
}
function ANets(es: seq<AE>): seq<int> decreases |es| { if |es| == 0 then [] else (if es[0].AE? && es[0].ra.RA? && es[0].ra.idok.ABool? && es[0].ra.declared.AnInt? then [es[0].ra.declared.n] else []) + ANets(es[1..]) }
function ATrunc(es: seq<AE>): bool decreases |es| { if |es| == 0 then false else (es[0].AE? && es[0].ra.RA? && es[0].ra.trunc) || ATrunc(es[1..]) }

// ---- checkout discount attribution ----
function Applied(doc: J): Opt { var d := Mem(doc, U("discounts")); if IsObj(d) && IsArr(Mem(d.v, U("applied"))) then Mem(d.v, U("applied")) else None }
function DRows(ap: seq<J>): seq<Row> decreases |ap| { if |ap| == 0 then [] else (if ap[0].JObj? && IsInt(Mem(ap[0], U("amount"))) then [Row(if StrOk(Mem(ap[0], U("code")), 0) then AText(Mem(ap[0], U("code")).v.s) else NoText, if StrOk(Mem(ap[0], U("title")), 0) then AText(Mem(ap[0], U("title")).v.s) else NoText, IntOf(Mem(ap[0], U("amount"))))] else []) + DRows(ap[1..]) }
predicate DUnsafe(ap: seq<J>) { exists i :: 0 <= i < |ap| && ap[i].JObj? && IsInt(Mem(ap[i], U("amount"))) && !IsSafe(Mem(ap[i], U("amount"))) }
function RowCodes(rs: seq<Row>): nat decreases |rs| { if |rs| == 0 then 0 else (if rs[0].code.AText? then 1 else 0) + RowCodes(rs[1..]) }
function RowAmts(rs: seq<Row>): seq<int> { seq(|rs|, i requires 0 <= i < |rs| => rs[i].amount) }

// ---- the whole computation ----
function Base(pp: Opt): J { if pp == None || pp == Some(JNull) || pp == Some(JBool(false)) || pp == Some(JNum(0.0)) || pp == Some(JStr([])) then JObj([]) else pp.v }
function Shell(mode: MText, rnd: MText, refusal: MText, notes: seq<seq<int>>, inds: seq<Ind>): Out {
  Out(U("INDETERMINATE"), mode, NoText, rnd, false, NoBool, NoInt, NoInt, 0, [], [], [], inds, false, DANull, RNull, 0, 0, false, refusal, notes, SpecBasis(), ScopeNote(), if refusal.AText? then [U("INPUT_REFUSED")] else [])
}
function CountPq(lrs: seq<LR>): nat decreases |lrs| { if |lrs| == 0 then 0 else (if lrs[0].pqok.ABool? then 1 else 0) + CountPq(lrs[1..]) }
function CountSkip(lrs: seq<LR>): nat decreases |lrs| { if |lrs| == 0 then 0 else (if lrs[0].skip.AText? then 1 else 0) + CountSkip(lrs[1..]) }
function ModeOf(p: J): J { var m := Mem(p, U("mode")); if m.None? || m == Some(JNull) then JStr(U("checkout")) else m.v }
function PolOf(p: J): J { var m := Mem(p, U("rounding")); if m.None? || m == Some(JNull) then JStr(U("half_even")) else m.v }
function Verdict(vs: seq<Viol>, inds: seq<Ind>, sk: seq<Skip>, trunc: bool, idok: MBool): seq<int> {
  if |vs| > 0 then U("MISMATCH") else if |inds| > 0 || |sk| > 0 || trunc || idok.NoBool? then U("INDETERMINATE") else U("RECONCILED")
}
// The computation is split into stages that follow the kernel's order: the three
// input checks (Compute), the walk, totals and line checks with their refusals
// (Stage), and the two final assemblies (OrderOut, CheckOut) over common values.
datatype Cm = Cm(trunc: bool, inds: seq<Ind>, vs: seq<Viol>, lrs: seq<LR>, sk: seq<Skip>, ex: bool, neg: bool, curT: MText, notes0: seq<seq<int>>, evc: int, skc: int)
predicate TopOk(top: RA) { top.RA? && (top.sub.Some'? ==> top.sub.x.TE?) }
function Common(pol: seq<int>, doc: J, top: RA, ls: seq<J>, evs: seq<LE>): Cm requires TopOk(top) {
  var tl := |ls| > 500;
  var trunc := top.trunc || tl;
  var inds := top.inds + (if tl then [Ind(IBE(), U("line_items exceed the declared bound of 500"))] else []) + LInds(evs);
  var push := LPush(evs);
  var rs := SumOf(push);
  var roll := if top.sub.None'? || top.sub.x.sv || |push| == 0 || trunc then [] else if Abs(rs) > MAXM then [Viol(U("$.totals"), U("SUBTOTAL_SUM_OUT_OF_RANGE"), U("the line subtotals sum beyond 2^53-1 and cannot equal the declared subtotal entry"))] else if rs != top.sub.x.amount then [Viol(U("$.totals"), U("SUBTOTAL_ROLLUP_MISMATCH"), U("the reconciled line subtotals sum to ") + IntText(rs) + U(", not the declared document subtotal ") + IntText(top.sub.x.amount))] else [];
  var vs := top.viols + LViols(evs) + roll;
  var lrs := LRs(evs);
  var sk := LSkips(evs);
  var ex := LEx(evs);
  var neg := top.declared.AnInt? && top.declared.n < 0;
  var cur := Mem(doc, U("currency"));
  var curT := if cur.Some? && cur.v.JStr? && |cur.v.s| <= 16 then AText(cur.v.s) else NoText;
  var notes0 := (if neg then [NegNote()] else []) + (if ex then [RNote()] else []);
  var evc := CountPq(lrs) + (if top.idok.ABool? then 1 else 0);
  var skc := |sk| + CountSkip(lrs);
  Cm(trunc, inds, vs, lrs, sk, ex, neg, curT, notes0, evc, skc)
}
opaque function OrderOut(mode: seq<int>, pol: seq<int>, doc: J, top: RA, ls: seq<J>, evs: seq<LE>): Out requires TopOk(top)
  ensures var o := OrderOut(mode, pol, doc, top, ls, evs); o.refusal.NoText? && o.warnings == [] && o.mode == AText(mode) && o.rounding == AText(pol)
{
  var c := Common(pol, doc, top, ls, evs);
  var adj := Mem(doc, U("adjustments"));
  var xs := Arr(adj);
  var aes := AdjEvals(xs);
  var ta := |xs| > 200;
  var inds2 := c.inds + (if ta then [Ind(IBE(), U("adjustments exceed the declared bound of 200"))] else []) + AInds(aes);
  var trunc2 := c.trunc || ta || ATrunc(aes);
  var nets := ANets(aes);
  var net := SumOf(nets);
  var paid := top.declared;
  var ret := if net < 0 then -net else 0;
  var rv := if |nets| == 0 || paid.NoInt? || trunc2 then [] else if Abs(net) > MAXM then [Viol(U("$.adjustments"), U("TOTALS_SUM_OUT_OF_RANGE"), U("the adjustment totals sum beyond 2^53-1 minor units, so no net refunded amount can be emitted as a safe integer"))] else if ret <= paid.n then [] else [Viol(U("$.adjustments"), U("REFUND_EXCEEDS_TOTAL"), U("net refunded (") + IntText(ret) + U(") exceeds the declared order total paid (") + IntText(paid.n) + U(") (adjustment.json: negative adjustment totals are money returned to the buyer)"))];
  var refunds := if |nets| == 0 || paid.NoInt? || trunc2 || Abs(net) > MAXM then Refunds(NoInt, paid, NoBool) else Refunds(AnInt(-net), paid, ABool(ret <= paid.n));
  var vs2 := c.vs + AViols(aes) + rv;
  var sk2 := c.sk + ASkips(aes);
  var notes := c.notes0 + (if adj.None? then [NENote()] else []);
  Out(Verdict(vs2, inds2, sk2, trunc2, top.idok), AText(mode), c.curT, AText(pol), c.ex, top.idok, top.declared, top.computed, |ls|, c.lrs, vs2, sk2, inds2, c.neg, OrderDA(), refunds, c.evc, c.skc, trunc2, NoText, notes, SpecBasis(), ScopeNote(), [])
}
opaque function CheckOut(mode: seq<int>, pol: seq<int>, doc: J, top: RA, ls: seq<J>, evs: seq<LE>): Out requires TopOk(top)
  ensures var o := CheckOut(mode, pol, doc, top, ls, evs); o.refusal.NoText? && o.warnings == [] && o.mode == AText(mode) && o.rounding == AText(pol)
{
  var c := Common(pol, doc, top, ls, evs);
  var ap := Applied(doc);
  var apl := if ap.Some? then ap.v.a[..Min(|ap.v.a|, 100)] else [];
  var rows := DRows(apl);
  var dsum := SumOf(RowAmts(rows));
  var da := if ap.None? then NoDA() else DAApplied(if RowCodes(rows) > 0 then U("REPORTED") else U("REPORTED_NO_CODES"), rows, if Abs(dsum) <= MAXM then AnInt(dsum) else NoInt, DANoteText());
  Out(Verdict(c.vs, c.inds, c.sk, c.trunc, top.idok), AText(mode), c.curT, AText(pol), c.ex, top.idok, top.declared, top.computed, |ls|, c.lrs, c.vs, c.sk, c.inds, c.neg, da, RNull, c.evc, c.skc, c.trunc, NoText, c.notes0, SpecBasis(), ScopeNote(), [])
}
opaque function Stage(mode: seq<int>, pol: seq<int>, doc: J): Out
  ensures var o := Stage(mode, pol, doc); o.mode == AText(mode) && o.rounding == AText(pol) && o.warnings == (if o.refusal.AText? then [U("INPUT_REFUSED")] else [])
{
  var bound := Scan(Pre(doc, 1), 0);
  if bound.AText? then Shell(AText(mode), AText(pol), NoText, [], [Ind(bound.t, BoundReason())])
  else if !IsArr(Mem(doc, U("totals"))) then Shell(AText(mode), AText(pol), AText(U("TOTALS_NOT_ARRAY")), [], [])
  else
    var top := Reconcile(Mem(doc, U("totals")).v.a, U("$.totals"), true);
    if top.RRefuse? then Shell(AText(mode), AText(pol), AText(top.code), [], [])
    else
      var li := Mem(doc, U("line_items"));
      if li.Some? && !li.v.JArr? then Shell(AText(mode), AText(pol), AText(U("LINE_ITEMS_NOT_ARRAY")), [], [])
      else
        var ls := Arr(li);
        var evs := LineEvals(ls, pol);
        var lref := LFirstRefuse(evs);
        if lref.AText? then Shell(AText(mode), AText(pol), lref, [], [])
        else if mode == U("order") then
          var adj := Mem(doc, U("adjustments"));
          if adj.Some? && !adj.v.JArr? then Shell(AText(mode), AText(pol), AText(U("ADJUSTMENTS_NOT_ARRAY")), [], [])
          else
            var aref := AFirstRefuse(AdjEvals(Arr(adj)));
            if aref.AText? then Shell(AText(mode), AText(pol), aref, [], [])
            else OrderOut(mode, pol, doc, top, ls, evs)
        else
          var ap := Applied(doc);
          var apl := if ap.Some? then ap.v.a[..Min(|ap.v.a|, 100)] else [];
          if DUnsafe(apl) then Shell(AText(mode), AText(pol), AText(U("AMOUNT_NOT_INTEGER")), [], [])
          else CheckOut(mode, pol, doc, top, ls, evs)
}
opaque function Compute(pp: Opt): Out {
  var P := Base(pp);
  var mj := ModeOf(P);
  var pj := PolOf(P);
  var docv := Mem(P, U("document"));
  if !(mj == JStr(U("checkout")) || mj == JStr(U("order"))) then Shell(NoText, NoText, AText(U("MODE_INVALID")), [U("mode must be \"checkout\" or \"order\"")], [])
  else if !IsObj(docv) then Shell(AText(mj.s), NoText, AText(U("DOCUMENT_NOT_OBJECT")), [], [])
  else if !(pj.JStr? && pj.s in Policies()) then Shell(AText(mj.s), NoText, AText(U("ROUNDING_INVALID")), [U("rounding must be one of: half_even, half_up, half_down, floor, ceil")], [])
  else Stage(mj.s, pj.s, docv.v)
}

// ---- specification helpers (readers of the input, and the facts the clauses state) ----
function SDoc(pp: Opt): J { var d := Mem(Base(pp), U("document")); if IsObj(d) then d.v else JObj([]) }
function SPol(pp: Opt): seq<int> { var p := PolOf(Base(pp)); if p.JStr? then p.s else [] }
predicate SModeOk(pp: Opt) { ModeOf(Base(pp)) == JStr(U("checkout")) || ModeOf(Base(pp)) == JStr(U("order")) }
predicate SOrder(pp: Opt) { ModeOf(Base(pp)) == JStr(U("order")) }
function SLines(pp: Opt): seq<J> { Arr(Mem(SDoc(pp), U("line_items"))) }
function STop(pp: Opt): seq<J> { Arr(Mem(SDoc(pp), U("totals"))) }
function SAdj(pp: Opt): seq<J> { Arr(Mem(SDoc(pp), U("adjustments"))) }
function SRecs(pp: Opt): seq<TE> { Recs(STop(pp), U("$.totals"), Min(|STop(pp)|, 100)) }
function SEvs(pp: Opt): seq<LE> { LineEvals(SLines(pp), SPol(pp)) }
function SAes(pp: Opt): seq<AE> { AdjEvals(SAdj(pp)) }
function SApl(pp: Opt): seq<J> { var ap := Applied(SDoc(pp)); if ap.Some? then ap.v.a[..Min(|ap.v.a|, 100)] else [] }
predicate Live(pp: Opt) { SModeOk(pp) && IsObj(Mem(Base(pp), U("document"))) && SPol(pp) in Policies() && Scan(Pre(SDoc(pp), 1), 0).NoText? }
function SSum(s: seq<int>): int decreases |s| { if |s| == 0 then 0 else s[0] + SSum(s[1..]) }
function NOf(m: MInt): int { if m.AnInt? then m.n else 0 }
function TOf(m: MText): seq<int> { if m.AText? then m.t else [] }
function NPq(s: seq<LR>): int decreases |s| { if |s| == 0 then 0 else NPq(s[..|s| - 1]) + (if s[|s| - 1].pqok.ABool? then 1 else 0) }
function NSk(s: seq<LR>): int decreases |s| { if |s| == 0 then 0 else NSk(s[..|s| - 1]) + (if s[|s| - 1].skip.AText? then 1 else 0) }
function LItem(line: J): Opt { var it := Mem(line, U("item")); if IsObj(it) then it else None }
function LProd(line: J): int { IntOf(MemO(LItem(line), U("price"))) * IntOf(Mem(line, U("quantity"))) }
function LScale(line: J): nat { var sc := MemO(MemO(LItem(line), U("quantity_unit")), U("scale")); if sc.Some? && IntOf(sc) >= 0 then IntOf(sc) as nat else 0 }
predicate RoundOk(c: int, n: int, d: int, pol: seq<int>) {
  var m := c * d;
  if pol == U("floor") then m <= n < m + d
  else if pol == U("ceil") then m - d < n <= m
  else if pol == U("half_up") then 2 * m - d <= 2 * n < 2 * m + d
  else if pol == U("half_down") then 2 * m - d < 2 * n <= 2 * m + d
  else 2 * m - d <= 2 * n <= 2 * m + d && ((2 * n == 2 * m - d || 2 * n == 2 * m + d) ==> c % 2 == 0)
}
function STrunc(pp: Opt): bool { |STop(pp)| > 100 || |SLines(pp)| > 500 || (SOrder(pp) && (|SAdj(pp)| > 200 || ATrunc(SAes(pp)))) }
function SDecl(pp: Opt): MInt { var t := LastOf(SRecs(pp), U("total")); if t.Some'? then AnInt(t.x.amount) else NoInt }
function SRoll(pp: Opt): seq<Viol> {
  var sub := LastOf(SRecs(pp), U("subtotal")); var pu := LPush(SEvs(pp)); var s := SSum(pu);
  if sub.None'? || sub.x.sv || pu == [] || |STop(pp)| > 100 || |SLines(pp)| > 500 then []
  else if s > MAXM || s < -MAXM then [Viol(U("$.totals"), U("SUBTOTAL_SUM_OUT_OF_RANGE"), U("the line subtotals sum beyond 2^53-1 and cannot equal the declared subtotal entry"))]
  else if s == sub.x.amount then [] else [Viol(U("$.totals"), U("SUBTOTAL_ROLLUP_MISMATCH"), U("the reconciled line subtotals sum to ") + IntText(s) + U(", not the declared document subtotal ") + IntText(sub.x.amount))]
}
function SRefV(pp: Opt): seq<Viol> {
  var nets := ANets(SAes(pp)); var net := SSum(nets); var paid := NOf(SDecl(pp)); var back := if net < 0 then -net else 0;
  if nets == [] || STrunc(pp) then []
  else if net > MAXM || net < -MAXM then [Viol(U("$.adjustments"), U("TOTALS_SUM_OUT_OF_RANGE"), U("the adjustment totals sum beyond 2^53-1 minor units, so no net refunded amount can be emitted as a safe integer"))]
  else if back <= paid then [] else [Viol(U("$.adjustments"), U("REFUND_EXCEEDS_TOTAL"), U("net refunded (") + IntText(back) + U(") exceeds the declared order total paid (") + IntText(paid) + U(") (adjustment.json: negative adjustment totals are money returned to the buyer)"))]
}
function SRefusal(pp: Opt): MText {
  var d := SDoc(pp);
  var top := Reconcile(STop(pp), U("$.totals"), true);
  var li := Mem(d, U("line_items"));
  var ad := Mem(d, U("adjustments"));
  if !SModeOk(pp) then AText(U("MODE_INVALID"))
  else if !IsObj(Mem(Base(pp), U("document"))) then AText(U("DOCUMENT_NOT_OBJECT"))
  else if SPol(pp) !in Policies() then AText(U("ROUNDING_INVALID"))
  else if Scan(Pre(d, 1), 0).AText? then NoText
  else if !IsArr(Mem(d, U("totals"))) then AText(U("TOTALS_NOT_ARRAY"))
  else if top.RRefuse? then AText(top.code)
  else if li.Some? && !li.v.JArr? then AText(U("LINE_ITEMS_NOT_ARRAY"))
  else if LFirstRefuse(SEvs(pp)).AText? then LFirstRefuse(SEvs(pp))
  else if SOrder(pp) then (if ad.Some? && !ad.v.JArr? then AText(U("ADJUSTMENTS_NOT_ARRAY")) else AFirstRefuse(SAes(pp)))
  else if DUnsafe(SApl(pp)) then AText(U("AMOUNT_NOT_INTEGER")) else NoText
}

// ---- lemmas ----
lemma SumL(s: seq<int>, acc: int) ensures SumAcc(s, acc) == acc + SSum(s) decreases |s| { if |s| > 0 { SumL(s[1..], acc + s[0]); } }
lemma CountLast(rs: seq<TE>, t: seq<int>) ensures CountType(rs, t) > 0 ==> LastOf(rs, t).Some'? decreases |rs| { if |rs| > 0 { CountLast(rs[1..], t); } }
lemma RecL(es: seq<J>, pre: seq<int>, strict: bool)
  ensures var rs := Recs(es, pre, Min(|es|, 100)); var ra := Reconcile(es, pre, strict); ra.RA? ==> ra.trunc == (|es| > 100) && ra.sub == LastOf(rs, U("subtotal")) && ra.declared == (if LastOf(rs, U("total")).Some'? then AnInt(LastOf(rs, U("total")).x.amount) else NoInt) && (ra.idok.ABool? ==> ra.declared.AnInt? && (ra.idok.b <==> ra.computed == ra.declared)) && (strict ==> ra.declared.AnInt? && ra.computed == (if Unknown(rs, []) == [] && Abs(SSum(KnownAmts(rs))) <= MAXM then AnInt(SSum(KnownAmts(rs))) else NoInt) && (ra.idok.NoBool? <==> Unknown(rs, []) != []))
{ reveal Reconcile(); var rs := Recs(es, pre, Min(|es|, 100)); CountLast(rs, U("total")); SumL(KnownAmts(rs), 0); }
lemma RoundL(n: int, d: int, pol: seq<int>) requires n >= 0 && d >= 1 ensures RoundOk(n / d + Incr(n / d, n % d, d, pol), n, d, pol) {
  var q, r := n / d, n % d;
  assert n == q * d + r && 0 <= r < d;
  assert (q + 1) * d == q * d + d;
}
lemma LineL(line: J, i: nat, pol: seq<int>)
  ensures var e := LineEval(line, i, pol); e.LE? ==> e.lr.idx == i && e.lr.path == IP(U("$.line_items"), i) && e.lr.pqok == (if e.lr.scomp.AnInt? then ABool(e.lr.scomp == e.lr.sdecl) else NoBool) && (e.ex <==> e.lr.rhere.AText?) && (e.lr.rhere.AText? <==> e.lr.scomp.AnInt? && LProd(line) % Pow10(LScale(line)) != 0) && (e.lr.rhere.AText? ==> e.lr.rhere.t == pol) && (e.lr.scomp.AnInt? ==> RoundOk(e.lr.scomp.n, LProd(line), Pow10(LScale(line)), pol))
{
  reveal LineEval();
  var e := LineEval(line, i, pol);
  if e.LE? && e.lr.scomp.AnInt? {
    var pr, qy := IntOf(MemO(LItem(line), U("price"))), IntOf(Mem(line, U("quantity")));
    assert pr >= 0 && qy >= 1;
    assert pr * qy >= 0;
    RoundL(LProd(line), Pow10(LScale(line)), pol);
  }
}
lemma LRsIn(es: seq<LE>, k: nat) requires k < |LRs(es)| ensures exists j :: 0 <= j < |es| && es[j].LE? && LRs(es)[k] == es[j].lr decreases |es| {
  assert |es| > 0;
  assert LRs(es) == (if es[0].LE? then [es[0].lr] else []) + LRs(es[1..]);
  if es[0].LE? && k == 0 { assert es[0].LE? && LRs(es)[0] == es[0].lr; }
  else {
    var k' := if es[0].LE? then k - 1 else k;
    LRsIn(es[1..], k');
    var j :| 0 <= j < |es[1..]| && es[1..][j].LE? && LRs(es[1..])[k'] == es[1..][j].lr;
    assert es[j + 1] == es[1..][j];
  }
}
lemma LRsLen(es: seq<LE>) ensures |LRs(es)| <= |es| decreases |es| { if |es| > 0 { LRsLen(es[1..]); } }
lemma CPqApp(s: seq<LR>, t: seq<LR>) ensures CountPq(s + t) == CountPq(s) + CountPq(t) decreases |s| { if |s| == 0 { assert s + t == t; } else { assert (s + t)[1..] == s[1..] + t; CPqApp(s[1..], t); } }
lemma NPqL(s: seq<LR>) ensures NPq(s) == CountPq(s) decreases |s| { if |s| > 0 { NPqL(s[..|s| - 1]); CPqApp(s[..|s| - 1], [s[|s| - 1]]); assert s[..|s| - 1] + [s[|s| - 1]] == s; } }
lemma CSkApp(s: seq<LR>, t: seq<LR>) ensures CountSkip(s + t) == CountSkip(s) + CountSkip(t) decreases |s| { if |s| == 0 { assert s + t == t; } else { assert (s + t)[1..] == s[1..] + t; CSkApp(s[1..], t); } }
lemma NSkL(s: seq<LR>) ensures NSk(s) == CountSkip(s) decreases |s| { if |s| > 0 { NSkL(s[..|s| - 1]); CSkApp(s[..|s| - 1], [s[|s| - 1]]); assert s[..|s| - 1] + [s[|s| - 1]] == s; } }
lemma AnyCons(a: LR, t: seq<LR>) ensures (exists k :: 0 <= k < |[a] + t| && ([a] + t)[k].rhere.AText?) <==> (a.rhere.AText? || exists k :: 0 <= k < |t| && t[k].rhere.AText?) {
  var r := [a] + t;
  if a.rhere.AText? { assert r[0].rhere.AText?; }
  if exists k :: 0 <= k < |t| && t[k].rhere.AText? { var k :| 0 <= k < |t| && t[k].rhere.AText?; assert r[k + 1] == t[k]; }
  if exists k :: 0 <= k < |r| && r[k].rhere.AText? { var k :| 0 <= k < |r| && r[k].rhere.AText?; if k > 0 { assert t[k - 1] == r[k]; } }
}
lemma LExL(es: seq<LE>) requires forall j :: 0 <= j < |es| && es[j].LE? ==> (es[j].ex <==> es[j].lr.rhere.AText?) ensures LEx(es) <==> exists k :: 0 <= k < |LRs(es)| && LRs(es)[k].rhere.AText? decreases |es| {
  if |es| > 0 {
    forall j | 0 <= j < |es[1..]| && es[1..][j].LE? ensures (es[1..][j].ex <==> es[1..][j].lr.rhere.AText?) { assert es[1..][j] == es[j + 1]; }
    LExL(es[1..]);
    if es[0].LE? { assert LRs(es) == [es[0].lr] + LRs(es[1..]); AnyCons(es[0].lr, LRs(es[1..])); }
    else { assert LRs(es) == LRs(es[1..]); }
  }
}
predicate LROk(r: LR, ls: seq<J>, pol: seq<int>) {
  0 <= r.idx < Min(|ls|, 500) && r.path == IP(U("$.line_items"), r.idx) && r.pqok == (if r.scomp.AnInt? then ABool(r.scomp == r.sdecl) else NoBool) && (r.rhere.AText? <==> r.scomp.AnInt? && LProd(ls[r.idx]) % Pow10(LScale(ls[r.idx])) != 0) && (r.rhere.AText? ==> r.rhere.t == pol) && (r.scomp.AnInt? ==> RoundOk(r.scomp.n, LProd(ls[r.idx]), Pow10(LScale(ls[r.idx])), pol))
}
lemma LRsOkG(es: seq<LE>, ls: seq<J>, pol: seq<int>) requires forall j :: 0 <= j < |es| && es[j].LE? ==> LROk(es[j].lr, ls, pol) ensures forall k :: 0 <= k < |LRs(es)| ==> LROk(LRs(es)[k], ls, pol) decreases |es| {
  if |es| > 0 {
    forall j | 0 <= j < |es[1..]| && es[1..][j].LE? ensures LROk(es[1..][j].lr, ls, pol) { assert es[1..][j] == es[j + 1]; }
    LRsOkG(es[1..], ls, pol);
    assert LRs(es) == (if es[0].LE? then [es[0].lr] else []) + LRs(es[1..]);
  }
}
lemma LRsOk(ls: seq<J>, pol: seq<int>) ensures forall k :: 0 <= k < |LRs(LineEvals(ls, pol))| ==> LROk(LRs(LineEvals(ls, pol))[k], ls, pol) {
  var es := LineEvals(ls, pol);
  forall j | 0 <= j < |es| && es[j].LE? ensures LROk(es[j].lr, ls, pol) { LineL(ls[j], j, pol); }
  LRsOkG(es, ls, pol);
}
lemma LiveEq(pp: Opt) requires Compute(pp).refusal.NoText? && Live(pp)
  ensures TopOk(Reconcile(STop(pp), U("$.totals"), true))
  ensures Compute(pp) == (if SOrder(pp) then OrderOut(ModeOf(Base(pp)).s, SPol(pp), SDoc(pp), Reconcile(STop(pp), U("$.totals"), true), SLines(pp), SEvs(pp)) else CheckOut(ModeOf(Base(pp)).s, SPol(pp), SDoc(pp), Reconcile(STop(pp), U("$.totals"), true), SLines(pp), SEvs(pp)))
{ reveal Compute(), Stage(); }
lemma RowCodesL(rs: seq<Row>) ensures RowCodes(rs) > 0 <==> exists k :: 0 <= k < |rs| && rs[k].code.AText? decreases |rs| {
  if |rs| > 0 { RowCodesL(rs[1..]); if RowCodes(rs[1..]) > 0 { var k :| 0 <= k < |rs[1..]| && rs[1..][k].code.AText?; assert rs[k + 1].code.AText?; } if exists k :: 0 <= k < |rs| && rs[k].code.AText? { var k :| 0 <= k < |rs| && rs[k].code.AText?; if k > 0 { assert rs[1..][k - 1].code.AText?; } } }
}

// ---- witness lemmas ----
lemma WitnessRound() ensures Incr(3, 9, 10, U("floor")) == 0 && Incr(3, 3, 10, U("ceil")) == 1 && Incr(2, 5, 10, U("half_up")) == 1 && Incr(2, 5, 10, U("half_down")) == 0 && Incr(0, 5, 10, U("half_even")) == 0 && Incr(1, 5, 10, U("half_even")) == 1 && RoundOk(2, 25, 10, U("floor")) && !RoundOk(3, 25, 10, U("floor")) && RoundOk(3, 25, 10, U("ceil")) {
  assert |U("floor")| == 5 && |U("ceil")| == 4 && |U("half_up")| == 7 && |U("half_down")| == 9 && |U("half_even")| == 9;
  assert U("half_even")[5] == 101 && U("half_down")[5] == 100;
}
lemma WitnessText() ensures IntText(-305) == [45, 51, 48, 53] && NatText(0) == [48] && SumOf([3, -5, 9]) == 7 && IP([36], 12) == [36, 91, 49, 50, 93] {}
lemma GShell(pp: Opt, o: Out) requires o == Compute(pp)
  ensures o.warnings == (if o.refusal.AText? then [U("INPUT_REFUSED")] else [])
  ensures o.refusal.AText? ==> o.verdict == U("INDETERMINATE") && o.currency.NoText? && !o.exercised && o.idok.NoBool? && o.declared.NoInt? && o.computed.NoInt? && o.lineCount == 0 && o.lines == [] && o.viols == [] && o.skipped == [] && o.inds == [] && !o.negTotal && o.da.DANull? && o.refunds.RNull? && o.evaluated == 0 && o.skippedCount == 0 && !o.truncated
  ensures o.refusal.AText? ==> o.notes == (if !SModeOk(pp) then [U("mode must be \"checkout\" or \"order\"")] else if IsObj(Mem(Base(pp), U("document"))) && SPol(pp) !in Policies() then [U("rounding must be one of: half_even, half_up, half_down, floor, ceil")] else [])
  ensures o.refusal == SRefusal(pp)
  ensures o.mode == (if SModeOk(pp) then AText(ModeOf(Base(pp)).s) else NoText)
  ensures o.rounding == (if SModeOk(pp) && IsObj(Mem(Base(pp), U("document"))) && SPol(pp) in Policies() then AText(SPol(pp)) else NoText)
  ensures o.refusal.NoText? && !Live(pp) ==> o.verdict == U("INDETERMINATE") && o.inds == [Ind(TOf(Scan(Pre(SDoc(pp), 1), 0)), BoundReason())] && o.viols == [] && o.skipped == [] && o.lines == [] && o.currency.NoText? && o.declared.NoInt? && o.computed.NoInt? && o.idok.NoBool? && !o.negTotal && !o.exercised && o.notes == [] && o.lineCount == 0 && o.da.DANull? && o.refunds.RNull? && o.evaluated == 0 && o.skippedCount == 0 && !o.truncated
{
  reveal Compute(), Stage();
}
lemma GRel(pp: Opt, o: Out) requires o == Compute(pp)
  ensures o.verdict == (if |o.viols| > 0 then U("MISMATCH") else if |o.inds| > 0 || |o.skipped| > 0 || o.truncated || o.idok.NoBool? then U("INDETERMINATE") else U("RECONCILED"))
  ensures o.negTotal == (o.declared.AnInt? && o.declared.n < 0)
  ensures |o.lines| <= o.lineCount
  ensures o.refusal.NoText? && Live(pp) ==> o.declared == SDecl(pp)
  ensures o.refusal.NoText? && Live(pp) ==> o.lineCount == |SLines(pp)|
  ensures o.refusal.NoText? && Live(pp) ==> o.currency == (if Mem(SDoc(pp), U("currency")).Some? && Mem(SDoc(pp), U("currency")).v.JStr? && |Mem(SDoc(pp), U("currency")).v.s| <= 16 then AText(Mem(SDoc(pp), U("currency")).v.s) else NoText)
  ensures o.refusal.NoText? && Live(pp) ==> o.lines == LRs(SEvs(pp))
  ensures o.refusal.NoText? && Live(pp) ==> o.truncated == STrunc(pp)
  ensures o.refusal.NoText? && Live(pp) ==> o.notes == (if o.negTotal then [NegNote()] else []) + (if o.exercised then [RNote()] else []) + (if SOrder(pp) && Mem(SDoc(pp), U("adjustments")).None? then [NENote()] else [])
{
  GShell(pp, o); if o.refusal.NoText? && Live(pp) { LiveEq(pp); if SOrder(pp) { reveal OrderOut(); } else { reveal CheckOut(); } LRsLen(SEvs(pp)); RecL(STop(pp), U("$.totals"), true); }
}
lemma GViols(pp: Opt, o: Out) requires o == Compute(pp)
  ensures o.refusal.NoText? && Live(pp) ==> o.viols == RV(Reconcile(STop(pp), U("$.totals"), true)) + LViols(SEvs(pp)) + SRoll(pp) + (if SOrder(pp) then AViols(SAes(pp)) + SRefV(pp) else [])
{
  if o.refusal.NoText? && Live(pp) { LiveEq(pp); if SOrder(pp) { reveal OrderOut(); } else { reveal CheckOut(); } RecL(STop(pp), U("$.totals"), true); SumL(LPush(SEvs(pp)), 0); SumL(ANets(SAes(pp)), 0); }
}
lemma GInds(pp: Opt, o: Out) requires o == Compute(pp)
  ensures o.refusal.NoText? && Live(pp) ==> o.inds == RI(Reconcile(STop(pp), U("$.totals"), true)) + (if |SLines(pp)| > 500 then [Ind(U("INPUT_BOUND_EXCEEDED"), U("line_items exceed the declared bound of 500"))] else []) + LInds(SEvs(pp)) + (if SOrder(pp) then (if |SAdj(pp)| > 200 then [Ind(U("INPUT_BOUND_EXCEEDED"), U("adjustments exceed the declared bound of 200"))] else []) + AInds(SAes(pp)) else [])
{
  if o.refusal.NoText? && Live(pp) { LiveEq(pp); if SOrder(pp) { reveal OrderOut(); } else { reveal CheckOut(); } RecL(STop(pp), U("$.totals"), true); }
}
lemma GSkips(pp: Opt, o: Out) requires o == Compute(pp)
  ensures o.refusal.NoText? && Live(pp) ==> o.skipped == LSkips(SEvs(pp)) + (if SOrder(pp) then ASkips(SAes(pp)) else [])
{
  if o.refusal.NoText? && Live(pp) { LiveEq(pp); if SOrder(pp) { reveal OrderOut(); } else { reveal CheckOut(); } RecL(STop(pp), U("$.totals"), true); }
}
lemma GRefunds(pp: Opt, o: Out) requires o == Compute(pp)
  ensures o.refusal.NoText? && Live(pp) ==> o.refunds == (if !SOrder(pp) then RNull else if ANets(SAes(pp)) == [] || o.truncated || Abs(SSum(ANets(SAes(pp)))) > MAXM then Refunds(NoInt, o.declared, NoBool) else Refunds(AnInt(-SSum(ANets(SAes(pp)))), o.declared, ABool((if SSum(ANets(SAes(pp))) < 0 then -SSum(ANets(SAes(pp))) else 0) <= NOf(o.declared))))
{
  if o.refusal.NoText? && Live(pp) { LiveEq(pp); if SOrder(pp) { reveal OrderOut(); } else { reveal CheckOut(); } RecL(STop(pp), U("$.totals"), true); SumL(ANets(SAes(pp)), 0); }
}
lemma GDA(pp: Opt, o: Out) requires o == Compute(pp)
  ensures o.refusal.NoText? && Live(pp) ==> o.da == (if SOrder(pp) then OrderDA() else if Applied(SDoc(pp)).None? then NoDA() else DAApplied(if exists k :: 0 <= k < |DRows(SApl(pp))| && DRows(SApl(pp))[k].code.AText? then U("REPORTED") else U("REPORTED_NO_CODES"), DRows(SApl(pp)), if Abs(SSum(RowAmts(DRows(SApl(pp))))) <= MAXM then AnInt(SSum(RowAmts(DRows(SApl(pp))))) else NoInt, DANoteText()))
{
  if o.refusal.NoText? && Live(pp) { LiveEq(pp); if SOrder(pp) { reveal OrderOut(); } else { reveal CheckOut(); } var rows := DRows(SApl(pp)); SumL(RowAmts(rows), 0); RowCodesL(rows); }
}
lemma GNum1(pp: Opt, o: Out) requires o == Compute(pp)
  ensures o.idok.ABool? ==> o.declared.AnInt? && (o.idok.b <==> o.computed == o.declared)
  ensures o.refusal.NoText? && Live(pp) ==> o.computed == (if Unknown(SRecs(pp), []) == [] && Abs(SSum(KnownAmts(SRecs(pp)))) <= MAXM then AnInt(SSum(KnownAmts(SRecs(pp)))) else NoInt)
  ensures o.refusal.NoText? && Live(pp) ==> (o.idok.NoBool? <==> Unknown(SRecs(pp), []) != [])
{
  GShell(pp, o); if o.refusal.NoText? && Live(pp) { LiveEq(pp); if SOrder(pp) { reveal OrderOut(); } else { reveal CheckOut(); } RecL(STop(pp), U("$.totals"), true); }
}
lemma GNum2(pp: Opt, o: Out) requires o == Compute(pp)
  ensures o.evaluated == NPq(o.lines) + (if o.idok.ABool? then 1 else 0)
{
  NPqL(o.lines); GShell(pp, o); if o.refusal.NoText? && Live(pp) { LiveEq(pp); if SOrder(pp) { reveal OrderOut(); } else { reveal CheckOut(); } }
}
lemma GNum5(pp: Opt, o: Out) requires o == Compute(pp)
  ensures o.refusal.NoText? && Live(pp) ==> o.skippedCount == |LSkips(SEvs(pp))| + NSk(o.lines)
{
  NSkL(o.lines); if o.refusal.NoText? && Live(pp) { LiveEq(pp); if SOrder(pp) { reveal OrderOut(); } else { reveal CheckOut(); } }
}
lemma GNum3(pp: Opt, o: Out) requires o == Compute(pp)
  ensures o.exercised == (exists k :: 0 <= k < |o.lines| && o.lines[k].rhere.AText?)
{
  GShell(pp, o); if o.refusal.NoText? && Live(pp) { LiveEq(pp); if SOrder(pp) { reveal OrderOut(); } else { reveal CheckOut(); } 
    var es := SEvs(pp); var ls := SLines(pp); var pol := SPol(pp);
    forall j | 0 <= j < |es| && es[j].LE? ensures (es[j].ex <==> es[j].lr.rhere.AText?) { LineL(ls[j], j, pol); }
    LExL(es);
    assert o.lines == LRs(es) && o.exercised == LEx(es);
    if o.exercised { var k :| 0 <= k < |LRs(es)| && LRs(es)[k].rhere.AText?; assert o.lines[k].rhere.AText?; }
    if exists k :: 0 <= k < |o.lines| && o.lines[k].rhere.AText? { var k :| 0 <= k < |o.lines| && o.lines[k].rhere.AText?; assert LRs(es)[k].rhere.AText?; }
  }
}
lemma GNum4(pp: Opt, o: Out) requires o == Compute(pp)
  ensures o.refusal.NoText? && Live(pp) ==> forall k :: 0 <= k < |o.lines| ==> 0 <= o.lines[k].idx < Min(|SLines(pp)|, 500) && o.lines[k].path == IP(U("$.line_items"), o.lines[k].idx) && o.lines[k].pqok == (if o.lines[k].scomp.AnInt? then ABool(o.lines[k].scomp == o.lines[k].sdecl) else NoBool) && (o.lines[k].rhere.AText? <==> o.lines[k].scomp.AnInt? && LProd(SLines(pp)[o.lines[k].idx]) % Pow10(LScale(SLines(pp)[o.lines[k].idx])) != 0) && (o.lines[k].rhere.AText? ==> o.lines[k].rhere.t == SPol(pp)) && (o.lines[k].scomp.AnInt? ==> RoundOk(o.lines[k].scomp.n, LProd(SLines(pp)[o.lines[k].idx]), Pow10(LScale(SLines(pp)[o.lines[k].idx])), SPol(pp)))
{
  if o.refusal.NoText? && Live(pp) { GRel(pp, o); LRsOk(SLines(pp), SPol(pp)); }
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.warnings == (if o.refusal.AText? then [U("INPUT_REFUSED")] else [])
  ensures o.refusal.AText? ==> o.verdict == U("INDETERMINATE") && o.currency.NoText? && !o.exercised && o.idok.NoBool? && o.declared.NoInt? && o.computed.NoInt? && o.lineCount == 0 && o.lines == [] && o.viols == [] && o.skipped == [] && o.inds == [] && !o.negTotal && o.da.DANull? && o.refunds.RNull? && o.evaluated == 0 && o.skippedCount == 0 && !o.truncated
  ensures o.refusal.AText? ==> o.notes == (if !SModeOk(pp) then [U("mode must be \"checkout\" or \"order\"")] else if IsObj(Mem(Base(pp), U("document"))) && SPol(pp) !in Policies() then [U("rounding must be one of: half_even, half_up, half_down, floor, ceil")] else [])
  ensures o.refusal == SRefusal(pp)
  ensures o.mode == (if SModeOk(pp) then AText(ModeOf(Base(pp)).s) else NoText)
  ensures o.rounding == (if SModeOk(pp) && IsObj(Mem(Base(pp), U("document"))) && SPol(pp) in Policies() then AText(SPol(pp)) else NoText)
  ensures o.refusal.NoText? && !Live(pp) ==> o.verdict == U("INDETERMINATE") && o.inds == [Ind(TOf(Scan(Pre(SDoc(pp), 1), 0)), BoundReason())] && o.viols == [] && o.skipped == [] && o.lines == [] && o.currency.NoText? && o.declared.NoInt? && o.computed.NoInt? && o.idok.NoBool? && !o.negTotal && !o.exercised && o.notes == [] && o.lineCount == 0 && o.da.DANull? && o.refunds.RNull? && o.evaluated == 0 && o.skippedCount == 0 && !o.truncated
  ensures o.verdict == (if |o.viols| > 0 then U("MISMATCH") else if |o.inds| > 0 || |o.skipped| > 0 || o.truncated || o.idok.NoBool? then U("INDETERMINATE") else U("RECONCILED"))
  ensures o.negTotal == (o.declared.AnInt? && o.declared.n < 0)
  ensures |o.lines| <= o.lineCount
  ensures o.refusal.NoText? && Live(pp) ==> o.declared == SDecl(pp)
  ensures o.refusal.NoText? && Live(pp) ==> o.lineCount == |SLines(pp)|
  ensures o.refusal.NoText? && Live(pp) ==> o.currency == (if Mem(SDoc(pp), U("currency")).Some? && Mem(SDoc(pp), U("currency")).v.JStr? && |Mem(SDoc(pp), U("currency")).v.s| <= 16 then AText(Mem(SDoc(pp), U("currency")).v.s) else NoText)
  ensures o.refusal.NoText? && Live(pp) ==> o.lines == LRs(SEvs(pp))
  ensures o.refusal.NoText? && Live(pp) ==> o.truncated == STrunc(pp)
  ensures o.refusal.NoText? && Live(pp) ==> o.notes == (if o.negTotal then [NegNote()] else []) + (if o.exercised then [RNote()] else []) + (if SOrder(pp) && Mem(SDoc(pp), U("adjustments")).None? then [NENote()] else [])
  ensures o.refusal.NoText? && Live(pp) ==> o.viols == RV(Reconcile(STop(pp), U("$.totals"), true)) + LViols(SEvs(pp)) + SRoll(pp) + (if SOrder(pp) then AViols(SAes(pp)) + SRefV(pp) else [])
  ensures o.refusal.NoText? && Live(pp) ==> o.inds == RI(Reconcile(STop(pp), U("$.totals"), true)) + (if |SLines(pp)| > 500 then [Ind(U("INPUT_BOUND_EXCEEDED"), U("line_items exceed the declared bound of 500"))] else []) + LInds(SEvs(pp)) + (if SOrder(pp) then (if |SAdj(pp)| > 200 then [Ind(U("INPUT_BOUND_EXCEEDED"), U("adjustments exceed the declared bound of 200"))] else []) + AInds(SAes(pp)) else [])
  ensures o.refusal.NoText? && Live(pp) ==> o.skipped == LSkips(SEvs(pp)) + (if SOrder(pp) then ASkips(SAes(pp)) else [])
  ensures o.refusal.NoText? && Live(pp) ==> o.refunds == (if !SOrder(pp) then RNull else if ANets(SAes(pp)) == [] || o.truncated || Abs(SSum(ANets(SAes(pp)))) > MAXM then Refunds(NoInt, o.declared, NoBool) else Refunds(AnInt(-SSum(ANets(SAes(pp)))), o.declared, ABool((if SSum(ANets(SAes(pp))) < 0 then -SSum(ANets(SAes(pp))) else 0) <= NOf(o.declared))))
  ensures o.refusal.NoText? && Live(pp) ==> o.da == (if SOrder(pp) then OrderDA() else if Applied(SDoc(pp)).None? then NoDA() else DAApplied(if exists k :: 0 <= k < |DRows(SApl(pp))| && DRows(SApl(pp))[k].code.AText? then U("REPORTED") else U("REPORTED_NO_CODES"), DRows(SApl(pp)), if Abs(SSum(RowAmts(DRows(SApl(pp))))) <= MAXM then AnInt(SSum(RowAmts(DRows(SApl(pp))))) else NoInt, DANoteText()))
  ensures o.idok.ABool? ==> o.declared.AnInt? && (o.idok.b <==> o.computed == o.declared)
  ensures o.refusal.NoText? && Live(pp) ==> o.computed == (if Unknown(SRecs(pp), []) == [] && Abs(SSum(KnownAmts(SRecs(pp)))) <= MAXM then AnInt(SSum(KnownAmts(SRecs(pp)))) else NoInt)
  ensures o.refusal.NoText? && Live(pp) ==> (o.idok.NoBool? <==> Unknown(SRecs(pp), []) != [])
  ensures o.evaluated == NPq(o.lines) + (if o.idok.ABool? then 1 else 0)
  ensures o.refusal.NoText? && Live(pp) ==> o.skippedCount == |LSkips(SEvs(pp))| + NSk(o.lines)
  ensures o.exercised == (exists k :: 0 <= k < |o.lines| && o.lines[k].rhere.AText?)
  ensures o.refusal.NoText? && Live(pp) ==> forall k :: 0 <= k < |o.lines| ==> 0 <= o.lines[k].idx < Min(|SLines(pp)|, 500) && o.lines[k].path == IP(U("$.line_items"), o.lines[k].idx) && o.lines[k].pqok == (if o.lines[k].scomp.AnInt? then ABool(o.lines[k].scomp == o.lines[k].sdecl) else NoBool) && (o.lines[k].rhere.AText? <==> o.lines[k].scomp.AnInt? && LProd(SLines(pp)[o.lines[k].idx]) % Pow10(LScale(SLines(pp)[o.lines[k].idx])) != 0) && (o.lines[k].rhere.AText? ==> o.lines[k].rhere.t == SPol(pp)) && (o.lines[k].scomp.AnInt? ==> RoundOk(o.lines[k].scomp.n, LProd(SLines(pp)[o.lines[k].idx]), Pow10(LScale(SLines(pp)[o.lines[k].idx])), SPol(pp)))
{
  o := Compute(pp);
  GShell(pp, o); GRel(pp, o); GViols(pp, o); GInds(pp, o); GSkips(pp, o); GRefunds(pp, o); GDA(pp, o); GNum1(pp, o); GNum2(pp, o); GNum5(pp, o); GNum3(pp, o); GNum4(pp, o);
}
method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}
method AssertSpec(pp: Opt)
{ hide *; reveal Base, IP, LProd, LScale, Live, Min, ModeOf, Pow10, RoundOk, SLines, SModeOk, SPol, U;
  var o := TwinCompute(pp);
  assert o.warnings == (if o.refusal.AText? then [U("INPUT_REFUSED")] else []);
  assert o.refusal.AText? ==> o.verdict == U("INDETERMINATE") && o.currency.NoText? && !o.exercised && o.idok.NoBool? && o.declared.NoInt? && o.computed.NoInt? && o.lineCount == 0 && o.lines == [] && o.viols == [] && o.skipped == [] && o.inds == [] && !o.negTotal && o.da.DANull? && o.refunds.RNull? && o.evaluated == 0 && o.skippedCount == 0 && !o.truncated;
  assert o.refusal.AText? ==> o.notes == (if !SModeOk(pp) then [U("mode must be \"checkout\" or \"order\"")] else if IsObj(Mem(Base(pp), U("document"))) && SPol(pp) !in Policies() then [U("rounding must be one of: half_even, half_up, half_down, floor, ceil")] else []);
  assert o.refusal == SRefusal(pp);
  assert o.mode == (if SModeOk(pp) then AText(ModeOf(Base(pp)).s) else NoText);
  assert o.rounding == (if SModeOk(pp) && IsObj(Mem(Base(pp), U("document"))) && SPol(pp) in Policies() then AText(SPol(pp)) else NoText);
  assert o.refusal.NoText? && !Live(pp) ==> o.verdict == U("INDETERMINATE") && o.inds == [Ind(TOf(Scan(Pre(SDoc(pp), 1), 0)), BoundReason())] && o.viols == [] && o.skipped == [] && o.lines == [] && o.currency.NoText? && o.declared.NoInt? && o.computed.NoInt? && o.idok.NoBool? && !o.negTotal && !o.exercised && o.notes == [] && o.lineCount == 0 && o.da.DANull? && o.refunds.RNull? && o.evaluated == 0 && o.skippedCount == 0 && !o.truncated;
  assert o.verdict == (if |o.viols| > 0 then U("MISMATCH") else if |o.inds| > 0 || |o.skipped| > 0 || o.truncated || o.idok.NoBool? then U("INDETERMINATE") else U("RECONCILED"));
  assert o.negTotal == (o.declared.AnInt? && o.declared.n < 0);
  assert |o.lines| <= o.lineCount;
  assert o.refusal.NoText? && Live(pp) ==> o.declared == SDecl(pp);
  assert o.refusal.NoText? && Live(pp) ==> o.lineCount == |SLines(pp)|;
  assert o.refusal.NoText? && Live(pp) ==> o.currency == (if Mem(SDoc(pp), U("currency")).Some? && Mem(SDoc(pp), U("currency")).v.JStr? && |Mem(SDoc(pp), U("currency")).v.s| <= 16 then AText(Mem(SDoc(pp), U("currency")).v.s) else NoText);
  assert o.refusal.NoText? && Live(pp) ==> o.lines == LRs(SEvs(pp));
  assert o.refusal.NoText? && Live(pp) ==> o.truncated == STrunc(pp);
  assert o.refusal.NoText? && Live(pp) ==> o.notes == (if o.negTotal then [NegNote()] else []) + (if o.exercised then [RNote()] else []) + (if SOrder(pp) && Mem(SDoc(pp), U("adjustments")).None? then [NENote()] else []);
  assert o.refusal.NoText? && Live(pp) ==> o.viols == RV(Reconcile(STop(pp), U("$.totals"), true)) + LViols(SEvs(pp)) + SRoll(pp) + (if SOrder(pp) then AViols(SAes(pp)) + SRefV(pp) else []);
  assert o.refusal.NoText? && Live(pp) ==> o.inds == RI(Reconcile(STop(pp), U("$.totals"), true)) + (if |SLines(pp)| > 500 then [Ind(U("INPUT_BOUND_EXCEEDED"), U("line_items exceed the declared bound of 500"))] else []) + LInds(SEvs(pp)) + (if SOrder(pp) then (if |SAdj(pp)| > 200 then [Ind(U("INPUT_BOUND_EXCEEDED"), U("adjustments exceed the declared bound of 200"))] else []) + AInds(SAes(pp)) else []);
  assert o.refusal.NoText? && Live(pp) ==> o.skipped == LSkips(SEvs(pp)) + (if SOrder(pp) then ASkips(SAes(pp)) else []);
  assert o.refusal.NoText? && Live(pp) ==> o.refunds == (if !SOrder(pp) then RNull else if ANets(SAes(pp)) == [] || o.truncated || Abs(SSum(ANets(SAes(pp)))) > MAXM then Refunds(NoInt, o.declared, NoBool) else Refunds(AnInt(-SSum(ANets(SAes(pp)))), o.declared, ABool((if SSum(ANets(SAes(pp))) < 0 then -SSum(ANets(SAes(pp))) else 0) <= NOf(o.declared))));
  assert o.refusal.NoText? && Live(pp) ==> o.da == (if SOrder(pp) then OrderDA() else if Applied(SDoc(pp)).None? then NoDA() else DAApplied(if exists k :: 0 <= k < |DRows(SApl(pp))| && DRows(SApl(pp))[k].code.AText? then U("REPORTED") else U("REPORTED_NO_CODES"), DRows(SApl(pp)), if Abs(SSum(RowAmts(DRows(SApl(pp))))) <= MAXM then AnInt(SSum(RowAmts(DRows(SApl(pp))))) else NoInt, DANoteText()));
  assert o.idok.ABool? ==> o.declared.AnInt? && (o.idok.b <==> o.computed == o.declared);
  assert o.refusal.NoText? && Live(pp) ==> o.computed == (if Unknown(SRecs(pp), []) == [] && Abs(SSum(KnownAmts(SRecs(pp)))) <= MAXM then AnInt(SSum(KnownAmts(SRecs(pp)))) else NoInt);
  assert o.refusal.NoText? && Live(pp) ==> (o.idok.NoBool? <==> Unknown(SRecs(pp), []) != []);
  assert o.evaluated == NPq(o.lines) + (if o.idok.ABool? then 1 else 0);
  assert o.refusal.NoText? && Live(pp) ==> o.skippedCount == |LSkips(SEvs(pp))| + NSk(o.lines);
  assert o.exercised == (exists k :: 0 <= k < |o.lines| && o.lines[k].rhere.AText?);
  assert o.refusal.NoText? && Live(pp) ==> forall k :: 0 <= k < |o.lines| ==> 0 <= o.lines[k].idx < Min(|SLines(pp)|, 500) && o.lines[k].path == IP(U("$.line_items"), o.lines[k].idx) && o.lines[k].pqok == (if o.lines[k].scomp.AnInt? then ABool(o.lines[k].scomp == o.lines[k].sdecl) else NoBool) && (o.lines[k].rhere.AText? <==> o.lines[k].scomp.AnInt? && LProd(SLines(pp)[o.lines[k].idx]) % Pow10(LScale(SLines(pp)[o.lines[k].idx])) != 0) && (o.lines[k].rhere.AText? ==> o.lines[k].rhere.t == SPol(pp)) && (o.lines[k].scomp.AnInt? ==> RoundOk(o.lines[k].scomp.n, LProd(SLines(pp)[o.lines[k].idx]), Pow10(LScale(SLines(pp)[o.lines[k].idx])), SPol(pp)));
}
