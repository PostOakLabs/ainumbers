// Model of the private-input capital-adequacy verdict in both of its modes.
//
// Private figures supplied: the input carries the private eligible capital and
// risk-weighted assets (with a salt). The capital ratio is computed as a
// percentage of risk-weighted assets, compared with the pinned regulatory
// minimum, and the capital tier is picked; the three fixed disclosure texts
// are part of the payload. The salt must be a hex string of at least 64
// characters, otherwise the call refuses.
//
// No private figures supplied: the input is the policy parameters only. The
// verdict is not recomputable there, so above_minimum and tier are null, the
// minimum percentage is the input's regulatory_minimum_pct unless that value
// is missing or null (then 10.5), and a fixed note takes the place of the
// verdict texts.
//
// Numeric inputs cross as a tagged slot: not a number, positive or negative
// infinity, or an exact rational taken from the decimal text of the value.
// A non-finite value counts as zero for capital and risk-weighted assets,
// and falls back to the default minimum for the minimum percentage, as the
// finite guards do. A finite value larger in size than 9007199254740991
// returns Outside. Exact arithmetic is used throughout. compliance_flags
// lives outside output_payload and is not modelled here.

datatype J =
  | JNull
  | JBool(b: bool)
  | JNum(r: real)
  | JNaN
  | JPosInf
  | JNegInf
  | JStr(s: seq<int>)
  | JArr(a: seq<J>)
  | JObj(o: seq<(seq<int>, J)>)

datatype JSlot = Missing | Present(v: J)

datatype NumIn =
  | NNaN
  | NPosInf
  | NNegInf
  | NFin(r: real)

datatype Out = Out(
  above_minimum: bool,
  tier: string,
  min_pct_used: real,
  regulatory_basis: string,
  pii_note: string,
  not_legal_advice: string
)

datatype Pub = Pub(
  pub_min: J,
  pub_note: string
)

datatype Result = Outside | Done(o: Out) | Public(p: Pub) | Refused(code: string)

function OutsideNum(v: NumIn): bool
{
  match v
  case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0
  case _ => false
}

function CapOf(ciIsObj: bool, v: NumIn): real
{
  if ciIsObj then (match v case NFin(r) => r case _ => 0.0) else 0.0
}

function RwaOf(ciIsObj: bool, v: NumIn): real
{
  if ciIsObj then (match v case NFin(r) => r case _ => 0.0) else 0.0
}

function MinOf(v: NumIn): real
{
  match v case NFin(r) => r case _ => 10.5
}

function RatioOf(capital: real, rwa: real): real
{
  if rwa > 0.0 then (capital / rwa) * 100.0 else 0.0
}

function TierOf(ratio: real, minPct: real): string
{
  if ratio >= minPct then (if ratio >= minPct + 2.5 then "well_capitalized" else "adequately_capitalized") else "below_minimum"
}

predicate HexChar(c: int)
{
  (48 <= c <= 57) || (65 <= c <= 70) || (97 <= c <= 102)
}

predicate SaltOk(v: JSlot)
{
  match v
  case Missing => false
  case Present(x) => x.JStr? && |x.s| >= 64 && (forall i :: 0 <= i < |x.s| ==> HexChar(x.s[i]))
}

function PubMinOf(s: JSlot): J
{
  match s
  case Missing => JNum(10.5)
  case Present(v) => if v.JNull? then JNum(10.5) else v
}

method TwinCompute(priv: bool, ciIsObj: bool, capitalIn: NumIn, rwaIn: NumIn, minIn: NumIn, salt: JSlot, ppMin: JSlot) returns (res: Result)
  ensures res.Outside? <==> (priv && (match salt case Missing => false case Present(v) => v.JStr? && |v.s| >= 64 && (forall i :: 0 <= i < |v.s| ==> HexChar(v.s[i]))) && ((match capitalIn case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => false) || (match rwaIn case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => false) || (match minIn case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => false)))
  ensures res.Refused? <==> (priv && !(match salt case Missing => false case Present(v) => v.JStr? && |v.s| >= 64 && (forall i :: 0 <= i < |v.s| ==> HexChar(v.s[i]))))
  ensures res.Refused? ==> res.code == "salt must be a hex string of at least 256 bits (64 hex chars)"
  ensures res.Public? <==> !priv
  ensures res.Done? ==> res.o.above_minimum == ((if (if ciIsObj then (match rwaIn case NFin(r) => r case _ => 0.0) else 0.0) > 0.0 then ((if ciIsObj then (match capitalIn case NFin(r) => r case _ => 0.0) else 0.0) / (if ciIsObj then (match rwaIn case NFin(r) => r case _ => 0.0) else 0.0)) * 100.0 else 0.0) >= (match minIn case NFin(r) => r case _ => 10.5))
  ensures res.Done? ==> res.o.tier == (if (if (if ciIsObj then (match rwaIn case NFin(r) => r case _ => 0.0) else 0.0) > 0.0 then ((if ciIsObj then (match capitalIn case NFin(r) => r case _ => 0.0) else 0.0) / (if ciIsObj then (match rwaIn case NFin(r) => r case _ => 0.0) else 0.0)) * 100.0 else 0.0) >= (match minIn case NFin(r) => r case _ => 10.5) then (if (if (if ciIsObj then (match rwaIn case NFin(r) => r case _ => 0.0) else 0.0) > 0.0 then ((if ciIsObj then (match capitalIn case NFin(r) => r case _ => 0.0) else 0.0) / (if ciIsObj then (match rwaIn case NFin(r) => r case _ => 0.0) else 0.0)) * 100.0 else 0.0) >= (match minIn case NFin(r) => r case _ => 10.5) + 2.5 then "well_capitalized" else "adequately_capitalized") else "below_minimum")
  ensures res.Done? ==> res.o.min_pct_used == (match minIn case NFin(r) => r case _ => 10.5)
  ensures res.Done? ==> res.o.regulatory_basis == "Basel III/3.1 CET1 minimum incl. capital conservation buffer (BCBS d424); Solvency II SCR coverage minimum 100% (Delegated Regulation (EU) 2015/35). Verdict proves the committed capital and RWA figures clear the pinned regulatory minimum — the underlying figures are never disclosed (OCG Standard §25 ocg-private-input@1)."
  ensures res.Done? ==> res.o.pii_note == "ZERO PII disclosed: eligible capital and risk-weighted assets are a private witness, never present in policy_parameters or output_payload. Only the above/below-minimum verdict is public."
  ensures res.Done? ==> res.o.not_legal_advice == "Not legal or regulatory advice. Capital adequacy determinations require review by a qualified capital/treasury officer and the applicable prudential regulator."
  ensures res.Public? ==> res.p.pub_min == (match ppMin case Missing => JNum(10.5) case Present(v) => if v.JNull? then JNum(10.5) else v)
  ensures res.Public? ==> res.p.pub_note == "Private-input node: verdict is not recomputable from policy_parameters alone (SPEC.md §18.3). Call buildArtifact with the private witness, or verify the existing artifact via validate_private_inputs."
{
  if !priv {
    res := Public(Pub(PubMinOf(ppMin), "Private-input node: verdict is not recomputable from policy_parameters alone (SPEC.md §18.3). Call buildArtifact with the private witness, or verify the existing artifact via validate_private_inputs."));
  } else if !SaltOk(salt) {
    res := Refused("salt must be a hex string of at least 256 bits (64 hex chars)");
  } else if OutsideNum(capitalIn) || OutsideNum(rwaIn) || OutsideNum(minIn) {
    res := Outside;
  } else {
    var capital := CapOf(ciIsObj, capitalIn);
    var rwa := RwaOf(ciIsObj, rwaIn);
    var minPct := MinOf(minIn);
    var ratio := RatioOf(capital, rwa);
    var tier := TierOf(ratio, minPct);
    res := Done(Out(ratio >= minPct, tier, minPct, "Basel III/3.1 CET1 minimum incl. capital conservation buffer (BCBS d424); Solvency II SCR coverage minimum 100% (Delegated Regulation (EU) 2015/35). Verdict proves the committed capital and RWA figures clear the pinned regulatory minimum — the underlying figures are never disclosed (OCG Standard §25 ocg-private-input@1).", "ZERO PII disclosed: eligible capital and risk-weighted assets are a private witness, never present in policy_parameters or output_payload. Only the above/below-minimum verdict is public.", "Not legal or regulatory advice. Capital adequacy determinations require review by a qualified capital/treasury officer and the applicable prudential regulator."));
  }
}

method TwinComputeFull(priv: bool, ciIsObj: bool, capitalIn: NumIn, rwaIn: NumIn, minIn: NumIn, salt: JSlot, ppMin: JSlot) returns (res: Result)
{
  res := TwinCompute(priv, ciIsObj, capitalIn, rwaIn, minIn, salt, ppMin);
}

method AssertSpec(priv: bool, ciIsObj: bool, capitalIn: NumIn, rwaIn: NumIn, minIn: NumIn, salt: JSlot, ppMin: JSlot)
{
  hide *;
  var res := TwinCompute(priv, ciIsObj, capitalIn, rwaIn, minIn, salt, ppMin);
  assert res.Outside? <==> (priv && (match salt case Missing => false case Present(v) => v.JStr? && |v.s| >= 64 && (forall i :: 0 <= i < |v.s| ==> HexChar(v.s[i]))) && ((match capitalIn case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => false) || (match rwaIn case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => false) || (match minIn case NFin(r) => r > 9007199254740991.0 || r < -9007199254740991.0 case _ => false)));
  assert res.Refused? <==> (priv && !(match salt case Missing => false case Present(v) => v.JStr? && |v.s| >= 64 && (forall i :: 0 <= i < |v.s| ==> HexChar(v.s[i]))));
  assert res.Refused? ==> res.code == "salt must be a hex string of at least 256 bits (64 hex chars)";
  assert res.Public? <==> !priv;
  assert res.Done? ==> res.o.above_minimum == ((if (if ciIsObj then (match rwaIn case NFin(r) => r case _ => 0.0) else 0.0) > 0.0 then ((if ciIsObj then (match capitalIn case NFin(r) => r case _ => 0.0) else 0.0) / (if ciIsObj then (match rwaIn case NFin(r) => r case _ => 0.0) else 0.0)) * 100.0 else 0.0) >= (match minIn case NFin(r) => r case _ => 10.5));
  assert res.Done? ==> res.o.tier == (if (if (if ciIsObj then (match rwaIn case NFin(r) => r case _ => 0.0) else 0.0) > 0.0 then ((if ciIsObj then (match capitalIn case NFin(r) => r case _ => 0.0) else 0.0) / (if ciIsObj then (match rwaIn case NFin(r) => r case _ => 0.0) else 0.0)) * 100.0 else 0.0) >= (match minIn case NFin(r) => r case _ => 10.5) then (if (if (if ciIsObj then (match rwaIn case NFin(r) => r case _ => 0.0) else 0.0) > 0.0 then ((if ciIsObj then (match capitalIn case NFin(r) => r case _ => 0.0) else 0.0) / (if ciIsObj then (match rwaIn case NFin(r) => r case _ => 0.0) else 0.0)) * 100.0 else 0.0) >= (match minIn case NFin(r) => r case _ => 10.5) + 2.5 then "well_capitalized" else "adequately_capitalized") else "below_minimum");
  assert res.Done? ==> res.o.min_pct_used == (match minIn case NFin(r) => r case _ => 10.5);
  assert res.Done? ==> res.o.regulatory_basis == "Basel III/3.1 CET1 minimum incl. capital conservation buffer (BCBS d424); Solvency II SCR coverage minimum 100% (Delegated Regulation (EU) 2015/35). Verdict proves the committed capital and RWA figures clear the pinned regulatory minimum — the underlying figures are never disclosed (OCG Standard §25 ocg-private-input@1).";
  assert res.Done? ==> res.o.pii_note == "ZERO PII disclosed: eligible capital and risk-weighted assets are a private witness, never present in policy_parameters or output_payload. Only the above/below-minimum verdict is public.";
  assert res.Done? ==> res.o.not_legal_advice == "Not legal or regulatory advice. Capital adequacy determinations require review by a qualified capital/treasury officer and the applicable prudential regulator.";
  assert res.Public? ==> res.p.pub_min == (match ppMin case Missing => JNum(10.5) case Present(v) => if v.JNull? then JNum(10.5) else v);
  assert res.Public? ==> res.p.pub_note == "Private-input node: verdict is not recomputable from policy_parameters alone (SPEC.md §18.3). Call buildArtifact with the private witness, or verify the existing artifact via validate_private_inputs.";
}

lemma WitnessAboveMinimum()
  ensures (if 100000000000.0 > 0.0 then (16000000000.0 / 100000000000.0) * 100.0 else 0.0) == 16.0
  ensures ((if 100000000000.0 > 0.0 then (16000000000.0 / 100000000000.0) * 100.0 else 0.0) >= 10.5) && ((if 100000000000.0 > 0.0 then (16000000000.0 / 100000000000.0) * 100.0 else 0.0) >= 10.5 + 2.5)
{
}

lemma WitnessBelowMinimum()
  ensures (if 100000000000.0 > 0.0 then (6000000000.0 / 100000000000.0) * 100.0 else 0.0) == 6.0
  ensures !((if 100000000000.0 > 0.0 then (6000000000.0 / 100000000000.0) * 100.0 else 0.0) >= 10.5)
{
}

lemma WitnessBoundary()
  ensures (if 100.0 > 0.0 then (10.5 / 100.0) * 100.0 else 0.0) == 10.5
  ensures (if 100.0 > 0.0 then (13.0 / 100.0) * 100.0 else 0.0) == 13.0
  ensures (10.5 + 2.5) == 13.0
{
}

lemma WitnessNoPrivateFigures()
  ensures PubMinOf(Missing) == JNum(10.5)
  ensures PubMinOf(Present(JNull)) == JNum(10.5)
  ensures PubMinOf(Present(JNum(12.0))) == JNum(12.0)
{
}

lemma WitnessSalt()
  ensures SaltOk(Present(JStr(seq(64, _ => 49))))
  ensures !SaltOk(Present(JStr(seq(63, _ => 49))))
  ensures !SaltOk(Missing)
  ensures !SaltOk(Present(JStr(seq(64, _ => 103))))
{
  var g := seq(64, _ => 103);
  assert |g| == 64 && g[0] == 103 && !HexChar(103);
}
