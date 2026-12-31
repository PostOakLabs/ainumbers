// Model of the ability-to-pay check for a card credit limit: the under-21 cosigner rule, the
// income-and-assets test, the debt-to-income test and the shown figures. Numbers are exact
// rationals. Text, list or object values in numeric fields are outside the modelled domain.

datatype J = JU | JN | JB(b: bool) | JNum(x: real) | JNaN | JInf(neg: bool) | JS(s: seq<char>) | JA | JO

datatype Out =
  | Outside
  | Empty(ability_to_pay_result: seq<char>, under_21_restriction: bool, requires_cosigner: bool, method_used: seq<char>,
      annual_income: real, monthly_income: real, monthly_minimum_payment_est: real, dti_ratio: real)
  | Full(ability_to_pay_result: seq<char>, under_21_restriction: bool, requires_cosigner: bool, has_cosigner: bool,
      method_used: seq<char>, annual_income: real, total_assets: real, income_and_assets: real, monthly_income: real,
      requested_credit_limit: real, monthly_minimum_payment_est: real, annual_minimum_payments_est: real,
      method_a_sufficient: bool, monthly_housing_payment: real, monthly_debt_obligations: real,
      total_monthly_obligations: real, dti_ratio: real, method_b_sufficient: bool)

const DtiThreshold: real := 0.45
// Largest whole number that ordinary computer arithmetic holds exactly. Amounts, totals and
// products above it are outside the modelled domain.
const Largest: real := 9007199254740991.0
const FirstFee: int := 32
const LaterFee: int := 43
const FeeVersion: seq<char> := "2024-01-01"
const TableVersion: seq<char> := "CARD-ACT-REG-Z-1026-51-52-2024"
const RuleNote: seq<char> := "As observed 2026-09-01: the CFPB $8 late-fee rule was vacated by consent judgment on 2025-04-15 (U.S. District Court, N.D. Tex., Chamber of Commerce v. CFPB, No. 4:24-cv-00213-P); the amounts shown are the 2024 CPI-indexed safe harbors per 12 CFR §1026.52(b)(1)(ii); the larger-issuer $8 interval (2024-05-14 to 2025-04-15) is not modeled by this table"
const BasisEmpty: seq<char> := "15 USC §1665e (CARD Act §109); 12 CFR §1026.51 (ability to pay); 12 CFR §1026.52(b) (penalty fee safe harbor)"
const BasisFull: seq<char> := "15 USC §1665e (CARD Act §109); 12 CFR §1026.51 (ability to pay); 12 CFR §1026.51(a)(2) (under-21); 12 CFR §1026.52(b) (penalty fee safe harbor)"
const SourceEmpty: seq<char> := "CARD Act of 2009 Pub. L. 111-24; 12 CFR §1026.51 (Reg Z ability to pay, effective Aug 22 2010); 12 CFR §1026.52(b)(1)(ii) safe harbor 2024 CFPB CPI adjustment; CFPB $8 rule vacated by consent judgment, N.D. Tex., 2025-04-15"
const SourceFull: seq<char> := "CARD Act of 2009 Pub. L. 111-24 §109; 12 CFR §1026.51 (effective Aug 22 2010); 12 CFR §1026.52(b)(1)(ii)(A) $32 first-violation safe harbor (2024); 12 CFR §1026.52(b)(1)(ii)(B) $43 subsequent safe harbor (2024); CFPB CPI adjustment 2024-01-01"
const Pii: seq<char> := "All inputs are processed locally in your browser. No data is transmitted."

predicate Coerced(v: J) { v.JS? || v.JA? || v.JO? }

// Number(v), with a default for results that are not finite.
function SafeNum(v: J, d: real): real
{
  match v
  case JN => 0.0
  case JB(b) => if b then 1.0 else 0.0
  case JNum(x) => x
  case _ => d
}

predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(x) => x != 0.0
  case JNaN => false
  case JInf(_) => true
  case JS(s) => s != []
  case JA => true
  case JO => true
}

function Max(a: real, b: real): real { if a < b then b else a }
function Abs(a: real): real { if a < 0.0 then -a else a }

predicate IsSpace(c: char)
{
  c == '\t' || c == '\n' || c as int == 11 || c as int == 12 || c == '\r' || c == ' ' || c as int == 0xA0 ||
  c as int == 0x1680 || 0x2000 <= c as int <= 0x200A || c as int == 0x2028 || c as int == 0x2029 ||
  c as int == 0x202F || c as int == 0x205F || c as int == 0x3000 || c as int == 0xFEFF
}

function TrimStart(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[0]) then TrimStart(s[1..]) else s
}

function TrimEnd(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsSpace(s[|s| - 1]) then TrimEnd(s[..|s| - 1]) else s
}

function Trim(s: seq<char>): seq<char> { TrimEnd(TrimStart(s)) }

function Round2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }
function Round4(v: real): real { ((v * 10000.0 + 0.5).Floor as real) / 10000.0 }

lemma Round4Twice(v: real)
  ensures Round4(Round4(v)) == Round4(v)
{
  var n := (v * 10000.0 + 0.5).Floor;
  assert Round4(v) * 10000.0 == n as real;
  assert (n as real + 0.5).Floor == n;
}

method TwinCompute(age: J, income: J, assets: J, housing: J, debt: J, limit: J, cosigner: J, methodName: J, pct: J) returns (o: Out)
  ensures o.Outside? <==> Abs(SafeNum(income, 0.0)) > Largest || Abs(SafeNum(assets, 0.0)) > Largest || Abs(SafeNum(housing, 0.0)) > Largest || Abs(SafeNum(debt, 0.0)) > Largest || Abs(SafeNum(limit, 500.0)) > Largest || Max(0.0, SafeNum(income, 0.0)) + Max(0.0, SafeNum(assets, 0.0)) > Largest || Round4(Max(0.0, SafeNum(limit, 500.0)) * Max(0.01, SafeNum(pct, 0.02))) * 12.0 > Largest || Max(0.0, SafeNum(debt, 0.0)) + Max(0.0, SafeNum(housing, 0.0)) + Round4(Max(0.0, SafeNum(limit, 500.0)) * Max(0.01, SafeNum(pct, 0.02))) > Largest
  ensures !o.Outside? ==> (o.Empty? <==> Max(0.0, SafeNum(income, 0.0)) == 0.0 && Max(0.0, SafeNum(assets, 0.0)) == 0.0 && Max(0.0, SafeNum(limit, 500.0)) == 0.0)
  ensures o.Empty? ==> o.ability_to_pay_result == "INSUFFICIENT_DATA"
  ensures o.Empty? ==> o.under_21_restriction == false
  ensures o.Empty? ==> o.requires_cosigner == false
  ensures o.Empty? ==> o.annual_income == 0.0
  ensures o.Empty? ==> o.monthly_income == 0.0
  ensures o.Empty? ==> o.monthly_minimum_payment_est == 0.0
  ensures o.Empty? ==> o.dti_ratio == 0.0
  ensures !o.Outside? ==> o.method_used == (if !Truthy(methodName) then "income_assets" else if methodName.JS? then Trim(methodName.s) else "")
  ensures o.Full? ==> o.under_21_restriction == (0 < (SafeNum(age, 30.0) + 0.5).Floor < 21)
  ensures o.Full? ==> o.requires_cosigner == (o.under_21_restriction && !Truthy(cosigner) && Max(0.0, SafeNum(income, 0.0)) + Max(0.0, SafeNum(assets, 0.0)) < Max(0.0, SafeNum(limit, 500.0)))
  ensures o.Full? ==> o.has_cosigner == Truthy(cosigner)
  ensures o.Full? ==> o.annual_income == Round2(Max(0.0, SafeNum(income, 0.0)))
  ensures o.Full? ==> o.total_assets == Round2(Max(0.0, SafeNum(assets, 0.0)))
  ensures o.Full? ==> o.income_and_assets == Round2(Max(0.0, SafeNum(income, 0.0)) + Max(0.0, SafeNum(assets, 0.0)))
  ensures o.Full? ==> o.monthly_income == Round2(Round4(Max(0.0, SafeNum(income, 0.0)) / 12.0))
  ensures o.Full? ==> o.requested_credit_limit == Round2(Max(0.0, SafeNum(limit, 500.0)))
  ensures o.Full? ==> o.monthly_minimum_payment_est == Round2(Round4(Max(0.0, SafeNum(limit, 500.0)) * Max(0.01, SafeNum(pct, 0.02))))
  ensures o.Full? ==> o.annual_minimum_payments_est == Round2(Round4(Max(0.0, SafeNum(limit, 500.0)) * Max(0.01, SafeNum(pct, 0.02))) * 12.0)
  ensures o.Full? ==> o.method_a_sufficient == (Max(0.0, SafeNum(income, 0.0)) + Max(0.0, SafeNum(assets, 0.0)) >= Round4(Max(0.0, SafeNum(limit, 500.0)) * Max(0.01, SafeNum(pct, 0.02))) * 12.0 && Max(0.0, SafeNum(income, 0.0)) >= Round4(Max(0.0, SafeNum(limit, 500.0)) * Max(0.01, SafeNum(pct, 0.02))) * 12.0 * 0.5)
  ensures o.Full? ==> o.monthly_housing_payment == Round2(Max(0.0, SafeNum(housing, 0.0)))
  ensures o.Full? ==> o.monthly_debt_obligations == Round2(Max(0.0, SafeNum(debt, 0.0)))
  ensures o.Full? ==> o.total_monthly_obligations == Round2(Max(0.0, SafeNum(debt, 0.0)) + Max(0.0, SafeNum(housing, 0.0)) + Round4(Max(0.0, SafeNum(limit, 500.0)) * Max(0.01, SafeNum(pct, 0.02))))
  ensures o.Full? ==> o.dti_ratio == (if Round4(Max(0.0, SafeNum(income, 0.0)) / 12.0) > 0.0 then Round4((Max(0.0, SafeNum(debt, 0.0)) + Max(0.0, SafeNum(housing, 0.0)) + Round4(Max(0.0, SafeNum(limit, 500.0)) * Max(0.01, SafeNum(pct, 0.02)))) / Round4(Max(0.0, SafeNum(income, 0.0)) / 12.0)) else 999.0)
  ensures o.Full? ==> o.method_b_sufficient == (o.dti_ratio <= 0.45)
  ensures o.Full? ==> o.ability_to_pay_result == (if o.requires_cosigner then "REQUIRES_COSIGNER_UNDER_21" else if (if o.method_used == "dti" then o.method_b_sufficient else o.method_a_sufficient) then "SUFFICIENT" else "INSUFFICIENT")
{
  var years := (SafeNum(age, 30.0) + 0.5).Floor;
  if years < 0 {
    years := 0;
  }
  var ai := Max(0.0, SafeNum(income, 0.0));
  var ta := Max(0.0, SafeNum(assets, 0.0));
  var mh := Max(0.0, SafeNum(housing, 0.0));
  var md := Max(0.0, SafeNum(debt, 0.0));
  var cl := Max(0.0, SafeNum(limit, 500.0));
  var co := Truthy(cosigner);
  var meth := "income_assets";
  if Truthy(methodName) {
    meth := if methodName.JS? then Trim(methodName.s) else "";
  }
  var rate := Max(0.01, SafeNum(pct, 0.02));
  if Abs(SafeNum(income, 0.0)) > Largest || Abs(SafeNum(assets, 0.0)) > Largest || Abs(SafeNum(housing, 0.0)) > Largest ||
     Abs(SafeNum(debt, 0.0)) > Largest || Abs(SafeNum(limit, 500.0)) > Largest || ai + ta > Largest ||
     Round4(cl * rate) * 12.0 > Largest || md + mh + Round4(cl * rate) > Largest {
    return Outside;
  }
  if ai == 0.0 && ta == 0.0 && cl == 0.0 {
    return Empty("INSUFFICIENT_DATA", false, false, meth, 0.0, 0.0, 0.0, 0.0);
  }
  var mi := Round4(ai / 12.0);
  var ia := ai + ta;
  var young := years > 0 && years < 21;
  var needs := young && !co && ia < cl;
  var pay := Round4(cl * rate);
  var yearly := pay * 12.0;
  var byIncome := ia >= yearly && ai >= yearly * 0.5;
  var total := md + mh + pay;
  var dti := 999.0;
  if mi > 0.0 {
    dti := Round4(total / mi);
    Round4Twice(total / mi);
  }
  var byDti := dti <= DtiThreshold;
  var enough := byIncome;
  if meth == "dti" {
    enough := byDti;
  }
  var result := "SUFFICIENT";
  if needs {
    result := "REQUIRES_COSIGNER_UNDER_21";
  } else if !enough {
    result := "INSUFFICIENT";
  }
  o := Full(result, young, needs, co, meth, Round2(ai), Round2(ta), Round2(ia), Round2(mi), Round2(cl), Round2(pay),
    Round2(yearly), byIncome, Round2(mh), Round2(md), Round2(total), dti, byDti);
}

method TwinComputeFull(age: J, income: J, assets: J, housing: J, debt: J, limit: J, cosigner: J, methodName: J, pct: J) returns (o: Out)
{
  o := TwinCompute(age, income, assets, housing, debt, limit, cosigner, methodName, pct);
}

method AssertSpec(age: J, income: J, assets: J, housing: J, debt: J, limit: J, cosigner: J, methodName: J, pct: J)
{
  var o := TwinCompute(age, income, assets, housing, debt, limit, cosigner, methodName, pct);
  assert o.Outside? <==> Abs(SafeNum(income, 0.0)) > Largest || Abs(SafeNum(assets, 0.0)) > Largest || Abs(SafeNum(housing, 0.0)) > Largest || Abs(SafeNum(debt, 0.0)) > Largest || Abs(SafeNum(limit, 500.0)) > Largest || Max(0.0, SafeNum(income, 0.0)) + Max(0.0, SafeNum(assets, 0.0)) > Largest || Round4(Max(0.0, SafeNum(limit, 500.0)) * Max(0.01, SafeNum(pct, 0.02))) * 12.0 > Largest || Max(0.0, SafeNum(debt, 0.0)) + Max(0.0, SafeNum(housing, 0.0)) + Round4(Max(0.0, SafeNum(limit, 500.0)) * Max(0.01, SafeNum(pct, 0.02))) > Largest;
  assert !o.Outside? ==> (o.Empty? <==> Max(0.0, SafeNum(income, 0.0)) == 0.0 && Max(0.0, SafeNum(assets, 0.0)) == 0.0 && Max(0.0, SafeNum(limit, 500.0)) == 0.0);
  assert o.Empty? ==> o.ability_to_pay_result == "INSUFFICIENT_DATA";
  assert o.Empty? ==> o.under_21_restriction == false;
  assert o.Empty? ==> o.requires_cosigner == false;
  assert o.Empty? ==> o.annual_income == 0.0;
  assert o.Empty? ==> o.monthly_income == 0.0;
  assert o.Empty? ==> o.monthly_minimum_payment_est == 0.0;
  assert o.Empty? ==> o.dti_ratio == 0.0;
  assert !o.Outside? ==> o.method_used == (if !Truthy(methodName) then "income_assets" else if methodName.JS? then Trim(methodName.s) else "");
  assert o.Full? ==> o.under_21_restriction == (0 < (SafeNum(age, 30.0) + 0.5).Floor < 21);
  assert o.Full? ==> o.requires_cosigner == (o.under_21_restriction && !Truthy(cosigner) && Max(0.0, SafeNum(income, 0.0)) + Max(0.0, SafeNum(assets, 0.0)) < Max(0.0, SafeNum(limit, 500.0)));
  assert o.Full? ==> o.has_cosigner == Truthy(cosigner);
  assert o.Full? ==> o.annual_income == Round2(Max(0.0, SafeNum(income, 0.0)));
  assert o.Full? ==> o.total_assets == Round2(Max(0.0, SafeNum(assets, 0.0)));
  assert o.Full? ==> o.income_and_assets == Round2(Max(0.0, SafeNum(income, 0.0)) + Max(0.0, SafeNum(assets, 0.0)));
  assert o.Full? ==> o.monthly_income == Round2(Round4(Max(0.0, SafeNum(income, 0.0)) / 12.0));
  assert o.Full? ==> o.requested_credit_limit == Round2(Max(0.0, SafeNum(limit, 500.0)));
  assert o.Full? ==> o.monthly_minimum_payment_est == Round2(Round4(Max(0.0, SafeNum(limit, 500.0)) * Max(0.01, SafeNum(pct, 0.02))));
  assert o.Full? ==> o.annual_minimum_payments_est == Round2(Round4(Max(0.0, SafeNum(limit, 500.0)) * Max(0.01, SafeNum(pct, 0.02))) * 12.0);
  assert o.Full? ==> o.method_a_sufficient == (Max(0.0, SafeNum(income, 0.0)) + Max(0.0, SafeNum(assets, 0.0)) >= Round4(Max(0.0, SafeNum(limit, 500.0)) * Max(0.01, SafeNum(pct, 0.02))) * 12.0 && Max(0.0, SafeNum(income, 0.0)) >= Round4(Max(0.0, SafeNum(limit, 500.0)) * Max(0.01, SafeNum(pct, 0.02))) * 12.0 * 0.5);
  assert o.Full? ==> o.monthly_housing_payment == Round2(Max(0.0, SafeNum(housing, 0.0)));
  assert o.Full? ==> o.monthly_debt_obligations == Round2(Max(0.0, SafeNum(debt, 0.0)));
  assert o.Full? ==> o.total_monthly_obligations == Round2(Max(0.0, SafeNum(debt, 0.0)) + Max(0.0, SafeNum(housing, 0.0)) + Round4(Max(0.0, SafeNum(limit, 500.0)) * Max(0.01, SafeNum(pct, 0.02))));
  assert o.Full? ==> o.dti_ratio == (if Round4(Max(0.0, SafeNum(income, 0.0)) / 12.0) > 0.0 then Round4((Max(0.0, SafeNum(debt, 0.0)) + Max(0.0, SafeNum(housing, 0.0)) + Round4(Max(0.0, SafeNum(limit, 500.0)) * Max(0.01, SafeNum(pct, 0.02)))) / Round4(Max(0.0, SafeNum(income, 0.0)) / 12.0)) else 999.0);
  assert o.Full? ==> o.method_b_sufficient == (o.dti_ratio <= 0.45);
  assert o.Full? ==> o.ability_to_pay_result == (if o.requires_cosigner then "REQUIRES_COSIGNER_UNDER_21" else if (if o.method_used == "dti" then o.method_b_sufficient else o.method_a_sufficient) then "SUFFICIENT" else "INSUFFICIENT");
}
