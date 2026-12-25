// Dafny model for art-299-aca-esrp-exposure (v1.0.0)
// Exact integer/rational model of compute(pp) for tax years 2026 and 2027.
// Covers all output_payload keys, distinguishing omitted keys (Absent) from JSON null (Null).

datatype Opt<T> = None | Some(val: T)
datatype Field<T> = Absent | Null | Val(val: T)
datatype Rat = Rat(num: int, den: int)

datatype Output = Output(
  tax_year: Opt<string>,
  coverage_offer_rate: Opt<Rat>,
  offer_rate_threshold: Field<Rat>,
  a_applicable: Opt<bool>,
  b_applicable: Opt<bool>,
  controlling_penalty: Opt<string>,
  a_exposure_annual: Opt<int>,
  b_exposure_annual: Opt<int>,
  controlling_exposure_annual: Field<int>,
  a_monthly_per_employee: Opt<Rat>,
  b_monthly_per_employee: Opt<Rat>,
  error: Opt<string>
)

function {:opaque} IsSupportedYear(y: string): bool
{
  y == "2026" || y == "2027"
}

function {:opaque} AnnualPerEmployeeA(y: string): int
  requires y == "2026" || y == "2027"
  ensures AnnualPerEmployeeA(y) > 0
{
  if y == "2026" then 3340 else 3780
}

function {:opaque} AnnualPerEmployeeB(y: string): int
  requires y == "2026" || y == "2027"
  ensures AnnualPerEmployeeB(y) > AnnualPerEmployeeA(y)
{
  reveal AnnualPerEmployeeA();
  if y == "2026" then 5010 else 5670
}

function {:opaque} OfferBelowThreshold(offeredMec: int, fulltime: int): bool
  requires fulltime > 0
{
  offeredMec * 100 < fulltime * 95
}

method TwinCompute(
  taxYear: Opt<string>,
  fulltimeCount: Opt<int>,
  offeredMecCount: Opt<int>,
  ptcEmployeeCount: Opt<int>
) returns (o: Output)
  ensures o.error.None? <==> (taxYear.Some? && (taxYear.val == "2026" || taxYear.val == "2027") && fulltimeCount.Some? && fulltimeCount.val >= 0 && offeredMecCount.Some? && offeredMecCount.val >= 0 && ptcEmployeeCount.Some? && ptcEmployeeCount.val >= 0)
  ensures o.error.Some? ==> o.offer_rate_threshold.Absent? && o.controlling_exposure_annual.Absent? && o.coverage_offer_rate.None? && o.a_applicable.None? && o.b_applicable.None? && o.controlling_penalty.None? && o.a_exposure_annual.None? && o.b_exposure_annual.None? && o.a_monthly_per_employee.None? && o.b_monthly_per_employee.None?
  ensures o.error.Some? ==> (if o.tax_year.None? then o.error.val == "unsupported_or_missing_tax_year" else o.error.val == "missing_required_count_parameter")
  ensures o.tax_year == (if taxYear.Some? && (taxYear.val == "2026" || taxYear.val == "2027") then taxYear else None)
  ensures o.error.None? ==> o.offer_rate_threshold == Val(Rat(95, 100)) && o.controlling_exposure_annual.Val? && o.a_applicable.Some? && o.b_applicable.Some? && o.controlling_penalty.Some? && o.a_exposure_annual.Some? && o.b_exposure_annual.Some? && o.a_monthly_per_employee.Some? && o.b_monthly_per_employee.Some?
  ensures o.error.None? ==> (fulltimeCount.val > 0 <==> o.coverage_offer_rate.Some?)
  ensures o.coverage_offer_rate.Some? ==> o.coverage_offer_rate.val.den > 0 && o.coverage_offer_rate.val.num >= 0
  ensures o.error.None? ==> !(o.a_applicable.val && o.b_applicable.val)
  ensures o.error.None? ==> (o.controlling_penalty.val == "a" <==> o.a_applicable.val) && (o.controlling_penalty.val == "b" <==> o.b_applicable.val) && (o.controlling_penalty.val == "none" <==> (!o.a_applicable.val && !o.b_applicable.val))
  ensures o.error.None? ==> o.controlling_exposure_annual.val == (if o.controlling_penalty.val == "a" then o.a_exposure_annual.val else if o.controlling_penalty.val == "b" then o.b_exposure_annual.val else 0)
  ensures o.error.None? ==> o.a_exposure_annual.val >= 0 && o.b_exposure_annual.val >= 0
  ensures o.error.None? ==> (!o.a_applicable.val || fulltimeCount.val <= 30 ==> o.a_exposure_annual.val == 0)
  ensures o.error.None? ==> o.a_monthly_per_employee.val.den == 12 && o.b_monthly_per_employee.val.den == 12 && o.b_monthly_per_employee.val.num > o.a_monthly_per_employee.val.num && o.a_monthly_per_employee.val.num > 0
{
  var validYear: Opt<string> :=
    if taxYear.Some? && (taxYear.val == "2026" || taxYear.val == "2027") then taxYear else None;
  var ftValid := fulltimeCount.Some? && fulltimeCount.val >= 0;
  var omValid := offeredMecCount.Some? && offeredMecCount.val >= 0;
  var ptcValid := ptcEmployeeCount.Some? && ptcEmployeeCount.val >= 0;

  if validYear.None? || !ftValid || !omValid || !ptcValid {
    var errMsg := if validYear.None? then "unsupported_or_missing_tax_year" else "missing_required_count_parameter";
    o := Output(
      validYear,
      None,
      Absent,
      None,
      None,
      None,
      None,
      None,
      Absent,
      None,
      None,
      Some(errMsg)
    );
    return;
  }

  var y := validYear.val;
  var ft := fulltimeCount.val;
  var om := offeredMecCount.val;
  var ptc := ptcEmployeeCount.val;

  var aAnnual := AnnualPerEmployeeA(y);
  var bAnnual := AnnualPerEmployeeB(y);

  var rate: Opt<Rat> := if ft > 0 then Some(Rat(om, ft)) else None;
  var aApp := ft > 0 && OfferBelowThreshold(om, ft);
  var bApp := !aApp && ptc > 0;

  var aCount := if ft > 30 then ft - 30 else 0;
  var aExp := if aApp then aCount * aAnnual else 0;
  var bExp := ptc * bAnnual;

  var ctrl := if aApp then "a" else if ptc > 0 then "b" else "none";
  var ctrlExp := if ctrl == "a" then aExp else if ctrl == "b" then bExp else 0;

  o := Output(
    validYear,
    rate,
    Val(Rat(95, 100)),
    Some(aApp),
    Some(bApp),
    Some(ctrl),
    Some(aExp),
    Some(bExp),
    Val(ctrlExp),
    Some(Rat(aAnnual, 12)),
    Some(Rat(bAnnual, 12)),
    None
  );
}

method TwinComputeFull(
  taxYear: Opt<string>,
  fulltimeCount: Opt<int>,
  offeredMecCount: Opt<int>,
  ptcEmployeeCount: Opt<int>
) returns (o: Output)
{
  o := TwinCompute(taxYear, fulltimeCount, offeredMecCount, ptcEmployeeCount);
}

lemma Witness2027RatesHigherThan2026()
  ensures AnnualPerEmployeeA("2027") == 3780 && AnnualPerEmployeeB("2027") == 5670
  ensures AnnualPerEmployeeA("2026") == 3340 && AnnualPerEmployeeB("2026") == 5010
  ensures AnnualPerEmployeeA("2027") > AnnualPerEmployeeA("2026")
{
  reveal AnnualPerEmployeeA();
  reveal AnnualPerEmployeeB();
}

lemma WitnessOfferThresholdBoundary95()
  ensures !OfferBelowThreshold(190, 200)
  ensures OfferBelowThreshold(189, 200)
{
  reveal OfferBelowThreshold();
}

method AssertSpec()
{
  var o2027 := TwinCompute(Some("2027"), Some(200), Some(150), Some(5));
  assert o2027.error.None?;
  assert o2027.offer_rate_threshold == Val(Rat(95, 100));
  assert o2027.controlling_exposure_annual.Val?;
  assert o2027.a_exposure_annual.val >= 0 && o2027.b_exposure_annual.val >= 0;
  assert o2027.a_monthly_per_employee.val.den == 12 && o2027.b_monthly_per_employee.val.den == 12;

  var o30 := TwinCompute(Some("2027"), Some(30), Some(0), Some(0));
  assert o30.error.None?;
  assert o30.a_exposure_annual.val == 0;

  var oRef := TwinCompute(Some("2028"), Some(200), Some(150), Some(5));
  assert oRef.error == Some("unsupported_or_missing_tax_year");
  assert oRef.offer_rate_threshold.Absent?;
  assert oRef.controlling_exposure_annual.Absent?;

  var oMiss := TwinCompute(Some("2026"), Some(200), None, None);
  assert oMiss.error == Some("missing_required_count_parameter");
  assert oMiss.tax_year == Some("2026");
  assert oMiss.offer_rate_threshold.Absent?;
}
