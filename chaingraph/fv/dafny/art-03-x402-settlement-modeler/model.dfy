// Target: art-03-x402-settlement-modeler
// Machine-checked model over exact rationals.
//
//
// Dafny `real` is exact rationals. Money, rates, scores are real; counts and
// enum codes are int. NO float types. String classification/defaulting is in
// the twin driver: payType 0=micropayment,1=retail,2=b2b,3=cross_border;
// finalReq 0=instant,1=fast,2=minutes,3=hours,4=days;
// gasTier 0=low,1=medium,2=high; cbProfile 0=low,1=medium,2=high.
// Math.round(v*S)/S is exact-real round-half-up floor(v*S+1/2)/S, opaque so
// rounding lemmas stay load-bearing.

function {:opaque} RoundTo(v: real, s: real): real
{
  if s == 0.0 then 0.0 else ((v * s + 0.5).Floor as real) / s
}

function Fix(i: int, tier: int): real
{
  if i == 0 then
    (if tier == 0 then 1.0 / 10000.0 else if tier == 1 then 3.0 / 10000.0 else 2.0 / 1000.0)
  else if i == 1 then 0.0
  else if i == 2 then
    (if tier == 0 then 10.0 / 100.0 else if tier == 1 then 15.0 / 100.0 else 20.0 / 100.0)
  else if i == 3 then
    (if tier == 0 then 5.0 / 100.0 else if tier == 1 then 10.0 / 100.0 else 25.0 / 100.0)
  else
    (if tier == 0 then 5.0 else if tier == 1 then 15.0 else 35.0)
}

function Pct(i: int): real
{
  if i == 1 then 15.0 / 1000.0
  else if i == 2 then 29.0 / 1000.0
  else if i == 4 then 1.0 / 1000.0
  else 0.0
}

function Finality(i: int, req: int): int
{
  if i == 0 then 2
  else if i == 1 then 3
  else if i == 2 then 3
  else if i == 3 then (if req == 3 then 25200 else 86400)
  else 86400
}

function MinAmt(i: int): real
{
  if i == 0 then 1.0 / 1000.0
  else if i == 1 then 1.0 / 2.0
  else if i == 2 then 1.0 / 2.0
  else if i == 3 then 1.0
  else 100.0
}

function MaxAmt(i: int): real
{
  if i == 0 then 10000.0
  else if i == 1 then 100000.0
  else if i == 2 then 25000.0
  else if i == 3 then 1000000.0
  else 100000000.0
}

function SupportsMicro(i: int): bool { i == 0 }

function SupportsCross(i: int): bool { i != 3 }

function RiskNone(i: int): bool { i == 0 || i == 1 }

function RailId(i: int): seq<char>
{
  if i == 0 then "x402"
  else if i == 1 then "stripe_usdc"
  else if i == 2 then "card"
  else if i == 3 then "ach"
  else "swift"
}

function PerTx(i: int, amount: real, tier: int): real
{
  Fix(i, tier) + amount * Pct(i)
}

function FinalityLimit(req: int): int
{
  if req == 0 then 5 else if req == 1 then 60 else if req == 2 then 600 else 86400
}

function EligCondition(i: int, amount: real, payType: int, req: int): bool
{
  amount >= MinAmt(i) && amount <= MaxAmt(i)
  && (payType != 0 || SupportsMicro(i))
  && (payType != 3 || SupportsCross(i))
  && Finality(i, req) <= FinalityLimit(req)
}

function Elig(i: int, amount: real, payType: int, req: int): bool
{
  EligCondition(i, amount, payType, req)
}

function Score(i: int, amount: real, tier: int, payType: int, req: int, cb: int): real
{
  PerTx(i, amount, tier) * 10.0 + (Finality(i, req) as real) / 3600.0
  + (if !Elig(i, amount, payType, req) then 10000.0 else 0.0)
  + (if cb == 2 && RiskNone(i) then -2.0 else 0.0)
}

function Better(i: int, j: int, amount: real, tier: int, payType: int, req: int, cb: int): bool
{
  var ei := Elig(i, amount, payType, req);
  var ej := Elig(j, amount, payType, req);
  var si := Score(i, amount, tier, payType, req, cb);
  var sj := Score(j, amount, tier, payType, req, cb);
  if ei && !ej then true
  else if !ei && ej then false
  else if si < sj then true
  else if si > sj then false
  else i < j
}

function BestInPrefix(k: int, amount: real, tier: int, payType: int, req: int, cb: int): int
  decreases k
{
  if k <= 0 then 0
  else
    var w := BestInPrefix(k - 1, amount, tier, payType, req, cb);
    if Better(k - 1, w, amount, tier, payType, req, cb) then k - 1 else w
}

function WinIndex(amount: real, volume: int, payType: int, req: int, tier: int, cb: int): int
{
  BestInPrefix(5, amount, tier, payType, req, cb)
}

function InsertByBetter(i: int, xs: seq<int>, amount: real, tier: int, payType: int, req: int, cb: int): seq<int>
  decreases |xs|
{
  if |xs| == 0 then [i]
  else if Better(i, xs[0], amount, tier, payType, req, cb) then [i] + xs
  else [xs[0]] + InsertByBetter(i, xs[1..], amount, tier, payType, req, cb)
}

function SortedEligible(k: int, amount: real, tier: int, payType: int, req: int, cb: int): seq<int>
  decreases k
{
  if k <= 0 then []
  else
    var rest := SortedEligible(k - 1, amount, tier, payType, req, cb);
    if Elig(k - 1, amount, payType, req) then InsertByBetter(k - 1, rest, amount, tier, payType, req, cb) else rest
}

function IdSeq(ids: seq<int>): seq<seq<char>>
  decreases |ids|
{
  if |ids| == 0 then [] else [RailId(ids[0])] + IdSeq(ids[1..])
}

function EligibleIds(amount: real, volume: int, payType: int, req: int, tier: int, cb: int): seq<seq<char>>
{
  IdSeq(SortedEligible(5, amount, tier, payType, req, cb))
}

datatype Out = Out(
  recommended_rail: seq<char>,
  per_tx_fee_usd: real,
  monthly_cost_usd: real,
  finality_sec: int,
  eligible_rails: seq<seq<char>>
)

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma MulNonneg(a: real, b: real)
  requires 0.0 <= a
  requires 0.0 <= b
  ensures 0.0 <= a * b
{
  MulLeMonoLeft(b, 0.0, a);
}

lemma MulLeMonoLeft(c: real, a: real, b: real)
  requires 0.0 <= c
  requires a <= b
  ensures c * a <= c * b
{
  assert c * b - c * a == c * (b - a);
  assert 0.0 <= c * (b - a);
}

lemma RoundNonneg(v: real, s: real)
  requires 0.0 <= v
  requires 0.0 < s
  ensures 0.0 <= RoundTo(v, s)
{
  reveal RoundTo();
  MulNonneg(v, s);
  FloorMono(0.5, v * s + 0.5);
  assert (0.5).Floor == 0;
}

lemma Round4Bounds(v: real)
  ensures RoundTo(v, 10000.0) - 1.0 / 20000.0 <= v
  ensures v <= RoundTo(v, 10000.0) + 1.0 / 20000.0
{
  reveal RoundTo();
  var m := (v * 10000.0 + 0.5).Floor;
  assert (m as real) <= v * 10000.0 + 0.5;
  assert v * 10000.0 + 0.5 < (m as real) + 1.0;
}

lemma Round2Bounds(v: real)
  ensures RoundTo(v, 100.0) - 1.0 / 200.0 <= v
  ensures v <= RoundTo(v, 100.0) + 1.0 / 200.0
{
  reveal RoundTo();
  var m := (v * 100.0 + 0.5).Floor;
  assert (m as real) <= v * 100.0 + 0.5;
  assert v * 100.0 + 0.5 < (m as real) + 1.0;
}

lemma FixNonneg(i: int, tier: int)
  requires 0 <= i < 5
  requires 0 <= tier < 3
  ensures 0.0 <= Fix(i, tier)
{
  if i == 0 {
    if tier == 0 { } else if tier == 1 { } else { }
  } else if i == 2 {
    if tier == 0 { } else if tier == 1 { } else { }
  } else if i == 3 {
    if tier == 0 { } else if tier == 1 { } else { }
  } else if i == 4 {
    if tier == 0 { } else if tier == 1 { } else { }
  }
}

lemma PerTxNonneg(i: int, amount: real, tier: int)
  requires 0 <= i < 5
  requires 0 <= tier < 3
  requires 0.0 < amount
  ensures 0.0 <= PerTx(i, amount, tier)
{
  FixNonneg(i, tier);
  if i == 1 {
    MulNonneg(amount, Pct(i));
  } else if i == 2 {
    MulNonneg(amount, Pct(i));
  } else if i == 4 {
    MulNonneg(amount, Pct(i));
  } else {
    MulNonneg(amount, Pct(i));
  }
}

lemma BetterIrrefl(i: int, amount: real, tier: int, payType: int, req: int, cb: int)
  ensures !Better(i, i, amount, tier, payType, req, cb)
{
}

lemma BetterTrans(a: int, b: int, c: int, amount: real, tier: int, payType: int, req: int, cb: int)
  requires Better(a, b, amount, tier, payType, req, cb)
  requires Better(b, c, amount, tier, payType, req, cb)
  ensures Better(a, c, amount, tier, payType, req, cb)
{
}

lemma BestPrefixBest(k: int, amount: real, tier: int, payType: int, req: int, cb: int)
  requires 1 <= k <= 5
  ensures var w := BestInPrefix(k, amount, tier, payType, req, cb);
          0 <= w < k && (forall j :: 0 <= j < k ==> !Better(j, w, amount, tier, payType, req, cb))
  decreases k
{
  if k > 1 {
    BestPrefixBest(k - 1, amount, tier, payType, req, cb);
    var w0 := BestInPrefix(k - 1, amount, tier, payType, req, cb);
    if Better(k - 1, w0, amount, tier, payType, req, cb) {
      forall j {:trigger Better(j, k - 1, amount, tier, payType, req, cb)} | 0 <= j < k
        ensures !Better(j, k - 1, amount, tier, payType, req, cb)
      {
        if j < k - 1 && Better(j, k - 1, amount, tier, payType, req, cb) {
          BetterTrans(j, k - 1, w0, amount, tier, payType, req, cb);
        }
      }
    }
  } else {
    BetterIrrefl(0, amount, tier, payType, req, cb);
  }
}

lemma WinEligibleIfAny(amount: real, tier: int, payType: int, req: int, cb: int)
  requires exists j :: 0 <= j < 5 && Elig(j, amount, payType, req)
  ensures Elig(WinIndex(amount, 0, payType, req, tier, cb), amount, payType, req)
{
  BestPrefixBest(5, amount, tier, payType, req, cb);
  var w := WinIndex(amount, 0, payType, req, tier, cb);
  var j :| 0 <= j < 5 && Elig(j, amount, payType, req);
  if !Elig(w, amount, payType, req) {
    assert Better(j, w, amount, tier, payType, req, cb);
  }
}

lemma WinScoreLeEligible(amount: real, tier: int, payType: int, req: int, cb: int)
  requires exists j :: 0 <= j < 5 && Elig(j, amount, payType, req)
  ensures forall j :: 0 <= j < 5 && Elig(j, amount, payType, req) ==>
            Score(WinIndex(amount, 0, payType, req, tier, cb), amount, tier, payType, req, cb)
            <= Score(j, amount, tier, payType, req, cb)
{
  BestPrefixBest(5, amount, tier, payType, req, cb);
  WinEligibleIfAny(amount, tier, payType, req, cb);
  var w := WinIndex(amount, 0, payType, req, tier, cb);
  forall j | 0 <= j < 5 && Elig(j, amount, payType, req)
    ensures Score(w, amount, tier, payType, req, cb) <= Score(j, amount, tier, payType, req, cb)
  {
    if Score(w, amount, tier, payType, req, cb) > Score(j, amount, tier, payType, req, cb) {
      assert Better(j, w, amount, tier, payType, req, cb);
    } else if Score(w, amount, tier, payType, req, cb) == Score(j, amount, tier, payType, req, cb) && w > j {
      assert Better(j, w, amount, tier, payType, req, cb);
    }
  }
}

lemma WinMinWhenNoneEligible(amount: real, tier: int, payType: int, req: int, cb: int)
  requires forall j :: 0 <= j < 5 ==> !Elig(j, amount, payType, req)
  ensures forall j :: 0 <= j < 5 ==>
            Score(WinIndex(amount, 0, payType, req, tier, cb), amount, tier, payType, req, cb)
            <= Score(j, amount, tier, payType, req, cb)
{
  BestPrefixBest(5, amount, tier, payType, req, cb);
  var w := WinIndex(amount, 0, payType, req, tier, cb);
  forall j | 0 <= j < 5
    ensures Score(w, amount, tier, payType, req, cb) <= Score(j, amount, tier, payType, req, cb)
  {
    if Score(w, amount, tier, payType, req, cb) > Score(j, amount, tier, payType, req, cb) {
      assert Better(j, w, amount, tier, payType, req, cb);
    } else if Score(w, amount, tier, payType, req, cb) == Score(j, amount, tier, payType, req, cb) && w > j {
      assert Better(j, w, amount, tier, payType, req, cb);
    }
  }
}

lemma WinIndexOptimal(amount: real, volume: int, payType: int, finalReq: int, gasTier: int, cbProfile: int)
  ensures (exists i :: 0 <= i < 5 && Elig(i, amount, payType, finalReq)) ==> Elig(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, payType, finalReq)
  ensures !(exists i :: 0 <= i < 5 && Elig(i, amount, payType, finalReq)) ==> (forall i :: 0 <= i < 5 ==> Score(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, gasTier, payType, finalReq, cbProfile) <= Score(i, amount, gasTier, payType, finalReq, cbProfile))
  ensures forall i :: 0 <= i < 5 ==> (Elig(i, amount, payType, finalReq) ==> Score(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, gasTier, payType, finalReq, cbProfile) <= Score(i, amount, gasTier, payType, finalReq, cbProfile))
{
  var anyElig := exists j :: 0 <= j < 5 && Elig(j, amount, payType, finalReq);
  if anyElig {
    WinEligibleIfAny(amount, gasTier, payType, finalReq, cbProfile);
    WinScoreLeEligible(amount, gasTier, payType, finalReq, cbProfile);
  } else {
    WinMinWhenNoneEligible(amount, gasTier, payType, finalReq, cbProfile);
  }
}

method TwinCompute(
  amount: real,
  volume: int,
  payType: int,
  finalReq: int,
  gasTier: int,
  cbProfile: int
) returns (o: Out)
  requires 0.0 < amount
  requires volume >= 0
  requires 0 <= payType < 4
  requires 0 <= finalReq < 5
  requires 0 <= gasTier < 3
  requires 0 <= cbProfile < 3
  // SPEC S1
  ensures o.recommended_rail == RailId(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile))
  // Replacement exact output equalities for the three parameter-only clauses.
  // SPEC S3
  ensures o.finality_sec == Finality(BestInPrefix(5, amount, gasTier, payType, finalReq, cbProfile), finalReq)
  // SPEC S4
  ensures o.eligible_rails == IdSeq(SortedEligible(5, amount, gasTier, payType, finalReq, cbProfile))
  // SPEC S5
  ensures o.per_tx_fee_usd == RoundTo(PerTx(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, gasTier), 10000.0)
  // SPEC S6
  ensures o.monthly_cost_usd == RoundTo(PerTx(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, gasTier) * (volume as real), 100.0)
  // SPEC S9
  ensures forall i :: 0 <= i < 5 ==> (Elig(i, amount, payType, finalReq) == EligCondition(i, amount, payType, finalReq))
  // SPEC S10
  ensures forall i :: 0 <= i < 5 ==> (Score(i, amount, gasTier, payType, finalReq, cbProfile) == PerTx(i, amount, gasTier) * 10.0 + (Finality(i, finalReq) as real) / 3600.0 + (if !Elig(i, amount, payType, finalReq) then 10000.0 else 0.0) + (if cbProfile == 2 && RiskNone(i) then -2.0 else 0.0))
  // Additional proven property.
  ensures 0.0 <= o.per_tx_fee_usd
  // Additional proven property.
  ensures 0.0 <= o.monthly_cost_usd
  // Bounds of exact round-half-up.
  ensures o.per_tx_fee_usd - 1.0 / 20000.0 <= PerTx(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, gasTier)
  ensures PerTx(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, gasTier) <= o.per_tx_fee_usd + 1.0 / 20000.0
  ensures o.monthly_cost_usd - 1.0 / 200.0 <= PerTx(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, gasTier) * (volume as real)
  ensures PerTx(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, gasTier) * (volume as real) <= o.monthly_cost_usd + 1.0 / 200.0
{
  var w := WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile);
  var anyElig := exists j :: 0 <= j < 5 && Elig(j, amount, payType, finalReq);
  if anyElig {
    WinScoreLeEligible(amount, gasTier, payType, finalReq, cbProfile);
  } else {
    WinMinWhenNoneEligible(amount, gasTier, payType, finalReq, cbProfile);
  }
  var pt := PerTx(w, amount, gasTier);
  assert pt == PerTx(w, amount, gasTier);
  var vol := volume as real;
  var pm := pt * vol;
  PerTxNonneg(w, amount, gasTier);
  RoundNonneg(pt, 10000.0);
  MulNonneg(pt, volume as real);
  RoundNonneg(pm, 100.0);
  Round4Bounds(pt);
  Round2Bounds(pm);
  assert RoundTo(pt, 10000.0) - 1.0/20000.0 <= pt;
  assert pt <= RoundTo(pt, 10000.0) + 1.0/20000.0;
  assert RoundTo(pt * (volume as real), 100.0) - 1.0/200.0 <= pt * (volume as real);
  assert pt * (volume as real) <= RoundTo(pt * (volume as real), 100.0) + 1.0/200.0;
  assert pm == PerTx(w, amount, gasTier) * (volume as real);
  assert w == WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile);
  var o2 := Out(RailId(w), RoundTo(pt, 10000.0), RoundTo(pm, 100.0),
                Finality(w, finalReq), EligibleIds(amount, volume, payType, finalReq, gasTier, cbProfile));
  assert o2.monthly_cost_usd == RoundTo(PerTx(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, gasTier) * (volume as real), 100.0);
  o := o2;
}

// Kernel-side defaulting and string classification, observable only through integer codes.
// Not supplied or empty takes the kernel default, and an unknown string takes its fallback.
function PayCode(s: seq<char>, supplied: bool): int
{
  if !supplied || |s| == 0 then 1
  else if s == "micropayment" then 0
  else if s == "retail" then 1
  else if s == "b2b" then 2
  else if s == "cross_border" then 3
  else 1
}

function FinCode(s: seq<char>, supplied: bool): int
{
  if !supplied || |s| == 0 then 1
  else if s == "instant" then 0
  else if s == "fast" then 1
  else if s == "minutes" then 2
  else if s == "hours" then 3
  else if s == "days" then 4
  else 4
}

function GasCode(s: seq<char>, supplied: bool): int
{
  if !supplied || |s| == 0 then 1
  else if s == "low" then 0
  else if s == "medium" then 1
  else if s == "high" then 2
  else 1
}

function CbCode(s: seq<char>, supplied: bool): int
{
  if !supplied || |s| == 0 then 1
  else if s == "low" then 0
  else if s == "medium" then 1
  else if s == "high" then 2
  else 1
}

// Raw-input entry point: the kernel applies its own defaults and enum fallbacks.
method TwinComputeRaw(
  amount_finite: bool,
  amount_val: real,
  vol_finite: bool,
  vol_val: int,
  pay_supplied: bool,
  pay: seq<char>,
  fin_supplied: bool,
  fin: seq<char>,
  gas_supplied: bool,
  gas: seq<char>,
  cb_supplied: bool,
  cb: seq<char>
) returns (ok: bool, o: Out)
{
  var amount := if amount_finite && amount_val != 0.0 then amount_val else 250.0;
  var volume := if vol_finite && vol_val != 0 then vol_val else 5000;
  if amount <= 0.0 || volume < 0 {
    ok := false;
    o := Out("", 0.0, 0.0, 0, []);
  } else {
    var payType := PayCode(pay, pay_supplied);
    var finalReq := FinCode(fin, fin_supplied);
    var gasTier := GasCode(gas, gas_supplied);
    var cbProfile := CbCode(cb, cb_supplied);
    assert 0 <= payType < 4;
    assert 0 <= finalReq < 5;
    assert 0 <= gasTier < 3;
    assert 0 <= cbProfile < 3;
    assert 0.0 < amount;
    assert 0 <= volume;
    ok := true;
    o := TwinCompute(amount, volume, payType, finalReq, gasTier, cbProfile);
  }
}

// Postcondition consumer: re-asserts every reconciled property from TwinCompute.
//
method TwinPostconditionConsumer(
  amount: real,
  volume: int,
  payType: int,
  finalReq: int,
  gasTier: int,
  cbProfile: int
)
  requires 0.0 < amount
  requires volume >= 0
  requires 0 <= payType < 4
  requires 0 <= finalReq < 5
  requires 0 <= gasTier < 3
  requires 0 <= cbProfile < 3
{
  var o := TwinCompute(amount, volume, payType, finalReq, gasTier, cbProfile);
  assert o.recommended_rail == RailId(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile));
  assert o.eligible_rails == IdSeq(SortedEligible(5, amount, gasTier, payType, finalReq, cbProfile));
  var w := WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile);
  assert w == WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile);
  assert o.eligible_rails == IdSeq(SortedEligible(5, amount, gasTier, payType, finalReq, cbProfile));
  assert o.monthly_cost_usd == RoundTo(PerTx(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, gasTier) * (volume as real), 100.0);
  assert o.monthly_cost_usd - 1.0 / 200.0 <= PerTx(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, gasTier) * (volume as real);
  assert PerTx(WinIndex(amount, volume, payType, finalReq, gasTier, cbProfile), amount, gasTier) * (volume as real) <= o.monthly_cost_usd + 1.0 / 200.0;
  WinIndexOptimal(amount, volume, payType, finalReq, gasTier, cbProfile);
  assert o.recommended_rail == RailId(w);
  assert (exists i :: 0 <= i < 5 && Elig(i, amount, payType, finalReq)) ==> Elig(w, amount, payType, finalReq);
  assert !(exists i :: 0 <= i < 5 && Elig(i, amount, payType, finalReq)) ==> (forall i :: 0 <= i < 5 ==> Score(w, amount, gasTier, payType, finalReq, cbProfile) <= Score(i, amount, gasTier, payType, finalReq, cbProfile));
  assert forall i :: 0 <= i < 5 ==> (Elig(i, amount, payType, finalReq) ==> Score(w, amount, gasTier, payType, finalReq, cbProfile) <= Score(i, amount, gasTier, payType, finalReq, cbProfile));
  assert o.per_tx_fee_usd == RoundTo(PerTx(w, amount, gasTier), 10000.0);
  assert o.finality_sec == Finality(w, finalReq);
  assert forall i :: 0 <= i < 5 ==> (Elig(i, amount, payType, finalReq) == EligCondition(i, amount, payType, finalReq));
  assert forall i :: 0 <= i < 5 ==> (Score(i, amount, gasTier, payType, finalReq, cbProfile) == PerTx(i, amount, gasTier) * 10.0 + (Finality(i, finalReq) as real) / 3600.0 + (if !Elig(i, amount, payType, finalReq) then 10000.0 else 0.0) + (if cbProfile == 2 && RiskNone(i) then -2.0 else 0.0));
  assert 0.0 <= o.per_tx_fee_usd;
  assert 0.0 <= o.monthly_cost_usd;
  assert o.per_tx_fee_usd - 1.0 / 20000.0 <= PerTx(w, amount, gasTier);
  assert PerTx(w, amount, gasTier) <= o.per_tx_fee_usd + 1.0 / 20000.0;
  assert forall i :: 0 <= i < 5 ==> Elig(i, amount, payType, finalReq) == (amount >= MinAmt(i) && amount <= MaxAmt(i) && (payType != 0 || SupportsMicro(i)) && (payType != 3 || SupportsCross(i)) && Finality(i, finalReq) <= FinalityLimit(finalReq));
}
