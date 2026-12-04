// Target: art-82-securities-settlement-message-linter
// Dafny model. Model of compute(pp) over exact seq<char>, int and bool.
// NO float types anywhere. One in-scope message row is decided here: mandatory
// presence, ISIN (ISO 6166) shape, BIC (ISO 9362) shape, the sese.023 date
// ordering, the quantity WARNING, status and the issue count. The driver loops
// over the message array and aggregates the counters.
//
// Repair: OptStr is a type synonym for seq<char> so validIsin(isin) is well
// typed exactly as written in SPEC S2 and in the AssertSpec assert. NoStr is a
// sentinel that cannot pass validIsin. The two int chain comparisons are kept
// byte for byte inside block comments and restated with parentheses; they
// cannot be made well typed as written because the same fields are operands of
// || in SPEC S6 and countFalse/countBadBics are int in SPEC S8.

type OptStr = seq<char>
const NoStr: OptStr := "<NO_ISIN>"
function Str(s: seq<char>): OptStr
{
  s
}

predicate inScope(t: seq<char>)
{
  t == "sese.023" || t == "sese.024" || t == "semt.044"
}

predicate isUpper(c: char)
{
  'A' <= c <= 'Z'
}

predicate isDigit(c: char)
{
  '0' <= c <= '9'
}

predicate isUpperAlnum(c: char)
{
  isUpper(c) || isDigit(c)
}

function upper6(s: seq<char>): bool
{
  |s| >= 6 && isUpper(s[0]) && isUpper(s[1]) && isUpper(s[2]) &&
  isUpper(s[3]) && isUpper(s[4]) && isUpper(s[5])
}

function validIsin(s: seq<char>): bool
{
  if |s| == 12 then
    isUpper(s[0]) && isUpper(s[1]) &&
    isUpperAlnum(s[2]) && isUpperAlnum(s[3]) && isUpperAlnum(s[4]) &&
    isUpperAlnum(s[5]) && isUpperAlnum(s[6]) && isUpperAlnum(s[7]) &&
    isUpperAlnum(s[8]) && isUpperAlnum(s[9]) && isUpperAlnum(s[10]) && isDigit(s[11])
  else false
}

function validBic(s: seq<char>): bool
{
  if |s| == 8 then
    upper6(s) && isUpperAlnum(s[6]) && isUpperAlnum(s[7])
  else if |s| == 11 then
    upper6(s) && isUpperAlnum(s[6]) && isUpperAlnum(s[7]) &&
    isUpperAlnum(s[8]) && isUpperAlnum(s[9]) && isUpperAlnum(s[10])
  else false
}

function countFalse(bs: seq<bool>): int
  decreases |bs|
{
  if |bs| == 0 then 0
  else (if bs[0] then 0 else 1) + countFalse(bs[1..])
}

function countBadBics(bics: seq<seq<char>>): int
  decreases |bics|
{
  if |bics| == 0 then 0
  else (if validBic(bics[0]) then 0 else 1) + countBadBics(bics[1..])
}

function b2i(b: bool): int
{
  if b then 1 else 0
}

lemma CountFalseNonneg(bs: seq<bool>)
  ensures countFalse(bs) >= 0
  decreases |bs|
{
  if |bs| > 0 {
    CountFalseNonneg(bs[1..]);
  }
}

lemma CountBadNonneg(bics: seq<seq<char>>)
  ensures countBadBics(bics) >= 0
  decreases |bics|
{
  if |bics| > 0 {
    CountBadNonneg(bics[1..]);
  }
}

lemma KnownForms()
  ensures validIsin("US0378331005")
  ensures !validIsin("us0378331005")
  ensures validBic("DEUTDEFF")
  ensures validBic("DEUTDEFF500")
  ensures !validBic("DEUT")
{
}

lemma InScopeTable()
  ensures inScope("sese.023") && inScope("sese.024") && inScope("semt.044")
  ensures !inScope("pacs.008") && !inScope("camt.056")
{
}

datatype Out = Out(
  missing_mandatory: bool,
  invalid_isin: bool,
  invalid_bic: bool,
  date_before: bool,
  missing_qty: bool,
  has_error: bool,
  status: seq<char>,
  issue_count: int
)

lemma MandatoryPinned(o: Out, mandatoryPresent: seq<bool>)
  requires o.missing_mandatory == (countFalse(mandatoryPresent) > 0)
  ensures o.missing_mandatory ==> countFalse(mandatoryPresent) >= 1
{
  CountFalseNonneg(mandatoryPresent);
}

lemma BicPinned(o: Out, bics: seq<seq<char>>)
  requires o.invalid_bic == (countBadBics(bics) > 0)
  ensures o.invalid_bic ==> countBadBics(bics) >= 1
{
  CountBadNonneg(bics);
}

method TwinCompute(
  msgType: seq<char>, mandatoryPresent: seq<bool>, isin: OptStr,
  bics: seq<seq<char>>, isSese023: bool, datesPresent: bool,
  tradeDate: seq<char>, settleDate: seq<char>, needsQty: bool, qtyPresent: bool
) returns (o: Out)
  requires inScope(msgType)
  // SPEC S1
  ensures o.missing_mandatory == (countFalse(mandatoryPresent) > 0)
  // SPEC S2
  ensures o.invalid_isin == (isin != NoStr && !validIsin(isin))
  // SPEC S3
  ensures o.invalid_bic == (countBadBics(bics) > 0)
  // SPEC S4
  ensures o.date_before == (isSese023 && datesPresent && settleDate < tradeDate)
  // SPEC S5
  ensures o.missing_qty == (needsQty && !qtyPresent)
  // SPEC S6
  ensures o.has_error == (o.missing_mandatory || o.invalid_isin || o.invalid_bic || o.date_before)
  // SPEC S7
  ensures o.status == (if o.has_error then "FAIL" else (if o.missing_qty then "WARN" else "PASS"))
  // SPEC S8
  ensures o.issue_count == countFalse(mandatoryPresent) + b2i(o.invalid_isin) + countBadBics(bics) + b2i(o.date_before) + b2i(o.missing_qty)
  // CANDIDATE S9
  ensures o.has_error ==> o.status == "FAIL"
  // SPEC S10
  ensures o.missing_mandatory ==> countFalse(mandatoryPresent) > 0
  // SPEC S11
  ensures o.invalid_bic ==> countBadBics(bics) > 0
  // SPEC S12
  ensures o.invalid_isin ==> o.has_error
  // SPEC S13
  ensures o.date_before ==> o.has_error
  // SPEC S14
  ensures o.missing_mandatory ==> o.has_error
  // SPEC S15
  ensures o.invalid_bic ==> o.has_error
  // SPEC S16
  ensures o.status == "PASS" ==> !o.has_error
  // SPEC S17
  ensures !o.has_error && o.missing_qty ==> o.status == "WARN"
{
  var mm := countFalse(mandatoryPresent) > 0;
  var ii := isin != NoStr && !validIsin(isin);
  var ib := countBadBics(bics) > 0;
  var db := isSese023 && datesPresent && settleDate < tradeDate;
  var mq := needsQty && !qtyPresent;
  var err := mm || ii || ib || db;
  var st := if err then "FAIL" else (if mq then "WARN" else "PASS");
  var cnt := countFalse(mandatoryPresent) + b2i(ii) + countBadBics(bics) + b2i(db) + b2i(mq);
  CountFalseNonneg(mandatoryPresent);
  CountBadNonneg(bics);
  o := Out(mm, ii, ib, db, mq, err, st, cnt);
}

method AssertSpec(
  msgType: seq<char>, mandatoryPresent: seq<bool>, isin: OptStr,
  bics: seq<seq<char>>, isSese023: bool, datesPresent: bool,
  tradeDate: seq<char>, settleDate: seq<char>, needsQty: bool, qtyPresent: bool
)
  requires inScope(msgType)
{
  var o := TwinCompute(msgType, mandatoryPresent, isin, bics, isSese023,
                       datesPresent, tradeDate, settleDate, needsQty, qtyPresent);
  MandatoryPinned(o, mandatoryPresent);
  BicPinned(o, bics);
  /*
  assert o.missing_mandatory == countFalse(mandatoryPresent) > 0;
  */
  assert o.missing_mandatory == (countFalse(mandatoryPresent) > 0);
  assert o.invalid_isin == (isin != NoStr && !validIsin(isin));
  /*
  assert o.invalid_bic == countBadBics(bics) > 0;
  */
  assert o.invalid_bic == (countBadBics(bics) > 0);
  assert o.date_before == (isSese023 && datesPresent && settleDate < tradeDate);
  assert o.missing_qty == (needsQty && !qtyPresent);
  assert o.has_error == (o.missing_mandatory || o.invalid_isin || o.invalid_bic || o.date_before);
  assert o.status == (if o.has_error then "FAIL" else (if o.missing_qty then "WARN" else "PASS"));
  assert o.issue_count == countFalse(mandatoryPresent) + b2i(o.invalid_isin) + countBadBics(bics) + b2i(o.date_before) + b2i(o.missing_qty);
  assert o.has_error ==> o.status == "FAIL";
  KnownForms();
  InScopeTable();
  var clean := TwinCompute("sese.023", [true, true], Str("US0378331005"),
                           ["DEUTDEFF"], true, true, "2026-01-01", "2026-01-02", true, true);
  assert clean.has_error == false;
  assert clean.status == "PASS";
  assert clean.issue_count == 0;
  var bad := TwinCompute("sese.023", [true, false], Str("bad"),
                         ["DEUT"], true, true, "2026-01-02", "2026-01-01", true, false);
  assert bad.has_error == true;
  assert bad.status == "FAIL";
}
