// Model of a corridor cost average calculator.
// Text is a sequence of UTF-16 code units.
// Number inputs carry the computer's exact stored double value as a real.
// fl is the computer's rounding: it maps a real number to the nearest double value (ties to even).
// fl is supplied by the driver and taken as given. Every arithmetic step applies fl in tool order.
type str = seq<int>
datatype J = JUndef | JNull | JBool(b: bool) | JNum(r: real) | JStr(s: str) | JArr(a: seq<J>) | JObj(ks: seq<str>, vs: seq<J>) | JNaN | JPosInf | JNegInf
datatype O = ONull | OBool(b: bool) | OInt(i: int) | OReal(r: real) | OStr(s: str) | OArr(a: seq<O>) | OObj(o: seq<(str, O)>)

function U(t: string): str decreases |t| ensures |U(t)| == |t| { if |t| == 0 then [] else [t[0] as int] + U(t[1..]) }
function FindK(ks: seq<str>, vs: seq<J>, k: str): J decreases |ks| {
  if |ks| == 0 then JUndef
  else if ks[0] == k then (if |vs| > 0 then vs[0] else JUndef)
  else FindK(ks[1..], if |vs| > 0 then vs[1..] else [], k)
}
function Prop(v: J, k: str): J { match v case JObj(ks, vs) => FindK(ks, vs, k) case _ => JUndef }
function Prop2(v: J, k1: str, k2: str): J { Prop(Prop(v, k1), k2) }

function UpCh(c: int): int { if 97 <= c <= 122 then c - 32 else c }
function UpperStr(s: str): str { seq(|s|, i requires 0 <= i < |s| => UpCh(s[i])) }
function IsAlpha2(s: str): bool { if |s| != 2 then false else 65 <= s[0] <= 90 && 65 <= s[1] <= 90 }
function CorrOrigin(pp: J): str {
  match Prop(Prop(pp, U("corridor")), U("origin"))
  case JStr(s) => UpperStr(s)
  case _ => []
}
function CorrDest(pp: J): str {
  match Prop(Prop(pp, U("corridor")), U("destination"))
  case JStr(s) => UpperStr(s)
  case _ => []
}
function ValidCorr(pp: J): bool { IsAlpha2(CorrOrigin(pp)) && IsAlpha2(CorrDest(pp)) }

function SendAmount(pp: J): real
  ensures SendAmount(pp) > 0.0
{
  match Prop(pp, U("send_amount"))
  case JNum(r) => if r > 0.0 then r else 200.0
  case _ => 200.0
}

datatype OIN = OINone | OISome(i: int)
function LowestNOf(pp: J): OIN {
  var v := Prop(pp, U("lowest_n"));
  if v.JUndef? || v.JNull? then OISome(3)
  else (match v
    case JNum(r) => if r >= 1.0 && r <= 50.0 && r == (r.Floor as real) then OISome(r.Floor) else OINone
    case _ => OINone)
}
function LowestNVal(pp: J): int { match LowestNOf(pp) case OISome(n) => n case OINone => 0 }

function SdgBps(pp: J, fl: real -> real): int {
  match Prop2(pp, U("targets"), U("sdg_pct"))
  case JNum(r) => if r > 0.0 && r <= 100.0 then var x := fl(r * 100.0); (x + 0.5).Floor else 300
  case _ => 300
}
function CorridorBps(pp: J, fl: real -> real): int {
  match Prop2(pp, U("targets"), U("corridor_pct"))
  case JNum(r) => if r > 0.0 && r <= 100.0 then var x := fl(r * 100.0); (x + 0.5).Floor else 500
  case _ => 500
}

function IsCodeCh(c: int): bool { (65 <= c && c <= 90) || (97 <= c && c <= 122) || (48 <= c && c <= 57) || c == 95 || c == 45 }
function AllCode(s: str, i: int): bool requires 0 <= i decreases |s| - i { if i >= |s| then true else IsCodeCh(s[i]) && AllCode(s, i + 1) }
function ValidCode(s: str): bool { 1 <= |s| && |s| <= 24 && AllCode(s, 0) }

function IsFinNonNeg(v: J): bool { match v case JNum(r) => r >= 0.0 case _ => false }
function IsShareOk(v: J): bool { match v case JNum(r) => r >= 0.0 && r <= 100.0 case _ => false }
function NumOf(v: J): real { match v case JNum(r) => r case _ => 0.0 }

function FloorI(r: real): int { r.Floor }
function MeanBps(sum: int, cnt: int, fl: real -> real): int {
  if cnt <= 0 then 0 else FloorI(fl(fl((sum as real) / (cnt as real)) + 0.5))
}
function QuoteBps(fee: real, fx: real, send: real, fl: real -> real): int
  requires send > 0.0
{
  var a := fl(fee / send);
  var b := fl(a * 10000.0);
  var c := fl(fx * 100.0);
  var d := fl(b + c);
  FloorI(fl(d + 0.5))
}

datatype Quote = Quote(bps: int, hasShare: bool, share: real)
datatype QR = QOK(qs: seq<Quote>) | QERR(reason: str)

function ParseQuotes(qs: seq<J>, i: int, send: real, fl: real -> real): QR
  requires 0 <= i && send > 0.0
  decreases |qs| - i
{
  if i >= |qs| then QOK([]) else
  var q := qs[i];
  var me := U("provider_code");
  var codeOk := (match Prop(q, me) case JStr(s) => ValidCode(s) case _ => false);
  if !codeOk then QERR(U("provider_code_missing_or_not_pseudonymous")) else
  var feev := Prop(q, U("fee"));
  if !IsFinNonNeg(feev) then QERR(U("quote_fee_not_finite_nonnegative")) else
  var fxv := Prop(q, U("fx_margin_pct"));
  if !IsFinNonNeg(fxv) then QERR(U("quote_fx_margin_not_finite_nonnegative")) else
  var shv := Prop(q, U("market_share_pct"));
  var miss := shv.JUndef? || shv.JNull?;
  if !miss && !IsShareOk(shv) then QERR(U("market_share_outside_0_to_100")) else
  var q1 := Quote(QuoteBps(NumOf(feev), NumOf(fxv), send, fl), !miss, NumOf(shv));
  match ParseQuotes(qs, i + 1, send, fl)
  case QERR(e) => QERR(e)
  case QOK(rest) => QOK([q1] + rest)
}

function CheckQuotes(pp: J, send: real, fl: real -> real): QR
  requires send > 0.0
{
  match Prop(pp, U("quotes"))
  case JArr(a) =>
    if |a| < 1 then QERR(U("quotes_must_be_nonempty_array"))
    else if |a| > 200 then QERR(U("quotes_exceed_bounded_200"))
    else ParseQuotes(a, 0, send, fl)
  case _ => QERR(U("quotes_must_be_nonempty_array"))
}

datatype OStr2 = SNone2 | SSome2(s: str)
function RefusalOf(pp: J, fl: real -> real): OStr2 {
  if !ValidCorr(pp) then SSome2(U("corridor_origin_destination_must_be_iso_alpha2"))
  else if LowestNOf(pp).OINone? then SSome2(U("lowest_n_must_be_integer_1_to_50"))
  else
    match CheckQuotes(pp, SendAmount(pp), fl)
    case QERR(e) => SSome2(e)
    case QOK(_) => SNone2
}
function RefReason(pp: J, fl: real -> real): str {
  match RefusalOf(pp, fl) case SSome2(s) => s case SNone2 => []
}

function OkQuotes(pp: J, fl: real -> real): seq<Quote> {
  match CheckQuotes(pp, SendAmount(pp), fl) case QOK(qs) => qs case QERR(_) => []
}
function SumBps(qs: seq<Quote>): int decreases |qs| {
  if |qs| == 0 then 0 else qs[0].bps + SumBps(qs[1..])
}
function BpsSeq(qs: seq<Quote>): seq<int> { seq(|qs|, i requires 0 <= i < |qs| => qs[i].bps) }
function WithShareCount(qs: seq<Quote>, i: int): int requires 0 <= i decreases |qs| - i {
  if i >= |qs| then 0 else (if qs[i].hasShare then 1 else 0) + WithShareCount(qs, i + 1)
}
function AllHaveShare(qs: seq<Quote>): bool { WithShareCount(qs, 0) == |qs| }
function ShareSum(qs: seq<Quote>, i: int, acc: real, fl: real -> real): real requires 0 <= i decreases |qs| - i {
  if i >= |qs| then acc
  else if qs[i].hasShare then ShareSum(qs, i + 1, fl(acc + qs[i].share), fl)
  else ShareSum(qs, i + 1, acc, fl)
}
function WAcc(qs: seq<Quote>, i: int, acc: real, fl: real -> real): real requires 0 <= i decreases |qs| - i {
  if i >= |qs| then acc
  else WAcc(qs, i + 1, fl(acc + fl((qs[i].bps as real) * fl(qs[i].share / 100.0))), fl)
}
function MinBps(xs: seq<int>): int decreases |xs| {
  if |xs| == 0 then 0
  else if |xs| == 1 then xs[0]
  else var m := MinBps(xs[1..]); if xs[0] < m then xs[0] else m
}
function RemoveOne(xs: seq<int>, v: int): seq<int> decreases |xs| {
  if |xs| == 0 then [] else if xs[0] == v then xs[1..] else [xs[0]] + RemoveOne(xs[1..], v)
}
function SumSmallest(xs: seq<int>, k: int): int decreases k {
  if k <= 0 || |xs| == 0 then 0
  else var m := MinBps(xs); m + SumSmallest(RemoveOne(xs, m), k - 1)
}

function SimpleBps(pp: J, fl: real -> real): int {
  var qs := OkQuotes(pp, fl);
  MeanBps(SumBps(qs), |qs|, fl)
}
function CoveragePct(pp: J, fl: real -> real): int {
  var qs := OkQuotes(pp, fl);
  if |qs| == 0 then 0 else
  var x1 := fl((WithShareCount(qs, 0) as real) / (|qs| as real));
  var x2 := fl(x1 * 100.0);
  FloorI(fl(x2 + 0.5))
}
function ShareAbsDiff(qs: seq<Quote>, fl: real -> real): real {
  var s := ShareSum(qs, 0, 0.0, fl);
  var d := fl(s - 100.0);
  if d < 0.0 then -d else d
}
function WeightedPresent(pp: J, fl: real -> real): bool {
  var qs := OkQuotes(pp, fl);
  AllHaveShare(qs) && ShareAbsDiff(qs, fl) <= 0.5
}
function WeightedBpsOf(pp: J, fl: real -> real): int {
  var qs := OkQuotes(pp, fl);
  FloorI(fl(WAcc(qs, 0, 0.0, fl) + 0.5))
}
function NUsedOf(pp: J, fl: real -> real): int {
  var qs := OkQuotes(pp, fl);
  var ln := LowestNVal(pp);
  if ln < |qs| then ln else |qs|
}
function LowestBpsOf(pp: J, fl: real -> real): int {
  var qs := OkQuotes(pp, fl);
  var n := NUsedOf(pp, fl);
  MeanBps(SumSmallest(BpsSeq(qs), n), n, fl)
}
function WeightedRounded(pp: J, fl: real -> real): int {
  var qs := OkQuotes(pp, fl);
  var x := fl(fl((WeightedBpsOf(pp, fl) as real) / 100.0) * 100.0);
  (x + 0.5).Floor
}
function SpreadPp(pp: J, fl: real -> real): real {
  var s := SimpleBps(pp, fl);
  var l := LowestBpsOf(pp, fl);
  var w := WeightedRounded(pp, fl);
  var hasW := WeightedPresent(pp, fl);
  var mn := if hasW then (if w < s then (if w < l then w else l) else (if s < l then s else l)) else (if s < l then s else l);
  var mx := if hasW then (if w > s then (if w > l then w else l) else (if s > l then s else l)) else (if s > l then s else l);
  fl(((mx - mn) as real) / 100.0)
}

datatype Avg = Avg(pct: real, sdg: bool, g20: bool, used: int)
datatype WAvg = WNone | WSome(a: Avg)
datatype OStr = SNone | SSome(s: str)
datatype Res = ROk(corridor: str, send: real, lowest_n: int, qcount: int, simple: Avg, weighted: WAvg, lowest: Avg, wreason: OStr, spread: real, coverage: int, sdgpct: real, corrpct: real) | RRef(reason: str)

function AvgOf(bps: int, sdgBps: int, corrBps: int, used: int, fl: real -> real): Avg {
  Avg(fl((bps as real) / 100.0), bps <= sdgBps, bps <= corrBps, used)
}

function Compute(pp: J, fl: real -> real): Res {
  if RefusalOf(pp, fl).SSome2? then RRef(RefReason(pp, fl))
  else
    ROk(CorrOrigin(pp) + U("-") + CorrDest(pp), SendAmount(pp), LowestNVal(pp), |OkQuotes(pp, fl)|,
      AvgOf(SimpleBps(pp, fl), SdgBps(pp, fl), CorridorBps(pp, fl), |OkQuotes(pp, fl)|, fl),
      WeightedOf(pp, fl).0,
      AvgOf(LowestBpsOf(pp, fl), SdgBps(pp, fl), CorridorBps(pp, fl), NUsedOf(pp, fl), fl),
      WeightedOf(pp, fl).1,
      SpreadPp(pp, fl), CoveragePct(pp, fl), fl((SdgBps(pp, fl) as real) / 100.0), fl((CorridorBps(pp, fl) as real) / 100.0))
}
function WeightedOf(pp: J, fl: real -> real): (WAvg, OStr) {
  var qs := OkQuotes(pp, fl);
  if !AllHaveShare(qs) then (WNone, SSome(U("WEIGHTED_SHARES_MISSING")))
  else if ShareAbsDiff(qs, fl) <= 0.5 then
    (WSome(AvgOf(WeightedBpsOf(pp, fl), SdgBps(pp, fl), CorridorBps(pp, fl), |qs|, fl)), SNone)
  else (WNone, SSome(U("WEIGHTED_SHARES_SUM_OUT_OF_TOLERANCE")))
}

// ---- rendering ----
function S(s: str): O { OStr(s) }
function AvgO(a: Avg): O {
  OObj([(U("total_cost_pct"), OReal(a.pct)), (U("meets_sdg_3pct"), OBool(a.sdg)), (U("meets_g20_corridor_5pct"), OBool(a.g20)), (U("quotes_used"), OInt(a.used))])
}
function Render(r: Res): O {
  match r
  case RRef(reason) => OObj([(U("verdict"), S(U("refused"))), (U("refused_because"), S(reason)), (U("averages"), ONull), (U("manual_review_required"), OBool(true))])
  case ROk(corridor, send, lowest_n, qcount, simple, weighted, lowest, wreason, spread, coverage, sdgpct, corrpct) =>
    OObj([
      (U("verdict"), S(U("ok"))),
      (U("corridor"), S(corridor)),
      (U("send_amount"), OReal(send)),
      (U("lowest_n"), OInt(lowest_n)),
      (U("quotes_count"), OInt(qcount)),
      (U("averages"), OObj([(U("simple"), AvgO(simple)), (U("weighted"), (match weighted case WNone => ONull case WSome(a) => AvgO(a))), (U("lowest_n"), AvgO(lowest))])),
      (U("weighted_null_reason"), (match wreason case SNone => ONull case SSome(s) => S(s))),
      (U("spread_pp"), OReal(spread)),
      (U("weighting_coverage_pct"), OInt(coverage)),
      (U("targets"), OObj([(U("sdg_pct"), OReal(sdgpct)), (U("corridor_pct"), OReal(corrpct))]))
    ])
}

// ---- specification ----
method TwinCompute(pp: J, fl: real -> real) returns (r: Res)
  ensures r.RRef? <==> RefusalOf(pp, fl).SSome2?
  ensures r.RRef? ==> r.reason == RefReason(pp, fl)
  ensures r.ROk? ==> r.corridor == CorrOrigin(pp) + U("-") + CorrDest(pp)
  ensures r.ROk? ==> r.send == SendAmount(pp)
  ensures r.ROk? ==> r.lowest_n == LowestNVal(pp)
  ensures r.ROk? ==> r.qcount == |OkQuotes(pp, fl)|
  ensures r.ROk? ==> r.simple.pct == fl((SimpleBps(pp, fl) as real) / 100.0)
  ensures r.ROk? ==> r.simple.sdg == (SimpleBps(pp, fl) <= SdgBps(pp, fl))
  ensures r.ROk? ==> r.simple.g20 == (SimpleBps(pp, fl) <= CorridorBps(pp, fl))
  ensures r.ROk? ==> r.simple.used == |OkQuotes(pp, fl)|
  ensures r.ROk? ==> (r.weighted.WSome? <==> (AllHaveShare(OkQuotes(pp, fl)) && ShareAbsDiff(OkQuotes(pp, fl), fl) <= 0.5))
  ensures r.ROk? && r.weighted.WSome? ==> r.weighted.a.pct == fl((WeightedBpsOf(pp, fl) as real) / 100.0)
  ensures r.ROk? && r.weighted.WSome? ==> r.weighted.a.sdg == (WeightedBpsOf(pp, fl) <= SdgBps(pp, fl))
  ensures r.ROk? && r.weighted.WSome? ==> r.weighted.a.g20 == (WeightedBpsOf(pp, fl) <= CorridorBps(pp, fl))
  ensures r.ROk? && r.weighted.WSome? ==> r.weighted.a.used == |OkQuotes(pp, fl)|
  ensures r.ROk? && r.weighted.WSome? ==> r.wreason.SNone?
  ensures r.ROk? && !r.weighted.WSome? && AllHaveShare(OkQuotes(pp, fl)) ==> r.wreason == SSome(U("WEIGHTED_SHARES_SUM_OUT_OF_TOLERANCE"))
  ensures r.ROk? && !AllHaveShare(OkQuotes(pp, fl)) ==> r.wreason == SSome(U("WEIGHTED_SHARES_MISSING"))
  ensures r.ROk? ==> r.lowest.pct == fl((LowestBpsOf(pp, fl) as real) / 100.0)
  ensures r.ROk? ==> r.lowest.sdg == (LowestBpsOf(pp, fl) <= SdgBps(pp, fl))
  ensures r.ROk? ==> r.lowest.g20 == (LowestBpsOf(pp, fl) <= CorridorBps(pp, fl))
  ensures r.ROk? ==> r.lowest.used == NUsedOf(pp, fl)
  ensures r.ROk? ==> r.spread == SpreadPp(pp, fl)
  ensures r.ROk? ==> r.coverage == CoveragePct(pp, fl)
  ensures r.ROk? ==> r.sdgpct == fl((SdgBps(pp, fl) as real) / 100.0)
  ensures r.ROk? ==> r.corrpct == fl((CorridorBps(pp, fl) as real) / 100.0)
{
  hide *;
  reveal Compute;
  reveal RefusalOf;
  reveal RefReason;
  reveal WeightedOf;
  reveal WeightedPresent;
  reveal ShareAbsDiff;
  reveal AllHaveShare;
  reveal AvgOf;
  r := Compute(pp, fl);
}

method TwinComputeFull(pp: J, fl: real -> real) returns (o: O) {
  var r := TwinCompute(pp, fl);
  o := Render(r);
}

method AssertSpec(pp: J, fl: real -> real) {
  hide *;
  var r := TwinCompute(pp, fl);
  assert r.RRef? <==> RefusalOf(pp, fl).SSome2?;
  assert r.RRef? ==> r.reason == RefReason(pp, fl);
  assert r.ROk? ==> r.corridor == CorrOrigin(pp) + U("-") + CorrDest(pp);
  assert r.ROk? ==> r.send == SendAmount(pp);
  assert r.ROk? ==> r.lowest_n == LowestNVal(pp);
  assert r.ROk? ==> r.qcount == |OkQuotes(pp, fl)|;
  assert r.ROk? ==> r.simple.pct == fl((SimpleBps(pp, fl) as real) / 100.0);
  assert r.ROk? ==> r.simple.sdg == (SimpleBps(pp, fl) <= SdgBps(pp, fl));
  assert r.ROk? ==> r.simple.g20 == (SimpleBps(pp, fl) <= CorridorBps(pp, fl));
  assert r.ROk? ==> r.simple.used == |OkQuotes(pp, fl)|;
  assert r.ROk? ==> (r.weighted.WSome? <==> (AllHaveShare(OkQuotes(pp, fl)) && ShareAbsDiff(OkQuotes(pp, fl), fl) <= 0.5));
  assert r.ROk? && r.weighted.WSome? ==> r.weighted.a.pct == fl((WeightedBpsOf(pp, fl) as real) / 100.0);
  assert r.ROk? && r.weighted.WSome? ==> r.weighted.a.sdg == (WeightedBpsOf(pp, fl) <= SdgBps(pp, fl));
  assert r.ROk? && r.weighted.WSome? ==> r.weighted.a.g20 == (WeightedBpsOf(pp, fl) <= CorridorBps(pp, fl));
  assert r.ROk? && r.weighted.WSome? ==> r.weighted.a.used == |OkQuotes(pp, fl)|;
  assert r.ROk? && r.weighted.WSome? ==> r.wreason.SNone?;
  assert r.ROk? && !r.weighted.WSome? && AllHaveShare(OkQuotes(pp, fl)) ==> r.wreason == SSome(U("WEIGHTED_SHARES_SUM_OUT_OF_TOLERANCE"));
  assert r.ROk? && !AllHaveShare(OkQuotes(pp, fl)) ==> r.wreason == SSome(U("WEIGHTED_SHARES_MISSING"));
  assert r.ROk? ==> r.lowest.pct == fl((LowestBpsOf(pp, fl) as real) / 100.0);
  assert r.ROk? ==> r.lowest.sdg == (LowestBpsOf(pp, fl) <= SdgBps(pp, fl));
  assert r.ROk? ==> r.lowest.g20 == (LowestBpsOf(pp, fl) <= CorridorBps(pp, fl));
  assert r.ROk? ==> r.lowest.used == NUsedOf(pp, fl);
  assert r.ROk? ==> r.spread == SpreadPp(pp, fl);
  assert r.ROk? ==> r.coverage == CoveragePct(pp, fl);
  assert r.ROk? ==> r.sdgpct == fl((SdgBps(pp, fl) as real) / 100.0);
  assert r.ROk? ==> r.corrpct == fl((CorridorBps(pp, fl) as real) / 100.0);
}

// ---- witness lemmas ----
function NoRound(r: real): real { r }

lemma WitnessCorridor()
  ensures IsAlpha2(UpperStr(U("au"))) && IsAlpha2(UpperStr(U("to")))
  ensures !IsAlpha2(UpperStr(U("a1"))) && !IsAlpha2(U("A"))
{
  assert UpCh(97) == 65 && UpCh(117) == 85 && UpCh(116) == 84 && UpCh(111) == 79;
}

lemma WitnessQuote()
  ensures QuoteBps(3.0, 1.0, 200.0, NoRound) == 250
  ensures MeanBps(250, 1, NoRound) == 250
  ensures AvgOf(250, 300, 500, 1, NoRound) == Avg(2.5, true, true, 1)
  ensures AvgOf(350, 300, 500, 1, NoRound) == Avg(3.5, false, true, 1)
{
  assert QuoteBps(3.0, 1.0, 200.0, NoRound) == FloorI(NoRound(NoRound(NoRound((3.0 / 200.0) * 10000.0) + NoRound(1.0 * 100.0)) + 0.5));
}
