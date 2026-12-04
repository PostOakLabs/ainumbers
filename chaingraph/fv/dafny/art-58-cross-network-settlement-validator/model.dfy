// Target: art-58-cross-network-settlement-validator
// Dafny model. Model of compute(pp) over exact int and seq<char> values.
// NO float types anywhere. Presentation strings and the per-leg issue text are
// left out; the driver builds them from the booleans pinned here.
// The driver resolves networks and legs, and passes the first matching role
// ranks plus the count of legs that explicitly carry an empty conditional_on.

datatype Out = Out(
  verdict: seq<char>,
  cash_asset_mismatch: bool,
  fx_cash_mismatch: bool,
  unconditional_findings: int,
  finding_count: int,
  settlement_risk_window_sec: int,
  pvp_check: seq<char>,
  exposure_code: int,
  non_atomic_flag: bool,
  finality_mismatch_flag: bool,
  pvp_flag: bool,
  pfmi_p12_flag: bool
)

function atomicityScore(mech: seq<char>): int
{
  if mech == "shared-ledger" then 4
  else if mech == "HTLC" then 3
  else if mech == "notary-signature" then 2
  else if mech == "trusted-bridge" then 1
  else 0
}

function verdictOf(mech: seq<char>): seq<char>
{
  if atomicityScore(mech) == 4 then "atomic"
  else if atomicityScore(mech) >= 2 then "partial"
  else "at-risk"
}

function riskWindow(verdict: seq<char>, timeout_sec: int): int
{
  if verdict == "atomic" then 0
  else if verdict == "partial" then timeout_sec
  else timeout_sec * 10
}

function pvpCheck(required: bool, mech: seq<char>): seq<char>
{
  if !required then "PVP_NOT_REQUIRED"
  else if mech == "shared-ledger" || mech == "HTLC" then "PVP_SUPPORTED"
  else "PVP_AT_RISK"
}

function exposureCode(verdict: seq<char>): int
{
  if verdict == "atomic" then 0
  else if verdict == "partial" then 1
  else 2
}

lemma SharedLedgerIsAtomic()
  ensures verdictOf("shared-ledger") == "atomic"
{
}

lemma HtlcIsPartial()
  ensures verdictOf("HTLC") == "partial"
{
}

lemma UnknownMechanismIsAtRisk(mech: seq<char>)
  requires mech != "shared-ledger" && mech != "HTLC" && mech != "notary-signature" && mech != "trusted-bridge"
  ensures verdictOf(mech) == "at-risk"
{
}

lemma AtomicWindowIsZero(verdict: seq<char>, timeout_sec: int)
  requires verdict == "atomic"
  ensures riskWindow(verdict, timeout_sec) == 0
{
}

lemma AtRiskWindowIsTenTimes(verdict: seq<char>, timeout_sec: int)
  requires verdict == "at-risk"
  ensures riskWindow(verdict, timeout_sec) == timeout_sec * 10
{
}

lemma PvpNeedsStrongMechanism(mech: seq<char>)
  requires mech != "shared-ledger" && mech != "HTLC"
  ensures pvpCheck(true, mech) == "PVP_AT_RISK"
{
}

lemma MismatchNeedsBothNets(cash_present: bool, asset_present: bool, cash_rank: int, asset_rank: int)
  requires !cash_present || !asset_present
  ensures !(cash_present && asset_present && cash_rank > asset_rank)
{
}

method TwinCompute(
  mech: seq<char>, timeout_sec: int,
  cash_present: bool, cash_rank: int,
  asset_present: bool, asset_rank: int,
  fx_present: bool, fx_rank: int,
  empty_conditional_legs: int,
  pvp_required: bool
) returns (o: Out)
  // SPEC S1
  ensures o.verdict == verdictOf(mech)
  // SPEC S2
  ensures o.cash_asset_mismatch == (cash_present && asset_present && cash_rank > asset_rank)
  // SPEC S3
  ensures o.fx_cash_mismatch == (fx_present && cash_present && fx_rank > cash_rank)
  // SPEC S4
  ensures o.unconditional_findings == (if o.verdict == "atomic" then 0 else empty_conditional_legs)
  // SPEC S5
  ensures o.finding_count == (if o.cash_asset_mismatch then 1 else 0) + (if o.fx_cash_mismatch then 1 else 0) + o.unconditional_findings
  // SPEC S6
  ensures o.settlement_risk_window_sec == riskWindow(o.verdict, timeout_sec)
  // SPEC S7
  ensures o.pvp_check == pvpCheck(pvp_required, mech)
  // SPEC S8
  ensures o.exposure_code == exposureCode(o.verdict)
  // SPEC S9
  ensures o.non_atomic_flag == (o.verdict == "at-risk")
  // SPEC S10
  ensures o.finality_mismatch_flag == (o.cash_asset_mismatch || o.fx_cash_mismatch)
  // SPEC S11
  ensures o.pvp_flag == (o.pvp_check == "PVP_AT_RISK")
  // SPEC S12
  ensures o.pfmi_p12_flag == (o.verdict == "partial" || o.verdict == "at-risk")
{
  var vd := verdictOf(mech);
  var ca := cash_present && asset_present && cash_rank > asset_rank;
  var fc := fx_present && cash_present && fx_rank > cash_rank;
  var un := if vd == "atomic" then 0 else empty_conditional_legs;
  var n := (if ca then 1 else 0) + (if fc then 1 else 0) + un;
  var pv := pvpCheck(pvp_required, mech);
  o := Out(vd, ca, fc, un, n, riskWindow(vd, timeout_sec), pv, exposureCode(vd),
           vd == "at-risk", ca || fc, pv == "PVP_AT_RISK",
           vd == "partial" || vd == "at-risk");
}

method AssertSpec(
  mech: seq<char>, timeout_sec: int,
  cash_present: bool, cash_rank: int,
  asset_present: bool, asset_rank: int,
  fx_present: bool, fx_rank: int,
  empty_conditional_legs: int, pvp_required: bool
)
{
  var o := TwinCompute(mech, timeout_sec, cash_present, cash_rank, asset_present, asset_rank,
                       fx_present, fx_rank, empty_conditional_legs, pvp_required);
  assert o.verdict == verdictOf(mech);
  assert o.cash_asset_mismatch == (cash_present && asset_present && cash_rank > asset_rank);
  assert o.fx_cash_mismatch == (fx_present && cash_present && fx_rank > cash_rank);
  assert o.unconditional_findings == (if o.verdict == "atomic" then 0 else empty_conditional_legs);
  assert o.finding_count == (if o.cash_asset_mismatch then 1 else 0) + (if o.fx_cash_mismatch then 1 else 0) + o.unconditional_findings;
  assert o.settlement_risk_window_sec == riskWindow(o.verdict, timeout_sec);
  assert o.pvp_check == pvpCheck(pvp_required, mech);
  assert o.exposure_code == exposureCode(o.verdict);
  assert o.non_atomic_flag == (o.verdict == "at-risk");
  assert o.finality_mismatch_flag == (o.cash_asset_mismatch || o.fx_cash_mismatch);
  assert o.pvp_flag == (o.pvp_check == "PVP_AT_RISK");
  assert o.pfmi_p12_flag == (o.verdict == "partial" || o.verdict == "at-risk");
  SharedLedgerIsAtomic();
  HtlcIsPartial();
  var d := TwinCompute("unsynchronised", 300, false, 0, false, 0, false, 0, 0, false);
  assert d.verdict == "at-risk";
  assert d.settlement_risk_window_sec == 3000;
  assert d.finding_count == 0;
}
