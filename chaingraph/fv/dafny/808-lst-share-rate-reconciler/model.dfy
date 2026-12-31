// Target: 808-lst-share-rate-reconciler
// HY4 Dafny modelling round, 2026-12-17.
//
// Exact model of compute(pp)'s output_payload over exact integers. The kernel
// computes with BigInt; every value the kernel emits is a decimal string, and
// this model carries the same values as ints and lets the driver format them.
// All arithmetic is floor division / non-negative remainder (Dafny Euclidean
// integer arithmetic coincides with BigInt for non-negative operands).
//
// STRUCTURE. TwinCompute takes the raw policy_parameters shape as tagged slots
// (RawIn: NumField for every numeric slot, StrVal for every text slot, plus
// array/state flags) and owns every decision in the kernel's order: the
// holder check, the per-snapshot field checks with the kernel's `bad` gating
// and reason order, the wrap/unwrap array-type and count checks, the per-op
// checks, the refusal payload, and the full computation (balances, disclosed
// totals, cross-check residuals, fee dilution, accrual rows, wraps, unwraps).
// TwinComputeFull is the single call into it and carries no ensures.
// AssertSpec calls TwinCompute on a valid witness and a refused witness.
//
// The driver only converts JSON: a JSON number or a decimal string (trimmed,
// digits only, at most 80 digits) becomes NumVal, everything else NumBad,
// null/undefined becomes NumAbsent, and text slots become StrVal. That is why
// the model never re-implements string parsing.
//
// SCOPE / limits. compliance_flags is outside output_payload and is not
// modelled. buildArtifact, execution_hash, meta and the hashability walk are
// outside compute(pp) and are not modelled. A report_timestamp that is a JSON
// array is rendered by the kernel as its comma-joined text while the model
// renders StrOther as "[object Object]"; arrays and objects in that one slot
// are out of contract. Numbers that are not safe integers (or that are
// negative) are NumBad, exactly as parseUint rejects them.

datatype StrVal = StrUndefined | StrNull | StrText(seq<char>) | StrBool(bool) | StrNum(int) | StrOther

// One parsed numeric slot. NumAbsent = JSON null/undefined (or an optional
// field that is not supplied); NumBad = not a non-negative integer (the
// kernel's parseUint returning null); NumVal(n) = a non-negative integer.
datatype NumField = NumAbsent | NumBad | NumVal(int)

datatype SnapIn = SnapIn(
  isObj: bool,
  id: StrVal,
  N: NumField,
  D: NumField,
  X: NumField,
  F: NumField,
  dTotS: NumField,
  dTotE: NumField,
  ts: StrVal
)

datatype OpIn = OpIn(isObj: bool, sid: StrVal, amt: NumField)

datatype WrapState = WrapAbsent | WrapArray | WrapInvalid

datatype RawIn = RawIn(
  holder: NumField,
  snaps: seq<SnapIn>,
  snapsIsArray: bool,
  snapsOver: bool,
  wraps: seq<OpIn>,
  unwraps: seq<OpIn>,
  wrapsState: WrapState,
  unwrapsState: WrapState,
  networkLabel: StrVal
)

datatype OptInt = NoInt | HasInt(int)

datatype OptStr = NoStr | HasText(seq<char>)

datatype OptFee = NoFee | HasFee(Fee)

datatype Fee = Fee(sharesMintedAsFees: int, nofeeBalance: int, netBalance: int, feeDilution: int)

datatype Totals = Totals(totalShares: int, externalEther: int, totalPooled: int, disclosureLabel: seq<char>)

datatype CrossCheck = CrossCheck(residualShares: OptInt, residualEther: OptInt)

datatype SnapOut = SnapOut(
  snapshotId: seq<char>,
  reportTimestamp: OptStr,
  internalEther: int,
  internalShares: int,
  externalShares: int,
  holderShares: int,
  balance: int,
  balanceRemainder: int,
  costToDepositRoundUp: int,
  totals: Totals,
  crossCheck: CrossCheck,
  fee: OptFee
)

datatype AccrualOut = AccrualOut(
  fromId: seq<char>,
  toId: seq<char>,
  balanceDelta: int,
  rebaseDirection: seq<char>,
  feeDilutionAtTo: OptInt
)

datatype WrapOut = WrapOut(
  snapshotId: seq<char>,
  etherIn: int,
  sharesOut: int,
  remainder: int,
  roundTripEtherBack: int,
  roundTripLoss: int,
  roundTripLossBound: int,
  lossWithinBound: bool,
  floorsToZero: bool
)

datatype UnwrapOut = UnwrapOut(snapshotId: seq<char>, sharesIn: int, etherOut: int, remainder: int, floorsToZero: bool)

datatype NetLabel = NetAbsent | NetNull | NetText(seq<char>)

datatype Out = Out(
  networkLabel: NetLabel,
  snapshots: seq<SnapOut>,
  accrual: seq<AccrualOut>,
  wraps: seq<WrapOut>,
  unwraps: seq<UnwrapOut>,
  note: seq<char>,
  reasons: seq<seq<char>>,
  issues: seq<seq<char>>
)

const UINT128_MAX: int := 340282366920938463463374607431768211455  // 2^128 - 1
const TWO_128: int := 340282366920938463463374607431768211456      // 2^128
const MAX_SNAPSHOTS: int := 64
const MAX_OPS: int := 256

const SCOPE_NOTE: seq<char> := "Recomputes share-rate conversions for a rebasing liquid-staking token from caller-declared state: internal ether (the rate numerator), internal shares (the rate denominator) and external shares. Conversions use internal ether and internal shares, rounded down; total shares, external ether and total pooled ether are reported as disclosure only. This kernel does NOT read any chain: it cannot know whether the declared values match any deployed token, whether a declared snapshot came from a real oracle report, or how external shares were minted. Fee rates, withdrawal finalization and mintable-external capacity are not modeled; fees enter only as a declared count of shares minted as fees. Findings are properties of the declared numbers under the stated arithmetic, not an audit of any deployment."

const DISCLOSURE_LABEL: seq<char> := "disclosure only; conversions use internal_ether and internal_shares"
const DOWN: seq<char> := "down"

const R_HOLDER_REQ: seq<char> := "holder_shares is required and must be a non-negative integer"
const R_HOLDER_MAX: seq<char> := "holder_shares must be below 2^128 - 1"
const R_SNAPS_REQ: seq<char> := "snapshots is required and must be a non-empty array"
const R_SNAPS_MAX: seq<char> := "snapshots may hold at most 64 entries"
const R_SNAP_OBJ: seq<char> := "snapshots["
const R_SNAP_OBJ_TAIL: seq<char> := "] must be an object"
const R_SNAP_ID_REQ: seq<char> := "].snapshot_id is required"
const R_SNAP_ID_DUP: seq<char> := "].snapshot_id is a duplicate"
const R_SN_N: seq<char> := "].internal_ether must be an integer above 0 and below 2^128"
const R_SN_D: seq<char> := "].internal_shares must be an integer above 0"
const R_SN_X: seq<char> := "].external_shares must be a non-negative integer"
const R_SN_DX: seq<char> := "] internal_shares plus external_shares must be below 2^128"
const R_SN_F: seq<char> := "].shares_minted_as_fees must be a non-negative integer"
const R_SN_FBELOW: seq<char> := "].shares_minted_as_fees must be below internal_shares"
const R_SN_DS: seq<char> := "].declared_total_shares must be a non-negative integer"
const R_SN_DE: seq<char> := "].declared_total_pooled_ether must be a non-negative integer"
const R_OPS_ARR_WRAP: seq<char> := "wrap_ops, if supplied, must be an array"
const R_OPS_ARR_UNWRAP: seq<char> := "unwrap_ops, if supplied, must be an array"
const R_OPS_COUNT: seq<char> := "wrap_ops plus unwrap_ops may hold at most 256 entries"
const R_WRAP_SID: seq<char> := "wrap_ops["
const R_WRAP_SID_TAIL: seq<char> := "].snapshot_id must name a declared snapshot"
const R_WRAP_AMT: seq<char> := "].amount must be a non-negative integer"
const R_WRAP_ZERO: seq<char> := "].amount is zero; a wrap of zero is refused"
const R_WRAP_MAX: seq<char> := "].amount must be below 2^128 - 1"
const R_UNWRAP_SID: seq<char> := "unwrap_ops["
const R_UNWRAP_SID_TAIL: seq<char> := "].snapshot_id must name a declared snapshot"
const R_UNWRAP_AMT: seq<char> := "].amount must be a non-negative integer"
const R_UNWRAP_ZERO: seq<char> := "].amount is zero; an unwrap of zero is refused"
const R_UNWRAP_MAX: seq<char> := "].amount must be below 2^128 - 1"

// ---- character / trimming helpers (String.prototype.trim) ----

function codeOf(c: char): int {
  c as int
}

function isWsCode(x: int): bool
{
  x == 9 || x == 10 || x == 11 || x == 12 || x == 13 || x == 32 || x == 160 ||
  x == 5760 || (x >= 8192 && x <= 8202) || x == 8232 || x == 8233 || x == 8239 ||
  x == 8287 || x == 12288 || x == 65279
}

function isWs(c: char): bool
{
  isWsCode(codeOf(c))
}

function TrimWs(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if isWs(s[0]) then TrimWs(s[1..])
  else if isWs(s[|s| - 1]) then TrimWs(s[..|s| - 1])
  else s
}

function EmptyReasons(): seq<seq<char>>
{
  []
}

function SnapPrefix(i: int): seq<char>
{
  "snapshots[" + IntToStr(i)
}

function OneReason(msg: seq<char>): seq<seq<char>>
{
  [msg]
}

function EmptyIds(): seq<seq<char>>
{
  []
}

function DigitChar(d: int): char
{
  if d == 0 then '0' else if d == 1 then '1' else if d == 2 then '2'
  else if d == 3 then '3' else if d == 4 then '4' else if d == 5 then '5'
  else if d == 6 then '6' else if d == 7 then '7' else if d == 8 then '8'
  else '9'
}

function NatToStr(n: int): seq<char>
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else NatToStr(n / 10) + [DigitChar(n % 10)]
}

function IntToStr(n: int): seq<char>
{
  if n < 0 then "-" + NatToStr(-n) else NatToStr(n)
}

// ---- numeric slot accessors ----

function ParseOk(f: NumField): bool
{
  match f
  case NumVal(n) => n >= 0
  case _ => false
}

function IsAbsent(f: NumField): bool
{
  match f
  case NumAbsent => true
  case _ => false
}

function SnapN(s: SnapIn): int
{
  match s.N
  case NumVal(n) => n
  case _ => 0
}

function SnapD(s: SnapIn): int
{
  match s.D
  case NumVal(n) => n
  case _ => 0
}

function SnapX(s: SnapIn): int
{
  match s.X
  case NumVal(n) => n
  case _ => 0
}

function SnapF(s: SnapIn): int
{
  match s.F
  case NumVal(n) => n
  case _ => 0
}

function FPresent(s: SnapIn): bool
{
  match s.F
  case NumVal(_) => true
  case _ => false
}

function SnapDTotS(s: SnapIn): int
{
  match s.dTotS
  case NumVal(n) => n
  case _ => 0
}

function DTotSPresent(s: SnapIn): bool
{
  match s.dTotS
  case NumVal(_) => true
  case _ => false
}

function SnapDTotE(s: SnapIn): int
{
  match s.dTotE
  case NumVal(n) => n
  case _ => 0
}

function DTotEPresent(s: SnapIn): bool
{
  match s.dTotE
  case NumVal(_) => true
  case _ => false
}

function HolderInt(r: RawIn): int
{
  match r.holder
  case NumVal(n) => n
  case _ => 0
}

function TrimId(v: StrVal): seq<char>
{
  match v
  case StrText(t) => TrimWs(t)
  case _ => ""
}

function TsLabel(v: StrVal): OptStr
{
  match v
  case StrNull | StrUndefined => NoStr
  case StrText(t) => if TrimWs(t) == "" then NoStr else HasText(TrimWs(t))
  case StrBool(b) => HasText(if b then "true" else "false")
  case StrNum(n) => HasText(IntToStr(n))
  case StrOther => HasText("[object Object]")
}

function NetLabelOf(v: StrVal): NetLabel
{
  match v
  case StrText(t) => if TrimWs(t) == "" then NetNull else NetText(TrimWs(t))
  case _ => NetNull
}

// ---- guarded arithmetic ----

function Div(a: int, b: int): int
{
  if b == 0 then 0 else a / b
}

function Mod(a: int, b: int): int
{
  if b == 0 then 0 else a % b
}

function CeilDiv(a: int, b: int): int
{
  if b <= 0 then 0 else (a + b - 1) / b
}

function Dir(delta: int): seq<char>
{
  if delta > 0 then "positive" else if delta < 0 then "negative" else "none"
}

// ---- snapshot field reasons (kernel order, with the `bad` gating) ----

function SnapFieldReasons(s: SnapIn, i: int): seq<seq<char>>
{
  var nBad := !ParseOk(s.N) || SnapN(s) == 0 || SnapN(s) >= TWO_128;
  var dBad := !ParseOk(s.D) || SnapD(s) == 0;
  var xBad := !IsAbsent(s.X) && !ParseOk(s.X);
  var dxBad := !nBad && !dBad && !xBad && !(SnapD(s) + SnapX(s) < TWO_128);
  var fParseBad := !IsAbsent(s.F) && !ParseOk(s.F);
  var fRangeBad := !fParseBad && !nBad && !dBad && !xBad && !dxBad && !(SnapF(s) < SnapD(s));
  var dsBad := !IsAbsent(s.dTotS) && !ParseOk(s.dTotS);
  var deBad := !IsAbsent(s.dTotE) && !ParseOk(s.dTotE);
  (if nBad then OneReason(SnapPrefix(i) + R_SN_N) else EmptyReasons()) +
  (if dBad then OneReason(SnapPrefix(i) + R_SN_D) else EmptyReasons()) +
  (if xBad then OneReason(SnapPrefix(i) + R_SN_X) else EmptyReasons()) +
  (if dxBad then OneReason(SnapPrefix(i) + R_SN_DX) else EmptyReasons()) +
  (if fParseBad then OneReason(SnapPrefix(i) + R_SN_F)
   else if fRangeBad then OneReason(SnapPrefix(i) + R_SN_FBELOW) else EmptyReasons()) +
  (if dsBad then OneReason(SnapPrefix(i) + R_SN_DS) else EmptyReasons()) +
  (if deBad then OneReason(SnapPrefix(i) + R_SN_DE) else EmptyReasons())
}

function SnapIdList(snaps: seq<SnapIn>, i: int): seq<seq<char>>
  decreases i
{
  if i < 0 || i >= |snaps| then EmptyIds()
  else if TrimId(snaps[i].id) == "" then SnapIdList(snaps, i - 1)
  else SnapIdList(snaps, i - 1) + [TrimId(snaps[i].id)]
}

function HasId(xs: seq<seq<char>>, id: seq<char>): bool
{
  exists k :: 0 <= k < |xs| && xs[k] == id
}

function SnapIdReasons(snaps: seq<SnapIn>, i: int): seq<seq<char>>
{
  if i < 0 || i >= |snaps| then EmptyReasons()
  else if TrimId(snaps[i].id) == "" then OneReason("snapshots[" + IntToStr(i) + "].snapshot_id is required")
  else if HasId(SnapIdList(snaps, i - 1), TrimId(snaps[i].id)) then OneReason("snapshots[" + IntToStr(i) + "].snapshot_id is a duplicate")
  else SnapFieldReasons(snaps[i], i)
}

function SnapReasonsAt(snaps: seq<SnapIn>, i: int): seq<seq<char>>
{
  if i < 0 || i >= |snaps| then EmptyReasons()
  else if !snaps[i].isObj then OneReason("snapshots[" + IntToStr(i) + "] must be an object")
  else SnapIdReasons(snaps, i)
}

function SnapsReasons(snaps: seq<SnapIn>, i: int): seq<seq<char>>
  decreases |snaps| - i
{
  if i >= |snaps| then EmptyReasons()
  else SnapReasonsAt(snaps, i) + SnapsReasons(snaps, i + 1)
}

function SnapAcceptedAt(snaps: seq<SnapIn>, i: int, seen: seq<seq<char>>): bool
{
  if i < 0 || i >= |snaps| then false
  else snaps[i].isObj && TrimId(snaps[i].id) != "" && !HasId(seen, TrimId(snaps[i].id)) && SnapFieldReasons(snaps[i], i) == []
}

function IsAcceptedId(snaps: seq<SnapIn>, i: int): bool
{
  if i < 0 || i >= |snaps| then false
  else SnapAcceptedAt(snaps, i, SnapIdList(snaps, i - 1))
}

function ValidSnapsFrom(snaps: seq<SnapIn>, i: int): seq<SnapIn>
  decreases |snaps| - i
{
  if i >= |snaps| then []
  else if IsAcceptedId(snaps, i) then [snaps[i]] + ValidSnapsFrom(snaps, i + 1)
  else ValidSnapsFrom(snaps, i + 1)
}

function ValidSnaps(r: RawIn): seq<SnapIn>
{
  ValidSnapsFrom(r.snaps, 0)
}

function ValidIdsFrom(snaps: seq<SnapIn>, i: int): seq<seq<char>>
  decreases |snaps| - i
{
  if i >= |snaps| then EmptyIds()
  else if IsAcceptedId(snaps, i) then [TrimId(snaps[i].id)] + ValidIdsFrom(snaps, i + 1)
  else ValidIdsFrom(snaps, i + 1)
}

function ValidIdList(snaps: seq<SnapIn>): seq<seq<char>>
{
  ValidIdsFrom(snaps, 0)
}

// ---- wrap / unwrap op reasons ----

function OpReasons(kind: seq<char>, ops: seq<OpIn>, snaps: seq<SnapIn>, i: int): seq<seq<char>>
{
  if i < 0 || i >= |ops| then EmptyReasons()
  else OpReasons1(kind, ops, snaps, i)
}

function OpReasons1(kind: seq<char>, ops: seq<OpIn>, snaps: seq<SnapIn>, i: int): seq<seq<char>>
  requires 0 <= i < |ops|
{
  var o := ops[i];
  var sid := if o.isObj then TrimId(o.sid) else "";
  var found := o.isObj && sid != "" && HasId(ValidIdList(snaps), sid);
  if !o.isObj || !found then
    [ (if kind == "wrap" then R_WRAP_SID else R_UNWRAP_SID) + IntToStr(i) +
      (if kind == "wrap" then R_WRAP_SID_TAIL else R_UNWRAP_SID_TAIL) ]
  else if !ParseOk(o.amt) then
    [ (if kind == "wrap" then R_WRAP_SID else R_UNWRAP_SID) + IntToStr(i) +
      (if kind == "wrap" then R_WRAP_AMT else R_UNWRAP_AMT) ]
  else if SnapAmt(o.amt) == 0 then
    [ (if kind == "wrap" then R_WRAP_SID else R_UNWRAP_SID) + IntToStr(i) +
      (if kind == "wrap" then R_WRAP_ZERO else R_UNWRAP_ZERO) ]
  else if SnapAmt(o.amt) >= UINT128_MAX then
    [ (if kind == "wrap" then R_WRAP_SID else R_UNWRAP_SID) + IntToStr(i) +
      (if kind == "wrap" then R_WRAP_MAX else R_UNWRAP_MAX) ]
  else []
}


function SnapAmt(f: NumField): int
{
  match f
  case NumVal(n) => n
  case _ => 0
}

function OpsReasons(kind: seq<char>, ops: seq<OpIn>, snaps: seq<SnapIn>, i: int): seq<seq<char>>
  decreases |ops| - i
{
  if i >= |ops| then []
  else OpReasons(kind, ops, snaps, i) + OpsReasons(kind, ops, snaps, i + 1)
}

function WrapsStateReasons(r: RawIn): seq<seq<char>>
{
  (if r.wrapsState == WrapInvalid then OneReason(R_OPS_ARR_WRAP) else EmptyReasons()) +
  (if r.unwrapsState == WrapInvalid then OneReason(R_OPS_ARR_UNWRAP) else EmptyReasons()) +
  (if r.wrapsState == WrapArray && r.unwrapsState == WrapArray &&
        |r.wraps| + |r.unwraps| > MAX_OPS then OneReason(R_OPS_COUNT) else EmptyReasons()) +
  (if r.wrapsState == WrapArray && (r.unwrapsState != WrapArray || |r.wraps| + |r.unwraps| <= MAX_OPS)
   then OpsReasons("wrap", r.wraps, r.snaps, 0) else EmptyReasons()) +
  (if r.unwrapsState == WrapArray && (r.wrapsState != WrapArray || |r.wraps| + |r.unwraps| <= MAX_OPS)
   then OpsReasons("unwrap", r.unwraps, r.snaps, 0) else EmptyReasons())
}

// ---- every refusal reason, in kernel order ----

function Reasons(r: RawIn): seq<seq<char>>
{
  (if !ParseOk(r.holder) then OneReason(R_HOLDER_REQ)
   else if HolderInt(r) >= UINT128_MAX then OneReason(R_HOLDER_MAX)
   else EmptyReasons()) +
  (if !r.snapsIsArray || |r.snaps| == 0 then OneReason(R_SNAPS_REQ)
   else if r.snapsOver then OneReason(R_SNAPS_MAX)
   else SnapsReasons(r.snaps, 0)) +
  WrapsStateReasons(r)
}

// ---- output construction ----

function ResidualOpt(f: NumField, total: int): OptInt
{
  match f
  case NumVal(v) => HasInt(v - total)
  case _ => NoInt
}

function FeeOutOf(s: SnapIn, holder: int, bal: int): OptFee
{
  match s.F
  case NumAbsent => NoFee
  case NumVal(f) =>
    var nofee := Div(holder * SnapN(s), SnapD(s) - f);
    HasFee(Fee(f, nofee, bal, nofee - bal))
  case NumBad => NoFee
}

function SnapOutOf(s: SnapIn, holder: int): SnapOut
{
  var n := SnapN(s);
  var d := SnapD(s);
  var x := SnapX(s);
  var bal := Div(holder * n, d);
  var rem := Mod(holder * n, d);
  var ext := Div(x * n, d);
  SnapOut(
    TrimId(s.id),
    TsLabel(s.ts),
    n, d, x, holder,
    bal, rem,
    bal + (if rem == 0 then 0 else 1),
    Totals(d + x, ext, n + ext, DISCLOSURE_LABEL),
    CrossCheck(ResidualOpt(s.dTotS, d + x), ResidualOpt(s.dTotE, n + ext)),
    FeeOutOf(s, holder, bal)
  )
}

function SnapBalance(s: SnapIn, holder: int): int
{
  Div(holder * SnapN(s), SnapD(s))
}

// ---- helper accessors for the published relations ----

function FeeNet(s: SnapOut): int
{
  match s.fee
  case HasFee(f) => f.netBalance
  case NoFee => 0
}

function FeeShares(s: SnapOut): int
{
  match s.fee
  case HasFee(f) => f.sharesMintedAsFees
  case NoFee => 0
}

function FeeNoFee(s: SnapOut): int
{
  match s.fee
  case HasFee(f) => f.nofeeBalance
  case NoFee => 0
}

function FeeDil(s: SnapOut): int
{
  match s.fee
  case HasFee(f) => f.feeDilution
  case NoFee => 0
}

function FeePresent(s: SnapOut): bool
{
  match s.fee
  case NoFee => false
  case HasFee(_) => true
}

function WS(op: OpIn, r: RawIn): int
{
  var s := SnapById(r, TrimId(op.sid));
  Div(SnapAmt(op.amt) * SnapD(s), SnapN(s))
}

function WB(op: OpIn, r: RawIn): int
{
  var s := SnapById(r, TrimId(op.sid));
  var w := Div(SnapAmt(op.amt) * SnapD(s), SnapN(s));
  Div(w * SnapN(s), SnapD(s))
}

function WL(op: OpIn, r: RawIn): int
{
  SnapAmt(op.amt) - WB(op, r)
}

function WBound(op: OpIn, r: RawIn): int
{
  var s := SnapById(r, TrimId(op.sid));
  CeilDiv(SnapN(s), SnapD(s))
}

function WR(op: OpIn, r: RawIn): int
{
  var s := SnapById(r, TrimId(op.sid));
  Mod(SnapAmt(op.amt) * SnapD(s), SnapN(s))
}

function UE(op: OpIn, r: RawIn): int
{
  var s := SnapById(r, TrimId(op.sid));
  Div(SnapAmt(op.amt) * SnapN(s), SnapD(s))
}

function UR(op: OpIn, r: RawIn): int
{
  var s := SnapById(r, TrimId(op.sid));
  Mod(SnapAmt(op.amt) * SnapN(s), SnapD(s))
}

function FeeAtTo(b: SnapOut): OptInt
{
  if b.fee == NoFee then NoInt else HasInt(FeeDil(b))
}

function AccrOne(a: SnapOut, b: SnapOut): AccrualOut
{
  AccrualOut(a.snapshotId, b.snapshotId, b.balance - a.balance, Dir(b.balance - a.balance), FeeAtTo(b))
}

function EmptySnap(): SnapIn
{
  SnapIn(false, StrNull, NumAbsent, NumAbsent, NumAbsent, NumAbsent, NumAbsent, NumAbsent, StrNull)
}

function SnapByIdFrom(snaps: seq<SnapIn>, sid: seq<char>): SnapIn
  decreases |snaps|
{
  if |snaps| == 0 then EmptySnap()
  else if TrimId(snaps[0].id) == sid then snaps[0]
  else SnapByIdFrom(snaps[1..], sid)
}

function SnapById(r: RawIn, sid: seq<char>): SnapIn
{
  SnapByIdFrom(r.snaps, sid)
}

function WrapOutOf(op: OpIn, r: RawIn): WrapOut
{
  var a := SnapAmt(op.amt);
  var w := WS(op, r);
  var loss := WL(op, r);
  var bound := WBound(op, r);
  WrapOut(
    TrimId(op.sid),
    a, w,
    WR(op, r),
    WB(op, r), loss, bound,
    loss >= 0 && loss <= bound,
    w == 0
  )
}

function UnwrapOutOf(op: OpIn, r: RawIn): UnwrapOut
{
  var a := SnapAmt(op.amt);
  var e := UE(op, r);
  UnwrapOut(TrimId(op.sid), a, e, UR(op, r), e == 0)
}

// ---- the scored calculation ----

function {:opaque} BuildSnapsFrom(snaps: seq<SnapIn>, holder: int): seq<SnapOut>
  ensures |BuildSnapsFrom(snaps, holder)| == |snaps|
  decreases |snaps|
  ensures forall k :: 0 <= k < |BuildSnapsFrom(snaps, holder)| ==> BuildSnapsFrom(snaps, holder)[k].snapshotId == TrimId(snaps[k].id)
  ensures forall k :: 0 <= k < |BuildSnapsFrom(snaps, holder)| ==> BuildSnapsFrom(snaps, holder)[k].internalEther == SnapN(snaps[k]) && BuildSnapsFrom(snaps, holder)[k].internalShares == SnapD(snaps[k]) && BuildSnapsFrom(snaps, holder)[k].externalShares == SnapX(snaps[k]) && BuildSnapsFrom(snaps, holder)[k].holderShares == holder
  ensures forall k :: 0 <= k < |BuildSnapsFrom(snaps, holder)| ==> SnapD(snaps[k]) > 0 ==> BuildSnapsFrom(snaps, holder)[k].balance == Div(holder * SnapN(snaps[k]), SnapD(snaps[k]))
  ensures forall k :: 0 <= k < |BuildSnapsFrom(snaps, holder)| ==> SnapD(snaps[k]) > 0 ==> BuildSnapsFrom(snaps, holder)[k].balanceRemainder == Mod(holder * SnapN(snaps[k]), SnapD(snaps[k]))
  ensures forall k :: 0 <= k < |BuildSnapsFrom(snaps, holder)| ==> SnapD(snaps[k]) > 0 ==> BuildSnapsFrom(snaps, holder)[k].costToDepositRoundUp == BuildSnapsFrom(snaps, holder)[k].balance + (if BuildSnapsFrom(snaps, holder)[k].balanceRemainder == 0 then 0 else 1)
  ensures forall k :: 0 <= k < |BuildSnapsFrom(snaps, holder)| ==> BuildSnapsFrom(snaps, holder)[k].totals.totalShares == SnapD(snaps[k]) + SnapX(snaps[k]) && BuildSnapsFrom(snaps, holder)[k].totals.externalEther == Div(SnapX(snaps[k]) * SnapN(snaps[k]), SnapD(snaps[k])) && BuildSnapsFrom(snaps, holder)[k].totals.totalPooled == SnapN(snaps[k]) + BuildSnapsFrom(snaps, holder)[k].totals.externalEther
  ensures forall k :: 0 <= k < |BuildSnapsFrom(snaps, holder)| ==> BuildSnapsFrom(snaps, holder)[k].crossCheck.residualShares == (if DTotSPresent(snaps[k]) then HasInt(SnapDTotS(snaps[k]) - (SnapD(snaps[k]) + SnapX(snaps[k]))) else NoInt) && BuildSnapsFrom(snaps, holder)[k].crossCheck.residualEther == (if DTotEPresent(snaps[k]) then HasInt(SnapDTotE(snaps[k]) - (SnapN(snaps[k]) + Div(SnapX(snaps[k]) * SnapN(snaps[k]), SnapD(snaps[k])))) else NoInt)
  ensures forall k :: 0 <= k < |BuildSnapsFrom(snaps, holder)| ==> (FeePresent(BuildSnapsFrom(snaps, holder)[k]) == FPresent(snaps[k]))
  ensures forall k :: 0 <= k < |BuildSnapsFrom(snaps, holder)| ==> FPresent(snaps[k]) ==> FeeNet(BuildSnapsFrom(snaps, holder)[k]) == BuildSnapsFrom(snaps, holder)[k].balance && FeeShares(BuildSnapsFrom(snaps, holder)[k]) == SnapF(snaps[k]) && FeeNoFee(BuildSnapsFrom(snaps, holder)[k]) == Div(holder * SnapN(snaps[k]), SnapD(snaps[k]) - SnapF(snaps[k])) && FeeDil(BuildSnapsFrom(snaps, holder)[k]) == FeeNoFee(BuildSnapsFrom(snaps, holder)[k]) - FeeNet(BuildSnapsFrom(snaps, holder)[k])
{
  if |snaps| == 0 then []
  else [SnapOutOf(snaps[0], holder)] + BuildSnapsFrom(snaps[1..], holder)
}

function {:opaque} BuildAccrualFrom(sn: seq<SnapOut>): seq<AccrualOut>
  ensures |BuildAccrualFrom(sn)| == (if |sn| == 0 then 0 else |sn| - 1)
  decreases |sn|
  ensures forall j :: 0 <= j < |BuildAccrualFrom(sn)| ==> BuildAccrualFrom(sn)[j].fromId == sn[j].snapshotId && BuildAccrualFrom(sn)[j].toId == sn[j + 1].snapshotId
  ensures forall j :: 0 <= j < |BuildAccrualFrom(sn)| ==> BuildAccrualFrom(sn)[j].balanceDelta == sn[j + 1].balance - sn[j].balance
  ensures forall j :: 0 <= j < |BuildAccrualFrom(sn)| ==> BuildAccrualFrom(sn)[j].rebaseDirection == Dir(BuildAccrualFrom(sn)[j].balanceDelta)
  ensures forall j :: 0 <= j < |BuildAccrualFrom(sn)| ==> BuildAccrualFrom(sn)[j].feeDilutionAtTo == (if sn[j + 1].fee == NoFee then NoInt else HasInt(FeeDil(sn[j + 1])))
{
  if |sn| == 0 then []
  else if |sn| == 1 then []
  else [AccrOne(sn[0], sn[1])] + BuildAccrualFrom(sn[1..])
}

function {:opaque} BuildWrapsFrom(ops: seq<OpIn>, r: RawIn): seq<WrapOut>
  ensures |BuildWrapsFrom(ops, r)| == |ops|
  decreases |ops|
  ensures forall j :: 0 <= j < |BuildWrapsFrom(ops, r)| ==> BuildWrapsFrom(ops, r)[j].snapshotId == TrimId(ops[j].sid) && BuildWrapsFrom(ops, r)[j].etherIn == SnapAmt(ops[j].amt) && BuildWrapsFrom(ops, r)[j].sharesOut == WS(ops[j], r) && BuildWrapsFrom(ops, r)[j].remainder == WR(ops[j], r) && BuildWrapsFrom(ops, r)[j].roundTripEtherBack == WB(ops[j], r) && BuildWrapsFrom(ops, r)[j].roundTripLoss == WL(ops[j], r) && BuildWrapsFrom(ops, r)[j].roundTripLossBound == WBound(ops[j], r) && BuildWrapsFrom(ops, r)[j].lossWithinBound == (BuildWrapsFrom(ops, r)[j].roundTripLoss >= 0 && BuildWrapsFrom(ops, r)[j].roundTripLoss <= BuildWrapsFrom(ops, r)[j].roundTripLossBound) && BuildWrapsFrom(ops, r)[j].floorsToZero == (BuildWrapsFrom(ops, r)[j].sharesOut == 0)
{
  if |ops| == 0 then []
  else [WrapOutOf(ops[0], r)] + BuildWrapsFrom(ops[1..], r)
}

function {:opaque} BuildUnwrapsFrom(ops: seq<OpIn>, r: RawIn): seq<UnwrapOut>
  ensures |BuildUnwrapsFrom(ops, r)| == |ops|
  decreases |ops|
  ensures forall j :: 0 <= j < |BuildUnwrapsFrom(ops, r)| ==> BuildUnwrapsFrom(ops, r)[j].snapshotId == TrimId(ops[j].sid) && BuildUnwrapsFrom(ops, r)[j].sharesIn == SnapAmt(ops[j].amt) && BuildUnwrapsFrom(ops, r)[j].etherOut == UE(ops[j], r) && BuildUnwrapsFrom(ops, r)[j].remainder == UR(ops[j], r) && BuildUnwrapsFrom(ops, r)[j].floorsToZero == (BuildUnwrapsFrom(ops, r)[j].etherOut == 0)
{
  if |ops| == 0 then []
  else [UnwrapOutOf(ops[0], r)] + BuildUnwrapsFrom(ops[1..], r)
}

function {:opaque} Compute(r: RawIn): Out
  ensures 0 == |Compute(r).reasons| ==> |Compute(r).snapshots| == |r.snaps|
  ensures 0 == |Compute(r).reasons| ==> |Compute(r).accrual| == (if |r.snaps| == 0 then 0 else |r.snaps| - 1)
  ensures 0 == |Compute(r).reasons| ==> |Compute(r).wraps| == |r.wraps|
  ensures 0 == |Compute(r).reasons| ==> |Compute(r).unwraps| == |r.unwraps|
  ensures 0 == |Compute(r).reasons| ==> Compute(r).networkLabel == NetLabelOf(r.networkLabel)
  ensures 0 == |Compute(r).reasons| ==> Compute(r).note == SCOPE_NOTE
  ensures 0 == |Compute(r).reasons| ==> Compute(r).issues == Reasons(r)
  ensures Compute(r).reasons != [] ==> Compute(r).networkLabel == NetAbsent && Compute(r).snapshots == [] && Compute(r).accrual == [] && Compute(r).wraps == [] && Compute(r).unwraps == []
  ensures Compute(r).reasons == Reasons(r)
  ensures forall k :: 0 <= k < |Compute(r).snapshots| ==> Compute(r).snapshots[k].snapshotId == TrimId(r.snaps[k].id)
  ensures forall k :: 0 <= k < |Compute(r).snapshots| ==> Compute(r).snapshots[k].internalEther == SnapN(r.snaps[k]) && Compute(r).snapshots[k].internalShares == SnapD(r.snaps[k]) && Compute(r).snapshots[k].externalShares == SnapX(r.snaps[k]) && Compute(r).snapshots[k].holderShares == HolderInt(r)
  ensures forall k :: 0 <= k < |Compute(r).snapshots| ==> SnapD(r.snaps[k]) > 0 ==> Compute(r).snapshots[k].balance == Div(HolderInt(r) * SnapN(r.snaps[k]), SnapD(r.snaps[k]))
  ensures forall k :: 0 <= k < |Compute(r).snapshots| ==> SnapD(r.snaps[k]) > 0 ==> Compute(r).snapshots[k].balanceRemainder == Mod(HolderInt(r) * SnapN(r.snaps[k]), SnapD(r.snaps[k]))
  ensures forall k :: 0 <= k < |Compute(r).snapshots| ==> SnapD(r.snaps[k]) > 0 ==> Compute(r).snapshots[k].costToDepositRoundUp == Compute(r).snapshots[k].balance + (if Compute(r).snapshots[k].balanceRemainder == 0 then 0 else 1)
  ensures forall k :: 0 <= k < |Compute(r).snapshots| ==> Compute(r).snapshots[k].totals.totalShares == SnapD(r.snaps[k]) + SnapX(r.snaps[k]) && Compute(r).snapshots[k].totals.externalEther == Div(SnapX(r.snaps[k]) * SnapN(r.snaps[k]), SnapD(r.snaps[k])) && Compute(r).snapshots[k].totals.totalPooled == SnapN(r.snaps[k]) + Compute(r).snapshots[k].totals.externalEther
  ensures forall k :: 0 <= k < |Compute(r).snapshots| ==> Compute(r).snapshots[k].crossCheck.residualShares == (if DTotSPresent(r.snaps[k]) then HasInt(SnapDTotS(r.snaps[k]) - (SnapD(r.snaps[k]) + SnapX(r.snaps[k]))) else NoInt) && Compute(r).snapshots[k].crossCheck.residualEther == (if DTotEPresent(r.snaps[k]) then HasInt(SnapDTotE(r.snaps[k]) - (SnapN(r.snaps[k]) + Div(SnapX(r.snaps[k]) * SnapN(r.snaps[k]), SnapD(r.snaps[k])))) else NoInt)
  ensures forall k :: 0 <= k < |Compute(r).snapshots| ==> (FeePresent(Compute(r).snapshots[k]) == FPresent(r.snaps[k]))
  ensures forall k :: 0 <= k < |Compute(r).snapshots| ==> FPresent(r.snaps[k]) ==> FeeNet(Compute(r).snapshots[k]) == Compute(r).snapshots[k].balance && FeeShares(Compute(r).snapshots[k]) == SnapF(r.snaps[k]) && FeeNoFee(Compute(r).snapshots[k]) == Div(HolderInt(r) * SnapN(r.snaps[k]), SnapD(r.snaps[k]) - SnapF(r.snaps[k])) && FeeDil(Compute(r).snapshots[k]) == FeeNoFee(Compute(r).snapshots[k]) - FeeNet(Compute(r).snapshots[k])
  ensures forall j :: 0 <= j < |Compute(r).accrual| ==> Compute(r).accrual[j].fromId == Compute(r).snapshots[j].snapshotId && Compute(r).accrual[j].toId == Compute(r).snapshots[j + 1].snapshotId
  ensures forall j :: 0 <= j < |Compute(r).accrual| ==> Compute(r).accrual[j].balanceDelta == Compute(r).snapshots[j + 1].balance - Compute(r).snapshots[j].balance
  ensures forall j :: 0 <= j < |Compute(r).accrual| ==> Compute(r).accrual[j].rebaseDirection == Dir(Compute(r).accrual[j].balanceDelta)
  ensures forall j :: 0 <= j < |Compute(r).accrual| ==> Compute(r).accrual[j].feeDilutionAtTo == (if Compute(r).snapshots[j + 1].fee == NoFee then NoInt else HasInt(FeeDil(Compute(r).snapshots[j + 1])))
  ensures forall j :: 0 <= j < |Compute(r).wraps| ==> Compute(r).wraps[j].snapshotId == TrimId(r.wraps[j].sid) && Compute(r).wraps[j].etherIn == SnapAmt(r.wraps[j].amt) && Compute(r).wraps[j].sharesOut == WS(r.wraps[j], r) && Compute(r).wraps[j].remainder == WR(r.wraps[j], r) && Compute(r).wraps[j].roundTripEtherBack == WB(r.wraps[j], r) && Compute(r).wraps[j].roundTripLoss == WL(r.wraps[j], r) && Compute(r).wraps[j].roundTripLossBound == WBound(r.wraps[j], r) && Compute(r).wraps[j].lossWithinBound == (Compute(r).wraps[j].roundTripLoss >= 0 && Compute(r).wraps[j].roundTripLoss <= Compute(r).wraps[j].roundTripLossBound) && Compute(r).wraps[j].floorsToZero == (Compute(r).wraps[j].sharesOut == 0)
  ensures forall j :: 0 <= j < |Compute(r).unwraps| ==> Compute(r).unwraps[j].snapshotId == TrimId(r.unwraps[j].sid)
  ensures forall j :: 0 <= j < |Compute(r).unwraps| ==> Compute(r).unwraps[j].sharesIn == SnapAmt(r.unwraps[j].amt)
  ensures forall j :: 0 <= j < |Compute(r).unwraps| ==> Compute(r).unwraps[j].etherOut == UE(r.unwraps[j], r)
  ensures forall j :: 0 <= j < |Compute(r).unwraps| ==> Compute(r).unwraps[j].remainder == UR(r.unwraps[j], r)
  ensures forall j :: 0 <= j < |Compute(r).unwraps| ==> (if Compute(r).unwraps[j].floorsToZero then 1 else 0) == (if Compute(r).unwraps[j].etherOut == 0 then 1 else 0)
{
  if Reasons(r) == [] then
    Out(NetLabelOf(r.networkLabel),
        BuildSnapsFrom(r.snaps, HolderInt(r)),
        BuildAccrualFrom(BuildSnapsFrom(r.snaps, HolderInt(r))),
        BuildWrapsFrom(r.wraps, r),
        BuildUnwrapsFrom(r.unwraps, r),
        SCOPE_NOTE, Reasons(r), Reasons(r))
  else
    Out(NetAbsent, [], [], [], [], SCOPE_NOTE, Reasons(r), Reasons(r))
}

method TwinCompute(r: RawIn) returns (o: Out)
  ensures 0 == |o.reasons| ==> |o.snapshots| == |r.snaps|
  ensures 0 == |o.reasons| ==> |o.accrual| == (if |r.snaps| == 0 then 0 else |r.snaps| - 1)
  ensures 0 == |o.reasons| ==> |o.wraps| == |r.wraps|
  ensures 0 == |o.reasons| ==> |o.unwraps| == |r.unwraps|
  ensures 0 == |o.reasons| ==> o.networkLabel == NetLabelOf(r.networkLabel)
  ensures 0 == |o.reasons| ==> o.note == SCOPE_NOTE
  ensures 0 == |o.reasons| ==> o.issues == Reasons(r)
  ensures o.reasons != [] ==> o.networkLabel == NetAbsent && o.snapshots == [] && o.accrual == [] && o.wraps == [] && o.unwraps == []
  ensures o.reasons == Reasons(r)
  ensures forall k :: 0 <= k < |o.snapshots| ==> o.snapshots[k].snapshotId == TrimId(r.snaps[k].id)
  ensures forall k :: 0 <= k < |o.snapshots| ==> o.snapshots[k].internalEther == SnapN(r.snaps[k]) && o.snapshots[k].internalShares == SnapD(r.snaps[k]) && o.snapshots[k].externalShares == SnapX(r.snaps[k]) && o.snapshots[k].holderShares == HolderInt(r)
  ensures forall k :: 0 <= k < |o.snapshots| ==> SnapD(r.snaps[k]) > 0 ==> o.snapshots[k].balance == Div(HolderInt(r) * SnapN(r.snaps[k]), SnapD(r.snaps[k]))
  ensures forall k :: 0 <= k < |o.snapshots| ==> SnapD(r.snaps[k]) > 0 ==> o.snapshots[k].balanceRemainder == Mod(HolderInt(r) * SnapN(r.snaps[k]), SnapD(r.snaps[k]))
  ensures forall k :: 0 <= k < |o.snapshots| ==> SnapD(r.snaps[k]) > 0 ==> o.snapshots[k].costToDepositRoundUp == o.snapshots[k].balance + (if o.snapshots[k].balanceRemainder == 0 then 0 else 1)
  ensures forall k :: 0 <= k < |o.snapshots| ==> o.snapshots[k].totals.totalShares == SnapD(r.snaps[k]) + SnapX(r.snaps[k]) && o.snapshots[k].totals.externalEther == Div(SnapX(r.snaps[k]) * SnapN(r.snaps[k]), SnapD(r.snaps[k])) && o.snapshots[k].totals.totalPooled == SnapN(r.snaps[k]) + o.snapshots[k].totals.externalEther
  ensures forall k :: 0 <= k < |o.snapshots| ==> o.snapshots[k].crossCheck.residualShares == (if DTotSPresent(r.snaps[k]) then HasInt(SnapDTotS(r.snaps[k]) - (SnapD(r.snaps[k]) + SnapX(r.snaps[k]))) else NoInt) && o.snapshots[k].crossCheck.residualEther == (if DTotEPresent(r.snaps[k]) then HasInt(SnapDTotE(r.snaps[k]) - (SnapN(r.snaps[k]) + Div(SnapX(r.snaps[k]) * SnapN(r.snaps[k]), SnapD(r.snaps[k])))) else NoInt)
  ensures forall k :: 0 <= k < |o.snapshots| ==> (if FeePresent(o.snapshots[k]) then 1 else 0) == (if FPresent(r.snaps[k]) then 1 else 0)
  ensures forall k :: 0 <= k < |o.snapshots| ==> FPresent(r.snaps[k]) ==> FeeNet(o.snapshots[k]) == o.snapshots[k].balance && FeeShares(o.snapshots[k]) == SnapF(r.snaps[k]) && FeeNoFee(o.snapshots[k]) == Div(HolderInt(r) * SnapN(r.snaps[k]), SnapD(r.snaps[k]) - SnapF(r.snaps[k])) && FeeDil(o.snapshots[k]) == FeeNoFee(o.snapshots[k]) - FeeNet(o.snapshots[k])
  ensures forall j :: 0 <= j < |o.accrual| ==> o.accrual[j].fromId == o.snapshots[j].snapshotId && o.accrual[j].toId == o.snapshots[j + 1].snapshotId
  ensures forall j :: 0 <= j < |o.accrual| ==> o.accrual[j].balanceDelta == o.snapshots[j + 1].balance - o.snapshots[j].balance
  ensures forall j :: 0 <= j < |o.accrual| ==> o.accrual[j].rebaseDirection == Dir(o.accrual[j].balanceDelta)
  ensures forall j :: 0 <= j < |o.accrual| ==> o.accrual[j].feeDilutionAtTo == (if o.snapshots[j + 1].fee == NoFee then NoInt else HasInt(FeeDil(o.snapshots[j + 1])))
  ensures forall j :: 0 <= j < |o.wraps| ==> o.wraps[j].snapshotId == TrimId(r.wraps[j].sid) && o.wraps[j].etherIn == SnapAmt(r.wraps[j].amt) && o.wraps[j].sharesOut == WS(r.wraps[j], r) && o.wraps[j].remainder == WR(r.wraps[j], r) && o.wraps[j].roundTripEtherBack == WB(r.wraps[j], r) && o.wraps[j].roundTripLoss == WL(r.wraps[j], r) && o.wraps[j].roundTripLossBound == WBound(r.wraps[j], r) && o.wraps[j].lossWithinBound == (o.wraps[j].roundTripLoss >= 0 && o.wraps[j].roundTripLoss <= o.wraps[j].roundTripLossBound) && o.wraps[j].floorsToZero == (o.wraps[j].sharesOut == 0)
  ensures forall j :: 0 <= j < |o.unwraps| ==> o.unwraps[j].snapshotId == TrimId(r.unwraps[j].sid)
  ensures forall j :: 0 <= j < |o.unwraps| ==> o.unwraps[j].sharesIn == SnapAmt(r.unwraps[j].amt)
  ensures forall j :: 0 <= j < |o.unwraps| ==> o.unwraps[j].etherOut == UE(r.unwraps[j], r)
  ensures forall j :: 0 <= j < |o.unwraps| ==> o.unwraps[j].remainder == UR(r.unwraps[j], r)
  ensures forall j :: 0 <= j < |o.unwraps| ==> (if o.unwraps[j].floorsToZero then 1 else 0) == (if o.unwraps[j].etherOut == 0 then 1 else 0)
{
  o := Compute(r);
}

method TwinComputeFull(r: RawIn) returns (o: Out)
{
  o := TwinCompute(r);
}

// ---- witness inputs ----

function WSnap(id: seq<char>, n: int, d: int, x: int, f: NumField, ds: NumField, de: NumField): SnapIn
{
  SnapIn(true, StrText(id), NumVal(n), NumVal(d), NumVal(x), f, ds, de, StrNull)
}

function Witness(): RawIn
{
  RawIn(
    NumVal(99),
    [WSnap("A", 1000, 3, 0, NumAbsent, NumAbsent, NumAbsent),
     WSnap("B", 900, 990, 0, NumAbsent, NumAbsent, NumAbsent),
     WSnap("C", 1000, 10, 0, NumVal(1), NumAbsent, NumAbsent)],
    true, false,
    [OpIn(true, StrText("A"), NumVal(1001))],
    [OpIn(true, StrText("A"), NumVal(3))],
    WrapArray, WrapArray,
    StrNull
  )
}

function BadWitness(): RawIn
{
  RawIn(
    NumVal(99),
    [SnapIn(true, StrText("A"), NumVal(1000), NumVal(0), NumVal(0), NumAbsent, NumAbsent, NumAbsent, StrNull)],
    true, false,
    [], [], WrapAbsent, WrapAbsent,
    StrNull
  )
}

// ---- witness spec ----

method AssertSpec()
{
  var o := TwinCompute(Witness());
  assert o.reasons == Reasons(Witness());
}

lemma LemmaCeilDiv(a: int, b: int)
  requires a >= 0 && b > 0
  ensures CeilDiv(a, b) * b >= a
  ensures (CeilDiv(a, b) - 1) * b < a
{
  assert CeilDiv(a, b) == (a + b - 1) / b;
  if a % b == 0 {
    assert a == (a / b) * b;
  } else {
    assert a == (a / b) * b + (a % b);
  }
}

function Snaps(): seq<SnapOut> { BuildSnapsFrom(Witness().snaps, HolderInt(Witness())) }
function Acrs(): seq<AccrualOut> { BuildAccrualFrom(Snaps()) }
function Wraps(): seq<WrapOut> { BuildWrapsFrom(Witness().wraps, Witness()) }
function Unwraps(): seq<UnwrapOut> { BuildUnwrapsFrom(Witness().unwraps, Witness()) }

lemma LemmaWitnessBalances()
  ensures Snaps()[0].balance == 33000
  ensures Snaps()[1].balance == 90
  ensures Snaps()[2].balance == 9900
{
  assert Snaps()[0].balance == 33000;
  assert Snaps()[1].balance == 90;
  assert Snaps()[2].balance == 9900;
}

lemma LemmaWitnessAccrual0()
  ensures Acrs()[0].balanceDelta == -32910
{
  assert Acrs()[0].balanceDelta == -32910;
}

lemma LemmaWitnessAccrual1()
  ensures Acrs()[1].balanceDelta == 9810
{
  assert Acrs()[1].balanceDelta == 9810;
}

lemma LemmaWitnessFeeDil()
  ensures Acrs()[1].feeDilutionAtTo == HasInt(1100)
{
  assert Acrs()[1].feeDilutionAtTo == HasInt(1100);
}

lemma LemmaWitnessWraps()
  ensures Wraps()[0].sharesOut == 3
  ensures Wraps()[0].roundTripEtherBack == 1000
  ensures Wraps()[0].roundTripLoss == 1
  ensures Wraps()[0].roundTripLossBound == 334
{
  assert Wraps()[0].sharesOut == 3;
  assert Wraps()[0].roundTripEtherBack == 1000;
  assert Wraps()[0].roundTripLoss == 1;
  assert Wraps()[0].roundTripLossBound == 334;
}

lemma LemmaWitnessUnwrap()
  ensures Unwraps()[0].etherOut == 1000
  ensures Unwraps()[0].remainder == 0
{
  assert Unwraps()[0].etherOut == 1000;
  assert Unwraps()[0].remainder == 0;
}
lemma LemmaSpec_BuildSnapsFrom(snaps: seq<SnapIn>, holder: int)
  ensures |BuildSnapsFrom(snaps, holder)| == |snaps|
  ensures forall k :: 0 <= k < |BuildSnapsFrom(snaps, holder)| ==> BuildSnapsFrom(snaps, holder)[k].snapshotId == TrimId(snaps[k].id)
  ensures forall k :: 0 <= k < |BuildSnapsFrom(snaps, holder)| ==> BuildSnapsFrom(snaps, holder)[k].internalEther == SnapN(snaps[k]) && BuildSnapsFrom(snaps, holder)[k].internalShares == SnapD(snaps[k]) && BuildSnapsFrom(snaps, holder)[k].externalShares == SnapX(snaps[k]) && BuildSnapsFrom(snaps, holder)[k].holderShares == holder
  ensures forall k :: 0 <= k < |BuildSnapsFrom(snaps, holder)| ==> SnapD(snaps[k]) > 0 ==> BuildSnapsFrom(snaps, holder)[k].balance == Div(holder * SnapN(snaps[k]), SnapD(snaps[k]))
  ensures forall k :: 0 <= k < |BuildSnapsFrom(snaps, holder)| ==> SnapD(snaps[k]) > 0 ==> BuildSnapsFrom(snaps, holder)[k].balanceRemainder == Mod(holder * SnapN(snaps[k]), SnapD(snaps[k]))
  ensures forall k :: 0 <= k < |BuildSnapsFrom(snaps, holder)| ==> SnapD(snaps[k]) > 0 ==> BuildSnapsFrom(snaps, holder)[k].costToDepositRoundUp == BuildSnapsFrom(snaps, holder)[k].balance + (if BuildSnapsFrom(snaps, holder)[k].balanceRemainder == 0 then 0 else 1)
  ensures forall k :: 0 <= k < |BuildSnapsFrom(snaps, holder)| ==> BuildSnapsFrom(snaps, holder)[k].totals.totalShares == SnapD(snaps[k]) + SnapX(snaps[k]) && BuildSnapsFrom(snaps, holder)[k].totals.externalEther == Div(SnapX(snaps[k]) * SnapN(snaps[k]), SnapD(snaps[k])) && BuildSnapsFrom(snaps, holder)[k].totals.totalPooled == SnapN(snaps[k]) + BuildSnapsFrom(snaps, holder)[k].totals.externalEther
  ensures forall k :: 0 <= k < |BuildSnapsFrom(snaps, holder)| ==> BuildSnapsFrom(snaps, holder)[k].crossCheck.residualShares == (if DTotSPresent(snaps[k]) then HasInt(SnapDTotS(snaps[k]) - (SnapD(snaps[k]) + SnapX(snaps[k]))) else NoInt) && BuildSnapsFrom(snaps, holder)[k].crossCheck.residualEther == (if DTotEPresent(snaps[k]) then HasInt(SnapDTotE(snaps[k]) - (SnapN(snaps[k]) + Div(SnapX(snaps[k]) * SnapN(snaps[k]), SnapD(snaps[k])))) else NoInt)
  ensures forall k :: 0 <= k < |BuildSnapsFrom(snaps, holder)| ==> (FeePresent(BuildSnapsFrom(snaps, holder)[k]) == FPresent(snaps[k]))
  ensures forall k :: 0 <= k < |BuildSnapsFrom(snaps, holder)| ==> FPresent(snaps[k]) ==> FeeNet(BuildSnapsFrom(snaps, holder)[k]) == BuildSnapsFrom(snaps, holder)[k].balance && FeeShares(BuildSnapsFrom(snaps, holder)[k]) == SnapF(snaps[k]) && FeeNoFee(BuildSnapsFrom(snaps, holder)[k]) == Div(holder * SnapN(snaps[k]), SnapD(snaps[k]) - SnapF(snaps[k])) && FeeDil(BuildSnapsFrom(snaps, holder)[k]) == FeeNoFee(BuildSnapsFrom(snaps, holder)[k]) - FeeNet(BuildSnapsFrom(snaps, holder)[k])
{
  var spec := BuildSnapsFrom(snaps, holder);
}

lemma LemmaSpec_BuildAccrualFrom(sn: seq<SnapOut>)
  ensures |BuildAccrualFrom(sn)| == (if |sn| == 0 then 0 else |sn| - 1)
  ensures forall j :: 0 <= j < |BuildAccrualFrom(sn)| ==> BuildAccrualFrom(sn)[j].fromId == sn[j].snapshotId && BuildAccrualFrom(sn)[j].toId == sn[j + 1].snapshotId
  ensures forall j :: 0 <= j < |BuildAccrualFrom(sn)| ==> BuildAccrualFrom(sn)[j].balanceDelta == sn[j + 1].balance - sn[j].balance
  ensures forall j :: 0 <= j < |BuildAccrualFrom(sn)| ==> BuildAccrualFrom(sn)[j].rebaseDirection == Dir(BuildAccrualFrom(sn)[j].balanceDelta)
  ensures forall j :: 0 <= j < |BuildAccrualFrom(sn)| ==> BuildAccrualFrom(sn)[j].feeDilutionAtTo == (if sn[j + 1].fee == NoFee then NoInt else HasInt(FeeDil(sn[j + 1])))
{
  var spec := BuildAccrualFrom(sn);
}

lemma LemmaSpec_BuildWrapsFrom(ops: seq<OpIn>, r: RawIn)
  ensures |BuildWrapsFrom(ops, r)| == |ops|
  ensures forall j :: 0 <= j < |BuildWrapsFrom(ops, r)| ==> BuildWrapsFrom(ops, r)[j].snapshotId == TrimId(ops[j].sid) && BuildWrapsFrom(ops, r)[j].etherIn == SnapAmt(ops[j].amt) && BuildWrapsFrom(ops, r)[j].sharesOut == WS(ops[j], r) && BuildWrapsFrom(ops, r)[j].remainder == WR(ops[j], r) && BuildWrapsFrom(ops, r)[j].roundTripEtherBack == WB(ops[j], r) && BuildWrapsFrom(ops, r)[j].roundTripLoss == WL(ops[j], r) && BuildWrapsFrom(ops, r)[j].roundTripLossBound == WBound(ops[j], r) && BuildWrapsFrom(ops, r)[j].lossWithinBound == (BuildWrapsFrom(ops, r)[j].roundTripLoss >= 0 && BuildWrapsFrom(ops, r)[j].roundTripLoss <= BuildWrapsFrom(ops, r)[j].roundTripLossBound) && BuildWrapsFrom(ops, r)[j].floorsToZero == (BuildWrapsFrom(ops, r)[j].sharesOut == 0)
{
  var spec := BuildWrapsFrom(ops, r);
}

lemma LemmaSpec_BuildUnwrapsFrom(ops: seq<OpIn>, r: RawIn)
  ensures |BuildUnwrapsFrom(ops, r)| == |ops|
  ensures forall j :: 0 <= j < |BuildUnwrapsFrom(ops, r)| ==> BuildUnwrapsFrom(ops, r)[j].snapshotId == TrimId(ops[j].sid) && BuildUnwrapsFrom(ops, r)[j].sharesIn == SnapAmt(ops[j].amt) && BuildUnwrapsFrom(ops, r)[j].etherOut == UE(ops[j], r) && BuildUnwrapsFrom(ops, r)[j].remainder == UR(ops[j], r) && BuildUnwrapsFrom(ops, r)[j].floorsToZero == (BuildUnwrapsFrom(ops, r)[j].etherOut == 0)
{
  var spec := BuildUnwrapsFrom(ops, r);
}

lemma LemmaSpec_ComputeCore(r: RawIn)
  ensures 0 == |Compute(r).reasons| ==> |Compute(r).snapshots| == |r.snaps|
  ensures 0 == |Compute(r).reasons| ==> |Compute(r).accrual| == (if |r.snaps| == 0 then 0 else |r.snaps| - 1)
  ensures 0 == |Compute(r).reasons| ==> |Compute(r).wraps| == |r.wraps|
  ensures 0 == |Compute(r).reasons| ==> |Compute(r).unwraps| == |r.unwraps|
  ensures 0 == |Compute(r).reasons| ==> Compute(r).networkLabel == NetLabelOf(r.networkLabel)
  ensures 0 == |Compute(r).reasons| ==> Compute(r).note == SCOPE_NOTE
  ensures 0 == |Compute(r).reasons| ==> Compute(r).issues == Reasons(r)
  ensures Compute(r).reasons != [] ==> Compute(r).networkLabel == NetAbsent && Compute(r).snapshots == [] && Compute(r).accrual == [] && Compute(r).wraps == [] && Compute(r).unwraps == []
  ensures Compute(r).reasons == Reasons(r)
{
  var spec := Compute(r);
}

lemma LemmaSpec_ComputeSnaps(r: RawIn)
  ensures forall k :: 0 <= k < |Compute(r).snapshots| ==> Compute(r).snapshots[k].snapshotId == TrimId(r.snaps[k].id)
  ensures forall k :: 0 <= k < |Compute(r).snapshots| ==> Compute(r).snapshots[k].internalEther == SnapN(r.snaps[k]) && Compute(r).snapshots[k].internalShares == SnapD(r.snaps[k]) && Compute(r).snapshots[k].externalShares == SnapX(r.snaps[k]) && Compute(r).snapshots[k].holderShares == HolderInt(r)
  ensures forall k :: 0 <= k < |Compute(r).snapshots| ==> SnapD(r.snaps[k]) > 0 ==> Compute(r).snapshots[k].balance == Div(HolderInt(r) * SnapN(r.snaps[k]), SnapD(r.snaps[k]))
  ensures forall k :: 0 <= k < |Compute(r).snapshots| ==> SnapD(r.snaps[k]) > 0 ==> Compute(r).snapshots[k].balanceRemainder == Mod(HolderInt(r) * SnapN(r.snaps[k]), SnapD(r.snaps[k]))
  ensures forall k :: 0 <= k < |Compute(r).snapshots| ==> SnapD(r.snaps[k]) > 0 ==> Compute(r).snapshots[k].costToDepositRoundUp == Compute(r).snapshots[k].balance + (if Compute(r).snapshots[k].balanceRemainder == 0 then 0 else 1)
  ensures forall k :: 0 <= k < |Compute(r).snapshots| ==> Compute(r).snapshots[k].totals.totalShares == SnapD(r.snaps[k]) + SnapX(r.snaps[k]) && Compute(r).snapshots[k].totals.externalEther == Div(SnapX(r.snaps[k]) * SnapN(r.snaps[k]), SnapD(r.snaps[k])) && Compute(r).snapshots[k].totals.totalPooled == SnapN(r.snaps[k]) + Compute(r).snapshots[k].totals.externalEther
  ensures forall k :: 0 <= k < |Compute(r).snapshots| ==> Compute(r).snapshots[k].crossCheck.residualShares == (if DTotSPresent(r.snaps[k]) then HasInt(SnapDTotS(r.snaps[k]) - (SnapD(r.snaps[k]) + SnapX(r.snaps[k]))) else NoInt) && Compute(r).snapshots[k].crossCheck.residualEther == (if DTotEPresent(r.snaps[k]) then HasInt(SnapDTotE(r.snaps[k]) - (SnapN(r.snaps[k]) + Div(SnapX(r.snaps[k]) * SnapN(r.snaps[k]), SnapD(r.snaps[k])))) else NoInt)
  ensures forall k :: 0 <= k < |Compute(r).snapshots| ==> (FeePresent(Compute(r).snapshots[k]) == FPresent(r.snaps[k]))
  ensures forall k :: 0 <= k < |Compute(r).snapshots| ==> FPresent(r.snaps[k]) ==> FeeNet(Compute(r).snapshots[k]) == Compute(r).snapshots[k].balance && FeeShares(Compute(r).snapshots[k]) == SnapF(r.snaps[k]) && FeeNoFee(Compute(r).snapshots[k]) == Div(HolderInt(r) * SnapN(r.snaps[k]), SnapD(r.snaps[k]) - SnapF(r.snaps[k])) && FeeDil(Compute(r).snapshots[k]) == FeeNoFee(Compute(r).snapshots[k]) - FeeNet(Compute(r).snapshots[k])
{
  var spec := Compute(r);
}

lemma LemmaSpec_ComputeAccrual(r: RawIn)
  ensures forall j :: 0 <= j < |Compute(r).accrual| ==> Compute(r).accrual[j].fromId == Compute(r).snapshots[j].snapshotId && Compute(r).accrual[j].toId == Compute(r).snapshots[j + 1].snapshotId
  ensures forall j :: 0 <= j < |Compute(r).accrual| ==> Compute(r).accrual[j].balanceDelta == Compute(r).snapshots[j + 1].balance - Compute(r).snapshots[j].balance
  ensures forall j :: 0 <= j < |Compute(r).accrual| ==> Compute(r).accrual[j].rebaseDirection == Dir(Compute(r).accrual[j].balanceDelta)
  ensures forall j :: 0 <= j < |Compute(r).accrual| ==> Compute(r).accrual[j].feeDilutionAtTo == (if Compute(r).snapshots[j + 1].fee == NoFee then NoInt else HasInt(FeeDil(Compute(r).snapshots[j + 1])))
{
  var spec := Compute(r);
}

lemma LemmaSpec_ComputeOps(r: RawIn)
  ensures forall j :: 0 <= j < |Compute(r).wraps| ==> Compute(r).wraps[j].snapshotId == TrimId(r.wraps[j].sid) && Compute(r).wraps[j].etherIn == SnapAmt(r.wraps[j].amt) && Compute(r).wraps[j].sharesOut == WS(r.wraps[j], r) && Compute(r).wraps[j].remainder == WR(r.wraps[j], r) && Compute(r).wraps[j].roundTripEtherBack == WB(r.wraps[j], r) && Compute(r).wraps[j].roundTripLoss == WL(r.wraps[j], r) && Compute(r).wraps[j].roundTripLossBound == WBound(r.wraps[j], r) && Compute(r).wraps[j].lossWithinBound == (Compute(r).wraps[j].roundTripLoss >= 0 && Compute(r).wraps[j].roundTripLoss <= Compute(r).wraps[j].roundTripLossBound) && Compute(r).wraps[j].floorsToZero == (Compute(r).wraps[j].sharesOut == 0)
  ensures forall j :: 0 <= j < |Compute(r).unwraps| ==> Compute(r).unwraps[j].snapshotId == TrimId(r.unwraps[j].sid)
  ensures forall j :: 0 <= j < |Compute(r).unwraps| ==> Compute(r).unwraps[j].sharesIn == SnapAmt(r.unwraps[j].amt)
  ensures forall j :: 0 <= j < |Compute(r).unwraps| ==> Compute(r).unwraps[j].etherOut == UE(r.unwraps[j], r)
  ensures forall j :: 0 <= j < |Compute(r).unwraps| ==> Compute(r).unwraps[j].remainder == UR(r.unwraps[j], r)
  ensures forall j :: 0 <= j < |Compute(r).unwraps| ==> (if Compute(r).unwraps[j].floorsToZero then 1 else 0) == (if Compute(r).unwraps[j].etherOut == 0 then 1 else 0)
{
  var spec := Compute(r);
}
// ---- witnesses and a dependent check that make the published clauses load-bearing ----

// One valid snapshot with a fee, declared totals, a non-zero remainder and a text
// network label: cheap for Dafny to reduce, and it pins every snapshot/fee clause.
function Witness1(): RawIn
{
  RawIn(
    NumVal(99),
    [WSnap("R", 1000, 7, 0, NumVal(1), NumVal(10), NumVal(1005))],
    true, false,
    [], [], WrapAbsent, WrapAbsent,
    StrText("mainnet")
  )
}

// Two valid snapshots and no ops: pins the accrual clauses with a cheap reduction.
function Witness2(): RawIn
{
  RawIn(
    NumVal(99),
    [WSnap("A", 1000, 3, 0, NumAbsent, NumAbsent, NumAbsent),
     WSnap("B", 900, 990, 0, NumAbsent, NumAbsent, NumAbsent)],
    true, false,
    [], [], WrapAbsent, WrapAbsent,
    StrNull
  )
}

lemma LemmaReasons1()
  ensures Reasons(Witness1()) == []
{
  assert Reasons(Witness1()) == [];
}

lemma LemmaReasons2()
  ensures Reasons(Witness2()) == []
{
  assert Reasons(Witness2()) == [];
}


// ---- dependent checks: make TwinCompute's own clauses load-bearing ----

method CheckTwinSnapshots()
{
  var o := TwinCompute(Witness1());
  LemmaReasons1();
  assert o.reasons == [];
  assert |o.snapshots| == 1;
  assert |o.accrual| == 0 && |o.wraps| == 0 && |o.unwraps| == 0;
  assert o.networkLabel == NetText("mainnet");
  assert o.note == SCOPE_NOTE;
  assert o.snapshots[0].snapshotId == "R";
  assert o.snapshots[0].balance == 14142;
  assert o.snapshots[0].balanceRemainder == 6;
  assert o.snapshots[0].costToDepositRoundUp == 14143;
  assert o.snapshots[0].totals.totalShares == 7 && o.snapshots[0].totals.totalPooled == 1000;
  assert o.snapshots[0].crossCheck.residualShares == HasInt(3);
  assert o.snapshots[0].fee != NoFee && FeeNet(o.snapshots[0]) == 14142;
  assert o.snapshots[0].internalEther == 1000;
  assert o.snapshots[0].internalShares == 7;
  assert o.snapshots[0].externalShares == 0;
  assert o.snapshots[0].holderShares == 99;
  assert o.issues == Reasons(Witness1());
  assert |o.snapshots| == 1;
  assert |o.accrual| == 0;
  assert |o.wraps| == 0;
  assert |o.unwraps| == 0;
  assert o.networkLabel == NetLabelOf(Witness1().networkLabel);
  assert o.note == SCOPE_NOTE;
}

method CheckTwinAccrual()
{
  var o := TwinCompute(Witness2());
  LemmaReasons2();
  assert o.reasons == [];
  assert |o.accrual| == 1;
  assert o.accrual[0].fromId == "A" && o.accrual[0].toId == "B";
  assert o.accrual[0].balanceDelta == -32910;
    assert o.accrual[0].rebaseDirection == "negative";
  assert o.accrual[0].feeDilutionAtTo == NoInt;
}

// ---- witnesses with ops and with a zero fee that make the remaining TwinCompute clauses load-bearing ----

// Two valid snapshots (one with a fee and declared totals), a mainnet label, one wrap
// and two unwraps (one non-zero, one that floors to zero and keeps a remainder): pins
// every wrap and unwrap clause on concrete values.
function Witness3(): RawIn
{
  RawIn(
    NumVal(99),
    [WSnap("A", 1000, 7, 0, NumVal(1), NumVal(10), NumVal(1005)),
     WSnap("B", 900, 990, 0, NumAbsent, NumAbsent, NumAbsent)],
    true, false,
    [OpIn(true, StrText("A"), NumVal(1001))],
    [OpIn(true, StrText("A"), NumVal(3)), OpIn(true, StrText("B"), NumVal(1))],
    WrapArray, WrapArray,
    StrText("mainnet")
  )
}

// Holder zero and a fee field that is present with zero shares: balance, nofee balance
// and fee dilution are all zero, so only the fee-presence clause forces HasFee.
function Witness4(): RawIn
{
  RawIn(
    NumVal(0),
    [WSnap("Z", 1, 2, 0, NumVal(0), NumAbsent, NumAbsent)],
    true, false,
    [], [], WrapAbsent, WrapAbsent,
    StrNull
  )
}

lemma LemmaReasons4()
  ensures Reasons(Witness4()) == []
{
  assert Reasons(Witness4()) == [];
}

method CheckTwinOps()
{
  assert ValidIdList(Witness3().snaps) == ["A", "B"];
  assert 0 <= 0 && 0 < |ValidIdList(Witness3().snaps)| && ValidIdList(Witness3().snaps)[0] == "A";
  assert 0 <= 1 && 1 < |ValidIdList(Witness3().snaps)| && ValidIdList(Witness3().snaps)[1] == "B";
  assert HasId(ValidIdList(Witness3().snaps), "A");
  assert HasId(ValidIdList(Witness3().snaps), "B");
  assert SnapsReasons(Witness3().snaps, 0) == [];
  assert OpsReasons("wrap", Witness3().wraps, Witness3().snaps, 0) == [];
  assert OpsReasons("unwrap", Witness3().unwraps, Witness3().snaps, 0) == [];
  assert WrapsStateReasons(Witness3()) == [];
  assert Reasons(Witness3()) == [];
  var o := TwinCompute(Witness3());
  assert o.reasons == [];
  assert |o.snapshots| == 2;
  assert |o.accrual| == 1;
  assert |o.wraps| == 1;
  assert |o.unwraps| == 2;
  assert o.wraps[0].snapshotId == "A";
  assert o.wraps[0].etherIn == 1001;
  assert o.wraps[0].sharesOut == 7;
  assert o.wraps[0].remainder == 7;
  assert o.wraps[0].roundTripEtherBack == 1000;
  assert o.wraps[0].roundTripLoss == 1;
  assert o.wraps[0].roundTripLossBound == 143;
  assert o.wraps[0].lossWithinBound == true;
  assert o.wraps[0].floorsToZero == false;
  assert o.unwraps[0].snapshotId == "A";
  assert o.unwraps[0].sharesIn == 3;
  assert o.unwraps[0].etherOut == 428;
  assert o.unwraps[0].remainder == 4;
  assert o.unwraps[0].floorsToZero == false;
  assert o.unwraps[1].snapshotId == "B";
  assert o.unwraps[1].sharesIn == 1;
  assert o.unwraps[1].etherOut == 0;
  assert o.unwraps[1].remainder == 900;
  assert o.unwraps[1].floorsToZero == true;
}

method CheckTwinFeePresence()
{
  var o := TwinCompute(Witness4());
  LemmaReasons4();
  assert o.reasons == [];
  assert |o.snapshots| == 1;
  assert FeePresent(o.snapshots[0]) == true;
  assert o.snapshots[0].fee != NoFee;
}
