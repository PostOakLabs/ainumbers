// Target: art-146-nis2-governance-readiness-checker
// Row: DAFNY-HY4-ART146 (Hy4 Dafny lane, 2026-12-15)
//
// Model of compute(pp)'s output_payload and compliance_flags over EXACT values:
// the review age is a Dafny real (exact rational), control counts are ints,
// and all text is seq<char>. There is NO float type anywhere in this model.
// No unsound escape hatches, no axiomatised facts, no by (compute).
//
// SCOPE.
//  - compute(pp) is the pure function under test. buildArtifact, execution_hash,
//    chain metadata and audit_signature are outside it and are not modelled.
//  - The six controls are read with strict `=== true`. TwinComputeFull takes
//    each as an (isBool, value) pair and applies `isBool && value`; TwinCompute
//    takes the six already-decided booleans. Compute is the shared definition.
//  - board_review_age_days arrives as three raw slots: isNum, finite, and an
//    exact rational value, plus a nullish flag. Number(null) and an absent
//    property both become the finite real 0 (kernel destructuring default).
//    A non-finite number becomes NoReal (stale). Non-numeric, non-null inputs
//    (numeric strings, booleans, objects) are out of contract and map to the
//    stale slot; no supplied or derived vector exercises them.
//  - The JS driver converts a finite JS number to an exact decimal rational
//    by its decimal spelling. Values beyond 2^53 and non-I-JSON values are
//    out of scope, as in the other Hy4 Dafny rows.
//  - A real double is a dyadic rational; the decimal-spelling conversion is
//    an exact rational whose JS round-trip is the original finite double for
//    all vectors used here. Any residual difference is measured, not proved.

datatype OptReal = NoReal | RealVal(v: real)

datatype RawPP = RawPP(
  c0IsBool: bool, c0Val: bool,
  c1IsBool: bool, c1Val: bool,
  c2IsBool: bool, c2Val: bool,
  c3IsBool: bool, c3Val: bool,
  c4IsBool: bool, c4Val: bool,
  c5IsBool: bool, c5Val: bool,
  reviewIsNum: bool,
  reviewFinite: bool,
  reviewNullish: bool,
  reviewValue: real
)

datatype Out = Out(
  governance_grade: seq<char>,
  controls_met: int,
  total_controls: int,
  gaps: seq<seq<char>>,
  board_action_items: seq<seq<char>>,
  personal_liability_risk: bool,
  board_review_age_days: OptReal,
  compliance_flags: seq<seq<char>>
)

// ---- kernel constants, in kernel order ----

const C0: seq<char> := "board_approved_art21_measures"
const C1: seq<char> := "board_receives_quarterly_status_updates"
const C2: seq<char> := "ciso_or_equivalent_designated"
const C3: seq<char> := "board_cybersecurity_training_completed"
const C4: seq<char> := "training_covers_threat_landscape"
const C5: seq<char> := "training_covers_incident_response"
const STALE: seq<char> := "board_review_stale"

const A0: seq<char> := "Board must formally approve all Art. 21 cybersecurity risk-management measures (Directive Art. 20(1))"
const A1: seq<char> := "Establish quarterly board-level cybersecurity status reporting cadence"
const A2: seq<char> := "Designate a CISO or equivalent cybersecurity officer with board-level accountability"
const A3: seq<char> := "Schedule and complete NIS2-mandated cybersecurity training for all management-body members"
const A4: seq<char> := "Confirm training curriculum includes sector-specific threat landscape and risk context"
const A5: seq<char> := "Confirm training curriculum covers Art. 23 incident-reporting clocks (24h/72h/30d)"
const ASTALE: seq<char> := "Schedule overdue board cybersecurity review — last review is more than 12 months ago"

// ---- raw slot decisions (TwinComputeFull performs these; the driver does not) ----

function Dec0(r: RawPP): bool { r.c0IsBool && r.c0Val }
function Dec1(r: RawPP): bool { r.c1IsBool && r.c1Val }
function Dec2(r: RawPP): bool { r.c2IsBool && r.c2Val }
function Dec3(r: RawPP): bool { r.c3IsBool && r.c3Val }
function Dec4(r: RawPP): bool { r.c4IsBool && r.c4Val }
function Dec5(r: RawPP): bool { r.c5IsBool && r.c5Val }

// Number(null) === 0; an absent property is defaulted to null by destructuring.
function CoerceReview(r: RawPP): OptReal
{
  if r.reviewIsNum then
    if r.reviewFinite then RealVal(r.reviewValue) else NoReal
  else if r.reviewNullish then RealVal(0.0)
  else NoReal
}

function Stale(rev: OptReal): bool
{
  match rev
  case NoReal => true
  case RealVal(v) => v < 0.0 || v > 365.0
}

function CountTrue(cs: seq<bool>): int
  decreases |cs|
{
  if |cs| == 0 then 0 else (if cs[0] then 1 else 0) + CountTrue(cs[1..])
}

function {:opaque} Grade(met: int): seq<char>
{
  if met >= 6 then "A"
  else if met >= 5 then "B"
  else if met >= 3 then "C"
  else "D"
}

function GapName(i: int): seq<char>
  requires 0 <= i < 6
{
  if i == 0 then C0
  else if i == 1 then C1
  else if i == 2 then C2
  else if i == 3 then C3
  else if i == 4 then C4
  else C5
}

// The kernel pushes one gap per unmet control in CONTROLS order, then the
// stale-review gap. This is a pure ordered-list construction.
function Gaps(cs: seq<bool>, stale: bool): seq<seq<char>>
  requires |cs| <= 6
  decreases |cs|
{
  if |cs| == 0 then (if stale then [STALE] else [])
  else (if cs[0] then [] else [GapName(6 - |cs|)]) + Gaps(cs[1..], stale)
}

function ActionFor(g: seq<char>): seq<char>
{
  if g == C0 then A0
  else if g == C1 then A1
  else if g == C2 then A2
  else if g == C3 then A3
  else if g == C4 then A4
  else if g == C5 then A5
  else if g == STALE then ASTALE
  else "Address gap: " + g
}

function ActionItems(gs: seq<seq<char>>): seq<seq<char>>
  decreases |gs|
{
  if |gs| == 0 then [] else [ActionFor(gs[0])] + ActionItems(gs[1..])
}

function Contains(xs: seq<seq<char>>, x: seq<char>): bool
  decreases |xs|
{
  if |xs| == 0 then false else xs[0] == x || Contains(xs[1..], x)
}

function GapCount(gs: seq<seq<char>>): int
  decreases |gs|
{
  if |gs| == 0 then 0 else 1 + GapCount(gs[1..])
}

function Flags(grade: seq<char>, liability: bool, ready: bool): seq<seq<char>>
{
  ["NIS2_GOVERNANCE_ASSESSED", "NIS2_GOVERNANCE_GRADE_" + grade] +
  (if liability then ["NIS2_PERSONAL_LIABILITY_RISK"] else []) +
  (if ready then ["NIS2_GOVERNANCE_READY"] else [])
}

function {:opaque} Compute(
  a0: bool, a1: bool, a2: bool, a3: bool, a4: bool, a5: bool, rev: OptReal
): Out
{
  var cs := [a0, a1, a2, a3, a4, a5];
  var stale := Stale(rev);
  var gs := Gaps(cs, stale);
  var met := CountTrue(cs);
  var liability := !a0 || stale;
  Out(
    Grade(met),
    met,
    6,
    gs,
    ActionItems(gs),
    liability,
    rev,
    Flags(Grade(met), liability, |gs| == 0)
  )
}

// ---- supporting lemmas (all with satisfiable preconditions) ----

lemma ContainsConcat(xs: seq<seq<char>>, ys: seq<seq<char>>, x: seq<char>)
  ensures Contains(xs + ys, x) == (Contains(xs, x) || Contains(ys, x))
  decreases |xs|
{
  if |xs| == 0 {
    assert xs + ys == ys;
  } else {
    assert xs + ys == [xs[0]] + (xs[1..] + ys);
    ContainsConcat(xs[1..], ys, x);
  }
}

lemma ContainsPair(a: seq<char>, b: seq<char>, x: seq<char>)
  requires a != x && b != x
  ensures !Contains([a, b], x)
{
  assert Contains([], x) == false;
  assert Contains([b], x) == (b == x || Contains([], x));
  assert Contains([a, b], x) == (a == x || Contains([b], x));
}

lemma GapCountConcat(xs: seq<seq<char>>, ys: seq<seq<char>>)
  ensures GapCount(xs + ys) == GapCount(xs) + GapCount(ys)
  decreases |xs|
{
  if |xs| == 0 {
    assert xs + ys == ys;
  } else {
    assert xs + ys == [xs[0]] + (xs[1..] + ys);
    GapCountConcat(xs[1..], ys);
  }
}

lemma CountTrueTail(cs: seq<bool>)
  requires |cs| > 0
  ensures CountTrue(cs) == (if cs[0] then 1 else 0) + CountTrue(cs[1..])
{
}

lemma CountTrueBounds(cs: seq<bool>)
  ensures 0 <= CountTrue(cs) <= |cs|
  decreases |cs|
{
  if |cs| > 0 { CountTrueBounds(cs[1..]); }
}

lemma CountTrueConcat(xs: seq<bool>, ys: seq<bool>)
  ensures CountTrue(xs + ys) == CountTrue(xs) + CountTrue(ys)
  decreases |xs|
{
  if |xs| == 0 {
    assert xs + ys == ys;
  } else {
    assert xs + ys == [xs[0]] + (xs[1..] + ys);
    CountTrueConcat(xs[1..], ys);
  }
}

lemma GapNameNotStale(i: int)
  requires 0 <= i < 6
  ensures GapName(i) != STALE
{
}

lemma GapsCount(cs: seq<bool>, stale: bool)
  requires |cs| <= 6
  ensures GapCount(Gaps(cs, stale)) == |cs| - CountTrue(cs) + (if stale then 1 else 0)
  decreases |cs|
{
  if |cs| > 0 {
    var head := if cs[0] then [] else [GapName(6 - |cs|)];
    assert Gaps(cs, stale) == head + Gaps(cs[1..], stale);
    GapCountConcat(head, Gaps(cs[1..], stale));
    GapsCount(cs[1..], stale);
  }
}

lemma GapsContainsStale(cs: seq<bool>, stale: bool)
  requires |cs| <= 6
  ensures Contains(Gaps(cs, stale), STALE) == stale
  decreases |cs|
{
  if |cs| == 0 {
  } else {
    var nm := GapName(6 - |cs|);
    GapNameNotStale(6 - |cs|);
    assert nm != STALE;
    var head := if cs[0] then [] else [nm];
    assert Gaps(cs, stale) == head + Gaps(cs[1..], stale);
    ContainsConcat(head, Gaps(cs[1..], stale), STALE);
    GapsContainsStale(cs[1..], stale);
  }
}

lemma ActionItemsCount(gs: seq<seq<char>>)
  ensures |ActionItems(gs)| == |gs|
  decreases |gs|
{
  if |gs| > 0 { ActionItemsCount(gs[1..]); }
}

lemma FlagsAssessed(grade: seq<char>, liability: bool, ready: bool)
  ensures Contains(Flags(grade, liability, ready), "NIS2_GOVERNANCE_ASSESSED")
{
}

lemma FlagsGrade(grade: seq<char>, liability: bool, ready: bool)
  ensures Contains(Flags(grade, liability, ready), "NIS2_GOVERNANCE_GRADE_" + grade)
{
}

lemma GradeFlagNotLiability(grade: seq<char>)
  ensures "NIS2_GOVERNANCE_GRADE_" + grade != "NIS2_PERSONAL_LIABILITY_RISK"
{
  var s := "NIS2_GOVERNANCE_GRADE_" + grade;
  var t := "NIS2_PERSONAL_LIABILITY_RISK";
  assert s[5] == 'G';
  assert t[5] == 'P';
  if s == t { assert s[5] == t[5]; }
}

lemma GradeFlagNotReady(grade: seq<char>)
  ensures "NIS2_GOVERNANCE_GRADE_" + grade != "NIS2_GOVERNANCE_READY"
{
  var s := "NIS2_GOVERNANCE_GRADE_" + grade;
  var t := "NIS2_GOVERNANCE_READY";
  assert s[16] == 'G';
  assert t[16] == 'R';
  if s == t { assert s[16] == t[16]; }
}

lemma FlagsLiability(grade: seq<char>, liability: bool, ready: bool)
  ensures Contains(Flags(grade, liability, ready), "NIS2_PERSONAL_LIABILITY_RISK") == liability
{
  var a := ["NIS2_GOVERNANCE_ASSESSED", "NIS2_GOVERNANCE_GRADE_" + grade];
  var b := if liability then ["NIS2_PERSONAL_LIABILITY_RISK"] else [];
  var c := if ready then ["NIS2_GOVERNANCE_READY"] else [];
  assert Flags(grade, liability, ready) == a + b + c;
  assert (a + b) + c == a + (b + c);
  GradeFlagNotLiability(grade);
  ContainsPair("NIS2_GOVERNANCE_ASSESSED", "NIS2_GOVERNANCE_GRADE_" + grade, "NIS2_PERSONAL_LIABILITY_RISK");
  assert !Contains(a, "NIS2_PERSONAL_LIABILITY_RISK");
  ContainsConcat(a, b + c, "NIS2_PERSONAL_LIABILITY_RISK");
  ContainsConcat(b, c, "NIS2_PERSONAL_LIABILITY_RISK");
  if liability {
    assert b == ["NIS2_PERSONAL_LIABILITY_RISK"];
    assert Contains(b, "NIS2_PERSONAL_LIABILITY_RISK");
  } else {
    assert b == [];
    assert !Contains(b, "NIS2_PERSONAL_LIABILITY_RISK");
  }
  if ready {
    assert c == ["NIS2_GOVERNANCE_READY"];
    assert "NIS2_GOVERNANCE_READY" != "NIS2_PERSONAL_LIABILITY_RISK";
    assert !Contains(c, "NIS2_PERSONAL_LIABILITY_RISK");
  } else {
    assert c == [];
    assert !Contains(c, "NIS2_PERSONAL_LIABILITY_RISK");
  }
}

lemma FlagsReady(grade: seq<char>, liability: bool, ready: bool)
  ensures Contains(Flags(grade, liability, ready), "NIS2_GOVERNANCE_READY") == ready
{
  var a := ["NIS2_GOVERNANCE_ASSESSED", "NIS2_GOVERNANCE_GRADE_" + grade];
  var b := if liability then ["NIS2_PERSONAL_LIABILITY_RISK"] else [];
  var c := if ready then ["NIS2_GOVERNANCE_READY"] else [];
  assert Flags(grade, liability, ready) == a + b + c;
  assert (a + b) + c == a + (b + c);
  GradeFlagNotReady(grade);
  ContainsPair("NIS2_GOVERNANCE_ASSESSED", "NIS2_GOVERNANCE_GRADE_" + grade, "NIS2_GOVERNANCE_READY");
  assert !Contains(a, "NIS2_GOVERNANCE_READY");
  ContainsConcat(a, b + c, "NIS2_GOVERNANCE_READY");
  ContainsConcat(b, c, "NIS2_GOVERNANCE_READY");
  if liability {
    assert b == ["NIS2_PERSONAL_LIABILITY_RISK"];
    assert "NIS2_PERSONAL_LIABILITY_RISK" != "NIS2_GOVERNANCE_READY";
    assert !Contains(b, "NIS2_GOVERNANCE_READY");
  } else {
    assert b == [];
    assert !Contains(b, "NIS2_GOVERNANCE_READY");
  }
  if ready {
    assert c == ["NIS2_GOVERNANCE_READY"];
    assert Contains(c, "NIS2_GOVERNANCE_READY");
  } else {
    assert c == [];
    assert !Contains(c, "NIS2_GOVERNANCE_READY");
  }
}

lemma GradeBands(cs: seq<bool>)
  ensures (Grade(CountTrue(cs)) == "A") == (CountTrue(cs) >= 6)
  ensures (Grade(CountTrue(cs)) == "B") == (CountTrue(cs) >= 5 && CountTrue(cs) < 6)
  ensures (Grade(CountTrue(cs)) == "C") == (CountTrue(cs) >= 3 && CountTrue(cs) < 5)
  ensures (Grade(CountTrue(cs)) == "D") == (CountTrue(cs) < 3)
{
  reveal Grade();
  CountTrueBounds(cs);
}

lemma StaleNoReal()
  ensures Stale(NoReal)
{
}

lemma StaleRealVal(v: real)
  ensures Stale(RealVal(v)) == (v < 0.0 || v > 365.0)
{
}

// ---- decided entry point ----

method TwinCompute(
  a0: bool, a1: bool, a2: bool, a3: bool, a4: bool, a5: bool, rev: OptReal
) returns (o: Out)
  // SPEC S1
  ensures o.governance_grade == Grade(CountTrue([a0, a1, a2, a3, a4, a5]))
  // SPEC S2
  ensures o.controls_met == CountTrue([a0, a1, a2, a3, a4, a5])
  // SPEC S3
  ensures o.total_controls == 6
  // SPEC S4
  ensures o.gaps == Gaps([a0, a1, a2, a3, a4, a5], Stale(rev))
  // SPEC S5
  ensures o.board_action_items == ActionItems(o.gaps)
  // SPEC S6
  ensures o.personal_liability_risk == (!a0 || Stale(rev))
  // SPEC S7
  ensures o.board_review_age_days == rev
  // SPEC S8
  ensures o.compliance_flags == Flags(o.governance_grade, o.personal_liability_risk, |o.gaps| == 0)
  // SPEC S9
  ensures 0 <= o.controls_met <= 6
  // SPEC S10
  ensures (o.governance_grade == "A") == (o.controls_met >= 6)
  // SPEC S11
  ensures (o.governance_grade == "B") == (o.controls_met >= 5 && o.controls_met < 6)
  // SPEC S12
  ensures (o.governance_grade == "C") == (o.controls_met >= 3 && o.controls_met < 5)
  // SPEC S13
  ensures (o.governance_grade == "D") == (o.controls_met < 3)
  // SPEC S14
  ensures Contains(o.gaps, STALE) == Stale(rev)
  // SPEC S15
  ensures GapCount(o.gaps) == 6 - o.controls_met + (if Stale(rev) then 1 else 0)
  // SPEC S16
  ensures |o.board_action_items| == |o.gaps|
  // SPEC S17
  ensures Contains(o.compliance_flags, "NIS2_GOVERNANCE_ASSESSED")
  // SPEC S18
  ensures Contains(o.compliance_flags, "NIS2_GOVERNANCE_GRADE_" + o.governance_grade)
  // SPEC S19
  ensures Contains(o.compliance_flags, "NIS2_PERSONAL_LIABILITY_RISK") == o.personal_liability_risk
  // SPEC S20
  ensures Contains(o.compliance_flags, "NIS2_GOVERNANCE_READY") == (|o.gaps| == 0)
  // SPEC S21
  ensures o == Compute(a0, a1, a2, a3, a4, a5, rev)
{
  var cs := [a0, a1, a2, a3, a4, a5];
  reveal Compute();
  reveal Grade();
  o := Compute(a0, a1, a2, a3, a4, a5, rev);
  CountTrueBounds(cs);
  GradeBands(cs);
  GapsCount(cs, Stale(rev));
  GapsContainsStale(cs, Stale(rev));
  ActionItemsCount(o.gaps);
  FlagsAssessed(o.governance_grade, o.personal_liability_risk, |o.gaps| == 0);
  FlagsGrade(o.governance_grade, o.personal_liability_risk, |o.gaps| == 0);
  FlagsLiability(o.governance_grade, o.personal_liability_risk, |o.gaps| == 0);
  FlagsReady(o.governance_grade, o.personal_liability_risk, |o.gaps| == 0);
}

// ---- raw-input entry point: every slot conversion and decision ----

method TwinComputeFull(r: RawPP) returns (o: Out)
  // SPEC F1
  ensures o.controls_met == CountTrue([Dec0(r), Dec1(r), Dec2(r), Dec3(r), Dec4(r), Dec5(r)])
  // SPEC F2
  ensures o.board_review_age_days == CoerceReview(r)
  // SPEC F3
  ensures o.personal_liability_risk == (!Dec0(r) || Stale(CoerceReview(r)))
  // SPEC F4
  ensures Stale(CoerceReview(r)) ==> Contains(o.gaps, STALE)
  // SPEC F5
  ensures !Stale(CoerceReview(r)) ==> !Contains(o.gaps, STALE)
  // SPEC F6
  ensures o.gaps == Gaps([Dec0(r), Dec1(r), Dec2(r), Dec3(r), Dec4(r), Dec5(r)], Stale(CoerceReview(r)))
  // SPEC F7
  ensures o == Compute(Dec0(r), Dec1(r), Dec2(r), Dec3(r), Dec4(r), Dec5(r), CoerceReview(r))
  // SPEC F8
  ensures r.reviewIsNum && !r.reviewFinite ==> Stale(CoerceReview(r))
  // SPEC F9
  ensures !r.reviewIsNum && r.reviewNullish ==> CoerceReview(r) == RealVal(0.0)
  // SPEC F10
  ensures o.compliance_flags == Flags(o.governance_grade, o.personal_liability_risk, |o.gaps| == 0)
{
  var rev := CoerceReview(r);
  o := TwinCompute(Dec0(r), Dec1(r), Dec2(r), Dec3(r), Dec4(r), Dec5(r), rev);
}

// ---- contract consumer (the mutation gate reads TwinCompute's ensures) ----

method ContractConsumer(r: RawPP) returns (o: Out)
  ensures o.governance_grade == Grade(CountTrue([Dec0(r), Dec1(r), Dec2(r), Dec3(r), Dec4(r), Dec5(r)]))
  ensures o.board_review_age_days == CoerceReview(r)
  ensures o.personal_liability_risk == (!Dec0(r) || Stale(CoerceReview(r)))
  ensures o == Compute(Dec0(r), Dec1(r), Dec2(r), Dec3(r), Dec4(r), Dec5(r), CoerceReview(r))
{
  reveal Compute();
  reveal Grade();
  o := TwinComputeFull(r);
}

// Load-bearing consumer over SYMBOLIC inputs. Every assertion below is proved
// only from TwinCompute's ensures: this method invokes no lemma and reveals no
// opaque declaration, so any survivor clause that is dropped or weakened makes
// this method fail to verify. Grade and Compute are {:opaque} so the producer's
// body-derived facts cannot substitute for the published contract here.
method ContractConsumerClauses(
  a0: bool, a1: bool, a2: bool, a3: bool, a4: bool, a5: bool, rev: OptReal
)
{
  var o := TwinCompute(a0, a1, a2, a3, a4, a5, rev);
  assert o.governance_grade == Grade(CountTrue([a0, a1, a2, a3, a4, a5]));
  assert o.controls_met == CountTrue([a0, a1, a2, a3, a4, a5]);
  assert o.total_controls == 6;
  assert o.gaps == Gaps([a0, a1, a2, a3, a4, a5], Stale(rev));
  assert o.personal_liability_risk == (!a0 || Stale(rev));
  assert 0 <= o.controls_met <= 6;
  assert (o.governance_grade == "A") == (o.controls_met >= 6);
  assert (o.governance_grade == "B") == (o.controls_met >= 5 && o.controls_met < 6);
  assert (o.governance_grade == "C") == (o.controls_met >= 3 && o.controls_met < 5);
  assert (o.governance_grade == "D") == (o.controls_met < 3);
  assert GapCount(o.gaps) == 6 - o.controls_met + (if Stale(rev) then 1 else 0);
}

method AssertSpec()
{
  // Ground concatenation facts used by the concrete flag-list witnesses.
  assert "NIS2_GOVERNANCE_GRADE_" + "A" == "NIS2_GOVERNANCE_GRADE_A";
  assert "NIS2_GOVERNANCE_GRADE_" + "B" == "NIS2_GOVERNANCE_GRADE_B";
  assert "NIS2_GOVERNANCE_GRADE_" + "C" == "NIS2_GOVERNANCE_GRADE_C";
  assert "NIS2_GOVERNANCE_GRADE_" + "D" == "NIS2_GOVERNANCE_GRADE_D";
  // Grade A, fresh 90 days, all six controls met, no liability.
  var w1 := TwinCompute(true, true, true, true, true, true, RealVal(90.0));
  var c_w1 := [true, true, true, true, true, true];
  assert w1.governance_grade == Grade(CountTrue(c_w1)); // S1
  assert w1.controls_met == CountTrue(c_w1); // S2
  assert w1.total_controls == 6; // S3
  assert w1.gaps == Gaps(c_w1, Stale(RealVal(90.0))); // S4
  assert w1.board_action_items == ActionItems(w1.gaps); // S5
  assert w1.personal_liability_risk == (!true || Stale(RealVal(90.0))); // S6
  assert w1.board_review_age_days == RealVal(90.0); // S7
  assert w1.compliance_flags == Flags(w1.governance_grade, w1.personal_liability_risk, |w1.gaps| == 0); // S8
  assert 0 <= w1.controls_met <= 6; // S9
  assert (w1.governance_grade == "A") == (w1.controls_met >= 6); // S10
  assert (w1.governance_grade == "B") == (w1.controls_met >= 5 && w1.controls_met < 6); // S11
  assert (w1.governance_grade == "C") == (w1.controls_met >= 3 && w1.controls_met < 5); // S12
  assert (w1.governance_grade == "D") == (w1.controls_met < 3); // S13
  assert Contains(w1.gaps, STALE) == Stale(RealVal(90.0)); // S14
  assert GapCount(w1.gaps) == 6 - w1.controls_met + (if Stale(RealVal(90.0)) then 1 else 0); // S15
  assert |w1.board_action_items| == |w1.gaps|; // S16
  assert Contains(w1.compliance_flags, "NIS2_GOVERNANCE_ASSESSED"); // S17
  assert Contains(w1.compliance_flags, "NIS2_GOVERNANCE_GRADE_" + w1.governance_grade); // S18
  assert Contains(w1.compliance_flags, "NIS2_PERSONAL_LIABILITY_RISK") == w1.personal_liability_risk; // S19
  assert Contains(w1.compliance_flags, "NIS2_GOVERNANCE_READY") == (|w1.gaps| == 0); // S20
  assert w1 == Compute(true, true, true, true, true, true, RealVal(90.0)); // S21
  // Concrete payload reduction below needs the producer's definition. This is
  // a wrapper (R5-excluded); ContractConsumerClauses stays reveal-free.
  reveal Compute();
  reveal Grade();
  assert w1.controls_met == 6;
  assert w1.governance_grade == "A";
  assert w1.gaps == [];
  assert w1.board_action_items == [];
  assert w1.board_review_age_days == RealVal(90.0);
  assert w1.personal_liability_risk == false;
  assert w1.compliance_flags == ["NIS2_GOVERNANCE_ASSESSED", "NIS2_GOVERNANCE_GRADE_A", "NIS2_GOVERNANCE_READY"];
  assert w1.governance_grade != "B" && w1.governance_grade != "C" && w1.governance_grade != "D";
  assert GapCount(w1.gaps) == 0;
  assert |w1.board_action_items| == 0;
  assert Contains(w1.gaps, STALE) == false;
  assert Contains(w1.compliance_flags, "NIS2_PERSONAL_LIABILITY_RISK") == false;
  assert Contains(w1.compliance_flags, "NIS2_GOVERNANCE_READY") == true;

  // Grade B, fresh 365-day boundary, five controls met (a5 missing), fresh-no-liability.
  var w2 := TwinCompute(true, true, true, true, true, false, RealVal(365.0));
  var c_w2 := [true, true, true, true, true, false];
  assert w2.governance_grade == Grade(CountTrue(c_w2)); // S1
  assert w2.controls_met == CountTrue(c_w2); // S2
  assert w2.total_controls == 6; // S3
  assert w2.gaps == Gaps(c_w2, Stale(RealVal(365.0))); // S4
  assert w2.board_action_items == ActionItems(w2.gaps); // S5
  assert w2.personal_liability_risk == (!true || Stale(RealVal(365.0))); // S6
  assert w2.board_review_age_days == RealVal(365.0); // S7
  assert w2.compliance_flags == Flags(w2.governance_grade, w2.personal_liability_risk, |w2.gaps| == 0); // S8
  assert 0 <= w2.controls_met <= 6; // S9
  assert (w2.governance_grade == "A") == (w2.controls_met >= 6); // S10
  assert (w2.governance_grade == "B") == (w2.controls_met >= 5 && w2.controls_met < 6); // S11
  assert (w2.governance_grade == "C") == (w2.controls_met >= 3 && w2.controls_met < 5); // S12
  assert (w2.governance_grade == "D") == (w2.controls_met < 3); // S13
  assert Contains(w2.gaps, STALE) == Stale(RealVal(365.0)); // S14
  assert GapCount(w2.gaps) == 6 - w2.controls_met + (if Stale(RealVal(365.0)) then 1 else 0); // S15
  assert |w2.board_action_items| == |w2.gaps|; // S16
  assert Contains(w2.compliance_flags, "NIS2_GOVERNANCE_ASSESSED"); // S17
  assert Contains(w2.compliance_flags, "NIS2_GOVERNANCE_GRADE_" + w2.governance_grade); // S18
  assert Contains(w2.compliance_flags, "NIS2_PERSONAL_LIABILITY_RISK") == w2.personal_liability_risk; // S19
  assert Contains(w2.compliance_flags, "NIS2_GOVERNANCE_READY") == (|w2.gaps| == 0); // S20
  assert w2 == Compute(true, true, true, true, true, false, RealVal(365.0)); // S21
  assert w2.controls_met == 5;
  assert w2.governance_grade == "B";
  assert w2.gaps == [C5];
  assert w2.board_action_items == [A5];
  assert w2.board_review_age_days == RealVal(365.0);
  assert w2.personal_liability_risk == false;
  assert w2.compliance_flags == ["NIS2_GOVERNANCE_ASSESSED", "NIS2_GOVERNANCE_GRADE_B"];
  assert w2.governance_grade != "A" && w2.governance_grade != "C" && w2.governance_grade != "D";
  assert GapCount(w2.gaps) == 1;
  assert |w2.board_action_items| == 1;
  assert Contains(w2.gaps, STALE) == false;
  assert Contains(w2.compliance_flags, "NIS2_PERSONAL_LIABILITY_RISK") == false;
  assert Contains(w2.compliance_flags, "NIS2_GOVERNANCE_READY") == false;

  // Grade C, fresh 0 days, exactly three controls met, fresh-no-liability.
  var w3 := TwinCompute(true, true, true, false, false, false, RealVal(0.0));
  var c_w3 := [true, true, true, false, false, false];
  assert w3.governance_grade == Grade(CountTrue(c_w3)); // S1
  assert w3.controls_met == CountTrue(c_w3); // S2
  assert w3.total_controls == 6; // S3
  assert w3.gaps == Gaps(c_w3, Stale(RealVal(0.0))); // S4
  assert w3.board_action_items == ActionItems(w3.gaps); // S5
  assert w3.personal_liability_risk == (!true || Stale(RealVal(0.0))); // S6
  assert w3.board_review_age_days == RealVal(0.0); // S7
  assert w3.compliance_flags == Flags(w3.governance_grade, w3.personal_liability_risk, |w3.gaps| == 0); // S8
  assert 0 <= w3.controls_met <= 6; // S9
  assert (w3.governance_grade == "A") == (w3.controls_met >= 6); // S10
  assert (w3.governance_grade == "B") == (w3.controls_met >= 5 && w3.controls_met < 6); // S11
  assert (w3.governance_grade == "C") == (w3.controls_met >= 3 && w3.controls_met < 5); // S12
  assert (w3.governance_grade == "D") == (w3.controls_met < 3); // S13
  assert Contains(w3.gaps, STALE) == Stale(RealVal(0.0)); // S14
  assert GapCount(w3.gaps) == 6 - w3.controls_met + (if Stale(RealVal(0.0)) then 1 else 0); // S15
  assert |w3.board_action_items| == |w3.gaps|; // S16
  assert Contains(w3.compliance_flags, "NIS2_GOVERNANCE_ASSESSED"); // S17
  assert Contains(w3.compliance_flags, "NIS2_GOVERNANCE_GRADE_" + w3.governance_grade); // S18
  assert Contains(w3.compliance_flags, "NIS2_PERSONAL_LIABILITY_RISK") == w3.personal_liability_risk; // S19
  assert Contains(w3.compliance_flags, "NIS2_GOVERNANCE_READY") == (|w3.gaps| == 0); // S20
  assert w3 == Compute(true, true, true, false, false, false, RealVal(0.0)); // S21
  assert w3.controls_met == 3;
  assert w3.governance_grade == "C";
  assert w3.gaps == [C3, C4, C5];
  assert w3.board_action_items == [A3, A4, A5];
  assert w3.board_review_age_days == RealVal(0.0);
  assert w3.personal_liability_risk == false;
  assert w3.compliance_flags == ["NIS2_GOVERNANCE_ASSESSED", "NIS2_GOVERNANCE_GRADE_C"];
  assert w3.governance_grade != "A" && w3.governance_grade != "B" && w3.governance_grade != "D";
  assert GapCount(w3.gaps) == 3;
  assert |w3.board_action_items| == 3;
  assert Contains(w3.gaps, STALE) == false;
  assert Contains(w3.compliance_flags, "NIS2_PERSONAL_LIABILITY_RISK") == false;
  assert Contains(w3.compliance_flags, "NIS2_GOVERNANCE_READY") == false;

  // Grade D, fresh 10 days, two controls met with a0 true, fresh-no-liability.
  var w4 := TwinCompute(true, true, false, false, false, false, RealVal(10.0));
  var c_w4 := [true, true, false, false, false, false];
  assert w4.governance_grade == Grade(CountTrue(c_w4)); // S1
  assert w4.controls_met == CountTrue(c_w4); // S2
  assert w4.total_controls == 6; // S3
  assert w4.gaps == Gaps(c_w4, Stale(RealVal(10.0))); // S4
  assert w4.board_action_items == ActionItems(w4.gaps); // S5
  assert w4.personal_liability_risk == (!true || Stale(RealVal(10.0))); // S6
  assert w4.board_review_age_days == RealVal(10.0); // S7
  assert w4.compliance_flags == Flags(w4.governance_grade, w4.personal_liability_risk, |w4.gaps| == 0); // S8
  assert 0 <= w4.controls_met <= 6; // S9
  assert (w4.governance_grade == "A") == (w4.controls_met >= 6); // S10
  assert (w4.governance_grade == "B") == (w4.controls_met >= 5 && w4.controls_met < 6); // S11
  assert (w4.governance_grade == "C") == (w4.controls_met >= 3 && w4.controls_met < 5); // S12
  assert (w4.governance_grade == "D") == (w4.controls_met < 3); // S13
  assert Contains(w4.gaps, STALE) == Stale(RealVal(10.0)); // S14
  assert GapCount(w4.gaps) == 6 - w4.controls_met + (if Stale(RealVal(10.0)) then 1 else 0); // S15
  assert |w4.board_action_items| == |w4.gaps|; // S16
  assert Contains(w4.compliance_flags, "NIS2_GOVERNANCE_ASSESSED"); // S17
  assert Contains(w4.compliance_flags, "NIS2_GOVERNANCE_GRADE_" + w4.governance_grade); // S18
  assert Contains(w4.compliance_flags, "NIS2_PERSONAL_LIABILITY_RISK") == w4.personal_liability_risk; // S19
  assert Contains(w4.compliance_flags, "NIS2_GOVERNANCE_READY") == (|w4.gaps| == 0); // S20
  assert w4 == Compute(true, true, false, false, false, false, RealVal(10.0)); // S21
  assert w4.controls_met == 2;
  assert w4.governance_grade == "D";
  assert w4.gaps == [C2, C3, C4, C5];
  assert w4.board_action_items == [A2, A3, A4, A5];
  assert w4.board_review_age_days == RealVal(10.0);
  assert w4.personal_liability_risk == false;
  assert w4.compliance_flags == ["NIS2_GOVERNANCE_ASSESSED", "NIS2_GOVERNANCE_GRADE_D"];
  assert w4.governance_grade != "A" && w4.governance_grade != "B" && w4.governance_grade != "C";
  assert GapCount(w4.gaps) == 4;
  assert |w4.board_action_items| == 4;
  assert Contains(w4.gaps, STALE) == false;
  assert Contains(w4.compliance_flags, "NIS2_PERSONAL_LIABILITY_RISK") == false;
  assert Contains(w4.compliance_flags, "NIS2_GOVERNANCE_READY") == false;

  // Grade D, stale 400 days, two controls met with a0 true, liability via staleness.
  var w5 := TwinCompute(true, true, false, false, false, false, RealVal(400.0));
  var c_w5 := [true, true, false, false, false, false];
  assert w5.governance_grade == Grade(CountTrue(c_w5)); // S1
  assert w5.controls_met == CountTrue(c_w5); // S2
  assert w5.total_controls == 6; // S3
  assert w5.gaps == Gaps(c_w5, Stale(RealVal(400.0))); // S4
  assert w5.board_action_items == ActionItems(w5.gaps); // S5
  assert w5.personal_liability_risk == (!true || Stale(RealVal(400.0))); // S6
  assert w5.board_review_age_days == RealVal(400.0); // S7
  assert w5.compliance_flags == Flags(w5.governance_grade, w5.personal_liability_risk, |w5.gaps| == 0); // S8
  assert 0 <= w5.controls_met <= 6; // S9
  assert (w5.governance_grade == "A") == (w5.controls_met >= 6); // S10
  assert (w5.governance_grade == "B") == (w5.controls_met >= 5 && w5.controls_met < 6); // S11
  assert (w5.governance_grade == "C") == (w5.controls_met >= 3 && w5.controls_met < 5); // S12
  assert (w5.governance_grade == "D") == (w5.controls_met < 3); // S13
  assert Contains(w5.gaps, STALE) == Stale(RealVal(400.0)); // S14
  assert GapCount(w5.gaps) == 6 - w5.controls_met + (if Stale(RealVal(400.0)) then 1 else 0); // S15
  assert |w5.board_action_items| == |w5.gaps|; // S16
  assert Contains(w5.compliance_flags, "NIS2_GOVERNANCE_ASSESSED"); // S17
  assert Contains(w5.compliance_flags, "NIS2_GOVERNANCE_GRADE_" + w5.governance_grade); // S18
  assert Contains(w5.compliance_flags, "NIS2_PERSONAL_LIABILITY_RISK") == w5.personal_liability_risk; // S19
  assert Contains(w5.compliance_flags, "NIS2_GOVERNANCE_READY") == (|w5.gaps| == 0); // S20
  assert w5 == Compute(true, true, false, false, false, false, RealVal(400.0)); // S21
  assert w5.controls_met == 2;
  assert w5.governance_grade == "D";
  assert w5.gaps == [C2, C3, C4, C5, STALE];
  assert w5.board_action_items == [A2, A3, A4, A5, ASTALE];
  assert w5.board_review_age_days == RealVal(400.0);
  assert w5.personal_liability_risk == true;
  assert w5.compliance_flags == ["NIS2_GOVERNANCE_ASSESSED", "NIS2_GOVERNANCE_GRADE_D", "NIS2_PERSONAL_LIABILITY_RISK"];
  assert w5.governance_grade != "A" && w5.governance_grade != "B" && w5.governance_grade != "C";
  assert GapCount(w5.gaps) == 5;
  assert |w5.board_action_items| == 5;
  assert Contains(w5.gaps, STALE) == true;
  assert Contains(w5.compliance_flags, "NIS2_PERSONAL_LIABILITY_RISK") == true;
  assert Contains(w5.compliance_flags, "NIS2_GOVERNANCE_READY") == false;

  // Grade D, fresh 10 days, two controls met but a0 false, liability via unapproved Art. 21.
  var w6 := TwinCompute(false, true, true, false, false, false, RealVal(10.0));
  var c_w6 := [false, true, true, false, false, false];
  assert w6.governance_grade == Grade(CountTrue(c_w6)); // S1
  assert w6.controls_met == CountTrue(c_w6); // S2
  assert w6.total_controls == 6; // S3
  assert w6.gaps == Gaps(c_w6, Stale(RealVal(10.0))); // S4
  assert w6.board_action_items == ActionItems(w6.gaps); // S5
  assert w6.personal_liability_risk == (!false || Stale(RealVal(10.0))); // S6
  assert w6.board_review_age_days == RealVal(10.0); // S7
  assert w6.compliance_flags == Flags(w6.governance_grade, w6.personal_liability_risk, |w6.gaps| == 0); // S8
  assert 0 <= w6.controls_met <= 6; // S9
  assert (w6.governance_grade == "A") == (w6.controls_met >= 6); // S10
  assert (w6.governance_grade == "B") == (w6.controls_met >= 5 && w6.controls_met < 6); // S11
  assert (w6.governance_grade == "C") == (w6.controls_met >= 3 && w6.controls_met < 5); // S12
  assert (w6.governance_grade == "D") == (w6.controls_met < 3); // S13
  assert Contains(w6.gaps, STALE) == Stale(RealVal(10.0)); // S14
  assert GapCount(w6.gaps) == 6 - w6.controls_met + (if Stale(RealVal(10.0)) then 1 else 0); // S15
  assert |w6.board_action_items| == |w6.gaps|; // S16
  assert Contains(w6.compliance_flags, "NIS2_GOVERNANCE_ASSESSED"); // S17
  assert Contains(w6.compliance_flags, "NIS2_GOVERNANCE_GRADE_" + w6.governance_grade); // S18
  assert Contains(w6.compliance_flags, "NIS2_PERSONAL_LIABILITY_RISK") == w6.personal_liability_risk; // S19
  assert Contains(w6.compliance_flags, "NIS2_GOVERNANCE_READY") == (|w6.gaps| == 0); // S20
  assert w6 == Compute(false, true, true, false, false, false, RealVal(10.0)); // S21
  assert w6.controls_met == 2;
  assert w6.governance_grade == "D";
  assert w6.gaps == [C0, C3, C4, C5];
  assert w6.board_action_items == [A0, A3, A4, A5];
  assert w6.board_review_age_days == RealVal(10.0);
  assert w6.personal_liability_risk == true;
  assert w6.compliance_flags == ["NIS2_GOVERNANCE_ASSESSED", "NIS2_GOVERNANCE_GRADE_D", "NIS2_PERSONAL_LIABILITY_RISK"];
  assert w6.governance_grade != "A" && w6.governance_grade != "B" && w6.governance_grade != "C";
  assert GapCount(w6.gaps) == 4;
  assert |w6.board_action_items| == 4;
  assert Contains(w6.gaps, STALE) == false;
  assert Contains(w6.compliance_flags, "NIS2_PERSONAL_LIABILITY_RISK") == true;
  assert Contains(w6.compliance_flags, "NIS2_GOVERNANCE_READY") == false;

  // Grade B, non-finite review age (NoReal), five controls met, liability via staleness.
  var w7 := TwinCompute(true, true, true, true, true, false, NoReal);
  var c_w7 := [true, true, true, true, true, false];
  assert w7.governance_grade == Grade(CountTrue(c_w7)); // S1
  assert w7.controls_met == CountTrue(c_w7); // S2
  assert w7.total_controls == 6; // S3
  assert w7.gaps == Gaps(c_w7, Stale(NoReal)); // S4
  assert w7.board_action_items == ActionItems(w7.gaps); // S5
  assert w7.personal_liability_risk == (!true || Stale(NoReal)); // S6
  assert w7.board_review_age_days == NoReal; // S7
  assert w7.compliance_flags == Flags(w7.governance_grade, w7.personal_liability_risk, |w7.gaps| == 0); // S8
  assert 0 <= w7.controls_met <= 6; // S9
  assert (w7.governance_grade == "A") == (w7.controls_met >= 6); // S10
  assert (w7.governance_grade == "B") == (w7.controls_met >= 5 && w7.controls_met < 6); // S11
  assert (w7.governance_grade == "C") == (w7.controls_met >= 3 && w7.controls_met < 5); // S12
  assert (w7.governance_grade == "D") == (w7.controls_met < 3); // S13
  assert Contains(w7.gaps, STALE) == Stale(NoReal); // S14
  assert GapCount(w7.gaps) == 6 - w7.controls_met + (if Stale(NoReal) then 1 else 0); // S15
  assert |w7.board_action_items| == |w7.gaps|; // S16
  assert Contains(w7.compliance_flags, "NIS2_GOVERNANCE_ASSESSED"); // S17
  assert Contains(w7.compliance_flags, "NIS2_GOVERNANCE_GRADE_" + w7.governance_grade); // S18
  assert Contains(w7.compliance_flags, "NIS2_PERSONAL_LIABILITY_RISK") == w7.personal_liability_risk; // S19
  assert Contains(w7.compliance_flags, "NIS2_GOVERNANCE_READY") == (|w7.gaps| == 0); // S20
  assert w7 == Compute(true, true, true, true, true, false, NoReal); // S21
  assert w7.controls_met == 5;
  assert w7.governance_grade == "B";
  assert w7.gaps == [C5, STALE];
  assert w7.board_action_items == [A5, ASTALE];
  assert w7.board_review_age_days == NoReal;
  assert w7.personal_liability_risk == true;
  assert w7.compliance_flags == ["NIS2_GOVERNANCE_ASSESSED", "NIS2_GOVERNANCE_GRADE_B", "NIS2_PERSONAL_LIABILITY_RISK"];
  assert w7.governance_grade != "A" && w7.governance_grade != "C" && w7.governance_grade != "D";
  assert GapCount(w7.gaps) == 2;
  assert |w7.board_action_items| == 2;
  assert Contains(w7.gaps, STALE) == true;
  assert Contains(w7.compliance_flags, "NIS2_PERSONAL_LIABILITY_RISK") == true;
  assert Contains(w7.compliance_flags, "NIS2_GOVERNANCE_READY") == false;

  // Grade A, nullish-coerced 0-day review, all six controls met, READY retained.
  var w8 := TwinCompute(true, true, true, true, true, true, RealVal(0.0));
  var c_w8 := [true, true, true, true, true, true];
  assert w8.governance_grade == Grade(CountTrue(c_w8)); // S1
  assert w8.controls_met == CountTrue(c_w8); // S2
  assert w8.total_controls == 6; // S3
  assert w8.gaps == Gaps(c_w8, Stale(RealVal(0.0))); // S4
  assert w8.board_action_items == ActionItems(w8.gaps); // S5
  assert w8.personal_liability_risk == (!true || Stale(RealVal(0.0))); // S6
  assert w8.board_review_age_days == RealVal(0.0); // S7
  assert w8.compliance_flags == Flags(w8.governance_grade, w8.personal_liability_risk, |w8.gaps| == 0); // S8
  assert 0 <= w8.controls_met <= 6; // S9
  assert (w8.governance_grade == "A") == (w8.controls_met >= 6); // S10
  assert (w8.governance_grade == "B") == (w8.controls_met >= 5 && w8.controls_met < 6); // S11
  assert (w8.governance_grade == "C") == (w8.controls_met >= 3 && w8.controls_met < 5); // S12
  assert (w8.governance_grade == "D") == (w8.controls_met < 3); // S13
  assert Contains(w8.gaps, STALE) == Stale(RealVal(0.0)); // S14
  assert GapCount(w8.gaps) == 6 - w8.controls_met + (if Stale(RealVal(0.0)) then 1 else 0); // S15
  assert |w8.board_action_items| == |w8.gaps|; // S16
  assert Contains(w8.compliance_flags, "NIS2_GOVERNANCE_ASSESSED"); // S17
  assert Contains(w8.compliance_flags, "NIS2_GOVERNANCE_GRADE_" + w8.governance_grade); // S18
  assert Contains(w8.compliance_flags, "NIS2_PERSONAL_LIABILITY_RISK") == w8.personal_liability_risk; // S19
  assert Contains(w8.compliance_flags, "NIS2_GOVERNANCE_READY") == (|w8.gaps| == 0); // S20
  assert w8 == Compute(true, true, true, true, true, true, RealVal(0.0)); // S21
  assert w8.controls_met == 6;
  assert w8.governance_grade == "A";
  assert w8.gaps == [];
  assert w8.board_action_items == [];
  assert w8.board_review_age_days == RealVal(0.0);
  assert w8.personal_liability_risk == false;
  assert w8.compliance_flags == ["NIS2_GOVERNANCE_ASSESSED", "NIS2_GOVERNANCE_GRADE_A", "NIS2_GOVERNANCE_READY"];
  assert w8.governance_grade != "B" && w8.governance_grade != "C" && w8.governance_grade != "D";
  assert GapCount(w8.gaps) == 0;
  assert |w8.board_action_items| == 0;
  assert Contains(w8.gaps, STALE) == false;
  assert Contains(w8.compliance_flags, "NIS2_PERSONAL_LIABILITY_RISK") == false;
  assert Contains(w8.compliance_flags, "NIS2_GOVERNANCE_READY") == true;
}


// ---- witnesses: the two public fixture vectors, through the raw entry point ----

method Witness() returns (o1: Out, o2: Out)
{
  reveal Compute();
  reveal Grade();
  // all-controls-met-fresh-review-grade-a: six strict-true controls, age 90.
  var r1 := RawPP(
    true, true, true, true, true, true, true, true, true, true, true, true,
    true, true, false, 90.0
  );
  // stale-review-no-controls-personal-liability: no controls, age 400.
  var r2 := RawPP(
    false, false, false, false, false, false, false, false, false, false, false, false,
    true, true, false, 400.0
  );
  o1 := TwinComputeFull(r1);
  o2 := TwinComputeFull(r2);

  assert o1.controls_met == 6;
  assert o1.governance_grade == "A";
  assert o1.gaps == [];
  assert !o1.personal_liability_risk;
  assert o1.board_review_age_days == RealVal(90.0);
  assert "NIS2_GOVERNANCE_GRADE_" + "A" == "NIS2_GOVERNANCE_GRADE_A";
  assert o1.compliance_flags == [
    "NIS2_GOVERNANCE_ASSESSED", "NIS2_GOVERNANCE_GRADE_A", "NIS2_GOVERNANCE_READY"
  ];

  assert o2.controls_met == 0;
  assert o2.governance_grade == "D";
  assert GapCount(o2.gaps) == 7;
  assert Contains(o2.gaps, STALE);
  assert o2.personal_liability_risk;
  assert o2.board_review_age_days == RealVal(400.0);
}
