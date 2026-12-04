// Target: art-57-deposit-token-compliance-validator
// Dafny text-only model. Model of compute(pp)'s decision fields
// over exact int and seq<char>. NO float types anywhere.
// The driver applies the nine declared defaults, runs the four string tests,
// composes all note / regime / checklist strings and passes numeric codes:
// tc 0 = commercial-bank-deposit-token, 1 = central-bank-money-token,
// 2 = emt/e-money token, 3 = other; rr and lr 0 = PASS, 1 = FAIL, 2 = UNCLEAR;
// er 0 = PASS, 1 = PARTIAL, 2 = FAIL; ir 0 = PASS, 1 = INFO.
// This model decides the classification, the PASS count and the grade and
// returns the four result codes so the driver can compose notes from them.
// The regime / capital / checklist / static strings are assembled in the
// driver, matching kernel wording. Spec ids: S1-S7 are AGREED; CANDIDATE S8
// is a derived implication.

const CLASS_DEPOSIT_CONFIRMED: seq<char> := "DEPOSIT_TOKEN_CONFIRMED"
const CLASS_CBM_TOKEN: seq<char> := "CBM_TOKEN"
const CLASS_EMT_STABLECOIN: seq<char> := "EMT_STABLECOIN"
const CLASS_DEPOSIT_MISCLASSIFIED: seq<char> := "DEPOSIT_TOKEN_MISCLASSIFIED"
const CLASSIFICATION_UNCLEAR: seq<char> := "CLASSIFICATION_UNCLEAR"

function classify(tc: int, rr: int, lr: int): seq<char>
{
  if tc == 0 && rr == 0 && lr == 0 then CLASS_DEPOSIT_CONFIRMED
  else if tc == 1 then CLASS_CBM_TOKEN
  else if tc == 2 then CLASS_EMT_STABLECOIN
  else if lr == 1 || rr == 1 then CLASS_DEPOSIT_MISCLASSIFIED
  else CLASSIFICATION_UNCLEAR
}

function passCount(rr: int, lr: int, er: int, ir: int): int
{
  (if rr == 0 then 1 else 0) + (if lr == 0 then 1 else 0) + (if er == 0 then 1 else 0) + (if ir == 0 then 1 else 0)
}

function gradeFor(n: int): seq<char>
{
  if n == 4 then "A" else if n == 3 then "B" else if n == 2 then "C" else if n == 1 then "D" else "F"
}

lemma PassCountRange(rr: int, lr: int, er: int, ir: int)
  requires (rr == 0 || rr == 1 || rr == 2)
  requires (lr == 0 || lr == 1 || lr == 2)
  requires (er == 0 || er == 1 || er == 2)
  requires (ir == 0 || ir == 1)
  ensures passCount(rr, lr, er, ir) >= 0
  ensures passCount(rr, lr, er, ir) <= 4
{
  if rr == 0 { } else if rr == 1 { } else { }
  if lr == 0 { } else if lr == 1 { } else { }
  if er == 0 { } else if er == 1 { } else { }
  if ir == 0 { } else { }
}

lemma ConfirmedImpliesPass(tc: int, rr: int, lr: int)
  requires classify(tc, rr, lr) == CLASS_DEPOSIT_CONFIRMED
  ensures rr == 0 && lr == 0
{
  if tc == 0 { } else { }
  if rr == 0 { } else { }
  if lr == 0 { } else { }
}

datatype Out = Out(
  classification: seq<char>,
  classification__grade: seq<char>,
  pass__count: int,
  redemption__code: int,
  liability__code: int,
  eligibility__code: int,
  insurance__code: int
)

lemma FixtureDefaults()
  ensures passCount(2, 1, 2, 1) == 0
  ensures gradeFor(0) == "F"
  ensures classify(3, 2, 1) == CLASS_DEPOSIT_MISCLASSIFIED
{
}

lemma FixtureConfirmed()
  ensures passCount(0, 0, 0, 0) == 4
  ensures gradeFor(4) == "A"
  ensures classify(0, 0, 0) == CLASS_DEPOSIT_CONFIRMED
{
}

method TwinCompute(tc: int, rr: int, lr: int, er: int, ir: int) returns (o: Out)
  requires tc >= 0 && tc <= 3
  requires (rr == 0 || rr == 1 || rr == 2)
  requires (lr == 0 || lr == 1 || lr == 2)
  requires (er == 0 || er == 1 || er == 2)
  requires (ir == 0 || ir == 1)
  // SPEC S1
  ensures o.classification == classify(tc, rr, lr)
  // SPEC S2
  ensures o.classification__grade == gradeFor(passCount(rr, lr, er, ir))
  // SPEC S3
  ensures o.pass__count == passCount(rr, lr, er, ir)
  // SPEC S4
  ensures o.redemption__code == rr
  // SPEC S5
  ensures o.liability__code == lr
  // SPEC S6
  ensures o.eligibility__code == er
  // SPEC S7
  ensures o.insurance__code == ir
  // CANDIDATE S8
  ensures (o.classification == CLASS_DEPOSIT_CONFIRMED) ==> (o.redemption__code == 0 && o.liability__code == 0)
{
  PassCountRange(rr, lr, er, ir);
  o := Out(classify(tc, rr, lr), gradeFor(passCount(rr, lr, er, ir)), passCount(rr, lr, er, ir), rr, lr, er, ir);
}

method AssertSpec(tc: int, rr: int, lr: int, er: int, ir: int)
  requires tc >= 0 && tc <= 3
  requires (rr == 0 || rr == 1 || rr == 2)
  requires (lr == 0 || lr == 1 || lr == 2)
  requires (er == 0 || er == 1 || er == 2)
  requires (ir == 0 || ir == 1)
{
  var o := TwinCompute(tc, rr, lr, er, ir);
  assert o.classification == classify(tc, rr, lr);
  assert o.classification__grade == gradeFor(passCount(rr, lr, er, ir));
  assert o.pass__count == passCount(rr, lr, er, ir);
  assert o.redemption__code == rr;
  assert o.liability__code == lr;
  assert o.eligibility__code == er;
  assert o.insurance__code == ir;
  assert (o.classification == CLASS_DEPOSIT_CONFIRMED) ==> (o.redemption__code == 0 && o.liability__code == 0);
  FixtureDefaults();
  FixtureConfirmed();
  var a := TwinCompute(3, 2, 1, 2, 1);
  assert a.pass__count == 0;
  assert a.classification__grade == "F";
  assert a.classification == CLASS_DEPOSIT_MISCLASSIFIED;
  var b := TwinCompute(0, 0, 0, 0, 0);
  assert b.pass__count == 4;
  assert b.classification__grade == "A";
  assert b.classification == CLASS_DEPOSIT_CONFIRMED;
}
