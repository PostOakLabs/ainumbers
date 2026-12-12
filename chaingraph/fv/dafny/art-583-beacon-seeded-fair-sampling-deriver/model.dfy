// Target: art-583-beacon-seeded-fair-sampling-deriver
// Mechanical proof model; no human wrote the spec.
//
// SCOPE. SHA-256 and HMAC-SHA256 are NOT modelled: a hash function has no
// Dafny model worth writing, and the kernel pins that layer with its own
// known-answer self-check vectors. What is modelled is the decision logic:
//   (a) the eight input checks that decide INDETERMINATE versus DERIVED;
//   (b) the rejection-sampling walk over a candidate stream: no replacement,
//       stop at sample_size, hard cap at item_count * 10.
// The candidate stream `cand` is a driver input: the driver runs the inlined
// HMAC and reduces each draw mod item_count, exactly as kernel.mjs:560-562 does.
// Every accept, reject, and stop decision over that stream is decided here.
//
// NOT MODELLED HERE: the seed_hex / per-draw hmac_hex strings, the mod-reduction
// itself, the reason message texts, and every echo field.

datatype Out = Out(
  reason_count: int,
  verdict_derived: bool,
  selected: seq<int>,
  accepted: seq<bool>,
  draws_used: int
)

// --- input validation (kernel.mjs:515-531) -----------------------------------

predicate validSource(s: seq<char>)
{
  s == "drand_quicknet" || s == "nistir_8213"
}

predicate validAlg(s: seq<char>)
{
  s == "hmac-drbg-sha256-v1"
}

// One count per failed check, in the kernel's own order. The last check is
// guarded by item_count > 0, so a zero item_count raises one reason, not two.
function reasonCount(bs: seq<char>, br: seq<char>, rr: seq<char>, mh: seq<char>, alg: seq<char>, ic: int, ss: int): int
{
  (if validSource(bs) then 0 else 1)
  + (if |br| == 0 then 1 else 0)
  + (if |rr| == 0 then 1 else 0)
  + (if |mh| == 0 then 1 else 0)
  + (if validAlg(alg) then 0 else 1)
  + (if ic > 0 then 0 else 1)
  + (if ss > 0 then 0 else 1)
  + (if ic > 0 && ss > ic then 1 else 0)
}

lemma ReasonCountNonneg(bs: seq<char>, br: seq<char>, rr: seq<char>, mh: seq<char>, alg: seq<char>, ic: int, ss: int)
  ensures 0 <= reasonCount(bs, br, rr, mh, alg, ic, ss)
{
}

// --- sequence helpers, recursing on the LAST element so that appending one
// --- element unfolds in a single step --------------------------------------

function memberOf(s: seq<int>, x: int): bool
  decreases |s|
{
  if |s| == 0 then false
  else if s[|s| - 1] == x then true
  else memberOf(s[..|s| - 1], x)
}

predicate distinct(s: seq<int>)
  decreases |s|
{
  |s| == 0 || (!memberOf(s[..|s| - 1], s[|s| - 1]) && distinct(s[..|s| - 1]))
}

function countTrue(s: seq<bool>): int
  decreases |s|
{
  if |s| == 0 then 0
  else (if s[|s| - 1] then 1 else 0) + countTrue(s[..|s| - 1])
}

lemma MemberAppend(s: seq<int>, c: int, x: int)
  ensures memberOf(s + [c], x) == (x == c || memberOf(s, x))
{
}

lemma DistinctAppend(s: seq<int>, c: int)
  requires distinct(s)
  requires !memberOf(s, c)
  ensures distinct(s + [c])
{
}

lemma CountTrueLe(s: seq<bool>)
  decreases |s|
  ensures 0 <= countTrue(s) <= |s|
{
  if |s| > 0 {
    CountTrueLe(s[..|s| - 1]);
  }
}

lemma CountTrueAppend(s: seq<bool>, b: bool)
  ensures countTrue(s + [b]) == countTrue(s) + (if b then 1 else 0)
{
}

lemma MemberOfNonempty(s: seq<int>, x: int)
  requires memberOf(s, x)
  ensures |s| > 0
{
}

lemma CountTruePos(s: seq<bool>)
  requires |s| > 0
  requires s[0]
  ensures countTrue(s) >= 1
  decreases |s|
{
  if |s| > 1 {
    CountTruePos(s[..|s| - 1]);
  }
}

// --- the rejection-sampling walk (kernel.mjs:559-567) -----------------------
// limit is the kernel's MAX_DRAWS = item_count * 10. target is sample_size.

method Walk(cand: seq<int>, limit: int, target: int) returns (sel: seq<int>, acc: seq<bool>)
  requires 0 <= limit <= |cand|
  requires target >= 0
  ensures |acc| <= limit
  ensures |sel| <= target
  ensures |sel| == target || |acc| == limit
  ensures distinct(sel)
  ensures |sel| == countTrue(acc)
  ensures |sel| <= |acc|
  ensures forall j :: 0 <= j < |acc| ==> memberOf(sel, cand[j])
  ensures |acc| > 0 ==> acc[0]
  ensures |acc| > 0 ==> countTrue(acc[..|acc| - 1]) < target
  ensures |sel| > 0 ==> sel[0] == cand[0]
{
  sel := [];
  acc := [];
  var i := 0;
  while i < limit && |sel| < target
    invariant 0 <= i <= limit
    invariant |acc| == i
    invariant |sel| <= target
    invariant distinct(sel)
    invariant |sel| == countTrue(acc)
    invariant forall j :: 0 <= j < i ==> memberOf(sel, cand[j])
    invariant i > 0 ==> |sel| > 0
    invariant |acc| > 0 ==> acc[0]
    invariant |acc| > 0 ==> countTrue(acc[..|acc| - 1]) < target
    invariant |sel| > 0 ==> sel[0] == cand[0]
    decreases limit - i
  {
    var c := cand[i];
    assert countTrue(acc) < target;
    if memberOf(sel, c) {
      // rejected: the candidate is already in the selection, the walk moves on
      MemberOfNonempty(sel, c);
      CountTrueLe(acc);
      assert |sel| > 0;
      assert countTrue(acc) > 0;
      assert |acc| > 0;
      CountTrueAppend(acc, false);
      acc := acc + [false];
    } else {
      if |sel| == 0 {
        assert i == 0;
        assert sel == [];
        assert c == cand[0];
      }
      DistinctAppend(sel, c);
      CountTrueAppend(acc, true);
      sel := sel + [c];
      acc := acc + [true];
    }
    i := i + 1;
  }
  CountTrueLe(acc);
}

method TwinCompute(
  beacon_source: seq<char>,
  beacon_round: seq<char>,
  beacon_randomness: seq<char>,
  item_manifest_hash: seq<char>,
  algorithm_id: seq<char>,
  item_count: int,
  sample_size: int,
  cand: seq<int>
) returns (o: Out)
  requires item_count >= 0
  requires sample_size >= 0
  requires |cand| == item_count * 10
  // SPEC S1
  ensures o.reason_count == reasonCount(beacon_source, beacon_round, beacon_randomness, item_manifest_hash, algorithm_id, item_count, sample_size)
  // SPEC S2
  ensures o.reason_count >= 0
  // SPEC S3
  ensures o.verdict_derived == (o.reason_count == 0 && |o.selected| == sample_size)
  // SPEC S4
  ensures o.reason_count > 0 ==> |o.selected| == 0
  // SPEC S5
  ensures o.reason_count > 0 ==> |o.accepted| == 0
  // SPEC S6
  ensures o.draws_used == |o.accepted|
  // SPEC S7
  ensures distinct(o.selected)
  // SPEC S8
  ensures |o.selected| == countTrue(o.accepted)
  // SPEC S9
  ensures |o.selected| <= |o.accepted|
  // SPEC S10
  ensures |o.selected| <= sample_size
  // SPEC S11
  ensures o.reason_count == 0 ==> (|o.selected| == sample_size || o.draws_used == item_count * 10)
  // SPEC S12
  ensures o.draws_used <= item_count * 10
  // SPEC S13
  ensures forall j :: 0 <= j < |o.accepted| ==> memberOf(o.selected, cand[j])
  // SPEC S14
  ensures (o.verdict_derived == false && o.reason_count == 0) ==> o.draws_used == item_count * 10
  // Added S15
  ensures |o.accepted| > 0 ==> o.accepted[0]
  // Added S16
  ensures |o.accepted| > 0 ==> countTrue(o.accepted[..|o.accepted| - 1]) < sample_size
  // Added S17
  ensures |o.selected| > 0 ==> o.selected[0] == cand[0]
{
  ReasonCountNonneg(beacon_source, beacon_round, beacon_randomness, item_manifest_hash, algorithm_id, item_count, sample_size);
  var rc := reasonCount(beacon_source, beacon_round, beacon_randomness, item_manifest_hash, algorithm_id, item_count, sample_size);
  var limit := item_count * 10;
  if rc > 0 {
    o := Out(rc, false, [], [], 0);
  } else {
    var sel, acc := Walk(cand, limit, sample_size);
    o := Out(rc, |sel| == sample_size, sel, acc, |acc|);
  }
}

method AssertSpec(
  beacon_source: seq<char>,
  beacon_round: seq<char>,
  beacon_randomness: seq<char>,
  item_manifest_hash: seq<char>,
  algorithm_id: seq<char>,
  item_count: int,
  sample_size: int,
  cand: seq<int>
)
  requires item_count >= 0
  requires sample_size >= 0
  requires |cand| == item_count * 10
{
  var o := TwinCompute(beacon_source, beacon_round, beacon_randomness, item_manifest_hash, algorithm_id, item_count, sample_size, cand);
  assert o.reason_count == reasonCount(beacon_source, beacon_round, beacon_randomness, item_manifest_hash, algorithm_id, item_count, sample_size);
  assert o.reason_count >= 0;
  assert o.verdict_derived == (o.reason_count == 0 && |o.selected| == sample_size);
  assert o.reason_count > 0 ==> |o.selected| == 0;
  assert o.reason_count > 0 ==> |o.accepted| == 0;
  assert o.draws_used == |o.accepted|;
  assert distinct(o.selected);
  assert |o.selected| == countTrue(o.accepted);
  assert |o.selected| <= |o.accepted|;
  assert |o.selected| <= sample_size;
  assert o.reason_count == 0 ==> (|o.selected| == sample_size || o.draws_used == item_count * 10);
  assert o.draws_used <= item_count * 10;
  assert forall j :: 0 <= j < |o.accepted| ==> memberOf(o.selected, cand[j]);
  assert (o.verdict_derived == false && o.reason_count == 0) ==> o.draws_used == item_count * 10;

  // Concrete edge: no draws allowed at all. The walk consumes nothing and the
  // verdict is INDETERMINATE because the sample cannot be filled.
  var none: seq<int> := [];
  var z := TwinCompute("drand_quicknet", "1", "ab", "sha256:cd", "hmac-drbg-sha256-v1", 0, 1, none);
  assert z.draws_used == 0;
  assert |z.selected| == 0;
  assert z.reason_count > 0;
  assert z.verdict_derived == false;

  // Concrete edge: a ten-draw stream of sevens with item_count 1 and
  // sample_size 1. The first draw is accepted and the walk stops at once.
  var two: seq<int> := seq(10, i => 7);
  var w := TwinCompute("nistir_8213", "r1", "cd", "manifest", "hmac-drbg-sha256-v1", 1, 1, two);
  assert w.reason_count == 0;
  assert two[0] == 7;
  assert |w.accepted| == 0 || w.accepted[0];
  if |w.accepted| > 1 {
    var pre := w.accepted[..|w.accepted| - 1];
    assert |pre| > 0;
    assert pre[0] == w.accepted[0];
    assert pre[0];
    CountTruePos(pre);
    assert countTrue(pre) >= 1;
    assert countTrue(pre) < 1;
    assert false;
  }
  assert |w.accepted| <= 1;
  assert w.draws_used <= 1;
  assert |w.selected| == 1;
  CountTrueLe(w.accepted);
  assert countTrue(w.accepted) == 1;
  assert |w.accepted| >= 1;
  assert |w.accepted| == 1;
  assert w.selected[0] == two[0];
  assert w.selected[0] == 7;
  assert w.accepted[0];
  assert w.selected == [w.selected[0]];
  assert w.accepted == [w.accepted[0]];
  assert w.verdict_derived == (w.reason_count == 0 && |w.selected| == 1);
  assert w.draws_used == 1;
  assert |w.selected| == 1;
  assert w.selected == [7];
  assert w.accepted == [true];
  assert w.verdict_derived;
}
