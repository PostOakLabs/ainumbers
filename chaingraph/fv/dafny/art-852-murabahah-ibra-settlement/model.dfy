// Model of a deferred-price sale settlement calculator with a fixed mark-up:
// validates the policy parameters (allowed keys, pinned authority, safe integer
// bounds, cross-field ranges, variable-rate periods, early-settlement charges,
// non-delivery inputs and conventional loan inputs), runs a pre-pass refusal
// for non-finite numbers, unsafe integers, bigints and excessive depth/size,
// builds the month-by-month cost-of-purchase and deferred-profit schedule with
// half-even rounding, and computes early settlement, non-delivery settlement
// and a conventional-loan comparison, plus refusal codes, errors and warnings.

datatype NumIn = NNaN | NPosInf | NNegInf | NFin(n: int, d: int)

datatype JVal = JMiss | JNull | JBool(b: bool) | JNum(n: NumIn) | JStr(s: string) | JArr(items: seq<JVal>) | JObj(plain: bool, keys: seq<string>, vals: seq<JVal>) | JBig | JOther

datatype OptInt = NoI | SomeI(n: int)
datatype OptStr = NoS | SomeS(s: string)
datatype OptEpr = NoE | SomeE(e: EprP)

datatype EprP = EprP(fromM: int, bp: int, ins: int)
datatype ChargeC = ChargeC(cost_type: string, amount_minor: int)
datatype HrRes = HrOk(n: int) | HrBad(msg: string, n: int)
datatype IFRes = IFRes(val: OptInt, errs: seq<string>)
datatype EprSt = EprSt(valid: seq<EprP>, prev: int, errs: seq<string>)
datatype ChgWalkSt = ChgWalkSt(valid: seq<ChargeC>, errs: seq<string>)
datatype ChgRes = ChgRes(valid: seq<ChargeC>, rcc: seq<string>, errs: seq<string>)
datatype SchedRes = SchedRes(rows: seq<RowOut>, failM: OptInt)

datatype RowOut = RowOut(
  month: int,
  instalment_minor: int,
  profit_minor: int,
  cop_payment_minor: int,
  outstanding_cop_minor: int,
  outstanding_selling_price_minor: int,
  deferred_profit_minor: int,
  epr_instalment_minor: OptInt,
  epr_rate_bp: OptInt,
  epr_profit_minor: OptInt,
  period_ibra_minor: OptInt
)

datatype SettleOut = SettleOut(
  settlement_month: int,
  outstanding_selling_price_minor: int,
  outstanding_cop_minor: int,
  deferred_profit_minor: int,
  ibra_minor: int,
  permitted_charges_minor: int,
  charges_applied: seq<ChargeC>,
  instalment_due_minor: int,
  late_payment_minor: int,
  settlement_amount_minor: int,
  epr_ibra_total_minor: OptInt
)

datatype NdOut = NdOut(
  first_sign_month: int,
  undisbursed_principal_minor: int,
  profit_accrued_to_first_sign_minor: int,
  profit_waived_minor: int,
  ibra_on_undisbursed_minor: int,
  ibra_on_deferred_profit_minor: int,
  ibra_total_minor: int,
  settlement_amount_minor: int
)

datatype ConvOut = ConvOut(
  principal_minor: int,
  annual_rate_bp: int,
  first_period_interest_minor: int,
  tawidh_minor: int,
  gharamah_minor: int,
  late_payment_accrues_interest: bool,
  cash_flows_equal_note: string
)

datatype OptSettle = NoSettle | SomeSettle(s: SettleOut)
datatype OptNd = NoNd | SomeNd(s: NdOut)
datatype OptConv = NoConv | SomeConv(s: ConvOut)

datatype Out = Out(
  valid_input: bool,
  domain_errors: seq<string>,
  refusal_code: OptStr,
  not_a_shariah_ruling: bool,
  authority: OptStr,
  authority_profile: OptStr,
  cost_of_purchase_minor: OptInt,
  contracted_rate_bp: OptInt,
  tenor_months: OptInt,
  instalment_minor: OptInt,
  selling_price_minor: OptInt,
  selling_price_stated_minor: OptInt,
  selling_price_residual_minor: OptInt,
  markup_minor: OptInt,
  profit_rounding: string,
  schedule: seq<RowOut>,
  settlement: OptSettle,
  non_delivery: OptNd,
  conventional_comparison: OptConv,
  refused_cost_types: seq<string>,
  variable_rate_applied: bool,
  warnings: seq<string>
)

datatype VState = VState(
  errs: seq<string>,
  cop: OptInt, cpr: OptInt, tenor: OptInt, inst: OptInt, sp: OptInt, stated: OptInt,
  settle: OptInt, due: OptInt, late: OptInt,
  eprs: seq<EprP>,
  charges: seq<ChargeC>, rcc: seq<string>,
  ndP: bool, ndUnd: OptInt, ndFirst: OptInt,
  cvP: bool, cvPrin: OptInt, cvRate: OptInt, cvTaw: OptInt, cvGhar: OptInt
)

function {:opaque} IntToStr(n: int): string
  decreases if n >= 0 then n else 0
{
  if n < 0 then ""
  else if n < 10 then [('0' as int + n) as char]
  else IntToStr(n / 10) + [('0' as int + (n % 10)) as char]
}

function {:opaque} BeforeColon(s: string): string
  decreases |s|
{
  if |s| == 0 then ""
  else if s[0] == ':' then ""
  else [s[0]] + BeforeColon(s[1..])
}

function {:opaque} StrLess(a: string, b: string): bool
  decreases |a| + |b|
{
  if |a| == 0 then |b| > 0
  else if |b| == 0 then false
  else if a[0] != b[0] then (a[0] as int) < (b[0] as int)
  else StrLess(a[1..], b[1..])
}

function {:opaque} InsSorted(k: string, ks: seq<string>): seq<string>
  decreases |ks|
{
  if |ks| == 0 then [k]
  else if StrLess(k, ks[0]) then [k] + ks
  else [ks[0]] + InsSorted(k, ks[1..])
}

function {:opaque} SortStrs(ks: seq<string>): seq<string>
  decreases |ks|
{
  if |ks| == 0 then [] else InsSorted(ks[0], SortStrs(ks[1..]))
}

function {:opaque} FieldIn(keys: seq<string>, vals: seq<JVal>, k: string): JVal
  decreases |keys|
{
  if |keys| == 0 || |vals| == 0 then JMiss
  else if keys[0] == k then vals[0]
  else FieldIn(keys[1..], vals[1..], k)
}

function {:opaque} Field(jv: JVal, k: string): JVal
{
  match jv
  case JObj(plain, keys, vals) => FieldIn(keys, vals, k)
  case _ => JMiss
}

function {:opaque} HasOwnK(jv: JVal, k: string): bool
{
  match jv
  case JObj(plain, keys, vals) => k in keys
  case _ => false
}

function {:opaque} StrFieldOf(jv: JVal, k: string): OptStr
{
  match Field(jv, k)
  case JStr(s) => SomeS(s)
  case _ => NoS
}

function IntVal(v: JVal): OptInt
{
  match v
  case JNum(NFin(n, d)) =>
    if d > 0 && n % d == 0 && -9007199254740991 * d <= n <= 9007199254740991 * d then SomeI(n / d) else NoI
  case _ => NoI
}

function IntOr(j: OptInt): int { match j case SomeI(n) => n case NoI => 0 }

function IntFieldValOf(v: JVal, hasMin: bool, lo: int, hasMax: bool, hi: int): OptInt
{
  match IntVal(v)
  case NoI => NoI
  case SomeI(n) => if (hasMin && n < lo) || (hasMax && n > hi) then NoI else SomeI(n)
}

function FieldVal(jv: JVal, k: string, hasMin: bool, lo: int, hasMax: bool, hi: int): OptInt
{
  IntFieldValOf(Field(jv, k), hasMin, lo, hasMax, hi)
}

function IntField(v: JVal, lbl: string, hasMin: bool, lo: int, hasMax: bool, hi: int): IFRes
{
  if v.JMiss? then IFRes(NoI, ["REFUSED_FIELD_MISSING: " + lbl + " is required"])
  else
    var val := IntFieldValOf(v, hasMin, lo, hasMax, hi);
    match IntVal(v)
    case NoI => IFRes(val, ["REFUSED_FIELD_TYPE: " + lbl + " must be a safe integer"])
    case SomeI(n) =>
      if hasMin && n < lo then IFRes(val, ["REFUSED_FIELD_RANGE: " + lbl + " is below its bound"])
      else if hasMax && n > hi then IFRes(val, ["REFUSED_FIELD_RANGE: " + lbl + " is above its bound"])
      else IFRes(val, [])
}

function OptIntField(v: JVal, lbl: string, hasMin: bool, lo: int, hasMax: bool, hi: int): IFRes
{
  if v.JMiss? then IFRes(NoI, []) else IntField(v, lbl, hasMin, lo, hasMax, hi)
}

function {:opaque} UnknownKeysRec(ks: seq<string>, allowed: seq<string>, lbl: string): seq<string>
  decreases |ks|
{
  if |ks| == 0 then []
  else (if ks[0] in allowed then [] else ["REFUSED_FIELD_NOT_ALLOWED: " + lbl + "." + ks[0]]) + UnknownKeysRec(ks[1..], allowed, lbl)
}

function {:opaque} UnknownErrs(jv: JVal, allowed: seq<string>, lbl: string): seq<string>
{
  match jv
  case JObj(plain, keys, vals) => UnknownKeysRec(keys, allowed, lbl)
  case _ => []
}

function {:opaque} AuthErrs(jv: JVal): seq<string>
{
  if !HasOwnK(jv, "authority") then ["REFUSED_AUTHORITY_NOT_PINNED: authority must name a supported profile"]
  else (match StrFieldOf(jv, "authority")
    case NoS => ["REFUSED_AUTHORITY_NOT_PINNED: authority must name a supported profile"]
    case SomeS(s) => if s != "bnm" then ["REFUSED_AUTHORITY_NOT_PINNED: authority \"" + s + "\" is not supported; supported: bnm"] else [])
}

function AllowedTop(): seq<string>
{
  ["authority", "cost_of_purchase_minor", "cpr_bp", "tenor_months", "instalment_minor", "selling_price_minor", "selling_price_stated_minor", "epr_periods", "settlement_month", "instalment_due_minor", "early_settlement_charges", "late_payment_minor", "non_delivery", "conventional_loan"]
}

function AllowedEpr(): seq<string> { ["from_month", "epr_bp", "instalment_minor"] }
function AllowedChg(): seq<string> { ["cost_type", "amount_minor"] }
function AllowedNd(): seq<string> { ["undisbursed_principal_minor", "first_sign_month"] }
function AllowedCv(): seq<string> { ["principal_minor", "annual_rate_bp", "tawidh_minor", "gharamah_minor"] }

function {:opaque} IsUnsafeIntNum(nm: NumIn): bool
{
  match nm
  case NFin(n, d) => d > 0 && n % d == 0 && (n > 9007199254740991 * d || n < -9007199254740991 * d)
  case _ => false
}

function {:opaque} HW(v: JVal, path: string, depth: int, n: int, fuel: nat): HrRes
  decreases fuel, 0
{
  if fuel == 0 then HrOk(n)
  else if depth > 504 then HrBad("REFUSED_INPUT_HASH_LIMIT: " + path + ": too_deep", n)
  else
    var n1 := n + 1;
    if n1 > 199000 then HrBad("REFUSED_INPUT_HASH_LIMIT: " + path + ": too_many_values", n1)
    else match v
      case JNum(nm) =>
        if !nm.NFin? then HrBad("REFUSED_INPUT_UNSAFE_NUMBER: " + path + ": non_finite", n1)
        else if IsUnsafeIntNum(nm) then HrBad("REFUSED_INPUT_UNSAFE_NUMBER: " + path + ": unsafe_integer", n1)
        else HrOk(n1)
      case JBig => HrBad("REFUSED_INPUT_UNSAFE_NUMBER: " + path + ": bigint", n1)
      case JArr(items) => HAFrom(items, path, 0, depth + 1, n1, fuel - 1)
      case JObj(plain, keys, vals) => HKFrom(SortStrs(keys), v, path, depth + 1, n1, fuel - 1)
      case _ => HrOk(n1)
}

function {:opaque} HAFrom(items: seq<JVal>, path: string, i0: int, depth: int, n: int, fuel: nat): HrRes
  decreases fuel, |items|
{
  if fuel == 0 || |items| == 0 then HrOk(n)
  else
    var h := HW(items[0], path + "[" + IntToStr(i0) + "]", depth, n, fuel - 1);
    match h
    case HrBad(m2, n2) => h
    case HrOk(nn) => HAFrom(items[1..], path, i0 + 1, depth, nn, fuel)
}

function {:opaque} HKFrom(sks: seq<string>, v: JVal, path: string, depth: int, n: int, fuel: nat): HrRes
  decreases fuel, |sks|
{
  if fuel == 0 || |sks| == 0 then HrOk(n)
  else
    var h := HW(Field(v, sks[0]), path + "." + sks[0], depth, n, fuel - 1);
    match h
    case HrBad(m2, n2) => h
    case HrOk(nn) => HKFrom(sks[1..], v, path, depth, nn, fuel)
}

function {:opaque} EprWalk(items: seq<JVal>, idx: int, prev: int, tenorMax: int, valid: seq<EprP>, errs: seq<string>): EprSt
  decreases |items| - idx
{
  if idx < 0 || idx >= |items| then EprSt(valid, prev, errs)
  else
    var r := items[idx];
    var labelP := "epr_periods[" + IntToStr(idx) + "]";
    if !(r.JObj? && r.plain) then
      EprWalk(items, idx + 1, prev, tenorMax, valid, errs + ["REFUSED_EPR_PERIOD_INVALID: " + labelP + " must be an object"])
    else
      var e1 := errs + UnknownErrs(r, AllowedEpr(), labelP);
      var fr := IntField(Field(r, "from_month"), labelP + ".from_month", true, 1, true, tenorMax);
      var br := IntField(Field(r, "epr_bp"), labelP + ".epr_bp", true, 0, true, 100000);
      var ir := IntField(Field(r, "instalment_minor"), labelP + ".instalment_minor", true, 1, false, 0);
      var e2 := e1 + fr.errs + br.errs + ir.errs;
      var e3 := if fr.val.SomeI? && idx == 0 && fr.val.n != 1 then e2 + ["REFUSED_EPR_PERIOD_INVALID: the first epr_period starts at month 1"] else e2;
      var e4 := if fr.val.SomeI? && fr.val.n <= prev then e3 + ["REFUSED_EPR_PERIOD_INVALID: epr_periods from_month values must strictly increase"] else e3;
      var prev2 := if fr.val.SomeI? then fr.val.n else prev;
      var valid2 := if fr.val.SomeI? && br.val.SomeI? && ir.val.SomeI? then valid + [EprP(fr.val.n, br.val.n, ir.val.n)] else valid;
      EprWalk(items, idx + 1, prev2, tenorMax, valid2, e4)
}

function {:opaque} EprValidate(pp: JVal, tenorMax: int): EprSt
{
  if !HasOwnK(pp, "epr_periods") then EprSt([], 0, [])
  else (match Field(pp, "epr_periods")
    case JArr(items) =>
      if |items| < 1 || |items| > 24 then EprSt([], 0, ["REFUSED_EPR_PERIOD_INVALID: epr_periods must be an array of 1 to 24 periods"])
      else EprWalk(items, 0, 0, tenorMax, [], [])
    case _ => EprSt([], 0, ["REFUSED_EPR_PERIOD_INVALID: epr_periods must be an array of 1 to 24 periods"]))
}

function {:opaque} ExpRcc(items: seq<JVal>): seq<string>
  decreases |items|
{
  if |items| == 0 then []
  else
    var r := items[0];
    var here := if !(r.JObj? && r.plain) then [] else (match Field(r, "cost_type") case JStr(ct) => if ct == "lost_profit" then ["CHARGE_LOST_PROFIT_REFUSED"] else if ct == "marketing" then ["CHARGE_MARKETING_REFUSED"] else [] case _ => []);
    here + ExpRcc(items[1..])
}

function {:opaque} ChgRawItems(pp: JVal): seq<JVal>
{
  if !HasOwnK(pp, "early_settlement_charges") then []
  else (match Field(pp, "early_settlement_charges") case JArr(items) => if |items| <= 16 then items else [] case _ => [])
}

function {:opaque} ChgWalk(items: seq<JVal>, idx: int, valid: seq<ChargeC>, errs: seq<string>): ChgWalkSt
  decreases |items| - idx
{
  if idx < 0 || idx >= |items| then ChgWalkSt(valid, errs)
  else
    var r := items[idx];
    var labelP := "early_settlement_charges[" + IntToStr(idx) + "]";
    if !(r.JObj? && r.plain) then
      ChgWalk(items, idx + 1, valid, errs + ["REFUSED_CHARGE_LIST_INVALID: " + labelP + " must be an object"])
    else
      var e1 := errs + UnknownErrs(r, AllowedChg(), labelP);
      match Field(r, "cost_type")
      case JStr(ct) =>
        if ct == "lost_profit" then
          ChgWalk(items, idx + 1, valid, e1 + ["REFUSED_CHARGE_LOST_PROFIT: lost_profit is not a recoverable cost type"])
        else if ct == "marketing" then
          ChgWalk(items, idx + 1, valid, e1 + ["REFUSED_CHARGE_MARKETING: marketing is not a recoverable cost type"])
        else if ct != "unrecovered_discount" && ct != "unrecovered_initial_cost" then
          ChgWalk(items, idx + 1, valid, e1 + ["REFUSED_CHARGE_TYPE: cost_type \"" + ct + "\" is not in the allowed set"])
        else
          var ar := IntField(Field(r, "amount_minor"), labelP + ".amount_minor", true, 0, false, 0);
          var valid2 := if ar.val.SomeI? then valid + [ChargeC(ct, ar.val.n)] else valid;
          ChgWalk(items, idx + 1, valid2, e1 + ar.errs)
      case _ =>
        ChgWalk(items, idx + 1, valid, e1 + ["REFUSED_CHARGE_TYPE: cost_type must be a string"])
}

function {:opaque} ChgValidate(pp: JVal): ChgRes
{
  if !HasOwnK(pp, "early_settlement_charges") then ChgRes([], ExpRcc(ChgRawItems(pp)), [])
  else (match Field(pp, "early_settlement_charges")
    case JArr(items) =>
      if |items| > 16 then ChgRes([], ExpRcc(ChgRawItems(pp)), ["REFUSED_CHARGE_LIST_INVALID: early_settlement_charges must be an array of at most 16 items"])
      else
        var w := ChgWalk(items, 0, [], []);
        ChgRes(w.valid, ExpRcc(ChgRawItems(pp)), w.errs)
    case _ => ChgRes([], ExpRcc(ChgRawItems(pp)), ["REFUSED_CHARGE_LIST_INVALID: early_settlement_charges must be an array of at most 16 items"]))
}

function {:opaque} Validate(pp: JVal): VState
{
  var eTop := UnknownErrs(pp, AllowedTop(), "policy_parameters");
  var eAuth := AuthErrs(pp);
  var copR := IntField(Field(pp, "cost_of_purchase_minor"), "cost_of_purchase_minor", true, 1, false, 0);
  var cprR := IntField(Field(pp, "cpr_bp"), "cpr_bp", true, 0, true, 100000);
  var tenR := IntField(Field(pp, "tenor_months"), "tenor_months", true, 1, true, 360);
  var instR := IntField(Field(pp, "instalment_minor"), "instalment_minor", true, 1, false, 0);
  var spR := IntField(Field(pp, "selling_price_minor"), "selling_price_minor", true, 0, false, 0);
  var stR := OptIntField(Field(pp, "selling_price_stated_minor"), "selling_price_stated_minor", true, 0, false, 0);
  var tenorMax := if tenR.val.SomeI? then tenR.val.n else 360;
  var eCross1 := if copR.val.SomeI? && spR.val.SomeI? && spR.val.n < copR.val.n then ["REFUSED_FIELD_RANGE: selling_price_minor must not be below cost_of_purchase_minor"] else [];
  var eCross2 := if stR.val.SomeI? && spR.val.SomeI? && stR.val.n < spR.val.n then ["REFUSED_FIELD_RANGE: selling_price_stated_minor must not be below selling_price_minor"] else [];
  var epr := EprValidate(pp, tenorMax);
  var setR := OptIntField(Field(pp, "settlement_month"), "settlement_month", true, 1, true, tenorMax);
  var dueR := OptIntField(Field(pp, "instalment_due_minor"), "instalment_due_minor", true, 0, false, 0);
  var lateR := OptIntField(Field(pp, "late_payment_minor"), "late_payment_minor", true, 0, false, 0);
  var chg := ChgValidate(pp);
  var ndRaw := Field(pp, "non_delivery");
  var ndP := HasOwnK(pp, "non_delivery") && ndRaw.JObj? && ndRaw.plain;
  var ndUn := if ndP then IntField(Field(ndRaw, "undisbursed_principal_minor"), "non_delivery.undisbursed_principal_minor", true, 0, false, 0) else IFRes(NoI, []);
  var ndFi := if ndP then IntField(Field(ndRaw, "first_sign_month"), "non_delivery.first_sign_month", true, 1, true, tenorMax) else IFRes(NoI, []);
  var eNd0 := if HasOwnK(pp, "non_delivery") && !ndP then ["REFUSED_NON_DELIVERY_INVALID: non_delivery must be an object"] else [];
  var eNd1 := if ndP then UnknownErrs(ndRaw, AllowedNd(), "non_delivery") else [];
  var eNd2 := if ndP && ndUn.val.SomeI? && copR.val.SomeI? && ndUn.val.n > copR.val.n then ["REFUSED_NON_DELIVERY_INVALID: undisbursed_principal_minor exceeds cost_of_purchase_minor"] else [];
  var cvRaw := Field(pp, "conventional_loan");
  var cvP := HasOwnK(pp, "conventional_loan") && cvRaw.JObj? && cvRaw.plain;
  var cvPr := if cvP then IntField(Field(cvRaw, "principal_minor"), "conventional_loan.principal_minor", true, 1, false, 0) else IFRes(NoI, []);
  var cvRa := if cvP then IntField(Field(cvRaw, "annual_rate_bp"), "conventional_loan.annual_rate_bp", true, 0, true, 100000) else IFRes(NoI, []);
  var cvTa := if cvP then IntField(Field(cvRaw, "tawidh_minor"), "conventional_loan.tawidh_minor", true, 0, false, 0) else IFRes(NoI, []);
  var cvGh := if cvP then IntField(Field(cvRaw, "gharamah_minor"), "conventional_loan.gharamah_minor", true, 0, false, 0) else IFRes(NoI, []);
  var eCv0 := if HasOwnK(pp, "conventional_loan") && !cvP then ["REFUSED_CONVENTIONAL_INVALID: conventional_loan must be an object"] else [];
  var eCv1 := if cvP then UnknownErrs(cvRaw, AllowedCv(), "conventional_loan") else [];
  var eNdLate1 := if ndP && !setR.val.SomeI? then ["REFUSED_NON_DELIVERY_INVALID: non_delivery requires settlement_month"] else [];
  var eNdLate2 := if ndP && ndFi.val.SomeI? && setR.val.SomeI? && ndFi.val.n > setR.val.n then ["REFUSED_NON_DELIVERY_INVALID: first_sign_month must not be after settlement_month"] else [];
  var errs := eTop + eAuth + copR.errs + cprR.errs + tenR.errs + instR.errs + spR.errs + stR.errs + eCross1 + eCross2
    + epr.errs + setR.errs + dueR.errs + lateR.errs + chg.errs
    + eNd0 + eNd1 + ndUn.errs + ndFi.errs + eNd2
    + eCv0 + eCv1 + cvPr.errs + cvRa.errs + cvTa.errs + cvGh.errs
    + eNdLate1 + eNdLate2;
  VState(errs, copR.val, cprR.val, tenR.val, instR.val, spR.val, stR.val, setR.val, dueR.val, lateR.val, epr.valid, chg.valid, chg.rcc, ndP, ndUn.val, ndFi.val, cvP, cvPr.val, cvRa.val, cvTa.val, cvGh.val)
}

function {:opaque} HalfEven(num: int, den: int): int
{
  if den <= 0 then 0
  else
    var a := if num < 0 then -num else num;
    var q := a / den;
    var r := a % den;
    var q2 := if (2 * r > den || (2 * r == den && q % 2 == 1)) then q + 1 else q;
    if num < 0 then -q2 else q2
}

function {:opaque} PeriodIbraOf(copB: int, bp: int, profit: int): int
{
  var pi := profit - HalfEven(copB * bp, 120000);
  if pi < 0 then 0 else pi
}

function {:opaque} PeriodAtFrom(periods: seq<EprP>, idx: int, month: int): OptEpr
  decreases |periods| - idx
{
  if idx < 0 || idx >= |periods| then NoE
  else
    var tail := PeriodAtFrom(periods, idx + 1, month);
    if tail.NoE? then (if periods[idx].fromM <= month then SomeE(periods[idx]) else NoE) else tail
}

function {:opaque} PeriodAt(periods: seq<EprP>, month: int): OptEpr
{
  PeriodAtFrom(periods, 0, month)
}

function {:opaque} EprOne(r: JVal, k: int): OptEpr
{
  if !(r.JObj? && r.plain) then NoE
  else
    match FieldVal(r, "from_month", true, 1, true, 360)
    case SomeI(f) =>
      if f > k then NoE
      else (match FieldVal(r, "epr_bp", true, 0, true, 100000)
        case SomeI(b) => (match FieldVal(r, "instalment_minor", true, 1, false, 0) case SomeI(i) => SomeE(EprP(f, b, i)) case NoI => NoE)
        case NoI => NoE)
    case NoI => NoE
}

function {:opaque} EprPeriodScanIdx(items: seq<JVal>, idx: int, k: int): OptEpr
  decreases |items| - idx
{
  if idx < 0 || idx >= |items| then NoE
  else
    var tail := EprPeriodScanIdx(items, idx + 1, k);
    if tail.NoE? then EprOne(items[idx], k) else tail
}

function {:opaque} EprPeriodFor(pp: JVal, k: int): OptEpr
{
  match Field(pp, "epr_periods")
  case JArr(items) => if |items| <= 24 then EprPeriodScanIdx(items, 0, k) else NoE
  case _ => NoE
}

function {:opaque} MkRow(m: int, copB: int, cpr: int, inst: int, sp: int, per: OptEpr): RowOut
  ensures MkRow(m, copB, cpr, inst, sp, per).month == m
  ensures MkRow(m, copB, cpr, inst, sp, per).instalment_minor == inst
  ensures MkRow(m, copB, cpr, inst, sp, per).profit_minor == HalfEven(copB * cpr, 120000)
  ensures MkRow(m, copB, cpr, inst, sp, per).cop_payment_minor == inst - HalfEven(copB * cpr, 120000)
  ensures MkRow(m, copB, cpr, inst, sp, per).outstanding_cop_minor == copB - (inst - HalfEven(copB * cpr, 120000))
  ensures MkRow(m, copB, cpr, inst, sp, per).outstanding_selling_price_minor == sp - inst * m
  ensures MkRow(m, copB, cpr, inst, sp, per).deferred_profit_minor == (sp - inst * m) - (copB - (inst - HalfEven(copB * cpr, 120000)))
  ensures MkRow(m, copB, cpr, inst, sp, per).epr_instalment_minor == (match per case SomeE(p) => SomeI(p.ins) case NoE => NoI)
  ensures MkRow(m, copB, cpr, inst, sp, per).epr_rate_bp == (match per case SomeE(p) => SomeI(p.bp) case NoE => NoI)
  ensures MkRow(m, copB, cpr, inst, sp, per).epr_profit_minor == (match per case SomeE(p) => SomeI(HalfEven(copB * p.bp, 120000)) case NoE => NoI)
  ensures MkRow(m, copB, cpr, inst, sp, per).period_ibra_minor == (match per case SomeE(p) => SomeI(PeriodIbraOf(copB, p.bp, HalfEven(copB * cpr, 120000))) case NoE => NoI)
{
  var profit := HalfEven(copB * cpr, 120000);
  var copPay := inst - profit;
  var copAfter := copB - copPay;
  var osp := sp - inst * m;
  var defP := osp - copAfter;
  match per
  case NoE => RowOut(m, inst, profit, copPay, copAfter, osp, defP, NoI, NoI, NoI, NoI)
  case SomeE(p) =>
    var ep := HalfEven(copB * p.bp, 120000);
    RowOut(m, inst, profit, copPay, copAfter, osp, defP, SomeI(p.ins), SomeI(p.bp), SomeI(ep), SomeI(PeriodIbraOf(copB, p.bp, profit)))
}

function {:opaque} SchedRun(m0: int, cop0: int, cpr: int, inst: int, sp: int, tenor: int, periods: seq<EprP>): SchedRes
  ensures |SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows| == (if SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).failM.SomeI? then SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).failM.n - m0 else (if tenor > 0 then tenor else 0))
  ensures SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).failM.NoI? || (SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).failM.SomeI? && m0 <= SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).failM.n <= m0 + (if tenor > 0 then tenor else 0))
  decreases (if tenor > 0 then tenor else 0)
{
  if tenor <= 0 then SchedRes([], NoI)
  else
    var profit := HalfEven(cop0 * cpr, 120000);
    if inst < profit then SchedRes([], SomeI(m0))
    else
      var tail := SchedRun(m0 + 1, cop0 + profit - inst, cpr, inst, sp, tenor - 1, periods);
      var row1 := MkRow(m0, cop0, cpr, inst, sp, PeriodAt(periods, m0));
      SchedRes([row1] + tail.rows, tail.failM)
}

lemma {:opaque} SchedRowSpec(m0: int, cop0: int, cpr: int, inst: int, sp: int, tenor: int, periods: seq<EprP>, i: int)
  requires 0 <= i
  ensures 0 <= i < |SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows| ==> (SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i].month == m0 + i && SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i].instalment_minor == inst && SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i].profit_minor == HalfEven((if i == 0 then cop0 else SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i - 1].outstanding_cop_minor) * cpr, 120000) && SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i].cop_payment_minor == SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i].instalment_minor - SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i].profit_minor && SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i].outstanding_cop_minor == (if i == 0 then cop0 else SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i - 1].outstanding_cop_minor) - SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i].cop_payment_minor && SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i].outstanding_selling_price_minor == sp - inst * (m0 + i) && SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i].deferred_profit_minor == SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i].outstanding_selling_price_minor - SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i].outstanding_cop_minor && SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i].epr_instalment_minor == (match PeriodAt(periods, m0 + i) case SomeE(p) => SomeI(p.ins) case NoE => NoI) && SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i].epr_rate_bp == (match PeriodAt(periods, m0 + i) case SomeE(p) => SomeI(p.bp) case NoE => NoI) && SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i].epr_profit_minor == (match PeriodAt(periods, m0 + i) case SomeE(p) => SomeI(HalfEven((if i == 0 then cop0 else SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i - 1].outstanding_cop_minor) * p.bp, 120000)) case NoE => NoI) && SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i].period_ibra_minor == (match PeriodAt(periods, m0 + i) case SomeE(p) => SomeI(PeriodIbraOf((if i == 0 then cop0 else SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i - 1].outstanding_cop_minor), p.bp, SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i].profit_minor)) case NoE => NoI))
  decreases (if tenor > 0 then tenor else 0)
{
  reveal SchedRun;
  if 0 <= i < |SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows| {
    if i == 0 {
      assert SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[0] == MkRow(m0, cop0, cpr, inst, sp, PeriodAt(periods, m0));
    } else {
      SchedRowSpec(m0 + 1, cop0 + HalfEven(cop0 * cpr, 120000) - inst, cpr, inst, sp, tenor - 1, periods, i - 1);
      assert SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i] == SchedRun(m0 + 1, cop0 + HalfEven(cop0 * cpr, 120000) - inst, cpr, inst, sp, tenor - 1, periods).rows[i - 1];
      if i >= 2 {
        assert SchedRun(m0, cop0, cpr, inst, sp, tenor, periods).rows[i - 1] == SchedRun(m0 + 1, cop0 + HalfEven(cop0 * cpr, 120000) - inst, cpr, inst, sp, tenor - 1, periods).rows[i - 2];
      }
    }
  }
}

function {:opaque} RowAtSafe(rows: seq<RowOut>, m: int): RowOut
{
  if m < 1 || m > |rows| then MkRow(0, 0, 0, 0, 0, NoE) else rows[m - 1]
}

function DeferCap(d: int): int { if d < 0 then 0 else d }

function SumChargesIdx(cs: seq<ChargeC>, n: int): int
  decreases n
{
  if n <= 0 || n > |cs| then 0 else SumChargesIdx(cs, n - 1) + cs[n - 1].amount_minor
}

function {:opaque} SumCharges(cs: seq<ChargeC>): int
{
  SumChargesIdx(cs, |cs|)
}

function SumIbraIdx(rows: seq<RowOut>, n: int): int
  decreases n
{
  if n <= 0 || n > |rows| then 0
  else SumIbraIdx(rows, n - 1) + (match rows[n - 1].period_ibra_minor case SomeI(v) => v case NoI => 0)
}

function {:opaque} SumIbraPrefix(rows: seq<RowOut>, n: int): int
{
  SumIbraIdx(rows, n)
}

function {:opaque} ComputeErrs(v: VState, pp: JVal, sr: SchedRes): seq<string>
  ensures |ComputeErrs(v, pp, sr)| == 0 ==> |v.errs| == 0
  ensures |ComputeErrs(v, pp, sr)| == 0 ==> sr.failM.NoI?
{
  if |v.errs| > 0 then v.errs
  else if IntOr(FieldVal(pp, "instalment_minor", true, 1, false, 0)) * IntOr(FieldVal(pp, "tenor_months", true, 1, true, 360)) > IntOr(FieldVal(pp, "selling_price_minor", true, 0, false, 0)) then ["REFUSED_INSTALMENTS_EXCEED_SELLING_PRICE: instalment_minor times tenor_months exceeds selling_price_minor"]
  else if sr.failM.SomeI? then ["REFUSED_INSTALMENT_BELOW_PROFIT: instalment_minor does not cover the profit accruing in month " + IntToStr(IntOr(sr.failM))]
  else
    var perm := SumCharges(ChgValidate(pp).valid);
    var rows := sr.rows;
    if FieldVal(pp, "settlement_month", true, 1, true, 360).SomeI? && perm > DeferCap(RowAtSafe(rows, IntOr(FieldVal(pp, "settlement_month", true, 1, true, 360))).deferred_profit_minor) then
      ["REFUSED_CHARGES_EXCEED_DEFERRED_PROFIT: permitted recovery costs exceed the deferred profit at the settlement point"]
    else if v.ndP && v.ndUnd.SomeI? && perm > DeferCap(RowAtSafe(rows, IntOr(FieldVal(pp, "settlement_month", true, 1, true, 360))).deferred_profit_minor) + IntOr(v.ndUnd) then
      ["REFUSED_CHARGES_EXCEED_DEFERRED_PROFIT: permitted recovery costs exceed the rebate available on settlement"]
    else []
}

function {:opaque} ExpEprFlags(rows: seq<RowOut>): seq<string>
  decreases |rows|
{
  if |rows| == 0 then []
  else
    var r := rows[0];
    var here := (match r.epr_profit_minor case SomeI(pr) => (if pr > r.profit_minor then ["EPR_NOT_BELOW_CPR_NO_IBRA"] else []) case NoI => []);
    here + ExpEprFlags(rows[1..])
}

function {:opaque} AnyAuthPrefix(errs: seq<string>): bool
  decreases |errs|
{
  if |errs| == 0 then false
  else (|errs[0]| >= 28 && errs[0][..28] == "REFUSED_AUTHORITY_NOT_PINNED") || AnyAuthPrefix(errs[1..])
}

method TwinCompute(pp: JVal) returns (o: Out)
  ensures o.valid_input == (|o.domain_errors| == 0)
  ensures o.domain_errors == (if !(pp.JObj? && pp.plain) then ["REFUSED_INPUT_WRONG_TYPE: policy_parameters must be an object"] else (match HW(pp, "pp", 1, 0, 2000) case HrBad(m, n2) => [m] case HrOk(n1) => ComputeErrs(Validate(pp), pp, SchedRun(1, IntOr(FieldVal(pp, "cost_of_purchase_minor", true, 1, false, 0)), IntOr(FieldVal(pp, "cpr_bp", true, 0, true, 100000)), IntOr(FieldVal(pp, "instalment_minor", true, 1, false, 0)), IntOr(FieldVal(pp, "selling_price_minor", true, 0, false, 0)), IntOr(FieldVal(pp, "tenor_months", true, 1, true, 360)), Validate(pp).eprs))))
  ensures o.refusal_code == (if |o.domain_errors| == 0 then NoS else SomeS(BeforeColon(o.domain_errors[0])))
  ensures o.not_a_shariah_ruling == true
  ensures o.authority == (if o.valid_input then SomeS("bnm") else NoS)
  ensures o.authority_profile == (if o.valid_input then SomeS("bnm") else NoS)
  ensures o.cost_of_purchase_minor == (if o.valid_input then FieldVal(pp, "cost_of_purchase_minor", true, 1, false, 0) else NoI)
  ensures o.contracted_rate_bp == (if o.valid_input then FieldVal(pp, "cpr_bp", true, 0, true, 100000) else NoI)
  ensures o.tenor_months == (if o.valid_input then FieldVal(pp, "tenor_months", true, 1, true, 360) else NoI)
  ensures o.instalment_minor == (if o.valid_input then FieldVal(pp, "instalment_minor", true, 1, false, 0) else NoI)
  ensures o.selling_price_minor == (if o.valid_input then FieldVal(pp, "selling_price_minor", true, 0, false, 0) else NoI)
  ensures o.selling_price_stated_minor == (if o.valid_input then (match FieldVal(pp, "selling_price_stated_minor", true, 0, false, 0) case SomeI(x) => SomeI(x) case NoI => FieldVal(pp, "selling_price_minor", true, 0, false, 0)) else NoI)
  ensures o.selling_price_residual_minor == (if o.valid_input then SomeI(IntOr(o.selling_price_stated_minor) - IntOr(o.selling_price_minor)) else NoI)
  ensures o.markup_minor == (if o.valid_input then SomeI(IntOr(o.selling_price_minor) - IntOr(o.cost_of_purchase_minor)) else NoI)
  ensures o.profit_rounding == "half-even"
  ensures |o.schedule| == (if o.valid_input then IntOr(o.tenor_months) else 0)
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].month == 1 + i
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].instalment_minor == IntOr(o.instalment_minor)
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].profit_minor == HalfEven((if i == 0 then IntOr(o.cost_of_purchase_minor) else o.schedule[i - 1].outstanding_cop_minor) * IntOr(o.contracted_rate_bp), 120000)
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].cop_payment_minor == o.schedule[i].instalment_minor - o.schedule[i].profit_minor
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].outstanding_cop_minor == (if i == 0 then IntOr(o.cost_of_purchase_minor) else o.schedule[i - 1].outstanding_cop_minor) - o.schedule[i].cop_payment_minor
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].outstanding_selling_price_minor == IntOr(o.selling_price_minor) - IntOr(o.instalment_minor) * (1 + i)
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].deferred_profit_minor == o.schedule[i].outstanding_selling_price_minor - o.schedule[i].outstanding_cop_minor
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].epr_instalment_minor == (match PeriodAt(Validate(pp).eprs, 1 + i) case SomeE(p) => SomeI(p.ins) case NoE => NoI)
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].epr_rate_bp == (match PeriodAt(Validate(pp).eprs, 1 + i) case SomeE(p) => SomeI(p.bp) case NoE => NoI)
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].epr_profit_minor == (match PeriodAt(Validate(pp).eprs, 1 + i) case SomeE(p) => SomeI(HalfEven((if i == 0 then IntOr(o.cost_of_purchase_minor) else o.schedule[i - 1].outstanding_cop_minor) * p.bp, 120000)) case NoE => NoI)
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].period_ibra_minor == (match PeriodAt(Validate(pp).eprs, 1 + i) case SomeE(p) => SomeI(PeriodIbraOf((if i == 0 then IntOr(o.cost_of_purchase_minor) else o.schedule[i - 1].outstanding_cop_minor), p.bp, o.schedule[i].profit_minor)) case NoE => NoI)
  ensures o.variable_rate_applied == (|o.schedule| > 0 && o.schedule[0].epr_rate_bp.SomeI?)
  ensures o.settlement.SomeSettle? == (o.valid_input && FieldVal(pp, "settlement_month", true, 1, true, 360).SomeI?)
  ensures (match o.settlement case SomeSettle(st) => st.settlement_month == IntOr(FieldVal(pp, "settlement_month", true, 1, true, 360)) case NoSettle => true)
  ensures (match o.settlement case SomeSettle(st) => st.outstanding_selling_price_minor == RowAtSafe(o.schedule, st.settlement_month).outstanding_selling_price_minor && st.outstanding_cop_minor == RowAtSafe(o.schedule, st.settlement_month).outstanding_cop_minor case NoSettle => true)
  ensures (match o.settlement case SomeSettle(st) => st.deferred_profit_minor == RowAtSafe(o.schedule, st.settlement_month).deferred_profit_minor && st.permitted_charges_minor == SumCharges(ChgValidate(pp).valid) case NoSettle => true)
  ensures (match o.settlement case SomeSettle(st) => st.ibra_minor == st.deferred_profit_minor - st.permitted_charges_minor && st.instalment_due_minor == IntOr(FieldVal(pp, "instalment_due_minor", true, 0, false, 0)) && st.late_payment_minor == IntOr(FieldVal(pp, "late_payment_minor", true, 0, false, 0)) && st.settlement_amount_minor == st.outstanding_selling_price_minor + st.instalment_due_minor + st.late_payment_minor - st.ibra_minor case NoSettle => true)
  ensures (match o.settlement case SomeSettle(st) => st.charges_applied == ChgValidate(pp).valid && st.epr_ibra_total_minor == (if o.variable_rate_applied then SomeI(SumIbraPrefix(o.schedule, st.settlement_month)) else NoI) case NoSettle => true)
  ensures o.non_delivery.SomeNd? == (o.valid_input && HasOwnK(pp, "non_delivery") && Field(pp, "non_delivery").JObj? && Field(pp, "non_delivery").plain)
  ensures (match o.non_delivery case SomeNd(nd) => nd.first_sign_month == IntOr(FieldVal(Field(pp, "non_delivery"), "first_sign_month", true, 1, true, 360)) && nd.undisbursed_principal_minor == IntOr(FieldVal(Field(pp, "non_delivery"), "undisbursed_principal_minor", true, 0, false, 0)) case NoNd => true)
  ensures (match o.non_delivery case SomeNd(nd) => nd.profit_accrued_to_first_sign_minor == IntOr(o.selling_price_minor) - IntOr(o.cost_of_purchase_minor) - RowAtSafe(o.schedule, nd.first_sign_month).deferred_profit_minor case NoNd => true)
  ensures (match o.non_delivery case SomeNd(nd) => nd.profit_waived_minor == RowAtSafe(o.schedule, nd.first_sign_month).deferred_profit_minor - RowAtSafe(o.schedule, IntOr(FieldVal(pp, "settlement_month", true, 1, true, 360))).deferred_profit_minor case NoNd => true)
  ensures (match o.non_delivery case SomeNd(nd) => nd.ibra_on_undisbursed_minor == nd.undisbursed_principal_minor && nd.ibra_on_deferred_profit_minor == RowAtSafe(o.schedule, IntOr(FieldVal(pp, "settlement_month", true, 1, true, 360))).deferred_profit_minor case NoNd => true)
  ensures (match o.non_delivery case SomeNd(nd) => nd.ibra_total_minor == nd.ibra_on_deferred_profit_minor + nd.undisbursed_principal_minor - SumCharges(ChgValidate(pp).valid) && nd.settlement_amount_minor == RowAtSafe(o.schedule, IntOr(FieldVal(pp, "settlement_month", true, 1, true, 360))).outstanding_selling_price_minor + IntOr(FieldVal(pp, "instalment_due_minor", true, 0, false, 0)) + IntOr(FieldVal(pp, "late_payment_minor", true, 0, false, 0)) - nd.ibra_total_minor case NoNd => true)
  ensures o.conventional_comparison.SomeConv? == (o.valid_input && HasOwnK(pp, "conventional_loan") && Field(pp, "conventional_loan").JObj? && Field(pp, "conventional_loan").plain)
  ensures (match o.conventional_comparison case SomeConv(cv) => cv.principal_minor == IntOr(FieldVal(Field(pp, "conventional_loan"), "principal_minor", true, 1, false, 0)) && cv.annual_rate_bp == IntOr(FieldVal(Field(pp, "conventional_loan"), "annual_rate_bp", true, 0, true, 100000)) && cv.first_period_interest_minor == HalfEven(cv.principal_minor * cv.annual_rate_bp, 120000) && cv.tawidh_minor == IntOr(FieldVal(Field(pp, "conventional_loan"), "tawidh_minor", true, 0, false, 0)) && cv.gharamah_minor == IntOr(FieldVal(Field(pp, "conventional_loan"), "gharamah_minor", true, 0, false, 0)) case NoConv => true)
  ensures (match o.conventional_comparison case SomeConv(cv) => cv.late_payment_accrues_interest == false && cv.cash_flows_equal_note == "equal dated cash flows do not make equal contracts" case NoConv => true)
  ensures o.refused_cost_types == (if !(pp.JObj? && pp.plain) || (match HW(pp, "pp", 1, 0, 2000) case HrBad(m, n2) => true case HrOk(n1) => false) then [] else ChgValidate(pp).rcc)
  ensures o.warnings == (if !o.valid_input then (if |o.domain_errors| > 0 then ["INPUT_REFUSED"] else []) + o.refused_cost_types + (if AnyAuthPrefix(o.domain_errors) then ["AUTHORITY_NOT_PINNED"] else []) else ExpEprFlags(o.schedule) + (if o.variable_rate_applied then ["VARIABLE_RATE_APPLIED"] else []) + (match o.settlement case SomeSettle(st) => ["EARLY_SETTLEMENT_APPLIED"] + (if st.late_payment_minor > 0 then ["LATE_PAYMENT_PASSTHROUGH"] else []) case NoSettle => []) + (if o.non_delivery.SomeNd? then ["NON_DELIVERY_APPLIED"] else []) + (if o.conventional_comparison.SomeConv? then ["CONVENTIONAL_COMPARISON_ADDED"] else []))
{
  var isPlainTop := pp.JObj? && pp.plain;
  var hr := HW(pp, "pp", 1, 0, 2000);
  var hashBad := (match hr case HrBad(m, n2) => true case HrOk(n1) => false);
  var v := Validate(pp);
  var sr := SchedRun(1, IntOr(FieldVal(pp, "cost_of_purchase_minor", true, 1, false, 0)), IntOr(FieldVal(pp, "cpr_bp", true, 0, true, 100000)), IntOr(FieldVal(pp, "instalment_minor", true, 1, false, 0)), IntOr(FieldVal(pp, "selling_price_minor", true, 0, false, 0)), IntOr(FieldVal(pp, "tenor_months", true, 1, true, 360)), v.eprs);
  var ce := ComputeErrs(v, pp, sr);
  var hashErr := (if !isPlainTop then ["REFUSED_INPUT_WRONG_TYPE: policy_parameters must be an object"] else (match hr case HrBad(m, n2) => [m] case HrOk(n1) => []));
  var errsB := if |hashErr| > 0 then hashErr else ce;
  var validB := |errsB| == 0;
  var rccB := if !isPlainTop || hashBad then [] else ChgValidate(pp).rcc;
  var copB := if validB then FieldVal(pp, "cost_of_purchase_minor", true, 1, false, 0) else NoI;
  var cprB := if validB then FieldVal(pp, "cpr_bp", true, 0, true, 100000) else NoI;
  var tenB := if validB then FieldVal(pp, "tenor_months", true, 1, true, 360) else NoI;
  var instB := if validB then FieldVal(pp, "instalment_minor", true, 1, false, 0) else NoI;
  var spB := if validB then FieldVal(pp, "selling_price_minor", true, 0, false, 0) else NoI;
  var stB := if validB then (match FieldVal(pp, "selling_price_stated_minor", true, 0, false, 0) case SomeI(x) => SomeI(x) case NoI => FieldVal(pp, "selling_price_minor", true, 0, false, 0)) else NoI;
  var residB := if validB then SomeI(IntOr(stB) - IntOr(spB)) else NoI;
  var markupB := if validB then SomeI(IntOr(spB) - IntOr(copB)) else NoI;
  var schedB: seq<RowOut> := if validB then sr.rows else [];
  var variable := |schedB| > 0 && schedB[0].epr_rate_bp.SomeI?;
  var smOpt := FieldVal(pp, "settlement_month", true, 1, true, 360);
  var dueB := IntOr(FieldVal(pp, "instalment_due_minor", true, 0, false, 0));
  var lateB := IntOr(FieldVal(pp, "late_payment_minor", true, 0, false, 0));
  var permB := SumCharges(ChgValidate(pp).valid);
  var sRes: OptSettle := if validB && smOpt.SomeI? then
    var srow := RowAtSafe(schedB, IntOr(smOpt));
    var defP := srow.deferred_profit_minor;
    var ibra := defP - permB;
    SomeSettle(SettleOut(IntOr(smOpt), srow.outstanding_selling_price_minor, srow.outstanding_cop_minor, defP, ibra, permB, ChgValidate(pp).valid, dueB, lateB, srow.outstanding_selling_price_minor + dueB + lateB - ibra, if variable then SomeI(SumIbraPrefix(schedB, IntOr(smOpt))) else NoI))
  else NoSettle;
  var ndRaw := Field(pp, "non_delivery");
  var ndFirstB := IntOr(FieldVal(ndRaw, "first_sign_month", true, 1, true, 360));
  var ndUndB := IntOr(FieldVal(ndRaw, "undisbursed_principal_minor", true, 0, false, 0));
  var nRes: OptNd := if validB && HasOwnK(pp, "non_delivery") && ndRaw.JObj? && ndRaw.plain then
    var nrow := RowAtSafe(schedB, IntOr(smOpt));
    var defP2 := nrow.deferred_profit_minor;
    var defFirst := RowAtSafe(schedB, ndFirstB).deferred_profit_minor;
    var accF := IntOr(spB) - IntOr(copB) - defFirst;
    var wv := defFirst - defP2;
    var ibra2 := defP2 + ndUndB - permB;
    SomeNd(NdOut(ndFirstB, ndUndB, accF, wv, ndUndB, defP2, ibra2, nrow.outstanding_selling_price_minor + dueB + lateB - ibra2))
  else NoNd;
  var cvRaw := Field(pp, "conventional_loan");
  var cvPrB := IntOr(FieldVal(cvRaw, "principal_minor", true, 1, false, 0));
  var cvRaB := IntOr(FieldVal(cvRaw, "annual_rate_bp", true, 0, true, 100000));
  var cRes: OptConv := if validB && HasOwnK(pp, "conventional_loan") && cvRaw.JObj? && cvRaw.plain then
    SomeConv(ConvOut(cvPrB, cvRaB, HalfEven(cvPrB * cvRaB, 120000), IntOr(FieldVal(cvRaw, "tawidh_minor", true, 0, false, 0)), IntOr(FieldVal(cvRaw, "gharamah_minor", true, 0, false, 0)), false, "equal dated cash flows do not make equal contracts"))
  else NoConv;
  var warnB := if !validB then ((if |errsB| > 0 then ["INPUT_REFUSED"] else []) + rccB + (if AnyAuthPrefix(errsB) then ["AUTHORITY_NOT_PINNED"] else []))
    else ExpEprFlags(schedB) + (if variable then ["VARIABLE_RATE_APPLIED"] else []) + (match sRes case SomeSettle(st) => ["EARLY_SETTLEMENT_APPLIED"] + (if st.late_payment_minor > 0 then ["LATE_PAYMENT_PASSTHROUGH"] else []) case NoSettle => []) + (if nRes.SomeNd? then ["NON_DELIVERY_APPLIED"] else []) + (if cRes.SomeConv? then ["CONVENTIONAL_COMPARISON_ADDED"] else []);
  o := Out(validB, errsB, (if |errsB| == 0 then NoS else SomeS(BeforeColon(errsB[0]))), true, (if validB then SomeS("bnm") else NoS), (if validB then SomeS("bnm") else NoS), copB, cprB, tenB, instB, spB, stB, residB, markupB, "half-even", schedB, sRes, nRes, cRes, rccB, variable, warnB);
if validB {
  assert |hashErr| == 0;
  assert errsB == ce;
  assert |ComputeErrs(v, pp, sr)| == 0;
}
ScheduleLoopBase(pp, o, sr, v, validB);
ScheduleLoopEpr(pp, o, sr, v, validB);
}

method ScheduleLoopBase(pp: JVal, o: Out, sr: SchedRes, v: VState, validB: bool)
  requires v == Validate(pp)
  requires sr == SchedRun(1, IntOr(FieldVal(pp, "cost_of_purchase_minor", true, 1, false, 0)), IntOr(FieldVal(pp, "cpr_bp", true, 0, true, 100000)), IntOr(FieldVal(pp, "instalment_minor", true, 1, false, 0)), IntOr(FieldVal(pp, "selling_price_minor", true, 0, false, 0)), IntOr(FieldVal(pp, "tenor_months", true, 1, true, 360)), v.eprs)
  requires validB ==> sr.failM.NoI?
  requires o.schedule == (if validB then sr.rows else [])
  requires o.cost_of_purchase_minor == (if validB then FieldVal(pp, "cost_of_purchase_minor", true, 1, false, 0) else NoI)
  requires o.contracted_rate_bp == (if validB then FieldVal(pp, "cpr_bp", true, 0, true, 100000) else NoI)
  requires o.tenor_months == (if validB then FieldVal(pp, "tenor_months", true, 1, true, 360) else NoI)
  requires o.instalment_minor == (if validB then FieldVal(pp, "instalment_minor", true, 1, false, 0) else NoI)
  requires o.selling_price_minor == (if validB then FieldVal(pp, "selling_price_minor", true, 0, false, 0) else NoI)
  ensures |o.schedule| == (if validB then IntOr(o.tenor_months) else 0)
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].month == 1 + i
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].instalment_minor == IntOr(o.instalment_minor)
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].profit_minor == HalfEven((if i == 0 then IntOr(o.cost_of_purchase_minor) else o.schedule[i - 1].outstanding_cop_minor) * IntOr(o.contracted_rate_bp), 120000)
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].cop_payment_minor == o.schedule[i].instalment_minor - o.schedule[i].profit_minor
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].outstanding_cop_minor == (if i == 0 then IntOr(o.cost_of_purchase_minor) else o.schedule[i - 1].outstanding_cop_minor) - o.schedule[i].cop_payment_minor
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].outstanding_selling_price_minor == IntOr(o.selling_price_minor) - IntOr(o.instalment_minor) * (1 + i)
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].deferred_profit_minor == o.schedule[i].outstanding_selling_price_minor - o.schedule[i].outstanding_cop_minor
{
var kLoop := 0;
while kLoop < |o.schedule|
  invariant 0 <= kLoop <= |o.schedule|
  invariant validB ==> sr.failM.NoI?
  invariant forall j {:trigger o.schedule[j]} :: 0 <= j < kLoop ==> (o.schedule[j].month == 1 + j)
  invariant forall j {:trigger o.schedule[j]} :: 0 <= j < kLoop ==> (o.schedule[j].instalment_minor == IntOr(o.instalment_minor))
  invariant forall j {:trigger o.schedule[j]} :: 0 <= j < kLoop ==> (o.schedule[j].profit_minor == HalfEven((if j == 0 then IntOr(o.cost_of_purchase_minor) else o.schedule[j - 1].outstanding_cop_minor) * IntOr(o.contracted_rate_bp), 120000))
  invariant forall j {:trigger o.schedule[j]} :: 0 <= j < kLoop ==> (o.schedule[j].cop_payment_minor == o.schedule[j].instalment_minor - o.schedule[j].profit_minor)
  invariant forall j {:trigger o.schedule[j]} :: 0 <= j < kLoop ==> (o.schedule[j].outstanding_cop_minor == (if j == 0 then IntOr(o.cost_of_purchase_minor) else o.schedule[j - 1].outstanding_cop_minor) - o.schedule[j].cop_payment_minor)
  invariant forall j {:trigger o.schedule[j]} :: 0 <= j < kLoop ==> (o.schedule[j].outstanding_selling_price_minor == IntOr(o.selling_price_minor) - IntOr(o.instalment_minor) * (1 + j))
  invariant forall j {:trigger o.schedule[j]} :: 0 <= j < kLoop ==> (o.schedule[j].deferred_profit_minor == o.schedule[j].outstanding_selling_price_minor - o.schedule[j].outstanding_cop_minor)
{
  assert {:split_here} true;
  if validB {
    assert o.schedule == sr.rows;
    SchedRowSpec(1, IntOr(o.cost_of_purchase_minor), IntOr(o.contracted_rate_bp), IntOr(o.instalment_minor), IntOr(o.selling_price_minor), IntOr(o.tenor_months), v.eprs, kLoop);
    assert {:split_here} true;
  }
  kLoop := kLoop + 1;
}
assert {:split_here} true;
}

method ScheduleLoopEpr(pp: JVal, o: Out, sr: SchedRes, v: VState, validB: bool)
  requires v == Validate(pp)
  requires sr == SchedRun(1, IntOr(FieldVal(pp, "cost_of_purchase_minor", true, 1, false, 0)), IntOr(FieldVal(pp, "cpr_bp", true, 0, true, 100000)), IntOr(FieldVal(pp, "instalment_minor", true, 1, false, 0)), IntOr(FieldVal(pp, "selling_price_minor", true, 0, false, 0)), IntOr(FieldVal(pp, "tenor_months", true, 1, true, 360)), v.eprs)
  requires validB ==> sr.failM.NoI?
  requires o.schedule == (if validB then sr.rows else [])
  requires o.cost_of_purchase_minor == (if validB then FieldVal(pp, "cost_of_purchase_minor", true, 1, false, 0) else NoI)
  requires o.contracted_rate_bp == (if validB then FieldVal(pp, "cpr_bp", true, 0, true, 100000) else NoI)
  requires o.tenor_months == (if validB then FieldVal(pp, "tenor_months", true, 1, true, 360) else NoI)
  requires o.instalment_minor == (if validB then FieldVal(pp, "instalment_minor", true, 1, false, 0) else NoI)
  requires o.selling_price_minor == (if validB then FieldVal(pp, "selling_price_minor", true, 0, false, 0) else NoI)
  requires forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].outstanding_cop_minor == (if i == 0 then IntOr(o.cost_of_purchase_minor) else o.schedule[i - 1].outstanding_cop_minor) - o.schedule[i].cop_payment_minor
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].epr_instalment_minor == (match PeriodAt(Validate(pp).eprs, 1 + i) case SomeE(p) => SomeI(p.ins) case NoE => NoI)
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].epr_rate_bp == (match PeriodAt(Validate(pp).eprs, 1 + i) case SomeE(p) => SomeI(p.bp) case NoE => NoI)
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].epr_profit_minor == (match PeriodAt(Validate(pp).eprs, 1 + i) case SomeE(p) => SomeI(HalfEven((if i == 0 then IntOr(o.cost_of_purchase_minor) else o.schedule[i - 1].outstanding_cop_minor) * p.bp, 120000)) case NoE => NoI)
  ensures forall i {:trigger o.schedule[i]} :: 0 <= i < |o.schedule| ==> o.schedule[i].period_ibra_minor == (match PeriodAt(Validate(pp).eprs, 1 + i) case SomeE(p) => SomeI(PeriodIbraOf((if i == 0 then IntOr(o.cost_of_purchase_minor) else o.schedule[i - 1].outstanding_cop_minor), p.bp, o.schedule[i].profit_minor)) case NoE => NoI)
{
var kLoop := 0;
while kLoop < |o.schedule|
  invariant 0 <= kLoop <= |o.schedule|
  invariant forall j {:trigger o.schedule[j]} :: 0 <= j < kLoop ==> (o.schedule[j].epr_instalment_minor == (match PeriodAt(Validate(pp).eprs, 1 + j) case SomeE(p) => SomeI(p.ins) case NoE => NoI))
  invariant forall j {:trigger o.schedule[j]} :: 0 <= j < kLoop ==> (o.schedule[j].epr_rate_bp == (match PeriodAt(Validate(pp).eprs, 1 + j) case SomeE(p) => SomeI(p.bp) case NoE => NoI))
  invariant forall j {:trigger o.schedule[j]} :: 0 <= j < kLoop ==> (o.schedule[j].epr_profit_minor == (match PeriodAt(Validate(pp).eprs, 1 + j) case SomeE(p) => SomeI(HalfEven((if j == 0 then IntOr(o.cost_of_purchase_minor) else o.schedule[j - 1].outstanding_cop_minor) * p.bp, 120000)) case NoE => NoI))
  invariant forall j {:trigger o.schedule[j]} :: 0 <= j < kLoop ==> (o.schedule[j].period_ibra_minor == (match PeriodAt(Validate(pp).eprs, 1 + j) case SomeE(p) => SomeI(PeriodIbraOf((if j == 0 then IntOr(o.cost_of_purchase_minor) else o.schedule[j - 1].outstanding_cop_minor), p.bp, o.schedule[j].profit_minor)) case NoE => NoI))
{
  assert {:split_here} true;
  if validB {
    assert o.schedule == sr.rows;
    SchedRowSpec(1, IntOr(o.cost_of_purchase_minor), IntOr(o.contracted_rate_bp), IntOr(o.instalment_minor), IntOr(o.selling_price_minor), IntOr(o.tenor_months), v.eprs, kLoop);
    assert {:split_here} true;
  }
  kLoop := kLoop + 1;
}
assert {:split_here} true;
}

method TwinComputeFull(pp: JVal) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: JVal)
{
  hide *;
  var o := TwinCompute(pp);
  assert o.valid_input == (|o.domain_errors| == 0);
  assert o.domain_errors == (if !(pp.JObj? && pp.plain) then ["REFUSED_INPUT_WRONG_TYPE: policy_parameters must be an object"] else (match HW(pp, "pp", 1, 0, 2000) case HrBad(m, n2) => [m] case HrOk(n1) => ComputeErrs(Validate(pp), pp, SchedRun(1, IntOr(FieldVal(pp, "cost_of_purchase_minor", true, 1, false, 0)), IntOr(FieldVal(pp, "cpr_bp", true, 0, true, 100000)), IntOr(FieldVal(pp, "instalment_minor", true, 1, false, 0)), IntOr(FieldVal(pp, "selling_price_minor", true, 0, false, 0)), IntOr(FieldVal(pp, "tenor_months", true, 1, true, 360)), Validate(pp).eprs))));
  assert o.refusal_code == (if |o.domain_errors| == 0 then NoS else SomeS(BeforeColon(o.domain_errors[0])));
  assert o.not_a_shariah_ruling == true;
  assert o.authority == (if o.valid_input then SomeS("bnm") else NoS);
  assert o.authority_profile == (if o.valid_input then SomeS("bnm") else NoS);
  assert o.cost_of_purchase_minor == (if o.valid_input then FieldVal(pp, "cost_of_purchase_minor", true, 1, false, 0) else NoI);
  assert o.contracted_rate_bp == (if o.valid_input then FieldVal(pp, "cpr_bp", true, 0, true, 100000) else NoI);
  assert o.tenor_months == (if o.valid_input then FieldVal(pp, "tenor_months", true, 1, true, 360) else NoI);
  assert o.instalment_minor == (if o.valid_input then FieldVal(pp, "instalment_minor", true, 1, false, 0) else NoI);
  assert o.selling_price_minor == (if o.valid_input then FieldVal(pp, "selling_price_minor", true, 0, false, 0) else NoI);
  assert o.selling_price_stated_minor == (if o.valid_input then (match FieldVal(pp, "selling_price_stated_minor", true, 0, false, 0) case SomeI(x) => SomeI(x) case NoI => FieldVal(pp, "selling_price_minor", true, 0, false, 0)) else NoI);
  assert o.selling_price_residual_minor == (if o.valid_input then SomeI(IntOr(o.selling_price_stated_minor) - IntOr(o.selling_price_minor)) else NoI);
  assert o.markup_minor == (if o.valid_input then SomeI(IntOr(o.selling_price_minor) - IntOr(o.cost_of_purchase_minor)) else NoI);
  assert o.profit_rounding == "half-even";
  assert |o.schedule| == (if o.valid_input then IntOr(o.tenor_months) else 0);
  assert forall i :: 0 <= i < |o.schedule| ==> o.schedule[i].month == 1 + i;
  assert forall i :: 0 <= i < |o.schedule| ==> o.schedule[i].instalment_minor == IntOr(o.instalment_minor);
  assert forall i :: 0 <= i < |o.schedule| ==> o.schedule[i].profit_minor == HalfEven((if i == 0 then IntOr(o.cost_of_purchase_minor) else o.schedule[i - 1].outstanding_cop_minor) * IntOr(o.contracted_rate_bp), 120000);
  assert forall i :: 0 <= i < |o.schedule| ==> o.schedule[i].cop_payment_minor == o.schedule[i].instalment_minor - o.schedule[i].profit_minor;
  assert forall i :: 0 <= i < |o.schedule| ==> o.schedule[i].outstanding_cop_minor == (if i == 0 then IntOr(o.cost_of_purchase_minor) else o.schedule[i - 1].outstanding_cop_minor) - o.schedule[i].cop_payment_minor;
  assert forall i :: 0 <= i < |o.schedule| ==> o.schedule[i].outstanding_selling_price_minor == IntOr(o.selling_price_minor) - IntOr(o.instalment_minor) * (1 + i);
  assert forall i :: 0 <= i < |o.schedule| ==> o.schedule[i].deferred_profit_minor == o.schedule[i].outstanding_selling_price_minor - o.schedule[i].outstanding_cop_minor;
  assert forall i :: 0 <= i < |o.schedule| ==> o.schedule[i].epr_instalment_minor == (match PeriodAt(Validate(pp).eprs, 1 + i) case SomeE(p) => SomeI(p.ins) case NoE => NoI);
  assert forall i :: 0 <= i < |o.schedule| ==> o.schedule[i].epr_rate_bp == (match PeriodAt(Validate(pp).eprs, 1 + i) case SomeE(p) => SomeI(p.bp) case NoE => NoI);
  assert forall i :: 0 <= i < |o.schedule| ==> o.schedule[i].epr_profit_minor == (match PeriodAt(Validate(pp).eprs, 1 + i) case SomeE(p) => SomeI(HalfEven((if i == 0 then IntOr(o.cost_of_purchase_minor) else o.schedule[i - 1].outstanding_cop_minor) * p.bp, 120000)) case NoE => NoI);
  assert forall i :: 0 <= i < |o.schedule| ==> o.schedule[i].period_ibra_minor == (match PeriodAt(Validate(pp).eprs, 1 + i) case SomeE(p) => SomeI(PeriodIbraOf((if i == 0 then IntOr(o.cost_of_purchase_minor) else o.schedule[i - 1].outstanding_cop_minor), p.bp, o.schedule[i].profit_minor)) case NoE => NoI);
  assert o.variable_rate_applied == (|o.schedule| > 0 && o.schedule[0].epr_rate_bp.SomeI?);
  assert o.settlement.SomeSettle? == (o.valid_input && FieldVal(pp, "settlement_month", true, 1, true, 360).SomeI?);
  assert (match o.settlement case SomeSettle(st) => st.settlement_month == IntOr(FieldVal(pp, "settlement_month", true, 1, true, 360)) case NoSettle => true);
  assert (match o.settlement case SomeSettle(st) => st.outstanding_selling_price_minor == RowAtSafe(o.schedule, st.settlement_month).outstanding_selling_price_minor && st.outstanding_cop_minor == RowAtSafe(o.schedule, st.settlement_month).outstanding_cop_minor case NoSettle => true);
  assert (match o.settlement case SomeSettle(st) => st.deferred_profit_minor == RowAtSafe(o.schedule, st.settlement_month).deferred_profit_minor && st.permitted_charges_minor == SumCharges(ChgValidate(pp).valid) case NoSettle => true);
  assert (match o.settlement case SomeSettle(st) => st.ibra_minor == st.deferred_profit_minor - st.permitted_charges_minor && st.instalment_due_minor == IntOr(FieldVal(pp, "instalment_due_minor", true, 0, false, 0)) && st.late_payment_minor == IntOr(FieldVal(pp, "late_payment_minor", true, 0, false, 0)) && st.settlement_amount_minor == st.outstanding_selling_price_minor + st.instalment_due_minor + st.late_payment_minor - st.ibra_minor case NoSettle => true);
  assert (match o.settlement case SomeSettle(st) => st.charges_applied == ChgValidate(pp).valid && st.epr_ibra_total_minor == (if o.variable_rate_applied then SomeI(SumIbraPrefix(o.schedule, st.settlement_month)) else NoI) case NoSettle => true);
  assert o.non_delivery.SomeNd? == (o.valid_input && HasOwnK(pp, "non_delivery") && Field(pp, "non_delivery").JObj? && Field(pp, "non_delivery").plain);
  assert (match o.non_delivery case SomeNd(nd) => nd.first_sign_month == IntOr(FieldVal(Field(pp, "non_delivery"), "first_sign_month", true, 1, true, 360)) && nd.undisbursed_principal_minor == IntOr(FieldVal(Field(pp, "non_delivery"), "undisbursed_principal_minor", true, 0, false, 0)) case NoNd => true);
  assert (match o.non_delivery case SomeNd(nd) => nd.profit_accrued_to_first_sign_minor == IntOr(o.selling_price_minor) - IntOr(o.cost_of_purchase_minor) - RowAtSafe(o.schedule, nd.first_sign_month).deferred_profit_minor case NoNd => true);
  assert (match o.non_delivery case SomeNd(nd) => nd.profit_waived_minor == RowAtSafe(o.schedule, nd.first_sign_month).deferred_profit_minor - RowAtSafe(o.schedule, IntOr(FieldVal(pp, "settlement_month", true, 1, true, 360))).deferred_profit_minor case NoNd => true);
  assert (match o.non_delivery case SomeNd(nd) => nd.ibra_on_undisbursed_minor == nd.undisbursed_principal_minor && nd.ibra_on_deferred_profit_minor == RowAtSafe(o.schedule, IntOr(FieldVal(pp, "settlement_month", true, 1, true, 360))).deferred_profit_minor case NoNd => true);
  assert (match o.non_delivery case SomeNd(nd) => nd.ibra_total_minor == nd.ibra_on_deferred_profit_minor + nd.undisbursed_principal_minor - SumCharges(ChgValidate(pp).valid) && nd.settlement_amount_minor == RowAtSafe(o.schedule, IntOr(FieldVal(pp, "settlement_month", true, 1, true, 360))).outstanding_selling_price_minor + IntOr(FieldVal(pp, "instalment_due_minor", true, 0, false, 0)) + IntOr(FieldVal(pp, "late_payment_minor", true, 0, false, 0)) - nd.ibra_total_minor case NoNd => true);
  assert o.conventional_comparison.SomeConv? == (o.valid_input && HasOwnK(pp, "conventional_loan") && Field(pp, "conventional_loan").JObj? && Field(pp, "conventional_loan").plain);
  assert (match o.conventional_comparison case SomeConv(cv) => cv.principal_minor == IntOr(FieldVal(Field(pp, "conventional_loan"), "principal_minor", true, 1, false, 0)) && cv.annual_rate_bp == IntOr(FieldVal(Field(pp, "conventional_loan"), "annual_rate_bp", true, 0, true, 100000)) && cv.first_period_interest_minor == HalfEven(cv.principal_minor * cv.annual_rate_bp, 120000) && cv.tawidh_minor == IntOr(FieldVal(Field(pp, "conventional_loan"), "tawidh_minor", true, 0, false, 0)) && cv.gharamah_minor == IntOr(FieldVal(Field(pp, "conventional_loan"), "gharamah_minor", true, 0, false, 0)) case NoConv => true);
  assert (match o.conventional_comparison case SomeConv(cv) => cv.late_payment_accrues_interest == false && cv.cash_flows_equal_note == "equal dated cash flows do not make equal contracts" case NoConv => true);
  assert o.refused_cost_types == (if !(pp.JObj? && pp.plain) || (match HW(pp, "pp", 1, 0, 2000) case HrBad(m, n2) => true case HrOk(n1) => false) then [] else ChgValidate(pp).rcc);
  assert o.warnings == (if !o.valid_input then (if |o.domain_errors| > 0 then ["INPUT_REFUSED"] else []) + o.refused_cost_types + (if AnyAuthPrefix(o.domain_errors) then ["AUTHORITY_NOT_PINNED"] else []) else ExpEprFlags(o.schedule) + (if o.variable_rate_applied then ["VARIABLE_RATE_APPLIED"] else []) + (match o.settlement case SomeSettle(st) => ["EARLY_SETTLEMENT_APPLIED"] + (if st.late_payment_minor > 0 then ["LATE_PAYMENT_PASSTHROUGH"] else []) case NoSettle => []) + (if o.non_delivery.SomeNd? then ["NON_DELIVERY_APPLIED"] else []) + (if o.conventional_comparison.SomeConv? then ["CONVENTIONAL_COMPARISON_ADDED"] else []));
}
function JObjOf(ks: seq<string>, vs: seq<JVal>): JVal { JObj(true, ks, vs) }
function JInt(x: int): JVal { JNum(NFin(x, 1)) }

lemma WitnessRoundingAndRow()
  ensures HalfEven(20000000 * 900, 120000) == 150000
  ensures HalfEven(19947147 * 900, 120000) == 149604
  ensures HalfEven(1, 2) == 0 && HalfEven(3, 2) == 2 && HalfEven(-5, 2) == -2
  ensures MkRow(1, 20000000, 900, 202853, 36513597, NoE) == RowOut(1, 202853, 150000, 52853, 19947147, 36310744, 16363597, NoI, NoI, NoI, NoI)
  ensures PeriodIbraOf(200000, 1200, 1800) == 0 && PeriodIbraOf(200000, 600, 1500) == 500
{
  reveal HalfEven, PeriodIbraOf;
}

lemma WitnessScheduleRun()
  ensures |SchedRun(1, 100000, 1200, 34022, 102066, 3, []).rows| == 3
  ensures SchedRun(1, 100000, 1200, 34022, 102066, 3, []).rows[0].profit_minor == 1000
  ensures SchedRun(1, 100000, 1200, 34022, 102066, 3, []).rows[0].outstanding_cop_minor == 66978
  ensures SchedRun(1, 100000, 1200, 34022, 102066, 3, []).rows[0].outstanding_selling_price_minor == 68044
  ensures SchedRun(1, 100000, 1200, 34022, 102066, 3, []).rows[0].deferred_profit_minor == 1066
  ensures SchedRun(1, 100000, 1200, 34022, 102066, 3, []).rows[1].profit_minor == 670
  ensures SchedRun(1, 100000, 1200, 34022, 102066, 3, []).failM.NoI?
{
  reveal HalfEven, SchedRun;
}

lemma WitnessRefusalsAndFields()
  ensures IntField(JMiss, "cpr_bp", true, 0, true, 100000) == IFRes(NoI, ["REFUSED_FIELD_MISSING: " + "cpr_bp" + " is required"])
  ensures IntField(JNull, "cpr_bp", true, 0, true, 100000) == IFRes(NoI, ["REFUSED_FIELD_TYPE: " + "cpr_bp" + " must be a safe integer"])
  ensures IntField(JInt(-1), "cpr_bp", true, 0, true, 100000) == IFRes(NoI, ["REFUSED_FIELD_RANGE: " + "cpr_bp" + " is below its bound"])
  ensures IntField(JInt(100001), "cpr_bp", true, 0, true, 100000) == IFRes(NoI, ["REFUSED_FIELD_RANGE: " + "cpr_bp" + " is above its bound"])
  ensures IntField(JInt(100000), "cpr_bp", true, 0, true, 100000) == IFRes(SomeI(100000), [])
  ensures OptIntField(JMiss, "settlement_month", true, 1, true, 360) == IFRes(NoI, [])
  ensures OptIntField(JNull, "settlement_month", true, 1, true, 360) == IFRes(NoI, ["REFUSED_FIELD_TYPE: " + "settlement_month" + " must be a safe integer"])
  ensures BeforeColon("AB:CD") == "AB"
  ensures AnyAuthPrefix(["REFUSED_FIELD_TYPE: x", "REFUSED_AUTHORITY_NOT_PINNED: y"]) == true
{
  reveal BeforeColon, AnyAuthPrefix;
}

function StdPp(cop: int, cpr: int, ten: int, inst: int, sp: int): JVal
{
  JObjOf(
    ["authority", "cost_of_purchase_minor", "cpr_bp", "tenor_months", "instalment_minor", "selling_price_minor"],
    [JStr("bnm"), JInt(cop), JInt(cpr), JInt(ten), JInt(inst), JInt(sp)])
}

function NestObj(d: nat): JVal
  decreases d
{
  if d == 0 then JObjOf([], []) else JObjOf(["z"], [NestObj(d - 1)])
}

lemma SpecNumberHelpers()
  ensures IntVal(JNum(NFin(202853, 100))) == NoI
  ensures IntVal(JNum(NFin(9007199254740991, 1))) == SomeI(9007199254740991)
  ensures IntVal(JNum(NFin(9007199254740992, 1))) == NoI
  ensures IntVal(JNum(NFin(-9007199254740992, 1))) == NoI
  ensures IntVal(JNum(NFin(3, 3))) == SomeI(1)
  ensures IntVal(JNum(NNaN)) == NoI
  ensures HW(JNum(NFin(9007199254740991, 1)), "pp", 1, 0, 2000) == HrOk(1)
  ensures HW(JNum(NFin(-9007199254740991, 1)), "pp", 1, 0, 2000) == HrOk(1)
  ensures HW(JNum(NFin(9007199254740992, 1)), "pp", 1, 0, 2000) == HrBad("REFUSED_INPUT_UNSAFE_NUMBER: pp: unsafe_integer", 1)
  ensures HW(JNum(NFin(-9007199254740992, 1)), "pp", 1, 0, 2000) == HrBad("REFUSED_INPUT_UNSAFE_NUMBER: pp: unsafe_integer", 1)
  ensures HW(JNum(NNaN), "pp", 1, 0, 2000) == HrBad("REFUSED_INPUT_UNSAFE_NUMBER: pp: non_finite", 1)
  ensures HW(JBig, "pp", 1, 0, 2000) == HrBad("REFUSED_INPUT_UNSAFE_NUMBER: pp: bigint", 1)
{
  reveal HW, IsUnsafeIntNum;
}

lemma SpecFieldHelpers()
  ensures IntField(JMiss, "cpr_bp", true, 0, true, 100000) == IFRes(NoI, ["REFUSED_FIELD_MISSING: " + "cpr_bp" + " is required"])
  ensures IntField(JNull, "cpr_bp", true, 0, true, 100000) == IFRes(NoI, ["REFUSED_FIELD_TYPE: " + "cpr_bp" + " must be a safe integer"])
  ensures IntField(JInt(-1), "cpr_bp", true, 0, true, 100000) == IFRes(NoI, ["REFUSED_FIELD_RANGE: " + "cpr_bp" + " is below its bound"])
  ensures IntField(JInt(100001), "cpr_bp", true, 0, true, 100000) == IFRes(NoI, ["REFUSED_FIELD_RANGE: " + "cpr_bp" + " is above its bound"])
  ensures IntField(JInt(0), "cpr_bp", true, 0, true, 100000) == IFRes(SomeI(0), [])
  ensures IntField(JInt(100000), "cpr_bp", true, 0, true, 100000) == IFRes(SomeI(100000), [])
{
}

lemma SpecAuthAndKeys()
  ensures AuthErrs(JObjOf(["authority"], [JStr("bnm")])) == []
  ensures AuthErrs(JObjOf(["authority"], [JStr("sec")])) == ["REFUSED_AUTHORITY_NOT_PINNED: authority \"" + "sec" + "\" is not supported; supported: bnm"]
  ensures AuthErrs(JObjOf([], [])) == ["REFUSED_AUTHORITY_NOT_PINNED: authority must name a supported profile"]
  ensures UnknownErrs(JObjOf(["late_payment_minor"], [JInt(5)]), AllowedTop(), "policy_parameters") == []
  ensures AnyAuthPrefix(["REFUSED_FIELD_TYPE: x", "REFUSED_AUTHORITY_NOT_PINNED: y"]) == true
  ensures AnyAuthPrefix(["REFUSED_FIELD_TYPE: x"]) == false
{
  reveal AuthErrs, StrFieldOf, Field, FieldIn, HasOwnK, UnknownErrs, UnknownKeysRec, AnyAuthPrefix;
}

lemma SpecValidateBasicsA()
  ensures Validate(StdPp(20000000, 900, 180, 202853, 36513597)).errs == []
{
  var p := StdPp(20000000, 900, 180, 202853, 36513597);
  reveal UnknownErrs, UnknownKeysRec, AuthErrs, StrFieldOf, Field, FieldIn, HasOwnK, EprValidate, ChgValidate, ChgRawItems, ExpRcc, IntField, OptIntField, IntFieldValOf, FieldVal, IntVal, AllowedTop, AllowedEpr, AllowedChg, AllowedNd, AllowedCv;
  assert UnknownErrs(p, AllowedTop(), "policy_parameters") == [];
  assert AuthErrs(p) == [];
  assert {:split_here} true;
  assert IntField(Field(p, "cost_of_purchase_minor"), "cost_of_purchase_minor", true, 1, false, 0) == IFRes(SomeI(20000000), []);
  assert IntField(Field(p, "cpr_bp"), "cpr_bp", true, 0, true, 100000) == IFRes(SomeI(900), []);
  assert IntField(Field(p, "tenor_months"), "tenor_months", true, 1, true, 360) == IFRes(SomeI(180), []);
  assert {:split_here} true;
  assert IntField(Field(p, "instalment_minor"), "instalment_minor", true, 1, false, 0) == IFRes(SomeI(202853), []);
  assert IntField(Field(p, "selling_price_minor"), "selling_price_minor", true, 0, false, 0) == IFRes(SomeI(36513597), []);
  assert OptIntField(Field(p, "selling_price_stated_minor"), "selling_price_stated_minor", true, 0, false, 0) == IFRes(NoI, []);
  assert {:split_here} true;
  assert EprValidate(p, 180).errs == [];
  assert ChgValidate(p) == ChgRes([], [], []);
  assert HasOwnK(p, "non_delivery") == false;
  assert HasOwnK(p, "conventional_loan") == false;
  assert {:split_here} true;
  reveal Validate;
}

lemma SpecValidateBasicsB()
  ensures Validate(StdPp(20000000, 900, 180, 202853, 20000000)).errs == []
{
  var p := StdPp(20000000, 900, 180, 202853, 20000000);
  reveal UnknownErrs, UnknownKeysRec, AuthErrs, StrFieldOf, Field, FieldIn, HasOwnK, EprValidate, ChgValidate, ChgRawItems, ExpRcc, IntField, OptIntField, IntFieldValOf, FieldVal, IntVal, AllowedTop, AllowedEpr, AllowedChg, AllowedNd, AllowedCv;
  assert UnknownErrs(p, AllowedTop(), "policy_parameters") == [];
  assert AuthErrs(p) == [];
  assert {:split_here} true;
  assert IntField(Field(p, "cost_of_purchase_minor"), "cost_of_purchase_minor", true, 1, false, 0) == IFRes(SomeI(20000000), []);
  assert IntField(Field(p, "cpr_bp"), "cpr_bp", true, 0, true, 100000) == IFRes(SomeI(900), []);
  assert IntField(Field(p, "tenor_months"), "tenor_months", true, 1, true, 360) == IFRes(SomeI(180), []);
  assert {:split_here} true;
  assert IntField(Field(p, "instalment_minor"), "instalment_minor", true, 1, false, 0) == IFRes(SomeI(202853), []);
  assert IntField(Field(p, "selling_price_minor"), "selling_price_minor", true, 0, false, 0) == IFRes(SomeI(20000000), []);
  assert OptIntField(Field(p, "selling_price_stated_minor"), "selling_price_stated_minor", true, 0, false, 0) == IFRes(NoI, []);
  assert {:split_here} true;
  assert EprValidate(p, 180).errs == [];
  assert ChgValidate(p) == ChgRes([], [], []);
  assert HasOwnK(p, "non_delivery") == false;
  assert HasOwnK(p, "conventional_loan") == false;
  assert {:split_here} true;
  reveal Validate;
}

lemma SpecValidatePriceBoundary()
  ensures Validate(StdPp(20000000, 900, 180, 202853, 19999999)).errs == ["REFUSED_FIELD_RANGE: selling_price_minor must not be below cost_of_purchase_minor"]
{
  var p := StdPp(20000000, 900, 180, 202853, 19999999);
  reveal UnknownErrs, UnknownKeysRec, AuthErrs, StrFieldOf, Field, FieldIn, HasOwnK, EprValidate, ChgValidate, ChgRawItems, ExpRcc, IntField, OptIntField, IntFieldValOf, FieldVal, IntVal, AllowedTop, AllowedEpr, AllowedChg, AllowedNd, AllowedCv;
  assert UnknownErrs(p, AllowedTop(), "policy_parameters") == [];
  assert AuthErrs(p) == [];
  assert {:split_here} true;
  assert IntField(Field(p, "cost_of_purchase_minor"), "cost_of_purchase_minor", true, 1, false, 0) == IFRes(SomeI(20000000), []);
  assert IntField(Field(p, "cpr_bp"), "cpr_bp", true, 0, true, 100000) == IFRes(SomeI(900), []);
  assert IntField(Field(p, "tenor_months"), "tenor_months", true, 1, true, 360) == IFRes(SomeI(180), []);
  assert {:split_here} true;
  assert IntField(Field(p, "instalment_minor"), "instalment_minor", true, 1, false, 0) == IFRes(SomeI(202853), []);
  assert IntField(Field(p, "selling_price_minor"), "selling_price_minor", true, 0, false, 0) == IFRes(SomeI(19999999), []);
  assert OptIntField(Field(p, "selling_price_stated_minor"), "selling_price_stated_minor", true, 0, false, 0) == IFRes(NoI, []);
  assert {:split_here} true;
  assert EprValidate(p, 180).errs == [];
  assert ChgValidate(p) == ChgRes([], [], []);
  assert HasOwnK(p, "non_delivery") == false;
  assert HasOwnK(p, "conventional_loan") == false;
  assert {:split_here} true;
  reveal Validate;
}

lemma SpecRefusalBoundary()
{
  reveal IntField, IntFieldValOf, IntVal, HW, IsUnsafeIntNum, AnyAuthPrefix, ExpEprFlags;
  assert IntVal(JNum(NFin(-9007199254740991, 1))) == SomeI(-9007199254740991);
  assert HW(JNum(NFin(-9007199254740991, 1)), "pp", 1, 0, 2000) == HrOk(1);
  assert AnyAuthPrefix(["REFUSED_AUTHORITY_NOT_PINNED"]) == true;
  assert ExpEprFlags([RowOut(1, 1000, 100, 900, 99100, 100000, 900, NoI, NoI, SomeI(100), NoI)]) == [];
  assert ExpEprFlags([RowOut(1, 1000, 100, 900, 99100, 100000, 900, NoI, NoI, SomeI(101), NoI)]) == ["EPR_NOT_BELOW_CPR_NO_IBRA"];
}

