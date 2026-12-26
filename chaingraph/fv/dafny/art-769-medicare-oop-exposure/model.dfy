// Dafny model of compute() for art-769-medicare-oop-exposure.
// Inputs are JSON values; an absent field is None. Text is a sequence of UTF-16 code units.
// All arithmetic is on exact integers. The kernel works in integer cents that stay below 2^53,
// so its doubles hold every value exactly and its divisions round as exact integer division does.

datatype J = JUndef | JNull | JBool(b: bool) | JNaN | JInf | JNegInf | JNum(r: real, txt: seq<int>) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(plain: bool, o: seq<(seq<int>, J)>) | JOther(ty: seq<int>)

// Text written in the model as a string literal, as UTF-16 code units (every such literal is ASCII).
function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

datatype Opt = None | Some(v: J)
datatype MText = NoText | AText(t: seq<int>)
datatype MInt = NoInt | AnInt(n: int)
datatype MNum = NoNum | ANum(r: real)

datatype Year = Year(aded: int, a6190: int, res: int, lrd: int, snfc: int, full: int, per: int, bded: int, bc: int, dmax: int, cap: int, dc: int, btier: seq<int>, dtier: seq<int>)
datatype MYear = NoYear | AYear(y: Year)
datatype Sc = Sc(a: int, snf: int, b: int, d: int, med: int, ceil: MInt, prem: int, tex: int, twp: int, mon: int, res: int, beyond: int, unl: bool, snfb: bool, fb: bool)
datatype Usd = Usd(routine: seq<int>, rough: seq<int>, worst: seq<int>, monthly: seq<int>, medical: seq<int>, ceiling: MText, spread: seq<int>)
datatype MUsd = NoUsd | AUsd(u: Usd)
datatype Out = Out(py: MNum, cov: MText, tier: MInt, valid: bool, errors: seq<seq<int>>, sc: seq<Sc>, spread: int, unl: bool, ddIn: MInt, ddEff: int, ddClamp: bool,
  params: MYear, ma: seq<int>, mult: real, reg: seq<int>, scope: seq<int>, warnings: seq<seq<int>>, usd: MUsd)

const Y2026: Year := Year(173600, 43400, 86800, 60, 21700, 20, 100, 28300, 2000, 61500, 210000, 2500, [20290, 28410, 40580, 52750, 64920, 68990], [0, 1450, 3750, 6040, 8330, 9100])
const Y2027: Year := Year(177600, 44400, 88800, 60, 22200, 20, 100, 29200, 2000, 70000, 240000, 2500, [20940, 29310, 41880, 54440, 67000, 71180], [0, 1540, 3970, 6400, 8830, 9640])
// plan_n_visit_copay_cents, average_visit_charge_cents, worst_case_benefit_periods, worst_case_days_per_period, worst_case_snf_days
const MA: seq<int> := [2000, 25000, 2, 30, 60]
const DEFAULT_MULT: int := 4
const MAX_SAFE: int := 9007199254740991
const MAX_CENTS: int := 10000000000
const PP_MAX_DEPTH: int := 504
const PP_MAX_ELEMENTS: int := 199000
const COVS: seq<seq<int>> := [U("OriginalOnly"), U("PlanG"), U("PlanN"), U("Advantage")]
const BAD_DOMAIN: seq<int> := U("OOP_INPUT_OUT_OF_DECLARED_DOMAIN")
const WRONG_TYPE: seq<int> := U("REFUSED_INPUT_WRONG_TYPE: policy parameters must be a plain object")
const REG: seq<int> := U("SSA 1813(a)(1)(A) Part A deductible; 1813(a)(1)(A) one-fourth coinsurance days 61-90; 1813(a)(1)(B) one-half coinsurance lifetime reserve days; 1813(a)(3) one-eighth SNF coinsurance days 21-100; SMA 1853(b)(1) Part B 20 percent after the annual deductible; SSA 1860D-2(b)(1) Part D deductible; 1860D-2(b)(4)(B) Part D annual out-of-pocket threshold; 42 CFR 422.100(f)(4) Medicare Advantage in-network MOOP; NAIC Model Regulation 651 sec. 9.1E(11) Plan N copayments.")
const SCOPE: seq<int> := U("Verify-only recomputation of Medicare cost sharing for a modelled year of utilisation. It does not track a real enrollee, does not price any actual plan, does not decide enrollment, and does not model Part B excess charges above the Medicare-approved amount, non-covered services, premiums other than Part B, Part D base premium, or any cost beyond day 150 / day 100 of SNF care. Estimate only -- not an official CMS, SSA or plan communication, and not financial, legal or tax advice.")
const COV_MSG: seq<int> := U("coverage_structure must be exactly one of \"OriginalOnly\", \"PlanG\", \"PlanN\", \"Advantage\"")
const TIER_MSG: seq<int> := U("irmaa_tier must be an integer in [0, 5] indexing the plan-year IRMAA tables")
const PCT_MSG: seq<int> := U("advantage_coinsurance_pct must be an integer in [0, 100]")
const MULT_MSG: seq<int> := U("worst_case_spend_multiplier must be an integer in [1, 100] when given")
const CENT_KEYS: seq<seq<int>> := [U("part_b_approved_charges_cents"), U("annual_drug_cost_cents"), U("part_d_deductible_cents"), U("supplemental_monthly_premium_cents"), U("advantage_moop_cents")]

function IntStr(n: nat): seq<int> decreases n { if n < 10 then ['0' as int + n] else IntStr(n / 10) + ['0' as int + n % 10] }
function SIntStr(n: int): seq<int> { if n < 0 then U("-") + IntStr(-n) else IntStr(n) }

function LookupPairs(ps: seq<(seq<int>, J)>, key: seq<int>): Opt decreases |ps| {
  if |ps| == 0 then None else if ps[0].0 == key then (if ps[0].1.JUndef? then None else Some(ps[0].1)) else LookupPairs(ps[1..], key)
}
function Get(x: Opt, key: seq<int>): Opt { if x.Some? && x.v.JObj? && x.v.plain then LookupPairs(x.v.o, key) else None }

predicate SafeInt(v: Opt) { v.Some? && v.v.JNum? && v.v.r.Floor as real == v.v.r && -MAX_SAFE <= v.v.r.Floor <= MAX_SAFE }
function IntOf(v: Opt): int { if v.Some? && v.v.JNum? then v.v.r.Floor else 0 }

// ---- The shape walk: depth, element count and unsafe integers, keys in sorted order. ----
predicate KeyLess(a: seq<int>, b: seq<int>) decreases |a| {
  if |a| == 0 then |b| > 0 else if |b| == 0 then false else a[0] < b[0] || (a[0] == b[0] && KeyLess(a[1..], b[1..]))
}
function InsIdx(o: seq<(seq<int>, J)>, j: nat, s: seq<nat>): seq<nat>
  requires j < |o| && forall i :: 0 <= i < |s| ==> s[i] < |o|
  ensures forall i :: 0 <= i < |InsIdx(o, j, s)| ==> InsIdx(o, j, s)[i] < |o|
  decreases |s|
{ if |s| == 0 then [j] else if KeyLess(o[j].0, o[s[0]].0) then [j] + s else [s[0]] + InsIdx(o, j, s[1..]) }
function SortIdx(o: seq<(seq<int>, J)>, n: nat): seq<nat>
  requires n <= |o|
  ensures forall i :: 0 <= i < |SortIdx(o, n)| ==> SortIdx(o, n)[i] < |o|
{ if n == 0 then [] else InsIdx(o, n - 1, SortIdx(o, n - 1)) }

datatype Ref = NoRef | ARef(msg: seq<int>)
function Limit(path: seq<int>, what: string): seq<int> { U("REFUSED_INPUT_HASH_LIMIT: ") + path + U(": ") + U(what) }

function Walk(v: J, path: seq<int>, depth: int, n: int): (Ref, int) decreases v, 1, 0 {
  if depth > PP_MAX_DEPTH then (ARef(Limit(path, "too_deep")), n)
  else if n + 1 > PP_MAX_ELEMENTS then (ARef(Limit(path, "too_many_values")), n + 1)
  else match v
    case JNaN => (ARef(U("REFUSED_INPUT_UNSAFE_NUMBER: ") + path + U(": non_finite")), n + 1)
    case JInf => (ARef(U("REFUSED_INPUT_UNSAFE_NUMBER: ") + path + U(": non_finite")), n + 1)
    case JNegInf => (ARef(U("REFUSED_INPUT_UNSAFE_NUMBER: ") + path + U(": non_finite")), n + 1)
    case JNum(r, _) => (if r.Floor as real == r && (r.Floor > MAX_SAFE || r.Floor < -MAX_SAFE) then ARef(U("REFUSED_INPUT_UNSAFE_NUMBER: ") + path + U(": unsafe_integer")) else NoRef, n + 1)
    case JArr(a) => WalkArr(v, a, 0, path, depth, n + 1)
    case JObj(_, o) => WalkObj(v, o, SortIdx(o, |o|), path, depth, n + 1)
    case _ => (NoRef, n + 1)
}
function WalkArr(p: J, a: seq<J>, i: nat, path: seq<int>, depth: int, n: int): (Ref, int) requires p == JArr(a) decreases p, 0, |a| - i {
  if i >= |a| then (NoRef, n) else
  var r := Walk(a[i], path + U("[") + IntStr(i) + U("]"), depth + 1, n);
  if r.0.ARef? then r else WalkArr(p, a, i + 1, path, depth, r.1)
}
function WalkObj(p: J, o: seq<(seq<int>, J)>, idx: seq<nat>, path: seq<int>, depth: int, n: int): (Ref, int)
  requires p.JObj? && p.o == o && forall i :: 0 <= i < |idx| ==> idx[i] < |o|
  decreases p, 0, |idx|
{
  if |idx| == 0 then (NoRef, n) else
  var r := Walk(o[idx[0]].1, path + U(".") + o[idx[0]].0, depth + 1, n);
  if r.0.ARef? then r else WalkObj(p, o, idx[1..], path, depth, r.1)
}

// ---- Validation, in the kernel's order. ----
function YearOf(py: Opt): MYear {
  if py.None? then AYear(Y2026)
  else if SafeInt(py) && py.v.r == 2026.0 then AYear(Y2026)
  else if SafeInt(py) && py.v.r == 2027.0 then AYear(Y2027)
  else NoYear
}
function TypeName(v: J): seq<int> { match v case JUndef => U("undefined") case JNull => U("null") case JBool(_) => U("boolean") case JNaN => U("number") case JInf => U("number") case JNegInf => U("number") case JNum(_, _) => U("number") case JStr(_) => U("string") case JOther(ty) => ty case _ => U("object") }
opaque function YearErr(py: Opt): seq<seq<int>> {
  if YearOf(py).AYear? then []
  else if py.v.JNum? then [U("plan_year ") + py.v.txt + U(" has no declared parameter entry; add one to PLAN_YEAR_PARAMS, never fall back")]
  else [U("plan_year must be a number naming a declared plan year, got ") + TypeName(py.v) + U("; never coerced")]
}
opaque function CountErr(pp: Opt, k: seq<int>, max: nat): seq<seq<int>> {
  var v := Get(pp, k);
  if !SafeInt(v) || IntOf(v) < 0 then [k + U(" must be a non-negative integer count of days or periods")]
  else if IntOf(v) > max then [k + U(" must not exceed ") + IntStr(max)] else []
}
opaque function CentErrs(pp: Opt, ks: seq<seq<int>>): seq<seq<int>> decreases |ks| {
  if |ks| == 0 then [] else
  var v := Get(pp, ks[0]);
  (if !SafeInt(v) || IntOf(v) < 0 then [ks[0] + U(" must be a non-negative integer number of CENTS")]
   else if IntOf(v) > MAX_CENTS then [ks[0] + U(" must not exceed 10000000000 cents")] else []) + CentErrs(pp, ks[1..])
}
function Validate(pp: Opt): seq<seq<int>> {
  var y := YearOf(Get(pp, U("plan_year")));
  var t := Get(pp, U("irmaa_tier"));
  var c := Get(pp, U("coverage_structure"));
  var pct := Get(pp, U("advantage_coinsurance_pct"));
  var m := Get(pp, U("worst_case_spend_multiplier"));
  YearErr(Get(pp, U("plan_year")))
  + (if c.Some? && c.v.JStr? && c.v.s in COVS then [] else [COV_MSG])
  + (if !SafeInt(t) || IntOf(t) < 0 || (y.AYear? && IntOf(t) >= |y.y.btier|) then [TIER_MSG] else [])
  + CountErr(pp, U("benefit_periods"), 100) + CountErr(pp, U("days_per_period"), 366) + CountErr(pp, U("snf_days"), 366)
  + CentErrs(pp, CENT_KEYS)
  + (if !SafeInt(pct) || IntOf(pct) < 0 || IntOf(pct) > 100 then [PCT_MSG] else [])
  + (if m.Some? && (!SafeInt(m) || IntOf(m) < 1 || IntOf(m) > 100) then [MULT_MSG] else [])
}

// ---- One scenario. ----
function RoundHalfUp(n: int, d: int): int requires d > 0 { var q := n / d; var r := n - q * d; if 2 * r >= d then q + 1 else q }
function Clamp(v: int, lo: int, hi: int): int { Max(lo, Min(hi, v)) }
function Max(a: int, b: int): int { if a >= b then a else b }
function Min(a: int, b: int): int { if a <= b then a else b }

datatype SIn = SIn(cov: seq<int>, tier: int, bp: int, days: int, snf: int, chg: int, drug: int, dd: int, supp: int, moop: int, pct: int)

opaque function Scenario(p: SIn, y: Year): Sc requires 0 <= p.tier < |y.btier| && p.tier < |y.dtier| {
  var d6190 := Clamp(p.days - 60, 0, 30);
  var resv := Clamp(p.days - 90, 0, y.lrd);
  var beyond := Max(0, p.days - (90 + y.lrd));
  var perA := if p.bp > 0 then y.aded + d6190 * y.a6190 + resv * y.res else 0;
  var partA := perA * p.bp;
  var snfDays := Clamp(p.snf - y.full, 0, y.per - y.full);
  var partSNF := snfDays * y.snfc * p.bp;
  var bAfter := Max(0, p.chg - y.bded);
  var partB := Min(y.bded, p.chg) + RoundHalfUp(bAfter * y.bc, 10000);
  var partD := Min(Max(0, Min(p.drug, p.dd)) + RoundHalfUp(Max(0, p.drug - p.dd) * y.dc, 10000), y.cap);
  var raw := RoundHalfUp((partA + partSNF + bAfter) * p.pct, 100);
  var med := if p.cov == U("OriginalOnly") then partA + partSNF + partB
    else if p.cov == U("PlanG") then y.bded
    else if p.cov == U("PlanN") then y.bded + MA[0] * RoundHalfUp(p.chg, MA[1])
    else if p.moop <= 0 then raw else Min(raw, p.moop);
  var ceil := if p.cov != U("OriginalOnly") && p.cov != U("PlanG") && p.cov != U("PlanN") && p.moop > 0 then AnInt(p.moop) else NoInt;
  var fb := p.cov != U("OriginalOnly") && p.cov != U("PlanG") && p.cov != U("PlanN") && p.moop <= 0;
  var prem := (y.btier[p.tier] + p.supp) * 12 + y.dtier[p.tier] * 12;
  var tex := med + partD;
  var twp := tex + prem;
  Sc(partA, partSNF, partB, partD, med, ceil, prem, tex, twp, RoundHalfUp(twp, 12), resv * p.bp, beyond, beyond > 0, p.snf > y.per, fb)
}

// usd(): (cents / 100).toFixed(2), exact for these sizes.
function Two(n: nat): seq<int> requires n < 100 { ['0' as int + n / 10, '0' as int + n % 10] }
function Usd2(c: int): seq<int> { var a := if c < 0 then -c else c; (if c < 0 then U("-") else []) + IntStr(a / 100) + U(".") + Two(a % 100) }

function Flags(o: Sc, cov: seq<int>, lrd: int, unl: bool): seq<seq<int>> {
  (if unl then [U("NO_ANNUAL_MEDICAL_CEILING")] else []) + (if o.unl then [U("LIFETIME_RESERVE_DAYS_EXHAUSTED")] else [])
  + (if o.res > lrd then [U("LIFETIME_RESERVE_OVERCOUNT_MODELLING_CAVEAT")] else []) + (if o.snfb then [U("SNF_DAYS_BEYOND_100_NOT_COSTED")] else [])
  + (if o.fb then [U("ADVANTAGE_MOOP_NOT_ENTERED")] else []) + (if cov == U("PlanG") then [U("PLANG_CEILING_IS_PART_B_DEDUCTIBLE_ONLY")] else [])
  + (if cov == U("PlanN") then [U("PLANN_VISIT_COUNT_ESTIMATED_NOT_COUNTED")] else [])
}

function ShapeErrors(pp: Opt): seq<seq<int>> {
  if !(pp.Some? && pp.v.JObj? && pp.v.plain) then [WRONG_TYPE] else
  var w := Walk(pp.v, U("pp"), 1, 0);
  if w.0.ARef? then [w.0.msg] else []
}

function Base(pp: Opt, errors: seq<seq<int>>): Out {
  var pyv := Get(pp, U("plan_year"));
  var py := if pyv.None? then ANum(2026.0) else if pyv.v.JNum? then ANum(pyv.v.r) else NoNum;
  var c := Get(pp, U("coverage_structure"));
  var cov := if c.Some? && c.v.JStr? && c.v.s in COVS then AText(c.v.s) else NoText;
  var t := Get(pp, U("irmaa_tier"));
  var dv := Get(pp, U("part_d_deductible_cents"));
  var mv := Get(pp, U("worst_case_spend_multiplier"));
  var mult := if mv.Some? && mv.v.JNum? then mv.v.r else DEFAULT_MULT as real;
  Out(py, cov, if SafeInt(t) then AnInt(IntOf(t)) else NoInt, |errors| == 0, errors, [], 0, false, if SafeInt(dv) then AnInt(IntOf(dv)) else NoInt, 0, false,
    NoYear, MA, mult, REG, SCOPE, [BAD_DOMAIN], NoUsd)
}

function InOf(pp: Opt, y: Year): SIn requires Get(pp, U("coverage_structure")).Some? && Get(pp, U("coverage_structure")).v.JStr? {
  SIn(Get(pp, U("coverage_structure")).v.s, IntOf(Get(pp, U("irmaa_tier"))), IntOf(Get(pp, U("benefit_periods"))), IntOf(Get(pp, U("days_per_period"))), IntOf(Get(pp, U("snf_days"))),
    IntOf(Get(pp, U("part_b_approved_charges_cents"))), IntOf(Get(pp, U("annual_drug_cost_cents"))), Min(IntOf(Get(pp, U("part_d_deductible_cents"))), y.dmax),
    IntOf(Get(pp, U("supplemental_monthly_premium_cents"))), IntOf(Get(pp, U("advantage_moop_cents"))), IntOf(Get(pp, U("advantage_coinsurance_pct"))))
}

function Full(pp: Opt): Out
  requires Validate(pp) == []
{
  ValidRanges(pp);
  var y := YearOf(Get(pp, U("plan_year"))).y;
  var mv := Get(pp, U("worst_case_spend_multiplier"));
  var mm := if mv.None? then DEFAULT_MULT else IntOf(mv);
  var p := InOf(pp, y);
  var routine := Scenario(p.(bp := 0, snf := 0), y);
  var rough := Scenario(p, y);
  var worst := Scenario(p.(bp := MA[2], days := MA[3], snf := MA[4], chg := p.chg * mm, drug := p.drug * mm), y);
  var spread := worst.twp - routine.twp;
  var unl := rough.ceil.NoInt?;
  Base(pp, []).(sc := [routine, rough, worst], spread := spread, unl := unl, ddEff := p.dd, ddClamp := IntOf(Get(pp, U("part_d_deductible_cents"))) > y.dmax, params := AYear(y),
    warnings := Flags(rough, p.cov, y.lrd, unl),
    usd := AUsd(Usd(Usd2(routine.twp), Usd2(rough.twp), Usd2(worst.twp), Usd2(rough.mon), Usd2(rough.med), if rough.ceil.AnInt? then AText(Usd2(rough.ceil.n)) else NoText, Usd2(spread))))
}

// What an empty validation list says about the input.
lemma ValidRanges(pp: Opt)
  requires Validate(pp) == []
  ensures YearOf(Get(pp, U("plan_year"))).AYear? && Get(pp, U("coverage_structure")).Some? && Get(pp, U("coverage_structure")).v.JStr? && Get(pp, U("coverage_structure")).v.s in COVS
  ensures 0 <= IntOf(Get(pp, U("irmaa_tier"))) < 6 && |YearOf(Get(pp, U("plan_year"))).y.btier| == 6 && |YearOf(Get(pp, U("plan_year"))).y.dtier| == 6
  ensures IntOf(Get(pp, U("advantage_moop_cents"))) >= 0 && IntOf(Get(pp, U("part_d_deductible_cents"))) >= 0 && IntOf(Get(pp, U("part_b_approved_charges_cents"))) >= 0 && IntOf(Get(pp, U("annual_drug_cost_cents"))) >= 0
  ensures Get(pp, U("worst_case_spend_multiplier")).Some? ==> IntOf(Get(pp, U("worst_case_spend_multiplier"))) >= 1
{
  reveal YearErr(), CountErr(), CentErrs();
  var y := YearOf(Get(pp, U("plan_year")));
  assert YearErr(Get(pp, U("plan_year"))) == [];
  assert CountErr(pp, U("benefit_periods"), 100) == [];
  var ks := CENT_KEYS;
  assert CentErrs(pp, ks) == [];
  assert CentErrs(pp, ks[1..]) == [] && CentErrs(pp, ks[1..][1..]) == [] && CentErrs(pp, ks[1..][1..][1..]) == [] && CentErrs(pp, ks[1..][1..][1..][1..]) == [];
}

opaque function Compute(pp0: Opt): Out {
  if |ShapeErrors(pp0)| > 0 then Base(Some(JObj(true, [])), ShapeErrors(pp0))
  else if |Validate(pp0)| > 0 then Base(pp0, Validate(pp0))
  else Full(pp0)
}

// ---- Specification helpers, written apart from the model's functions. ----
function SFind(ps: seq<(seq<int>, J)>, k: seq<int>): Opt decreases |ps| { if ps == [] then None else if ps[0].0 != k then SFind(ps[1..], k) else if ps[0].1.JUndef? then None else Some(ps[0].1) }
opaque function SM(pp: Opt, k: string): Opt { if pp.Some? && pp.v.JObj? && pp.v.plain then SFind(pp.v.o, U(k)) else None }
function SI(pp: Opt, k: string): int { var v := SM(pp, k); if v.Some? && v.v.JNum? then v.v.r.Floor else 0 }
predicate SSafe(v: Opt) { v.Some? && v.v.JNum? && v.v.r == v.v.r.Floor as real && v.v.r.Floor * (if v.v.r.Floor < 0 then -1 else 1) < 9007199254740992 }
function SClamp(v: int, lo: int, hi: int): int { if v < lo then lo else if v > hi then hi else v }
function SPos(v: int): int { if v < 0 then 0 else v }
function SLo(a: int, b: int): int { if a < b then a else b }
// Round half up of n / d for d > 0, as one floor division.
function SRhu(n: int, d: int): int requires d > 0 { (2 * n + d) / (2 * d) }
// The three scenarios' inputs: routine (no stay), rough (as entered), worst (two 30-day periods, 60 SNF days, spend times the multiplier).
function SMul(pp: Opt): int { if SM(pp, "worst_case_spend_multiplier").None? then 4 else SI(pp, "worst_case_spend_multiplier") }
function SBp(pp: Opt, k: int): int { if k == 0 then 0 else if k == 1 then SI(pp, "benefit_periods") else 2 }
function SDays(pp: Opt, k: int): int { if k == 2 then 30 else SI(pp, "days_per_period") }
function SSnf(pp: Opt, k: int): int { if k == 0 then 0 else if k == 1 then SI(pp, "snf_days") else 60 }
function SChg(pp: Opt, k: int): int { if k == 2 then SI(pp, "part_b_approved_charges_cents") * SMul(pp) else SI(pp, "part_b_approved_charges_cents") }
function SDrug(pp: Opt, k: int): int { if k == 2 then SI(pp, "annual_drug_cost_cents") * SMul(pp) else SI(pp, "annual_drug_cost_cents") }
function SCov(pp: Opt): seq<int> { var v := SM(pp, "coverage_structure"); if v.Some? && v.v.JStr? then v.v.s else [] }
function SDollars(c: int): seq<int> { var a := if c < 0 then -c else c; var w := a / 100; var f := a - w * 100; (if c < 0 then U("-") else []) + IntStr(w) + U(".") + IntStr(f / 10) + IntStr(f % 10) }
function SWalkMsg(pp: Opt): seq<int> { if pp.Some? && pp.v.JObj? && pp.v.plain && Walk(pp.v, U("pp"), 1, 0).0.ARef? then Walk(pp.v, U("pp"), 1, 0).0.msg else [] }
opaque predicate SShape(pp: Opt) { pp.Some? && pp.v.JObj? && pp.v.plain && Walk(pp.v, U("pp"), 1, 0).0.NoRef? }
opaque function SCount(pp: Opt, k: string, max: nat): seq<seq<int>> { if !SSafe(SM(pp, k)) || SI(pp, k) < 0 then [U(k) + U(" must be a non-negative integer count of days or periods")] else if SI(pp, k) > max then [U(k) + U(" must not exceed ") + IntStr(max)] else [] }
opaque function SCent(pp: Opt, k: string): seq<seq<int>> { if !SSafe(SM(pp, k)) || SI(pp, k) < 0 then [U(k) + U(" must be a non-negative integer number of CENTS")] else if SI(pp, k) > 10000000000 then [U(k) + U(" must not exceed 10000000000 cents")] else [] }
predicate SYearOk(pp: Opt) { SM(pp, "plan_year").None? || (SSafe(SM(pp, "plan_year")) && (SI(pp, "plan_year") == 2026 || SI(pp, "plan_year") == 2027)) }
opaque function SYearMsg(pp: Opt): seq<seq<int>> { if SYearOk(pp) then [] else if SM(pp, "plan_year").v.JNum? then [U("plan_year ") + SM(pp, "plan_year").v.txt + U(" has no declared parameter entry; add one to PLAN_YEAR_PARAMS, never fall back")] else [U("plan_year must be a number naming a declared plan year, got ") + (match SM(pp, "plan_year").v case JUndef => U("undefined") case JNull => U("null") case JBool(_) => U("boolean") case JNaN => U("number") case JInf => U("number") case JNegInf => U("number") case JStr(_) => U("string") case JOther(ty) => ty case _ => U("object")) + U("; never coerced")] }

method TwinCompute(pp: Opt) returns (o: Out)
  ensures o.valid <==> o.errors == []
  ensures o.errors == (if !(pp.Some? && pp.v.JObj? && pp.v.plain) then [U("REFUSED_INPUT_WRONG_TYPE: policy parameters must be a plain object")] else if !SShape(pp) then [SWalkMsg(pp)] else SYearMsg(pp) + (if SCov(pp) in [U("OriginalOnly"), U("PlanG"), U("PlanN"), U("Advantage")] then [] else [U("coverage_structure must be exactly one of \"OriginalOnly\", \"PlanG\", \"PlanN\", \"Advantage\"")]) + (if !SSafe(SM(pp, "irmaa_tier")) || SI(pp, "irmaa_tier") < 0 || (SYearOk(pp) && SI(pp, "irmaa_tier") > 5) then [U("irmaa_tier must be an integer in [0, 5] indexing the plan-year IRMAA tables")] else []) + SCount(pp, "benefit_periods", 100) + SCount(pp, "days_per_period", 366) + SCount(pp, "snf_days", 366) + SCent(pp, "part_b_approved_charges_cents") + SCent(pp, "annual_drug_cost_cents") + SCent(pp, "part_d_deductible_cents") + SCent(pp, "supplemental_monthly_premium_cents") + SCent(pp, "advantage_moop_cents") + (if !SSafe(SM(pp, "advantage_coinsurance_pct")) || SI(pp, "advantage_coinsurance_pct") < 0 || SI(pp, "advantage_coinsurance_pct") > 100 then [U("advantage_coinsurance_pct must be an integer in [0, 100]")] else []) + (if SM(pp, "worst_case_spend_multiplier").Some? && (!SSafe(SM(pp, "worst_case_spend_multiplier")) || SI(pp, "worst_case_spend_multiplier") < 1 || SI(pp, "worst_case_spend_multiplier") > 100) then [U("worst_case_spend_multiplier must be an integer in [1, 100] when given")] else []))
  ensures o.py == (if !SShape(pp) || SM(pp, "plan_year").None? then ANum(2026.0) else if SM(pp, "plan_year").v.JNum? then ANum(SM(pp, "plan_year").v.r) else NoNum)
  ensures o.cov == (if SShape(pp) && SCov(pp) in [U("OriginalOnly"), U("PlanG"), U("PlanN"), U("Advantage")] then AText(SCov(pp)) else NoText)
  ensures o.tier == (if SShape(pp) && SSafe(SM(pp, "irmaa_tier")) then AnInt(SI(pp, "irmaa_tier")) else NoInt) && o.ddIn == (if SShape(pp) && SSafe(SM(pp, "part_d_deductible_cents")) then AnInt(SI(pp, "part_d_deductible_cents")) else NoInt)
  ensures o.mult == (if SShape(pp) && SM(pp, "worst_case_spend_multiplier").Some? && SM(pp, "worst_case_spend_multiplier").v.JNum? then SM(pp, "worst_case_spend_multiplier").v.r else 4.0) && o.ma == [2000, 25000, 2, 30, 60] && o.reg == REG && o.scope == SCOPE
  ensures !o.valid ==> o.sc == [] && o.params == NoYear && o.usd == NoUsd && o.warnings == [U("OOP_INPUT_OUT_OF_DECLARED_DOMAIN")]
  ensures o.valid ==> |o.sc| == 3 && 0 <= SI(pp, "irmaa_tier") <= 5 && o.params == AYear(if SI(pp, "plan_year") == 2027 && SM(pp, "plan_year").Some? then Year(177600, 44400, 88800, 60, 22200, 20, 100, 29200, 2000, 70000, 240000, 2500, [20940, 29310, 41880, 54440, 67000, 71180], [0, 1540, 3970, 6400, 8830, 9640]) else Year(173600, 43400, 86800, 60, 21700, 20, 100, 28300, 2000, 61500, 210000, 2500, [20290, 28410, 40580, 52750, 64920, 68990], [0, 1450, 3750, 6040, 8330, 9100]))
  ensures o.valid ==> o.ddEff == SLo(SI(pp, "part_d_deductible_cents"), o.params.y.dmax) && (o.ddClamp <==> SI(pp, "part_d_deductible_cents") > o.params.y.dmax)
  ensures o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].a == (if SBp(pp, k) > 0 then o.params.y.aded + SClamp(SDays(pp, k) - 60, 0, 30) * o.params.y.a6190 + SClamp(SDays(pp, k) - 90, 0, 60) * o.params.y.res else 0) * SBp(pp, k)
  ensures o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].snf == SClamp(SSnf(pp, k) - 20, 0, 80) * o.params.y.snfc * SBp(pp, k) && (o.sc[k].snfb <==> SSnf(pp, k) > 100)
  ensures o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].b == SLo(o.params.y.bded, SChg(pp, k)) + SRhu(SPos(SChg(pp, k) - o.params.y.bded) * 2000, 10000)
  ensures o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].d == SLo(SLo(SDrug(pp, k), o.ddEff) + SRhu(SPos(SDrug(pp, k) - o.ddEff) * 2500, 10000), o.params.y.cap)
  ensures o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].med == (if SCov(pp) == U("OriginalOnly") then o.sc[k].a + o.sc[k].snf + o.sc[k].b else if SCov(pp) == U("PlanG") then o.params.y.bded else if SCov(pp) == U("PlanN") then o.params.y.bded + 2000 * SRhu(SChg(pp, k), 25000) else if SI(pp, "advantage_moop_cents") == 0 then SRhu((o.sc[k].a + o.sc[k].snf + SPos(SChg(pp, k) - o.params.y.bded)) * SI(pp, "advantage_coinsurance_pct"), 100) else SLo(SRhu((o.sc[k].a + o.sc[k].snf + SPos(SChg(pp, k) - o.params.y.bded)) * SI(pp, "advantage_coinsurance_pct"), 100), SI(pp, "advantage_moop_cents")))
  ensures o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].ceil == (if SCov(pp) == U("Advantage") && SI(pp, "advantage_moop_cents") != 0 then AnInt(SI(pp, "advantage_moop_cents")) else NoInt) && (o.sc[k].fb <==> SCov(pp) == U("Advantage") && SI(pp, "advantage_moop_cents") == 0)
  ensures o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].prem == 12 * (o.params.y.btier[SI(pp, "irmaa_tier")] + SI(pp, "supplemental_monthly_premium_cents") + o.params.y.dtier[SI(pp, "irmaa_tier")])
  ensures o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].tex == o.sc[k].med + o.sc[k].d && o.sc[k].twp == o.sc[k].tex + o.sc[k].prem && o.sc[k].mon == SRhu(o.sc[k].twp, 12)
  ensures o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].res == SClamp(SDays(pp, k) - 90, 0, 60) * SBp(pp, k) && o.sc[k].beyond == SPos(SDays(pp, k) - 150) && (o.sc[k].unl <==> SDays(pp, k) > 150)
  ensures o.valid ==> o.spread == o.sc[2].twp - o.sc[0].twp && (o.unl <==> o.sc[1].ceil == NoInt)
  ensures o.valid ==> o.warnings == (if o.unl then [U("NO_ANNUAL_MEDICAL_CEILING")] else []) + (if o.sc[1].unl then [U("LIFETIME_RESERVE_DAYS_EXHAUSTED")] else []) + (if o.sc[1].res > 60 then [U("LIFETIME_RESERVE_OVERCOUNT_MODELLING_CAVEAT")] else []) + (if o.sc[1].snfb then [U("SNF_DAYS_BEYOND_100_NOT_COSTED")] else []) + (if o.sc[1].fb then [U("ADVANTAGE_MOOP_NOT_ENTERED")] else []) + (if SCov(pp) == U("PlanG") then [U("PLANG_CEILING_IS_PART_B_DEDUCTIBLE_ONLY")] else []) + (if SCov(pp) == U("PlanN") then [U("PLANN_VISIT_COUNT_ESTIMATED_NOT_COUNTED")] else [])
  ensures o.valid ==> o.usd == AUsd(Usd(SDollars(o.sc[0].twp), SDollars(o.sc[1].twp), SDollars(o.sc[2].twp), SDollars(o.sc[1].mon), SDollars(o.sc[1].med), if o.sc[1].ceil.AnInt? then AText(SDollars(o.sc[1].ceil.n)) else NoText, SDollars(o.spread)))
{
  o := Compute(pp);
  G1(pp);
  G2(pp);
  G3(pp);
  G4(pp);
  G5(pp);
  G6(pp);
  G7(pp);
  G8(pp);
  G9(pp);
  G10(pp);
  G11(pp);
  G12(pp);
  G13(pp);
  G14(pp);
  G15(pp);
  G16(pp);
  G17(pp);
  G18(pp);
  G19(pp);
}

method TwinComputeFull(pp: Opt) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.valid <==> o.errors == [];
  assert o.errors == (if !(pp.Some? && pp.v.JObj? && pp.v.plain) then [U("REFUSED_INPUT_WRONG_TYPE: policy parameters must be a plain object")] else if !SShape(pp) then [SWalkMsg(pp)] else SYearMsg(pp) + (if SCov(pp) in [U("OriginalOnly"), U("PlanG"), U("PlanN"), U("Advantage")] then [] else [U("coverage_structure must be exactly one of \"OriginalOnly\", \"PlanG\", \"PlanN\", \"Advantage\"")]) + (if !SSafe(SM(pp, "irmaa_tier")) || SI(pp, "irmaa_tier") < 0 || (SYearOk(pp) && SI(pp, "irmaa_tier") > 5) then [U("irmaa_tier must be an integer in [0, 5] indexing the plan-year IRMAA tables")] else []) + SCount(pp, "benefit_periods", 100) + SCount(pp, "days_per_period", 366) + SCount(pp, "snf_days", 366) + SCent(pp, "part_b_approved_charges_cents") + SCent(pp, "annual_drug_cost_cents") + SCent(pp, "part_d_deductible_cents") + SCent(pp, "supplemental_monthly_premium_cents") + SCent(pp, "advantage_moop_cents") + (if !SSafe(SM(pp, "advantage_coinsurance_pct")) || SI(pp, "advantage_coinsurance_pct") < 0 || SI(pp, "advantage_coinsurance_pct") > 100 then [U("advantage_coinsurance_pct must be an integer in [0, 100]")] else []) + (if SM(pp, "worst_case_spend_multiplier").Some? && (!SSafe(SM(pp, "worst_case_spend_multiplier")) || SI(pp, "worst_case_spend_multiplier") < 1 || SI(pp, "worst_case_spend_multiplier") > 100) then [U("worst_case_spend_multiplier must be an integer in [1, 100] when given")] else []));
  assert o.py == (if !SShape(pp) || SM(pp, "plan_year").None? then ANum(2026.0) else if SM(pp, "plan_year").v.JNum? then ANum(SM(pp, "plan_year").v.r) else NoNum);
  assert o.cov == (if SShape(pp) && SCov(pp) in [U("OriginalOnly"), U("PlanG"), U("PlanN"), U("Advantage")] then AText(SCov(pp)) else NoText);
  assert o.tier == (if SShape(pp) && SSafe(SM(pp, "irmaa_tier")) then AnInt(SI(pp, "irmaa_tier")) else NoInt) && o.ddIn == (if SShape(pp) && SSafe(SM(pp, "part_d_deductible_cents")) then AnInt(SI(pp, "part_d_deductible_cents")) else NoInt);
  assert o.mult == (if SShape(pp) && SM(pp, "worst_case_spend_multiplier").Some? && SM(pp, "worst_case_spend_multiplier").v.JNum? then SM(pp, "worst_case_spend_multiplier").v.r else 4.0) && o.ma == [2000, 25000, 2, 30, 60] && o.reg == REG && o.scope == SCOPE;
  assert !o.valid ==> o.sc == [] && o.params == NoYear && o.usd == NoUsd && o.warnings == [U("OOP_INPUT_OUT_OF_DECLARED_DOMAIN")];
  assert o.valid ==> |o.sc| == 3 && 0 <= SI(pp, "irmaa_tier") <= 5 && o.params == AYear(if SI(pp, "plan_year") == 2027 && SM(pp, "plan_year").Some? then Year(177600, 44400, 88800, 60, 22200, 20, 100, 29200, 2000, 70000, 240000, 2500, [20940, 29310, 41880, 54440, 67000, 71180], [0, 1540, 3970, 6400, 8830, 9640]) else Year(173600, 43400, 86800, 60, 21700, 20, 100, 28300, 2000, 61500, 210000, 2500, [20290, 28410, 40580, 52750, 64920, 68990], [0, 1450, 3750, 6040, 8330, 9100]));
  assert o.valid ==> o.ddEff == SLo(SI(pp, "part_d_deductible_cents"), o.params.y.dmax) && (o.ddClamp <==> SI(pp, "part_d_deductible_cents") > o.params.y.dmax);
  assert o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].a == (if SBp(pp, k) > 0 then o.params.y.aded + SClamp(SDays(pp, k) - 60, 0, 30) * o.params.y.a6190 + SClamp(SDays(pp, k) - 90, 0, 60) * o.params.y.res else 0) * SBp(pp, k);
  assert o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].snf == SClamp(SSnf(pp, k) - 20, 0, 80) * o.params.y.snfc * SBp(pp, k) && (o.sc[k].snfb <==> SSnf(pp, k) > 100);
  assert o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].b == SLo(o.params.y.bded, SChg(pp, k)) + SRhu(SPos(SChg(pp, k) - o.params.y.bded) * 2000, 10000);
  assert o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].d == SLo(SLo(SDrug(pp, k), o.ddEff) + SRhu(SPos(SDrug(pp, k) - o.ddEff) * 2500, 10000), o.params.y.cap);
  assert o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].med == (if SCov(pp) == U("OriginalOnly") then o.sc[k].a + o.sc[k].snf + o.sc[k].b else if SCov(pp) == U("PlanG") then o.params.y.bded else if SCov(pp) == U("PlanN") then o.params.y.bded + 2000 * SRhu(SChg(pp, k), 25000) else if SI(pp, "advantage_moop_cents") == 0 then SRhu((o.sc[k].a + o.sc[k].snf + SPos(SChg(pp, k) - o.params.y.bded)) * SI(pp, "advantage_coinsurance_pct"), 100) else SLo(SRhu((o.sc[k].a + o.sc[k].snf + SPos(SChg(pp, k) - o.params.y.bded)) * SI(pp, "advantage_coinsurance_pct"), 100), SI(pp, "advantage_moop_cents")));
  assert o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].ceil == (if SCov(pp) == U("Advantage") && SI(pp, "advantage_moop_cents") != 0 then AnInt(SI(pp, "advantage_moop_cents")) else NoInt) && (o.sc[k].fb <==> SCov(pp) == U("Advantage") && SI(pp, "advantage_moop_cents") == 0);
  assert o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].prem == 12 * (o.params.y.btier[SI(pp, "irmaa_tier")] + SI(pp, "supplemental_monthly_premium_cents") + o.params.y.dtier[SI(pp, "irmaa_tier")]);
  assert o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].tex == o.sc[k].med + o.sc[k].d && o.sc[k].twp == o.sc[k].tex + o.sc[k].prem && o.sc[k].mon == SRhu(o.sc[k].twp, 12);
  assert o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].res == SClamp(SDays(pp, k) - 90, 0, 60) * SBp(pp, k) && o.sc[k].beyond == SPos(SDays(pp, k) - 150) && (o.sc[k].unl <==> SDays(pp, k) > 150);
  assert o.valid ==> o.spread == o.sc[2].twp - o.sc[0].twp && (o.unl <==> o.sc[1].ceil == NoInt);
  assert o.valid ==> o.warnings == (if o.unl then [U("NO_ANNUAL_MEDICAL_CEILING")] else []) + (if o.sc[1].unl then [U("LIFETIME_RESERVE_DAYS_EXHAUSTED")] else []) + (if o.sc[1].res > 60 then [U("LIFETIME_RESERVE_OVERCOUNT_MODELLING_CAVEAT")] else []) + (if o.sc[1].snfb then [U("SNF_DAYS_BEYOND_100_NOT_COSTED")] else []) + (if o.sc[1].fb then [U("ADVANTAGE_MOOP_NOT_ENTERED")] else []) + (if SCov(pp) == U("PlanG") then [U("PLANG_CEILING_IS_PART_B_DEDUCTIBLE_ONLY")] else []) + (if SCov(pp) == U("PlanN") then [U("PLANN_VISIT_COUNT_ESTIMATED_NOT_COUNTED")] else []);
  assert o.valid ==> o.usd == AUsd(Usd(SDollars(o.sc[0].twp), SDollars(o.sc[1].twp), SDollars(o.sc[2].twp), SDollars(o.sc[1].mon), SDollars(o.sc[1].med), if o.sc[1].ceil.AnInt? then AText(SDollars(o.sc[1].ceil.n)) else NoText, SDollars(o.spread)));
}

// ---- Proof ----

function ScIn(pp: Opt, k: int, y: Year): SIn {
  SIn(SCov(pp), SI(pp, "irmaa_tier"), SBp(pp, k), SDays(pp, k), SSnf(pp, k), SChg(pp, k), SDrug(pp, k), SLo(SI(pp, "part_d_deductible_cents"), y.dmax),
    SI(pp, "supplemental_monthly_premium_cents"), SI(pp, "advantage_moop_cents"), SI(pp, "advantage_coinsurance_pct"))
}

lemma UnpackA(pp: Opt)
  ensures var o := Compute(pp); o.valid ==> SShape(pp) && o.params.AYear? && 0 <= SI(pp, "irmaa_tier") <= 5 && |o.params.y.btier| == 6 && |o.params.y.dtier| == 6 && SCov(pp) in COVS && SI(pp, "advantage_moop_cents") >= 0 && SI(pp, "part_d_deductible_cents") >= 0 && SI(pp, "part_b_approved_charges_cents") >= 0 && SI(pp, "annual_drug_cost_cents") >= 0
  ensures var o := Compute(pp); o.valid ==> o.params == AYear(if SI(pp, "plan_year") == 2027 && SM(pp, "plan_year").Some? then Y2027 else Y2026) && SMul(pp) >= 1
{
  U0(pp);
  var o := Compute(pp);
  if o.valid {
    ValidRanges(pp);
    KeyEq(pp, "plan_year"); KeyEq(pp, "coverage_structure"); KeyEq(pp, "irmaa_tier"); KeyEq(pp, "benefit_periods"); KeyEq(pp, "days_per_period"); KeyEq(pp, "snf_days");
    KeyEq(pp, "part_b_approved_charges_cents"); KeyEq(pp, "annual_drug_cost_cents"); KeyEq(pp, "part_d_deductible_cents"); KeyEq(pp, "supplemental_monthly_premium_cents");
    KeyEq(pp, "advantage_moop_cents"); KeyEq(pp, "advantage_coinsurance_pct"); KeyEq(pp, "worst_case_spend_multiplier");
  }
}

lemma UnpackB(pp: Opt)
  ensures var o := Compute(pp); o.valid ==> SShape(pp) && o.params.AYear? && 0 <= SI(pp, "irmaa_tier") <= 5 && |o.params.y.btier| == 6 && |o.params.y.dtier| == 6 && SCov(pp) in COVS && SI(pp, "advantage_moop_cents") >= 0 && SI(pp, "part_d_deductible_cents") >= 0 && SI(pp, "part_b_approved_charges_cents") >= 0 && SI(pp, "annual_drug_cost_cents") >= 0
  ensures var o := Compute(pp); o.valid ==> |o.sc| == 3 && forall k :: 0 <= k < 3 ==> o.sc[k] == Scenario(ScIn(pp, k, o.params.y), o.params.y)
{
  U0(pp); UnpackA(pp);
  var o := Compute(pp);
  if o.valid {
    ValidRanges(pp);
    KeyEq(pp, "plan_year"); KeyEq(pp, "coverage_structure"); KeyEq(pp, "irmaa_tier"); KeyEq(pp, "benefit_periods"); KeyEq(pp, "days_per_period"); KeyEq(pp, "snf_days");
    KeyEq(pp, "part_b_approved_charges_cents"); KeyEq(pp, "annual_drug_cost_cents"); KeyEq(pp, "part_d_deductible_cents"); KeyEq(pp, "supplemental_monthly_premium_cents");
    KeyEq(pp, "advantage_moop_cents"); KeyEq(pp, "advantage_coinsurance_pct"); KeyEq(pp, "worst_case_spend_multiplier");
  }
}

lemma UnpackC(pp: Opt)
  ensures var o := Compute(pp); o.valid ==> SShape(pp) && o.params.AYear? && 0 <= SI(pp, "irmaa_tier") <= 5 && |o.params.y.btier| == 6 && |o.params.y.dtier| == 6 && SCov(pp) in COVS && SI(pp, "advantage_moop_cents") >= 0 && SI(pp, "part_d_deductible_cents") >= 0 && SI(pp, "part_b_approved_charges_cents") >= 0 && SI(pp, "annual_drug_cost_cents") >= 0
  ensures var o := Compute(pp); o.valid ==> |o.sc| == 3 && forall k :: 0 <= k < 3 ==> o.sc[k] == Scenario(ScIn(pp, k, o.params.y), o.params.y)
  ensures var o := Compute(pp); o.valid ==> o.ddEff == SLo(SI(pp, "part_d_deductible_cents"), o.params.y.dmax) && o.ddClamp == (SI(pp, "part_d_deductible_cents") > o.params.y.dmax) && o.spread == o.sc[2].twp - o.sc[0].twp && o.unl == o.sc[1].ceil.NoInt?
  ensures var o := Compute(pp); o.valid ==> o.warnings == Flags(o.sc[1], SCov(pp), o.params.y.lrd, o.unl) && o.usd == AUsd(Usd(Usd2(o.sc[0].twp), Usd2(o.sc[1].twp), Usd2(o.sc[2].twp), Usd2(o.sc[1].mon), Usd2(o.sc[1].med), if o.sc[1].ceil.AnInt? then AText(Usd2(o.sc[1].ceil.n)) else NoText, Usd2(o.spread)))
{
  U0(pp); UnpackB(pp);
  var o := Compute(pp);
  if o.valid {
    ValidRanges(pp);
    KeyEq(pp, "plan_year"); KeyEq(pp, "coverage_structure"); KeyEq(pp, "irmaa_tier"); KeyEq(pp, "benefit_periods"); KeyEq(pp, "days_per_period"); KeyEq(pp, "snf_days");
    KeyEq(pp, "part_b_approved_charges_cents"); KeyEq(pp, "annual_drug_cost_cents"); KeyEq(pp, "part_d_deductible_cents"); KeyEq(pp, "supplemental_monthly_premium_cents");
    KeyEq(pp, "advantage_moop_cents"); KeyEq(pp, "advantage_coinsurance_pct"); KeyEq(pp, "worst_case_spend_multiplier");
  }
}

lemma Unpack(pp: Opt)
  ensures var o := Compute(pp); o.valid ==> SShape(pp) && o.params.AYear? && 0 <= SI(pp, "irmaa_tier") <= 5 && |o.params.y.btier| == 6 && |o.params.y.dtier| == 6 && SCov(pp) in COVS && SI(pp, "advantage_moop_cents") >= 0 && SI(pp, "part_d_deductible_cents") >= 0 && SI(pp, "part_b_approved_charges_cents") >= 0 && SI(pp, "annual_drug_cost_cents") >= 0
  ensures var o := Compute(pp); o.valid ==> o.params == AYear(if SI(pp, "plan_year") == 2027 && SM(pp, "plan_year").Some? then Y2027 else Y2026) && SMul(pp) >= 1
  ensures var o := Compute(pp); o.valid ==> |o.sc| == 3 && forall k :: 0 <= k < 3 ==> o.sc[k] == Scenario(ScIn(pp, k, o.params.y), o.params.y)
  ensures var o := Compute(pp); o.valid ==> o.ddEff == SLo(SI(pp, "part_d_deductible_cents"), o.params.y.dmax) && o.ddClamp == (SI(pp, "part_d_deductible_cents") > o.params.y.dmax) && o.spread == o.sc[2].twp - o.sc[0].twp && o.unl == o.sc[1].ceil.NoInt?
  ensures var o := Compute(pp); o.valid ==> o.warnings == Flags(o.sc[1], SCov(pp), o.params.y.lrd, o.unl) && o.usd == AUsd(Usd(Usd2(o.sc[0].twp), Usd2(o.sc[1].twp), Usd2(o.sc[2].twp), Usd2(o.sc[1].mon), Usd2(o.sc[1].med), if o.sc[1].ceil.AnInt? then AText(Usd2(o.sc[1].ceil.n)) else NoText, Usd2(o.spread)))
{ UnpackA(pp); UnpackB(pp); UnpackC(pp); }

lemma CentsSame(pp: Opt)
  ensures CentErrs(pp, CENT_KEYS) == SCent(pp, "part_b_approved_charges_cents") + SCent(pp, "annual_drug_cost_cents") + SCent(pp, "part_d_deductible_cents") + SCent(pp, "supplemental_monthly_premium_cents") + SCent(pp, "advantage_moop_cents")
{
  reveal CentErrs(), SCent();
  KeyEq(pp, "part_b_approved_charges_cents"); KeyEq(pp, "annual_drug_cost_cents"); KeyEq(pp, "part_d_deductible_cents"); KeyEq(pp, "supplemental_monthly_premium_cents"); KeyEq(pp, "advantage_moop_cents");
  var ks := CENT_KEYS;
  assert ks[1..][1..][1..][1..][1..] == [];
  assert CentErrs(pp, ks[1..][1..][1..][1..]) == SCent(pp, "advantage_moop_cents");
  assert CentErrs(pp, ks[1..][1..][1..]) == SCent(pp, "supplemental_monthly_premium_cents") + SCent(pp, "advantage_moop_cents");
  assert CentErrs(pp, ks[1..][1..]) == SCent(pp, "part_d_deductible_cents") + SCent(pp, "supplemental_monthly_premium_cents") + SCent(pp, "advantage_moop_cents");
  assert CentErrs(pp, ks[1..]) == SCent(pp, "annual_drug_cost_cents") + SCent(pp, "part_d_deductible_cents") + SCent(pp, "supplemental_monthly_premium_cents") + SCent(pp, "advantage_moop_cents");
}

lemma ScenFacts(p: SIn, y: Year)
  requires 0 <= p.tier < |y.btier| == |y.dtier| && y.lrd == 60 && y.full == 20 && y.per == 100 && y.bc == 2000 && y.dc == 2500 && p.cov in COVS && p.moop >= 0 && p.drug >= 0 && p.dd >= 0 && p.chg >= 0
  ensures var s := Scenario(p, y); s.a == (if p.bp > 0 then y.aded + SClamp(p.days - 60, 0, 30) * y.a6190 + SClamp(p.days - 90, 0, 60) * y.res else 0) * p.bp && s.snf == SClamp(p.snf - 20, 0, 80) * y.snfc * p.bp && (s.snfb <==> p.snf > 100)
  ensures var s := Scenario(p, y); s.b == SLo(y.bded, p.chg) + SRhu(SPos(p.chg - y.bded) * 2000, 10000) && s.d == SLo(SLo(p.drug, p.dd) + SRhu(SPos(p.drug - p.dd) * 2500, 10000), y.cap)
  ensures var s := Scenario(p, y); s.med == (if p.cov == U("OriginalOnly") then s.a + s.snf + s.b else if p.cov == U("PlanG") then y.bded else if p.cov == U("PlanN") then y.bded + 2000 * SRhu(p.chg, 25000) else if p.moop == 0 then SRhu((s.a + s.snf + SPos(p.chg - y.bded)) * p.pct, 100) else SLo(SRhu((s.a + s.snf + SPos(p.chg - y.bded)) * p.pct, 100), p.moop))
  ensures var s := Scenario(p, y); s.ceil == (if p.cov == U("Advantage") && p.moop != 0 then AnInt(p.moop) else NoInt) && (s.fb <==> p.cov == U("Advantage") && p.moop == 0)
  ensures var s := Scenario(p, y); s.prem == 12 * (y.btier[p.tier] + p.supp + y.dtier[p.tier]) && s.tex == s.med + s.d && s.twp == s.tex + s.prem && s.mon == SRhu(s.twp, 12)
  ensures var s := Scenario(p, y); s.res == SClamp(p.days - 90, 0, 60) * p.bp && s.beyond == SPos(p.days - 150) && (s.unl <==> p.days > 150)
{
  reveal Scenario();
  Facts(None);
  assert U("OriginalOnly") != U("Advantage") && U("PlanG") != U("Advantage") && U("PlanN") != U("Advantage");
}

lemma DollarsSame(c: int) ensures Usd2(c) == SDollars(c) {
  var a := if c < 0 then -c else c; var f := a % 100;
  assert a - (a / 100) * 100 == f;
  assert IntStr(f / 10) == ['0' as int + f / 10] && IntStr(f % 10) == ['0' as int + f % 10];
}

lemma KeyEq(pp: Opt, k: string) ensures Get(pp, U(k)) == SM(pp, k) { reveal SM(); if pp.Some? && pp.v.JObj? && pp.v.plain { LookSame(pp.v.o, U(k)); } }

lemma YearSame(pp: Opt) ensures YearErr(Get(pp, U("plan_year"))) == SYearMsg(pp) && (YearOf(Get(pp, U("plan_year"))).AYear? <==> SYearOk(pp)) && (YearOf(Get(pp, U("plan_year"))).AYear? ==> |YearOf(Get(pp, U("plan_year"))).y.btier| == 6) { KeyEq(pp, "plan_year"); reveal YearErr(), SYearMsg(); }
lemma CovSame(pp: Opt) ensures var c := Get(pp, U("coverage_structure")); (c.Some? && c.v.JStr? && c.v.s in COVS) <==> SCov(pp) in [U("OriginalOnly"), U("PlanG"), U("PlanN"), U("Advantage")] { KeyEq(pp, "coverage_structure"); }
lemma TierSame(pp: Opt) ensures var y := YearOf(Get(pp, U("plan_year"))); var t := Get(pp, U("irmaa_tier")); (!SafeInt(t) || IntOf(t) < 0 || (y.AYear? && IntOf(t) >= |y.y.btier|)) <==> (!SSafe(SM(pp, "irmaa_tier")) || SI(pp, "irmaa_tier") < 0 || (SYearOk(pp) && SI(pp, "irmaa_tier") > 5)) { KeyEq(pp, "irmaa_tier"); YearSame(pp); }
lemma CountSame(pp: Opt, k: string, max: nat) ensures CountErr(pp, U(k), max) == SCount(pp, k, max) { KeyEq(pp, k); reveal CountErr(), SCount(); }
lemma TailSame(pp: Opt)
  ensures var pct := Get(pp, U("advantage_coinsurance_pct")); (!SafeInt(pct) || IntOf(pct) < 0 || IntOf(pct) > 100) <==> (!SSafe(SM(pp, "advantage_coinsurance_pct")) || SI(pp, "advantage_coinsurance_pct") < 0 || SI(pp, "advantage_coinsurance_pct") > 100)
  ensures var m := Get(pp, U("worst_case_spend_multiplier")); (m.Some? && (!SafeInt(m) || IntOf(m) < 1 || IntOf(m) > 100)) <==> (SM(pp, "worst_case_spend_multiplier").Some? && (!SSafe(SM(pp, "worst_case_spend_multiplier")) || SI(pp, "worst_case_spend_multiplier") < 1 || SI(pp, "worst_case_spend_multiplier") > 100))
{ KeyEq(pp, "advantage_coinsurance_pct"); KeyEq(pp, "worst_case_spend_multiplier"); }

lemma AllKeys(pp: Opt)
  ensures forall k :: k in ["plan_year", "coverage_structure", "irmaa_tier", "benefit_periods", "days_per_period", "snf_days", "part_b_approved_charges_cents", "annual_drug_cost_cents", "part_d_deductible_cents", "supplemental_monthly_premium_cents", "advantage_moop_cents", "advantage_coinsurance_pct", "worst_case_spend_multiplier"] ==> Get(pp, U(k)) == SM(pp, k)
{
  forall k | k in ["plan_year", "coverage_structure", "irmaa_tier", "benefit_periods", "days_per_period", "snf_days", "part_b_approved_charges_cents", "annual_drug_cost_cents", "part_d_deductible_cents", "supplemental_monthly_premium_cents", "advantage_moop_cents", "advantage_coinsurance_pct", "worst_case_spend_multiplier"] ensures Get(pp, U(k)) == SM(pp, k) { KeyEq(pp, k); }
}

lemma ShapeEq(pp: Opt) ensures SShape(pp) <==> |ShapeErrors(pp)| == 0 ensures !SShape(pp) && pp.Some? && pp.v.JObj? && pp.v.plain ==> ShapeErrors(pp) == [SWalkMsg(pp)] { reveal SShape(); }

lemma U0(pp: Opt) ensures var o := Compute(pp); (o.valid ==> SShape(pp) && Validate(pp) == [] && o == Full(pp)) && (!SShape(pp) ==> o == Base(Some(JObj(true, [])), ShapeErrors(pp))) && (SShape(pp) && |Validate(pp)| > 0 ==> o == Base(pp, Validate(pp))) && (SShape(pp) && Validate(pp) == [] ==> o == Full(pp) && o.valid && o.errors == []) { reveal Compute(); ShapeEq(pp); }

lemma ValidateSame(pp: Opt)
  ensures Validate(pp) == SYearMsg(pp) + (if SCov(pp) in [U("OriginalOnly"), U("PlanG"), U("PlanN"), U("Advantage")] then [] else [U("coverage_structure must be exactly one of \"OriginalOnly\", \"PlanG\", \"PlanN\", \"Advantage\"")]) + (if !SSafe(SM(pp, "irmaa_tier")) || SI(pp, "irmaa_tier") < 0 || (SYearOk(pp) && SI(pp, "irmaa_tier") > 5) then [U("irmaa_tier must be an integer in [0, 5] indexing the plan-year IRMAA tables")] else []) + SCount(pp, "benefit_periods", 100) + SCount(pp, "days_per_period", 366) + SCount(pp, "snf_days", 366) + SCent(pp, "part_b_approved_charges_cents") + SCent(pp, "annual_drug_cost_cents") + SCent(pp, "part_d_deductible_cents") + SCent(pp, "supplemental_monthly_premium_cents") + SCent(pp, "advantage_moop_cents") + (if !SSafe(SM(pp, "advantage_coinsurance_pct")) || SI(pp, "advantage_coinsurance_pct") < 0 || SI(pp, "advantage_coinsurance_pct") > 100 then [U("advantage_coinsurance_pct must be an integer in [0, 100]")] else []) + (if SM(pp, "worst_case_spend_multiplier").Some? && (!SSafe(SM(pp, "worst_case_spend_multiplier")) || SI(pp, "worst_case_spend_multiplier") < 1 || SI(pp, "worst_case_spend_multiplier") > 100) then [U("worst_case_spend_multiplier must be an integer in [1, 100] when given")] else [])
{
  YearSame(pp); CovSame(pp); TierSame(pp); CountSame(pp, "benefit_periods", 100); CountSame(pp, "days_per_period", 366); CountSame(pp, "snf_days", 366); CentsSame(pp); TailSame(pp);
}

lemma G1(pp: Opt)
  ensures var o := Compute(pp); o.valid <==> o.errors == []
  ensures var o := Compute(pp); o.errors == (if !(pp.Some? && pp.v.JObj? && pp.v.plain) then [U("REFUSED_INPUT_WRONG_TYPE: policy parameters must be a plain object")] else if !SShape(pp) then [SWalkMsg(pp)] else SYearMsg(pp) + (if SCov(pp) in [U("OriginalOnly"), U("PlanG"), U("PlanN"), U("Advantage")] then [] else [U("coverage_structure must be exactly one of \"OriginalOnly\", \"PlanG\", \"PlanN\", \"Advantage\"")]) + (if !SSafe(SM(pp, "irmaa_tier")) || SI(pp, "irmaa_tier") < 0 || (SYearOk(pp) && SI(pp, "irmaa_tier") > 5) then [U("irmaa_tier must be an integer in [0, 5] indexing the plan-year IRMAA tables")] else []) + SCount(pp, "benefit_periods", 100) + SCount(pp, "days_per_period", 366) + SCount(pp, "snf_days", 366) + SCent(pp, "part_b_approved_charges_cents") + SCent(pp, "annual_drug_cost_cents") + SCent(pp, "part_d_deductible_cents") + SCent(pp, "supplemental_monthly_premium_cents") + SCent(pp, "advantage_moop_cents") + (if !SSafe(SM(pp, "advantage_coinsurance_pct")) || SI(pp, "advantage_coinsurance_pct") < 0 || SI(pp, "advantage_coinsurance_pct") > 100 then [U("advantage_coinsurance_pct must be an integer in [0, 100]")] else []) + (if SM(pp, "worst_case_spend_multiplier").Some? && (!SSafe(SM(pp, "worst_case_spend_multiplier")) || SI(pp, "worst_case_spend_multiplier") < 1 || SI(pp, "worst_case_spend_multiplier") > 100) then [U("worst_case_spend_multiplier must be an integer in [1, 100] when given")] else []))
{
  U0(pp); ShapeEq(pp);
  if SShape(pp) { ValidateSame(pp); }
}

lemma G2(pp: Opt)
  ensures var o := Compute(pp); o.py == (if !SShape(pp) || SM(pp, "plan_year").None? then ANum(2026.0) else if SM(pp, "plan_year").v.JNum? then ANum(SM(pp, "plan_year").v.r) else NoNum)
{
  U0(pp); ShapeEq(pp);
  KeyEq(pp, "plan_year"); KeyEq(pp, "coverage_structure"); KeyEq(pp, "irmaa_tier"); KeyEq(pp, "part_d_deductible_cents"); KeyEq(pp, "worst_case_spend_multiplier");
  if !SShape(pp) { var e := Some(JObj(true, [])); assert Get(e, U("plan_year")) == None && Get(e, U("coverage_structure")) == None && Get(e, U("irmaa_tier")) == None && Get(e, U("part_d_deductible_cents")) == None && Get(e, U("worst_case_spend_multiplier")) == None; }
}

lemma G3(pp: Opt)
  ensures var o := Compute(pp); o.cov == (if SShape(pp) && SCov(pp) in [U("OriginalOnly"), U("PlanG"), U("PlanN"), U("Advantage")] then AText(SCov(pp)) else NoText)
{
  U0(pp); ShapeEq(pp);
  KeyEq(pp, "plan_year"); KeyEq(pp, "coverage_structure"); KeyEq(pp, "irmaa_tier"); KeyEq(pp, "part_d_deductible_cents"); KeyEq(pp, "worst_case_spend_multiplier");
  if !SShape(pp) { var e := Some(JObj(true, [])); assert Get(e, U("plan_year")) == None && Get(e, U("coverage_structure")) == None && Get(e, U("irmaa_tier")) == None && Get(e, U("part_d_deductible_cents")) == None && Get(e, U("worst_case_spend_multiplier")) == None; }
}

lemma G4(pp: Opt)
  ensures var o := Compute(pp); o.tier == (if SShape(pp) && SSafe(SM(pp, "irmaa_tier")) then AnInt(SI(pp, "irmaa_tier")) else NoInt) && o.ddIn == (if SShape(pp) && SSafe(SM(pp, "part_d_deductible_cents")) then AnInt(SI(pp, "part_d_deductible_cents")) else NoInt)
{
  U0(pp); ShapeEq(pp);
  KeyEq(pp, "plan_year"); KeyEq(pp, "coverage_structure"); KeyEq(pp, "irmaa_tier"); KeyEq(pp, "part_d_deductible_cents"); KeyEq(pp, "worst_case_spend_multiplier");
  if !SShape(pp) { var e := Some(JObj(true, [])); assert Get(e, U("plan_year")) == None && Get(e, U("coverage_structure")) == None && Get(e, U("irmaa_tier")) == None && Get(e, U("part_d_deductible_cents")) == None && Get(e, U("worst_case_spend_multiplier")) == None; }
}

lemma G5(pp: Opt)
  ensures var o := Compute(pp); o.mult == (if SShape(pp) && SM(pp, "worst_case_spend_multiplier").Some? && SM(pp, "worst_case_spend_multiplier").v.JNum? then SM(pp, "worst_case_spend_multiplier").v.r else 4.0) && o.ma == [2000, 25000, 2, 30, 60] && o.reg == REG && o.scope == SCOPE
{
  U0(pp); ShapeEq(pp);
  KeyEq(pp, "plan_year"); KeyEq(pp, "coverage_structure"); KeyEq(pp, "irmaa_tier"); KeyEq(pp, "part_d_deductible_cents"); KeyEq(pp, "worst_case_spend_multiplier");
  if !SShape(pp) { var e := Some(JObj(true, [])); assert Get(e, U("plan_year")) == None && Get(e, U("coverage_structure")) == None && Get(e, U("irmaa_tier")) == None && Get(e, U("part_d_deductible_cents")) == None && Get(e, U("worst_case_spend_multiplier")) == None; }
}

lemma G6(pp: Opt)
  ensures var o := Compute(pp); !o.valid ==> o.sc == [] && o.params == NoYear && o.usd == NoUsd && o.warnings == [U("OOP_INPUT_OUT_OF_DECLARED_DOMAIN")]
{
  U0(pp); ShapeEq(pp);
  KeyEq(pp, "plan_year"); KeyEq(pp, "coverage_structure"); KeyEq(pp, "irmaa_tier"); KeyEq(pp, "part_d_deductible_cents"); KeyEq(pp, "worst_case_spend_multiplier");
  if !SShape(pp) { var e := Some(JObj(true, [])); assert Get(e, U("plan_year")) == None && Get(e, U("coverage_structure")) == None && Get(e, U("irmaa_tier")) == None && Get(e, U("part_d_deductible_cents")) == None && Get(e, U("worst_case_spend_multiplier")) == None; }
}

lemma G7(pp: Opt)
  ensures var o := Compute(pp); o.valid ==> |o.sc| == 3 && o.params.AYear? && 0 <= SI(pp, "irmaa_tier") <= 5 && |o.params.y.btier| == 6 && |o.params.y.dtier| == 6
  ensures var o := Compute(pp); o.valid ==> |o.sc| == 3 && 0 <= SI(pp, "irmaa_tier") <= 5 && o.params == AYear(if SI(pp, "plan_year") == 2027 && SM(pp, "plan_year").Some? then Year(177600, 44400, 88800, 60, 22200, 20, 100, 29200, 2000, 70000, 240000, 2500, [20940, 29310, 41880, 54440, 67000, 71180], [0, 1540, 3970, 6400, 8830, 9640]) else Year(173600, 43400, 86800, 60, 21700, 20, 100, 28300, 2000, 61500, 210000, 2500, [20290, 28410, 40580, 52750, 64920, 68990], [0, 1450, 3750, 6040, 8330, 9100]))
  ensures var o := Compute(pp); o.valid ==> o.ddEff == SLo(SI(pp, "part_d_deductible_cents"), o.params.y.dmax) && (o.ddClamp <==> SI(pp, "part_d_deductible_cents") > o.params.y.dmax)
{
  Unpack(pp);
}

lemma G8(pp: Opt)
  ensures var o := Compute(pp); o.valid ==> |o.sc| == 3 && o.params.AYear? && 0 <= SI(pp, "irmaa_tier") <= 5 && |o.params.y.btier| == 6 && |o.params.y.dtier| == 6
  ensures var o := Compute(pp); o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].a == (if SBp(pp, k) > 0 then o.params.y.aded + SClamp(SDays(pp, k) - 60, 0, 30) * o.params.y.a6190 + SClamp(SDays(pp, k) - 90, 0, 60) * o.params.y.res else 0) * SBp(pp, k)
{
  Unpack(pp);
  var o := Compute(pp);
  if o.valid { var y := o.params.y; ScenFacts(ScIn(pp, 0, y), y); ScenFacts(ScIn(pp, 1, y), y); ScenFacts(ScIn(pp, 2, y), y); }
}

lemma G9(pp: Opt)
  ensures var o := Compute(pp); o.valid ==> |o.sc| == 3 && o.params.AYear? && 0 <= SI(pp, "irmaa_tier") <= 5 && |o.params.y.btier| == 6 && |o.params.y.dtier| == 6
  ensures var o := Compute(pp); o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].snf == SClamp(SSnf(pp, k) - 20, 0, 80) * o.params.y.snfc * SBp(pp, k) && (o.sc[k].snfb <==> SSnf(pp, k) > 100)
{
  Unpack(pp);
  var o := Compute(pp);
  if o.valid { var y := o.params.y; ScenFacts(ScIn(pp, 0, y), y); ScenFacts(ScIn(pp, 1, y), y); ScenFacts(ScIn(pp, 2, y), y); }
}

lemma G10(pp: Opt)
  ensures var o := Compute(pp); o.valid ==> |o.sc| == 3 && o.params.AYear? && 0 <= SI(pp, "irmaa_tier") <= 5 && |o.params.y.btier| == 6 && |o.params.y.dtier| == 6
  ensures var o := Compute(pp); o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].b == SLo(o.params.y.bded, SChg(pp, k)) + SRhu(SPos(SChg(pp, k) - o.params.y.bded) * 2000, 10000)
{
  Unpack(pp);
  var o := Compute(pp);
  if o.valid { var y := o.params.y; ScenFacts(ScIn(pp, 0, y), y); ScenFacts(ScIn(pp, 1, y), y); ScenFacts(ScIn(pp, 2, y), y); }
}

lemma G11(pp: Opt)
  ensures var o := Compute(pp); o.valid ==> |o.sc| == 3 && o.params.AYear? && 0 <= SI(pp, "irmaa_tier") <= 5 && |o.params.y.btier| == 6 && |o.params.y.dtier| == 6
  ensures var o := Compute(pp); o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].d == SLo(SLo(SDrug(pp, k), o.ddEff) + SRhu(SPos(SDrug(pp, k) - o.ddEff) * 2500, 10000), o.params.y.cap)
{
  Unpack(pp);
  var o := Compute(pp);
  if o.valid { var y := o.params.y; ScenFacts(ScIn(pp, 0, y), y); ScenFacts(ScIn(pp, 1, y), y); ScenFacts(ScIn(pp, 2, y), y); }
}

lemma G12(pp: Opt)
  ensures var o := Compute(pp); o.valid ==> |o.sc| == 3 && o.params.AYear? && 0 <= SI(pp, "irmaa_tier") <= 5 && |o.params.y.btier| == 6 && |o.params.y.dtier| == 6
  ensures var o := Compute(pp); o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].med == (if SCov(pp) == U("OriginalOnly") then o.sc[k].a + o.sc[k].snf + o.sc[k].b else if SCov(pp) == U("PlanG") then o.params.y.bded else if SCov(pp) == U("PlanN") then o.params.y.bded + 2000 * SRhu(SChg(pp, k), 25000) else if SI(pp, "advantage_moop_cents") == 0 then SRhu((o.sc[k].a + o.sc[k].snf + SPos(SChg(pp, k) - o.params.y.bded)) * SI(pp, "advantage_coinsurance_pct"), 100) else SLo(SRhu((o.sc[k].a + o.sc[k].snf + SPos(SChg(pp, k) - o.params.y.bded)) * SI(pp, "advantage_coinsurance_pct"), 100), SI(pp, "advantage_moop_cents")))
{
  Unpack(pp);
  var o := Compute(pp);
  if o.valid { var y := o.params.y; ScenFacts(ScIn(pp, 0, y), y); ScenFacts(ScIn(pp, 1, y), y); ScenFacts(ScIn(pp, 2, y), y); }
}

lemma G13(pp: Opt)
  ensures var o := Compute(pp); o.valid ==> |o.sc| == 3 && o.params.AYear? && 0 <= SI(pp, "irmaa_tier") <= 5 && |o.params.y.btier| == 6 && |o.params.y.dtier| == 6
  ensures var o := Compute(pp); o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].ceil == (if SCov(pp) == U("Advantage") && SI(pp, "advantage_moop_cents") != 0 then AnInt(SI(pp, "advantage_moop_cents")) else NoInt) && (o.sc[k].fb <==> SCov(pp) == U("Advantage") && SI(pp, "advantage_moop_cents") == 0)
{
  Unpack(pp);
  var o := Compute(pp);
  if o.valid { var y := o.params.y; ScenFacts(ScIn(pp, 0, y), y); ScenFacts(ScIn(pp, 1, y), y); ScenFacts(ScIn(pp, 2, y), y); }
}

lemma G14(pp: Opt)
  ensures var o := Compute(pp); o.valid ==> |o.sc| == 3 && o.params.AYear? && 0 <= SI(pp, "irmaa_tier") <= 5 && |o.params.y.btier| == 6 && |o.params.y.dtier| == 6
  ensures var o := Compute(pp); o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].prem == 12 * (o.params.y.btier[SI(pp, "irmaa_tier")] + SI(pp, "supplemental_monthly_premium_cents") + o.params.y.dtier[SI(pp, "irmaa_tier")])
{
  Unpack(pp);
  var o := Compute(pp);
  if o.valid { var y := o.params.y; ScenFacts(ScIn(pp, 0, y), y); ScenFacts(ScIn(pp, 1, y), y); ScenFacts(ScIn(pp, 2, y), y); }
}

lemma G15(pp: Opt)
  ensures var o := Compute(pp); o.valid ==> |o.sc| == 3 && o.params.AYear? && 0 <= SI(pp, "irmaa_tier") <= 5 && |o.params.y.btier| == 6 && |o.params.y.dtier| == 6
  ensures var o := Compute(pp); o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].tex == o.sc[k].med + o.sc[k].d && o.sc[k].twp == o.sc[k].tex + o.sc[k].prem && o.sc[k].mon == SRhu(o.sc[k].twp, 12)
{
  Unpack(pp);
  var o := Compute(pp);
  if o.valid { var y := o.params.y; ScenFacts(ScIn(pp, 0, y), y); ScenFacts(ScIn(pp, 1, y), y); ScenFacts(ScIn(pp, 2, y), y); }
}

lemma G16(pp: Opt)
  ensures var o := Compute(pp); o.valid ==> |o.sc| == 3 && o.params.AYear? && 0 <= SI(pp, "irmaa_tier") <= 5 && |o.params.y.btier| == 6 && |o.params.y.dtier| == 6
  ensures var o := Compute(pp); o.valid ==> forall k :: 0 <= k < 3 ==> o.sc[k].res == SClamp(SDays(pp, k) - 90, 0, 60) * SBp(pp, k) && o.sc[k].beyond == SPos(SDays(pp, k) - 150) && (o.sc[k].unl <==> SDays(pp, k) > 150)
{
  Unpack(pp);
  var o := Compute(pp);
  if o.valid { var y := o.params.y; ScenFacts(ScIn(pp, 0, y), y); ScenFacts(ScIn(pp, 1, y), y); ScenFacts(ScIn(pp, 2, y), y); }
}

lemma G17(pp: Opt)
  ensures var o := Compute(pp); o.valid ==> |o.sc| == 3 && o.params.AYear? && 0 <= SI(pp, "irmaa_tier") <= 5 && |o.params.y.btier| == 6 && |o.params.y.dtier| == 6
  ensures var o := Compute(pp); o.valid ==> o.spread == o.sc[2].twp - o.sc[0].twp && (o.unl <==> o.sc[1].ceil == NoInt)
{
  Unpack(pp);
}

lemma G18(pp: Opt)
  ensures var o := Compute(pp); o.valid ==> |o.sc| == 3 && o.params.AYear? && 0 <= SI(pp, "irmaa_tier") <= 5 && |o.params.y.btier| == 6 && |o.params.y.dtier| == 6
  ensures var o := Compute(pp); o.valid ==> o.warnings == (if o.unl then [U("NO_ANNUAL_MEDICAL_CEILING")] else []) + (if o.sc[1].unl then [U("LIFETIME_RESERVE_DAYS_EXHAUSTED")] else []) + (if o.sc[1].res > 60 then [U("LIFETIME_RESERVE_OVERCOUNT_MODELLING_CAVEAT")] else []) + (if o.sc[1].snfb then [U("SNF_DAYS_BEYOND_100_NOT_COSTED")] else []) + (if o.sc[1].fb then [U("ADVANTAGE_MOOP_NOT_ENTERED")] else []) + (if SCov(pp) == U("PlanG") then [U("PLANG_CEILING_IS_PART_B_DEDUCTIBLE_ONLY")] else []) + (if SCov(pp) == U("PlanN") then [U("PLANN_VISIT_COUNT_ESTIMATED_NOT_COUNTED")] else [])
{
  Unpack(pp);
}

lemma G19(pp: Opt)
  ensures var o := Compute(pp); o.valid ==> |o.sc| == 3 && o.params.AYear? && 0 <= SI(pp, "irmaa_tier") <= 5 && |o.params.y.btier| == 6 && |o.params.y.dtier| == 6
  ensures var o := Compute(pp); o.valid ==> o.usd == AUsd(Usd(SDollars(o.sc[0].twp), SDollars(o.sc[1].twp), SDollars(o.sc[2].twp), SDollars(o.sc[1].mon), SDollars(o.sc[1].med), if o.sc[1].ceil.AnInt? then AText(SDollars(o.sc[1].ceil.n)) else NoText, SDollars(o.spread)))
{
  Unpack(pp);
  var o := Compute(pp);
  if o.valid { DollarsSame(o.sc[0].twp); DollarsSame(o.sc[1].twp); DollarsSame(o.sc[2].twp); DollarsSame(o.sc[1].mon); DollarsSame(o.sc[1].med); DollarsSame(o.spread); if o.sc[1].ceil.AnInt? { DollarsSame(o.sc[1].ceil.n); } }
}

lemma LookSame(ps: seq<(seq<int>, J)>, k: seq<int>) ensures LookupPairs(ps, k) == SFind(ps, k) decreases |ps| { if ps != [] { LookSame(ps[1..], k); } }

lemma MulLe(a: int, b: int, c: int) requires a <= b && c >= 0 ensures a * c <= b * c { }

lemma DivUnique(a: int, b: int, x: int) requires b > 0 && b * x <= a < b * x + b ensures a / b == x {
  var q := a / b; var r := a % b;
  assert a == b * q + r && 0 <= r < b;
  if q > x { MulLe(x + 1, q, b); assert (x + 1) * b == b * x + b; assert q * b == b * q; assert false; }
  if q < x { MulLe(q + 1, x, b); assert (q + 1) * b == b * q + b; assert x * b == b * x; assert false; }
}

lemma Rhu(n: int, d: int) requires d > 0 ensures RoundHalfUp(n, d) == SRhu(n, d) {
  var q := n / d; var r := n - q * d;
  assert 0 <= r < d;
  var e := if 2 * r >= d then 1 else 0;
  assert 2 * n + d == 2 * d * q + 2 * r + d;
  assert (2 * d) * (q + e) == 2 * d * q + 2 * d * e;
  DivUnique(2 * n + d, 2 * d, q + e);
}

lemma Facts(pp: Opt)
  ensures forall k :: Get(pp, k) == (if pp.Some? && pp.v.JObj? && pp.v.plain then SFind(pp.v.o, k) else None)
  ensures forall n: int, d: int :: d > 0 ==> RoundHalfUp(n, d) == SRhu(n, d)
{
  forall k ensures Get(pp, k) == (if pp.Some? && pp.v.JObj? && pp.v.plain then SFind(pp.v.o, k) else None) { if pp.Some? && pp.v.JObj? && pp.v.plain { LookSame(pp.v.o, k); } }
  forall n: int, d: int | d > 0 ensures RoundHalfUp(n, d) == SRhu(n, d) { Rhu(n, d); }
}

// ---- Witnesses ----

// One 100-day stay in 2026 under Original Medicare: 30 days at $434 and 10 reserve days at $868 on top of the $1,736 deductible,
// 30 SNF days of which 10 are charged at $217, and $6,000 of Part B charges ($283 then 20% of $5,717 = $1,143.40); halves round up.
lemma WitnessScenario()
  ensures var s := Scenario(SIn(U("OriginalOnly"), 0, 1, 100, 30, 600000, 250000, 61500, 16500, 550000, 20), Y2026);
    s.a == 173600 + 30 * 43400 + 10 * 86800 && s.snf == 10 * 21700 && s.b == 28300 + 114340 && s.res == 10 && !s.unl && !s.snfb && s.ceil == NoInt
  ensures RoundHalfUp(5, 10) == 1 && RoundHalfUp(4, 10) == 0 && RoundHalfUp(12500, 25000) == 1 && RoundHalfUp(12499, 25000) == 0
{ reveal Scenario(); }

// The dollar text keeps two decimals, and an integer of 2^53 or non-finite number nested in an object is refused with its path.
lemma WitnessText()
  ensures Usd2(123405) == U("1234.05") && Usd2(7) == U("0.07") && Usd2(-250) == U("-2.50")
  ensures Walk(JObj(true, [(U("x"), JArr([JNum(1.0, U("1")), JNum(9007199254740992.0, U("9007199254740992"))]))]), U("pp"), 1, 0).0 == ARef(U("REFUSED_INPUT_UNSAFE_NUMBER: pp.x[1]: unsafe_integer"))
  ensures Walk(JObj(true, [(U("x"), JInf)]), U("pp"), 1, 0).0 == ARef(U("REFUSED_INPUT_UNSAFE_NUMBER: pp.x: non_finite"))
{
  assert IntStr(1234) == U("1234");
  var o := [(U("x"), JArr([JNum(1.0, U("1")), JNum(9007199254740992.0, U("9007199254740992"))]))];
  assert SortIdx(o, 1) == [0];
  var o2 := [(U("x"), JInf)];
  assert SortIdx(o2, 1) == [0];
}
