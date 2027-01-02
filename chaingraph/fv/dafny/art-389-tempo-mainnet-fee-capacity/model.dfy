// Exact-integer model of the Tempo mainnet fee and payment-lane capacity calculator.
// Inputs are JSON-shaped values: numbers arrive as exact decimals m * 10^e, and
// missing, null, booleans, strings, arrays and objects keep their shape.
// All gas, fee and capacity arithmetic is exact integer arithmetic:
//   payment lane gas limit = block gas limit - general lane limit when positive, else 0
//   fee per transaction    = ceil(base fee * gas used / 1e12)
//   line total fee         = fee per transaction * count
//   max transactions/block = floor(payment lane limit / gas used) when gas used > 0, else 0
//   total gas used         = sum of gas used * count
//   total fee              = sum of line total fee
// The only ratio is each line's tps headroom, equal to max transactions per block
// divided by block time seconds (absent when there is no positive block time or no gas).
// Block time is read through JavaScript Number() coercion: missing and unparseable
// values are not a number and give no block time; overflow and non-finite values are
// Outside; values below double range give zero and no block time.
// Protocol parameters are read as an object per key whose string value is all digits.

datatype J =
  | JUndef
  | JNull
  | JBool(b: bool)
  | JNum(m: int, e: int)
  | JNaN
  | JInf(pos: bool)
  | JStr(s: seq<char>)
  | JArr(xs: seq<J>)
  | JObj(ks: seq<(seq<char>, J)>)

datatype OptF = NoF | YesF(f: Frac)
datatype Frac = F(n: int, d: int)
datatype VNum = VNaN | VInf | VFin(m: int, p: int)
datatype MantR = MBad | MOk(v: int, frac: int)
datatype ExpR = EBad | EOk(v: int)
datatype EeSplit = NoEe | EeAt(mant: seq<char>, exp: seq<char>)

datatype Line = Line(
  lbl: seq<char>,
  gas: int,
  count: int,
  fee: int,
  total: int,
  maxTx: int,
  tps: OptF
)

datatype Out = Out(
  outside: bool,
  version: seq<char>,
  baseFee: int,
  blockGasLimit: int,
  generalLaneGasLimit: int,
  paymentLaneGasLimit: int,
  blockTime: OptF,
  lines: seq<Line>,
  itemCount: int,
  totalGasUsed: int,
  totalFee: int,
  note: seq<char>
)

const LIMIT: int := 9007199254740991

const K_BASE: string := "base_fee_attodollars_per_gas"
const K_BLOCK: string := "block_gas_limit"
const K_GENERAL: string := "general_lane_gas_limit"
const K_TIP20: string := "tip20_transfer_gas"
const DEF_BASE: int := 20000000000
const DEF_BLOCK: int := 500000000
const DEF_GENERAL: int := 30000000
const DEF_TIP20: int := 50000

function VersionText(): seq<char> { "TIP-1010" }

function NoteText(): seq<char>
{
  "Base fee and lane limits are DECLARED per TIP-1010 and are governance-adjustable via hardfork -- re-pin protocol_parameters when TIP-1010 is superseded, never hard-code a new constant into this kernel. Not fetched from /docs/api/rpc (outside Tempo's stable API contract)."
}

// ---------- JSON value access ----------

function {:fuel 8} Get(o: J, k: seq<char>): J
  decreases if o.JObj? then |o.ks| else 0
{
  if o.JObj? then
    if |o.ks| == 0 then JUndef
    else if o.ks[0].0 == k then o.ks[0].1
    else Get(JObj(o.ks[1..]), k)
  else JUndef
}

function IsTruthy(v: J): bool
{
  match v
  case JUndef => false
  case JNull => false
  case JBool(b) => b
  case JNum(m, e) => m != 0
  case JNaN => false
  case JInf(_) => true
  case JStr(s) => |s| > 0
  case JArr(_) => true
  case JObj(_) => true
}

// ---------- text ----------

function IsWs(c: char): bool
{
  var x := c as int;
  (0x9 <= x && x <= 0xd) || x == 0x20 || x == 0xa0 || x == 0x1680
    || (0x2000 <= x && x <= 0x200a) || x == 0x2028 || x == 0x2029
    || x == 0x202f || x == 0x205f || x == 0x3000 || x == 0xfeff
}

function {:fuel 8} TrimLead(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWs(s[0]) then TrimLead(s[1..]) else s
}

function {:fuel 8} TrimTrail(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWs(s[|s| - 1]) then TrimTrail(s[..|s| - 1]) else s
}

function Trim(s: seq<char>): seq<char> { TrimTrail(TrimLead(s)) }

function AllDigits(s: seq<char>): bool
{
  forall i :: 0 <= i < |s| ==> '0' <= s[i] <= '9'
}

function {:fuel 8} DecDigits(s: seq<char>): int
  requires AllDigits(s)
  decreases |s|
{
  if |s| == 0 then 0
  else (assert AllDigits(s[..|s| - 1]); 10 * DecDigits(s[..|s| - 1]) + ((s[|s| - 1] as int) - 48))
}

function {:fuel 8} IntStr(n: int): seq<char>
  requires n >= 0
  decreases n
{
  if n < 10 then [(48 + n) as char] else IntStr(n / 10) + [(48 + n % 10) as char]
}

function IntText(n: int): seq<char>
{
  if n >= 0 then IntStr(n) else ['-'] + IntStr(-n)
}

// ---------- exact decimal numbers ----------

function Pow10(n: int): int
  requires n >= 0
  ensures Pow10(n) > 0
  decreases n
{
  if n == 0 then 1 else 10 * Pow10(n - 1)
}

function AbsI(x: int): int { if x < 0 then -x else x }

function DigLen(a: int): int
  requires a > 0
  decreases a
{
  if a < 10 then 1 else 1 + DigLen(a / 10)
}

// Exact decimal m * 10^p is larger in size than LIMIT.
function MagOver(m: int, p: int): bool
{
  var a := AbsI(m);
  if a == 0 then false
  else
    var d := p + DigLen(a) - 1;
    if d > 15 then true
    else if d < 15 then false
    else if p >= 0 then a * Pow10(p) > LIMIT
    else a > LIMIT * Pow10(-p)
}

function HexVal(c: char): int
{
  if '0' <= c <= '9' then (c as int) - 48
  else if 'a' <= c <= 'f' then (c as int) - 87
  else if 'A' <= c <= 'F' then (c as int) - 55
  else -1
}

function RadixOk(s: seq<char>, b: int): bool
{
  forall i :: 0 <= i < |s| ==> 0 <= HexVal(s[i]) < b
}

function {:fuel 8} RadixAcc(s: seq<char>, b: int): int
  decreases |s|
{
  if |s| == 0 then 0 else b * RadixAcc(s[..|s| - 1], b) + HexVal(s[|s| - 1])
}

function RadixVal(s: seq<char>, b: int): VNum
{
  if |s| == 0 || !RadixOk(s, b) then VNaN
  else
    var v := RadixAcc(s, b);
    if v > LIMIT then VInf else VFin(v, 0)
}

function {:fuel 8} MantAcc(s: seq<char>, dot: bool, id: int, fd: int, v: int): MantR
  decreases |s|
{
  if |s| == 0 then (if id + fd == 0 then MBad else MOk(v, fd))
  else if s[0] == '.' && !dot then MantAcc(s[1..], true, id, fd, v)
  else if '0' <= s[0] <= '9' && dot then MantAcc(s[1..], true, id, fd + 1, v * 10 + ((s[0] as int) - 48))
  else if '0' <= s[0] <= '9' then MantAcc(s[1..], false, id + 1, fd, v * 10 + ((s[0] as int) - 48))
  else MBad
}

function {:fuel 8} SplitEe(s: seq<char>): EeSplit
  decreases |s|
{
  if |s| == 0 then NoEe
  else if s[0] == 'e' || s[0] == 'E' then EeAt([], s[1..])
  else
    match SplitEe(s[1..]) {
      case NoEe => NoEe
      case EeAt(m, e) => EeAt([s[0]] + m, e)
    }
}

function {:fuel 8} ExpAcc(s: seq<char>, v: int): ExpR
  decreases |s|
{
  if |s| == 0 then EOk(v)
  else if '0' <= s[0] <= '9' then ExpAcc(s[1..], v * 10 + ((s[0] as int) - 48))
  else EBad
}

function ExpDigits(s: seq<char>): ExpR
{
  if |s| == 0 then EBad
  else if s[0] == '+' || s[0] == '-' then
    match ExpAcc(s[1..], 0) {
      case EBad => EBad
      case EOk(v) => EOk(if s[0] == '-' then -v else v)
    }
  else ExpAcc(s, 0)
}

// Value of sign * m * 10^(ev - frac). Overflow gives infinity; values whose top
// decimal digit is below 1e-324 underflow to zero.
function FinishDec(neg: bool, m: int, frac: int, ev: int): VNum
{
  if m <= 0 then VFin(0, 0)
  else
    var mm := if neg then -m else m;
    var p := ev - frac;
    if MagOver(mm, p) then VInf
    else if p + DigLen(m) - 1 < -324 then VFin(0, 0)
    else VFin(mm, p)
}

function DecVal(s: seq<char>): VNum
{
  var neg := |s| > 0 && s[0] == '-';
  var b := if |s| > 0 && (s[0] == '+' || s[0] == '-') then s[1..] else s;
  var sp := SplitEe(b);
  var mant := if sp.EeAt? then sp.mant else b;
  var exr := if sp.EeAt? then ExpDigits(sp.exp) else EOk(0);
  if exr.EBad? then VNaN
  else
    match MantAcc(mant, false, 0, 0, 0) {
      case MBad => VNaN
      case MOk(v, f) => FinishDec(neg, v, f, exr.v)
    }
}

function ParseNum(s0: seq<char>): VNum
{
  var s := Trim(s0);
  if |s| == 0 then VFin(0, 0)
  else if s == "Infinity" || s == "+Infinity" || s == "-Infinity" then VInf
  else if |s| > 2 && s[0] == '0' && (s[1] == 'x' || s[1] == 'X') then RadixVal(s[2..], 16)
  else if |s| > 2 && s[0] == '0' && (s[1] == 'o' || s[1] == 'O') then RadixVal(s[2..], 8)
  else if |s| > 2 && s[0] == '0' && (s[1] == 'b' || s[1] == 'B') then RadixVal(s[2..], 2)
  else DecVal(s)
}

function {:fuel 8} StrOf(v: J, fuel: nat): seq<char>
  decreases fuel, 1
{
  match v
  case JUndef => ""
  case JNull => ""
  case JBool(b) => if b then "true" else "false"
  case JNum(m, e) => if e == 0 then IntText(m) else IntText(m) + "e" + IntText(e)
  case JNaN => "NaN"
  case JInf(p) => if p then "Infinity" else "-Infinity"
  case JStr(s) => s
  case JArr(xs) => JoinStr(xs, fuel)
  case JObj(_) => "[object Object]"
}

function {:fuel 8} JoinStr(xs: seq<J>, fuel: nat): seq<char>
  decreases fuel, 0
{
  if |xs| == 0 || fuel == 0 then ""
  else StrOf(xs[0], fuel - 1) + (if |xs| > 1 then "," else "") + JoinStr(xs[1..], fuel - 1)
}

// JavaScript Number() coercion of an input value.
function Coerce(v: J): VNum
{
  match v
  case JUndef => VNaN
  case JNull => VFin(0, 0)
  case JBool(b) => VFin(if b then 1 else 0, 0)
  case JNum(m, e) =>
    if m == 0 then VFin(0, 0)
    else if MagOver(m, e) then VInf
    else if e + DigLen(AbsI(m)) - 1 < -324 then VFin(0, 0)
    else VFin(m, e)
  case JNaN => VNaN
  case JInf(_) => VInf
  case JStr(s) => ParseNum(s)
  case JArr(xs) => ParseNum(JoinStr(xs, 6))
  case JObj(_) => VNaN
}

// ---------- protocol parameters ----------

function ParamOf(pp: J, key: seq<char>, dflt: int): int
{
  var params := Get(pp, "protocol_parameters");
  var p := if IsTruthy(params) then Get(params, key) else JUndef;
  var pv := Get(p, "value");
  if pv.JStr? && |pv.s| > 0 && AllDigits(pv.s) then DecDigits(pv.s) else dflt
}

function BaseFeeOf(pp: J): int { ParamOf(pp, K_BASE, DEF_BASE) }
function BlockLimitOf(pp: J): int { ParamOf(pp, K_BLOCK, DEF_BLOCK) }
function GeneralLaneOf(pp: J): int { ParamOf(pp, K_GENERAL, DEF_GENERAL) }
function Tip20Of(pp: J): int { ParamOf(pp, K_TIP20, DEF_TIP20) }

function LaneOf(pp: J): int
{
  if BlockLimitOf(pp) > GeneralLaneOf(pp) then BlockLimitOf(pp) - GeneralLaneOf(pp) else 0
}

// ---------- payment mix rows ----------

function MixOf(pp: J): seq<J>
{
  var m := Get(pp, "payment_mix");
  if m.JArr? then m.xs else []
}

function RowN(pp: J): int { |MixOf(pp)| }

function RowAt(pp: J, i: int): J
{
  var xs := MixOf(pp);
  if 0 <= i < |xs| then (if IsTruthy(xs[i]) then xs[i] else JObj([])) else JObj([])
}

function LabelOf(pp: J, i: int): seq<char>
{
  var v := Get(RowAt(pp, i), "label");
  if v.JStr? && |v.s| > 0 then v.s else "TX-" + IntText(i + 1)
}

function IsIntJ(v: J): bool
{
  if v.JNum? then v.e >= 0 || (v.e < 0 && v.m % Pow10(-v.e) == 0) else false
}

function IntValJ(v: J): int
{
  if v.JNum? then (if v.e >= 0 then v.m * Pow10(v.e) else v.m / Pow10(-v.e)) else 0
}

// Integer parse: a non-negative integer number, or a text of digits after trimming.
function ParseBig(v: J, fb: int): int
{
  if v.JNum? && v.m >= 0 && IsIntJ(v) then IntValJ(v)
  else if v.JStr? && |Trim(v.s)| > 0 && AllDigits(Trim(v.s)) then DecDigits(Trim(v.s))
  else fb
}

function GasOf(pp: J, i: int): int { ParseBig(Get(RowAt(pp, i), "gas_used"), Tip20Of(pp)) }
function CntOf(pp: J, i: int): int { ParseBig(Get(RowAt(pp, i), "count"), 1) }

function FeeVal(base: int, gas: int): int
{
  (base * gas + 999999999999) / 1000000000000
}

function MaxTxVal(lane: int, gas: int): int
{
  if gas > 0 then lane / gas else 0
}

function FeeOf(pp: J, i: int): int { FeeVal(BaseFeeOf(pp), GasOf(pp, i)) }
function TotalOf(pp: J, i: int): int { FeeOf(pp, i) * CntOf(pp, i) }
function MaxTxOf(pp: J, i: int): int { MaxTxVal(LaneOf(pp), GasOf(pp, i)) }

// ---------- block time and headroom ----------

function FracOf(m: int, p: int): Frac
{
  if p >= 0 then F(m * Pow10(p), 1) else F(m, Pow10(-p))
}

function BlockTimeOf(pp: J): OptF
{
  match Coerce(Get(pp, "block_time_seconds")) {
    case VFin(m, p) => if m > 0 then YesF(FracOf(m, p)) else NoF
    case _ => NoF
  }
}

function TpsOf(pp: J, i: int): OptF
{
  var bt := BlockTimeOf(pp);
  if bt.YesF? && GasOf(pp, i) > 0 then YesF(F(MaxTxOf(pp, i) * bt.f.d, bt.f.n)) else NoF
}

// ---------- outside condition ----------

function LeafOut(v: J): bool
{
  v.JNaN? || v.JInf? || (v.JNum? && v.m >= 0 && IsIntJ(v) && IntValJ(v) > LIMIT)
}

function RowsOut(pp: J, i: int, n: int): bool
  decreases n - i
{
  if i >= n then false
  else LeafOut(Get(RowAt(pp, i), "gas_used")) || LeafOut(Get(RowAt(pp, i), "count")) || RowsOut(pp, i + 1, n)
}

function BtOut(pp: J): bool
{
  var v := Get(pp, "block_time_seconds");
  v.JNaN? || v.JInf? || Coerce(v).VInf?
}

function IsOutside(pp: J): bool
{
  BtOut(pp) || RowsOut(pp, 0, RowN(pp))
}

// ---------- lines and totals ----------

function BuildLine(pp: J, i: int): Line
{
  Line(LabelOf(pp, i), GasOf(pp, i), CntOf(pp, i), FeeOf(pp, i), TotalOf(pp, i), MaxTxOf(pp, i), TpsOf(pp, i))
}

function LinesFrom(pp: J, i: int, n: int): seq<Line>
  decreases n - i
{
  if i >= n then [] else [BuildLine(pp, i)] + LinesFrom(pp, i + 1, n)
}

function LinesOf(pp: J): seq<Line> { LinesFrom(pp, 0, RowN(pp)) }

function SumGasFrom(pp: J, i: int, n: int): int
  decreases n - i
{
  if i >= n then 0 else GasOf(pp, i) * CntOf(pp, i) + SumGasFrom(pp, i + 1, n)
}

function TotalGasOf(pp: J): int { SumGasFrom(pp, 0, RowN(pp)) }

function SumFeeFrom(pp: J, i: int, n: int): int
  decreases n - i
{
  if i >= n then 0 else FeeOf(pp, i) * CntOf(pp, i) + SumFeeFrom(pp, i + 1, n)
}

function TotalFeeOf(pp: J): int { SumFeeFrom(pp, 0, RowN(pp)) }

// ---------- proofs ----------

lemma LinesFromNth(pp: J, i: int, n: int)
  requires 0 <= i <= n
  ensures |LinesFrom(pp, i, n)| == n - i
  ensures forall k :: 0 <= k < n - i ==> LinesFrom(pp, i, n)[k] == BuildLine(pp, i + k)
  decreases n - i
{
  if i < n {
    LinesFromNth(pp, i + 1, n);
    assert LinesFrom(pp, i, n) == [BuildLine(pp, i)] + LinesFrom(pp, i + 1, n);
    forall k | 0 <= k < n - i
      ensures LinesFrom(pp, i, n)[k] == BuildLine(pp, i + k)
    {
      if k == 0 {
        assert LinesFrom(pp, i, n)[0] == BuildLine(pp, i);
      } else {
        assert LinesFrom(pp, i, n)[k] == LinesFrom(pp, i + 1, n)[k - 1];
        assert LinesFrom(pp, i + 1, n)[k - 1] == BuildLine(pp, i + 1 + (k - 1));
      }
    }
  }
}

method TwinCompute(pp: J) returns (o: Out)
  // OUTSIDE
  ensures o.outside == IsOutside(pp)
  // protocol_version
  ensures !o.outside ==> o.version == "TIP-1010"
  // protocol_parameters_used.base_fee_attodollars_per_gas
  ensures !o.outside ==> o.baseFee == BaseFeeOf(pp)
  // protocol_parameters_used.block_gas_limit
  ensures !o.outside ==> o.blockGasLimit == BlockLimitOf(pp)
  // protocol_parameters_used.general_lane_gas_limit
  ensures !o.outside ==> o.generalLaneGasLimit == GeneralLaneOf(pp)
  // protocol_parameters_used.payment_lane_gas_limit
  ensures !o.outside ==> o.paymentLaneGasLimit == (if BlockLimitOf(pp) > GeneralLaneOf(pp) then BlockLimitOf(pp) - GeneralLaneOf(pp) else 0)
  // block_time_seconds
  ensures !o.outside ==> o.blockTime == BlockTimeOf(pp)
  // line_items length
  ensures !o.outside ==> |o.lines| == RowN(pp)
  // line_items label
  ensures !o.outside ==> (forall i :: 0 <= i < |o.lines| ==> o.lines[i].lbl == LabelOf(pp, i))
  // line_items gas_used
  ensures !o.outside ==> (forall i :: 0 <= i < |o.lines| ==> o.lines[i].gas == GasOf(pp, i))
  // line_items count
  ensures !o.outside ==> (forall i :: 0 <= i < |o.lines| ==> o.lines[i].count == CntOf(pp, i))
  // line_items fee_microusd_per_tx
  ensures !o.outside ==> (forall i :: 0 <= i < |o.lines| ==> o.lines[i].fee == (o.baseFee * o.lines[i].gas + 999999999999) / 1000000000000)
  // line_items total_fee_microusd
  ensures !o.outside ==> (forall i :: 0 <= i < |o.lines| ==> o.lines[i].total == o.lines[i].fee * o.lines[i].count)
  // line_items max_tx_per_block_payment_lane
  ensures !o.outside ==> (forall i :: 0 <= i < |o.lines| ==> o.lines[i].maxTx == (if o.lines[i].gas > 0 then o.paymentLaneGasLimit / o.lines[i].gas else 0))
  // line_items tps_headroom is null exactly when block time is null or gas used is not positive
  ensures !o.outside ==> (forall i :: 0 <= i < |o.lines| ==> o.lines[i].tps.NoF? == (o.blockTime.NoF? || o.lines[i].gas <= 0))
  // line_items tps_headroom value
  ensures !o.outside ==> (forall i :: 0 <= i < |o.lines| ==> (o.lines[i].tps.YesF? && o.blockTime.YesF? ==> o.lines[i].tps.f == F(o.lines[i].maxTx * o.blockTime.f.d, o.blockTime.f.n)))
  // summary.total_gas_used
  ensures !o.outside ==> o.totalGasUsed == TotalGasOf(pp)
  // summary.total_fee_microusd
  ensures !o.outside ==> o.totalFee == TotalFeeOf(pp)
  // summary.line_item_count
  ensures !o.outside ==> o.itemCount == |o.lines|
  // note
  ensures !o.outside ==> o.note == NoteText()
{
  var bt := BlockTimeOf(pp);
  var base := BaseFeeOf(pp);
  var blk := BlockLimitOf(pp);
  var gen := GeneralLaneOf(pp);
  var lane := if blk > gen then blk - gen else 0;
  o := Out(IsOutside(pp), VersionText(), base, blk, gen, lane, bt, LinesOf(pp), RowN(pp),
           TotalGasOf(pp), TotalFeeOf(pp), NoteText());
  LinesFromNth(pp, 0, RowN(pp));
  assert forall i :: 0 <= i < |o.lines| ==> o.lines[i] == BuildLine(pp, i);
}

method TwinComputeFull(pp: J) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: J) returns (o: Out)
{
  hide *;
  o := TwinCompute(pp);
  assert o.outside == IsOutside(pp);
  assert !o.outside ==> o.version == "TIP-1010";
  assert !o.outside ==> o.baseFee == BaseFeeOf(pp);
  assert !o.outside ==> o.blockGasLimit == BlockLimitOf(pp);
  assert !o.outside ==> o.generalLaneGasLimit == GeneralLaneOf(pp);
  assert !o.outside ==> o.paymentLaneGasLimit == (if BlockLimitOf(pp) > GeneralLaneOf(pp) then BlockLimitOf(pp) - GeneralLaneOf(pp) else 0);
  assert !o.outside ==> o.blockTime == BlockTimeOf(pp);
  assert !o.outside ==> |o.lines| == RowN(pp);
  assert !o.outside ==> (forall i :: 0 <= i < |o.lines| ==> o.lines[i].lbl == LabelOf(pp, i));
  assert !o.outside ==> (forall i :: 0 <= i < |o.lines| ==> o.lines[i].gas == GasOf(pp, i));
  assert !o.outside ==> (forall i :: 0 <= i < |o.lines| ==> o.lines[i].count == CntOf(pp, i));
  assert !o.outside ==> (forall i :: 0 <= i < |o.lines| ==> o.lines[i].fee == (o.baseFee * o.lines[i].gas + 999999999999) / 1000000000000);
  assert !o.outside ==> (forall i :: 0 <= i < |o.lines| ==> o.lines[i].total == o.lines[i].fee * o.lines[i].count);
  assert !o.outside ==> (forall i :: 0 <= i < |o.lines| ==> o.lines[i].maxTx == (if o.lines[i].gas > 0 then o.paymentLaneGasLimit / o.lines[i].gas else 0));
  assert !o.outside ==> (forall i :: 0 <= i < |o.lines| ==> o.lines[i].tps.NoF? == (o.blockTime.NoF? || o.lines[i].gas <= 0));
  assert !o.outside ==> (forall i :: 0 <= i < |o.lines| ==> (o.lines[i].tps.YesF? && o.blockTime.YesF? ==> o.lines[i].tps.f == F(o.lines[i].maxTx * o.blockTime.f.d, o.blockTime.f.n)));
  assert !o.outside ==> o.totalGasUsed == TotalGasOf(pp);
  assert !o.outside ==> o.totalFee == TotalFeeOf(pp);
  assert !o.outside ==> o.itemCount == |o.lines|;
  assert !o.outside ==> o.note == NoteText();
}

// ---------- example witnesses ----------

function ParamsJ(k: seq<char>, v: J): J
{
  JObj([("protocol_parameters", JObj([(k, JObj([("value", v)]))]))])
}

lemma WitnessPublishedExample()
  ensures FeeVal(20000000000, 50000) == 1000
  ensures FeeVal(20000000000, 200000) == 4000
  ensures FeeVal(20000000000, 50000) * 100 == 100000
  ensures FeeVal(20000000000, 200000) * 10 == 40000
  ensures (if 500000000 > 30000000 then 500000000 - 30000000 else 0) == 470000000
  ensures MaxTxVal(470000000, 50000) == 9400
  ensures MaxTxVal(470000000, 200000) == 2350
{
}

lemma WitnessDefaults()
  ensures ParamOf(JObj([]), K_BASE, DEF_BASE) == 20000000000
  ensures ParamOf(JObj([]), K_BLOCK, DEF_BLOCK) == 500000000
  ensures ParamOf(JObj([]), K_GENERAL, DEF_GENERAL) == 30000000
  ensures ParamOf(JObj([]), K_TIP20, DEF_TIP20) == 50000
  ensures ParamOf(ParamsJ(K_BASE, JStr("42")), K_BASE, DEF_BASE) == 42
  ensures ParamOf(ParamsJ(K_BASE, JStr(" 42 ")), K_BASE, DEF_BASE) == 20000000000
  ensures ParamOf(ParamsJ(K_BASE, JStr("")), K_BASE, DEF_BASE) == 20000000000
{
}

lemma WitnessArithmeticEdges()
  ensures FeeVal(20000000000, 0) == 0
  ensures FeeVal(0, 999) == 0
  ensures MaxTxVal(470000000, 0) == 0
{
  assert 20000000000 * 0 + 999999999999 == 999999999999;
  assert 0 * 999 + 999999999999 == 999999999999;
}

lemma WitnessCeilOneMicroUsd()
  ensures FeeVal(1, 1) == 1
{
  assert 1 * 1 + 999999999999 == 1000000000000;
}

lemma WitnessParsing()
  ensures ParseBig(JStr(" 42 "), 7) == 42
  ensures ParseBig(JNum(42, 0), 7) == 42
  ensures ParseBig(JNum(42, -1), 7) == 7
  ensures ParseBig(JBool(true), 7) == 7
  ensures LabelOf(JObj([]), 0) == "TX-1"
  ensures LabelOf(JObj([("payment_mix", JArr([JObj([("label", JStr("a"))])]))]), 0) == "a"
{
}

lemma WitnessBlockTime()
  ensures BlockTimeOf(JObj([("block_time_seconds", JNum(2, 0))])) == YesF(F(2, 1))
  ensures BlockTimeOf(JObj([("block_time_seconds", JNum(0, 0))])) == NoF
  ensures BlockTimeOf(JObj([("block_time_seconds", JStr("1.5"))])) == YesF(F(15, 10))
  ensures BlockTimeOf(JObj([("block_time_seconds", JStr("0x10"))])) == YesF(F(16, 1))
  ensures BlockTimeOf(JObj([])) == NoF
  ensures BlockTimeOf(JObj([("block_time_seconds", JStr("1e-325"))])) == NoF
  ensures BlockTimeOf(JObj([("block_time_seconds", JStr(" 2 "))])) == YesF(F(2, 1))
{
}

lemma WitnessTpsRatio()
  ensures TpsOf(JObj([("block_time_seconds", JStr("1.5")), ("payment_mix", JArr([JObj([("gas_used", JNum(50000, 0))])]))]), 0) == YesF(F(94000, 15))
{
  var pp := JObj([("block_time_seconds", JStr("1.5")), ("payment_mix", JArr([JObj([("gas_used", JNum(50000, 0))])]))]);
  assert RowN(pp) == 1;
  assert BlockTimeOf(pp) == YesF(F(15, 10));
  assert GasOf(pp, 0) == 50000;
  assert LaneOf(pp) == 470000000;
  assert MaxTxOf(pp, 0) == 9400;
  assert TpsOf(pp, 0) == YesF(F(94000, 15));
}
