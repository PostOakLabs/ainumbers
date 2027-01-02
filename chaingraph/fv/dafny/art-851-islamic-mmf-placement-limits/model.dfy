// Dafny model of compute() for art-851-islamic-mmf-placement-limits.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// Numbers are exact reals: each input number is a double and the driver passes its exact value. The kernel's
// arithmetic after validation is BigInt, so the model's integers are exact as the kernel's are.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MInt = NoInt | AnInt(n: int)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

const MAXS: int := 9007199254740991
const TYPES: seq<seq<int>> := [U("sama_money_market_transaction"), U("debt_instrument"), U("derivative"), U("sama_regulated_deposit"), U("public_mmf_units"), U("fixed_income_fund_units")]
const TYPES_TEXT: seq<int> := U("sama_money_market_transaction, debt_instrument, derivative, sama_regulated_deposit, public_mmf_units, fixed_income_fund_units")
const PROTO: seq<seq<int>> := [U("constructor"), U("__proto__"), U("toString"), U("prototype"), U("valueof"), U("hasownproperty")]
const M_WRONG: seq<int> := U("REFUSED_INPUT_WRONG_TYPE: policy_parameters must be an object")
const M_WAL_INC: seq<int> := U("REFUSED_WAL_INCONSISTENT: declared wal_days differs from the amount-weighted maturity of the holdings by more than one day")
const REM_ID: seq<int> := U("stress_test_frequency")
const REM_TEXT: seq<int> := U("Perform a stress test at least twice a year; frequency reminder only, not computed.")
const BLO: seq<int> := [0, 8, 31, 91, 181, 366]
const BHI: seq<int> := [7, 30, 90, 180, 365, 100001]
const BNAMES: seq<seq<int>> := [U("0-7"), U("8-30"), U("31-90"), U("91-180"), U("181-365"), U("366+")]

// ---- Reading JSON values as the kernel does ----

function Lookup(ps: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == k then Some(ps[0].1) else Lookup(ps[1..], k)
}
// hasOwn(x, k) ? x[k] : undefined, for an object x.
function Prop(x: Opt, k: seq<int>): Opt { if x.Some? && x.v.JObj? then Lookup(x.v.o, k) else None }
// !hasOwn(x, k) || x[k] === null
predicate Nullish(x: Opt) { x.None? || x.v.JNull? }
predicate IntR(r: real) { r.Floor as real == r }
// typeof v === 'number' && Number.isSafeInteger(v)
predicate SafeInt(x: Opt) { x.Some? && x.v.JNum? && IntR(x.v.r) && -MAXS <= x.v.r.Floor <= MAXS }
function IV(x: Opt): int { if SafeInt(x) then x.v.r.Floor else 0 }

function NatText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else NatText(n / 10) + [48 + n % 10] }
function IntText(i: int): seq<int> { if i < 0 then U("-") + NatText(-i) else NatText(i) }

// ---- findHashRefusal: depth, value count and unsafe integers, members visited in sorted key order ----

datatype HR = HOk(n: int) | HRef(t: seq<int>)

predicate LexLess(a: seq<int>, b: seq<int>) decreases |a| {
  if |a| == 0 then |b| > 0 else if |b| == 0 then false else if a[0] != b[0] then a[0] < b[0] else LexLess(a[1..], b[1..])
}
// Object.keys(v).sort(): an insertion sort by UTF-16 code units.
function Insert(x: (seq<int>, J), s: seq<(seq<int>, J)>): seq<(seq<int>, J)> decreases |s| {
  if |s| == 0 then [x] else if LexLess(s[0].0, x.0) then [s[0]] + Insert(x, s[1..]) else [x] + s
}
function SortKV(s: seq<(seq<int>, J)>): seq<(seq<int>, J)> decreases |s| {
  if |s| == 0 then [] else Insert(s[0], SortKV(s[1..]))
}

function Find(v: J, path: seq<int>, depth: int, n: int): HR decreases 510 - depth, 0 {
  if depth > 504 then HRef(U("REFUSED_INPUT_HASH_LIMIT: ") + path + U(": too_deep"))
  else if n + 1 > 199000 then HRef(U("REFUSED_INPUT_HASH_LIMIT: ") + path + U(": too_many_values"))
  else match v
    case JNum(r) => if IntR(r) && !(-MAXS <= r.Floor <= MAXS) then HRef(U("REFUSED_INPUT_UNSAFE_NUMBER: ") + path + U(": unsafe_integer")) else HOk(n + 1)
    case JArr(a) => FindArr(a, path, 0, depth + 1, n + 1)
    case JObj(o) => FindObj(SortKV(o), path, 0, depth + 1, n + 1)
    case _ => HOk(n + 1)
}
function FindArr(a: seq<J>, path: seq<int>, i: nat, depth: int, n: int): HR decreases 510 - depth, |a| - i + 1 {
  if i >= |a| then HOk(n)
  else var r := Find(a[i], path + U("[") + NatText(i) + U("]"), depth, n);
    if r.HRef? then r else FindArr(a, path, i + 1, depth, r.n)
}
function FindObj(o: seq<(seq<int>, J)>, path: seq<int>, i: nat, depth: int, n: int): HR decreases 510 - depth, |o| - i + 1 {
  if i >= |o| then HOk(n)
  else var r := Find(o[i].1, path + U(".") + o[i].0, depth, n);
    if r.HRef? then r else FindObj(o, path, i + 1, depth, r.n)
}

// ---- validate(), in the kernel's order ----

predicate Lower(c: int) { 97 <= c <= 122 }
predicate TokTail(s: seq<int>, i: nat) decreases |s| - i { i >= |s| || ((Lower(s[i]) || 48 <= s[i] <= 57 || s[i] == 95) && TokTail(s, i + 1)) }
// typeof v === 'string' && /^[a-z][a-z0-9_]{0,31}$/.test(v) && !PROTO_NAMES.has(v)
predicate TokOk(x: Opt) { x.Some? && x.v.JStr? && 1 <= |x.v.s| <= 32 && Lower(x.v.s[0]) && TokTail(x.v.s, 1) && !(x.v.s in PROTO) }
function TokErr(x: Opt, k: seq<int>, path: seq<int>): seq<seq<int>> {
  if TokOk(Prop(x, k)) then [] else [U("REFUSED_IDENTIFIER_LIKE_TOKEN: ") + path + U(".") + k + U(" must be an opaque lowercase token (letters, digits, underscore; 1 to 32 characters) and not a prototype name")]
}
// optionalBool: absent or null reads false; a non-boolean is refused.
function BoolErr(x: Opt, k: seq<int>, path: seq<int>): seq<seq<int>> {
  var v := Prop(x, k);
  if Nullish(v) || v.v.JBool? then [] else [U("REFUSED_INPUT_TYPE: ") + path + U(".") + k + U(" must be a boolean when present")]
}
function BoolV(x: Opt, k: seq<int>): bool { var v := Prop(x, k); v.Some? && v.v.JBool? && v.v.b }

function HErr(h: J, i: nat): seq<seq<int>> {
  var path := U("holdings[") + NatText(i) + U("]");
  if !h.JObj? then [U("REFUSED_INPUT_TYPE: ") + path + U(" must be an object")]
  else
    var x := Some(h);
    var ty := Prop(x, U("instrument_type"));
    var amt := Prop(x, U("amount_minor_units"));
    var d := Prop(x, U("remaining_maturity_days"));
    var e := (if ty.Some? && ty.v.JStr? && ty.v.s in TYPES then [] else [U("REFUSED_INSTRUMENT_TYPE: ") + path + U(".instrument_type must be exactly one of ") + TYPES_TEXT])
      + TokErr(x, U("issuer_token"), path) + TokErr(x, U("counterparty_token"), path) + TokErr(x, U("group_token"), path)
      + (if SafeInt(amt) && IV(amt) >= 1 then [] else [U("REFUSED_INPUT_AMOUNT: ") + path + U(".amount_minor_units must be a positive safe integer of minor units")])
      + (if SafeInt(d) && 0 <= IV(d) <= 100000 then [] else [U("REFUSED_INPUT_MATURITY: ") + path + U(".remaining_maturity_days must be an integer from 0 to 100000")])
      + BoolErr(x, U("is_saudi_govt"), path) + BoolErr(x, U("is_securitisation"), path) + BoolErr(x, U("is_hedging_derivative"), path) + BoolErr(x, U("derivative_issuer_prudential"), path);
    if e == [] && ty == Some(JStr(U("derivative"))) then
      (if !BoolV(x, U("is_hedging_derivative")) then [U("REFUSED_NON_HEDGING_DERIVATIVE: ") + path + U(" is a non-hedging derivative, which is not an eligible placement")]
       else if !BoolV(x, U("derivative_issuer_prudential")) then [U("REFUSED_DERIVATIVE_ISSUER_NOT_PRUDENTIAL: ") + path + U(" derivative issuer is not declared subject to prudential rules")]
       else [])
    else e
}

datatype H = H(ty: seq<int>, iss: seq<int>, cp: seq<int>, grp: seq<int>, amt: int, days: int, govt: bool, sec: bool)
function Str(x: Opt): seq<int> { if x.Some? && x.v.JStr? then x.v.s else [] }
function MkH(h: J): H {
  var x := Some(h);
  H(Str(Prop(x, U("instrument_type"))), Str(Prop(x, U("issuer_token"))), Str(Prop(x, U("counterparty_token"))), Str(Prop(x, U("group_token"))),
    IV(Prop(x, U("amount_minor_units"))), IV(Prop(x, U("remaining_maturity_days"))), BoolV(x, U("is_saudi_govt")), BoolV(x, U("is_securitisation")))
}
// The holdings loop: the errors of every holding, and the holdings that had none.
function VLoop(a: seq<J>, i: nat): (seq<seq<int>>, seq<H>) decreases |a| - i {
  if i >= |a| then ([], [])
  else var e := HErr(a[i], i); var r := VLoop(a, i + 1); (e + r.0, (if e == [] then [MkH(a[i])] else []) + r.1)
}

datatype V = V(errs: seq<seq<int>>, nav: int, liquid: int, decl: MInt, hs: seq<H>)
function Validate(pp: Opt): V {
  var au := Prop(pp, U("authority"));
  var ea := if Nullish(au) then [] else if !au.v.JStr? then [U("REFUSED_INPUT_TYPE: authority must be a string")]
    else if au.v.s != U("saudi_cma") then [U("AUTHORITY_NOT_PINNED: authority ") + au.v.s + U(" is not pinned; supported: saudi_cma")] else [];
  var nv := Prop(pp, U("nav_minor_units"));
  var navOk := SafeInt(nv) && IV(nv) >= 1;
  var en := if navOk then [] else [U("REFUSED_INPUT_NAV: nav_minor_units must be a positive safe integer of minor units")];
  var lq := Prop(pp, U("liquid_minor_units"));
  var el := if Nullish(lq) then [] else if !(SafeInt(lq) && IV(lq) >= 0) then [U("REFUSED_INPUT_LIQUIDITY: liquid_minor_units must be a non-negative safe integer when present")]
    else if navOk && IV(lq) > IV(nv) then [U("REFUSED_INPUT_LIQUIDITY: liquid_minor_units must not exceed nav_minor_units")] else [];
  var wl := Prop(pp, U("wal_days"));
  var ew := if Nullish(wl) || (SafeInt(wl) && 0 <= IV(wl) <= 100000) then [] else [U("REFUSED_INPUT_WAL: wal_days must be an integer from 0 to 100000 when present")];
  var ho := Prop(pp, U("holdings"));
  var hv := if ho.Some? && ho.v.JArr? && 1 <= |ho.v.a| <= 500 then VLoop(ho.v.a, 0) else ([U("REFUSED_INPUT_HOLDINGS: holdings must be an array of 1 to 500 records")], []);
  V(ea + en + el + ew + hv.0, IV(nv), if Nullish(lq) || el != [] then 0 else IV(lq), if Nullish(wl) || ew != [] then NoInt else AnInt(IV(wl)), hv.1)
}

// ---- The checks, once every input is valid ----

datatype Acc = Acc(asum: int, wsum: int, allShort: bool, bc: seq<int>, ba: seq<int>, exempt: int, deriv: int, sec: int, fund: int)
predicate Exempt(h: H) { h.govt && h.ty == U("debt_instrument") }
predicate IsFund(h: H) { h.ty == U("public_mmf_units") || h.ty == U("fixed_income_fund_units") }
// The first bucket whose range holds the maturity.
function BIdx(d: int, b: nat): nat decreases 6 - b { if b >= 6 then 6 else if BLO[b] <= d <= BHI[b] then b else BIdx(d, b + 1) }
function Step(a: Acc, h: H): Acc {
  var k := BIdx(h.days, 0);
  var b := a.(asum := a.asum + h.amt, wsum := a.wsum + h.amt * h.days, allShort := a.allShort && h.days <= 7,
    bc := if k < |a.bc| then a.bc[k := a.bc[k] + 1] else a.bc, ba := if k < |a.ba| then a.ba[k := a.ba[k] + h.amt] else a.ba);
  if Exempt(h) then b.(exempt := b.exempt + 1)
  else b.(deriv := b.deriv + (if h.ty == U("derivative") then h.amt else 0), sec := b.sec + (if h.sec then h.amt else 0), fund := b.fund + (if IsFund(h) then h.amt else 0))
}
function Fold(hs: seq<H>): Acc decreases |hs| {
  if |hs| == 0 then Acc(0, 0, true, [0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0], 0, 0, 0, 0) else Step(Fold(hs[..|hs| - 1]), hs[|hs| - 1])
}

// The issuer, counterparty and group maps: key to summed amount, in first-seen order.
function IssP(h: H): bool { !Exempt(h) && h.ty == U("debt_instrument") }
function IssK(h: H): seq<int> { h.iss }
function CpP(h: H): bool { !Exempt(h) }
function CpK(h: H): seq<int> { h.cp }
function GrpP(h: H): bool { !Exempt(h) && !IsFund(h) }
function GrpK(h: H): seq<int> { h.grp }
function MapAdd(m: seq<(seq<int>, int)>, k: seq<int>, a: int): seq<(seq<int>, int)> decreases |m| {
  if |m| == 0 then [(k, a)] else if m[0].0 == k then [(k, m[0].1 + a)] + m[1..] else [m[0]] + MapAdd(m[1..], k, a)
}
function MapFold(hs: seq<H>, p: H -> bool, key: H -> seq<int>): seq<(seq<int>, int)> decreases |hs| {
  if |hs| == 0 then [] else var m := MapFold(hs[..|hs| - 1], p, key); if p(hs[|hs| - 1]) then MapAdd(m, key(hs[|hs| - 1]), hs[|hs| - 1].amt) else m
}
// mapMax: the largest value, starting from 0.
function MapMax(m: seq<(seq<int>, int)>, best: int): int decreases |m| { if |m| == 0 then best else MapMax(m[1..], if m[0].1 > best then m[0].1 else best) }

// Round-half-even of a non-negative quotient.
function HalfEven(num: int, den: int): int {
  if den <= 0 then 0 else var q := num / den; var r := num % den; if 2 * r > den then q + 1 else if 2 * r < den then q else if q % 2 == 0 then q else q + 1
}
function FBp(s: int, nav: int): int { if nav <= 0 then 0 else (s * 10000) / nav }
function Pad(s: seq<int>, n: nat): seq<int> decreases n - |s| { if |s| >= n then s else Pad([48] + s, n) }
function Pct(bp: int): seq<int> { var a := if bp < 0 then -bp else bp; (if bp < 0 then U("-") else []) + NatText(a / 100) + U(".") + Pad(NatText(a % 100), 2) }
function Days(x: int): seq<int> { var a := if x < 0 then -x else x; (if x < 0 then U("-") else []) + NatText(a / 10000) + U(".") + Pad(NatText(a % 10000), 4) }

datatype Lim = Lim(id: seq<int>, pct: bool, used: seq<int>, cap: seq<int>, head: seq<int>, usedN: int, capN: int, headN: int, breached: bool)
datatype Rung = Rung(name: seq<int>, count: int, amount: seq<int>, pct: seq<int>)
datatype Res = Res(authority: seq<int>, nav: int, limits: seq<Lim>, overall: bool, ladder: seq<Rung>, remId: seq<int>, remText: seq<int>,
  exempt: int, byShort: bool, cwText: seq<int>, declared: bool, warnings: seq<seq<int>>)
datatype Out = Refused(errors: seq<seq<int>>, code: seq<int>, warnings: seq<seq<int>>) | Ok(r: Res)

function PLim(id: seq<int>, used: int, cap: int): Lim { Lim(id, true, Pct(used), Pct(cap), Pct(cap - used), used, cap, cap - used, used > cap) }
function UpperC(c: int): int { if 97 <= c <= 122 then c - 32 else c }
function Upper(s: seq<int>): seq<int> { seq(|s|, i requires 0 <= i < |s| => UpperC(s[i])) }
function BFlags(ls: seq<Lim>, i: nat): seq<seq<int>> decreases |ls| - i {
  if i >= |ls| then [] else (if ls[i].breached then [U("LIMIT_BREACH"), Upper(ls[i].id) + U("_BREACH")] else []) + BFlags(ls, i + 1)
}
function AnyB(ls: seq<Lim>, i: nat): bool decreases |ls| - i { i < |ls| && (ls[i].breached || AnyB(ls, i + 1)) }
function Ladder(a: Acc, nav: int, b: nat): seq<Rung> decreases 6 - b {
  if b >= 6 || b >= |a.bc| || b >= |a.ba| then [] else [Rung(BNAMES[b], a.bc[b], IntText(a.ba[b]), Pct(FBp(a.ba[b], nav)))] + Ladder(a, nav, b + 1)
}
// errors[0].split(':')[0]
function Before(s: seq<int>): seq<int> decreases |s| { if |s| == 0 || s[0] == 58 then [] else [s[0]] + Before(s[1..]) }
function Ref(errs: seq<seq<int>>): Out { var c := if |errs| > 0 then Before(errs[0]) else []; Refused(errs, c, [U("INPUT_REFUSED"), c]) }

function Lims(v: V, a: Acc, cw: int): seq<Lim> {
  var nav := v.nav;
  var wal := if v.decl.AnInt? then v.decl.n * 10000 else cw;
  var lbp := FBp(v.liquid, nav);
  [PLim(U("derivatives_5pct"), FBp(a.deriv, nav), 500), PLim(U("securitisation_10pct"), FBp(a.sec, nav), 1000),
   PLim(U("single_issuer_10pct"), FBp(MapMax(MapFold(v.hs, IssP, IssK), 0), nav), 1000),
   PLim(U("single_counterparty_25pct"), FBp(MapMax(MapFold(v.hs, CpP, CpK), 0), nav), 2500),
   PLim(U("same_group_25pct"), FBp(MapMax(MapFold(v.hs, GrpP, GrpK), 0), nav), 2500),
   PLim(U("fund_units_25pct"), FBp(a.fund, nav), 2500),
   Lim(U("wal_180_days"), false, Days(wal), Days(1800000), Days(1800000 - wal), wal, 1800000, 1800000 - wal, wal > 1800000),
   Lim(U("liquidity_10pct"), true, Pct(lbp), Pct(1000), Pct(1000 - lbp), lbp, 1000, 1000 - lbp, !(lbp >= 1000 || a.allShort))]
}
function Calc(v: V): Out {
  var a := Fold(v.hs);
  var cw := HalfEven(a.wsum * 10000, a.asum);
  var dd := if v.decl.AnInt? then v.decl.n * 10000 else 0;
  if v.decl.AnInt? && (if dd > cw then dd - cw else cw - dd) > 10000 then Ref([M_WAL_INC])
  else
    var lims := Lims(v, a, cw);
    var flags := BFlags(lims, 0) + (if a.exempt > 0 then [U("GOVERNMENT_DEBT_EXEMPT")] else []) + (if a.allShort && lims[7].usedN < 1000 then [U("LIQUIDITY_BY_SHORT_MATURITIES")] else []);
    Ok(Res(U("saudi_cma"), v.nav, lims, AnyB(lims, 0), Ladder(a, v.nav, 0), REM_ID, REM_TEXT, a.exempt, a.allShort, Days(cw), v.decl.AnInt?, flags))
}

opaque function Compute(pp: Opt): Out {
  if !(pp.Some? && pp.v.JObj?) then Ref([M_WRONG])
  else
    var hr := Find(pp.v, U("pp"), 1, 0);
    if hr.HRef? then Ref([hr.t])
    else var v := Validate(pp); if |v.errs| > 0 then Ref(v.errs) else Calc(v)
}

// ==== Specification helpers, written separately from the model's functions ====

function SL(ps: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |ps| { if |ps| == 0 then None else if ps[0].0 == k then Some(ps[0].1) else SL(ps[1..], k) }
function SK(j: J, k: seq<int>): Opt { if j.JObj? then SL(j.o, k) else None }
function SF(pp: Opt, k: seq<int>): Opt { if pp.Some? then SK(pp.v, k) else None }
predicate SObj(pp: Opt) { pp.Some? && pp.v.JObj? }
// present and not null
predicate SGiven(x: Opt) { x.Some? && x.v != JNull }
// a number with no fraction, at most 2^53 - 1 in size
predicate SInt(x: Opt) { x.Some? && x.v.JNum? && x.v.r == x.v.r.Floor as real && -9007199254740991.0 <= x.v.r <= 9007199254740991.0 }
function SI(x: Opt): int { if x.Some? && x.v.JNum? then x.v.r.Floor else 0 }
function SAbs(x: int): int { if x < 0 then -x else x }
function SDec(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else SDec(n / 10) + SDec(n % 10) }
// pctString: basis points as a percentage with two decimals; daysString: scaled days with four decimals.
opaque function SPct(x: int): seq<int> { var m := SAbs(x) % 100; (if x < 0 then [45] else []) + SDec(SAbs(x) / 100) + [46, 48 + m / 10, 48 + m % 10] }
opaque function SDays(x: int): seq<int> { var m := SAbs(x) % 10000; (if x < 0 then [45] else []) + SDec(SAbs(x) / 10000) + [46, 48 + m / 1000, 48 + m % 1000 / 100, 48 + m % 100 / 10, 48 + m % 10] }
opaque function STxt(x: int): seq<int> { if x < 0 then [45] + SDec(-x) else SDec(x) }

const STYPES: seq<seq<int>> := [U("sama_money_market_transaction"), U("debt_instrument"), U("derivative"), U("sama_regulated_deposit"), U("public_mmf_units"), U("fixed_income_fund_units")]
predicate STok(x: Opt) {
  x.Some? && x.v.JStr? && 0 < |x.v.s| <= 32 && 97 <= x.v.s[0] <= 122 && (forall c :: 0 < c < |x.v.s| ==> 97 <= x.v.s[c] <= 122 || 48 <= x.v.s[c] <= 57 || x.v.s[c] == 95)
  && x.v.s != U("constructor") && x.v.s != U("prototype") && x.v.s != U("valueof") && x.v.s != U("hasownproperty") && x.v.s != U("__proto__") && x.v.s != U("toString")
}
predicate SBoolBad(j: J, k: seq<int>) { SGiven(SK(j, k)) && !SK(j, k).v.JBool? }
function STokE(j: J, k: seq<int>, p: seq<int>): seq<seq<int>> { if STok(SK(j, k)) then [] else [U("REFUSED_IDENTIFIER_LIKE_TOKEN: ") + p + U(".") + k + U(" must be an opaque lowercase token (letters, digits, underscore; 1 to 32 characters) and not a prototype name")] }
function SBoolE(j: J, k: seq<int>, p: seq<int>): seq<seq<int>> { if SBoolBad(j, k) then [U("REFUSED_INPUT_TYPE: ") + p + U(".") + k + U(" must be a boolean when present")] else [] }
// The refusals of holding i, in the kernel's order.
function SHE(j: J, i: nat): seq<seq<int>> {
  var p := U("holdings[") + SDec(i) + U("]");
  if !j.JObj? then [U("REFUSED_INPUT_TYPE: ") + p + U(" must be an object")]
  else
    var t := SK(j, U("instrument_type"));
    var am := SK(j, U("amount_minor_units"));
    var dm := SK(j, U("remaining_maturity_days"));
    var base := (if t.Some? && t.v.JStr? && t.v.s in STYPES then [] else [U("REFUSED_INSTRUMENT_TYPE: ") + p + U(".instrument_type must be exactly one of ") + U("sama_money_market_transaction, debt_instrument, derivative, sama_regulated_deposit, public_mmf_units, fixed_income_fund_units")])
      + STokE(j, U("issuer_token"), p) + STokE(j, U("counterparty_token"), p) + STokE(j, U("group_token"), p)
      + (if SInt(am) && SI(am) > 0 then [] else [U("REFUSED_INPUT_AMOUNT: ") + p + U(".amount_minor_units must be a positive safe integer of minor units")])
      + (if SInt(dm) && 0 <= SI(dm) && SI(dm) <= 100000 then [] else [U("REFUSED_INPUT_MATURITY: ") + p + U(".remaining_maturity_days must be an integer from 0 to 100000")])
      + SBoolE(j, U("is_saudi_govt"), p) + SBoolE(j, U("is_securitisation"), p) + SBoolE(j, U("is_hedging_derivative"), p) + SBoolE(j, U("derivative_issuer_prudential"), p);
    base + (if base != [] || t != Some(JStr(U("derivative"))) then []
      else if SK(j, U("is_hedging_derivative")) != Some(JBool(true)) then [U("REFUSED_NON_HEDGING_DERIVATIVE: ") + p + U(" is a non-hedging derivative, which is not an eligible placement")]
      else if SK(j, U("derivative_issuer_prudential")) != Some(JBool(true)) then [U("REFUSED_DERIVATIVE_ISSUER_NOT_PRUDENTIAL: ") + p + U(" derivative issuer is not declared subject to prudential rules")]
      else [])
}
function SHEs(a: seq<J>, i: nat): seq<seq<int>> decreases |a| - i { if i >= |a| then [] else SHE(a[i], i) + SHEs(a, i + 1) }
predicate SNavOk(pp: Opt) { SInt(SF(pp, U("nav_minor_units"))) && SI(SF(pp, U("nav_minor_units"))) > 0 }
function SNav(pp: Opt): int { SI(SF(pp, U("nav_minor_units"))) }
function SHA(pp: Opt): seq<J> { var h := SF(pp, U("holdings")); if h.Some? && h.v.JArr? then h.v.a else [] }
// Every refusal of validate(), in order.
opaque function SErrs(pp: Opt): seq<seq<int>> {
  var au := SF(pp, U("authority"));
  var lq := SF(pp, U("liquid_minor_units"));
  var wl := SF(pp, U("wal_days"));
  var ho := SF(pp, U("holdings"));
  (if !SGiven(au) then [] else if !au.v.JStr? then [U("REFUSED_INPUT_TYPE: authority must be a string")] else if au.v.s == U("saudi_cma") then [] else [U("AUTHORITY_NOT_PINNED: authority ") + au.v.s + U(" is not pinned; supported: saudi_cma")])
  + (if SNavOk(pp) then [] else [U("REFUSED_INPUT_NAV: nav_minor_units must be a positive safe integer of minor units")])
  + (if !SGiven(lq) then [] else if !SInt(lq) || SI(lq) < 0 then [U("REFUSED_INPUT_LIQUIDITY: liquid_minor_units must be a non-negative safe integer when present")] else if SNavOk(pp) && SI(lq) > SNav(pp) then [U("REFUSED_INPUT_LIQUIDITY: liquid_minor_units must not exceed nav_minor_units")] else [])
  + (if SGiven(wl) && !(SInt(wl) && 0 <= SI(wl) && SI(wl) <= 100000) then [U("REFUSED_INPUT_WAL: wal_days must be an integer from 0 to 100000 when present")] else [])
  + (if ho.Some? && ho.v.JArr? && 0 < |ho.v.a| && |ho.v.a| <= 500 then SHEs(ho.v.a, 0) else [U("REFUSED_INPUT_HOLDINGS: holdings must be an array of 1 to 500 records")])
}

// The holdings as read from the input.
function SStr(x: Opt): seq<int> { if x.Some? && x.v.JStr? then x.v.s else [] }
function SMk(j: J): H {
  H(SStr(SK(j, U("instrument_type"))), SStr(SK(j, U("issuer_token"))), SStr(SK(j, U("counterparty_token"))), SStr(SK(j, U("group_token"))),
    SI(SK(j, U("amount_minor_units"))), SI(SK(j, U("remaining_maturity_days"))), SK(j, U("is_saudi_govt")) == Some(JBool(true)), SK(j, U("is_securitisation")) == Some(JBool(true)))
}
opaque function SHolds(pp: Opt): seq<H> { seq(|SHA(pp)|, i requires 0 <= i < |SHA(pp)| => SMk(SHA(pp)[i])) }

predicate SEx(h: H) { h.ty == U("debt_instrument") && h.govt }
predicate SFundT(t: seq<int>) { t == U("public_mmf_units") || t == U("fixed_income_fund_units") }
function SPDer(h: H): bool { h.ty == U("derivative") }
function SPSec(h: H): bool { h.sec && !SEx(h) }
function SPFund(h: H): bool { SFundT(h.ty) }
function SPIss(h: H): bool { h.ty == U("debt_instrument") && !h.govt }
function SPCp(h: H): bool { !SEx(h) }
function SPGrp(h: H): bool { !SEx(h) && !SFundT(h.ty) }
function SKIss(h: H): seq<int> { h.iss }
function SKCp(h: H): seq<int> { h.cp }
function SKGrp(h: H): seq<int> { h.grp }
opaque function SSumP(hs: seq<H>, p: H -> bool): int decreases |hs| { if |hs| == 0 then 0 else SSumP(hs[..|hs| - 1], p) + (if p(hs[|hs| - 1]) then hs[|hs| - 1].amt else 0) }
opaque function SCnt(hs: seq<H>): int decreases |hs| { if |hs| == 0 then 0 else SCnt(hs[..|hs| - 1]) + (if SEx(hs[|hs| - 1]) then 1 else 0) }
function SA(hs: seq<H>): int decreases |hs| { if |hs| == 0 then 0 else SA(hs[..|hs| - 1]) + hs[|hs| - 1].amt }
function SW(hs: seq<H>): int decreases |hs| { if |hs| == 0 then 0 else SW(hs[..|hs| - 1]) + hs[|hs| - 1].amt * hs[|hs| - 1].days }
opaque function SBC(hs: seq<H>, lo: int, hi: int): int decreases |hs| { if |hs| == 0 then 0 else SBC(hs[..|hs| - 1], lo, hi) + (if lo <= hs[|hs| - 1].days <= hi then 1 else 0) }
opaque function SBS(hs: seq<H>, lo: int, hi: int): int decreases |hs| { if |hs| == 0 then 0 else SBS(hs[..|hs| - 1], lo, hi) + (if lo <= hs[|hs| - 1].days <= hi then hs[|hs| - 1].amt else 0) }
// The amount summed over every holding with p and key k.
function SKSum(hs: seq<H>, p: H -> bool, key: H -> seq<int>, k: seq<int>): int decreases |hs| {
  if |hs| == 0 then 0 else SKSum(hs[..|hs| - 1], p, key, k) + (if p(hs[|hs| - 1]) && key(hs[|hs| - 1]) == k then hs[|hs| - 1].amt else 0)
}
// The largest such sum over the keys of the holdings in hs, or 0.
opaque function SKMax(hs: seq<H>, all: seq<H>, p: H -> bool, key: H -> seq<int>): int decreases |hs| {
  if |hs| == 0 then 0 else var m := SKMax(hs[..|hs| - 1], all, p, key); var x := if p(hs[|hs| - 1]) then SKSum(all, p, key, key(hs[|hs| - 1])) else 0; if x > m then x else m
}
// Round half to even of n / d, from the half-up rounding floor((2n + d) / 2d).
function SRHE(n: int, d: int): int { if d <= 0 then 0 else var f := (2 * n + d) / (2 * d); if (2 * n + d) % (2 * d) == 0 && f % 2 == 1 then f - 1 else f }
opaque function SCW(pp: Opt): int { SRHE(10000 * SW(SHolds(pp)), SA(SHolds(pp))) }
function SFl(x: int, n: int): int { if n > 0 then x * 10000 / n else 0 }
opaque function SPLim(id: seq<int>, used: int, cap: int): Lim { Lim(id, true, SPct(used), SPct(cap), SPct(cap - used), used, cap, cap - used, cap < used) }
opaque function SLiq(pp: Opt): int { if SGiven(SF(pp, U("liquid_minor_units"))) then SI(SF(pp, U("liquid_minor_units"))) else 0 }
opaque predicate SWalBad(pp: Opt) { SGiven(SF(pp, U("wal_days"))) && SAbs(10000 * SI(SF(pp, U("wal_days"))) - SCW(pp)) > 10000 }
opaque function SWal(pp: Opt): int { if SGiven(SF(pp, U("wal_days"))) then 10000 * SI(SF(pp, U("wal_days"))) else SCW(pp) }
opaque predicate SAllShort(hs: seq<H>) { forall i :: 0 <= i < |hs| ==> hs[i].days <= 7 }
const SLO: seq<int> := [0, 8, 31, 91, 181, 366]
const SHI: seq<int> := [7, 30, 90, 180, 365, 100001]
const SBN: seq<seq<int>> := [U("0-7"), U("8-30"), U("31-90"), U("91-180"), U("181-365"), U("366+")]
const SUP: seq<seq<int>> := [U("DERIVATIVES_5PCT_BREACH"), U("SECURITISATION_10PCT_BREACH"), U("SINGLE_ISSUER_10PCT_BREACH"), U("SINGLE_COUNTERPARTY_25PCT_BREACH"), U("SAME_GROUP_25PCT_BREACH"), U("FUND_UNITS_25PCT_BREACH"), U("WAL_180_DAYS_BREACH"), U("LIQUIDITY_10PCT_BREACH")]
// The two flags of each breached limit, in limit order.
opaque function SBF(ls: seq<Lim>, k: nat): seq<seq<int>> decreases 8 - k { if k >= 8 || k >= |ls| then [] else (if ls[k].breached then [U("LIMIT_BREACH"), SUP[k]] else []) + SBF(ls, k + 1) }

// ==== Lemmas: the model meets the specification ====

lemma LookEq(ps: seq<(seq<int>, J)>, k: seq<int>) ensures SL(ps, k) == Lookup(ps, k) decreases |ps| { if |ps| > 0 { LookEq(ps[1..], k); } }
lemma JB()
  ensures forall j: J, k: seq<int> :: SK(j, k) == Prop(Some(j), k)
  ensures forall x: Opt, k: seq<int> :: SF(x, k) == Prop(x, k)
  ensures forall x: Opt :: (SGiven(x) <==> !Nullish(x)) && (SInt(x) <==> SafeInt(x)) && (SafeInt(x) ==> IV(x) == SI(x))
{
  forall j: J, k: seq<int> ensures SK(j, k) == Prop(Some(j), k) { if j.JObj? { LookEq(j.o, k); } }
  forall x: Opt, k: seq<int> ensures SF(x, k) == Prop(x, k) { if x.Some? && x.v.JObj? { LookEq(x.v.o, k); } }
}

// ---- Text ----
lemma DecEq(n: nat) ensures NatText(n) == SDec(n) decreases n { if n >= 10 { DecEq(n / 10); } }
lemma Pad2(m: nat) requires m < 100 ensures Pad(NatText(m), 2) == [48 + m / 10, 48 + m % 10] {
  if m < 10 { assert NatText(m) == [48 + m]; assert Pad([48 + m], 2) == Pad([48, 48 + m], 2); }
  else { assert NatText(m) == NatText(m / 10) + [48 + m % 10]; assert NatText(m / 10) == [48 + m / 10]; }
}
lemma PadStep(s: seq<int>, n: nat) requires |s| < n ensures Pad(s, n) == Pad([48] + s, n) { }
lemma Pad4(m: nat) requires m < 10000 ensures Pad(NatText(m), 4) == [48 + m / 1000, 48 + m % 1000 / 100, 48 + m % 100 / 10, 48 + m % 10] {
  var d0, d1, d2, d3 := 48 + m / 1000, 48 + m % 1000 / 100, 48 + m % 100 / 10, 48 + m % 10;
  if m < 10 {
    assert NatText(m) == [d3];
    PadStep([d3], 4); assert [48] + [d3] == [48, d3];
    PadStep([48, d3], 4); assert [48] + [48, d3] == [48, 48, d3];
    PadStep([48, 48, d3], 4); assert [48] + [48, 48, d3] == [48, 48, 48, d3];
  } else if m < 100 {
    assert NatText(m) == NatText(m / 10) + [d3]; assert NatText(m / 10) == [d2]; assert NatText(m) == [d2, d3];
    PadStep([d2, d3], 4); assert [48] + [d2, d3] == [48, d2, d3];
    PadStep([48, d2, d3], 4); assert [48] + [48, d2, d3] == [48, 48, d2, d3];
  } else if m < 1000 {
    assert NatText(m) == NatText(m / 10) + [d3]; assert NatText(m / 10) == NatText(m / 100) + [d2]; assert NatText(m / 100) == [d1]; assert NatText(m) == [d1, d2, d3];
    PadStep([d1, d2, d3], 4); assert [48] + [d1, d2, d3] == [48, d1, d2, d3];
  } else {
    assert NatText(m) == NatText(m / 10) + [d3]; assert NatText(m / 10) == NatText(m / 100) + [d2];
    assert NatText(m / 100) == NatText(m / 1000) + [d1]; assert NatText(m / 1000) == [d0]; assert NatText(m) == [d0, d1, d2, d3];
  }
}
lemma PctEq(x: int) ensures Pct(x) == SPct(x) { reveal SPct(); DecEq(SAbs(x) / 100); Pad2(SAbs(x) % 100); assert U("-") == [45]; }
lemma DaysEq(x: int) ensures Days(x) == SDays(x) { reveal SDays(); DecEq(SAbs(x) / 10000); Pad4(SAbs(x) % 10000); assert U("-") == [45]; }
lemma TxtEq(x: int) ensures IntText(x) == STxt(x) { reveal STxt(); DecEq(SAbs(x)); assert U("-") == [45]; }

// ---- Validation ----
lemma TokL(s: seq<int>, i: nat) ensures TokTail(s, i) <==> forall c :: i <= c < |s| ==> 97 <= s[c] <= 122 || 48 <= s[c] <= 57 || s[c] == 95 decreases |s| - i { if i < |s| { TokL(s, i + 1); } }
lemma HEq(h: J, i: nat) ensures HErr(h, i) == SHE(h, i) {
  JB(); DecEq(i);
  forall k: seq<int> ensures TokOk(Prop(Some(h), k)) <==> STok(SK(h, k)) { var t := Prop(Some(h), k); if t.Some? && t.v.JStr? { TokL(t.v.s, 1); } }
}
lemma HValid(h: J, i: nat) requires HErr(h, i) == [] ensures MkH(h) == SMk(h) && SMk(h).amt >= 1 && 0 <= SMk(h).days <= 100000 { JB(); }
lemma VLoopL(a: seq<J>, i: nat)
  requires i <= |a|
  ensures VLoop(a, i).0 == SHEs(a, i)
  ensures VLoop(a, i).0 == [] ==> |VLoop(a, i).1| == |a| - i && forall k :: i <= k < |a| ==> VLoop(a, i).1[k - i] == SMk(a[k]) && SMk(a[k]).amt >= 1 && 0 <= SMk(a[k]).days <= 100000
  decreases |a| - i
{
  if i < |a| {
    VLoopL(a, i + 1); HEq(a[i], i);
    if VLoop(a, i).0 == [] {
      HValid(a[i], i);
      var r := VLoop(a, i + 1);
      assert VLoop(a, i).1 == [MkH(a[i])] + r.1;
      forall k | i <= k < |a| ensures VLoop(a, i).1[k - i] == SMk(a[k]) && SMk(a[k]).amt >= 1 && 0 <= SMk(a[k]).days <= 100000 {
        if k > i { assert VLoop(a, i).1[k - i] == r.1[k - (i + 1)]; }
      }
    }
  }
}
lemma ErrL(pp: Opt) requires SObj(pp) ensures Validate(pp).errs == SErrs(pp) { reveal SErrs();
  JB(); var ho := Prop(pp, U("holdings")); if ho.Some? && ho.v.JArr? { VLoopL(ho.v.a, 0); }
}
lemma AccL(pp: Opt)
  requires SObj(pp) && SErrs(pp) == []
  ensures var v := Validate(pp); v.errs == [] && v.hs == SHolds(pp) && v.nav == SNav(pp) && v.nav >= 1 && v.liquid == SLiq(pp) && v.decl == (if SGiven(SF(pp, U("wal_days"))) then AnInt(SI(SF(pp, U("wal_days")))) else NoInt)
  ensures |SHolds(pp)| >= 1 && forall i :: 0 <= i < |SHolds(pp)| ==> SHolds(pp)[i].amt >= 1 && 0 <= SHolds(pp)[i].days <= 100000
{ reveal SErrs(), SHolds(), SLiq();
  JB(); ErrL(pp);
  var ho := Prop(pp, U("holdings"));
  assert ho.Some? && ho.v.JArr? && 1 <= |ho.v.a| <= 500;
  VLoopL(ho.v.a, 0);
  assert SHA(pp) == ho.v.a;
  assert Validate(pp).hs == VLoop(ho.v.a, 0).1;
  assert forall k :: 0 <= k < |SHolds(pp)| ==> SHolds(pp)[k] == SMk(ho.v.a[k]);
}

// ---- The single pass over the holdings ----
lemma BIdxL(d: int) requires 0 <= d <= 100000 ensures BIdx(d, 0) < 6 && forall b :: 0 <= b < 6 ==> (BIdx(d, 0) == b <==> SLO[b] <= d <= SHI[b]) {
  if d <= 7 { assert BIdx(d, 0) == 0; } else if d <= 30 { assert BIdx(d, 1) == 1; } else if d <= 90 { assert BIdx(d, 2) == 2; }
  else if d <= 180 { assert BIdx(d, 3) == 3; } else if d <= 365 { assert BIdx(d, 4) == 4; } else { assert BIdx(d, 5) == 5; }
}
lemma FoldL(hs: seq<H>)
  requires forall i :: 0 <= i < |hs| ==> 0 <= hs[i].days <= 100000
  ensures var a := Fold(hs); a.asum == SA(hs) && a.wsum == SW(hs) && (a.allShort <==> SAllShort(hs)) && a.exempt == SCnt(hs)
  ensures var a := Fold(hs); a.deriv == SSumP(hs, SPDer) && a.sec == SSumP(hs, SPSec) && a.fund == SSumP(hs, SPFund)
  ensures var a := Fold(hs); |a.bc| == 6 && |a.ba| == 6 && forall b :: 0 <= b < 6 ==> a.bc[b] == SBC(hs, SLO[b], SHI[b]) && a.ba[b] == SBS(hs, SLO[b], SHI[b])
  decreases |hs|
{ reveal SSumP(), SCnt(), SBC(), SBS(), SAllShort();
  if |hs| > 0 {
    var p := hs[..|hs| - 1]; var h := hs[|hs| - 1];
    assert forall i :: 0 <= i < |p| ==> p[i] == hs[i];
    FoldL(p); BIdxL(h.days);
    assert SAllShort(hs) <==> SAllShort(p) && h.days <= 7;
  }
}

// ---- The issuer, counterparty and group maps ----
function MGet(m: seq<(seq<int>, int)>, k: seq<int>): int decreases |m| { if |m| == 0 then 0 else if m[0].0 == k then m[0].1 else MGet(m[1..], k) }
predicate Distinct(m: seq<(seq<int>, int)>) { forall i, j :: 0 <= i < j < |m| ==> m[i].0 != m[j].0 }
lemma MapAddL(m: seq<(seq<int>, int)>, k: seq<int>, a: int)
  requires Distinct(m)
  ensures Distinct(MapAdd(m, k, a)) && forall k2 :: MGet(MapAdd(m, k, a), k2) == MGet(m, k2) + (if k2 == k then a else 0)
  ensures forall i :: 0 <= i < |MapAdd(m, k, a)| ==> MapAdd(m, k, a)[i].0 == k || exists j :: 0 <= j < |m| && m[j].0 == MapAdd(m, k, a)[i].0
  ensures forall j :: 0 <= j < |m| ==> exists i :: 0 <= i < |MapAdd(m, k, a)| && MapAdd(m, k, a)[i].0 == m[j].0
  decreases |m|
{
  if |m| > 0 && m[0].0 != k {
    MapAddL(m[1..], k, a);
    var t := MapAdd(m[1..], k, a);
    assert MapAdd(m, k, a) == [m[0]] + t;
    forall i, j | 0 <= i < j < |[m[0]] + t| ensures ([m[0]] + t)[i].0 != ([m[0]] + t)[j].0 {
      if i == 0 { var jj := j - 1; if t[jj].0 != k { var q :| 0 <= q < |m[1..]| && m[1..][q].0 == t[jj].0; assert m[q + 1].0 == t[jj].0; } }
    }
    forall i | 0 <= i < |MapAdd(m, k, a)| && MapAdd(m, k, a)[i].0 != k ensures exists j :: 0 <= j < |m| && m[j].0 == MapAdd(m, k, a)[i].0 {
      if i > 0 { var q :| 0 <= q < |m[1..]| && m[1..][q].0 == t[i - 1].0; assert m[q + 1].0 == MapAdd(m, k, a)[i].0; }
    }
    forall j | 0 <= j < |m| ensures exists i :: 0 <= i < |MapAdd(m, k, a)| && MapAdd(m, k, a)[i].0 == m[j].0 {
      if j > 0 { assert m[1..][j - 1] == m[j]; var q :| 0 <= q < |t| && t[q].0 == m[j].0; assert MapAdd(m, k, a)[q + 1].0 == m[j].0; } else { assert MapAdd(m, k, a)[0].0 == m[0].0; }
    }
  } else if |m| > 0 {
    forall k2 ensures MGet(MapAdd(m, k, a), k2) == MGet(m, k2) + (if k2 == k then a else 0) { }
    assert forall j :: 0 <= j < |m| ==> MapAdd(m, k, a)[j].0 == m[j].0;
  }
}
lemma MGetL(m: seq<(seq<int>, int)>)
  ensures forall k :: MGet(m, k) == 0 || exists i :: 0 <= i < |m| && m[i].0 == k && m[i].1 == MGet(m, k)
  ensures Distinct(m) ==> forall i :: 0 <= i < |m| ==> MGet(m, m[i].0) == m[i].1
  decreases |m|
{
  if |m| > 0 {
    MGetL(m[1..]);
    forall k | MGet(m, k) != 0 ensures exists i :: 0 <= i < |m| && m[i].0 == k && m[i].1 == MGet(m, k) {
      if m[0].0 != k { assert MGet(m, k) == MGet(m[1..], k); var q :| 0 <= q < |m[1..]| && m[1..][q].0 == k && m[1..][q].1 == MGet(m[1..], k); assert m[q + 1].0 == k; }
    }
    if Distinct(m) { assert Distinct(m[1..]); forall i | 0 < i < |m| ensures MGet(m, m[i].0) == m[i].1 { assert m[1..][i - 1] == m[i]; } }
  }
}
lemma MapFoldL(hs: seq<H>, p: H -> bool, key: H -> seq<int>, sp: H -> bool, skey: H -> seq<int>)
  requires forall h :: p(h) == sp(h) && key(h) == skey(h)
  ensures var m := MapFold(hs, p, key); Distinct(m) && (forall k :: MGet(m, k) == SKSum(hs, sp, skey, k))
  ensures var m := MapFold(hs, p, key); forall i :: 0 <= i < |m| ==> exists j :: 0 <= j < |hs| && sp(hs[j]) && skey(hs[j]) == m[i].0
  decreases |hs|
{
  if |hs| > 0 {
    var q := hs[..|hs| - 1]; var h := hs[|hs| - 1];
    var m := MapFold(q, p, key);
    MapFoldL(q, p, key, sp, skey);
    assert forall i :: 0 <= i < |m| ==> exists j :: 0 <= j < |q| && sp(q[j]) && skey(q[j]) == m[i].0;
    assert forall j :: 0 <= j < |q| ==> q[j] == hs[j];
    if p(h) {
      MapAddL(m, key(h), h.amt);
      var m2 := MapAdd(m, key(h), h.amt);
      forall i | 0 <= i < |m2| ensures exists j :: 0 <= j < |hs| && sp(hs[j]) && skey(hs[j]) == m2[i].0 {
        if m2[i].0 == key(h) { assert sp(hs[|hs| - 1]) && skey(hs[|hs| - 1]) == m2[i].0; }
        else { var jj :| 0 <= jj < |m| && m[jj].0 == m2[i].0; var j2 :| 0 <= j2 < |q| && sp(q[j2]) && skey(q[j2]) == m[jj].0; assert hs[j2] == q[j2]; }
      }
    } else {
      assert MapFold(hs, p, key) == m;
      forall i | 0 <= i < |m| ensures exists j :: 0 <= j < |hs| && sp(hs[j]) && skey(hs[j]) == m[i].0 {
        assert exists j :: 0 <= j < |q| && sp(q[j]) && skey(q[j]) == m[i].0;
        var j2 :| 0 <= j2 < |q| && sp(q[j2]) && skey(q[j2]) == m[i].0; assert hs[j2] == q[j2];
      }
    }
  }
}
lemma MapMaxL(m: seq<(seq<int>, int)>, best: int)
  ensures MapMax(m, best) >= best && (forall i :: 0 <= i < |m| ==> m[i].1 <= MapMax(m, best)) && (MapMax(m, best) == best || exists i :: 0 <= i < |m| && m[i].1 == MapMax(m, best))
  decreases |m|
{
  if |m| > 0 {
    var b2 := if m[0].1 > best then m[0].1 else best;
    MapMaxL(m[1..], b2);
    forall i | 0 < i < |m| ensures m[i].1 <= MapMax(m, best) { assert m[1..][i - 1] == m[i]; }
    if MapMax(m, best) != best && MapMax(m, best) != m[0].1 {
      var q :| 0 <= q < |m[1..]| && m[1..][q].1 == MapMax(m[1..], b2); assert m[q + 1].1 == MapMax(m, best);
    }
  }
}
lemma SKSumL(hs: seq<H>, p: H -> bool, key: H -> seq<int>)
  requires forall i :: 0 <= i < |hs| ==> hs[i].amt >= 1
  ensures forall k :: SKSum(hs, p, key, k) >= 0
  ensures forall j :: 0 <= j < |hs| && p(hs[j]) ==> SKSum(hs, p, key, key(hs[j])) >= 1
  decreases |hs|
{
  if |hs| > 0 {
    var q := hs[..|hs| - 1]; SKSumL(q, p, key);
    assert forall j :: 0 <= j < |q| ==> q[j] == hs[j];
    forall j | 0 <= j < |hs| - 1 && p(hs[j]) ensures SKSum(hs, p, key, key(hs[j])) >= 1 { assert SKSum(q, p, key, key(q[j])) >= 1; }
  }
}
lemma SKMaxL(hs: seq<H>, all: seq<H>, p: H -> bool, key: H -> seq<int>)
  ensures SKMax(hs, all, p, key) >= 0 && forall j :: 0 <= j < |hs| && p(hs[j]) ==> SKSum(all, p, key, key(hs[j])) <= SKMax(hs, all, p, key)
  ensures SKMax(hs, all, p, key) == 0 || exists j :: 0 <= j < |hs| && p(hs[j]) && SKMax(hs, all, p, key) == SKSum(all, p, key, key(hs[j]))
  decreases |hs|
{ reveal SKMax();
  if |hs| > 0 {
    var q := hs[..|hs| - 1]; SKMaxL(q, all, p, key);
    assert forall j :: 0 <= j < |q| ==> q[j] == hs[j];
    if SKMax(hs, all, p, key) != 0 && SKMax(hs, all, p, key) == SKMax(q, all, p, key) {
      var j :| 0 <= j < |q| && p(q[j]) && SKMax(q, all, p, key) == SKSum(all, p, key, key(q[j])); assert hs[j] == q[j];
    }
  }
}
lemma MaxEq(hs: seq<H>, p: H -> bool, key: H -> seq<int>, sp: H -> bool, skey: H -> seq<int>)
  requires forall h :: p(h) == sp(h) && key(h) == skey(h)
  requires forall i :: 0 <= i < |hs| ==> hs[i].amt >= 1
  ensures MapMax(MapFold(hs, p, key), 0) == SKMax(hs, hs, sp, skey)
{
  var m := MapFold(hs, p, key);
  MapFoldL(hs, p, key, sp, skey); MapMaxL(m, 0); MGetL(m); SKMaxL(hs, hs, sp, skey); SKSumL(hs, sp, skey);
  var r1 := MapMax(m, 0); var r2 := SKMax(hs, hs, sp, skey);
  if r1 != 0 { var i :| 0 <= i < |m| && m[i].1 == r1; var j :| 0 <= j < |hs| && sp(hs[j]) && skey(hs[j]) == m[i].0; assert r1 == SKSum(hs, sp, skey, skey(hs[j])); }
  if r2 != 0 { var j :| 0 <= j < |hs| && sp(hs[j]) && r2 == SKSum(hs, sp, skey, skey(hs[j])); assert MGet(m, skey(hs[j])) == r2; }
}

// ---- Rounding the weighted maturity ----
lemma MulMono(y: int, a: int, b: int) requires y > 0 && a >= b ensures y * a >= y * b { }
lemma DivBy(x: int, y: int, z: int) requires y > 0 && y * z <= x < y * z + y ensures x / y == z && x % y == x - y * z {
  var q := x / y; var r := x % y;
  assert x == y * q + r && 0 <= r < y;
  if q > z { MulMono(y, q - z, 1); assert y * q == y * z + y * (q - z); assert false; }
  if q < z { MulMono(y, z - q, 1); assert y * z == y * q + y * (z - q); assert false; }
}
lemma HEL(n: int, d: int) requires n >= 0 && d > 0 ensures HalfEven(n, d) == SRHE(n, d) {
  var q := n / d; var r := n % d;
  assert n == d * q + r && 0 <= r < d;
  var t := 2 * n + d;
  assert t == (2 * d) * q + (2 * r + d);
  if 2 * r < d { DivBy(t, 2 * d, q); } else { assert t == (2 * d) * (q + 1) + (2 * r - d); DivBy(t, 2 * d, q + 1); }
}

// ---- The limits, flags and ladder ----
lemma AnyL(ls: seq<Lim>, i: nat) ensures AnyB(ls, i) <==> exists k :: i <= k < |ls| && ls[k].breached decreases |ls| - i { if i < |ls| { AnyL(ls, i + 1); } }
lemma UpL()
  ensures Upper(U("derivatives_5pct")) + U("_BREACH") == SUP[0] && Upper(U("securitisation_10pct")) + U("_BREACH") == SUP[1] && Upper(U("single_issuer_10pct")) + U("_BREACH") == SUP[2] && Upper(U("single_counterparty_25pct")) + U("_BREACH") == SUP[3]
  ensures Upper(U("same_group_25pct")) + U("_BREACH") == SUP[4] && Upper(U("fund_units_25pct")) + U("_BREACH") == SUP[5] && Upper(U("wal_180_days")) + U("_BREACH") == SUP[6] && Upper(U("liquidity_10pct")) + U("_BREACH") == SUP[7]
{ }
lemma FlagL(ls: seq<Lim>)
  requires |ls| == 8 && ls[0].id == U("derivatives_5pct") && ls[1].id == U("securitisation_10pct") && ls[2].id == U("single_issuer_10pct") && ls[3].id == U("single_counterparty_25pct")
  requires ls[4].id == U("same_group_25pct") && ls[5].id == U("fund_units_25pct") && ls[6].id == U("wal_180_days") && ls[7].id == U("liquidity_10pct")
  ensures BFlags(ls, 0) == SBF(ls, 0)
{ reveal SBF();
  UpL();
  assert BFlags(ls, 8) == [] == SBF(ls, 8);
  assert BFlags(ls, 7) == SBF(ls, 7); assert BFlags(ls, 6) == SBF(ls, 6); assert BFlags(ls, 5) == SBF(ls, 5); assert BFlags(ls, 4) == SBF(ls, 4);
  assert BFlags(ls, 3) == SBF(ls, 3); assert BFlags(ls, 2) == SBF(ls, 2); assert BFlags(ls, 1) == SBF(ls, 1);
}
lemma LadL(a: Acc, nav: int, i: nat)
  requires |a.bc| == 6 && |a.ba| == 6 && i <= 6
  ensures |Ladder(a, nav, i)| == 6 - i && forall b :: i <= b < 6 ==> Ladder(a, nav, i)[b - i] == Rung(BNAMES[b], a.bc[b], IntText(a.ba[b]), Pct(FBp(a.ba[b], nav)))
  decreases 6 - i
{ if i < 6 { LadL(a, nav, i + 1); } }

predicate VOk(v: V) { v.nav >= 1 && |v.hs| >= 1 && forall i :: 0 <= i < |v.hs| ==> v.hs[i].amt >= 1 && 0 <= v.hs[i].days <= 100000 }
lemma AccFacts(v: V) requires VOk(v)
  ensures var a := Fold(v.hs); a.asum == SA(v.hs) && a.wsum == SW(v.hs) && (a.allShort <==> SAllShort(v.hs)) && a.exempt == SCnt(v.hs) && a.deriv == SSumP(v.hs, SPDer) && a.sec == SSumP(v.hs, SPSec) && a.fund == SSumP(v.hs, SPFund)
  ensures var a := Fold(v.hs); |a.bc| == 6 && |a.ba| == 6 && (forall b :: 0 <= b < 6 ==> a.bc[b] == SBC(v.hs, SLO[b], SHI[b]) && a.ba[b] == SBS(v.hs, SLO[b], SHI[b])) && a.asum >= 1 && a.wsum >= 0
  ensures var a := Fold(v.hs); HalfEven(a.wsum * 10000, a.asum) == SRHE(10000 * SW(v.hs), SA(v.hs))
{
  var a := Fold(v.hs);
  FoldL(v.hs); SAPos(v.hs); SWPos(v.hs);
  HEL(a.wsum * 10000, a.asum);
}
lemma CalcA(v: V) requires VOk(v)
  ensures var cw := SRHE(10000 * SW(v.hs), SA(v.hs)); (Calc(v).Ok? <==> !(v.decl.AnInt? && SAbs(10000 * v.decl.n - cw) > 10000)) && (Calc(v).Refused? ==> Calc(v) == Ref([M_WAL_INC]))
  ensures Calc(v).Ok? ==> var a := Fold(v.hs); Calc(v).r.limits == Lims(v, a, SRHE(10000 * SW(v.hs), SA(v.hs)))
{ AccFacts(v); }
lemma LimsA(v: V) requires VOk(v)
  ensures var a := Fold(v.hs); var r := Lims(v, a, SRHE(10000 * SW(v.hs), SA(v.hs))); var hs := v.hs; var nav := v.nav; |r| == 8 && r[0] == SPLim(U("derivatives_5pct"), SFl(SSumP(hs, SPDer), nav), 500) && r[1] == SPLim(U("securitisation_10pct"), SFl(SSumP(hs, SPSec), nav), 1000) && r[2] == SPLim(U("single_issuer_10pct"), SFl(SKMax(hs, hs, SPIss, SKIss), nav), 1000) && r[3] == SPLim(U("single_counterparty_25pct"), SFl(SKMax(hs, hs, SPCp, SKCp), nav), 2500) && r[4] == SPLim(U("same_group_25pct"), SFl(SKMax(hs, hs, SPGrp, SKGrp), nav), 2500) && r[5] == SPLim(U("fund_units_25pct"), SFl(SSumP(hs, SPFund), nav), 2500)
{ reveal SPLim();
  AccFacts(v);
  forall h: H ensures IssP(h) == SPIss(h) && CpP(h) == SPCp(h) && GrpP(h) == SPGrp(h) && IssK(h) == SKIss(h) && CpK(h) == SKCp(h) && GrpK(h) == SKGrp(h) { }
  MaxEq(v.hs, IssP, IssK, SPIss, SKIss); MaxEq(v.hs, CpP, CpK, SPCp, SKCp); MaxEq(v.hs, GrpP, GrpK, SPGrp, SKGrp);
  forall x: int ensures Pct(x) == SPct(x) { PctEq(x); }
}
lemma LimsB(v: V) requires VOk(v)
  ensures var a := Fold(v.hs); var r := Lims(v, a, SRHE(10000 * SW(v.hs), SA(v.hs))); var cw := SRHE(10000 * SW(v.hs), SA(v.hs)); var w := if v.decl.AnInt? then 10000 * v.decl.n else cw; var l := SFl(v.liquid, v.nav); |r| == 8 && r[6] == Lim(U("wal_180_days"), false, SDays(w), SDays(1800000), SDays(1800000 - w), w, 1800000, 1800000 - w, w > 1800000) && r[7] == Lim(U("liquidity_10pct"), true, SPct(l), SPct(1000), SPct(1000 - l), l, 1000, 1000 - l, l < 1000 && !SAllShort(v.hs))
{
  AccFacts(v);
  var cw := SRHE(10000 * SW(v.hs), SA(v.hs)); var w := if v.decl.AnInt? then 10000 * v.decl.n else cw; var l := SFl(v.liquid, v.nav);
  DaysEq(w); DaysEq(1800000); DaysEq(1800000 - w); PctEq(l); PctEq(1000); PctEq(1000 - l);
}
lemma CalcB(v: V) requires VOk(v) && Calc(v).Ok?
  ensures var r := Calc(v).r; var hs := v.hs; r.authority == U("saudi_cma") && r.nav == v.nav && r.remId == REM_ID && r.remText == REM_TEXT && |r.limits| == 8 && (r.overall <==> exists k :: 0 <= k < 8 && r.limits[k].breached) && r.exempt == SCnt(hs) && (r.byShort <==> SAllShort(hs)) && r.cwText == SDays(SRHE(10000 * SW(hs), SA(hs))) && r.declared == v.decl.AnInt? && r.warnings == SBF(r.limits, 0) + (if r.exempt > 0 then [U("GOVERNMENT_DEBT_EXEMPT")] else []) + (if r.byShort && r.limits[7].usedN < 1000 then [U("LIQUIDITY_BY_SHORT_MATURITIES")] else [])
{
  AccFacts(v); CalcA(v);
  var a := Fold(v.hs); var ls := Lims(v, a, SRHE(10000 * SW(v.hs), SA(v.hs)));
  FlagL(ls); AnyL(ls, 0); DaysEq(SRHE(10000 * SW(v.hs), SA(v.hs)));
}
lemma CalcC(v: V) requires VOk(v) && Calc(v).Ok?
  ensures var r := Calc(v).r; var hs := v.hs; |r.ladder| == 6 && forall b :: 0 <= b < 6 ==> r.ladder[b] == Rung(SBN[b], SBC(hs, SLO[b], SHI[b]), STxt(SBS(hs, SLO[b], SHI[b])), SPct(SFl(SBS(hs, SLO[b], SHI[b]), v.nav)))
{
  AccFacts(v); var a := Fold(v.hs); LadL(a, v.nav, 0);
  forall b | 0 <= b < 6 ensures IntText(a.ba[b]) == STxt(a.ba[b]) && Pct(FBp(a.ba[b], v.nav)) == SPct(SFl(a.ba[b], v.nav)) { TxtEq(a.ba[b]); PctEq(FBp(a.ba[b], v.nav)); }
}
lemma SAPos(hs: seq<H>) requires |hs| >= 1 && forall i :: 0 <= i < |hs| ==> hs[i].amt >= 1 ensures SA(hs) >= 1 decreases |hs| {
  if |hs| > 1 { var q := hs[..|hs| - 1]; assert forall j :: 0 <= j < |q| ==> q[j] == hs[j]; SAPos(q); }
}
lemma SWPos(hs: seq<H>) requires forall i :: 0 <= i < |hs| ==> hs[i].amt >= 1 && hs[i].days >= 0 ensures SW(hs) >= 0 decreases |hs| {
  if |hs| > 0 { var q := hs[..|hs| - 1]; assert forall j :: 0 <= j < |q| ==> q[j] == hs[j]; SWPos(q); }
}

lemma BeforeL(s: seq<int>) ensures |Before(s)| <= |s| && s[..|Before(s)|] == Before(s) && 58 !in Before(s) && (|Before(s)| < |s| ==> s[|Before(s)|] == 58) decreases |s| {
  if |s| > 0 && s[0] != 58 { BeforeL(s[1..]); }
}

// ---- One lemma per group of clauses, each about the opaque Compute ----
lemma GRef(pp: Opt, o: Out)
  requires o == Compute(pp)
  ensures o.Ok? <==> SObj(pp) && Find(pp.v, U("pp"), 1, 0).HOk? && SErrs(pp) == [] && !SWalBad(pp)
  ensures o.Refused? ==> o.errors == (if !SObj(pp) then [M_WRONG] else if Find(pp.v, U("pp"), 1, 0).HRef? then [Find(pp.v, U("pp"), 1, 0).t] else if SErrs(pp) != [] then SErrs(pp) else [M_WAL_INC])
  ensures o.Refused? ==> |o.errors| > 0 && o.code == Before(o.errors[0]) && o.warnings == [U("INPUT_REFUSED"), o.code]
{ reveal SWalBad(), SCW();
  reveal Compute();
  if SObj(pp) && Find(pp.v, U("pp"), 1, 0).HOk? {
    ErrL(pp);
    if SErrs(pp) == [] { AccL(pp); JB(); CalcA(Validate(pp)); }
  }
}
lemma GOk(pp: Opt, o: Out)
  requires o == Compute(pp) && o.Ok?
  ensures var v := Validate(pp); SObj(pp) && SErrs(pp) == [] && o == Calc(v) && v.hs == SHolds(pp) && v.nav == SNav(pp) && v.liquid == SLiq(pp) && v.nav >= 1
  ensures var v := Validate(pp); (v.decl.AnInt? <==> SGiven(SF(pp, U("wal_days")))) && SWal(pp) == (if v.decl.AnInt? then 10000 * v.decl.n else SCW(pp))
  ensures VOk(Validate(pp))
{ reveal SWal(), SCW();
  reveal Compute();
  ErrL(pp); AccL(pp);
}

lemma GLim(pp: Opt, o: Out)
  requires o == Compute(pp) && o.Ok?
  ensures o.r.authority == U("saudi_cma") && o.r.nav == SNav(pp) && o.r.remId == U("stress_test_frequency") && o.r.remText == U("Perform a stress test at least twice a year; frequency reminder only, not computed.")
  ensures |o.r.limits| == 8 && o.r.limits[0] == SPLim(U("derivatives_5pct"), SFl(SSumP(SHolds(pp), SPDer), SNav(pp)), 500)
  ensures o.r.limits[1] == SPLim(U("securitisation_10pct"), SFl(SSumP(SHolds(pp), SPSec), SNav(pp)), 1000)
  ensures o.r.limits[2] == SPLim(U("single_issuer_10pct"), SFl(SKMax(SHolds(pp), SHolds(pp), SPIss, SKIss), SNav(pp)), 1000)
  ensures o.r.limits[3] == SPLim(U("single_counterparty_25pct"), SFl(SKMax(SHolds(pp), SHolds(pp), SPCp, SKCp), SNav(pp)), 2500)
  ensures o.r.limits[4] == SPLim(U("same_group_25pct"), SFl(SKMax(SHolds(pp), SHolds(pp), SPGrp, SKGrp), SNav(pp)), 2500)
  ensures o.r.limits[5] == SPLim(U("fund_units_25pct"), SFl(SSumP(SHolds(pp), SPFund), SNav(pp)), 2500)
{ GOk(pp, o); CalcA(Validate(pp)); CalcB(Validate(pp)); LimsA(Validate(pp)); }
lemma GRest(pp: Opt, o: Out)
  requires o == Compute(pp) && o.Ok?
  ensures |o.r.limits| == 8 && o.r.limits[6] == Lim(U("wal_180_days"), false, SDays(SWal(pp)), SDays(1800000), SDays(1800000 - SWal(pp)), SWal(pp), 1800000, 1800000 - SWal(pp), SWal(pp) > 1800000)
  ensures o.r.limits[7] == Lim(U("liquidity_10pct"), true, SPct(SFl(SLiq(pp), SNav(pp))), SPct(1000), SPct(1000 - SFl(SLiq(pp), SNav(pp))), SFl(SLiq(pp), SNav(pp)), 1000, 1000 - SFl(SLiq(pp), SNav(pp)), SFl(SLiq(pp), SNav(pp)) < 1000 && !SAllShort(SHolds(pp)))
  ensures (o.r.overall <==> exists k :: 0 <= k < 8 && o.r.limits[k].breached)
  ensures |o.r.ladder| == 6 && forall b :: 0 <= b < 6 ==> o.r.ladder[b] == Rung(SBN[b], SBC(SHolds(pp), SLO[b], SHI[b]), STxt(SBS(SHolds(pp), SLO[b], SHI[b])), SPct(SFl(SBS(SHolds(pp), SLO[b], SHI[b]), SNav(pp))))
  ensures o.r.exempt == SCnt(SHolds(pp)) && (o.r.byShort <==> SAllShort(SHolds(pp)))
  ensures o.r.cwText == SDays(SCW(pp)) && (o.r.declared <==> SGiven(SF(pp, U("wal_days"))))
  ensures o.r.warnings == SBF(o.r.limits, 0) + (if o.r.exempt > 0 then [U("GOVERNMENT_DEBT_EXEMPT")] else []) + (if o.r.byShort && o.r.limits[7].usedN < 1000 then [U("LIQUIDITY_BY_SHORT_MATURITIES")] else [])
{ reveal SCW(); GOk(pp, o); CalcA(Validate(pp)); CalcB(Validate(pp)); CalcC(Validate(pp)); LimsB(Validate(pp)); }

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.Ok? <==> SObj(pp) && Find(pp.v, U("pp"), 1, 0).HOk? && SErrs(pp) == [] && !SWalBad(pp)
  ensures o.Refused? ==> o.errors == (if !SObj(pp) then [U("REFUSED_INPUT_WRONG_TYPE: policy_parameters must be an object")] else if Find(pp.v, U("pp"), 1, 0).HRef? then [Find(pp.v, U("pp"), 1, 0).t] else if SErrs(pp) != [] then SErrs(pp) else [U("REFUSED_WAL_INCONSISTENT: declared wal_days differs from the amount-weighted maturity of the holdings by more than one day")])
  ensures o.Refused? ==> |o.errors| > 0 && |o.code| <= |o.errors[0]| && o.errors[0][..|o.code|] == o.code && 58 !in o.code && (|o.code| < |o.errors[0]| ==> o.errors[0][|o.code|] == 58) && o.warnings == [U("INPUT_REFUSED"), o.code]
  ensures o.Ok? ==> o.r.authority == U("saudi_cma") && o.r.nav == SNav(pp) && o.r.remId == U("stress_test_frequency") && o.r.remText == U("Perform a stress test at least twice a year; frequency reminder only, not computed.")
  ensures o.Ok? ==> |o.r.limits| == 8 && o.r.limits[0] == SPLim(U("derivatives_5pct"), SFl(SSumP(SHolds(pp), SPDer), SNav(pp)), 500)
  ensures o.Ok? ==> o.r.limits[1] == SPLim(U("securitisation_10pct"), SFl(SSumP(SHolds(pp), SPSec), SNav(pp)), 1000)
  ensures o.Ok? ==> o.r.limits[2] == SPLim(U("single_issuer_10pct"), SFl(SKMax(SHolds(pp), SHolds(pp), SPIss, SKIss), SNav(pp)), 1000)
  ensures o.Ok? ==> o.r.limits[3] == SPLim(U("single_counterparty_25pct"), SFl(SKMax(SHolds(pp), SHolds(pp), SPCp, SKCp), SNav(pp)), 2500)
  ensures o.Ok? ==> o.r.limits[4] == SPLim(U("same_group_25pct"), SFl(SKMax(SHolds(pp), SHolds(pp), SPGrp, SKGrp), SNav(pp)), 2500)
  ensures o.Ok? ==> o.r.limits[5] == SPLim(U("fund_units_25pct"), SFl(SSumP(SHolds(pp), SPFund), SNav(pp)), 2500)
  ensures o.Ok? ==> o.r.limits[6] == Lim(U("wal_180_days"), false, SDays(SWal(pp)), SDays(1800000), SDays(1800000 - SWal(pp)), SWal(pp), 1800000, 1800000 - SWal(pp), SWal(pp) > 1800000)
  ensures o.Ok? ==> o.r.limits[7] == Lim(U("liquidity_10pct"), true, SPct(SFl(SLiq(pp), SNav(pp))), SPct(1000), SPct(1000 - SFl(SLiq(pp), SNav(pp))), SFl(SLiq(pp), SNav(pp)), 1000, 1000 - SFl(SLiq(pp), SNav(pp)), SFl(SLiq(pp), SNav(pp)) < 1000 && !SAllShort(SHolds(pp)))
  ensures o.Ok? ==> (o.r.overall <==> exists k :: 0 <= k < 8 && o.r.limits[k].breached)
  ensures o.Ok? ==> |o.r.ladder| == 6 && forall b :: 0 <= b < 6 ==> o.r.ladder[b] == Rung(SBN[b], SBC(SHolds(pp), SLO[b], SHI[b]), STxt(SBS(SHolds(pp), SLO[b], SHI[b])), SPct(SFl(SBS(SHolds(pp), SLO[b], SHI[b]), SNav(pp))))
  ensures o.Ok? ==> o.r.exempt == SCnt(SHolds(pp)) && (o.r.byShort <==> SAllShort(SHolds(pp)))
  ensures o.Ok? ==> o.r.cwText == SDays(SCW(pp)) && (o.r.declared <==> SGiven(SF(pp, U("wal_days"))))
  ensures o.Ok? ==> o.r.warnings == SBF(o.r.limits, 0) + (if o.r.exempt > 0 then [U("GOVERNMENT_DEBT_EXEMPT")] else []) + (if o.r.byShort && o.r.limits[7].usedN < 1000 then [U("LIQUIDITY_BY_SHORT_MATURITIES")] else [])
{
  o := Compute(pp);
  GRef(pp, o);
  if o.Refused? { BeforeL(o.errors[0]); }
  if o.Ok? { GLim(pp, o); GRest(pp, o); }
}
method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}
method AssertSpec(pp: Opt)
{ hide *; reveal Find, SBN, SFl, SHI, SLO, SNav, SObj, U;
  var o := TwinCompute(pp);
  assert o.Ok? <==> SObj(pp) && Find(pp.v, U("pp"), 1, 0).HOk? && SErrs(pp) == [] && !SWalBad(pp);
  assert o.Refused? ==> o.errors == (if !SObj(pp) then [U("REFUSED_INPUT_WRONG_TYPE: policy_parameters must be an object")] else if Find(pp.v, U("pp"), 1, 0).HRef? then [Find(pp.v, U("pp"), 1, 0).t] else if SErrs(pp) != [] then SErrs(pp) else [U("REFUSED_WAL_INCONSISTENT: declared wal_days differs from the amount-weighted maturity of the holdings by more than one day")]);
  assert o.Refused? ==> |o.errors| > 0 && |o.code| <= |o.errors[0]| && o.errors[0][..|o.code|] == o.code && 58 !in o.code && (|o.code| < |o.errors[0]| ==> o.errors[0][|o.code|] == 58) && o.warnings == [U("INPUT_REFUSED"), o.code];
  assert o.Ok? ==> o.r.authority == U("saudi_cma") && o.r.nav == SNav(pp) && o.r.remId == U("stress_test_frequency") && o.r.remText == U("Perform a stress test at least twice a year; frequency reminder only, not computed.");
  assert o.Ok? ==> |o.r.limits| == 8 && o.r.limits[0] == SPLim(U("derivatives_5pct"), SFl(SSumP(SHolds(pp), SPDer), SNav(pp)), 500);
  assert o.Ok? ==> o.r.limits[1] == SPLim(U("securitisation_10pct"), SFl(SSumP(SHolds(pp), SPSec), SNav(pp)), 1000);
  assert o.Ok? ==> o.r.limits[2] == SPLim(U("single_issuer_10pct"), SFl(SKMax(SHolds(pp), SHolds(pp), SPIss, SKIss), SNav(pp)), 1000);
  assert o.Ok? ==> o.r.limits[3] == SPLim(U("single_counterparty_25pct"), SFl(SKMax(SHolds(pp), SHolds(pp), SPCp, SKCp), SNav(pp)), 2500);
  assert o.Ok? ==> o.r.limits[4] == SPLim(U("same_group_25pct"), SFl(SKMax(SHolds(pp), SHolds(pp), SPGrp, SKGrp), SNav(pp)), 2500);
  assert o.Ok? ==> o.r.limits[5] == SPLim(U("fund_units_25pct"), SFl(SSumP(SHolds(pp), SPFund), SNav(pp)), 2500);
  assert o.Ok? ==> o.r.limits[6] == Lim(U("wal_180_days"), false, SDays(SWal(pp)), SDays(1800000), SDays(1800000 - SWal(pp)), SWal(pp), 1800000, 1800000 - SWal(pp), SWal(pp) > 1800000);
  assert o.Ok? ==> o.r.limits[7] == Lim(U("liquidity_10pct"), true, SPct(SFl(SLiq(pp), SNav(pp))), SPct(1000), SPct(1000 - SFl(SLiq(pp), SNav(pp))), SFl(SLiq(pp), SNav(pp)), 1000, 1000 - SFl(SLiq(pp), SNav(pp)), SFl(SLiq(pp), SNav(pp)) < 1000 && !SAllShort(SHolds(pp)));
  assert o.Ok? ==> (o.r.overall <==> exists k :: 0 <= k < 8 && o.r.limits[k].breached);
  assert o.Ok? ==> |o.r.ladder| == 6 && forall b :: 0 <= b < 6 ==> o.r.ladder[b] == Rung(SBN[b], SBC(SHolds(pp), SLO[b], SHI[b]), STxt(SBS(SHolds(pp), SLO[b], SHI[b])), SPct(SFl(SBS(SHolds(pp), SLO[b], SHI[b]), SNav(pp))));
  assert o.Ok? ==> o.r.exempt == SCnt(SHolds(pp)) && (o.r.byShort <==> SAllShort(SHolds(pp)));
  assert o.Ok? ==> o.r.cwText == SDays(SCW(pp)) && (o.r.declared <==> SGiven(SF(pp, U("wal_days"))));
  assert o.Ok? ==> o.r.warnings == SBF(o.r.limits, 0) + (if o.r.exempt > 0 then [U("GOVERNMENT_DEBT_EXEMPT")] else []) + (if o.r.byShort && o.r.limits[7].usedN < 1000 then [U("LIQUIDITY_BY_SHORT_MATURITIES")] else []);
}

// ---- Witnesses ----

// Round half to even: 2.5 days rounds to 2, 3.5 to 4 and 2.6 to 3.
lemma WitnessHalfEven()
  ensures HalfEven(25, 10) == 2 && HalfEven(35, 10) == 4 && HalfEven(26, 10) == 3
{ }

// A derivative sum of 501 against a NAV of 10,000 is 5.01%, one basis point over the 5% cap, and its headroom
// shows as -0.01; exactly on the cap is no breach.
lemma WitnessDerivativeCap()
  ensures PLim(U("derivatives_5pct"), FBp(501, 10000), 500) == Lim(U("derivatives_5pct"), true, U("5.01"), U("5.00"), U("-0.01"), 501, 500, -1, true)
  ensures !PLim(U("derivatives_5pct"), FBp(500, 10000), 500).breached
{
  assert NatText(5) == U("5") && NatText(0) == U("0") && NatText(1) == U("1");
  assert Pad(U("1"), 2) == U("01") && Pad(U("0"), 2) == U("00");
  assert Pct(501) == U("5.01") && Pct(500) == U("5.00") && Pct(-1) == U("-0.01");
}
