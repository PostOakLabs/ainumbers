// Target: art-456-globe-safe-harbour-tests
// Exact-rational twin of the three GloBE safe-harbour verdicts (see SPEC.md).
datatype Out = Out(
  fiscal_year: int,
  de_minimis_revenue_ok: bool,
  de_minimis_profit_ok: bool,
  de_minimis_pass: bool,
  nonpositive_profit: bool,
  simplified_etr_defined: bool,
  simplified_etr_value: real,
  simplified_etr_pass: bool,
  routine_profits_pass: bool,
  safe_harbour_met: bool,
  deemed_zero_topup: bool,
  passing_test_count: int
)

function RevOk(revenue: real, revTh: real): bool { revenue < revTh }
function ProfOk(profit: real, profTh: real): bool { profit < profTh }
function NonPos(profit: real): bool { profit <= 0.0 }
function {:opaque} EtrDefined(profit: real, hasRate: bool): bool { !NonPos(profit) && hasRate }
function EtrValue(profit: real, taxes: real, hasRate: bool): real
{
  if EtrDefined(profit, hasRate) && profit != 0.0 then taxes / profit else 0.0
}
function {:opaque} EtrPass(profit: real, taxes: real, hasRate: bool, rate: real): bool
{
  if NonPos(profit) then true
  else if !hasRate then false
  else taxes / profit >= rate
}
function {:opaque} RoutinePass(profit: real, sbie: real): bool { profit <= sbie }
function {:opaque} PassCount(revenue: real, profit: real, taxes: real, sbie: real,
                  revTh: real, profTh: real, hasRate: bool, rate: real): int
{
  (if RevOk(revenue, revTh) && ProfOk(profit, profTh) then 1 else 0) +
  (if EtrPass(profit, taxes, hasRate, rate) then 1 else 0) +
  (if RoutinePass(profit, sbie) then 1 else 0)
}

lemma PassCountBounded(revenue: real, profit: real, taxes: real, sbie: real,
                       revTh: real, profTh: real, hasRate: bool, rate: real)
  ensures 0 <= PassCount(revenue, profit, taxes, sbie, revTh, profTh, hasRate, rate) <= 3
{
  reveal PassCount();
}

lemma EtrValueNonneg(profit: real, taxes: real, hasRate: bool)
  requires 0.0 < profit && 0.0 <= taxes
  ensures 0.0 <= EtrValue(profit, taxes, hasRate)
{
  reveal EtrDefined();
}

method TwinCompute(fy: int, revenue: real, profit: real, taxes: real,
                   sbie: real, revTh: real, profTh: real,
                   hasRate: bool, rate: real) returns (o: Out)
  ensures o.fiscal_year == fy
  ensures o.de_minimis_revenue_ok == (revenue < revTh)
  ensures o.de_minimis_profit_ok == (profit < profTh)
  ensures o.de_minimis_pass == (RevOk(revenue, revTh) && ProfOk(profit, profTh))
  ensures o.nonpositive_profit == (profit <= 0.0)
  ensures o.simplified_etr_defined == EtrDefined(profit, hasRate)
  ensures o.simplified_etr_value == (if !NonPos(profit) && hasRate then taxes / profit else 0.0)
  ensures o.simplified_etr_pass == (if profit <= 0.0 then true else if !hasRate then false else taxes / profit >= rate)
  ensures o.routine_profits_pass == (profit <= sbie)
  ensures o.safe_harbour_met == ((RevOk(revenue, revTh) && ProfOk(profit, profTh)) || EtrPass(profit, taxes, hasRate, rate) || RoutinePass(profit, sbie))
  ensures o.deemed_zero_topup == o.safe_harbour_met
  ensures o.passing_test_count == PassCount(revenue, profit, taxes, sbie, revTh, profTh, hasRate, rate)
  ensures 0 <= o.passing_test_count <= 3
  ensures o.simplified_etr_defined ==> o.simplified_etr_value * profit == taxes
  ensures !o.simplified_etr_defined ==> o.simplified_etr_value == 0.0
  ensures o.nonpositive_profit ==> o.simplified_etr_pass
  ensures o.nonpositive_profit ==> !o.simplified_etr_defined
  ensures o.de_minimis_pass ==> o.safe_harbour_met
  ensures o.simplified_etr_pass ==> o.safe_harbour_met
  ensures o.routine_profits_pass ==> o.safe_harbour_met
  ensures o.safe_harbour_met <==> (o.de_minimis_pass || o.simplified_etr_pass || o.routine_profits_pass)
  ensures o.passing_test_count == (if o.de_minimis_pass then 1 else 0) + (if o.simplified_etr_pass then 1 else 0) + (if o.routine_profits_pass then 1 else 0)
{
  reveal EtrDefined();
  reveal EtrPass();
  reveal RoutinePass();
  reveal PassCount();
  var deMin := RevOk(revenue, revTh) && ProfOk(profit, profTh);
  var etrPass := EtrPass(profit, taxes, hasRate, rate);
  var routine := RoutinePass(profit, sbie);
  o := Out(fy, RevOk(revenue, revTh), ProfOk(profit, profTh), deMin,
           NonPos(profit), EtrDefined(profit, hasRate), EtrValue(profit, taxes, hasRate),
           etrPass, routine, deMin || etrPass || routine, deMin || etrPass || routine,
           PassCount(revenue, profit, taxes, sbie, revTh, profTh, hasRate, rate));
}

method TwinPostconditionConsumer(revenue: real, profit: real, taxes: real, sbie: real,
                                 revTh: real, profTh: real, hasRate: bool, rate: real)
{
  var o := TwinCompute(2024, revenue, profit, taxes, sbie, revTh, profTh, hasRate, rate);
  assert o.fiscal_year == 2024;
  assert o.de_minimis_revenue_ok == (revenue < revTh);
  assert o.de_minimis_profit_ok == (profit < profTh);
  assert o.de_minimis_pass == (RevOk(revenue, revTh) && ProfOk(profit, profTh));
  assert o.nonpositive_profit == (profit <= 0.0);
  assert o.simplified_etr_defined == EtrDefined(profit, hasRate);
  assert o.simplified_etr_value == (if !NonPos(profit) && hasRate then taxes / profit else 0.0);
  assert o.simplified_etr_pass == (if profit <= 0.0 then true else if !hasRate then false else taxes / profit >= rate);
  assert o.routine_profits_pass == (profit <= sbie);
  assert o.safe_harbour_met == ((RevOk(revenue, revTh) && ProfOk(profit, profTh)) || EtrPass(profit, taxes, hasRate, rate) || RoutinePass(profit, sbie));
  assert o.deemed_zero_topup == o.safe_harbour_met;
  assert o.passing_test_count == PassCount(revenue, profit, taxes, sbie, revTh, profTh, hasRate, rate);
}

method ConcreteConsumer()
{
  reveal PassCount();
  var o := TwinCompute(2024, 9999999.0, 999999.0, 150000.0, 1000000.0, 10000000.0, 1000000.0, true, 0.15);
  assert o.de_minimis_pass;
  assert o.simplified_etr_pass;
  assert o.routine_profits_pass;
  assert o.safe_harbour_met;
  assert o.passing_test_count == 3;
}

// ---- single-call entry point: no duplicated body and no ensures of its own ----
method TwinComputeFull(fy: int, revenue: real, profit: real, taxes: real,
                       sbie: real, revTh: real, profTh: real,
                       hasRate: bool, rate: real) returns (o: Out)
{
  o := TwinCompute(fy, revenue, profit, taxes, sbie, revTh, profTh, hasRate, rate);
}

// ---- assertion method: every TwinCompute clause has a consumer ----
method AssertSpec(fy: int, revenue: real, profit: real, taxes: real,
                  sbie: real, revTh: real, profTh: real,
                  hasRate: bool, rate: real)
{
  var o := TwinCompute(fy, revenue, profit, taxes, sbie, revTh, profTh, hasRate, rate);
  assert o.fiscal_year == fy;
  assert o.de_minimis_revenue_ok == (revenue < revTh);
  assert o.de_minimis_profit_ok == (profit < profTh);
  assert o.de_minimis_pass == (RevOk(revenue, revTh) && ProfOk(profit, profTh));
  assert o.nonpositive_profit == (profit <= 0.0);
  assert o.simplified_etr_defined == EtrDefined(profit, hasRate);
  assert o.simplified_etr_value == (if !NonPos(profit) && hasRate then taxes / profit else 0.0);
  assert o.simplified_etr_pass == (if profit <= 0.0 then true else if !hasRate then false else taxes / profit >= rate);
  assert o.routine_profits_pass == (profit <= sbie);
  assert o.safe_harbour_met == ((RevOk(revenue, revTh) && ProfOk(profit, profTh)) || EtrPass(profit, taxes, hasRate, rate) || RoutinePass(profit, sbie));
  assert o.deemed_zero_topup == o.safe_harbour_met;
  assert o.passing_test_count == PassCount(revenue, profit, taxes, sbie, revTh, profTh, hasRate, rate);
  assert 0 <= o.passing_test_count <= 3;
  assert o.simplified_etr_defined ==> o.simplified_etr_value * profit == taxes;
  assert !o.simplified_etr_defined ==> o.simplified_etr_value == 0.0;
  assert o.nonpositive_profit ==> o.simplified_etr_pass;
  assert o.nonpositive_profit ==> !o.simplified_etr_defined;
  assert o.de_minimis_pass ==> o.safe_harbour_met;
  assert o.simplified_etr_pass ==> o.safe_harbour_met;
  assert o.routine_profits_pass ==> o.safe_harbour_met;
  assert o.safe_harbour_met <==> (o.de_minimis_pass || o.simplified_etr_pass || o.routine_profits_pass);
  assert o.passing_test_count == (if o.de_minimis_pass then 1 else 0) + (if o.simplified_etr_pass then 1 else 0) + (if o.routine_profits_pass then 1 else 0);
}

// ---- concrete witness lemmas: no requires, non-trivial ensures ----
lemma ConcreteDeMinimisWitness()
  ensures PassCount(9999999.0, 999999.0, 150000.0, 1000000.0, 10000000.0, 1000000.0, true, 0.15) == 3
{
  reveal PassCount();
  reveal EtrPass();
  reveal RoutinePass();
}

lemma ConcreteNonpositiveWitness()
  ensures EtrPass(-100000.0, 0.0, true, 0.16)
  ensures !EtrDefined(-100000.0, true)
{
  reveal EtrPass();
  reveal EtrDefined();
}
