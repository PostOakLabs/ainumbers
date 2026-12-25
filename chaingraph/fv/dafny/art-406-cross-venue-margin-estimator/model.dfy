// Cross-venue margin estimator model over exact rationals.
// Models compute(pp) output_payload fields including venue normalization,
// isolated margin aggregation, clamped cross-margin offset, capital freed and
// efficiency, financing cost, custody risk framing, and fixed disambiguation text.

datatype StrInput =
  | SStr(s: seq<char>)
  | SFalsy

datatype NumInput =
  | NFinite(v: real)
  | NPosInf
  | NNegInf
  | NNaN
  | NMissing
  | NNull

datatype RawVenue = RawVenue(
  venue: StrInput,
  gross_notional_usd: NumInput,
  isolated_margin_requirement_usd: NumInput
)

datatype Venue = Venue(
  venue: seq<char>,
  gross_notional_usd: real,
  isolated_margin_requirement_usd: real
)

datatype Out = Out(
  leverage_program_name: seq<char>,
  leverage_program_cap_multiple: real,
  leverage_multiple: real,
  custody_model: seq<char>,
  constants_version: seq<char>,
  venue_count: int,
  venue_positions: seq<Venue>,
  sum_isolated_margin_usd: real,
  cross_margin_offset_pct: real,
  cross_venue_margin_requirement_usd: real,
  capital_freed_usd: real,
  capital_efficiency_pct: real,
  financing_notional_usd: real,
  financed_amount_usd: real,
  financing_apr_pct: real,
  financing_horizon_days: real,
  financing_cost_usd: real,
  counterparty_risk_framing: seq<char>,
  disambiguation: seq<char>
)

const FRAMING_MPC: seq<char> := "Assets held in MPC custody, off the trading venues, structured bankruptcy-remote from any single venue’s insolvency -- venue default risk is a trading-counterparty risk, not a custody/asset-loss risk."
const FRAMING_ISO: seq<char> := "Assets held on-exchange, isolated per venue -- a venue default or exchange-level failure exposes the assets posted to that venue directly; no cross-venue custody separation."
const FRAMING_UNK: seq<char> := "Unrecognized custody model -- risk framing not computed."
const DISAMBIGUATION_TEXT: seq<char> := "Cross-venue crypto off-exchange settlement/margin (Copper ClearLoop / FalconX / Ceffu model) for a book spread across trading venues. Distinct from the TradFi treasury-clearing cluster (art-48..51), which addresses the US Treasury cash/repo clearing mandate and CME-FICC Combined Portfolio margining. This receipt attests our computation over the user’s declared positions and venue terms -- it does not verify those positions, and is not a margin call, a settlement instruction, or investment advice."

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
    case SFalsy => ""
  }
}

function SafeNum(x: NumInput, def: real): real
{
  match x {
    case NFinite(v) => v
    case NNull => 0.0
    case _ => def
  }
}

function Round2(v: real): real
{
  ((v * 100.0 + 0.5).Floor as real) / 100.0
}

function Round6(v: real): real
{
  ((v * 1000000.0 + 0.5).Floor as real) / 1000000.0
}

function Clamp01(v: real): real
{
  if v < 0.0 then 0.0 else if v > 1.0 then 1.0 else v
}

function SafeLev(lev: real): real
{
  if lev > 0.0 then lev else 1.0
}

function Framing(cm: seq<char>): seq<char>
{
  if cm == "mpc_off_exchange_bankruptcy_remote" then FRAMING_MPC
  else if cm == "on_exchange_isolated" then FRAMING_ISO
  else FRAMING_UNK
}

function NormVenue(rv: RawVenue): Venue
{
  Venue(SafeStr(rv.venue), SafeNum(rv.gross_notional_usd, 0.0), SafeNum(rv.isolated_margin_requirement_usd, 0.0))
}

function {:opaque} NormVenues(rvs: seq<RawVenue>): seq<Venue>
  decreases |rvs|
{
  if |rvs| == 0 then []
  else NormVenues(rvs[..|rvs| - 1]) + [NormVenue(rvs[|rvs| - 1])]
}

function {:opaque} SeqIsolated(vps: seq<Venue>): real
  decreases |vps|
{
  if |vps| == 0 then 0.0
  else SeqIsolated(vps[..|vps| - 1]) + vps[|vps| - 1].isolated_margin_requirement_usd
}

function {:opaque} SeqGross(vps: seq<Venue>): real
  decreases |vps|
{
  if |vps| == 0 then 0.0
  else SeqGross(vps[..|vps| - 1]) + vps[|vps| - 1].gross_notional_usd
}

method NormalizeAndSumVenues(venue_positions_in: seq<RawVenue>) returns (vps: seq<Venue>, sumIso: real, sumGross: real)
  ensures vps == NormVenues(venue_positions_in)
  ensures sumIso == SeqIsolated(vps)
  ensures sumGross == SeqGross(vps)
{
  vps := [];
  sumIso := 0.0;
  sumGross := 0.0;
  assert vps == NormVenues(venue_positions_in[..0]) by { reveal NormVenues; }
  assert sumIso == SeqIsolated(vps) by { reveal SeqIsolated; }
  assert sumGross == SeqGross(vps) by { reveal SeqGross; }
  var i := 0;
  while i < |venue_positions_in|
    invariant 0 <= i <= |venue_positions_in|
    invariant vps == NormVenues(venue_positions_in[..i])
    invariant sumIso == SeqIsolated(vps)
    invariant sumGross == SeqGross(vps)
  {
    reveal NormVenues, SeqIsolated, SeqGross;
    var nv := NormVenue(venue_positions_in[i]);
    var nextVps := vps + [nv];
    assert venue_positions_in[..i + 1][..i] == venue_positions_in[..i];
    assert venue_positions_in[..i + 1][i] == venue_positions_in[i];
    assert nextVps[..|nextVps| - 1] == vps;
    assert nextVps[|nextVps| - 1] == nv;
    vps := nextVps;
    sumIso := sumIso + nv.isolated_margin_requirement_usd;
    sumGross := sumGross + nv.gross_notional_usd;
    i := i + 1;
  }
  assert venue_positions_in[..|venue_positions_in|] == venue_positions_in;
}

method TwinCompute(
  venue_positions_in: seq<RawVenue>,
  cross_margin_offset_pct_in: NumInput,
  leverage_multiple_in: NumInput,
  leverage_program_cap_multiple_in: NumInput,
  leverage_program_name_in: StrInput,
  financing_apr_pct_in: NumInput,
  financing_horizon_days_in: NumInput,
  custody_model_in: StrInput,
  constants_version_in: StrInput
) returns (o: Out)
  ensures o.leverage_program_name == SafeStr(leverage_program_name_in)
  ensures o.leverage_program_cap_multiple == SafeNum(leverage_program_cap_multiple_in, 0.0)
  ensures o.leverage_multiple == SafeNum(leverage_multiple_in, 1.0)
  ensures o.custody_model == SafeStr(custody_model_in)
  ensures o.constants_version == SafeStr(constants_version_in)
  ensures o.venue_count == |venue_positions_in|
  ensures o.venue_positions == NormVenues(venue_positions_in)
  ensures o.sum_isolated_margin_usd == Round2(SeqIsolated(o.venue_positions))
  ensures o.cross_margin_offset_pct == SafeNum(cross_margin_offset_pct_in, 0.0)
  ensures o.cross_venue_margin_requirement_usd == Round2(SeqIsolated(o.venue_positions) * (1.0 - Clamp01(o.cross_margin_offset_pct)))
  ensures o.capital_freed_usd == Round2(SeqIsolated(o.venue_positions) - SeqIsolated(o.venue_positions) * (1.0 - Clamp01(o.cross_margin_offset_pct)))
  ensures o.capital_efficiency_pct == (if SeqIsolated(o.venue_positions) > 0.0 then Round6((SeqIsolated(o.venue_positions) - SeqIsolated(o.venue_positions) * (1.0 - Clamp01(o.cross_margin_offset_pct))) / SeqIsolated(o.venue_positions)) else 0.0)
  ensures o.financing_notional_usd == Round2(SeqGross(o.venue_positions))
  ensures o.financed_amount_usd == Round2(SeqGross(o.venue_positions) * (1.0 - 1.0 / SafeLev(o.leverage_multiple)))
  ensures o.financing_apr_pct == SafeNum(financing_apr_pct_in, 0.0)
  ensures o.financing_horizon_days == SafeNum(financing_horizon_days_in, 0.0)
  ensures o.financing_cost_usd == Round2(SeqGross(o.venue_positions) * (1.0 - 1.0 / SafeLev(o.leverage_multiple)) * (o.financing_apr_pct / 100.0) * (o.financing_horizon_days / 365.0))
  ensures o.counterparty_risk_framing == Framing(o.custody_model)
  ensures o.disambiguation == DISAMBIGUATION_TEXT
{
  var progName := SafeStr(leverage_program_name_in);
  var capMult := SafeNum(leverage_program_cap_multiple_in, 0.0);
  var levMult := SafeNum(leverage_multiple_in, 1.0);
  var custody := SafeStr(custody_model_in);
  var constVer := SafeStr(constants_version_in);
  var offsetPct := SafeNum(cross_margin_offset_pct_in, 0.0);
  var aprPct := SafeNum(financing_apr_pct_in, 0.0);
  var horizonDays := SafeNum(financing_horizon_days_in, 0.0);

  var vps, sumIso, sumGross := NormalizeAndSumVenues(venue_positions_in);

  var clamped := if offsetPct < 0.0 then 0.0 else if offsetPct > 1.0 then 1.0 else offsetPct;
  assert clamped == Clamp01(offsetPct);
  var crossReq := sumIso * (1.0 - clamped);
  var capFreed := sumIso - crossReq;
  var capEff := if sumIso > 0.0 then Round6(capFreed / sumIso) else 0.0;

  var safeLev := if levMult > 0.0 then levMult else 1.0;
  assert safeLev == SafeLev(levMult);
  var finAmt := sumGross * (1.0 - 1.0 / safeLev);
  var finCost := finAmt * (aprPct / 100.0) * (horizonDays / 365.0);

  o := Out(
    progName,
    capMult,
    levMult,
    custody,
    constVer,
    |venue_positions_in|,
    vps,
    Round2(sumIso),
    offsetPct,
    Round2(crossReq),
    Round2(capFreed),
    capEff,
    Round2(sumGross),
    Round2(finAmt),
    aprPct,
    horizonDays,
    Round2(finCost),
    Framing(custody),
    DISAMBIGUATION_TEXT
  );
  assert o.venue_positions == vps;
  assert o.cross_margin_offset_pct == offsetPct;
  assert o.leverage_multiple == levMult;
  assert o.financing_apr_pct == aprPct;
  assert o.financing_horizon_days == horizonDays;
  assert crossReq == SeqIsolated(o.venue_positions) * (1.0 - Clamp01(o.cross_margin_offset_pct));
  assert capFreed == SeqIsolated(o.venue_positions) - SeqIsolated(o.venue_positions) * (1.0 - Clamp01(o.cross_margin_offset_pct));
  if sumIso > 0.0 {
    assert capFreed / sumIso == (SeqIsolated(o.venue_positions) - SeqIsolated(o.venue_positions) * (1.0 - Clamp01(o.cross_margin_offset_pct))) / SeqIsolated(o.venue_positions);
  }
  assert finAmt == SeqGross(o.venue_positions) * (1.0 - 1.0 / SafeLev(o.leverage_multiple));
  assert finCost == SeqGross(o.venue_positions) * (1.0 - 1.0 / SafeLev(o.leverage_multiple)) * (o.financing_apr_pct / 100.0) * (o.financing_horizon_days / 365.0);
}

method TwinComputeFull(
  venue_positions_in: seq<RawVenue>,
  cross_margin_offset_pct_in: NumInput,
  leverage_multiple_in: NumInput,
  leverage_program_cap_multiple_in: NumInput,
  leverage_program_name_in: StrInput,
  financing_apr_pct_in: NumInput,
  financing_horizon_days_in: NumInput,
  custody_model_in: StrInput,
  constants_version_in: StrInput
) returns (o: Out)
{
  o := TwinCompute(
    venue_positions_in, cross_margin_offset_pct_in, leverage_multiple_in,
    leverage_program_cap_multiple_in, leverage_program_name_in,
    financing_apr_pct_in, financing_horizon_days_in, custody_model_in,
    constants_version_in
  );
}

method AssertSpec(
  venue_positions_in: seq<RawVenue>,
  cross_margin_offset_pct_in: NumInput,
  leverage_multiple_in: NumInput,
  leverage_program_cap_multiple_in: NumInput,
  leverage_program_name_in: StrInput,
  financing_apr_pct_in: NumInput,
  financing_horizon_days_in: NumInput,
  custody_model_in: StrInput,
  constants_version_in: StrInput
)
{
  var o := TwinCompute(
    venue_positions_in, cross_margin_offset_pct_in, leverage_multiple_in,
    leverage_program_cap_multiple_in, leverage_program_name_in,
    financing_apr_pct_in, financing_horizon_days_in, custody_model_in,
    constants_version_in
  );
  assert o.leverage_program_name == SafeStr(leverage_program_name_in);
  assert o.leverage_program_cap_multiple == SafeNum(leverage_program_cap_multiple_in, 0.0);
  assert o.leverage_multiple == SafeNum(leverage_multiple_in, 1.0);
  assert o.custody_model == SafeStr(custody_model_in);
  assert o.constants_version == SafeStr(constants_version_in);
  assert o.venue_count == |venue_positions_in|;
  assert o.venue_positions == NormVenues(venue_positions_in);
  assert o.sum_isolated_margin_usd == Round2(SeqIsolated(o.venue_positions));
  assert o.cross_margin_offset_pct == SafeNum(cross_margin_offset_pct_in, 0.0);
  assert o.cross_venue_margin_requirement_usd == Round2(SeqIsolated(o.venue_positions) * (1.0 - Clamp01(o.cross_margin_offset_pct)));
  assert o.capital_freed_usd == Round2(SeqIsolated(o.venue_positions) - SeqIsolated(o.venue_positions) * (1.0 - Clamp01(o.cross_margin_offset_pct)));
  assert o.capital_efficiency_pct == (if SeqIsolated(o.venue_positions) > 0.0 then Round6((SeqIsolated(o.venue_positions) - SeqIsolated(o.venue_positions) * (1.0 - Clamp01(o.cross_margin_offset_pct))) / SeqIsolated(o.venue_positions)) else 0.0);
  assert o.financing_notional_usd == Round2(SeqGross(o.venue_positions));
  assert o.financed_amount_usd == Round2(SeqGross(o.venue_positions) * (1.0 - 1.0 / SafeLev(o.leverage_multiple)));
  assert o.financing_apr_pct == SafeNum(financing_apr_pct_in, 0.0);
  assert o.financing_horizon_days == SafeNum(financing_horizon_days_in, 0.0);
  assert o.financing_cost_usd == Round2(SeqGross(o.venue_positions) * (1.0 - 1.0 / SafeLev(o.leverage_multiple)) * (o.financing_apr_pct / 100.0) * (o.financing_horizon_days / 365.0));
  assert o.counterparty_risk_framing == Framing(o.custody_model);
  assert o.disambiguation == DISAMBIGUATION_TEXT;
}

lemma WitnessSingleVenue()
  ensures Round2(20000.0 * (1.0 - 0.3)) == 14000.0
  ensures Round2(100000.0 * (1.0 - 1.0 / 2.0)) == 50000.0
  ensures Round2(50000.0 * (5.0 / 100.0) * (7.0 / 365.0)) == 47.95
  ensures Framing("mpc_off_exchange_bankruptcy_remote") == FRAMING_MPC
{
  assert 50000.0 * (5.0 / 100.0) * (7.0 / 365.0) * 100.0 + 0.5 == 1750000.0 / 365.0 + 0.5;
  assert (1750000.0 / 365.0 + 0.5).Floor == 4795;
}

lemma WitnessUnknownCustodyAndDefaults()
  ensures SafeNum(NMissing, 1.0) == 1.0
  ensures SafeNum(NNull, 1.0) == 0.0
  ensures SafeLev(0.0) == 1.0
  ensures Clamp01(1.5) == 1.0
  ensures Framing("other") == FRAMING_UNK
{
}
