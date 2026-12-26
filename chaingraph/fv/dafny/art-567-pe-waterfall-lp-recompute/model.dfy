// Dafny model of compute() for art-567-pe-waterfall-lp-recompute.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Money is fixed point: integers scaled by 10^8, with division truncated toward zero as BigInt division is.
// Date.parse is passed in as the function P and is not modelled; every clause holds for any such function.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MI = NoI | I(i: int)
datatype MS = NoS | S(t: seq<int>)
datatype Rej = Rej(where: seq<int>, reason: seq<int>, supplied: J)
// One accepted cashflow: its date text, Date.parse of it, contribution or distribution, fixed amount, deal id, position.
datatype Cf = Cf(date: seq<int>, ms: int, contrib: bool, amt: int, deal: J, idx: int)
datatype Key = KV(v: J) | KR(i: int)
datatype Prm = Prm(r: int, annual: bool, yd: int, gpc: int, carry: int)
datatype St = St(unret: int, acc: int, comp: int, clock: int, last: MI, cp: int, cg: int, l0: int, l1: int, l2: int, l3: int, g2: int, g3: int)
datatype Delta = Delta(tier: seq<int>, rlp: seq<int>, rgp: seq<int>, plp: MS, pgp: MS, dlp: MS, dgp: MS, matches: bool)
datatype Row = Row(id: J, lp: seq<int>, gp: seq<int>, lpTx: seq<seq<int>>, gpTx: seq<seq<int>>)
datatype PD = NoPD | PD(rows: seq<Row>)
datatype Claw = NoClaw | Claw(profit: seq<int>, recv: seq<int>, ent: seq<int>, amt: seq<int>)
datatype Out =
  | Indet(fund: J, deal: J, asof: J, gprep: J, rej: seq<Rej>)
  | Throws
  | Done(fund: J, deal: J, asof: J, verdict: seq<int>, ts: seq<int>, wpref: J, wcb: seq<int>, wdcc: J, wgpc: J, wcarry: J,
         lpT: seq<int>, gpT: seq<int>, alloc: seq<(seq<int>, seq<int>)>, gprep: J, deltas: seq<Delta>, perDeal: PD, claw: Claw, rej: seq<Rej>)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const SC: int := 100000000
const ZERO8: seq<int> := U("0.00000000")
const R_PREF: seq<int> := U("absent -- the preferred return rate must be declared, never defaulted")
const R_CB: seq<int> := U("absent or not one of \"annual\"/\"simple\"")
const R_GPC: seq<int> := U("absent -- the GP catch-up percentage must be declared, never defaulted")
const R_CARRY: seq<int> := U("absent -- the carry percentage must be declared, never defaulted")
const R_TS: seq<int> := U("absent or not one of \"european_whole_fund\"/\"american_deal_by_deal\"")
const R_CF: seq<int> := U("absent or empty -- at least one dated cashflow is required")
const R_DATE: seq<int> := U("absent or unparseable")
const R_TYPE: seq<int> := U("absent or not one of \"contribution\"/\"distribution\"")
const R_AMT: seq<int> := U("absent")
const R_DEAL: seq<int> := U("absent -- required when tier_structure is \"american_deal_by_deal\" so each cashflow can be assigned to its deal pool")
const R_TIERS: seq<int> := U("absent or empty -- the GP-reported allocation to diff against is required")

// Fixed texts of the output.
const REASON: seq<int> := U("One or more required parameters are missing -- see rejected_inputs. Never defaulted, never guessed.")
const FENCE_I: seq<int> := U("Cashflows and the waterfall parameterization are SUPPLIED, asserted, and digested into this receipt. This kernel recomputes ARITHMETIC over declared inputs and attests THAT -- never an opinion on LPA authorization, never ILPA-endorsed.")
const FENCE_D: seq<int> := U("Cashflows and the waterfall parameterization are SUPPLIED, asserted, and digested into this receipt. This kernel recomputes ARITHMETIC over declared inputs and attests THAT -- never an opinion on LPA authorization, never ILPA-endorsed or ILPA-compliant.")
const ILPA: seq<int> := U("ILPA reporting-template guidance states it was not designed for verifying any of the GP's calculations (cited as dated gap evidence, not as an endorsement of this tool).")
const CLAW_NOTE: seq<int> := U("Aggregate check only: does cumulative GP catch-up + carry exceed carry_pct of cumulative realized profit (distributions minus contributions) at this as-of date. Not a fund-level clawback provision recompute -- the governing LPA clawback mechanics (interim vs final, tax-effected or gross, escrow terms) are not modeled here.")
const NP_ITEM: seq<seq<int>> := [U("Cashflow accuracy"), U("LPA authorization"), U("ILPA endorsement or compliance"), U("GP-reported allocation source")]
const NP_DETAIL: seq<seq<int>> := [
  U("Every dated cashflow is caller-supplied and asserted. This kernel performs no document parsing or fund-administrator data lookups (zero-egress) and does not verify these values against any external source."),
  U("This kernel recomputes arithmetic under a DECLARED waterfall parameterization; it makes no finding on whether that parameterization is what the governing limited partnership agreement actually specifies."),
  U("ILPA reporting-template guidance is cited only as dated context that GP-side verification tooling is not designed to check the GP's own math. This kernel is not endorsed by, and makes no claim of compliance with, ILPA."),
  U("The GP-reported allocation compared against is exactly what the caller typed in; this kernel does not verify it was transcribed correctly from the GP's capital account statement.")]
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
function NumText(r: real): seq<int> ensures |NumText(r)| >= 1
{
  if r == 0.0 then [48] else if r < 0.0 then [45] + NumPos(-r) else NumPos(r)
}

function Join(xs: seq<seq<int>>, sep: seq<int>): seq<int> decreases |xs|
{
  if |xs| == 0 then [] else if |xs| == 1 then xs[0] else xs[0] + sep + Join(xs[1..], sep)
}
// String(v); inside an array, null is written as empty text.
opaque function Str(v: J): seq<int> decreases v
{
  match v
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(r) => NumText(r)
  case JStr(s) => s
  case JArr(a) => Join(seq(|a|, i requires 0 <= i < |a| => if a[i] == JNull then [] else Str(a[i])), [44])
  case JObj(_) => U("[object Object]")
}

// ---- JSON access and JavaScript tests ----
opaque function Find(o: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |o|
{
  if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Find(o[1..], k)
}
function Get(v: J, k: seq<int>): Opt { if v.JObj? then Find(v.o, k) else None }
predicate Falsy(v: J) { v == JNull || v == JBool(false) || v == JNum(0.0) || v == JStr([]) }
function OrNull(x: Opt): J { if x.Some? then x.v else JNull }
predicate Present(x: Opt) { x.Some? && x.v != JNull && x.v != JStr([]) }
// pp || {}
function P0(pp: Opt): J { if pp.None? || Falsy(pp.v) then JObj([]) else pp.v }
// the waterfall when it is a non-null object (arrays included), else {}
function WV(pp: Opt): J { var w := Get(P0(pp), U("waterfall")); if w.Some? && (w.v.JObj? || w.v.JArr?) then w.v else JObj([]) }
function WF(pp: Opt, k: string): Opt { Get(WV(pp), U(k)) }
function CB(pp: Opt): MS
{
  var c := WF(pp, "compounding_basis");
  if c == Some(JStr(U("annual"))) || c == Some(JStr(U("simple"))) then S(c.v.s) else NoS
}
function TS(pp: Opt): MS
{
  var c := WF(pp, "tier_structure");
  if c == Some(JStr(U("european_whole_fund"))) || c == Some(JStr(U("american_deal_by_deal"))) then S(c.v.s) else NoS
}
predicate Amer(pp: Opt) { TS(pp) == S(U("american_deal_by_deal")) }
function CfsOf(pp: Opt): seq<J> { var c := Get(P0(pp), U("cashflows")); if c.Some? && c.v.JArr? then c.v.a else [] }
function GpIn(pp: Opt): J
{
  var g := Get(P0(pp), U("gp_reported_allocation"));
  if g.Some? && (g.v.JObj? || g.v.JArr?) then g.v else JNull
}
function TiersOf(pp: Opt): seq<J> { var t := Get(GpIn(pp), U("tiers")); if t.Some? && t.v.JArr? then t.v.a else [] }

// ---- toFixed: String(value ?? 0).trim(), sign, /^[0-9]*\.?[0-9]*$/, 8 decimals cut ----
predicate IsWs(k: int)
{
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029
  || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
predicate IsDigit(c: int) { 48 <= c <= 57 }
function DigitsVal(s: seq<int>): int decreases |s|
{
  if |s| == 0 then 0 else DigitsVal(s[..|s| - 1]) * 10 + (s[|s| - 1] - 48)
}
function Pow10(n: nat): int { if n == 0 then 1 else 10 * Pow10(n - 1) }
function DotAt(s: seq<int>): int ensures 0 <= DotAt(s) <= |s| decreases |s| { if |s| == 0 then 0 else if s[0] == 46 then 0 else 1 + DotAt(s[1..]) }
predicate DecPat(s: seq<int>)
{
  (forall i :: 0 <= i < |s| ==> IsDigit(s[i]) || s[i] == 46) && (forall i, j :: 0 <= i < j < |s| && s[i] == 46 ==> s[j] != 46)
}
function FixText(s0: seq<int>): int
{
  var neg := |s0| > 0 && s0[0] == 45;
  var s := if |s0| > 0 && (s0[0] == 45 || s0[0] == 43) then s0[1..] else s0;
  if !DecPat(s) || s == [] || s == [46] then 0
  else
    var d := DotAt(s);
    var ip := if d <= |s| then s[..d] else s;
    var fp := if d < |s| then s[d + 1..] else [];
    var f8 := if |fp| > 8 then fp[..8] else fp;
    var mag := DigitsVal(ip) * SC + DigitsVal(f8) * Pow10(8 - |f8|);
    if neg then -mag else mag
}
function FixIn(v: J): seq<int> { if v == JNull then U("0") else Str(v) }
opaque function ToFixedJ(v: J): int { FixText(TrimR(TrimL(FixIn(v)))) }

// ---- fixed-point arithmetic (BigInt division truncates toward zero) ----
function TDiv(a: int, b: int): int requires b > 0 { if a >= 0 then a / b else -((-a) / b) }
function M(a: int, b: int): int { TDiv(a * b, SC) }
function D(a: int, b: int): int { if b > 0 then TDiv(a * SC, b) else if b == 0 then 0 else -TDiv(a * SC, -b) }
function Min(a: int, b: int): int { if a < b then a else b }
function Max0(a: int): int { if a > 0 then a else 0 }
// fixedToPlainString(v, 8)
opaque function FTS(v: int): seq<int>
{
  var a := if v < 0 then -v else v;
  var ds := DecStr(a);
  var p := Zeros(9 - |ds|) + ds;
  (if v < 0 then [45] else []) + p[..|p| - 8] + [46] + p[|p| - 8..]
}
// Math.max(0, Math.round(ms / 86400000)) for a whole number of milliseconds
function Days(ms: int): int { Max0((2 * ms + 86400000) / 172800000) }

// ---- validation and rejected inputs, in the kernel's order ----
function Idx(i: nat, f: string): seq<int> { U("cashflows[") + DecStr(i) + U("].") + U(f) }
function CObj(cf: J): J { if cf.JObj? || cf.JArr? then cf else JObj([]) }
predicate DateOk(c: J, P: seq<int> -> MI) { var d := Get(c, U("date")); d.Some? && d.v.JStr? && P(d.v.s).I? }
predicate TypeOk(c: J) { var t := Get(c, U("type")); t == Some(JStr(U("contribution"))) || t == Some(JStr(U("distribution"))) }
predicate AmtOk(c: J) { Present(Get(c, U("amount"))) }
predicate DealBad(c: J) { var d := Get(c, U("deal_id")); d.None? || Falsy(d.v) }
opaque function ParamRej(pp: Opt): seq<Rej>
{
  (if !Present(WF(pp, "pref_rate")) then [Rej(U("waterfall.pref_rate"), R_PREF, JNull)] else [])
  + (if CB(pp).NoS? then [Rej(U("waterfall.compounding_basis"), R_CB, OrNull(WF(pp, "compounding_basis")))] else [])
  + (if !Present(WF(pp, "gp_catchup_pct")) then [Rej(U("waterfall.gp_catchup_pct"), R_GPC, JNull)] else [])
  + (if !Present(WF(pp, "carry_pct")) then [Rej(U("waterfall.carry_pct"), R_CARRY, JNull)] else [])
  + (if TS(pp).NoS? then [Rej(U("waterfall.tier_structure"), R_TS, OrNull(WF(pp, "tier_structure")))] else [])
}
opaque function CashRej(pp: Opt): seq<Rej> { if |CfsOf(pp)| == 0 then [Rej(U("cashflows"), R_CF, JNull)] else [] }
function CfRej(i: nat, cf: J, amer: bool, P: seq<int> -> MI): seq<Rej>
{
  var c := CObj(cf);
  (if !DateOk(c, P) then [Rej(Idx(i, "date"), R_DATE, OrNull(Get(c, U("date"))))] else [])
  + (if !TypeOk(c) then [Rej(Idx(i, "type"), R_TYPE, OrNull(Get(c, U("type"))))] else [])
  + (if !AmtOk(c) then [Rej(Idx(i, "amount"), R_AMT, JNull)] else [])
  + (if amer && DealBad(c) then [Rej(Idx(i, "deal_id"), R_DEAL, JNull)] else [])
}
opaque function CfRejs(cfs: seq<J>, amer: bool, P: seq<int> -> MI): seq<Rej> decreases |cfs|
{
  if |cfs| == 0 then [] else CfRejs(cfs[..|cfs| - 1], amer, P) + CfRej(|cfs| - 1, cfs[|cfs| - 1], amer, P)
}
opaque function TierRej(pp: Opt): seq<Rej> { if |TiersOf(pp)| == 0 then [Rej(U("gp_reported_allocation.tiers"), R_TIERS, JNull)] else [] }
function MkCf(i: int, c: J, P: seq<int> -> MI): Cf requires DateOk(c, P) && AmtOk(c)
{
  var d := Get(c, U("date")).v.s;
  Cf(d, P(d).i, Get(c, U("type")) == Some(JStr(U("contribution"))), ToFixedJ(Get(c, U("amount")).v), OrNull(Get(c, U("deal_id"))), i)
}
opaque function Valid(cfs: seq<J>, P: seq<int> -> MI): seq<Cf> decreases |cfs|
{
  if |cfs| == 0 then []
  else
    var c := CObj(cfs[|cfs| - 1]);
    Valid(cfs[..|cfs| - 1], P) + (if DateOk(c, P) && TypeOk(c) && AmtOk(c) then [MkCf(|cfs| - 1, c, P)] else [])
}

// ---- the waterfall ----
// [...cashflows].sort by Date.parse: a stable sort
function Ins(x: Cf, s: seq<Cf>): seq<Cf> decreases |s|
{
  if |s| == 0 then [x] else if s[|s| - 1].ms <= x.ms then s + [x] else Ins(x, s[..|s| - 1]) + [s[|s| - 1]]
}
function Sort(s: seq<Cf>): seq<Cf> decreases |s| { if |s| == 0 then [] else Ins(s[|s| - 1], Sort(s[..|s| - 1])) }
// DAY_COUNT_DENOMINATORS[key] ?? 365; 0 stands for an inherited Object.prototype member, which accrues nothing
predicate ProtoName(k: seq<int>)
{
  k in [U("constructor"), U("__defineGetter__"), U("__defineSetter__"), U("hasOwnProperty"), U("__lookupGetter__"), U("__lookupSetter__"),
        U("isPrototypeOf"), U("propertyIsEnumerable"), U("toString"), U("valueOf"), U("__proto__"), U("toLocaleString")]
}
function DccOut(pp: Opt): J { var d := WF(pp, "day_count_convention"); if d.None? || d.v == JNull then JStr(U("actual/365")) else d.v }
function YD(pp: Opt): int
{
  var k := Str(DccOut(pp));
  if k == U("30/360") || k == U("actual/360") then 360 else if k == U("actual/365") || k == U("actual/actual") then 365 else if ProtoName(k) then 0 else 365
}
// annual compounding: accrue to the next anniversary at most, then compound
function Ann(unret: int, acc: int, comp: int, clock: int, el: int, r: int, yd: int): (int, int, int) decreases el
{
  var seg := Min(el, yd - clock);
  if el <= 0 || seg <= 0 then (acc, comp, clock)
  else
    var acc2 := acc + M(M(unret + comp, r), D(seg * SC, yd * SC));
    if clock + seg >= yd then Ann(unret, acc2, acc2, 0, el - seg, r, yd) else Ann(unret, acc2, comp, clock + seg, el - seg, r, yd)
}
function Accrue(st: St, d: int, p: Prm): (int, int, int)
{
  if st.last.I? && st.unret > 0 && p.yd > 0 then
    var el := Max0(d - st.last.i);
    if p.annual then Ann(st.unret, st.acc, st.comp, st.clock, el, p.r, p.yd)
    else (st.acc + (if el > 0 then M(M(st.unret, p.r), D(el * SC, p.yd * SC)) else 0), st.comp, st.clock)
  else (st.acc, st.comp, st.clock)
}
function Ratio(p: Prm): int { if SC - p.carry > 0 then D(p.carry, SC - p.carry) else 0 }
function Step(st0: St, d: int, contrib: bool, amt: int, p: Prm): St
{
  var a := Accrue(st0, d, p);
  var st := st0.(acc := a.0, comp := a.1, clock := a.2, last := I(d));
  if contrib then st.(unret := st.unret + amt)
  else
    var roc := if amt > 0 && st.unret > 0 then Min(amt, st.unret) else 0;
    var rem1 := amt - roc;
    var pf := if rem1 > 0 && st.acc > 0 then Min(rem1, st.acc) else 0;
    var acc2 := st.acc - pf;
    var comp2 := if rem1 > 0 && st.acc > 0 && st.comp > acc2 then acc2 else st.comp;
    var rem2 := rem1 - pf;
    var cp2 := st.cp + pf;
    var target := M(cp2, Ratio(p));
    var catch := rem2 > 0 && st.cg < target && p.gpc > 0;
    var tier := if catch then Min(rem2, D(target - st.cg, p.gpc)) else 0;
    var g := if catch then M(tier, p.gpc) else 0;
    var rem3 := rem2 - tier;
    var gc := if rem3 > 0 then M(rem3, p.carry) else 0;
    var lc := if rem3 > 0 then rem3 - gc else 0;
    st.(unret := st.unret - roc, acc := acc2, comp := comp2, cp := cp2, cg := st.cg + g,
        l0 := st.l0 + roc, l1 := st.l1 + pf, l2 := st.l2 + (tier - g), l3 := st.l3 + lc, g2 := st.g2 + g, g3 := st.g3 + gc)
}
const Init: St := St(0, 0, 0, 0, NoI, 0, 0, 0, 0, 0, 0, 0, 0)
function Fold(s: seq<Cf>, ms0: int, p: Prm): St decreases |s|
{
  if |s| == 0 then Init else Step(Fold(s[..|s| - 1], ms0, p), Days(s[|s| - 1].ms - ms0), s[|s| - 1].contrib, s[|s| - 1].amt, p)
}
// runPool: per-tier LP and GP totals
opaque function Pool(vs: seq<Cf>, p: Prm): (seq<int>, seq<int>) ensures |Pool(vs, p).0| == 4 && |Pool(vs, p).1| == 4
{
  var s := Sort(vs);
  var st := if |s| == 0 then Init else Fold(s, s[0].ms, p);
  ([st.l0, st.l1, st.l2, st.l3], [0, 0, st.g2, st.g3])
}

// ---- deals (american_deal_by_deal): new Set of deal ids, first-seen order; objects are distinct by identity ----
function KeyOf(c: Cf): Key { if c.deal.JArr? || c.deal.JObj? then KR(c.idx) else KV(c.deal) }
opaque function DK(vs: seq<Cf>): seq<(Key, J)> decreases |vs|
{
  if |vs| == 0 then []
  else
    var p := DK(vs[..|vs| - 1]);
    var c := vs[|vs| - 1];
    if exists j :: 0 <= j < |p| && p[j].0 == KeyOf(c) then p else p + [(KeyOf(c), c.deal)]
}
opaque function Filter(vs: seq<Cf>, k: Key): seq<Cf> decreases |vs|
{
  if |vs| == 0 then [] else Filter(vs[..|vs| - 1], k) + (if KeyOf(vs[|vs| - 1]) == k then [vs[|vs| - 1]] else [])
}
function Txt4(x: seq<int>): seq<seq<int>> requires |x| == 4 { [FTS(x[0]), FTS(x[1]), FTS(x[2]), FTS(x[3])] }
function MkRow(kd: (Key, J), vs: seq<Cf>, p: Prm): Row
{
  var pl := Pool(Filter(vs, kd.0), p);
  Row(kd.1, pl.0, pl.1, Txt4(pl.0), Txt4(pl.1))
}
opaque function SumRows(rows: seq<Row>, k: int, gp: bool): int decreases |rows|
{
  if |rows| == 0 then 0
  else SumRows(rows[..|rows| - 1], k, gp) + (var r := rows[|rows| - 1]; if gp then (if 0 <= k < |r.gp| then r.gp[k] else 0) else (if 0 <= k < |r.lp| then r.lp[k] else 0))
}

// ---- the diff against the GP report ----
function TierName(k: int): seq<int>
{
  if k == 0 then U("return_of_capital") else if k == 1 then U("preferred_return") else if k == 2 then U("gp_catchup") else U("carry_residual")
}
// new Map(tiers.map(t => [t.tier, t])).get(name): the last entry with that tier
opaque function Rep(tiers: seq<J>, name: seq<int>): Opt decreases |tiers|
{
  if |tiers| == 0 then None
  else
    var t := tiers[|tiers| - 1];
    if t.JObj? && Get(t, U("tier")) == Some(JStr(name)) then Some(t) else Rep(tiers[..|tiers| - 1], name)
}
function Amt(rep: Opt, f: string): Opt { if rep.Some? then Get(rep.v, U(f)) else None }
function MkDelta(k: int, lt: int, gt: int, rep: Opt): Delta
{
  var lo := Amt(rep, "lp_amount");
  var go := Amt(rep, "gp_amount");
  var dl := if lo.Some? then S(FTS(lt - ToFixedJ(lo.v))) else NoS;
  var dg := if go.Some? then S(FTS(gt - ToFixedJ(go.v))) else NoS;
  Delta(TierName(k), FTS(lt), FTS(gt), if lo.Some? then S(Str(lo.v)) else NoS, if go.Some? then S(Str(go.v)) else NoS, dl, dg, dl == S(ZERO8) && dg == S(ZERO8))
}
opaque function SumAmt(vs: seq<Cf>, contrib: bool): int decreases |vs|
{
  if |vs| == 0 then 0 else SumAmt(vs[..|vs| - 1], contrib) + (if vs[|vs| - 1].contrib == contrib then vs[|vs| - 1].amt else 0)
}

predicate StructOk(pp: Opt, P: seq<int> -> MI)
{
  Present(WF(pp, "pref_rate")) && CB(pp).S? && Present(WF(pp, "gp_catchup_pct")) && Present(WF(pp, "carry_pct")) && TS(pp).S?
  && |Valid(CfsOf(pp), P)| > 0 && |TiersOf(pp)| > 0
}
function PrmOf(pp: Opt): Prm
{
  Prm(ToFixedJ(OrNull(WF(pp, "pref_rate"))), CB(pp) == S(U("annual")), YD(pp), ToFixedJ(OrNull(WF(pp, "gp_catchup_pct"))), ToFixedJ(OrNull(WF(pp, "carry_pct"))))
}
function AllRej(pp: Opt, P: seq<int> -> MI): seq<Rej>
{
  ParamRej(pp) + CashRej(pp) + CfRejs(CfsOf(pp), Amer(pp), P) + TierRej(pp)
}

function RowsOf(pp: Opt, P: seq<int> -> MI): seq<Row>
{
  var vs := Valid(CfsOf(pp), P);
  seq(|DK(vs)|, d requires 0 <= d < |DK(vs)| => MkRow(DK(vs)[d], vs, PrmOf(pp)))
}
function Tot4(rows: seq<Row>, gp: bool): seq<int> { [SumRows(rows, 0, gp), SumRows(rows, 1, gp), SumRows(rows, 2, gp), SumRows(rows, 3, gp)] }
function LpT(pp: Opt, P: seq<int> -> MI): seq<int> ensures |LpT(pp, P)| == 4 { if Amer(pp) then Tot4(RowsOf(pp, P), false) else Pool(Valid(CfsOf(pp), P), PrmOf(pp)).0 }
function GpT(pp: Opt, P: seq<int> -> MI): seq<int> ensures |GpT(pp, P)| == 4 { if Amer(pp) then Tot4(RowsOf(pp, P), true) else Pool(Valid(CfsOf(pp), P), PrmOf(pp)).1 }
function DeltasOf(lpT: seq<int>, gpT: seq<int>, tiers: seq<J>): seq<Delta> requires |lpT| == 4 && |gpT| == 4
{
  seq(4, k requires 0 <= k < 4 => MkDelta(k, lpT[k], gpT[k], Rep(tiers, TierName(k))))
}
function VerdictOf(deltas: seq<Delta>): seq<int> requires |deltas| == 4
{
  if exists k :: 0 <= k < 4 && (deltas[k].plp.NoS? || deltas[k].pgp.NoS?) then U("INDETERMINATE")
  else if exists k :: 0 <= k < 4 && !deltas[k].matches then U("DIVERGES") else U("MATCHES")
}
function ClawOf(pp: Opt, P: seq<int> -> MI, gpT: seq<int>): Claw requires |gpT| == 4
{
  var vs := Valid(CfsOf(pp), P);
  var profit := Max0(SumAmt(vs, false) - SumAmt(vs, true));
  var recv := gpT[2] + gpT[3];
  var ent := M(profit, PrmOf(pp).carry);
  if WF(pp, "clawback_flag") == Some(JBool(true)) then Claw(FTS(profit), FTS(recv), FTS(ent), FTS(Max0(recv - ent))) else NoClaw
}
function Tx(m: MS): seq<int> { if m.S? then m.t else [] }
opaque function DoneOf(pp: Opt, P: seq<int> -> MI): Out ensures DoneOf(pp, P).Done?
{
  var p0 := P0(pp);
  var lpT := LpT(pp, P);
  var gpT := GpT(pp, P);
  var deltas := DeltasOf(lpT, gpT, TiersOf(pp));
  Done(OrNull(Get(p0, U("fund_id"))), OrNull(Get(p0, U("deal_id"))), OrNull(Get(p0, U("as_of_date"))), VerdictOf(deltas), Tx(TS(pp)),
       OrNull(WF(pp, "pref_rate")), Tx(CB(pp)), DccOut(pp), OrNull(WF(pp, "gp_catchup_pct")), OrNull(WF(pp, "carry_pct")),
       lpT, gpT, seq(4, k requires 0 <= k < 4 => (FTS(lpT[k]), FTS(gpT[k]))), GpIn(pp), deltas, if Amer(pp) then PD(RowsOf(pp, P)) else NoPD,
       ClawOf(pp, P, gpT), AllRej(pp, P))
}
function Compute(pp: Opt, P: seq<int> -> MI): Out
{
  var p0 := P0(pp);
  if !StructOk(pp, P) then Indet(OrNull(Get(p0, U("fund_id"))), OrNull(Get(p0, U("deal_id"))), OrNull(Get(p0, U("as_of_date"))), GpIn(pp), AllRej(pp, P))
  else if JNull in TiersOf(pp) then Throws
  else DoneOf(pp, P)
}

// ---- specification helpers written apart from the model ----
// what the distributions put through the waterfall: each distribution's positive amount
opaque function SumPos(s: seq<Cf>): int decreases |s|
{
  if |s| == 0 then 0 else SumPos(s[..|s| - 1]) + (if !s[|s| - 1].contrib then Max0(s[|s| - 1].amt) else 0)
}
function Tot(st: St): int { st.l0 + st.l1 + st.l2 + st.l3 + st.g2 + st.g3 }

lemma DivNonneg(a: int, b: int) requires a >= 0 && b > 0 ensures TDiv(a, b) >= 0 { }
lemma StepCons(st: St, d: int, c: bool, amt: int, p: Prm) ensures Tot(Step(st, d, c, amt, p)) == Tot(st) + (if !c then Max0(amt) else 0)
{
  if !c {
    var a := Accrue(st, d, p);
    var st1 := st.(acc := a.0, comp := a.1, clock := a.2, last := I(d));
    var roc := if amt > 0 && st1.unret > 0 then Min(amt, st1.unret) else 0;
    var rem1 := amt - roc;
    var pf := if rem1 > 0 && st1.acc > 0 then Min(rem1, st1.acc) else 0;
    var rem2 := rem1 - pf;
    var target := M(st1.cp + pf, Ratio(p));
    if rem2 > 0 && st1.cg < target && p.gpc > 0 { DivNonneg((target - st1.cg) * SC, p.gpc); }
  }
}
lemma FoldCons(s: seq<Cf>, ms0: int, p: Prm) ensures Tot(Fold(s, ms0, p)) == SumPos(s) decreases |s|
{
  reveal SumPos();
  if |s| > 0 { FoldCons(s[..|s| - 1], ms0, p); StepCons(Fold(s[..|s| - 1], ms0, p), Days(s[|s| - 1].ms - ms0), s[|s| - 1].contrib, s[|s| - 1].amt, p); }
}
lemma InsSum(x: Cf, s: seq<Cf>) ensures SumPos(Ins(x, s)) == SumPos(s) + (if !x.contrib then Max0(x.amt) else 0) && |Ins(x, s)| == |s| + 1 decreases |s|
{
  reveal SumPos();
  if |s| > 0 {
    if s[|s| - 1].ms <= x.ms { assert (s + [x])[..|s|] == s; }
    else { InsSum(x, s[..|s| - 1]); var t := Ins(x, s[..|s| - 1]) + [s[|s| - 1]]; assert t[..|t| - 1] == Ins(x, s[..|s| - 1]); }
  }
}
lemma SortSum(s: seq<Cf>) ensures SumPos(Sort(s)) == SumPos(s) && |Sort(s)| == |s| decreases |s|
{
  reveal SumPos();
  if |s| > 0 { SortSum(s[..|s| - 1]); InsSum(s[|s| - 1], Sort(s[..|s| - 1])); }
}
lemma PoolCons(vs: seq<Cf>, p: Prm) ensures var pl := Pool(vs, p); |pl.0| == 4 && |pl.1| == 4 && pl.1[0] == 0 && pl.1[1] == 0 && pl.0[0] + pl.0[1] + pl.0[2] + pl.0[3] + pl.1[0] + pl.1[1] + pl.1[2] + pl.1[3] == SumPos(vs)
{
  reveal Pool(), SumPos();
  SortSum(vs);
  var s := Sort(vs);
  if |s| > 0 { FoldCons(s, s[0].ms, p); }
}
lemma SumRowsZero(rows: seq<Row>, k: int) requires 0 <= k < 4 requires forall r :: r in rows ==> |r.gp| == 4 && r.gp[k] == 0 ensures SumRows(rows, k, true) == 0 decreases |rows|
{
  reveal SumRows();
  if |rows| > 0 { assert forall r :: r in rows[..|rows| - 1] ==> r in rows; SumRowsZero(rows[..|rows| - 1], k); }
}
lemma DKLen(vs: seq<Cf>) ensures |DK(vs)| <= |vs| && (|vs| > 0 ==> |DK(vs)| >= 1) decreases |vs|
{
  reveal DK();
  if |vs| > 0 { DKLen(vs[..|vs| - 1]); }
}
lemma ValidLen(cfs: seq<J>, P: seq<int> -> MI) ensures |Valid(cfs, P)| <= |cfs| decreases |cfs|
{
  reveal Valid();
  if |cfs| > 0 { ValidLen(cfs[..|cfs| - 1], P); }
}
lemma DecStrLead(n: nat) requires n >= 1 ensures DecStr(n)[0] != 48 && |DecStr(n)| >= 1 decreases n
{
  if n >= 10 { DecStrLead(n / 10); }
}
lemma FtsZero(x: int) ensures FTS(x) == ZERO8 <==> x == 0
{
  reveal FTS();
  var z := ZERO8;
  assert |z| == 10 && z[0] == 48 && z[1] == 46 && forall i :: 2 <= i < 10 ==> z[i] == 48;
  if x == 0 {
    assert DecStr(0) == [48];
    assert FTS(0) == [48, 46, 48, 48, 48, 48, 48, 48, 48, 48];
  } else if x < 0 {
    assert FTS(x)[0] == 45;
  } else {
    var ds := DecStr(x);
    DecStrLead(x);
    var p := Zeros(9 - |ds|) + ds;
    var f := p[..|p| - 8] + [46] + p[|p| - 8..];
    assert FTS(x) == f;
    if |p| == 9 {
      var j := 9 - |ds|;
      assert p[j] == ds[0];
      if j == 0 { assert f[0] == p[0]; } else { assert f[j + 1] == p[j]; }
    }
  }
}
lemma MatchLemma(dl: MS, lo: Opt, lt: int, go: Opt, gt: int)
  requires lo.Some? ==> dl == S(FTS(lt - ToFixedJ(lo.v))) requires lo.None? ==> dl == NoS
  ensures dl == S(ZERO8) <==> lo.Some? && lt == ToFixedJ(lo.v)
{
  if lo.Some? { FtsZero(lt - ToFixedJ(lo.v)); }
}

opaque function CompO(pp: Opt, P: seq<int> -> MI): Out { Compute(pp, P) }

lemma Base0(pp: Opt, P: seq<int> -> MI, o: Out)
  requires o == CompO(pp, P)
  ensures o.Done? ==> o == DoneOf(pp, P) && StructOk(pp, P)
{
  reveal CompO();
}

lemma DoneEq(pp: Opt, P: seq<int> -> MI, o: Out)
  requires o == DoneOf(pp, P)
  ensures o.Done? && o.fund == OrNull(Get(P0(pp), U("fund_id"))) && o.deal == OrNull(Get(P0(pp), U("deal_id"))) && o.asof == OrNull(Get(P0(pp), U("as_of_date")))
  ensures o.ts == Tx(TS(pp)) && o.wcb == Tx(CB(pp)) && o.wpref == OrNull(WF(pp, "pref_rate")) && o.wgpc == OrNull(WF(pp, "gp_catchup_pct")) && o.wcarry == OrNull(WF(pp, "carry_pct")) && o.wdcc == DccOut(pp)
  ensures o.lpT == LpT(pp, P) && o.gpT == GpT(pp, P) && o.alloc == seq(4, k requires 0 <= k < 4 => (FTS(o.lpT[k]), FTS(o.gpT[k]))) && o.gprep == GpIn(pp)
  ensures o.deltas == DeltasOf(o.lpT, o.gpT, TiersOf(pp)) && o.verdict == VerdictOf(o.deltas)
  ensures o.perDeal == (if Amer(pp) then PD(RowsOf(pp, P)) else NoPD) && o.claw == ClawOf(pp, P, o.gpT) && o.rej == AllRej(pp, P)
{
  reveal DoneOf();
}

lemma GBase(pp: Opt, P: seq<int> -> MI, o: Out)
  requires o == CompO(pp, P)
  ensures o.Throws? <==> StructOk(pp, P) && JNull in TiersOf(pp)
  ensures o.Indet? <==> !(Present(WF(pp, "pref_rate")) && CB(pp).S? && Present(WF(pp, "gp_catchup_pct")) && Present(WF(pp, "carry_pct")) && TS(pp).S? && |Valid(CfsOf(pp), P)| > 0 && |TiersOf(pp)| > 0)
  ensures !o.Throws? ==> o.rej == ParamRej(pp) + CashRej(pp) + CfRejs(CfsOf(pp), Amer(pp), P) + TierRej(pp)
  ensures !o.Throws? ==> o.fund == OrNull(Get(P0(pp), U("fund_id"))) && o.deal == OrNull(Get(P0(pp), U("deal_id"))) && o.asof == OrNull(Get(P0(pp), U("as_of_date"))) && o.gprep == GpIn(pp)
{
  reveal CompO();
  if o.Done? { DoneEq(pp, P, o); }
}

lemma GEcho(pp: Opt, P: seq<int> -> MI, o: Out)
  requires o == CompO(pp, P)
  ensures o.Done? ==> o.ts == Tx(TS(pp)) && o.wcb == Tx(CB(pp)) && o.wpref == OrNull(WF(pp, "pref_rate")) && o.wgpc == OrNull(WF(pp, "gp_catchup_pct")) && o.wcarry == OrNull(WF(pp, "carry_pct")) && o.wdcc == DccOut(pp)
  ensures o.Done? ==> |o.lpT| == 4 && |o.gpT| == 4 && |o.alloc| == 4 && |o.deltas| == 4
  ensures o.Done? ==> forall k :: 0 <= k < 4 ==> o.alloc[k] == (FTS(o.lpT[k]), FTS(o.gpT[k])) && o.deltas[k].tier == TierName(k) && o.deltas[k].rlp == FTS(o.lpT[k]) && o.deltas[k].rgp == FTS(o.gpT[k])
  ensures o.Done? ==> forall k :: 0 <= k < 4 ==> var rp := Rep(TiersOf(pp), TierName(k)); o.deltas[k].plp == (if Amt(rp, "lp_amount").Some? then S(Str(Amt(rp, "lp_amount").v)) else NoS) && o.deltas[k].pgp == (if Amt(rp, "gp_amount").Some? then S(Str(Amt(rp, "gp_amount").v)) else NoS)
  ensures o.Done? ==> forall k :: 0 <= k < 4 ==> var rp := Rep(TiersOf(pp), TierName(k)); o.deltas[k].dlp == (if Amt(rp, "lp_amount").Some? then S(FTS(o.lpT[k] - ToFixedJ(Amt(rp, "lp_amount").v))) else NoS) && o.deltas[k].dgp == (if Amt(rp, "gp_amount").Some? then S(FTS(o.gpT[k] - ToFixedJ(Amt(rp, "gp_amount").v))) else NoS)
  ensures o.Done? ==> o.verdict == (if exists k :: 0 <= k < 4 && (o.deltas[k].plp.NoS? || o.deltas[k].pgp.NoS?) then U("INDETERMINATE") else if exists k :: 0 <= k < 4 && !o.deltas[k].matches then U("DIVERGES") else U("MATCHES"))
{
  Base0(pp, P, o);
  if o.Done? {
    DoneEq(pp, P, o);
  }
}

lemma GMatch(pp: Opt, P: seq<int> -> MI, o: Out)
  requires o == CompO(pp, P)
  ensures o.Done? ==> |o.lpT| == 4 && |o.gpT| == 4 && |o.alloc| == 4 && |o.deltas| == 4
  ensures o.Done? ==> forall k :: 0 <= k < 4 ==> var rp := Rep(TiersOf(pp), TierName(k)); o.deltas[k].matches == (Amt(rp, "lp_amount").Some? && Amt(rp, "gp_amount").Some? && o.lpT[k] == ToFixedJ(Amt(rp, "lp_amount").v) && o.gpT[k] == ToFixedJ(Amt(rp, "gp_amount").v))
{
  Base0(pp, P, o);
  if o.Done? {
    DoneEq(pp, P, o);
    forall k | 0 <= k < 4
      ensures var rp := Rep(TiersOf(pp), TierName(k)); o.deltas[k].matches == (Amt(rp, "lp_amount").Some? && Amt(rp, "gp_amount").Some? && o.lpT[k] == ToFixedJ(Amt(rp, "lp_amount").v) && o.gpT[k] == ToFixedJ(Amt(rp, "gp_amount").v))
    {
      var rp := Rep(TiersOf(pp), TierName(k));
      MatchLemma(o.deltas[k].dlp, Amt(rp, "lp_amount"), o.lpT[k], Amt(rp, "gp_amount"), o.gpT[k]);
      MatchLemma(o.deltas[k].dgp, Amt(rp, "gp_amount"), o.gpT[k], Amt(rp, "lp_amount"), o.lpT[k]);
    }
  }
}

lemma GEu(pp: Opt, P: seq<int> -> MI, o: Out)
  requires o == CompO(pp, P)
  ensures o.Done? ==> |o.lpT| == 4 && |o.gpT| == 4 && |o.alloc| == 4 && |o.deltas| == 4
  ensures o.Done? && !Amer(pp) ==> o.perDeal == NoPD && (o.lpT, o.gpT) == Pool(Valid(CfsOf(pp), P), PrmOf(pp))
  ensures o.Done? && !Amer(pp) ==> o.lpT[0] + o.lpT[1] + o.lpT[2] + o.lpT[3] + o.gpT[0] + o.gpT[1] + o.gpT[2] + o.gpT[3] == SumPos(Valid(CfsOf(pp), P))
  ensures o.Done? ==> o.gpT[0] == 0 && o.gpT[1] == 0
{
  Base0(pp, P, o);
  if o.Done? {
    DoneEq(pp, P, o);
    var vs := Valid(CfsOf(pp), P);
    PoolCons(vs, PrmOf(pp));
    if Amer(pp) {
      var rows := RowsOf(pp, P);
      forall r | r in rows ensures |r.gp| == 4 && r.gp[0] == 0 && r.gp[1] == 0 {
        var d :| 0 <= d < |rows| && rows[d] == r;
        PoolCons(Filter(vs, DK(vs)[d].0), PrmOf(pp));
      }
      SumRowsZero(rows, 0); SumRowsZero(rows, 1);
    }
  }
}

lemma GAm(pp: Opt, P: seq<int> -> MI, o: Out)
  requires o == CompO(pp, P)
  ensures o.Done? ==> |o.lpT| == 4 && |o.gpT| == 4 && |o.alloc| == 4 && |o.deltas| == 4
  ensures o.Done? && Amer(pp) ==> o.perDeal.PD? && 1 <= |o.perDeal.rows| == |DK(Valid(CfsOf(pp), P))| <= |Valid(CfsOf(pp), P)| <= |CfsOf(pp)|
  ensures o.Done? && Amer(pp) ==> forall d :: 0 <= d < |o.perDeal.rows| ==> var kd := DK(Valid(CfsOf(pp), P))[d]; o.perDeal.rows[d].id == kd.1 && (o.perDeal.rows[d].lp, o.perDeal.rows[d].gp) == Pool(Filter(Valid(CfsOf(pp), P), kd.0), PrmOf(pp))
  ensures o.Done? && o.perDeal.PD? ==> forall d :: 0 <= d < |o.perDeal.rows| ==> var r := o.perDeal.rows[d]; |r.lp| == 4 && |r.gp| == 4 && |r.lpTx| == 4 && |r.gpTx| == 4 && forall k :: 0 <= k < 4 ==> r.lpTx[k] == FTS(r.lp[k]) && r.gpTx[k] == FTS(r.gp[k])
  ensures o.Done? && Amer(pp) ==> forall d :: 0 <= d < |o.perDeal.rows| ==> var r := o.perDeal.rows[d]; r.lp[0] + r.lp[1] + r.lp[2] + r.lp[3] + r.gp[0] + r.gp[1] + r.gp[2] + r.gp[3] == SumPos(Filter(Valid(CfsOf(pp), P), DK(Valid(CfsOf(pp), P))[d].0))
  ensures o.Done? && Amer(pp) ==> forall k :: 0 <= k < 4 ==> o.lpT[k] == SumRows(o.perDeal.rows, k, false) && o.gpT[k] == SumRows(o.perDeal.rows, k, true)
{
  Base0(pp, P, o);
  if o.Done? {
    DoneEq(pp, P, o);
    var vs := Valid(CfsOf(pp), P);
    if Amer(pp) {
      DKLen(vs); ValidLen(CfsOf(pp), P);
      forall d | 0 <= d < |o.perDeal.rows|
        ensures var r := o.perDeal.rows[d]; r.lp[0] + r.lp[1] + r.lp[2] + r.lp[3] + r.gp[0] + r.gp[1] + r.gp[2] + r.gp[3] == SumPos(Filter(vs, DK(vs)[d].0))
      { PoolCons(Filter(vs, DK(vs)[d].0), PrmOf(pp)); }
    }
  }
}

lemma GClaw(pp: Opt, P: seq<int> -> MI, o: Out)
  requires o == CompO(pp, P)
  ensures o.Done? ==> |o.lpT| == 4 && |o.gpT| == 4 && |o.alloc| == 4 && |o.deltas| == 4
  ensures o.Done? ==> (o.claw.Claw? <==> WF(pp, "clawback_flag") == Some(JBool(true)))
  ensures o.Done? && o.claw.Claw? ==> var vs := Valid(CfsOf(pp), P); var pr := Max0(SumAmt(vs, false) - SumAmt(vs, true)); var en := M(pr, ToFixedJ(OrNull(WF(pp, "carry_pct")))); o.claw == Claw(FTS(pr), FTS(o.gpT[2] + o.gpT[3]), FTS(en), FTS(Max0(o.gpT[2] + o.gpT[3] - en)))
{
  Base0(pp, P, o);
  if o.Done? {
    DoneEq(pp, P, o);
  }
}

method TwinCompute(pp: Opt, P: seq<int> -> MI) returns (o: Out)
  ensures o.Throws? <==> StructOk(pp, P) && JNull in TiersOf(pp)
  ensures o.Indet? <==> !(Present(WF(pp, "pref_rate")) && CB(pp).S? && Present(WF(pp, "gp_catchup_pct")) && Present(WF(pp, "carry_pct")) && TS(pp).S? && |Valid(CfsOf(pp), P)| > 0 && |TiersOf(pp)| > 0)
  ensures !o.Throws? ==> o.rej == ParamRej(pp) + CashRej(pp) + CfRejs(CfsOf(pp), Amer(pp), P) + TierRej(pp)
  ensures !o.Throws? ==> o.fund == OrNull(Get(P0(pp), U("fund_id"))) && o.deal == OrNull(Get(P0(pp), U("deal_id"))) && o.asof == OrNull(Get(P0(pp), U("as_of_date"))) && o.gprep == GpIn(pp)
  ensures o.Done? ==> o.ts == Tx(TS(pp)) && o.wcb == Tx(CB(pp)) && o.wpref == OrNull(WF(pp, "pref_rate")) && o.wgpc == OrNull(WF(pp, "gp_catchup_pct")) && o.wcarry == OrNull(WF(pp, "carry_pct")) && o.wdcc == DccOut(pp)
  ensures o.Done? ==> |o.lpT| == 4 && |o.gpT| == 4 && |o.alloc| == 4 && |o.deltas| == 4
  ensures o.Done? ==> forall k :: 0 <= k < 4 ==> o.alloc[k] == (FTS(o.lpT[k]), FTS(o.gpT[k])) && o.deltas[k].tier == TierName(k) && o.deltas[k].rlp == FTS(o.lpT[k]) && o.deltas[k].rgp == FTS(o.gpT[k])
  ensures o.Done? ==> forall k :: 0 <= k < 4 ==> var rp := Rep(TiersOf(pp), TierName(k)); o.deltas[k].plp == (if Amt(rp, "lp_amount").Some? then S(Str(Amt(rp, "lp_amount").v)) else NoS) && o.deltas[k].pgp == (if Amt(rp, "gp_amount").Some? then S(Str(Amt(rp, "gp_amount").v)) else NoS)
  ensures o.Done? ==> forall k :: 0 <= k < 4 ==> var rp := Rep(TiersOf(pp), TierName(k)); o.deltas[k].dlp == (if Amt(rp, "lp_amount").Some? then S(FTS(o.lpT[k] - ToFixedJ(Amt(rp, "lp_amount").v))) else NoS) && o.deltas[k].dgp == (if Amt(rp, "gp_amount").Some? then S(FTS(o.gpT[k] - ToFixedJ(Amt(rp, "gp_amount").v))) else NoS)
  ensures o.Done? ==> o.verdict == (if exists k :: 0 <= k < 4 && (o.deltas[k].plp.NoS? || o.deltas[k].pgp.NoS?) then U("INDETERMINATE") else if exists k :: 0 <= k < 4 && !o.deltas[k].matches then U("DIVERGES") else U("MATCHES"))
  ensures o.Done? ==> forall k :: 0 <= k < 4 ==> var rp := Rep(TiersOf(pp), TierName(k)); o.deltas[k].matches == (Amt(rp, "lp_amount").Some? && Amt(rp, "gp_amount").Some? && o.lpT[k] == ToFixedJ(Amt(rp, "lp_amount").v) && o.gpT[k] == ToFixedJ(Amt(rp, "gp_amount").v))
  ensures o.Done? && !Amer(pp) ==> o.perDeal == NoPD && (o.lpT, o.gpT) == Pool(Valid(CfsOf(pp), P), PrmOf(pp))
  ensures o.Done? && !Amer(pp) ==> o.lpT[0] + o.lpT[1] + o.lpT[2] + o.lpT[3] + o.gpT[0] + o.gpT[1] + o.gpT[2] + o.gpT[3] == SumPos(Valid(CfsOf(pp), P))
  ensures o.Done? ==> o.gpT[0] == 0 && o.gpT[1] == 0
  ensures o.Done? && Amer(pp) ==> o.perDeal.PD? && 1 <= |o.perDeal.rows| == |DK(Valid(CfsOf(pp), P))| <= |Valid(CfsOf(pp), P)| <= |CfsOf(pp)|
  ensures o.Done? && Amer(pp) ==> forall d :: 0 <= d < |o.perDeal.rows| ==> var kd := DK(Valid(CfsOf(pp), P))[d]; o.perDeal.rows[d].id == kd.1 && (o.perDeal.rows[d].lp, o.perDeal.rows[d].gp) == Pool(Filter(Valid(CfsOf(pp), P), kd.0), PrmOf(pp))
  ensures o.Done? && o.perDeal.PD? ==> forall d :: 0 <= d < |o.perDeal.rows| ==> var r := o.perDeal.rows[d]; |r.lp| == 4 && |r.gp| == 4 && |r.lpTx| == 4 && |r.gpTx| == 4 && forall k :: 0 <= k < 4 ==> r.lpTx[k] == FTS(r.lp[k]) && r.gpTx[k] == FTS(r.gp[k])
  ensures o.Done? && Amer(pp) ==> forall d :: 0 <= d < |o.perDeal.rows| ==> var r := o.perDeal.rows[d]; r.lp[0] + r.lp[1] + r.lp[2] + r.lp[3] + r.gp[0] + r.gp[1] + r.gp[2] + r.gp[3] == SumPos(Filter(Valid(CfsOf(pp), P), DK(Valid(CfsOf(pp), P))[d].0))
  ensures o.Done? && Amer(pp) ==> forall k :: 0 <= k < 4 ==> o.lpT[k] == SumRows(o.perDeal.rows, k, false) && o.gpT[k] == SumRows(o.perDeal.rows, k, true)
  ensures o.Done? ==> (o.claw.Claw? <==> WF(pp, "clawback_flag") == Some(JBool(true)))
  ensures o.Done? && o.claw.Claw? ==> var vs := Valid(CfsOf(pp), P); var pr := Max0(SumAmt(vs, false) - SumAmt(vs, true)); var en := M(pr, ToFixedJ(OrNull(WF(pp, "carry_pct")))); o.claw == Claw(FTS(pr), FTS(o.gpT[2] + o.gpT[3]), FTS(en), FTS(Max0(o.gpT[2] + o.gpT[3] - en)))
{
  o := CompO(pp, P);
  GBase(pp, P, o); GEcho(pp, P, o); GMatch(pp, P, o); GEu(pp, P, o); GAm(pp, P, o); GClaw(pp, P, o);
}

method TwinComputeFull(pp: Opt, P: seq<int> -> MI) returns (o: Out)
{
  o := TwinCompute(pp, P);
}

method AssertSpec(pp: Opt, P: seq<int> -> MI)
{
  var o := TwinCompute(pp, P);
  assert o.Throws? <==> StructOk(pp, P) && JNull in TiersOf(pp);
  assert o.Indet? <==> !(Present(WF(pp, "pref_rate")) && CB(pp).S? && Present(WF(pp, "gp_catchup_pct")) && Present(WF(pp, "carry_pct")) && TS(pp).S? && |Valid(CfsOf(pp), P)| > 0 && |TiersOf(pp)| > 0);
  assert !o.Throws? ==> o.rej == ParamRej(pp) + CashRej(pp) + CfRejs(CfsOf(pp), Amer(pp), P) + TierRej(pp);
  assert !o.Throws? ==> o.fund == OrNull(Get(P0(pp), U("fund_id"))) && o.deal == OrNull(Get(P0(pp), U("deal_id"))) && o.asof == OrNull(Get(P0(pp), U("as_of_date"))) && o.gprep == GpIn(pp);
  assert o.Done? ==> o.ts == Tx(TS(pp)) && o.wcb == Tx(CB(pp)) && o.wpref == OrNull(WF(pp, "pref_rate")) && o.wgpc == OrNull(WF(pp, "gp_catchup_pct")) && o.wcarry == OrNull(WF(pp, "carry_pct")) && o.wdcc == DccOut(pp);
  assert o.Done? ==> |o.lpT| == 4 && |o.gpT| == 4 && |o.alloc| == 4 && |o.deltas| == 4;
  assert o.Done? ==> forall k :: 0 <= k < 4 ==> o.alloc[k] == (FTS(o.lpT[k]), FTS(o.gpT[k])) && o.deltas[k].tier == TierName(k) && o.deltas[k].rlp == FTS(o.lpT[k]) && o.deltas[k].rgp == FTS(o.gpT[k]);
  assert o.Done? ==> forall k :: 0 <= k < 4 ==> var rp := Rep(TiersOf(pp), TierName(k)); o.deltas[k].plp == (if Amt(rp, "lp_amount").Some? then S(Str(Amt(rp, "lp_amount").v)) else NoS) && o.deltas[k].pgp == (if Amt(rp, "gp_amount").Some? then S(Str(Amt(rp, "gp_amount").v)) else NoS);
  assert o.Done? ==> forall k :: 0 <= k < 4 ==> var rp := Rep(TiersOf(pp), TierName(k)); o.deltas[k].dlp == (if Amt(rp, "lp_amount").Some? then S(FTS(o.lpT[k] - ToFixedJ(Amt(rp, "lp_amount").v))) else NoS) && o.deltas[k].dgp == (if Amt(rp, "gp_amount").Some? then S(FTS(o.gpT[k] - ToFixedJ(Amt(rp, "gp_amount").v))) else NoS);
  assert o.Done? ==> o.verdict == (if exists k :: 0 <= k < 4 && (o.deltas[k].plp.NoS? || o.deltas[k].pgp.NoS?) then U("INDETERMINATE") else if exists k :: 0 <= k < 4 && !o.deltas[k].matches then U("DIVERGES") else U("MATCHES"));
  assert o.Done? ==> forall k :: 0 <= k < 4 ==> var rp := Rep(TiersOf(pp), TierName(k)); o.deltas[k].matches == (Amt(rp, "lp_amount").Some? && Amt(rp, "gp_amount").Some? && o.lpT[k] == ToFixedJ(Amt(rp, "lp_amount").v) && o.gpT[k] == ToFixedJ(Amt(rp, "gp_amount").v));
  assert o.Done? && !Amer(pp) ==> o.perDeal == NoPD && (o.lpT, o.gpT) == Pool(Valid(CfsOf(pp), P), PrmOf(pp));
  assert o.Done? && !Amer(pp) ==> o.lpT[0] + o.lpT[1] + o.lpT[2] + o.lpT[3] + o.gpT[0] + o.gpT[1] + o.gpT[2] + o.gpT[3] == SumPos(Valid(CfsOf(pp), P));
  assert o.Done? ==> o.gpT[0] == 0 && o.gpT[1] == 0;
  assert o.Done? && Amer(pp) ==> o.perDeal.PD? && 1 <= |o.perDeal.rows| == |DK(Valid(CfsOf(pp), P))| <= |Valid(CfsOf(pp), P)| <= |CfsOf(pp)|;
  assert o.Done? && Amer(pp) ==> forall d :: 0 <= d < |o.perDeal.rows| ==> var kd := DK(Valid(CfsOf(pp), P))[d]; o.perDeal.rows[d].id == kd.1 && (o.perDeal.rows[d].lp, o.perDeal.rows[d].gp) == Pool(Filter(Valid(CfsOf(pp), P), kd.0), PrmOf(pp));
  assert o.Done? && o.perDeal.PD? ==> forall d :: 0 <= d < |o.perDeal.rows| ==> var r := o.perDeal.rows[d]; |r.lp| == 4 && |r.gp| == 4 && |r.lpTx| == 4 && |r.gpTx| == 4 && forall k :: 0 <= k < 4 ==> r.lpTx[k] == FTS(r.lp[k]) && r.gpTx[k] == FTS(r.gp[k]);
  assert o.Done? && Amer(pp) ==> forall d :: 0 <= d < |o.perDeal.rows| ==> var r := o.perDeal.rows[d]; r.lp[0] + r.lp[1] + r.lp[2] + r.lp[3] + r.gp[0] + r.gp[1] + r.gp[2] + r.gp[3] == SumPos(Filter(Valid(CfsOf(pp), P), DK(Valid(CfsOf(pp), P))[d].0));
  assert o.Done? && Amer(pp) ==> forall k :: 0 <= k < 4 ==> o.lpT[k] == SumRows(o.perDeal.rows, k, false) && o.gpT[k] == SumRows(o.perDeal.rows, k, true);
  assert o.Done? ==> (o.claw.Claw? <==> WF(pp, "clawback_flag") == Some(JBool(true)));
  assert o.Done? && o.claw.Claw? ==> var vs := Valid(CfsOf(pp), P); var pr := Max0(SumAmt(vs, false) - SumAmt(vs, true)); var en := M(pr, ToFixedJ(OrNull(WF(pp, "carry_pct")))); o.claw == Claw(FTS(pr), FTS(o.gpT[2] + o.gpT[3]), FTS(en), FTS(Max0(o.gpT[2] + o.gpT[3] - en)));
}

// ---- witness lemmas ----
// Text to fixed point and back: trim, sign, cut at 8 decimals, exponent text refused as 0; negative values keep their sign.
lemma WitnessText()
  ensures FixText(U("12.5")) == 1250000000 && FixText(U("-0.5")) == -50000000
  ensures FixText(U("1e5")) == 0 && FixText(U("+-5")) == 0
  ensures FTS(-5) == U("-0.00000005")
{
  reveal FTS();
  assert U("12.5") == [49, 50, 46, 53];
  assert DecPat(U("12.5"));
  assert U("0.5") == [48, 46, 53];
  assert DecPat(U("0.5"));
  assert DotAt(U("12.5")) == 2;
  assert U("12.5")[..2] == U("12") && U("12.5")[3..] == U("5");
  assert DigitsVal(U("12")) == 12 && DigitsVal(U("5")) == 5;
  assert U("-0.5")[1..] == U("0.5");
  assert DotAt(U("0.5")) == 1;
  assert U("0.5")[..1] == U("0") && U("0.5")[2..] == U("5");
  assert DigitsVal(U("0")) == 0;
  assert U("+-5")[1..] == U("-5");
  assert !DecPat(U("1e5")) by { assert U("1e5")[1] == 101; }
  assert !DecPat(U("-5")) by { assert U("-5")[0] == 45; }
  assert Pow10(0) == 1 && Pow10(1) == 10 && Pow10(2) == 100 && Pow10(3) == 1000 && Pow10(4) == 10000 && Pow10(5) == 100000 && Pow10(6) == 1000000 && Pow10(7) == 10000000;
  assert DecStr(5) == [53];
  assert Zeros(8) == [48, 48, 48, 48, 48, 48, 48, 48];
}
// The published 8% simple, full catch-up, 20% carry case: 1,000,000 in, 1,300,000 out a year later.
lemma WitnessPool()
  ensures Pool([Cf([49], 0, true, 1000000 * SC, JNull, 0), Cf([50], 365 * 86400000, false, 1300000 * SC, JNull, 1)], Prm(8000000, false, 365, SC, 20000000))
          == ([1000000 * SC, 80000 * SC, 0, 160000 * SC], [0, 0, 20000 * SC, 40000 * SC])
{
  reveal Pool();
  var a := Cf([49], 0, true, 1000000 * SC, JNull, 0);
  var b := Cf([50], 365 * 86400000, false, 1300000 * SC, JNull, 1);
  var s := [a, b];
  assert s[..1] == [a];
  assert Sort([a]) == [a];
  assert Sort(s) == Ins(b, [a]) == [a, b];
  assert [a, b][..1] == [a];
  var p := Prm(8000000, false, 365, SC, 20000000);
  var st1 := Step(Init, 0, true, 1000000 * SC, p);
  assert Fold([a], 0, p) == st1;
  assert Days(365 * 86400000) == 365;
  assert D(365 * SC, 365 * SC) == SC;
  assert Ratio(p) == 25000000;
}
// An empty object is refused with seven rejected inputs.
lemma WitnessRefusal(P: seq<int> -> MI)
  ensures Compute(Some(JObj([])), P).Indet? && |Compute(Some(JObj([])), P).rej| == 7
{
  reveal Find(), ParamRej(), CashRej(), CfRejs(), TierRej();
}
// Text trimming: a space in front and a no-break space behind are trimmed, the digit is kept.
lemma WitnessTrim()
  ensures TrimR(TrimL([32, 55, 0xA0])) == [55]
{
  assert [32, 55, 0xA0][1..] == [55, 0xA0];
  assert TrimL([55, 0xA0]) == [55, 0xA0];
  assert [55, 0xA0][..1] == [55];
  assert TrimR([55]) == [55];
}
// One well-formed distribution is accepted as a distribution.
lemma WitnessValid(P: seq<int> -> MI)
  requires P([100]) == I(0)
  ensures var c := JObj([(U("date"), JStr([100])), (U("type"), JStr(U("distribution"))), (U("amount"), JStr([53]))]); |Valid([c], P)| == 1 && !Valid([c], P)[0].contrib
{
  reveal Valid(), Find();
  var c := JObj([(U("date"), JStr([100])), (U("type"), JStr(U("distribution"))), (U("amount"), JStr([53]))]);
  assert U("date")[0] == 100 && U("type")[0] == 116 && U("amount")[0] == 97;
  assert U("distribution")[0] == 100 && U("contribution")[0] == 99;
  assert Get(c, U("date")) == Some(JStr([100]));
  assert Get(c, U("type")) == Some(JStr(U("distribution")));
  assert Get(c, U("amount")) == Some(JStr([53]));
  assert [c][..0] == [];
}
// Deal pools: two cashflows of deal "A" make one pool, a third of deal "B" a second one.
lemma WitnessDK()
  ensures |DK([Cf([49], 0, true, 0, JStr([65]), 0), Cf([49], 0, false, 0, JStr([65]), 1)])| == 1
  ensures |DK([Cf([49], 0, true, 0, JStr([65]), 0), Cf([49], 0, false, 0, JStr([65]), 1), Cf([49], 0, false, 0, JStr([66]), 2)])| == 2
{
  reveal DK();
  var a := Cf([49], 0, true, 0, JStr([65]), 0);
  var b := Cf([49], 0, false, 0, JStr([65]), 1);
  var c := Cf([49], 0, false, 0, JStr([66]), 2);
  assert [a][..0] == [] && [a, b][..1] == [a] && [a, b, c][..2] == [a, b];
  assert DK([a]) == [(KV(JStr([65])), JStr([65]))];
  assert DK([a])[0].0 == KeyOf(b);
  assert DK([a, b]) == DK([a]);
}
// "annual" compounding is read as annual.
lemma WitnessPrm()
  ensures PrmOf(Some(JObj([(U("waterfall"), JObj([(U("compounding_basis"), JStr(U("annual")))]))]))).annual
{
  reveal Find();
}
