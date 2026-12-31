datatype Val = VNum(r: real, txt: string) | VNaN | VInf | VNegInf | VMissing | VNull | VStr(s: string) | VOther
datatype ProfileIn = NoProfile | SomeProfile(xs: seq<Val>)
datatype VolsIn = NoVols | SomeVols(xs: seq<Val>)
datatype Inputs = Inputs(
  side: Val,
  orderShares: Val,
  meth: Val,
  arrival: Val,
  avgFill: Val,
  profile: ProfileIn,
  bucketCount: Val,
  remainderRule: Val,
  rate: Val,
  marketVols: VolsIn
)
datatype OptInts = OINone | OISome(xs: seq<int>)
datatype OptReal = ORNone | ORSome(r: real)
datatype Result = Result(
  slices: OptInts,
  shortfallBps: OptReal,
  shortfallCost: OptReal,
  trace: string,
  domainErrors: seq<string>
)
function IsWs(c: char): bool { c == ' ' || c == '\t' || c == '\n' || c == '\r' }
function TrimR(s: string): string decreases |s| { if |s| == 0 || !IsWs(s[|s| - 1]) then s else TrimR(s[..|s| - 1]) }
function Trim(s: string): string decreases |s| { if |s| == 0 || !IsWs(s[0]) then TrimR(s) else Trim(s[1..]) }
function LowerStr(s: string): string decreases |s| {
  if |s| == 0 then ""
  else
    var c := s[0];
    var l := if 'A' <= c <= 'Z' then (c as int + 32) as char else c;
    [l] + LowerStr(s[1..])
}
function SideCode(t: string): int { if t == "buy" then 1 else if t == "sell" then 2 else 0 }
function SideKind(inp: Inputs): int {
  if inp.side.VStr? then SideCode(LowerStr(Trim(inp.side.s))) else 0
}
function OrderOk(inp: Inputs): bool {
  inp.orderShares.VNum? && inp.orderShares.r.Floor as real == inp.orderShares.r && inp.orderShares.r >= 1.0 && inp.orderShares.r <= 9007199254740991.0
}
function OrderInt(inp: Inputs): int { if OrderOk(inp) then inp.orderShares.r.Floor else 0 }
function OrdR(inp: Inputs): real { if OrderOk(inp) then inp.orderShares.r else 0.0 }
function MethodKind(inp: Inputs): int {
  if inp.meth.VStr? then var t := LowerStr(Trim(inp.meth.s)); if t == "vwap" then 1 else if t == "twap" then 2 else if t == "pov" then 3 else 0 else 0
}
function RuleKind(inp: Inputs): int {
  if inp.remainderRule.VStr? then var t := LowerStr(Trim(inp.remainderRule.s)); if t == "front" then 1 else if t == "back" then 2 else 0 else 0
}
function PosNum(v: Val): bool { v.VNum? && v.r > 0.0 }
function Abs(x: real): real { if x < 0.0 then -x else x }
function ProfileVals(inp: Inputs): seq<Val> { if inp.profile.SomeProfile? then inp.profile.xs else [] }
function PctOkVal(v: Val): bool { v.VNum? && v.r >= 0.0 && v.r <= 100.0 }
function AllPctOk(xs: seq<Val>): bool decreases |xs| { if |xs| == 0 then true else PctOkVal(xs[0]) && AllPctOk(xs[1..]) }
function ProfileShapeOk(inp: Inputs): bool {
  inp.profile.SomeProfile? && |ProfileVals(inp)| > 0 && |ProfileVals(inp)| <= 512 && AllPctOk(ProfileVals(inp))
}
function PctVal(v: Val): real { if v.VNum? then v.r else 0.0 }
function SumPctRec(xs: seq<Val>): real decreases |xs| { if |xs| == 0 then 0.0 else PctVal(xs[0]) + SumPctRec(xs[1..]) }
function SumPct(inp: Inputs): real { SumPctRec(ProfileVals(inp)) }
function ProfileSumOk(inp: Inputs): bool { Abs(SumPct(inp) - 100.0) <= 0.000000001 }
function BcOk(inp: Inputs): bool {
  inp.bucketCount.VNum? && inp.bucketCount.r.Floor as real == inp.bucketCount.r && inp.bucketCount.r >= 1.0 && inp.bucketCount.r <= 512.0
}
function BcInt(inp: Inputs): int { if BcOk(inp) then inp.bucketCount.r.Floor else 1 }
function TwapRem(inp: Inputs): int {
  if BcOk(inp) && OrderOk(inp) then OrderInt(inp) - (OrderInt(inp) / BcInt(inp)) * BcInt(inp) else 0
}
function RateOk(inp: Inputs): bool { inp.rate.VNum? && inp.rate.r > 0.0 && inp.rate.r <= 100.0 }
function RateVal(inp: Inputs): real { if inp.rate.VNum? then inp.rate.r else 0.0 }
function VolVals(inp: Inputs): seq<Val> { if inp.marketVols.SomeVols? then inp.marketVols.xs else [] }
function VolOkVal(v: Val): bool { v.VNum? && v.r >= 0.0 }
function AllVolOk(xs: seq<Val>): bool decreases |xs| { if |xs| == 0 then true else VolOkVal(xs[0]) && AllVolOk(xs[1..]) }
function VolShapeOk(inp: Inputs): bool {
  inp.marketVols.SomeVols? && |VolVals(inp)| > 0 && |VolVals(inp)| <= 512 && AllVolOk(VolVals(inp))
}
function VolVal(v: Val): real { if v.VNum? then v.r else 0.0 }
function BaseErrs(inp: Inputs): seq<string> {
  (if SideKind(inp) == 0 then ["INVALID_SIDE"] else [])
  + (if OrderOk(inp) then [] else ["INVALID_ORDER_SHARES"])
  + (if MethodKind(inp) == 0 then ["INVALID_METHOD"] else [])
  + (if PosNum(inp.arrival) then [] else ["INVALID_ARRIVAL_PRICE"])
  + (if PosNum(inp.avgFill) then [] else ["INVALID_AVG_FILL_PRICE"])
}
function MethodErrs(inp: Inputs): seq<string> {
  var mk := MethodKind(inp);
  if mk == 1 then
    if !ProfileShapeOk(inp) then ["INVALID_VOLUME_PROFILE"]
    else if !ProfileSumOk(inp) then ["PROFILE_SUM_NOT_100"]
    else []
  else if mk == 2 then
    if !BcOk(inp) then ["INVALID_BUCKET_COUNT"]
    else if TwapRem(inp) > 0 && RuleKind(inp) == 0 then ["INVALID_REMAINDER_RULE"]
    else []
  else if mk == 3 then
    if !RateOk(inp) then ["INVALID_PARTICIPATION_RATE"]
    else if !VolShapeOk(inp) then ["INVALID_MARKET_VOLUMES"]
    else []
  else []
}
function AllErrs(inp: Inputs): seq<string> {
  var b := BaseErrs(inp);
  if |b| == 0 then MethodErrs(inp) else b
}
function Ok(inp: Inputs): bool { |AllErrs(inp)| == 0 }
function Phrase(code: string): string {
  if code == "INVALID_SIDE" then "side must be \"buy\" or \"sell\""
  else if code == "INVALID_ORDER_SHARES" then "order_shares must be a positive whole number of shares"
  else if code == "INVALID_METHOD" then "method must be one of vwap, twap, pov"
  else if code == "INVALID_VOLUME_PROFILE" then "volume_profile_pct must be a non-empty array of percentages (each a number 0..100), at most 512 buckets (vwap)"
  else if code == "PROFILE_SUM_NOT_100" then "volume_profile_pct must sum to exactly 100 (vwap requires a complete profile)"
  else if code == "INVALID_BUCKET_COUNT" then "bucket_count must be a whole number between 1 and 512 (twap)"
  else if code == "INVALID_REMAINDER_RULE" then "remainder_rule must be \"front\" or \"back\" when the order does not divide evenly across buckets (twap)"
  else if code == "INVALID_PARTICIPATION_RATE" then "participation_rate_pct must be a number greater than 0 and at most 100 (pov)"
  else if code == "INVALID_MARKET_VOLUMES" then "market_volumes must be a non-empty array of declared per-bucket volumes (numbers >= 0), at most 512 buckets (pov)"
  else if code == "INVALID_ARRIVAL_PRICE" then "arrival_price must be a positive number"
  else if code == "INVALID_AVG_FILL_PRICE" then "avg_fill_price must be a positive number"
  else ""
}
function AppendPhrase(acc: string, cond: bool, code: string): string {
  if !cond then acc else if |acc| == 0 then Phrase(code) else acc + "; " + Phrase(code)
}
function Reasons(inp: Inputs): string {
  var s := AppendPhrase("", SideKind(inp) == 0, "INVALID_SIDE");
  var s1 := AppendPhrase(s, !OrderOk(inp), "INVALID_ORDER_SHARES");
  var s2 := AppendPhrase(s1, MethodKind(inp) == 0, "INVALID_METHOD");
  var s3 := AppendPhrase(s2, !PosNum(inp.arrival), "INVALID_ARRIVAL_PRICE");
  var s4 := AppendPhrase(s3, !PosNum(inp.avgFill), "INVALID_AVG_FILL_PRICE");
  var mk := MethodKind(inp);
  if |BaseErrs(inp)| > 0 then s4
  else if mk == 1 then
    (if !ProfileShapeOk(inp) then AppendPhrase(s4, true, "INVALID_VOLUME_PROFILE")
     else AppendPhrase(s4, !ProfileSumOk(inp), "PROFILE_SUM_NOT_100"))
  else if mk == 2 then
    (if !BcOk(inp) then AppendPhrase(s4, true, "INVALID_BUCKET_COUNT")
     else AppendPhrase(s4, TwapRem(inp) > 0 && RuleKind(inp) == 0, "INVALID_REMAINDER_RULE"))
  else if mk == 3 then
    (if !RateOk(inp) then AppendPhrase(s4, true, "INVALID_PARTICIPATION_RATE")
     else AppendPhrase(s4, !VolShapeOk(inp), "INVALID_MARKET_VOLUMES"))
  else ""
}
function DigitStr(d: int): string {
  if d == 0 then "0" else if d == 1 then "1" else if d == 2 then "2"
  else if d == 3 then "3" else if d == 4 then "4" else if d == 5 then "5"
  else if d == 6 then "6" else if d == 7 then "7" else if d == 8 then "8" else "9"
}
function NatStr(n: int): string requires n >= 0 decreases n { if n < 10 then DigitStr(n) else NatStr(n / 10) + DigitStr(n % 10) }
function IntStr(n: int): string { if n < 0 then "-" + NatStr(-n) else NatStr(n) }
function Fmt2(x: real): string {
  var a := if x < 0.0 then -x else x;
  var n := (a * 100.0).Floor;
  var ip := n / 100;
  var fr := n % 100;
  var body := if fr == 0 then NatStr(ip)
    else if fr % 10 == 0 then NatStr(ip) + "." + DigitStr(fr / 10)
    else NatStr(ip) + "." + DigitStr(fr / 10) + DigitStr(fr % 10);
  if x < 0.0 && n != 0 then "-" + body else body
}
function RHU2(x: real): real {
  var scaled := x * 100.0;
  var r := if scaled < 0.0 then -((-(scaled) + 0.5).Floor as real) else ((scaled + 0.5).Floor as real);
  r / 100.0
}
function ArrVal(inp: Inputs): real { if inp.arrival.VNum? then inp.arrival.r else 0.0 }
function AvgVal(inp: Inputs): real { if inp.avgFill.VNum? then inp.avgFill.r else 0.0 }
function ArrText(inp: Inputs): string { if inp.arrival.VNum? then inp.arrival.txt else "" }
function AvgText(inp: Inputs): string { if inp.avgFill.VNum? then inp.avgFill.txt else "" }
function RateText(inp: Inputs): string { if inp.rate.VNum? then inp.rate.txt else "" }
function SignOf(inp: Inputs): real { if SideKind(inp) == 1 then 1.0 else -1.0 }
function SafeDiv(a: real, b: real): real { if b == 0.0 then 0.0 else a / b }
function BpsOf(inp: Inputs): real { RHU2(SafeDiv(AvgVal(inp) - ArrVal(inp), ArrVal(inp)) * 10000.0 * SignOf(inp)) }
function CostOf(inp: Inputs): real { RHU2((AvgVal(inp) - ArrVal(inp)) * OrdR(inp) * SignOf(inp)) }
function QuotaAt(inp: Inputs, i: int): real {
  if 0 <= i < |ProfileVals(inp)| then OrdR(inp) * PctVal(ProfileVals(inp)[i]) / 100.0 else 0.0
}
function FracAt(inp: Inputs, i: int): real { QuotaAt(inp, i) - (QuotaAt(inp, i).Floor as real) }
function Beats(inp: Inputs, j: int, i: int): bool {
  FracAt(inp, j) > FracAt(inp, i) || (FracAt(inp, j) == FracAt(inp, i) && j < i)
}
function RankUpTo(inp: Inputs, i: int, k: int): int decreases k {
  if k <= 0 then 0 else if Beats(inp, k - 1, i) then RankUpTo(inp, i, k - 1) + 1 else RankUpTo(inp, i, k - 1)
}
function RankOf(inp: Inputs, i: int): int { RankUpTo(inp, i, |ProfileVals(inp)|) }
function SumFloorUpTo(inp: Inputs, k: int): int decreases k {
  if k <= 0 then 0 else QuotaAt(inp, k - 1).Floor + SumFloorUpTo(inp, k - 1)
}
function VwapRem(inp: Inputs): int { OrderInt(inp) - SumFloorUpTo(inp, |ProfileVals(inp)|) }
function VwapAt(inp: Inputs, i: int): int {
  QuotaAt(inp, i).Floor + (if RankOf(inp, i) < VwapRem(inp) then 1 else 0)
}
function VwapSlices(inp: Inputs): seq<int> {
  seq(|ProfileVals(inp)|, i requires 0 <= i < |ProfileVals(inp)| => VwapAt(inp, i))
}
function TwapAt(inp: Inputs, i: int): int {
  var base := OrderInt(inp) / BcInt(inp);
  var rem := TwapRem(inp);
  if rem > 0 && ((RuleKind(inp) == 1 && i == 0) || (RuleKind(inp) == 2 && i == BcInt(inp) - 1)) then base + rem else base
}
function TwapSlices(inp: Inputs): seq<int> {
  seq(BcInt(inp), i requires 0 <= i < BcInt(inp) => TwapAt(inp, i))
}
function PartAt(inp: Inputs, i: int): int {
  if 0 <= i < |VolVals(inp)| then (VolVal(VolVals(inp)[i]) * RateVal(inp) / 100.0).Floor else 0
}
function SumPartUpTo(inp: Inputs, k: int): int decreases k {
  if k <= 0 then 0 else PartAt(inp, k - 1) + SumPartUpTo(inp, k - 1)
}
function RemBefore(inp: Inputs, i: int): int {
  var r := OrderInt(inp) - SumPartUpTo(inp, i);
  if r > 0 then r else 0
}
function PovAt(inp: Inputs, i: int): int {
  var m := RemBefore(inp, i);
  var p := PartAt(inp, i);
  if p < m then p else m
}
function PovSlices(inp: Inputs): seq<int> {
  seq(|VolVals(inp)|, i requires 0 <= i < |VolVals(inp)| => PovAt(inp, i))
}
function Unfilled(inp: Inputs): int {
  var s := SumPartUpTo(inp, |VolVals(inp)|);
  if OrderInt(inp) > s then OrderInt(inp) - s else 0
}
function SlicesOf(inp: Inputs): seq<int> {
  var mk := MethodKind(inp);
  if mk == 1 then VwapSlices(inp) else if mk == 2 then TwapSlices(inp) else PovSlices(inp)
}
function JoinIntsRec(xs: seq<int>, i: int, acc: string): string
  requires 0 <= i <= |xs|
  decreases |xs| - i
{
  if i == |xs| then acc else JoinIntsRec(xs, i + 1, if i == 0 then IntStr(xs[0]) else acc + "," + IntStr(xs[i]))
}
function JoinInts(xs: seq<int>): string { JoinIntsRec(xs, 0, "") }
function RuleText(inp: Inputs): string { if RuleKind(inp) == 2 then "back" else "front" }
function BodyText(inp: Inputs): string { "[" + JoinInts(SlicesOf(inp)) + "]" }
function ScheduleNote(inp: Inputs): string {
  var mk := MethodKind(inp);
  var body := BodyText(inp);
  if mk == 1 then "slices = " + IntStr(OrderInt(inp)) + " * pct/100 per bucket = " + body
  else if mk == 2 then
    if TwapRem(inp) > 0 then
      "slices = " + IntStr(OrderInt(inp)) + " / " + IntStr(BcInt(inp)) + " buckets, remainder " + IntStr(TwapRem(inp)) + " to " + RuleText(inp) + " = " + body
    else
      "slices = " + IntStr(OrderInt(inp)) + " / " + IntStr(BcInt(inp)) + " buckets = " + body
  else
    "slices = " + RateText(inp) + "% participation of declared bucket volumes, capped at remaining order = " + body
      + (if Unfilled(inp) > 0 then "; unfilled remainder " + IntStr(Unfilled(inp)) else "")
}
function SideNote(inp: Inputs): string {
  if SideKind(inp) == 1 then "buy side, positive = cost" else "sell side, sign flipped, positive = cost"
}
function SuccessTrace(inp: Inputs): string {
  ScheduleNote(inp) + "; shortfall_bps = (" + AvgText(inp) + " - " + ArrText(inp) + ") / " + ArrText(inp) + " * 10000 = " + Fmt2(BpsOf(inp)) + " (" + SideNote(inp) + "); shortfall_cost = (" + AvgText(inp) + " - " + ArrText(inp) + ") * " + IntStr(OrderInt(inp)) + " = " + Fmt2(CostOf(inp))
}
function FailTrace(inp: Inputs): string {
  "fail-closed: " + Reasons(inp) + "; no schedule or shortfall computed -- correct the named inputs and resubmit. Simulator over caller-declared synthetic inputs only: not advice, not a recommendation, and not an order router."
}
method TwinCompute(inp: Inputs) returns (o: Result)
  ensures o.domainErrors == AllErrs(inp)
  ensures Ok(inp) ==> o.slices == OISome(SlicesOf(inp))
  ensures !Ok(inp) ==> o.slices.OINone? && o.shortfallBps.ORNone? && o.shortfallCost.ORNone?
  ensures Ok(inp) ==> o.trace == SuccessTrace(inp)
  ensures !Ok(inp) ==> o.trace == FailTrace(inp)
  ensures |BaseErrs(inp)| > 0 ==> o.domainErrors == BaseErrs(inp)
  ensures MethodKind(inp) == 1 && |BaseErrs(inp)| == 0 && ProfileShapeOk(inp) && !ProfileSumOk(inp) ==> o.domainErrors == ["PROFILE_SUM_NOT_100"]
  ensures MethodKind(inp) == 2 && |BaseErrs(inp)| == 0 && BcOk(inp) && TwapRem(inp) > 0 && RuleKind(inp) == 0 ==> o.domainErrors == ["INVALID_REMAINDER_RULE"]
  ensures Ok(inp) && MethodKind(inp) == 1 ==> |VwapSlices(inp)| == |ProfileVals(inp)|
  ensures Ok(inp) && MethodKind(inp) == 1 ==> forall i :: 0 <= i < |VwapSlices(inp)| ==> VwapSlices(inp)[i] == VwapAt(inp, i)
  ensures Ok(inp) && MethodKind(inp) == 2 ==> |TwapSlices(inp)| == BcInt(inp)
  ensures Ok(inp) && MethodKind(inp) == 2 ==> forall i :: 0 <= i < |TwapSlices(inp)| ==> TwapSlices(inp)[i] == TwapAt(inp, i)
  ensures Ok(inp) && MethodKind(inp) == 3 ==> |PovSlices(inp)| == |VolVals(inp)|
  ensures Ok(inp) && MethodKind(inp) == 3 ==> forall i :: 0 <= i < |PovSlices(inp)| ==> PovSlices(inp)[i] == PovAt(inp, i)
  ensures Ok(inp) ==> o.shortfallBps == ORSome(RHU2(SafeDiv(AvgVal(inp) - ArrVal(inp), ArrVal(inp)) * 10000.0 * SignOf(inp)))
  ensures Ok(inp) ==> o.shortfallCost == ORSome(RHU2((AvgVal(inp) - ArrVal(inp)) * OrdR(inp) * SignOf(inp)))
  ensures !Ok(inp) ==> o.trace == "fail-closed: " + Reasons(inp) + "; no schedule or shortfall computed -- correct the named inputs and resubmit. Simulator over caller-declared synthetic inputs only: not advice, not a recommendation, and not an order router."
  ensures Ok(inp) ==> o.trace == ScheduleNote(inp) + "; shortfall_bps = (" + AvgText(inp) + " - " + ArrText(inp) + ") / " + ArrText(inp) + " * 10000 = " + Fmt2(BpsOf(inp)) + " (" + SideNote(inp) + "); shortfall_cost = (" + AvgText(inp) + " - " + ArrText(inp) + ") * " + IntStr(OrderInt(inp)) + " = " + Fmt2(CostOf(inp))
{
  var errs := AllErrs(inp);
  if |errs| > 0 {
    o := Result(OINone, ORNone, ORNone, FailTrace(inp), errs);
  } else {
    var cost := RHU2((AvgVal(inp) - ArrVal(inp)) * OrdR(inp) * SignOf(inp));
    o := Result(OISome(SlicesOf(inp)), ORSome(BpsOf(inp)), ORSome(cost), SuccessTrace(inp), errs);
  }
}
method TwinComputeFull(inp: Inputs) returns (o: Result) {
  o := TwinCompute(inp);
}
method AssertSpec(inp: Inputs) {
  hide *;
  var o := TwinCompute(inp);
  assert o.domainErrors == AllErrs(inp);
  assert Ok(inp) ==> o.slices == OISome(SlicesOf(inp));
  assert !Ok(inp) ==> o.slices.OINone? && o.shortfallBps.ORNone? && o.shortfallCost.ORNone?;
  assert Ok(inp) ==> o.trace == SuccessTrace(inp);
  assert !Ok(inp) ==> o.trace == FailTrace(inp);
  assert |BaseErrs(inp)| > 0 ==> o.domainErrors == BaseErrs(inp);
  assert MethodKind(inp) == 1 && |BaseErrs(inp)| == 0 && ProfileShapeOk(inp) && !ProfileSumOk(inp) ==> o.domainErrors == ["PROFILE_SUM_NOT_100"];
  assert MethodKind(inp) == 2 && |BaseErrs(inp)| == 0 && BcOk(inp) && TwapRem(inp) > 0 && RuleKind(inp) == 0 ==> o.domainErrors == ["INVALID_REMAINDER_RULE"];
  assert Ok(inp) && MethodKind(inp) == 1 ==> |VwapSlices(inp)| == |ProfileVals(inp)|;
  assert Ok(inp) && MethodKind(inp) == 1 ==> forall i :: 0 <= i < |VwapSlices(inp)| ==> VwapSlices(inp)[i] == VwapAt(inp, i);
  assert Ok(inp) && MethodKind(inp) == 2 ==> |TwapSlices(inp)| == BcInt(inp);
  assert Ok(inp) && MethodKind(inp) == 2 ==> forall i :: 0 <= i < |TwapSlices(inp)| ==> TwapSlices(inp)[i] == TwapAt(inp, i);
  assert Ok(inp) && MethodKind(inp) == 3 ==> |PovSlices(inp)| == |VolVals(inp)|;
  assert Ok(inp) && MethodKind(inp) == 3 ==> forall i :: 0 <= i < |PovSlices(inp)| ==> PovSlices(inp)[i] == PovAt(inp, i);
  assert Ok(inp) ==> o.shortfallBps == ORSome(RHU2(SafeDiv(AvgVal(inp) - ArrVal(inp), ArrVal(inp)) * 10000.0 * SignOf(inp)));
  assert Ok(inp) ==> o.shortfallCost == ORSome(RHU2((AvgVal(inp) - ArrVal(inp)) * OrdR(inp) * SignOf(inp)));
  assert !Ok(inp) ==> o.trace == "fail-closed: " + Reasons(inp) + "; no schedule or shortfall computed -- correct the named inputs and resubmit. Simulator over caller-declared synthetic inputs only: not advice, not a recommendation, and not an order router.";
  assert Ok(inp) ==> o.trace == ScheduleNote(inp) + "; shortfall_bps = (" + AvgText(inp) + " - " + ArrText(inp) + ") / " + ArrText(inp) + " * 10000 = " + Fmt2(BpsOf(inp)) + " (" + SideNote(inp) + "); shortfall_cost = (" + AvgText(inp) + " - " + ArrText(inp) + ") * " + IntStr(OrderInt(inp)) + " = " + Fmt2(CostOf(inp));
}
function ExVwap(): Inputs {
  Inputs(VStr("buy"), VNum(100000.0, "100000"), VStr("vwap"), VNum(50.0, "50"), VNum(50.06, "50.06"),
    SomeProfile([VNum(10.0, "10"), VNum(25.0, "25"), VNum(30.0, "30"), VNum(20.0, "20"), VNum(15.0, "15")]),
    VMissing, VMissing, VMissing, NoVols)
}
function ExTwap(): Inputs {
  Inputs(VStr("buy"), VNum(100000.0, "100000"), VStr("twap"), VNum(25.0, "25"), VNum(25.005, "25.005"),
    NoProfile, VNum(7.0, "7"), VStr("back"), VMissing, NoVols)
}
function ExPov(): Inputs {
  Inputs(VStr("buy"), VNum(30000.0, "30000"), VStr("pov"), VNum(40.0, "40"), VNum(40.012, "40.012"),
    NoProfile, VMissing, VMissing, VNum(15.0, "15"), SomeVols([VNum(40000.0, "40000"), VNum(50000.0, "50000"), VNum(30000.0, "30000"), VNum(20000.0, "20000")]))
}
function ExEmpty(): Inputs { Inputs(VMissing, VMissing, VMissing, VMissing, VMissing, NoProfile, VMissing, VMissing, VMissing, NoVols) }
lemma ExampleVwap()
  ensures Ok(ExVwap())
  ensures SlicesOf(ExVwap()) == [10000, 25000, 30000, 20000, 15000]
  ensures BpsOf(ExVwap()) == 12.0
  ensures CostOf(ExVwap()) == 6000.0
{
  assert MethodKind(ExVwap()) == 1;
  assert SideKind(ExVwap()) == 1;
  assert ProfileShapeOk(ExVwap());
  assert SumPct(ExVwap()) == 100.0;
  assert ProfileSumOk(ExVwap());
  assert BaseErrs(ExVwap()) == [];
  assert AllErrs(ExVwap()) == [];
  assert QuotaAt(ExVwap(), 0) == 10000.0;
  assert QuotaAt(ExVwap(), 1) == 25000.0;
  assert QuotaAt(ExVwap(), 2) == 30000.0;
  assert QuotaAt(ExVwap(), 3) == 20000.0;
  assert QuotaAt(ExVwap(), 4) == 15000.0;
  assert FracAt(ExVwap(), 0) == 0.0;
  assert FracAt(ExVwap(), 1) == 0.0;
  assert FracAt(ExVwap(), 2) == 0.0;
  assert FracAt(ExVwap(), 3) == 0.0;
  assert FracAt(ExVwap(), 4) == 0.0;
  assert SumFloorUpTo(ExVwap(), 1) == 10000;
  assert SumFloorUpTo(ExVwap(), 2) == 35000;
  assert SumFloorUpTo(ExVwap(), 3) == 65000;
  assert SumFloorUpTo(ExVwap(), 4) == 85000;
  assert SumFloorUpTo(ExVwap(), 5) == 100000;
  assert VwapRem(ExVwap()) == 0;
  assert OrdR(ExVwap()) == 100000.0;
  assert VwapAt(ExVwap(), 0) == 10000;
  assert VwapAt(ExVwap(), 1) == 25000;
  assert VwapAt(ExVwap(), 2) == 30000;
  assert VwapAt(ExVwap(), 3) == 20000;
  assert VwapAt(ExVwap(), 4) == 15000;
  assert SlicesOf(ExVwap()) == [10000, 25000, 30000, 20000, 15000];
  assert BpsOf(ExVwap()) == 12.0;
  assert CostOf(ExVwap()) == 6000.0;
}
lemma ExampleTwap()
  ensures Ok(ExTwap())
  ensures TwapRem(ExTwap()) == 5
  ensures TwapSlices(ExTwap()) == [14285, 14285, 14285, 14285, 14285, 14285, 14290]
  ensures BpsOf(ExTwap()) == 2.0
  ensures CostOf(ExTwap()) == 500.0
{
  assert MethodKind(ExTwap()) == 2;
  assert BcOk(ExTwap());
  assert BcInt(ExTwap()) == 7;
  assert OrderInt(ExTwap()) == 100000;
  assert TwapRem(ExTwap()) == 5;
  assert RuleKind(ExTwap()) == 2;
  assert BaseErrs(ExTwap()) == [];
  assert AllErrs(ExTwap()) == [];
  assert TwapAt(ExTwap(), 0) == 14285;
  assert TwapAt(ExTwap(), 1) == 14285;
  assert TwapAt(ExTwap(), 2) == 14285;
  assert TwapAt(ExTwap(), 3) == 14285;
  assert TwapAt(ExTwap(), 4) == 14285;
  assert TwapAt(ExTwap(), 5) == 14285;
  assert TwapAt(ExTwap(), 6) == 14290;
  assert OrdR(ExTwap()) == 100000.0;
  assert TwapSlices(ExTwap()) == [14285, 14285, 14285, 14285, 14285, 14285, 14290];
  assert BpsOf(ExTwap()) == 2.0;
  assert CostOf(ExTwap()) == 500.0;
}
lemma ExamplePov()
  ensures Ok(ExPov())
  ensures PovSlices(ExPov()) == [6000, 7500, 4500, 3000]
  ensures Unfilled(ExPov()) == 9000
  ensures BpsOf(ExPov()) == 3.0
  ensures CostOf(ExPov()) == 360.0
{
  assert MethodKind(ExPov()) == 3;
  assert RateOk(ExPov());
  assert VolShapeOk(ExPov());
  assert BaseErrs(ExPov()) == [];
  assert AllErrs(ExPov()) == [];
  assert PartAt(ExPov(), 0) == 6000;
  assert PartAt(ExPov(), 1) == 7500;
  assert PartAt(ExPov(), 2) == 4500;
  assert PartAt(ExPov(), 3) == 3000;
  assert RemBefore(ExPov(), 0) == 30000;
  assert RemBefore(ExPov(), 1) == 24000;
  assert RemBefore(ExPov(), 2) == 16500;
  assert RemBefore(ExPov(), 3) == 12000;
  assert PovAt(ExPov(), 0) == 6000;
  assert PovAt(ExPov(), 1) == 7500;
  assert PovAt(ExPov(), 2) == 4500;
  assert PovAt(ExPov(), 3) == 3000;
  assert SumPartUpTo(ExPov(), 4) == 21000;
  assert OrdR(ExPov()) == 30000.0;
  assert PovSlices(ExPov()) == [6000, 7500, 4500, 3000];
  assert Unfilled(ExPov()) == 9000;
  assert BpsOf(ExPov()) == 3.0;
  assert CostOf(ExPov()) == 360.0;
}
lemma ExampleFail()
  ensures !Ok(ExEmpty())
  ensures AllErrs(ExEmpty()) == ["INVALID_SIDE", "INVALID_ORDER_SHARES", "INVALID_METHOD", "INVALID_ARRIVAL_PRICE", "INVALID_AVG_FILL_PRICE"]
{
  assert SideKind(ExEmpty()) == 0;
  assert !OrderOk(ExEmpty());
  assert MethodKind(ExEmpty()) == 0;
  assert !PosNum(ExEmpty().arrival);
  assert !PosNum(ExEmpty().avgFill);
  assert BaseErrs(ExEmpty()) == ["INVALID_SIDE", "INVALID_ORDER_SHARES", "INVALID_METHOD", "INVALID_ARRIVAL_PRICE", "INVALID_AVG_FILL_PRICE"];
  assert AllErrs(ExEmpty()) == BaseErrs(ExEmpty());
}
