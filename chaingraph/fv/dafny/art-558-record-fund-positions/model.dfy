// Target: art-558-record-fund-positions
// Dafny model. Model of compute(pp) over exact real, int, bool and
// seq<char> values. NO float types anywhere. The driver resolves the holding
// rows and passes their security-id presence and quantity validity as parallel
// sequences. Error kinds are int codes: 0 none, 1 no fund_id, 2 no date,
// 3 no holdings, 4 bad shares_outstanding.

function structuralKind(noFund: bool, noDate: bool, n: int, sharesValid: bool): int
{
  if noFund then 1
  else if noDate then 2
  else if n == 0 then 3
  else if !sharesValid then 4
  else 0
}

function countMissing(ids: seq<seq<char>>): int
  decreases |ids|
{
  if |ids| == 0 then 0
  else (if |ids[0]| == 0 then 1 else 0) + countMissing(ids[1..])
}

function countInvalid(qv: seq<bool>): int
  decreases |qv|
{
  if |qv| == 0 then 0
  else (if qv[0] then 0 else 1) + countInvalid(qv[1..])
}

lemma MissingBound(ids: seq<seq<char>>)
  ensures countMissing(ids) <= |ids|
  decreases |ids|
{
  if |ids| > 0 {
    MissingBound(ids[1..]);
  }
}

lemma InvalidBound(qv: seq<bool>)
  ensures countInvalid(qv) <= |qv|
  decreases |qv|
{
  if |qv| > 0 {
    InvalidBound(qv[1..]);
  }
}

lemma StructuralKindOk(n: int)
  requires n > 0
  ensures structuralKind(false, false, n, true) == 0
{
}

datatype Out = Out(
  fund_id: seq<char>,
  valuation_date: seq<char>,
  error_kind: int,
  holding_count: int,
  missing_count: int,
  invalid_count: int,
  shares_valid: bool,
  shares_outstanding: real,
  flag_recorded: bool,
  flag_missing_id: bool,
  flag_invalid_qty: bool,
  flag_supplied_not_verified: bool
)

method TwinCompute(
  fund_id: seq<char>, valuation_date: seq<char>,
  security_ids: seq<seq<char>>, qty_valid: seq<bool>,
  shares_valid: bool, shares_outstanding: real
) returns (o: Out)
  requires |security_ids| == |qty_valid|
  // SPEC S1
  ensures o.fund_id == fund_id
  // SPEC S2
  ensures o.valuation_date == valuation_date
  // SPEC S3
  ensures o.error_kind == structuralKind(|fund_id| == 0, |valuation_date| == 0, |security_ids|, shares_valid)
  // SPEC S4
  ensures o.holding_count == |security_ids|
  // SPEC S5
  ensures o.missing_count == countMissing(security_ids)
  // SPEC S6
  ensures o.invalid_count == countInvalid(qty_valid)
  // SPEC S7
  ensures o.shares_valid == shares_valid
  // SPEC S8
  ensures o.shares_outstanding == shares_outstanding
  // SPEC S9
  ensures o.flag_recorded == (o.error_kind == 0)
  // SPEC S10
  ensures o.flag_missing_id == (o.error_kind == 0 && o.missing_count > 0)
  // SPEC S11
  ensures o.flag_invalid_qty == (o.error_kind == 0 && o.invalid_count > 0)
  // SPEC S12
  ensures o.flag_supplied_not_verified == (o.error_kind == 0)
  // SPEC S13
  ensures o.missing_count <= o.holding_count
  // SPEC S14
  ensures o.invalid_count <= o.holding_count
{
  MissingBound(security_ids);
  InvalidBound(qty_valid);
  var k := structuralKind(|fund_id| == 0, |valuation_date| == 0, |security_ids|, shares_valid);
  var mc := countMissing(security_ids);
  var ic := countInvalid(qty_valid);
  o := Out(fund_id, valuation_date, k, |security_ids|, mc, ic, shares_valid, shares_outstanding,
           k == 0, k == 0 && mc > 0, k == 0 && ic > 0, k == 0);
}

method AssertSpec(
  fund_id: seq<char>, valuation_date: seq<char>,
  security_ids: seq<seq<char>>, qty_valid: seq<bool>,
  shares_valid: bool, shares_outstanding: real
)
  requires |security_ids| == |qty_valid|
{
  var o := TwinCompute(fund_id, valuation_date, security_ids, qty_valid,
                       shares_valid, shares_outstanding);
  assert o.fund_id == fund_id;
  assert o.valuation_date == valuation_date;
  assert o.error_kind == structuralKind(|fund_id| == 0, |valuation_date| == 0, |security_ids|, shares_valid);
  assert o.holding_count == |security_ids|;
  assert o.missing_count == countMissing(security_ids);
  assert o.invalid_count == countInvalid(qty_valid);
  assert o.shares_valid == shares_valid;
  assert o.shares_outstanding == shares_outstanding;
  assert o.flag_recorded == (o.error_kind == 0);
  assert o.missing_count <= o.holding_count;
  assert o.invalid_count <= o.holding_count;
  var ids := ["SEC-A", "SEC-B"];
  var qv := [true, true];
  StructuralKindOk(2);
  var clean := TwinCompute("FUND", "2026-08-05", ids, qv, true, 100000.0);
  assert clean.error_kind == 0;
  assert clean.holding_count == 2;
  assert clean.missing_count == 0;
  assert clean.invalid_count == 0;
  assert clean.flag_recorded == true;
}
