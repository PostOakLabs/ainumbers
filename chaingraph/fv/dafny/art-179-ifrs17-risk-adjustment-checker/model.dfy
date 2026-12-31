// Target: art-179-ifrs17-risk-adjustment-checker
// Dafny 4.11 exact-rational twin of compute(). Self-contained; no include.
// No float types, no assume/axiom.

datatype Out = Out(
  ra_valid: bool,
  ra_amount: real,
  technique: seq<char>,
  technique_ok: bool,
  confidence_level_pct: real,
  confidence_disclosed: bool,
  disclosed: bool,
  onerous_contracts_identified: bool,
  loss_component_recognized: bool,
  onerous_properly_handled: bool,
  gaps_code: int
)

function IsValidTechnique(technique: seq<char>): bool
{
  technique == "VaR" || technique == "CTE" || technique == "CoC" || technique == "other"
}

function NeedsConfidence(technique: seq<char>): bool
{
  technique == "VaR" || technique == "CTE"
}

function ConfidenceDisclosed(technique: seq<char>, confidence_level: real, disclosed: bool): bool
{
  if NeedsConfidence(technique) then confidence_level > 0.0 && confidence_level <= 100.0 else disclosed
}

function OnerousHandled(onerous_identified: bool, loss_recognized: bool): bool
{
  !onerous_identified || loss_recognized
}

function GapCode(ra_amount: real, confidence_level: real, disclosed: bool, onerous_identified: bool, loss_recognized: bool, technique: seq<char>): int
{
  (if !IsValidTechnique(technique) then 1 else 0)
    + (if !disclosed then 2 else 0)
    + (if NeedsConfidence(technique) && !ConfidenceDisclosed(technique, confidence_level, disclosed) then 4 else 0)
    + (if ra_amount <= 0.0 then 8 else 0)
    + (if !OnerousHandled(onerous_identified, loss_recognized) then 16 else 0)
}

lemma ConfidenceTechniqueIsValid(technique: seq<char>)
  requires NeedsConfidence(technique)
  ensures IsValidTechnique(technique)
{ }

lemma ConfidenceDisclosedImpliesLevelInRange(technique: seq<char>, confidence_level: real, disclosed: bool)
  requires NeedsConfidence(technique)
  requires ConfidenceDisclosed(technique, confidence_level, disclosed)
  ensures confidence_level > 0.0 && confidence_level <= 100.0
{ }

lemma OnerousHandlingIsLossRecognitionWhenIdentified(onerous_identified: bool, loss_recognized: bool)
  requires onerous_identified
  ensures OnerousHandled(onerous_identified, loss_recognized) == loss_recognized
{ }

lemma PositiveAmountCapsGapCode(ra_amount: real, confidence_level: real, disclosed: bool, onerous_identified: bool, loss_recognized: bool, technique: seq<char>)
  requires ra_amount > 0.0
  ensures 0 <= GapCode(ra_amount, confidence_level, disclosed, onerous_identified, loss_recognized, technique) && GapCode(ra_amount, confidence_level, disclosed, onerous_identified, loss_recognized, technique) <= 23
{ }

method TwinCompute(
  ra_amount: real,
  confidence_level: real,
  disclosed: bool,
  onerous_identified: bool,
  loss_recognized: bool,
  technique: seq<char>
) returns (o: Out)
  // R1
  ensures o.technique_ok == (technique == "VaR" || technique == "CTE" || technique == "CoC" || technique == "other")
  // R3
  ensures o.confidence_disclosed == (if technique == "VaR" || technique == "CTE" then confidence_level > 0.0 && confidence_level <= 100.0 else disclosed)
  // R4
  ensures o.onerous_properly_handled == (!onerous_identified || loss_recognized)
  // R5
  ensures o.gaps_code == (if !(technique == "VaR" || technique == "CTE" || technique == "CoC" || technique == "other") then 1 else 0)
    + (if !disclosed then 2 else 0)
    + (if (technique == "VaR" || technique == "CTE") && !o.confidence_disclosed then 4 else 0)
    + (if ra_amount <= 0.0 then 8 else 0)
    + (if !(!onerous_identified || loss_recognized) then 16 else 0)
  // R6
  ensures o.ra_valid == (o.gaps_code == 0)
  // R7
  ensures o.ra_amount == ra_amount
  // R7
  ensures o.confidence_level_pct == confidence_level
  // R7
  ensures o.disclosed == disclosed
  // R7
  ensures o.onerous_contracts_identified == onerous_identified
  // R7
  ensures o.loss_component_recognized == loss_recognized
  // R8
  ensures o.technique == technique
  // R10
  ensures o.ra_valid ==> (o.technique_ok && disclosed && o.confidence_disclosed && o.onerous_properly_handled && ra_amount > 0.0)
{
  var techOk: bool := technique == "VaR" || technique == "CTE" || technique == "CoC" || technique == "other";
  var needs: bool := technique == "VaR" || technique == "CTE";
  var confDisc: bool := if needs then confidence_level > 0.0 && confidence_level <= 100.0 else disclosed;
  var handled: bool := !onerous_identified || loss_recognized;
  var tBit: int := if !techOk then 1 else 0;
  var dBits: int := if !disclosed then 2 else 0;
  var cBits: int := if needs && !confDisc then 4 else 0;
  var aBits: int := if ra_amount <= 0.0 then 8 else 0;
  var lBits: int := if !handled then 16 else 0;
  var code: int := tBit + dBits + cBits + aBits + lBits;
  o := Out(code == 0, ra_amount, technique, techOk, confidence_level, confDisc,
           disclosed, onerous_identified, loss_recognized, handled, code);
  assert tBit >= 0 && dBits >= 0 && cBits >= 0 && aBits >= 0 && lBits >= 0;
}

// R9 — exact confidence ladder and the zero-amount gap, on the two
// confidence-requiring techniques.
method ConfidenceLadder() returns (zVaR: bool, hundredOk: bool, overCte: bool, zeroAmt: bool)
  ensures zVaR == false
  ensures hundredOk == true
  ensures overCte == false
  ensures zeroAmt == false
{
  var a := TwinCompute(10.0, 0.0, true, false, false, "VaR");
  var b := TwinCompute(10.0, 100.0, true, false, false, "VaR");
  var c := TwinCompute(10.0, 100.0001, true, false, false, "CTE");
  var d := TwinCompute(0.0, 99.0, true, false, false, "CoC");
  zVaR := a.confidence_disclosed;
  hundredOk := b.confidence_disclosed;
  overCte := c.confidence_disclosed;
  zeroAmt := d.ra_valid;
  assert a.confidence_disclosed == false;
  assert b.confidence_disclosed == true;
  assert c.confidence_disclosed == false;
  assert d.gaps_code == 8;
}

// Contract consumer: every top-level postcondition is asserted on arbitrary
// inputs; deleting or weakening an ensures breaks one of these assertions.
method TwinPostconditionConsumer(
  ra_amount: real,
  confidence_level: real,
  disclosed: bool,
  onerous_identified: bool,
  loss_recognized: bool,
  technique: seq<char>
)
{
  var o := TwinCompute(ra_amount, confidence_level, disclosed, onerous_identified, loss_recognized, technique);
  assert o.technique_ok == (technique == "VaR" || technique == "CTE" || technique == "CoC" || technique == "other");
  assert o.confidence_disclosed == (if technique == "VaR" || technique == "CTE" then confidence_level > 0.0 && confidence_level <= 100.0 else disclosed);
  assert o.onerous_properly_handled == (!onerous_identified || loss_recognized);
  assert o.gaps_code == (if !(technique == "VaR" || technique == "CTE" || technique == "CoC" || technique == "other") then 1 else 0)
    + (if !disclosed then 2 else 0)
    + (if (technique == "VaR" || technique == "CTE") && !o.confidence_disclosed then 4 else 0)
    + (if ra_amount <= 0.0 then 8 else 0)
    + (if !(!onerous_identified || loss_recognized) then 16 else 0);
  assert o.ra_valid == (o.gaps_code == 0);
  assert o.ra_amount == ra_amount;
  assert o.confidence_level_pct == confidence_level;
  assert o.disclosed == disclosed;
  assert o.onerous_contracts_identified == onerous_identified;
  assert o.loss_component_recognized == loss_recognized;
  assert o.technique == technique;
  assert o.ra_valid ==> (o.technique_ok && disclosed && o.confidence_disclosed && o.onerous_properly_handled && ra_amount > 0.0);
}

method ConcreteConsumer()
{
  var v := TwinCompute(1200.0, 99.5, true, false, false, "VaR");
  assert v.ra_valid;
  assert v.technique_ok && v.confidence_disclosed && v.gaps_code == 0;
  var w := TwinCompute(10.0, 0.0, true, false, false, "VaR");
  assert !w.confidence_disclosed && w.gaps_code == 4 && !w.ra_valid;
  var x := TwinCompute(10.0, 100.0, true, false, false, "CTE");
  assert x.confidence_disclosed && x.ra_valid;
  var y := TwinCompute(500.0, 0.0, true, true, false, "other");
  assert !y.onerous_properly_handled && y.gaps_code == 16 && !y.ra_valid;
  var z := TwinCompute(10.0, 50.0, false, false, false, "other");
  assert z.gaps_code == 2 && !z.ra_valid;
  var q, r, s, t := ConfidenceLadder();
  assert q == false;
  assert r == true;
  assert s == false;
  assert t == false;
}
