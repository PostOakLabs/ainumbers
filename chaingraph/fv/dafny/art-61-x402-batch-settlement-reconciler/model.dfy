// x402 V2 batch-settlement reconciler model over exact rationals and extended numbers.
// Models compute(pp) output_payload fields including voucher_findings, fixed texts,
// Merkle root preimage, reconciliation verdict, and missing/null/non-finite inputs.

datatype ExtNum =
  | ENFinite(v: real)
  | ENPosInf
  | ENNegInf
  | ENNaN

datatype NumInput =
  | NFinite(v: real, is_js_num: bool)
  | NPosInf
  | NNegInf
  | NNaN
  | NMissing
  | NNull

datatype ScalarVal =
  | SVUndefined
  | SVNull
  | SVStr(s: seq<char>)
  | SVNum(n: ExtNum)
  | SVBool(b: bool)

datatype Voucher = Voucher(
  voucher_id: ScalarVal,
  voucher_id_str: seq<char>,
  amount: NumInput,
  currency: ScalarVal,
  has_signed_at: bool,
  redeemed: bool
)

datatype Finding =
  | FindingUnredeemed(voucher_id: ScalarVal, issue: seq<char>, amount: ExtNum, currency: ScalarVal)
  | FindingMissingSignedAt(voucher_id: ScalarVal, issue: seq<char>)

datatype Out = Out(
  recon_verdict: seq<char>,
  voucher_findings: seq<Finding>,
  batch_delta_minor_units: ExtNum,
  redeemed_total: ExtNum,
  unredeemed_value: ExtNum,
  settlement_risk_window: ExtNum,
  merkle_root_preimage: seq<char>,
  voucher_count: int,
  redeemed_count: int,
  batch_id: ScalarVal,
  settlement_asset: ScalarVal,
  within_tolerance: bool,
  escrow_address: ScalarVal,
  note: seq<char>,
  status_asof: seq<char>
)

const NOTE_TEXT: seq<char> := "Educational x402 V2 batch-settlement reconciler. Runtime/post-trade counterpart to art-03 (which models per-request settlement pre-trade). The Merkle root preimage is an educational approximation — production implementations must use the canonical x402 Foundation Merkle spec. Verify x402 V2 batch-settlement escrow/voucher rules against current Linux Foundation x402 Foundation primary sources (2026-06-20). Not settlement or legal advice."

const STATUS_ASOF_TEXT: seq<char> := "2026-06-20 — verify x402 V2 spec: https://github.com/x402-foundation/x402"

function AbsReal(x: real): real
{
  if x >= 0.0 then x else -x
}

function ExtAdd(a: ExtNum, b: ExtNum): ExtNum
{
  match a {
    case ENNaN => ENNaN
    case ENPosInf => (match b {
      case ENNaN => ENNaN
      case ENNegInf => ENNaN
      case _ => ENPosInf
    })
    case ENNegInf => (match b {
      case ENNaN => ENNaN
      case ENPosInf => ENNaN
      case _ => ENNegInf
    })
    case ENFinite(x) => (match b {
      case ENFinite(y) => ENFinite(x + y)
      case _ => b
    })
  }
}

function ExtNeg(a: ExtNum): ExtNum
{
  match a {
    case ENFinite(x) => ENFinite(-x)
    case ENPosInf => ENNegInf
    case ENNegInf => ENPosInf
    case ENNaN => ENNaN
  }
}

function ExtSub(a: ExtNum, b: ExtNum): ExtNum
{
  ExtAdd(a, ExtNeg(b))
}

function ExtAbs(a: ExtNum): ExtNum
{
  match a {
    case ENFinite(x) => ENFinite(AbsReal(x))
    case ENPosInf => ENPosInf
    case ENNegInf => ENPosInf
    case ENNaN => ENNaN
  }
}

function ExtLeq(a: ExtNum, b: ExtNum): bool
{
  match a {
    case ENNaN => false
    case ENNegInf => !b.ENNaN?
    case ENPosInf => b.ENPosInf?
    case ENFinite(x) => (match b {
      case ENNaN => false
      case ENNegInf => false
      case ENPosInf => true
      case ENFinite(y) => x <= y
    })
  }
}

function ExtLt(a: ExtNum, b: ExtNum): bool
{
  match a {
    case ENNaN => false
    case ENPosInf => false
    case ENNegInf => !b.ENNaN? && !b.ENNegInf?
    case ENFinite(x) => (match b {
      case ENNaN => false
      case ENNegInf => false
      case ENPosInf => true
      case ENFinite(y) => x < y
    })
  }
}

function ExtGt(a: ExtNum, b: ExtNum): bool
{
  ExtLt(b, a)
}

function ToExtNum(x: NumInput): ExtNum
{
  match x
  case NFinite(v, _) => ENFinite(v)
  case NPosInf => ENPosInf
  case NNegInf => ENNegInf
  case NNaN => ENNaN
  case NMissing => ENFinite(0.0)
  case NNull => ENFinite(0.0)
}

function VoucherAmt(x: NumInput): ExtNum
{
  match x
  case NFinite(v, _) => ENFinite(v)
  case NPosInf => ENPosInf
  case NNegInf => ENNegInf
  case NNaN => ENFinite(0.0)
  case NMissing => ENFinite(0.0)
  case NNull => ENFinite(0.0)
}

function IsStrictZero(x: NumInput): bool
{
  x == NMissing || x == NFinite(0.0, true)
}

function ScalarTruthy(v: ScalarVal): bool
{
  match v
  case SVUndefined => false
  case SVNull => false
  case SVStr(s) => |s| > 0
  case SVBool(b) => b
  case SVNum(n) =>
    match n
    case ENFinite(x) => x != 0.0
    case ENNaN => false
    case ENPosInf => true
    case ENNegInf => true
}

function VoucherIdStr(v: Voucher): seq<char>
{
  if ScalarTruthy(v.voucher_id) then v.voucher_id_str else ""
}

function {:opaque} RedeemedTotal(vs: seq<Voucher>): ExtNum
  decreases |vs|
{
  if |vs| == 0 then ENFinite(0.0)
  else if vs[|vs| - 1].redeemed then ExtAdd(RedeemedTotal(vs[..|vs| - 1]), VoucherAmt(vs[|vs| - 1].amount))
  else RedeemedTotal(vs[..|vs| - 1])
}

function {:opaque} UnredeemedValue(vs: seq<Voucher>): ExtNum
  decreases |vs|
{
  if |vs| == 0 then ENFinite(0.0)
  else if !vs[|vs| - 1].redeemed then ExtAdd(UnredeemedValue(vs[..|vs| - 1]), VoucherAmt(vs[|vs| - 1].amount))
  else UnredeemedValue(vs[..|vs| - 1])
}

function {:opaque} RedeemedCount(vs: seq<Voucher>): int
  decreases |vs|
{
  if |vs| == 0 then 0
  else RedeemedCount(vs[..|vs| - 1]) + (if vs[|vs| - 1].redeemed then 1 else 0)
}

function FindingsFor(v: Voucher, asset: ScalarVal): seq<Finding>
{
  (if !v.redeemed then [FindingUnredeemed(v.voucher_id, "UNREDEEMED", VoucherAmt(v.amount), if ScalarTruthy(v.currency) then v.currency else asset)] else [])
  + (if !v.has_signed_at then [FindingMissingSignedAt(v.voucher_id, "MISSING_SIGNED_AT")] else [])
}

function {:opaque} AllFindings(vs: seq<Voucher>, asset: ScalarVal): seq<Finding>
  decreases |vs|
{
  if |vs| == 0 then []
  else AllFindings(vs[..|vs| - 1], asset) + FindingsFor(vs[|vs| - 1], asset)
}

function {:opaque} AllIds(vs: seq<Voucher>): seq<seq<char>>
  decreases |vs|
{
  if |vs| == 0 then []
  else AllIds(vs[..|vs| - 1]) + [VoucherIdStr(vs[|vs| - 1])]
}

function SeqLeq(a: seq<char>, b: seq<char>): bool
  decreases |a| + |b|
{
  if |a| == 0 then true
  else if |b| == 0 then false
  else if a[0] < b[0] then true
  else if b[0] < a[0] then false
  else SeqLeq(a[1..], b[1..])
}

function InsertSorted(x: seq<char>, xs: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then [x]
  else if SeqLeq(x, xs[0]) then [x] + xs
  else [xs[0]] + InsertSorted(x, xs[1..])
}

function {:opaque} SortIds(xs: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then []
  else InsertSorted(xs[0], SortIds(xs[1..]))
}

function {:opaque} JoinPipe(xs: seq<seq<char>>): seq<char>
  decreases |xs|
{
  if |xs| == 0 then ""
  else if |xs| == 1 then xs[0]
  else xs[0] + "|" + JoinPipe(xs[1..])
}

method TwinCompute(
  vouchers: seq<Voucher>,
  onchain_tx_total: NumInput,
  tolerance_minor_units: NumInput,
  batch_id: ScalarVal,
  settlement_asset: ScalarVal,
  escrow_address: ScalarVal
) returns (o: Out)
  ensures o.voucher_count == |vouchers|
  ensures o.redeemed_count == RedeemedCount(vouchers)
  ensures o.redeemed_total == RedeemedTotal(vouchers)
  ensures o.unredeemed_value == UnredeemedValue(vouchers)
  ensures o.settlement_risk_window == o.unredeemed_value
  ensures o.batch_delta_minor_units == ExtSub(o.redeemed_total, ToExtNum(onchain_tx_total))
  ensures o.within_tolerance == ExtLeq(ExtAbs(o.batch_delta_minor_units), ToExtNum(tolerance_minor_units))
  ensures o.recon_verdict == (if |vouchers| == 0 && IsStrictZero(onchain_tx_total) then "empty" else if o.within_tolerance then "matched" else if ExtLt(o.batch_delta_minor_units, ExtNeg(ToExtNum(tolerance_minor_units))) then "short" else if ExtGt(o.batch_delta_minor_units, ToExtNum(tolerance_minor_units)) then "over" else "at-risk")
  ensures o.merkle_root_preimage == (if |vouchers| == 0 then "empty" else JoinPipe(SortIds(AllIds(vouchers))))
  ensures o.batch_id == (if batch_id == SVUndefined then SVStr("") else batch_id)
  ensures o.settlement_asset == (if settlement_asset == SVUndefined then SVStr("USDC") else settlement_asset)
  ensures o.escrow_address == (if ScalarTruthy(escrow_address) then escrow_address else SVNull)
  ensures o.voucher_findings == AllFindings(vouchers, o.settlement_asset)
  ensures o.note == NOTE_TEXT
  ensures o.status_asof == STATUS_ASOF_TEXT
{
  reveal RedeemedTotal, UnredeemedValue, RedeemedCount, AllFindings, AllIds;
  var resolvedBatchId := if batch_id == SVUndefined then SVStr("") else batch_id;
  var resolvedAsset := if settlement_asset == SVUndefined then SVStr("USDC") else settlement_asset;
  var resolvedEscrow := if ScalarTruthy(escrow_address) then escrow_address else SVNull;

  var redeemedTotal := ENFinite(0.0);
  var unredeemedValue := ENFinite(0.0);
  var redeemedCount := 0;
  var findings: seq<Finding> := [];
  var ids: seq<seq<char>> := [];

  var i := 0;
  while i < |vouchers|
    invariant 0 <= i <= |vouchers|
    invariant redeemedTotal == RedeemedTotal(vouchers[..i])
    invariant unredeemedValue == UnredeemedValue(vouchers[..i])
    invariant redeemedCount == RedeemedCount(vouchers[..i])
    invariant findings == AllFindings(vouchers[..i], resolvedAsset)
    invariant ids == AllIds(vouchers[..i])
  {
    var v := vouchers[i];
    var amt := VoucherAmt(v.amount);
    var idStr := VoucherIdStr(v);
    ids := ids + [idStr];
    if v.redeemed {
      redeemedTotal := ExtAdd(redeemedTotal, amt);
      redeemedCount := redeemedCount + 1;
    } else {
      unredeemedValue := ExtAdd(unredeemedValue, amt);
      var cur := if ScalarTruthy(v.currency) then v.currency else resolvedAsset;
      findings := findings + [FindingUnredeemed(v.voucher_id, "UNREDEEMED", amt, cur)];
    }
    if !v.has_signed_at {
      findings := findings + [FindingMissingSignedAt(v.voucher_id, "MISSING_SIGNED_AT")];
    }
    assert vouchers[..i + 1][..i] == vouchers[..i];
    assert vouchers[..i + 1][i] == vouchers[i];
    i := i + 1;
  }
  assert vouchers[..|vouchers|] == vouchers;

  var onchainNum := ToExtNum(onchain_tx_total);
  var tolNum := ToExtNum(tolerance_minor_units);
  var delta := ExtSub(redeemedTotal, onchainNum);
  var within := ExtLeq(ExtAbs(delta), tolNum);

  var verdict := "at-risk";
  if |vouchers| == 0 && IsStrictZero(onchain_tx_total) {
    verdict := "empty";
  } else if within {
    verdict := "matched";
  } else if ExtLt(delta, ExtNeg(tolNum)) {
    verdict := "short";
  } else if ExtGt(delta, tolNum) {
    verdict := "over";
  } else {
    verdict := "at-risk";
  }

  var merkle := "empty";
  if |ids| > 0 {
    var sorted := SortIds(ids);
    merkle := JoinPipe(sorted);
  }

  o := Out(
    verdict,
    findings,
    delta,
    redeemedTotal,
    unredeemedValue,
    unredeemedValue,
    merkle,
    |vouchers|,
    redeemedCount,
    resolvedBatchId,
    resolvedAsset,
    within,
    resolvedEscrow,
    NOTE_TEXT,
    STATUS_ASOF_TEXT
  );
}

method TwinComputeFull(
  vouchers: seq<Voucher>,
  onchain_tx_total: NumInput,
  tolerance_minor_units: NumInput,
  batch_id: ScalarVal,
  settlement_asset: ScalarVal,
  escrow_address: ScalarVal
) returns (o: Out)
{
  o := TwinCompute(vouchers, onchain_tx_total, tolerance_minor_units, batch_id, settlement_asset, escrow_address);
}

method AssertSpec(
  vouchers: seq<Voucher>,
  onchain_tx_total: NumInput,
  tolerance_minor_units: NumInput,
  batch_id: ScalarVal,
  settlement_asset: ScalarVal,
  escrow_address: ScalarVal
)
{
  var o := TwinCompute(vouchers, onchain_tx_total, tolerance_minor_units, batch_id, settlement_asset, escrow_address);
  assert o.voucher_count == |vouchers|;
  assert o.redeemed_count == RedeemedCount(vouchers);
  assert o.redeemed_total == RedeemedTotal(vouchers);
  assert o.unredeemed_value == UnredeemedValue(vouchers);
  assert o.settlement_risk_window == o.unredeemed_value;
  assert o.batch_delta_minor_units == ExtSub(o.redeemed_total, ToExtNum(onchain_tx_total));
  assert o.within_tolerance == ExtLeq(ExtAbs(o.batch_delta_minor_units), ToExtNum(tolerance_minor_units));
  assert o.recon_verdict == (if |vouchers| == 0 && IsStrictZero(onchain_tx_total) then "empty" else if o.within_tolerance then "matched" else if ExtLt(o.batch_delta_minor_units, ExtNeg(ToExtNum(tolerance_minor_units))) then "short" else if ExtGt(o.batch_delta_minor_units, ToExtNum(tolerance_minor_units)) then "over" else "at-risk");
  assert o.merkle_root_preimage == (if |vouchers| == 0 then "empty" else JoinPipe(SortIds(AllIds(vouchers))));
  assert o.batch_id == (if batch_id == SVUndefined then SVStr("") else batch_id);
  assert o.settlement_asset == (if settlement_asset == SVUndefined then SVStr("USDC") else settlement_asset);
  assert o.escrow_address == (if ScalarTruthy(escrow_address) then escrow_address else SVNull);
  assert o.voucher_findings == AllFindings(vouchers, o.settlement_asset);
  assert o.note == NOTE_TEXT;
  assert o.status_asof == STATUS_ASOF_TEXT;
}

lemma WitnessDefaultInputs()
  ensures RedeemedCount([]) == 0
  ensures RedeemedTotal([]) == ENFinite(0.0)
  ensures UnredeemedValue([]) == ENFinite(0.0)
  ensures IsStrictZero(NMissing)
  ensures ExtSub(ENFinite(0.0), ToExtNum(NMissing)) == ENFinite(0.0)
  ensures ExtLeq(ExtAbs(ENFinite(0.0)), ToExtNum(NMissing))
  ensures AllFindings([], SVStr("USDC")) == []
{
  reveal RedeemedCount, RedeemedTotal, UnredeemedValue, AllFindings;
  assert ToExtNum(NMissing) == ENFinite(0.0);
  assert ExtNeg(ENFinite(0.0)) == ENFinite(0.0);
  assert ExtAbs(ENFinite(0.0)) == ENFinite(0.0);
}

lemma WitnessMixedBatch()
  ensures RedeemedCount([Voucher(SVStr("v2"), "v2", NFinite(100.5, true), SVStr("USDC"), true, true), Voucher(SVStr("v1"), "v1", NFinite(25.0, true), SVUndefined, false, false)]) == 1
  ensures RedeemedTotal([Voucher(SVStr("v2"), "v2", NFinite(100.5, true), SVStr("USDC"), true, true), Voucher(SVStr("v1"), "v1", NFinite(25.0, true), SVUndefined, false, false)]) == ENFinite(100.5)
  ensures UnredeemedValue([Voucher(SVStr("v2"), "v2", NFinite(100.5, true), SVStr("USDC"), true, true), Voucher(SVStr("v1"), "v1", NFinite(25.0, true), SVUndefined, false, false)]) == ENFinite(25.0)
  ensures JoinPipe(SortIds(AllIds([Voucher(SVStr("v2"), "v2", NFinite(100.5, true), SVStr("USDC"), true, true), Voucher(SVStr("v1"), "v1", NFinite(25.0, true), SVUndefined, false, false)]))) == "v1|v2"
  ensures AllFindings([Voucher(SVStr("v2"), "v2", NFinite(100.5, true), SVStr("USDC"), true, true), Voucher(SVStr("v1"), "v1", NFinite(25.0, true), SVUndefined, false, false)], SVStr("USDC")) == [
    FindingUnredeemed(SVStr("v1"), "UNREDEEMED", ENFinite(25.0), SVStr("USDC")),
    FindingMissingSignedAt(SVStr("v1"), "MISSING_SIGNED_AT")
  ]
{
  reveal RedeemedCount, RedeemedTotal, UnredeemedValue, AllIds, SortIds, JoinPipe, AllFindings;
  var v1 := Voucher(SVStr("v2"), "v2", NFinite(100.5, true), SVStr("USDC"), true, true);
  var v2 := Voucher(SVStr("v1"), "v1", NFinite(25.0, true), SVUndefined, false, false);
  var vs := [v1, v2];
  assert [v1][..0] == [];
  assert vs[..1] == [v1];
  assert RedeemedCount([v1]) == 1;
  assert RedeemedTotal([v1]) == ENFinite(100.5);
  assert UnredeemedValue([v1]) == ENFinite(0.0);
  assert AllIds([v1]) == ["v2"];
  assert AllIds(vs) == ["v2", "v1"];
  assert SortIds(["v2", "v1"]) == ["v1", "v2"];
  assert JoinPipe(["v1", "v2"]) == "v1|v2";
  assert FindingsFor(v1, SVStr("USDC")) == [];
  assert AllFindings([v1], SVStr("USDC")) == [];
  assert FindingsFor(v2, SVStr("USDC")) == [
    FindingUnredeemed(SVStr("v1"), "UNREDEEMED", ENFinite(25.0), SVStr("USDC")),
    FindingMissingSignedAt(SVStr("v1"), "MISSING_SIGNED_AT")
  ];
}

lemma WitnessNegativeToleranceAndNaN()
  ensures !ExtLeq(ExtAbs(ENFinite(0.0)), ToExtNum(NFinite(-1.0, true))) &&
          ExtLt(ENFinite(0.0), ExtNeg(ToExtNum(NFinite(-1.0, true)))) &&
          !ExtLeq(ExtAbs(ENFinite(0.0)), ToExtNum(NNaN)) &&
          !ExtLt(ENFinite(0.0), ExtNeg(ToExtNum(NNaN))) &&
          !ExtGt(ENFinite(0.0), ToExtNum(NNaN))
{
}
