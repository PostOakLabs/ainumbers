// Model of compute() for art-768-medicare-plan-comparison: output_payload, field for field.
datatype J = JNull | JBool(b: bool) | JNum(r: real, t: seq<int>) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt<T> = None | Some(v: T)
datatype DP = DP(ded: real, coins: real, before: real, after: real, reached: bool)
datatype DayC = DayC(d61: real, dres: real, beyond: real, exhausted: bool, coins: real)
datatype PA = PA(prem: real, med: real, drugs: real, dp: DP, total: real, day: Opt<DayC>, exhausted: bool)
datatype PB = PB(prem: real, premRaw: real, floored: bool, visits: real, inp: real, outp: real, medRaw: real, med: real, moopReached: bool, moopNot: bool, drugs: real, dp: DP, uncovered: bool, total: real)
datatype RunR = RunR(partB: real, partD: real, a: PA, b: PB)
datatype Sc = Sc(tier: int, prim: real, spec: real, adm: real, los: real, outp: real, drug: real, mgPrem: real, plan: int, pdPrem: real, dedA: real, maPrem: real, give: real, maPrim: real, maSpec: real, inpDay: real, inpDays: real, coins: real, moop: real, cov: bool, dedB: real)
datatype Ov = Ov(c: int, used: seq<real>, off: seq<real>)
datatype Res = Res(tier: int, sc: seq<Sc>, runs: seq<RunR>, byAdm: real, byLos: real, byMult: real, byOutp: real, byDrug: real, defaults: bool, diff: real, lower: seq<int>, bdiff: real, blower: seq<int>, aCeil: Opt<real>, aBasis: seq<int>, bCeil: real)
datatype Out = Out(year: int, errors: seq<seq<int>>, plan: Opt<seq<int>>, consts: seq<seq<real>>, refFigs: seq<real>, ovs: seq<Ov>, dA: real, dAClamped: bool, dB: real, dBClamped: bool, res: Opt<Res>, basis: seq<seq<int>>, scope: seq<int>, rounding: seq<int>, cites: seq<seq<int>>)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// ---- reading the input ----
function Get(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> decreases |o| { if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Get(o[1..], k) }
function Members(pp: Opt<J>): seq<(seq<int>, J)> { if pp.Some? && pp.v.JObj? then pp.v.o else [] }
function Num(m: seq<(seq<int>, J)>, k: seq<int>): real { var v := Get(m, k); if v.Some? && v.v.JNum? then v.v.r else 0.0 }
predicate Usd(v: Opt<J>) { v.Some? && v.v.JNum? && 0.0 <= v.v.r <= 1000000000.0 }
opaque function Mul(a: real, b: real): real { a * b }
opaque function Money(x: real): real { (x * 100.0 + 0.5).Floor as real / 100.0 }
function Min(a: real, b: real): real { if a <= b then a else b }
function Max(a: real, b: real): real { if a >= b then a else b }

// ---- plan year and constants ----
predicate YearGood(v: J) { v.JNum? && (v.r == 2026.0 || v.r == 2027.0) }
function Year(m: seq<(seq<int>, J)>): int { var v := Get(m, U("plan_year")); if v.Some? && YearGood(v.v) then (if v.v.r == 2027.0 then 2027 else 2026) else 2026 }
const CNAMES: seq<seq<int>> := [U("part_b_premium_by_irmaa_tier_usd"), U("part_d_irmaa_surcharge_by_tier_usd"), U("part_b_deductible_usd"), U("part_a_deductible_usd"), U("part_a_days_61_to_90_coinsurance_usd"), U("part_a_lifetime_reserve_coinsurance_usd"), U("part_d_max_deductible_usd"), U("part_d_out_of_pocket_cap_usd"), U("plan_n_office_visit_copay_usd"), U("high_deductible_plan_g_deductible_usd")]
function Official(y: int, i: int): seq<real> {
  if y == 2027 then [[209.40, 293.10, 418.80, 544.40, 670.00, 711.80], [0.0, 15.40, 39.70, 64.00, 88.30, 96.40], [292.0], [1776.0], [444.0], [888.0], [700.0], [2400.0], [20.0], [3050.0]][i % 10]
  else [[202.90, 284.10, 405.80, 527.50, 649.20, 689.90], [0.0, 14.50, 37.50, 60.40, 83.30, 91.0], [283.0], [1736.0], [434.0], [868.0], [615.0], [2100.0], [20.0], [2950.0]][i % 10]
}
predicate AllUsd(a: seq<J>) { forall k :: 0 <= k < |a| ==> Usd(Some(a[k])) }
predicate COk(v: J, i: int) { if i < 2 then v.JArr? && |v.a| == 6 && AllUsd(v.a) else Usd(Some(v)) }
function OfficialText(y: int, i: int): seq<seq<int>> {
  if y == 2027 then [[U("209.4"), U("293.1"), U("418.8"), U("544.4"), U("670"), U("711.8")], [U("0"), U("15.4"), U("39.7"), U("64"), U("88.3"), U("96.4")], [U("292")], [U("1776")], [U("444")], [U("888")], [U("700")], [U("2400")], [U("20")], [U("3050")]][i % 10]
  else [[U("202.9"), U("284.1"), U("405.8"), U("527.5"), U("649.2"), U("689.9")], [U("0"), U("14.5"), U("37.5"), U("60.4"), U("83.3"), U("91")], [U("283")], [U("1736")], [U("434")], [U("868")], [U("615")], [U("2100")], [U("20")], [U("2950")]][i % 10]
}
function CIn(m: seq<(seq<int>, J)>, i: int): Opt<J> requires 0 <= i < 10 { Get(m, CNAMES[i]) }
function Vals(v: J): seq<real> { if v.JArr? then seq(|v.a|, k requires 0 <= k < |v.a| => if v.a[k].JNum? then v.a[k].r else 0.0) else if v.JNum? then [v.r] else [] }
function Texts(v: J): seq<seq<int>> { if v.JArr? then seq(|v.a|, k requires 0 <= k < |v.a| => JText(v.a[k])) else [JText(v)] }
function CVal(m: seq<(seq<int>, J)>, y: int, i: int): seq<real> requires 0 <= i < 10 { var v := CIn(m, i); if v.Some? && COk(v.v, i) then Vals(v.v) else Official(y, i) }
opaque function COv(m: seq<(seq<int>, J)>, y: int, i: nat): seq<Ov> decreases 10 - i {
  if i >= 10 then [] else
  var v := CIn(m, i); var off := Official(y, i);
  (if v.Some? && COk(v.v, i) && Texts(v.v) != OfficialText(y, i) then [Ov(i, Vals(v.v), off)] else []) + COv(m, y, i + 1)
}
function CErr(m: seq<(seq<int>, J)>, i: nat): seq<seq<int>> decreases 10 - i {
  if i >= 10 then [] else
  var v := CIn(m, i);
  (if v.Some? && !COk(v.v, i) then [CNAMES[i] + (if i < 2 then U(" must be an array of exactly 6 finite numbers between 0 and 1000000000 (got ") else U(" must be a finite number between 0 and 1000000000 (got ")) + JText(v.v) + U(")")] else []) + CErr(m, i + 1)
}

// ---- validate() ----
const KNOWN: seq<seq<int>> := [U("irmaa_tier"), U("admissions_per_year"), U("primary_visits_per_year"), U("specialist_visits_per_year"), U("length_of_stay_days"), U("outpatient_charges_usd"), U("annual_drug_cost_usd"), U("medigap_premium_monthly_usd"), U("medigap_plan_type"), U("part_d_premium_monthly_usd"), U("part_d_deductible_a_usd"), U("ma_premium_monthly_usd"), U("part_b_giveback_monthly_usd"), U("ma_primary_copay_usd"), U("ma_specialist_copay_usd"), U("ma_inpatient_copay_per_day_usd"), U("ma_inpatient_copay_days"), U("ma_outpatient_coinsurance_pct"), U("ma_moop_usd"), U("ma_drug_coverage_included"), U("ma_plan_drug_deductible_usd"), U("bad_year_admissions"), U("bad_year_length_of_stay_days"), U("bad_year_charge_multiplier"), U("plan_year")] + CNAMES
function Unknown(m: seq<(seq<int>, J)>, i: nat): seq<seq<int>> decreases |m| - i { if i >= |m| then [] else (if m[i].0 in KNOWN then [] else [U("unknown policy parameter ") + Quote(m[i].0)]) + Unknown(m, i + 1) }
function YearErr(m: seq<(seq<int>, J)>): seq<seq<int>> { var v := Get(m, U("plan_year")); if v.Some? && !YearGood(v.v) then [U("plan_year must be a safe integer naming a declared plan year (2026|2027) (got ") + JText(v.v) + U(")")] else [] }
const REQ: seq<(seq<int>, nat, bool)> := [(U("irmaa_tier"), 5, true), (U("admissions_per_year"), 1000, true), (U("primary_visits_per_year"), 10000, true), (U("specialist_visits_per_year"), 10000, true), (U("length_of_stay_days"), 3650, true), (U("outpatient_charges_usd"), 1000000000, false), (U("annual_drug_cost_usd"), 1000000000, false), (U("medigap_premium_monthly_usd"), 1000000000, false), (U("part_d_premium_monthly_usd"), 1000000000, false), (U("part_d_deductible_a_usd"), 1000000000, false), (U("ma_premium_monthly_usd"), 1000000000, false), (U("part_b_giveback_monthly_usd"), 1000000000, false), (U("ma_primary_copay_usd"), 1000000000, false), (U("ma_specialist_copay_usd"), 1000000000, false), (U("ma_inpatient_copay_per_day_usd"), 1000000000, false), (U("ma_inpatient_copay_days"), 3650, true), (U("ma_outpatient_coinsurance_pct"), 100, false), (U("ma_moop_usd"), 1000000000, false), (U("ma_plan_drug_deductible_usd"), 1000000000, false)]
function ReqErr(m: seq<(seq<int>, J)>, i: nat): seq<seq<int>> decreases 19 - i {
  if i >= 19 then [] else
  var k := REQ[i].0; var mx := REQ[i].1; var v := Get(m, k);
  (if !(v.Some? && v.v.JNum?) then [k + U(" must be a finite number (got ") + GotText(v) + U(")")]
   else if v.v.r < 0.0 then [k + U(" must be >= 0 (got ") + v.v.t + U(")")]
   else if v.v.r > mx as real then [k + U(" must be <= ") + IntText(mx) + U(" (got ") + v.v.t + U(")")]
   else if REQ[i].2 && v.v.r != v.v.r.Floor as real then [k + U(" must be a safe integer (got ") + v.v.t + U(")")]
   else []) + ReqErr(m, i + 1)
}
const PLANS: seq<seq<int>> := [U("PlanG"), U("PlanN"), U("HDG"), U("None")]
function PlanErr(m: seq<(seq<int>, J)>): seq<seq<int>> { var v := Get(m, U("medigap_plan_type")); if v.Some? && v.v.JStr? && v.v.s in PLANS then [] else [U("medigap_plan_type must be one of PlanG|PlanN|HDG|None (got ") + GotText(v) + U(")")] }
function CovErr(m: seq<(seq<int>, J)>): seq<seq<int>> { var v := Get(m, U("ma_drug_coverage_included")); if v.Some? && v.v.JBool? then [] else [U("ma_drug_coverage_included must be a boolean (got ") + GotText(v) + U(")")] }
const OPT: seq<(seq<int>, nat, bool)> := [(U("bad_year_admissions"), 1000, true), (U("bad_year_length_of_stay_days"), 3650, true), (U("bad_year_charge_multiplier"), 1000, false)]
function OptErr(m: seq<(seq<int>, J)>, i: nat): seq<seq<int>> decreases 3 - i {
  if i >= 3 then [] else
  var k := OPT[i].0; var v := Get(m, k);
  (if v.Some? && !(v.v.JNum? && 0.0 <= v.v.r <= OPT[i].1 as real && (!OPT[i].2 || v.v.r == v.v.r.Floor as real)) then [k + U(" must be a ") + (if OPT[i].2 then U("safe integer") else U("finite number")) + U(" between 0 and ") + IntText(OPT[i].1) + U(" (got ") + JText(v.v) + U(")")] else []) + OptErr(m, i + 1)
}
opaque function Errors(pp: Opt<J>): seq<seq<int>> {
  var m := Members(pp);
  (if pp.Some? && !pp.v.JObj? then [U("policy_parameters must be an object")] else []) + CErr(m, 0) + Unknown(m, 0) + YearErr(m) + ReqErr(m, 0) + PlanErr(m) + CovErr(m) + OptErr(m, 0)
}

// ---- the Part D phase function and Part A day coinsurance ----
function Drug(cost: real, ded: real, cap: real): DP {
  var dp := Max(0.0, Min(cost, ded));
  var post := Max(0.0, cost - ded);
  var co := Money(post * 0.25);
  var bc := Money(dp + co);
  DP(Money(dp), Money(co), Money(bc), Money(Min(bc, cap)), bc > cap)
}
function DayCo(los: real, adm: real, r61: real, rres: real): DayC {
  var d61 := Max(0.0, Min(los, 90.0) - 60.0);
  var dr := Max(0.0, Min(los, 150.0) - 90.0);
  DayC(d61, dr, Max(0.0, los - 150.0), los > 150.0, Money(Mul((Mul(d61, r61) + Mul(dr, rres)), adm)))
}
predicate WellC(cs: seq<seq<real>>) { |cs| == 10 && |cs[0]| == 6 && |cs[1]| == 6 && forall i :: 2 <= i < 10 ==> |cs[i]| == 1 }

// ---- one pricing of both paths (runPaths) ----
opaque function Run(p: Sc, cs: seq<seq<real>>): RunR requires WellC(cs) && 0 <= p.tier < 6 {
  var partB := Money(cs[0][p.tier] * 12.0);
  var partD := Money(cs[1][p.tier] * 12.0);
  var aPrem := Money(partB + p.mgPrem * 12.0 + p.pdPrem * 12.0 + partD);
  var day := DayCo(p.los, p.adm, cs[4][0], cs[5][0]);
  var aMed := if p.plan == 0 then Money(cs[2][0])
    else if p.plan == 1 then Money(cs[2][0] + Mul((p.prim + p.spec), cs[8][0]))
    else if p.plan == 2 then Money(Min(Money(Mul(cs[3][0], p.adm) + cs[2][0] + p.outp * 0.2), cs[9][0]))
    else Money(Mul(cs[3][0], p.adm) + day.coins + cs[2][0] + Max(0.0, p.outp - cs[2][0]) * 0.2);
  var aDrug := Drug(p.drug, p.dedA, cs[7][0]);
  var aDay := if p.plan >= 2 then Some(day) else None;
  var bRaw := Money(partB - p.give * 12.0 + p.maPrem * 12.0 + (if p.cov then partD else 0.0));
  var bVis := Money(Mul(p.prim, p.maPrim) + Mul(p.spec, p.maSpec));
  var bInp := Money(Mul(Mul(p.adm, Min(p.los, p.inpDays)), p.inpDay));
  var bOut := Money(Mul(p.outp, p.coins) / 100.0);
  var bRawMed := Money(bVis + bInp + bOut);
  var bMed := if p.moop <= 0.0 then bRawMed else Money(Min(bRawMed, p.moop));
  var bDrug := if p.cov then Drug(p.drug, p.dedB, cs[7][0]) else DP(Money(p.drug), 0.0, Money(p.drug), Money(p.drug), false);
  var bPrem := if bRaw < 0.0 then 0.0 else bRaw;
  RunR(partB, partD,
    PA(aPrem, aMed, aDrug.after, aDrug, Money(aPrem + aMed + aDrug.after), aDay, p.plan >= 2 && day.exhausted),
    PB(bPrem, bRaw, bRaw < 0.0, bVis, bInp, bOut, bRawMed, bMed, p.moop > 0.0 && bRawMed > p.moop, p.moop <= 0.0, bDrug.after, bDrug, !p.cov, Money(bPrem + bMed + bDrug.after)))
}
function Side(d: real): seq<int> { if d > 0.0 then U("B") else if d < 0.0 then U("A") else U("tie") }
function PlanIx(s: seq<int>): int { if s == U("PlanG") then 0 else if s == U("PlanN") then 1 else if s == U("HDG") then 2 else 3 }

// ---- compute() ----
function Consts(m: seq<(seq<int>, J)>, y: int): seq<seq<real>> { seq(10, i requires 0 <= i < 10 => CVal(m, y, i)) }
function Opt3(m: seq<(seq<int>, J)>, k: string, d: real): real { var v := Get(m, U(k)); if v.Some? && v.v.JNum? then v.v.r else d }
function UsdOr0(m: seq<(seq<int>, J)>, k: string): real { var v := Get(m, U(k)); if Usd(v) then v.v.r else 0.0 }
function RefFigs(m: seq<(seq<int>, J)>, y: int): seq<real> {
  var v := Get(m, U("plan_year"));
  if !(v.Some? && YearGood(v.v)) then [] else if y == 2027 then [2027.0, 41.33, 9850.0, 7150.0, 4450.0, 14800.0, 10750.0, 6700.0] else [2026.0, 35.09, 9250.0, 6750.0, 4200.0]
}
function Base(m: seq<(seq<int>, J)>, dA: real, dB: real): Sc {
  var pv := Get(m, U("medigap_plan_type"));
  var cv := Get(m, U("ma_drug_coverage_included"));
  Sc(Num(m, U("irmaa_tier")).Floor, Num(m, U("primary_visits_per_year")), Num(m, U("specialist_visits_per_year")), Num(m, U("admissions_per_year")), Num(m, U("length_of_stay_days")), Num(m, U("outpatient_charges_usd")), Num(m, U("annual_drug_cost_usd")), Num(m, U("medigap_premium_monthly_usd")),
    if pv.Some? && pv.v.JStr? then PlanIx(pv.v.s) else 3, Num(m, U("part_d_premium_monthly_usd")), dA, Num(m, U("ma_premium_monthly_usd")), Num(m, U("part_b_giveback_monthly_usd")), Num(m, U("ma_primary_copay_usd")), Num(m, U("ma_specialist_copay_usd")), Num(m, U("ma_inpatient_copay_per_day_usd")), Num(m, U("ma_inpatient_copay_days")), Num(m, U("ma_outpatient_coinsurance_pct")), Num(m, U("ma_moop_usd")), cv.Some? && cv.v.JBool? && cv.v.b, dB)
}
function Ceil(p: Sc, t: RunR, bad: RunR, cs: seq<seq<real>>, y: int): (Opt<real>, seq<int>) requires WellC(cs) {
  var yt := if y == 2027 then U("2027") else U("2026");
  if p.plan == 0 then (Some(Money(t.a.prem + cs[2][0] + cs[7][0])), U("premiums + Part B deductible + ") + yt + U(" Part D out-of-pocket cap"))
  else if p.plan == 2 then (Some(Money(t.a.prem + cs[9][0] + cs[7][0])), U("premiums + high-deductible Plan G deductible + ") + yt + U(" Part D out-of-pocket cap (proxy: the day-150 lifetime limit and benefit-period structure are not fully captured)"))
  else if p.plan == 1 then (Some(Money(bad.a.total)), U("bad-year Path A total used as a proxy -- Plan N has no defined annual maximum"))
  else (None, U("none -- Original Medicare with no Medigap supplement has no annual out-of-pocket maximum"))
}
lemma ConstsWell(m: seq<(seq<int>, J)>, y: int) ensures WellC(Consts(m, y)) {
  forall i | 0 <= i < 10 ensures (i < 2 ==> |CVal(m, y, i)| == 6) && (i >= 2 ==> |CVal(m, y, i)| == 1) {
    var v := CIn(m, i);
    if v.Some? && COk(v.v, i) { assert |Vals(v.v)| == (if i < 2 then 6 else 1); }
  }
}
opaque function ResF(m: seq<(seq<int>, J)>, y: int, cs: seq<seq<real>>, aA: real, aB: real, errs: seq<seq<int>>): Opt<Res> requires WellC(cs) {
  if |errs| > 0 then None else
  var b := Base(m, aA, aB);
  var byAdm := Opt3(m, "bad_year_admissions", 2.0); var byLos := Opt3(m, "bad_year_length_of_stay_days", 7.0); var byMult := Opt3(m, "bad_year_charge_multiplier", 3.0);
  var bad := b.(adm := byAdm, los := byLos, outp := Mul(b.outp, byMult), drug := Mul(b.drug, byMult));
  if !(0 <= b.tier < 6) then None else
  var t := Run(b, cs); var w := Run(bad, cs);
  var ce := Ceil(b, t, w, cs, y);
  var diff := Money(t.a.total - t.b.total); var bdiff := Money(w.a.total - w.b.total);
  Some(Res(b.tier, [b, bad], [t, w], byAdm, byLos, byMult, Money(Mul(b.outp, byMult)), Money(Mul(b.drug, byMult)),
    Get(m, U("bad_year_admissions")).None? || Get(m, U("bad_year_length_of_stay_days")).None? || Get(m, U("bad_year_charge_multiplier")).None?,
    diff, Side(diff), bdiff, Side(bdiff), ce.0, ce.1, Money(t.b.prem + (if t.b.moopNot then t.b.medRaw else b.moop) + cs[7][0])))
}
opaque function Compute(pp: Opt<J>): Out {
  var m := Members(pp);
  var y := Year(m);
  var cs := Consts(m, y);
  ConstsWell(m, y);
  var errs := Errors(pp);
  var dA := UsdOr0(m, "part_d_deductible_a_usd"); var dB := UsdOr0(m, "ma_plan_drug_deductible_usd");
  var aA := Min(dA, cs[6][0]); var aB := Min(dB, cs[6][0]);
  var pv := Get(m, U("medigap_plan_type"));
  Out(y, errs, if pv.Some? && pv.v.JStr? && pv.v.s in PLANS then Some(pv.v.s) else None, cs, RefFigs(m, y), COv(m, y, 0), aA, dA > cs[6][0], aB, dB > cs[6][0], ResF(m, y, cs, aA, aB, errs),
    if y == 2027 then BASIS27 else BASIS26, if y == 2027 then SCOPE27 else SCOPE26, ROUNDING, CITES)
}

method TwinCompute(pp: Opt<J>) returns (o: Out)
  ensures o.year == (if SF(pp, "plan_year").Some? && SF(pp, "plan_year").v.JNum? && SF(pp, "plan_year").v.r == 2027.0 then 2027 else 2026)
  ensures o.errors == SE0(pp) + SCErr(pp, 0) + SUnk(pp, 0) + SYErr(pp) + SReq(pp, 0) + SPlanE(pp) + SCovE(pp) + SOptE(pp, 0)
  ensures o.res.Some? <==> o.errors == []
  ensures o.plan == (if SF(pp, "medigap_plan_type").Some? && SF(pp, "medigap_plan_type").v.JStr? && SF(pp, "medigap_plan_type").v.s in [U("PlanG"), U("PlanN"), U("HDG"), U("None")] then Some(SF(pp, "medigap_plan_type").v.s) else None)
  ensures |o.consts| == 10 && (forall i :: 0 <= i < 2 ==> o.consts[i] == SArr(pp, i)) && forall i :: 2 <= i < 10 ==> o.consts[i] == [SCS(pp, i)]
  ensures o.ovs == SOvs(pp, 0)
  ensures o.refFigs == (if !(SF(pp, "plan_year").Some? && SF(pp, "plan_year").v.JNum? && (SF(pp, "plan_year").v.r == 2026.0 || SF(pp, "plan_year").v.r == 2027.0)) then [] else if o.year == 2027 then [2027.0, 41.33, 9850.0, 7150.0, 4450.0, 14800.0, 10750.0, 6700.0] else [2026.0, 35.09, 9250.0, 6750.0, 4200.0])
  ensures o.dA == SMin(SUsd0(pp, "part_d_deductible_a_usd"), SCS(pp, 6)) && o.dAClamped == (SUsd0(pp, "part_d_deductible_a_usd") > SCS(pp, 6))
  ensures o.dB == SMin(SUsd0(pp, "ma_plan_drug_deductible_usd"), SCS(pp, 6)) && o.dBClamped == (SUsd0(pp, "ma_plan_drug_deductible_usd") > SCS(pp, 6))
  ensures o.res.Some? ==> |o.res.v.sc| == 2 && |o.res.v.runs| == 2 && o.res.v.tier == o.res.v.sc[0].tier && o.res.v.sc[0] == Sc(SN(pp, "irmaa_tier").Floor, SN(pp, "primary_visits_per_year"), SN(pp, "specialist_visits_per_year"), SN(pp, "admissions_per_year"), SN(pp, "length_of_stay_days"), SN(pp, "outpatient_charges_usd"), SN(pp, "annual_drug_cost_usd"), SN(pp, "medigap_premium_monthly_usd"), SPlan(pp), SN(pp, "part_d_premium_monthly_usd"), o.dA, SN(pp, "ma_premium_monthly_usd"), SN(pp, "part_b_giveback_monthly_usd"), SN(pp, "ma_primary_copay_usd"), SN(pp, "ma_specialist_copay_usd"), SN(pp, "ma_inpatient_copay_per_day_usd"), SN(pp, "ma_inpatient_copay_days"), SN(pp, "ma_outpatient_coinsurance_pct"), SN(pp, "ma_moop_usd"), SF(pp, "ma_drug_coverage_included") == Some(JBool(true)), o.dB)
  ensures o.res.Some? ==> o.res.v.byAdm == SOr(pp, "bad_year_admissions", 2.0) && o.res.v.byLos == SOr(pp, "bad_year_length_of_stay_days", 7.0) && o.res.v.byMult == SOr(pp, "bad_year_charge_multiplier", 3.0)
  ensures o.res.Some? ==> o.res.v.sc[1] == o.res.v.sc[0].(adm := o.res.v.byAdm, los := o.res.v.byLos, outp := Mul(o.res.v.sc[0].outp, o.res.v.byMult), drug := Mul(o.res.v.sc[0].drug, o.res.v.byMult))
  ensures o.res.Some? ==> o.res.v.byOutp == SM(Mul(o.res.v.sc[0].outp, o.res.v.byMult)) && o.res.v.byDrug == SM(Mul(o.res.v.sc[0].drug, o.res.v.byMult))
  ensures o.res.Some? ==> o.res.v.defaults == (SF(pp, "bad_year_admissions").None? || SF(pp, "bad_year_length_of_stay_days").None? || SF(pp, "bad_year_charge_multiplier").None?)
  ensures o.res.Some? ==> forall k :: 0 <= k < 2 ==> o.res.v.runs[k].partB == SM(STier(pp, 0, o.res.v.sc[k].tier) * 12.0) && o.res.v.runs[k].partD == SM(STier(pp, 1, o.res.v.sc[k].tier) * 12.0)
  ensures o.res.Some? ==> forall k :: 0 <= k < 2 ==> var p := o.res.v.sc[k]; var q := o.res.v.runs[k]; q.a.prem == SM(q.partB + 12.0 * p.mgPrem + 12.0 * p.pdPrem + q.partD)
  ensures o.res.Some? ==> forall k :: 0 <= k < 2 && o.res.v.sc[k].plan == 0 ==> o.res.v.runs[k].a.med == SM(SCS(pp, 2))
  ensures o.res.Some? ==> forall k :: 0 <= k < 2 && o.res.v.sc[k].plan == 1 ==> var p := o.res.v.sc[k]; o.res.v.runs[k].a.med == SM(SCS(pp, 2) + Mul((p.prim + p.spec), SCS(pp, 8)))
  ensures o.res.Some? ==> forall k :: 0 <= k < 2 && o.res.v.sc[k].plan == 2 ==> var p := o.res.v.sc[k]; o.res.v.runs[k].a.med == SM(SMin(SM(Mul(SCS(pp, 3), p.adm) + SCS(pp, 2) + p.outp / 5.0), SCS(pp, 9)))
  ensures o.res.Some? ==> forall k :: 0 <= k < 2 ==> var p := o.res.v.sc[k]; var d61 := SMax(0.0, SMin(p.los, 90.0) - 60.0); var dr := SMax(0.0, SMin(p.los, 150.0) - 90.0); o.res.v.runs[k].a.day == (if p.plan == 2 || p.plan == 3 then Some(DayC(d61, dr, SMax(0.0, p.los - 150.0), p.los > 150.0, SM(Mul((Mul(d61, SCS(pp, 4)) + Mul(dr, SCS(pp, 5))), p.adm)))) else None)
  ensures o.res.Some? ==> forall k :: 0 <= k < 2 && o.res.v.sc[k].plan == 3 ==> var p := o.res.v.sc[k]; o.res.v.runs[k].a.med == SM(Mul(SCS(pp, 3), p.adm) + o.res.v.runs[k].a.day.v.coins + SCS(pp, 2) + SMax(0.0, p.outp - SCS(pp, 2)) / 5.0)
  ensures o.res.Some? ==> forall k :: 0 <= k < 2 ==> o.res.v.runs[k].a.exhausted == ((o.res.v.sc[k].plan == 2 || o.res.v.sc[k].plan == 3) && o.res.v.sc[k].los > 150.0)
  ensures o.res.Some? ==> forall k :: 0 <= k < 2 ==> var p := o.res.v.sc[k]; var dp := SMax(0.0, SMin(p.drug, p.dedA)); var bc := SM(dp + SM(SMax(0.0, p.drug - p.dedA) / 4.0)); o.res.v.runs[k].a.dp == DP(SM(dp), SM(SMax(0.0, p.drug - p.dedA) / 4.0), bc, SM(SMin(bc, SCS(pp, 7))), bc > SCS(pp, 7))
  ensures o.res.Some? ==> forall k :: 0 <= k < 2 ==> var q := o.res.v.runs[k]; q.a.drugs == q.a.dp.after && q.a.total == SM(q.a.prem + q.a.med + q.a.drugs)
  ensures o.res.Some? ==> forall k :: 0 <= k < 2 ==> var p := o.res.v.sc[k]; var q := o.res.v.runs[k]; q.b.premRaw == SM(q.partB - 12.0 * p.give + 12.0 * p.maPrem + (if p.cov then q.partD else 0.0)) && q.b.prem == SMax(0.0, q.b.premRaw) && q.b.floored == (q.b.premRaw < 0.0)
  ensures o.res.Some? ==> forall k :: 0 <= k < 2 ==> var p := o.res.v.sc[k]; var q := o.res.v.runs[k]; q.b.visits == SM(Mul(p.prim, p.maPrim) + Mul(p.spec, p.maSpec)) && q.b.inp == SM(Mul(Mul(p.adm, SMin(p.los, p.inpDays)), p.inpDay)) && q.b.outp == SM(Mul(p.outp, p.coins) / 100.0) && q.b.medRaw == SM(q.b.visits + q.b.inp + q.b.outp)
  ensures o.res.Some? ==> forall k :: 0 <= k < 2 ==> var p := o.res.v.sc[k]; var q := o.res.v.runs[k]; q.b.moopNot == (p.moop <= 0.0) && q.b.med == (if p.moop <= 0.0 then q.b.medRaw else SM(SMin(q.b.medRaw, p.moop))) && q.b.moopReached == (p.moop > 0.0 && q.b.medRaw > p.moop)
  ensures o.res.Some? ==> forall k :: 0 <= k < 2 ==> var p := o.res.v.sc[k]; var dp := SMax(0.0, SMin(p.drug, p.dedB)); var bc := SM(dp + SM(SMax(0.0, p.drug - p.dedB) / 4.0)); o.res.v.runs[k].b.dp == (if p.cov then DP(SM(dp), SM(SMax(0.0, p.drug - p.dedB) / 4.0), bc, SM(SMin(bc, SCS(pp, 7))), bc > SCS(pp, 7)) else DP(SM(p.drug), 0.0, SM(p.drug), SM(p.drug), false))
  ensures o.res.Some? ==> forall k :: 0 <= k < 2 ==> var q := o.res.v.runs[k]; q.b.drugs == q.b.dp.after && q.b.uncovered == !o.res.v.sc[k].cov && q.b.total == SM(q.b.prem + q.b.med + q.b.drugs)
  ensures o.res.Some? ==> o.res.v.diff == SM(o.res.v.runs[0].a.total - o.res.v.runs[0].b.total) && o.res.v.bdiff == SM(o.res.v.runs[1].a.total - o.res.v.runs[1].b.total)
  ensures o.res.Some? ==> o.res.v.lower == (if o.res.v.diff > 0.0 then U("B") else if o.res.v.diff < 0.0 then U("A") else U("tie")) && o.res.v.blower == (if o.res.v.bdiff > 0.0 then U("B") else if o.res.v.bdiff < 0.0 then U("A") else U("tie"))
  ensures o.res.Some? && o.res.v.sc[0].plan == 0 ==> o.res.v.aCeil == Some(SM(o.res.v.runs[0].a.prem + SCS(pp, 2) + SCS(pp, 7))) && o.res.v.aBasis == U("premiums + Part B deductible + ") + SYearText(o.year) + U(" Part D out-of-pocket cap")
  ensures o.res.Some? && o.res.v.sc[0].plan == 1 ==> o.res.v.aCeil == Some(SM(o.res.v.runs[1].a.total)) && o.res.v.aBasis == U("bad-year Path A total used as a proxy -- Plan N has no defined annual maximum")
  ensures o.res.Some? && o.res.v.sc[0].plan == 2 ==> o.res.v.aCeil == Some(SM(o.res.v.runs[0].a.prem + SCS(pp, 9) + SCS(pp, 7))) && o.res.v.aBasis == U("premiums + high-deductible Plan G deductible + ") + SYearText(o.year) + U(" Part D out-of-pocket cap (proxy: the day-150 lifetime limit and benefit-period structure are not fully captured)")
  ensures o.res.Some? && o.res.v.sc[0].plan == 3 ==> o.res.v.aCeil == None && o.res.v.aBasis == U("none -- Original Medicare with no Medigap supplement has no annual out-of-pocket maximum")
  ensures o.res.Some? ==> o.res.v.bCeil == SM(o.res.v.runs[0].b.prem + (if o.res.v.runs[0].b.moopNot then o.res.v.runs[0].b.medRaw else o.res.v.sc[0].moop) + SCS(pp, 7))
{
  o := Compute(pp);
  Group1(pp); Group2(pp); Group3(pp); Group4(pp); Group5(pp); Group6(pp);
}

method TwinComputeFull(pp: Opt<J>) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt<J>)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.year == (if SF(pp, "plan_year").Some? && SF(pp, "plan_year").v.JNum? && SF(pp, "plan_year").v.r == 2027.0 then 2027 else 2026);
  assert o.errors == SE0(pp) + SCErr(pp, 0) + SUnk(pp, 0) + SYErr(pp) + SReq(pp, 0) + SPlanE(pp) + SCovE(pp) + SOptE(pp, 0);
  assert o.res.Some? <==> o.errors == [];
  assert o.plan == (if SF(pp, "medigap_plan_type").Some? && SF(pp, "medigap_plan_type").v.JStr? && SF(pp, "medigap_plan_type").v.s in [U("PlanG"), U("PlanN"), U("HDG"), U("None")] then Some(SF(pp, "medigap_plan_type").v.s) else None);
  assert |o.consts| == 10 && (forall i :: 0 <= i < 2 ==> o.consts[i] == SArr(pp, i)) && forall i :: 2 <= i < 10 ==> o.consts[i] == [SCS(pp, i)];
  assert o.ovs == SOvs(pp, 0);
  assert o.refFigs == (if !(SF(pp, "plan_year").Some? && SF(pp, "plan_year").v.JNum? && (SF(pp, "plan_year").v.r == 2026.0 || SF(pp, "plan_year").v.r == 2027.0)) then [] else if o.year == 2027 then [2027.0, 41.33, 9850.0, 7150.0, 4450.0, 14800.0, 10750.0, 6700.0] else [2026.0, 35.09, 9250.0, 6750.0, 4200.0]);
  assert o.dA == SMin(SUsd0(pp, "part_d_deductible_a_usd"), SCS(pp, 6)) && o.dAClamped == (SUsd0(pp, "part_d_deductible_a_usd") > SCS(pp, 6));
  assert o.dB == SMin(SUsd0(pp, "ma_plan_drug_deductible_usd"), SCS(pp, 6)) && o.dBClamped == (SUsd0(pp, "ma_plan_drug_deductible_usd") > SCS(pp, 6));
  assert o.res.Some? ==> |o.res.v.sc| == 2 && |o.res.v.runs| == 2 && o.res.v.tier == o.res.v.sc[0].tier && o.res.v.sc[0] == Sc(SN(pp, "irmaa_tier").Floor, SN(pp, "primary_visits_per_year"), SN(pp, "specialist_visits_per_year"), SN(pp, "admissions_per_year"), SN(pp, "length_of_stay_days"), SN(pp, "outpatient_charges_usd"), SN(pp, "annual_drug_cost_usd"), SN(pp, "medigap_premium_monthly_usd"), SPlan(pp), SN(pp, "part_d_premium_monthly_usd"), o.dA, SN(pp, "ma_premium_monthly_usd"), SN(pp, "part_b_giveback_monthly_usd"), SN(pp, "ma_primary_copay_usd"), SN(pp, "ma_specialist_copay_usd"), SN(pp, "ma_inpatient_copay_per_day_usd"), SN(pp, "ma_inpatient_copay_days"), SN(pp, "ma_outpatient_coinsurance_pct"), SN(pp, "ma_moop_usd"), SF(pp, "ma_drug_coverage_included") == Some(JBool(true)), o.dB);
  assert o.res.Some? ==> o.res.v.byAdm == SOr(pp, "bad_year_admissions", 2.0) && o.res.v.byLos == SOr(pp, "bad_year_length_of_stay_days", 7.0) && o.res.v.byMult == SOr(pp, "bad_year_charge_multiplier", 3.0);
  assert o.res.Some? ==> o.res.v.sc[1] == o.res.v.sc[0].(adm := o.res.v.byAdm, los := o.res.v.byLos, outp := Mul(o.res.v.sc[0].outp, o.res.v.byMult), drug := Mul(o.res.v.sc[0].drug, o.res.v.byMult));
  assert o.res.Some? ==> o.res.v.byOutp == SM(Mul(o.res.v.sc[0].outp, o.res.v.byMult)) && o.res.v.byDrug == SM(Mul(o.res.v.sc[0].drug, o.res.v.byMult));
  assert o.res.Some? ==> o.res.v.defaults == (SF(pp, "bad_year_admissions").None? || SF(pp, "bad_year_length_of_stay_days").None? || SF(pp, "bad_year_charge_multiplier").None?);
  assert o.res.Some? ==> forall k :: 0 <= k < 2 ==> o.res.v.runs[k].partB == SM(STier(pp, 0, o.res.v.sc[k].tier) * 12.0) && o.res.v.runs[k].partD == SM(STier(pp, 1, o.res.v.sc[k].tier) * 12.0);
  assert o.res.Some? ==> forall k :: 0 <= k < 2 ==> var p := o.res.v.sc[k]; var q := o.res.v.runs[k]; q.a.prem == SM(q.partB + 12.0 * p.mgPrem + 12.0 * p.pdPrem + q.partD);
  assert o.res.Some? ==> forall k :: 0 <= k < 2 && o.res.v.sc[k].plan == 0 ==> o.res.v.runs[k].a.med == SM(SCS(pp, 2));
  assert o.res.Some? ==> forall k :: 0 <= k < 2 && o.res.v.sc[k].plan == 1 ==> var p := o.res.v.sc[k]; o.res.v.runs[k].a.med == SM(SCS(pp, 2) + Mul((p.prim + p.spec), SCS(pp, 8)));
  assert o.res.Some? ==> forall k :: 0 <= k < 2 && o.res.v.sc[k].plan == 2 ==> var p := o.res.v.sc[k]; o.res.v.runs[k].a.med == SM(SMin(SM(Mul(SCS(pp, 3), p.adm) + SCS(pp, 2) + p.outp / 5.0), SCS(pp, 9)));
  assert o.res.Some? ==> forall k :: 0 <= k < 2 ==> var p := o.res.v.sc[k]; var d61 := SMax(0.0, SMin(p.los, 90.0) - 60.0); var dr := SMax(0.0, SMin(p.los, 150.0) - 90.0); o.res.v.runs[k].a.day == (if p.plan == 2 || p.plan == 3 then Some(DayC(d61, dr, SMax(0.0, p.los - 150.0), p.los > 150.0, SM(Mul((Mul(d61, SCS(pp, 4)) + Mul(dr, SCS(pp, 5))), p.adm)))) else None);
  assert o.res.Some? ==> forall k :: 0 <= k < 2 && o.res.v.sc[k].plan == 3 ==> var p := o.res.v.sc[k]; o.res.v.runs[k].a.med == SM(Mul(SCS(pp, 3), p.adm) + o.res.v.runs[k].a.day.v.coins + SCS(pp, 2) + SMax(0.0, p.outp - SCS(pp, 2)) / 5.0);
  assert o.res.Some? ==> forall k :: 0 <= k < 2 ==> o.res.v.runs[k].a.exhausted == ((o.res.v.sc[k].plan == 2 || o.res.v.sc[k].plan == 3) && o.res.v.sc[k].los > 150.0);
  assert o.res.Some? ==> forall k :: 0 <= k < 2 ==> var p := o.res.v.sc[k]; var dp := SMax(0.0, SMin(p.drug, p.dedA)); var bc := SM(dp + SM(SMax(0.0, p.drug - p.dedA) / 4.0)); o.res.v.runs[k].a.dp == DP(SM(dp), SM(SMax(0.0, p.drug - p.dedA) / 4.0), bc, SM(SMin(bc, SCS(pp, 7))), bc > SCS(pp, 7));
  assert o.res.Some? ==> forall k :: 0 <= k < 2 ==> var q := o.res.v.runs[k]; q.a.drugs == q.a.dp.after && q.a.total == SM(q.a.prem + q.a.med + q.a.drugs);
  assert o.res.Some? ==> forall k :: 0 <= k < 2 ==> var p := o.res.v.sc[k]; var q := o.res.v.runs[k]; q.b.premRaw == SM(q.partB - 12.0 * p.give + 12.0 * p.maPrem + (if p.cov then q.partD else 0.0)) && q.b.prem == SMax(0.0, q.b.premRaw) && q.b.floored == (q.b.premRaw < 0.0);
  assert o.res.Some? ==> forall k :: 0 <= k < 2 ==> var p := o.res.v.sc[k]; var q := o.res.v.runs[k]; q.b.visits == SM(Mul(p.prim, p.maPrim) + Mul(p.spec, p.maSpec)) && q.b.inp == SM(Mul(Mul(p.adm, SMin(p.los, p.inpDays)), p.inpDay)) && q.b.outp == SM(Mul(p.outp, p.coins) / 100.0) && q.b.medRaw == SM(q.b.visits + q.b.inp + q.b.outp);
  assert o.res.Some? ==> forall k :: 0 <= k < 2 ==> var p := o.res.v.sc[k]; var q := o.res.v.runs[k]; q.b.moopNot == (p.moop <= 0.0) && q.b.med == (if p.moop <= 0.0 then q.b.medRaw else SM(SMin(q.b.medRaw, p.moop))) && q.b.moopReached == (p.moop > 0.0 && q.b.medRaw > p.moop);
  assert o.res.Some? ==> forall k :: 0 <= k < 2 ==> var p := o.res.v.sc[k]; var dp := SMax(0.0, SMin(p.drug, p.dedB)); var bc := SM(dp + SM(SMax(0.0, p.drug - p.dedB) / 4.0)); o.res.v.runs[k].b.dp == (if p.cov then DP(SM(dp), SM(SMax(0.0, p.drug - p.dedB) / 4.0), bc, SM(SMin(bc, SCS(pp, 7))), bc > SCS(pp, 7)) else DP(SM(p.drug), 0.0, SM(p.drug), SM(p.drug), false));
  assert o.res.Some? ==> forall k :: 0 <= k < 2 ==> var q := o.res.v.runs[k]; q.b.drugs == q.b.dp.after && q.b.uncovered == !o.res.v.sc[k].cov && q.b.total == SM(q.b.prem + q.b.med + q.b.drugs);
  assert o.res.Some? ==> o.res.v.diff == SM(o.res.v.runs[0].a.total - o.res.v.runs[0].b.total) && o.res.v.bdiff == SM(o.res.v.runs[1].a.total - o.res.v.runs[1].b.total);
  assert o.res.Some? ==> o.res.v.lower == (if o.res.v.diff > 0.0 then U("B") else if o.res.v.diff < 0.0 then U("A") else U("tie")) && o.res.v.blower == (if o.res.v.bdiff > 0.0 then U("B") else if o.res.v.bdiff < 0.0 then U("A") else U("tie"));
  assert o.res.Some? && o.res.v.sc[0].plan == 0 ==> o.res.v.aCeil == Some(SM(o.res.v.runs[0].a.prem + SCS(pp, 2) + SCS(pp, 7))) && o.res.v.aBasis == U("premiums + Part B deductible + ") + SYearText(o.year) + U(" Part D out-of-pocket cap");
  assert o.res.Some? && o.res.v.sc[0].plan == 1 ==> o.res.v.aCeil == Some(SM(o.res.v.runs[1].a.total)) && o.res.v.aBasis == U("bad-year Path A total used as a proxy -- Plan N has no defined annual maximum");
  assert o.res.Some? && o.res.v.sc[0].plan == 2 ==> o.res.v.aCeil == Some(SM(o.res.v.runs[0].a.prem + SCS(pp, 9) + SCS(pp, 7))) && o.res.v.aBasis == U("premiums + high-deductible Plan G deductible + ") + SYearText(o.year) + U(" Part D out-of-pocket cap (proxy: the day-150 lifetime limit and benefit-period structure are not fully captured)");
  assert o.res.Some? && o.res.v.sc[0].plan == 3 ==> o.res.v.aCeil == None && o.res.v.aBasis == U("none -- Original Medicare with no Medigap supplement has no annual out-of-pocket maximum");
  assert o.res.Some? ==> o.res.v.bCeil == SM(o.res.v.runs[0].b.prem + (if o.res.v.runs[0].b.moopNot then o.res.v.runs[0].b.medRaw else o.res.v.sc[0].moop) + SCS(pp, 7));
}

// ---- JSON text and fixed texts (used by the model and by the clauses alike) ----
// ---- JSON.stringify, with the number text JavaScript writes for each input number ----
function HexD(d: int): int { if d < 10 then 48 + d else 87 + d }
function Hex4(c: int): seq<int> { [HexD(c / 4096 % 16), HexD(c / 256 % 16), HexD(c / 16 % 16), HexD(c % 16)] }
function EscAt(s: seq<int>, i: int): seq<int> requires 0 <= i < |s| {
  var c := s[i];
  if c == 34 then [92, 34] else if c == 92 then [92, 92]
  else if c == 8 then [92, 98] else if c == 9 then [92, 116] else if c == 10 then [92, 110] else if c == 12 then [92, 102] else if c == 13 then [92, 114]
  else if 0 <= c < 32 then [92, 117] + Hex4(c)
  else if 55296 <= c <= 56319 && !(i + 1 < |s| && 56320 <= s[i + 1] <= 57343) then [92, 117] + Hex4(c)
  else if 56320 <= c <= 57343 && !(i > 0 && 55296 <= s[i - 1] <= 56319) then [92, 117] + Hex4(c)
  else [c]
}
function EscFrom(s: seq<int>, i: nat): seq<int> decreases |s| - i { if i >= |s| then [] else EscAt(s, i) + EscFrom(s, i + 1) }
function Quote(s: seq<int>): seq<int> { [34] + EscFrom(s, 0) + [34] }
function JText(j: J): seq<int> decreases j {
  match j
  case JNull => U("null")
  case JBool(b) => if b then U("true") else U("false")
  case JNum(_, t) => t
  case JStr(s) => Quote(s)
  case JArr(a) => [91] + ArrT(a, 0) + [93]
  case JObj(o) => [123] + ObjT(o, 0) + [125]
}
function ArrT(a: seq<J>, i: nat): seq<int> decreases a, |a| - i { if i >= |a| then [] else (if i > 0 then [44] else []) + JText(a[i]) + ArrT(a, i + 1) }
function ObjT(o: seq<(seq<int>, J)>, i: nat): seq<int> decreases o, |o| - i { if i >= |o| then [] else (if i > 0 then [44] else []) + KV(o[i]) + ObjT(o, i + 1) }
function KV(kv: (seq<int>, J)): seq<int> decreases kv { Quote(kv.0) + [58] + JText(kv.1) }
function IntText(n: nat): seq<int> decreases n { if n < 10 then [48 + n] else IntText(n / 10) + [48 + n % 10] }
function GotText(v: Opt<J>): seq<int> { if v.None? || v.v.JNull? then U("missing") else JText(v.v) }

const BASIS26: seq<seq<int>> := [U("2026 Part A inpatient hospital deductible $1,736; days 61-90 $434/day; lifetime reserve days $868/day (CMS 2026 Medicare Parts A & B Premiums and Deductibles fact sheet; medicare.gov inpatient hospital coverage)."),
  U("2026 Part B deductible $283; enrollee pays 20% of the Medicare-approved amount above it (same fact sheet)."),
  U("Medigap Plan G and Plan N do not cover the Part B deductible; Plan N charges up to $20 per office visit; high-deductible F/G is $2,950 in 2026 (medicare.gov Medigap plan benefit comparison)."),
  U("2026 Part D deductible $615, 25% standard coinsurance, $2,100 annual out-of-pocket threshold, $0 cost sharing in the catastrophic phase (CMS Final CY 2026 Part D Redesign Program Instructions; CMS 2026 MA and Part D Rate Announcement)."),
  U("2026 Medicare Advantage in-network out-of-pocket limit may not exceed $9,250 and excludes Part D spending (KFF analysis of the CMS MA enrollment and benefit landscape).")]
const BASIS27: seq<seq<int>> := [U("2027 Part A inpatient hospital deductible $1,776; days 61-90 $444/day; lifetime reserve days $888/day (CMS 2027 Medicare Parts A & B Premiums and Deductibles fact sheet, https://www.cms.gov/newsroom/fact-sheets/2027-medicare-parts-b-premiums-deductibles)."),
  U("2027 Part B deductible $292; standard monthly premium $209.40 with IRMAA totals 293.10 / 418.80 / 544.40 / 670.00 / 711.80; enrollee pays 20% of the Medicare-approved amount above the deductible (same fact sheet)."),
  U("Medigap Plan G and Plan N do not cover the Part B deductible; Plan N charges up to $20 per office visit; high-deductible F/G/J is $3,050 in 2027 (https://www.cms.gov/files/document/cy-2027-medigap-high-deductible-options-fjg.pdf)."),
  U("2027 Part D deductible $700, 25% standard coinsurance, $2,400 annual out-of-pocket threshold, $0 cost sharing in the catastrophic phase; Part D IRMAA 0 / 15.40 / 39.70 / 64.00 / 88.30 / 96.40 (CMS CY 2027 Rate Announcement Attachment V Table V-2, https://www.cms.gov/files/document/2027-announcement.pdf; Parts A & B fact sheet)."),
  U("2027 Medicare Advantage in-network out-of-pocket limit may not exceed $9,850 (mandatory; intermediate $7,150, lower $4,450) and excludes Part D spending; source is the CMS CY 2027 MOOP cost-sharing limit calculation workbook, https://www.cms.gov/files/zip/cy-2027-moop-cost-sharing-limit-calculations.zip (the final standards memo is not published on cms.gov).")]
const SCOPE26: seq<int> := U("Verify-only annual-cost projection of two caller-declared enrollment paths from published 2026 benefit parameters. It does not compare provider networks, formularies, prior-authorization rules or plan availability, it does not price any specific plan or county, and it does not assert that any actual bill is correct. Estimate only -- not an official CMS, plan or SHIP communication, and not financial, tax or legal advice.")
const SCOPE27: seq<int> := U("Verify-only annual-cost projection of two caller-declared enrollment paths from published 2027 benefit parameters. It does not compare provider networks, formularies, prior-authorization rules or plan availability, it does not price any specific plan or county, and it does not assert that any actual bill is correct. Estimate only -- not an official CMS, plan or SHIP communication, and not financial, tax or legal advice.")
const ROUNDING: seq<int> := U("half_up_to_cent_on_every_intermediate_money_amount")
const CITES: seq<seq<int>> := [U("G1"), U("G2"), U("G3"), U("G4"), U("G5"), U("G6"), U("G7"), U("G8"), U("G9"), U("G11")]

// ---- specification helpers (separate from the model's functions) ----
ghost function SMem(pp: Opt<J>): seq<(seq<int>, J)> { match pp case None => [] case Some(v) => (match v case JObj(o) => o case _ => []) }
ghost function SLook(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> decreases |o| { if o == [] then None else if o[0].0 != k then SLook(o[1..], k) else Some(o[0].1) }
ghost function SFS(pp: Opt<J>, k: seq<int>): Opt<J> { SLook(SMem(pp), k) }
ghost function SF(pp: Opt<J>, k: string): Opt<J> { SFS(pp, U(k)) }
ghost function SN(pp: Opt<J>, k: string): real { match SF(pp, k) case Some(JNum(r, _)) => r case _ => 0.0 }
ghost function SOr(pp: Opt<J>, k: string, d: real): real { match SF(pp, k) case Some(JNum(r, _)) => r case _ => d }
ghost opaque function SM(x: real): real { ((x * 100.0 + 0.5).Floor as real) / 100.0 }
ghost function SMin(a: real, b: real): real { if b < a then b else a }
ghost function SMax(a: real, b: real): real { if b > a then b else a }
ghost predicate SUsdJ(v: J) { v.JNum? && v.r >= 0.0 && v.r <= 1000000000.0 }
ghost function SUsd0(pp: Opt<J>, k: string): real { var v := SF(pp, k); if v.Some? && SUsdJ(v.v) then v.v.r else 0.0 }
ghost function SYear(pp: Opt<J>): int { var v := SF(pp, "plan_year"); if v.Some? && v.v.JNum? && v.v.r == 2027.0 then 2027 else 2026 }
ghost function SYearText(y: int): seq<int> { if y == 2026 then U("2026") else U("2027") }
ghost function SPlan(pp: Opt<J>): int { match SF(pp, "medigap_plan_type") case Some(JStr(s)) => (if s == U("PlanG") then 0 else if s == U("PlanN") then 1 else if s == U("HDG") then 2 else 3) case _ => 3 }
const SCN: seq<seq<int>> := [U("part_b_premium_by_irmaa_tier_usd"), U("part_d_irmaa_surcharge_by_tier_usd"), U("part_b_deductible_usd"), U("part_a_deductible_usd"), U("part_a_days_61_to_90_coinsurance_usd"), U("part_a_lifetime_reserve_coinsurance_usd"), U("part_d_max_deductible_usd"), U("part_d_out_of_pocket_cap_usd"), U("plan_n_office_visit_copay_usd"), U("high_deductible_plan_g_deductible_usd")]
ghost function SOffArr(y: int, i: int): seq<real> { if i == 0 then (if y == 2027 then [209.4, 293.1, 418.8, 544.4, 670.0, 711.8] else [202.9, 284.1, 405.8, 527.5, 649.2, 689.9]) else (if y == 2027 then [0.0, 15.4, 39.7, 64.0, 88.3, 96.4] else [0.0, 14.5, 37.5, 60.4, 83.3, 91.0]) }
ghost function SOffS(y: int, i: int): real { if y == 2027 then [0.0, 0.0, 292.0, 1776.0, 444.0, 888.0, 700.0, 2400.0, 20.0, 3050.0][i % 10] else [0.0, 0.0, 283.0, 1736.0, 434.0, 868.0, 615.0, 2100.0, 20.0, 2950.0][i % 10] }
ghost function SOffT(y: int, i: int): seq<seq<int>> {
  if i == 0 then (if y == 2027 then [U("209.4"), U("293.1"), U("418.8"), U("544.4"), U("670"), U("711.8")] else [U("202.9"), U("284.1"), U("405.8"), U("527.5"), U("649.2"), U("689.9")])
  else if i == 1 then (if y == 2027 then [U("0"), U("15.4"), U("39.7"), U("64"), U("88.3"), U("96.4")] else [U("0"), U("14.5"), U("37.5"), U("60.4"), U("83.3"), U("91")])
  else if y == 2027 then [[U("292")], [U("1776")], [U("444")], [U("888")], [U("700")], [U("2400")], [U("20")], [U("3050")]][(i - 2) % 8]
  else [[U("283")], [U("1736")], [U("434")], [U("868")], [U("615")], [U("2100")], [U("20")], [U("2950")]][(i - 2) % 8]
}
ghost predicate SArrOk(v: J) { v.JArr? && |v.a| == 6 && forall k :: 0 <= k < 6 ==> SUsdJ(v.a[k]) }
ghost predicate SCOk(v: J, i: int) { if i <= 1 then SArrOk(v) else SUsdJ(v) }
ghost function SArrR(v: J): seq<real> requires SArrOk(v) { seq(6, k requires 0 <= k < 6 => v.a[k].r) }
ghost function SArrT(v: J): seq<seq<int>> requires SArrOk(v) { seq(6, k requires 0 <= k < 6 => v.a[k].t) }
ghost function SArr(pp: Opt<J>, i: int): seq<real> requires 0 <= i < 2 { var v := SFS(pp, SCN[i]); if v.Some? && SArrOk(v.v) then SArrR(v.v) else SOffArr(SYear(pp), i) }
ghost function SCS(pp: Opt<J>, i: int): real requires 2 <= i < 10 { var v := SFS(pp, SCN[i]); if v.Some? && SUsdJ(v.v) then v.v.r else SOffS(SYear(pp), i) }
ghost function STier(pp: Opt<J>, i: int, k: int): real requires 0 <= i < 2 { if 0 <= k < 6 && |SArr(pp, i)| == 6 then SArr(pp, i)[k] else 0.0 }
ghost function SOvs(pp: Opt<J>, i: nat): seq<Ov> decreases 10 - i {
  if i >= 10 then [] else
  var v := SFS(pp, SCN[i]); var y := SYear(pp);
  (if v.Some? && SCOk(v.v, i) && (if i <= 1 then SArrT(v.v) else [v.v.t]) != SOffT(y, i) then [Ov(i, if i <= 1 then SArrR(v.v) else [v.v.r], if i <= 1 then SOffArr(y, i) else [SOffS(y, i)])] else []) + SOvs(pp, i + 1)
}
ghost function SGot(v: Opt<J>): seq<int> { if v.Some? && !v.v.JNull? then JText(v.v) else U("missing") }
ghost function SE0(pp: Opt<J>): seq<seq<int>> { if pp.None? || pp.v.JObj? then [] else [U("policy_parameters must be an object")] }
ghost function SCErr(pp: Opt<J>, i: nat): seq<seq<int>> decreases 10 - i {
  if i >= 10 then [] else
  var v := SFS(pp, SCN[i]);
  (if v.None? || SCOk(v.v, i) then [] else if i <= 1 then [SCN[i] + U(" must be an array of exactly 6 finite numbers between 0 and 1000000000 (got ") + JText(v.v) + U(")")] else [SCN[i] + U(" must be a finite number between 0 and 1000000000 (got ") + JText(v.v) + U(")")]) + SCErr(pp, i + 1)
}
const SKNOWN: seq<seq<int>> := [U("irmaa_tier"), U("admissions_per_year"), U("primary_visits_per_year"), U("specialist_visits_per_year"), U("length_of_stay_days"), U("outpatient_charges_usd"), U("annual_drug_cost_usd"), U("medigap_premium_monthly_usd"), U("medigap_plan_type"), U("part_d_premium_monthly_usd"), U("part_d_deductible_a_usd"), U("ma_premium_monthly_usd"), U("part_b_giveback_monthly_usd"), U("ma_primary_copay_usd"), U("ma_specialist_copay_usd"), U("ma_inpatient_copay_per_day_usd"), U("ma_inpatient_copay_days"), U("ma_outpatient_coinsurance_pct"), U("ma_moop_usd"), U("ma_drug_coverage_included"), U("ma_plan_drug_deductible_usd"), U("bad_year_admissions"), U("bad_year_length_of_stay_days"), U("bad_year_charge_multiplier"), U("plan_year")] + SCN
ghost function SUnk(pp: Opt<J>, i: nat): seq<seq<int>> decreases |SMem(pp)| - i { if i >= |SMem(pp)| then [] else (if SMem(pp)[i].0 !in SKNOWN then [U("unknown policy parameter ") + Quote(SMem(pp)[i].0)] else []) + SUnk(pp, i + 1) }
ghost function SYErr(pp: Opt<J>): seq<seq<int>> { var v := SF(pp, "plan_year"); if v.None? || (v.v.JNum? && (v.v.r == 2026.0 || v.v.r == 2027.0)) then [] else [U("plan_year must be a safe integer naming a declared plan year (2026|2027) (got ") + JText(v.v) + U(")")] }
const SREQ: seq<(string, int, bool)> := [("irmaa_tier", 5, true), ("admissions_per_year", 1000, true), ("primary_visits_per_year", 10000, true), ("specialist_visits_per_year", 10000, true), ("length_of_stay_days", 3650, true), ("outpatient_charges_usd", 1000000000, false), ("annual_drug_cost_usd", 1000000000, false), ("medigap_premium_monthly_usd", 1000000000, false), ("part_d_premium_monthly_usd", 1000000000, false), ("part_d_deductible_a_usd", 1000000000, false), ("ma_premium_monthly_usd", 1000000000, false), ("part_b_giveback_monthly_usd", 1000000000, false), ("ma_primary_copay_usd", 1000000000, false), ("ma_specialist_copay_usd", 1000000000, false), ("ma_inpatient_copay_per_day_usd", 1000000000, false), ("ma_inpatient_copay_days", 3650, true), ("ma_outpatient_coinsurance_pct", 100, false), ("ma_moop_usd", 1000000000, false), ("ma_plan_drug_deductible_usd", 1000000000, false)]
ghost function SMaxText(n: int): seq<int> { if n == 5 then U("5") else if n == 100 then U("100") else if n == 1000 then U("1000") else if n == 3650 then U("3650") else if n == 10000 then U("10000") else U("1000000000") }
ghost function SReq(pp: Opt<J>, i: nat): seq<seq<int>> decreases 19 - i {
  if i >= 19 then [] else
  var k := SREQ[i].0; var v := SF(pp, k);
  (match v
   case Some(JNum(r, t)) => (if r < 0.0 then [U(k) + U(" must be >= 0 (got ") + t + U(")")] else if r > SREQ[i].1 as real then [U(k) + U(" must be <= ") + SMaxText(SREQ[i].1) + U(" (got ") + t + U(")")] else if SREQ[i].2 && r.Floor as real != r then [U(k) + U(" must be a safe integer (got ") + t + U(")")] else [])
   case _ => [U(k) + U(" must be a finite number (got ") + SGot(v) + U(")")]) + SReq(pp, i + 1)
}
ghost function SPlanE(pp: Opt<J>): seq<seq<int>> { var v := SF(pp, "medigap_plan_type"); if v.Some? && v.v.JStr? && (v.v.s == U("PlanG") || v.v.s == U("PlanN") || v.v.s == U("HDG") || v.v.s == U("None")) then [] else [U("medigap_plan_type must be one of PlanG|PlanN|HDG|None (got ") + SGot(v) + U(")")] }
ghost function SCovE(pp: Opt<J>): seq<seq<int>> { var v := SF(pp, "ma_drug_coverage_included"); if v.Some? && v.v.JBool? then [] else [U("ma_drug_coverage_included must be a boolean (got ") + SGot(v) + U(")")] }
ghost function SOptE(pp: Opt<J>, i: nat): seq<seq<int>> decreases 3 - i {
  if i >= 3 then [] else
  var k := ["bad_year_admissions", "bad_year_length_of_stay_days", "bad_year_charge_multiplier"][i]; var mx := [1000.0, 3650.0, 1000.0][i]; var v := SF(pp, k);
  (if v.None? || (v.v.JNum? && v.v.r >= 0.0 && v.v.r <= mx && (i == 2 || v.v.r.Floor as real == v.v.r)) then [] else [U(k) + U(" must be a ") + (if i == 2 then U("finite number") else U("safe integer")) + U(" between 0 and ") + (if i == 1 then U("3650") else U("1000")) + U(" (got ") + JText(v.v) + U(")")]) + SOptE(pp, i + 1)
}

// ---- proofs ----
lemma GetLook(o: seq<(seq<int>, J)>, k: seq<int>) ensures Get(o, k) == SLook(o, k) decreases |o| { if |o| > 0 { GetLook(o[1..], k); } }
lemma LookAll(pp: Opt<J>) ensures Members(pp) == SMem(pp) && forall k :: Get(Members(pp), k) == SFS(pp, k) {
  forall k ensures Get(Members(pp), k) == SFS(pp, k) { GetLook(Members(pp), k); }
}
lemma MinMax() ensures forall a, b :: Min(a, b) == SMin(a, b) && Max(a, b) == SMax(a, b) { }
lemma MoneySM(x: real) ensures Money(x) == SM(x) { reveal Money(), SM(); }
lemma MoneySMAll() ensures forall x :: Money(x) == SM(x) { forall x ensures Money(x) == SM(x) { MoneySM(x); } }
lemma ScenFacts(pp: Opt<J>)
  ensures var m := Members(pp); Opt3(m, "bad_year_admissions", 2.0) == SOr(pp, "bad_year_admissions", 2.0) && Opt3(m, "bad_year_length_of_stay_days", 7.0) == SOr(pp, "bad_year_length_of_stay_days", 7.0) && Opt3(m, "bad_year_charge_multiplier", 3.0) == SOr(pp, "bad_year_charge_multiplier", 3.0)
  ensures var m := Members(pp); Get(m, U("bad_year_admissions")) == SF(pp, "bad_year_admissions") && Get(m, U("bad_year_length_of_stay_days")) == SF(pp, "bad_year_length_of_stay_days") && Get(m, U("bad_year_charge_multiplier")) == SF(pp, "bad_year_charge_multiplier")
  ensures var m := Members(pp); UsdOr0(m, "part_d_deductible_a_usd") == SUsd0(pp, "part_d_deductible_a_usd") && UsdOr0(m, "ma_plan_drug_deductible_usd") == SUsd0(pp, "ma_plan_drug_deductible_usd") && RefFigs(m, Year(m)) == (if !(SF(pp, "plan_year").Some? && SF(pp, "plan_year").v.JNum? && (SF(pp, "plan_year").v.r == 2026.0 || SF(pp, "plan_year").v.r == 2027.0)) then [] else if Year(m) == 2027 then [2027.0, 41.33, 9850.0, 7150.0, 4450.0, 14800.0, 10750.0, 6700.0] else [2026.0, 35.09, 9250.0, 6750.0, 4200.0])
  ensures var m := Members(pp); Year(m) == (if SF(pp, "plan_year").Some? && SF(pp, "plan_year").v.JNum? && SF(pp, "plan_year").v.r == 2027.0 then 2027 else 2026) && var pv := Get(m, U("medigap_plan_type")); pv == SF(pp, "medigap_plan_type") && (pv.Some? && pv.v.JStr? ==> (pv.v.s in PLANS <==> pv.v.s in [U("PlanG"), U("PlanN"), U("HDG"), U("None")]))
{
  var m := Members(pp); assert m == SMem(pp);
  GetLook(m, U("bad_year_admissions")); GetLook(m, U("bad_year_length_of_stay_days")); GetLook(m, U("bad_year_charge_multiplier"));
  GetLook(m, U("part_d_deductible_a_usd")); GetLook(m, U("ma_plan_drug_deductible_usd")); GetLook(m, U("plan_year")); GetLook(m, U("medigap_plan_type"));
}
lemma MoneyIdem(x: real) ensures Money(Money(x)) == Money(x) {
  reveal Money();
  var n := (x * 100.0 + 0.5).Floor;
  assert Money(x) * 100.0 == n as real;
  assert (n as real + 0.5).Floor == n;
}
lemma ReqTab(i: int) requires 0 <= i < 19 ensures REQ[i].0 == U(SREQ[i].0) && REQ[i].1 == SREQ[i].1 && REQ[i].2 == SREQ[i].2 && IntText(REQ[i].1) == SMaxText(SREQ[i].1) {
  if i == 0 {} else if i == 1 {} else if i == 2 {} else if i == 3 {} else if i == 4 {} else if i == 5 {} else if i == 6 {} else if i == 7 {} else if i == 8 {} else if i == 9 {}
  else if i == 10 {} else if i == 11 {} else if i == 12 {} else if i == 13 {} else if i == 14 {} else if i == 15 {} else if i == 16 {} else if i == 17 {} else {}
}
lemma ReqSame(pp: Opt<J>, i: nat) ensures ReqErr(Members(pp), i) == SReq(pp, i) decreases 19 - i {
  if i < 19 { ReqTab(i); LookAll(pp); ReqSame(pp, i + 1); }
}
lemma OptSame(pp: Opt<J>, i: nat) ensures OptErr(Members(pp), i) == SOptE(pp, i) decreases 3 - i {
  LookAll(pp);
  if i < 3 {
    OptSame(pp, i + 1);
    assert IntText(1000) == U("1000") && IntText(3650) == U("3650");
    if i == 0 { assert OPT[0] == (U("bad_year_admissions"), 1000, true); }
    else if i == 1 { assert OPT[1] == (U("bad_year_length_of_stay_days"), 3650, true); }
    else { assert OPT[2] == (U("bad_year_charge_multiplier"), 1000, false); }
  }
}
lemma CNSame() ensures CNAMES == SCN && KNOWN == SKNOWN { }
lemma COkSame(v: J, i: int) ensures COk(v, i) == SCOk(v, i) { }
lemma CErrSame(pp: Opt<J>, i: nat) ensures CErr(Members(pp), i) == SCErr(pp, i) decreases 10 - i {
  if i < 10 { CNSame(); LookAll(pp); var v := CIn(Members(pp), i); if v.Some? { COkSame(v.v, i); } CErrSame(pp, i + 1); }
}
lemma UnkSame(pp: Opt<J>, i: nat) ensures Unknown(Members(pp), i) == SUnk(pp, i) decreases |Members(pp)| - i {
  LookAll(pp); CNSame();
  if i < |Members(pp)| { UnkSame(pp, i + 1); }
}
lemma ErrSame(pp: Opt<J>) ensures Errors(pp) == SE0(pp) + SCErr(pp, 0) + SUnk(pp, 0) + SYErr(pp) + SReq(pp, 0) + SPlanE(pp) + SCovE(pp) + SOptE(pp, 0) {
  reveal Errors();
  LookAll(pp); CErrSame(pp, 0); UnkSame(pp, 0); ReqSame(pp, 0); OptSame(pp, 0);
}
lemma DecTab(y: int, i: int) requires 0 <= i < 10 ensures OfficialText(y, i) == SOffT(y, i) {
  if i == 0 {} else if i == 1 {} else if i == 2 {} else if i == 3 {} else if i == 4 {} else if i == 5 {} else if i == 6 {} else if i == 7 {} else if i == 8 {} else {}
}
lemma OffTab(y: int, i: int) requires 0 <= i < 10 ensures (i < 2 ==> Official(y, i) == SOffArr(y, i)) && (i >= 2 ==> Official(y, i) == [SOffS(y, i)]) {
  if i == 0 {} else if i == 1 {} else if i == 2 {} else if i == 3 {} else if i == 4 {} else if i == 5 {} else if i == 6 {} else if i == 7 {} else if i == 8 {} else {}
}
lemma ValsSame(v: J) requires SArrOk(v) ensures Vals(v) == SArrR(v) && Texts(v) == SArrT(v) {
  assert forall k :: 0 <= k < 6 ==> JText(v.a[k]) == v.a[k].t;
}
lemma CValSame(pp: Opt<J>, i: int) requires 0 <= i < 10 ensures (i < 2 ==> CVal(Members(pp), Year(Members(pp)), i) == SArr(pp, i)) && (i >= 2 ==> CVal(Members(pp), Year(Members(pp)), i) == [SCS(pp, i)]) {
  LookAll(pp); CNSame(); OffTab(Year(Members(pp)), i);
  var v := CIn(Members(pp), i);
  if v.Some? { COkSame(v.v, i); if i < 2 && SArrOk(v.v) { ValsSame(v.v); } }
}
lemma OvSame(pp: Opt<J>, i: nat) ensures COv(Members(pp), Year(Members(pp)), i) == SOvs(pp, i) decreases 10 - i {
  reveal COv();
  if i < 10 {
    LookAll(pp); CNSame(); var y := Year(Members(pp)); OffTab(y, i); DecTab(y, i);
    var v := CIn(Members(pp), i);
    if v.Some? { COkSame(v.v, i); if i < 2 && SArrOk(v.v) { ValsSame(v.v); } }
    OvSame(pp, i + 1);
  }
}
lemma ValidTier(pp: Opt<J>) requires Errors(pp) == [] ensures 0 <= Num(Members(pp), U("irmaa_tier")).Floor < 6 && Num(Members(pp), U("irmaa_tier")).Floor as real == Num(Members(pp), U("irmaa_tier")) {
  reveal Errors(); var m := Members(pp);
  assert ReqErr(m, 0) == [];
  assert REQ[0] == (U("irmaa_tier"), 5, true);
}
lemma ResSpec(m: seq<(seq<int>, J)>, y: int, cs: seq<seq<real>>, aA: real, aB: real, errs: seq<seq<int>>) requires WellC(cs)
  ensures ResF(m, y, cs, aA, aB, errs).Some? <==> |errs| == 0 && 0 <= Base(m, aA, aB).tier < 6
  ensures var r := ResF(m, y, cs, aA, aB, errs); r.Some? ==> var b := Base(m, aA, aB); var mu := Opt3(m, "bad_year_charge_multiplier", 3.0); r.v.sc == [b, b.(adm := Opt3(m, "bad_year_admissions", 2.0), los := Opt3(m, "bad_year_length_of_stay_days", 7.0), outp := Mul(b.outp, mu), drug := Mul(b.drug, mu))] && r.v.tier == b.tier && r.v.byAdm == Opt3(m, "bad_year_admissions", 2.0) && r.v.byLos == Opt3(m, "bad_year_length_of_stay_days", 7.0) && r.v.byMult == mu && r.v.byOutp == Money(Mul(b.outp, mu)) && r.v.byDrug == Money(Mul(b.drug, mu))
  ensures var r := ResF(m, y, cs, aA, aB, errs); r.Some? ==> r.v.defaults == (Get(m, U("bad_year_admissions")).None? || Get(m, U("bad_year_length_of_stay_days")).None? || Get(m, U("bad_year_charge_multiplier")).None?) && 0 <= r.v.sc[0].tier < 6 && r.v.runs == [Run(r.v.sc[0], cs), Run(r.v.sc[1], cs)]
  ensures var r := ResF(m, y, cs, aA, aB, errs); r.Some? ==> r.v.diff == Money(r.v.runs[0].a.total - r.v.runs[0].b.total) && r.v.bdiff == Money(r.v.runs[1].a.total - r.v.runs[1].b.total) && r.v.lower == Side(r.v.diff) && r.v.blower == Side(r.v.bdiff) && (r.v.aCeil, r.v.aBasis) == Ceil(r.v.sc[0], r.v.runs[0], r.v.runs[1], cs, y) && r.v.bCeil == Money(r.v.runs[0].b.prem + (if r.v.runs[0].b.moopNot then r.v.runs[0].b.medRaw else r.v.sc[0].moop) + cs[7][0])
{ reveal ResF(); }
lemma BaseSame(pp: Opt<J>, aA: real, aB: real) ensures Base(Members(pp), aA, aB) == Sc(SN(pp, "irmaa_tier").Floor, SN(pp, "primary_visits_per_year"), SN(pp, "specialist_visits_per_year"), SN(pp, "admissions_per_year"), SN(pp, "length_of_stay_days"), SN(pp, "outpatient_charges_usd"), SN(pp, "annual_drug_cost_usd"), SN(pp, "medigap_premium_monthly_usd"), SPlan(pp), SN(pp, "part_d_premium_monthly_usd"), aA, SN(pp, "ma_premium_monthly_usd"), SN(pp, "part_b_giveback_monthly_usd"), SN(pp, "ma_primary_copay_usd"), SN(pp, "ma_specialist_copay_usd"), SN(pp, "ma_inpatient_copay_per_day_usd"), SN(pp, "ma_inpatient_copay_days"), SN(pp, "ma_outpatient_coinsurance_pct"), SN(pp, "ma_moop_usd"), SF(pp, "ma_drug_coverage_included") == Some(JBool(true)), aB) && 0 <= Base(Members(pp), aA, aB).plan < 4
{ LookAll(pp); }
lemma ComputeIs(pp: Opt<J>)
  ensures var m := Members(pp); var y := Year(m); var cs := Consts(m, y); WellC(cs) && Compute(pp).year == y && Compute(pp).errors == Errors(pp) && Compute(pp).consts == cs && Compute(pp).refFigs == RefFigs(m, y) && Compute(pp).ovs == COv(m, y, 0)
  ensures var m := Members(pp); var y := Year(m); var cs := Consts(m, y); var pv := Get(m, U("medigap_plan_type")); Compute(pp).plan == (if pv.Some? && pv.v.JStr? && pv.v.s in PLANS then Some(pv.v.s) else None)
  ensures var m := Members(pp); var y := Year(m); var cs := Consts(m, y); WellC(cs) && var dA := UsdOr0(m, "part_d_deductible_a_usd"); var dB := UsdOr0(m, "ma_plan_drug_deductible_usd"); Compute(pp).dA == Min(dA, cs[6][0]) && Compute(pp).dAClamped == (dA > cs[6][0]) && Compute(pp).dB == Min(dB, cs[6][0]) && Compute(pp).dBClamped == (dB > cs[6][0]) && Compute(pp).res == ResF(m, y, cs, Min(dA, cs[6][0]), Min(dB, cs[6][0]), Errors(pp))
{ reveal Compute(); ConstsWell(Members(pp), Year(Members(pp))); }

lemma Group1(pp: Opt<J>)
  ensures Compute(pp).year == (if SF(pp, "plan_year").Some? && SF(pp, "plan_year").v.JNum? && SF(pp, "plan_year").v.r == 2027.0 then 2027 else 2026)
  ensures Compute(pp).errors == SE0(pp) + SCErr(pp, 0) + SUnk(pp, 0) + SYErr(pp) + SReq(pp, 0) + SPlanE(pp) + SCovE(pp) + SOptE(pp, 0)
  ensures Compute(pp).res.Some? <==> Compute(pp).errors == []
  ensures Compute(pp).plan == (if SF(pp, "medigap_plan_type").Some? && SF(pp, "medigap_plan_type").v.JStr? && SF(pp, "medigap_plan_type").v.s in [U("PlanG"), U("PlanN"), U("HDG"), U("None")] then Some(SF(pp, "medigap_plan_type").v.s) else None)
  ensures |Compute(pp).consts| == 10 && (forall i :: 0 <= i < 2 ==> Compute(pp).consts[i] == SArr(pp, i)) && forall i :: 2 <= i < 10 ==> Compute(pp).consts[i] == [SCS(pp, i)]
  ensures Compute(pp).ovs == SOvs(pp, 0)
  ensures Compute(pp).refFigs == (if !(SF(pp, "plan_year").Some? && SF(pp, "plan_year").v.JNum? && (SF(pp, "plan_year").v.r == 2026.0 || SF(pp, "plan_year").v.r == 2027.0)) then [] else if Compute(pp).year == 2027 then [2027.0, 41.33, 9850.0, 7150.0, 4450.0, 14800.0, 10750.0, 6700.0] else [2026.0, 35.09, 9250.0, 6750.0, 4200.0])
  ensures Compute(pp).dA == SMin(SUsd0(pp, "part_d_deductible_a_usd"), SCS(pp, 6)) && Compute(pp).dAClamped == (SUsd0(pp, "part_d_deductible_a_usd") > SCS(pp, 6))
  ensures Compute(pp).dB == SMin(SUsd0(pp, "ma_plan_drug_deductible_usd"), SCS(pp, 6)) && Compute(pp).dBClamped == (SUsd0(pp, "ma_plan_drug_deductible_usd") > SCS(pp, 6))
{
  ComputeIs(pp);
  var m := Members(pp); var y := Year(m); var cs := Consts(m, y);
  var aA := Min(UsdOr0(m, "part_d_deductible_a_usd"), cs[6][0]); var aB := Min(UsdOr0(m, "ma_plan_drug_deductible_usd"), cs[6][0]);
  var o := Compute(pp);
  assert o.res == ResF(m, y, cs, aA, aB, Errors(pp)) && o.consts == cs && o.year == y && o.dA == aA && o.dB == aB;
  ScenFacts(pp); ErrSame(pp); OvSame(pp, 0);
  forall i | 0 <= i < 10 ensures (i < 2 ==> cs[i] == SArr(pp, i)) && (i >= 2 ==> cs[i] == [SCS(pp, i)]) { CValSame(pp, i); }
  ResSpec(m, y, cs, aA, aB, Errors(pp));
  if Errors(pp) == [] { ValidTier(pp); }
}
lemma Group2(pp: Opt<J>)
  ensures Compute(pp).res.Some? ==> |Compute(pp).res.v.sc| == 2 && |Compute(pp).res.v.runs| == 2 && Compute(pp).res.v.tier == Compute(pp).res.v.sc[0].tier && Compute(pp).res.v.sc[0] == Sc(SN(pp, "irmaa_tier").Floor, SN(pp, "primary_visits_per_year"), SN(pp, "specialist_visits_per_year"), SN(pp, "admissions_per_year"), SN(pp, "length_of_stay_days"), SN(pp, "outpatient_charges_usd"), SN(pp, "annual_drug_cost_usd"), SN(pp, "medigap_premium_monthly_usd"), SPlan(pp), SN(pp, "part_d_premium_monthly_usd"), Compute(pp).dA, SN(pp, "ma_premium_monthly_usd"), SN(pp, "part_b_giveback_monthly_usd"), SN(pp, "ma_primary_copay_usd"), SN(pp, "ma_specialist_copay_usd"), SN(pp, "ma_inpatient_copay_per_day_usd"), SN(pp, "ma_inpatient_copay_days"), SN(pp, "ma_outpatient_coinsurance_pct"), SN(pp, "ma_moop_usd"), SF(pp, "ma_drug_coverage_included") == Some(JBool(true)), Compute(pp).dB)
  ensures Compute(pp).res.Some? ==> Compute(pp).res.v.byAdm == SOr(pp, "bad_year_admissions", 2.0) && Compute(pp).res.v.byLos == SOr(pp, "bad_year_length_of_stay_days", 7.0) && Compute(pp).res.v.byMult == SOr(pp, "bad_year_charge_multiplier", 3.0)
  ensures Compute(pp).res.Some? ==> Compute(pp).res.v.sc[1] == Compute(pp).res.v.sc[0].(adm := Compute(pp).res.v.byAdm, los := Compute(pp).res.v.byLos, outp := Mul(Compute(pp).res.v.sc[0].outp, Compute(pp).res.v.byMult), drug := Mul(Compute(pp).res.v.sc[0].drug, Compute(pp).res.v.byMult))
  ensures Compute(pp).res.Some? ==> Compute(pp).res.v.byOutp == SM(Mul(Compute(pp).res.v.sc[0].outp, Compute(pp).res.v.byMult)) && Compute(pp).res.v.byDrug == SM(Mul(Compute(pp).res.v.sc[0].drug, Compute(pp).res.v.byMult))
  ensures Compute(pp).res.Some? ==> Compute(pp).res.v.defaults == (SF(pp, "bad_year_admissions").None? || SF(pp, "bad_year_length_of_stay_days").None? || SF(pp, "bad_year_charge_multiplier").None?)
{
  ComputeIs(pp);
  var m := Members(pp); var y := Year(m); var cs := Consts(m, y);
  var aA := Min(UsdOr0(m, "part_d_deductible_a_usd"), cs[6][0]); var aB := Min(UsdOr0(m, "ma_plan_drug_deductible_usd"), cs[6][0]);
  var o := Compute(pp);
  assert o.res == ResF(m, y, cs, aA, aB, Errors(pp)) && o.consts == cs && o.year == y && o.dA == aA && o.dB == aB;
  if o.res.Some? { ResSpec(m, y, cs, aA, aB, Errors(pp)); BaseSame(pp, aA, aB); ScenFacts(pp); MoneySMAll(); }
}
lemma Group3(pp: Opt<J>)
  ensures Compute(pp).res.Some? ==> |Compute(pp).res.v.sc| == 2 && |Compute(pp).res.v.runs| == 2
  ensures Compute(pp).res.Some? ==> forall k :: 0 <= k < 2 ==> Compute(pp).res.v.runs[k].partB == SM(STier(pp, 0, Compute(pp).res.v.sc[k].tier) * 12.0) && Compute(pp).res.v.runs[k].partD == SM(STier(pp, 1, Compute(pp).res.v.sc[k].tier) * 12.0)
  ensures Compute(pp).res.Some? ==> forall k :: 0 <= k < 2 ==> var p := Compute(pp).res.v.sc[k]; var q := Compute(pp).res.v.runs[k]; q.a.prem == SM(q.partB + 12.0 * p.mgPrem + 12.0 * p.pdPrem + q.partD)
  ensures Compute(pp).res.Some? ==> forall k :: 0 <= k < 2 && Compute(pp).res.v.sc[k].plan == 0 ==> Compute(pp).res.v.runs[k].a.med == SM(SCS(pp, 2))
  ensures Compute(pp).res.Some? ==> forall k :: 0 <= k < 2 && Compute(pp).res.v.sc[k].plan == 1 ==> var p := Compute(pp).res.v.sc[k]; Compute(pp).res.v.runs[k].a.med == SM(SCS(pp, 2) + Mul((p.prim + p.spec), SCS(pp, 8)))
  ensures Compute(pp).res.Some? ==> forall k :: 0 <= k < 2 && Compute(pp).res.v.sc[k].plan == 2 ==> var p := Compute(pp).res.v.sc[k]; Compute(pp).res.v.runs[k].a.med == SM(SMin(SM(Mul(SCS(pp, 3), p.adm) + SCS(pp, 2) + p.outp / 5.0), SCS(pp, 9)))
  ensures Compute(pp).res.Some? ==> forall k :: 0 <= k < 2 ==> var p := Compute(pp).res.v.sc[k]; var d61 := SMax(0.0, SMin(p.los, 90.0) - 60.0); var dr := SMax(0.0, SMin(p.los, 150.0) - 90.0); Compute(pp).res.v.runs[k].a.day == (if p.plan == 2 || p.plan == 3 then Some(DayC(d61, dr, SMax(0.0, p.los - 150.0), p.los > 150.0, SM(Mul((Mul(d61, SCS(pp, 4)) + Mul(dr, SCS(pp, 5))), p.adm)))) else None)
  ensures Compute(pp).res.Some? ==> forall k :: 0 <= k < 2 && Compute(pp).res.v.sc[k].plan == 3 ==> var p := Compute(pp).res.v.sc[k]; Compute(pp).res.v.runs[k].a.med == SM(Mul(SCS(pp, 3), p.adm) + Compute(pp).res.v.runs[k].a.day.v.coins + SCS(pp, 2) + SMax(0.0, p.outp - SCS(pp, 2)) / 5.0)
{
  ComputeIs(pp);
  var m := Members(pp); var y := Year(m); var cs := Consts(m, y);
  var aA := Min(UsdOr0(m, "part_d_deductible_a_usd"), cs[6][0]); var aB := Min(UsdOr0(m, "ma_plan_drug_deductible_usd"), cs[6][0]);
  var o := Compute(pp);
  assert o.res == ResF(m, y, cs, aA, aB, Errors(pp)) && o.consts == cs && o.year == y && o.dA == aA && o.dB == aB;
  if o.res.Some? {
    ResSpec(m, y, cs, aA, aB, Errors(pp)); BaseSame(pp, aA, aB);
    forall i | 0 <= i < 10 ensures (i < 2 ==> cs[i] == SArr(pp, i)) && (i >= 2 ==> cs[i] == [SCS(pp, i)]) { CValSame(pp, i); }
    assert forall i :: 2 <= i < 10 ==> cs[i][0] == SCS(pp, i);
    assert forall i, t :: 0 <= i < 2 && 0 <= t < 6 ==> cs[i][t] == STier(pp, i, t);
    var r := o.res.v;
    forall k | 0 <= k < 2 ensures r.runs[k] == Run(r.sc[k], cs) && 0 <= r.sc[k].tier < 6 && 0 <= r.sc[k].plan < 4 { if k == 0 {} else {} }
    forall k | 0 <= k < 2 { RunSpec(r, k, cs, pp); }
  }
}
lemma Group4(pp: Opt<J>)
  ensures Compute(pp).res.Some? ==> |Compute(pp).res.v.sc| == 2 && |Compute(pp).res.v.runs| == 2
  ensures Compute(pp).res.Some? ==> forall k :: 0 <= k < 2 ==> Compute(pp).res.v.runs[k].a.exhausted == ((Compute(pp).res.v.sc[k].plan == 2 || Compute(pp).res.v.sc[k].plan == 3) && Compute(pp).res.v.sc[k].los > 150.0)
  ensures Compute(pp).res.Some? ==> forall k :: 0 <= k < 2 ==> var p := Compute(pp).res.v.sc[k]; var dp := SMax(0.0, SMin(p.drug, p.dedA)); var bc := SM(dp + SM(SMax(0.0, p.drug - p.dedA) / 4.0)); Compute(pp).res.v.runs[k].a.dp == DP(SM(dp), SM(SMax(0.0, p.drug - p.dedA) / 4.0), bc, SM(SMin(bc, SCS(pp, 7))), bc > SCS(pp, 7))
  ensures Compute(pp).res.Some? ==> forall k :: 0 <= k < 2 ==> var q := Compute(pp).res.v.runs[k]; q.a.drugs == q.a.dp.after && q.a.total == SM(q.a.prem + q.a.med + q.a.drugs)
  ensures Compute(pp).res.Some? ==> forall k :: 0 <= k < 2 ==> var p := Compute(pp).res.v.sc[k]; var q := Compute(pp).res.v.runs[k]; q.b.premRaw == SM(q.partB - 12.0 * p.give + 12.0 * p.maPrem + (if p.cov then q.partD else 0.0)) && q.b.prem == SMax(0.0, q.b.premRaw) && q.b.floored == (q.b.premRaw < 0.0)
{
  ComputeIs(pp);
  var m := Members(pp); var y := Year(m); var cs := Consts(m, y);
  var aA := Min(UsdOr0(m, "part_d_deductible_a_usd"), cs[6][0]); var aB := Min(UsdOr0(m, "ma_plan_drug_deductible_usd"), cs[6][0]);
  var o := Compute(pp);
  assert o.res == ResF(m, y, cs, aA, aB, Errors(pp)) && o.consts == cs && o.year == y && o.dA == aA && o.dB == aB;
  if o.res.Some? {
    ResSpec(m, y, cs, aA, aB, Errors(pp)); BaseSame(pp, aA, aB);
    forall i | 0 <= i < 10 ensures (i < 2 ==> cs[i] == SArr(pp, i)) && (i >= 2 ==> cs[i] == [SCS(pp, i)]) { CValSame(pp, i); }
    assert forall i :: 2 <= i < 10 ==> cs[i][0] == SCS(pp, i);
    assert forall i, t :: 0 <= i < 2 && 0 <= t < 6 ==> cs[i][t] == STier(pp, i, t);
    var r := o.res.v;
    forall k | 0 <= k < 2 ensures r.runs[k] == Run(r.sc[k], cs) && 0 <= r.sc[k].tier < 6 && 0 <= r.sc[k].plan < 4 { if k == 0 {} else {} }
    forall k | 0 <= k < 2 { RunSpec(r, k, cs, pp); }
  }
}
lemma Group5(pp: Opt<J>)
  ensures Compute(pp).res.Some? ==> |Compute(pp).res.v.sc| == 2 && |Compute(pp).res.v.runs| == 2
  ensures Compute(pp).res.Some? ==> forall k :: 0 <= k < 2 ==> var p := Compute(pp).res.v.sc[k]; var q := Compute(pp).res.v.runs[k]; q.b.visits == SM(Mul(p.prim, p.maPrim) + Mul(p.spec, p.maSpec)) && q.b.inp == SM(Mul(Mul(p.adm, SMin(p.los, p.inpDays)), p.inpDay)) && q.b.outp == SM(Mul(p.outp, p.coins) / 100.0) && q.b.medRaw == SM(q.b.visits + q.b.inp + q.b.outp)
  ensures Compute(pp).res.Some? ==> forall k :: 0 <= k < 2 ==> var p := Compute(pp).res.v.sc[k]; var q := Compute(pp).res.v.runs[k]; q.b.moopNot == (p.moop <= 0.0) && q.b.med == (if p.moop <= 0.0 then q.b.medRaw else SM(SMin(q.b.medRaw, p.moop))) && q.b.moopReached == (p.moop > 0.0 && q.b.medRaw > p.moop)
  ensures Compute(pp).res.Some? ==> forall k :: 0 <= k < 2 ==> var p := Compute(pp).res.v.sc[k]; var dp := SMax(0.0, SMin(p.drug, p.dedB)); var bc := SM(dp + SM(SMax(0.0, p.drug - p.dedB) / 4.0)); Compute(pp).res.v.runs[k].b.dp == (if p.cov then DP(SM(dp), SM(SMax(0.0, p.drug - p.dedB) / 4.0), bc, SM(SMin(bc, SCS(pp, 7))), bc > SCS(pp, 7)) else DP(SM(p.drug), 0.0, SM(p.drug), SM(p.drug), false))
  ensures Compute(pp).res.Some? ==> forall k :: 0 <= k < 2 ==> var q := Compute(pp).res.v.runs[k]; q.b.drugs == q.b.dp.after && q.b.uncovered == !Compute(pp).res.v.sc[k].cov && q.b.total == SM(q.b.prem + q.b.med + q.b.drugs)
{
  ComputeIs(pp);
  var m := Members(pp); var y := Year(m); var cs := Consts(m, y);
  var aA := Min(UsdOr0(m, "part_d_deductible_a_usd"), cs[6][0]); var aB := Min(UsdOr0(m, "ma_plan_drug_deductible_usd"), cs[6][0]);
  var o := Compute(pp);
  assert o.res == ResF(m, y, cs, aA, aB, Errors(pp)) && o.consts == cs && o.year == y && o.dA == aA && o.dB == aB;
  if o.res.Some? {
    ResSpec(m, y, cs, aA, aB, Errors(pp)); BaseSame(pp, aA, aB);
    forall i | 0 <= i < 10 ensures (i < 2 ==> cs[i] == SArr(pp, i)) && (i >= 2 ==> cs[i] == [SCS(pp, i)]) { CValSame(pp, i); }
    assert forall i :: 2 <= i < 10 ==> cs[i][0] == SCS(pp, i);
    assert forall i, t :: 0 <= i < 2 && 0 <= t < 6 ==> cs[i][t] == STier(pp, i, t);
    var r := o.res.v;
    forall k | 0 <= k < 2 ensures r.runs[k] == Run(r.sc[k], cs) && 0 <= r.sc[k].tier < 6 && 0 <= r.sc[k].plan < 4 { if k == 0 {} else {} }
    forall k | 0 <= k < 2 { RunSpec(r, k, cs, pp); }
  }
}
lemma Group6(pp: Opt<J>)
  ensures Compute(pp).res.Some? ==> |Compute(pp).res.v.sc| == 2 && |Compute(pp).res.v.runs| == 2
  ensures Compute(pp).res.Some? ==> Compute(pp).res.v.diff == SM(Compute(pp).res.v.runs[0].a.total - Compute(pp).res.v.runs[0].b.total) && Compute(pp).res.v.bdiff == SM(Compute(pp).res.v.runs[1].a.total - Compute(pp).res.v.runs[1].b.total)
  ensures Compute(pp).res.Some? ==> Compute(pp).res.v.lower == (if Compute(pp).res.v.diff > 0.0 then U("B") else if Compute(pp).res.v.diff < 0.0 then U("A") else U("tie")) && Compute(pp).res.v.blower == (if Compute(pp).res.v.bdiff > 0.0 then U("B") else if Compute(pp).res.v.bdiff < 0.0 then U("A") else U("tie"))
  ensures Compute(pp).res.Some? && Compute(pp).res.v.sc[0].plan == 0 ==> Compute(pp).res.v.aCeil == Some(SM(Compute(pp).res.v.runs[0].a.prem + SCS(pp, 2) + SCS(pp, 7))) && Compute(pp).res.v.aBasis == U("premiums + Part B deductible + ") + SYearText(Compute(pp).year) + U(" Part D out-of-pocket cap")
  ensures Compute(pp).res.Some? && Compute(pp).res.v.sc[0].plan == 1 ==> Compute(pp).res.v.aCeil == Some(SM(Compute(pp).res.v.runs[1].a.total)) && Compute(pp).res.v.aBasis == U("bad-year Path A total used as a proxy -- Plan N has no defined annual maximum")
  ensures Compute(pp).res.Some? && Compute(pp).res.v.sc[0].plan == 2 ==> Compute(pp).res.v.aCeil == Some(SM(Compute(pp).res.v.runs[0].a.prem + SCS(pp, 9) + SCS(pp, 7))) && Compute(pp).res.v.aBasis == U("premiums + high-deductible Plan G deductible + ") + SYearText(Compute(pp).year) + U(" Part D out-of-pocket cap (proxy: the day-150 lifetime limit and benefit-period structure are not fully captured)")
  ensures Compute(pp).res.Some? && Compute(pp).res.v.sc[0].plan == 3 ==> Compute(pp).res.v.aCeil == None && Compute(pp).res.v.aBasis == U("none -- Original Medicare with no Medigap supplement has no annual out-of-pocket maximum")
  ensures Compute(pp).res.Some? ==> Compute(pp).res.v.bCeil == SM(Compute(pp).res.v.runs[0].b.prem + (if Compute(pp).res.v.runs[0].b.moopNot then Compute(pp).res.v.runs[0].b.medRaw else Compute(pp).res.v.sc[0].moop) + SCS(pp, 7))
{
  ComputeIs(pp);
  var m := Members(pp); var y := Year(m); var cs := Consts(m, y);
  var aA := Min(UsdOr0(m, "part_d_deductible_a_usd"), cs[6][0]); var aB := Min(UsdOr0(m, "ma_plan_drug_deductible_usd"), cs[6][0]);
  var o := Compute(pp);
  assert o.res == ResF(m, y, cs, aA, aB, Errors(pp)) && o.consts == cs && o.year == y && o.dA == aA && o.dB == aB;
  if o.res.Some? {
    ResSpec(m, y, cs, aA, aB, Errors(pp)); BaseSame(pp, aA, aB);
    forall i | 0 <= i < 10 ensures (i < 2 ==> cs[i] == SArr(pp, i)) && (i >= 2 ==> cs[i] == [SCS(pp, i)]) { CValSame(pp, i); }
    MoneySMAll(); MoneySM(o.res.v.runs[0].a.prem + cs[2][0] + cs[7][0]); MoneySM(o.res.v.runs[0].a.prem + cs[9][0] + cs[7][0]); MoneySM(o.res.v.runs[1].a.total);
  }
}

lemma RunSpec(r: Res, k: int, cs: seq<seq<real>>, pp: Opt<J>) requires 0 <= k < |r.sc| && k < |r.runs| && WellC(cs) && 0 <= r.sc[k].tier < 6 && 0 <= r.sc[k].plan < 4 && r.runs[k] == Run(r.sc[k], cs) && (forall i :: 2 <= i < 10 ==> cs[i][0] == SCS(pp, i)) && forall i, t :: 0 <= i < 2 && 0 <= t < 6 ==> cs[i][t] == STier(pp, i, t)
  ensures r.runs[k].partB == SM(STier(pp, 0, r.sc[k].tier) * 12.0) && r.runs[k].partD == SM(STier(pp, 1, r.sc[k].tier) * 12.0)
  ensures var p := r.sc[k]; var q := r.runs[k]; q.a.prem == SM(q.partB + 12.0 * p.mgPrem + 12.0 * p.pdPrem + q.partD)
  ensures r.sc[k].plan == 0 ==> r.runs[k].a.med == SM(SCS(pp, 2))
  ensures r.sc[k].plan == 1 ==> var p := r.sc[k]; r.runs[k].a.med == SM(SCS(pp, 2) + Mul((p.prim + p.spec), SCS(pp, 8)))
  ensures r.sc[k].plan == 2 ==> var p := r.sc[k]; r.runs[k].a.med == SM(SMin(SM(Mul(SCS(pp, 3), p.adm) + SCS(pp, 2) + p.outp / 5.0), SCS(pp, 9)))
  ensures var p := r.sc[k]; var d61 := SMax(0.0, SMin(p.los, 90.0) - 60.0); var dr := SMax(0.0, SMin(p.los, 150.0) - 90.0); r.runs[k].a.day == (if p.plan == 2 || p.plan == 3 then Some(DayC(d61, dr, SMax(0.0, p.los - 150.0), p.los > 150.0, SM(Mul((Mul(d61, SCS(pp, 4)) + Mul(dr, SCS(pp, 5))), p.adm)))) else None)
  ensures r.sc[k].plan == 3 ==> var p := r.sc[k]; r.runs[k].a.med == SM(Mul(SCS(pp, 3), p.adm) + r.runs[k].a.day.v.coins + SCS(pp, 2) + SMax(0.0, p.outp - SCS(pp, 2)) / 5.0)
  ensures r.runs[k].a.exhausted == ((r.sc[k].plan == 2 || r.sc[k].plan == 3) && r.sc[k].los > 150.0)
  ensures var p := r.sc[k]; var dp := SMax(0.0, SMin(p.drug, p.dedA)); var bc := SM(dp + SM(SMax(0.0, p.drug - p.dedA) / 4.0)); r.runs[k].a.dp == DP(SM(dp), SM(SMax(0.0, p.drug - p.dedA) / 4.0), bc, SM(SMin(bc, SCS(pp, 7))), bc > SCS(pp, 7))
  ensures var q := r.runs[k]; q.a.drugs == q.a.dp.after && q.a.total == SM(q.a.prem + q.a.med + q.a.drugs)
  ensures var p := r.sc[k]; var q := r.runs[k]; q.b.premRaw == SM(q.partB - 12.0 * p.give + 12.0 * p.maPrem + (if p.cov then q.partD else 0.0)) && q.b.prem == SMax(0.0, q.b.premRaw) && q.b.floored == (q.b.premRaw < 0.0)
  ensures var p := r.sc[k]; var q := r.runs[k]; q.b.visits == SM(Mul(p.prim, p.maPrim) + Mul(p.spec, p.maSpec)) && q.b.inp == SM(Mul(Mul(p.adm, SMin(p.los, p.inpDays)), p.inpDay)) && q.b.outp == SM(Mul(p.outp, p.coins) / 100.0) && q.b.medRaw == SM(q.b.visits + q.b.inp + q.b.outp)
  ensures var p := r.sc[k]; var q := r.runs[k]; q.b.moopNot == (p.moop <= 0.0) && q.b.med == (if p.moop <= 0.0 then q.b.medRaw else SM(SMin(q.b.medRaw, p.moop))) && q.b.moopReached == (p.moop > 0.0 && q.b.medRaw > p.moop)
  ensures var p := r.sc[k]; var dp := SMax(0.0, SMin(p.drug, p.dedB)); var bc := SM(dp + SM(SMax(0.0, p.drug - p.dedB) / 4.0)); r.runs[k].b.dp == (if p.cov then DP(SM(dp), SM(SMax(0.0, p.drug - p.dedB) / 4.0), bc, SM(SMin(bc, SCS(pp, 7))), bc > SCS(pp, 7)) else DP(SM(p.drug), 0.0, SM(p.drug), SM(p.drug), false))
  ensures var q := r.runs[k]; q.b.drugs == q.b.dp.after && q.b.uncovered == !r.sc[k].cov && q.b.total == SM(q.b.prem + q.b.med + q.b.drugs)
{
  reveal Run(); MinMax(); MoneySMAll();
  var p := r.sc[k];
  assert cs[2][0] == SCS(pp, 2) && cs[3][0] == SCS(pp, 3) && cs[4][0] == SCS(pp, 4) && cs[5][0] == SCS(pp, 5) && cs[7][0] == SCS(pp, 7) && cs[8][0] == SCS(pp, 8) && cs[9][0] == SCS(pp, 9);
  var lm := Min(p.los, p.inpDays); assert lm == SMin(p.los, p.inpDays);
  var xi := Mul(Mul(p.adm, lm), p.inpDay); assert xi == Mul(Mul(p.adm, SMin(p.los, p.inpDays)), p.inpDay); MoneySM(xi);
  MoneySM(Mul(p.prim, p.maPrim) + Mul(p.spec, p.maSpec)); MoneySM(Mul(p.outp, p.coins) / 100.0);
  var xh := Mul(cs[3][0], p.adm) + cs[2][0] + p.outp * 0.2; assert xh == Mul(SCS(pp, 3), p.adm) + SCS(pp, 2) + p.outp / 5.0; MoneySM(xh);
  assert Min(Money(xh), cs[9][0]) == SMin(SM(Mul(SCS(pp, 3), p.adm) + SCS(pp, 2) + p.outp / 5.0), SCS(pp, 9)); MoneySM(Min(Money(xh), cs[9][0]));
  var d61 := Max(0.0, Min(p.los, 90.0) - 60.0); var dr := Max(0.0, Min(p.los, 150.0) - 90.0);
  var d61s := SMax(0.0, SMin(p.los, 90.0) - 60.0); var drs := SMax(0.0, SMin(p.los, 150.0) - 90.0);
  assert d61 == d61s && dr == drs && Max(0.0, p.los - 150.0) == SMax(0.0, p.los - 150.0);
  var xd := Mul((Mul(d61, cs[4][0]) + Mul(dr, cs[5][0])), p.adm); assert xd == Mul((Mul(d61s, SCS(pp, 4)) + Mul(drs, SCS(pp, 5))), p.adm); MoneySM(xd);
  assert DayCo(p.los, p.adm, cs[4][0], cs[5][0]) == DayC(d61s, drs, SMax(0.0, p.los - 150.0), p.los > 150.0, SM(Mul((Mul(d61s, SCS(pp, 4)) + Mul(drs, SCS(pp, 5))), p.adm)));
  var dpa := Max(0.0, Min(p.drug, p.dedA)); MoneyIdem(Max(0.0, p.drug - p.dedA) * 0.25); MoneyIdem(dpa + Money(Max(0.0, p.drug - p.dedA) * 0.25));
  var dpb := Max(0.0, Min(p.drug, p.dedB)); MoneyIdem(Max(0.0, p.drug - p.dedB) * 0.25); MoneyIdem(dpb + Money(Max(0.0, p.drug - p.dedB) * 0.25));
}

// ---- witness lemmas ----
lemma WitnessDrugPhase()
{
  reveal Money(), Mul();
  reveal Run();
  assert Money(1086.245) == 1086.25 && Money(-0.005) == 0.0 && Money(-0.0051) == -0.01;
  var d := Drug(2500.0, 615.0, 2100.0);
  assert d == DP(615.0, 471.25, 1086.25, 1086.25, false);
  var e := Drug(7500.0, 615.0, 2100.0);
  assert e == DP(615.0, 1721.25, 2336.25, 2100.0, true);
  assert DayCo(151.0, 1.0, 434.0, 868.0) == DayC(30.0, 60.0, 1.0, true, 65100.0);
  assert DayCo(150.0, 2.0, 434.0, 868.0) == DayC(30.0, 60.0, 0.0, false, 130200.0);
}
lemma WitnessText()
{
  assert JText(JStr([34, 55296, 65])) == [34, 92, 34, 92, 117, 100, 56, 48, 48, 65, 34];
  assert JText(JArr([JNum(2.5, U("2.5")), JNull, JObj([(U("a"), JBool(true))])])) == U("[2.5,null,{\"a\":true}]");
}
