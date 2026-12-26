// Dafny model of compute() for art-71-cbam-certificate-cost-engine.
// Inputs: each policy parameter as an optional value (None = absent, so the kernel's default applies).
// Text is a sequence of UTF-16 code units. Numbers are exact reals: the driver passes the exact value of each
// input double. The kernel works in doubles; the model does the same steps in exact arithmetic.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt<T> = None | Some(v: T)
// A value used in arithmetic: null, a boolean or a number (JavaScript's numeric coercion of each is modelled).
datatype Sc = SNull | SBool(sb: bool) | SNum(sr: real)
// The vintage year: null, a boolean or a whole number.
datatype YV = YNull | YBool(yb: bool) | YInt(yi: int)
datatype Entry = Entry(q: seq<int>, em: Sc)
// import_schedule: an array, null (the kernel throws on .length), or a number or boolean (no length).
datatype SV = SArr(es: seq<Entry>) | SNullV | SNoLen
// eua_quarter_avg_prices: a plain object (its own keys), or any value that is not an object.
datatype QA = QObj(kv: seq<(seq<int>, J)>) | QNo
datatype FaSt = Computed | NotApplicable | ZeroElec | Refused
datatype Flag = OutOfTable | DmMissing | DmSectorExcluded | DmExempt | DmExceeded | FaZeroElec | FaBenchMissing | FaMassMissing
  | FaCscfUnavailable | FaDefaultBasis | FaExceeds | HoldGrace | HoldPre2027 | QFallback | HoldShortfall | OriginApplied
  | OriginUnverified | HighFactor
datatype Row = Row(quarter: seq<int>, qPrice: Sc, qLiab: real, cum: int, applies: bool, enforced: bool, required: Opt<int>)
datatype Out = Throws
  | Done(certs: Opt<int>, factor: real, tabled: bool, phaseout: real, status: FaSt, faa: Opt<real>, legal: real,
         cscfApplied: Opt<real>, defaultBasis: bool, bmEcho: Opt<real>, massEcho: Opt<real>, credit: Opt<real>,
         gross: Opt<real>, net: Opt<real>, eua: Sc, year: int, deMin: bool, quarterly: bool, holdApplies: bool,
         rows: seq<Row>, deadline: seq<int>, flags: seq<Flag>)
datatype In = In(e: Opt<Sc>, yr: Opt<YV>, origin: Opt<Sc>, eua: Opt<Sc>, sched: Opt<SV>, mass: Opt<J>, sector: Opt<J>, teq: Opt<J>,
                 qavg: Opt<QA>, cn: Opt<J>, imass: Opt<J>, bm: Opt<J>, udv: Opt<J>, cscf: Opt<J>, prec: Opt<J>)
datatype Ctx = Ctx(quarterly: bool, qavg: Opt<QA>, euaSc: Sc, faa: real, credit: real, hold: bool, grace: int, total: real, n: real)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// ---- the model's functions ----
function ScN(x: Sc): real { match x case SNull => 0.0 case SBool(b) => (if b then 1.0 else 0.0) case SNum(r) => r }
function Dflt(x: Opt<Sc>, d: real): Sc { if x.None? then SNum(d) else x.v }
function YearOf(y: Opt<YV>): int { if y.None? then 2026 else match y.v case YNull => 0 case YBool(b) => (if b then 1 else 0) case YInt(i) => i }
function FactorOf(y: int): real {
  if y == 2026 then 0.025 else if y == 2027 then 0.05 else if y == 2028 then 0.1 else if y == 2029 then 0.225
  else if y == 2030 then 0.485 else if y == 2031 then 0.61 else if y == 2032 then 0.735 else if y == 2033 then 0.86 else 1.0
}
predicate IsWs(k: int) {
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029
  || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
}
function NoWs(s: seq<int>): seq<int> decreases |s| { if |s| == 0 then [] else (if IsWs(s[0]) then [] else [s[0]]) + NoWs(s[1..]) }
predicate Truthy(j: J) { match j case JNull => false case JBool(b) => b case JNum(r) => r != 0.0 case JStr(s) => |s| > 0 case _ => true }
predicate IsNum(j: Opt<J>) { j.Some? && j.v.JNum? }
function NumOr0(j: Opt<J>): real { if j.Some? && j.v.JNum? then j.v.r else 0.0 }
function QIdx(s: seq<int>): int { if s == U("Q1") then 0 else if s == U("Q2") then 1 else if s == U("Q3") then 2 else if s == U("Q4") then 3 else -1 }
// Number.prototype.toFixed then unary plus: round half away from zero to 1/p.
function Rnd(x: real, p: real): real requires p > 0.0 {
  var m := (if x >= 0.0 then x else -x) * p;
  var k := (m + 0.5).Floor;
  (if x >= 0.0 then k as real else -(k as real)) / p
}
function CeilR(x: real): int { -((-x).Floor) }
function MulM(a: real, b: real): real { a * b }
function DivM(a: real, b: real): real { if b == 0.0 then 0.0 else a / b }
function Max(a: real, b: real): real { if a >= b then a else b }
function Min(a: real, b: real): real { if a <= b then a else b }
function Find(kv: seq<(seq<int>, J)>, k: seq<int>): Opt<J> decreases |kv| { if |kv| == 0 then None else if kv[0].0 == k then Some(kv[0].1) else Find(kv[1..], k) }
function Digits(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else Digits(n / 10) + [48 + n % 10] }
function IntText(i: int): seq<int> { if i < 0 then [45] + Digits(-i) else Digits(i) }
function SchedTotal(es: seq<Entry>): real decreases |es| { if |es| == 0 then 0.0 else (match es[0].em case SNum(r) => r case _ => 0.0) + SchedTotal(es[1..]) }

function QPrice(c: Ctx, en: Entry): Sc {
  if !c.quarterly then c.euaSc
  else if c.qavg.Some? && c.qavg.v.QObj? then (var f := Find(c.qavg.v.kv, en.q); if f.Some? && f.v.JNum? then SNum(f.v.r) else SNull)
  else SNull
}
function Price(c: Ctx, en: Entry): real { var qp := QPrice(c, en); ScN(if qp == SNull then c.euaSc else qp) }
function QLiab(c: Ctx, en: Entry): real requires c.n > 0.0 {
  var em := ScN(en.em);
  var qfaa := if c.total > 0.0 then DivM(MulM(c.faa, em), c.total) else 0.0;
  Rnd(MulM(em - qfaa, Price(c, en)) - DivM(c.credit, c.n), 100.0)
}
function Inc(c: Ctx, en: Entry): int requires c.n > 0.0 { var p := Price(c, en); if p > 0.0 then CeilR(DivM(Max(0.0, QLiab(c, en)), p)) else 0 }
function CumTo(c: Ctx, es: seq<Entry>, k: nat): int requires c.n > 0.0 && k <= |es| decreases k { if k == 0 then 0 else CumTo(c, es, k - 1) + Inc(c, es[k - 1]) }
function MkRow(c: Ctx, es: seq<Entry>, i: nat): Row requires c.n > 0.0 && i < |es| {
  var cum := CumTo(c, es, i + 1);
  var enf := c.hold && (c.grace < 0 || QIdx(es[i].q) > c.grace);
  Row(es[i].q, QPrice(c, es[i]), Max(0.0, QLiab(c, es[i])), cum, c.hold, enf,
      if c.hold then Some(if enf then CeilR(MulM(cum as real, 0.5)) else 0) else None)
}
function Rows(c: Ctx, es: seq<Entry>): seq<Row> requires c.n > 0.0 { seq(|es|, i requires 0 <= i < |es| => MkRow(c, es, i)) }

// The kernel's steps, one function each.
function Sched(p: In): SV { if p.sched.None? then SArr([]) else p.sched.v }
function Year(p: In): int { YearOf(p.yr) }
function Excl(p: In): bool { p.sector == Some(JStr(U("electricity"))) || p.sector == Some(JStr(U("hydrogen"))) }
function DeMin(p: In): bool { IsNum(p.mass) && !Excl(p) && p.mass.v.r <= 50.0 }
function DmFlag(p: In): Flag { if !IsNum(p.mass) then DmMissing else if Excl(p) then DmSectorExcluded else if DeMin(p) then DmExempt else DmExceeded }
function Elec(p: In): bool { p.sector == Some(JStr(U("electricity"))) || (p.cn.Some? && p.cn.v.JStr? && NoWs(p.cn.v.s) == U("27160000")) }
function CscfA(p: In): Opt<real> { if IsNum(p.cscf) then Some(p.cscf.v.r) else if 2026 <= Year(p) && Year(p) <= 2030 then Some(1.0) else None }
function UdvT(p: In): bool { p.udv.Some? && Truthy(p.udv.v) }
function BmOk(p: In): bool { IsNum(p.bm) && p.bm.v.r >= 0.0 }
function ImOk(p: In): bool { IsNum(p.imass) && p.imass.v.r >= 0.0 }
function Status(p: In): FaSt { if DeMin(p) then NotApplicable else if Elec(p) then ZeroElec else if !BmOk(p) || !ImOk(p) || CscfA(p).None? then Refused else Computed }
function FaFlags(p: In): seq<Flag> {
  if DeMin(p) then [] else if Elec(p) then [FaZeroElec] else if !BmOk(p) then [FaBenchMissing] else if !ImOk(p) then [FaMassMissing]
  else if CscfA(p).None? then [FaCscfUnavailable] else if UdvT(p) then [FaDefaultBasis] else []
}
function Legal(p: In): real { 1.0 - FactorOf(Year(p)) }
function OptR(x: Opt<real>): real { match x case Some(r) => r case None => 0.0 }
function PrecT(p: In): real { if UdvT(p) then 0.0 else NumOr0(p.prec) }
function Faa(p: In): real { if Status(p) == Computed then Rnd(MulM(MulM(MulM(Legal(p), OptR(CscfA(p))), NumOr0(p.bm)) + PrecT(p), NumOr0(p.imass)), 1000.0) else 0.0 }
function EE(p: In): real { ScN(Dflt(p.e, 0.0)) }
function PP(p: In): real { ScN(Dflt(p.eua, 65.0)) }
function OO(p: In): real { ScN(Dflt(p.origin, 0.0)) }
function Signed(p: In): real { if DeMin(p) then 0.0 else Rnd(EE(p) - Faa(p), 1000.0) }
function Credit(p: In): real { if DeMin(p) then 0.0 else Min(Rnd(MulM(OO(p), EE(p)), 100.0), Rnd(MulM(Max(0.0, Signed(p)), PP(p)), 100.0)) }
function Net(p: In): real { if DeMin(p) then 0.0 else Max(0.0, Rnd(MulM(Signed(p), PP(p)) - Credit(p), 100.0)) }
function Certs(p: In): int { if !DeMin(p) && PP(p) > 0.0 then CeilR(DivM(Net(p), PP(p))) else 0 }
function Grace(p: In): int { if p.teq.Some? && p.teq.v.JStr? then QIdx(p.teq.v.s) else -1 }
function Es(p: In): seq<Entry> { if Sched(p).SArr? then Sched(p).es else [] }
function C(p: In): Ctx { Ctx(Year(p) == 2026, p.qavg, Dflt(p.eua, 65.0), Faa(p), Credit(p), Year(p) >= 2027, Grace(p), SchedTotal(Es(p)), |Es(p)| as real) }
function RowsOf(p: In): seq<Row> { if |Es(p)| > 0 && !DeMin(p) && Status(p) != Refused then Rows(C(p), Es(p)) else [] }
function Flags(p: In): seq<Flag> {
  var rows := RowsOf(p);
  var fb := Year(p) == 2026 && exists i :: 0 <= i < |rows| && rows[i].qPrice == SNull;
  var short := exists i :: 0 <= i < |rows| && rows[i].required.Some? && rows[i].required.v > 0 && rows[i].cum as real * 0.5 > rows[i].required.v as real;
  (if !(2026 <= Year(p) && Year(p) <= 2034) then [OutOfTable] else []) + [DmFlag(p)] + FaFlags(p)
    + (if Status(p) != Refused && !DeMin(p) && Faa(p) > EE(p) then [FaExceeds] else [])
    + (if Grace(p) >= 0 then [HoldGrace] else []) + (if |Es(p)| > 0 && !(Year(p) >= 2027) then [HoldPre2027] else []) + (if fb then [QFallback] else [])
    + (if short then [HoldShortfall] else []) + (if OO(p) > 0.0 then [OriginApplied] else []) + (if OO(p) == 0.0 then [OriginUnverified] else [])
    + (if FactorOf(Year(p)) >= 0.485 then [HighFactor] else [])
}

opaque function Compute(p: In): Out
{
  if Sched(p).SNullV? then Throws else
  var refused := Status(p) == Refused;
  var factor := FactorOf(Year(p));
  Done(if refused then None else Some(Certs(p)), factor, 2026 <= Year(p) && Year(p) <= 2034, 100.0 * Legal(p), Status(p),
       if refused then None else Some(Faa(p)), Legal(p), CscfA(p), UdvT(p), if IsNum(p.bm) then Some(p.bm.v.r) else None,
       if IsNum(p.imass) then Some(p.imass.v.r) else None, if refused then None else Some(Credit(p)), if refused then None else Some(Signed(p)),
       if refused then None else Some(Net(p)), Dflt(p.eua, 65.0), Year(p), DeMin(p), Year(p) == 2026, Year(p) >= 2027, RowsOf(p),
       U("30 Sep ") + IntText(Year(p) + 1), Flags(p))
}

// ---- fixed texts the driver writes for the model's tags ----
function StatusText(s: FaSt): seq<int> {
  match s case Computed => U("COMPUTED") case NotApplicable => U("NOT_APPLICABLE_DE_MINIMIS") case ZeroElec => U("ZERO_ELECTRICITY") case Refused => U("REFUSED")
}
function FlagName(f: Flag): seq<int> {
  match f
  case OutOfTable => U("CBAM_FACTOR_YEAR_OUT_OF_TABLE") case DmMissing => U("DE_MINIMIS_INPUT_MISSING")
  case DmSectorExcluded => U("DE_MINIMIS_SECTOR_EXCLUDED") case DmExempt => U("DE_MINIMIS_EXEMPT")
  case DmExceeded => U("DE_MINIMIS_THRESHOLD_EXCEEDED_ALL_GOODS") case FaZeroElec => U("FREE_ALLOCATION_ZERO_ELECTRICITY")
  case FaBenchMissing => U("FREE_ALLOCATION_BENCHMARK_MISSING") case FaMassMissing => U("FREE_ALLOCATION_IMPORT_MASS_MISSING")
  case FaCscfUnavailable => U("FREE_ALLOCATION_CSCF_UNAVAILABLE") case FaDefaultBasis => U("FREE_ALLOCATION_DEFAULT_VALUES_BASIS")
  case FaExceeds => U("FREE_ALLOCATION_EXCEEDS_EMBEDDED") case HoldGrace => U("HOLDING_GRACE_QUARTER_APPLIED")
  case HoldPre2027 => U("HOLDING_RULE_PRE_2027") case QFallback => U("QUARTER_PRICE_FALLBACK")
  case HoldShortfall => U("HOLDING_REQUIREMENT_SHORTFALL") case OriginApplied => U("ORIGIN_PRICE_CREDIT_APPLIED")
  case OriginUnverified => U("ORIGIN_PRICE_UNVERIFIED") case HighFactor => U("HIGH_CBAM_FACTOR_YEAR")
}

// ---- specification helpers (separate from the model's functions) ----
function SN(x: Opt<Sc>, d: real): real { if x == None then d else if x == Some(SNull) || x == Some(SBool(false)) then 0.0 else if x == Some(SBool(true)) then 1.0 else x.v.sr }
function SV0(x: Sc): real { if x.SNum? then x.sr else if x == SBool(true) then 1.0 else 0.0 }
function SYr(y: Opt<YV>): int { if y == None then 2026 else if y.v.YInt? then y.v.yi else if y.v == YBool(true) then 1 else 0 }
function OV(x: Opt<real>): real { if x.Some? then x.v else 0.0 }
function SNumV(j: Opt<J>): real { if j.Some? && j.v.JNum? then j.v.r else 0.0 }
function SR(x: real, p: real): real requires p > 0.0 { if x < 0.0 then -(((-x) * p + 0.5).Floor as real) / p else ((x * p + 0.5).Floor as real) / p }
function SCeil(x: real): int { if x == x.Floor as real then x.Floor else x.Floor + 1 }
function MulS(x: real, y: real): real { x * y }
function DivS(x: real, y: real): real { if y != 0.0 then x / y else 0.0 }
function SMax(a: real, b: real): real { if a < b then b else a }
function SMin(a: real, b: real): real { if b < a then b else a }
function SStrip(s: seq<int>): seq<int> decreases |s| { if s == [] then [] else if IsWs(s[0]) then SStrip(s[1..]) else [s[0]] + SStrip(s[1..]) }
// The same trimming rule written out again, with its own character test, so the
// specification does not inherit a change made to the model's predicate.
function Ws2(k: int): bool {
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029 || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
}
function SStrip2(s: seq<int>): seq<int> decreases |s| { if s == [] then [] else if Ws2(s[0]) then SStrip2(s[1..]) else [s[0]] + SStrip2(s[1..]) }
lemma Strip2Eq(s: seq<int>) ensures NoWs(s) == SStrip2(s) decreases |s| { if |s| > 0 { Strip2Eq(s[1..]); } }
function SQi(s: seq<int>): int { if s == U("Q1") then 0 else if s == U("Q2") then 1 else if s == U("Q3") then 2 else if s == U("Q4") then 3 else -1 }
function SGrace(t: Opt<J>): int { if t.Some? && t.v.JStr? then SQi(t.v.s) else -1 }
function SLook(kv: seq<(seq<int>, J)>, k: seq<int>): Sc decreases |kv| { if kv == [] then SNull else if kv[0].0 != k then SLook(kv[1..], k) else if kv[0].1.JNum? then SNum(kv[0].1.r) else SNull }
function SQPrice(qa: Opt<QA>, k: seq<int>): Sc { if qa.Some? && qa.v.QObj? then SLook(qa.v.kv, k) else SNull }
function STot(es: seq<Entry>): real decreases |es| { if es == [] then 0.0 else (if es[0].em.SNum? then es[0].em.sr else 0.0) + STot(es[1..]) }
function SEs(s: Opt<SV>): seq<Entry> { if s.Some? && s.v.SArr? then s.v.es else [] }
function SDig(n: nat): seq<int> decreases n { if n >= 10 then SDig(n / 10) + [n % 10 + 48] else [n + 48] }
function SText(i: int): seq<int> { if i >= 0 then SDig(i) else [45] + SDig(-i) }

// ---- the specification helpers agree with the model's functions ----
lemma RndEq(x: real, q: real) requires q == 100.0 || q == 1000.0 ensures Rnd(x, q) == SR(x, q) {
  if q == 100.0 { if x >= 0.0 { assert (if x >= 0.0 then x else -x) * 100.0 == x * 100.0; } else { assert (if x >= 0.0 then x else -x) * 100.0 == (-x) * 100.0; } }
  else { if x >= 0.0 { assert (if x >= 0.0 then x else -x) * 1000.0 == x * 1000.0; } else { assert (if x >= 0.0 then x else -x) * 1000.0 == (-x) * 1000.0; } }
}
lemma RndAll() ensures forall x: real {:trigger Rnd(x, 100.0)} :: Rnd(x, 100.0) == SR(x, 100.0) ensures forall x: real {:trigger Rnd(x, 1000.0)} :: Rnd(x, 1000.0) == SR(x, 1000.0) {
  forall x: real ensures Rnd(x, 100.0) == SR(x, 100.0) { RndEq(x, 100.0); }
  forall x: real ensures Rnd(x, 1000.0) == SR(x, 1000.0) { RndEq(x, 1000.0); }
}
lemma CeilEq(x: real) ensures CeilR(x) == SCeil(x) {
  var f := x.Floor;
  if x == f as real { assert -x == (-f) as real; assert (-x).Floor == -f; } else { assert (-f - 1) as real <= -x < (-f) as real; assert (-x).Floor == -f - 1; }
}
lemma CeilAll() ensures forall x: real :: CeilR(x) == SCeil(x) { forall x: real ensures CeilR(x) == SCeil(x) { CeilEq(x); } }
lemma ScAll() ensures forall x: Sc :: ScN(x) == SV0(x) && SN(Some(x), 0.0) == ScN(x) && SN(Some(x), 65.0) == ScN(x) { }
lemma StripEq(s: seq<int>) ensures NoWs(s) == SStrip(s) decreases |s| { if |s| > 0 { StripEq(s[1..]); } }
lemma TotEq(es: seq<Entry>) ensures SchedTotal(es) == STot(es) decreases |es| { if |es| > 0 { TotEq(es[1..]); } }
lemma DigEq(n: nat) ensures Digits(n) == SDig(n) decreases n { if n >= 10 { DigEq(n / 10); } }
lemma FindLook(kv: seq<(seq<int>, J)>, k: seq<int>) ensures (var f := Find(kv, k); if f.Some? && f.v.JNum? then SNum(f.v.r) else SNull) == SLook(kv, k) decreases |kv| {
  if |kv| > 0 && kv[0].0 != k { FindLook(kv[1..], k); }
}
lemma FactorEq(y: int) ensures FactorOf(y) == (if 2026 <= y <= 2034 then [0.025, 0.05, 0.1, 0.225, 0.485, 0.61, 0.735, 0.86, 1.0][y - 2026] else 1.0) { }
lemma MulDivAll() ensures forall a: real, b: real {:trigger MulM(a, b)} :: MulM(a, b) == MulS(a, b) ensures forall a: real, b: real {:trigger DivM(a, b)} :: DivM(a, b) == DivS(a, b) ensures forall a: real, b: real {:trigger MulS(a, b)} :: MulS(a, b) == a * b ensures forall a: real, b: real {:trigger DivS(a, b)} :: DivS(a, b) == (if b != 0.0 then a / b else 0.0) { }
lemma SNEq(x: Opt<Sc>, dv: real) ensures SN(x, dv) == ScN(Dflt(x, dv)) { }
lemma MulSProd(a: real, b: real) ensures MulS(a, b) == a * b { }
lemma CeilHalf(c: int) ensures SCeil(c as real / 2.0) as real >= c as real * 0.5 { }

lemma RowLemma(c: Ctx, es: seq<Entry>, i: nat)
  requires c.n == |es| as real && c.n > 0.0 && c.total == STot(es) && i < |es|
  ensures Rows(c, es)[i].quarter == es[i].q && Rows(c, es)[i].qPrice == (if c.quarterly then SQPrice(c.qavg, es[i].q) else c.euaSc)
  ensures Rows(c, es)[i].qLiab == SMax(0.0, SR(MulS(SV0(es[i].em) - (if c.total > 0.0 then DivS(MulS(c.faa, SV0(es[i].em)), c.total) else 0.0), SV0(if Rows(c, es)[i].qPrice == SNull then c.euaSc else Rows(c, es)[i].qPrice)) - DivS(c.credit, c.n), 100.0))
  ensures Rows(c, es)[i].cum == (if i == 0 then 0 else Rows(c, es)[i - 1].cum) + (if SV0(if Rows(c, es)[i].qPrice == SNull then c.euaSc else Rows(c, es)[i].qPrice) > 0.0 then SCeil(DivS(Rows(c, es)[i].qLiab, SV0(if Rows(c, es)[i].qPrice == SNull then c.euaSc else Rows(c, es)[i].qPrice))) else 0)
  ensures Rows(c, es)[i].applies == c.hold && Rows(c, es)[i].enforced == (c.hold && (c.grace < 0 || SQi(Rows(c, es)[i].quarter) > c.grace)) && Rows(c, es)[i].required == (if c.hold then Some(if Rows(c, es)[i].enforced then SCeil(DivS(Rows(c, es)[i].cum as real, 2.0)) else 0) else None)
{
  RndAll(); CeilAll(); ScAll(); MulDivAll();
  if c.qavg.Some? && c.qavg.v.QObj? { FindLook(c.qavg.v.kv, es[i].q); }
  assert CumTo(c, es, i + 1) == CumTo(c, es, i) + Inc(c, es[i]);
  assert MulM(CumTo(c, es, i + 1) as real, 0.5) == DivS(CumTo(c, es, i + 1) as real, 2.0);
}

// ---- the stated properties, proved about the opaque Compute ----
lemma PA(p: In, o: Out) requires o == Compute(p)
  ensures o.Throws? <==> p.sched == Some(SNullV)
  ensures o.Done? ==> o.year == SYr(p.yr) && o.tabled == (2026 <= o.year <= 2034) && o.quarterly == (o.year == 2026) && o.holdApplies == (o.year >= 2027)
  ensures o.Done? ==> o.factor == (if 2026 <= o.year <= 2034 then [0.025, 0.05, 0.1, 0.225, 0.485, 0.61, 0.735, 0.86, 1.0][o.year - 2026] else 1.0)
  ensures o.Done? ==> o.legal == 1.0 - o.factor && o.phaseout == 100.0 * o.legal
  ensures o.Done? ==> o.deMin == (p.mass.Some? && p.mass.v.JNum? && p.mass.v.r <= 50.0 && p.sector != Some(JStr(U("electricity"))) && p.sector != Some(JStr(U("hydrogen"))))
  ensures o.Done? ==> o.cscfApplied == (if p.cscf.Some? && p.cscf.v.JNum? then Some(p.cscf.v.r) else if 2026 <= o.year <= 2030 then Some(1.0) else None)
  ensures o.Done? ==> o.defaultBasis == (p.udv.Some? && p.udv.v != JNull && p.udv.v != JBool(false) && p.udv.v != JNum(0.0) && p.udv.v != JStr([]))
  ensures o.Done? ==> o.status == (if o.deMin then NotApplicable else if p.sector == Some(JStr(U("electricity"))) || (p.cn.Some? && p.cn.v.JStr? && SStrip(p.cn.v.s) == U("27160000")) then ZeroElec else if !(p.bm.Some? && p.bm.v.JNum? && p.bm.v.r >= 0.0 && p.imass.Some? && p.imass.v.JNum? && p.imass.v.r >= 0.0 && o.cscfApplied.Some?) then Refused else Computed)
  ensures o.Done? ==> o.bmEcho == (if p.bm.Some? && p.bm.v.JNum? then Some(p.bm.v.r) else None) && o.massEcho == (if p.imass.Some? && p.imass.v.JNum? then Some(p.imass.v.r) else None) && o.eua == (if p.eua == None then SNum(65.0) else p.eua.v)
  ensures o.Done? ==> o.deadline == U("30 Sep ") + SText(o.year + 1)
{
  reveal Compute(); ScAll();
  if o.Done? {
    FactorEq(o.year);
    if p.cn.Some? && p.cn.v.JStr? { StripEq(p.cn.v.s); }
    DigEq(if o.year + 1 < 0 then -(o.year + 1) else o.year + 1);
  }
}
lemma PD(p: In, o: Out) requires o == Compute(p)
  ensures o.Done? ==> o.faa == (if o.status == Refused then None else if o.status != Computed then Some(0.0) else Some(SR((o.legal * OV(o.cscfApplied) * SNumV(p.bm) + (if o.defaultBasis then 0.0 else SNumV(p.prec))) * SNumV(p.imass), 1000.0)))
{
  reveal Compute();
  if o.Done? {
    assert o.status == Status(p);
    assert o.deMin == DeMin(p);
    assert o.legal == Legal(p);
    assert o.cscfApplied == CscfA(p);
    assert o.defaultBasis == UdvT(p);
    assert SNumV(p.bm) == NumOr0(p.bm);
    assert SNumV(p.imass) == NumOr0(p.imass);
    if Status(p) == Refused {
      assert o.faa == None;
    } else {
      assert o.faa == Some(Faa(p));
      if Status(p) == Computed {
        MulDivAll();
        assert OV(o.cscfApplied) == OptR(CscfA(p));
        assert (if o.defaultBasis then 0.0 else SNumV(p.prec)) == PrecT(p);
        var xm := MulM(MulM(MulM(Legal(p), OptR(CscfA(p))), NumOr0(p.bm)) + PrecT(p), NumOr0(p.imass));
        var xs := MulS(MulS(MulS(o.legal, OV(o.cscfApplied)), SNumV(p.bm)) + (if o.defaultBasis then 0.0 else SNumV(p.prec)), SNumV(p.imass));
        assert xs == xm;
        assert xs == (o.legal * OV(o.cscfApplied) * SNumV(p.bm) + (if o.defaultBasis then 0.0 else SNumV(p.prec))) * SNumV(p.imass);
        RndEq(xm, 1000.0);
        assert o.faa == Some(SR(xs, 1000.0));
      } else {
        assert Faa(p) == 0.0;
      }
    }
    assert o.faa == (if o.status == Refused then None else if o.status != Computed then Some(0.0) else Some(SR((o.legal * OV(o.cscfApplied) * SNumV(p.bm) + (if o.defaultBasis then 0.0 else SNumV(p.prec))) * SNumV(p.imass), 1000.0)));
  }
}
lemma PE(p: In, o: Out) requires o == Compute(p)
  ensures o.Done? ==> o.gross == (if o.status == Refused then None else Some(if o.deMin then 0.0 else SR(SN(p.e, 0.0) - OV(o.faa), 1000.0)))
  ensures o.Done? ==> o.credit == (if o.status == Refused then None else Some(if o.deMin then 0.0 else SMin(SR(MulM(SN(p.origin, 0.0), SN(p.e, 0.0)), 100.0), SR(MulM(SMax(0.0, OV(o.gross)), SN(p.eua, 65.0)), 100.0))))
  ensures o.Done? ==> o.net == (if o.status == Refused then None else Some(if o.deMin then 0.0 else SMax(0.0, SR(MulM(OV(o.gross), SN(p.eua, 65.0)) - OV(o.credit), 100.0))))
  ensures o.Done? ==> o.certs == (if o.status == Refused then None else Some(if !o.deMin && SN(p.eua, 65.0) > 0.0 then SCeil(DivM(OV(o.net), SN(p.eua, 65.0))) else 0))
{
  reveal Compute();
  if o.Done? {
    assert o.status == Status(p);
    assert o.deMin == DeMin(p);
    SNEq(p.e, 0.0); SNEq(p.eua, 65.0); SNEq(p.origin, 0.0);
    if Status(p) == Refused {
      assert o.gross == None && o.credit == None && o.net == None && o.certs == None;
    } else {
      ScAll(); MulDivAll(); CeilAll();
      assert OV(o.gross) == Signed(p) && OV(o.credit) == Credit(p) && OV(o.net) == Net(p) && o.certs == Some(Certs(p));
      if DeMin(p) {
        assert Signed(p) == 0.0 && Credit(p) == 0.0 && Net(p) == 0.0 && Certs(p) == 0;
      } else {
        RndEq(EE(p) - Faa(p), 1000.0); RndEq(MulM(OO(p), EE(p)), 100.0); RndEq(MulM(Max(0.0, Signed(p)), PP(p)), 100.0); RndEq(MulM(Signed(p), PP(p)) - Credit(p), 100.0);
        assert OV(o.gross) == SR(SN(p.e, 0.0) - OV(o.faa), 1000.0);
        assert OV(o.credit) == SMin(SR(MulM(SN(p.origin, 0.0), SN(p.e, 0.0)), 100.0), SR(MulM(SMax(0.0, OV(o.gross)), SN(p.eua, 65.0)), 100.0));
        assert OV(o.net) == SMax(0.0, SR(MulM(OV(o.gross), SN(p.eua, 65.0)) - OV(o.credit), 100.0));
      }
    }
  }
}
lemma PB(p: In, o: Out) requires o == Compute(p)
  ensures o.Done? ==> |o.rows| == (if o.deMin || o.status == Refused then 0 else |SEs(p.sched)|)
  ensures o.Done? ==> forall i :: 0 <= i < |o.rows| ==> o.rows[i].quarter == SEs(p.sched)[i].q && o.rows[i].qPrice == (if o.quarterly then SQPrice(p.qavg, SEs(p.sched)[i].q) else o.eua)
  ensures o.Done? ==> forall i :: 0 <= i < |o.rows| ==> o.rows[i].qLiab == SMax(0.0, SR(MulS(SV0(SEs(p.sched)[i].em) - (if STot(SEs(p.sched)) > 0.0 then DivS(MulS(OV(o.faa), SV0(SEs(p.sched)[i].em)), STot(SEs(p.sched))) else 0.0), SV0(if o.rows[i].qPrice == SNull then o.eua else o.rows[i].qPrice)) - DivS(OV(o.credit), |o.rows| as real), 100.0))
  ensures o.Done? ==> forall i :: 0 <= i < |o.rows| ==> o.rows[i].cum == (if i == 0 then 0 else o.rows[i - 1].cum) + (if SV0(if o.rows[i].qPrice == SNull then o.eua else o.rows[i].qPrice) > 0.0 then SCeil(DivS(o.rows[i].qLiab, SV0(if o.rows[i].qPrice == SNull then o.eua else o.rows[i].qPrice))) else 0)
  ensures o.Done? ==> forall i :: 0 <= i < |o.rows| ==> o.rows[i].applies == o.holdApplies && o.rows[i].enforced == (o.holdApplies && (SGrace(p.teq) < 0 || SQi(o.rows[i].quarter) > SGrace(p.teq))) && o.rows[i].required == (if o.holdApplies then Some(if o.rows[i].enforced then SCeil(DivS(o.rows[i].cum as real, 2.0)) else 0) else None)
{
  reveal Compute();
  if o.Done? && |o.rows| > 0 {
    var es := SEs(p.sched); TotEq(es);
    assert o.rows == Rows(C(p), Es(p)) && Es(p) == es;
    assert C(p).faa == OV(o.faa) && C(p).credit == OV(o.credit) && C(p).euaSc == o.eua && C(p).n == |o.rows| as real && C(p).total == STot(es);
    assert C(p).quarterly == o.quarterly && C(p).hold == o.holdApplies && C(p).grace == SGrace(p.teq) && C(p).qavg == p.qavg;
    forall i | 0 <= i < |o.rows|
      ensures o.rows[i].quarter == SEs(p.sched)[i].q && o.rows[i].qPrice == (if o.quarterly then SQPrice(p.qavg, SEs(p.sched)[i].q) else o.eua)
      ensures o.rows[i].qLiab == SMax(0.0, SR(MulS(SV0(SEs(p.sched)[i].em) - (if STot(SEs(p.sched)) > 0.0 then DivS(MulS(OV(o.faa), SV0(SEs(p.sched)[i].em)), STot(SEs(p.sched))) else 0.0), SV0(if o.rows[i].qPrice == SNull then o.eua else o.rows[i].qPrice)) - DivS(OV(o.credit), |o.rows| as real), 100.0))
      ensures o.rows[i].cum == (if i == 0 then 0 else o.rows[i - 1].cum) + (if SV0(if o.rows[i].qPrice == SNull then o.eua else o.rows[i].qPrice) > 0.0 then SCeil(DivS(o.rows[i].qLiab, SV0(if o.rows[i].qPrice == SNull then o.eua else o.rows[i].qPrice))) else 0)
      ensures o.rows[i].applies == o.holdApplies && o.rows[i].enforced == (o.holdApplies && (SGrace(p.teq) < 0 || SQi(o.rows[i].quarter) > SGrace(p.teq))) && o.rows[i].required == (if o.holdApplies then Some(if o.rows[i].enforced then SCeil(DivS(o.rows[i].cum as real, 2.0)) else 0) else None)
    { RowLemma(C(p), es, i); }
  }
}
lemma PC(p: In, o: Out) requires o == Compute(p)
  ensures o.Done? ==> o.flags == (if o.tabled then [] else [OutOfTable]) + [if !(p.mass.Some? && p.mass.v.JNum?) then DmMissing else if p.sector == Some(JStr(U("electricity"))) || p.sector == Some(JStr(U("hydrogen"))) then DmSectorExcluded else if o.deMin then DmExempt else DmExceeded] + (if o.status == ZeroElec then [FaZeroElec] else if o.status == Computed && o.defaultBasis then [FaDefaultBasis] else if o.status != Refused then [] else if !(p.bm.Some? && p.bm.v.JNum? && p.bm.v.r >= 0.0) then [FaBenchMissing] else if !(p.imass.Some? && p.imass.v.JNum? && p.imass.v.r >= 0.0) then [FaMassMissing] else [FaCscfUnavailable]) + (if o.status != Refused && !o.deMin && OV(o.faa) > SN(p.e, 0.0) then [FaExceeds] else []) + (if SGrace(p.teq) >= 0 then [HoldGrace] else []) + (if |SEs(p.sched)| > 0 && !o.holdApplies then [HoldPre2027] else []) + (if o.quarterly && exists i :: 0 <= i < |o.rows| && o.rows[i].qPrice == SNull then [QFallback] else []) + (if SN(p.origin, 0.0) > 0.0 then [OriginApplied] else []) + (if SN(p.origin, 0.0) == 0.0 then [OriginUnverified] else []) + (if o.factor >= 0.485 then [HighFactor] else [])
{
  reveal Compute();
  if o.Done? {
    PB(p, o);
    forall i | 0 <= i < |o.rows| ensures !(o.rows[i].required.Some? && o.rows[i].required.v > 0 && o.rows[i].cum as real * 0.5 > o.rows[i].required.v as real) { CeilHalf(o.rows[i].cum); assert DivS(o.rows[i].cum as real, 2.0) == o.rows[i].cum as real / 2.0; }
    ScAll();
  }
}

method TwinCompute(p: In) returns (o: Out)
  ensures o.Throws? <==> p.sched == Some(SNullV)
  ensures o.Done? ==> o.year == SYr(p.yr) && o.tabled == (2026 <= o.year <= 2034) && o.quarterly == (o.year == 2026) && o.holdApplies == (o.year >= 2027)
  ensures o.Done? ==> o.factor == (if 2026 <= o.year <= 2034 then [0.025, 0.05, 0.1, 0.225, 0.485, 0.61, 0.735, 0.86, 1.0][o.year - 2026] else 1.0)
  ensures o.Done? ==> o.legal == 1.0 - o.factor && o.phaseout == 100.0 * o.legal
  ensures o.Done? ==> o.deMin == (p.mass.Some? && p.mass.v.JNum? && p.mass.v.r <= 50.0 && p.sector != Some(JStr(U("electricity"))) && p.sector != Some(JStr(U("hydrogen"))))
  ensures o.Done? ==> o.cscfApplied == (if p.cscf.Some? && p.cscf.v.JNum? then Some(p.cscf.v.r) else if 2026 <= o.year <= 2030 then Some(1.0) else None)
  ensures o.Done? ==> o.defaultBasis == (p.udv.Some? && p.udv.v != JNull && p.udv.v != JBool(false) && p.udv.v != JNum(0.0) && p.udv.v != JStr([]))
  ensures o.Done? ==> o.status == (if o.deMin then NotApplicable else if p.sector == Some(JStr(U("electricity"))) || (p.cn.Some? && p.cn.v.JStr? && SStrip(p.cn.v.s) == U("27160000")) then ZeroElec else if !(p.bm.Some? && p.bm.v.JNum? && p.bm.v.r >= 0.0 && p.imass.Some? && p.imass.v.JNum? && p.imass.v.r >= 0.0 && o.cscfApplied.Some?) then Refused else Computed)
  ensures o.Done? ==> o.faa == (if o.status == Refused then None else if o.status != Computed then Some(0.0) else Some(SR((o.legal * OV(o.cscfApplied) * SNumV(p.bm) + (if o.defaultBasis then 0.0 else SNumV(p.prec))) * SNumV(p.imass), 1000.0)))
  ensures o.Done? ==> o.gross == (if o.status == Refused then None else Some(if o.deMin then 0.0 else SR(SN(p.e, 0.0) - OV(o.faa), 1000.0)))
  ensures o.Done? ==> o.credit == (if o.status == Refused then None else Some(if o.deMin then 0.0 else SMin(SR(SN(p.origin, 0.0) * SN(p.e, 0.0), 100.0), SR(SMax(0.0, OV(o.gross)) * SN(p.eua, 65.0), 100.0))))
  ensures o.Done? ==> o.net == (if o.status == Refused then None else Some(if o.deMin then 0.0 else SMax(0.0, SR(OV(o.gross) * SN(p.eua, 65.0) - OV(o.credit), 100.0))))
  ensures o.Done? ==> o.certs == (if o.status == Refused then None else Some(if !o.deMin && SN(p.eua, 65.0) > 0.0 then SCeil(DivS(OV(o.net), SN(p.eua, 65.0))) else 0))
  ensures o.Done? ==> o.bmEcho == (if p.bm.Some? && p.bm.v.JNum? then Some(p.bm.v.r) else None) && o.massEcho == (if p.imass.Some? && p.imass.v.JNum? then Some(p.imass.v.r) else None) && o.eua == (if p.eua == None then SNum(65.0) else p.eua.v)
  ensures o.Done? ==> o.deadline == U("30 Sep ") + SText(o.year + 1)
  ensures o.Done? ==> |o.rows| == (if o.deMin || o.status == Refused then 0 else |SEs(p.sched)|)
  ensures o.Done? ==> forall i :: 0 <= i < |o.rows| ==> o.rows[i].quarter == SEs(p.sched)[i].q && o.rows[i].qPrice == (if o.quarterly then SQPrice(p.qavg, SEs(p.sched)[i].q) else o.eua)
  ensures o.Done? ==> forall i :: 0 <= i < |o.rows| ==> o.rows[i].qLiab == SMax(0.0, SR(MulS(SV0(SEs(p.sched)[i].em) - (if STot(SEs(p.sched)) > 0.0 then DivS(MulS(OV(o.faa), SV0(SEs(p.sched)[i].em)), STot(SEs(p.sched))) else 0.0), SV0(if o.rows[i].qPrice == SNull then o.eua else o.rows[i].qPrice)) - DivS(OV(o.credit), |o.rows| as real), 100.0))
  ensures o.Done? ==> forall i :: 0 <= i < |o.rows| ==> o.rows[i].cum == (if i == 0 then 0 else o.rows[i - 1].cum) + (if SV0(if o.rows[i].qPrice == SNull then o.eua else o.rows[i].qPrice) > 0.0 then SCeil(DivS(o.rows[i].qLiab, SV0(if o.rows[i].qPrice == SNull then o.eua else o.rows[i].qPrice))) else 0)
  ensures o.Done? ==> forall i :: 0 <= i < |o.rows| ==> o.rows[i].applies == o.holdApplies && o.rows[i].enforced == (o.holdApplies && (SGrace(p.teq) < 0 || SQi(o.rows[i].quarter) > SGrace(p.teq))) && o.rows[i].required == (if o.holdApplies then Some(if o.rows[i].enforced then SCeil(DivS(o.rows[i].cum as real, 2.0)) else 0) else None)
  ensures o.Done? ==> o.flags == (if o.tabled then [] else [OutOfTable]) + [if !(p.mass.Some? && p.mass.v.JNum?) then DmMissing else if p.sector == Some(JStr(U("electricity"))) || p.sector == Some(JStr(U("hydrogen"))) then DmSectorExcluded else if o.deMin then DmExempt else DmExceeded] + (if o.status == ZeroElec then [FaZeroElec] else if o.status == Computed && o.defaultBasis then [FaDefaultBasis] else if o.status != Refused then [] else if !(p.bm.Some? && p.bm.v.JNum? && p.bm.v.r >= 0.0) then [FaBenchMissing] else if !(p.imass.Some? && p.imass.v.JNum? && p.imass.v.r >= 0.0) then [FaMassMissing] else [FaCscfUnavailable]) + (if o.status != Refused && !o.deMin && OV(o.faa) > SN(p.e, 0.0) then [FaExceeds] else []) + (if SGrace(p.teq) >= 0 then [HoldGrace] else []) + (if |SEs(p.sched)| > 0 && !o.holdApplies then [HoldPre2027] else []) + (if o.quarterly && exists i :: 0 <= i < |o.rows| && o.rows[i].qPrice == SNull then [QFallback] else []) + (if SN(p.origin, 0.0) > 0.0 then [OriginApplied] else []) + (if SN(p.origin, 0.0) == 0.0 then [OriginUnverified] else []) + (if o.factor >= 0.485 then [HighFactor] else [])
{
  o := Compute(p);
  PA(p, o); PD(p, o); PE(p, o); PB(p, o); PC(p, o);
}

method TwinComputeFull(p: In) returns (o: Out)
{
  o := TwinCompute(p);
}

method AssertSpec(p: In)
{
  var o := TwinCompute(p);
  assert o.Throws? <==> p.sched == Some(SNullV);
  assert o.Done? ==> o.year == SYr(p.yr) && o.tabled == (2026 <= o.year <= 2034) && o.quarterly == (o.year == 2026) && o.holdApplies == (o.year >= 2027);
  assert o.Done? ==> o.factor == (if 2026 <= o.year <= 2034 then [0.025, 0.05, 0.1, 0.225, 0.485, 0.61, 0.735, 0.86, 1.0][o.year - 2026] else 1.0);
  assert o.Done? ==> o.legal == 1.0 - o.factor && o.phaseout == 100.0 * o.legal;
  assert o.Done? ==> o.deMin == (p.mass.Some? && p.mass.v.JNum? && p.mass.v.r <= 50.0 && p.sector != Some(JStr(U("electricity"))) && p.sector != Some(JStr(U("hydrogen"))));
  assert o.Done? ==> o.cscfApplied == (if p.cscf.Some? && p.cscf.v.JNum? then Some(p.cscf.v.r) else if 2026 <= o.year <= 2030 then Some(1.0) else None);
  assert o.Done? ==> o.defaultBasis == (p.udv.Some? && p.udv.v != JNull && p.udv.v != JBool(false) && p.udv.v != JNum(0.0) && p.udv.v != JStr([]));
  assert o.Done? ==> o.status == (if o.deMin then NotApplicable else if p.sector == Some(JStr(U("electricity"))) || (p.cn.Some? && p.cn.v.JStr? && SStrip(p.cn.v.s) == U("27160000")) then ZeroElec else if !(p.bm.Some? && p.bm.v.JNum? && p.bm.v.r >= 0.0 && p.imass.Some? && p.imass.v.JNum? && p.imass.v.r >= 0.0 && o.cscfApplied.Some?) then Refused else Computed);
  assert o.Done? ==> o.faa == (if o.status == Refused then None else if o.status != Computed then Some(0.0) else Some(SR((o.legal * OV(o.cscfApplied) * SNumV(p.bm) + (if o.defaultBasis then 0.0 else SNumV(p.prec))) * SNumV(p.imass), 1000.0)));
  assert o.Done? ==> o.gross == (if o.status == Refused then None else Some(if o.deMin then 0.0 else SR(SN(p.e, 0.0) - OV(o.faa), 1000.0)));
  assert o.Done? ==> o.credit == (if o.status == Refused then None else Some(if o.deMin then 0.0 else SMin(SR(SN(p.origin, 0.0) * SN(p.e, 0.0), 100.0), SR(SMax(0.0, OV(o.gross)) * SN(p.eua, 65.0), 100.0))));
  assert o.Done? ==> o.net == (if o.status == Refused then None else Some(if o.deMin then 0.0 else SMax(0.0, SR(OV(o.gross) * SN(p.eua, 65.0) - OV(o.credit), 100.0))));
  assert o.Done? ==> o.certs == (if o.status == Refused then None else Some(if !o.deMin && SN(p.eua, 65.0) > 0.0 then SCeil(DivS(OV(o.net), SN(p.eua, 65.0))) else 0));
  assert o.Done? ==> o.bmEcho == (if p.bm.Some? && p.bm.v.JNum? then Some(p.bm.v.r) else None) && o.massEcho == (if p.imass.Some? && p.imass.v.JNum? then Some(p.imass.v.r) else None) && o.eua == (if p.eua == None then SNum(65.0) else p.eua.v);
  assert o.Done? ==> o.deadline == U("30 Sep ") + SText(o.year + 1);
  assert o.Done? ==> |o.rows| == (if o.deMin || o.status == Refused then 0 else |SEs(p.sched)|);
  assert o.Done? ==> forall i :: 0 <= i < |o.rows| ==> o.rows[i].quarter == SEs(p.sched)[i].q && o.rows[i].qPrice == (if o.quarterly then SQPrice(p.qavg, SEs(p.sched)[i].q) else o.eua);
  assert o.Done? ==> forall i :: 0 <= i < |o.rows| ==> o.rows[i].qLiab == SMax(0.0, SR(MulS(SV0(SEs(p.sched)[i].em) - (if STot(SEs(p.sched)) > 0.0 then DivS(MulS(OV(o.faa), SV0(SEs(p.sched)[i].em)), STot(SEs(p.sched))) else 0.0), SV0(if o.rows[i].qPrice == SNull then o.eua else o.rows[i].qPrice)) - DivS(OV(o.credit), |o.rows| as real), 100.0));
  assert o.Done? ==> forall i :: 0 <= i < |o.rows| ==> o.rows[i].cum == (if i == 0 then 0 else o.rows[i - 1].cum) + (if SV0(if o.rows[i].qPrice == SNull then o.eua else o.rows[i].qPrice) > 0.0 then SCeil(DivS(o.rows[i].qLiab, SV0(if o.rows[i].qPrice == SNull then o.eua else o.rows[i].qPrice))) else 0);
  assert o.Done? ==> forall i :: 0 <= i < |o.rows| ==> o.rows[i].applies == o.holdApplies && o.rows[i].enforced == (o.holdApplies && (SGrace(p.teq) < 0 || SQi(o.rows[i].quarter) > SGrace(p.teq))) && o.rows[i].required == (if o.holdApplies then Some(if o.rows[i].enforced then SCeil(DivS(o.rows[i].cum as real, 2.0)) else 0) else None);
  assert o.Done? ==> o.flags == (if o.tabled then [] else [OutOfTable]) + [if !(p.mass.Some? && p.mass.v.JNum?) then DmMissing else if p.sector == Some(JStr(U("electricity"))) || p.sector == Some(JStr(U("hydrogen"))) then DmSectorExcluded else if o.deMin then DmExempt else DmExceeded] + (if o.status == ZeroElec then [FaZeroElec] else if o.status == Computed && o.defaultBasis then [FaDefaultBasis] else if o.status != Refused then [] else if !(p.bm.Some? && p.bm.v.JNum? && p.bm.v.r >= 0.0) then [FaBenchMissing] else if !(p.imass.Some? && p.imass.v.JNum? && p.imass.v.r >= 0.0) then [FaMassMissing] else [FaCscfUnavailable]) + (if o.status != Refused && !o.deMin && OV(o.faa) > SN(p.e, 0.0) then [FaExceeds] else []) + (if SGrace(p.teq) >= 0 then [HoldGrace] else []) + (if |SEs(p.sched)| > 0 && !o.holdApplies then [HoldPre2027] else []) + (if o.quarterly && exists i :: 0 <= i < |o.rows| && o.rows[i].qPrice == SNull then [QFallback] else []) + (if SN(p.origin, 0.0) > 0.0 then [OriginApplied] else []) + (if SN(p.origin, 0.0) == 0.0 then [OriginUnverified] else []) + (if o.factor >= 0.485 then [HighFactor] else []);
}

// ---- witness lemmas ----
