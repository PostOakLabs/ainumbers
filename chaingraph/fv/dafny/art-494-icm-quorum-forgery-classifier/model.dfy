// Target: art-494-icm-quorum-forgery-classifier
//
// Exact-real model of compute(pp). real = rationals; no float types anywhere.
// Dafny 4.11 has no real min/max/abs and no option<T>: MaxR/MinR are local and
// an unreachable colluding set is the int sentinel -1 (driver emits JS null).
// Round-to-cents is floor(v*S + 1/2)/S with S=100; FloorMono/Round2Mono prove
// its monotonicity. All SPEC clauses are the reconciled AGREED clauses.

function {:opaque} Round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function MaxR(a: real, b: real): real
{
  if a >= b then a else b
}

function MinR(a: real, b: real): real
{
  if a <= b then a else b
}

predicate AllNonneg(ws: seq<real>)
{
  forall i :: 0 <= i < |ws| ==> ws[i] >= 0.0
}

predicate MinPrefix(ws: seq<real>, k: int, total: real, q: real)
{
  forall m: int :: 0 <= m < k && m <= |ws| ==> Prefix(ws, m) * 100.0 < total * q
}

function {:opaque} QuorumMet(cum: real, total: real, q: real): bool
{
  cum * 100.0 >= total * q
}

lemma QuorumMetOf(cum: real, total: real, q: real)
  requires cum * 100.0 >= total * q
  ensures QuorumMet(cum, total, q)
{
  reveal QuorumMet();
}

lemma QuorumMetOut(o: Out, total: real, q: real, cum: real)
  requires o.colluding_stake_weight == cum
  requires o.total_stake_weight == total
  requires o.quorum_pct == q
  requires o.quorum_reachable ==> cum * 100.0 >= total * q
  ensures o.quorum_reachable ==> QuorumMet(o.colluding_stake_weight, o.total_stake_weight, o.quorum_pct)
{
  if o.quorum_reachable {
    QuorumMetOf(cum, total, q);
  }
}

function Prefix(ws: seq<real>, n: int): real
  requires 0 <= n <= |ws|
  decreases n
{
  if n == 0 then 0.0 else Prefix(ws, n - 1) + ws[n - 1]
}

function Hhi(ws: seq<real>, total: real, i: int): real
  requires total > 0.0
  requires 0 <= i <= |ws|
  decreases |ws| - i
{
  if i == |ws| then 0.0
  else (ws[i] / total) * (ws[i] / total) * 10000.0 + Hhi(ws, total, i + 1)
}

function {:opaque} FirstQuorum(ws: seq<real>, total: real, q: real, i: int): int
  requires 0 <= i <= |ws|
  decreases |ws| - i
{
  if i == |ws| then -1
  else if Prefix(ws, i + 1) * 100.0 >= total * q then i + 1
  else FirstQuorum(ws, total, q, i + 1)
}

datatype Out = Out(
  source_l1_label: seq<char>,
  message_class: seq<char>,
  quorum_pct: real,
  quorum_pct_valid: bool,
  min_colluding_floor: int,
  total_validators: int,
  total_stake_weight: real,
  min_colluding_validators: int,
  colluding_stake_weight: real,
  colluding_share_pct: real,
  stake_hhi: real,
  quorum_reachable: bool,
  meets_floor: bool
)

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma MulNonneg(a: real, b: real)
  requires a >= 0.0
  requires b >= 0.0
  ensures a * b >= 0.0
{
  assert a * b == b * a;
  MulLeMonoLeft(b, 0.0, a);
}

lemma MulLeMonoLeft(c: real, a: real, b: real)
  requires c >= 0.0
  requires a <= b
  ensures c * a <= c * b
{
  assert c * b - c * a == c * (b - a);
  assert c * (b - a) >= 0.0;
}

lemma MulPos(a: real, b: real)
  requires a > 0.0
  requires b > 0.0
  ensures a * b > 0.0
{
  assert a * b >= 0.0 by { MulNonneg(a, b); }
  assert a * b != 0.0;
}

lemma PrefixNonneg(ws: seq<real>, n: int)
  requires 0 <= n <= |ws|
  requires AllNonneg(ws)
  ensures Prefix(ws, n) >= 0.0
  decreases n
{
  if n > 0 {
    PrefixNonneg(ws, n - 1);
    assert Prefix(ws, n) == Prefix(ws, n - 1) + ws[n - 1];
    assert ws[n - 1] >= 0.0;
  }
}

lemma Round2Mono(a: real, b: real)
  requires a <= b
  ensures Round2(a) <= Round2(b)
{
  reveal Round2();
  assert a * 100.0 + 0.5 <= b * 100.0 + 0.5 by { MulLeMonoLeft(100.0, a, b); }
  FloorMono(a * 100.0 + 0.5, b * 100.0 + 0.5);
}

lemma Round2Zero()
  ensures Round2(0.0) == 0.0
{
  reveal Round2();
}

lemma FirstQuorumReaches(ws: seq<real>, total: real, q: real, i: int)
  requires 0 <= i <= |ws|
  requires AllNonneg(ws)
  requires total == Prefix(ws, |ws|)
  requires total > 0.0
  requires 0.0 < q <= 100.0
  requires Prefix(ws, i) * 100.0 < total * q
  ensures FirstQuorum(ws, total, q, i) != -1
  ensures i <= FirstQuorum(ws, total, q, i) <= |ws|
  decreases |ws| - i
{
  reveal FirstQuorum();
  if i == |ws| {
    MulLeMonoLeft(total, q, 100.0);
    assert total * q <= total * 100.0;
    assert false;
  } else {
    if Prefix(ws, i + 1) * 100.0 >= total * q {
    } else {
      FirstQuorumReaches(ws, total, q, i + 1);
    }
  }
}

lemma FirstQuorumSpec(ws: seq<real>, total: real, q: real, i: int)
  requires 0 <= i <= |ws|
  requires AllNonneg(ws)
  requires total == Prefix(ws, |ws|)
  requires total > 0.0
  requires 0.0 < q <= 100.0
  requires Prefix(ws, i) * 100.0 < total * q
  ensures i <= FirstQuorum(ws, total, q, i) <= |ws|
  ensures Prefix(ws, FirstQuorum(ws, total, q, i)) * 100.0 >= total * q
  ensures forall m: int :: i <= m < FirstQuorum(ws, total, q, i) ==> Prefix(ws, m) * 100.0 < total * q
  decreases |ws| - i
{
  reveal FirstQuorum();
  FirstQuorumReaches(ws, total, q, i);
  if i == |ws| {
    assert false;
  } else if Prefix(ws, i + 1) * 100.0 >= total * q {
  } else {
    FirstQuorumSpec(ws, total, q, i + 1);
    assert FirstQuorum(ws, total, q, i) == FirstQuorum(ws, total, q, i + 1);
  }
}

method TwinCompute(
  weights: seq<real>,
  q: real,
  floorN: int,
  lbl: seq<char>,
  mclass: seq<char>
) returns (o: Out)
  requires AllNonneg(weights)
  requires floorN >= 0
  // SPEC S1
  ensures o.quorum_pct_valid == (o.quorum_pct > 0.0 && o.quorum_pct <= 100.0)
  // SPEC S2
  ensures o.total_validators == |weights| && o.min_colluding_floor == floorN
  // SPEC S3
  ensures o.total_stake_weight == Prefix(weights, |weights|) && o.total_stake_weight >= 0.0
  // SPEC S4
  ensures !o.quorum_reachable ==> (o.min_colluding_validators == -1 && o.colluding_stake_weight == 0.0 && o.colluding_share_pct == 0.0 && !o.meets_floor)
  // SPEC S5
  ensures o.quorum_reachable ==> (o.total_stake_weight > 0.0 && 1 <= o.min_colluding_validators <= o.total_validators)
  // SPEC S6
  ensures o.quorum_reachable ==> QuorumMet(o.colluding_stake_weight, o.total_stake_weight, o.quorum_pct)
  // SPEC S6B
  ensures o.quorum_reachable ==> MinPrefix(weights, o.min_colluding_validators, o.total_stake_weight, o.quorum_pct)
  // SPEC S7
  ensures o.quorum_reachable ==> o.colluding_share_pct == Round2((o.colluding_stake_weight / o.total_stake_weight) * 100.0)
  // SPEC S8
  ensures o.total_stake_weight > 0.0 ==> o.stake_hhi == Round2(Hhi(weights, o.total_stake_weight, 0))
  // SPEC S9
  ensures o.meets_floor == (o.quorum_reachable && o.min_colluding_validators >= o.min_colluding_floor)
  // SPEC S10
  ensures o.quorum_pct_valid && o.total_validators > 0 && o.total_stake_weight > 0.0 ==> o.quorum_reachable
  // CANDIDATE S11
  ensures o.quorum_reachable ==> o.min_colluding_validators == FirstQuorum(weights, o.total_stake_weight, o.quorum_pct, 0)
{
  var total := Prefix(weights, |weights|);
  var qvalid := q > 0.0 && q <= 100.0;
  var reachable := false;
  var k: int := -1;
  var cum: real := 0.0;
  PrefixNonneg(weights, |weights|);
  assert total >= 0.0;
  if qvalid && |weights| > 0 && total > 0.0 {
    assert Prefix(weights, 0) * 100.0 < total * q by {
      MulPos(total, q);
    }
    FirstQuorumReaches(weights, total, q, 0);
    k := FirstQuorum(weights, total, q, 0);
    FirstQuorumSpec(weights, total, q, 0);
    assert k != -1;
    assert 0 <= k <= |weights|;
    reachable := true;
    cum := Prefix(weights, k);
    assert cum * 100.0 >= total * q;
    assert MinPrefix(weights, k, total, q);
    assert 1 <= k by {
      if k == 0 {
        assert Prefix(weights, 0) == 0.0;
        assert 0.0 >= total * q;
        assert false;
      }
    }
  }
  assert reachable ==> (cum * 100.0 >= total * q && MinPrefix(weights, k, total, q));
  var share: real := 0.0;
  if reachable {
    share := Round2((cum / total) * 100.0);
  }
  var hhi: real := 0.0;
  if total > 0.0 {
    hhi := Round2(Hhi(weights, total, 0));
  }
  var meets := reachable && k >= floorN;
  o := Out(lbl, mclass, q, qvalid, floorN, |weights|, total, k, cum, share, hhi, reachable, meets);
  QuorumMetOut(o, total, q, cum);
}

method AssertS1(weights: seq<real>, q: real, floorN: int, lbl: seq<char>, mclass: seq<char>)
  requires AllNonneg(weights)
  requires floorN >= 0
{
  var o := TwinCompute(weights, q, floorN, lbl, mclass);
  assert o.quorum_pct_valid == (o.quorum_pct > 0.0 && o.quorum_pct <= 100.0);
}

method AssertS2(weights: seq<real>, q: real, floorN: int, lbl: seq<char>, mclass: seq<char>)
  requires AllNonneg(weights)
  requires floorN >= 0
{
  var o := TwinCompute(weights, q, floorN, lbl, mclass);
  assert o.total_validators == |weights| && o.min_colluding_floor == floorN;
}

method AssertS3(weights: seq<real>, q: real, floorN: int, lbl: seq<char>, mclass: seq<char>)
  requires AllNonneg(weights)
  requires floorN >= 0
{
  var o := TwinCompute(weights, q, floorN, lbl, mclass);
  assert o.total_stake_weight == Prefix(weights, |weights|) && o.total_stake_weight >= 0.0;
}

method AssertS4(weights: seq<real>, q: real, floorN: int, lbl: seq<char>, mclass: seq<char>)
  requires AllNonneg(weights)
  requires floorN >= 0
{
  var o := TwinCompute(weights, q, floorN, lbl, mclass);
  assert !o.quorum_reachable ==> (o.min_colluding_validators == -1 && o.colluding_stake_weight == 0.0 && o.colluding_share_pct == 0.0 && !o.meets_floor);
}

method AssertS5(weights: seq<real>, q: real, floorN: int, lbl: seq<char>, mclass: seq<char>)
  requires AllNonneg(weights)
  requires floorN >= 0
{
  var o := TwinCompute(weights, q, floorN, lbl, mclass);
  assert o.quorum_reachable ==> (o.total_stake_weight > 0.0 && 1 <= o.min_colluding_validators <= o.total_validators);
}

method AssertS6(weights: seq<real>, q: real, floorN: int, lbl: seq<char>, mclass: seq<char>)
  requires AllNonneg(weights)
  requires floorN >= 0
{
  var o := TwinCompute(weights, q, floorN, lbl, mclass);
  assert o.quorum_reachable ==> QuorumMet(o.colluding_stake_weight, o.total_stake_weight, o.quorum_pct);
}

method AssertS7(weights: seq<real>, q: real, floorN: int, lbl: seq<char>, mclass: seq<char>)
  requires AllNonneg(weights)
  requires floorN >= 0
{
  var o := TwinCompute(weights, q, floorN, lbl, mclass);
  assert o.quorum_reachable ==> o.colluding_share_pct == Round2((o.colluding_stake_weight / o.total_stake_weight) * 100.0);
}

method AssertS8(weights: seq<real>, q: real, floorN: int, lbl: seq<char>, mclass: seq<char>)
  requires AllNonneg(weights)
  requires floorN >= 0
{
  var o := TwinCompute(weights, q, floorN, lbl, mclass);
  assert o.total_stake_weight > 0.0 ==> o.stake_hhi == Round2(Hhi(weights, o.total_stake_weight, 0));
}

method AssertS9(weights: seq<real>, q: real, floorN: int, lbl: seq<char>, mclass: seq<char>)
  requires AllNonneg(weights)
  requires floorN >= 0
{
  var o := TwinCompute(weights, q, floorN, lbl, mclass);
  assert o.meets_floor == (o.quorum_reachable && o.min_colluding_validators >= o.min_colluding_floor);
}

method AssertS10(weights: seq<real>, q: real, floorN: int, lbl: seq<char>, mclass: seq<char>)
  requires AllNonneg(weights)
  requires floorN >= 0
{
  var o := TwinCompute(weights, q, floorN, lbl, mclass);
  assert o.quorum_pct_valid && o.total_validators > 0 && o.total_stake_weight > 0.0 ==> o.quorum_reachable;
}

method AssertS11(weights: seq<real>, q: real, floorN: int, lbl: seq<char>, mclass: seq<char>)
  requires AllNonneg(weights)
  requires floorN >= 0
{
  var o := TwinCompute(weights, q, floorN, lbl, mclass);
  assert o.quorum_reachable ==> o.min_colluding_validators == FirstQuorum(weights, o.total_stake_weight, o.quorum_pct, 0);
}

lemma Round2MonotonicityWitness(a: real, b: real)
  requires a <= b
  ensures Round2(a) <= Round2(b)
{
  Round2Mono(a, b);
}

// Restates every proved property of TwinCompute.
method AssertEveryProperty(weights: seq<real>, q: real, floorN: int, lbl: seq<char>, mclass: seq<char>)
  requires AllNonneg(weights)
  requires floorN >= 0
{
  var o := TwinCompute(weights, q, floorN, lbl, mclass);
  assert o.quorum_pct_valid == (o.quorum_pct > 0.0 && o.quorum_pct <= 100.0);
  assert o.total_validators == |weights| && o.min_colluding_floor == floorN;
  assert o.total_stake_weight == Prefix(weights, |weights|) && o.total_stake_weight >= 0.0;
  assert !o.quorum_reachable ==> (o.min_colluding_validators == -1 && o.colluding_stake_weight == 0.0 && o.colluding_share_pct == 0.0 && !o.meets_floor);
  assert o.quorum_reachable ==> (o.total_stake_weight > 0.0 && 1 <= o.min_colluding_validators <= o.total_validators);
  assert o.quorum_reachable ==> QuorumMet(o.colluding_stake_weight, o.total_stake_weight, o.quorum_pct);
  assert o.quorum_reachable ==> MinPrefix(weights, o.min_colluding_validators, o.total_stake_weight, o.quorum_pct);
  assert o.quorum_reachable ==> o.colluding_share_pct == Round2((o.colluding_stake_weight / o.total_stake_weight) * 100.0);
  assert o.total_stake_weight > 0.0 ==> o.stake_hhi == Round2(Hhi(weights, o.total_stake_weight, 0));
  assert o.meets_floor == (o.quorum_reachable && o.min_colluding_validators >= o.min_colluding_floor);
  assert o.quorum_pct_valid && o.total_validators > 0 && o.total_stake_weight > 0.0 ==> o.quorum_reachable;
  assert o.quorum_reachable ==> o.min_colluding_validators == FirstQuorum(weights, o.total_stake_weight, o.quorum_pct, 0);
}
