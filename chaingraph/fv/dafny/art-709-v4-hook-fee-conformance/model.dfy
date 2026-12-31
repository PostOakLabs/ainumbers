// Uniswap v4 hook fee conformance verification model.

datatype OptInt = AbsentInt | PresentInt(v: int)
datatype OptBool = AbsentBool | PresentBool(v: bool)
datatype OptStr = AbsentStr | PresentStr(v: string)
datatype FieldValInt = FMissing | FNull | FInt(v: int) | FOther
datatype ObjKind = ObjMissing | ObjNull | ObjPlain | ObjOther
datatype ArrKind = ArrMissing | ArrNull | ArrPresent | ArrOther

datatype SplitInput = SplitInput(
  is_obj: bool,
  recipient_label: OptStr,
  share_bps: OptInt,
  raw_str: string
)

datatype SwapInput = SwapInput(
  is_obj: bool,
  index: OptInt,
  zero_for_one: OptBool,
  amount_in: OptInt,
  emitted_fee_pips: OptInt,
  has_override: bool,
  lp_fee_override: OptInt,
  lp_fee_override_raw: string,
  exact_out: bool,
  raw_str: string
)

datatype Input = Input(
  protocol_fee: FieldValInt,
  protocol_fee_raw: string,
  pool_fee: FieldValInt,
  pool_fee_raw: string,
  bounds_kind: ObjKind,
  min_pips: OptInt,
  max_pips: OptInt,
  bounds_raw: string,
  charge_kind: ObjKind,
  rate_pips: OptInt,
  charge_raw: string,
  splits_is_array: bool,
  splits_raw: string,
  splits: seq<SplitInput>,
  total_cap_pips: FieldValInt,
  total_cap_raw: string,
  swaps_kind: ArrKind,
  swaps_raw: string,
  swaps: seq<SwapInput>
)

datatype RecipientAccrual = RecipientAccrual(
  recipient_label: string,
  amount: int,
  remainder: int
)

datatype CapCheck = NoCapCheck | CapCheckVal(combined_pips: int, cap_pips: int, ok: bool)

datatype SwapOut = SwapOut(
  index: int,
  zero_for_one: bool,
  amount_in: int,
  has_lp_fee: bool,
  lp_fee_pips: int,
  lp_fee_source: string,
  lp_fee_within_declared_bounds: bool,
  protocol_fee_direction_pips: int,
  swap_fee_pips: int,
  emitted_fee_pips: int,
  status: string,
  hook_charge_amount: int,
  hook_charge_remainder: int,
  hook_charge_per_recipient: seq<RecipientAccrual>,
  lp_revenue_amount: int,
  protocol_revenue_amount: int,
  cap_check: CapCheck,
  indeterminate_reason: string
)

datatype Output = Output(
  refused: bool,
  error: string,
  error_code: string,
  detail: string,
  protocol_fee: int,
  protocol_fee_valid: bool,
  protocol_fee_zero_for_one_pips: int,
  protocol_fee_one_for_zero_pips: int,
  pool_fee: int,
  pool_fee_is_dynamic: bool,
  min_pips: int,
  max_pips: int,
  has_total_cap: bool,
  total_cap_pips: int,
  rate_pips: int,
  splits_sum_bps: int,
  splits_ok: bool,
  total_cap_ok: bool,
  per_swap: seq<SwapOut>,
  swaps_count: nat,
  conforms_count: nat,
  out_of_bounds_count: nat,
  fee_mismatch_count: nat,
  indeterminate_count: nat,
  fee_story_explained: bool,
  tot_lp_revenue: int,
  tot_protocol_revenue: int,
  tot_hook_charge: int,
  tot_hook_remainder: int,
  tot_per_recipient: seq<RecipientAccrual>,
  v4_core_commit: string,
  assumptions: seq<string>
)

const PIPS_DENOM: int := 1000000
const MAX_LP_FEE: int := 1000000
const MAX_SWAP_FEE: int := 1000000
const MAX_PROTOCOL_FEE: int := 1000
const DYNAMIC_FEE_FLAG: int := 0x800000
const OVERRIDE_FEE_FLAG: int := 0x400000
const UINT24_MAX: int := 0xffffff
const MAX_SAFE_INT: int := 9007199254740991
const V4_CORE_COMMIT: string := "a7cf038cd568801a79a9b4cf92cd5b52c95c8585"

const INDET_DYNAMIC_NO_OVR: string := "DYNAMIC_POOL_FEE_WITHOUT_OVERRIDE: the LP fee is set per-swap on chain and was not supplied"
const INDET_EXACT_OUT: string := "EXACT_OUT_SWAP: v4 reverts an exact-out swap that would pay a 100% fee; this node does not model reverts"

const ASSUMPTIONS: seq<string> := [
  "Fee rules pinned to Uniswap v4-core at commit a7cf038cd568801a79a9b4cf92cd5b52c95c8585: LPFeeLibrary.sol (flags, MAX_LP_FEE), ProtocolFeeLibrary.sol (isValidProtocolFee, calculateSwapFee), Pool.sol L301-320 (fee composition and the emitted Swap fee), SwapMath.sol MAX_SWAP_FEE.",
  "calculateSwapFee replica: swapFee = protocolFee + lpFee - floor(protocolFee * lpFee / 1000000), in pips, per direction; a zero protocol fee means the whole fee is the LP fee.",
  "All monetary accruals are integer floor divisions in BigInt; every division remainder is reported and never silently dropped.",
  "LP revenue (amount_in * lpFee / 1e6) is reported separately and is never netted against the hook charge: LP revenue stays LP revenue.",
  "An exact-out swap whose composed fee is at or above MAX_SWAP_FEE is reported INDETERMINATE: v4 reverts that swap and this node does not model reverts. An exact-in swap at that fee is not reverted and is checked like any other swap.",
  "A per-swap LP-fee override is read only on a dynamic pool (pool_fee exactly 0x800000); on a static pool it is ignored and the pool fee applies. An LP fee above MAX_LP_FEE (1000000) is reported OUT_OF_BOUNDS.",
  "A dynamic pool fee (0x800000) without a per-swap override leaves the LP fee unknowable to an off-chain observer and is reported INDETERMINATE.",
  "Zero network: the node never reads a chain and recomputes only the caller-supplied declared values and emitted fees."
]

function IntToString(n: int): string
{
  if n < 0 then "-" + NatToString(-n)
  else NatToString(n)
}

function NatToString(n: nat): string
  decreases n
{
  var d := n % 10;
  var ch := match d
    case 0 => "0" case 1 => "1" case 2 => "2" case 3 => "3" case 4 => "4"
    case 5 => "5" case 6 => "6" case 7 => "7" case 8 => "8" case _ => "9";
  if n < 10 then ch else NatToString(n / 10) + ch
}

predicate IsUint(x: OptInt, maxVal: int)
{
  x.PresentInt? && 0 <= x.v <= maxVal
}

predicate IsUintF(x: FieldValInt, maxVal: int)
{
  x.FInt? && 0 <= x.v <= maxVal
}

predicate HasTotalCap(x: FieldValInt)
{
  !(x.FMissing? || x.FNull?)
}

function RawF(x: FieldValInt, raw: string): string
{
  if x.FMissing? || x.FNull? then "null" else raw
}

function RawObj(k: ObjKind, raw: string): string
{
  if k.ObjMissing? || k.ObjNull? then "null" else raw
}

function RawArr(k: ArrKind, raw: string): string
{
  if k.ArrMissing? || k.ArrNull? then "null" else raw
}

predicate SplitValid(s: SplitInput)
{
  s.is_obj && s.recipient_label.PresentStr? && |s.recipient_label.v| > 0 && IsUint(s.share_bps, 10000)
}

predicate SwapCoreValid(s: SwapInput)
{
  s.is_obj && s.index.PresentInt? && s.zero_for_one.PresentBool? && IsUint(s.amount_in, MAX_SAFE_INT) && IsUint(s.emitted_fee_pips, UINT24_MAX)
}

predicate SwapOverrideValid(s: SwapInput)
{
  !s.has_override || IsUint(s.lp_fee_override, UINT24_MAX)
}

function FirstBadSplit(xs: seq<SplitInput>): int
{
  if |xs| == 0 then -1
  else if !SplitValid(xs[0]) then 0
  else
    var r := FirstBadSplit(xs[1..]);
    if r == -1 then -1 else r + 1
}

lemma LemmaFirstBadSplit(xs: seq<SplitInput>)
  ensures -1 <= FirstBadSplit(xs) < |xs|
  ensures FirstBadSplit(xs) == -1 <==> (forall i {:trigger xs[i]} :: 0 <= i < |xs| ==> SplitValid(xs[i]))
{
  if |xs| > 0 && SplitValid(xs[0]) {
    LemmaFirstBadSplit(xs[1..]);
  }
}

function FirstBadSwap(xs: seq<SwapInput>): int
{
  if |xs| == 0 then -1
  else if !(SwapCoreValid(xs[0]) && SwapOverrideValid(xs[0])) then 0
  else
    var r := FirstBadSwap(xs[1..]);
    if r == -1 then -1 else r + 1
}

lemma LemmaFirstBadSwap(xs: seq<SwapInput>)
  ensures -1 <= FirstBadSwap(xs) < |xs|
  ensures FirstBadSwap(xs) == -1 <==> (forall i {:trigger xs[i]} :: 0 <= i < |xs| ==> SwapCoreValid(xs[i]) && SwapOverrideValid(xs[i]))
{
  if |xs| > 0 && SwapCoreValid(xs[0]) && SwapOverrideValid(xs[0]) {
    LemmaFirstBadSwap(xs[1..]);
  }
}

function HasIndexEarlier(xs: seq<SwapInput>, i: int): bool
  requires 0 <= i < |xs|
  requires forall k {:trigger xs[k]} :: 0 <= k < |xs| ==> xs[k].index.PresentInt?
{
  exists j {:trigger xs[j]} :: 0 <= j < i && xs[j].index.v == xs[i].index.v
}

function FirstDupSwapFrom(xs: seq<SwapInput>, i: int): int
  requires 0 <= i <= |xs|
  requires forall k {:trigger xs[k]} :: 0 <= k < |xs| ==> xs[k].index.PresentInt?
  decreases |xs| - i
{
  if i == |xs| then -1
  else if HasIndexEarlier(xs, i) then i
  else FirstDupSwapFrom(xs, i + 1)
}

lemma LemmaFirstDupSwapFrom(xs: seq<SwapInput>, i: int)
  requires 0 <= i <= |xs|
  requires forall k {:trigger xs[k]} :: 0 <= k < |xs| ==> xs[k].index.PresentInt?
  ensures FirstDupSwapFrom(xs, i) == -1 || (i <= FirstDupSwapFrom(xs, i) < |xs|)
  decreases |xs| - i
{
  if i < |xs| && !HasIndexEarlier(xs, i) {
    LemmaFirstDupSwapFrom(xs, i + 1);
  }
}

function FirstDupSwap(xs: seq<SwapInput>): int
  requires forall k {:trigger xs[k]} :: 0 <= k < |xs| ==> xs[k].index.PresentInt?
{
  FirstDupSwapFrom(xs, 0)
}

predicate ValidInput(inp: Input)
{
  IsUintF(inp.protocol_fee, 0xffffff) &&
  IsUintF(inp.pool_fee, 0xffffff) &&
  inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, 1000000) && IsUint(inp.max_pips, 1000000) && inp.min_pips.v <= inp.max_pips.v &&
  inp.charge_kind.ObjPlain? && IsUint(inp.rate_pips, 1000000) &&
  inp.splits_is_array && FirstBadSplit(inp.splits) == -1 &&
  (!HasTotalCap(inp.total_cap_pips) || IsUintF(inp.total_cap_pips, 1000000)) &&
  inp.swaps_kind.ArrPresent? && |inp.swaps| > 0 && FirstBadSwap(inp.swaps) == -1 &&
  (forall k {:trigger inp.swaps[k]} :: 0 <= k < |inp.swaps| ==> inp.swaps[k].index.PresentInt?) &&
  FirstDupSwap(inp.swaps) == -1
}

function CalculateSwapFee(protoDir: int, lpFee: int): int
  requires protoDir >= 0 && lpFee >= 0
{
  protoDir + lpFee - (protoDir * lpFee) / PIPS_DENOM
}

function MulDiv(a: int, b: int, d: int): int
  requires d > 0
{
  (a * b) / d
}

function MulMod(a: int, b: int, d: int): int
  requires d > 0
{
  (a * b) % d
}

function SumSplitBps(xs: seq<SplitInput>): int
  requires forall i {:trigger xs[i]} :: 0 <= i < |xs| ==> xs[i].share_bps.PresentInt?
{
  if |xs| == 0 then 0 else xs[0].share_bps.v + SumSplitBps(xs[1..])
}

function SplitAllocSum(hookCharge: int, xs: seq<SplitInput>): int
  requires forall i {:trigger xs[i]} :: 0 <= i < |xs| ==> xs[i].share_bps.PresentInt?
{
  if |xs| == 0 then 0
  else MulDiv(hookCharge, xs[0].share_bps.v, 10000) + SplitAllocSum(hookCharge, xs[1..])
}

function SumLpRevenue(xs: seq<SwapOut>): int
{
  if |xs| == 0 then 0 else xs[0].lp_revenue_amount + SumLpRevenue(xs[1..])
}

function SumProtoRevenue(xs: seq<SwapOut>): int
{
  if |xs| == 0 then 0 else xs[0].protocol_revenue_amount + SumProtoRevenue(xs[1..])
}

function SumHookCharge(xs: seq<SwapOut>): int
{
  if |xs| == 0 then 0 else xs[0].hook_charge_amount + SumHookCharge(xs[1..])
}

function SumHookRemainder(xs: seq<SwapOut>): int
{
  if |xs| == 0 then 0 else xs[0].hook_charge_remainder + SumHookRemainder(xs[1..])
}

function SumRecipAmount(xs: seq<SwapOut>, j: nat): int
{
  if |xs| == 0 then 0
  else (if j < |xs[0].hook_charge_per_recipient| then xs[0].hook_charge_per_recipient[j].amount else 0) + SumRecipAmount(xs[1..], j)
}

function SumRecipRemainder(xs: seq<SwapOut>, j: nat): int
{
  if |xs| == 0 then 0
  else (if j < |xs[0].hook_charge_per_recipient| then xs[0].hook_charge_per_recipient[j].remainder else 0) + SumRecipRemainder(xs[1..], j)
}

function DistinctLabels(xs: seq<SplitInput>): seq<string>
  requires forall i {:trigger xs[i]} :: 0 <= i < |xs| ==> xs[i].recipient_label.PresentStr?
{
  if |xs| == 0 then []
  else
    var prev := DistinctLabels(xs[..|xs| - 1]);
    var lbl := xs[|xs| - 1].recipient_label.v;
    if lbl in prev then prev else prev + [lbl]
}

function SumRecipAmountForLabelInRow(recips: seq<RecipientAccrual>, lbl: string): int
{
  if |recips| == 0 then 0
  else (if recips[0].recipient_label == lbl then recips[0].amount else 0) + SumRecipAmountForLabelInRow(recips[1..], lbl)
}

function SumRecipRemForLabelInRow(recips: seq<RecipientAccrual>, lbl: string): int
{
  if |recips| == 0 then 0
  else (if recips[0].recipient_label == lbl then recips[0].remainder else 0) + SumRecipRemForLabelInRow(recips[1..], lbl)
}

function SumRecipAmountByLabel(xs: seq<SwapOut>, lbl: string): int
{
  if |xs| == 0 then 0
  else SumRecipAmountForLabelInRow(xs[0].hook_charge_per_recipient, lbl) + SumRecipAmountByLabel(xs[1..], lbl)
}

function SumRecipRemByLabel(xs: seq<SwapOut>, lbl: string): int
{
  if |xs| == 0 then 0
  else SumRecipRemForLabelInRow(xs[0].hook_charge_per_recipient, lbl) + SumRecipRemByLabel(xs[1..], lbl)
}

method AggregateRecipientsByLabel(splits: seq<SplitInput>, rows: seq<SwapOut>) returns (agg: seq<RecipientAccrual>)
  requires forall i {:trigger splits[i]} :: 0 <= i < |splits| ==> splits[i].recipient_label.PresentStr?
  ensures |agg| == |DistinctLabels(splits)|
  ensures forall j {:trigger agg[j]} :: 0 <= j < |agg| ==> agg[j] == RecipientAccrual(DistinctLabels(splits)[j], SumRecipAmountByLabel(rows, DistinctLabels(splits)[j]), SumRecipRemByLabel(rows, DistinctLabels(splits)[j]))
{
  var labels: seq<string> := [];
  var k := 0;
  while k < |splits|
    invariant 0 <= k <= |splits|
    invariant labels == DistinctLabels(splits[..k])
  {
    assert splits[..k + 1][..k] == splits[..k];
    var lbl := splits[k].recipient_label.v;
    if !(lbl in labels) {
      labels := labels + [lbl];
    }
    k := k + 1;
  }
  assert splits[..|splits|] == splits;

  agg := [];
  var li := 0;
  while li < |labels|
    invariant 0 <= li <= |labels|
    invariant |agg| == li
    invariant forall j {:trigger agg[j]} :: 0 <= j < li ==> agg[j] == RecipientAccrual(labels[j], SumRecipAmountByLabel(rows, labels[j]), SumRecipRemByLabel(rows, labels[j]))
  {
    var lbl := labels[li];
    var amt := SumRecipAmountByLabel(rows, lbl);
    var rem := SumRecipRemByLabel(rows, lbl);
    agg := agg + [RecipientAccrual(lbl, amt, rem)];
    li := li + 1;
  }
}

function CountStatus(xs: seq<SwapOut>, st: string): nat
{
  if |xs| == 0 then 0 else (if xs[0].status == st then 1 else 0) + CountStatus(xs[1..], st)
}

function AllCapsOk(xs: seq<SwapOut>): bool
{
  if |xs| == 0 then true else (xs[0].cap_check.CapCheckVal? ==> xs[0].cap_check.ok) && AllCapsOk(xs[1..])
}

lemma LemmaSumAppend(xs: seq<SwapOut>, x: SwapOut)
  ensures SumLpRevenue(xs + [x]) == SumLpRevenue(xs) + x.lp_revenue_amount
  ensures SumProtoRevenue(xs + [x]) == SumProtoRevenue(xs) + x.protocol_revenue_amount
  ensures SumHookCharge(xs + [x]) == SumHookCharge(xs) + x.hook_charge_amount
  ensures SumHookRemainder(xs + [x]) == SumHookRemainder(xs) + x.hook_charge_remainder
  ensures AllCapsOk(xs + [x]) == (AllCapsOk(xs) && (x.cap_check.CapCheckVal? ==> x.cap_check.ok))
  ensures forall st: string :: CountStatus(xs + [x], st) == CountStatus(xs, st) + (if x.status == st then 1 else 0)
  ensures forall j: nat :: SumRecipAmount(xs + [x], j) == SumRecipAmount(xs, j) + (if j < |x.hook_charge_per_recipient| then x.hook_charge_per_recipient[j].amount else 0)
  ensures forall j: nat :: SumRecipRemainder(xs + [x], j) == SumRecipRemainder(xs, j) + (if j < |x.hook_charge_per_recipient| then x.hook_charge_per_recipient[j].remainder else 0)
{
  if |xs| > 0 {
    assert (xs + [x])[0] == xs[0];
    assert (xs + [x])[1..] == xs[1..] + [x];
    LemmaSumAppend(xs[1..], x);
  }
}

lemma LemmaSplitAllocSumPrefix(hookCharge: int, xs: seq<SplitInput>, j: int)
  requires 0 <= j < |xs|
  requires forall k {:trigger xs[k]} :: 0 <= k < |xs| ==> xs[k].share_bps.PresentInt?
  ensures SplitAllocSum(hookCharge, xs[..j+1]) == SplitAllocSum(hookCharge, xs[..j]) + MulDiv(hookCharge, xs[j].share_bps.v, 10000)
{
  if j == 0 {
    assert xs[..1] == [xs[0]];
    assert xs[..0] == [];
  } else {
    assert xs[..j+1][0] == xs[0];
    assert xs[..j+1][1..] == xs[1..][..j];
    assert xs[..j][0] == xs[0];
    assert xs[..j][1..] == xs[1..][..j-1];
    LemmaSplitAllocSumPrefix(hookCharge, xs[1..], j - 1);
  }
}

function MakeRefusal(code: string, errLower: string, detail: string): Output
{
  Output(
    true, errLower, code, detail,
    0, false, 0, 0,
    0, false, 0, 0, false, 0, 0,
    0, false, false,
    [], 0, 0, 0, 0, 0, false,
    0, 0, 0, 0, [],
    V4_CORE_COMMIT, []
  )
}

method ValidateInput(inp: Input) returns (refused: bool, err: string, code: string, detail: string)
  ensures refused == !ValidInput(inp)
  ensures !IsUintF(inp.protocol_fee, 0xffffff) ==> (refused && err == "protocol_fee_invalid" && code == "PROTOCOL_FEE_INVALID" && detail == "protocol_fee must be a uint24 integer (0..16777215) packed as v4 stores it (low 12 bits zeroForOne, bits 12-23 oneForZero); got " + RawF(inp.protocol_fee, inp.protocol_fee_raw) + ".")
  ensures IsUintF(inp.protocol_fee, 0xffffff) && !IsUintF(inp.pool_fee, 0xffffff) ==> (refused && err == "pool_fee_invalid" && code == "POOL_FEE_INVALID" && detail == "pool_fee must be a uint24 integer (0..16777215): static pips or 0x800000 (dynamic); got " + RawF(inp.pool_fee, inp.pool_fee_raw) + ".")
  ensures IsUintF(inp.protocol_fee, 0xffffff) && IsUintF(inp.pool_fee, 0xffffff) && !(inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, 1000000) && IsUint(inp.max_pips, 1000000) && inp.min_pips.v <= inp.max_pips.v) ==> (refused && err == "lp_fee_bounds_invalid" && code == "LP_FEE_BOUNDS_INVALID" && detail == "declared_lp_fee_bounds must be { min_pips, max_pips } with 0 <= min <= max <= 1000000; got " + RawObj(inp.bounds_kind, inp.bounds_raw) + ".")
  ensures IsUintF(inp.protocol_fee, 0xffffff) && IsUintF(inp.pool_fee, 0xffffff) && (inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, 1000000) && IsUint(inp.max_pips, 1000000) && inp.min_pips.v <= inp.max_pips.v) && !(inp.charge_kind.ObjPlain? && IsUint(inp.rate_pips, 1000000)) ==> (refused && err == "hook_charge_invalid" && code == "HOOK_CHARGE_INVALID" && detail == "declared_hook_charge must be { rate_pips, splits: [...] } with rate_pips a pip integer 0..1000000; got " + RawObj(inp.charge_kind, inp.charge_raw) + ".")
  ensures IsUintF(inp.protocol_fee, 0xffffff) && IsUintF(inp.pool_fee, 0xffffff) && (inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, 1000000) && IsUint(inp.max_pips, 1000000) && inp.min_pips.v <= inp.max_pips.v) && (inp.charge_kind.ObjPlain? && IsUint(inp.rate_pips, 1000000)) && !inp.splits_is_array ==> (refused && err == "hook_charge_splits_invalid" && code == "HOOK_CHARGE_SPLITS_INVALID" && detail == "declared_hook_charge.splits must be an array of { recipient_label, share_bps }; got " + inp.splits_raw + ".")
  ensures IsUintF(inp.protocol_fee, 0xffffff) && IsUintF(inp.pool_fee, 0xffffff) && (inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, 1000000) && IsUint(inp.max_pips, 1000000) && inp.min_pips.v <= inp.max_pips.v) && (inp.charge_kind.ObjPlain? && IsUint(inp.rate_pips, 1000000)) && inp.splits_is_array && 0 <= FirstBadSplit(inp.splits) < |inp.splits| ==> (refused && err == "hook_charge_splits_invalid" && code == "HOOK_CHARGE_SPLITS_INVALID" && detail == "each split must be { recipient_label: string, share_bps: integer 0..10000 }; got " + inp.splits[FirstBadSplit(inp.splits)].raw_str + ".")
  ensures IsUintF(inp.protocol_fee, 0xffffff) && IsUintF(inp.pool_fee, 0xffffff) && (inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, 1000000) && IsUint(inp.max_pips, 1000000) && inp.min_pips.v <= inp.max_pips.v) && (inp.charge_kind.ObjPlain? && IsUint(inp.rate_pips, 1000000)) && inp.splits_is_array && FirstBadSplit(inp.splits) == -1 && (HasTotalCap(inp.total_cap_pips) && !IsUintF(inp.total_cap_pips, 1000000)) ==> (refused && err == "total_fee_cap_invalid" && code == "TOTAL_FEE_CAP_INVALID" && detail == "declared_total_fee_cap_pips, when present, must be a pip integer 0..1000000; got " + RawF(inp.total_cap_pips, inp.total_cap_raw) + ".")
  ensures IsUintF(inp.protocol_fee, 0xffffff) && IsUintF(inp.pool_fee, 0xffffff) && (inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, 1000000) && IsUint(inp.max_pips, 1000000) && inp.min_pips.v <= inp.max_pips.v) && (inp.charge_kind.ObjPlain? && IsUint(inp.rate_pips, 1000000)) && inp.splits_is_array && FirstBadSplit(inp.splits) == -1 && (!HasTotalCap(inp.total_cap_pips) || IsUintF(inp.total_cap_pips, 1000000)) && (!inp.swaps_kind.ArrPresent? || |inp.swaps| == 0) ==> (refused && err == "swaps_invalid" && code == "SWAPS_INVALID" && detail == "swaps must be a non-empty array of { index, zero_for_one, amount_in, emitted_fee_pips, lp_fee_override?, exact_out? }; got " + RawArr(inp.swaps_kind, inp.swaps_raw) + ".")
  ensures IsUintF(inp.protocol_fee, 0xffffff) && IsUintF(inp.pool_fee, 0xffffff) && (inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, 1000000) && IsUint(inp.max_pips, 1000000) && inp.min_pips.v <= inp.max_pips.v) && (inp.charge_kind.ObjPlain? && IsUint(inp.rate_pips, 1000000)) && inp.splits_is_array && FirstBadSplit(inp.splits) == -1 && (!HasTotalCap(inp.total_cap_pips) || IsUintF(inp.total_cap_pips, 1000000)) && inp.swaps_kind.ArrPresent? && |inp.swaps| > 0 && 0 <= FirstBadSwap(inp.swaps) < |inp.swaps| ==> (refused && (if !SwapCoreValid(inp.swaps[FirstBadSwap(inp.swaps)]) then err == "swap_entry_invalid" && code == "SWAP_ENTRY_INVALID" && detail == "each swap must carry an integer index, a boolean zero_for_one, a non-negative integer amount_in, and an integer emitted_fee_pips 0..16777215; got " + inp.swaps[FirstBadSwap(inp.swaps)].raw_str + "." else err == "lp_fee_override_invalid" && code == "LP_FEE_OVERRIDE_INVALID" && detail == "lp_fee_override, when present, must be a raw uint24 integer 0..16777215 (including the override flag bit); got " + inp.swaps[FirstBadSwap(inp.swaps)].lp_fee_override_raw + "."))
  ensures IsUintF(inp.protocol_fee, 0xffffff) && IsUintF(inp.pool_fee, 0xffffff) && (inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, 1000000) && IsUint(inp.max_pips, 1000000) && inp.min_pips.v <= inp.max_pips.v) && (inp.charge_kind.ObjPlain? && IsUint(inp.rate_pips, 1000000)) && inp.splits_is_array && FirstBadSplit(inp.splits) == -1 && (!HasTotalCap(inp.total_cap_pips) || IsUintF(inp.total_cap_pips, 1000000)) && inp.swaps_kind.ArrPresent? && |inp.swaps| > 0 && FirstBadSwap(inp.swaps) == -1 && (forall k {:trigger inp.swaps[k]} :: 0 <= k < |inp.swaps| ==> inp.swaps[k].index.PresentInt?) && 0 <= FirstDupSwap(inp.swaps) < |inp.swaps| ==> (refused && err == "swap_index_duplicate" && code == "SWAP_INDEX_DUPLICATE" && detail == "swap index " + IntToString(inp.swaps[FirstDupSwap(inp.swaps)].index.v) + " appears more than once.")
  ensures ValidInput(inp) ==> (!refused && err == "" && code == "" && detail == "")
{
  LemmaFirstBadSplit(inp.splits);
  LemmaFirstBadSwap(inp.swaps);
  if !IsUintF(inp.protocol_fee, UINT24_MAX) {
    return true, "protocol_fee_invalid", "PROTOCOL_FEE_INVALID",
      "protocol_fee must be a uint24 integer (0..16777215) packed as v4 stores it (low 12 bits zeroForOne, bits 12-23 oneForZero); got " + RawF(inp.protocol_fee, inp.protocol_fee_raw) + ".";
  }
  if !IsUintF(inp.pool_fee, UINT24_MAX) {
    return true, "pool_fee_invalid", "POOL_FEE_INVALID",
      "pool_fee must be a uint24 integer (0..16777215): static pips or 0x800000 (dynamic); got " + RawF(inp.pool_fee, inp.pool_fee_raw) + ".";
  }
  if !(inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, MAX_LP_FEE) && IsUint(inp.max_pips, MAX_LP_FEE) && inp.min_pips.v <= inp.max_pips.v) {
    return true, "lp_fee_bounds_invalid", "LP_FEE_BOUNDS_INVALID",
      "declared_lp_fee_bounds must be { min_pips, max_pips } with 0 <= min <= max <= 1000000; got " + RawObj(inp.bounds_kind, inp.bounds_raw) + ".";
  }
  if !(inp.charge_kind.ObjPlain? && IsUint(inp.rate_pips, MAX_LP_FEE)) {
    return true, "hook_charge_invalid", "HOOK_CHARGE_INVALID",
      "declared_hook_charge must be { rate_pips, splits: [...] } with rate_pips a pip integer 0..1000000; got " + RawObj(inp.charge_kind, inp.charge_raw) + ".";
  }
  if !inp.splits_is_array {
    return true, "hook_charge_splits_invalid", "HOOK_CHARGE_SPLITS_INVALID",
      "declared_hook_charge.splits must be an array of { recipient_label, share_bps }; got " + inp.splits_raw + ".";
  }
  var badSplit := FirstBadSplit(inp.splits);
  if badSplit >= 0 {
    return true, "hook_charge_splits_invalid", "HOOK_CHARGE_SPLITS_INVALID",
      "each split must be { recipient_label: string, share_bps: integer 0..10000 }; got " + inp.splits[badSplit].raw_str + ".";
  }
  if HasTotalCap(inp.total_cap_pips) && !IsUintF(inp.total_cap_pips, MAX_LP_FEE) {
    return true, "total_fee_cap_invalid", "TOTAL_FEE_CAP_INVALID",
      "declared_total_fee_cap_pips, when present, must be a pip integer 0..1000000; got " + RawF(inp.total_cap_pips, inp.total_cap_raw) + ".";
  }
  if !inp.swaps_kind.ArrPresent? || |inp.swaps| == 0 {
    return true, "swaps_invalid", "SWAPS_INVALID",
      "swaps must be a non-empty array of { index, zero_for_one, amount_in, emitted_fee_pips, lp_fee_override?, exact_out? }; got " + RawArr(inp.swaps_kind, inp.swaps_raw) + ".";
  }
  var badSwap := FirstBadSwap(inp.swaps);
  if badSwap >= 0 {
    if !SwapCoreValid(inp.swaps[badSwap]) {
      return true, "swap_entry_invalid", "SWAP_ENTRY_INVALID",
        "each swap must carry an integer index, a boolean zero_for_one, a non-negative integer amount_in, and an integer emitted_fee_pips 0..16777215; got " + inp.swaps[badSwap].raw_str + ".";
    } else {
      return true, "lp_fee_override_invalid", "LP_FEE_OVERRIDE_INVALID",
        "lp_fee_override, when present, must be a raw uint24 integer 0..16777215 (including the override flag bit); got " + inp.swaps[badSwap].lp_fee_override_raw + ".";
    }
  }
  LemmaFirstDupSwapFrom(inp.swaps, 0);
  var dupSwap := FirstDupSwap(inp.swaps);
  if dupSwap >= 0 {
    return true, "swap_index_duplicate", "SWAP_INDEX_DUPLICATE",
      "swap index " + IntToString(inp.swaps[dupSwap].index.v) + " appears more than once.";
  }
  return false, "", "", "";
}

method ComputeSingleSwap(
  s: SwapInput, isDyn: bool, poolFee: int, minPips: int, maxPips: int,
  p01: int, p10: int, ratePips: int, splits: seq<SplitInput>,
  hasTotalCap: bool, totalCapPips: int, totRecipsIn: seq<RecipientAccrual>
) returns (row: SwapOut, totRecipsOut: seq<RecipientAccrual>)
  requires SwapCoreValid(s) && SwapOverrideValid(s)
  requires 0 <= poolFee <= UINT24_MAX && 0 <= p01 <= 4095 && 0 <= p10 <= 4095 && 0 <= ratePips <= MAX_LP_FEE
  requires forall k {:trigger splits[k]} :: 0 <= k < |splits| ==> splits[k].is_obj && splits[k].recipient_label.PresentStr? && |splits[k].recipient_label.v| > 0 && splits[k].share_bps.PresentInt? && 0 <= splits[k].share_bps.v <= 10000
  requires |totRecipsIn| == |splits|
  ensures |totRecipsOut| == |splits|
  ensures row.index == s.index.v && row.zero_for_one == s.zero_for_one.v && row.amount_in == s.amount_in.v && row.emitted_fee_pips == s.emitted_fee_pips.v
  ensures row.protocol_fee_direction_pips == (if s.zero_for_one.v then p01 else p10)
  ensures row.has_lp_fee == ((isDyn && s.has_override && (s.lp_fee_override.v / 0x400000) % 2 == 1) || !isDyn)
  ensures row.has_lp_fee ==> row.lp_fee_pips == (if isDyn && s.has_override && (s.lp_fee_override.v / 0x400000) % 2 == 1 then s.lp_fee_override.v - 0x400000 else poolFee)
  ensures row.has_lp_fee ==> row.lp_fee_source == (if isDyn && s.has_override && (s.lp_fee_override.v / 0x400000) % 2 == 1 then "override" else "pool_static")
  ensures row.has_lp_fee ==> row.lp_fee_within_declared_bounds == (row.lp_fee_pips >= minPips && row.lp_fee_pips <= maxPips && row.lp_fee_pips <= 1000000)
  ensures row.has_lp_fee ==> row.swap_fee_pips == CalculateSwapFee(row.protocol_fee_direction_pips, row.lp_fee_pips)
  ensures row.has_lp_fee ==> row.hook_charge_amount == MulDiv(s.amount_in.v, ratePips, 1000000)
  ensures row.has_lp_fee ==> row.hook_charge_remainder == row.hook_charge_amount - SplitAllocSum(row.hook_charge_amount, splits)
  ensures row.has_lp_fee ==> row.lp_revenue_amount == MulDiv(s.amount_in.v, row.lp_fee_pips, 1000000)
  ensures row.has_lp_fee ==> row.protocol_revenue_amount == MulDiv(s.amount_in.v, row.protocol_fee_direction_pips, 1000000)
  ensures row.has_lp_fee ==> |row.hook_charge_per_recipient| == |splits| && (forall j {:trigger row.hook_charge_per_recipient[j]} :: 0 <= j < |splits| ==> row.hook_charge_per_recipient[j] == RecipientAccrual(splits[j].recipient_label.v, MulDiv(row.hook_charge_amount, splits[j].share_bps.v, 10000), MulMod(row.hook_charge_amount, splits[j].share_bps.v, 10000)))
  ensures row.has_lp_fee ==> row.cap_check == (if hasTotalCap then CapCheckVal(row.swap_fee_pips + ratePips, totalCapPips, row.swap_fee_pips + ratePips <= totalCapPips) else NoCapCheck)
  ensures row.has_lp_fee ==> row.indeterminate_reason == (if s.exact_out && row.lp_fee_pips <= 1000000 && row.swap_fee_pips >= 1000000 then INDET_EXACT_OUT else "")
  ensures row.has_lp_fee ==> row.status == (if s.exact_out && row.lp_fee_pips <= 1000000 && row.swap_fee_pips >= 1000000 then "INDETERMINATE" else if !row.lp_fee_within_declared_bounds then "OUT_OF_BOUNDS" else if row.swap_fee_pips != s.emitted_fee_pips.v then "FEE_MISMATCH" else "CONFORMS")
  ensures !row.has_lp_fee ==> (row.lp_fee_pips == 0 && row.lp_fee_source == "" && !row.lp_fee_within_declared_bounds && row.swap_fee_pips == 0 && row.hook_charge_amount == 0 && row.hook_charge_remainder == 0 && row.hook_charge_per_recipient == [] && row.lp_revenue_amount == 0 && row.protocol_revenue_amount == 0 && row.cap_check == NoCapCheck && row.indeterminate_reason == INDET_DYNAMIC_NO_OVR && row.status == "INDETERMINATE")
  ensures forall j {:trigger totRecipsOut[j]} :: 0 <= j < |splits| ==> totRecipsOut[j] == RecipientAccrual(totRecipsIn[j].recipient_label, totRecipsIn[j].amount + (if j < |row.hook_charge_per_recipient| then row.hook_charge_per_recipient[j].amount else 0), totRecipsIn[j].remainder + (if j < |row.hook_charge_per_recipient| then row.hook_charge_per_recipient[j].remainder else 0))
{
  totRecipsOut := totRecipsIn;
  var pDir := if s.zero_for_one.v then p01 else p10;
  var hasOvr := isDyn && s.has_override && (s.lp_fee_override.v / OVERRIDE_FEE_FLAG) % 2 == 1;

  var hasLp := false;
  var lpFee := 0;
  var lpSrc := "";
  var indetReason := "";

  if hasOvr {
    lpFee := s.lp_fee_override.v - OVERRIDE_FEE_FLAG;
    lpSrc := "override";
    hasLp := true;
  } else if !isDyn {
    lpFee := poolFee;
    lpSrc := "pool_static";
    hasLp := true;
  } else {
    indetReason := INDET_DYNAMIC_NO_OVR;
  }

  var swapFee := 0;
  var inBounds := false;
  var hCharge := 0;
  var hRem := 0;
  var rowRecips: seq<RecipientAccrual> := [];
  var lpRev := 0;
  var protoRev := 0;
  var capChk := NoCapCheck;

  if hasLp {
    inBounds := lpFee >= minPips && lpFee <= maxPips && lpFee <= MAX_LP_FEE;
    swapFee := CalculateSwapFee(pDir, lpFee);
    if s.exact_out && lpFee <= MAX_LP_FEE && swapFee >= MAX_SWAP_FEE {
      indetReason := INDET_EXACT_OUT;
    }
    hCharge := MulDiv(s.amount_in.v, ratePips, PIPS_DENOM);
    lpRev := MulDiv(s.amount_in.v, lpFee, PIPS_DENOM);
    protoRev := MulDiv(s.amount_in.v, pDir, PIPS_DENOM);

    var allocTotal: int := 0;
    var j := 0;
    while j < |splits|
      invariant 0 <= j <= |splits|
      invariant |rowRecips| == j
      invariant |totRecipsOut| == |splits|
      invariant allocTotal == SplitAllocSum(hCharge, splits[..j])
      invariant forall t {:trigger rowRecips[t]} :: 0 <= t < j ==> rowRecips[t] == RecipientAccrual(splits[t].recipient_label.v, MulDiv(hCharge, splits[t].share_bps.v, 10000), MulMod(hCharge, splits[t].share_bps.v, 10000))
      invariant forall t {:trigger totRecipsOut[t]} :: 0 <= t < j ==> totRecipsOut[t] == RecipientAccrual(totRecipsIn[t].recipient_label, totRecipsIn[t].amount + rowRecips[t].amount, totRecipsIn[t].remainder + rowRecips[t].remainder)
      invariant forall t {:trigger totRecipsOut[t]} :: j <= t < |splits| ==> totRecipsOut[t] == totRecipsIn[t]
    {
      LemmaSplitAllocSumPrefix(hCharge, splits, j);
      var amt := MulDiv(hCharge, splits[j].share_bps.v, 10000);
      var rem := MulMod(hCharge, splits[j].share_bps.v, 10000);
      rowRecips := rowRecips + [RecipientAccrual(splits[j].recipient_label.v, amt, rem)];
      totRecipsOut := totRecipsOut[j := RecipientAccrual(totRecipsOut[j].recipient_label, totRecipsOut[j].amount + amt, totRecipsOut[j].remainder + rem)];
      allocTotal := allocTotal + amt;
      j := j + 1;
    }
    assert splits[..|splits|] == splits;
    hRem := hCharge - allocTotal;

    if hasTotalCap {
      var combined := swapFee + ratePips;
      capChk := CapCheckVal(combined, totalCapPips, combined <= totalCapPips);
    }
  }

  var status :=
    if indetReason != "" then "INDETERMINATE"
    else if !inBounds then "OUT_OF_BOUNDS"
    else if swapFee != s.emitted_fee_pips.v then "FEE_MISMATCH"
    else "CONFORMS";

  row := SwapOut(
    s.index.v, s.zero_for_one.v, s.amount_in.v,
    hasLp, lpFee, lpSrc, inBounds,
    pDir, swapFee, s.emitted_fee_pips.v, status,
    hCharge, hRem, rowRecips, lpRev, protoRev,
    capChk, indetReason
  );
}

method TwinCompute(inp: Input) returns (o: Output)
  ensures o.v4_core_commit == "a7cf038cd568801a79a9b4cf92cd5b52c95c8585"
  ensures o.refused == !ValidInput(inp)
  ensures o.refused ==> (o.per_swap == [] && o.assumptions == [] && o.tot_per_recipient == [] && o.swaps_count == 0)
  ensures !IsUintF(inp.protocol_fee, 0xffffff) ==> (o.error == "protocol_fee_invalid" && o.error_code == "PROTOCOL_FEE_INVALID" && o.detail == "protocol_fee must be a uint24 integer (0..16777215) packed as v4 stores it (low 12 bits zeroForOne, bits 12-23 oneForZero); got " + RawF(inp.protocol_fee, inp.protocol_fee_raw) + ".")
  ensures IsUintF(inp.protocol_fee, 0xffffff) && !IsUintF(inp.pool_fee, 0xffffff) ==> (o.error == "pool_fee_invalid" && o.error_code == "POOL_FEE_INVALID" && o.detail == "pool_fee must be a uint24 integer (0..16777215): static pips or 0x800000 (dynamic); got " + RawF(inp.pool_fee, inp.pool_fee_raw) + ".")
  ensures IsUintF(inp.protocol_fee, 0xffffff) && IsUintF(inp.pool_fee, 0xffffff) && !(inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, 1000000) && IsUint(inp.max_pips, 1000000) && inp.min_pips.v <= inp.max_pips.v) ==> (o.error == "lp_fee_bounds_invalid" && o.error_code == "LP_FEE_BOUNDS_INVALID" && o.detail == "declared_lp_fee_bounds must be { min_pips, max_pips } with 0 <= min <= max <= 1000000; got " + RawObj(inp.bounds_kind, inp.bounds_raw) + ".")
  ensures IsUintF(inp.protocol_fee, 0xffffff) && IsUintF(inp.pool_fee, 0xffffff) && (inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, 1000000) && IsUint(inp.max_pips, 1000000) && inp.min_pips.v <= inp.max_pips.v) && !(inp.charge_kind.ObjPlain? && IsUint(inp.rate_pips, 1000000)) ==> (o.error == "hook_charge_invalid" && o.error_code == "HOOK_CHARGE_INVALID" && o.detail == "declared_hook_charge must be { rate_pips, splits: [...] } with rate_pips a pip integer 0..1000000; got " + RawObj(inp.charge_kind, inp.charge_raw) + ".")
  ensures IsUintF(inp.protocol_fee, 0xffffff) && IsUintF(inp.pool_fee, 0xffffff) && (inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, 1000000) && IsUint(inp.max_pips, 1000000) && inp.min_pips.v <= inp.max_pips.v) && (inp.charge_kind.ObjPlain? && IsUint(inp.rate_pips, 1000000)) && !inp.splits_is_array ==> (o.error == "hook_charge_splits_invalid" && o.error_code == "HOOK_CHARGE_SPLITS_INVALID" && o.detail == "declared_hook_charge.splits must be an array of { recipient_label, share_bps }; got " + inp.splits_raw + ".")
  ensures IsUintF(inp.protocol_fee, 0xffffff) && IsUintF(inp.pool_fee, 0xffffff) && (inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, 1000000) && IsUint(inp.max_pips, 1000000) && inp.min_pips.v <= inp.max_pips.v) && (inp.charge_kind.ObjPlain? && IsUint(inp.rate_pips, 1000000)) && inp.splits_is_array && 0 <= FirstBadSplit(inp.splits) < |inp.splits| ==> (o.error == "hook_charge_splits_invalid" && o.error_code == "HOOK_CHARGE_SPLITS_INVALID" && o.detail == "each split must be { recipient_label: string, share_bps: integer 0..10000 }; got " + inp.splits[FirstBadSplit(inp.splits)].raw_str + ".")
  ensures IsUintF(inp.protocol_fee, 0xffffff) && IsUintF(inp.pool_fee, 0xffffff) && (inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, 1000000) && IsUint(inp.max_pips, 1000000) && inp.min_pips.v <= inp.max_pips.v) && (inp.charge_kind.ObjPlain? && IsUint(inp.rate_pips, 1000000)) && inp.splits_is_array && FirstBadSplit(inp.splits) == -1 && (HasTotalCap(inp.total_cap_pips) && !IsUintF(inp.total_cap_pips, 1000000)) ==> (o.error == "total_fee_cap_invalid" && o.error_code == "TOTAL_FEE_CAP_INVALID" && o.detail == "declared_total_fee_cap_pips, when present, must be a pip integer 0..1000000; got " + RawF(inp.total_cap_pips, inp.total_cap_raw) + ".")
  ensures IsUintF(inp.protocol_fee, 0xffffff) && IsUintF(inp.pool_fee, 0xffffff) && (inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, 1000000) && IsUint(inp.max_pips, 1000000) && inp.min_pips.v <= inp.max_pips.v) && (inp.charge_kind.ObjPlain? && IsUint(inp.rate_pips, 1000000)) && inp.splits_is_array && FirstBadSplit(inp.splits) == -1 && (!HasTotalCap(inp.total_cap_pips) || IsUintF(inp.total_cap_pips, 1000000)) && (!inp.swaps_kind.ArrPresent? || |inp.swaps| == 0) ==> (o.error == "swaps_invalid" && o.error_code == "SWAPS_INVALID" && o.detail == "swaps must be a non-empty array of { index, zero_for_one, amount_in, emitted_fee_pips, lp_fee_override?, exact_out? }; got " + RawArr(inp.swaps_kind, inp.swaps_raw) + ".")
  ensures IsUintF(inp.protocol_fee, 0xffffff) && IsUintF(inp.pool_fee, 0xffffff) && (inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, 1000000) && IsUint(inp.max_pips, 1000000) && inp.min_pips.v <= inp.max_pips.v) && (inp.charge_kind.ObjPlain? && IsUint(inp.rate_pips, 1000000)) && inp.splits_is_array && FirstBadSplit(inp.splits) == -1 && (!HasTotalCap(inp.total_cap_pips) || IsUintF(inp.total_cap_pips, 1000000)) && inp.swaps_kind.ArrPresent? && |inp.swaps| > 0 && 0 <= FirstBadSwap(inp.swaps) < |inp.swaps| ==> (if !SwapCoreValid(inp.swaps[FirstBadSwap(inp.swaps)]) then o.error == "swap_entry_invalid" && o.error_code == "SWAP_ENTRY_INVALID" && o.detail == "each swap must carry an integer index, a boolean zero_for_one, a non-negative integer amount_in, and an integer emitted_fee_pips 0..16777215; got " + inp.swaps[FirstBadSwap(inp.swaps)].raw_str + "." else o.error == "lp_fee_override_invalid" && o.error_code == "LP_FEE_OVERRIDE_INVALID" && o.detail == "lp_fee_override, when present, must be a raw uint24 integer 0..16777215 (including the override flag bit); got " + inp.swaps[FirstBadSwap(inp.swaps)].lp_fee_override_raw + ".")
  ensures IsUintF(inp.protocol_fee, 0xffffff) && IsUintF(inp.pool_fee, 0xffffff) && (inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, 1000000) && IsUint(inp.max_pips, 1000000) && inp.min_pips.v <= inp.max_pips.v) && (inp.charge_kind.ObjPlain? && IsUint(inp.rate_pips, 1000000)) && inp.splits_is_array && FirstBadSplit(inp.splits) == -1 && (!HasTotalCap(inp.total_cap_pips) || IsUintF(inp.total_cap_pips, 1000000)) && inp.swaps_kind.ArrPresent? && |inp.swaps| > 0 && FirstBadSwap(inp.swaps) == -1 && (forall k {:trigger inp.swaps[k]} :: 0 <= k < |inp.swaps| ==> inp.swaps[k].index.PresentInt?) && 0 <= FirstDupSwap(inp.swaps) < |inp.swaps| ==> (o.error == "swap_index_duplicate" && o.error_code == "SWAP_INDEX_DUPLICATE" && o.detail == "swap index " + IntToString(inp.swaps[FirstDupSwap(inp.swaps)].index.v) + " appears more than once.")
  ensures !o.refused ==> (o.error == "" && o.error_code == "" && o.detail == "")
  ensures !o.refused ==> o.protocol_fee == inp.protocol_fee.v
  ensures !o.refused ==> o.protocol_fee_zero_for_one_pips == inp.protocol_fee.v % 4096
  ensures !o.refused ==> o.protocol_fee_one_for_zero_pips == (inp.protocol_fee.v / 4096) % 4096
  ensures !o.refused ==> o.protocol_fee_valid == (o.protocol_fee_zero_for_one_pips <= 1000 && o.protocol_fee_one_for_zero_pips <= 1000)
  ensures !o.refused ==> o.pool_fee == inp.pool_fee.v
  ensures !o.refused ==> o.pool_fee_is_dynamic == (inp.pool_fee.v == 0x800000)
  ensures !o.refused ==> (o.min_pips == inp.min_pips.v && o.max_pips == inp.max_pips.v && o.rate_pips == inp.rate_pips.v)
  ensures !o.refused ==> (o.has_total_cap == HasTotalCap(inp.total_cap_pips) && o.total_cap_pips == (if HasTotalCap(inp.total_cap_pips) then inp.total_cap_pips.v else 0))
  ensures !o.refused ==> (forall j {:trigger inp.splits[j]} :: 0 <= j < |inp.splits| ==> SplitValid(inp.splits[j])) && o.splits_sum_bps == SumSplitBps(inp.splits)
  ensures !o.refused ==> o.splits_ok == (o.splits_sum_bps == 10000)
  ensures !o.refused ==> |o.per_swap| == |inp.swaps| && o.swaps_count == |inp.swaps|
  ensures !o.refused ==> o.total_cap_ok == (!HasTotalCap(inp.total_cap_pips) || AllCapsOk(o.per_swap))
  ensures !o.refused ==> o.conforms_count == CountStatus(o.per_swap, "CONFORMS")
  ensures !o.refused ==> o.out_of_bounds_count == CountStatus(o.per_swap, "OUT_OF_BOUNDS")
  ensures !o.refused ==> o.fee_mismatch_count == CountStatus(o.per_swap, "FEE_MISMATCH")
  ensures !o.refused ==> o.indeterminate_count == CountStatus(o.per_swap, "INDETERMINATE")
  ensures !o.refused ==> o.fee_story_explained == (o.protocol_fee_valid && o.fee_mismatch_count == 0 && o.indeterminate_count == 0 && o.splits_ok && (!HasTotalCap(inp.total_cap_pips) || o.total_cap_ok))
  ensures !o.refused ==> o.tot_lp_revenue == SumLpRevenue(o.per_swap)
  ensures !o.refused ==> o.tot_protocol_revenue == SumProtoRevenue(o.per_swap)
  ensures !o.refused ==> o.tot_hook_charge == SumHookCharge(o.per_swap)
  ensures !o.refused ==> o.tot_hook_remainder == SumHookRemainder(o.per_swap)
  ensures !o.refused ==> |o.tot_per_recipient| == |DistinctLabels(inp.splits)| && (forall j {:trigger o.tot_per_recipient[j]} :: 0 <= j < |o.tot_per_recipient| ==> o.tot_per_recipient[j] == RecipientAccrual(DistinctLabels(inp.splits)[j], SumRecipAmountByLabel(o.per_swap, DistinctLabels(inp.splits)[j]), SumRecipRemByLabel(o.per_swap, DistinctLabels(inp.splits)[j])))
  ensures !o.refused ==> o.assumptions == ASSUMPTIONS
{
  var refused, err, code, detail := ValidateInput(inp);
  if refused {
    o := MakeRefusal(code, err, detail);
    return;
  }
  LemmaFirstBadSplit(inp.splits);
  LemmaFirstBadSwap(inp.swaps);

  var p01 := inp.protocol_fee.v % 4096;
  var p10 := (inp.protocol_fee.v / 4096) % 4096;
  var pfValid := p01 <= MAX_PROTOCOL_FEE && p10 <= MAX_PROTOCOL_FEE;
  var isDyn := inp.pool_fee.v == DYNAMIC_FEE_FLAG;

  var sSum := SumSplitBps(inp.splits);
  var sOk := sSum == 10000;

  var totRecips: seq<RecipientAccrual> := [];
  var k := 0;
  while k < |inp.splits|
    invariant 0 <= k <= |inp.splits|
    invariant |totRecips| == k
    invariant forall j {:trigger totRecips[j]} :: 0 <= j < k ==> totRecips[j] == RecipientAccrual(inp.splits[j].recipient_label.v, 0, 0)
  {
    totRecips := totRecips + [RecipientAccrual(inp.splits[k].recipient_label.v, 0, 0)];
    k := k + 1;
  }

  var rows: seq<SwapOut> := [];
  var cConf: nat := 0;
  var cOob: nat := 0;
  var cMis: nat := 0;
  var cInd: nat := 0;
  var capOk := true;
  var totLp: int := 0;
  var totProto: int := 0;
  var totHook: int := 0;
  var totRem: int := 0;

  var hasCap := HasTotalCap(inp.total_cap_pips);
  var totalCapVal := if hasCap then inp.total_cap_pips.v else 0;

  var i := 0;
  while i < |inp.swaps|
    invariant 0 <= i <= |inp.swaps|
    invariant |rows| == i
    invariant |totRecips| == |inp.splits|
    invariant cConf == CountStatus(rows, "CONFORMS")
    invariant cOob == CountStatus(rows, "OUT_OF_BOUNDS")
    invariant cMis == CountStatus(rows, "FEE_MISMATCH")
    invariant cInd == CountStatus(rows, "INDETERMINATE")
    invariant totLp == SumLpRevenue(rows)
    invariant totProto == SumProtoRevenue(rows)
    invariant totHook == SumHookCharge(rows)
    invariant totRem == SumHookRemainder(rows)
    invariant capOk == (!hasCap || AllCapsOk(rows))
    invariant forall j {:trigger totRecips[j]} :: 0 <= j < |inp.splits| ==> totRecips[j] == RecipientAccrual(inp.splits[j].recipient_label.v, SumRecipAmount(rows, j), SumRecipRemainder(rows, j))
  {
    var row, nextRecips := ComputeSingleSwap(
      inp.swaps[i], isDyn, inp.pool_fee.v, inp.min_pips.v, inp.max_pips.v,
      p01, p10, inp.rate_pips.v, inp.splits, hasCap, totalCapVal, totRecips
    );
    totRecips := nextRecips;

    totLp := totLp + row.lp_revenue_amount;
    totProto := totProto + row.protocol_revenue_amount;
    totHook := totHook + row.hook_charge_amount;
    totRem := totRem + row.hook_charge_remainder;

    if row.cap_check.CapCheckVal? && !row.cap_check.ok {
      capOk := false;
    }

    if row.status == "CONFORMS" { cConf := cConf + 1; }
    else if row.status == "OUT_OF_BOUNDS" { cOob := cOob + 1; }
    else if row.status == "FEE_MISMATCH" { cMis := cMis + 1; }
    else { cInd := cInd + 1; }

    LemmaSumAppend(rows, row);
    rows := rows + [row];
    i := i + 1;
  }

  var aggRecips := AggregateRecipientsByLabel(inp.splits, rows);
  var explained := pfValid && cMis == 0 && cInd == 0 && sOk && (!hasCap || capOk);
  o := Output(
    false, "", "", "",
    inp.protocol_fee.v, pfValid, p01, p10,
    inp.pool_fee.v, isDyn,
    inp.min_pips.v, inp.max_pips.v,
    hasCap, totalCapVal,
    inp.rate_pips.v,
    sSum, sOk, capOk,
    rows, |rows|, cConf, cOob, cMis, cInd,
    explained, totLp, totProto, totHook, totRem,
    aggRecips,
    V4_CORE_COMMIT, ASSUMPTIONS
  );
}

method TwinComputeFull(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (o: Output)
{
  o := TwinCompute(inp);
  LemmaFirstBadSplit(inp.splits);
  LemmaFirstBadSwap(inp.swaps);
  assert o.v4_core_commit == "a7cf038cd568801a79a9b4cf92cd5b52c95c8585";
  assert o.refused == !ValidInput(inp);
  if o.refused {
    assert o.per_swap == [] && o.assumptions == [] && o.tot_per_recipient == [] && o.swaps_count == 0;
    if !IsUintF(inp.protocol_fee, 0xffffff) {
      assert o.error == "protocol_fee_invalid" && o.error_code == "PROTOCOL_FEE_INVALID";
    } else if !IsUintF(inp.pool_fee, 0xffffff) {
      assert o.error == "pool_fee_invalid" && o.error_code == "POOL_FEE_INVALID";
    } else if !(inp.bounds_kind.ObjPlain? && IsUint(inp.min_pips, 1000000) && IsUint(inp.max_pips, 1000000) && inp.min_pips.v <= inp.max_pips.v) {
      assert o.error == "lp_fee_bounds_invalid" && o.error_code == "LP_FEE_BOUNDS_INVALID";
    } else if !(inp.charge_kind.ObjPlain? && IsUint(inp.rate_pips, 1000000)) {
      assert o.error == "hook_charge_invalid" && o.error_code == "HOOK_CHARGE_INVALID";
    } else if !inp.splits_is_array {
      assert o.error == "hook_charge_splits_invalid" && o.error_code == "HOOK_CHARGE_SPLITS_INVALID";
    } else if 0 <= FirstBadSplit(inp.splits) < |inp.splits| {
      assert o.error == "hook_charge_splits_invalid" && o.error_code == "HOOK_CHARGE_SPLITS_INVALID";
    } else if HasTotalCap(inp.total_cap_pips) && !IsUintF(inp.total_cap_pips, 1000000) {
      assert o.error == "total_fee_cap_invalid" && o.error_code == "TOTAL_FEE_CAP_INVALID";
    } else if !inp.swaps_kind.ArrPresent? || |inp.swaps| == 0 {
      assert o.error == "swaps_invalid" && o.error_code == "SWAPS_INVALID";
    } else if 0 <= FirstBadSwap(inp.swaps) < |inp.swaps| {
      if !SwapCoreValid(inp.swaps[FirstBadSwap(inp.swaps)]) {
        assert o.error == "swap_entry_invalid" && o.error_code == "SWAP_ENTRY_INVALID";
      } else {
        assert o.error == "lp_fee_override_invalid" && o.error_code == "LP_FEE_OVERRIDE_INVALID";
      }
    } else if (forall k {:trigger inp.swaps[k]} :: 0 <= k < |inp.swaps| ==> inp.swaps[k].index.PresentInt?) && 0 <= FirstDupSwap(inp.swaps) < |inp.swaps| {
      assert o.error == "swap_index_duplicate" && o.error_code == "SWAP_INDEX_DUPLICATE";
    }
  } else {
    assert o.error == "" && o.error_code == "" && o.detail == "";
    assert o.protocol_fee == inp.protocol_fee.v;
    assert o.protocol_fee_zero_for_one_pips == inp.protocol_fee.v % 4096;
    assert o.protocol_fee_one_for_zero_pips == (inp.protocol_fee.v / 4096) % 4096;
    assert o.protocol_fee_valid == (o.protocol_fee_zero_for_one_pips <= 1000 && o.protocol_fee_one_for_zero_pips <= 1000);
    assert o.pool_fee == inp.pool_fee.v;
    assert o.pool_fee_is_dynamic == (inp.pool_fee.v == 0x800000);
    assert o.min_pips == inp.min_pips.v && o.max_pips == inp.max_pips.v && o.rate_pips == inp.rate_pips.v;
    assert o.has_total_cap == HasTotalCap(inp.total_cap_pips) && o.total_cap_pips == (if HasTotalCap(inp.total_cap_pips) then inp.total_cap_pips.v else 0);
    assert o.splits_sum_bps == SumSplitBps(inp.splits);
    assert o.splits_ok == (o.splits_sum_bps == 10000);
    assert |o.per_swap| == |inp.swaps| && o.swaps_count == |inp.swaps|;
    assert o.total_cap_ok == (!HasTotalCap(inp.total_cap_pips) || AllCapsOk(o.per_swap));
    assert o.conforms_count == CountStatus(o.per_swap, "CONFORMS");
    assert o.out_of_bounds_count == CountStatus(o.per_swap, "OUT_OF_BOUNDS");
    assert o.fee_mismatch_count == CountStatus(o.per_swap, "FEE_MISMATCH");
    assert o.indeterminate_count == CountStatus(o.per_swap, "INDETERMINATE");
    assert o.fee_story_explained == (o.protocol_fee_valid && o.fee_mismatch_count == 0 && o.indeterminate_count == 0 && o.splits_ok && (!HasTotalCap(inp.total_cap_pips) || o.total_cap_ok));
    assert o.tot_lp_revenue == SumLpRevenue(o.per_swap);
    assert o.tot_protocol_revenue == SumProtoRevenue(o.per_swap);
    assert o.tot_hook_charge == SumHookCharge(o.per_swap);
    assert o.tot_hook_remainder == SumHookRemainder(o.per_swap);
    assert |o.tot_per_recipient| == |DistinctLabels(inp.splits)|;
    assert forall j {:trigger o.tot_per_recipient[j]} :: 0 <= j < |o.tot_per_recipient| ==> o.tot_per_recipient[j] == RecipientAccrual(DistinctLabels(inp.splits)[j], SumRecipAmountByLabel(o.per_swap, DistinctLabels(inp.splits)[j]), SumRecipRemByLabel(o.per_swap, DistinctLabels(inp.splits)[j]));
    assert o.assumptions == ASSUMPTIONS;
  }
}

lemma WitnessConstantsAndMath()
  ensures PIPS_DENOM == 1000000 && MAX_LP_FEE == 1000000 && MAX_SWAP_FEE == 1000000 && MAX_PROTOCOL_FEE == 1000
  ensures DYNAMIC_FEE_FLAG == 0x800000 && OVERRIDE_FEE_FLAG == 0x400000 && UINT24_MAX == 0xffffff && MAX_SAFE_INT == 9007199254740991
  ensures V4_CORE_COMMIT == "a7cf038cd568801a79a9b4cf92cd5b52c95c8585"
  ensures CalculateSwapFee(1000, 3000) == 3997
  ensures CalculateSwapFee(0, 3000) == 3000
  ensures CalculateSwapFee(1000, 1000000) == 1000000
  ensures MulDiv(1000000, 3000, 1000000) == 3000
  ensures MulMod(10, 3, 4) == 2
{}

lemma WitnessSplitAndInt()
  ensures SumSplitBps([
    SplitInput(true, PresentStr("treasury"), PresentInt(6000), ""),
    SplitInput(true, PresentStr("dev"), PresentInt(4000), "")
  ]) == 10000
  ensures IntToString(0) == "0"
  ensures IntToString(42) == "42"
  ensures IntToString(-7) == "-7"
  ensures !HasTotalCap(FMissing) && !HasTotalCap(FNull) && HasTotalCap(FInt(5000)) && HasTotalCap(FOther)
  ensures !IsUintF(FNull, 1000000) && !IsUintF(FMissing, 1000000) && IsUintF(FInt(5000), 1000000)
  ensures RawF(FNull, "") == "null" && RawObj(ObjNull, "") == "null" && RawArr(ArrNull, "") == "null"
{}
