// art-44-arc-stablefx-model: yearly cost of a currency corridor on bilateral settlement, on a
// central settlement service and on a stablecoin venue. Exact arithmetic over Dafny reals.
// Inputs arrive tagged with their JSON type.

datatype Js = JUndef | JNull | JBool(b: bool) | JNum(n: real) | JStr(s: seq<char>) | JOther

// Number(v), for the shapes this model covers
function Num(v: Js): real
{
  if v.JNum? then v.n else if v.JBool? && v.b then 1.0 else 0.0
}

// decimal rounding to a scale of k, halves away from zero
function {:opaque} Round(v: real, k: real): real
  requires k > 0.0
{
  if v >= 0.0 then ((v * k + 0.5).Floor as real) / k else -(((-v * k + 0.5).Floor as real) / k)
}

// the figure used when a field is absent is d
function {:opaque} Eff(v: Js, d: real): real
{
  if v.JUndef? then d else Num(v)
}

// a count of zero or an absent count is replaced by d
function {:opaque} NonZero(v: Js, d: real): real
{
  if v.JUndef? || Num(v) == 0.0 then d else Num(v)
}

predicate Plain(v: Js)
{
  !v.JStr? && !v.JOther?
}

datatype Out = Out(
  out_of_domain: bool,
  verdict: seq<char>,
  daily_fx_volume_usd: real,
  incumbent_annual_usd: real,
  cls_annual_usd: real,
  stablefx_annual_usd: real,
  annual_saving_vs_incumbent: real,
  annual_saving_vs_cls: real,
  herstatt_eliminated_ann_usd: real,
  herstatt_share_pct: int,
  impl_cost_usd: real,
  break_even_null: bool,
  break_even_months: real,
  compliance_flags: seq<seq<char>>
)

method TwinCompute(volume: Js, hb: Js, bil: Js, clsFee: Js, sfx: Js, days: Js, months: Js) returns (o: Out)
  ensures o.out_of_domain <==> !Plain(volume) || !Plain(hb) || !Plain(bil) || !Plain(clsFee) || !Plain(sfx) || !Plain(days) || !Plain(months)
  ensures o.daily_fx_volume_usd == Round(Num(volume), 100.0)
  ensures o.incumbent_annual_usd == Round(((Num(volume) * (Eff(bil, 8.0) / 10000.0) + (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0))) * NonZero(days, 250.0)), 100.0)
  ensures o.cls_annual_usd == Round((Num(volume) * (Eff(bil, 8.0) / 10000.0) * 0.30 * NonZero(days, 250.0) + Eff(clsFee, 100000.0)), 100.0)
  ensures o.stablefx_annual_usd == Round((Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0)), 100.0)
  ensures o.annual_saving_vs_incumbent == Round((((Num(volume) * (Eff(bil, 8.0) / 10000.0) + (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0))) * NonZero(days, 250.0)) - (Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0))), 100.0)
  ensures o.annual_saving_vs_cls == Round((Num(volume) * (Eff(bil, 8.0) / 10000.0) * 0.30 * NonZero(days, 250.0) + Eff(clsFee, 100000.0)) - (Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0)), 100.0)
  ensures o.herstatt_eliminated_ann_usd == Round((Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0)) * NonZero(days, 250.0), 100.0)
  ensures var s := (((Num(volume) * (Eff(bil, 8.0) / 10000.0) + (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0))) * NonZero(days, 250.0)) - (Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0))); o.herstatt_share_pct == if s > 0.0 then ((Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0)) * NonZero(days, 250.0) / s * 100.0 + 0.5).Floor else 0
  ensures o.impl_cost_usd == Round(NonZero(months, 3.0) * 15000.0, 100.0)
  ensures o.break_even_null <==> (((Num(volume) * (Eff(bil, 8.0) / 10000.0) + (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0))) * NonZero(days, 250.0)) - (Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0))) <= 0.0
  ensures var s := (((Num(volume) * (Eff(bil, 8.0) / 10000.0) + (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0))) * NonZero(days, 250.0)) - (Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0))); s > 0.0 ==> o.break_even_months == Round(NonZero(months, 3.0) * 15000.0 / (s / 12.0), 10.0)
  ensures var s := (((Num(volume) * (Eff(bil, 8.0) / 10000.0) + (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0))) * NonZero(days, 250.0)) - (Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0))); o.verdict == if s >= 100000.0 && NonZero(months, 3.0) * 15000.0 / (s / 12.0) <= 18.0 then "MIGRATE" else if s >= 20000.0 && NonZero(months, 3.0) * 15000.0 / (s / 12.0) <= 36.0 then "EVALUATE" else "HOLD"
  ensures o.compliance_flags == [if o.verdict == "MIGRATE" then "ARC_STABLEFX_MIGRATION_RECOMMENDED" else if o.verdict == "EVALUATE" then "ARC_STABLEFX_EVALUATION_RECOMMENDED" else "ARC_STABLEFX_HOLD"] + (if (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0)) * NonZero(days, 250.0) > 0.0 then ["PFMI_P12_HERSTATT_ELIMINATED"] else []) + (if Eff(sfx, 1.5) < Eff(bil, 8.0) then ["BIS_FX_GLOBAL_CODE_P35_NETTING_BENEFIT"] else [])
{
  var ood := !Plain(volume) || !Plain(hb) || !Plain(bil) || !Plain(clsFee) || !Plain(sfx) || !Plain(days) || !Plain(months);
  var vol := Num(volume);
  var hBps := Eff(hb, 2.5);
  var bilBps := Eff(bil, 8.0);
  var fee := Eff(clsFee, 100000.0);
  var sfxBps := Eff(sfx, 1.5);
  var tradDays := NonZero(days, 250.0);
  var impl := NonZero(months, 3.0);
  var spreadDaily := vol * (bilBps / 10000.0);
  var herDaily := vol * 0.50 * (4.0 / 24.0) * (hBps / 10000.0);
  var incumbent := (spreadDaily + herDaily) * tradDays;
  var cls := spreadDaily * 0.30 * tradDays + fee;
  var stable := vol * (sfxBps / 10000.0) * tradDays;
  var saving := incumbent - stable;
  var eliminated := herDaily * tradDays;
  var share := if saving > 0.0 then (eliminated / saving * 100.0 + 0.5).Floor else 0;
  var cost := impl * 15000.0;
  var finite := saving > 0.0;
  var be := if finite then cost / (saving / 12.0) else 0.0;
  var verdict := "HOLD";
  if finite && saving >= 100000.0 && be <= 18.0 {
    verdict := "MIGRATE";
  } else if finite && saving >= 20000.0 && be <= 36.0 {
    verdict := "EVALUATE";
  }
  var flags := [if verdict == "MIGRATE" then "ARC_STABLEFX_MIGRATION_RECOMMENDED" else if verdict == "EVALUATE" then "ARC_STABLEFX_EVALUATION_RECOMMENDED" else "ARC_STABLEFX_HOLD"];
  if eliminated > 0.0 {
    flags := flags + ["PFMI_P12_HERSTATT_ELIMINATED"];
  }
  if sfxBps < bilBps {
    flags := flags + ["BIS_FX_GLOBAL_CODE_P35_NETTING_BENEFIT"];
  }
  assert vol == Num(volume);
  assert Round(vol, 100.0) == Round(Num(volume), 100.0);
  assert incumbent == ((Num(volume) * (Eff(bil, 8.0) / 10000.0) + (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0))) * NonZero(days, 250.0));
  assert Round(incumbent, 100.0) == Round(((Num(volume) * (Eff(bil, 8.0) / 10000.0) + (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0))) * NonZero(days, 250.0)), 100.0);
  assert cls == (Num(volume) * (Eff(bil, 8.0) / 10000.0) * 0.30 * NonZero(days, 250.0) + Eff(clsFee, 100000.0));
  assert Round(cls, 100.0) == Round((Num(volume) * (Eff(bil, 8.0) / 10000.0) * 0.30 * NonZero(days, 250.0) + Eff(clsFee, 100000.0)), 100.0);
  assert stable == (Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0));
  assert Round(stable, 100.0) == Round((Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0)), 100.0);
  assert saving == (((Num(volume) * (Eff(bil, 8.0) / 10000.0) + (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0))) * NonZero(days, 250.0)) - (Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0)));
  assert Round(saving, 100.0) == Round((((Num(volume) * (Eff(bil, 8.0) / 10000.0) + (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0))) * NonZero(days, 250.0)) - (Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0))), 100.0);
  assert cls - stable == (Num(volume) * (Eff(bil, 8.0) / 10000.0) * 0.30 * NonZero(days, 250.0) + Eff(clsFee, 100000.0)) - (Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0));
  assert Round(cls - stable, 100.0) == Round((Num(volume) * (Eff(bil, 8.0) / 10000.0) * 0.30 * NonZero(days, 250.0) + Eff(clsFee, 100000.0)) - (Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0)), 100.0);
  assert eliminated == (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0)) * NonZero(days, 250.0);
  assert Round(eliminated, 100.0) == Round((Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0)) * NonZero(days, 250.0), 100.0);
  assert cost == NonZero(months, 3.0) * 15000.0;
  assert Round(cost, 100.0) == Round(NonZero(months, 3.0) * 15000.0, 100.0);
  o := Out(ood, verdict, Round(vol, 100.0), Round(incumbent, 100.0), Round(cls, 100.0), Round(stable, 100.0), Round(saving, 100.0),
    Round(cls - stable, 100.0), Round(eliminated, 100.0), share, Round(cost, 100.0), !finite, Round(be, 10.0), flags);
}

method TwinComputeFull(volume: Js, hb: Js, bil: Js, clsFee: Js, sfx: Js, days: Js, months: Js) returns (o: Out)
{
  o := TwinCompute(volume, hb, bil, clsFee, sfx, days, months);
}

method AssertSpec(volume: Js, hb: Js, bil: Js, clsFee: Js, sfx: Js, days: Js, months: Js)
{
  var o := TwinCompute(volume, hb, bil, clsFee, sfx, days, months);
  assert o.out_of_domain <==> !Plain(volume) || !Plain(hb) || !Plain(bil) || !Plain(clsFee) || !Plain(sfx) || !Plain(days) || !Plain(months);
  assert o.daily_fx_volume_usd == Round(Num(volume), 100.0);
  assert o.incumbent_annual_usd == Round(((Num(volume) * (Eff(bil, 8.0) / 10000.0) + (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0))) * NonZero(days, 250.0)), 100.0);
  assert o.cls_annual_usd == Round((Num(volume) * (Eff(bil, 8.0) / 10000.0) * 0.30 * NonZero(days, 250.0) + Eff(clsFee, 100000.0)), 100.0);
  assert o.stablefx_annual_usd == Round((Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0)), 100.0);
  assert o.annual_saving_vs_incumbent == Round((((Num(volume) * (Eff(bil, 8.0) / 10000.0) + (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0))) * NonZero(days, 250.0)) - (Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0))), 100.0);
  assert o.annual_saving_vs_cls == Round((Num(volume) * (Eff(bil, 8.0) / 10000.0) * 0.30 * NonZero(days, 250.0) + Eff(clsFee, 100000.0)) - (Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0)), 100.0);
  assert o.herstatt_eliminated_ann_usd == Round((Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0)) * NonZero(days, 250.0), 100.0);
  assert var s := (((Num(volume) * (Eff(bil, 8.0) / 10000.0) + (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0))) * NonZero(days, 250.0)) - (Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0))); o.herstatt_share_pct == if s > 0.0 then ((Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0)) * NonZero(days, 250.0) / s * 100.0 + 0.5).Floor else 0;
  assert o.impl_cost_usd == Round(NonZero(months, 3.0) * 15000.0, 100.0);
  assert o.break_even_null <==> (((Num(volume) * (Eff(bil, 8.0) / 10000.0) + (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0))) * NonZero(days, 250.0)) - (Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0))) <= 0.0;
  assert var s := (((Num(volume) * (Eff(bil, 8.0) / 10000.0) + (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0))) * NonZero(days, 250.0)) - (Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0))); s > 0.0 ==> o.break_even_months == Round(NonZero(months, 3.0) * 15000.0 / (s / 12.0), 10.0);
  assert var s := (((Num(volume) * (Eff(bil, 8.0) / 10000.0) + (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0))) * NonZero(days, 250.0)) - (Num(volume) * (Eff(sfx, 1.5) / 10000.0) * NonZero(days, 250.0))); o.verdict == if s >= 100000.0 && NonZero(months, 3.0) * 15000.0 / (s / 12.0) <= 18.0 then "MIGRATE" else if s >= 20000.0 && NonZero(months, 3.0) * 15000.0 / (s / 12.0) <= 36.0 then "EVALUATE" else "HOLD";
  assert o.compliance_flags == [if o.verdict == "MIGRATE" then "ARC_STABLEFX_MIGRATION_RECOMMENDED" else if o.verdict == "EVALUATE" then "ARC_STABLEFX_EVALUATION_RECOMMENDED" else "ARC_STABLEFX_HOLD"] + (if (Num(volume) * 0.50 * (4.0 / 24.0) * (Eff(hb, 2.5) / 10000.0)) * NonZero(days, 250.0) > 0.0 then ["PFMI_P12_HERSTATT_ELIMINATED"] else []) + (if Eff(sfx, 1.5) < Eff(bil, 8.0) then ["BIS_FX_GLOBAL_CODE_P35_NETTING_BENEFIT"] else []);
}

// a rounded value is within half a unit of the value
lemma RoundNear(v: real, k: real)
  requires k == 100.0
  ensures v - 0.005 <= Round(v, k) <= v + 0.005
{
  reveal Round();
}

lemma RoundOdd(v: real, k: real)
  requires k > 0.0 && v > 0.0
  ensures Round(-v, k) == -Round(v, k)
{
  reveal Round();
}
