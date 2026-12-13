// Target: art-252-validate-cat-bond-trigger-terms
// Exact-rational twin of kernel.mjs compute(). All amounts are `real`; no
// floats. Round2/Round4 are the exact round-half-up rules from TASK.md and are
// transparent because they occur in public postconditions.

function Round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function Round4(v: real): real
{
  ((v * 10000.0 + 0.5).Floor as real) / 10000.0
}

datatype Pos = BELOW_ATTACHMENT | WITHIN_LAYER | AT_ATTACHMENT | ABOVE_EXHAUSTION

datatype Out = Out(attachment_breached: bool, exhaustion_reached: bool,
                   payout: real, factor: real, position: Pos,
                   layer_width: real, excess: real, terms_valid: bool,
                   coverage_used: real, cascade_known: bool, cascade_check: bool)

// Transparent mirrors of the kernel's branch order. `ex` is Round2(loss - att);
// `exh` is exhaustion_reached. The kernel overwrites excess at the end, so the
// branch-local excess and the reported excess are the same value.
function factorOf(valid: bool, breached: bool, exh: bool, cov: real,
                  pr: bool, lw: real, ex: real): real
{
  if !valid || !breached || cov < 0.0 then 0.0
  else if exh then 1.0
  else if cov > 0.0 then (if pr && lw > 0.0 then Round4(ex / lw) else 1.0)
  else if cov == 0.0 then (if pr && lw > 0.0 then Round4(ex / lw) else 0.0)
  else 0.0
}

function payoutOf(valid: bool, breached: bool, exh: bool, cov: real,
                  pr: bool, lw: real, ex: real): real
{
  if !valid || !breached || cov < 0.0 then 0.0
  else if exh then (if cov > 0.0 then Round2(cov) else Round2(lw))
  else if cov > 0.0 then
    (if pr && lw > 0.0 then Round2(cov * Round4(ex / lw)) else Round2(cov))
  else if cov == 0.0 then
    (if pr && lw > 0.0 then Round2(lw * Round4(ex / lw)) else 0.0)
  else 0.0
}

function positionOf(breached: bool, exh: bool, fac: real): Pos
{
  if !breached then BELOW_ATTACHMENT
  else if exh then ABOVE_EXHAUSTION
  else if fac > 0.0 then WITHIN_LAYER
  else AT_ATTACHMENT
}

lemma FloorMono(a: real, b: real)
  requires a <= b
  ensures a.Floor <= b.Floor
{
}

lemma Round2Nonneg(x: real)
  requires x >= 0.0
  ensures Round2(x) >= 0.0
{
  assert (x * 100.0 + 0.5).Floor >= 0;
}

lemma Round2Mono(a: real, b: real)
  requires a <= b
  ensures Round2(a) <= Round2(b)
{
  assert a * 100.0 + 0.5 <= b * 100.0 + 0.5;
  FloorMono(a * 100.0 + 0.5, b * 100.0 + 0.5);
}

lemma Round2Idem(x: real)
  ensures Round2(Round2(x)) == Round2(x)
{
  var k := (x * 100.0 + 0.5).Floor;
  assert Round2(x) == (k as real) / 100.0;
  assert ((k as real) / 100.0 * 100.0 + 0.5).Floor == k;
}

lemma Round4Nonneg(x: real)
  requires x >= 0.0
  ensures Round4(x) >= 0.0
{
  assert (x * 10000.0 + 0.5).Floor >= 0;
}

lemma Round4Mono(a: real, b: real)
  requires a <= b
  ensures Round4(a) <= Round4(b)
{
  assert a * 10000.0 + 0.5 <= b * 10000.0 + 0.5;
  FloorMono(a * 10000.0 + 0.5, b * 10000.0 + 0.5);
}

lemma Round4Zero()
  ensures Round4(0.0) == 0.0
{
  assert (0.5).Floor == 0;
}

lemma Round4One()
  ensures Round4(1.0) == 1.0
{
  assert (10000.5).Floor == 10000;
}

lemma MulNonneg(a: real, b: real)
  requires a >= 0.0
  requires b >= 0.0
  ensures a * b >= 0.0
{
  assert b * a - b * 0.0 == b * (a - 0.0);
}

lemma MulLeMonoLeft(c: real, a: real, b: real)
  requires c >= 0.0
  requires a <= b
  ensures c * a <= c * b
{
  assert c * b - c * a == c * (b - a);
  assert c * (b - a) >= 0.0;
}

lemma DivSelf(a: real)
  requires a > 0.0
  ensures a / a == 1.0
{
  assert a != 0.0;
}

lemma DivMonoPos(a: real, b: real, c: real)
  requires a <= b
  requires c > 0.0
  ensures a / c <= b / c
{
  assert 1.0 / c > 0.0;
  assert (1.0 / c) * a == a / c;
  assert (1.0 / c) * b == b / c;
  MulLeMonoLeft(1.0 / c, a, b);
}

// Isolated unfolding facts for the two pro-rata branches. Keeping these in
// small lemmas avoids solver load in the larger callers.
lemma PayoutOfProrataPos(valid: bool, breached: bool, exh: bool, cov: real,
                         pr: bool, lw: real, ex: real)
  requires valid && breached && !exh && cov > 0.0 && pr && lw > 0.0
  ensures payoutOf(valid, breached, exh, cov, pr, lw, ex) ==
          Round2(cov * Round4(ex / lw))
{
}

lemma PayoutOfProrataZero(valid: bool, breached: bool, exh: bool, cov: real,
                          pr: bool, lw: real, ex: real)
  requires valid && breached && !exh && cov == 0.0 && pr && lw > 0.0
  ensures payoutOf(valid, breached, exh, cov, pr, lw, ex) ==
          Round2(lw * Round4(ex / lw))
{
}

// All R8 bounds in one isolated obligation, so TwinCompute's own verification
// stays small.
lemma LayerBounds(valid: bool, breached: bool, exh: bool, cov: real,
                  pr: bool, lw: real, ex: real)
  requires lw >= 0.0
  requires breached ==> ex >= 0.0
  requires breached && !exh && lw > 0.0 ==> ex <= lw
  ensures 0.0 <= factorOf(valid, breached, exh, cov, pr, lw, ex) <= 1.0
  ensures payoutOf(valid, breached, exh, cov, pr, lw, ex) >= 0.0
  ensures payoutOf(valid, breached, exh, cov, pr, lw, ex) <=
          Round2(if cov > 0.0 then cov else lw)
{
  if !valid || !breached || cov < 0.0 {
  } else if exh {
    if cov > 0.0 {
      Round2Nonneg(cov);
    } else {
      Round2Nonneg(lw);
    }
  } else if cov > 0.0 {
    if pr && lw > 0.0 {
      assert ex >= 0.0;
      assert ex <= lw;
      assert 0.0 <= ex / lw;
      DivMonoPos(ex, lw, lw);
      DivSelf(lw);
      assert ex / lw <= 1.0;
      Round4Zero();
      Round4One();
      Round4Mono(0.0, ex / lw);
      Round4Mono(ex / lw, 1.0);
      assert 0.0 <= Round4(ex / lw) <= 1.0;
      MulNonneg(cov, Round4(ex / lw));
      Round2Nonneg(cov * Round4(ex / lw));
      PayoutOfProrataPos(valid, breached, exh, cov, pr, lw, ex);
      MulLeMonoLeft(cov, Round4(ex / lw), 1.0);
      Round2Mono(cov * Round4(ex / lw), cov);
    } else {
      Round2Nonneg(cov);
    }
  } else if cov == 0.0 {
    if pr && lw > 0.0 {
      assert ex >= 0.0;
      assert ex <= lw;
      assert 0.0 <= ex / lw;
      DivMonoPos(ex, lw, lw);
      DivSelf(lw);
      assert ex / lw <= 1.0;
      Round4Zero();
      Round4One();
      Round4Mono(0.0, ex / lw);
      Round4Mono(ex / lw, 1.0);
      assert 0.0 <= Round4(ex / lw) <= 1.0;
      MulNonneg(lw, Round4(ex / lw));
      Round2Nonneg(lw * Round4(ex / lw));
      PayoutOfProrataZero(valid, breached, exh, cov, pr, lw, ex);
      MulLeMonoLeft(lw, Round4(ex / lw), 1.0);
      Round2Mono(lw * Round4(ex / lw), lw);
    }
  }
}

method TwinCompute(loss: real, att: real, exh: real, cov: real,
                   pro_rata: bool, second: real)
  returns (o: Out)
  // R1
  ensures o.terms_valid == (att > 0.0 && exh > att)
  // R2
  ensures o.layer_width == (if o.terms_valid then Round2(exh - att) else 0.0)
  // R3a
  ensures o.attachment_breached == (loss >= att)
  // R3b
  ensures o.exhaustion_reached == (loss >= att && loss >= exh)
  // R4
  ensures !o.terms_valid || !o.attachment_breached || cov < 0.0 ==>
    (o.payout == 0.0 && o.factor == 0.0)
  // R5a
  ensures o.terms_valid && o.attachment_breached && o.exhaustion_reached && cov > 0.0 ==>
    (o.factor == 1.0 && o.payout == Round2(cov))
  // R5b
  ensures o.terms_valid && o.attachment_breached && o.exhaustion_reached && cov == 0.0 ==>
    (o.factor == 1.0 && o.payout == o.layer_width)
  // R6a
  ensures o.terms_valid && o.attachment_breached && !o.exhaustion_reached &&
          pro_rata && o.layer_width > 0.0 && cov >= 0.0 ==>
    o.factor == Round4(Round2(loss - att) / o.layer_width)
  // R6b
  ensures o.terms_valid && o.attachment_breached && !o.exhaustion_reached &&
          pro_rata && o.layer_width > 0.0 && cov > 0.0 ==>
    o.payout == Round2(cov * Round4(Round2(loss - att) / o.layer_width))
  // R6c
  ensures o.terms_valid && o.attachment_breached && !o.exhaustion_reached &&
          pro_rata && o.layer_width > 0.0 && cov == 0.0 ==>
    o.payout == Round2(o.layer_width * Round4(Round2(loss - att) / o.layer_width))
  // R7a
  ensures o.terms_valid && o.attachment_breached && !o.exhaustion_reached &&
          !(pro_rata && o.layer_width > 0.0) && cov > 0.0 ==>
    (o.factor == 1.0 && o.payout == Round2(cov))
  // R7b
  ensures o.terms_valid && o.attachment_breached && !o.exhaustion_reached &&
          !(pro_rata && o.layer_width > 0.0) && cov == 0.0 ==>
    (o.factor == 0.0 && o.payout == 0.0)
  // R8a
  ensures 0.0 <= o.factor
  // R8b
  ensures o.factor <= 1.0
  // R8c
  ensures o.payout >= 0.0
  // R8d
  ensures o.payout <= Round2(o.coverage_used)
  // R9a
  ensures o.excess == Round2(if loss > att then loss - att else 0.0)
  // R9b
  ensures o.coverage_used == (if cov > 0.0 then cov else o.layer_width)
  // R10a
  ensures !o.attachment_breached ==> o.position == BELOW_ATTACHMENT
  // R10b
  ensures o.attachment_breached && o.exhaustion_reached ==> o.position == ABOVE_EXHAUSTION
  // R10c
  ensures o.attachment_breached && !o.exhaustion_reached && o.factor > 0.0 ==> o.position == WITHIN_LAYER
  // R10d
  ensures o.attachment_breached && !o.exhaustion_reached && o.factor <= 0.0 ==> o.position == AT_ATTACHMENT
  // R10e
  ensures o.cascade_known == (second > 0.0)
  // R10f
  ensures second > 0.0 ==> (o.cascade_check == (loss + second >= att))
{
  var valid: bool := att > 0.0 && exh > att;
  var lw: real := if valid then Round2(exh - att) else 0.0;
  var breached: bool := loss >= att;
  var exhausted: bool := breached && loss >= exh;
  var ex: real := Round2(loss - att);
  var exFinal: real := Round2(if loss > att then loss - att else 0.0);
  var used: real := if cov > 0.0 then cov else lw;
  var cascade: bool := second > 0.0 && loss + second >= att;

  assert lw >= 0.0;
  if valid {
    assert exh - att > 0.0;
    Round2Nonneg(exh - att);
    assert lw == Round2(exh - att);
  }
  if breached {
    assert loss - att >= 0.0;
    Round2Nonneg(loss - att);
    assert ex >= 0.0;
    if !exhausted && lw > 0.0 {
      Round2Mono(loss - att, exh - att);
      assert ex <= lw;
    }
  }

  LayerBounds(valid, breached, exhausted, cov, pro_rata, lw, ex);
  if valid && breached && !exhausted && pro_rata && lw > 0.0 && cov > 0.0 {
    PayoutOfProrataPos(valid, breached, exhausted, cov, pro_rata, lw, ex);
  }
  if valid && breached && !exhausted && pro_rata && lw > 0.0 && cov == 0.0 {
    PayoutOfProrataZero(valid, breached, exhausted, cov, pro_rata, lw, ex);
  }

  o := Out(breached, exhausted,
           payoutOf(valid, breached, exhausted, cov, pro_rata, lw, ex),
           factorOf(valid, breached, exhausted, cov, pro_rata, lw, ex),
           positionOf(breached, exhausted,
                      factorOf(valid, breached, exhausted, cov, pro_rata, lw, ex)),
           lw, exFinal, valid, used, second > 0.0, cascade);

  assert o.layer_width == lw;
  assert o.terms_valid == valid;
  assert o.attachment_breached == breached;
  assert o.exhaustion_reached == exhausted;
  assert ex == Round2(loss - att);

  if valid && exhausted && cov == 0.0 {
    // R5b: payout is Round2(lw), and lw is already a rounded value.
    assert payoutOf(valid, breached, exhausted, cov, pro_rata, lw, ex) == Round2(lw);
    Round2Idem(exh - att);
    assert Round2(lw) == lw;
  }
  if valid && breached && !exhausted && pro_rata && lw > 0.0 && cov > 0.0 {
    PayoutOfProrataPos(valid, breached, exhausted, cov, pro_rata, lw, ex);
    assert lw != 0.0;
    assert o.layer_width != 0.0;
    assert ex == Round2(loss - att);
    assert o.layer_width == lw;
    assert payoutOf(valid, breached, exhausted, cov, pro_rata, lw, ex) ==
           Round2(cov * Round4(ex / lw));
    assert ex / lw == Round2(loss - att) / o.layer_width;
    assert Round4(ex / lw) == Round4(Round2(loss - att) / o.layer_width);
    assert Round2(cov * Round4(ex / lw)) ==
           Round2(cov * Round4(Round2(loss - att) / o.layer_width));
    assert o.payout == Round2(cov * Round4(Round2(loss - att) / o.layer_width));
  }
}

// ---- Spec consumer --------------------------------------------------------

method TwinPostconditionConsumer(loss: real, att: real, exh: real, cov: real,
                                 pro_rata: bool, second: real)
{
  var o := TwinCompute(loss, att, exh, cov, pro_rata, second);
  assert o.terms_valid == (att > 0.0 && exh > att);
  assert o.layer_width == (if o.terms_valid then Round2(exh - att) else 0.0);
  assert o.attachment_breached == (loss >= att);
  assert o.exhaustion_reached == (loss >= att && loss >= exh);
  assert !o.terms_valid || !o.attachment_breached || cov < 0.0 ==>
    (o.payout == 0.0 && o.factor == 0.0);
  assert o.terms_valid && o.attachment_breached && o.exhaustion_reached && cov > 0.0 ==>
    (o.factor == 1.0 && o.payout == Round2(cov));
  assert o.terms_valid && o.attachment_breached && o.exhaustion_reached && cov == 0.0 ==>
    (o.factor == 1.0 && o.payout == o.layer_width);
  assert o.terms_valid && o.attachment_breached && !o.exhaustion_reached &&
         pro_rata && o.layer_width > 0.0 && cov >= 0.0 ==>
    o.factor == Round4(Round2(loss - att) / o.layer_width);
  assert o.terms_valid && o.attachment_breached && !o.exhaustion_reached &&
         pro_rata && o.layer_width > 0.0 && cov > 0.0 ==>
    o.payout == Round2(cov * Round4(Round2(loss - att) / o.layer_width));
  assert o.terms_valid && o.attachment_breached && !o.exhaustion_reached &&
         pro_rata && o.layer_width > 0.0 && cov == 0.0 ==>
    o.payout == Round2(o.layer_width * Round4(Round2(loss - att) / o.layer_width));
  assert o.terms_valid && o.attachment_breached && !o.exhaustion_reached &&
         !(pro_rata && o.layer_width > 0.0) && cov > 0.0 ==>
    (o.factor == 1.0 && o.payout == Round2(cov));
  assert o.terms_valid && o.attachment_breached && !o.exhaustion_reached &&
         !(pro_rata && o.layer_width > 0.0) && cov == 0.0 ==>
    (o.factor == 0.0 && o.payout == 0.0);
  assert 0.0 <= o.factor <= 1.0;
  assert o.payout >= 0.0;
  assert o.payout <= Round2(o.coverage_used);
  assert o.excess == Round2(if loss > att then loss - att else 0.0);
  assert o.coverage_used == (if cov > 0.0 then cov else o.layer_width);
  assert !o.attachment_breached ==> o.position == BELOW_ATTACHMENT;
  assert o.attachment_breached && o.exhaustion_reached ==> o.position == ABOVE_EXHAUSTION;
  assert o.attachment_breached && !o.exhaustion_reached && o.factor > 0.0 ==> o.position == WITHIN_LAYER;
  assert o.attachment_breached && !o.exhaustion_reached && o.factor <= 0.0 ==> o.position == AT_ATTACHMENT;
  assert o.cascade_known == (second > 0.0);
  assert second > 0.0 ==> (o.cascade_check == (loss + second >= att));
}

// ---- Bonus B1 -------------------------------------------------------------

lemma ProRataFactorMono(loss1: real, loss2: real, att: real, lw: real)
  requires loss1 <= loss2
  requires lw > 0.0
  ensures Round4(Round2(loss1 - att) / lw) <= Round4(Round2(loss2 - att) / lw)
{
  assert loss1 - att <= loss2 - att;
  Round2Mono(loss1 - att, loss2 - att);
  DivMonoPos(Round2(loss1 - att), Round2(loss2 - att), lw);
  Round4Mono(Round2(loss1 - att) / lw, Round2(loss2 - att) / lw);
}

method BonusB1(loss1: real, loss2: real, att: real, exh: real, cov: real)
  returns (o1: Out, o2: Out)
  requires att > 0.0 && exh > att
  requires cov > 0.0
  requires Round2(exh - att) > 0.0
  requires loss1 <= loss2
  // B1
  ensures o1.payout <= o2.payout
{
  o1 := TwinCompute(loss1, att, exh, cov, true, 0.0);
  o2 := TwinCompute(loss2, att, exh, cov, true, 0.0);
  var lw := o1.layer_width;
  assert lw == Round2(exh - att);
  assert lw == o2.layer_width;
  assert lw > 0.0;

  if o2.exhaustion_reached {
    assert o2.payout == Round2(cov);
    assert o1.coverage_used == cov;
    assert o1.payout <= Round2(cov);
  } else {
    assert loss2 < exh;
    assert loss1 < exh;
    if loss1 < att {
      assert o1.payout == 0.0;
      assert o2.payout >= 0.0;
    } else {
      assert !o1.exhaustion_reached;
      assert !o2.exhaustion_reached;
      assert o1.factor == Round4(Round2(loss1 - att) / lw);
      assert o2.factor == Round4(Round2(loss2 - att) / lw);
      assert o1.payout == Round2(cov * Round4(Round2(loss1 - att) / o1.layer_width));
      assert o2.payout == Round2(cov * Round4(Round2(loss2 - att) / o2.layer_width));
      assert o1.layer_width == lw;
      assert o2.layer_width == lw;
      assert lw != 0.0;
      assert o1.layer_width != 0.0;
      assert o2.layer_width != 0.0;
      assert Round2(loss1 - att) / o1.layer_width == Round2(loss1 - att) / lw;
      assert Round2(loss2 - att) / o2.layer_width == Round2(loss2 - att) / lw;
      assert Round4(Round2(loss1 - att) / o1.layer_width) ==
             Round4(Round2(loss1 - att) / lw);
      assert Round4(Round2(loss2 - att) / o2.layer_width) ==
             Round4(Round2(loss2 - att) / lw);
      assert cov * Round4(Round2(loss1 - att) / o1.layer_width) ==
             cov * Round4(Round2(loss1 - att) / lw);
      assert cov * Round4(Round2(loss2 - att) / o2.layer_width) ==
             cov * Round4(Round2(loss2 - att) / lw);
      assert Round2(cov * Round4(Round2(loss1 - att) / o1.layer_width)) ==
             Round2(cov * Round4(Round2(loss1 - att) / lw));
      assert Round2(cov * Round4(Round2(loss2 - att) / o2.layer_width)) ==
             Round2(cov * Round4(Round2(loss2 - att) / lw));
      assert o1.payout == Round2(cov * Round4(Round2(loss1 - att) / lw));
      assert o2.payout == Round2(cov * Round4(Round2(loss2 - att) / lw));
      ProRataFactorMono(loss1, loss2, att, lw);
      assert Round4(Round2(loss1 - att) / lw) <= Round4(Round2(loss2 - att) / lw);
      MulLeMonoLeft(cov, Round4(Round2(loss1 - att) / lw),
                         Round4(Round2(loss2 - att) / lw));
      assert cov * Round4(Round2(loss1 - att) / lw) <=
             cov * Round4(Round2(loss2 - att) / lw);
      Round2Mono(cov * Round4(Round2(loss1 - att) / lw),
                 cov * Round4(Round2(loss2 - att) / lw));
      assert o1.payout <= o2.payout;
    }
  }
}
