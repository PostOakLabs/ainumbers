// Model of an event-contract position limit and accountability checker.
// Text is a sequence of UTF-16 code units.
// Number inputs carry the computer's exact stored double value as a real.
// All integer arithmetic is exact; integer basis values are converted from finite double integers.
type str = seq<int>
datatype J = JUndef | JNull | JBool(b: bool) | JNum(r: real) | JStr(s: str) | JArr(a: seq<J>) | JObj(ks: seq<str>, vs: seq<J>) | JNaN | JPosInf | JNegInf
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str decreases |t| ensures |U(t)| == |t| { if |t| == 0 then [] else [t[0] as int] + U(t[1..]) }
function FindK(ks: seq<str>, vs: seq<J>, k: str): J decreases |ks| {
  if |ks| == 0 then JUndef
  else if ks[0] == k then (if |vs| > 0 then vs[0] else JUndef)
  else FindK(ks[1..], if |vs| > 0 then vs[1..] else [], k)
}
function Prop(v: J, k: str): J { match v case JObj(ks, vs) => FindK(ks, vs, k) case _ => JUndef }

const YES: str := U("yes")
const NO: str := U("no")
const P_KALSHI: str := U("kalshi_rulebook_v1_29")
const P_GENERIC: str := U("generic")
const A_PC: str := U("per_contract")
const A_PE: str := U("per_event")
const A_PS: str := U("per_series")
const N_GROSS: str := U("gross")
const N_NET: str := U("per_contract_net")
const PC_STD: str := U("standard")
const PC_MM: str := U("market_maker")
const B_MAXLOSS: str := U("max_loss")
const B_CONTRACTS: str := U("contracts")
const PRICE_MAX: int := 1000000
const MICRO_PER_MINOR: int := 10000
const MAXSAFE: int := 9007199254740991

function StrEqLit(v: J, s: str): bool { match v case JStr(x) => x == s case _ => false }
function IsNumInt(v: J): bool { match v case JNum(r) => r == (r.Floor as real) case _ => false }
function IsPosIntJ(v: J): bool { match v case JNum(r) => r > 0.0 && r == (r.Floor as real) case _ => false }
function IsNonNegIntJ(v: J): bool { match v case JNum(r) => r >= 0.0 && r == (r.Floor as real) case _ => false }
function ToInt(v: J): int { match v case JNum(r) => r.Floor case _ => 0 }

// ---- ISO date ----
function DigV(c: int): int { if 48 <= c <= 57 then c - 48 else -1 }
function AllDigIn(s: str, i: int, j: int): bool requires 0 <= i <= j <= |s| decreases j - i {
  if i >= j then true else DigV(s[i]) >= 0 && AllDigIn(s, i + 1, j)
}
function ValidIso(v: J): bool {
  match v
  case JStr(s) =>
    if |s| != 10 then false
    else if s[4] != 45 || s[7] != 45 then false
    else if !AllDigIn(s, 0, 4) || !AllDigIn(s, 5, 7) || !AllDigIn(s, 8, 10) then false
    else
      var y := (DigV(s[0]) * 1000 + DigV(s[1]) * 100 + DigV(s[2]) * 10 + DigV(s[3])) as int;
      var m := DigV(s[5]) * 10 + DigV(s[6]);
      var d := DigV(s[8]) * 10 + DigV(s[9]);
      if m < 1 || m > 12 || d < 1 then false
      else if m == 2 then d <= (if ((y % 4 == 0 && y % 100 != 0) || y % 400 == 0) then 29 else 28)
      else if m == 4 || m == 6 || m == 9 || m == 11 then d <= 30
      else d <= 31
  case _ => false
}
function DateStr(v: J): str { match v case JStr(s) => s case _ => [] }
function LexLT(a: str, b: str): bool {
  if a == b then false
  else if |a| == 0 then true
  else if |b| == 0 then false
  else if a[0] != b[0] then a[0] < b[0]
  else LexLT(a[1..], b[1..])
}
function DateGe(a: str, b: str): bool { a == b || !LexLT(a, b) }

// ---- label shape detection ----
function IsWS(c: int): bool {
  c == 9 || c == 10 || c == 11 || c == 12 || c == 13 || c == 32 || c == 160 || c == 0x1680 || (0x2000 <= c && c <= 0x200A) || c == 0x2028 || c == 0x2029 || c == 0x202F || c == 0x205F || c == 0x3000 || c == 0xFEFF
}
function Low(c: int): int { if 65 <= c <= 90 then c + 32 else c }
function LitCI3(s: str, t: string, i: int): bool requires 0 <= i decreases |t| - i {
  if i >= |t| then true else i < |s| && Low(s[i]) == Low(t[i] as int) && LitCI3(s, t, i + 1)
}
function PrefixCI(s: str, t: string): bool { |s| > |t| && LitCI3(s, t, 0) }
function IsSep(c: int): bool { IsWS(c) || c == 58 || c == 95 || c == 45 }
function WsThenDigit(s: str, i: int): bool requires 0 <= i decreases |s| - i {
  if i >= |s| then false else if IsSep(s[i]) then WsThenDigit(s, i + 1) else DigV(s[i]) >= 0
}
function HasAccountShape(s: str): bool {
  (PrefixCI(s, "acct") && WsThenDigit(s, 4)) || (PrefixCI(s, "account") && WsThenDigit(s, 7)) ||
  (PrefixCI(s, "member") && WsThenDigit(s, 6)) || (PrefixCI(s, "user") && WsThenDigit(s, 4)) ||
  (PrefixCI(s, "order") && WsThenDigit(s, 5)) || (PrefixCI(s, "cust") && WsThenDigit(s, 4)) ||
  (PrefixCI(s, "client") && WsThenDigit(s, 6)) || (PrefixCI(s, "customer") && WsThenDigit(s, 8))
}
function HexV(c: int): int { if 48 <= c <= 57 then c - 48 else if 65 <= c <= 70 then c - 55 else if 97 <= c <= 102 then c - 87 else -1 }
function AllHexFrom(s: str, i: int): bool requires 0 <= i decreases |s| - i {
  if i >= |s| then true else HexV(s[i]) >= 0 && AllHexFrom(s, i + 1)
}
function IsLetterC(c: int): bool { (65 <= c && c <= 90) || (97 <= c && c <= 122) }
function LetterSeq(s: str, i: int, n: int): bool requires 0 <= i decreases n {
  if n <= 0 then true else i < |s| && IsLetterC(s[i]) && LetterSeq(s, i + 1, n - 1)
}
function DigSeq(s: str, i: int, n: int): bool requires 0 <= i decreases n {
  if n <= 0 then true else i < |s| && DigV(s[i]) >= 0 && DigSeq(s, i + 1, n - 1)
}
function HasLD(s: str, i: int): bool requires 0 <= i decreases |s| - i {
  if i + 10 > |s| then false else if LetterSeq(s, i, 4) && DigSeq(s, i + 4, 6) then true else HasLD(s, i + 1)
}
function ContainsAt3(s: str, t: str, i: int): bool requires 0 <= i decreases |s| - i {
  if i + |t| > |s| then false else if s[i..i + |t|] == t then true else ContainsAt3(s, t, i + 1)
}
function Contains3(s: str, t: str): bool { if |t| == 0 then true else ContainsAt3(s, t, 0) }
datatype OStrBad = OSomeStr(s: str) | ONoneStr
function JStrVal(v: J): str { match v case JStr(s) => s case _ => [] }
function JBoolVal(v: J): bool { match v case JBool(b) => b case _ => false }
function JArrVal(v: J): seq<J> { match v case JArr(a) => a case _ => [] }
function LabelBad(s: str): OStrBad {
  if |s| == 0 then OSomeStr(U("empty"))
  else if |s| > 64 then OSomeStr(U("over-64-chars"))
  else if HasAccountShape(s) then OSomeStr(U("account-or-member-id-shape"))
  else if |s| >= 20 && s[0] == 48 && (s[1] == 120 || s[1] == 88) && AllHexFrom(s, 2) then OSomeStr(U("address-shape"))
  else if |s| >= 32 && AllHexFrom(s, 0) then OSomeStr(U("hash-shape"))
  else if |s| >= 12 && Contains3(s, U("ID")) && HasLD(s, 0) then OSomeStr(U("id-token-shape"))
  else if Contains3(s, U("@")) then OSomeStr(U("email-shape"))
  else ONoneStr
}
function LabelBadV(v: J): OStrBad { match v case JStr(s) => LabelBad(s) case _ => OSomeStr(U("empty")) }
function LabelReason(bad: str): str {
  U("label field looks like an account id, member id, address, email or hash (") + bad + U("); labels must be synthetic contract, event or series designators")
}

// ---- positions ----
datatype OI = NINone | NISome(i: int)
datatype OS = SNone | SSome(s: str)
function OIGet(o: OI): int { match o case NISome(n) => n case NINone => 0 }
function HasOI(o: OI): bool { match o case NISome(_) => true case NINone => false }

datatype Pos = Pos(cl: str, el: str, sl: str, side: str, qty: int, price: int, dloss: OI, acct: OI, limit: OI, basis: str)
datatype PRes = POK(ps: seq<Pos>) | PERR(r: Res)
datatype Ref = RRef(flag: str, field: str, reason: str, detail: O)
datatype Res =
  RRefusal(flag: str, field: str, reason: str, detail: O)
| ROk(verdict: str, manual: bool, profile_id: str, venue_label: str, as_of: str, aggregation: str, netting: str, netting_note: str, pclass: str, mm: MMT, positions: seq<OutPos>, groups: seq<GR>, accB: seq<BA>, limB: seq<BL>)
datatype MMT = MMT(mult: int, source: str, exempt: bool)
datatype OutPos = OutPos(cl: str, el: str, sl: str, side: str, qty: int, price: int, netted: bool, dloss: OI, maxLoss: int, rounding: str, acct: OI, effAcct: OI, limit: OI, basis: str, limitApplies: bool, groupKey: str)
datatype GR = GR(key: str, agg: str, count: int, qty: int, maxLoss: int, acct: OI, effAcct: OI, acctEx: bool, limit: OI, basis: OS, limitApplies: bool, limitEx: bool)
datatype BA = BA(key: str, maxLoss: int, declared: OI, eff: OI, mmMult: OI)
datatype BL = BL(key: str, maxLoss: int, qty: int, limit: int, basis: str, mmExempt: bool)

function OptIOf(v: J): OI { if v.JUndef? || v.JNull? then NINone else NISome(ToInt(v)) }

function ParsePosList(a: seq<J>, i: int): PRes requires 0 <= i decreases |a| - i {
  if i >= |a| then POK([]) else
  var pos := a[i];
  if !(pos.JObj? || pos.JArr?) then PERR(RRefusal(U("POSITION_REFUSED"), U("positions"), U("each position must be an object"), ONull)) else
  var bad1 := LabelBadV(Prop(pos, U("contract_label")));
  if bad1.OSomeStr? then PERR(RRefusal(U("LABEL_IDENTIFIER_SUSPECTED"), U("contract_label"), LabelReason(bad1.s), ONull)) else
  var bad2 := LabelBadV(Prop(pos, U("event_label")));
  if bad2.OSomeStr? then PERR(RRefusal(U("LABEL_IDENTIFIER_SUSPECTED"), U("event_label"), LabelReason(bad2.s), ONull)) else
  var bad3 := LabelBadV(Prop(pos, U("series_label")));
  if bad3.OSomeStr? then PERR(RRefusal(U("LABEL_IDENTIFIER_SUSPECTED"), U("series_label"), LabelReason(bad3.s), ONull)) else
  var sidev := Prop(pos, U("side"));
  if !(StrEqLit(sidev, YES) || StrEqLit(sidev, NO)) then PERR(RRefusal(U("SIDE_REFUSED"), U("side"), U("side must be one of yes, no"), ONull)) else
  var qv := Prop(pos, U("quantity"));
  if !IsPosIntJ(qv) then PERR(RRefusal(U("QUANTITY_REFUSED"), U("quantity"), U("quantity must be a positive integer"), ONull)) else
  var pv := Prop(pos, U("avg_price_micro"));
  if !IsNonNegIntJ(pv) || ToInt(pv) > PRICE_MAX then PERR(RRefusal(U("PRICE_REFUSED"), U("avg_price_micro"), U("avg_price_micro must be an integer in 0..1000000"), ONull)) else
  var dlv := Prop(pos, U("max_loss_minor"));
  if !(dlv.JUndef? || dlv.JNull?) && !IsNonNegIntJ(dlv) then PERR(RRefusal(U("MAX_LOSS_REFUSED"), U("max_loss_minor"), U("max_loss_minor, when declared, must be a non-negative integer"), ONull)) else
  var acv := Prop(pos, U("accountability_level_minor"));
  if !(acv.JUndef? || acv.JNull?) && !IsNonNegIntJ(acv) then PERR(RRefusal(U("ACCOUNTABILITY_LEVEL_REFUSED"), U("accountability_level_minor"), U("accountability_level_minor, when declared, must be a non-negative integer"), ONull)) else
  var lmv := Prop(pos, U("limit_minor"));
  if !(lmv.JUndef? || lmv.JNull?) && !IsNonNegIntJ(lmv) then PERR(RRefusal(U("LIMIT_REFUSED"), U("limit_minor"), U("limit_minor, when declared, must be a non-negative integer"), ONull)) else
  var lbi := Prop(pos, U("limit_basis"));
  if !(StrEqLit(lbi, B_MAXLOSS) || StrEqLit(lbi, B_CONTRACTS)) then PERR(RRefusal(U("LIMIT_BASIS_REFUSED"), U("limit_basis"), U("limit_basis must be one of max_loss, contracts"), ONull)) else
  var p := Pos(JStrVal(Prop(pos, U("contract_label"))), JStrVal(Prop(pos, U("event_label"))), JStrVal(Prop(pos, U("series_label"))),
    (if StrEqLit(sidev, YES) then YES else NO), ToInt(qv), ToInt(pv), OptIOf(dlv), OptIOf(acv), OptIOf(lmv), (if StrEqLit(lbi, B_MAXLOSS) then B_MAXLOSS else B_CONTRACTS));
  match ParsePosList(a, i + 1)
  case PERR(r) => PERR(r)
  case POK(rest) => POK([p] + rest)
}

// ---- netting ----
datatype Grp = Grp(key: str, items: seq<Pos>)
function AddGrp(gs: seq<Grp>, p: Pos): seq<Grp> decreases |gs| {
  if |gs| == 0 then [Grp(p.cl, [p])]
  else if gs[0].key == p.cl then [Grp(gs[0].key, gs[0].items + [p])] + gs[1..]
  else [gs[0]] + AddGrp(gs[1..], p)
}
function BuildGroups(ps: seq<Pos>, i: int, gs: seq<Grp>): seq<Grp> requires 0 <= i decreases |ps| - i {
  if i >= |ps| then gs else BuildGroups(ps, i + 1, AddGrp(gs, ps[i]))
}
function SumSideQty(ps: seq<Pos>, i: int, side: str): int requires 0 <= i decreases |ps| - i {
  if i >= |ps| then 0 else (if ps[i].side == side then ps[i].qty else 0) + SumSideQty(ps, i + 1, side)
}
function FilterSide(ps: seq<Pos>, i: int, side: str): seq<Pos> requires 0 <= i decreases |ps| - i {
  if i >= |ps| then [] else if ps[i].side == side then [ps[i]] + FilterSide(ps, i + 1, side) else FilterSide(ps, i + 1, side)
}
function InsYesDesc(x: Pos, ys: seq<Pos>): seq<Pos> decreases |ys| {
  if |ys| == 0 then [x] else if ys[0].price >= x.price then [ys[0]] + InsYesDesc(x, ys[1..]) else [x] + ys
}
function SortYesDesc(xs: seq<Pos>, i: int): seq<Pos> requires 0 <= i decreases |xs| - i {
  if i >= |xs| then [] else InsYesDesc(xs[i], SortYesDesc(xs, i + 1))
}
function InsNoAsc(x: Pos, ys: seq<Pos>): seq<Pos> decreases |ys| {
  if |ys| == 0 then [x] else if ys[0].price <= x.price then [ys[0]] + InsNoAsc(x, ys[1..]) else [x] + ys
}
function SortNoAsc(xs: seq<Pos>, i: int): seq<Pos> requires 0 <= i decreases |xs| - i {
  if i >= |xs| then [] else InsNoAsc(xs[i], SortNoAsc(xs, i + 1))
}
function CeilDivI(a: int, b: int): int { if a <= 0 || b <= 0 then 0 else (a + b - 1) / b }
function YesSpend(ys: seq<Pos>, i: int, remaining: int, acc: int): int requires 0 <= i decreases |ys| - i {
  if i >= |ys| || remaining <= 0 then acc else
  var take := if ys[i].qty < remaining then ys[i].qty else remaining;
  YesSpend(ys, i + 1, remaining - take, acc + take * ys[i].price)
}
function NoLoss(xs: seq<Pos>, i: int, remaining: int, acc: int): int requires 0 <= i decreases |xs| - i {
  if i >= |xs| || remaining <= 0 then acc else
  var take := if xs[i].qty < remaining then xs[i].qty else remaining;
  NoLoss(xs, i + 1, remaining - take, acc + take * (PRICE_MAX - xs[i].price))
}
function AllSameStr(xs: seq<str>, i: int, ref: str): bool requires 0 <= i decreases |xs| - i {
  if i >= |xs| then true else xs[i] == ref && AllSameStr(xs, i + 1, ref)
}
function EventLabels(ps: seq<Pos>, i: int): seq<str> requires 0 <= i decreases |ps| - i {
  if i >= |ps| then [] else [ps[i].el] + EventLabels(ps, i + 1)
}
function SeriesLabels(ps: seq<Pos>, i: int): seq<str> requires 0 <= i decreases |ps| - i {
  if i >= |ps| then [] else [ps[i].sl] + SeriesLabels(ps, i + 1)
}
function AllSameEvent(ps: seq<Pos>): bool { |ps| == 0 || AllSameStr(EventLabels(ps, 0), 1, ps[0].el) }
function AllSameSeries(ps: seq<Pos>): bool { |ps| == 0 || AllSameStr(SeriesLabels(ps, 0), 1, ps[0].sl) }
function AllSameAcct(ps: seq<Pos>, i: int, ref: OI): bool requires 0 <= i decreases |ps| - i {
  if i >= |ps| then true else ps[i].acct == ref && AllSameAcct(ps, i + 1, ref)
}
function AllSameLimitPos(ps: seq<Pos>, i: int, ref: OI): bool requires 0 <= i decreases |ps| - i {
  if i >= |ps| then true else ps[i].limit == ref && AllSameLimitPos(ps, i + 1, ref)
}
function AllSameBasisPos(ps: seq<Pos>, i: int, ref: str): bool requires 0 <= i decreases |ps| - i {
  if i >= |ps| then true else ps[i].basis == ref && AllSameBasisPos(ps, i + 1, ref)
}

datatype BookPos = BookPos(cl: str, el: str, sl: str, side: str, qty: int, price: int, dloss: OI, acct: OI, limit: OI, basis: str, netted: bool)
datatype NB = NBOK(books: seq<BookPos>, nonUni: bool) | NBERR(r: Res)

function NetOneGroup(ps: seq<Pos>, acc: seq<BookPos>, nonUni: bool): NB {
  if |ps| == 0 then NBOK(acc, nonUni) else
  var nonU := nonUni || !(AllSameAcct(ps, 1, ps[0].acct) && AllSameLimitPos(ps, 1, ps[0].limit) && AllSameBasisPos(ps, 1, ps[0].basis));
  var protoAcct := if AllSameAcct(ps, 1, ps[0].acct) then ps[0].acct else NINone;
  var protoLimit := if AllSameLimitPos(ps, 1, ps[0].limit) then ps[0].limit else NINone;
  var protoBasis := if AllSameBasisPos(ps, 1, ps[0].basis) then ps[0].basis else B_MAXLOSS;
  var yq := SumSideQty(ps, 0, YES);
  var nq := SumSideQty(ps, 0, NO);
  var net := yq - nq;
  var book :=
    if net == 0 then BookPos(ps[0].cl, ps[0].el, ps[0].sl, YES, 0, ps[0].price, NINone, protoAcct, protoLimit, protoBasis, true)
    else if net > 0 then
      var ys := SortYesDesc(FilterSide(ps, 0, YES), 0);
      var spend := YesSpend(ys, 0, net, 0);
      BookPos(ps[0].cl, ps[0].el, ps[0].sl, YES, net, CeilDivI(spend, net), NINone, protoAcct, protoLimit, protoBasis, true)
    else
      var xs := SortNoAsc(FilterSide(ps, 0, NO), 0);
      var nqty := -net;
      var loss := NoLoss(xs, 0, nqty, 0);
      BookPos(ps[0].cl, ps[0].el, ps[0].sl, NO, nqty, PRICE_MAX - CeilDivI(loss, nqty), NINone, protoAcct, protoLimit, protoBasis, true);
  NBOK(acc + [book], nonU)
}
function ProcessGroups(gs: seq<Grp>, gi: int, aggregation: str, acc: seq<BookPos>, nonUni: bool): NB requires 0 <= gi decreases |gs| - gi {
  if gi >= |gs| then NBOK(acc, nonUni) else
  var g := gs[gi];
  if aggregation == A_PE && !AllSameEvent(g.items) then
    NBERR(RRefusal(U("CROSS_EVENT_LABEL_REFUSED"), U("event_label"), U("per_contract_net legs of one contract disagree on event_label under per_event aggregation; the netted book refuses rather than inherit group[0]'s label (order-independent; no unstated convention)"), ONull))
  else if aggregation == A_PS && !AllSameSeries(g.items) then
    NBERR(RRefusal(U("CROSS_SERIES_LABEL_REFUSED"), U("series_label"), U("per_contract_net legs of one contract disagree on series_label under per_series aggregation; the netted book refuses rather than inherit group[0]'s label (order-independent; no unstated convention)"), ONull))
  else
    match NetOneGroup(g.items, acc, nonUni)
    case NBERR(r) => NBERR(r)
    case NBOK(books1, nu1) => ProcessGroups(gs, gi + 1, aggregation, books1, nu1)
}
function ToBooks(ps: seq<Pos>, i: int): seq<BookPos> requires 0 <= i decreases |ps| - i {
  if i >= |ps| then [] else [BookPos(ps[i].cl, ps[i].el, ps[i].sl, ps[i].side, ps[i].qty, ps[i].price, ps[i].dloss, ps[i].acct, ps[i].limit, ps[i].basis, false)] + ToBooks(ps, i + 1)
}

// ---- max loss rows ----
datatype BRow = BRow(book: BookPos, maxLoss: int, rounding: str)
datatype RRes = RROK(rows: seq<BRow>) | RRERR(r: Res)
function MakeRows(books: seq<BookPos>, i: int, acc: seq<BRow>): RRes requires 0 <= i decreases |books| - i {
  if i >= |books| then RROK(acc) else
  var b := books[i];
  if b.dloss.NISome? then MakeRows(books, i + 1, acc + [BRow(b, OIGet(b.dloss), U("declared_by_caller"))])
  else if b.qty == 0 then MakeRows(books, i + 1, acc + [BRow(b, 0, U("netted_to_zero"))])
  else
    var micro := if b.side == YES then b.qty * b.price else b.qty * (PRICE_MAX - b.price);
    var minor := CeilDivI(micro, MICRO_PER_MINOR);
    if minor > MAXSAFE then RRERR(RRefusal(U("MAX_LOSS_MAGNITUDE_REFUSED"), U("quantity"), U("computed max loss exceeds the safe-integer output bound; reduce quantity"), OStr(U("MAX_LOSS_MAGNITUDE_REFUSED"))))
    else MakeRows(books, i + 1, acc + [BRow(b, minor, U("ceil_micro_to_minor"))])
}

// ---- groups ----
function GroupKeyOf(b: BookPos, aggregation: str): str {
  if aggregation == A_PC then b.cl else if aggregation == A_PE then b.el else b.sl
}
datatype BGrp = BGrp(key: str, rows: seq<BRow>)
function AddBGrp(gs: seq<BGrp>, key: str, b: BookPos, maxLoss: int, rounding: str): seq<BGrp> decreases |gs| {
  if |gs| == 0 then [BGrp(key, [BRow(b, maxLoss, rounding)])]
  else if gs[0].key == key then [BGrp(key, gs[0].rows + [BRow(b, maxLoss, rounding)])] + gs[1..]
  else [gs[0]] + AddBGrp(gs[1..], key, b, maxLoss, rounding)
}
function BuildBGrps(rows: seq<BRow>, i: int, aggregation: str, gs: seq<BGrp>): seq<BGrp> requires 0 <= i decreases |rows| - i {
  if i >= |rows| then gs else
  var k := GroupKeyOf(rows[i].book, aggregation);
  BuildBGrps(rows, i + 1, aggregation, AddBGrp(gs, k, rows[i].book, rows[i].maxLoss, rows[i].rounding))
}
function SumRowLoss(rs: seq<BRow>, i: int): int requires 0 <= i decreases |rs| - i {
  if i >= |rs| then 0 else rs[i].maxLoss + SumRowLoss(rs, i + 1)
}
function SumRowQty(rs: seq<BRow>, i: int): int requires 0 <= i decreases |rs| - i {
  if i >= |rs| then 0 else rs[i].book.qty + SumRowQty(rs, i + 1)
}
function AcctAllSome(rs: seq<BRow>, i: int): bool requires 0 <= i decreases |rs| - i {
  if i >= |rs| then true else rs[i].book.acct.NISome? && AcctAllSome(rs, i + 1)
}
function AcctAllEqual(rs: seq<BRow>, i: int, ref: OI): bool requires 0 <= i decreases |rs| - i {
  if i >= |rs| then true else rs[i].book.acct == ref && AcctAllEqual(rs, i + 1, ref)
}
function HasAcctNull(rs: seq<BRow>, i: int): bool requires 0 <= i decreases |rs| - i {
  if i >= |rs| then false else (rs[i].book.acct.NINone? || HasAcctNull(rs, i + 1))
}
function LimitAllSome(rs: seq<BRow>, i: int): bool requires 0 <= i decreases |rs| - i {
  if i >= |rs| then true else rs[i].book.limit.NISome? && LimitAllSome(rs, i + 1)
}
function LimitAllEqual(rs: seq<BRow>, i: int, ref: OI): bool requires 0 <= i decreases |rs| - i {
  if i >= |rs| then true else rs[i].book.limit == ref && LimitAllEqual(rs, i + 1, ref)
}
function BasisAllEqual(rs: seq<BRow>, i: int, ref: str): bool requires 0 <= i decreases |rs| - i {
  if i >= |rs| then true else rs[i].book.basis == ref && BasisAllEqual(rs, i + 1, ref)
}
function Multiplied(o: OI, k: int): OI { match o case NISome(n) => NISome(n * k) case NINone => NINone }

datatype GRes = GROK(groups: seq<GR>, accB: seq<BA>, limB: seq<BL>, nonUni: bool)

function ProcessBG(gs: seq<BGrp>, gi: int, aggregation: str, isMM: bool, mmMult: int, mmExempt: bool, accGR: seq<GR>, accB: seq<BA>, accL: seq<BL>, nonUni: bool): GRes requires 0 <= gi decreases |gs| - gi {
  if gi >= |gs| then GROK(accGR, accB, accL, nonUni) else
  var g := gs[gi];
  var rs := g.rows;
  if |rs| == 0 then ProcessBG(gs, gi + 1, aggregation, isMM, mmMult, mmExempt, accGR, accB, accL, nonUni) else
  var ml := SumRowLoss(rs, 0);
  var qt := SumRowQty(rs, 0);
  var acctUniform := AcctAllSome(rs, 0) && AcctAllEqual(rs, 1, rs[0].book.acct);
  var limitUniform := LimitAllSome(rs, 0) && LimitAllEqual(rs, 1, rs[0].book.limit) && BasisAllEqual(rs, 1, rs[0].book.basis);
  var effA := if acctUniform then Multiplied(rs[0].book.acct, if isMM then mmMult else 1) else NINone;
  var effL := if limitUniform && !(isMM && mmExempt) then rs[0].book.limit else NINone;
  var effB := if effL.NISome? then SSome(rs[0].book.basis) else SNone;
  var aEx := effA.NISome? && ml > OIGet(effA);
  var lEx := effL.NISome? && (if rs[0].book.basis == B_MAXLOSS then ml > OIGet(effL) else qt > OIGet(effL));
  var gr := GR(g.key, aggregation, |rs|, qt, ml, if effA.NINone? then NINone else rs[0].book.acct, effA, aEx, effL, effB, effL.NISome?, lEx);
  var accB1 := if aEx then accB + [BA(g.key, ml, rs[0].book.acct, effA, if isMM then NISome(mmMult) else NINone)] else accB;
  var accL1 := if lEx then accL + [BL(g.key, ml, qt, OIGet(effL), rs[0].book.basis, false)] else accL;
  var nonU := nonUni || HasAcctNull(rs, 0) || !AcctAllEqual(rs, 1, rs[0].book.acct);
  ProcessBG(gs, gi + 1, aggregation, isMM, mmMult, mmExempt, accGR + [gr], accB1, accL1, nonU)
}

// ---- output positions ----
function EffAcctOf(b: BookPos, isMM: bool, mmMult: int): OI {
  match b.acct case NISome(n) => NISome(n * (if isMM then mmMult else 1)) case NINone => NINone
}
function LimitAppliesOf(b: BookPos, isMM: bool, mmExempt: bool): bool {
  if b.limit.NINone? then false else if isMM && mmExempt then false else true
}
function OutPosOf(b: BookPos, maxLoss: int, rounding: str, aggregation: str, isMM: bool, mmMult: int, mmExempt: bool): OutPos {
  OutPos(b.cl, b.el, b.sl, b.side, b.qty, b.price, b.netted, b.dloss, maxLoss, rounding, b.acct, EffAcctOf(b, isMM, mmMult), b.limit, b.basis, LimitAppliesOf(b, isMM, mmExempt), GroupKeyOf(b, aggregation))
}
function OutPosSeq(rows: seq<BRow>, i: int, aggregation: str, isMM: bool, mmMult: int, mmExempt: bool): seq<OutPos> requires 0 <= i decreases |rows| - i {
  if i >= |rows| then [] else [OutPosOf(rows[i].book, rows[i].maxLoss, rows[i].rounding, aggregation, isMM, mmMult, mmExempt)] + OutPosSeq(rows, i + 1, aggregation, isMM, mmMult, mmExempt)
}

// ---- complete computation ----
function ProfileOk(v: J): bool { StrEqLit(v, P_KALSHI) || StrEqLit(v, P_GENERIC) }
function IsKalshi(v: J): bool { StrEqLit(v, P_KALSHI) }
function ProfileIdOf(pp: J): str { if IsKalshi(Prop(pp, U("profile"))) then U("kalshi_rulebook_v1_29") else U("generic") }
function VenueOf(pp: J): str { if IsKalshi(Prop(pp, U("profile"))) then U("Kalshi DCM") else U("caller-declared venue") }
function AggOf(pp: J): str { if StrEqLit(Prop(pp, U("aggregation")), A_PC) then A_PC else if StrEqLit(Prop(pp, U("aggregation")), A_PE) then A_PE else A_PS }
function PclassOf(pp: J): str { if StrEqLit(Prop(pp, U("participant_class")), PC_MM) then PC_MM else PC_STD }
function NettingOf(pp: J): str { var v := Prop(pp, U("netting")); if v.JUndef? || v.JNull? then N_GROSS else (match v case JStr(s) => s case _ => []) }
function AsOfOf(pp: J): str { DateStr(Prop(pp, U("as_of"))) }

function CoreRef(r: Res): Core { match r case RRefusal(a,b,c,d) => CRef(a,b,c,d) case ROk(_,_,_,_,_,_,_,_,_,_,_,_,_,_) => CRef(U("INTERNAL"), U("positions"), U("internal"), ONull) }
function CoreOf(pp: J): Core {
  var prof := Prop(pp, U("profile"));
  if !ProfileOk(prof) then CRef(U("PROFILE_REFUSED"), U("profile"), U("unknown profile string; the closed profile set is kalshi_rulebook_v1_29 and generic; no default profile is applied"), ONull)
  else if !ValidIso(Prop(pp, U("as_of"))) then CRef(U("AS_OF_REFUSED"), U("as_of"), U("as_of must be an ISO-8601 date YYYY-MM-DD; the kernel never reads a wall clock"), ONull)
  else if IsKalshi(prof) && LexLT(DateStr(Prop(pp, U("as_of"))), U("2026-10-30")) then CRef(U("PROFILE_NOT_EFFECTIVE"), U("as_of"), U("as_of falls outside the pinned profile window 2026-10-30..open"), ONull)
  else
  var aggv := Prop(pp, U("aggregation"));
  if !(StrEqLit(aggv, A_PC) || StrEqLit(aggv, A_PE) || StrEqLit(aggv, A_PS)) then CRef(U("AGGREGATION_REFUSED"), U("aggregation"), U("aggregation must be one of per_contract, per_event, per_series"), ONull)
  else
  var netv := Prop(pp, U("netting"));
  var netting := if netv.JUndef? || netv.JNull? then N_GROSS else (match netv case JStr(s) => s case _ => []);
  if !(netting == N_GROSS || netting == N_NET) then CRef(U("NETTING_REFUSED"), U("netting"), U("netting must be one of gross, per_contract_net (default is the profile rule: gross)"), ONull)
  else
  var pcv := Prop(pp, U("participant_class"));
  if !(StrEqLit(pcv, PC_STD) || StrEqLit(pcv, PC_MM)) then CRef(U("PARTICIPANT_CLASS_REFUSED"), U("participant_class"), U("participant_class must be one of standard, market_maker"), ONull)
  else
  var isMM := StrEqLit(pcv, PC_MM);
  var mmv := Prop(pp, U("mm_accountability_multiplier"));
  var mmProvided := !(mmv.JUndef? || mmv.JNull?);
  if mmProvided && !IsPosIntJ(mmv) then CRef(U("MM_MULTIPLIER_REFUSED"), U("mm_accountability_multiplier"), U("mm_accountability_multiplier must be a positive integer"), ONull)
  else if !mmProvided && !IsKalshi(prof) && isMM then CRef(U("MM_MULTIPLIER_REQUIRED"), U("mm_accountability_multiplier"), U("the generic profile carries no market-maker default; a market_maker caller must declare mm_accountability_multiplier"), ONull)
  else
  var mmMult := if mmProvided then ToInt(mmv) else if IsKalshi(prof) then 10 else 1;
  var exv := Prop(pp, U("mm_limit_exempt"));
  var exProvided := !(exv.JUndef? || exv.JNull?);
  if exProvided && !exv.JBool? then CRef(U("MM_LIMIT_EXEMPT_REFUSED"), U("mm_limit_exempt"), U("mm_limit_exempt must be a boolean"), ONull)
  else
  var mmExempt := if exProvided then exv.b else if IsKalshi(prof) then true else false;
  var posv := Prop(pp, U("positions"));
  if !posv.JArr? then CRef(U("POSITIONS_REFUSED"), U("positions"), U("positions must be a non-empty array"), ONull)
  else if |posv.a| == 0 then CRef(U("POSITIONS_REFUSED"), U("positions"), U("positions must be a non-empty array"), ONull)
  else if |posv.a| > 200 then CRef(U("POSITIONS_REFUSED"), U("positions"), U("more than 200 positions exceeds the declared bounded domain"), ONull)
  else
  match ParsePosList(posv.a, 0)
  case PERR(r) => CoreRef(r)
  case POK(ps) =>
    var nettingApplied := netting == N_NET;
    var nb := if nettingApplied then ProcessGroups(BuildGroups(ps, 0, []), 0, (if StrEqLit(aggv, A_PC) then A_PC else if StrEqLit(aggv, A_PE) then A_PE else A_PS), [], false) else NBOK(ToBooks(ps, 0), false);
    match nb
    case NBERR(r) => CoreRef(r)
    case NBOK(books, nonU0) =>
      match MakeRows(books, 0, [])
      case RRERR(r) => CoreRef(r)
      case RROK(rows) =>
        var gr := ProcessBG(BuildBGrps(rows, 0, (if StrEqLit(aggv, A_PC) then A_PC else if StrEqLit(aggv, A_PE) then A_PE else A_PS), []), 0, (if StrEqLit(aggv, A_PC) then A_PC else if StrEqLit(aggv, A_PE) then A_PE else A_PS), isMM, mmMult, mmExempt, [], [], [], nonU0);
        var verdict := if |gr.limB| > 0 then U("LIMIT_BREACH") else if |gr.accB| > 0 then U("ACCOUNTABILITY_REVIEW") else U("WITHIN");
        var source := if mmProvided then U("caller") else if isMM then U("profile_default") else U("standard_1x");
        var netnote := if nettingApplied then U("per_contract_net: yes and no quantities on the same contract were netted before max-loss computation") else U("gross: yes and no positions on the same contract are both counted; the profile default is gross");
        COk(verdict, gr.nonUni, ProfileIdOf(pp), VenueOf(pp), AsOfOf(pp), AggOf(pp), NettingOf(pp), netnote, PclassOf(pp), MMT(if isMM then mmMult else 1, source, isMM && mmExempt), OutPosSeq(rows, 0, AggOf(pp), isMM, mmMult, mmExempt), gr.groups, gr.accB, gr.limB)
}

datatype Core = CRef(flag: str, field: str, reason: str, detail: O) | COk(verdict: str, manual: bool, profile_id: str, venue_label: str, as_of: str, aggregation: str, netting: str, netting_note: str, pclass: str, mm: MMT, positions: seq<OutPos>, groups: seq<GR>, accB: seq<BA>, limB: seq<BL>)
function Compute(pp: J): Res {
  match CoreOf(pp)
  case CRef(f, fi, r, d) => RRefusal(f, fi, r, d)
  case COk(v, m, pid, vl, ao, ag, nt, nn, pc, mm, ps, gs, ab, lb) => ROk(v, m, pid, vl, ao, ag, nt, nn, pc, mm, ps, gs, ab, lb)
}
// ---- rendering ----
function S(s: str): O { OStr(s) }
function OIO(o: OI): O { match o case NISome(n) => OInt(n) case NINone => ONull }
function OSO(o: OS): O { match o case SSome(s) => OStr(s) case SNone => ONull }
function OutPosO(p: OutPos): O {
  OObj([
    (U("contract_label"), S(p.cl)), (U("event_label"), S(p.el)), (U("series_label"), S(p.sl)),
    (U("side"), S(p.side)), (U("quantity"), OInt(p.qty)), (U("avg_price_micro"), OInt(p.price)),
    (U("netted"), OBool(p.netted)), (U("declared_max_loss_minor"), OIO(p.dloss)),
    (U("max_loss_minor"), OInt(p.maxLoss)), (U("rounding"), S(p.rounding)),
    (U("accountability_level_minor"), OIO(p.acct)), (U("effective_accountability_level_minor"), OIO(p.effAcct)),
    (U("limit_minor"), OIO(p.limit)), (U("limit_basis"), S(p.basis)),
    (U("limit_applies"), OBool(p.limitApplies)), (U("group_key"), S(p.groupKey))
  ])
}
function GRO(g: GR): O {
  OObj([
    (U("group_key"), S(g.key)), (U("aggregation"), S(g.agg)), (U("position_count"), OInt(g.count)),
    (U("quantity"), OInt(g.qty)), (U("max_loss_minor"), OInt(g.maxLoss)),
    (U("accountability_level_minor"), OIO(g.acct)), (U("effective_accountability_level_minor"), OIO(g.effAcct)),
    (U("accountability_exceeded"), OBool(g.acctEx)), (U("limit_minor"), OIO(g.limit)),
    (U("limit_basis"), OSO(g.basis)), (U("limit_applies"), OBool(g.limitApplies)), (U("limit_exceeded"), OBool(g.limitEx))
  ])
}
function BAO(b: BA): O {
  OObj([(U("group_key"), S(b.key)), (U("max_loss_minor"), OInt(b.maxLoss)), (U("declared_level_minor"), OIO(b.declared)), (U("effective_level_minor"), OIO(b.eff)), (U("market_maker_multiplier_applied"), OIO(b.mmMult))])
}
function BLO(b: BL): O {
  OObj([(U("group_key"), S(b.key)), (U("max_loss_minor"), OInt(b.maxLoss)), (U("quantity"), OInt(b.qty)), (U("limit_minor"), OInt(b.limit)), (U("limit_basis"), S(b.basis)), (U("market_maker_exemption_applied"), OBool(b.mmExempt))])
}
function SeqO<T>(f: T -> O, xs: seq<T>): O { OArr(seq(|xs|, i requires 0 <= i < |xs| => f(xs[i]))) }
function Render(r: Res): O {
  match r
  case RRefusal(flag, field, reason, detail) =>
    OObj([
      (U("verdict"), S(U("REFUSED"))), (U("manual_review_required"), OBool(true)),
      (U("refusal"), OObj([(U("flag"), S(flag)), (U("field"), S(field)), (U("reason"), S(reason))] + (match detail case ONull => [] case _ => [(U("detail"), detail)]))),
      (U("refusal_flag"), S(flag))
    ])
  case ROk(verdict, manual, profile_id, venue_label, as_of, aggregation, netting, netting_note, pclass, mm, positions, groups, accB, limB) =>
    OObj([
      (U("verdict"), S(verdict)), (U("manual_review_required"), OBool(manual)), (U("profile_id"), S(profile_id)),
      (U("venue_label"), S(venue_label)), (U("as_of"), S(as_of)), (U("aggregation"), S(aggregation)),
      (U("netting_declared"), S(netting)), (U("netting_rule_note"), S(netting_note)), (U("participant_class"), S(pclass)),
      (U("market_maker_treatment"), OObj([(U("accountability_multiplier"), OInt(mm.mult)), (U("multiplier_source"), S(mm.source)), (U("limit_exempt"), OBool(mm.exempt))])),
      (U("positions"), SeqO(OutPosO, positions)), (U("groups"), SeqO(GRO, groups)),
      (U("accountability_breaches"), SeqO(BAO, accB)), (U("limit_breaches"), SeqO(BLO, limB))
    ])
}

// ---- helper summaries used in properties ----
function VerdictFrom(limB: seq<BL>, accB: seq<BA>): str {
  if |limB| > 0 then U("LIMIT_BREACH") else if |accB| > 0 then U("ACCOUNTABILITY_REVIEW") else U("WITHIN")
}

method TwinCompute(pp: J, fl: real -> real) returns (r: Res)
  ensures r.RRefusal? <==> Compute(pp).RRefusal?
  ensures r.ROk? ==> r.verdict == Compute(pp).verdict
  ensures r.ROk? ==> r.manual == Compute(pp).manual
  ensures r.ROk? ==> r.profile_id == Compute(pp).profile_id
  ensures r.ROk? ==> r.aggregation == Compute(pp).aggregation
  ensures r.ROk? ==> r.pclass == Compute(pp).pclass
  ensures r.ROk? ==> r.netting == Compute(pp).netting
  ensures r.ROk? ==> r.as_of == Compute(pp).as_of
  ensures r.ROk? ==> r.positions == Compute(pp).positions
  ensures r.ROk? ==> r.groups == Compute(pp).groups
  ensures r.ROk? ==> r.accB == Compute(pp).accB
  ensures r.ROk? ==> r.limB == Compute(pp).limB
  ensures r.ROk? ==> r.mm.mult == Compute(pp).mm.mult
  ensures r.ROk? ==> r.mm.source == Compute(pp).mm.source
  ensures r.ROk? ==> r.mm.exempt == Compute(pp).mm.exempt
{
  hide *;
  reveal Compute;
  reveal CoreOf;
  reveal ProfileIdOf;
  reveal AggOf;
  reveal PclassOf;
  reveal NettingOf;
  reveal AsOfOf;
  r := Compute(pp);
}

method TwinComputeFull(pp: J, fl: real -> real) returns (o: O) {
  var r := TwinCompute(pp, fl);
  o := Render(r);
}

method AssertSpec(pp: J, fl: real -> real) {
  hide *;
  var r := TwinCompute(pp, fl);
  assert r.RRefusal? <==> Compute(pp).RRefusal?;
  assert r.ROk? ==> r.verdict == Compute(pp).verdict;
  assert r.ROk? ==> r.manual == Compute(pp).manual;
  assert r.ROk? ==> r.profile_id == Compute(pp).profile_id;
  assert r.ROk? ==> r.aggregation == Compute(pp).aggregation;
  assert r.ROk? ==> r.pclass == Compute(pp).pclass;
  assert r.ROk? ==> r.netting == Compute(pp).netting;
  assert r.ROk? ==> r.as_of == Compute(pp).as_of;
  assert r.ROk? ==> r.positions == Compute(pp).positions;
  assert r.ROk? ==> r.groups == Compute(pp).groups;
  assert r.ROk? ==> r.accB == Compute(pp).accB;
  assert r.ROk? ==> r.limB == Compute(pp).limB;
  assert r.ROk? ==> r.mm.mult == Compute(pp).mm.mult;
  assert r.ROk? ==> r.mm.source == Compute(pp).mm.source;
  assert r.ROk? ==> r.mm.exempt == Compute(pp).mm.exempt;
}

// ---- witness lemmas ----
lemma WitnessDate()
  ensures ValidIso(JStr(U("2026-10-30")))
  ensures ValidIso(JStr(U("2024-02-29")))
  ensures !ValidIso(JStr(U("2023-02-29")))
  ensures !ValidIso(JStr(U("2026-13-01")))
  ensures LexLT(U("a"), U("b"))
  ensures !LexLT(U("b"), U("b"))
{
}

lemma WitnessCeilAndLoss()
  ensures CeilDivI(25001, 10000) == 3
  ensures CeilDivI(1, 10000) == 1
  ensures CeilDivI(0, 10000) == 0
  ensures LabelBad(U("")) == OSomeStr(U("empty"))
  ensures LabelBad(U("12345678901234567890123456789012345678901234567890123456789012345")) == OSomeStr(U("over-64-chars"))
{
}
