// Target: art-219-qm-apr-apor-spread
// Dafny 4.11 exact-rational twin of compute(). Self-contained; no include.
// Exact arithmetic only.

const CITATION_SUB: seq<char> := "Reg Z §1026.43(e)(2)(vi)(E)-(F)"
const CITATION_FIRST: seq<char> := "Reg Z §1026.43(e)(2)(vi)(A)-(D); Dodd-Frank Act §1412; CFPB QM Rule Jan 2021; CFPB 2021 General QM Final Rule (FR 2020-28417)"
const REG_BASIS: seq<char> := "Reg Z §1026.43(e)(2)(vi) (QM spread test) and §1026.43(b)(4) (HPCT safe-harbor vs rebuttable presumption)"
const NOTE_TEXT: seq<char> := "APOR must be supplied by caller from FFIEC weekly APOR table (ffiec.gov/ratespread). This node does not bundle APOR data. 2026 loan-amount limits $137,958 and $82,775 per FR 2025-22773."
const NOTE_REFUSED: seq<char> := "The first-lien loan-size cutoff is version-pinned per year. Only years in available_years are supported; no QM verdict is issued for any other year."

// 2026 loan-amount limits: large 137,958 and small 82,775 (FR 2025-22773).
// Any other year is refused with year_not_in_table and issues no QM verdict.
function thresholdOf(lien: seq<char>, mfg: bool, loan: real): real
{
  if lien == "subordinate" then
    if loan >= 82775.0 then 3.5 else 6.5
  else if mfg && loan < 137958.0 then 6.5
  else if loan >= 137958.0 then 2.25
  else if loan >= 82775.0 then 3.5
  else 6.5
}

function basisOf(lien: seq<char>, mfg: bool, loan: real): seq<char>
{
  if lien == "subordinate" then
    if loan >= 82775.0 then "subordinate_lien_3.5pp" else "subordinate_lien_small_loan_6.5pp"
  else if mfg && loan < 137958.0 then "manufactured_housing_first_lien_6.5pp"
  else if loan >= 137958.0 then "first_lien_standard_2.25pp"
  else if loan >= 82775.0 then "first_lien_small_loan_3.5pp"
  else "first_lien_under_small_limit_6.5pp"
}

function hpctOf(lien: seq<char>): real
{
  if lien == "subordinate" then 3.5 else 1.5
}

datatype Out = Out(
  qm_status: seq<char>,
  general_qm_pass: bool,
  is_hpct: bool,
  spread_pct: real,
  apr_pct: real,
  apor_pct: real,
  lien_type: seq<char>,
  is_manufactured_housing: bool,
  loan_amount: real,
  year: int,
  applicable_threshold_pct: real,
  threshold_basis: seq<char>,
  hpct_threshold_pct: real,
  headroom_pct: real,
  flags_code: int,
  fr_citation: seq<char>,
  regulatory_basis: seq<char>,
  note: seq<char>,
  error: seq<char>,
  available_years: seq<int>
)

// Fail-closed refusal output for years without a loan-limit row.
function RefusedOut(year: int): Out
{
  Out("", false, false, 0.0, 0.0, 0.0, "", false, 0.0, year, 0.0, "", 0.0, 0.0, 0, "", "", NOTE_REFUSED, "year_not_in_table", [2026])
}

lemma ThresholdMonotoneInLoan(lien: seq<char>, mfg: bool, loan1: real, loan2: real)
  requires lien != "subordinate" && !mfg
  requires loan1 <= loan2
  ensures thresholdOf(lien, mfg, loan2) <= thresholdOf(lien, mfg, loan1)
{
  if loan1 >= 137958.0 {
    assert loan2 >= 137958.0;
    assert thresholdOf(lien, mfg, loan1) == 2.25;
    assert thresholdOf(lien, mfg, loan2) == 2.25;
  } else if loan2 >= 137958.0 {
    assert loan1 < 137958.0;
    assert thresholdOf(lien, mfg, loan1) == (if loan1 >= 82775.0 then 3.5 else 6.5);
    assert thresholdOf(lien, mfg, loan2) == 2.25;
  } else if loan1 >= 82775.0 {
    assert loan2 >= 82775.0 && loan2 < 137958.0;
    assert thresholdOf(lien, mfg, loan1) == 3.5;
    assert thresholdOf(lien, mfg, loan2) == 3.5;
  } else if loan2 >= 82775.0 {
    assert loan1 < 82775.0;
    assert thresholdOf(lien, mfg, loan1) == 6.5;
    assert thresholdOf(lien, mfg, loan2) == 3.5;
  } else {
    assert loan2 < 82775.0;
    assert thresholdOf(lien, mfg, loan1) == 6.5;
    assert thresholdOf(lien, mfg, loan2) == 6.5;
  }
}

lemma ThresholdIsOneOfThree(lien: seq<char>, mfg: bool, loan: real)
  requires loan >= 0.0
  ensures thresholdOf(lien, mfg, loan) == 2.25 || thresholdOf(lien, mfg, loan) == 3.5 || thresholdOf(lien, mfg, loan) == 6.5
{
  if lien == "subordinate" {
    if loan >= 82775.0 {
      assert thresholdOf(lien, mfg, loan) == 3.5;
    } else {
      assert thresholdOf(lien, mfg, loan) == 6.5;
    }
  } else if mfg && loan < 137958.0 {
    assert thresholdOf(lien, mfg, loan) == 6.5;
  } else if loan >= 137958.0 {
    assert thresholdOf(lien, mfg, loan) == 2.25;
  } else if loan >= 82775.0 {
    assert thresholdOf(lien, mfg, loan) == 3.5;
  } else {
    assert thresholdOf(lien, mfg, loan) == 6.5;
  }
}

lemma HpctAtMostThreshold(lien: seq<char>, mfg: bool, loan: real)
  requires loan >= 0.0
  ensures hpctOf(lien) <= thresholdOf(lien, mfg, loan)
{
  if lien == "subordinate" {
    if loan >= 82775.0 {
      assert hpctOf(lien) == 3.5 && thresholdOf(lien, mfg, loan) == 3.5;
    } else {
      assert hpctOf(lien) == 3.5 && thresholdOf(lien, mfg, loan) == 6.5;
    }
  } else if mfg && loan < 137958.0 {
    assert hpctOf(lien) == 1.5 && thresholdOf(lien, mfg, loan) == 6.5;
  } else if loan >= 137958.0 {
    assert hpctOf(lien) == 1.5 && thresholdOf(lien, mfg, loan) == 2.25;
  } else if loan >= 82775.0 {
    assert hpctOf(lien) == 1.5 && thresholdOf(lien, mfg, loan) == 3.5;
  } else {
    assert hpctOf(lien) == 1.5 && thresholdOf(lien, mfg, loan) == 6.5;
  }
}

lemma SubordinateLienPrecedence(mfg: bool, loan: real)
  requires loan >= 0.0
  ensures thresholdOf("subordinate", mfg, loan) == (if loan >= 82775.0 then 3.5 else 6.5)
  ensures hpctOf("subordinate") == 3.5
  ensures basisOf("subordinate", mfg, loan) == (if loan >= 82775.0 then "subordinate_lien_3.5pp" else "subordinate_lien_small_loan_6.5pp")
{
  if loan >= 82775.0 {
    assert thresholdOf("subordinate", mfg, loan) == 3.5;
    assert basisOf("subordinate", mfg, loan) == "subordinate_lien_3.5pp";
  } else {
    assert thresholdOf("subordinate", mfg, loan) == 6.5;
    assert basisOf("subordinate", mfg, loan) == "subordinate_lien_small_loan_6.5pp";
  }
}

method TwinCompute(
  apr: real, apor: real, loan_amount: real, year: int,
  lien_type: seq<char>, is_manufactured: bool
) returns (o: Out)
  // R0 refusal
  ensures o.year == year
  // R0 refusal
  ensures o.error == (if year == 2026 then "" else "year_not_in_table")
  // R0 refusal
  ensures o.available_years == [2026]
  // R0 refusal
  ensures o.note == (if year == 2026 then NOTE_TEXT else NOTE_REFUSED)
  // R0 refusal
  ensures year != 2026 ==> o == RefusedOut(year)
  // R2
  ensures year == 2026 ==> o.spread_pct == (((apr - apor) * 10000.0 + 0.5).Floor as real) / 10000.0
  // R1
  ensures year == 2026 ==> o.apr_pct == ((apr * 10000.0 + 0.5).Floor as real) / 10000.0
  // R1
  ensures year == 2026 ==> o.apor_pct == ((apor * 10000.0 + 0.5).Floor as real) / 10000.0
  // R3
  ensures year == 2026 ==> o.applicable_threshold_pct == thresholdOf(lien_type, is_manufactured, loan_amount)
  // R3
  ensures year == 2026 ==> o.threshold_basis == basisOf(lien_type, is_manufactured, loan_amount)
  // R5
  ensures year == 2026 ==> o.hpct_threshold_pct == hpctOf(lien_type)
  // R4
  ensures year == 2026 ==> o.general_qm_pass == (o.spread_pct < thresholdOf(lien_type, is_manufactured, loan_amount) - 0.00001)
  // R5
  ensures year == 2026 ==> o.is_hpct == (o.spread_pct >= hpctOf(lien_type) - 0.00001)
  // R6
  ensures year == 2026 ==> o.qm_status == (if !o.general_qm_pass then "general_qm_fail" else if o.is_hpct then "general_qm_rebuttable_presumption" else "general_qm_safe_harbor")
  // R7
  ensures year == 2026 ==> o.headroom_pct == (((thresholdOf(lien_type, is_manufactured, loan_amount) - o.spread_pct) * 10000.0 + 0.5).Floor as real) / 10000.0
  // R8
  ensures year == 2026 ==> o.lien_type == lien_type
  // R8
  ensures year == 2026 ==> o.is_manufactured_housing == is_manufactured
  // R8
  ensures year == 2026 ==> o.loan_amount == ((loan_amount * 100.0 + 0.5).Floor as real) / 100.0
  // R8
  ensures year == 2026 ==> o.year == year
  // R9
  ensures year == 2026 ==> o.flags_code == (if !o.general_qm_pass then 1 else 0) + (if o.is_hpct then 2 else 0) + (if o.qm_status == "general_qm_rebuttable_presumption" then 4 else 0)
  // R10
  ensures year == 2026 ==> o.fr_citation == (if lien_type == "subordinate" then CITATION_SUB else CITATION_FIRST)
  // R10
  ensures year == 2026 ==> o.regulatory_basis == REG_BASIS
{
  if year != 2026 {
    o := RefusedOut(year);
  } else {
    var spread: real := (((apr - apor) * 10000.0 + 0.5).Floor as real) / 10000.0;
    var thr: real := thresholdOf(lien_type, is_manufactured, loan_amount);
    var hpctThr: real := hpctOf(lien_type);
    var pass: bool := spread < thr - 0.00001;
    var hpct: bool := spread >= hpctThr - 0.00001;
    var status: seq<char> := if !pass then "general_qm_fail"
      else if hpct then "general_qm_rebuttable_presumption" else "general_qm_safe_harbor";
    var head: real := (((thr - spread) * 10000.0 + 0.5).Floor as real) / 10000.0;
    var code: int := (if !pass then 1 else 0) + (if hpct then 2 else 0)
      + (if status == "general_qm_rebuttable_presumption" then 4 else 0);
    o := Out(status, pass, hpct, spread,
             ((apr * 10000.0 + 0.5).Floor as real) / 10000.0,
             ((apor * 10000.0 + 0.5).Floor as real) / 10000.0,
             lien_type, is_manufactured,
             ((loan_amount * 100.0 + 0.5).Floor as real) / 100.0,
             year, thr, basisOf(lien_type, is_manufactured, loan_amount), hpctThr,
             head, code,
             if lien_type == "subordinate" then CITATION_SUB else CITATION_FIRST,
             REG_BASIS, NOTE_TEXT, "", [2026]);
  }
}

method TwinComputeFull(
  apr: real, apor: real, loan_amount: real, year: int,
  lien_type: seq<char>, is_manufactured: bool
) returns (o: Out)
{
  o := TwinCompute(apr, apor, loan_amount, year, lien_type, is_manufactured);
}

method AssertSpec(
  apr: real, apor: real, loan_amount: real, year: int,
  lien_type: seq<char>, is_manufactured: bool
)
{
  var o := TwinCompute(apr, apor, loan_amount, year, lien_type, is_manufactured);
  assert o.year == year;
  assert o.error == (if year == 2026 then "" else "year_not_in_table");
  assert o.available_years == [2026];
  assert o.note == (if year == 2026 then NOTE_TEXT else NOTE_REFUSED);
  if year == 2026 {
    assert o.spread_pct == (((apr - apor) * 10000.0 + 0.5).Floor as real) / 10000.0;
    assert o.apr_pct == ((apr * 10000.0 + 0.5).Floor as real) / 10000.0;
    assert o.apor_pct == ((apor * 10000.0 + 0.5).Floor as real) / 10000.0;
    assert o.applicable_threshold_pct == thresholdOf(lien_type, is_manufactured, loan_amount);
    assert o.threshold_basis == basisOf(lien_type, is_manufactured, loan_amount);
    assert o.hpct_threshold_pct == hpctOf(lien_type);
    assert o.general_qm_pass == (o.spread_pct < thresholdOf(lien_type, is_manufactured, loan_amount) - 0.00001);
    assert o.is_hpct == (o.spread_pct >= hpctOf(lien_type) - 0.00001);
    assert o.qm_status == (if !o.general_qm_pass then "general_qm_fail" else if o.is_hpct then "general_qm_rebuttable_presumption" else "general_qm_safe_harbor");
    assert o.headroom_pct == (((thresholdOf(lien_type, is_manufactured, loan_amount) - o.spread_pct) * 10000.0 + 0.5).Floor as real) / 10000.0;
    assert o.lien_type == lien_type;
    assert o.is_manufactured_housing == is_manufactured;
    assert o.loan_amount == ((loan_amount * 100.0 + 0.5).Floor as real) / 100.0;
    assert o.flags_code == (if !o.general_qm_pass then 1 else 0) + (if o.is_hpct then 2 else 0) + (if o.qm_status == "general_qm_rebuttable_presumption" then 4 else 0);
    assert o.fr_citation == (if lien_type == "subordinate" then CITATION_SUB else CITATION_FIRST);
    assert o.regulatory_basis == REG_BASIS;
  } else {
    assert o == RefusedOut(year);
  }
}

// R3/R10 - exact ladder edges, including precedence and the inclusive cutoff.
method ThresholdLadder() returns (sub: real, mfg: real, big: real, small: real,
                                  subB: seq<char>, bigB: seq<char>, smallB: seq<char>)
  ensures sub == 3.5 && mfg == 2.25 && big == 2.25 && small == 3.5
  ensures subB == "subordinate_lien_3.5pp"
  ensures bigB == "first_lien_standard_2.25pp"
  ensures smallB == "first_lien_small_loan_3.5pp"
{
  var a := TwinCompute(5.0, 5.0, 200000.0, 2026, "subordinate", true);
  var b := TwinCompute(5.0, 5.0, 200000.0, 2026, "first", true);
  var c := TwinCompute(5.0, 5.0, 137958.0, 2026, "first", false);
  var d := TwinCompute(5.0, 5.0, 137957.99, 2026, "first", false);
  sub := a.applicable_threshold_pct; mfg := b.applicable_threshold_pct;
  big := c.applicable_threshold_pct; small := d.applicable_threshold_pct;
  subB := a.threshold_basis; bigB := c.threshold_basis; smallB := d.threshold_basis;
}

// Current (A)-(F) ladder: manufactured-home first lien below large is (D);
// at or above large it falls to (A); both lien types split at the small limit.
method ThresholdLadderAllTiers()
{
  var a := TwinCompute(5.0, 5.0, 200000.0, 2026, "subordinate", false);
  assert a.applicable_threshold_pct == 3.5 && a.threshold_basis == "subordinate_lien_3.5pp";
  var b := TwinCompute(5.0, 5.0, 100000.0, 2026, "first", true);
  assert b.applicable_threshold_pct == 6.5 && b.threshold_basis == "manufactured_housing_first_lien_6.5pp";
  var c := TwinCompute(5.0, 5.0, 82775.0, 2026, "first", false);
  assert c.applicable_threshold_pct == 3.5 && c.threshold_basis == "first_lien_small_loan_3.5pp";
  var d := TwinCompute(5.0, 5.0, 82774.0, 2026, "first", false);
  assert d.applicable_threshold_pct == 6.5 && d.threshold_basis == "first_lien_under_small_limit_6.5pp";
  var e := TwinCompute(5.0, 5.0, 82775.0, 2026, "subordinate", false);
  assert e.applicable_threshold_pct == 3.5 && e.threshold_basis == "subordinate_lien_3.5pp";
  var f := TwinCompute(5.0, 5.0, 82774.0, 2026, "subordinate", false);
  assert f.applicable_threshold_pct == 6.5 && f.threshold_basis == "subordinate_lien_small_loan_6.5pp";
  var g := TwinCompute(5.0, 5.0, 450000.0, 2027, "first", false);
  assert g.error == "year_not_in_table" && g.year == 2027 && g.available_years == [2026] && g.note == NOTE_REFUSED;
  assert g == RefusedOut(2027);
}

// Contract consumer: every postcondition is asserted on arbitrary inputs.
method TwinPostconditionConsumer(
  apr: real, apor: real, loan_amount: real, year: int,
  lien_type: seq<char>, is_manufactured: bool
)
{
  var o := TwinCompute(apr, apor, loan_amount, year, lien_type, is_manufactured);
  assert o.year == year;
  assert o.error == (if year == 2026 then "" else "year_not_in_table");
  assert o.available_years == [2026];
  assert o.note == (if year == 2026 then NOTE_TEXT else NOTE_REFUSED);
  if year == 2026 {
    assert o.spread_pct == (((apr - apor) * 10000.0 + 0.5).Floor as real) / 10000.0;
    assert o.apr_pct == ((apr * 10000.0 + 0.5).Floor as real) / 10000.0;
    assert o.apor_pct == ((apor * 10000.0 + 0.5).Floor as real) / 10000.0;
    assert o.applicable_threshold_pct == thresholdOf(lien_type, is_manufactured, loan_amount);
    assert o.threshold_basis == basisOf(lien_type, is_manufactured, loan_amount);
    assert o.hpct_threshold_pct == hpctOf(lien_type);
    assert o.general_qm_pass == (o.spread_pct < thresholdOf(lien_type, is_manufactured, loan_amount) - 0.00001);
    assert o.is_hpct == (o.spread_pct >= hpctOf(lien_type) - 0.00001);
    assert o.qm_status == (if !o.general_qm_pass then "general_qm_fail" else if o.is_hpct then "general_qm_rebuttable_presumption" else "general_qm_safe_harbor");
    assert o.headroom_pct == (((thresholdOf(lien_type, is_manufactured, loan_amount) - o.spread_pct) * 10000.0 + 0.5).Floor as real) / 10000.0;
    assert o.lien_type == lien_type;
    assert o.is_manufactured_housing == is_manufactured;
    assert o.loan_amount == ((loan_amount * 100.0 + 0.5).Floor as real) / 100.0;
    assert o.flags_code == (if !o.general_qm_pass then 1 else 0) + (if o.is_hpct then 2 else 0) + (if o.qm_status == "general_qm_rebuttable_presumption" then 4 else 0);
    assert o.fr_citation == (if lien_type == "subordinate" then CITATION_SUB else CITATION_FIRST);
    assert o.regulatory_basis == REG_BASIS;
  } else {
    assert o == RefusedOut(year);
  }
}

method ConcreteConsumer()
{
  var a := TwinCompute(7.25, 5.0, 200000.0, 2026, "first", false);
  assert a.spread_pct == 2.25 && !a.general_qm_pass && a.is_hpct;
  assert a.qm_status == "general_qm_fail" && a.applicable_threshold_pct == 2.25;
  var b := TwinCompute(7.2499, 5.0, 200000.0, 2026, "first", false);
  assert b.general_qm_pass && b.is_hpct;
  assert b.qm_status == "general_qm_rebuttable_presumption";
  var c := TwinCompute(6.0, 5.0, 200000.0, 2026, "first", false);
  assert c.general_qm_pass && !c.is_hpct && c.qm_status == "general_qm_safe_harbor";
  var s, m, g, sm, sb, gb, sbl := ThresholdLadder();
  assert s == 3.5 && m == 2.25 && g == 2.25 && sm == 3.5;
  assert sb == "subordinate_lien_3.5pp";
  assert gb == "first_lien_standard_2.25pp" && sbl == "first_lien_small_loan_3.5pp";
  ThresholdLadderAllTiers();
}

// ===========================================================================
// RAW LAYER (part 507). Everything below is additive. TwinCompute takes
// values that compute() derives from raw JSON, so the old boundary performed
// kernel decisions. TwinComputeRaw takes the raw JSON shapes and performs
// every coercion, default, token test, boolean test and rounding in Dafny.
// ===========================================================================

// A JSON value as it reaches the kernel. JMissing is an absent key and is
// distinct from JNull because Number(undefined) is NaN while Number(null) is 0.
datatype JVal =
  | JMissing
  | JNull
  | JBool(b: bool)
  | JNum(n: real)
  | JStr(s: seq<char>)
  | JArr(items: seq<JVal>)
  | JObj
  | JNaN
  | JInf

// A coerced number. RNaN is every value the kernel turns into NaN.
datatype RNum = RFinite(v: real) | RNaN

function IsDigit(c: char): bool
{
  '0' <= c && c <= '9'
}

function DigitVal(c: char): real
{
  if c == '0' then 0.0 else if c == '1' then 1.0 else if c == '2' then 2.0
  else if c == '3' then 3.0 else if c == '4' then 4.0 else if c == '5' then 5.0
  else if c == '6' then 6.0 else if c == '7' then 7.0 else if c == '8' then 8.0
  else 9.0
}

function IsSpace(c: char): bool
{
  (9 <= (c as int) <= 13) || (c as int) == 32 || (c as int) == 160 || (c as int) == 5760 || (8192 <= (c as int) <= 8202) || (c as int) == 8232 || (c as int) == 8233 || (c as int) == 8239 || (c as int) == 8287 || (c as int) == 12288 || (c as int) == 65279
}

function {:fuel 4} TrimLeft(s: seq<char>): seq<char>
  decreases s
{
  if |s| == 0 then s
  else if IsSpace(s[0]) then TrimLeft(s[1..])
  else s
}

function {:fuel 4} TrimRight(s: seq<char>): seq<char>
  decreases s
{
  if |s| == 0 then s
  else if IsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1])
  else s
}

function Trim(s: seq<char>): seq<char>
{
  TrimRight(TrimLeft(s))
}

datatype NRes = NFin(value: real) | NNotFin

function IsDigC(c: char): bool { '0' <= c <= '9' }
function DigVal(c: char): int { c as int - 48 }

function AllDig(s: seq<char>): bool
{
  forall i :: 0 <= i < |s| ==> IsDigC(s[i])
}

function {:fuel 40} DVal(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0 else DVal(s[..|s| - 1]) * 10 + DigVal(s[|s| - 1])
}

function DotPos(s: seq<char>): int
  decreases |s|
  ensures -1 <= DotPos(s) < |s|
{
  if |s| == 0 then -1
  else if s[0] == '.' then 0
  else
    var r := DotPos(s[1..]);
    if r < 0 then -1 else r + 1
}

function EPos(s: seq<char>): int
  decreases |s|
  ensures -1 <= EPos(s) < |s|
{
  if |s| == 0 then -1
  else if s[0] == 'e' || s[0] == 'E' then 0
  else
    var r := EPos(s[1..]);
    if r < 0 then -1 else r + 1
}

function Pow10(n: nat): real
  decreases n
{
  if n == 0 then 1.0 else 10.0 * Pow10(n - 1)
}

function Recip10(n: nat): real
  decreases n
{
  if n == 0 then 1.0 else 0.1 * Recip10(n - 1)
}

function MantValidU(s: seq<char>): bool
{
  var p := DotPos(s);
  if p < 0 then |s| > 0 && AllDig(s)
  else AllDig(s[..p]) && AllDig(s[p + 1..]) && |s| > 1
}

function MantValU(s: seq<char>): real
{
  var p := DotPos(s);
  if p < 0 then DVal(s) as real
  else
    var ip := s[..p];
    var fp := s[p + 1..];
    (DVal(ip) as real) + (DVal(fp) as real) * Recip10(|fp|)
}

function MantBody(s: seq<char>): seq<char>
{
  if |s| > 0 && (s[0] == '-' || s[0] == '+') then s[1..] else s
}

function MantValid(s: seq<char>): bool
{
  MantValidU(MantBody(s))
}

function MantVal(s: seq<char>): real
{
  var sign := if |s| > 0 && s[0] == '-' then -1.0 else 1.0;
  sign * MantValU(MantBody(s))
}

function ExpVal(s: seq<char>): int
{
  if |s| > 0 && s[0] == '+' then DVal(s[1..])
  else if |s| > 0 && s[0] == '-' then -DVal(s[1..])
  else DVal(s)
}

// Magnitudes past the largest double read as not finite.
function ToDouble(x: real): NRes
{
  if x >= 179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0 || x <= -179769313486231580793728971405303415079934132710037826936173778980444968292764750946649017977587207096330286416692887910946555547851940402630657488671505820681908902000708383676273854845817711531764475730270069855571366959622842914819860834936475292719074168444365510704342711559699508093042880177904174497792.0 then NNotFin else NFin(x)
}

function ParseDec(s: seq<char>): NRes
{
  var e := EPos(s);
  if e < 0 then
    if MantValid(s) then NFin(MantVal(s)) else NNotFin
  else
    var mt := s[..e];
    var et := s[e + 1..];
    if !MantValid(mt) then NNotFin
    else if |et| == 0 then NNotFin
    else
      var es := if et[0] == '+' || et[0] == '-' then et[1..] else et;
      if |es| == 0 || !AllDig(es) then NNotFin
      else
        var ex := ExpVal(et);
        if ex > 400 then NNotFin
        else if ex < -400 then NFin(0.0)
        else ToDouble(MantVal(mt) * (if ex >= 0 then Pow10(ex as nat) else Recip10((-ex) as nat)))
}

function IsHexC(c: char): bool
{
  IsDigC(c) || ('a' <= c && c <= 'f') || ('A' <= c && c <= 'F')
}

function AllHex(s: seq<char>): bool
{
  forall i :: 0 <= i < |s| ==> IsHexC(s[i])
}

function HexValC(c: char): int
{
  if IsDigC(c) then DigVal(c) else if 'a' <= c && c <= 'f' then c as int - 87 else c as int - 55
}

function {:fuel 40} HexVal(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0 else HexVal(s[..|s| - 1]) * 16 + HexValC(s[|s| - 1])
}

function AllIn(s: seq<char>, lo: char, hi: char): bool
{
  forall i :: 0 <= i < |s| ==> lo <= s[i] <= hi
}

function {:fuel 40} BaseVal(s: seq<char>, base: int): int
  decreases |s|
{
  if |s| == 0 then 0 else BaseVal(s[..|s| - 1], base) * base + (s[|s| - 1] as int - 48)
}

function {:opaque} ParseStr(s: seq<char>): NRes
{
  var t := Trim(s);
  if |t| == 0 then NFin(0.0)
  else if t == "Infinity" || t == "+Infinity" || t == "-Infinity" || t == "NaN" then NNotFin
  else if |t| > 2 && t[0] == '0' && (t[1] == 'x' || t[1] == 'X') then
    if AllHex(t[2..]) then NFin(HexVal(t[2..]) as real) else NNotFin
  else if |t| > 2 && t[0] == '0' && (t[1] == 'o' || t[1] == 'O') then
    if AllIn(t[2..], '0', '7') then NFin(BaseVal(t[2..], 8) as real) else NNotFin
  else if |t| > 2 && t[0] == '0' && (t[1] == 'b' || t[1] == 'B') then
    if AllIn(t[2..], '0', '1') then NFin(BaseVal(t[2..], 2) as real) else NNotFin
  else ParseDec(t)
}

// Number(text).
function CoerceText(s: seq<char>): RNum
{
  var n := ParseStr(s);
  if n.NFin? then RFinite(n.value) else RNaN
}

// Number([x]) reads the text of the single element.
function ElemNum(v: JVal): RNum
  decreases v
{
  match v
  case JMissing => RFinite(0.0)
  case JNull => RFinite(0.0)
  case JNum(n) => RFinite(n)
  case JStr(s) => CoerceText(s)
  case JArr(items) => if |items| == 0 then RFinite(0.0) else if |items| == 1 then ElemNum(items[0]) else RNaN
  case JBool(_) => RNaN
  case JObj => RNaN
  case JNaN => RNaN
  case JInf => RNaN
}

// Number(v): numbers, booleans and null coerce; absent keys do not.
function CoerceNum(v: JVal): RNum
{
  match v
  case JNum(n) => RFinite(n)
  case JBool(b) => RFinite((if b then 1.0 else 0.0))
  case JNull => RFinite(0.0)
  case JStr(s) => CoerceText(s)
  case JMissing => RNaN
  case JArr(items) => if |items| == 0 then RFinite(0.0) else if |items| == 1 then ElemNum(items[0]) else RNaN
  case JObj => RNaN
  case JNaN => RNaN
  case JInf => RNaN
}

// Values outside what the model covers: infinite values and magnitudes past
// the largest exactly counted integer.
function Huge(v: JVal): bool
{
  v.JInf? ||
  (v.JStr? && (Trim(v.s) == "Infinity" || Trim(v.s) == "+Infinity" || Trim(v.s) == "-Infinity")) ||
  (var n := CoerceNum(v); n.RFinite? && (n.v > 9007199254740991.0 || n.v < -9007199254740991.0))
}

function RFin(n: RNum): bool
{
  match n
  case RFinite(x) => true
  case RNaN => false
}

function RValOf(n: RNum): real
{
  match n
  case RFinite(x) => x
  case RNaN => 0.0
}

// safeNum(v, def): Number(v) with the finite test and the kernel default.
function SafeNum(v: JVal, def: real): real
{
  var n := CoerceNum(v);
  if RFin(n) then RValOf(n) else def
}

// Boolean(pp.is_manufactured_housing).
function RawBool(v: JVal): bool
{
  match v
  case JMissing => false
  case JNull => false
  case JBool(b) => b
  case JNum(n) => n != 0.0
  case JStr(s) => |s| > 0
  case JArr(items) => true
  case JObj => true
  case JNaN => false
  case JInf => true
}

// pp.lien_type === 'subordinate' ? 'subordinate' : 'first'.
function RawLien(v: JVal): seq<char>
{
  match v
  case JStr(s) => if s == "subordinate" then "subordinate" else "first"
  case _ => "first"
}

// Math.round(safeNum(pp.year, 2026)), exact over Dafny reals.
function RawYear(v: JVal): int
{
  (SafeNum(v, 2026.0) + 0.5).Floor
}

method TwinComputeRaw(
  aprRaw: JVal, aporRaw: JVal, loanRaw: JVal, yearRaw: JVal,
  lienRaw: JVal, mfgRaw: JVal
) returns (o: Out, outside: bool)
  ensures outside == (Huge(aprRaw) || Huge(aporRaw) || Huge(loanRaw) || Huge(yearRaw))
  // SPEC R0
  ensures o.year == RawYear(yearRaw)
  // SPEC R0
  ensures o.error == (if RawYear(yearRaw) == 2026 then "" else "year_not_in_table")
  // SPEC R0
  ensures o.available_years == [2026]
  // SPEC R0
  ensures o.note == (if RawYear(yearRaw) == 2026 then NOTE_TEXT else NOTE_REFUSED)
  // SPEC R0
  ensures RawYear(yearRaw) != 2026 ==> o == RefusedOut(RawYear(yearRaw))
  // SPEC R1
  ensures RawYear(yearRaw) == 2026 ==> o.apr_pct == ((SafeNum(aprRaw, 0.0) * 10000.0 + 0.5).Floor as real) / 10000.0
  // SPEC R1
  ensures RawYear(yearRaw) == 2026 ==> o.apor_pct == ((SafeNum(aporRaw, 0.0) * 10000.0 + 0.5).Floor as real) / 10000.0
  // SPEC R2
  ensures RawYear(yearRaw) == 2026 ==> o.spread_pct == (((SafeNum(aprRaw, 0.0) - SafeNum(aporRaw, 0.0)) * 10000.0 + 0.5).Floor as real) / 10000.0
  // SPEC R3
  ensures RawYear(yearRaw) == 2026 ==> o.applicable_threshold_pct == thresholdOf(RawLien(lienRaw), RawBool(mfgRaw), SafeNum(loanRaw, 0.0))
  // SPEC R3
  ensures RawYear(yearRaw) == 2026 ==> o.threshold_basis == basisOf(RawLien(lienRaw), RawBool(mfgRaw), SafeNum(loanRaw, 0.0))
  // SPEC R5
  ensures RawYear(yearRaw) == 2026 ==> o.hpct_threshold_pct == hpctOf(RawLien(lienRaw))
  // SPEC R4
  ensures RawYear(yearRaw) == 2026 ==> o.general_qm_pass == (o.spread_pct < thresholdOf(RawLien(lienRaw), RawBool(mfgRaw), SafeNum(loanRaw, 0.0)) - 0.00001)
  // SPEC R5
  ensures RawYear(yearRaw) == 2026 ==> o.is_hpct == (o.spread_pct >= hpctOf(RawLien(lienRaw)) - 0.00001)
  // SPEC R6
  ensures RawYear(yearRaw) == 2026 ==> o.qm_status == (if !o.general_qm_pass then "general_qm_fail" else if o.is_hpct then "general_qm_rebuttable_presumption" else "general_qm_safe_harbor")
  // SPEC R7
  ensures RawYear(yearRaw) == 2026 ==> o.headroom_pct == (((thresholdOf(RawLien(lienRaw), RawBool(mfgRaw), SafeNum(loanRaw, 0.0)) - o.spread_pct) * 10000.0 + 0.5).Floor as real) / 10000.0
  // SPEC R8
  ensures RawYear(yearRaw) == 2026 ==> o.lien_type == RawLien(lienRaw)
  // SPEC R8
  ensures RawYear(yearRaw) == 2026 ==> o.is_manufactured_housing == RawBool(mfgRaw)
  // SPEC R8
  ensures RawYear(yearRaw) == 2026 ==> o.loan_amount == ((SafeNum(loanRaw, 0.0) * 100.0 + 0.5).Floor as real) / 100.0
  // SPEC R8
  ensures RawYear(yearRaw) == 2026 ==> o.year == RawYear(yearRaw)
  // SPEC R9
  ensures RawYear(yearRaw) == 2026 ==> o.flags_code == (if !o.general_qm_pass then 1 else 0) + (if o.is_hpct then 2 else 0) + (if o.qm_status == "general_qm_rebuttable_presumption" then 4 else 0)
  // SPEC R10
  ensures RawYear(yearRaw) == 2026 ==> o.fr_citation == (if RawLien(lienRaw) == "subordinate" then CITATION_SUB else CITATION_FIRST)
  // SPEC R10
  ensures RawYear(yearRaw) == 2026 ==> o.regulatory_basis == REG_BASIS
{
  o := TwinCompute(
    SafeNum(aprRaw, 0.0),
    SafeNum(aporRaw, 0.0),
    SafeNum(loanRaw, 0.0),
    RawYear(yearRaw),
    RawLien(lienRaw),
    RawBool(mfgRaw)
  );
  outside := Huge(aprRaw) || Huge(aporRaw) || Huge(loanRaw) || Huge(yearRaw);
}

method TwinRawPostconditionConsumer(
  aprRaw: JVal, aporRaw: JVal, loanRaw: JVal, yearRaw: JVal,
  lienRaw: JVal, mfgRaw: JVal
)
{
  var o, o_out := TwinComputeRaw(aprRaw, aporRaw, loanRaw, yearRaw, lienRaw, mfgRaw);
  assert o.year == RawYear(yearRaw);
  assert o.error == (if RawYear(yearRaw) == 2026 then "" else "year_not_in_table");
  assert o.available_years == [2026];
  assert o.note == (if RawYear(yearRaw) == 2026 then NOTE_TEXT else NOTE_REFUSED);
  if RawYear(yearRaw) == 2026 {
    assert o.apr_pct == ((SafeNum(aprRaw, 0.0) * 10000.0 + 0.5).Floor as real) / 10000.0;
    assert o.apor_pct == ((SafeNum(aporRaw, 0.0) * 10000.0 + 0.5).Floor as real) / 10000.0;
    assert o.spread_pct == (((SafeNum(aprRaw, 0.0) - SafeNum(aporRaw, 0.0)) * 10000.0 + 0.5).Floor as real) / 10000.0;
    assert o.applicable_threshold_pct == thresholdOf(RawLien(lienRaw), RawBool(mfgRaw), SafeNum(loanRaw, 0.0));
    assert o.threshold_basis == basisOf(RawLien(lienRaw), RawBool(mfgRaw), SafeNum(loanRaw, 0.0));
    assert o.hpct_threshold_pct == hpctOf(RawLien(lienRaw));
    assert o.general_qm_pass == (o.spread_pct < thresholdOf(RawLien(lienRaw), RawBool(mfgRaw), SafeNum(loanRaw, 0.0)) - 0.00001);
    assert o.is_hpct == (o.spread_pct >= hpctOf(RawLien(lienRaw)) - 0.00001);
    assert o.qm_status == (if !o.general_qm_pass then "general_qm_fail" else if o.is_hpct then "general_qm_rebuttable_presumption" else "general_qm_safe_harbor");
    assert o.headroom_pct == (((thresholdOf(RawLien(lienRaw), RawBool(mfgRaw), SafeNum(loanRaw, 0.0)) - o.spread_pct) * 10000.0 + 0.5).Floor as real) / 10000.0;
    assert o.lien_type == RawLien(lienRaw);
    assert o.is_manufactured_housing == RawBool(mfgRaw);
    assert o.loan_amount == ((SafeNum(loanRaw, 0.0) * 100.0 + 0.5).Floor as real) / 100.0;
    assert o.flags_code == (if !o.general_qm_pass then 1 else 0) + (if o.is_hpct then 2 else 0) + (if o.qm_status == "general_qm_rebuttable_presumption" then 4 else 0);
    assert o.fr_citation == (if RawLien(lienRaw) == "subordinate" then CITATION_SUB else CITATION_FIRST);
    assert o.regulatory_basis == REG_BASIS;
  } else {
    assert o == RefusedOut(RawYear(yearRaw));
  }
}

lemma TextPaddedFive()
  ensures CoerceText(" 5 ") == RFinite(5.0)
{
  reveal ParseStr();
  assert Trim(" 5 ") == "5";
  assert EPos("5") == -1 && MantBody("5") == "5" && DotPos("5") == -1 && DVal("5") == 5;
  assert ParseStr(" 5 ") == NFin(5.0);
}

lemma TextNoNumber()
  ensures CoerceText("nope") == RNaN
{
  reveal ParseStr();
  assert Trim("nope") == "nope" && EPos("nope") == 3 && "nope"[..3] == "nop";
  assert MantBody("nop") == "nop" && DotPos("nop") == -1 && !IsDigC("nop"[0]) && !MantValid("nop");
  assert ParseStr("nope") == NNotFin;
}

lemma TextFive()
  ensures CoerceText("5") == RFinite(5.0)
{
  reveal ParseStr();
  assert Trim("5") == "5" && EPos("5") == -1 && MantBody("5") == "5" && DotPos("5") == -1 && DVal("5") == 5;
  assert ParseStr("5") == NFin(5.0);
}

lemma TextYear()
  ensures CoerceText("2026") == RFinite(2026.0)
{
  reveal ParseStr();
  assert Trim("2026") == "2026" && EPos("2026") == -1 && MantBody("2026") == "2026" && DotPos("2026") == -1;
  assert "2026"[..3] == "202" && "202"[..2] == "20" && "20"[..1] == "2" && DVal("2026") == 2026;
  assert ParseStr("2026") == NFin(2026.0);
}

lemma TextRate()
  ensures CoerceText("7.25") == RFinite(7.25)
{
  reveal ParseStr();
  assert Trim("7.25") == "7.25" && EPos("7.25") == -1 && MantBody("7.25") == "7.25";
  assert DotPos("7.25") == 1 && "7.25"[..1] == "7" && "7.25"[2..] == "25";
  assert "25"[..1] == "2" && DVal("7") == 7 && DVal("25") == 25 && Recip10(2) == 0.01;
  assert ParseStr("7.25") == NFin(7.25);
}

method ConcreteTextConsumer()
{
  // Numeric strings go through Number(text) inside Dafny, and the lien token
  // is a strict comparison, so a non-exact token falls back to first.
  TextPaddedFive();
  TextNoNumber();
  TextFive();
  TextYear();
  TextRate();
  var g, g_out := TwinComputeRaw(JStr("7.25"), JStr("5"), JStr("200000"), JStr("2026"), JStr("Subordinate"), JStr(""));
  assert SafeNum(JStr("7.25"), 0.0) == 7.25;
  assert RawLien(JStr("Subordinate")) == "first" && !RawBool(JStr(""));
  assert g.spread_pct == 2.25 && g.lien_type == "first" && g.year == 2026;
}

method ConcreteRawConsumer()
{
  // Sample style vector: first lien, large loan, spread exactly at 2.25.
  var a, a_out := TwinComputeRaw(JNum(7.25), JNum(5.0), JNum(200000.0), JNum(2026.0), JStr("first"), JBool(false));
  assert RawYear(JNum(2026.0)) == 2026;
  // Concrete reduction facts for this sample, added so the solver can
  // evaluate the raw postconditions at this worked-example call site.
  assert SafeNum(JNum(7.25), 0.0) == 7.25;
  assert SafeNum(JNum(5.0), 0.0) == 5.0;
  assert SafeNum(JNum(200000.0), 0.0) == 200000.0;
  assert RawLien(JStr("first")) == "first";
  assert RawBool(JBool(false)) == false;
  assert (7.25 - 5.0) * 10000.0 + 0.5 == 22500.5;
  assert ((22500.5).Floor as real) == 22500.0;
  assert (((7.25 - 5.0) * 10000.0 + 0.5).Floor as real) / 10000.0 == 2.25;
  assert ((((SafeNum(JNum(7.25), 0.0) - SafeNum(JNum(5.0), 0.0)) * 10000.0 + 0.5).Floor as real) / 10000.0) == 2.25;
  assert thresholdOf("first", false, 200000.0) == 2.25;
  assert hpctOf("first") == 1.5;
  assert a.spread_pct == (((SafeNum(JNum(7.25), 0.0) - SafeNum(JNum(5.0), 0.0)) * 10000.0 + 0.5).Floor as real) / 10000.0;
  assert a.spread_pct == 2.25 && !a.general_qm_pass && a.is_hpct;
  assert a.qm_status == "general_qm_fail" && a.applicable_threshold_pct == 2.25;
  assert a.lien_type == "first" && !a.is_manufactured_housing && a.year == 2026;

  // Just below the pass edge, still HPCT.
  var b, b_out := TwinComputeRaw(JNum(7.2499), JNum(5.0), JNum(200000.0), JNum(2026.0), JStr("first"), JBool(false));
  assert b.general_qm_pass && b.is_hpct;
  assert b.qm_status == "general_qm_rebuttable_presumption";

  // Safe harbor.
  var c, c_out := TwinComputeRaw(JNum(6.0), JNum(5.0), JNum(200000.0), JNum(2026.0), JStr("first"), JBool(false));
  assert c.general_qm_pass && !c.is_hpct && c.qm_status == "general_qm_safe_harbor";

  // Every field missing: the three numeric defaults are 0, the year default
  // is 2026, a missing lien token falls back to first, and Boolean of missing
  // is false. The under-small-limit branch gives 6.5.
  var d, d_out := TwinComputeRaw(JMissing, JMissing, JMissing, JMissing, JMissing, JMissing);
  assert SafeNum(JMissing, 0.0) == 0.0 && RawYear(JMissing) == 2026;
  assert RawLien(JMissing) == "first" && !RawBool(JMissing);
  assert d.spread_pct == 0.0 && d.applicable_threshold_pct == 6.5;
  assert d.threshold_basis == "first_lien_under_small_limit_6.5pp";
  assert d.general_qm_pass && !d.is_hpct && d.qm_status == "general_qm_safe_harbor";
  assert d.year == 2026 && d.fr_citation == CITATION_FIRST;

  // Subordinate lien wins over manufactured and loan size, with its own HPCT cutoff.
  var e, e_out := TwinComputeRaw(JNum(9.0), JNum(5.0), JNum(500000.0), JNum(2026.0), JStr("subordinate"), JBool(true));
  assert e.applicable_threshold_pct == 3.5 && e.hpct_threshold_pct == 3.5;
  assert e.threshold_basis == "subordinate_lien_3.5pp" && e.fr_citation == CITATION_SUB;
  assert e.is_manufactured_housing && !e.general_qm_pass;

  // Manufactured first lien below the large limit takes 6.5 regardless of small amount.
  var f, f_out := TwinComputeRaw(JNum(11.0), JNum(5.0), JNum(1000.0), JNum(2026.0), JStr("first"), JBool(true));
  assert f.applicable_threshold_pct == 6.5;
  assert f.threshold_basis == "manufactured_housing_first_lien_6.5pp";
  assert f.general_qm_pass && f.is_hpct;

  // Math.round on a fractional year rounds to 2027, which has no loan-limit
  // row, so the kernel refuses; Boolean truthiness on a number is still raw.
  var h, h_out := TwinComputeRaw(JNum(6.0), JNum(5.0), JNum(200000.0), JNum(2026.6), JStr("first"), JNum(1.0));
  assert RawYear(JNum(2026.6)) == 2027 && RawBool(JNum(0.0)) == false;
  assert RawBool(JNum(1.0));
  assert h == RefusedOut(2027) && h.error == "year_not_in_table" && h.year == 2027;
  var j, j_out := TwinComputeRaw(JNum(6.0), JNum(5.0), JNum(200000.0), JNum(2026.0), JStr("first"), JNum(1.0));
  assert j.year == 2026 && j.is_manufactured_housing;
  assert j.applicable_threshold_pct == 2.25 && j.qm_status == "general_qm_safe_harbor";

  // Null is a finite zero for numbers but false for Boolean, so the year
  // default does not fire: Math.round(Number(null)) is 0, not 2026. Year 0
  // has no loan-limit row, so the kernel refuses with no QM verdict.
  var i, i_out := TwinComputeRaw(JNull, JNull, JNull, JNull, JNull, JNull);
  assert SafeNum(JNull, 0.0) == 0.0 && RawYear(JNull) == 0 && RawBool(JNull) == false;
  assert i.error == "year_not_in_table" && i.year == 0 && i.available_years == [2026];
  assert i.note == NOTE_REFUSED && i == RefusedOut(0);
}
