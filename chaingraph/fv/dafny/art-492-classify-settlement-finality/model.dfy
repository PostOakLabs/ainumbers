// Vendor-neutral settlement-finality classifier model over exact rationals.
// Models compute(pp) output_payload fields across optimistic_challenge,
// validity_proof, and single_slot_bft settlement models, including I-JSON
// safe-integer handling, JavaScript whitespace trimming, and rationale entries.

datatype StrInput =
  | SStr(s: seq<char>)
  | SMissing
  | SNull
  | SWrongType

datatype NumInput =
  | NFinite(v: real)
  | NPosInf
  | NNegInf
  | NNaN
  | NMissing
  | NNull
  | NWrongType

datatype OptReal =
  | NoReal
  | SomeReal(v: real)

datatype OptStr =
  | NoStr
  | SomeStr(s: seq<char>)

datatype IJsonVal =
  | IJNull
  | IJSafeInt(n: int)
  | IJNonSafe(v: real)

datatype RationaleItem =
  | RatText(s: seq<char>)
  | RatWithNum(prefix: seq<char>, val: real, suffix: seq<char>)

datatype Out = Out(
  settlement_model: seq<char>,
  finality_tier: seq<char>,
  tier_rank: int,
  tier_ladder: seq<seq<char>>,
  earliest_final_at: IJsonVal,
  reorg_exposure: seq<char>,
  required_tier: seq<char>,
  meets_required_tier: bool,
  claimed_tier: OptStr,
  claim_verdict: seq<char>,
  chain_label: OptStr,
  as_of_ts: IJsonVal,
  draft_pinned: bool,
  rationale: seq<RationaleItem>
)

const DEFAULT_CHALLENGE_WINDOW_SECONDS: real := 604800.0
const DEFAULT_L1_FINALITY_SECONDS: real := 768.0
const MAX_SAFE_INT: int := 9007199254740991

function IsJsSpace(c: char): bool
{
  var cp := c as int;
  (0x0009 <= cp <= 0x000D) ||
  cp == 0x0020 ||
  cp == 0x00A0 ||
  cp == 0x1680 ||
  (0x2000 <= cp <= 0x200A) ||
  cp == 0x2028 ||
  cp == 0x2029 ||
  cp == 0x202F ||
  cp == 0x205F ||
  cp == 0x3000 ||
  cp == 0xFEFF
}

function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else if IsJsSpace(s[0]) then TrimLeft(s[1..])
  else s
}

function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else if IsJsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1])
  else s
}

function {:opaque} JsTrim(s: seq<char>): seq<char>
{
  TrimRight(TrimLeft(s))
}

function SafeStr(x: StrInput): seq<char>
{
  match x {
    case SStr(s) => JsTrim(s)
    case _ => ""
  }
}

function FiniteNum(x: NumInput): OptReal
{
  match x {
    case NFinite(v) => SomeReal(v)
    case _ => NoReal
  }
}

function IsSafeInt(v: real): bool
{
  v == (v.Floor as real) && -MAX_SAFE_INT <= v.Floor <= MAX_SAFE_INT
}

function ToIJson(x: OptReal): IJsonVal
{
  match x {
    case NoReal => IJNull
    case SomeReal(v) => if IsSafeInt(v) then IJSafeInt(v.Floor) else IJNonSafe(v)
  }
}

function ResolveModel(req: seq<char>): seq<char>
{
  if req == "optimistic_challenge" || req == "validity_proof" || req == "single_slot_bft" then req
  else "optimistic_challenge"
}

function LadderOf(model: seq<char>): seq<seq<char>>
{
  if model == "optimistic_challenge" then ["soft", "posted", "challengeable", "final"]
  else if model == "validity_proof" then ["soft", "committed", "proven_unfinalized", "final"]
  else ["soft", "final"]
}

function RankOf(model: seq<char>, tier: seq<char>): int
{
  if model == "optimistic_challenge" then
    if tier == "soft" then 0
    else if tier == "posted" then 1
    else if tier == "challengeable" then 2
    else if tier == "final" then 3
    else -1
  else if model == "validity_proof" then
    if tier == "soft" then 0
    else if tier == "committed" then 1
    else if tier == "proven_unfinalized" then 2
    else if tier == "final" then 3
    else -1
  else
    if tier == "soft" then 0
    else if tier == "final" then 1
    else -1
}

function ReorgOf(model: seq<char>, tier: seq<char>): seq<char>
{
  if model == "single_slot_bft" then "none"
  else if tier == "soft" || tier == "posted" || tier == "committed" then "high"
  else if tier == "final" then "none"
  else "low"
}

function ResolveRequired(model: seq<char>, reqTier: seq<char>): seq<char>
{
  if RankOf(model, reqTier) >= 0 then reqTier else "final"
}

function ComputeEarliest(
  model: seq<char>,
  batch_posted: bool,
  assertion_created_at: OptReal,
  challenge_window_seconds: OptReal,
  proof_accepted: bool,
  proof_submitted_at: OptReal,
  l1_finality_seconds: OptReal
): OptReal
{
  if model == "optimistic_challenge" then
    if batch_posted && assertion_created_at.SomeReal? then
      SomeReal(assertion_created_at.v + (if challenge_window_seconds.SomeReal? then challenge_window_seconds.v else DEFAULT_CHALLENGE_WINDOW_SECONDS))
    else NoReal
  else if model == "validity_proof" then
    if proof_accepted && proof_submitted_at.SomeReal? then
      SomeReal(proof_submitted_at.v + (if l1_finality_seconds.SomeReal? then l1_finality_seconds.v else DEFAULT_L1_FINALITY_SECONDS))
    else NoReal
  else NoReal
}

function ComputeTier(
  model: seq<char>,
  as_of_ts: real,
  batch_posted: bool,
  assertion_created_at: OptReal,
  challenge_window_seconds: OptReal,
  batch_committed_at: OptReal,
  proof_accepted: bool,
  l1_finalized: bool,
  included_in_block: bool,
  quorum_committed: bool
): seq<char>
{
  if model == "optimistic_challenge" then
    if !batch_posted then "soft"
    else if assertion_created_at.NoReal? then "posted"
    else if as_of_ts >= assertion_created_at.v + (if challenge_window_seconds.SomeReal? then challenge_window_seconds.v else DEFAULT_CHALLENGE_WINDOW_SECONDS) then "final"
    else "challengeable"
  else if model == "validity_proof" then
    if batch_committed_at.NoReal? then "soft"
    else if !proof_accepted then "committed"
    else if !l1_finalized then "proven_unfinalized"
    else "final"
  else
    if included_in_block && quorum_committed then "final" else "soft"
}

function ModelRationale(requested_model: seq<char>, model: seq<char>): seq<RationaleItem>
{
  if model != requested_model then [RatText("No recognised settlement_model was supplied, so the optimistic challenge model was assumed. Supply settlement_model to remove this assumption.")] else []
}

function BranchRationale(
  model: seq<char>,
  as_of_ts: real,
  batch_posted: bool,
  assertion_created_at: OptReal,
  challenge_window_seconds: OptReal,
  batch_committed_at: OptReal,
  proof_accepted: bool,
  l1_finalized: bool,
  l1_finality_seconds: OptReal,
  expected_proof_cadence_seconds: OptReal,
  included_in_block: bool,
  quorum_committed: bool,
  quorum_pct_of_stake: OptReal,
  tier: seq<char>,
  earliest: OptReal
): seq<RationaleItem>
{
  if model == "optimistic_challenge" then
    (if challenge_window_seconds.NoReal? then [RatText("No challenge_window_seconds was supplied, so a 604800 second window was assumed. The real window is a property of the deployment and should be supplied.")] else [])
    + (if !batch_posted then [RatText("The batch has not been posted to the settlement layer, so the position is a sequencer promise only.")]
       else if assertion_created_at.NoReal? then [RatText("The batch is posted but no assertion timestamp was supplied, so the challenge clock cannot be evaluated.")]
       else if earliest.SomeReal? && as_of_ts >= earliest.v then [RatWithNum("The challenge window closed at ", earliest.v, " and as_of_ts is at or past it, so the assertion is final under this model.")]
       else if earliest.SomeReal? then [RatWithNum("The challenge window is still open until ", earliest.v, ". Settlement inside an open window is optimistic, not final.")]
       else [])
  else if model == "validity_proof" then
    (if l1_finality_seconds.NoReal? then [RatText("No l1_finality_seconds was supplied, so a 768 second settlement-layer finality delay was assumed.")] else [])
    + (if batch_committed_at.NoReal? then [RatText("No settlement-layer commitment timestamp was supplied, so the position is a sequencer promise only.")]
       else if !proof_accepted then [RatText("Data is committed to the settlement layer but no validity proof has been accepted, so state correctness is not yet established.")]
       else if !l1_finalized then [RatText("The validity proof is accepted but the settlement-layer block carrying it is not finalised. State correctness is established and settlement-layer finality is not. These are two separate gates and both are required.")]
       else [RatText("The validity proof is accepted and the settlement-layer block carrying it is finalised, so both finality gates are met.")])
    + (if expected_proof_cadence_seconds.SomeReal? && tier == "committed" then [RatWithNum("At the stated proof cadence of ", expected_proof_cadence_seconds.v, " seconds, a proof would be expected within that interval of the commitment. This is a projection, not a guarantee.")] else [])
  else
    (if tier == "final" then [RatText("The transaction is included and a quorum has committed, so the block is final on this chain. There is no challenge window and no reorg tier.")]
     else [RatText("Inclusion or quorum commitment is not established, so the position is not yet final.")])
    + (if quorum_pct_of_stake.SomeReal? then [RatWithNum("Declared quorum stake share: ", quorum_pct_of_stake.v, " percent.")] else [])
    + [RatText("Sub-second consensus finality removes reorg exposure. It does not remove settlement risk, it relocates it to cross-chain message trust and to validator-set governance, neither of which this classification covers.")]
}

function TailRationale(model: seq<char>, raw_required_tier: seq<char>, raw_claimed_tier: seq<char>, tier: seq<char>, claim_verdict: seq<char>): seq<RationaleItem>
{
  (if RankOf(model, raw_required_tier) < 0 then [RatText("No required_tier valid for this model was supplied, so the top tier of the model ladder was applied as the cutoff.")] else [])
  + (if claim_verdict == "claim_overstated" then [RatText("A counterparty asserted " + raw_claimed_tier + " while the evaluated position is " + tier + ". The claim is overstated.")] else [])
}

function {:opaque} ExpectedRationale(
  requested_model: seq<char>,
  model: seq<char>,
  as_of_ts: real,
  batch_posted: bool,
  assertion_created_at: OptReal,
  challenge_window_seconds: OptReal,
  batch_committed_at: OptReal,
  proof_accepted: bool,
  l1_finalized: bool,
  l1_finality_seconds: OptReal,
  expected_proof_cadence_seconds: OptReal,
  included_in_block: bool,
  quorum_committed: bool,
  quorum_pct_of_stake: OptReal,
  raw_required_tier: seq<char>,
  raw_claimed_tier: seq<char>,
  tier: seq<char>,
  earliest: OptReal,
  claim_verdict: seq<char>
): seq<RationaleItem>
{
  ModelRationale(requested_model, model)
  + BranchRationale(model, as_of_ts, batch_posted, assertion_created_at, challenge_window_seconds, batch_committed_at, proof_accepted, l1_finalized, l1_finality_seconds, expected_proof_cadence_seconds, included_in_block, quorum_committed, quorum_pct_of_stake, tier, earliest)
  + TailRationale(model, raw_required_tier, raw_claimed_tier, tier, claim_verdict)
}

method TwinCompute(
  settlement_model_in: StrInput,
  as_of_ts_in: NumInput,
  challenge_window_seconds_in: NumInput,
  batch_posted: bool,
  assertion_created_at_in: NumInput,
  l1_finality_seconds_in: NumInput,
  batch_committed_at_in: NumInput,
  proof_accepted: bool,
  proof_submitted_at_in: NumInput,
  l1_finalized: bool,
  expected_proof_cadence_seconds_in: NumInput,
  included_in_block: bool,
  quorum_committed: bool,
  quorum_pct_of_stake_in: NumInput,
  required_tier_in: StrInput,
  claimed_tier_in: StrInput,
  chain_label_in: StrInput
) returns (o: Out)
  ensures o.settlement_model == ResolveModel(SafeStr(settlement_model_in))
  ensures o.tier_ladder == LadderOf(o.settlement_model)
  ensures o.as_of_ts == ToIJson(SomeReal(if FiniteNum(as_of_ts_in).SomeReal? then FiniteNum(as_of_ts_in).v else 0.0))
  ensures o.chain_label == (if SafeStr(chain_label_in) == "" then NoStr else SomeStr(SafeStr(chain_label_in)))
  ensures o.claimed_tier == (if SafeStr(claimed_tier_in) == "" then NoStr else SomeStr(SafeStr(claimed_tier_in)))
  ensures o.required_tier == ResolveRequired(o.settlement_model, SafeStr(required_tier_in))
  ensures o.earliest_final_at == ToIJson(ComputeEarliest(o.settlement_model, batch_posted, FiniteNum(assertion_created_at_in), FiniteNum(challenge_window_seconds_in), proof_accepted, FiniteNum(proof_submitted_at_in), FiniteNum(l1_finality_seconds_in)))
  ensures o.finality_tier == ComputeTier(o.settlement_model, if FiniteNum(as_of_ts_in).SomeReal? then FiniteNum(as_of_ts_in).v else 0.0, batch_posted, FiniteNum(assertion_created_at_in), FiniteNum(challenge_window_seconds_in), FiniteNum(batch_committed_at_in), proof_accepted, l1_finalized, included_in_block, quorum_committed)
  ensures o.draft_pinned == ((o.settlement_model == "optimistic_challenge" && FiniteNum(challenge_window_seconds_in).NoReal?) || (o.settlement_model == "validity_proof" && FiniteNum(l1_finality_seconds_in).NoReal?))
  ensures o.tier_rank == RankOf(o.settlement_model, o.finality_tier)
  ensures o.reorg_exposure == ReorgOf(o.settlement_model, o.finality_tier)
  ensures o.meets_required_tier == (o.tier_rank >= RankOf(o.settlement_model, o.required_tier))
  ensures o.claim_verdict == (if RankOf(o.settlement_model, SafeStr(claimed_tier_in)) < 0 then "no_claim" else if RankOf(o.settlement_model, SafeStr(claimed_tier_in)) > o.tier_rank then "claim_overstated" else "claim_supported")
  ensures o.rationale == ExpectedRationale(SafeStr(settlement_model_in), o.settlement_model, if FiniteNum(as_of_ts_in).SomeReal? then FiniteNum(as_of_ts_in).v else 0.0, batch_posted, FiniteNum(assertion_created_at_in), FiniteNum(challenge_window_seconds_in), FiniteNum(batch_committed_at_in), proof_accepted, l1_finalized, FiniteNum(l1_finality_seconds_in), FiniteNum(expected_proof_cadence_seconds_in), included_in_block, quorum_committed, FiniteNum(quorum_pct_of_stake_in), SafeStr(required_tier_in), SafeStr(claimed_tier_in), o.finality_tier, ComputeEarliest(o.settlement_model, batch_posted, FiniteNum(assertion_created_at_in), FiniteNum(challenge_window_seconds_in), proof_accepted, FiniteNum(proof_submitted_at_in), FiniteNum(l1_finality_seconds_in)), o.claim_verdict)
{
  reveal ExpectedRationale;
  var reqModel := SafeStr(settlement_model_in);
  var model := ResolveModel(reqModel);
  var rationale: seq<RationaleItem> := [];
  var draft := false;

  if model != reqModel {
    rationale := rationale + [RatText("No recognised settlement_model was supplied, so the optimistic challenge model was assumed. Supply settlement_model to remove this assumption.")];
  }
  var r0 := rationale;
  assert r0 == ModelRationale(reqModel, model);

  var asOfOpt := FiniteNum(as_of_ts_in);
  var asOf := if asOfOpt.SomeReal? then asOfOpt.v else 0.0;
  var chainLabel := SafeStr(chain_label_in);

  var tier := "soft";
  var earliest := NoReal;
  var r1: seq<RationaleItem> := [];

  var acOpt := FiniteNum(assertion_created_at_in);
  var winOpt := FiniteNum(challenge_window_seconds_in);
  var bcOpt := FiniteNum(batch_committed_at_in);
  var psOpt := FiniteNum(proof_submitted_at_in);
  var finOpt := FiniteNum(l1_finality_seconds_in);
  var cadOpt := FiniteNum(expected_proof_cadence_seconds_in);
  var pctOpt := FiniteNum(quorum_pct_of_stake_in);

  if model == "optimistic_challenge" {
    var win := if winOpt.SomeReal? then winOpt.v else DEFAULT_CHALLENGE_WINDOW_SECONDS;
    if winOpt.NoReal? {
      draft := true;
      r1 := r1 + [RatText("No challenge_window_seconds was supplied, so a 604800 second window was assumed. The real window is a property of the deployment and should be supplied.")];
    }
    if !batch_posted {
      tier := "soft";
      r1 := r1 + [RatText("The batch has not been posted to the settlement layer, so the position is a sequencer promise only.")];
    } else if acOpt.NoReal? {
      tier := "posted";
      r1 := r1 + [RatText("The batch is posted but no assertion timestamp was supplied, so the challenge clock cannot be evaluated.")];
    } else {
      var ef := acOpt.v + win;
      earliest := SomeReal(ef);
      if asOf >= ef {
        tier := "final";
        r1 := r1 + [RatWithNum("The challenge window closed at ", ef, " and as_of_ts is at or past it, so the assertion is final under this model.")];
      } else {
        tier := "challengeable";
        r1 := r1 + [RatWithNum("The challenge window is still open until ", ef, ". Settlement inside an open window is optimistic, not final.")];
      }
    }
  } else if model == "validity_proof" {
    var fin := if finOpt.SomeReal? then finOpt.v else DEFAULT_L1_FINALITY_SECONDS;
    if finOpt.NoReal? {
      draft := true;
      r1 := r1 + [RatText("No l1_finality_seconds was supplied, so a 768 second settlement-layer finality delay was assumed.")];
    }
    if proof_accepted && psOpt.SomeReal? {
      earliest := SomeReal(psOpt.v + fin);
    }
    if bcOpt.NoReal? {
      tier := "soft";
      r1 := r1 + [RatText("No settlement-layer commitment timestamp was supplied, so the position is a sequencer promise only.")];
    } else if !proof_accepted {
      tier := "committed";
      r1 := r1 + [RatText("Data is committed to the settlement layer but no validity proof has been accepted, so state correctness is not yet established.")];
    } else if !l1_finalized {
      tier := "proven_unfinalized";
      r1 := r1 + [RatText("The validity proof is accepted but the settlement-layer block carrying it is not finalised. State correctness is established and settlement-layer finality is not. These are two separate gates and both are required.")];
    } else {
      tier := "final";
      r1 := r1 + [RatText("The validity proof is accepted and the settlement-layer block carrying it is finalised, so both finality gates are met.")];
    }
    if cadOpt.SomeReal? && tier == "committed" {
      r1 := r1 + [RatWithNum("At the stated proof cadence of ", cadOpt.v, " seconds, a proof would be expected within that interval of the commitment. This is a projection, not a guarantee.")];
    }
  } else {
    if included_in_block && quorum_committed {
      tier := "final";
      r1 := r1 + [RatText("The transaction is included and a quorum has committed, so the block is final on this chain. There is no challenge window and no reorg tier.")];
    } else {
      tier := "soft";
      r1 := r1 + [RatText("Inclusion or quorum commitment is not established, so the position is not yet final.")];
    }
    if pctOpt.SomeReal? {
      r1 := r1 + [RatWithNum("Declared quorum stake share: ", pctOpt.v, " percent.")];
    }
    r1 := r1 + [RatText("Sub-second consensus finality removes reorg exposure. It does not remove settlement risk, it relocates it to cross-chain message trust and to validator-set governance, neither of which this classification covers.")];
  }
  assert r1 == BranchRationale(model, asOf, batch_posted, acOpt, winOpt, bcOpt, proof_accepted, l1_finalized, finOpt, cadOpt, included_in_block, quorum_committed, pctOpt, tier, earliest);

  var rank := RankOf(model, tier);
  var reorg := ReorgOf(model, tier);

  var rawReq := SafeStr(required_tier_in);
  var reqTier := rawReq;
  var r2: seq<RationaleItem> := [];
  if RankOf(model, rawReq) < 0 {
    reqTier := "final";
    r2 := r2 + [RatText("No required_tier valid for this model was supplied, so the top tier of the model ladder was applied as the cutoff.")];
  }
  var meets := rank >= RankOf(model, reqTier);

  var rawClaim := SafeStr(claimed_tier_in);
  var claimVerdict := "no_claim";
  if RankOf(model, rawClaim) >= 0 {
    if RankOf(model, rawClaim) > rank {
      claimVerdict := "claim_overstated";
      r2 := r2 + [RatText("A counterparty asserted " + rawClaim + " while the evaluated position is " + tier + ". The claim is overstated.")];
    } else {
      claimVerdict := "claim_supported";
    }
  }
  assert r2 == TailRationale(model, rawReq, rawClaim, tier, claimVerdict);
  rationale := r0 + r1 + r2;

  o := Out(
    model,
    tier,
    rank,
    LadderOf(model),
    ToIJson(earliest),
    reorg,
    reqTier,
    meets,
    if rawClaim == "" then NoStr else SomeStr(rawClaim),
    claimVerdict,
    if chainLabel == "" then NoStr else SomeStr(chainLabel),
    ToIJson(SomeReal(asOf)),
    draft,
    rationale
  );
}

method TwinComputeFull(
  settlement_model_in: StrInput,
  as_of_ts_in: NumInput,
  challenge_window_seconds_in: NumInput,
  batch_posted: bool,
  assertion_created_at_in: NumInput,
  l1_finality_seconds_in: NumInput,
  batch_committed_at_in: NumInput,
  proof_accepted: bool,
  proof_submitted_at_in: NumInput,
  l1_finalized: bool,
  expected_proof_cadence_seconds_in: NumInput,
  included_in_block: bool,
  quorum_committed: bool,
  quorum_pct_of_stake_in: NumInput,
  required_tier_in: StrInput,
  claimed_tier_in: StrInput,
  chain_label_in: StrInput
) returns (o: Out)
{
  o := TwinCompute(
    settlement_model_in, as_of_ts_in, challenge_window_seconds_in, batch_posted,
    assertion_created_at_in, l1_finality_seconds_in, batch_committed_at_in,
    proof_accepted, proof_submitted_at_in, l1_finalized, expected_proof_cadence_seconds_in,
    included_in_block, quorum_committed, quorum_pct_of_stake_in,
    required_tier_in, claimed_tier_in, chain_label_in
  );
}

method AssertSpec(
  settlement_model_in: StrInput,
  as_of_ts_in: NumInput,
  challenge_window_seconds_in: NumInput,
  batch_posted: bool,
  assertion_created_at_in: NumInput,
  l1_finality_seconds_in: NumInput,
  batch_committed_at_in: NumInput,
  proof_accepted: bool,
  proof_submitted_at_in: NumInput,
  l1_finalized: bool,
  expected_proof_cadence_seconds_in: NumInput,
  included_in_block: bool,
  quorum_committed: bool,
  quorum_pct_of_stake_in: NumInput,
  required_tier_in: StrInput,
  claimed_tier_in: StrInput,
  chain_label_in: StrInput
)
{
  var o := TwinCompute(
    settlement_model_in, as_of_ts_in, challenge_window_seconds_in, batch_posted,
    assertion_created_at_in, l1_finality_seconds_in, batch_committed_at_in,
    proof_accepted, proof_submitted_at_in, l1_finalized, expected_proof_cadence_seconds_in,
    included_in_block, quorum_committed, quorum_pct_of_stake_in,
    required_tier_in, claimed_tier_in, chain_label_in
  );
  assert o.settlement_model == ResolveModel(SafeStr(settlement_model_in));
  assert o.tier_ladder == LadderOf(o.settlement_model);
  assert o.as_of_ts == ToIJson(SomeReal(if FiniteNum(as_of_ts_in).SomeReal? then FiniteNum(as_of_ts_in).v else 0.0));
  assert o.chain_label == (if SafeStr(chain_label_in) == "" then NoStr else SomeStr(SafeStr(chain_label_in)));
  assert o.claimed_tier == (if SafeStr(claimed_tier_in) == "" then NoStr else SomeStr(SafeStr(claimed_tier_in)));
  assert o.required_tier == ResolveRequired(o.settlement_model, SafeStr(required_tier_in));
  assert o.earliest_final_at == ToIJson(ComputeEarliest(o.settlement_model, batch_posted, FiniteNum(assertion_created_at_in), FiniteNum(challenge_window_seconds_in), proof_accepted, FiniteNum(proof_submitted_at_in), FiniteNum(l1_finality_seconds_in)));
  assert o.finality_tier == ComputeTier(o.settlement_model, if FiniteNum(as_of_ts_in).SomeReal? then FiniteNum(as_of_ts_in).v else 0.0, batch_posted, FiniteNum(assertion_created_at_in), FiniteNum(challenge_window_seconds_in), FiniteNum(batch_committed_at_in), proof_accepted, l1_finalized, included_in_block, quorum_committed);
  assert o.draft_pinned == ((o.settlement_model == "optimistic_challenge" && FiniteNum(challenge_window_seconds_in).NoReal?) || (o.settlement_model == "validity_proof" && FiniteNum(l1_finality_seconds_in).NoReal?));
  assert o.tier_rank == RankOf(o.settlement_model, o.finality_tier);
  assert o.reorg_exposure == ReorgOf(o.settlement_model, o.finality_tier);
  assert o.meets_required_tier == (o.tier_rank >= RankOf(o.settlement_model, o.required_tier));
  assert o.claim_verdict == (if RankOf(o.settlement_model, SafeStr(claimed_tier_in)) < 0 then "no_claim" else if RankOf(o.settlement_model, SafeStr(claimed_tier_in)) > o.tier_rank then "claim_overstated" else "claim_supported");
  assert o.rationale == ExpectedRationale(SafeStr(settlement_model_in), o.settlement_model, if FiniteNum(as_of_ts_in).SomeReal? then FiniteNum(as_of_ts_in).v else 0.0, batch_posted, FiniteNum(assertion_created_at_in), FiniteNum(challenge_window_seconds_in), FiniteNum(batch_committed_at_in), proof_accepted, l1_finalized, FiniteNum(l1_finality_seconds_in), FiniteNum(expected_proof_cadence_seconds_in), included_in_block, quorum_committed, FiniteNum(quorum_pct_of_stake_in), SafeStr(required_tier_in), SafeStr(claimed_tier_in), o.finality_tier, ComputeEarliest(o.settlement_model, batch_posted, FiniteNum(assertion_created_at_in), FiniteNum(challenge_window_seconds_in), proof_accepted, FiniteNum(proof_submitted_at_in), FiniteNum(l1_finality_seconds_in)), o.claim_verdict);
}

lemma WitnessOptimisticOpenClaim()
  ensures ComputeEarliest("optimistic_challenge", true, SomeReal(1752800000.0), SomeReal(604800.0), false, NoReal, NoReal) == SomeReal(1753404800.0)
  ensures ComputeTier("optimistic_challenge", 1753000000.0, true, SomeReal(1752800000.0), SomeReal(604800.0), NoReal, false, false, false, false) == "challengeable"
  ensures RankOf("optimistic_challenge", "challengeable") == 2
  ensures ToIJson(SomeReal(1753404800.0)) == IJSafeInt(1753404800)
{
  assert (1753404800.0).Floor == 1753404800;
}

lemma WitnessValidityProvenUnfinalized()
  ensures ComputeEarliest("validity_proof", false, NoReal, NoReal, true, SomeReal(1752999400.0), SomeReal(768.0)) == SomeReal(1753000168.0)
  ensures ComputeTier("validity_proof", 1753000000.0, false, NoReal, NoReal, SomeReal(1752999000.0), true, false, false, false) == "proven_unfinalized"
  ensures ReorgOf("validity_proof", "proven_unfinalized") == "low"
  ensures ToIJson(SomeReal(1.5)) == IJNonSafe(1.5)
{
  assert (1.5).Floor == 1;
}

lemma WitnessEmptyDefaults()
  ensures ResolveModel("") == "optimistic_challenge"
  ensures ComputeTier("optimistic_challenge", 0.0, false, NoReal, NoReal, NoReal, false, false, false, false) == "soft"
  ensures |ExpectedRationale("", "optimistic_challenge", 0.0, false, NoReal, NoReal, NoReal, false, false, NoReal, NoReal, false, false, NoReal, "", "", "soft", NoReal, "no_claim")| == 4
{
  reveal ExpectedRationale;
}
