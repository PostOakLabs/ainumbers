// Exact rational model of the claims STP economics tool: input coercion, rate clamps,
// rounded costs, leakage, benefit, payback, NPV, cashflows, IRR, per-claim metrics and texts.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JNaN | JInf(pos: bool) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MInt = NoInt | AnInt(n: int)
datatype MBool = NoBool | ABool(b: bool)
datatype MReal = NoReal | AReal(r: real)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }
function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then Some(ps[0].1) else LookupPairs(ps[1..], key)
}
function Mem(x: Opt, key: seq<int>): Opt { if x.Some? && x.v.JObj? then LookupPairs(x.v.o, key) else None }
const LIMIT: int := 9007199254740992

// ---- String(v).trim() ----
predicate IsWs(c: int) {
  c == 0x09 || c == 0x0B || c == 0x0C || c == 0x20 || c == 0xA0 || c == 0xFEFF || c == 0x0A || c == 0x0D || c == 0x2028 || c == 0x2029
  || c == 0x1680 || (0x2000 <= c <= 0x200A) || c == 0x202F || c == 0x205F || c == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
function Trim(s: seq<int>): seq<int> { TrimR(TrimL(s)) }
function IntStr(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else IntStr(n / 10) + [48 + n % 10] }
function NumStr(n: int): seq<int> { if n >= 0 then IntStr(n) else U("-") + IntStr(-n) }

datatype SR = SOk(t: seq<int>) | SNo
// String(v); SNo where the text would need JavaScript's formatting of a number that is not an integer up to 2^53.
function Str(v: J): SR decreases v, 1 {
  match v
  case JNull => SOk(U("null"))
  case JBool(b) => SOk(if b then U("true") else U("false"))
  case JNum(r) => if r == r.Floor as real && -LIMIT <= r.Floor <= LIMIT then SOk(NumStr(r.Floor)) else SNo
  case JNaN => SOk(U("NaN"))
  case JInf(pos) => SOk(if pos then U("Infinity") else U("-Infinity"))
  case JStr(s) => SOk(s)
  case JArr(a) => Join(a)
  case JObj(_) => SOk(U("[object Object]"))
}
function Join(a: seq<J>): SR decreases a, 0 {
  if |a| == 0 then SOk([])
  else
    var h := if a[0] == JNull then SOk([]) else Str(a[0]);
    var t := Join(a[1..]);
    if h.SNo? || t.SNo? then SNo else SOk(h.t + (if |a| > 1 then U(",") else []) + t.t)
}

// ---- Number(v) ----
datatype NV = NFin(d: real) | NInf | NNaN | NNo
predicate IsDigit(c: int) { 48 <= c <= 57 }
function Digits(s: seq<int>): int requires forall i :: 0 <= i < |s| ==> IsDigit(s[i]) decreases |s| ensures Digits(s) >= 0 { if |s| == 0 then 0 else assert IsDigit(s[|s| - 1]); assert forall i :: 0 <= i < |s| - 1 ==> s[..|s| - 1][i] == s[i]; 10 * Digits(s[..|s| - 1]) + (s[|s| - 1] - 48) }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function HexVal(c: int): int { if IsDigit(c) then c - 48 else if 97 <= c <= 102 then c - 87 else if 65 <= c <= 70 then c - 55 else -1 }
function Radix(s: seq<int>, b: nat): int requires b >= 2 && forall i :: 0 <= i < |s| ==> 0 <= HexVal(s[i]) < b decreases |s| { if |s| == 0 then 0 else b * Radix(s[..|s| - 1], b) + HexVal(s[|s| - 1]) }
function Pow10(n: nat): nat decreases n ensures Pow10(n) >= 1 { if n == 0 then 1 else 10 * Pow10(n - 1) }
function Find(s: seq<int>, c: int): int decreases |s| ensures -1 <= Find(s, c) < |s| { if |s| == 0 then -1 else if s[0] == c then 0 else var k := Find(s[1..], c); if k < 0 then -1 else k + 1 }
function b0(s: seq<int>): seq<int> { s }
function FindE(b: seq<int>): int { var a := Find(b, 101); var c := Find(b, 69); if a < 0 then c else if c < 0 then a else if a < c then a else c }
function AbsR(x: real): real { if x < 0.0 then -x else x }
// The smallest size that Number() rounds to Infinity: 2^1024 - 2^970.
const OVF: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0
// A StringNumericLiteral that is decimal: [+-]? (digits [. digits?] | . digits) ([eE] [+-]? digits)?
function Decimal(s: seq<int>): NV {
  var sign := if |s| > 0 && s[0] == 45 then -1 else 1;
  var b := if |s| > 0 && (s[0] == 43 || s[0] == 45) then s[1..] else b0(s);
  var ei := FindE(b);
  var mant := if ei >= 0 then b[..ei] else b;
  var ex := if ei >= 0 then b[ei + 1..] else [];
  var dot := Find(mant, 46);
  var ip := if dot >= 0 then mant[..dot] else mant;
  var fp := if dot >= 0 then mant[dot + 1..] else [];
  var esign := if |ex| > 0 && ex[0] == 45 then -1 else 1;
  var ed := if |ex| > 0 && (ex[0] == 43 || ex[0] == 45) then ex[1..] else ex;
  if b == U("Infinity") then NInf
  else if !(AllDigits(ip) && AllDigits(fp) && |ip| + |fp| > 0 && (ei < 0 || (|ed| > 0 && AllDigits(ed)))) then NNaN
  else
    var m := Digits(ip + fp);
    var e := if ei >= 0 then esign * Digits(ed) else 0;
    var p := e - |fp|;
    if m == 0 then NFin(0.0)
    else if p > 400 then NInf
    else if p < -800 then NNo
    else var r := (sign * m) as real * (if p >= 0 then Pow10(p) as real else 1.0 / Pow10(-p) as real);
      if AbsR(r) >= OVF then NInf else NFin(r)
}
function StrNum(s0: seq<int>): NV {
  var s := Trim(s0);
  if |s| == 0 then NFin(0.0)
  else if |s| > 2 && s[0] == 48 && (s[1] == 120 || s[1] == 88) then (if forall i :: 2 <= i < |s| ==> 0 <= HexVal(s[i]) < 16 then NFin(Radix(s[2..], 16) as real) else NNaN)
  else if |s| > 2 && s[0] == 48 && (s[1] == 111 || s[1] == 79) then (if forall i :: 2 <= i < |s| ==> 0 <= HexVal(s[i]) < 8 then NFin(Radix(s[2..], 8) as real) else NNaN)
  else if |s| > 2 && s[0] == 48 && (s[1] == 98 || s[1] == 66) then (if forall i :: 2 <= i < |s| ==> 0 <= HexVal(s[i]) < 2 then NFin(Radix(s[2..], 2) as real) else NNaN)
  else Decimal(s)
}
function Number(v: J): NV {
  match v
  case JNull => NFin(0.0)
  case JBool(b) => NFin(if b then 1.0 else 0.0)
  case JNum(r) => NFin(r)
  case JNaN => NNaN
  case JInf(_) => NInf
  case JStr(s) => StrNum(s)
  case JArr(a) => var t := Join(a); if t.SNo? then NNo else StrNum(t.t)
  case JObj(_) => NNaN
}

// ---- isMissing(v) and num(v, fallback) ----
// isMissing: absent, null, a blank text, or Number(v) not finite.
predicate Missing(x: Opt) {
  x.None? || x.v == JNull || (x.v.JStr? && |Trim(x.v.s)| == 0) || Number(x.v).NNaN? || Number(x.v).NInf?
}
// A nonzero text number below the double range, which Number() rounds to 0.
predicate Tiny(x: Opt) { x.Some? && Number(x.v).NNo? }

// _finite(pp[k], fb): fallback when absent or Number() is not finite; else the exact value.
// null reads as 0, a blank text reads as 0 (Number('') is 0), a tiny text number reads as 0.
function F(pp: Opt, k: string, fb: real): real {
  var x := Mem(pp, U(k));
  if x.None? then fb
  else match Number(x.v)
    case NFin(d) => d
    case NNaN => fb
    case NInf => fb
    case NNo => 0.0
}

datatype MOptReal = NoR | YesR(r: real)
datatype Cash = Cash(year: int, cashflow: real, discounted_cashflow: real)
datatype Out = Out(
  current_stp_claims: int, target_stp_claims: int, current_manual_claims: int, target_manual_claims: int,
  current_annual_cost: real, target_annual_cost: real, annual_handling_savings: real,
  leakage_increase: real, leakage_reduction: real, net_leakage_impact: real,
  net_annual_benefit: real, payback_years: MOptReal, npv: real, irr_pct: MOptReal,
  current_avg_cost_per_claim: real, target_avg_cost_per_claim: real, cost_reduction_per_claim: real, cost_reduction_pct: real,
  stp_rate_improvement_ppt: real, projection_years: int, discount_rate_pct: real,
  annual_cashflows: seq<Cash>, table_version: seq<int>, table_source: seq<int>, regulatory_basis: seq<int>, pii_note: seq<int>, not_legal_advice: seq<int>)

// ---- rounding ----
// Math.round: the whole number nearest to x, halves rounded up.
function RD(x: real): int { (x + 0.5).Floor }
// _round2: Math.round(x * 100) / 100.
function R2(x: real): real { (RD(x * 100.0) as real) / 100.0 }
function Clamp(x: real, lo: real, hi: real): real { if x < lo then lo else if x > hi then hi else x }
function Pow(base: real, y: nat): real decreases y { if y == 0 then 1.0 else Pow(base, y - 1) * base }
function SafePow(base: real, y: nat): real
{ if Pow(base, y) == 0.0 then 1.0 else Pow(base, y) }

// ---- input readings ----
function Vol(pp: Opt): real { F(pp, "annual_claims_volume", 0.0) }
function Cur(pp: Opt): real { Clamp(F(pp, "current_stp_rate_pct", 0.0), 0.0, 100.0) }
function Tgt(pp: Opt): real { Clamp(F(pp, "target_stp_rate_pct", 0.0), 0.0, 100.0) }
function Mc(pp: Opt): real { F(pp, "manual_handling_cost", 0.0) }
function Ac(pp: Opt): real { F(pp, "automated_handling_cost", 0.0) }
function Impl(pp: Opt): real { F(pp, "implementation_cost", 0.0) }
function Lic(pp: Opt): real { F(pp, "annual_license_cost", 0.0) }
function Lm(pp: Opt): real { F(pp, "leakage_rate_manual_pct", 0.0) }
function Ls(pp: Opt): real { F(pp, "leakage_rate_stp_pct", 0.0) }
function Avg(pp: Opt): real { F(pp, "average_claim_payment", 0.0) }
function DrPct(pp: Opt): real { F(pp, "discount_rate_pct", 10.0) }
function Py(pp: Opt): int { var r := RD(F(pp, "projection_years", 5.0)); if r < 1 then 1 else if r > 20 then 20 else r }

// ---- the model ----
function StpClaims(vol: real, rate: real): int { RD(vol * rate / 100.0) }
function ManualClaims(vol: real, stp: int): int { RD(vol - (stp as real)) }
function Cost(stp: int, man: int, auto: real, mc: real, lic: real): real { R2((stp as real) * auto + (man as real) * mc + lic) }
function Leak(delta: int, avg: real, pct: real): real { if avg > 0.0 then R2((delta as real) * avg * pct / 100.0) else 0.0 }
function CurStp(pp: Opt): int { StpClaims(Vol(pp), Cur(pp)) }
function TgtStp(pp: Opt): int { StpClaims(Vol(pp), Tgt(pp)) }
function CurMan(pp: Opt): int { ManualClaims(Vol(pp), CurStp(pp)) }
function TgtMan(pp: Opt): int { ManualClaims(Vol(pp), TgtStp(pp)) }
function Inc(pp: Opt): int { TgtStp(pp) - CurStp(pp) }
function Dec(pp: Opt): int { CurMan(pp) - TgtMan(pp) }
function CurCost(pp: Opt): real { Cost(CurStp(pp), CurMan(pp), Ac(pp), Mc(pp), Lic(pp)) }
function TgtCost(pp: Opt): real { Cost(TgtStp(pp), TgtMan(pp), Ac(pp), Mc(pp), Lic(pp)) }
function Savings(pp: Opt): real { R2(CurCost(pp) - TgtCost(pp)) }
function LeakInc(pp: Opt): real { Leak(Inc(pp), Avg(pp), Ls(pp)) }
function LeakDec(pp: Opt): real { Leak(Dec(pp), Avg(pp), Lm(pp)) }
function NetLeak(pp: Opt): real { R2(LeakDec(pp) - LeakInc(pp)) }
function Benefit(pp: Opt): real { R2(Savings(pp) + NetLeak(pp)) }
function Payback(pp: Opt): MOptReal { if Benefit(pp) > 0.0 then YesR(R2(Impl(pp) / Benefit(pp))) else NoR }
// npv: starts at -implementation_cost, adds each rounded discounted cashflow, rounds once at the end.
function Acc(impl: real, cf: real, base: real, n: nat, yr: nat, fuel: nat): real decreases fuel {
  if fuel == 0 || yr > n then -impl else R2(cf / SafePow(base, yr)) + Acc(impl, cf, base, n, yr + 1, fuel - 1)
}
opaque function Npv(pp: Opt): real { R2(Acc(Impl(pp), R2(Benefit(pp)), 1.0 + DrPct(pp) / 100.0, Py(pp) as nat, 1, Py(pp) as nat)) }
function CFs(cf: real, base: real, n: nat, yr: nat, fuel: nat): seq<Cash> decreases fuel {
  if fuel == 0 || yr > n then [] else [Cash(yr as int, cf, R2(cf / SafePow(base, yr)))] + CFs(cf, base, n, yr + 1, fuel - 1)
}
opaque function Cashflows(pp: Opt): seq<Cash> { CFs(R2(Benefit(pp)), 1.0 + DrPct(pp) / 100.0, Py(pp) as nat, 1, Py(pp) as nat) }
// Present value of the annuity at annual rate r over `years`.
function PV(cf: real, r: real, years: nat): real { if r == 0.0 then cf * (years as real) else cf * (1.0 - 1.0 / SafePow(1.0 + r, years)) / r }
// Bisection: lo = -0.99, hi = 100, at most 60 midpoints, stop when hi - lo < 1e-8.
function Bis(impl: real, cf: real, years: nat, lo: real, hi: real, i: nat): real decreases 60 - i {
  var m := (lo + hi) / 2.0;
  var pv := PV(cf, m, years);
  var nlo := if pv > impl then m else lo;
  var nhi := if pv > impl then hi else m;
  if i >= 59 || nhi - nlo < 0.00000001 then m else Bis(impl, cf, years, nlo, nhi, i + 1)
}
function IrrMid(pp: Opt): real { Bis(Impl(pp), Benefit(pp), Py(pp) as nat, -0.99, 100.0, 0) }
opaque function Irr(pp: Opt): MOptReal { if Impl(pp) > 0.0 && Benefit(pp) > 0.0 then YesR((RD(IrrMid(pp) * 10000.0) as real) / 100.0) else NoR }
function CurAvg(pp: Opt): real { if Vol(pp) > 0.0 then R2(CurCost(pp) / Vol(pp)) else 0.0 }
function TgtAvg(pp: Opt): real { if Vol(pp) > 0.0 then R2(TgtCost(pp) / Vol(pp)) else 0.0 }
function CostRed(pp: Opt): real { R2(CurAvg(pp) - TgtAvg(pp)) }
function CostRedPct(pp: Opt): real { if CurAvg(pp) > 0.0 then R2(CostRed(pp) / CurAvg(pp) * 100.0) else 0.0 }
function StpImpr(pp: Opt): real { R2(Tgt(pp) - Cur(pp)) }
const TABLE_VERSION: seq<int> := U("CLAIMS-STP-ECONOMICS-V1.0-2025")
const TABLE_SOURCE: seq<int> := U("McKinsey Insurance 2024 (claims automation ROI benchmarks); Accenture Claims Transformation 2025; Majesco Claims Technology Survey 2024; NAIC Claims Process Innovation Working Group 2023.")
const REG_BASIS: seq<int> := U("NAIC Claims Process Innovation Working Group (2023); IAIS ComFrame (proportionality in claims governance). STP automation economics benchmarks per McKinsey Insurance 2024 and Majesco Claims Technology Survey 2024.")
const PII_NOTE: seq<int> := U("ZERO PII: aggregate portfolio metrics and cost inputs only. No claimant, policyholder, or claim-event personal data enters this kernel.")
const NLA: seq<int> := U("Not legal, actuarial, or investment advice. STP investment decisions require enterprise business case review and actuarial sign-off on leakage assumptions.")

method TwinCompute(pp: Opt) returns (o: Out)
  // current_stp_claims
  ensures o.current_stp_claims == RD(Vol(pp) * Cur(pp) / 100.0)
  // target_stp_claims
  ensures o.target_stp_claims == RD(Vol(pp) * Tgt(pp) / 100.0)
  // current_manual_claims
  ensures o.current_manual_claims == RD(Vol(pp) - (o.current_stp_claims as real))
  // target_manual_claims
  ensures o.target_manual_claims == RD(Vol(pp) - (o.target_stp_claims as real))
  // current_annual_cost
  ensures o.current_annual_cost == Cost(o.current_stp_claims, o.current_manual_claims, Ac(pp), Mc(pp), Lic(pp))
  // target_annual_cost
  ensures o.target_annual_cost == Cost(o.target_stp_claims, o.target_manual_claims, Ac(pp), Mc(pp), Lic(pp))
  // annual_handling_savings
  ensures o.annual_handling_savings == R2(o.current_annual_cost - o.target_annual_cost)
  // leakage_increase
  ensures o.leakage_increase == Leak(o.target_stp_claims - o.current_stp_claims, Avg(pp), Ls(pp))
  // leakage_reduction
  ensures o.leakage_reduction == Leak(o.current_manual_claims - o.target_manual_claims, Avg(pp), Lm(pp))
  // net_leakage_impact
  ensures o.net_leakage_impact == R2(o.leakage_reduction - o.leakage_increase)
  // net_annual_benefit
  ensures o.net_annual_benefit == R2(o.annual_handling_savings + o.net_leakage_impact)
  // payback_years
  ensures o.payback_years == (if o.net_annual_benefit > 0.0 then YesR(R2(Impl(pp) / o.net_annual_benefit)) else NoR)
  // npv
  ensures o.npv == Npv(pp)
  // irr_pct
  ensures o.irr_pct == Irr(pp)
  // current_avg_cost_per_claim
  ensures o.current_avg_cost_per_claim == (if Vol(pp) > 0.0 then R2(o.current_annual_cost / Vol(pp)) else 0.0)
  // target_avg_cost_per_claim
  ensures o.target_avg_cost_per_claim == (if Vol(pp) > 0.0 then R2(o.target_annual_cost / Vol(pp)) else 0.0)
  // cost_reduction_per_claim
  ensures o.cost_reduction_per_claim == R2(o.current_avg_cost_per_claim - o.target_avg_cost_per_claim)
  // cost_reduction_pct
  ensures o.cost_reduction_pct == (if o.current_avg_cost_per_claim > 0.0 then R2(o.cost_reduction_per_claim / o.current_avg_cost_per_claim * 100.0) else 0.0)
  // stp_rate_improvement_ppt
  ensures o.stp_rate_improvement_ppt == R2(Tgt(pp) - Cur(pp))
  // projection_years
  ensures o.projection_years == Py(pp)
  // discount_rate_pct
  ensures o.discount_rate_pct == DrPct(pp)
  // annual_cashflows
  ensures o.annual_cashflows == Cashflows(pp)
  // table_version
  ensures o.table_version == TABLE_VERSION
  // table_source
  ensures o.table_source == TABLE_SOURCE
  // regulatory_basis
  ensures o.regulatory_basis == REG_BASIS
  // pii_note
  ensures o.pii_note == PII_NOTE
  // not_legal_advice
  ensures o.not_legal_advice == NLA
{
  hide *;
  var current_stp_claims := RD(Vol(pp) * Cur(pp) / 100.0);
  var target_stp_claims := RD(Vol(pp) * Tgt(pp) / 100.0);
  var current_manual_claims := RD(Vol(pp) - (current_stp_claims as real));
  var target_manual_claims := RD(Vol(pp) - (target_stp_claims as real));
  var current_annual_cost := Cost(current_stp_claims, current_manual_claims, Ac(pp), Mc(pp), Lic(pp));
  var target_annual_cost := Cost(target_stp_claims, target_manual_claims, Ac(pp), Mc(pp), Lic(pp));
  var annual_handling_savings := R2(current_annual_cost - target_annual_cost);
  var leakage_increase := Leak(target_stp_claims - current_stp_claims, Avg(pp), Ls(pp));
  var leakage_reduction := Leak(current_manual_claims - target_manual_claims, Avg(pp), Lm(pp));
  var net_leakage_impact := R2(leakage_reduction - leakage_increase);
  var net_annual_benefit := R2(annual_handling_savings + net_leakage_impact);
  var payback_years := (if net_annual_benefit > 0.0 then YesR(R2(Impl(pp) / net_annual_benefit)) else NoR);
  var current_avg_cost_per_claim := (if Vol(pp) > 0.0 then R2(current_annual_cost / Vol(pp)) else 0.0);
  var target_avg_cost_per_claim := (if Vol(pp) > 0.0 then R2(target_annual_cost / Vol(pp)) else 0.0);
  var cost_reduction_per_claim := R2(current_avg_cost_per_claim - target_avg_cost_per_claim);
  var cost_reduction_pct := (if current_avg_cost_per_claim > 0.0 then R2(cost_reduction_per_claim / current_avg_cost_per_claim * 100.0) else 0.0);
  o := Out(current_stp_claims, target_stp_claims, current_manual_claims, target_manual_claims, current_annual_cost, target_annual_cost, annual_handling_savings, leakage_increase, leakage_reduction, net_leakage_impact, net_annual_benefit, payback_years, Npv(pp), Irr(pp), current_avg_cost_per_claim, target_avg_cost_per_claim, cost_reduction_per_claim, cost_reduction_pct, R2(Tgt(pp) - Cur(pp)), Py(pp), DrPct(pp), Cashflows(pp), TABLE_VERSION, TABLE_SOURCE, REG_BASIS, PII_NOTE, NLA);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.current_stp_claims == RD(Vol(pp) * Cur(pp) / 100.0);
  assert o.target_stp_claims == RD(Vol(pp) * Tgt(pp) / 100.0);
  assert o.current_manual_claims == RD(Vol(pp) - (o.current_stp_claims as real));
  assert o.target_manual_claims == RD(Vol(pp) - (o.target_stp_claims as real));
  assert o.current_annual_cost == Cost(o.current_stp_claims, o.current_manual_claims, Ac(pp), Mc(pp), Lic(pp));
  assert o.target_annual_cost == Cost(o.target_stp_claims, o.target_manual_claims, Ac(pp), Mc(pp), Lic(pp));
  assert o.annual_handling_savings == R2(o.current_annual_cost - o.target_annual_cost);
  assert o.leakage_increase == Leak(o.target_stp_claims - o.current_stp_claims, Avg(pp), Ls(pp));
  assert o.leakage_reduction == Leak(o.current_manual_claims - o.target_manual_claims, Avg(pp), Lm(pp));
  assert o.net_leakage_impact == R2(o.leakage_reduction - o.leakage_increase);
  assert o.net_annual_benefit == R2(o.annual_handling_savings + o.net_leakage_impact);
  assert o.payback_years == (if o.net_annual_benefit > 0.0 then YesR(R2(Impl(pp) / o.net_annual_benefit)) else NoR);
  assert o.npv == Npv(pp);
  assert o.irr_pct == Irr(pp);
  assert o.current_avg_cost_per_claim == (if Vol(pp) > 0.0 then R2(o.current_annual_cost / Vol(pp)) else 0.0);
  assert o.target_avg_cost_per_claim == (if Vol(pp) > 0.0 then R2(o.target_annual_cost / Vol(pp)) else 0.0);
  assert o.cost_reduction_per_claim == R2(o.current_avg_cost_per_claim - o.target_avg_cost_per_claim);
  assert o.cost_reduction_pct == (if o.current_avg_cost_per_claim > 0.0 then R2(o.cost_reduction_per_claim / o.current_avg_cost_per_claim * 100.0) else 0.0);
  assert o.stp_rate_improvement_ppt == R2(Tgt(pp) - Cur(pp));
  assert o.projection_years == Py(pp);
  assert o.discount_rate_pct == DrPct(pp);
  assert o.annual_cashflows == Cashflows(pp);
  assert o.table_version == TABLE_VERSION;
  assert o.table_source == TABLE_SOURCE;
  assert o.regulatory_basis == REG_BASIS;
  assert o.pii_note == PII_NOTE;
  assert o.not_legal_advice == NLA;
}

// ---- Witnesses ----
function MapU(xs: seq<(string, J)>): seq<(seq<int>, J)> decreases |xs| { if |xs| == 0 then [] else [(U(xs[0].0), xs[0].1)] + MapU(xs[1..]) }
function ObjJ(xs: seq<(string, J)>): Opt { Some(JObj(MapU(xs))) }
// 1000 claims, STP rate 20% to 40%, manual $100, automated $20, implementation $10,000, license $1,000, leakage 10%/5%, avg payment $500, no discount, 5 years.
function WPos(): Opt { ObjJ([("annual_claims_volume", JNum(1000.0)), ("current_stp_rate_pct", JNum(20.0)), ("target_stp_rate_pct", JNum(40.0)), ("manual_handling_cost", JNum(100.0)), ("automated_handling_cost", JNum(20.0)), ("implementation_cost", JNum(10000.0)), ("annual_license_cost", JNum(1000.0)), ("leakage_rate_manual_pct", JNum(10.0)), ("leakage_rate_stp_pct", JNum(5.0)), ("average_claim_payment", JNum(500.0)), ("discount_rate_pct", JNum(0.0)), ("projection_years", JNum(5.0))]) }

lemma WitnessPositiveBenefit()
  ensures Vol(ObjJ([("annual_claims_volume", JNum(1000.0))])) == 1000.0
  ensures StpClaims(1000.0, 20.0) == 200 && StpClaims(1000.0, 40.0) == 400
  ensures Cost(200, 800, 20.0, 100.0, 1000.0) == 85000.0 && Cost(400, 600, 20.0, 100.0, 1000.0) == 69000.0
  ensures Leak(200, 500.0, 5.0) == 5000.0 && Leak(200, 500.0, 10.0) == 10000.0
  ensures R2(10000.0 / 21000.0) == 0.48 && R2(85000.0 / 1000.0) == 85.0 && R2(69000.0 / 1000.0) == 69.0 && R2(40.0 - 20.0) == 20.0
{
}

// Defaults: an empty request reads every input as 0 except discount 10% and 5 years.
lemma WitnessDefaults()
  ensures Vol(ObjJ([])) == 0.0 && F(ObjJ([]), "discount_rate_pct", 10.0) == 10.0 && F(ObjJ([]), "projection_years", 5.0) == 5.0
  ensures F(ObjJ([("discount_rate_pct", JNull)]), "discount_rate_pct", 10.0) == 0.0
  ensures F(ObjJ([("projection_years", JStr(U("")))]), "projection_years", 5.0) == 0.0
  ensures Leak(0, 0.0, 5.0) == 0.0
{
}
