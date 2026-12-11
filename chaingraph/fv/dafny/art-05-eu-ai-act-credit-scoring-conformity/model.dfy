// Target: art-05-eu-ai-act-credit-scoring-conformity
// Mechanical proof model; no human wrote the spec.
// Mechanical proof model; no human wrote the spec.
//
// Model of compute(pp) over exact reals. Dafny `real` is the rationals: money,
// rates, approvals, gaps and the 0.80 / 5 / 10 thresholds are `real`;
// counters are `int`; strings are `seq<char>`. NO float types.
//
// The kernel's per-characteristic group list is encoded with three slots per
// characteristic (h0/h1/h2 = slot present with a non-empty label); this is the
// model's stated bound (spec R2). A slot that is absent contributes nothing,
// exactly like a group whose label/approval is missing in the kernel.
// Math.round(v*S)/S is floor(v*S + 1/2)/S over exact rationals (values are
// non-negative: scores, gaps, ratios).
// Clause ids: SPEC S1-S17 (see spec-reconciled.md).

const INF: real := 100000000000000000000.0
const NEG_INF: real := -100000000000000000000.0
const DIR_THRESHOLD: real := 0.80
const EO_GAP: real := 5.0
const DP_GAP: real := 10.0
const DEADLINE: seq<char> := "2027-12-02"
const FRAMEWORK: seq<char> := "EU AI Act (Regulation (EU) 2024/1689) — Annex III Part 5(b)"

datatype Group = Group(lab: seq<char>, approval: real, tpr: real, fpr: real, hasTpr: bool, hasFpr: bool)

datatype Char = Char(name: seq<char>, g0: Group, g1: Group, g2: Group, h0: bool, h1: bool, h2: bool)

datatype BRes = BRes(name: seq<char>, skipped: bool, dir: real, dirFail: bool,
                    tprGap: real, tprFail: bool, fprGap: real, fprFail: bool,
                    dpFail: bool, anyFail: bool)

datatype Out = Out(determination: seq<char>, biasResults: seq<BRes>, dataPct: int, artPct: int,
                  failCount: int, deadline: seq<char>, framework: seq<char>)

// ---------------------------------------------------------------- rounding

function round2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }
function round4(v: real): real { ((v * 10000.0 + 0.5).Floor as real) / 10000.0 }
function pctOf(v: real): int { (v * 100.0 + 0.5).Floor }

// ------------------------------------------------------------ checklist math

function totW(w: seq<int>, i: int): int
  requires i >= 0 && i <= |w|
  decreases |w| - i
{
  if i >= |w| then 0 else w[i] + totW(w, i + 1)
}

function earnedW(w: seq<int>, a: seq<int>, i: int): int
  requires i >= 0 && i <= |w| && i <= |a|
  decreases |w| - i
{
  if i >= |w| || i >= |a| then 0
  else (if a[i] == 1 then w[i] else 0) + earnedW(w, a, i + 1)
}

function scoreOf(w: seq<int>, a: seq<int>): real
{
  if totW(w, 0) > 0 then (earnedW(w, a, 0) as real) / (totW(w, 0) as real) else 1.0
}

function pctW(w: seq<int>, a: seq<int>): int { pctOf(scoreOf(w, a)) }

function missing(w: seq<int>, a: seq<int>, i: int): int
  requires i >= 0 && i <= |w|
  decreases |w| - i
{
  if i >= |w| then 0
  else (if i < |a| && a[i] == 2 then 1 else 0) + missing(w, a, i + 1)
}

function highWeightFail(w: seq<int>, a: seq<int>, i: int): bool
  requires i >= 0 && i <= |w|
  decreases |w| - i
{
  if i >= |w| then false
  else (w[i] > 1 && i < |a| && a[i] == 2) || highWeightFail(w, a, i + 1)
}

// ------------------------------------------------------------ bias helpers

function grp(c: Char, i: int): Group {
  match i {
    case 0 => c.g0
    case 1 => c.g1
    case _ => c.g2
  }
}

function validSlot(c: Char, i: int): bool {
  match i {
    case 0 => c.h0 && |c.g0.lab| > 0
    case 1 => c.h1 && |c.g1.lab| > 0
    case _ => c.h2 && |c.g2.lab| > 0
  }
}

function apprAt(c: Char, i: int): real { grp(c, i).approval }
function tprAt(c: Char, i: int): real { grp(c, i).tpr }
function fprAt(c: Char, i: int): real { grp(c, i).fpr }
function hasTprAt(c: Char, i: int): bool { validSlot(c, i) && grp(c, i).hasTpr }
function hasFprAt(c: Char, i: int): bool { validSlot(c, i) && grp(c, i).hasFpr }

function nValid(c: Char): int {
  (if validSlot(c, 0) then 1 else 0) + (if validSlot(c, 1) then 1 else 0) + (if validSlot(c, 2) then 1 else 0)
}

function nTpr(c: Char): int {
  (if hasTprAt(c, 0) then 1 else 0) + (if hasTprAt(c, 1) then 1 else 0) + (if hasTprAt(c, 2) then 1 else 0)
}

function nFpr(c: Char): int {
  (if hasFprAt(c, 0) then 1 else 0) + (if hasFprAt(c, 1) then 1 else 0) + (if hasFprAt(c, 2) then 1 else 0)
}

function min2r(a: real, b: real): real { if a < b then a else b }
function max2r(a: real, b: real): real { if a > b then a else b }

function minAppr(c: Char): real {
  min2r(min2r(if validSlot(c, 0) then apprAt(c, 0) else INF, if validSlot(c, 1) then apprAt(c, 1) else INF),
        if validSlot(c, 2) then apprAt(c, 2) else INF)
}

function maxAppr(c: Char): real {
  max2r(max2r(if validSlot(c, 0) then apprAt(c, 0) else NEG_INF, if validSlot(c, 1) then apprAt(c, 1) else NEG_INF),
        if validSlot(c, 2) then apprAt(c, 2) else NEG_INF)
}

function minTpr(c: Char): real {
  min2r(min2r(if hasTprAt(c, 0) then tprAt(c, 0) else INF, if hasTprAt(c, 1) then tprAt(c, 1) else INF),
        if hasTprAt(c, 2) then tprAt(c, 2) else INF)
}

function maxTpr(c: Char): real {
  max2r(max2r(if hasTprAt(c, 0) then tprAt(c, 0) else NEG_INF, if hasTprAt(c, 1) then tprAt(c, 1) else NEG_INF),
        if hasTprAt(c, 2) then tprAt(c, 2) else NEG_INF)
}

function minFpr(c: Char): real {
  min2r(min2r(if hasFprAt(c, 0) then fprAt(c, 0) else INF, if hasFprAt(c, 1) then fprAt(c, 1) else INF),
        if hasFprAt(c, 2) then fprAt(c, 2) else INF)
}

function maxFpr(c: Char): real {
  max2r(max2r(if hasFprAt(c, 0) then fprAt(c, 0) else NEG_INF, if hasFprAt(c, 1) then fprAt(c, 1) else NEG_INF),
        if hasFprAt(c, 2) then fprAt(c, 2) else NEG_INF)
}

// ------------------------------------------------------------ per-characteristic result

function dval(c: Char): real {
  if nValid(c) < 2 then 0.0
  else if maxAppr(c) > 0.0 then round4(minAppr(c) / maxAppr(c)) else 1.0
}

function dpval(c: Char): real {
  if nValid(c) < 2 then 0.0 else round2(maxAppr(c) - minAppr(c))
}

function tgval(c: Char): real {
  if nValid(c) < 2 then 0.0
  else if nTpr(c) >= 2 then round2(maxTpr(c) - minTpr(c)) else 0.0
}

function fgval(c: Char): real {
  if nValid(c) < 2 then 0.0
  else if nFpr(c) >= 2 then round2(maxFpr(c) - minFpr(c)) else 0.0
}

// Unrounded values: the kernel decides every fail flag on the exact ratio/gap
// and rounds only for the emitted numbers (kernel.mjs:65-84).
function dRaw(c: Char): real {
  if nValid(c) < 2 then 0.0
  else if maxAppr(c) > 0.0 then minAppr(c) / maxAppr(c) else 1.0
}

function dpRaw(c: Char): real { if nValid(c) < 2 then 0.0 else maxAppr(c) - minAppr(c) }

function tprRaw(c: Char): real { if nTpr(c) >= 2 then maxTpr(c) - minTpr(c) else 0.0 }
function fprRaw(c: Char): real { if nFpr(c) >= 2 then maxFpr(c) - minFpr(c) else 0.0 }

function dfval(c: Char): bool {
  nValid(c) >= 2 && dRaw(c) < DIR_THRESHOLD
}

function tfval(c: Char): bool {
  nValid(c) >= 2 && nTpr(c) >= 2 && tprRaw(c) > EO_GAP
}

function ffval(c: Char): bool {
  nValid(c) >= 2 && nFpr(c) >= 2 && fprRaw(c) > EO_GAP
}

function dpfval(c: Char): bool {
  nValid(c) >= 2 && dpRaw(c) > DP_GAP
}

function anyfailval(c: Char): bool { dfval(c) || tfval(c) || ffval(c) }

function bres(c: Char): BRes {
  BRes(c.name, nValid(c) < 2, dval(c), dfval(c), tgval(c), tfval(c), fgval(c), ffval(c), dpfval(c), anyfailval(c))
}

function charFailCount(b: BRes): int {
  if b.skipped then 0
  else (if b.dirFail then 1 else 0) + (if b.tprFail then 1 else 0) + (if b.fprFail then 1 else 0)
       + (if b.dpFail && !b.dirFail then 1 else 0)
}

function allBres(cs: seq<Char>): seq<BRes> {
  if |cs| == 0 then [] else [bres(cs[0])] + allBres(cs[1..])
}

function anyFailChars(cs: seq<Char>): bool {
  if |cs| == 0 then false else (!bres(cs[0]).skipped && bres(cs[0]).anyFail) || anyFailChars(cs[1..])
}

function failCountChars(cs: seq<Char>): int {
  if |cs| == 0 then 0 else charFailCount(bres(cs[0])) + failCountChars(cs[1..])
}

lemma allBresLen(cs: seq<Char>)
  ensures |allBres(cs)| == |cs|
  decreases |cs|
{
  if |cs| > 0 {
    allBresLen(cs[1..]);
  }
}

// ------------------------------------------------------------ bres specification

function bresSpec(c: Char): bool {
  (bres(c).skipped <==> nValid(c) < 2) &&
  (bres(c).skipped ==> (!bres(c).anyFail && !bres(c).dirFail && !bres(c).tprFail
                        && !bres(c).fprFail && !bres(c).dpFail)) &&
  (!bres(c).skipped ==> bres(c).dir == (if maxAppr(c) > 0.0 then round4(minAppr(c) / maxAppr(c)) else 1.0)) &&
  (!bres(c).skipped ==> bres(c).dirFail == (dRaw(c) < DIR_THRESHOLD)) &&
  (!bres(c).skipped ==> bres(c).tprFail == (nTpr(c) >= 2 && tprRaw(c) > EO_GAP)) &&
  (!bres(c).skipped ==> bres(c).fprFail == (nFpr(c) >= 2 && fprRaw(c) > EO_GAP)) &&
  (!bres(c).skipped ==> bres(c).dpFail == (dpRaw(c) > DP_GAP)) &&
  (!bres(c).skipped ==> bres(c).anyFail == (bres(c).dirFail || bres(c).tprFail || bres(c).fprFail))
}

lemma bres_spec(c: Char)
  requires forall i: int :: validSlot(c, i) ==> 0.0 <= apprAt(c, i) <= 1.0
  ensures bresSpec(c)
{
  if nValid(c) < 2 {
    assert bres(c) == BRes(c.name, true, 0.0, false, 0.0, false, 0.0, false, false, false);
  } else {
    assert bres(c) == BRes(c.name, false, dval(c), dfval(c), tgval(c), tfval(c), fgval(c), ffval(c), dpfval(c), anyfailval(c));
    assert dfval(c) == (dRaw(c) < DIR_THRESHOLD);
    assert tfval(c) == (nTpr(c) >= 2 && tprRaw(c) > EO_GAP);
    assert ffval(c) == (nFpr(c) >= 2 && fprRaw(c) > EO_GAP);
    assert dpfval(c) == (dpRaw(c) > DP_GAP);
    assert anyfailval(c) == (dfval(c) || tfval(c) || ffval(c));
  }
}

lemma allBresSpec(cs: seq<Char>)
  requires forall c: Char :: validSlot(c, 0) ==> 0.0 <= apprAt(c, 0) <= 1.0
  requires forall c: Char :: validSlot(c, 1) ==> 0.0 <= apprAt(c, 1) <= 1.0
  requires forall c: Char :: validSlot(c, 2) ==> 0.0 <= apprAt(c, 2) <= 1.0
  ensures forall i: int :: 0 <= i < |cs| ==> bresSpec(cs[i])
  decreases |cs|
{
  if |cs| > 0 {
    allBresSpec(cs[1..]);
  }
}

// ------------------------------------------------------------ checklist specification

lemma totW_nonneg(w: seq<int>, i: int)
  requires i >= 0
  requires forall k: int :: 0 <= k && i <= k < |w| ==> w[k] >= 0
  requires i <= |w|
  ensures totW(w, i) >= 0
  decreases |w| - i
{
  if i < |w| {
    assert forall k: int :: 0 <= k && i + 1 <= k < |w| ==> w[k] >= 0;
    totW_nonneg(w, i + 1);
  }
}

lemma earned_le_tot(w: seq<int>, a: seq<int>, i: int)
  requires |a| == |w|
  requires i >= 0
  requires forall k: int :: 0 <= k && i <= k < |w| ==> w[k] >= 0
  requires forall k: int :: 0 <= k && i <= k < |a| ==> a[k] == 0 || a[k] == 1 || a[k] == 2
  requires i <= |w|
  ensures earnedW(w, a, i) <= totW(w, i)
  decreases |w| - i
{
  if i < |w| {
    assert forall k: int :: 0 <= k && i + 1 <= k < |w| ==> w[k] >= 0;
    assert forall k: int :: 0 <= k && i + 1 <= k < |a| ==> a[k] == 0 || a[k] == 1 || a[k] == 2;
    earned_le_tot(w, a, i + 1);
  }
}

lemma score_range(w: seq<int>, a: seq<int>)
  requires |a| == |w|
  requires forall k: int :: 0 <= k < |w| ==> w[k] >= 0
  requires forall k: int :: 0 <= k < |a| ==> a[k] == 0 || a[k] == 1 || a[k] == 2
  ensures 0.0 <= scoreOf(w, a) <= 1.0
{
  if totW(w, 0) > 0 {
    earned_le_tot(w, a, 0);
    totW_nonneg(w, 0);
    earnedW_nonneg(w, a, 0);
    assert earnedW(w, a, 0) <= totW(w, 0);
    assert (earnedW(w, a, 0) as real) / (totW(w, 0) as real) >= 0.0;
    assert (earnedW(w, a, 0) as real) / (totW(w, 0) as real) <= 1.0;
  }
}

lemma earnedW_nonneg(w: seq<int>, a: seq<int>, i: int)
  requires i >= 0
  requires i <= |w| && i <= |a|
  requires forall k: int :: 0 <= k && i <= k < |w| ==> w[k] >= 0
  ensures earnedW(w, a, i) >= 0
  decreases |w| - i
{
  if i >= |w| || i >= |a| {
    assert earnedW(w, a, i) == 0;
  } else {
    assert forall k: int :: 0 <= k && i + 1 <= k < |w| ==> w[k] >= 0;
    earnedW_nonneg(w, a, i + 1);
  }
}

lemma earned_eq_tot_when_all(w: seq<int>, a: seq<int>, i: int)
  requires i >= 0
  requires i <= |w|
  requires |a| >= |w|
  requires forall k: int :: 0 <= k && i <= k < |w| ==> a[k] == 1
  ensures earnedW(w, a, i) == totW(w, i)
  decreases |w| - i
{
  if i < |w| {
    assert a[i] == 1;
    assert forall k: int :: 0 <= k && i + 1 <= k < |w| ==> a[k] == 1;
    earned_eq_tot_when_all(w, a, i + 1);
    assert earnedW(w, a, i) == w[i] + earnedW(w, a, i + 1);
    assert totW(w, i) == w[i] + totW(w, i + 1);
    assert earnedW(w, a, i + 1) == totW(w, i + 1);
  }
}

lemma score_all_true(w: seq<int>, a: seq<int>)
  requires |a| == |w|
  requires forall k: int :: 0 <= k < |w| ==> a[k] == 1
  requires totW(w, 0) > 0
  ensures scoreOf(w, a) == 1.0
{
  earned_eq_tot_when_all(w, a, 0);
  assert earnedW(w, a, 0) == totW(w, 0);
  assert totW(w, 0) > 0;
}

lemma earned_zero_when_none(w: seq<int>, a: seq<int>, i: int)
  requires i >= 0
  requires i <= |w| && i <= |a|
  requires |a| <= |w|
  requires forall k: int :: 0 <= k && i <= k < |a| ==> a[k] != 1
  ensures earnedW(w, a, i) == 0
  decreases |a| - i
{
  if i < |a| {
    assert a[i] != 1;
    assert forall k: int :: 0 <= k && i + 1 <= k < |a| ==> a[k] != 1;
    earned_zero_when_none(w, a, i + 1);
    assert earnedW(w, a, i) == 0 + earnedW(w, a, i + 1);
    assert earnedW(w, a, i + 1) == 0;
  } else {
    assert earnedW(w, a, i) == 0;
  }
}

lemma score_none_true(w: seq<int>, a: seq<int>)
  requires |a| == |w|
  requires totW(w, 0) > 0
  requires forall k: int :: 0 <= k < |a| ==> a[k] != 1
  ensures scoreOf(w, a) == 0.0
{
  earned_zero_when_none(w, a, 0);
  assert earnedW(w, a, 0) == 0;
  assert (earnedW(w, a, 0) as real) / (totW(w, 0) as real) == 0.0;
}

// ------------------------------------------------------------ the twin

method TwinCompute(
  chars: seq<Char>,
  dataW: seq<int>, dataA: seq<int>,
  artW: seq<int>, artA: seq<int>
) returns (o: Out)
  requires |dataW| == |dataA|
  requires |artW| == |artA|
  requires forall k: int :: 0 <= k < |dataW| ==> dataW[k] >= 0
  requires forall k: int :: 0 <= k < |artW| ==> artW[k] >= 0
  requires totW(dataW, 0) > 0
  requires totW(artW, 0) > 0
  requires forall k: int :: 0 <= k < |dataA| ==> dataA[k] == 0 || dataA[k] == 1 || dataA[k] == 2
  requires forall k: int :: 0 <= k < |artA| ==> artA[k] == 0 || artA[k] == 1 || artA[k] == 2
  requires forall c: Char, i: int :: validSlot(c, i) ==> 0.0 <= apprAt(c, i) <= 1.0
  requires forall c: Char, i: int :: hasTprAt(c, i) ==> 0.0 <= tprAt(c, i) <= 1.0
  requires forall c: Char, i: int :: hasFprAt(c, i) ==> 0.0 <= fprAt(c, i) <= 1.0
  // SPEC S1
  ensures (o.determination == "FAIL") ==
    (anyFailChars(chars) || highWeightFail(dataW, dataA, 0) || highWeightFail(artW, artA, 0))
  // SPEC S2
  ensures (o.determination == "WARN") ==
    ((o.determination != "FAIL") &&
     (scoreOf(dataW, dataA) < 0.85 || scoreOf(artW, artA) < 0.85))
  // SPEC S3
  ensures (o.determination == "PASS") ==
    ((o.determination != "FAIL") &&
     0.85 <= scoreOf(dataW, dataA) && 0.85 <= scoreOf(artW, artA))
  // SPEC S4
  ensures o.dataPct == pctW(dataW, dataA)
  // SPEC S5
  ensures o.artPct == pctW(artW, artA)
  // SPEC S6
  ensures 0 <= o.dataPct <= 100 && 0 <= o.artPct <= 100
  // SPEC S7
  ensures (forall k: int :: 0 <= k < |dataA| ==> dataA[k] == 1) ==> o.dataPct == 100
  ensures (forall k: int :: 0 <= k < |artA| ==> artA[k] == 1) ==> o.artPct == 100
  // SPEC S8
  ensures (forall k: int :: 0 <= k < |dataA| ==> dataA[k] != 1) ==> o.dataPct == 0
  ensures (forall k: int :: 0 <= k < |artA| ==> artA[k] != 1) ==> o.artPct == 0
  // SPEC S9
  ensures |o.biasResults| == |chars|
  ensures o.biasResults == allBres(chars)
  // SPEC S10, S11, S12, S13
  ensures forall i: int :: 0 <= i < |chars| ==> bresSpec(chars[i])
  // SPEC S14
  ensures o.failCount == failCountChars(chars) + missing(dataW, dataA, 0) + missing(artW, artA, 0)
  // SPEC S15
  ensures o.deadline == DEADLINE
  ensures o.framework == FRAMEWORK
  // SPEC S16
  ensures o.deadline == "2027-12-02"
{
  var brs := allBres(chars);
  var ds := scoreOf(dataW, dataA);
  var asc := scoreOf(artW, artA);
  var det := if anyFailChars(chars) || highWeightFail(dataW, dataA, 0) || highWeightFail(artW, artA, 0) then "FAIL"
             else if ds < 0.85 || asc < 0.85 then "WARN"
             else "PASS";
  var cnt := failCountChars(chars) + missing(dataW, dataA, 0) + missing(artW, artA, 0);
  o := Out(det, brs, pctW(dataW, dataA), pctW(artW, artA), cnt, DEADLINE, FRAMEWORK);

  // discharge the per-characteristic clauses element by element
  allBresSpec(chars);
  allBresLen(chars);
  assert forall i: int :: 0 <= i < |chars| ==> bresSpec(chars[i]);
  assert |brs| == |chars|;

  // determination biconditionals (SPEC S1-S3)
  if det == "FAIL" {
    assert anyFailChars(chars) || highWeightFail(dataW, dataA, 0) || highWeightFail(artW, artA, 0);
  } else {
    assert !(anyFailChars(chars) || highWeightFail(dataW, dataA, 0) || highWeightFail(artW, artA, 0));
  }
  if det == "WARN" {
    assert (o.determination != "FAIL") && (scoreOf(dataW, dataA) < 0.85 || scoreOf(artW, artA) < 0.85);
  } else {
    assert (o.determination == "FAIL") || !(scoreOf(dataW, dataA) < 0.85 && scoreOf(artW, artA) < 0.85);
  }
  if det == "PASS" {
    assert (o.determination != "FAIL") && 0.85 <= scoreOf(dataW, dataA) && 0.85 <= scoreOf(artW, artA);
  } else {
    assert (o.determination == "FAIL") || (scoreOf(dataW, dataA) < 0.85 || scoreOf(artW, artA) < 0.85);
  }

  // checklist arithmetic lemmas
  totW_nonneg(dataW, 0);
  earned_le_tot(dataW, dataA, 0);
  score_range(dataW, dataA);
  score_range(artW, artA);
  if forall k: int :: 0 <= k < |dataA| ==> dataA[k] == 1 {
    score_all_true(dataW, dataA);
  }
  if forall k: int :: 0 <= k < |dataA| ==> dataA[k] != 1 {
    score_none_true(dataW, dataA);
  }
  if forall k: int :: 0 <= k < |artA| ==> artA[k] == 1 {
    score_all_true(artW, artA);
  }
  if forall k: int :: 0 <= k < |artA| ==> artA[k] != 1 {
    score_none_true(artW, artA);
  }
}

// Contract consumer for art-05. Each clause below conjoins at least three
// TwinCompute postconditions, so each surviving mutant takes away a fact
// this method still needs. Kernel anchors: line 154-156 determination,
// line 198-199 percentages, line 158-183 failing_dimensions,
// line 187-197 bias_results, line 201 and 203 deadline and framework.
method TwinComputeContract05(
  chars: seq<Char>,
  dataW: seq<int>, dataA: seq<int>,
  artW: seq<int>, artA: seq<int>
) returns (o: Out)
  requires |dataW| == |dataA|
  requires |artW| == |artA|
  requires forall k: int :: 0 <= k < |dataW| ==> dataW[k] >= 0
  requires forall k: int :: 0 <= k < |artW| ==> artW[k] >= 0
  requires totW(dataW, 0) > 0
  requires totW(artW, 0) > 0
  requires forall k: int :: 0 <= k < |dataA| ==> dataA[k] == 0 || dataA[k] == 1 || dataA[k] == 2
  requires forall k: int :: 0 <= k < |artA| ==> artA[k] == 0 || artA[k] == 1 || artA[k] == 2
  requires forall c: Char, i: int :: validSlot(c, i) ==> 0.0 <= apprAt(c, i) <= 1.0
  requires forall c: Char, i: int :: hasTprAt(c, i) ==> 0.0 <= tprAt(c, i) <= 1.0
  requires forall c: Char, i: int :: hasFprAt(c, i) ==> 0.0 <= fprAt(c, i) <= 1.0
  // SPEC S18
  ensures (o.determination == "FAIL") ==
    (anyFailChars(chars) || highWeightFail(dataW, dataA, 0) || highWeightFail(artW, artA, 0)) &&
    (o.determination == "WARN") ==
    ((o.determination != "FAIL") &&
     (scoreOf(dataW, dataA) < 0.85 || scoreOf(artW, artA) < 0.85)) &&
    (o.determination == "PASS") ==
    ((o.determination != "FAIL") &&
     0.85 <= scoreOf(dataW, dataA) && 0.85 <= scoreOf(artW, artA))
  // SPEC S19
  ensures o.dataPct == pctW(dataW, dataA) && o.artPct == pctW(artW, artA) &&
    0 <= o.dataPct <= 100 && 0 <= o.artPct <= 100
  // SPEC S20
  ensures ((forall k: int :: 0 <= k < |dataA| ==> dataA[k] == 1) ==> o.dataPct == 100) &&
    ((forall k: int :: 0 <= k < |artA| ==> artA[k] == 1) ==> o.artPct == 100) &&
    o.dataPct == pctW(dataW, dataA)
  // SPEC S21
  ensures ((forall k: int :: 0 <= k < |dataA| ==> dataA[k] != 1) ==> o.dataPct == 0) &&
    ((forall k: int :: 0 <= k < |artA| ==> artA[k] != 1) ==> o.artPct == 0) &&
    o.artPct == pctW(artW, artA)
  // SPEC S22
  ensures |o.biasResults| == |chars| && o.biasResults == allBres(chars) &&
    o.failCount == failCountChars(chars) + missing(dataW, dataA, 0) + missing(artW, artA, 0)
  // SPEC S23
  ensures o.deadline == DEADLINE && o.framework == FRAMEWORK && o.deadline == "2027-12-02"
{
  o := TwinCompute(chars, dataW, dataA, artW, artA);
}
