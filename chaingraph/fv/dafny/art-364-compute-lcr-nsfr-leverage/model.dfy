// Model of compute() for art-364-compute-lcr-nsfr-leverage: the output_payload, in exact arithmetic.
// Text is a sequence of UTF-16 code units. Every input value arrives as a JSON value J.

datatype J = JNull | JBool(b: bool) | JNum(r: real) | JStr(s: seq<int>) | JArr(a: seq<J>) | JObj(o: seq<(seq<int>, J)>)
datatype Opt<T> = None | Some(v: T)
datatype Lcr = Lcr(hqla: real, out: real, inn: real, cap: real, netIn: real, nco: real, pct: Opt<real>, compliant: Opt<bool>, surplus: real)
datatype Nsfr = Nsfr(asf: real, rsf: real, pct: Opt<real>, compliant: Opt<bool>)
datatype Lev = Lev(tier1: real, exp: real, lrPct: Opt<real>, minPct: real, compliant: Opt<bool>, bufPct: real)
datatype Out = Out(lcr: Lcr, nsfr: Nsfr, lev: Lev, basis: seq<int>, note: seq<int>, indeterminate: bool, missing: seq<seq<int>>, review: bool, reasons: seq<seq<int>>)

function U(t: string): seq<int> { seq(|t|, i requires 0 <= i < |t| => t[i] as int) }

// ---- The model (the kernel's code, step by step) ----

function Look(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> decreases |o| {
  if |o| == 0 then None else if o[0].0 == k then Some(o[0].1) else Look(o[1..], k)
}
// v.k for an element that is a plain object; anything else has no such member.
function Prop(v: J, k: seq<int>): Opt<J> { if v.JObj? then Look(v.o, k) else None }
// safeNum(v, 0): Number(v) when finite, otherwise 0.
function Num0(v: Opt<J>): real {
  if v.None? then 0.0 else match JsNumber(v.v) case Fin(x) => x case _ => 0.0
}
// Math.max(0, safeNum(e.k, 0))
function Amt(e: J, k: seq<int>): real { var x := Num0(Prop(e, k)); if x > 0.0 then x else 0.0 }
// Math.min(100, Math.max(0, safeNum(e.k, 0)))
function Rate(e: J, k: seq<int>): real { var x := Num0(Prop(e, k)); if x < 0.0 then 0.0 else if x > 100.0 then 100.0 else x }
// Math.round(v * 100) / 100
function R2(x: real): real { var k := (x * 100.0 + 0.5).Floor; k as real / 100.0 }
function Min(a: real, b: real): real { if a <= b then a else b }
function Max(a: real, b: real): real { if a >= b then a else b }
// arr(sec.k)
function Items(sec: seq<(seq<int>, J)>, k: seq<int>): seq<J> { var v := Look(sec, k); if v.Some? && v.v.JArr? then v.v.a else [] }
// isPlainObject(pp.k) ? pp.k : {}
function Section(top: seq<(seq<int>, J)>, k: seq<int>): seq<(seq<int>, J)> { var v := Look(top, k); if v.Some? && v.v.JObj? then v.v.o else [] }
function Filled(top: seq<(seq<int>, J)>, k: seq<int>): bool { var v := Look(top, k); v.Some? && v.v.JObj? && |v.v.o| > 0 }
function Hla(b: int): real { if b == 1 then 1.0 else if b == 2 then 1.5 else if b == 3 then 2.0 else if b == 4 then 2.5 else 3.5 }

method Hqla(ps: seq<J>) returns (l1: real, l2a: real, l2b: real, excl: bool, dflt: bool)
  ensures l1 == SL1(ps) && l2a == SL2a(ps) && l2b == SL2b(ps) && excl == SExcl(ps) && dflt == SDef(ps)
{
  l1, l2a, l2b, excl, dflt := 0.0, 0.0, 0.0, false, false;
  assert U("l2a")[2] != U("l2b")[2];
  var i := 0;
  while i < |ps|
    invariant 0 <= i <= |ps|
    invariant l1 == SL1(ps[..i]) && l2a == SL2a(ps[..i]) && l2b == SL2b(ps[..i]) && excl == SExcl(ps[..i]) && dflt == SDef(ps[..i])
  {
    var h := ps[i];
    PropSame(h, U("level")); PropSame(h, U("category")); AmtSame(h, U("market_value_musd"));
    var level := Prop(h, U("level"));
    var mv := Amt(h, U("market_value_musd"));
    if level == Some(JStr(U("l1"))) {
      l1 := l1 + mv;
    } else if level == Some(JStr(U("l2a"))) {
      l2a := l2a + mv * (1.0 - 0.15);
    } else if level == Some(JStr(U("l2b"))) {
      var cat := Prop(h, U("category"));
      var known := cat == Some(JStr(U("rmbs"))) || cat == Some(JStr(U("corporate_debt"))) || cat == Some(JStr(U("equity")));
      if !known { dflt := true; }
      if cat == Some(JStr(U("rmbs"))) { l2b := l2b + mv * (1.0 - 0.25); } else { l2b := l2b + mv * (1.0 - 0.5); }
    } else {
      excl := true;
    }
    assert ps[..i + 1][..i] == ps[..i];
    i := i + 1;
  }
  assert ps[..|ps|] == ps;
}

// The sum of e.bk * e.rk / 100 over a list, each clamped as the kernel does.
method Flow(xs: seq<J>, bk: seq<int>, rk: seq<int>) returns (s: real)
  ensures s == SFlow(xs, bk, rk)
{
  s := 0.0;
  var i := 0;
  while i < |xs|
    invariant 0 <= i <= |xs|
    invariant s == SFlow(xs[..i], bk, rk)
  {
    AmtSame(xs[i], bk); RateSame(xs[i], rk);
    var bal := Amt(xs[i], bk);
    var rate := Rate(xs[i], rk);
    s := s + bal * rate / 100.0;
    assert xs[..i + 1][..i] == xs[..i];
    i := i + 1;
  }
  assert xs[..|xs|] == xs;
}

method LcrPart(pp: Opt<J>, top: seq<(seq<int>, J)>) returns (l: Lcr, excl: bool, dflt: bool)
  requires top == STop(pp)
  ensures l.hqla == SR2(SHqlaP(pp)) && l.out == SR2(SOutF(pp)) && l.inn == SR2(SInF(pp)) && l.cap == SR2(SOutF(pp) * 3.0 / 4.0) && l.netIn == SR2(SMin(SInF(pp), SOutF(pp) * 3.0 / 4.0))
  ensures l.nco == SR2(SNcoP(pp)) && l.surplus == SR2(SHqlaP(pp) - SNcoP(pp)) && l.compliant == Some(SHqlaP(pp) >= SNcoP(pp))
  ensures l.pct == if SOutF(pp) > 0.0 then Some(SR2(SHqlaP(pp) * 100.0 / SNcoP(pp))) else None
  ensures excl == SExcl(SPos(pp)) && dflt == SDef(SPos(pp))
{
  LookSame(top, U("lcr"));
  var lcrS := Section(top, U("lcr"));
  LookSame(lcrS, U("hqla_positions")); LookSame(lcrS, U("outflows")); LookSame(lcrS, U("inflows"));
  var l1, l2a, l2b, ex, df := Hqla(Items(lcrS, U("hqla_positions")));
  excl, dflt := ex, df;
  HqNonNeg(Items(lcrS, U("hqla_positions")));
  var rawTotal := l1 + l2a + l2b;
  var hqla := 0.0;
  if rawTotal > 0.0 {
    var l2bCap := Min((15.0 / 85.0) * (l1 + l2a), (15.0 / 60.0) * l1);
    var l2bUsed := Min(l2b, l2bCap);
    var l2aMax := (2.0 / 3.0) * l1 - l2bUsed;
    var l2aUsed := Min(l2a, Max(0.0, l2aMax));
    hqla := l1 + l2aUsed + l2bUsed;
  }
  assert hqla == SHqlaP(pp) && hqla >= 0.0;
  var grossOut := Flow(Items(lcrS, U("outflows")), U("balance_musd"), U("rate_pct"));
  var grossIn := Flow(Items(lcrS, U("inflows")), U("balance_musd"), U("rate_pct"));
  FlowNonNeg(Items(lcrS, U("outflows")), U("balance_musd"), U("rate_pct")); FlowNonNeg(Items(lcrS, U("inflows")), U("balance_musd"), U("rate_pct"));
  var inflowCap := grossOut * 0.75;
  var netInflows := Min(grossIn, inflowCap);
  var nco := Max(grossOut - netInflows, 0.0);
  assert nco == SNcoP(pp);
  var lcrRatio: Opt<real> := if nco > 0.0 then Some(hqla / nco) else None;
  if lcrRatio.Some? { DivFacts(hqla, nco, 1.0); }
  l := Lcr(R2(hqla), R2(grossOut), R2(grossIn), R2(inflowCap), R2(netInflows), R2(nco), if lcrRatio.None? then None else Some(R2(lcrRatio.v * 100.0)),
    if lcrRatio.None? then Some(true) else Some(lcrRatio.v >= 1.0), R2(hqla - nco));
}

method NsfrPart(pp: Opt<J>, top: seq<(seq<int>, J)>) returns (n: Nsfr)
  requires top == STop(pp)
  ensures n.asf == SR2(SAsf(pp)) && n.rsf == SR2(SRsf(pp)) && n.compliant == Some(SAsf(pp) >= SRsf(pp))
  ensures n.pct == if SRsf(pp) > 0.0 then Some(SR2(SAsf(pp) * 100.0 / SRsf(pp))) else None
{
  LookSame(top, U("nsfr"));
  var nsfrS := Section(top, U("nsfr"));
  LookSame(nsfrS, U("asf_items")); LookSame(nsfrS, U("rsf_items"));
  var asf := Flow(Items(nsfrS, U("asf_items")), U("amount_musd"), U("factor_pct"));
  var rsf := Flow(Items(nsfrS, U("rsf_items")), U("amount_musd"), U("factor_pct"));
  FlowNonNeg(Items(nsfrS, U("asf_items")), U("amount_musd"), U("factor_pct")); FlowNonNeg(Items(nsfrS, U("rsf_items")), U("amount_musd"), U("factor_pct"));
  var nsfrRatio: Opt<real> := if rsf > 0.0 then Some(asf / rsf) else None;
  if nsfrRatio.Some? { DivFacts(asf, rsf, 1.0); }
  n := Nsfr(R2(asf), R2(rsf), if nsfrRatio.None? then None else Some(R2(nsfrRatio.v * 100.0)), if nsfrRatio.None? then Some(true) else Some(nsfrRatio.v >= 1.0));
}

method LevPart(pp: Opt<J>, top: seq<(seq<int>, J)>) returns (v: Lev, ok: bool)
  requires top == STop(pp)
  ensures SExp(pp) >= 0.0 && v.tier1 == SR2(STier1(pp)) && v.exp == SR2(SExp(pp)) && v.bufPct == SBuf(pp) && v.minPct == 3.0 + SBuf(pp) && ok == SBucketOk(pp)
  ensures v.lrPct == if SExp(pp) > 0.0 then Some(SR2(STier1(pp) * 100.0 / SExp(pp))) else None
  ensures v.compliant == if SExp(pp) > 0.0 && SBucketOk(pp) then Some(STier1(pp) * 100.0 >= v.minPct * SExp(pp)) else None
{
  LookSame(top, U("leverage"));
  var levS := Section(top, U("leverage"));
  var lv := JObj(levS);
  AmtSame(lv, U("cet1_musd")); AmtSame(lv, U("at1_musd")); AmtSame(lv, U("onbs_exposure_musd")); AmtSame(lv, U("derivative_exposure_musd"));
  AmtSame(lv, U("sft_exposure_musd")); AmtSame(lv, U("offbs_exposure_musd")); AmtSame(lv, U("other_exposure_musd")); LookSame(levS, U("gsib_bucket"));
  var tier1 := Amt(lv, U("cet1_musd")) + Amt(lv, U("at1_musd"));
  var b := Look(levS, U("gsib_bucket"));
  var bucket: int;
  if b.None? { ok, bucket := true, 0; }
  else if b.v.JNum? && b.v.r == b.v.r.Floor as real && b.v.r >= 0.0 && b.v.r <= 5.0 { ok, bucket := true, b.v.r.Floor; }
  else { ok, bucket := false, 0; }
  var lrBuf := if bucket > 0 then 0.5 * Hla(bucket) else 0.0;
  assert lrBuf == SBuf(pp);
  var minLr := 3.0 + lrBuf;
  var totalExp := Amt(lv, U("onbs_exposure_musd")) + Amt(lv, U("derivative_exposure_musd")) + Amt(lv, U("sft_exposure_musd")) + Amt(lv, U("offbs_exposure_musd")) + Amt(lv, U("other_exposure_musd"));
  var lr: Opt<real> := if totalExp > 0.0 then Some(tier1 / totalExp * 100.0) else None;
  if lr.Some? { DivFacts(tier1, totalExp, minLr); }
  var comp: Opt<bool> := if lr.None? then None else Some(lr.v >= minLr);
  if !ok { comp := None; }
  R2Exact(3.0 + lrBuf); R2Exact(lrBuf);
  v := Lev(R2(tier1), R2(totalExp), if lr.None? then None else Some(R2(lr.v)), R2(minLr), comp, R2(lrBuf));
}

method Missing(pp: Opt<J>, top: seq<(seq<int>, J)>, ok: bool, noExp: bool) returns (missing: seq<seq<int>>)
  requires top == STop(pp) && ok == SBucketOk(pp) && noExp == (SExp(pp) == 0.0)
  ensures missing == (if SFilled(pp, U("lcr")) then [] else [U("lcr")]) + (if SFilled(pp, U("nsfr")) then [] else [U("nsfr")]) + (if SFilled(pp, U("leverage")) then [] else [U("leverage")]) + (if SBucketOk(pp) then [] else [U("leverage.gsib_bucket")]) + (if SFilled(pp, U("leverage")) && SExp(pp) == 0.0 then [U("leverage.total_exposure_musd")] else [])
  ensures (U("lcr") in missing <==> !SFilled(pp, U("lcr"))) && (U("nsfr") in missing <==> !SFilled(pp, U("nsfr"))) && (U("leverage") in missing <==> !SFilled(pp, U("leverage")))
{
  LookSame(top, U("lcr")); LookSame(top, U("nsfr")); LookSame(top, U("leverage"));
  missing := [];
  if !Filled(top, U("lcr")) { missing := missing + [U("lcr")]; }
  if !Filled(top, U("nsfr")) { missing := missing + [U("nsfr")]; }
  if !Filled(top, U("leverage")) { missing := missing + [U("leverage")]; }
  assert |U("lcr")| == 3 && |U("nsfr")| == 4 && |U("leverage")| == 8 && |U("leverage.gsib_bucket")| == 20 && |U("leverage.total_exposure_musd")| == 28;
  // the G-SIB bucket is named when it is not a whole number 0 to 5
  if !ok { missing := missing + [U("leverage.gsib_bucket")]; }
  assert U("leverage") in missing <==> !SFilled(pp, U("leverage"));
  // a zero exposure measure leaves the leverage ratio undefined
  if noExp && U("leverage") !in missing { missing := missing + [U("leverage.total_exposure_musd")]; }
}

method TwinCompute(pp: Opt<J>) returns (o: Out)
  ensures o.lcr.hqla == SR2(SHqlaP(pp))
  ensures o.lcr.out == SR2(SOutF(pp))
  ensures o.lcr.inn == SR2(SInF(pp))
  ensures o.lcr.cap == SR2(SOutF(pp) * 3.0 / 4.0)
  ensures o.lcr.netIn == SR2(SMin(SInF(pp), SOutF(pp) * 3.0 / 4.0))
  ensures o.lcr.nco == SR2(SNcoP(pp))
  ensures o.lcr.pct == if SOutF(pp) > 0.0 then Some(SR2(SHqlaP(pp) * 100.0 / SNcoP(pp))) else None
  ensures o.lcr.surplus == SR2(SHqlaP(pp) - SNcoP(pp))
  ensures o.lcr.compliant == if SFilled(pp, U("lcr")) then Some(SHqlaP(pp) >= SNcoP(pp)) else None
  ensures o.nsfr.asf == SR2(SAsf(pp))
  ensures o.nsfr.rsf == SR2(SRsf(pp))
  ensures o.nsfr.pct == if SRsf(pp) > 0.0 then Some(SR2(SAsf(pp) * 100.0 / SRsf(pp))) else None
  ensures o.nsfr.compliant == if SFilled(pp, U("nsfr")) then Some(SAsf(pp) >= SRsf(pp)) else None
  ensures o.lev.tier1 == SR2(STier1(pp))
  ensures o.lev.exp == SR2(SExp(pp))
  ensures o.lev.lrPct == if SExp(pp) > 0.0 then Some(SR2(STier1(pp) * 100.0 / SExp(pp))) else None
  ensures o.lev.bufPct == SBuf(pp)
  ensures o.lev.minPct == 3.0 + o.lev.bufPct
  ensures o.lev.compliant == if SFilled(pp, U("leverage")) && SBucketOk(pp) && SExp(pp) > 0.0 then Some(STier1(pp) * 100.0 >= o.lev.minPct * SExp(pp)) else None
  ensures o.missing == (if SFilled(pp, U("lcr")) then [] else [U("lcr")]) + (if SFilled(pp, U("nsfr")) then [] else [U("nsfr")]) + (if SFilled(pp, U("leverage")) then [] else [U("leverage")]) + (if SBucketOk(pp) then [] else [U("leverage.gsib_bucket")]) + (if SFilled(pp, U("leverage")) && SExp(pp) == 0.0 then [U("leverage.total_exposure_musd")] else [])
  ensures o.indeterminate <==> |o.missing| > 0
  ensures o.reasons == (if SExcl(SPos(pp)) then [U("HQLA position with an unrecognised level excluded from HQLA (eligible 0); supply l1, l2a or l2b.")] else []) + (if SDef(SPos(pp)) then [U("Level 2B position without a recognised category taken at the conservative 50% haircut; supply category rmbs, corporate_debt or equity.")] else [])
  ensures o.review <==> |o.reasons| > 0
  ensures o.basis == U("Basel III Liquidity Coverage Ratio (BCBS 238); Net Stable Funding Ratio (BCBS 295); Leverage Ratio (BCBS 270, finalised in Basel III: Finalising post-crisis reforms, BCBS d424, Dec 2017).")
  ensures o.note == U("Deterministic point calculation from caller-supplied positions and regulatory factors for a single reporting date. For a stochastic multi-scenario liquidity stress distribution, use sim-01-lcr-nsfr-liquidity-stress-test.")
{
  hide *;
  reveal STop;
  // pp = isPlainObject(pp) ? pp : {}
  var top := if pp.Some? && pp.v.JObj? then pp.v.o else [];
  assert top == STop(pp);
  var lcr, excl, dflt := LcrPart(pp, top);
  var nsfr := NsfrPart(pp, top);
  var lev, ok := LevPart(pp, top);
  var missing := Missing(pp, top, ok, lev.lrPct.None?);
  if |missing| > 0 {
    if U("lcr") in missing { lcr := lcr.(compliant := None); }
    if U("nsfr") in missing { nsfr := nsfr.(compliant := None); }
    if U("leverage") in missing { lev := lev.(compliant := None); }
  }
  var reasons: seq<seq<int>> := [];
  if excl { reasons := reasons + [U("HQLA position with an unrecognised level excluded from HQLA (eligible 0); supply l1, l2a or l2b.")]; }
  if dflt { reasons := reasons + [U("Level 2B position without a recognised category taken at the conservative 50% haircut; supply category rmbs, corporate_debt or equity.")]; }
  o := Out(lcr, nsfr, lev,
    U("Basel III Liquidity Coverage Ratio (BCBS 238); Net Stable Funding Ratio (BCBS 295); Leverage Ratio (BCBS 270, finalised in Basel III: Finalising post-crisis reforms, BCBS d424, Dec 2017)."),
    U("Deterministic point calculation from caller-supplied positions and regulatory factors for a single reporting date. For a stochastic multi-scenario liquidity stress distribution, use sim-01-lcr-nsfr-liquidity-stress-test."),
    |missing| > 0, missing, excl || dflt, reasons);
}

method TwinComputeFull(pp: Opt<J>) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: Opt<J>)
{
  hide *;
  reveal SNcoP, SMin;
  var o := TwinCompute(pp);
  assert o.lcr.hqla == SR2(SHqlaP(pp));
  assert o.lcr.out == SR2(SOutF(pp));
  assert o.lcr.inn == SR2(SInF(pp));
  assert o.lcr.cap == SR2(SOutF(pp) * 3.0 / 4.0);
  assert o.lcr.netIn == SR2(SMin(SInF(pp), SOutF(pp) * 3.0 / 4.0));
  assert o.lcr.nco == SR2(SNcoP(pp));
  assert o.lcr.pct == if SOutF(pp) > 0.0 then Some(SR2(SHqlaP(pp) * 100.0 / SNcoP(pp))) else None;
  assert o.lcr.surplus == SR2(SHqlaP(pp) - SNcoP(pp));
  assert o.lcr.compliant == if SFilled(pp, U("lcr")) then Some(SHqlaP(pp) >= SNcoP(pp)) else None;
  assert o.nsfr.asf == SR2(SAsf(pp));
  assert o.nsfr.rsf == SR2(SRsf(pp));
  assert o.nsfr.pct == if SRsf(pp) > 0.0 then Some(SR2(SAsf(pp) * 100.0 / SRsf(pp))) else None;
  assert o.nsfr.compliant == if SFilled(pp, U("nsfr")) then Some(SAsf(pp) >= SRsf(pp)) else None;
  assert o.lev.tier1 == SR2(STier1(pp));
  assert o.lev.exp == SR2(SExp(pp));
  assert o.lev.lrPct == if SExp(pp) > 0.0 then Some(SR2(STier1(pp) * 100.0 / SExp(pp))) else None;
  assert o.lev.bufPct == SBuf(pp);
  assert o.lev.minPct == 3.0 + o.lev.bufPct;
  assert o.lev.compliant == if SFilled(pp, U("leverage")) && SBucketOk(pp) && SExp(pp) > 0.0 then Some(STier1(pp) * 100.0 >= o.lev.minPct * SExp(pp)) else None;
  assert o.missing == (if SFilled(pp, U("lcr")) then [] else [U("lcr")]) + (if SFilled(pp, U("nsfr")) then [] else [U("nsfr")]) + (if SFilled(pp, U("leverage")) then [] else [U("leverage")]) + (if SBucketOk(pp) then [] else [U("leverage.gsib_bucket")]) + (if SFilled(pp, U("leverage")) && SExp(pp) == 0.0 then [U("leverage.total_exposure_musd")] else []);
  assert o.indeterminate <==> |o.missing| > 0;
  assert o.reasons == (if SExcl(SPos(pp)) then [U("HQLA position with an unrecognised level excluded from HQLA (eligible 0); supply l1, l2a or l2b.")] else []) + (if SDef(SPos(pp)) then [U("Level 2B position without a recognised category taken at the conservative 50% haircut; supply category rmbs, corporate_debt or equity.")] else []);
  assert o.review <==> |o.reasons| > 0;
  assert o.basis == U("Basel III Liquidity Coverage Ratio (BCBS 238); Net Stable Funding Ratio (BCBS 295); Leverage Ratio (BCBS 270, finalised in Basel III: Finalising post-crisis reforms, BCBS d424, Dec 2017).");
  assert o.note == U("Deterministic point calculation from caller-supplied positions and regulatory factors for a single reporting date. For a stochastic multi-scenario liquidity stress distribution, use sim-01-lcr-nsfr-liquidity-stress-test.");
}

// ---- JavaScript Number(value) for a JSON value, as the nearest double would see it ----
datatype Num = Fin(r: real) | PInf | NInf | NaN

function Pow10(n: nat): nat { if n == 0 then 1 else 10 * Pow10(n - 1) }
lemma Pow10Pos(n: nat) ensures Pow10(n) >= 1 { }
predicate IsWs(c: int) {
  var k := c;
  k == 0x09 || k == 0x0B || k == 0x0C || k == 0x20 || k == 0xA0 || k == 0xFEFF || k == 0x0A || k == 0x0D || k == 0x2028 || k == 0x2029
  || k == 0x1680 || (0x2000 <= k <= 0x200A) || k == 0x202F || k == 0x205F || k == 0x3000
}
function TrimL(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[0]) then TrimL(s[1..]) else s }
function TrimR(s: seq<int>): seq<int> decreases |s| { if |s| > 0 && IsWs(s[|s| - 1]) then TrimR(s[..|s| - 1]) else s }
predicate IsDigit(c: int) { '0' as int <= c <= '9' as int }
function DigitVal(c: int): nat requires IsDigit(c) { (c - '0' as int) as nat }
predicate AllDigits(s: seq<int>) { forall i :: 0 <= i < |s| ==> IsDigit(s[i]) }
function DigitsVal(s: seq<int>): nat requires AllDigits(s) decreases |s| { if |s| == 0 then 0 else DigitsVal(s[..|s| - 1]) * 10 + DigitVal(s[|s| - 1]) }
function HexVal(c: int): int {
  if '0' as int <= c <= '9' as int then c - '0' as int
  else if 'a' as int <= c <= 'f' as int then c - 'a' as int + 10
  else if 'A' as int <= c <= 'F' as int then c - 'A' as int + 10
  else -1
}
function RadixVal(s: seq<int>, base: int): int requires 2 <= base decreases |s| {
  if |s| == 0 then 0
  else var d := HexVal(s[|s| - 1]); var rest := RadixVal(s[..|s| - 1], base);
    if d < 0 || d >= base || rest < 0 then -1 else rest * base + d
}
function IndexOf(s: seq<int>, c: int): int decreases |s| {
  if |s| == 0 then -1 else if s[0] == c then 0 else var k := IndexOf(s[1..], c); if k < 0 then -1 else k + 1
}
lemma IndexOfBound(s: seq<int>, c: int) ensures -1 <= IndexOf(s, c) < |s| decreases |s| { if |s| > 0 { IndexOfBound(s[1..], c); } }
datatype Opt2 = None2 | Some2(x: real)
function Mantissa(m: seq<int>): Opt2 {
  IndexOfBound(m, '.' as int);
  var dot := IndexOf(m, '.' as int);
  if dot < 0 then (if |m| > 0 && AllDigits(m) then Some2(DigitsVal(m) as real) else None2)
  else
    var ip := m[..dot]; var fp := m[dot + 1..];
    if (|ip| + |fp|) > 0 && AllDigits(ip) && AllDigits(fp) then (Pow10Pos(|fp|); Some2(DigitsVal(ip) as real + (DigitsVal(fp) as real) / (Pow10(|fp|) as real))) else None2
}
function Unsigned(s: seq<int>): Num {
  if s == U("Infinity") then PInf
  else
    var e1 := IndexOf(s, 'e' as int); var e2 := IndexOf(s, 'E' as int);
    IndexOfBound(s, 'e' as int); IndexOfBound(s, 'E' as int);
    var e := if e1 >= 0 then e1 else e2;
    if e < 0 then (match Mantissa(s) case Some2(x) => Fin(x) case None2 => NaN)
    else
      var m := s[..e]; var ex := s[e + 1..];
      var neg := |ex| > 0 && ex[0] == '-' as int;
      var digs := if |ex| > 0 && (ex[0] == '-' as int || ex[0] == '+' as int) then ex[1..] else ex;
      if IndexOf(m, 'e' as int) >= 0 || IndexOf(m, 'E' as int) >= 0 || |digs| == 0 || !AllDigits(digs) then NaN
      else match Mantissa(m)
        case None2 => NaN
        case Some2(x) => var p := DigitsVal(digs); Pow10Pos(p); Fin(if neg then x / (Pow10(p) as real) else x * (Pow10(p) as real))
}
function Neg(n: Num): Num { match n case Fin(r) => Fin(-r) case PInf => NInf case NInf => PInf case NaN => NaN }
function StringToNumber(s0: seq<int>): Num {
  var s := TrimR(TrimL(s0));
  if |s| == 0 then Fin(0.0)
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'x' as int || s[1] == 'X' as int) then (var v := RadixVal(s[2..], 16); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'o' as int || s[1] == 'O' as int) then (var v := RadixVal(s[2..], 8); if v < 0 then NaN else Fin(v as real))
  else if |s| > 2 && s[0] == '0' as int && (s[1] == 'b' as int || s[1] == 'B' as int) then (var v := RadixVal(s[2..], 2); if v < 0 then NaN else Fin(v as real))
  else if s[0] == '-' as int then Neg(Unsigned(s[1..]))
  else if s[0] == '+' as int then Unsigned(s[1..])
  else Unsigned(s)
}
// Number() of a JSON value: arrays turn into text joined with ",", objects into "[object Object]".
function ToNumber(v: J): Num {
  match v
  case JNull => Fin(0.0)
  case JBool(b) => Fin(if b then 1.0 else 0.0)
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}
function ArrElemToNumber(x: J): Num {
  match x
  case JNull => Fin(0.0)
  case JBool(_) => NaN
  case JNum(r) => Fin(r)
  case JStr(s) => StringToNumber(s)
  case JObj(_) => NaN
  case JArr(a) => if |a| == 0 then Fin(0.0) else if |a| == 1 then ArrElemToNumber(a[0]) else NaN
}
// A decimal text whose value is at least 2^1024 - 2^970 becomes Infinity; one at most 2^-1075 becomes 0.
const OVF: real := 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0
const P2_1075: real := 404804506614621236704990693437834614099113299528284236713802716054860679135990693783920767402874248990374155728633623822779617474771586953734026799881477019843034848553132722728933815484186432682479535356945490137124014966849385397236206711298319112681620113024717539104666829230461005064372655017292012526615415482186989568.0
function JsNumber(v: J): Num {
  match ToNumber(v)
  case Fin(x) => if x >= OVF then PInf else if x <= -OVF then NInf else if -1.0 <= x * P2_1075 <= 1.0 then Fin(0.0) else Fin(x)
  case other => other
}

// ---- Specification helpers (separate from the model's functions) ----
function SGet(o: seq<(seq<int>, J)>, k: seq<int>): Opt<J> decreases |o| {
  if |o| == 0 then None else var r := SGet(o[..|o| - 1], k); if r.Some? then r else if o[|o| - 1].0 == k then Some(o[|o| - 1].1) else None
}
function SMember(e: J, k: seq<int>): Opt<J> { match e case JObj(o) => SGet(o, k) case _ => None }
function SNum(e: J, k: seq<int>): real { match SMember(e, k) case None => 0.0 case Some(v) => (match JsNumber(v) case Fin(x) => x case _ => 0.0) }
function SAmt(e: J, k: seq<int>): real { SMax(0.0, SNum(e, k)) }
function SRate(e: J, k: seq<int>): real { SMin(100.0, SMax(0.0, SNum(e, k))) }
function SMin(a: real, b: real): real { if b < a then b else a }
function SMax(a: real, b: real): real { if b > a then b else a }
function SR2(e: real): real { ((e * 100.0 + 0.5).Floor as real) / 100.0 }
function STop(pp: Opt<J>): seq<(seq<int>, J)> { match pp case Some(JObj(o)) => o case _ => [] }
function SSec(pp: Opt<J>, k: seq<int>): seq<(seq<int>, J)> { match SGet(STop(pp), k) case Some(JObj(o)) => o case _ => [] }
predicate SFilled(pp: Opt<J>, k: seq<int>) { match SGet(STop(pp), k) case Some(JObj(o)) => o != [] case _ => false }
function SList(sec: seq<(seq<int>, J)>, k: seq<int>): seq<J> { match SGet(sec, k) case Some(JArr(a)) => a case _ => [] }
predicate SIsLevel(h: J, name: string) { SMember(h, U("level")) == Some(JStr(U(name))) }
predicate SRmbs(h: J) { SMember(h, U("category")) == Some(JStr(U("rmbs"))) }
predicate SKnownCat(h: J) { var c := SMember(h, U("category")); SRmbs(h) || c == Some(JStr(U("corporate_debt"))) || c == Some(JStr(U("equity"))) }
function SL1(ps: seq<J>): real decreases |ps| { if ps == [] then 0.0 else SL1(ps[..|ps| - 1]) + (if SIsLevel(ps[|ps| - 1], "l1") then SAmt(ps[|ps| - 1], U("market_value_musd")) else 0.0) }
function SL2a(ps: seq<J>): real decreases |ps| { if ps == [] then 0.0 else SL2a(ps[..|ps| - 1]) + (if SIsLevel(ps[|ps| - 1], "l2a") then SAmt(ps[|ps| - 1], U("market_value_musd")) * 17.0 / 20.0 else 0.0) }
function SL2b(ps: seq<J>): real decreases |ps| { if ps == [] then 0.0 else SL2b(ps[..|ps| - 1]) + (if !SIsLevel(ps[|ps| - 1], "l2b") then 0.0 else if SRmbs(ps[|ps| - 1]) then SAmt(ps[|ps| - 1], U("market_value_musd")) * 3.0 / 4.0 else SAmt(ps[|ps| - 1], U("market_value_musd")) / 2.0) }
predicate SExcl(ps: seq<J>) decreases |ps| { ps != [] && (SExcl(ps[..|ps| - 1]) || !(SIsLevel(ps[|ps| - 1], "l1") || SIsLevel(ps[|ps| - 1], "l2a") || SIsLevel(ps[|ps| - 1], "l2b"))) }
predicate SDef(ps: seq<J>) decreases |ps| { ps != [] && (SDef(ps[..|ps| - 1]) || (SIsLevel(ps[|ps| - 1], "l2b") && !SKnownCat(ps[|ps| - 1]))) }
function SFlow(xs: seq<J>, bk: seq<int>, rk: seq<int>): real decreases |xs| { if xs == [] then 0.0 else SFlow(xs[..|xs| - 1], bk, rk) + SAmt(xs[|xs| - 1], bk) * SRate(xs[|xs| - 1], rk) / 100.0 }
function SPos(pp: Opt<J>): seq<J> { SList(SSec(pp, U("lcr")), U("hqla_positions")) }
// LCR30.36: Level 2B capped at 15/85 of Level 1 plus 2A and at a quarter of Level 1; Level 2 at 2/3 of Level 1.
function SHqla(l1: real, l2a: real, l2b: real): real {
  if l1 + l2a + l2b <= 0.0 then 0.0 else var u := SMin(l2b, SMin(3.0 / 17.0 * (l1 + l2a), l1 / 4.0)); l1 + SMin(l2a, SMax(0.0, 2.0 / 3.0 * l1 - u)) + u
}
function SHqlaP(pp: Opt<J>): real { SHqla(SL1(SPos(pp)), SL2a(SPos(pp)), SL2b(SPos(pp))) }
function SOutF(pp: Opt<J>): real { SFlow(SList(SSec(pp, U("lcr")), U("outflows")), U("balance_musd"), U("rate_pct")) }
function SInF(pp: Opt<J>): real { SFlow(SList(SSec(pp, U("lcr")), U("inflows")), U("balance_musd"), U("rate_pct")) }
function SNcoP(pp: Opt<J>): real { SOutF(pp) - SMin(SInF(pp), SOutF(pp) * 3.0 / 4.0) }
function SAsf(pp: Opt<J>): real { SFlow(SList(SSec(pp, U("nsfr")), U("asf_items")), U("amount_musd"), U("factor_pct")) }
function SRsf(pp: Opt<J>): real { SFlow(SList(SSec(pp, U("nsfr")), U("rsf_items")), U("amount_musd"), U("factor_pct")) }
function SLev(pp: Opt<J>, k: string): real { SAmt(JObj(SSec(pp, U("leverage"))), U(k)) }
function STier1(pp: Opt<J>): real { SLev(pp, "cet1_musd") + SLev(pp, "at1_musd") }
function SExp(pp: Opt<J>): real { SLev(pp, "onbs_exposure_musd") + SLev(pp, "derivative_exposure_musd") + SLev(pp, "sft_exposure_musd") + SLev(pp, "offbs_exposure_musd") + SLev(pp, "other_exposure_musd") }
// The G-SIB bucket: absent, or a whole number 0 to 5.
predicate SBucketOk(pp: Opt<J>) { match SGet(SSec(pp, U("leverage")), U("gsib_bucket")) case None => true case Some(JNum(r)) => r in {0.0, 1.0, 2.0, 3.0, 4.0, 5.0} case _ => false }
// RBC40.4 Table 1 halved: buckets 1 to 5 give 0.5, 0.75, 1, 1.25 and 1.75 percent.
function SBuf(pp: Opt<J>): real {
  match SGet(SSec(pp, U("leverage")), U("gsib_bucket"))
  case Some(JNum(r)) => if r == 1.0 then 0.5 else if r == 2.0 then 0.75 else if r == 3.0 then 1.0 else if r == 4.0 then 1.25 else if r == 5.0 then 1.75 else 0.0
  case _ => 0.0
}

// ---- Lemmas linking the model to the specification ----
lemma LookSame(o: seq<(seq<int>, J)>, k: seq<int>) ensures Look(o, k) == SGet(o, k) decreases |o| {
  if |o| > 0 { LookPrefix(o, k); LookSame(o[..|o| - 1], k); }
}
lemma LookPrefix(o: seq<(seq<int>, J)>, k: seq<int>) requires |o| > 0
  ensures Look(o, k) == (var r := Look(o[..|o| - 1], k); if r.Some? then r else if o[|o| - 1].0 == k then Some(o[|o| - 1].1) else None)
  decreases |o|
{
  if |o| > 1 && o[0].0 != k { LookPrefix(o[1..], k); assert o[1..][..|o| - 2] == o[..|o| - 1][1..]; }
}
lemma HqNonNeg(ps: seq<J>) ensures SL1(ps) >= 0.0 && SL2a(ps) >= 0.0 && SL2b(ps) >= 0.0 decreases |ps| {
  if ps != [] { HqNonNeg(ps[..|ps| - 1]); AmtSame(ps[|ps| - 1], U("market_value_musd")); }
}
lemma PropSame(e: J, k: seq<int>) ensures Prop(e, k) == SMember(e, k) { if e.JObj? { LookSame(e.o, k); } }
lemma AmtSame(e: J, k: seq<int>) ensures Amt(e, k) == SAmt(e, k) && Amt(e, k) >= 0.0 { PropSame(e, k); }
lemma RateSame(e: J, k: seq<int>) ensures Rate(e, k) == SRate(e, k) && 0.0 <= Rate(e, k) <= 100.0 { PropSame(e, k); }
lemma FlowNonNeg(xs: seq<J>, bk: seq<int>, rk: seq<int>) ensures SFlow(xs, bk, rk) >= 0.0 decreases |xs| {
  if xs != [] { FlowNonNeg(xs[..|xs| - 1], bk, rk); AmtSame(xs[|xs| - 1], bk); RateSame(xs[|xs| - 1], rk); }
}
lemma DivFacts(a: real, b: real, m: real) requires b > 0.0 ensures (a / b >= m) == (a >= m * b) && a / b * 100.0 == a * 100.0 / b && (a / b * 100.0 >= m) == (a * 100.0 >= m * b) {
  var q := a / b;
  assert a == q * b;
  MulMono(q, m, b); MulMono(q * 100.0, m, b);
  assert a * 100.0 == (q * 100.0) * b;
}
lemma MulMono(x: real, y: real, b: real) requires b > 0.0 ensures (x >= y) == (x * b >= y * b) {
  if x >= y { assert (x - y) * b >= 0.0; } else { assert (y - x) * b > 0.0; }
}
lemma R2Exact(x: real) requires x * 100.0 == (x * 100.0).Floor as real ensures R2(x) == x {
  var n := (x * 100.0).Floor;
  assert x * 100.0 + 0.5 == n as real + 0.5;
  assert (n as real + 0.5).Floor == n;
}

// ---- Witnesses ----
// Half a cent rounds up and minus half a cent rounds to zero, as Math.round does.
lemma WitnessRound() ensures SR2(0.005) == 0.01 && SR2(-0.005) == 0.0 && SR2(70.585) == 70.59 { }
// The Level 2B cap binds: L1 60, L2B 40 RMBS (30 after the haircut) counts 60 + 180/17.
lemma WitnessCap() ensures SHqla(60.0, 0.0, 30.0) == 60.0 + 180.0 / 17.0 && SHqla(60.0, 60.0, 0.0) == 100.0 && SHqla(0.0, 50.0, 50.0) == 0.0 { }
