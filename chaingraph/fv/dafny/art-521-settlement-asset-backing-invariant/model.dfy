// Dafny model of compute() for art-521-settlement-asset-backing-invariant.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Amounts are exact integers. The kernel adds and multiplies them as doubles, which is exact while every
// intermediate stays within 2^53; fits is false where that bound could be crossed, and the driver refuses those inputs.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MInt = NoInt | AnInt(i: int)
datatype MBool = NoBool | ABool(b: bool)
datatype R = R(where: seq<int>, reason: seq<int>, supplied: J)
datatype Buf = Buf(id: seq<int>, role: seq<int>, asset: seq<int>, backs: seq<int>, before: int, min: MInt, max: MInt)
datatype OBuf = OBuf(id: seq<int>, role: seq<int>, asset: seq<int>, backs: seq<int>, before: int, after: int, min: MInt, max: MInt)
datatype Breach = Breach(id: seq<int>, kind: seq<int>, bal: int, thr: int)
datatype Move = Move(id: seq<int>, from: MText, to: MText, amt: int, applied: bool, ext: bool)
datatype Brk = NoBrk | ABrk(id: seq<int>, from: seq<int>, to: seq<int>, amt: int, reason: seq<int>)
datatype Margin = Margin(id: seq<int>, m: int)
datatype MMargin = NoMargin | AMargin(g: Margin)
datatype Out = Out(fits: bool, as_of: MText, model: seq<int>, applicable: bool, v: int, vd: seq<int>, bps: int, req: int, reqd: seq<int>, count: int, bufs: seq<OBuf>,
        aggB: int, aggBd: seq<int>, intactB: MBool, brB: seq<Breach>, aggA: int, aggAd: seq<int>, intactA: MBool, brA: seq<Breach>,
        moves: seq<Move>, brk: Brk, margins: seq<Margin>, thin: MMargin, idle: int, idleCost: int, idleD: seq<int>,
        cross: int, crossCost: int, crossD: seq<int>, rej: seq<R>, rat: seq<seq<int>>, note: seq<int>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is in the BMP).
opaque function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const MAXSAFE: int := 9007199254740991
const TWO53: int := 9007199254740992
const KBELOW: seq<int> := U("BUFFER_BELOW_FLOOR")
const KABOVE: seq<int> := U("BUFFER_ABOVE_CEILING")
const CIRC: seq<int> := U("circulation")
const R_BACKING: seq<int> := U("aggregate circulation backing falls below the required ratio after this movement")
const R_FLOOR: seq<int> := U("this movement puts a buffer below its declared floor or above its declared ceiling")
const RAT_VACUOUS: seq<int> := U("Backing model declared as vacuous: no backing set exists for this settlement-asset topology (e.g. a direct/one-tier CBDC, where the holder's claim IS central bank money, or a two-tier/intermediated CBDC, where the claim is still on the central bank). BACKING_NOT_APPLICABLE is a defined answer, not a pass and not a shortfall -- this model has no backing question to evaluate.")
const RAT_LAST: seq<int> := U("This is an arithmetic check over declared balances and declared movements. It proves nothing about whether those declarations match any external ledger, and it recommends no action.")
const NOTE: seq<int> := U("Deterministic aggregate settlement-asset backing invariant check over caller-declared buffers, backing ratio, value in circulation, and a declared movement set. Verifies the AGGREGATE composition of the buffer set before and after the declared movements, not merely per-account totals or their grand sum. Settlement-asset agnostic: no currency, scheme, country, or issuer is named in this kernel. It performs no sweep, no netting, no reserve attestation, and issues no recommendation to move money. The caller declares backing_model (\"segregated\", default, or \"vacuous\" for a direct/two-tier CBDC with no backing set); the kernel never infers this from the buffer count, and BACKING_NOT_APPLICABLE is a defined non-pass answer, not BACKING_INTACT.")

// ---- JSON field access: pp || {} and (b && typeof b === 'object' ? b : {}); arrays have none of these fields. ----
function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else LookupPairs(ps[1..], key)
}
function FieldJ(j: J, key: seq<int>): Opt { if j.JObj? then LookupPairs(j.o, key) else None }
function Field(pp: Opt, key: seq<int>): Opt { if pp.Some? then FieldJ(pp.v, key) else None }
function ListOf(o: Opt): seq<J> { if o.Some? && o.v.JArr? then o.v.a else [] }

// ---- Text ----
predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }
// isNonEmptyString(v) ? v.trim() : dflt
function Txt(o: Opt, dflt: seq<int>): seq<int> { if o.Some? && o.v.JStr? && |Trim(o.v.s)| > 0 then Trim(o.v.s) else dflt }
function MTxt(o: Opt): MText { if o.Some? && o.v.JStr? && |Trim(o.v.s)| > 0 then AText(Trim(o.v.s)) else NoText }

function Digit(d: int): int { 48 + d }
function Nat(n: nat): seq<int> decreases n { if n < 10 then [Digit(n)] else Nat(n / 10) + [Digit(n % 10)] }
function IntText(i: int): seq<int> { if i < 0 then [45] + Nat(-i) else Nat(i) }
function Pad2(s: seq<int>): seq<int> { if |s| < 2 then [48] + s else s }
// display(minor): sign, whole units, '.', two-digit minor units.
function Disp(x: int): seq<int> {
  var a := if x < 0 then -x else x;
  (if x < 0 then [45] else []) + Nat(a / 100) + [46] + Pad2(Nat(a % 100))
}
predicate IsDig(c: int) { 48 <= c <= 57 }
// /^\d{4}-\d{2}-\d{2}$/
predicate IsoDate(s: seq<int>) {
  |s| == 10 && IsDig(s[0]) && IsDig(s[1]) && IsDig(s[2]) && IsDig(s[3]) && s[4] == 45 && IsDig(s[5]) && IsDig(s[6]) && s[7] == 45 && IsDig(s[8]) && IsDig(s[9])
}

// ---- Numbers ----
predicate SafeInt(o: Opt) { o.Some? && o.v.JNum? && o.v.r == o.v.r.Floor as real && -MAXSAFE <= o.v.r.Floor <= MAXSAFE }
function MinorV(o: Opt): int { if SafeInt(o) then o.v.r.Floor else 0 }
function TypeOf(v: J): seq<int> {
  match v case JNull => U("object") case JBool(_) => U("boolean") case JNum(_) => U("number") case JStr(_) => U("string") case JArr(_) => U("object") case JObj(_) => U("object")
}
// String(v) for a value inside an array: null becomes "", arrays join with ",".
// Numbers are written only when they are integers within 2^53 (NoText otherwise: not modelled).
function ElemStr(v: J): MText decreases v, 1 {
  match v
  case JNull => AText([])
  case JBool(b) => AText(if b then U("true") else U("false"))
  case JNum(r) => if r == r.Floor as real && -TWO53 <= r.Floor <= TWO53 then AText(IntText(r.Floor)) else NoText
  case JStr(s) => AText(s)
  case JObj(_) => AText(U("[object Object]"))
  case JArr(a) => JoinStr(a)
}
function JoinStr(a: seq<J>): MText decreases a, 0 {
  if |a| == 0 then AText([])
  else
    var h := ElemStr(a[0]);
    var t := JoinStr(a[1..]);
    if h.NoText? || t.NoText? then NoText else AText(h.t + (if |a| > 1 then [44] else []) + t.t)
}
function StrOf(v: J): MText { if v.JArr? then JoinStr(v.a) else ElemStr(v) }
predicate Absent(o: Opt) { o.None? || o.v == JNull || o.v == JStr([]) }
// The rejected_inputs entry of toMinorUnits, if any.
function MinorRej(o: Opt, where: seq<int>): seq<R> {
  if SafeInt(o) then []
  else if Absent(o) then [R(where, U("absent"), JNull)]
  else if o.v.JNum? then [R(where, U("not a safe integer number of minor units"), o.v)]
  else [R(where, U("expected an integer number of minor units, got ") + TypeOf(o.v), JStr(var st := StrOf(o.v); if st.AText? then st.t else []))]
}
predicate MinorOk(o: Opt) { SafeInt(o) || Absent(o) || o.v.JNum? || StrOf(o.v).AText? }
predicate BpsOk(o: Opt) { SafeInt(o) && o.v.r >= 0.0 }
function BpsRej(o: Opt, where: seq<int>): seq<R> {
  if BpsOk(o) then [] else [R(where, U("absent or not a non-negative integer basis-point rate"), if o.None? then JNull else o.v)]
}
function OptMinor(o: Opt): MInt { if o.None? || o.v == JNull then NoInt else AnInt(MinorV(o)) }
function OptRej(o: Opt, where: seq<int>): seq<R> { if o.None? || o.v == JNull then [] else MinorRej(o, where) }
function Trunc(a: int, d: int): int requires d > 0 { if a >= 0 then a / d else -((-a) / d) }
function Abs(x: int): int { if x < 0 then -x else x }

// ---- Buffers ----
function Where(list: seq<int>, i: nat, f: seq<int>): seq<int> { list + U("[") + Nat(i) + U("].") + f }
function Base(b: J, i: nat): seq<int> { Txt(FieldJ(b, U("buffer_id")), U("UNLABELLED-") + Nat(i + 1)) }
function OneBuf(b: J, i: nat, seen: seq<seq<int>>): Buf {
  var base := Base(b, i);
  Buf(if base in seen then base + U("-DUP-") + Nat(i + 1) else base,
      Txt(FieldJ(b, U("role")), U("unspecified")), Txt(FieldJ(b, U("asset_type")), U("unspecified")), Txt(FieldJ(b, U("backs")), U("none")),
      MinorV(FieldJ(b, U("balance_minor_units"))), OptMinor(FieldJ(b, U("min_minor_units"))), OptMinor(FieldJ(b, U("max_minor_units"))))
}
function OneBufRej(b: J, i: nat, seen: seq<seq<int>>): seq<R> {
  var base := Base(b, i);
  (if base in seen then [R(Where(U("buffers"), i, U("buffer_id")), U("duplicate buffer_id"), JStr(base))] else [])
  + MinorRej(FieldJ(b, U("balance_minor_units")), Where(U("buffers"), i, U("balance_minor_units")))
  + OptRej(FieldJ(b, U("min_minor_units")), Where(U("buffers"), i, U("min_minor_units")))
  + OptRej(FieldJ(b, U("max_minor_units")), Where(U("buffers"), i, U("max_minor_units")))
}
function Ids(bs: seq<Buf>): seq<seq<int>> { seq(|bs|, i requires 0 <= i < |bs| => bs[i].id) }
function BufsP(bs: seq<J>, n: nat): seq<Buf> requires n <= |bs| decreases n {
  if n == 0 then [] else var p := BufsP(bs, n - 1); p + [OneBuf(bs[n - 1], n - 1, Ids(p))]
}
function BufRejP(bs: seq<J>, n: nat): seq<R> requires n <= |bs| decreases n {
  if n == 0 then [] else BufRejP(bs, n - 1) + OneBufRej(bs[n - 1], n - 1, Ids(BufsP(bs, n - 1)))
}

// ---- The balances object: keys in insertion order, an assignment replaces the value of an existing key. ----
function Get(m: seq<(seq<int>, int)>, k: seq<int>): int decreases |m| { if |m| == 0 then 0 else if m[0].0 == k then m[0].1 else Get(m[1..], k) }
function Set(m: seq<(seq<int>, int)>, k: seq<int>, v: int): seq<(seq<int>, int)> decreases |m| {
  if |m| == 0 then [(k, v)] else if m[0].0 == k then [(k, v)] + m[1..] else [m[0]] + Set(m[1..], k, v)
}
function Init(bufs: seq<Buf>, n: nat): seq<(seq<int>, int)> requires n <= |bufs| decreases n {
  if n == 0 then [] else Set(Init(bufs, n - 1), bufs[n - 1].id, bufs[n - 1].before)
}

// ---- Movements ----
function AssetOf(bufs: seq<Buf>, id: seq<int>, i: nat): seq<int> decreases |bufs| - i { if i >= |bufs| then [] else if bufs[i].id == id then bufs[i].asset else AssetOf(bufs, id, i + 1) }
function OneMove(m: J, i: nat, bufs: seq<Buf>): Move {
  var from := MTxt(FieldJ(m, U("from")));
  var to := MTxt(FieldJ(m, U("to")));
  var fk := Known(from, bufs);
  var tk := Known(to, bufs);
  Move(Txt(FieldJ(m, U("movement_id")), U("MOVE-") + Nat(i + 1)), from, to, MinorV(FieldJ(m, U("amount_minor_units"))), fk && tk,
       fk && tk && AssetOf(bufs, from.t, 0) != AssetOf(bufs, to.t, 0))
}
function MJ(t: MText): J { if t.AText? then JStr(t.t) else JNull }
predicate Known(t: MText, bufs: seq<Buf>) { t.AText? && t.t in Ids(bufs) }
function OneMoveRej(m: J, i: nat, mv: Move, bufs: seq<Buf>): seq<R> {
  MinorRej(FieldJ(m, U("amount_minor_units")), Where(U("movements"), i, U("amount_minor_units")))
  + (if Known(mv.from, bufs) then [] else [R(Where(U("movements"), i, U("from")), U("unknown buffer_id"), MJ(mv.from))])
  + (if Known(mv.to, bufs) then [] else [R(Where(U("movements"), i, U("to")), U("unknown buffer_id"), MJ(mv.to))])
}
function Apply(m: seq<(seq<int>, int)>, mv: Move): seq<(seq<int>, int)> {
  if mv.from.AText? && mv.to.AText? then var m1 := Set(m, mv.from.t, Get(m, mv.from.t) - mv.amt); Set(m1, mv.to.t, Get(m1, mv.to.t) + mv.amt) else m
}

// ---- The whole computation, stage by stage. ----
function BufsIn(pp: Opt): seq<J> { ListOf(Field(pp, U("buffers"))) }
function MovesIn(pp: Opt): seq<J> { ListOf(Field(pp, U("movements"))) }
function Bufs(pp: Opt): seq<Buf> { BufsP(BufsIn(pp), |BufsIn(pp)|) }
function Moves(pp: Opt): seq<Move> { MovesOf(MovesIn(pp), Bufs(pp)) }
function MoveRejP(ms: seq<J>, n: nat, bufs: seq<Buf>): seq<R> requires n <= |ms| decreases n {
  if n == 0 then [] else MoveRejP(ms, n - 1, bufs) + OneMoveRej(ms[n - 1], n - 1, OneMove(ms[n - 1], n - 1, bufs), bufs)
}
function ModelOf(pp: Opt): seq<int> { var s := Txt(Field(pp, U("backing_model")), []); if s == U("vacuous") then s else U("segregated") }
function ModelRej(pp: Opt): seq<R> {
  var s := Txt(Field(pp, U("backing_model")), []);
  if s == U("vacuous") || s == U("segregated") || s == [] then [] else [R(U("backing_model"), U("must be \"vacuous\" or \"segregated\"; defaulted to segregated"), JStr(s))]
}
predicate Applicable(pp: Opt) { ModelOf(pp) != U("vacuous") }
function V(pp: Opt): int { MinorV(Field(pp, U("value_in_circulation_minor_units"))) }
function Cpc(pp: Opt): int { MinorV(Field(pp, U("cost_per_crossing_minor_units"))) }
function Bps(pp: Opt): int { var o := Field(pp, U("backing_ratio_bps")); if BpsOk(o) then o.v.r.Floor else 10000 }
function Ib(pp: Opt): int { var o := Field(pp, U("idle_cost_bps")); if BpsOk(o) then o.v.r.Floor else 0 }
function Req(pp: Opt): int { Trunc(V(pp) * Bps(pp), 10000) }

// The movement set applied in order to a working copy of the balances object.
function MapAt(m0: seq<(seq<int>, int)>, mvs: seq<Move>, k: nat): seq<(seq<int>, int)> requires k <= |mvs| decreases k {
  if k == 0 then m0 else var m := MapAt(m0, mvs, k - 1); if mvs[k - 1].applied then Apply(m, mvs[k - 1]) else m
}
function Agg(bufs: seq<Buf>, m: seq<(seq<int>, int)>, n: nat): int requires n <= |bufs| decreases n {
  if n == 0 then 0 else Agg(bufs, m, n - 1) + (if bufs[n - 1].backs == CIRC then Get(m, bufs[n - 1].id) else 0)
}
function OneBreach(b: Buf, bal: int): seq<Breach> {
  (if b.min.AnInt? && bal < b.min.i then [Breach(b.id, KBELOW, bal, b.min.i)] else [])
  + (if b.max.AnInt? && bal > b.max.i then [Breach(b.id, KABOVE, bal, b.max.i)] else [])
}
function BreachList(bufs: seq<Buf>, m: seq<(seq<int>, int)>, n: nat): seq<Breach> requires n <= |bufs| decreases n {
  if n == 0 then [] else BreachList(bufs, m, n - 1) + OneBreach(bufs[n - 1], Get(m, bufs[n - 1].id))
}
function Key(e: Breach): seq<int> { e.id + [58] + e.kind }
function KeysOf(es: seq<Breach>): seq<seq<int>> { seq(|es|, i requires 0 <= i < |es| => Key(es[i])) }
datatype Ctx = Ctx(bufs: seq<Buf>, mvs: seq<Move>, m0: seq<(seq<int>, int)>, applicable: bool, req: int, keys0: seq<seq<int>>)
predicate Short(c: Ctx, m: seq<(seq<int>, int)>) { c.applicable && Agg(c.bufs, m, |c.bufs|) < c.req }
predicate Breaks(c: Ctx, m: seq<(seq<int>, int)>) {
  Short(c, m) || exists e :: e in BreachList(c.bufs, m, |c.bufs|) && Key(e) !in c.keys0
}
function Search(c: Ctx, k: nat): Brk requires k <= |c.mvs| decreases |c.mvs| - k {
  if k == |c.mvs| then NoBrk
  else var mv := c.mvs[k]; var m := MapAt(c.m0, c.mvs, k + 1);
    if mv.applied && mv.from.AText? && mv.to.AText? && Breaks(c, m) then ABrk(mv.id, mv.from.t, mv.to.t, mv.amt, if Short(c, m) then R_BACKING else R_FLOOR) else Search(c, k + 1)
}
function MarginsP(bufs: seq<Buf>, m: seq<(seq<int>, int)>, n: nat): seq<Margin> requires n <= |bufs| decreases n {
  if n == 0 then [] else MarginsP(bufs, m, n - 1) + (if bufs[n - 1].min.AnInt? then [Margin(bufs[n - 1].id, Get(m, bufs[n - 1].id) - bufs[n - 1].min.i)] else [])
}
function Thin(ms: seq<Margin>, n: nat): MMargin requires n <= |ms| decreases n {
  if n == 0 then NoMargin else var t := Thin(ms, n - 1); if t.NoMargin? || ms[n - 1].m < t.g.m then AMargin(ms[n - 1]) else t
}
function IdleP(bufs: seq<Buf>, m: seq<(seq<int>, int)>, n: nat): int requires n <= |bufs| decreases n {
  if n == 0 then 0 else IdleP(bufs, m, n - 1) + (if bufs[n - 1].min.AnInt? && Get(m, bufs[n - 1].id) - bufs[n - 1].min.i > 0 then Get(m, bufs[n - 1].id) - bufs[n - 1].min.i else 0)
}
function CountP(mv: seq<Move>, n: nat, ext: bool): nat requires n <= |mv| decreases n {
  if n == 0 then 0 else CountP(mv, n - 1, ext) + (if mv[n - 1].applied && (mv[n - 1].ext || !ext) then 1 else 0)
}
function OBufs(bs: seq<Buf>, m: seq<(seq<int>, int)>): seq<OBuf> {
  seq(|bs|, i requires 0 <= i < |bs| => OBuf(bs[i].id, bs[i].role, bs[i].asset, bs[i].backs, bs[i].before, Get(m, bs[i].id), bs[i].min, bs[i].max))
}
function Rej(pp: Opt, bufs: seq<Buf>): seq<R> {
  var bo := Field(pp, U("buffers"));
  ModelRej(pp) + MinorRej(Field(pp, U("value_in_circulation_minor_units")), U("value_in_circulation_minor_units"))
  + BpsRej(Field(pp, U("backing_ratio_bps")), U("backing_ratio_bps")) + BpsRej(Field(pp, U("idle_cost_bps")), U("idle_cost_bps"))
  + MinorRej(Field(pp, U("cost_per_crossing_minor_units")), U("cost_per_crossing_minor_units"))
  + (if bo.Some? && bo.v.JArr? then [] else [R(U("buffers"), U("absent or not an array"), if bo.None? then JNull else JStr(TypeOf(bo.v)))])
  + BufRejP(BufsIn(pp), |BufsIn(pp)|) + MoveRejP(MovesIn(pp), |MovesIn(pp)|, bufs)
}
function Plural(n: int): seq<int> { if n == 1 then [] else U("s") }
function Rationale(pp: Opt, n: nat, ac: nat, aggB: int, aggA: int, brk: Brk): seq<seq<int>> {
  (if !Applicable(pp) then [RAT_VACUOUS] else RatBody(pp, n, ac, aggB, aggA))
  + (if brk.ABrk? then [RatBrk(brk)] else [])
  + [RAT_LAST]
}
opaque function RatBrk(brk: Brk): seq<int> requires brk.ABrk? { U("Movement ") + brk.id + U(" (") + brk.from + U(" -> ") + brk.to + U(") is the first to break the invariant: ") + brk.reason + U(".") }
opaque function RatBody(pp: Opt, n: nat, ac: nat, aggB: int, aggA: int): seq<seq<int>> ensures |RatBody(pp, n, ac, aggB, aggA)| == 4 {
  var ib := aggB >= Req(pp); var ia := aggA >= Req(pp);
  [Nat(n) + U(" declared buffer") + Plural(n) + U("; aggregate circulation-backing ") + Disp(aggB) + U(" before movements, required ") + Disp(Req(pp))
           + U(" at a ") + IntText(Bps(pp)) + U(" bps ratio against ") + Disp(V(pp)) + U(" in circulation."),
         if ib then U("Backing was intact before the declared movements.") else U("Backing was already short before the declared movements."),
         U("After ") + Nat(ac) + U(" applied movement") + Plural(ac) + U(", aggregate circulation-backing is ") + Disp(aggA) + U("."),
         if ia then U("Backing remains intact after the declared movements.")
         else if ib then U("Backing is short after the declared movements: composition shifted, not merely location.") else U("Backing remains short after the declared movements.")]
}

// ---- Where the integers stay within the range the kernel's doubles hold exactly (fits) ----
function SumAbsBal(bs: seq<Buf>, n: nat): int requires n <= |bs| decreases n {
  if n == 0 then 0 else SumAbsBal(bs, n - 1) + Abs(bs[n - 1].before) + (if bs[n - 1].min.AnInt? then Abs(bs[n - 1].min.i) else 0)
}
function SumAbsAmt(ms: seq<Move>, n: nat): int requires n <= |ms| decreases n { if n == 0 then 0 else SumAbsAmt(ms, n - 1) + Abs(ms[n - 1].amt) }
predicate Bounded(pp: Opt) {
  var a := SumAbsBal(Bufs(pp), |Bufs(pp)|) + SumAbsAmt(Moves(pp), |Moves(pp)|); var nb := |Bufs(pp)|;
  (nb + 1) * a <= TWO53 && Abs(V(pp) * Bps(pp)) <= TWO53 && (nb + 1) * a * Ib(pp) <= TWO53 && |Moves(pp)| * Abs(Cpc(pp)) <= TWO53
}
predicate TextOk(pp: Opt) {
  MinorOk(Field(pp, U("value_in_circulation_minor_units"))) && MinorOk(Field(pp, U("cost_per_crossing_minor_units")))
  && (forall b :: b in BufsIn(pp) ==> MinorOk(FieldJ(b, U("balance_minor_units"))) && MinorOk(FieldJ(b, U("min_minor_units"))) && MinorOk(FieldJ(b, U("max_minor_units"))))
  && (forall m :: m in MovesIn(pp) ==> MinorOk(FieldJ(m, U("amount_minor_units"))))
}
predicate ProtoId(pp: Opt) { exists i :: 0 <= i < |BufsIn(pp)| && Base(BufsIn(pp)[i], i) == U("__proto__") }
predicate Modelled(pp: Opt) { Bounded(pp) && TextOk(pp) && !ProtoId(pp) }

function MovesOf(ms: seq<J>, bufs: seq<Buf>): seq<Move> { seq(|ms|, k requires 0 <= k < |ms| => OneMove(ms[k], k, bufs)) }
function CtxOf(pp: Opt, bufs: seq<Buf>): Ctx {
  var mvs := MovesOf(MovesIn(pp), bufs); var m0 := Init(bufs, |bufs|);
  Ctx(bufs, mvs, m0, Applicable(pp), Req(pp), KeysOf(BreachList(bufs, m0, |bufs|)))
}
opaque function Result(pp: Opt, c: Ctx): Out {
  var bufs := c.bufs; var mvs := c.mvs; var m0 := c.m0; var mf := MapAt(m0, mvs, |mvs|); var applicable := c.applicable;
  var aggB := Agg(bufs, m0, |bufs|); var aggA := Agg(bufs, mf, |bufs|); var req := c.req; var brk := Search(c, 0);
  var margins := MarginsP(bufs, mf, |bufs|); var idle := IdleP(bufs, mf, |bufs|); var idleCost := Trunc(idle * Ib(pp), 10000);
  var cross := CountP(mvs, |mvs|, true); var crossCost := cross * Cpc(pp);
  var asof := Field(pp, U("as_of"));
  Out(Modelled(pp), if asof.Some? && asof.v.JStr? && IsoDate(asof.v.s) then AText(asof.v.s) else NoText, ModelOf(pp), applicable, V(pp), Disp(V(pp)), Bps(pp), req, Disp(req),
      |bufs|, OBufs(bufs, mf), aggB, Disp(aggB), if applicable then ABool(aggB >= req) else NoBool, BreachList(bufs, m0, |bufs|),
      aggA, Disp(aggA), if applicable then ABool(aggA >= req) else NoBool, BreachList(bufs, mf, |bufs|),
      mvs, brk, margins, Thin(margins, |margins|), idle, idleCost, Disp(idleCost), cross, crossCost, Disp(crossCost),
      Rej(pp, bufs), Rationale(pp, |bufs|, CountP(mvs, |mvs|, false), aggB, aggA, brk), NOTE)
}

opaque function Compute(pp: Opt): Out {
  Result(pp, CtxOf(pp, Bufs(pp)))
}

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.fits <==> STextOk(pp) && !SProto(pp) && (|o.bufs| + 1) * (SAbsBal(o.bufs, |o.bufs|) + SAbsAmt(o.moves, |o.moves|)) <= TWO53 && SAbs(o.v * o.bps) <= TWO53 && (|o.bufs| + 1) * (SAbsBal(o.bufs, |o.bufs|) + SAbsAmt(o.moves, |o.moves|)) * SIb(pp) <= TWO53 && |o.moves| * SAbs(SMinor(SF(pp, U("cost_per_crossing_minor_units")))) <= TWO53
  ensures o.count == |SList(pp, U("buffers"))| && |o.bufs| == o.count && |o.moves| == |SList(pp, U("movements"))|
  ensures forall i :: 0 <= i < |o.bufs| ==> o.bufs[i].before == SMinor(SBF(pp, i, U("balance_minor_units"))) && o.bufs[i].min == SOptMinor(SBF(pp, i, U("min_minor_units"))) && o.bufs[i].max == SOptMinor(SBF(pp, i, U("max_minor_units"))) && o.bufs[i].backs == STxt(SBF(pp, i, U("backs")), U("none")) && o.bufs[i].asset == STxt(SBF(pp, i, U("asset_type")), U("unspecified")) && o.bufs[i].role == STxt(SBF(pp, i, U("role")), U("unspecified"))
  ensures forall i :: 0 <= i < |o.bufs| ==> (o.bufs[i].id == SBase(pp, i) <==> SBase(pp, i) !in SIdsUpTo(o.bufs, i))
  ensures o.v == SMinor(SF(pp, U("value_in_circulation_minor_units"))) && o.bps == SBps(SF(pp, U("backing_ratio_bps")), 10000)
  ensures (o.v * o.bps >= 0 ==> o.req * 10000 <= o.v * o.bps < o.req * 10000 + 10000) && (o.v * o.bps < 0 ==> o.req * 10000 - 10000 < o.v * o.bps <= o.req * 10000)
  ensures (o.model == U("vacuous") <==> STxt(SF(pp, U("backing_model")), []) == U("vacuous")) && (o.model == U("vacuous") || o.model == U("segregated")) && (o.applicable <==> o.model == U("segregated"))
  ensures o.intactB == (if o.applicable then ABool(o.aggB >= o.req) else NoBool) && o.intactA == (if o.applicable then ABool(o.aggA >= o.req) else NoBool)
  ensures o.aggA == SCircA(o.bufs, |o.bufs|) && (SDistinct(o.bufs) ==> o.aggB == SCircB(o.bufs, |o.bufs|))
  ensures SDistinct(o.bufs) ==> forall i :: 0 <= i < |o.bufs| ==> o.bufs[i].after == o.bufs[i].before + SFlow(o.moves, |o.moves|, o.bufs[i].id, true) - SFlow(o.moves, |o.moves|, o.bufs[i].id, false)
  ensures forall k :: 0 <= k < |o.moves| ==> o.moves[k].from == SMT(SMF(pp, k, U("from"))) && o.moves[k].to == SMT(SMF(pp, k, U("to"))) && o.moves[k].amt == SMinor(SMF(pp, k, U("amount_minor_units"))) && (o.moves[k].applied <==> o.moves[k].from.AText? && o.moves[k].to.AText? && SHasId(o.bufs, o.moves[k].from.t) && SHasId(o.bufs, o.moves[k].to.t)) && (o.moves[k].ext <==> o.moves[k].applied && SAsset(o.bufs, o.moves[k].from.t, 0) != SAsset(o.bufs, o.moves[k].to.t, 0))
  ensures o.cross == SCountExt(o.moves, |o.moves|) && o.crossCost == o.cross * SMinor(SF(pp, U("cost_per_crossing_minor_units")))
  ensures o.brA == SBreaches(o.bufs, |o.bufs|, true) && (SDistinct(o.bufs) ==> o.brB == SBreaches(o.bufs, |o.bufs|, false))
  ensures o.brk.ABrk? ==> (o.brk.reason == R_FLOOR || (o.brk.reason == R_BACKING && o.applicable)) && exists k :: 0 <= k < |o.moves| && o.moves[k].applied && o.moves[k].id == o.brk.id && o.moves[k].from == AText(o.brk.from) && o.moves[k].to == AText(o.brk.to) && o.moves[k].amt == o.brk.amt
  ensures o.brk.NoBrk? && (exists k :: 0 <= k < |o.moves| && o.moves[k].applied) ==> (o.applicable ==> o.aggA >= o.req) && forall e :: e in o.brA ==> SKey(e) in SKeys(o.brB)
  ensures o.margins == SMargins(o.bufs, |o.bufs|) && (o.thin.NoMargin? <==> |o.margins| == 0) && (o.thin.AMargin? ==> o.thin.g in o.margins && forall g :: g in o.margins ==> o.thin.g.m <= g.m)
  ensures o.idle == SIdle(o.bufs, |o.bufs|) && o.idle >= 0 && o.idleCost * 10000 <= o.idle * SIb(pp) < o.idleCost * 10000 + 10000
  ensures o.vd == SDisp(o.v) && o.reqd == SDisp(o.req) && o.aggBd == SDisp(o.aggB) && o.aggAd == SDisp(o.aggA) && o.idleD == SDisp(o.idleCost) && o.crossD == SDisp(o.crossCost)
  ensures o.as_of == (if SF(pp, U("as_of")).Some? && SF(pp, U("as_of")).v.JStr? && SIso(SF(pp, U("as_of")).v.s) then AText(SF(pp, U("as_of")).v.s) else NoText)
  ensures (!SBpsOk(SF(pp, U("backing_ratio_bps"))) ==> exists r :: r in o.rej && r.where == U("backing_ratio_bps")) && (!SBpsOk(SF(pp, U("idle_cost_bps"))) ==> exists r :: r in o.rej && r.where == U("idle_cost_bps")) && (!(SF(pp, U("buffers")).Some? && SF(pp, U("buffers")).v.JArr?) ==> exists r :: r in o.rej && r.where == U("buffers"))
  ensures |o.rat| == (if o.applicable then 4 else 1) + (if o.brk.ABrk? then 1 else 0) + 1 && o.rat[|o.rat| - 1] == RAT_LAST && (!o.applicable ==> o.rat[0] == RAT_VACUOUS) && o.note == NOTE
{
  o := Compute(pp);
  A1(pp); A1b(pp); A2(pp); A3(pp); A4(pp); A5(pp); A6(pp); A7(pp); A8(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

// ---- Specification helpers, separate from the model's functions ----
opaque function SF(pp: Opt, key: seq<int>): Opt { if pp.Some? && pp.v.JObj? then LookupPairs(pp.v.o, key) else None }
opaque function SList(pp: Opt, key: seq<int>): seq<J> { var f := SF(pp, key); if f.Some? && f.v.JArr? then f.v.a else [] }
opaque function SObjF(j: J, key: seq<int>): Opt { if j.JObj? then LookupPairs(j.o, key) else None }
opaque function SBF(pp: Opt, i: int, key: seq<int>): Opt { var l := SList(pp, U("buffers")); if 0 <= i < |l| then SObjF(l[i], key) else None }
opaque function SMF(pp: Opt, i: int, key: seq<int>): Opt { var l := SList(pp, U("movements")); if 0 <= i < |l| then SObjF(l[i], key) else None }
opaque predicate SSafe(o: Opt) { o.Some? && o.v.JNum? && o.v.r.Floor as real == o.v.r && SAbs(o.v.r.Floor) <= MAXSAFE }
opaque function SMinor(o: Opt): int { if o.Some? && o.v.JNum? && SSafe(o) then o.v.r.Floor else 0 }
opaque function SOptMinor(o: Opt): MInt { if o == None || o == Some(JNull) then NoInt else AnInt(SMinor(o)) }
opaque predicate SBpsOk(o: Opt) { o.Some? && o.v.JNum? && SSafe(o) && o.v.r.Floor >= 0 }
opaque function SBps(o: Opt, d: int): int { if o.Some? && o.v.JNum? && SBpsOk(o) then o.v.r.Floor else d }
opaque function SIb(pp: Opt): int { SBps(SF(pp, U("idle_cost_bps")), 0) }
opaque function STxt(o: Opt, d: seq<int>): seq<int> { if o.Some? && o.v.JStr? && Trim(o.v.s) != [] then Trim(o.v.s) else d }
opaque function SMT(o: Opt): MText { if o.Some? && o.v.JStr? && Trim(o.v.s) != [] then AText(Trim(o.v.s)) else NoText }
opaque function SDec(n: nat): seq<int> { if n <= 9 then [48 + n] else SDec(n / 10) + [48 + n % 10] }
opaque function SBase(pp: Opt, i: nat): seq<int> { STxt(SBF(pp, i, U("buffer_id")), U("UNLABELLED-") + SDec(i + 1)) }
opaque function SIdsUpTo(bs: seq<OBuf>, i: int): seq<seq<int>> requires 0 <= i <= |bs| { seq(i, j requires 0 <= j < i => bs[j].id) }
opaque predicate SDistinct(bs: seq<OBuf>) { forall i, j :: 0 <= i < j < |bs| ==> bs[i].id != bs[j].id }
opaque function SAbs(x: int): int { if x >= 0 then x else 0 - x }
opaque function SAbsBal(bs: seq<OBuf>, n: int): int requires 0 <= n <= |bs| { if n == 0 then 0 else SAbsBal(bs, n - 1) + SAbs(bs[n - 1].before) + (match bs[n - 1].min case AnInt(x) => SAbs(x) case NoInt => 0) }
opaque function SAbsAmt(ms: seq<Move>, n: int): int requires 0 <= n <= |ms| { if n == 0 then 0 else SAbsAmt(ms, n - 1) + SAbs(ms[n - 1].amt) }
opaque predicate SFitsText(o: Opt) { o.None? || o.v.JNull? || o.v.JNum? || o.v == JStr([]) || SSafe(o) || StrOf(o.v).AText? }
opaque predicate STextOk(pp: Opt) {
  SFitsText(SF(pp, U("value_in_circulation_minor_units"))) && SFitsText(SF(pp, U("cost_per_crossing_minor_units")))
  && (forall i :: 0 <= i < |SList(pp, U("buffers"))| ==> SFitsText(SBF(pp, i, U("balance_minor_units"))) && SFitsText(SBF(pp, i, U("min_minor_units"))) && SFitsText(SBF(pp, i, U("max_minor_units"))))
  && (forall i :: 0 <= i < |SList(pp, U("movements"))| ==> SFitsText(SMF(pp, i, U("amount_minor_units"))))
}
opaque predicate SProto(pp: Opt) { exists i :: 0 <= i < |SList(pp, U("buffers"))| && STxt(SBF(pp, i, U("buffer_id")), []) == U("__proto__") }
opaque function SCircA(bs: seq<OBuf>, n: int): int requires 0 <= n <= |bs| { if n == 0 then 0 else SCircA(bs, n - 1) + (if bs[n - 1].backs == U("circulation") then bs[n - 1].after else 0) }
opaque function SCircB(bs: seq<OBuf>, n: int): int requires 0 <= n <= |bs| { if n == 0 then 0 else SCircB(bs, n - 1) + (if bs[n - 1].backs == U("circulation") then bs[n - 1].before else 0) }
// Amount moved into (inflow) or out of a buffer by the applied movements.
opaque function SFlow(ms: seq<Move>, n: int, id: seq<int>, inflow: bool): int requires 0 <= n <= |ms| {
  if n == 0 then 0 else SFlow(ms, n - 1, id, inflow) + (if ms[n - 1].applied && (if inflow then ms[n - 1].to else ms[n - 1].from) == AText(id) then ms[n - 1].amt else 0)
}
opaque predicate SHasId(bs: seq<OBuf>, id: seq<int>) { exists i :: 0 <= i < |bs| && bs[i].id == id }
opaque function SAsset(bs: seq<OBuf>, id: seq<int>, i: nat): seq<int> decreases |bs| - i { if i >= |bs| then [] else if bs[i].id == id then bs[i].asset else SAsset(bs, id, i + 1) }
opaque function SCountExt(ms: seq<Move>, n: int): int requires 0 <= n <= |ms| { if n == 0 then 0 else SCountExt(ms, n - 1) + (if ms[n - 1].applied && ms[n - 1].ext then 1 else 0) }
opaque function SBreaches(bs: seq<OBuf>, n: int, after: bool): seq<Breach> requires 0 <= n <= |bs| {
  if n == 0 then [] else
    var b := bs[n - 1]; var bal := if after then b.after else b.before;
    SBreaches(bs, n - 1, after) + (if b.min.AnInt? && bal < b.min.i then [Breach(b.id, U("BUFFER_BELOW_FLOOR"), bal, b.min.i)] else []) + (if b.max.AnInt? && bal > b.max.i then [Breach(b.id, U("BUFFER_ABOVE_CEILING"), bal, b.max.i)] else [])
}
opaque function SKey(e: Breach): seq<int> { e.id + [58] + e.kind }
opaque function SKeys(es: seq<Breach>): seq<seq<int>> { seq(|es|, i requires 0 <= i < |es| => SKey(es[i])) }
opaque function SMargins(bs: seq<OBuf>, n: int): seq<Margin> requires 0 <= n <= |bs| { if n == 0 then [] else SMargins(bs, n - 1) + (if bs[n - 1].min.AnInt? then [Margin(bs[n - 1].id, bs[n - 1].after - bs[n - 1].min.i)] else []) }
opaque function SIdle(bs: seq<OBuf>, n: int): int requires 0 <= n <= |bs| { if n == 0 then 0 else SIdle(bs, n - 1) + (if bs[n - 1].min.AnInt? && bs[n - 1].after > bs[n - 1].min.i then bs[n - 1].after - bs[n - 1].min.i else 0) }
// display: the digits of |x| / 100, a point, then the tens and units digits of |x| % 100.
opaque function SDisp(x: int): seq<int> { var a := if x < 0 then -x else x; (if x < 0 then [45] else []) + SDec(a / 100) + [46] + [48 + (a % 100) / 10, 48 + a % 10] }
opaque predicate SIso(s: seq<int>) { |s| == 10 && (forall k :: 0 <= k < 10 && k != 4 && k != 7 ==> 48 <= s[k] <= 57) && s[4] == 45 && s[7] == 45 }

// ---- Proofs ----
lemma UFacts() ensures U("vacuous") != U("segregated") && |U("UNLABELLED-")| == 11 && U("UNLABELLED-")[0] == 85 && |U("__proto__")| == 9 && U("__proto__")[0] == 95 && U("vacuous") != [] && |U("-DUP-")| == 5 { reveal U(); }
lemma Res(pp: Opt) ensures Compute(pp) == Result(pp, CtxOf(pp, Bufs(pp))) { reveal Compute(); }
function MF(pp: Opt): seq<(seq<int>, int)> { var c := CtxOf(pp, Bufs(pp)); MapAt(c.m0, c.mvs, |c.mvs|) }
lemma FB(pp: Opt) ensures var o := Compute(pp); var c := CtxOf(pp, Bufs(pp)); o.bufs == OBufs(c.bufs, MF(pp)) && o.count == |c.bufs| && o.moves == c.mvs && c.bufs == Bufs(pp)
{ reveal Compute(), Result(); }
lemma FA(pp: Opt) ensures var o := Compute(pp); var c := CtxOf(pp, Bufs(pp)); o.fits == Modelled(pp) && o.v == V(pp) && o.bps == Bps(pp) && o.req == Req(pp) && o.model == ModelOf(pp) && o.applicable == Applicable(pp)
{ reveal Compute(), Result(); }
lemma FC(pp: Opt) ensures var o := Compute(pp); var c := CtxOf(pp, Bufs(pp)); o.cross == CountP(c.mvs, |c.mvs|, true) && o.crossCost == o.cross * Cpc(pp)
{ reveal Compute(), Result(); }
lemma FD(pp: Opt)
  ensures var o := Compute(pp); o.vd == Disp(o.v) && o.reqd == Disp(o.req) && o.aggBd == Disp(o.aggB) && o.aggAd == Disp(o.aggA) && o.idleD == Disp(o.idleCost) && o.crossD == Disp(o.crossCost)
  ensures var o := Compute(pp); var a := Field(pp, U("as_of")); o.as_of == (if a.Some? && a.v.JStr? && IsoDate(a.v.s) then AText(a.v.s) else NoText)
  ensures var o := Compute(pp); var c := CtxOf(pp, Bufs(pp)); o.rej == Rej(pp, c.bufs) && o.note == NOTE && o.applicable == Applicable(pp)
  ensures var o := Compute(pp); var c := CtxOf(pp, Bufs(pp)); o.rat == Rationale(pp, |c.bufs|, CountP(c.mvs, |c.mvs|, false), o.aggB, o.aggA, o.brk)
{ reveal Compute(), Result(); }
lemma DecNat(n: nat) ensures SDec(n) == Nat(n) decreases n { reveal SDec();   if n > 9 { DecNat(n / 10); } }
lemma BufsPAt(bs: seq<J>, n: nat) requires n <= |bs|
  ensures |BufsP(bs, n)| == n && forall i :: 0 <= i < n ==> BufsP(bs, n)[i] == OneBuf(bs[i], i, Ids(BufsP(bs, i)))
  decreases n
{  if n > 0 { BufsPAt(bs, n - 1); } }
lemma GetSet(m: seq<(seq<int>, int)>, k: seq<int>, v: int, x: seq<int>) ensures Get(Set(m, k, v), x) == if k == x then v else Get(m, x) decreases |m|
{ if |m| > 0 && m[0].0 != k { GetSet(m[1..], k, v, x); assert Set(m, k, v)[1..] == Set(m[1..], k, v); } }
predicate DistinctB(bufs: seq<Buf>) { forall i, j :: 0 <= i < j < |bufs| ==> bufs[i].id != bufs[j].id }
lemma InitGet(bufs: seq<Buf>, n: nat) requires n <= |bufs| && DistinctB(bufs)
  ensures forall i :: 0 <= i < n ==> Get(Init(bufs, n), bufs[i].id) == bufs[i].before decreases n
{
  if n > 0 {
    InitGet(bufs, n - 1);
    forall i | 0 <= i < n ensures Get(Init(bufs, n), bufs[i].id) == bufs[i].before { GetSet(Init(bufs, n - 1), bufs[n - 1].id, bufs[n - 1].before, bufs[i].id); }
  }
}
predicate WF(mvs: seq<Move>) { forall j :: 0 <= j < |mvs| ==> mvs[j].applied ==> mvs[j].from.AText? && mvs[j].to.AText? }
lemma Flow(m0: seq<(seq<int>, int)>, mvs: seq<Move>, k: nat, x: seq<int>) requires k <= |mvs| && WF(mvs)
  ensures Get(MapAt(m0, mvs, k), x) == Get(m0, x) + SFlow(mvs, k, x, true) - SFlow(mvs, k, x, false) decreases k
{ reveal SFlow(); 
  if k > 0 {
    Flow(m0, mvs, k - 1, x);
    var mv := mvs[k - 1]; var m := MapAt(m0, mvs, k - 1);
    if mv.applied {
      var m1 := Set(m, mv.from.t, Get(m, mv.from.t) - mv.amt);
      GetSet(m, mv.from.t, Get(m, mv.from.t) - mv.amt, x); GetSet(m, mv.from.t, Get(m, mv.from.t) - mv.amt, mv.to.t);
      GetSet(m1, mv.to.t, Get(m1, mv.to.t) + mv.amt, x);
    }
  }
}
lemma MovesFacts(pp: Opt) ensures var c := CtxOf(pp, Bufs(pp)); WF(c.mvs) && |c.mvs| == |MovesIn(pp)| && c.bufs == Bufs(pp) {}
lemma OB(bufs: seq<Buf>, m: seq<(seq<int>, int)>) ensures var ob := OBufs(bufs, m); |ob| == |bufs| && forall i :: 0 <= i < |bufs| ==> ob[i].id == bufs[i].id && ob[i].before == bufs[i].before && ob[i].after == Get(m, bufs[i].id) && ob[i].min == bufs[i].min && ob[i].max == bufs[i].max && ob[i].backs == bufs[i].backs && ob[i].asset == bufs[i].asset && ob[i].role == bufs[i].role {}
lemma MirrorA(bufs: seq<Buf>, m: seq<(seq<int>, int)>, n: nat) requires n <= |bufs|
  ensures var ob := OBufs(bufs, m); Agg(bufs, m, n) == SCircA(ob, n) && BreachList(bufs, m, n) == SBreaches(ob, n, true) && MarginsP(bufs, m, n) == SMargins(ob, n) && IdleP(bufs, m, n) == SIdle(ob, n) && SumAbsBal(bufs, n) == SAbsBal(ob, n)
  decreases n
{ reveal SCircA(), SBreaches(), SMargins(), SIdle(), SAbsBal(), SAbs();   OB(bufs, m); if n > 0 { MirrorA(bufs, m, n - 1); } }
lemma MirrorB(bufs: seq<Buf>, m2: seq<(seq<int>, int)>, n: nat) requires n <= |bufs| && DistinctB(bufs)
  ensures var m := Init(bufs, |bufs|); var ob := OBufs(bufs, m2); Agg(bufs, m, n) == SCircB(ob, n) && BreachList(bufs, m, n) == SBreaches(ob, n, false)
  decreases n
{ reveal SCircB(), SBreaches();   OB(bufs, m2); InitGet(bufs, |bufs|); if n > 0 { MirrorB(bufs, m2, n - 1); } }
lemma IdleNonneg(bs: seq<OBuf>, n: int) requires 0 <= n <= |bs| ensures SIdle(bs, n) >= 0 { reveal SIdle();   if n > 0 { IdleNonneg(bs, n - 1); } }
lemma ThinFacts(ms: seq<Margin>, n: nat) requires n <= |ms|
  ensures (Thin(ms, n).NoMargin? <==> n == 0) && (Thin(ms, n).AMargin? ==> Thin(ms, n).g in ms[..n] && forall j :: 0 <= j < n ==> Thin(ms, n).g.m <= ms[j].m) decreases n
{  if n > 0 { ThinFacts(ms, n - 1); assert ms[..n] == ms[..n - 1] + [ms[n - 1]]; } }
lemma CountMirror(ms: seq<Move>, n: nat) requires n <= |ms| ensures CountP(ms, n, true) == SCountExt(ms, n) && SumAbsAmt(ms, n) == SAbsAmt(ms, n) decreases n { reveal SCountExt(), SAbsAmt(), SAbs();   if n > 0 { CountMirror(ms, n - 1); } }
lemma AssetMirror(bufs: seq<Buf>, m: seq<(seq<int>, int)>, id: seq<int>, i: nat) ensures AssetOf(bufs, id, i) == SAsset(OBufs(bufs, m), id, i) decreases |bufs| - i { reveal SAsset();   OB(bufs, m); if i < |bufs| { AssetMirror(bufs, m, id, i + 1); } }
lemma IdsIn(bufs: seq<Buf>, m: seq<(seq<int>, int)>, x: seq<int>) ensures (x in Ids(bufs)) <==> SHasId(OBufs(bufs, m), x)
{ reveal SHasId();   OB(bufs, m); if x in Ids(bufs) { var i :| 0 <= i < |Ids(bufs)| && Ids(bufs)[i] == x; assert OBufs(bufs, m)[i].id == x; } if SHasId(OBufs(bufs, m), x) { var i :| 0 <= i < |bufs| && OBufs(bufs, m)[i].id == x; assert Ids(bufs)[i] == x; } }
lemma Pad(r: nat) requires r < 100 ensures Pad2(Nat(r)) == [48 + r / 10, 48 + r % 10] { }
lemma DispEq(x: int) ensures Disp(x) == SDisp(x) { reveal SDisp();   var a := if x < 0 then -x else x; DecNat(a / 100); Pad(a % 100); }
lemma TruncFacts(a: int) ensures var q := Trunc(a, 10000); (a >= 0 ==> q * 10000 <= a < q * 10000 + 10000) && (a < 0 ==> q * 10000 - 10000 < a <= q * 10000) {}

// Buffers, their fields and their ids.
lemma A1(pp: Opt)
  ensures var o := Compute(pp); o.count == |SList(pp, U("buffers"))| && |o.bufs| == o.count && |o.moves| == |SList(pp, U("movements"))|
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.bufs| ==> o.bufs[i].before == SMinor(SBF(pp, i, U("balance_minor_units"))) && o.bufs[i].min == SOptMinor(SBF(pp, i, U("min_minor_units"))) && o.bufs[i].max == SOptMinor(SBF(pp, i, U("max_minor_units"))) && o.bufs[i].backs == STxt(SBF(pp, i, U("backs")), U("none")) && o.bufs[i].asset == STxt(SBF(pp, i, U("asset_type")), U("unspecified")) && o.bufs[i].role == STxt(SBF(pp, i, U("role")), U("unspecified"))
{ reveal SBF(), SBase(), SIdsUpTo(), SList();  
  FB(pp); MovesFacts(pp); FieldsEq(pp);
  var bs := BufsIn(pp); var o := Compute(pp); var c := CtxOf(pp, Bufs(pp));
  BufsPAt(bs, |bs|); OB(c.bufs, MF(pp));
  forall i | 0 <= i < |o.bufs| ensures o.bufs[i].before == SMinor(SBF(pp, i, U("balance_minor_units"))) && o.bufs[i].min == SOptMinor(SBF(pp, i, U("min_minor_units"))) && o.bufs[i].max == SOptMinor(SBF(pp, i, U("max_minor_units"))) && o.bufs[i].backs == STxt(SBF(pp, i, U("backs")), U("none")) && o.bufs[i].asset == STxt(SBF(pp, i, U("asset_type")), U("unspecified")) && o.bufs[i].role == STxt(SBF(pp, i, U("role")), U("unspecified")) {
    var b := bs[i];
    assert o.bufs[i].before == c.bufs[i].before && c.bufs[i] == OneBuf(b, i, Ids(BufsP(bs, i)));
    var f1, f2, f3, f4, f5, f6 := FieldJ(b, U("balance_minor_units")), FieldJ(b, U("min_minor_units")), FieldJ(b, U("max_minor_units")), FieldJ(b, U("backs")), FieldJ(b, U("asset_type")), FieldJ(b, U("role"));
    assert SBF(pp, i, U("balance_minor_units")) == f1 && SBF(pp, i, U("min_minor_units")) == f2 && SBF(pp, i, U("max_minor_units")) == f3 && SBF(pp, i, U("backs")) == f4 && SBF(pp, i, U("asset_type")) == f5 && SBF(pp, i, U("role")) == f6;
    assert SMinor(f1) == MinorV(f1) && SOptMinor(f2) == OptMinor(f2) && SOptMinor(f3) == OptMinor(f3) && STxt(f4, U("none")) == Txt(f4, U("none")) && STxt(f5, U("unspecified")) == Txt(f5, U("unspecified")) && STxt(f6, U("unspecified")) == Txt(f6, U("unspecified"));
  }
}

// The ids: a buffer keeps its declared (or generated) id exactly when no earlier buffer has it.
lemma A1b(pp: Opt)
  ensures var o := Compute(pp); forall i :: 0 <= i < |o.bufs| ==> (o.bufs[i].id == SBase(pp, i) <==> SBase(pp, i) !in SIdsUpTo(o.bufs, i))
{
  FB(pp); var o := Compute(pp); var c := CtxOf(pp, Bufs(pp)); var bs := BufsIn(pp);
  OB(c.bufs, MF(pp)); BufsPAt(bs, |bs|);
  forall i | 0 <= i < |o.bufs| ensures o.bufs[i].id == SBase(pp, i) <==> SBase(pp, i) !in SIdsUpTo(o.bufs, i) {
    IdAt(pp, bs, i);
    assert SIdsUpTo(o.bufs, i) == SIdsUpToB(Bufs(pp), i) by { reveal SIdsUpTo(); }
  }
}
function SIdsUpToB(bs: seq<Buf>, i: int): seq<seq<int>> requires 0 <= i <= |bs| { seq(i, j requires 0 <= j < i => bs[j].id) }
lemma IdAt(pp: Opt, bs: seq<J>, i: nat) requires bs == BufsIn(pp) && i < |bs|
  ensures var b := Bufs(pp); |b| == |bs| && (b[i].id == SBase(pp, i) <==> SBase(pp, i) !in SIdsUpToB(b, i))
{
  reveal SBF(), SBase(), SList();
  var b := Bufs(pp);
  BufsPAt(bs, |bs|); BufsPAt(bs, i); DecNat(i + 1); UFacts(); FieldsEq(pp);
  assert SIdsUpToB(b, i) == Ids(BufsP(bs, i));
  assert SBase(pp, i) == Base(bs[i], i);
  var base := Base(bs[i], i);
  assert b[i] == OneBuf(bs[i], i, Ids(BufsP(bs, i)));
  if base in Ids(BufsP(bs, i)) { assert |b[i].id| > |base|; }
}

lemma FieldsEq(pp: Opt)
  ensures forall k :: SF(pp, k) == Field(pp, k)
  ensures SList(pp, U("buffers")) == BufsIn(pp) && SList(pp, U("movements")) == MovesIn(pp)
  ensures forall o: Opt :: SSafe(o) == SafeInt(o)
  ensures forall o: Opt :: SMinor(o) == MinorV(o)
  ensures forall o: Opt :: SOptMinor(o) == OptMinor(o)
  ensures forall o: Opt :: SBpsOk(o) == BpsOk(o)
  ensures forall o: Opt :: SFitsText(o) == MinorOk(o)
  ensures forall o: Opt, d :: STxt(o, d) == Txt(o, d)
  ensures forall o: Opt :: SMT(o) == MTxt(o)
  ensures forall j: J, k :: SObjF(j, k) == FieldJ(j, k)
  ensures forall x :: SAbs(x) == Abs(x)
  ensures forall o: Opt, d :: SBps(o, d) == if BpsOk(o) then o.v.r.Floor else d
{ reveal SF(), SList(), SObjF(), SSafe(), SMinor(), SOptMinor(), SBpsOk(), SBps(), STxt(), SMT(), SFitsText(), SAbs();  }

lemma TextEq(pp: Opt) ensures TextOk(pp) <==> STextOk(pp)
{ reveal STextOk(), SBF(), SMF(), SList(); FieldsEq(pp); var bs := BufsIn(pp);
  assert TextOk(pp) <==> STextOk(pp) by {
    if TextOk(pp) { forall i | 0 <= i < |bs| ensures SFitsText(SBF(pp, i, U("balance_minor_units"))) && SFitsText(SBF(pp, i, U("min_minor_units"))) && SFitsText(SBF(pp, i, U("max_minor_units"))) { assert bs[i] in bs; } 
      forall i | 0 <= i < |MovesIn(pp)| ensures SFitsText(SMF(pp, i, U("amount_minor_units"))) { assert MovesIn(pp)[i] in MovesIn(pp); } }
    if STextOk(pp) { forall b | b in bs ensures MinorOk(FieldJ(b, U("balance_minor_units"))) && MinorOk(FieldJ(b, U("min_minor_units"))) && MinorOk(FieldJ(b, U("max_minor_units"))) { var i :| 0 <= i < |bs| && bs[i] == b; assert SBF(pp, i, U("balance_minor_units")) == FieldJ(b, U("balance_minor_units")); }
      forall m | m in MovesIn(pp) ensures MinorOk(FieldJ(m, U("amount_minor_units"))) { var i :| 0 <= i < |MovesIn(pp)| && MovesIn(pp)[i] == m; assert SMF(pp, i, U("amount_minor_units")) == FieldJ(m, U("amount_minor_units")); } }
  }
}
lemma ProtoEq(pp: Opt) ensures ProtoId(pp) <==> SProto(pp)
{ reveal SProto(), SBF(), SList(); FieldsEq(pp); var bs := BufsIn(pp);
  assert ProtoId(pp) <==> SProto(pp) by {
    forall i | 0 <= i < |bs| ensures Base(bs[i], i) == U("__proto__") <==> STxt(SBF(pp, i, U("buffer_id")), []) == U("__proto__") {
      var f := FieldJ(bs[i], U("buffer_id"));
      UFacts();
      if !(f.Some? && f.v.JStr? && |Trim(f.v.s)| > 0) { assert Base(bs[i], i)[0] == 85; }
    }
  }}

// Where the model's integers match the kernel's doubles.
lemma A2(pp: Opt)
  ensures var o := Compute(pp); o.fits <==> STextOk(pp) && !SProto(pp) && (|o.bufs| + 1) * (SAbsBal(o.bufs, |o.bufs|) + SAbsAmt(o.moves, |o.moves|)) <= TWO53 && SAbs(o.v * o.bps) <= TWO53 && (|o.bufs| + 1) * (SAbsBal(o.bufs, |o.bufs|) + SAbsAmt(o.moves, |o.moves|)) * SIb(pp) <= TWO53 && |o.moves| * SAbs(SMinor(SF(pp, U("cost_per_crossing_minor_units")))) <= TWO53
{ reveal SIb();
  FA(pp); FB(pp); MovesFacts(pp); FieldsEq(pp);
  var o := Compute(pp); var c := CtxOf(pp, Bufs(pp)); var bs := BufsIn(pp);
  var mf := MF(pp);
  MirrorA(c.bufs, mf, |c.bufs|); CountMirror(c.mvs, |c.mvs|); BufsPAt(bs, |bs|);
  assert o.bufs == OBufs(c.bufs, mf) && o.moves == c.mvs && c.mvs == Moves(pp);
  assert SIb(pp) == Ib(pp);
  TextEq(pp); ProtoEq(pp);
  assert SumAbsBal(c.bufs, |c.bufs|) == SAbsBal(o.bufs, |o.bufs|) && SumAbsAmt(c.mvs, |c.mvs|) == SAbsAmt(o.moves, |o.moves|);
  assert |o.bufs| == |Bufs(pp)| && o.v == V(pp) && o.bps == Bps(pp) && SAbs(o.v * o.bps) == Abs(V(pp) * Bps(pp));
  assert SAbs(SMinor(SF(pp, U("cost_per_crossing_minor_units")))) == Abs(Cpc(pp));
}

// The circulation value, the ratio, the requirement, the model and the two backing verdicts.
lemma A8(pp: Opt)
  ensures var o := Compute(pp); o.v == SMinor(SF(pp, U("value_in_circulation_minor_units"))) && o.bps == SBps(SF(pp, U("backing_ratio_bps")), 10000)
  ensures var o := Compute(pp); (o.v * o.bps >= 0 ==> o.req * 10000 <= o.v * o.bps < o.req * 10000 + 10000) && (o.v * o.bps < 0 ==> o.req * 10000 - 10000 < o.v * o.bps <= o.req * 10000)
  ensures var o := Compute(pp); (o.model == U("vacuous") <==> STxt(SF(pp, U("backing_model")), []) == U("vacuous")) && (o.model == U("vacuous") || o.model == U("segregated")) && (o.applicable <==> o.model == U("segregated"))
  ensures var o := Compute(pp); o.intactB == (if o.applicable then ABool(o.aggB >= o.req) else NoBool) && o.intactA == (if o.applicable then ABool(o.aggA >= o.req) else NoBool)
{ 
  FA(pp); FieldsEq(pp); UFacts(); Res(pp); reveal Result();
  TruncFacts(V(pp) * Bps(pp));
}

// Aggregates, balances after the movements, and breaches.
lemma A3(pp: Opt)
  ensures var o := Compute(pp); o.aggA == SCircA(o.bufs, |o.bufs|) && (SDistinct(o.bufs) ==> o.aggB == SCircB(o.bufs, |o.bufs|))
  ensures var o := Compute(pp); SDistinct(o.bufs) ==> forall i :: 0 <= i < |o.bufs| ==> o.bufs[i].after == o.bufs[i].before + SFlow(o.moves, |o.moves|, o.bufs[i].id, true) - SFlow(o.moves, |o.moves|, o.bufs[i].id, false)
  ensures var o := Compute(pp); o.brA == SBreaches(o.bufs, |o.bufs|, true) && (SDistinct(o.bufs) ==> o.brB == SBreaches(o.bufs, |o.bufs|, false))
{ reveal SDistinct();  
  Res(pp); reveal Result(); MovesFacts(pp);
  var o := Compute(pp); var c := CtxOf(pp, Bufs(pp));
  var mf := MapAt(c.m0, c.mvs, |c.mvs|);
  OB(c.bufs, mf); MirrorA(c.bufs, mf, |c.bufs|);
  assert o.bufs == OBufs(c.bufs, mf) && o.moves == c.mvs;
  if SDistinct(o.bufs) {
    assert DistinctB(c.bufs);
    MirrorB(c.bufs, mf, |c.bufs|); InitGet(c.bufs, |c.bufs|);
    forall i | 0 <= i < |o.bufs| ensures o.bufs[i].after == o.bufs[i].before + SFlow(o.moves, |o.moves|, o.bufs[i].id, true) - SFlow(o.moves, |o.moves|, o.bufs[i].id, false) {
      Flow(c.m0, c.mvs, |c.mvs|, c.bufs[i].id);
    }
  }
}

// The movement records and the crossing cost.
lemma A4(pp: Opt)
  ensures var o := Compute(pp); forall k :: 0 <= k < |o.moves| ==> o.moves[k].from == SMT(SMF(pp, k, U("from"))) && o.moves[k].to == SMT(SMF(pp, k, U("to"))) && o.moves[k].amt == SMinor(SMF(pp, k, U("amount_minor_units"))) && (o.moves[k].applied <==> o.moves[k].from.AText? && o.moves[k].to.AText? && SHasId(o.bufs, o.moves[k].from.t) && SHasId(o.bufs, o.moves[k].to.t)) && (o.moves[k].ext <==> o.moves[k].applied && SAsset(o.bufs, o.moves[k].from.t, 0) != SAsset(o.bufs, o.moves[k].to.t, 0))
  ensures var o := Compute(pp); o.cross == SCountExt(o.moves, |o.moves|) && o.crossCost == o.cross * SMinor(SF(pp, U("cost_per_crossing_minor_units")))
{ reveal SMF(), SList();  
  FB(pp); FC(pp); MovesFacts(pp); FieldsEq(pp);
  var o := Compute(pp); var c := CtxOf(pp, Bufs(pp));
  var mf := MF(pp);
  assert o.bufs == OBufs(c.bufs, mf) && o.moves == c.mvs;
  CountMirror(c.mvs, |c.mvs|);
  forall k | 0 <= k < |o.moves| ensures o.moves[k].from == SMT(SMF(pp, k, U("from"))) && o.moves[k].to == SMT(SMF(pp, k, U("to"))) && o.moves[k].amt == SMinor(SMF(pp, k, U("amount_minor_units"))) {
    var mj := MovesIn(pp)[k];
    assert o.moves[k] == OneMove(mj, k, c.bufs);
    assert SMF(pp, k, U("from")) == FieldJ(mj, U("from")) && SMF(pp, k, U("to")) == FieldJ(mj, U("to")) && SMF(pp, k, U("amount_minor_units")) == FieldJ(mj, U("amount_minor_units"));
    assert SMT(FieldJ(mj, U("from"))) == MTxt(FieldJ(mj, U("from"))) && SMT(FieldJ(mj, U("to"))) == MTxt(FieldJ(mj, U("to")));
    assert SMinor(FieldJ(mj, U("amount_minor_units"))) == MinorV(FieldJ(mj, U("amount_minor_units")));
  }
  forall k | 0 <= k < |o.moves| ensures (o.moves[k].applied <==> o.moves[k].from.AText? && o.moves[k].to.AText? && SHasId(o.bufs, o.moves[k].from.t) && SHasId(o.bufs, o.moves[k].to.t)) && (o.moves[k].ext <==> o.moves[k].applied && SAsset(o.bufs, o.moves[k].from.t, 0) != SAsset(o.bufs, o.moves[k].to.t, 0)) {
    var mv := o.moves[k];
    if mv.from.AText? { IdsIn(c.bufs, mf, mv.from.t); AssetMirror(c.bufs, mf, mv.from.t, 0); }
    if mv.to.AText? { IdsIn(c.bufs, mf, mv.to.t); AssetMirror(c.bufs, mf, mv.to.t, 0); }
  }
}

lemma SearchSome(c: Ctx, k: nat) requires k <= |c.mvs| && Search(c, k).ABrk?
  ensures var b := Search(c, k); (b.reason == R_FLOOR || (b.reason == R_BACKING && c.applicable)) && exists j :: k <= j < |c.mvs| && c.mvs[j].applied && c.mvs[j].id == b.id && c.mvs[j].from == AText(b.from) && c.mvs[j].to == AText(b.to) && c.mvs[j].amt == b.amt
  decreases |c.mvs| - k
{  var mv := c.mvs[k]; if !(mv.applied && mv.from.AText? && mv.to.AText? && Breaks(c, MapAt(c.m0, c.mvs, k + 1))) { SearchSome(c, k + 1); } }
lemma SearchNone(c: Ctx, k: nat) requires k <= |c.mvs| && Search(c, k).NoBrk? && WF(c.mvs)
  ensures forall j :: k <= j < |c.mvs| && c.mvs[j].applied ==> !Breaks(c, MapAt(c.m0, c.mvs, j + 1)) decreases |c.mvs| - k
{ if k < |c.mvs| { SearchNone(c, k + 1); } }
lemma LastOk(c: Ctx, n: nat) requires n <= |c.mvs| && Search(c, 0).NoBrk? && WF(c.mvs) && exists j :: 0 <= j < n && c.mvs[j].applied
  ensures !Breaks(c, MapAt(c.m0, c.mvs, n)) decreases n
{ SearchNone(c, 0); if !c.mvs[n - 1].applied { LastOk(c, n - 1); } }

// The first breaking movement.
lemma A5(pp: Opt)
  ensures var o := Compute(pp); o.brk.ABrk? ==> (o.brk.reason == R_FLOOR || (o.brk.reason == R_BACKING && o.applicable)) && exists k :: 0 <= k < |o.moves| && o.moves[k].applied && o.moves[k].id == o.brk.id && o.moves[k].from == AText(o.brk.from) && o.moves[k].to == AText(o.brk.to) && o.moves[k].amt == o.brk.amt
  ensures var o := Compute(pp); o.brk.NoBrk? && (exists k :: 0 <= k < |o.moves| && o.moves[k].applied) ==> (o.applicable ==> o.aggA >= o.req) && forall e :: e in o.brA ==> SKey(e) in SKeys(o.brB)
{ reveal SKey(), SKeys();  
  Res(pp); reveal Result(); MovesFacts(pp);
  var o := Compute(pp); var c := CtxOf(pp, Bufs(pp));
  assert o.moves == c.mvs && o.brk == Search(c, 0);
  if o.brk.ABrk? { SearchSome(c, 0); }
  if o.brk.NoBrk? && (exists k :: 0 <= k < |o.moves| && o.moves[k].applied) {
    LastOk(c, |c.mvs|);
    assert SKeys(o.brB) == KeysOf(o.brB);
    forall e | e in o.brA ensures SKey(e) in SKeys(o.brB) { assert SKey(e) == Key(e); }
  }
}

// Margins, the thinnest buffer and the idle cost.
lemma A6(pp: Opt)
  ensures var o := Compute(pp); o.margins == SMargins(o.bufs, |o.bufs|) && (o.thin.NoMargin? <==> |o.margins| == 0) && (o.thin.AMargin? ==> o.thin.g in o.margins && forall g :: g in o.margins ==> o.thin.g.m <= g.m)
  ensures var o := Compute(pp); o.idle == SIdle(o.bufs, |o.bufs|) && o.idle >= 0 && o.idleCost * 10000 <= o.idle * SIb(pp) < o.idleCost * 10000 + 10000
{ reveal SIb();  
  Res(pp); reveal Result(); MovesFacts(pp); FieldsEq(pp);
  var o := Compute(pp); var c := CtxOf(pp, Bufs(pp));
  var mf := MapAt(c.m0, c.mvs, |c.mvs|);
  MirrorA(c.bufs, mf, |c.bufs|);
  assert o.bufs == OBufs(c.bufs, mf);
  ThinFacts(o.margins, |o.margins|); assert o.margins[..|o.margins|] == o.margins;
  if o.thin.AMargin? { forall g | g in o.margins ensures o.thin.g.m <= g.m { var j :| 0 <= j < |o.margins| && o.margins[j] == g; } }
  IdleNonneg(o.bufs, |o.bufs|);
  assert SIb(pp) == Ib(pp) && Ib(pp) >= 0;
  assert o.idle * Ib(pp) >= 0;
  TruncFacts(o.idle * Ib(pp));
}

lemma RatLen(pp: Opt, n: nat, ac: nat, aggB: int, aggA: int, brk: Brk) ensures var r := Rationale(pp, n, ac, aggB, aggA, brk); |r| == (if Applicable(pp) then 4 else 1) + (if brk.ABrk? then 1 else 0) + 1 && r[|r| - 1] == RAT_LAST && (!Applicable(pp) ==> r[0] == RAT_VACUOUS)
{
  var r := Rationale(pp, n, ac, aggB, aggA, brk);
  var a := if !Applicable(pp) then [RAT_VACUOUS] else RatBody(pp, n, ac, aggB, aggA);
  var b := if brk.ABrk? then [RatBrk(brk)] else [];
  assert r == a + b + [RAT_LAST];
  assert |a| == (if Applicable(pp) then 4 else 1);
  assert |r| == |a| + |b| + 1;
  assert r[|r| - 1] == RAT_LAST;
  if !Applicable(pp) { assert r[0] == a[0]; }
}

// Displays, the date, the rejected inputs and the rationale.
lemma A7(pp: Opt)
  ensures var o := Compute(pp); o.vd == SDisp(o.v) && o.reqd == SDisp(o.req) && o.aggBd == SDisp(o.aggB) && o.aggAd == SDisp(o.aggA) && o.idleD == SDisp(o.idleCost) && o.crossD == SDisp(o.crossCost)
  ensures var o := Compute(pp); o.as_of == (if SF(pp, U("as_of")).Some? && SF(pp, U("as_of")).v.JStr? && SIso(SF(pp, U("as_of")).v.s) then AText(SF(pp, U("as_of")).v.s) else NoText)
  ensures var o := Compute(pp); (!SBpsOk(SF(pp, U("backing_ratio_bps"))) ==> exists r :: r in o.rej && r.where == U("backing_ratio_bps")) && (!SBpsOk(SF(pp, U("idle_cost_bps"))) ==> exists r :: r in o.rej && r.where == U("idle_cost_bps")) && (!(SF(pp, U("buffers")).Some? && SF(pp, U("buffers")).v.JArr?) ==> exists r :: r in o.rej && r.where == U("buffers"))
  ensures var o := Compute(pp); |o.rat| == (if o.applicable then 4 else 1) + (if o.brk.ABrk? then 1 else 0) + 1 && o.rat[|o.rat| - 1] == RAT_LAST && (!o.applicable ==> o.rat[0] == RAT_VACUOUS) && o.note == NOTE
{ reveal SIso();  
  FD(pp); FieldsEq(pp);
  var o := Compute(pp); var c := CtxOf(pp, Bufs(pp));
  RatLen(pp, |c.bufs|, CountP(c.mvs, |c.mvs|, false), o.aggB, o.aggA, o.brk);
  DispEq(o.v); DispEq(o.req); DispEq(o.aggB); DispEq(o.aggA); DispEq(o.idleCost); DispEq(o.crossCost);
  var a := Field(pp, U("as_of"));
  if a.Some? && a.v.JStr? { assert IsoDate(a.v.s) <==> SIso(a.v.s) by { if IsoDate(a.v.s) { forall k | 0 <= k < 10 && k != 4 && k != 7 ensures 48 <= a.v.s[k] <= 57 { } } } }
  var bp := Field(pp, U("backing_ratio_bps")); var ip := Field(pp, U("idle_cost_bps"));
  if !BpsOk(bp) { assert BpsRej(bp, U("backing_ratio_bps"))[0] in o.rej; }
  if !BpsOk(ip) { assert BpsRej(ip, U("idle_cost_bps"))[0] in o.rej; }
  var bo := Field(pp, U("buffers"));
  if !(bo.Some? && bo.v.JArr?) { assert R(U("buffers"), U("absent or not an array"), if bo.None? then JNull else JStr(TypeOf(bo.v))) in o.rej; }
}

method AssertSpec(pp: Opt) {
  var o := TwinCompute(pp);
  assert o.fits <==> STextOk(pp) && !SProto(pp) && (|o.bufs| + 1) * (SAbsBal(o.bufs, |o.bufs|) + SAbsAmt(o.moves, |o.moves|)) <= TWO53 && SAbs(o.v * o.bps) <= TWO53 && (|o.bufs| + 1) * (SAbsBal(o.bufs, |o.bufs|) + SAbsAmt(o.moves, |o.moves|)) * SIb(pp) <= TWO53 && |o.moves| * SAbs(SMinor(SF(pp, U("cost_per_crossing_minor_units")))) <= TWO53;
  assert o.count == |SList(pp, U("buffers"))| && |o.bufs| == o.count && |o.moves| == |SList(pp, U("movements"))|;
  assert forall i :: 0 <= i < |o.bufs| ==> o.bufs[i].before == SMinor(SBF(pp, i, U("balance_minor_units"))) && o.bufs[i].min == SOptMinor(SBF(pp, i, U("min_minor_units"))) && o.bufs[i].max == SOptMinor(SBF(pp, i, U("max_minor_units"))) && o.bufs[i].backs == STxt(SBF(pp, i, U("backs")), U("none")) && o.bufs[i].asset == STxt(SBF(pp, i, U("asset_type")), U("unspecified")) && o.bufs[i].role == STxt(SBF(pp, i, U("role")), U("unspecified"));
  assert forall i :: 0 <= i < |o.bufs| ==> (o.bufs[i].id == SBase(pp, i) <==> SBase(pp, i) !in SIdsUpTo(o.bufs, i));
  assert o.v == SMinor(SF(pp, U("value_in_circulation_minor_units"))) && o.bps == SBps(SF(pp, U("backing_ratio_bps")), 10000);
  assert (o.v * o.bps >= 0 ==> o.req * 10000 <= o.v * o.bps < o.req * 10000 + 10000) && (o.v * o.bps < 0 ==> o.req * 10000 - 10000 < o.v * o.bps <= o.req * 10000);
  assert (o.model == U("vacuous") <==> STxt(SF(pp, U("backing_model")), []) == U("vacuous")) && (o.model == U("vacuous") || o.model == U("segregated")) && (o.applicable <==> o.model == U("segregated"));
  assert o.intactB == (if o.applicable then ABool(o.aggB >= o.req) else NoBool) && o.intactA == (if o.applicable then ABool(o.aggA >= o.req) else NoBool);
  assert o.aggA == SCircA(o.bufs, |o.bufs|) && (SDistinct(o.bufs) ==> o.aggB == SCircB(o.bufs, |o.bufs|));
  assert SDistinct(o.bufs) ==> forall i :: 0 <= i < |o.bufs| ==> o.bufs[i].after == o.bufs[i].before + SFlow(o.moves, |o.moves|, o.bufs[i].id, true) - SFlow(o.moves, |o.moves|, o.bufs[i].id, false);
  assert forall k :: 0 <= k < |o.moves| ==> o.moves[k].from == SMT(SMF(pp, k, U("from"))) && o.moves[k].to == SMT(SMF(pp, k, U("to"))) && o.moves[k].amt == SMinor(SMF(pp, k, U("amount_minor_units"))) && (o.moves[k].applied <==> o.moves[k].from.AText? && o.moves[k].to.AText? && SHasId(o.bufs, o.moves[k].from.t) && SHasId(o.bufs, o.moves[k].to.t)) && (o.moves[k].ext <==> o.moves[k].applied && SAsset(o.bufs, o.moves[k].from.t, 0) != SAsset(o.bufs, o.moves[k].to.t, 0));
  assert o.cross == SCountExt(o.moves, |o.moves|) && o.crossCost == o.cross * SMinor(SF(pp, U("cost_per_crossing_minor_units")));
  assert o.brA == SBreaches(o.bufs, |o.bufs|, true) && (SDistinct(o.bufs) ==> o.brB == SBreaches(o.bufs, |o.bufs|, false));
  assert o.brk.ABrk? ==> (o.brk.reason == R_FLOOR || (o.brk.reason == R_BACKING && o.applicable)) && exists k :: 0 <= k < |o.moves| && o.moves[k].applied && o.moves[k].id == o.brk.id && o.moves[k].from == AText(o.brk.from) && o.moves[k].to == AText(o.brk.to) && o.moves[k].amt == o.brk.amt;
  assert o.brk.NoBrk? && (exists k :: 0 <= k < |o.moves| && o.moves[k].applied) ==> (o.applicable ==> o.aggA >= o.req) && forall e :: e in o.brA ==> SKey(e) in SKeys(o.brB);
  assert o.margins == SMargins(o.bufs, |o.bufs|) && (o.thin.NoMargin? <==> |o.margins| == 0) && (o.thin.AMargin? ==> o.thin.g in o.margins && forall g :: g in o.margins ==> o.thin.g.m <= g.m);
  assert o.idle == SIdle(o.bufs, |o.bufs|) && o.idle >= 0 && o.idleCost * 10000 <= o.idle * SIb(pp) < o.idleCost * 10000 + 10000;
  assert o.vd == SDisp(o.v) && o.reqd == SDisp(o.req) && o.aggBd == SDisp(o.aggB) && o.aggAd == SDisp(o.aggA) && o.idleD == SDisp(o.idleCost) && o.crossD == SDisp(o.crossCost);
  assert o.as_of == (if SF(pp, U("as_of")).Some? && SF(pp, U("as_of")).v.JStr? && SIso(SF(pp, U("as_of")).v.s) then AText(SF(pp, U("as_of")).v.s) else NoText);
  assert (!SBpsOk(SF(pp, U("backing_ratio_bps"))) ==> exists r :: r in o.rej && r.where == U("backing_ratio_bps")) && (!SBpsOk(SF(pp, U("idle_cost_bps"))) ==> exists r :: r in o.rej && r.where == U("idle_cost_bps")) && (!(SF(pp, U("buffers")).Some? && SF(pp, U("buffers")).v.JArr?) ==> exists r :: r in o.rej && r.where == U("buffers"));
  assert |o.rat| == (if o.applicable then 4 else 1) + (if o.brk.ABrk? then 1 else 0) + 1 && o.rat[|o.rat| - 1] == RAT_LAST && (!o.applicable ==> o.rat[0] == RAT_VACUOUS) && o.note == NOTE;
}

// ---- Witnesses ----

// display() writes a sign, the whole units and two minor-unit digits; Math.trunc rounds toward zero, so a
// negative requirement of -1.0001 units truncates to -1 and -0.9999 to 0 (not -1, as floor would).
lemma WitnessDisplayTrunc()
  ensures Disp(-5) == [45, 48, 46, 48, 53] && Disp(12345) == [49, 50, 51, 46, 52, 53] && Disp(0) == [48, 46, 48, 48]
  ensures Trunc(-10001, 10000) == -1 && Trunc(-9999, 10000) == 0 && Trunc(19999, 10000) == 1
{
  assert Nat(0) == [48] && Nat(5) == [53] && Nat(45) == [52, 53] && Nat(123) == [49, 50, 51];
}

// Two buffers with the same final id share one entry of the balances object: the later balance wins,
// and an applied movement between them changes that one entry twice.
lemma WitnessSharedKey()
  ensures var b := [Buf([65], [], [], CIRC, 5, NoInt, NoInt), Buf([65], [], [], CIRC, 7, NoInt, NoInt)]; var m := Init(b, 2); Get(m, [65]) == 7 && |m| == 1 && Agg(b, m, 2) == 14
  ensures Get(Apply([([65], 10), ([66], 1)], Move([], AText([65]), AText([66]), 4, true, false)), [66]) == 5
{
  var b := [Buf([65], [], [], CIRC, 5, NoInt, NoInt), Buf([65], [], [], CIRC, 7, NoInt, NoInt)];
  assert Init(b, 1) == [([65], 5)];
  assert Init(b, 2) == [([65], 7)];
}
