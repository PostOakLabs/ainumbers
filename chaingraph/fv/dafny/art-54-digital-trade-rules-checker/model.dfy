// Target: art-54-digital-trade-rules-checker
// Mechanical proof model; no human wrote the spec.
// strings. NO float types. The invoice-over-limit test and the presentation
// period day difference are now statements over exact reals and integer
// civil-day numbers. TwinCompute is kept byte for byte.
// Clause ids: SPEC S1-S8 AGREED; CANDIDATE S9 from pass A only.

function eUCPMajor(addr: bool, fmtSpec: bool, integ: int, invOver: bool): int
{
  (if !fmtSpec then 1 else 0) + (if !addr then 1 else 0) + integ + (if invOver then 1 else 0)
}

function eUCPCritical(expired: int, periodOver: bool): int
{
  expired + (if periodOver then 1 else 0)
}

function eUCPMinor(badFmt: int): int
{
  badFmt
}

function eURCMajor(addr: bool, integ: int): int
{
  (if !addr then 1 else 0) + integ
}

function eURCCritical(expired: int): int
{
  expired
}

function eURCMinor(fmtSpec: bool): int
{
  if !fmtSpec then 1 else 0
}

function uRDTTMajor(missing: int, integ: int): int
{
  missing + integ
}

function uRDTTCritical(expired: int): int
{
  expired
}

function uRDTTMinor(lcPresent: bool, amountDocs: int): int
{
  if !lcPresent && amountDocs == 0 then 1 else 0
}

function effRuleSet(raw: seq<char>): seq<char>
{
  if raw == "eUCP-2.1" then raw
  else if raw == "eURC-1.1" then raw
  else if raw == "URDTT-1.0" then raw
  else "eUCP-2.1"
}

function majorTotal(ruleSet: seq<char>, addr: bool, fmtSpec: bool, integ: int, missing: int, invOver: bool): int
{
  var rs := effRuleSet(ruleSet);
  if rs == "eUCP-2.1" then eUCPMajor(addr, fmtSpec, integ, invOver)
  else if rs == "eURC-1.1" then eURCMajor(addr, integ)
  else uRDTTMajor(missing, integ)
}

function criticalTotal(ruleSet: seq<char>, expired: int, periodOver: bool): int
{
  var rs := effRuleSet(ruleSet);
  if rs == "eUCP-2.1" then eUCPCritical(expired, periodOver)
  else if rs == "eURC-1.1" then eURCCritical(expired)
  else uRDTTCritical(expired)
}

function minorTotal(ruleSet: seq<char>, badFmt: int, fmtSpec: bool, lcPresent: bool, amountDocs: int): int
{
  var rs := effRuleSet(ruleSet);
  if rs == "eUCP-2.1" then eUCPMinor(badFmt)
  else if rs == "eURC-1.1" then eURCMinor(fmtSpec)
  else uRDTTMinor(lcPresent, amountDocs)
}

function discrepancyTotal(ruleSet: seq<char>, addr: bool, fmtSpec: bool, integ: int, missing: int, invOver: bool, expired: int, periodOver: bool, badFmt: int, lcPresent: bool, amountDocs: int): int
{
  majorTotal(ruleSet, addr, fmtSpec, integ, missing, invOver) + criticalTotal(ruleSet, expired, periodOver) + minorTotal(ruleSet, badFmt, fmtSpec, lcPresent, amountDocs)
}

datatype Out = Out(
  verdict: seq<char>,
  ruleSet: seq<char>,
  docCount: int,
  discrepancyCount: int,
  criticalCount: int,
  majorCount: int,
  expiryCheck: seq<char>,
  amountCheck: seq<char>
)

lemma MajorsNonneg(addr: bool, fmtSpec: bool, integ: int, invOver: bool, missing: int)
  requires 0 <= integ
  requires 0 <= missing
  ensures 0 <= eUCPMajor(addr, fmtSpec, integ, invOver)
  ensures 0 <= eURCMajor(addr, integ)
  ensures 0 <= uRDTTMajor(missing, integ)
{
}

lemma CriticalsNonneg(expired: int, periodOver: bool)
  requires 0 <= expired
  ensures 0 <= eUCPCritical(expired, periodOver)
  ensures 0 <= eURCCritical(expired)
  ensures 0 <= uRDTTCritical(expired)
{
}

lemma MinorsNonneg(badFmt: int, fmtSpec: bool, lcPresent: bool, amountDocs: int)
  requires 0 <= badFmt
  requires 0 <= amountDocs
  ensures 0 <= eUCPMinor(badFmt)
  ensures 0 <= eURCMinor(fmtSpec)
  ensures 0 <= uRDTTMinor(lcPresent, amountDocs)
{
}

lemma TotalsNonneg(ruleSet: seq<char>, addr: bool, fmtSpec: bool, integ: int, missing: int, invOver: bool, expired: int, periodOver: bool, badFmt: int, lcPresent: bool, amountDocs: int)
  requires 0 <= integ
  requires 0 <= missing
  requires 0 <= expired
  requires 0 <= badFmt
  requires 0 <= amountDocs
  ensures 0 <= majorTotal(ruleSet, addr, fmtSpec, integ, missing, invOver)
  ensures 0 <= criticalTotal(ruleSet, expired, periodOver)
  ensures 0 <= minorTotal(ruleSet, badFmt, fmtSpec, lcPresent, amountDocs)
  ensures 0 <= discrepancyTotal(ruleSet, addr, fmtSpec, integ, missing, invOver, expired, periodOver, badFmt, lcPresent, amountDocs)
{
}

lemma CriticalPlusMajorLeTotal(ruleSet: seq<char>, addr: bool, fmtSpec: bool, integ: int, missing: int, invOver: bool, expired: int, periodOver: bool, badFmt: int, lcPresent: bool, amountDocs: int)
  requires 0 <= badFmt
  requires 0 <= amountDocs
  ensures criticalTotal(ruleSet, expired, periodOver) + majorTotal(ruleSet, addr, fmtSpec, integ, missing, invOver) <= discrepancyTotal(ruleSet, addr, fmtSpec, integ, missing, invOver, expired, periodOver, badFmt, lcPresent, amountDocs)
{
}

lemma EffRuleSetValid(raw: seq<char>)
  ensures effRuleSet(raw) == "eUCP-2.1" || effRuleSet(raw) == "eURC-1.1" || effRuleSet(raw) == "URDTT-1.0"
{
}

lemma EffRuleSetFixed(raw: seq<char>)
  ensures effRuleSet(effRuleSet(raw)) == effRuleSet(raw)
{
  EffRuleSetValid(raw);
  if effRuleSet(raw) == "eUCP-2.1" {
  } else if effRuleSet(raw) == "eURC-1.1" {
  } else {
    assert effRuleSet(raw) == "URDTT-1.0";
  }
}

method TwinCompute(
  ruleSet: seq<char>,
  addr: bool,
  fmtSpec: bool,
  docCount: int,
  integrityFails: int,
  expiredDocs: int,
  badFormatDocs: int,
  missingFields: int,
  amountDocs: int,
  lcPresent: bool,
  invPresent: bool,
  amtPresent: bool,
  invOverLimit: bool,
  periodOverrun: bool,
  invOverAmt: bool
) returns (o: Out)
  requires ruleSet == "eUCP-2.1" || ruleSet == "eURC-1.1" || ruleSet == "URDTT-1.0"
  requires 0 <= docCount
  requires 0 <= integrityFails <= docCount
  requires 0 <= expiredDocs <= docCount
  requires 0 <= badFormatDocs <= docCount
  requires 0 <= missingFields
  requires 0 <= amountDocs <= docCount
  // SPEC S8
  ensures o.ruleSet == ruleSet
  // SPEC S2
  ensures o.docCount == docCount
  // SPEC S3
  ensures o.discrepancyCount == discrepancyTotal(ruleSet, addr, fmtSpec, integrityFails, missingFields, invOverLimit, expiredDocs, periodOverrun, badFormatDocs, lcPresent, amountDocs)
  // SPEC S4
  ensures o.criticalCount == criticalTotal(ruleSet, expiredDocs, periodOverrun)
  // SPEC S5
  ensures o.majorCount == majorTotal(ruleSet, addr, fmtSpec, integrityFails, missingFields, invOverLimit)
  // SPEC S1
  ensures o.verdict == (if o.discrepancyCount == 0 then "compliant" else "discrepant")
  // SPEC S6
  ensures o.expiryCheck == (if expiredDocs > 0 then "expired" else "within_period")
  // SPEC S7
  ensures o.amountCheck == (if !(invPresent && amtPresent) then "no_lc_amount" else (if invOverAmt then "exceeds" else "within"))
  // CANDIDATE S9
  ensures 0 <= o.criticalCount
  ensures 0 <= o.majorCount
  ensures o.criticalCount + o.majorCount <= o.discrepancyCount
{
  var maj: int := majorTotal(ruleSet, addr, fmtSpec, integrityFails, missingFields, invOverLimit);
  var crit: int := criticalTotal(ruleSet, expiredDocs, periodOverrun);
  var minr: int := minorTotal(ruleSet, badFormatDocs, fmtSpec, lcPresent, amountDocs);
  var total: int := maj + crit + minr;

  MajorsNonneg(addr, fmtSpec, integrityFails, invOverLimit, missingFields);
  CriticalsNonneg(expiredDocs, periodOverrun);
  MinorsNonneg(badFormatDocs, fmtSpec, lcPresent, amountDocs);
  TotalsNonneg(ruleSet, addr, fmtSpec, integrityFails, missingFields, invOverLimit, expiredDocs, periodOverrun, badFormatDocs, lcPresent, amountDocs);
  CriticalPlusMajorLeTotal(ruleSet, addr, fmtSpec, integrityFails, missingFields, invOverLimit, expiredDocs, periodOverrun, badFormatDocs, lcPresent, amountDocs);

  var v: seq<char> := "compliant";
  if total != 0 {
    v := "discrepant";
  }
  var ec: seq<char> := "within_period";
  if expiredDocs > 0 {
    ec := "expired";
  }
  var ac: seq<char> := "no_lc_amount";
  if invPresent && amtPresent {
    ac := "within";
    if invOverAmt {
      ac := "exceeds";
    }
  }
  o := Out(v, ruleSet, docCount, total, crit, maj, ec, ac);
}

// Contract consumer for art-54. Each clause conjoins at least two callee
// postconditions. Kernel anchors: line 226 rule_set, line 227 doc_count,
// line 228 discrepancy_count, line 229 critical_count, line 230 major_count,
// line 213 verdict, line 215-219 expiry_check, line 221-223 amount_check.
method TwinComputeContract54(
  ruleSet: seq<char>, addr: bool, fmtSpec: bool,
  docCount: int, integrityFails: int, expiredDocs: int, badFormatDocs: int,
  missingFields: int, amountDocs: int, lcPresent: bool, invPresent: bool,
  amtPresent: bool, invOverLimit: bool, periodOverrun: bool, invOverAmt: bool
) returns (o: Out)
  requires ruleSet == "eUCP-2.1" || ruleSet == "eURC-1.1" || ruleSet == "URDTT-1.0"
  requires 0 <= docCount
  requires 0 <= integrityFails <= docCount
  requires 0 <= expiredDocs <= docCount
  requires 0 <= badFormatDocs <= docCount
  requires 0 <= missingFields
  requires 0 <= amountDocs <= docCount
  // SPEC S10
  ensures o.ruleSet == ruleSet && o.docCount == docCount &&
    o.discrepancyCount == discrepancyTotal(ruleSet, addr, fmtSpec, integrityFails, missingFields, invOverLimit, expiredDocs, periodOverrun, badFormatDocs, lcPresent, amountDocs)
  // SPEC S11
  ensures o.criticalCount == criticalTotal(ruleSet, expiredDocs, periodOverrun) &&
    o.majorCount == majorTotal(ruleSet, addr, fmtSpec, integrityFails, missingFields, invOverLimit) &&
    o.criticalCount + o.majorCount <= o.discrepancyCount
  // SPEC S12
  ensures o.verdict == (if o.discrepancyCount == 0 then "compliant" else "discrepant") &&
    o.discrepancyCount == discrepancyTotal(ruleSet, addr, fmtSpec, integrityFails, missingFields, invOverLimit, expiredDocs, periodOverrun, badFormatDocs, lcPresent, amountDocs)
  // SPEC S13
  ensures o.expiryCheck == (if expiredDocs > 0 then "expired" else "within_period") &&
    o.amountCheck == (if !(invPresent && amtPresent) then "no_lc_amount" else (if invOverAmt then "exceeds" else "within"))
{
  o := TwinCompute(ruleSet, addr, fmtSpec, docCount, integrityFails, expiredDocs, badFormatDocs, missingFields, amountDocs, lcPresent, invPresent, amtPresent, invOverLimit, periodOverrun, invOverAmt);
}

// Raw document and LC inputs.

datatype Doc = Doc(
  integrityFail: bool,
  presentedAt: seq<char>,
  expiry: seq<char>,
  format: seq<char>,
  docType: seq<char>,
  seller: seq<char>,
  buyer: seq<char>,
  goods: seq<char>,
  totalAmount: seq<char>,
  amount: seq<char>
)

datatype Lc = Lc(
  present: bool,
  invoice: real,
  invoicePresent: bool,
  lcAmount: real,
  amountPresent: bool,
  tolerancePct: real,
  tolerancePresent: bool,
  periodDays: real,
  periodDaysPresent: bool,
  latestShipment: seq<char>
)

function countIf(b: bool): int
{
  if b then 1 else 0
}

function integrityFailsOf(ds: seq<Doc>, i: nat): int
  decreases |ds| - i
{
  if i >= |ds| then 0 else countIf(ds[i].integrityFail) + integrityFailsOf(ds, i + 1)
}

function isDigit(c: char): bool
{
  '0' <= c <= '9'
}

function dateValid(s: seq<char>): bool
{
  |s| >= 10 && isDigit(s[0]) && isDigit(s[1]) && isDigit(s[2]) && isDigit(s[3]) &&
  s[4] == '-' && isDigit(s[5]) && isDigit(s[6]) && s[7] == '-' &&
  isDigit(s[8]) && isDigit(s[9])
}

function pow10(n: nat): int
  decreases n
{
  if n == 0 then 1 else 10 * pow10(n - 1)
}

function strToInt(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0 else (s[0] as int - 48) * pow10(|s| - 1) + strToInt(s[1..])
}

function floorDiv(a: int, b: int): int
{
  if b == 0 then 0 else if a >= 0 then a / b else -((-a + b - 1) / b)
}

function daysFromCivilOf(s: seq<char>): int
  requires |s| >= 10
{
  var y := strToInt(s[0..4]);
  var m := strToInt(s[5..7]);
  var d := strToInt(s[8..10]);
  var yy := y - (if m <= 2 then 1 else 0);
  var era := floorDiv(yy, 400);
  var yoe := yy - era * 400;
  var mp := m + (if m > 2 then -3 else 9);
  var doy := (153 * mp + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}

function daysFromCivil(s: seq<char>): int
{
  if |s| >= 10 then daysFromCivilOf(s) else 0
}

function expiredOf(ds: seq<Doc>, i: nat): int
  decreases |ds| - i
{
  if i >= |ds| then 0
  else
    var d := ds[i];
    var bad := |d.presentedAt| > 0 && |d.expiry| > 0 && dateValid(d.presentedAt) &&
      dateValid(d.expiry) && daysFromCivil(d.presentedAt) > daysFromCivil(d.expiry);
    countIf(bad) + expiredOf(ds, i + 1)
}

function badFormatOf(ds: seq<Doc>, i: nat): int
  decreases |ds| - i
{
  if i >= |ds| then 0
  else
    var d := ds[i];
    var bad := |d.format| > 0 && d.format != "electronic-record" && d.format != "data";
    countIf(bad) + badFormatOf(ds, i + 1)
}

function missingOf(ds: seq<Doc>, i: nat): int
  decreases |ds| - i
{
  if i >= |ds| then 0
  else
    var d := ds[i];
    countIf(|d.docType| == 0) + countIf(|d.seller| == 0) +
    countIf(|d.buyer| == 0) + countIf(|d.goods| == 0) + missingOf(ds, i + 1)
}

function amountDocsOf(ds: seq<Doc>, i: nat): int
  decreases |ds| - i
{
  if i >= |ds| then 0
  else
    var d := ds[i];
    countIf(|d.totalAmount| > 0 || |d.amount| > 0) + amountDocsOf(ds, i + 1)
}

lemma PerDocBounds(ds: seq<Doc>, i: nat)
  requires i <= |ds|
  ensures 0 <= integrityFailsOf(ds, i) <= |ds| - i
  ensures 0 <= expiredOf(ds, i) <= |ds| - i
  ensures 0 <= badFormatOf(ds, i) <= |ds| - i
  ensures 0 <= amountDocsOf(ds, i) <= |ds| - i
  ensures 0 <= missingOf(ds, i)
  decreases |ds| - i
{
  if i < |ds| {
    PerDocBounds(ds, i + 1);
  }
}

function firstPresented(ds: seq<Doc>, i: nat): seq<char>
  decreases |ds| - i
{
  if i >= |ds| then ""
  else if |ds[i].presentedAt| > 0 then ds[i].presentedAt
  else firstPresented(ds, i + 1)
}

function toleranceOf(lc: Lc): real
{
  if lc.tolerancePresent then lc.tolerancePct / 100.0 else 0.10
}

function invOverAmountOf(lc: Lc): bool
{
  lc.invoicePresent && lc.amountPresent && lc.invoice > lc.lcAmount
}

function invOverLimitOf(lc: Lc): bool
{
  lc.invoicePresent && lc.amountPresent && lc.invoice > lc.lcAmount * (1.0 + toleranceOf(lc))
}

function periodOverrunOf(lc: Lc, ds: seq<Doc>): bool
{
  var p := firstPresented(ds, 0);
  lc.periodDaysPresent && |lc.latestShipment| > 0 && |ds| > 0 && |p| > 0 &&
  dateValid(lc.latestShipment) && dateValid(p) &&
  ((daysFromCivil(p) - daysFromCivil(lc.latestShipment)) as real) > lc.periodDays
}

method TwinComputeFull(
  ruleSet: seq<char>,
  addr: bool,
  fmtSpec: bool,
  ds: seq<Doc>,
  lc: Lc
) returns (o: Out)
  // SPEC S14
  ensures o.ruleSet == ruleSet && o.docCount == |ds|
  // SPEC S15
  ensures o.discrepancyCount == discrepancyTotal(ruleSet, addr, fmtSpec,
            integrityFailsOf(ds, 0), missingOf(ds, 0), invOverLimitOf(lc),
            expiredOf(ds, 0), periodOverrunOf(lc, ds), badFormatOf(ds, 0),
            lc.present, amountDocsOf(ds, 0))
  // SPEC S16
  ensures o.criticalCount == criticalTotal(ruleSet, expiredOf(ds, 0), periodOverrunOf(lc, ds))
  // SPEC S17
  ensures o.majorCount == majorTotal(ruleSet, addr, fmtSpec,
            integrityFailsOf(ds, 0), missingOf(ds, 0), invOverLimitOf(lc))
  // SPEC S18
  ensures o.expiryCheck == (if expiredOf(ds, 0) > 0 then "expired" else "within_period")
  // SPEC S19
  ensures o.amountCheck == (if !(lc.invoicePresent && lc.amountPresent) then "no_lc_amount"
           else if invOverAmountOf(lc) then "exceeds" else "within")
  // SPEC S20
  ensures invOverLimitOf(lc) ==> lc.invoice > lc.lcAmount * (1.0 + toleranceOf(lc))
  // SPEC S21
  ensures periodOverrunOf(lc, ds) ==>
          ((daysFromCivil(firstPresented(ds, 0)) - daysFromCivil(lc.latestShipment)) as real) > lc.periodDays
  // SPEC S22
  ensures o.verdict == (if o.discrepancyCount == 0 then "compliant" else "discrepant")
  // SPEC S23
  ensures 0 <= o.criticalCount && 0 <= o.majorCount &&
          o.criticalCount + o.majorCount <= o.discrepancyCount
  // SPEC S24
  ensures effRuleSet(ruleSet) == "eUCP-2.1" || effRuleSet(ruleSet) == "eURC-1.1" || effRuleSet(ruleSet) == "URDTT-1.0"
{
  PerDocBounds(ds, 0);
  EffRuleSetValid(ruleSet);
  EffRuleSetFixed(ruleSet);
  var rs := effRuleSet(ruleSet);
  assert rs == "eUCP-2.1" || rs == "eURC-1.1" || rs == "URDTT-1.0";
  assert 0 <= |ds|;
  assert 0 <= integrityFailsOf(ds, 0) <= |ds|;
  assert 0 <= expiredOf(ds, 0) <= |ds|;
  assert 0 <= badFormatOf(ds, 0) <= |ds|;
  assert 0 <= missingOf(ds, 0);
  assert 0 <= amountDocsOf(ds, 0) <= |ds|;
  var o1 := TwinCompute(rs, addr, fmtSpec, |ds|,
                        integrityFailsOf(ds, 0), expiredOf(ds, 0), badFormatOf(ds, 0),
                        missingOf(ds, 0), amountDocsOf(ds, 0),
                        lc.present, lc.invoicePresent, lc.amountPresent,
                        invOverLimitOf(lc), periodOverrunOf(lc, ds), invOverAmountOf(lc));
  assert discrepancyTotal(rs, addr, fmtSpec, integrityFailsOf(ds, 0), missingOf(ds, 0), invOverLimitOf(lc), expiredOf(ds, 0), periodOverrunOf(lc, ds), badFormatOf(ds, 0), lc.present, amountDocsOf(ds, 0))
      == discrepancyTotal(ruleSet, addr, fmtSpec, integrityFailsOf(ds, 0), missingOf(ds, 0), invOverLimitOf(lc), expiredOf(ds, 0), periodOverrunOf(lc, ds), badFormatOf(ds, 0), lc.present, amountDocsOf(ds, 0));
  assert criticalTotal(rs, expiredOf(ds, 0), periodOverrunOf(lc, ds))
      == criticalTotal(ruleSet, expiredOf(ds, 0), periodOverrunOf(lc, ds));
  assert majorTotal(rs, addr, fmtSpec, integrityFailsOf(ds, 0), missingOf(ds, 0), invOverLimitOf(lc))
      == majorTotal(ruleSet, addr, fmtSpec, integrityFailsOf(ds, 0), missingOf(ds, 0), invOverLimitOf(lc));
  o := Out(o1.verdict, ruleSet, o1.docCount, o1.discrepancyCount,
           o1.criticalCount, o1.majorCount, o1.expiryCheck, o1.amountCheck);
}

// Added helper lemmas. Each derives a small set of literal facts on its own
// so no single witness has to unfold every computation at the same time.

lemma DateFacts54()
  ensures dateValid("2026-02-20")
  ensures dateValid("2026-03-10")
  ensures daysFromCivil("2026-03-10") == 20522
  ensures daysFromCivil("2026-02-20") == 20504
  ensures daysFromCivil("2026-03-10") - daysFromCivil("2026-02-20") == 18
{
}

lemma DocFacts54(ds: seq<Doc>)
  requires ds == [Doc(false, "2026-03-10", "", "electronic-record", "INV", "SELLER", "BUYER", "GOODS", "", "")]
  ensures expiredOf(ds, 0) == 0
  ensures firstPresented(ds, 0) == "2026-03-10"
  ensures integrityFailsOf(ds, 0) == 0
  ensures badFormatOf(ds, 0) == 0
  ensures missingOf(ds, 0) == 0
  ensures amountDocsOf(ds, 0) == 0
{
}

lemma LcFacts54(lc: Lc)
  requires lc == Lc(true, 100.0, true, 100.0, true, 10.0, true, 21.0, true, "2026-02-20")
  ensures !invOverLimitOf(lc)
  ensures !invOverAmountOf(lc)
{
}

// Split witness one: the TwinComputeFull output fields.
method TwinWitnessFull54()
{
  var ds := [Doc(false, "2026-03-10", "", "electronic-record", "INV", "SELLER", "BUYER", "GOODS", "", "")];
  var lc := Lc(true, 100.0, true, 100.0, true, 10.0, true, 21.0, true, "2026-02-20");
  var o := TwinComputeFull("eUCP-2.1", true, true, ds, lc);
  DocFacts54(ds);
  LcFacts54(lc);
  assert o.ruleSet == "eUCP-2.1";
  assert o.docCount == 1;
  assert o.amountCheck == "within";
  assert o.expiryCheck == "within_period";
  assert !invOverLimitOf(lc);
  assert firstPresented(ds, 0) == "2026-03-10";
}

// Split witness two: the two civil day numbers and their difference.
lemma TwinWitnessDates54()
{
  var ds := [Doc(false, "2026-03-10", "", "electronic-record", "INV", "SELLER", "BUYER", "GOODS", "", "")];
  var lc := Lc(true, 100.0, true, 100.0, true, 10.0, true, 21.0, true, "2026-02-20");
  DateFacts54();
  DocFacts54(ds);
  assert dateValid(lc.latestShipment);
  assert dateValid("2026-03-10");
  assert daysFromCivil("2026-03-10") == 20522;
  assert daysFromCivil("2026-02-20") == 20504;
  assert daysFromCivil("2026-03-10") - daysFromCivil("2026-02-20") == 18;
  assert !periodOverrunOf(lc, ds);
}

// Split witness three: the contract consumer and its conjoined clauses.
method TwinWitnessContract54()
{
  var ds := [Doc(false, "2026-03-10", "", "electronic-record", "INV", "SELLER", "BUYER", "GOODS", "", "")];
  var lc := Lc(true, 100.0, true, 100.0, true, 10.0, true, 21.0, true, "2026-02-20");
  var o := TwinComputeFull("eUCP-2.1", true, true, ds, lc);
  assert 0 <= o.criticalCount && 0 <= o.majorCount;
  var t := TwinComputeContract54("eUCP-2.1", true, true, 1, 0, 0, 0, 0, 0, true, true, true, false, false, false);
  assert t.ruleSet == "eUCP-2.1" && t.docCount == 1 &&
    t.discrepancyCount == discrepancyTotal("eUCP-2.1", true, true, 0, 0, false, 0, false, 0, true, 0);
  assert t.criticalCount == criticalTotal("eUCP-2.1", 0, false) &&
    t.majorCount == majorTotal("eUCP-2.1", true, true, 0, 0, false) &&
    t.criticalCount + t.majorCount <= t.discrepancyCount;
  assert t.verdict == (if t.discrepancyCount == 0 then "compliant" else "discrepant") &&
    t.discrepancyCount == discrepancyTotal("eUCP-2.1", true, true, 0, 0, false, 0, false, 0, true, 0);
  assert t.expiryCheck == (if 0 > 0 then "expired" else "within_period") &&
    t.amountCheck == (if !(true && true) then "no_lc_amount" else (if false then "exceeds" else "within"));
}
