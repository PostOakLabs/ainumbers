// Target: 507-canton-dvp-atomicity-validator
// Machine-checked model over exact rationals.
// All stated properties are discharged by mechanical proof.
//
// Model of compute(pp) over exact rationals: Dafny `real` IS the rationals.
// No float types. There is no money or rate arithmetic in this kernel: every
// computed field is an enum code or a boolean, and settlement_amount is a
// verbatim real pass-through. All classification/defaulting of the kernel's
// strings happens in twin-driver.js; TwinCompute receives post-classification
// int enum codes. The stated properties are proved below and
// the decision-table properties are discharged as
// obligations in the postcondition consumer; domain lemmas prove
// classification and verdict-exclusion facts not derivable
// from the stated properties alone.

const SM_ATOMIC_DVP: int := 0
const SM_SEQUENTIAL_WITH_LOCK: int := 1
const SM_FREE_DELIVERY: int := 2
const SM_OTHER: int := 3
const PL_CANTON_DAML: int := 0
const PL_CANTON_COMPOSERX: int := 1
const PL_TRADITIONAL_CSD: int := 2
const PL_OTHER: int := 3
const FT_IRREVOCABLE_REALTIME: int := 0
const FT_IRREVOCABLE_EOD: int := 1
const FT_PROVISIONAL: int := 2
const FT_UNDEFINED: int := 3
const FT_OTHER: int := 4
const AF_PFMI_COMPLIANT: int := 0
const AF_CONDITIONAL: int := 1
const AF_FAILED: int := 2
const AS_COMPLIANT: int := 0
const AS_CONDITIONAL: int := 1
const AS_FAILED: int := 2
const FF_IRR_REALTIME: int := 0
const FF_IRR_EOD: int := 1
const FF_PROVISIONAL: int := 2
const FF_UNDEFINED: int := 3
const V_PASS: int := 0
const V_CONDITIONAL: int := 1
const V_FAIL: int := 2

function CompliantAtomicity(sm: int, platform: int): bool
{
  sm == SM_ATOMIC_DVP && (platform == PL_CANTON_DAML || platform == PL_CANTON_COMPOSERX)
}

function GoodFinality(ft: int): bool
{
  ft == FT_IRREVOCABLE_REALTIME || ft == FT_IRREVOCABLE_EOD
}

method TwinCompute(
  sm: int,
  platform: int,
  ft: int,
  unwind_protection: bool,
  amount: real,
  currency: seq<char>
) returns (
  verdict: int,
  atomicity_status: int,
  atomicity_flag: int,
  finality_flag: int,
  herstatt_eliminated: bool,
  out_amount: real,
  out_currency: seq<char>
)
  requires sm == SM_ATOMIC_DVP || sm == SM_SEQUENTIAL_WITH_LOCK || sm == SM_FREE_DELIVERY || sm == SM_OTHER
  requires platform == PL_CANTON_DAML || platform == PL_CANTON_COMPOSERX || platform == PL_TRADITIONAL_CSD || platform == PL_OTHER
  requires ft == FT_IRREVOCABLE_REALTIME || ft == FT_IRREVOCABLE_EOD || ft == FT_PROVISIONAL || ft == FT_UNDEFINED || ft == FT_OTHER
  // SPEC S1
  ensures atomicity_flag == (if sm == SM_ATOMIC_DVP && (platform == PL_CANTON_DAML || platform == PL_CANTON_COMPOSERX) then AF_PFMI_COMPLIANT else if sm == SM_ATOMIC_DVP && platform == PL_TRADITIONAL_CSD then AF_CONDITIONAL else if sm == SM_SEQUENTIAL_WITH_LOCK then AF_CONDITIONAL else if sm == SM_FREE_DELIVERY then AF_FAILED else AF_CONDITIONAL)
  // SPEC S2
  ensures atomicity_status == (if atomicity_flag == AF_PFMI_COMPLIANT then AS_COMPLIANT else if atomicity_flag == AF_FAILED then AS_FAILED else AS_CONDITIONAL)
  // SPEC S3
  ensures finality_flag == (if ft == FT_IRREVOCABLE_REALTIME then FF_IRR_REALTIME else if ft == FT_IRREVOCABLE_EOD then FF_IRR_EOD else if ft == FT_PROVISIONAL then FF_PROVISIONAL else FF_UNDEFINED)
  // SPEC S4
  ensures herstatt_eliminated == (atomicity_flag == AF_PFMI_COMPLIANT)
  // SPEC S5
  ensures verdict == (if atomicity_flag == AF_PFMI_COMPLIANT && (ft == FT_IRREVOCABLE_REALTIME || ft == FT_IRREVOCABLE_EOD) && unwind_protection then V_PASS else if sm == SM_FREE_DELIVERY || ft == FT_UNDEFINED || (ft == FT_PROVISIONAL && !unwind_protection) then V_FAIL else V_CONDITIONAL)
  // SPEC S6
  ensures out_amount == amount
  // SPEC S7
  ensures out_currency == currency
{
  atomicity_flag := if sm == SM_ATOMIC_DVP && (platform == PL_CANTON_DAML || platform == PL_CANTON_COMPOSERX) then AF_PFMI_COMPLIANT else if sm == SM_ATOMIC_DVP && platform == PL_TRADITIONAL_CSD then AF_CONDITIONAL else if sm == SM_SEQUENTIAL_WITH_LOCK then AF_CONDITIONAL else if sm == SM_FREE_DELIVERY then AF_FAILED else AF_CONDITIONAL;
  atomicity_status := if atomicity_flag == AF_PFMI_COMPLIANT then AS_COMPLIANT else if atomicity_flag == AF_FAILED then AS_FAILED else AS_CONDITIONAL;
  finality_flag := if ft == FT_IRREVOCABLE_REALTIME then FF_IRR_REALTIME else if ft == FT_IRREVOCABLE_EOD then FF_IRR_EOD else if ft == FT_PROVISIONAL then FF_PROVISIONAL else FF_UNDEFINED;
  herstatt_eliminated := atomicity_flag == AF_PFMI_COMPLIANT;
  verdict := if atomicity_flag == AF_PFMI_COMPLIANT && (ft == FT_IRREVOCABLE_REALTIME || ft == FT_IRREVOCABLE_EOD) && unwind_protection then V_PASS else if sm == SM_FREE_DELIVERY || ft == FT_UNDEFINED || (ft == FT_PROVISIONAL && !unwind_protection) then V_FAIL else V_CONDITIONAL;
  out_amount := amount;
  out_currency := currency;
}

function {:opaque} PassAndFail(sm: int, platform: int, ft: int, unwind: bool): bool
{
  (CompliantAtomicity(sm, platform) && GoodFinality(ft) && unwind) &&
  (sm == SM_FREE_DELIVERY || ft == FT_UNDEFINED || (ft == FT_PROVISIONAL && !unwind))
}

lemma VerdictBranchExclusive(sm: int, platform: int, ft: int, unwind: bool)
  ensures !PassAndFail(sm, platform, ft, unwind)
{
  reveal PassAndFail();
}

function {:opaque} SMCode(s: seq<char>): int
{
  if s == "atomic_dvp" then SM_ATOMIC_DVP
  else if s == "sequential_with_lock" then SM_SEQUENTIAL_WITH_LOCK
  else if s == "free_delivery" then SM_FREE_DELIVERY
  else SM_OTHER
}

lemma SMCodeDomain(s: seq<char>)
  ensures SMCode(s) == SM_ATOMIC_DVP || SMCode(s) == SM_SEQUENTIAL_WITH_LOCK || SMCode(s) == SM_FREE_DELIVERY || SMCode(s) == SM_OTHER
{
  reveal SMCode();
}

function {:opaque} PLCode(s: seq<char>): int
{
  if s == "canton_daml" then PL_CANTON_DAML
  else if s == "canton_composerx" then PL_CANTON_COMPOSERX
  else if s == "traditional_csd" then PL_TRADITIONAL_CSD
  else PL_OTHER
}

lemma PLCodeDomain(s: seq<char>)
  ensures PLCode(s) == PL_CANTON_DAML || PLCode(s) == PL_CANTON_COMPOSERX || PLCode(s) == PL_TRADITIONAL_CSD || PLCode(s) == PL_OTHER
{
  reveal PLCode();
}

function {:opaque} FTCode(s: seq<char>): int
{
  if s == "irrevocable_realtime" then FT_IRREVOCABLE_REALTIME
  else if s == "irrevocable_eod" then FT_IRREVOCABLE_EOD
  else if s == "provisional" then FT_PROVISIONAL
  else if s == "undefined" then FT_UNDEFINED
  else FT_OTHER
}

lemma FTCodeDomain(s: seq<char>)
  ensures FTCode(s) == FT_IRREVOCABLE_REALTIME || FTCode(s) == FT_IRREVOCABLE_EOD || FTCode(s) == FT_PROVISIONAL || FTCode(s) == FT_UNDEFINED || FTCode(s) == FT_OTHER
{
  reveal FTCode();
}

method TwinPostconditionConsumer(sm: int, platform: int, ft: int, unwind_protection: bool, amount: real, currency: seq<char>)
  requires sm == SM_ATOMIC_DVP || sm == SM_SEQUENTIAL_WITH_LOCK || sm == SM_FREE_DELIVERY || sm == SM_OTHER
  requires platform == PL_CANTON_DAML || platform == PL_CANTON_COMPOSERX || platform == PL_TRADITIONAL_CSD || platform == PL_OTHER
  requires ft == FT_IRREVOCABLE_REALTIME || ft == FT_IRREVOCABLE_EOD || ft == FT_PROVISIONAL || ft == FT_UNDEFINED || ft == FT_OTHER
{
  var verdict, atomicity_status, atomicity_flag, finality_flag, herstatt_eliminated, out_amount, out_currency := TwinCompute(sm, platform, ft, unwind_protection, amount, currency);
  assert atomicity_flag == (if sm == SM_ATOMIC_DVP && (platform == PL_CANTON_DAML || platform == PL_CANTON_COMPOSERX) then AF_PFMI_COMPLIANT else if sm == SM_ATOMIC_DVP && platform == PL_TRADITIONAL_CSD then AF_CONDITIONAL else if sm == SM_SEQUENTIAL_WITH_LOCK then AF_CONDITIONAL else if sm == SM_FREE_DELIVERY then AF_FAILED else AF_CONDITIONAL);
  assert atomicity_status == (if atomicity_flag == AF_PFMI_COMPLIANT then AS_COMPLIANT else if atomicity_flag == AF_FAILED then AS_FAILED else AS_CONDITIONAL);
  assert finality_flag == (if ft == FT_IRREVOCABLE_REALTIME then FF_IRR_REALTIME else if ft == FT_IRREVOCABLE_EOD then FF_IRR_EOD else if ft == FT_PROVISIONAL then FF_PROVISIONAL else FF_UNDEFINED);
  assert herstatt_eliminated == (atomicity_flag == AF_PFMI_COMPLIANT);
  assert verdict == (if atomicity_flag == AF_PFMI_COMPLIANT && (ft == FT_IRREVOCABLE_REALTIME || ft == FT_IRREVOCABLE_EOD) && unwind_protection then V_PASS else if sm == SM_FREE_DELIVERY || ft == FT_UNDEFINED || (ft == FT_PROVISIONAL && !unwind_protection) then V_FAIL else V_CONDITIONAL);
  assert out_amount == amount;
  assert out_currency == currency;
  assert ((atomicity_flag == AF_PFMI_COMPLIANT) == CompliantAtomicity(sm, platform)) && ((atomicity_flag == AF_FAILED) == (sm == SM_FREE_DELIVERY)) && (atomicity_flag == AF_PFMI_COMPLIANT || atomicity_flag == AF_CONDITIONAL || atomicity_flag == AF_FAILED);
  assert ((atomicity_status == AS_COMPLIANT) == (atomicity_flag == AF_PFMI_COMPLIANT)) && ((atomicity_status == AS_FAILED) == (atomicity_flag == AF_FAILED)) && (atomicity_status == AS_COMPLIANT || atomicity_status == AS_CONDITIONAL || atomicity_status == AS_FAILED);
  assert ((finality_flag == FF_IRR_REALTIME) == (ft == FT_IRREVOCABLE_REALTIME)) && ((finality_flag == FF_IRR_EOD) == (ft == FT_IRREVOCABLE_EOD)) && ((finality_flag == FF_PROVISIONAL) == (ft == FT_PROVISIONAL)) && ((finality_flag == FF_UNDEFINED) == (ft != FT_IRREVOCABLE_REALTIME && ft != FT_IRREVOCABLE_EOD && ft != FT_PROVISIONAL)) && (finality_flag == FF_IRR_REALTIME || finality_flag == FF_IRR_EOD || finality_flag == FF_PROVISIONAL || finality_flag == FF_UNDEFINED);
  assert (herstatt_eliminated ==> atomicity_flag == AF_PFMI_COMPLIANT) && (!herstatt_eliminated ==> atomicity_flag != AF_PFMI_COMPLIANT);
  assert ((verdict == V_PASS) == (CompliantAtomicity(sm, platform) && GoodFinality(ft) && unwind_protection)) && ((verdict == V_FAIL) == (sm == SM_FREE_DELIVERY || ft == FT_UNDEFINED || (ft == FT_PROVISIONAL && !unwind_protection))) && (verdict == V_PASS || verdict == V_FAIL || verdict == V_CONDITIONAL);
  VerdictBranchExclusive(sm, platform, ft, unwind_protection);
  assert !PassAndFail(sm, platform, ft, unwind_protection);
  SMCodeDomain(currency);
  assert SMCode(currency) == SM_ATOMIC_DVP || SMCode(currency) == SM_SEQUENTIAL_WITH_LOCK || SMCode(currency) == SM_FREE_DELIVERY || SMCode(currency) == SM_OTHER;
  PLCodeDomain(currency);
  assert PLCode(currency) == PL_CANTON_DAML || PLCode(currency) == PL_CANTON_COMPOSERX || PLCode(currency) == PL_TRADITIONAL_CSD || PLCode(currency) == PL_OTHER;
  FTCodeDomain(currency);
  assert FTCode(currency) == FT_IRREVOCABLE_REALTIME || FTCode(currency) == FT_IRREVOCABLE_EOD || FTCode(currency) == FT_PROVISIONAL || FTCode(currency) == FT_UNDEFINED || FTCode(currency) == FT_OTHER;
}
