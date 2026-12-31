// Target: art-56-tokenized-settlement-fit-diagnostic
// (Dafny Dafny model pilot, part 572)
//
// Model of compute(pp)'s output_payload over exact values. Scores are integer
// TENTHS of a point, so no float type appears anywhere. The fixed point is
// exact: a dimension score is 25 * sum / count with count in {1, 2}, hence an
// exact multiple of 12.5, so tenths = 125 * sum or 250 * sum and the kernel's
// toFixed(1) does nothing there. The overall score is sum_k(score_k * w_k)
// = n / 1000 with n = 25 t0 + 20 t1 + 15 t2 + 15 t3 + 15 t4 + 10 t5, and
// toFixed(1) rounds it half up to the nearest tenth: (2 n + 100) / 200.
//
// Each answer string arrives with a type flag. ok == true means the kernel saw
// a JS string; ok == false means it saw a non-string value, which the kernel's
// `v in table` lookup scores 0 and its `!== "none"` tests treat as present.
// Left out: the fixed `note` presentation string (a constant, no decision), and
// the JS `in` prototype quirk for answer names such as "constructor".

datatype OptStr = NoStr | Str(s: seq<char>)
datatype Rem = Rem(dimension: seq<char>, grade: seq<char>, action: seq<char>)

// ---- answer to sub-score lookups, one per kernel table ----

function {:opaque} cashLegScore(v: seq<char>, ok: bool): int
  ensures 0 <= cashLegScore(v, ok) <= 4
{
  if !ok then 0
  else if v == "central-bank-money" then 4
  else if v == "tokenized-deposit" then 3
  else if v == "regulated-stablecoin" then 2
  else if v == "e-money" then 1
  else if v == "off-chain-RTGS" then 1
  else 0
}

function {:opaque} finalityScore(v: seq<char>, ok: bool): int
  ensures 0 <= finalityScore(v, ok) <= 4
{
  if !ok then 0
  else if v == "SFD-designated" then 4
  else if v == "PFMI-aligned" then 3
  else if v == "UCC-Art12" then 2
  else 0
}

function {:opaque} networkScore(v: seq<char>, ok: bool): int
  ensures 0 <= networkScore(v, ok) <= 4
{
  if !ok then 0
  else if v == "single-ledger" then 4
  else if v == "two-network-bridged" then 2
  else if v == "multi-network" then 3
  else 0
}

function {:opaque} atomicityScore(v: seq<char>, ok: bool): int
  ensures 0 <= atomicityScore(v, ok) <= 4
{
  if !ok then 0
  else if v == "shared-ledger" then 4
  else if v == "HTLC" then 3
  else if v == "notary" then 2
  else 0
}

function {:opaque} assetLegScore(v: seq<char>, ok: bool): int
  ensures 0 <= assetLegScore(v, ok) <= 4
{
  if !ok then 0
  else if v == "tokenized-security" then 4
  else if v == "tokenized-collateral" then 4
  else if v == "tokenized-repo" then 3
  else if v == "tokenized-MMF" then 2
  else 0
}

function {:opaque} eligibilityScore(v: seq<char>, ok: bool): int
  ensures 0 <= eligibilityScore(v, ok) <= 4
{
  if !ok then 0
  else if v == "allowlisted-LEI" then 4
  else if v == "KYC-tiered" then 2
  else 0
}

function {:opaque} issuerScore(v: seq<char>, ok: bool): int
  ensures 0 <= issuerScore(v, ok) <= 4
{
  if !ok then 0
  else if v == "G-SIB-deposit-token" then 4
  else if v == "CBM-account" then 4
  else if v == "RLN-member" then 3
  else if v == "stablecoin-issuer" then 2
  else 0
}

function {:opaque} hoursScore(v: seq<char>, ok: bool): int
  ensures 0 <= hoursScore(v, ok) <= 4
{
  if !ok then 0
  else if v == "24x7" then 4
  else if v == "extended" then 2
  else if v == "RTGS-window-only" then 1
  else 0
}

function {:opaque} liquidityScore(v: seq<char>, ok: bool): int
  ensures 0 <= liquidityScore(v, ok) <= 4
{
  if !ok then 0
  else if v == "prefunded" then 4
  else if v == "intraday-credit" then 3
  else if v == "netting" then 2
  else 0
}

function {:opaque} reconScore(v: seq<char>, ok: bool): int
  ensures 0 <= reconScore(v, ok) <= 4
{
  if !ok then 0
  else if v == "hash-anchored" then 4
  else if v == "dual-ledger-recon" then 2
  else 0
}

// ---- grades, weights, rounding ----

function gradeForTenths(t: int): seq<char>
{
  if t >= 850 then "A"
  else if t >= 700 then "B"
  else if t >= 550 then "C"
  else if t >= 400 then "D"
  else "F"
}

function gradesOf(ts: seq<int>): seq<seq<char>>
  decreases |ts|
{
  if |ts| == 0 then [] else [gradeForTenths(ts[0])] + gradesOf(ts[1..])
}

function weightFor(i: int): int
{
  if i == 0 then 25
  else if i == 1 then 20
  else if i == 2 then 15
  else if i == 3 then 15
  else if i == 4 then 15
  else 10
}

function weightedSumFrom(ts: seq<int>, i: int): int
  decreases |ts|
{
  if |ts| == 0 then 0 else weightFor(i) * ts[0] + weightedSumFrom(ts[1..], i + 1)
}

function weightedSum(ts: seq<int>): int
{
  weightedSumFrom(ts, 0)
}

function overallTenthsOf(ts: seq<int>): int
{
  (2 * weightedSum(ts) + 100) / 200
}

// ---- ranking: first and second weakest dimension, earliest index on a tie ----

function minIdxTail(s: seq<int>, best: int, bestIdx: int, i: int): int
  decreases |s|
{
  if |s| == 0 then bestIdx
  else if s[0] < best then minIdxTail(s[1..], s[0], i, i + 1)
  else minIdxTail(s[1..], best, bestIdx, i + 1)
}

function minIdx(s: seq<int>): int
{
  if |s| == 0 then 0 else minIdxTail(s[1..], s[0], 0, 1)
}

function secondIdxTail(s: seq<int>, best: int, bestIdx: int, i: int, skip: int): int
  decreases |s|
{
  if |s| == 0 then bestIdx
  else if i == skip then secondIdxTail(s[1..], best, bestIdx, i + 1, skip)
  else if s[0] < best then secondIdxTail(s[1..], s[0], i, i + 1, skip)
  else secondIdxTail(s[1..], best, bestIdx, i + 1, skip)
}

function secondIdx(s: seq<int>): int
{
  var f := minIdx(s);
  var start := if f == 0 then 1 else 0;
  if |s| < 2 then 0 else secondIdxTail(s[start..], s[start], start, start, f)
}

// ---- routing, secondary list, checklist ----

function routeFor(i: int): seq<char>
{
  if i == 0 then "wts-settlement-asset"
  else if i == 1 then "wts-cross-network-dvp"
  else if i == 2 then "wts-collateral-mobility"
  else if i == 3 then "wts-deposit-token"
  else if i == 4 then "wts-intraday-liquidity"
  else "wts-participant-onboarding"
}

function contains(xs: seq<seq<char>>, x: seq<char>): bool
  decreases |xs|
{
  if |xs| == 0 then false
  else if xs[0] == x then true
  else contains(xs[1..], x)
}

function secondary(issuer_present: bool, atom_unsync: bool, net_not_single: bool, asset_present: bool,
                   prim: seq<char>, second: seq<char>): seq<seq<char>>
{
  var s1: seq<seq<char>> := if issuer_present && routeFor(3) != prim then ["wts-deposit-token"] else [];
  var s2: seq<seq<char>> := if (atom_unsync || net_not_single) && routeFor(1) != prim
                               && !contains(s1, "wts-cross-network-dvp")
                            then s1 + ["wts-cross-network-dvp"] else s1;
  var s3: seq<seq<char>> := if asset_present && routeFor(2) != prim
                               && !contains(s2, "wts-collateral-mobility")
                            then s2 + ["wts-collateral-mobility"] else s2;
  var s4: seq<seq<char>> := if !contains(s3, second) && second != prim then s3 + [second] else s3;
  var s5: seq<seq<char>> := if !contains(s4, "wts-audit-pack") then s4 + ["wts-audit-pack"] else s4;
  s5
}

function dimName(i: int): seq<char>
{
  if i == 0 then "settlement_asset"
  else if i == 1 then "network"
  else if i == 2 then "asset_leg"
  else if i == 3 then "issuer"
  else if i == 4 then "liquidity"
  else "controls"
}

function dimAction(i: int): seq<char>
{
  if i == 0 then "Clarify settlement-asset type and verify its finality regime (SFD designation / PFMI alignment / UCC Art.12 control). Run wts-settlement-asset to classify finality tier."
  else if i == 1 then "Assess cross-network atomicity mechanism. HTLC or shared-ledger locking preferred over unsynchronised settlement. Run wts-cross-network-dvp."
  else if i == 2 then "Confirm tokenized-asset eligibility and DTCC Collateral AppChain readiness. Run wts-collateral-mobility."
  else if i == 3 then "Validate deposit-token issuer type (G-SIB liability vs stablecoin). Run wts-deposit-token."
  else if i == 4 then "Model intraday liquidity under 24/7 settlement windows. Run wts-intraday-liquidity."
  else "Upgrade reconciliation to hash-anchored audit trail. Screen participants via wts-participant-onboarding."
}

function lowGrade(g: seq<char>): bool
{
  g == "D" || g == "F"
}

function checklistTail(i: int, gs: seq<seq<char>>): seq<Rem>
  requires 0 <= i <= |gs|
  decreases |gs| - i
{
  if i == |gs| then []
  else if lowGrade(gs[i]) then [Rem(dimName(i), gs[i], dimAction(i))] + checklistTail(i + 1, gs)
  else checklistTail(i + 1, gs)
}

function checklistOf(gs: seq<seq<char>>): seq<Rem>
{
  checklistTail(0, gs)
}

function finalityFlag(unclear: bool): OptStr
{
  if unclear then Str("FINALITY_REGIME_UNCLEAR") else NoStr
}

datatype Out = Out(
  dim_tenths: seq<int>,
  dim_grades: seq<seq<char>>,
  overall_tenths: int,
  overall_grade: seq<char>,
  primary: seq<char>,
  secondary: seq<seq<char>>,
  checklist: seq<Rem>,
  finality_flag: OptStr
)

lemma LenGrades(ts: seq<int>)
  ensures |gradesOf(ts)| == |ts|
  decreases |ts|
{
  if |ts| > 0 { LenGrades(ts[1..]); }
}

// ---- helper lemmas for the default witness (added; no existing line changed) ----

lemma GradesOfDefault()
  ensures gradesOf([125, 250, 250, 125, 0, 0]) == ["F", "F", "F", "F", "F", "F"]
{
}

lemma OverallDefault()
  ensures overallTenthsOf([125, 250, 250, 125, 0, 0]) == 138
  ensures gradeForTenths(138) == "F"
{
}

lemma MinIdxDefault()
  ensures minIdx([125, 250, 250, 125, 0, 0]) == 4
  ensures routeFor(4) == "wts-intraday-liquidity"
{
}

lemma ChecklistLenDefault()
  ensures |checklistOf(["F", "F", "F", "F", "F", "F"])| == 6
{
}

// Decision level. The six dimension scores arrive already computed, in tenths,
// together with the four answer predicates the secondary list reads.
method TwinCompute(
    d_settlement_asset: int, d_network: int, d_asset_leg: int,
    d_issuer: int, d_liquidity: int, d_controls: int,
    issuer_present: bool, atom_unsync: bool, net_not_single: bool,
    asset_present: bool, finality_unclear: bool
  ) returns (o: Out)
  requires 0 <= d_settlement_asset
  requires 0 <= d_network
  requires 0 <= d_asset_leg
  requires 0 <= d_issuer
  requires 0 <= d_liquidity
  requires 0 <= d_controls
  // SPEC S1
  ensures o.dim_tenths == [d_settlement_asset, d_network, d_asset_leg, d_issuer, d_liquidity, d_controls]
  // SPEC S2
  ensures o.dim_grades == gradesOf(o.dim_tenths)
  // SPEC S3
  ensures o.overall_tenths == overallTenthsOf(o.dim_tenths)
  // SPEC S4
  ensures o.overall_grade == gradeForTenths(o.overall_tenths)
  // SPEC S5
  ensures o.primary == routeFor(minIdx(o.dim_tenths))
  // SPEC S6
  ensures o.secondary == secondary(issuer_present, atom_unsync, net_not_single, asset_present,
                                   o.primary, routeFor(secondIdx(o.dim_tenths)))
  // SPEC S7
  ensures o.checklist == checklistOf(o.dim_grades)
  // SPEC S8
  ensures o.finality_flag == finalityFlag(finality_unclear)
{
  var ts: seq<int> := [d_settlement_asset, d_network, d_asset_leg, d_issuer, d_liquidity, d_controls];
  var dg := gradesOf(ts);
  LenGrades(ts);
  var ot := overallTenthsOf(ts);
  var prim := routeFor(minIdx(ts));
  var sec := secondary(issuer_present, atom_unsync, net_not_single, asset_present,
                       prim, routeFor(secondIdx(ts)));
  var cl := checklistOf(dg);
  o := Out(ts, dg, ot, gradeForTenths(ot), prim, sec, cl, finalityFlag(finality_unclear));
}

// Raw level. Every lookup, sum, grade, ranking, routing and checklist decision
// is made here from the answers the caller supplied, not from a precomputed
// verdict. A non-string answer arrives as the empty string with its flag false.
// This method is also the contract consumer for TwinCompute: S10 to S14 each
// rest on a TwinCompute postcondition plus S9, so dropping or weakening one of
// them makes the clause below unprovable.
method TwinComputeFull(
    cash_leg_asset: seq<char>, finality_regime: seq<char>, network_model: seq<char>,
    atomicity_mechanism: seq<char>, asset_leg_type: seq<char>, participant_eligibility: seq<char>,
    deposit_token_issuer: seq<char>, operating_hours: seq<char>, intraday_liquidity: seq<char>,
    reconciliation_model: seq<char>,
    cash_ok: bool, finality_ok: bool, network_ok: bool, atomic_ok: bool, asset_ok: bool,
    elig_ok: bool, issuer_ok: bool, hours_ok: bool, liquidity_ok: bool, recon_ok: bool
  ) returns (o: Out)
  // SPEC S9
  ensures o.dim_tenths == [
    125 * (cashLegScore(cash_leg_asset, cash_ok) + finalityScore(finality_regime, finality_ok)),
    125 * (networkScore(network_model, network_ok) + atomicityScore(atomicity_mechanism, atomic_ok)),
    125 * (assetLegScore(asset_leg_type, asset_ok) + eligibilityScore(participant_eligibility, elig_ok)),
    125 * (issuerScore(deposit_token_issuer, issuer_ok) + hoursScore(operating_hours, hours_ok)),
    250 * liquidityScore(intraday_liquidity, liquidity_ok),
    250 * reconScore(reconciliation_model, recon_ok)]
  // SPEC S10
  ensures o.dim_grades == gradesOf(o.dim_tenths)
  // SPEC S11
  ensures o.overall_grade == gradeForTenths(overallTenthsOf(o.dim_tenths))
  // SPEC S12
  ensures o.primary == routeFor(minIdx(o.dim_tenths))
  // SPEC S13
  ensures o.checklist == checklistOf(o.dim_grades)
  // SPEC S14
  ensures o.finality_flag == finalityFlag(finality_regime == "unclear")
{
  var t0 := 125 * (cashLegScore(cash_leg_asset, cash_ok) + finalityScore(finality_regime, finality_ok));
  var t1 := 125 * (networkScore(network_model, network_ok) + atomicityScore(atomicity_mechanism, atomic_ok));
  var t2 := 125 * (assetLegScore(asset_leg_type, asset_ok) + eligibilityScore(participant_eligibility, elig_ok));
  var t3 := 125 * (issuerScore(deposit_token_issuer, issuer_ok) + hoursScore(operating_hours, hours_ok));
  var t4 := 250 * liquidityScore(intraday_liquidity, liquidity_ok);
  var t5 := 250 * reconScore(reconciliation_model, recon_ok);
  o := TwinCompute(t0, t1, t2, t3, t4, t5,
                   deposit_token_issuer != "none",
                   atomicity_mechanism == "unsynchronised",
                   network_model != "single-ledger",
                   asset_leg_type != "none",
                   finality_regime == "unclear");
}

method AssertSpec(
    d_settlement_asset: int, d_network: int, d_asset_leg: int,
    d_issuer: int, d_liquidity: int, d_controls: int,
    issuer_present: bool, atom_unsync: bool, net_not_single: bool,
    asset_present: bool, finality_unclear: bool
  )
  requires 0 <= d_settlement_asset
  requires 0 <= d_network
  requires 0 <= d_asset_leg
  requires 0 <= d_issuer
  requires 0 <= d_liquidity
  requires 0 <= d_controls
{
  var o := TwinCompute(d_settlement_asset, d_network, d_asset_leg, d_issuer, d_liquidity, d_controls,
                       issuer_present, atom_unsync, net_not_single, asset_present, finality_unclear);
  assert o.dim_tenths == [d_settlement_asset, d_network, d_asset_leg, d_issuer, d_liquidity, d_controls];
  assert o.dim_grades == gradesOf(o.dim_tenths);
  assert o.overall_tenths == overallTenthsOf(o.dim_tenths);
  assert o.overall_grade == gradeForTenths(o.overall_tenths);
  assert o.primary == routeFor(minIdx(o.dim_tenths));
  assert o.secondary == secondary(issuer_present, atom_unsync, net_not_single, asset_present,
                                  o.primary, routeFor(secondIdx(o.dim_tenths)));
  assert o.checklist == checklistOf(o.dim_grades);
  assert o.finality_flag == finalityFlag(finality_unclear);
}

// Witness on the public default vector: every value below was derived by hand.
// The six assertions also pin the raw-level clauses, so a dropped postcondition
// on TwinCompute or TwinComputeFull stops this method proving.
method WitnessDefault()
{
  var o := TwinComputeFull(
    "off-chain-RTGS", "unclear", "two-network-bridged", "unsynchronised",
    "none", "KYC-tiered", "none", "RTGS-window-only", "none", "manual",
    true, true, true, true, true, true, true, true, true, true);
  reveal cashLegScore();
  reveal finalityScore();
  reveal networkScore();
  reveal atomicityScore();
  reveal assetLegScore();
  reveal eligibilityScore();
  reveal issuerScore();
  reveal hoursScore();
  reveal liquidityScore();
  reveal reconScore();
  assert o.dim_tenths == [125, 250, 250, 125, 0, 0];
  GradesOfDefault();
  OverallDefault();
  MinIdxDefault();
  ChecklistLenDefault();
  assert o.dim_grades == ["F", "F", "F", "F", "F", "F"];
  assert o.overall_grade == "F";
  assert o.primary == "wts-intraday-liquidity";
  assert |o.checklist| == 6;
  assert o.finality_flag == Str("FINALITY_REGIME_UNCLEAR");
}
