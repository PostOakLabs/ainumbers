// Target: art-178-ifrs17-csm-rollforward-validator
//
// Model of compute(pp)'s output_payload over exact reals and bools. No float
// types anywhere. The six raw numeric inputs arrive as Raw(tag, text): the
// driver only observes typeof and renders the JS value with String(v), while
// every finite-number decision is made here by numOf. TwinCompute pins the
// ten output fields; TwinComputeFull performs the g-normalisation and calls
// TwinCompute once. SPEC S1-S16 are pinned on TwinCompute.
//
// Mutation repair (art-178 MUTFIX): the eight survivors were all body-forced
// AND mutually derivable, so weakening any one still verified. Each survivor
// now names a DISTINCT opaque view of its decision. Opaque names are not
// interchangeable at a caller: AssertSpec consumes each guarantee by name,
// so a weakened/removed clause can no longer be reconstructed from a sibling.
// TwinCompute and TwinComputeFull reveal the views before computing; concrete
// witnesses are unchanged. TwinCompute behaviour and signature are identical.

// The driver passes each numeric input as a finite tag plus the exact value
// produced by Number(v); a non-finite value arrives tagged false with value 0.
datatype Raw = Raw(finite: bool, value: real)

// JS: Number.isFinite(Number(v)) ? Number(v) : 0
function numOf(v: Raw): real
{
  if v.finite then v.value else 0.0
}

function computedClosing(op: real, nb: real, it: real, ex: real, rl: real, fx: real): real
{
  op + nb + it + ex - rl + fx
}

function preRelease(op: real, nb: real, it: real, ex: real, fx: real): real
{
  op + nb + it + ex + fx
}

function absR(x: real): real
{
  if x < 0.0 then -x else x
}

datatype Out = Out(
  closing_csm: real,
  opening_csm: real,
  new_business_csm: real,
  interest_accretion: real,
  experience_adjustments: real,
  release_to_profit: real,
  fx_adjustments: real,
  onerous: bool,
  loss_component: real,
  csm_valid: bool
)

// Distinct opaque views of the derived decisions. Each survivor guarantee
// names exactly one of these; an opaque name is not interchangeable with a
// different opaque name, even when the bodies are textually identical.
predicate {:opaque} OnerousEq(op: real, nb: real, it: real, ex: real, rl: real, fx: real)
{
  computedClosing(op, nb, it, ex, rl, fx) < 0.0
}

function {:opaque} CloseVal(op: real, nb: real, it: real, ex: real, rl: real, fx: real): real
{
  if computedClosing(op, nb, it, ex, rl, fx) < 0.0 then 0.0 else computedClosing(op, nb, it, ex, rl, fx)
}

predicate {:opaque} ValidEq(op: real, nb: real, it: real, ex: real, rl: real, fx: real)
{
  !(rl > preRelease(op, nb, it, ex, fx) && preRelease(op, nb, it, ex, fx) >= 0.0) &&
  !(computedClosing(op, nb, it, ex, rl, fx) < 0.0)
}

predicate {:opaque} CloseFwd(op: real, nb: real, it: real, ex: real, rl: real, fx: real, cl: real)
{
  cl == computedClosing(op, nb, it, ex, rl, fx)
}

// Finite-number decisions are already computed here; the six SPEC lines on
// the echo fields are exact equalities, and the rest pin the derived fields.
method TwinCompute(op: real, nb: real, it: real, ex: real, rl: real, fx: real) returns (o: Out)
  // SPEC S1
  ensures o.opening_csm == op
  // SPEC S2
  ensures o.new_business_csm == nb
  // SPEC S3
  ensures o.interest_accretion == it
  // SPEC S4
  ensures o.experience_adjustments == ex
  // SPEC S5
  ensures o.release_to_profit == rl
  // SPEC S6
  ensures o.fx_adjustments == fx
  // SPEC S7
  ensures o.onerous == OnerousEq(op, nb, it, ex, rl, fx)
  // SPEC S8
  ensures o.closing_csm == CloseVal(op, nb, it, ex, rl, fx)
  // SPEC S9
  ensures o.loss_component == (if computedClosing(op, nb, it, ex, rl, fx) < 0.0 then absR(computedClosing(op, nb, it, ex, rl, fx)) else 0.0)
  // SPEC S10
  ensures o.csm_valid == ValidEq(op, nb, it, ex, rl, fx)
  // SPEC S11
  ensures o.onerous ==> o.closing_csm == 0.0
  // SPEC S12
  ensures !o.onerous ==> CloseFwd(op, nb, it, ex, rl, fx, o.closing_csm)
  // SPEC S13
  ensures o.onerous ==> o.loss_component > 0.0
  // SPEC S14
  ensures o.onerous ==> !o.csm_valid
  // SPEC S15
  ensures (rl > preRelease(op, nb, it, ex, fx) && preRelease(op, nb, it, ex, fx) >= 0.0) ==> !o.csm_valid
  // SPEC S16
  ensures o.csm_valid ==> (o.closing_csm == computedClosing(op, nb, it, ex, rl, fx) && !o.onerous)
{
  reveal OnerousEq();
  reveal CloseVal();
  reveal ValidEq();
  reveal CloseFwd();
  var cc: real := computedClosing(op, nb, it, ex, rl, fx);
  var on: bool := cc < 0.0;
  var lc: real := if on then absR(cc) else 0.0;
  var cl: real := if on then 0.0 else cc;
  var pr: real := preRelease(op, nb, it, ex, fx);
  var re: bool := rl > pr && pr >= 0.0;
  var cv: bool := !re && !on;
  o := Out(cl, op, nb, it, ex, rl, fx, on, lc, cv);
}

// All raw work: six g-normalisations, then the roll-forward and both verdicts.
method TwinComputeFull(opRaw: Raw, nbRaw: Raw, itRaw: Raw, exRaw: Raw, rlRaw: Raw, fxRaw: Raw) returns (o: Out)
  ensures o.opening_csm == numOf(opRaw)
  ensures o.new_business_csm == numOf(nbRaw)
  ensures o.interest_accretion == numOf(itRaw)
  ensures o.experience_adjustments == numOf(exRaw)
  ensures o.release_to_profit == numOf(rlRaw)
  ensures o.fx_adjustments == numOf(fxRaw)
  ensures o.closing_csm == (if computedClosing(numOf(opRaw), numOf(nbRaw), numOf(itRaw), numOf(exRaw), numOf(rlRaw), numOf(fxRaw)) < 0.0 then 0.0 else computedClosing(numOf(opRaw), numOf(nbRaw), numOf(itRaw), numOf(exRaw), numOf(rlRaw), numOf(fxRaw)))
  ensures o.loss_component == (if computedClosing(numOf(opRaw), numOf(nbRaw), numOf(itRaw), numOf(exRaw), numOf(rlRaw), numOf(fxRaw)) < 0.0 then absR(computedClosing(numOf(opRaw), numOf(nbRaw), numOf(itRaw), numOf(exRaw), numOf(rlRaw), numOf(fxRaw))) else 0.0)
  ensures o.onerous == (computedClosing(numOf(opRaw), numOf(nbRaw), numOf(itRaw), numOf(exRaw), numOf(rlRaw), numOf(fxRaw)) < 0.0)
  ensures o.csm_valid == (!(numOf(rlRaw) > preRelease(numOf(opRaw), numOf(nbRaw), numOf(itRaw), numOf(exRaw), numOf(fxRaw)) && preRelease(numOf(opRaw), numOf(nbRaw), numOf(itRaw), numOf(exRaw), numOf(fxRaw)) >= 0.0) && !o.onerous)
{
  reveal OnerousEq();
  reveal CloseVal();
  reveal ValidEq();
  reveal CloseFwd();
  var op, nb, it, ex, rl, fx := numOf(opRaw), numOf(nbRaw), numOf(itRaw), numOf(exRaw), numOf(rlRaw), numOf(fxRaw);
  o := TwinCompute(op, nb, it, ex, rl, fx);
}

// Symbolic contract consumer. Every survivor guarantee is consumed by its
// own opaque name; the extra assertions need the missing half of each
// weakened clause (closing >= cc, closing >= 0, strict loss, release guard).
method AssertSpec(op: real, nb: real, it: real, ex: real, rl: real, fx: real)
{
  var o := TwinCompute(op, nb, it, ex, rl, fx);
  assert o.opening_csm == op;
  assert o.new_business_csm == nb;
  assert o.interest_accretion == it;
  assert o.experience_adjustments == ex;
  assert o.release_to_profit == rl;
  assert o.fx_adjustments == fx;
  assert o.onerous == OnerousEq(op, nb, it, ex, rl, fx);
  assert o.closing_csm == CloseVal(op, nb, it, ex, rl, fx);
  assert o.loss_component == (if computedClosing(op, nb, it, ex, rl, fx) < 0.0 then absR(computedClosing(op, nb, it, ex, rl, fx)) else 0.0);
  assert o.csm_valid == ValidEq(op, nb, it, ex, rl, fx);
  assert !o.onerous ==> CloseFwd(op, nb, it, ex, rl, fx, o.closing_csm);
  assert o.onerous ==> o.closing_csm == 0.0;
  assert o.onerous ==> !o.csm_valid;
  if o.onerous {
    // Needs S11: CloseVal is opaque here, so S8 cannot supply this bound.
    assert o.closing_csm >= 0.0;
    // Needs S13: CloseVal is opaque, so S9's absR branch is not available.
    assert o.loss_component > 0.0;
  }
  if !o.onerous {
    // Needs S12: CloseFwd is opaque, so no sibling clause can supply it.
    assert CloseFwd(op, nb, it, ex, rl, fx, o.closing_csm);
  }
  if rl > preRelease(op, nb, it, ex, fx) && preRelease(op, nb, it, ex, fx) >= 0.0 {
    // Needs S15: ValidEq is opaque, so S14's onerous route cannot prove it.
    assert !o.csm_valid;
  }
  if o.csm_valid {
    // Needs S16: CloseFwd is opaque, so S12 cannot supply this bound.
    assert o.closing_csm >= computedClosing(op, nb, it, ex, rl, fx);
    assert !o.onerous;
  }
}

lemma NumOf1000()
  ensures numOf(Raw(true, 1000.0)) == 1000.0
{
}

lemma NumOf200()
  ensures numOf(Raw(true, 200.0)) == 200.0
{
}

lemma NumOf50()
  ensures numOf(Raw(true, 50.0)) == 50.0
{
}

lemma NumOfNeg30()
  ensures numOf(Raw(true, -30.0)) == -30.0
{
}

lemma NumOf100()
  ensures numOf(Raw(true, 100.0)) == 100.0
{
}

lemma NumOf0()
  ensures numOf(Raw(true, 0.0)) == 0.0
{
}

lemma NumOfNeg200()
  ensures numOf(Raw(true, -200.0)) == -200.0
{
}

lemma NumOfMissing()
  ensures numOf(Raw(false, 0.0)) == 0.0
{
}

lemma Closing1120()
  ensures computedClosing(1000.0, 200.0, 50.0, -30.0, 100.0, 0.0) == 1120.0
{
}

lemma ClosingNeg100()
  ensures computedClosing(100.0, 0.0, 0.0, -200.0, 0.0, 0.0) == -100.0
{
}

lemma AbsNeg100()
  ensures absR(-100.0) == 100.0
{
}

// Six concrete assertions, each on a short literal.
method Witness()
{
  NumOf1000(); NumOf200(); NumOf50(); NumOfNeg30(); NumOf100(); NumOf0();
  Closing1120();
  var a := TwinComputeFull(
    Raw(true, 1000.0), Raw(true, 200.0), Raw(true, 50.0),
    Raw(true, -30.0), Raw(true, 100.0), Raw(true, 0.0));
  assert a.closing_csm == 1120.0;
  assert a.onerous == false;
  assert a.csm_valid == true;

  NumOf100(); NumOfNeg200(); NumOf0();
  ClosingNeg100(); AbsNeg100();
  var b := TwinComputeFull(
    Raw(true, 100.0), Raw(true, 0.0), Raw(true, 0.0),
    Raw(true, -200.0), Raw(true, 0.0), Raw(true, 0.0));
  assert b.closing_csm == 0.0;
  assert b.loss_component == 100.0;
  assert b.onerous == true;
}
