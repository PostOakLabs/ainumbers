// US Treasury central clearing readiness diagnostic model over exact rationals.
// Models compute(pp) output_payload fields including dimension scores and grades,
// overall weighted score, routing recommendations, remediation checklist with action
// text, compliance deadlines, scope classification, CCP selection, and fixed note.

datatype Rem = Rem(dimension: seq<char>, grade: seq<char>, action: seq<char>)

datatype Out = Out(
  scope_score: real,
  scope_grade: seq<char>,
  access_score: real,
  access_grade: seq<char>,
  margin_score: real,
  margin_grade: seq<char>,
  capital_score: real,
  capital_grade: seq<char>,
  ops_score: real,
  ops_grade: seq<char>,
  liquidity_score: real,
  liquidity_grade: seq<char>,
  overall_score: real,
  overall_grade: seq<char>,
  primary_recommendation: seq<char>,
  secondary_recommendations: seq<seq<char>>,
  remediation_checklist: seq<Rem>,
  compliance_deadline: seq<char>,
  cash_deadline: seq<char>,
  repo_deadline: seq<char>,
  cash_in_scope: bool,
  repo_in_scope: bool,
  exemption_out: seq<char>,
  ccp_recommended: seq<char>,
  ccp_note: seq<char>,
  note: seq<char>,
  flags: seq<seq<char>>
)

const DEADLINE_CASH: seq<char> := "2026-12-31"
const DEADLINE_REPO: seq<char> := "2027-06-30"
const CCP_RECOMMENDED: seq<char> := "FICC"
const CCP_NOTE: seq<char> := "FICC (DTCC) is the UST cash/repo CCP under the mandate. CMESC/ICE Clear Credit clear adjacent products (rates futures / credit), relevant for cross-margin context, not as UST cash/repo alternates."
const OUT_NOTE: seq<char> := "Educational readiness diagnostic for the SEC US Treasury clearing mandate. Routes to the relevant tcm-* chain; not legal or clearing advice."

// ---- arithmetic helpers (every division is guarded) ----

opaque function DivR(x: real, d: real): real
{
  if d == 0.0 then 0.0 else x / d
}

// JS Number.prototype.toFixed(1) for a non-negative real: the nearest tenth,
// ties resolved upward (the spec picks the larger n). Exact, no float types.
opaque function Round1(x: real): real
{
  ((10.0 * x + 0.5).Floor as real) / 10.0
}

// letter(s) in the kernel: A >= 85, B >= 70, C >= 55, D >= 40, else F.
opaque function Letter(s: real): seq<char>
{
  if s >= 85.0 then "A"
  else if s >= 70.0 then "B"
  else if s >= 55.0 then "C"
  else if s >= 40.0 then "D"
  else "F"
}

// A two-answer dimension: avg = sum / 2, score = avg / 4 * 100 = sum * 12.5.
opaque function DimRaw2(sum: real): real
{
  DivR(sum, 2.0) * 25.0
}

// The one-answer dimension (liquidity): score = sum / 4 * 100 = sum * 25.
opaque function DimRaw1(sum: real): real
{
  sum * 25.0
}

opaque function DimScore2(sum: real): real
{
  Round1(DimRaw2(sum))
}

opaque function DimScore1(sum: real): real
{
  Round1(DimRaw1(sum))
}

opaque function Grade2(sum: real): seq<char>
{
  Letter(DimRaw2(sum))
}

opaque function Grade1(sum: real): seq<char>
{
  Letter(DimRaw1(sum))
}

// ---- the nine answer tables of the kernel (pick(table, val, 0)) ----

opaque function PickCash(s: seq<char>): int
{
  if s == "none" then 4 else if s == "occasional" then 2 else if s == "core" then 1 else 0
}

opaque function PickRepo(s: seq<char>): int
{
  if s == "none" then 4
  else if s == "triparty-only" then 2
  else if s == "bilateral" then 1
  else if s == "both" then 0
  else 0
}

opaque function PickAccess(s: seq<char>): int
{
  if s == "direct-member" then 4
  else if s == "sponsored" then 3
  else if s == "agent" then 3
  else 0
}

opaque function PickIm(s: seq<char>): int
{
  if s == "yes-segregated" then 4
  else if s == "yes-omnibus" then 3
  else if s == "unsure" then 1
  else 0
}

opaque function PickCapital(s: seq<char>): int
{
  if s == "bank-SLR" then 1 else if s == "non-bank" then 3 else if s == "na" then 4 else 0
}

opaque function PickCross(s: seq<char>): int
{
  if s == "both" then 4
  else if s == "cme-futures" then 3
  else if s == "sofr" then 3
  else if s == "none" then 2
  else 0
}

opaque function PickAgreements(s: seq<char>): int
{
  if s == "executed" then 4 else if s == "drafting" then 2 else 0
}

opaque function PickConn(s: seq<char>): int
{
  if s == "live" then 4 else if s == "in-progress" then 2 else 0
}

opaque function PickLiq(s: seq<char>): int
{
  if s == "strong" then 4 else if s == "adequate" then 2 else 0
}

// breadthScore(n): n >= 6 -> 4, n >= 3 -> 3, n >= 1 -> 2, else 0.
opaque function BreadthScore(n: real): int
{
  if n >= 6.0 then 4 else if n >= 3.0 then 3 else if n >= 1.0 then 2 else 0
}

opaque function Clamp4(x: real): real
{
  if x < 0.0 then 0.0 else if x > 4.0 then 4.0 else x
}

// Math.max(0, Math.min(4, pct / 25))
opaque function HqlaScore(p: real): real
{
  Clamp4(DivR(p, 25.0))
}

// EXEMPTIONS.has(x) ? x : "none"
opaque function ExemptionOf(s: seq<char>): seq<char>
{
  if s == "none" || s == "inter-affiliate" || s == "central-bank-sovereign" || s == "state-local-govt"
  then s
  else "none"
}

// ---- routing ----

opaque function RouteOf(k: int): seq<char>
{
  if k == 0 then "tcm-access-model"
  else if k == 1 then "tcm-access-model"
  else if k == 2 then "tcm-repo-margin"
  else if k == 3 then "tcm-capital-relief"
  else if k == 4 then "tcm-onboarding"
  else "tcm-liquidity"
}

opaque function DimName(k: int): seq<char>
{
  if k == 0 then "scope"
  else if k == 1 then "access"
  else if k == 2 then "margin"
  else if k == 3 then "capital"
  else if k == 4 then "ops"
  else "liquidity"
}

opaque function ActionOf(k: int): seq<char>
{
  if k == 0 then "Inventory in-scope UST cash and repo activity (bilateral + triparty) and quantify cleared vs uncleared notional."
  else if k == 1 then "Select an access model (Direct vs Sponsored done-with vs Agent done-away) — run tcm-access-model."
  else if k == 2 then "Establish CCP initial-margin funding capability and HQLA inventory — run tcm-repo-margin."
  else if k == 3 then "Model the SA-CCR/QCCP capital and RWA impact of clearing — run tcm-capital-relief."
  else if k == 4 then "Execute clearing/sponsorship agreements and stand up CCP/triparty/vendor connectivity — run tcm-onboarding."
  else "Stress intraday liquidity for meeting CCP margin calls — run tcm-liquidity."
}

// ---- ordering: the kernel sorts the six dimension keys ascending, stably, so
// the first key of the minimum score wins a tie. MinIdx scans in key order and
// replaces the incumbent only on a strict decrease, which is that same tie-break.

function MinIdx(s: seq<real>, start: int, excl: int, best: int): int
  requires 0 <= start <= |s|
  requires -1 <= best < |s|
  requires -1 <= excl < |s|
  ensures -1 <= MinIdx(s, start, excl, best) < |s|
  decreases |s| - start
{
  if start == |s| then best
  else if start == excl then MinIdx(s, start + 1, excl, best)
  else if best == -1 || s[start] < s[best] then MinIdx(s, start + 1, excl, start)
  else MinIdx(s, start + 1, excl, best)
}

function Rank0(s: seq<real>): int
{
  MinIdx(s, 0, -1, -1)
}

function Rank1(s: seq<real>): int
{
  MinIdx(s, 0, Rank0(s), -1)
}

// ---- secondary recommendations ----

opaque function HasStr(s: seq<seq<char>>, x: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then false else if s[0] == x then true else HasStr(s[1..], x)
}

opaque function AppendCollateral(b: seq<seq<char>>, repo: seq<char>): seq<seq<char>>
{
  if repo == "bilateral" || repo == "both" then b + ["tcm-collateral"] else b
}

opaque function AppendRank1(b: seq<seq<char>>, cand: seq<char>, primary: seq<char>): seq<seq<char>>
{
  if !HasStr(b, cand) && cand != primary then b + [cand] else b
}

opaque function SecondaryList(hedges: seq<char>, repo: seq<char>, r1: int, primary: seq<char>): seq<seq<char>>
{
  AppendRank1(
    AppendCollateral(if hedges != "none" then ["tcm-cross-margin"] else [], repo),
    RouteOf(r1), primary)
}

// ---- compliance_flags (outside output_payload; modelled, never twin-compared) ----
// Kernel push order: NO_ACCESS_MODEL_SELECTED, DONE_AWAY_CANDIDATE,
// CROSS_MARGIN_CANDIDATE, LOW_READINESS, deadline, EXEMPTION_CLAIMED, OUT_OF_SCOPE.

opaque function FlagsOf(access: seq<char>, breadth: real, hedges: seq<char>, grade: seq<char>,
                 primary_product: seq<char>, exemption: seq<char>,
                 cash_in: bool, repo_in: bool): seq<seq<char>>
{
  FlagsA(if access == "none" then ["NO_ACCESS_MODEL_SELECTED"] else [],
    if breadth >= 3.0 then ["DONE_AWAY_CANDIDATE"] else [],
    if hedges != "none" then ["CROSS_MARGIN_CANDIDATE"] else [],
    if grade == "D" || grade == "F" then ["LOW_READINESS"] else [],
    if primary_product == "repo" then ["DEADLINE_REPO_2027_06_30"] else ["DEADLINE_CASH_2026_12_31"],
    if exemption != "none" then ["EXEMPTION_CLAIMED"] else [],
    if !cash_in && !repo_in then ["OUT_OF_SCOPE"] else [])
}

opaque function FlagsA(f1: seq<seq<char>>, f2: seq<seq<char>>, f3: seq<seq<char>>,
                f4: seq<seq<char>>, f5: seq<seq<char>>, f6: seq<seq<char>>,
                f7: seq<seq<char>>): seq<seq<char>>
{
  f1 + (f2 + (f3 + (f4 + (f5 + (f6 + f7)))))
}

// ---- remediation checklist ----

opaque function GradeOf(s: seq<real>, k: int): seq<char>
  requires |s| == 6
  requires 0 <= k < 6
{
  if k == 5 then Grade1(s[5]) else Grade2(s[k])
}

opaque function RemCons(s: seq<real>, k: int, rest: seq<Rem>): seq<Rem>
  requires |s| == 6
  requires 0 <= k < 6
{
  if GradeOf(s, k) == "D" || GradeOf(s, k) == "F" then
    [Rem(DimName(k), GradeOf(s, k), ActionOf(k))] + rest
  else
    rest
}

opaque function RemListFrom(s: seq<real>, k: int): seq<Rem>
  requires |s| == 6
  requires 0 <= k <= 6
  decreases 6 - k
{
  if k == 6 then [] else RemCons(s, k, RemListFrom(s, k + 1))
}

function ScoresOf(s1: real, s2: real, s3: real, s4: real, s5: real, s6: real): seq<real>
{
  [s1, s2, s3, s4, s5, s6]
}

// The six ROUNDED dimension scores, in the kernel's key order (scope, access,
// margin, capital, ops, liquidity). Ranking and the primary/secondary routes
// use this sequence; the remediation checklist uses the unrounded SUMS and
// applies Grade2/Grade1 per dimension, so the two sequences are kept apart.
function ScoreSeq(scope_sum: real, access_sum: real, margin_sum: real, capital_sum: real,
                 ops_sum: real, liq_sum: real): seq<real>
{
  [DimScore2(scope_sum), DimScore2(access_sum), DimScore2(margin_sum),
   DimScore2(capital_sum), DimScore2(ops_sum), DimScore1(liq_sum)]
}

// ---- the published contract ----
// Parameters are the six dimension SUMS (looked up and added by TwinComputeFull)
// plus the five answers that drive non-score outputs.

method TwinCompute(
  scope_sum: real, access_sum: real, margin_sum: real, capital_sum: real,
  ops_sum: real, liq_sum: real,
  activity_cash: seq<char>, activity_repo: seq<char>, cross_hedges: seq<char>,
  primary_product: seq<char>, exemption: seq<char>, current_access: seq<char>,
  breadth: real
) returns (o: Out)
  // SPEC S1
  ensures o.scope_score == DimScore2(scope_sum)
  // SPEC S2
  ensures o.scope_grade == Grade2(scope_sum)
  // SPEC S3
  ensures o.access_score == DimScore2(access_sum)
  // SPEC S4
  ensures o.access_grade == Grade2(access_sum)
  // SPEC S5
  ensures o.margin_score == DimScore2(margin_sum)
  // SPEC S6
  ensures o.margin_grade == Grade2(margin_sum)
  // SPEC S7
  ensures o.capital_score == DimScore2(capital_sum)
  // SPEC S8
  ensures o.capital_grade == Grade2(capital_sum)
  // SPEC S9
  ensures o.ops_score == DimScore2(ops_sum)
  // SPEC S10
  ensures o.ops_grade == Grade2(ops_sum)
  // SPEC S11
  ensures o.liquidity_score == DimScore1(liq_sum)
  // SPEC S12
  ensures o.liquidity_grade == Grade1(liq_sum)
  // SPEC S13
  ensures o.overall_score == OverallOf(scope_sum, access_sum, margin_sum, capital_sum, ops_sum, liq_sum)
  // SPEC S14
  ensures o.overall_grade == Letter(o.overall_score)
  // SPEC S15
  ensures o.primary_recommendation == RouteOf(Rank0(ScoreSeq(scope_sum, access_sum, margin_sum, capital_sum, ops_sum, liq_sum)))
  // SPEC S16
  ensures o.secondary_recommendations == SecondaryList(cross_hedges, activity_repo, Rank1(ScoreSeq(scope_sum, access_sum, margin_sum, capital_sum, ops_sum, liq_sum)), RouteOf(Rank0(ScoreSeq(scope_sum, access_sum, margin_sum, capital_sum, ops_sum, liq_sum))))
  // SPEC S17
  ensures o.remediation_checklist == RemListFrom(ScoresOf(scope_sum, access_sum, margin_sum, capital_sum, ops_sum, liq_sum), 0)
  // SPEC S18
  ensures o.compliance_deadline == (if primary_product == "repo" then DEADLINE_REPO else DEADLINE_CASH)
  // SPEC S19
  ensures o.cash_in_scope == (activity_cash != "none" && exemption == "none")
  // SPEC S20
  ensures o.repo_in_scope == (activity_repo != "none" && exemption == "none")
  // SPEC S21
  ensures o.exemption_out == exemption
  // SPEC S22
  ensures o.ccp_recommended == CCP_RECOMMENDED
  // SPEC S23
  ensures o.flags == FlagsOf(current_access, breadth, cross_hedges, o.overall_grade, primary_product, exemption, o.cash_in_scope, o.repo_in_scope)
  // SPEC S24
  ensures o.cash_deadline == DEADLINE_CASH
  // SPEC S25
  ensures o.repo_deadline == DEADLINE_REPO
  // SPEC S26
  ensures o.ccp_note == CCP_NOTE
  // SPEC S27
  ensures o.note == OUT_NOTE
{
  var s1 := DimScore2(scope_sum);
  var s2 := DimScore2(access_sum);
  var s3 := DimScore2(margin_sum);
  var s4 := DimScore2(capital_sum);
  var s5 := DimScore2(ops_sum);
  var s6 := DimScore1(liq_sum);
  var scoreSeq := ScoreSeq(scope_sum, access_sum, margin_sum, capital_sum, ops_sum, liq_sum);
  var sumSeq := ScoresOf(scope_sum, access_sum, margin_sum, capital_sum, ops_sum, liq_sum);
  var r0 := Rank0(scoreSeq);
  var r1 := Rank1(scoreSeq);
  var ov := OverallOf(scope_sum, access_sum, margin_sum, capital_sum, ops_sum, liq_sum);
  var ovg := Letter(ov);
  var cis := activity_cash != "none" && exemption == "none";
  var ris := activity_repo != "none" && exemption == "none";
  var prim := RouteOf(r0);
  o := Out(
    s1, Grade2(scope_sum),
    s2, Grade2(access_sum),
    s3, Grade2(margin_sum),
    s4, Grade2(capital_sum),
    s5, Grade2(ops_sum),
    s6, Grade1(liq_sum),
    ov, ovg,
    prim,
    SecondaryList(cross_hedges, activity_repo, r1, prim),
    RemListFrom(sumSeq, 0),
    if primary_product == "repo" then DEADLINE_REPO else DEADLINE_CASH,
    DEADLINE_CASH, DEADLINE_REPO,
    cis, ris, exemption,
    CCP_RECOMMENDED, CCP_NOTE, OUT_NOTE,
    FlagsOf(current_access, breadth, cross_hedges, ovg, primary_product, exemption, cis, ris));
}

// overall = +sum(dim_scores[k].score * WEIGHTS[k]).toFixed(1) over the ROUNDED
// dimension scores, in the kernel's key order (scope, access, margin, capital,
// ops, liquidity) with weights 0.20, 0.20, 0.15, 0.15, 0.15, 0.15.
// Weights are written as exact ratios (20/100, 15/100) rather than decimals:
// both are exact in Dafny, but the ratio form lets the prover close the
// weighted sum on literal inputs where the decimal form is fragile.
opaque function W(x: real, w: real): real { w * x }

opaque function OverallOf(scope_sum: real, access_sum: real, margin_sum: real, capital_sum: real,
                   ops_sum: real, liq_sum: real): real
{
  Round1(
    W(DimScore2(scope_sum), 20.0 / 100.0)
    + W(DimScore2(access_sum), 20.0 / 100.0)
    + W(DimScore2(margin_sum), 15.0 / 100.0)
    + W(DimScore2(capital_sum), 15.0 / 100.0)
    + W(DimScore2(ops_sum), 15.0 / 100.0)
    + W(DimScore1(liq_sum), 15.0 / 100.0))
}

// ---- single-call wrapper entry point ----

method TwinComputeFull(
  scope_sum: real, access_sum: real, margin_sum: real, capital_sum: real,
  ops_sum: real, liq_sum: real,
  activity_cash: seq<char>, activity_repo: seq<char>, cross_hedges: seq<char>,
  primary_product: seq<char>, exemption: seq<char>, current_access: seq<char>,
  breadth: real
) returns (o: Out)
{
  o := TwinCompute(scope_sum, access_sum, margin_sum, capital_sum, ops_sum, liq_sum,
    activity_cash, activity_repo, cross_hedges, primary_product, exemption,
    current_access, breadth);
}

// ---- assertion method: asserts every SPEC clause from the contract alone ----

method AssertSpec(
  scope_sum: real, access_sum: real, margin_sum: real, capital_sum: real,
  ops_sum: real, liq_sum: real,
  activity_cash: seq<char>, activity_repo: seq<char>, cross_hedges: seq<char>,
  primary_product: seq<char>, exemption: seq<char>, current_access: seq<char>,
  breadth: real
)
{
  var o := TwinCompute(scope_sum, access_sum, margin_sum, capital_sum, ops_sum, liq_sum,
    activity_cash, activity_repo, cross_hedges, primary_product, exemption, current_access, breadth);
  assert o.scope_score == DimScore2(scope_sum);
  assert o.scope_grade == Grade2(scope_sum);
  assert o.access_score == DimScore2(access_sum);
  assert o.access_grade == Grade2(access_sum);
  assert o.margin_score == DimScore2(margin_sum);
  assert o.margin_grade == Grade2(margin_sum);
  assert o.capital_score == DimScore2(capital_sum);
  assert o.capital_grade == Grade2(capital_sum);
  assert o.ops_score == DimScore2(ops_sum);
  assert o.ops_grade == Grade2(ops_sum);
  assert o.liquidity_score == DimScore1(liq_sum);
  assert o.liquidity_grade == Grade1(liq_sum);
  assert o.overall_score == OverallOf(scope_sum, access_sum, margin_sum, capital_sum, ops_sum, liq_sum);
  assert o.overall_grade == Letter(o.overall_score);
  assert o.primary_recommendation == RouteOf(Rank0(ScoreSeq(scope_sum, access_sum, margin_sum, capital_sum, ops_sum, liq_sum)));
  assert o.secondary_recommendations == SecondaryList(cross_hedges, activity_repo,
    Rank1(ScoreSeq(scope_sum, access_sum, margin_sum, capital_sum, ops_sum, liq_sum)),
    RouteOf(Rank0(ScoreSeq(scope_sum, access_sum, margin_sum, capital_sum, ops_sum, liq_sum))));
  assert o.remediation_checklist == RemListFrom(ScoresOf(scope_sum, access_sum, margin_sum, capital_sum, ops_sum, liq_sum), 0);
  assert o.compliance_deadline == (if primary_product == "repo" then DEADLINE_REPO else DEADLINE_CASH);
  assert o.cash_in_scope == (activity_cash != "none" && exemption == "none");
  assert o.repo_in_scope == (activity_repo != "none" && exemption == "none");
  assert o.exemption_out == exemption;
  assert o.ccp_recommended == CCP_RECOMMENDED;
  assert o.flags == FlagsOf(current_access, breadth, cross_hedges, o.overall_grade,
    primary_product, exemption, o.cash_in_scope, o.repo_in_scope);
  assert o.cash_deadline == DEADLINE_CASH;
  assert o.repo_deadline == DEADLINE_REPO;
  assert o.ccp_note == CCP_NOTE;
  assert o.note == OUT_NOTE;
}

// ---- witness: the default vector of the fixture ({} -> all defaults) ----
// scope: occasional 2 + triparty-only 2 = 4; access: none 0 + breadth 0 = 0;
// margin: unsure 1 + hqla 0 = 1; capital: non-bank 3 + none 2 = 5;
// ops: not-started 0 + none 0 = 0; liquidity: adequate 2 = 2.
// The stable ascending order starts with access (0) and ops (0), so the
// primary route is tcm-access-model and rank-1 (ops) contributes tcm-onboarding.

method Witness()
{
  reveal DivR(); reveal Round1(); reveal Letter(); reveal DimRaw2(); reveal DimRaw1(); reveal DimScore2(); reveal DimScore1(); reveal Grade2(); reveal Grade1(); reveal PickCash(); reveal PickRepo(); reveal PickAccess(); reveal PickIm(); reveal PickCapital(); reveal PickCross(); reveal PickAgreements(); reveal PickConn(); reveal PickLiq(); reveal BreadthScore(); reveal Clamp4(); reveal HqlaScore(); reveal ExemptionOf(); reveal RouteOf(); reveal DimName(); reveal HasStr(); reveal AppendCollateral(); reveal AppendRank1(); reveal SecondaryList(); reveal FlagsOf(); reveal FlagsA(); reveal GradeOf(); reveal RemCons(); reveal RemListFrom(); reveal W(); reveal OverallOf();
  var o := TwinCompute(4.0, 0.0, 1.0, 5.0, 0.0, 2.0,
    "occasional", "triparty-only", "none", "both", "none", "none", 0.0);
  var sq := ScoreSeq(4.0, 0.0, 1.0, 5.0, 0.0, 2.0);
  assert sq == [50.0, 0.0, 12.5, 62.5, 0.0, 50.0];
  assert MinIdx(sq, 5, -1, 1) == 1 && MinIdx(sq, 3, -1, 1) == 1 && MinIdx(sq, 1, -1, 0) == 1;
  assert Rank0(sq) == 1;
  assert MinIdx(sq, 5, 1, 4) == 4 && MinIdx(sq, 3, 1, 2) == 4 && MinIdx(sq, 1, 1, 0) == 4;
  assert Rank1(sq) == 4;
  assert o.primary_recommendation == "tcm-access-model";
  assert o.secondary_recommendations == ["tcm-onboarding"];
  assert o.compliance_deadline == "2026-12-31";
  assert o.cash_in_scope == true;
  assert o.repo_in_scope == true;
  assert o.scope_grade == "D";
}



// ===========================================================================
// RAW SLOT ENTRY POINT.
// ===========================================================================

// The sentinel for a present value that is not a string. No answer key equals
// it, and neither "none" nor "repo" equals it, so every table lookup misses
// and every inequality against "none" or "repo" is false. That is what the
// kernel does with a JSON non-string answer.
const SENTINEL: seq<char> := "?"

// ---- default resolution on a tagged string slot ----
// A destructuring default fires on undefined and on nothing else. A present
// string passes its text. A present non-string is not replaced; the model
// gives it SENTINEL, which is not an answer key and not "none" or "repo".

opaque function ResStr(isUndefined: bool, isString: bool, text: seq<char>, dflt: seq<char>): seq<char>
{
  if isUndefined then dflt
  else if isString then text
  else SENTINEL
}

// ---- default resolution on a tagged numeric slot ----
// The kernel's numeric reads apply its own numeric coercion with a zero
// fallback. A JSON number passes its value. A present non-number is not the
// default and reads as zero, the model's rule for a value that is not a JSON
// number; the kernel's numeric coercion can differ for a numeric string or a
// boolean, as the reconciliation records. An undefined slot takes the default
// and never reads the value.

opaque function ResNum(isUndefined: bool, isNumber: bool, value: real, dflt: real): real
{
  if isUndefined then dflt
  else if isNumber then value
  else 0.0
}

// ---- the six dimension sums, resolved from the raw slots ----

opaque function ScopeSumRaw(
  acUd: bool, acIsStr: bool, acText: seq<char>,
  arUd: bool, arIsStr: bool, arText: seq<char>
): real
{
  (PickCash(ResStr(acUd, acIsStr, acText, "occasional")) +
   PickRepo(ResStr(arUd, arIsStr, arText, "triparty-only"))) as real
}

opaque function AccessSumRaw(
  caUd: bool, caIsStr: bool, caText: seq<char>,
  ebUd: bool, ebIsNum: bool, ebVal: real
): real
{
  (PickAccess(ResStr(caUd, caIsStr, caText, "none")) +
   BreadthScore(ResNum(ebUd, ebIsNum, ebVal, 0.0))) as real
}

opaque function MarginSumRaw(
  imUd: bool, imIsStr: bool, imText: seq<char>,
  hqUd: bool, hqIsNum: bool, hqVal: real
): real
{
  (PickIm(ResStr(imUd, imIsStr, imText, "unsure")) as real) +
   HqlaScore(ResNum(hqUd, hqIsNum, hqVal, 0.0))
}

opaque function CapitalSumRaw(
  ccUd: bool, ccIsStr: bool, ccText: seq<char>,
  cpUd: bool, cpIsStr: bool, cpText: seq<char>
): real
{
  (PickCapital(ResStr(ccUd, ccIsStr, ccText, "non-bank")) +
   PickCross(ResStr(cpUd, cpIsStr, cpText, "none"))) as real
}

opaque function OpsSumRaw(
  agUd: bool, agIsStr: bool, agText: seq<char>,
  coUd: bool, coIsStr: bool, coText: seq<char>
): real
{
  (PickAgreements(ResStr(agUd, agIsStr, agText, "not-started")) +
   PickConn(ResStr(coUd, coIsStr, coText, "none"))) as real
}

opaque function LiquiditySumRaw(
  ilUd: bool, ilIsStr: bool, ilText: seq<char>
): real
{
  PickLiq(ResStr(ilUd, ilIsStr, ilText, "adequate")) as real
}

// ---- lemmas on the default resolution ----

// L1: an undefined string slot takes its default, whatever the other two
// components carry. This is the destructuring default and nothing else.
lemma UndefinedStringIsDefault(isStr: bool, text: seq<char>, dflt: seq<char>)
  ensures ResStr(true, isStr, text, dflt) == dflt
{
  reveal ResStr();
}

// L2: a defined string slot passes its text through unchanged.
lemma DefinedStringPassesThrough(text: seq<char>, dflt: seq<char>)
  ensures ResStr(false, true, text, dflt) == text
{
  reveal ResStr();
}

// L3: a present non-string is not replaced by the default, and with the
// "none" default it is still not "none", so the no-access test is false.
lemma NonStringIsNotNone(text: seq<char>)
  ensures ResStr(false, false, text, "none") == SENTINEL
  ensures ResStr(false, false, text, "none") != "none"
{
  reveal ResStr();
}

// L4: the Pick tables on literals, including a miss.
lemma PickCashLiterals()
  ensures PickCash("none") == 4
  ensures PickCash("occasional") == 2
  ensures PickCash("core") == 1
  ensures PickCash("bogus") == 0
{
  reveal PickCash();
}

// L5: an undefined numeric slot takes its default.
lemma UndefinedNumberIsDefault(isNum: bool, value: real, dflt: real)
  ensures ResNum(true, isNum, value, dflt) == dflt
{
  reveal ResNum();
}

// L6: a defined numeric slot passes its value through.
lemma DefinedNumberPassesThrough(value: real)
  ensures ResNum(false, true, value, 0.0) == value
{
  reveal ResNum();
}

// ---- the raw-input entry point: defaults and coercions, then the same
// ---- decision layer as TwinComputeFull ----

method TwinComputeRaw(
  acUd: bool, acIsStr: bool, acText: seq<char>,
  arUd: bool, arIsStr: bool, arText: seq<char>,
  caUd: bool, caIsStr: bool, caText: seq<char>,
  ebUd: bool, ebIsNum: bool, ebVal: real,
  imUd: bool, imIsStr: bool, imText: seq<char>,
  hqUd: bool, hqIsNum: bool, hqVal: real,
  ccUd: bool, ccIsStr: bool, ccText: seq<char>,
  cpUd: bool, cpIsStr: bool, cpText: seq<char>,
  agUd: bool, agIsStr: bool, agText: seq<char>,
  coUd: bool, coIsStr: bool, coText: seq<char>,
  ilUd: bool, ilIsStr: bool, ilText: seq<char>,
  ppUd: bool, ppIsStr: bool, ppText: seq<char>,
  exUd: bool, exIsStr: bool, exText: seq<char>
) returns (o: Out)
  // SPEC R1
  ensures o.scope_score == DimScore2(ScopeSumRaw(acUd, acIsStr, acText, arUd, arIsStr, arText))
  // SPEC R2
  ensures o.access_score == DimScore2(AccessSumRaw(caUd, caIsStr, caText, ebUd, ebIsNum, ebVal))
  // SPEC R3
  ensures o.margin_score == DimScore2(MarginSumRaw(imUd, imIsStr, imText, hqUd, hqIsNum, hqVal))
  // SPEC R4
  ensures o.capital_score == DimScore2(CapitalSumRaw(ccUd, ccIsStr, ccText, cpUd, cpIsStr, cpText))
  // SPEC R5
  ensures o.ops_score == DimScore2(OpsSumRaw(agUd, agIsStr, agText, coUd, coIsStr, coText))
  // SPEC R6
  ensures o.liquidity_score == DimScore1(LiquiditySumRaw(ilUd, ilIsStr, ilText))
  // SPEC R7
  ensures o.exemption_out == ExemptionOf(ResStr(exUd, exIsStr, exText, "none"))
  // SPEC R8
  ensures o.cash_in_scope == (ResStr(acUd, acIsStr, acText, "occasional") != "none" && ExemptionOf(ResStr(exUd, exIsStr, exText, "none")) == "none")
  // SPEC R9
  ensures o.repo_in_scope == (ResStr(arUd, arIsStr, arText, "triparty-only") != "none" && ExemptionOf(ResStr(exUd, exIsStr, exText, "none")) == "none")
{
  var ac := ResStr(acUd, acIsStr, acText, "occasional");
  var ar := ResStr(arUd, arIsStr, arText, "triparty-only");
  var ca := ResStr(caUd, caIsStr, caText, "none");
  var eb := ResNum(ebUd, ebIsNum, ebVal, 0.0);
  var im := ResStr(imUd, imIsStr, imText, "unsure");
  var hq := ResNum(hqUd, hqIsNum, hqVal, 0.0);
  var cc := ResStr(ccUd, ccIsStr, ccText, "non-bank");
  var cp := ResStr(cpUd, cpIsStr, cpText, "none");
  var ag := ResStr(agUd, agIsStr, agText, "not-started");
  var co := ResStr(coUd, coIsStr, coText, "none");
  var il := ResStr(ilUd, ilIsStr, ilText, "adequate");
  var pp := ResStr(ppUd, ppIsStr, ppText, "both");
  var exraw := ResStr(exUd, exIsStr, exText, "none");
  var ex := ExemptionOf(exraw);
  o := TwinCompute(ScopeSumRaw(acUd, acIsStr, acText, arUd, arIsStr, arText),
    AccessSumRaw(caUd, caIsStr, caText, ebUd, ebIsNum, ebVal),
    MarginSumRaw(imUd, imIsStr, imText, hqUd, hqIsNum, hqVal),
    CapitalSumRaw(ccUd, ccIsStr, ccText, cpUd, cpIsStr, cpText),
    OpsSumRaw(agUd, agIsStr, agText, coUd, coIsStr, coText),
    LiquiditySumRaw(ilUd, ilIsStr, ilText),
    ac, ar, cp, pp, ex, ca, eb);
}
