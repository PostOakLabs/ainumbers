// Target: 515-collateral-swap-eligibility-validator
// Dafny 4.11 exact-rational twin of compute(). Self-contained; no include.
// No float types, no assume/axiom.

datatype MaybeStr = NoStr | YesStr(value: seq<char>)

datatype Out = Out(
  eligibility: seq<char>,
  hqla_tier_a: MaybeStr,
  hqla_tier_b: MaybeStr,
  value_a: real,
  value_b: real,
  net_economic_value: real,
  hqla_impact: seq<char>,
  instructed_amount: real,
  flags_code: int
)

function tierNum(t: seq<char>): int
{
  if t == "ust" || t == "gilt" || t == "eu_sovereign" || t == "cash_usd" || t == "cash_eur" then 1
  else if t == "agency_mbs" then 2
  else if t == "ig_corp_bond" || t == "equity" then 3
  else 99
}

function tierName(t: seq<char>): MaybeStr
{
  if t == "ust" || t == "gilt" || t == "eu_sovereign" || t == "cash_usd" || t == "cash_eur" then YesStr("Level1")
  else if t == "agency_mbs" then YesStr("Level2A")
  else if t == "ig_corp_bond" || t == "equity" then YesStr("Level2B")
  else if t == "mmf_fund_share" then YesStr("NON_HQLA")
  else NoStr
}

function stdHaircut(t: seq<char>): real
{
  if t == "agency_mbs" then 15.0
  else if t == "ig_corp_bond" || t == "equity" then 50.0
  else if t == "mmf_fund_share" then 10.0
  else 0.0
}

function impactOf(a: seq<char>, b: seq<char>): seq<char>
{
  if tierNum(a) > tierNum(b) then "UPGRADE"
  else if tierNum(a) < tierNum(b) then "DOWNGRADE"
  else "NEUTRAL"
}

function dirErr(declared: seq<char>, impact: seq<char>): bool
{
  declared != impact && declared == "upgrade" && impact == "DOWNGRADE"
}

function dirWarn(declared: seq<char>, impact: seq<char>): bool
{
  declared != impact && !dirErr(declared, impact)
}

function mmfSwap(a: seq<char>, b: seq<char>): bool
{
  a == "mmf_fund_share" || b == "mmf_fund_share"
}

function sftrBad(cp: seq<char>, reuse: bool, consent: bool, informed: bool): bool
{
  cp == "eu" && reuse && (!consent || !informed)
}

function hardErrs(a: seq<char>, b: seq<char>, declared: seq<char>, impact: seq<char>,
                 cp: seq<char>, reuse: bool, consent: bool, informed: bool,
                 gov: seq<char>): bool
{
  dirErr(declared, impact) || mmfSwap(a, b) || sftrBad(cp, reuse, consent, informed) || gov == "undefined"
}

function warnErrs(a: seq<char>, b: seq<char>, declared: seq<char>, impact: seq<char>): bool
{
  dirWarn(declared, impact) || mmfSwap(a, b)
}

function eligOf(a: seq<char>, b: seq<char>, declared: seq<char>, impact: seq<char>,
                cp: seq<char>, reuse: bool, consent: bool, informed: bool,
                gov: seq<char>): seq<char>
{
  if hardErrs(a, b, declared, impact, cp, reuse, consent, informed, gov) then "SWAP_INELIGIBLE"
  else if warnErrs(a, b, declared, impact) then "SWAP_ELIGIBLE_WITH_CONDITIONS"
  else "SWAP_ELIGIBLE"
}

// Pure helper with the same computation TwinCompute used to inline.
function computeOut(
  asset_a: seq<char>, asset_b: seq<char>,
  notional_a: real, notional_b: real,
  haircut_a: real, haircut_b: real,
  declared_direction: seq<char>, governing_agreement: seq<char>,
  reuse_flag: bool, sftr_consent: bool, provider_informed: bool,
  counterparty_jurisdiction: seq<char>
): Out
{
  var impact := impactOf(asset_a, asset_b);
  var rawA := notional_a * (1.0 - haircut_a / 100.0);
  var rawB := notional_b * (1.0 - haircut_b / 100.0);
  var va := ((rawA * 100.0 + 0.5).Floor as real) / 100.0;
  var vb := ((rawB * 100.0 + 0.5).Floor as real) / 100.0;
  var netv := (((rawB - rawA) * 100.0 + 0.5).Floor as real) / 100.0;
  var mx := if rawA >= rawB then rawA else rawB;
  var instr := ((mx * 100.0 + 0.5).Floor as real) / 100.0;
  var elig := eligOf(asset_a, asset_b, declared_direction, impact, counterparty_jurisdiction, reuse_flag, sftr_consent, provider_informed, governing_agreement);
  var code :=
    (if dirErr(declared_direction, impact) then 1 else if dirWarn(declared_direction, impact) then 2 else 0)
    + (if mmfSwap(asset_a, asset_b) then 4 + 8 else 0)
    + (if counterparty_jurisdiction == "eu" && reuse_flag && !sftr_consent then 16 else 0)
    + (if counterparty_jurisdiction == "eu" && reuse_flag && !provider_informed then 32 else 0)
    + (if (sftr_consent && provider_informed) || !reuse_flag then 64 else 0)
    + (if governing_agreement == "undefined" then 128
       else if governing_agreement == "gmsla" && impact == "UPGRADE" then 256
       else if governing_agreement == "gmra" && impact == "UPGRADE" then 512 else 0)
    + (if elig == "SWAP_INELIGIBLE" then 1024
       else if elig == "SWAP_ELIGIBLE_WITH_CONDITIONS" then 2048 else 4096 + 8192);
  Out(elig, tierName(asset_a), tierName(asset_b), va, vb, netv, impact, instr, code)
}

// Grouped pass-through echo predicate for the two MaybeStr tier fields.
predicate {:opaque} EchoesInput(o: Out, asset_a: seq<char>, asset_b: seq<char>)
{
  o.hqla_tier_a == tierName(asset_a) && o.hqla_tier_b == tierName(asset_b)
}

method TwinCompute(
  asset_a: seq<char>, asset_b: seq<char>,
  notional_a: real, notional_b: real,
  haircut_a: real, haircut_b: real,
  declared_direction: seq<char>, governing_agreement: seq<char>,
  reuse_flag: bool, sftr_consent: bool, provider_informed: bool,
  counterparty_jurisdiction: seq<char>
) returns (o: Out)
  // R1, R2 (grouped echo predicate)
  ensures EchoesInput(o, asset_a, asset_b)
  // R3
  ensures o.value_a == ((notional_a * (1.0 - haircut_a / 100.0) * 100.0 + 0.5).Floor as real) / 100.0
  // R3
  ensures o.value_b == ((notional_b * (1.0 - haircut_b / 100.0) * 100.0 + 0.5).Floor as real) / 100.0
  // R4
  ensures o.net_economic_value == (((notional_b * (1.0 - haircut_b / 100.0) - notional_a * (1.0 - haircut_a / 100.0)) * 100.0 + 0.5).Floor as real) / 100.0
  // R5
  ensures o.hqla_impact == impactOf(asset_a, asset_b)
  // R10
  ensures o.instructed_amount == (( (if notional_a * (1.0 - haircut_a / 100.0) >= notional_b * (1.0 - haircut_b / 100.0) then notional_a * (1.0 - haircut_a / 100.0) else notional_b * (1.0 - haircut_b / 100.0)) * 100.0 + 0.5).Floor as real) / 100.0
  // R9
  ensures o.eligibility == eligOf(asset_a, asset_b, declared_direction, impactOf(asset_a, asset_b), counterparty_jurisdiction, reuse_flag, sftr_consent, provider_informed, governing_agreement)
  // R6, R7, R8, R9
  ensures o.flags_code == (if dirErr(declared_direction, impactOf(asset_a, asset_b)) then 1 else if dirWarn(declared_direction, impactOf(asset_a, asset_b)) then 2 else 0) + (if mmfSwap(asset_a, asset_b) then 4 + 8 else 0) + (if counterparty_jurisdiction == "eu" && reuse_flag && !sftr_consent then 16 else 0) + (if counterparty_jurisdiction == "eu" && reuse_flag && !provider_informed then 32 else 0) + (if (sftr_consent && provider_informed) || !reuse_flag then 64 else 0) + (if governing_agreement == "undefined" then 128 else if governing_agreement == "gmsla" && impactOf(asset_a, asset_b) == "UPGRADE" then 256 else if governing_agreement == "gmra" && impactOf(asset_a, asset_b) == "UPGRADE" then 512 else 0) + (if o.eligibility == "SWAP_INELIGIBLE" then 1024 else if o.eligibility == "SWAP_ELIGIBLE_WITH_CONDITIONS" then 2048 else 4096 + 8192)
{
  reveal EchoesInput();
  o := computeOut(asset_a, asset_b, notional_a, notional_b, haircut_a, haircut_b,
                  declared_direction, governing_agreement, reuse_flag, sftr_consent,
                  provider_informed, counterparty_jurisdiction);
}

// Wrapper whose whole body is the single call to TwinCompute.
method TwinComputeFull(
  asset_a: seq<char>, asset_b: seq<char>,
  notional_a: real, notional_b: real,
  haircut_a: real, haircut_b: real,
  declared_direction: seq<char>, governing_agreement: seq<char>,
  reuse_flag: bool, sftr_consent: bool, provider_informed: bool,
  counterparty_jurisdiction: seq<char>
) returns (o: Out)
{
  o := TwinCompute(asset_a, asset_b, notional_a, notional_b, haircut_a, haircut_b,
                   declared_direction, governing_agreement, reuse_flag, sftr_consent,
                   provider_informed, counterparty_jurisdiction);
}

// Contract consumer: every top-level postcondition is asserted on arbitrary inputs.
method AssertSpec(
  asset_a: seq<char>, asset_b: seq<char>,
  notional_a: real, notional_b: real,
  haircut_a: real, haircut_b: real,
  declared_direction: seq<char>, governing_agreement: seq<char>,
  reuse_flag: bool, sftr_consent: bool, provider_informed: bool,
  counterparty_jurisdiction: seq<char>
)
{
  var o := TwinCompute(asset_a, asset_b, notional_a, notional_b, haircut_a, haircut_b,
                       declared_direction, governing_agreement, reuse_flag, sftr_consent,
                       provider_informed, counterparty_jurisdiction);
  assert EchoesInput(o, asset_a, asset_b);
  reveal EchoesInput();
  assert o.hqla_tier_a == tierName(asset_a);
  assert o.hqla_tier_b == tierName(asset_b);
  assert o.value_a == ((notional_a * (1.0 - haircut_a / 100.0) * 100.0 + 0.5).Floor as real) / 100.0;
  assert o.value_b == ((notional_b * (1.0 - haircut_b / 100.0) * 100.0 + 0.5).Floor as real) / 100.0;
  assert o.net_economic_value == (((notional_b * (1.0 - haircut_b / 100.0) - notional_a * (1.0 - haircut_a / 100.0)) * 100.0 + 0.5).Floor as real) / 100.0;
  assert o.hqla_impact == impactOf(asset_a, asset_b);
  assert o.instructed_amount == (( (if notional_a * (1.0 - haircut_a / 100.0) >= notional_b * (1.0 - haircut_b / 100.0) then notional_a * (1.0 - haircut_a / 100.0) else notional_b * (1.0 - haircut_b / 100.0)) * 100.0 + 0.5).Floor as real) / 100.0;
  assert o.eligibility == eligOf(asset_a, asset_b, declared_direction, impactOf(asset_a, asset_b), counterparty_jurisdiction, reuse_flag, sftr_consent, provider_informed, governing_agreement);
  assert o.flags_code == (if dirErr(declared_direction, impactOf(asset_a, asset_b)) then 1 else if dirWarn(declared_direction, impactOf(asset_a, asset_b)) then 2 else 0) + (if mmfSwap(asset_a, asset_b) then 4 + 8 else 0) + (if counterparty_jurisdiction == "eu" && reuse_flag && !sftr_consent then 16 else 0) + (if counterparty_jurisdiction == "eu" && reuse_flag && !provider_informed then 32 else 0) + (if (sftr_consent && provider_informed) || !reuse_flag then 64 else 0) + (if governing_agreement == "undefined" then 128 else if governing_agreement == "gmsla" && impactOf(asset_a, asset_b) == "UPGRADE" then 256 else if governing_agreement == "gmra" && impactOf(asset_a, asset_b) == "UPGRADE" then 512 else 0) + (if o.eligibility == "SWAP_INELIGIBLE" then 1024 else if o.eligibility == "SWAP_ELIGIBLE_WITH_CONDITIONS" then 2048 else 4096 + 8192);
}

// R7/R8/R9 - concrete branch witnesses.
method SwapBranches() returns (mmf: int, sftr: int, gov: int, clean: int,
                               mmfE: seq<char>, sftrE: seq<char>, cleanE: seq<char>)
  ensures mmf == 4 + 8 + 64 + 1024
  ensures sftr == 16 + 1024
  ensures gov == 128 + 64 + 1024
  ensures clean == 64 + 4096 + 8192
  ensures mmfE == "SWAP_INELIGIBLE"
  ensures sftrE == "SWAP_INELIGIBLE"
  ensures cleanE == "SWAP_ELIGIBLE"
{
  var a := TwinCompute("mmf_fund_share", "ust", 100.0, 100.0, 10.0, 0.0, "UPGRADE", "other", false, false, false, "us");
  var b := TwinCompute("ust", "gilt", 100.0, 100.0, 0.0, 0.0, "NEUTRAL", "other", true, false, true, "eu");
  var c := TwinCompute("ust", "gilt", 100.0, 100.0, 0.0, 0.0, "NEUTRAL", "undefined", false, false, false, "us");
  var d := TwinCompute("ust", "gilt", 100.0, 100.0, 0.0, 0.0, "NEUTRAL", "other", false, false, false, "us");
  mmf := a.flags_code; sftr := b.flags_code; gov := c.flags_code; clean := d.flags_code;
  mmfE := a.eligibility; sftrE := b.eligibility; cleanE := d.eligibility;
}

// Contract consumer: every top-level postcondition is asserted on arbitrary inputs.
method TwinPostconditionConsumer(
  asset_a: seq<char>, asset_b: seq<char>,
  notional_a: real, notional_b: real,
  haircut_a: real, haircut_b: real,
  declared_direction: seq<char>, governing_agreement: seq<char>,
  reuse_flag: bool, sftr_consent: bool, provider_informed: bool,
  counterparty_jurisdiction: seq<char>
)
{
  var o := TwinCompute(asset_a, asset_b, notional_a, notional_b, haircut_a, haircut_b,
                       declared_direction, governing_agreement, reuse_flag, sftr_consent,
                       provider_informed, counterparty_jurisdiction);
  reveal EchoesInput();
  assert o.hqla_tier_a == tierName(asset_a);
  assert o.hqla_tier_b == tierName(asset_b);
  assert o.value_a == ((notional_a * (1.0 - haircut_a / 100.0) * 100.0 + 0.5).Floor as real) / 100.0;
  assert o.value_b == ((notional_b * (1.0 - haircut_b / 100.0) * 100.0 + 0.5).Floor as real) / 100.0;
  assert o.net_economic_value == (((notional_b * (1.0 - haircut_b / 100.0) - notional_a * (1.0 - haircut_a / 100.0)) * 100.0 + 0.5).Floor as real) / 100.0;
  assert o.hqla_impact == impactOf(asset_a, asset_b);
  assert o.instructed_amount == (( (if notional_a * (1.0 - haircut_a / 100.0) >= notional_b * (1.0 - haircut_b / 100.0) then notional_a * (1.0 - haircut_a / 100.0) else notional_b * (1.0 - haircut_b / 100.0)) * 100.0 + 0.5).Floor as real) / 100.0;
  assert o.eligibility == eligOf(asset_a, asset_b, declared_direction, impactOf(asset_a, asset_b), counterparty_jurisdiction, reuse_flag, sftr_consent, provider_informed, governing_agreement);
  assert o.flags_code ==
    (if dirErr(declared_direction, impactOf(asset_a, asset_b)) then 1 else if dirWarn(declared_direction, impactOf(asset_a, asset_b)) then 2 else 0)
    + (if mmfSwap(asset_a, asset_b) then 4 + 8 else 0)
    + (if counterparty_jurisdiction == "eu" && reuse_flag && !sftr_consent then 16 else 0)
    + (if counterparty_jurisdiction == "eu" && reuse_flag && !provider_informed then 32 else 0)
    + (if (sftr_consent && provider_informed) || !reuse_flag then 64 else 0)
    + (if governing_agreement == "undefined" then 128
       else if governing_agreement == "gmsla" && impactOf(asset_a, asset_b) == "UPGRADE" then 256
       else if governing_agreement == "gmra" && impactOf(asset_a, asset_b) == "UPGRADE" then 512 else 0)
    + (if o.eligibility == "SWAP_INELIGIBLE" then 1024
       else if o.eligibility == "SWAP_ELIGIBLE_WITH_CONDITIONS" then 2048 else 4096 + 8192);
}

method ConcreteConsumer()
{
  var a := TwinCompute("agency_mbs", "ust", 100.0, 100.0, 15.0, 0.0, "UPGRADE", "gmsla", false, false, false, "us");
  assert a.hqla_impact == "UPGRADE";
  assert a.value_a == 85.0 && a.value_b == 100.0;
  assert a.eligibility == "SWAP_ELIGIBLE" && a.flags_code == 64 + 256 + 4096 + 8192;
  var b := TwinCompute("ust", "agency_mbs", 100.0, 100.0, 0.0, 15.0, "upgrade", "other", false, false, false, "us");
  assert b.hqla_impact == "DOWNGRADE" && b.eligibility == "SWAP_INELIGIBLE";
  var c := TwinCompute("ust", "gilt", 100.0, 100.0, 0.0, 0.0, "NEUTRAL", "other", false, false, false, "us");
  assert c.net_economic_value == 0.0 && c.instructed_amount == 100.0;
  var m, s, gv, cl, me, se, ce := SwapBranches();
  assert m == 4 + 8 + 64 + 1024;
  assert s == 16 + 1024;
  assert gv == 128 + 64 + 1024;
  assert cl == 64 + 4096 + 8192;
  assert me == "SWAP_INELIGIBLE" && se == "SWAP_INELIGIBLE" && ce == "SWAP_ELIGIBLE";
}

// Additive raw-input layer. Everything above this line is unchanged.

// The kernel reads haircut_a and haircut_b as optional numbers and resolves them
// with ?? from HQLA_TIERS. NoHC is undefined or null, YesHC(0.0) is a real zero.
datatype MaybeHC = NoHC | YesHC(value: real)

// The model's stdHaircut already carries the kernel's multiplication by 100.
// An absent optional haircut resolves through the table, including the 0 default
// for an unknown asset; a supplied value is the identity and zero stays zero.
function effHC(asset: seq<char>, raw: MaybeHC): real
{
  if raw.NoHC? then stdHaircut(asset) else raw.value
}

function roundCents(x: real): real
{
  ((x * 100.0 + 0.5).Floor as real) / 100.0
}

function grossA(asset: seq<char>, n: real, h: MaybeHC): real
{
  n * (1.0 - effHC(asset, h) / 100.0)
}

function grossB(asset: seq<char>, n: real, h: MaybeHC): real
{
  n * (1.0 - effHC(asset, h) / 100.0)
}

// The instructed amount is the max of the two unresolved gross values, with
// the >= tie going to asset_a exactly as Math.max does for equal numbers.
function maxGross(asset_a: seq<char>, n_a: real, h_a: MaybeHC,
                  asset_b: seq<char>, n_b: real, h_b: MaybeHC): real
{
  if grossA(asset_a, n_a, h_a) >= grossB(asset_b, n_b, h_b) then grossA(asset_a, n_a, h_a)
  else grossB(asset_b, n_b, h_b)
}

lemma EffHCHaircutFacts()
  ensures effHC("agency_mbs", NoHC) == 15.0
  ensures effHC("agency_mbs", YesHC(0.0)) == 0.0
  ensures effHC("ig_corp_bond", NoHC) == 50.0
  ensures effHC("equity", NoHC) == 50.0
  ensures effHC("mmf_fund_share", NoHC) == 10.0
  ensures effHC("ust", NoHC) == 0.0
  ensures effHC("unknown_asset", NoHC) == 0.0
{
}

lemma RoundGrossBridge(asset_a: seq<char>, n_a: real, h_a: MaybeHC,
                       asset_b: seq<char>, n_b: real, h_b: MaybeHC)
  ensures roundCents(grossA(asset_a, n_a, h_a)) == ((n_a * (1.0 - effHC(asset_a, h_a) / 100.0) * 100.0 + 0.5).Floor as real) / 100.0
  ensures roundCents(grossB(asset_b, n_b, h_b)) == ((n_b * (1.0 - effHC(asset_b, h_b) / 100.0) * 100.0 + 0.5).Floor as real) / 100.0
  ensures roundCents(grossB(asset_b, n_b, h_b) - grossA(asset_a, n_a, h_a)) ==
    (((n_b * (1.0 - effHC(asset_b, h_b) / 100.0) - n_a * (1.0 - effHC(asset_a, h_a) / 100.0)) * 100.0 + 0.5).Floor as real) / 100.0
  ensures roundCents(maxGross(asset_a, n_a, h_a, asset_b, n_b, h_b)) ==
    (((if n_a * (1.0 - effHC(asset_a, h_a) / 100.0) >= n_b * (1.0 - effHC(asset_b, h_b) / 100.0)
       then n_a * (1.0 - effHC(asset_a, h_a) / 100.0) else n_b * (1.0 - effHC(asset_b, h_b) / 100.0)) * 100.0 + 0.5).Floor as real) / 100.0
{
}

method TwinComputeRaw(
  asset_a: seq<char>, asset_b: seq<char>,
  notional_a: real, notional_b: real,
  haircut_a: MaybeHC, haircut_b: MaybeHC,
  declared_direction: seq<char>, governing_agreement: seq<char>,
  reuse_flag: bool, sftr_consent: bool, provider_informed: bool,
  counterparty_jurisdiction: seq<char>
) returns (o: Out)
  // SPEC R1
  ensures o.hqla_tier_a == tierName(asset_a)
  // SPEC R2
  ensures o.hqla_tier_b == tierName(asset_b)
  // SPEC R3
  ensures o.value_a == ((notional_a * (1.0 - effHC(asset_a, haircut_a) / 100.0) * 100.0 + 0.5).Floor as real) / 100.0
  // SPEC R4
  ensures o.value_b == ((notional_b * (1.0 - effHC(asset_b, haircut_b) / 100.0) * 100.0 + 0.5).Floor as real) / 100.0
  // SPEC R5
  ensures o.net_economic_value == (((notional_b * (1.0 - effHC(asset_b, haircut_b) / 100.0) - notional_a * (1.0 - effHC(asset_a, haircut_a) / 100.0)) * 100.0 + 0.5).Floor as real) / 100.0
  // SPEC R6
  ensures o.hqla_impact == impactOf(asset_a, asset_b)
  // SPEC R7
  ensures o.instructed_amount == (((if notional_a * (1.0 - effHC(asset_a, haircut_a) / 100.0) >= notional_b * (1.0 - effHC(asset_b, haircut_b) / 100.0) then notional_a * (1.0 - effHC(asset_a, haircut_a) / 100.0) else notional_b * (1.0 - effHC(asset_b, haircut_b) / 100.0)) * 100.0 + 0.5).Floor as real) / 100.0
  // SPEC R8
  ensures o.eligibility == eligOf(asset_a, asset_b, declared_direction, impactOf(asset_a, asset_b), counterparty_jurisdiction, reuse_flag, sftr_consent, provider_informed, governing_agreement)
  // SPEC R9
  ensures o.flags_code ==
    (if dirErr(declared_direction, impactOf(asset_a, asset_b)) then 1 else if dirWarn(declared_direction, impactOf(asset_a, asset_b)) then 2 else 0)
    + (if mmfSwap(asset_a, asset_b) then 4 + 8 else 0)
    + (if counterparty_jurisdiction == "eu" && reuse_flag && !sftr_consent then 16 else 0)
    + (if counterparty_jurisdiction == "eu" && reuse_flag && !provider_informed then 32 else 0)
    + (if (sftr_consent && provider_informed) || !reuse_flag then 64 else 0)
    + (if governing_agreement == "undefined" then 128
       else if governing_agreement == "gmsla" && impactOf(asset_a, asset_b) == "UPGRADE" then 256
       else if governing_agreement == "gmra" && impactOf(asset_a, asset_b) == "UPGRADE" then 512 else 0)
    + (if o.eligibility == "SWAP_INELIGIBLE" then 1024
       else if o.eligibility == "SWAP_ELIGIBLE_WITH_CONDITIONS" then 2048 else 4096 + 8192)
  // SPEC R10
  ensures haircut_a.NoHC? ==> o.value_a == ((notional_a * (1.0 - stdHaircut(asset_a) / 100.0) * 100.0 + 0.5).Floor as real) / 100.0
  // SPEC R11
  ensures haircut_b.NoHC? ==> o.value_b == ((notional_b * (1.0 - stdHaircut(asset_b) / 100.0) * 100.0 + 0.5).Floor as real) / 100.0
{
  reveal EchoesInput();
  var hcA: real := effHC(asset_a, haircut_a);
  var hcB: real := effHC(asset_b, haircut_b);
  o := TwinCompute(asset_a, asset_b, notional_a, notional_b, hcA, hcB,
                   declared_direction, governing_agreement, reuse_flag, sftr_consent,
                   provider_informed, counterparty_jurisdiction);
}

// Contract consumer: every new postcondition is asserted on arbitrary raw inputs.
method RawPostconditionConsumer(
  asset_a: seq<char>, asset_b: seq<char>,
  notional_a: real, notional_b: real,
  haircut_a: MaybeHC, haircut_b: MaybeHC,
  declared_direction: seq<char>, governing_agreement: seq<char>,
  reuse_flag: bool, sftr_consent: bool, provider_informed: bool,
  counterparty_jurisdiction: seq<char>
)
{
  var o := TwinComputeRaw(asset_a, asset_b, notional_a, notional_b, haircut_a, haircut_b,
                          declared_direction, governing_agreement, reuse_flag, sftr_consent,
                          provider_informed, counterparty_jurisdiction);
  assert o.hqla_tier_a == tierName(asset_a);
  assert o.hqla_tier_b == tierName(asset_b);
  assert o.value_a == ((notional_a * (1.0 - effHC(asset_a, haircut_a) / 100.0) * 100.0 + 0.5).Floor as real) / 100.0;
  assert o.value_b == ((notional_b * (1.0 - effHC(asset_b, haircut_b) / 100.0) * 100.0 + 0.5).Floor as real) / 100.0;
  assert o.net_economic_value == (((notional_b * (1.0 - effHC(asset_b, haircut_b) / 100.0) - notional_a * (1.0 - effHC(asset_a, haircut_a) / 100.0)) * 100.0 + 0.5).Floor as real) / 100.0;
  assert o.hqla_impact == impactOf(asset_a, asset_b);
  assert o.instructed_amount == (((if notional_a * (1.0 - effHC(asset_a, haircut_a) / 100.0) >= notional_b * (1.0 - effHC(asset_b, haircut_b) / 100.0) then notional_a * (1.0 - effHC(asset_a, haircut_a) / 100.0) else notional_b * (1.0 - effHC(asset_b, haircut_b) / 100.0)) * 100.0 + 0.5).Floor as real) / 100.0;
  assert o.eligibility == eligOf(asset_a, asset_b, declared_direction, impactOf(asset_a, asset_b), counterparty_jurisdiction, reuse_flag, sftr_consent, provider_informed, governing_agreement);
  assert o.flags_code ==
    (if dirErr(declared_direction, impactOf(asset_a, asset_b)) then 1 else if dirWarn(declared_direction, impactOf(asset_a, asset_b)) then 2 else 0)
    + (if mmfSwap(asset_a, asset_b) then 4 + 8 else 0)
    + (if counterparty_jurisdiction == "eu" && reuse_flag && !sftr_consent then 16 else 0)
    + (if counterparty_jurisdiction == "eu" && reuse_flag && !provider_informed then 32 else 0)
    + (if (sftr_consent && provider_informed) || !reuse_flag then 64 else 0)
    + (if governing_agreement == "undefined" then 128
       else if governing_agreement == "gmsla" && impactOf(asset_a, asset_b) == "UPGRADE" then 256
       else if governing_agreement == "gmra" && impactOf(asset_a, asset_b) == "UPGRADE" then 512 else 0)
    + (if o.eligibility == "SWAP_INELIGIBLE" then 1024
       else if o.eligibility == "SWAP_ELIGIBLE_WITH_CONDITIONS" then 2048 else 4096 + 8192);
  assert haircut_a.NoHC? ==> o.value_a == ((notional_a * (1.0 - stdHaircut(asset_a) / 100.0) * 100.0 + 0.5).Floor as real) / 100.0;
  assert haircut_b.NoHC? ==> o.value_b == ((notional_b * (1.0 - stdHaircut(asset_b) / 100.0) * 100.0 + 0.5).Floor as real) / 100.0;
}

method ConcreteRawConsumer()
{
  // An absent haircut_a resolves through stdHaircut to 15 on agency_mbs.
  var a := TwinComputeRaw("agency_mbs", "ust", 100.0, 100.0, NoHC, YesHC(0.0),
                          "UPGRADE", "gmsla", false, false, false, "us");
  assert effHC("agency_mbs", NoHC) == 15.0;
  assert a.value_a == 85.0 && a.value_b == 100.0;
  assert a.net_economic_value == 15.0 && a.instructed_amount == 100.0;
  assert a.hqla_impact == "UPGRADE" && a.hqla_tier_a == YesStr("Level2A");
  assert a.eligibility == "SWAP_ELIGIBLE" && a.flags_code == 64 + 256 + 4096 + 8192;

  // A supplied zero is not the missing value: 100 instead of 85.
  var b := TwinComputeRaw("agency_mbs", "ust", 100.0, 100.0, YesHC(0.0), NoHC,
                          "UPGRADE", "other", false, false, false, "us");
  assert b.value_a == 100.0 && b.value_b == 100.0;
  assert b.net_economic_value == 0.0 && b.instructed_amount == 100.0;

  // mmf_fund_share gets its 10 percent table haircut when absent.
  var c := TwinComputeRaw("mmf_fund_share", "ust", 100.0, 100.0, NoHC, NoHC,
                          "UPGRADE", "other", false, false, false, "us");
  assert c.value_a == 90.0 && c.hqla_tier_a == YesStr("NON_HQLA");
  assert c.eligibility == "SWAP_INELIGIBLE" && c.flags_code == 4 + 8 + 64 + 1024;

  // Both haircuts supplied, 50 and 0, with a negative net and a warning path.
  var d := TwinComputeRaw("ig_corp_bond", "cash_usd", 200.0, 50.0, YesHC(50.0), YesHC(0.0),
                          "DOWNGRADE", "gmra", false, false, false, "us");
  assert d.value_a == 100.0 && d.value_b == 50.0;
  assert d.net_economic_value == -50.0 && d.instructed_amount == 100.0;
  assert d.hqla_impact == "UPGRADE" && d.eligibility == "SWAP_ELIGIBLE_WITH_CONDITIONS";
  assert d.flags_code == 2 + 64 + 512 + 2048;

  // An unknown asset has no table row, so the missing haircut resolves to zero.
  var e := TwinComputeRaw("unknown_asset", "ust", 100.0, 100.0, NoHC, NoHC,
                          "UPGRADE", "other", false, false, false, "us");
  assert e.hqla_tier_a == NoStr && e.hqla_impact == "UPGRADE";
  assert e.value_a == 100.0 && e.flags_code == 64 + 4096 + 8192;
}
