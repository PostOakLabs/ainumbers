// Tempo fee-sponsorship and gas-AMM economics model (exact rational arithmetic).
// Each number is the value Number() gives for the field, read as the decimal that String() prints.
// Infinity, and any input or result beyond 9007199254740991, is Outside.

type PosInt = x: int | x > 0 witness 1
datatype Rat = Rat(num: int, den: PosInt)
datatype OptInt = NoInt | SomeInt(n: int)

datatype RawNum = RawUndef | RawNull | RawFalsyNaN | RawBadTruthy | RawVal(r: Rat) | RawInf
datatype RawRail = RailUndef | RailStr(s: string) | RailNonStr
datatype Pair = Pair(key: string, val: RawNum)
datatype RawMap = MapUndef | MapNull | MapObj(entries: seq<Pair>) | MapOther

datatype Input = Input(
  monthly_volume: RawNum,
  fee_mix: RawMap,
  amm_slippage: RawMap,
  server_paid_pct: RawNum,
  baseline_rail: RawRail,
  tx_amount_usd: RawNum,
  impl_months: RawNum
)

datatype Output = Output(
  blended_gas_cost: Rat,
  amm_slippage_bps: Rat,
  server_paid_pct: Rat,
  effective_cost: Rat,
  baseline_fee: Rat,
  per_tx_saving: Rat,
  annual_saving: Rat,
  sponsorship_breakeven_tx: OptInt,
  cfo_memo: string
)

datatype Result = Outside | Computed(o: Output)

const TEMPO_BASE_USD: Rat := Rat(3, 10000)
const IMPL_COST_PER_MONTH: int := 15000
const DEFAULT_MONTHLY_VOLUME: Rat := Rat(100000, 1)
const DEFAULT_TX_AMOUNT_USD: Rat := Rat(1000, 1)
const DEFAULT_IMPL_MONTHS: Rat := Rat(3, 1)
const DEFAULT_RAIL: string := "swift"
const SCALE_2: PosInt := 100
const SCALE_4: PosInt := 10000
const SCALE_6: PosInt := 1000000
const SCALE_8: PosInt := 100000000
const NOTE_TEXT: string := "NOTE: Tempo has no native gas token and uses an enshrined protocol AMM — not ERC-4337/Paymaster (art-46)."

const JS_PROTO_KEYS: set<string> := {
  "constructor",
  "__defineGetter__",
  "__defineSetter__",
  "hasOwnProperty",
  "__lookupGetter__",
  "__lookupSetter__",
  "isPrototypeOf",
  "propertyIsEnumerable",
  "toString",
  "valueOf",
  "__proto__",
  "toLocaleString"
}

const MAX_WHOLE: int := 9007199254740991

predicate BeyondRat(r: Rat) { r.num > MAX_WHOLE * r.den || r.num < -MAX_WHOLE * r.den }

predicate BeyondRaw(x: RawNum) { x.RawInf? || (x.RawVal? && BeyondRat(x.r)) }

predicate BeyondMap(m: RawMap) { m.MapObj? && exists i | 0 <= i < |m.entries| :: BeyondRaw(m.entries[i].val) }

predicate HasKey(s: seq<Pair>, k: string) { exists i | 0 <= i < |s| :: s[i].key == k }

// A fee token named like a built-in object member, with no slippage entry of its own.
predicate InheritedSlip(mix: seq<Pair>, slip: seq<Pair>) { exists i | 0 <= i < |mix| :: mix[i].key in JS_PROTO_KEYS && !HasKey(slip, mix[i].key) }

// The input values that the model does not cover, besides the shapes above.
predicate BeyondInput(inp: Input)
{
  BeyondRaw(inp.monthly_volume) || BeyondRaw(inp.server_paid_pct) || BeyondRaw(inp.tx_amount_usd) || BeyondRaw(inp.impl_months) ||
  BeyondMap(inp.fee_mix) || BeyondMap(inp.amm_slippage) ||
  InheritedSlip(DecMix(inp.fee_mix), DecSlip(inp.amm_slippage)) ||
  (inp.baseline_rail.RailStr? && exists i | 0 <= i < |inp.baseline_rail.s| :: inp.baseline_rail.s[i] as int > 127) ||
  // A volume this close to zero is printed in exponent form.
  (var v := DecOrZero(inp.monthly_volume, DEFAULT_MONTHLY_VOLUME); v.num != 0 && -(v.den as int) < v.num * 1000000 < v.den)
}

// A result field beyond the bound.
predicate BeyondResult(inp: Input)
{
  var ws := WeightedSlippage(DecMix(inp.fee_mix), DecSlip(inp.amm_slippage));
  var srv := DecOrZero(inp.server_paid_pct, Rat(0, 1));
  var rail := DecRail(inp.baseline_rail);
  var bgc := RoundHalfAway(RatMul(TEMPO_BASE_USD, RatAdd(Rat(1, 1), RatDiv(ws, Rat(10000, 1)))), SCALE_8);
  var sub := RoundHalfAway(RatMul(srv, bgc), SCALE_8);
  var eff := RoundHalfAway(RatMul(RatSub(Rat(1, 1), srv), bgc), SCALE_8);
  var bf := RoundHalfAway(RatAdd(RailFixed(rail), RatMul(DecOrZero(inp.tx_amount_usd, DEFAULT_TX_AMOUNT_USD), RailPct(rail))), SCALE_6);
  var save := RoundHalfAway(RatSub(bf, eff), SCALE_6);
  var annual := RoundHalfAway(RatMul(RatMul(save, DecOrZero(inp.monthly_volume, DEFAULT_MONTHLY_VOLUME)), Rat(12, 1)), SCALE_2);
  BeyondRat(RoundHalfAway(ws, SCALE_4)) || BeyondRat(bgc) || BeyondRat(eff) || BeyondRat(bf) || BeyondRat(save) || BeyondRat(annual) ||
  (srv.num > 0 && sub.num > 0 && MathRoundInt(RatDiv(RatMul(DecImplMonths(inp.impl_months), Rat(IMPL_COST_PER_MONTH, 1)), sub)) > MAX_WHOLE)
}

function RatAdd(a: Rat, b: Rat): Rat { Rat(a.num * b.den + b.num * a.den, a.den * b.den) }
function RatSub(a: Rat, b: Rat): Rat { Rat(a.num * b.den - b.num * a.den, a.den * b.den) }
function RatMul(a: Rat, b: Rat): Rat { Rat(a.num * b.num, a.den * b.den) }

function RatDiv(a: Rat, b: Rat): Rat
  requires b.num > 0
{
  Rat(a.num * b.den, a.den * b.num)
}

function {:opaque} RoundHalfAway(r: Rat, scale: PosInt): Rat
{
  if r.num >= 0 then
    Rat((2 * r.num * scale + r.den) / (2 * r.den), scale)
  else
    var pos := -r.num;
    Rat(-((2 * pos * scale + r.den) / (2 * r.den)), scale)
}

function {:opaque} MathRoundInt(r: Rat): int
{
  (2 * r.num + r.den) / (2 * r.den)
}

function DecOrZero(x: RawNum, def: Rat): Rat
{
  match x
  case RawUndef => def
  case RawNull => Rat(0, 1)
  case RawFalsyNaN => Rat(0, 1)
  case RawBadTruthy => Rat(0, 1)
  case RawVal(r) => r
  case RawInf => def
}

function DecImplMonths(x: RawNum): Rat
{
  match x
  case RawUndef => DEFAULT_IMPL_MONTHS
  case RawNull => DEFAULT_IMPL_MONTHS
  case RawFalsyNaN => DEFAULT_IMPL_MONTHS
  case RawBadTruthy => DEFAULT_IMPL_MONTHS
  case RawVal(r) => if r.num != 0 then r else DEFAULT_IMPL_MONTHS
  case RawInf => DEFAULT_IMPL_MONTHS
}

function DecMix(m: RawMap): seq<Pair>
{
  match m
  case MapUndef => [Pair("USDC", RawVal(Rat(1, 1)))]
  case MapNull => []
  case MapObj(entries) => entries
  case MapOther => []
}

function DecSlip(m: RawMap): seq<Pair>
{
  match m
  case MapUndef => [Pair("USDC", RawVal(Rat(0, 1)))]
  case MapNull => []
  case MapObj(entries) => entries
  case MapOther => []
}

function DecRail(x: RawRail): string
{
  match x
  case RailUndef => DEFAULT_RAIL
  case RailStr(s) => s
  case RailNonStr => DEFAULT_RAIL
}

predicate LookupSlipBad(s: seq<Pair>, k: string)
  decreases |s|
{
  if |s| == 0 then false
  else if s[0].key == k then s[0].val.RawBadTruthy?
  else LookupSlipBad(s[1..], k)
}

predicate HasBadSlipEntry(mix: seq<Pair>, slip: seq<Pair>)
  decreases |mix|
{
  if |mix| == 0 then false
  else mix[0].val.RawBadTruthy? || LookupSlipBad(slip, mix[0].key) || HasBadSlipEntry(mix[1..], slip)
}

predicate IsOutsideInput(inp: Input)
{
  inp.fee_mix.MapNull? ||
  inp.fee_mix.MapOther? ||
  inp.amm_slippage.MapOther? ||
  (inp.amm_slippage.MapNull? && |DecMix(inp.fee_mix)| > 0) ||
  inp.baseline_rail.RailNonStr? ||
  (inp.baseline_rail.RailStr? && inp.baseline_rail.s in JS_PROTO_KEYS) ||
  HasBadSlipEntry(DecMix(inp.fee_mix), DecSlip(inp.amm_slippage))
}

function LookupSlip(s: seq<Pair>, k: string): Rat
  decreases |s|
{
  if |s| == 0 then Rat(0, 1)
  else if s[0].key == k then DecOrZero(s[0].val, Rat(0, 1))
  else LookupSlip(s[1..], k)
}

function {:opaque} WeightedSlippage(mix: seq<Pair>, slip: seq<Pair>): Rat
  decreases |mix|
{
  if |mix| == 0 then Rat(0, 1)
  else
    var w := DecOrZero(mix[0].val, Rat(0, 1));
    var sl := LookupSlip(slip, mix[0].key);
    RatAdd(RatMul(w, sl), WeightedSlippage(mix[1..], slip))
}

function RailFixed(name: string): Rat
{
  if name == "swift" then Rat(18, 1)
  else if name == "card" then Rat(10, 100)
  else if name == "ach" then Rat(26, 100)
  else Rat(18, 1)
}

function RailPct(name: string): Rat
{
  if name == "swift" then Rat(1, 1000)
  else if name == "card" then Rat(15, 1000)
  else if name == "ach" then Rat(0, 1)
  else Rat(1, 1000)
}

function DigitChar(d: nat): char
  requires d < 10
{
  match d {
    case 0 => '0' case 1 => '1' case 2 => '2' case 3 => '3' case 4 => '4'
    case 5 => '5' case 6 => '6' case 7 => '7' case 8 => '8' case _ => '9'
  }
}

function NatStr(n: nat): string
  decreases n
{
  if n < 10 then [DigitChar(n)] else NatStr(n / 10) + [DigitChar(n % 10)]
}

function PadLeft(s: string, k: nat): string
{
  if |s| >= k then s else seq(k - |s|, _ => '0') + s
}

function TrimZeros(s: string): string
  decreases |s|
{
  if |s| > 0 && s[|s| - 1] == '0' then TrimZeros(s[..|s| - 1]) else s
}

function Group3(s: string): string
  decreases |s|
{
  if |s| <= 3 then s else Group3(s[..|s| - 3]) + "," + s[|s| - 3..]
}

function FixedStr(r: Rat, k: nat, scale: PosInt): string
{
  var neg := r.num < 0;
  var pos: nat := if neg then -r.num else r.num;
  var m: nat := (2 * pos * scale + r.den) / (2 * r.den);
  var ip: nat := m / scale;
  var fp: nat := m % scale;
  var sign := if neg then "-" else "";
  if k == 0 then sign + NatStr(ip)
  else sign + NatStr(ip) + "." + PadLeft(NatStr(fp), k)
}

function FmtUS(r: Rat): string
{
  var neg := r.num < 0;
  var pos: nat := if neg then -r.num else r.num;
  var m: nat := (2 * pos * 1000 + r.den) / (2 * r.den);
  var ip: nat := m / 1000;
  var fp: nat := m % 1000;
  var fr := TrimZeros(PadLeft(NatStr(fp), 3));
  (if neg then "-" else "") + Group3(NatStr(ip)) + (if |fr| == 0 then "" else "." + fr)
}

function UpChar(c: char): char
{
  if 'a' <= c <= 'z' then ((c as int) - 32) as char else c
}

function Upper(s: string): string
  decreases |s|
{
  if |s| == 0 then "" else [UpChar(s[0])] + Upper(s[1..])
}

function {:opaque} MemoOf(eff: Rat, srv: Rat, save: Rat, bf: Rat, annual: Rat, vol: Rat, rail: string): string
{
  "Tempo effective gas $" + FixedStr(eff, 6, SCALE_6) + "/tx (" + FixedStr(RatMul(srv, Rat(100, 1)), 0, 1)
  + "% server-paid via enshrined AMM). Saves $" + FixedStr(save, 4, SCALE_4)
  + "/tx vs " + Upper(rail) + " ($" + FixedStr(bf, 4, SCALE_4) + "/tx). Annual saving: $"
  + FixedStr(RatDiv(annual, Rat(1000000, 1)), 2, SCALE_2) + "M on " + FmtUS(vol) + " tx/mo. " + NOTE_TEXT
}

method TwinCompute(inp: Input) returns (res: Result)
  ensures res.Outside? <==> (IsOutsideInput(inp) || BeyondInput(inp) || BeyondResult(inp))
  ensures res.Computed? ==> res.o.amm_slippage_bps == RoundHalfAway(WeightedSlippage(DecMix(inp.fee_mix), DecSlip(inp.amm_slippage)), SCALE_4)
  ensures res.Computed? ==> res.o.blended_gas_cost == RoundHalfAway(RatMul(TEMPO_BASE_USD, RatAdd(Rat(1, 1), RatDiv(WeightedSlippage(DecMix(inp.fee_mix), DecSlip(inp.amm_slippage)), Rat(10000, 1)))), SCALE_8)
  ensures res.Computed? ==> res.o.server_paid_pct == DecOrZero(inp.server_paid_pct, Rat(0, 1))
  ensures res.Computed? ==> res.o.effective_cost == RoundHalfAway(RatMul(RatSub(Rat(1, 1), res.o.server_paid_pct), res.o.blended_gas_cost), SCALE_8)
  ensures res.Computed? ==> res.o.baseline_fee == RoundHalfAway(RatAdd(RailFixed(DecRail(inp.baseline_rail)), RatMul(DecOrZero(inp.tx_amount_usd, DEFAULT_TX_AMOUNT_USD), RailPct(DecRail(inp.baseline_rail)))), SCALE_6)
  ensures res.Computed? ==> res.o.per_tx_saving == RoundHalfAway(RatSub(res.o.baseline_fee, res.o.effective_cost), SCALE_6)
  ensures res.Computed? ==> res.o.annual_saving == RoundHalfAway(RatMul(RatMul(res.o.per_tx_saving, DecOrZero(inp.monthly_volume, DEFAULT_MONTHLY_VOLUME)), Rat(12, 1)), SCALE_2)
  ensures res.Computed? ==> res.o.sponsorship_breakeven_tx == (var sub := RoundHalfAway(RatMul(res.o.server_paid_pct, res.o.blended_gas_cost), SCALE_8); if res.o.server_paid_pct.num > 0 && sub.num > 0 then SomeInt(MathRoundInt(RatDiv(RatMul(DecImplMonths(inp.impl_months), Rat(IMPL_COST_PER_MONTH, 1)), sub))) else NoInt)
  ensures res.Computed? ==> res.o.cfo_memo == MemoOf(res.o.effective_cost, res.o.server_paid_pct, res.o.per_tx_saving, res.o.baseline_fee, res.o.annual_saving, DecOrZero(inp.monthly_volume, DEFAULT_MONTHLY_VOLUME), DecRail(inp.baseline_rail))
{
  if IsOutsideInput(inp) || BeyondInput(inp) || BeyondResult(inp) {
    res := Outside;
    return;
  }

  var vol := DecOrZero(inp.monthly_volume, DEFAULT_MONTHLY_VOLUME);
  var mix := DecMix(inp.fee_mix);
  var slip := DecSlip(inp.amm_slippage);
  var srv := DecOrZero(inp.server_paid_pct, Rat(0, 1));
  var rail := DecRail(inp.baseline_rail);
  var txAmt := DecOrZero(inp.tx_amount_usd, DEFAULT_TX_AMOUNT_USD);
  var implMo := DecImplMonths(inp.impl_months);

  var ws := WeightedSlippage(mix, slip);
  var bps := RoundHalfAway(ws, SCALE_4);
  var bgc := RoundHalfAway(RatMul(TEMPO_BASE_USD, RatAdd(Rat(1, 1), RatDiv(ws, Rat(10000, 1)))), SCALE_8);
  var sub := RoundHalfAway(RatMul(srv, bgc), SCALE_8);
  var eff := RoundHalfAway(RatMul(RatSub(Rat(1, 1), srv), bgc), SCALE_8);
  var bf := RoundHalfAway(RatAdd(RailFixed(rail), RatMul(txAmt, RailPct(rail))), SCALE_6);
  var save := RoundHalfAway(RatSub(bf, eff), SCALE_6);
  var annual := RoundHalfAway(RatMul(RatMul(save, vol), Rat(12, 1)), SCALE_2);
  var be := if srv.num > 0 && sub.num > 0 then SomeInt(MathRoundInt(RatDiv(RatMul(implMo, Rat(IMPL_COST_PER_MONTH, 1)), sub))) else NoInt;
  var memo := MemoOf(eff, srv, save, bf, annual, vol, rail);

  res := Computed(Output(bgc, bps, srv, eff, bf, save, annual, be, memo));
}

method TwinComputeFull(inp: Input) returns (res: Result)
{
  res := TwinCompute(inp);
}

method AssertSpec(inp: Input) returns (res: Result)
{
  res := TwinCompute(inp);
  assert res.Outside? <==> (IsOutsideInput(inp) || BeyondInput(inp) || BeyondResult(inp));
  if res.Computed? {
    var o := res.o;
    var vol := DecOrZero(inp.monthly_volume, DEFAULT_MONTHLY_VOLUME);
    var mix := DecMix(inp.fee_mix);
    var slip := DecSlip(inp.amm_slippage);
    var srv := DecOrZero(inp.server_paid_pct, Rat(0, 1));
    var rail := DecRail(inp.baseline_rail);
    var txAmt := DecOrZero(inp.tx_amount_usd, DEFAULT_TX_AMOUNT_USD);
    var implMo := DecImplMonths(inp.impl_months);
    var ws := WeightedSlippage(mix, slip);
    var sub := RoundHalfAway(RatMul(srv, o.blended_gas_cost), SCALE_8);
    assert o.amm_slippage_bps == RoundHalfAway(ws, SCALE_4);
    assert o.blended_gas_cost == RoundHalfAway(RatMul(TEMPO_BASE_USD, RatAdd(Rat(1, 1), RatDiv(ws, Rat(10000, 1)))), SCALE_8);
    assert o.server_paid_pct == srv;
    assert o.effective_cost == RoundHalfAway(RatMul(RatSub(Rat(1, 1), srv), o.blended_gas_cost), SCALE_8);
    assert o.baseline_fee == RoundHalfAway(RatAdd(RailFixed(rail), RatMul(txAmt, RailPct(rail))), SCALE_6);
    assert o.per_tx_saving == RoundHalfAway(RatSub(o.baseline_fee, o.effective_cost), SCALE_6);
    assert o.annual_saving == RoundHalfAway(RatMul(RatMul(o.per_tx_saving, vol), Rat(12, 1)), SCALE_2);
    assert o.sponsorship_breakeven_tx == (if srv.num > 0 && sub.num > 0 then SomeInt(MathRoundInt(RatDiv(RatMul(implMo, Rat(IMPL_COST_PER_MONTH, 1)), sub))) else NoInt);
    assert o.cfo_memo == MemoOf(o.effective_cost, o.server_paid_pct, o.per_tx_saving, o.baseline_fee, o.annual_saving, vol, rail);
  }
}

lemma WitnessConstantsAndRails()
  ensures TEMPO_BASE_USD == Rat(3, 10000) && IMPL_COST_PER_MONTH == 15000
  ensures DEFAULT_MONTHLY_VOLUME == Rat(100000, 1) && DEFAULT_TX_AMOUNT_USD == Rat(1000, 1) && DEFAULT_IMPL_MONTHS == Rat(3, 1) && DEFAULT_RAIL == "swift"
  ensures SCALE_2 == 100 && SCALE_4 == 10000 && SCALE_6 == 1000000 && SCALE_8 == 100000000
  ensures NOTE_TEXT == "NOTE: Tempo has no native gas token and uses an enshrined protocol AMM — not ERC-4337/Paymaster (art-46)."
  ensures RailFixed("swift") == Rat(18, 1) && RailPct("swift") == Rat(1, 1000)
  ensures RailFixed("card") == Rat(10, 100) && RailPct("card") == Rat(15, 1000)
  ensures RailFixed("ach") == Rat(26, 100) && RailPct("ach") == Rat(0, 1)
  ensures RailFixed("other") == Rat(18, 1) && RailPct("other") == Rat(1, 1000)
  ensures DecImplMonths(RawUndef) == Rat(3, 1) && DecImplMonths(RawNull) == Rat(3, 1) && DecImplMonths(RawVal(Rat(0, 1))) == Rat(3, 1) && DecImplMonths(RawVal(Rat(6, 1))) == Rat(6, 1)
  ensures HasBadSlipEntry([Pair("USDC", RawBadTruthy)], [Pair("USDC", RawVal(Rat(0, 1)))])
  ensures HasBadSlipEntry([Pair("USDC", RawVal(Rat(0, 1)))], [Pair("USDC", RawBadTruthy)])
  ensures !HasBadSlipEntry([Pair("USDC", RawVal(Rat(1, 1)))], [Pair("USDC", RawVal(Rat(0, 1)))])
  ensures IsOutsideInput(Input(RawUndef, MapObj([Pair("USDC", RawBadTruthy)]), MapUndef, RawUndef, RailUndef, RawUndef, RawUndef))
  ensures IsOutsideInput(Input(RawUndef, MapNull, MapUndef, RawUndef, RailUndef, RawUndef, RawUndef))
  ensures IsOutsideInput(Input(RawUndef, MapOther, MapUndef, RawUndef, RailUndef, RawUndef, RawUndef))
  ensures IsOutsideInput(Input(RawUndef, MapUndef, MapOther, RawUndef, RailUndef, RawUndef, RawUndef))
  ensures IsOutsideInput(Input(RawUndef, MapUndef, MapNull, RawUndef, RailUndef, RawUndef, RawUndef))
  ensures !IsOutsideInput(Input(RawUndef, MapObj([]), MapNull, RawUndef, RailUndef, RawUndef, RawUndef))
  ensures IsOutsideInput(Input(RawUndef, MapUndef, MapUndef, RawUndef, RailNonStr, RawUndef, RawUndef))
  ensures !IsOutsideInput(Input(RawUndef, MapUndef, MapUndef, RawUndef, RailUndef, RawUndef, RawUndef))
{}

lemma WitnessRoundingAndFormatting()
  ensures RoundHalfAway(Rat(5, 1000), SCALE_2) == Rat(1, 100)
  ensures RoundHalfAway(Rat(-5, 1000), SCALE_2) == Rat(-1, 100)
  ensures MathRoundInt(Rat(5, 2)) == 3 && MathRoundInt(Rat(3, 2)) == 2
  ensures Upper("swift") == "SWIFT"
  ensures FmtUS(Rat(100000, 1)) == "100,000"
  ensures FixedStr(Rat(19, 1), 4, SCALE_4) == "19.0000"
{
  reveal RoundHalfAway();
  reveal MathRoundInt();
  assert UpChar('s') == 'S' && UpChar('w') == 'W' && UpChar('i') == 'I' && UpChar('f') == 'F' && UpChar('t') == 'T';
  assert NatStr(100000) == "100000";
  assert Group3("100000") == "100,000";
  assert PadLeft("0", 3) == "000";
  assert "000"[..2] == "00" && "00"[..1] == "0" && "0"[..0] == "";
  assert TrimZeros("0") == "" && TrimZeros("00") == "" && TrimZeros("000") == "";
  assert NatStr(19) == "19";
  assert PadLeft("0", 4) == "0000";
}
