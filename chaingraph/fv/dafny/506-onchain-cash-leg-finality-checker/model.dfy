// Target: 506-onchain-cash-leg-finality-checker
// Row: DAFNY-HY4-PASTE-590 (Hy4 new-kernel batch, 2026-12-11)
//
// Model of compute(pp)'s output_payload over exact values: strings are
// seq<char>, money is exact real, counters/flags are bool, the class list is
// seq<seq<char>>. NO float types anywhere.
//
// SCOPE. TwinComputeFull takes the raw 26 policy_parameters of compute(pp) as
// tagged slots (isX, value) and performs every lookup, eligibility test, sum
// and decision itself, then calls TwinCompute with the decided values. Its
// thirteen postconditions pin every output field, so a caller can reason about
// the result without re-deriving the body. TwinCompute performs the GENIUS
// coverage/ineligibility decisions, the shortfall, the critical/gap flags and
// the verdict, and returns the output record. The driver only converts JSON
// and shapes the record; it evaluates nothing.
//
// Left out, and why:
//  - compliance_flags lives OUTSIDE output_payload (compute returns it beside
//    it), so it is never twin-compared and is not modelled here.
//  - buildArtifact, execution_hash and the chain metadata are outside
//    output_payload and are not part of compute(pp).
//  - A JSON numeric string or boolean in a numeric field is not representable
//    by the (isNum, value) crossing: the model reads a present non-number as
//    0.0, which matches the kernel for null, objects and booleans but not for
//    a numeric string (the kernel coerces it). The public vectors carry JSON
//    numbers for every numeric field.
//  - Infinity cannot appear in JSON, so Number.isFinite is not modelled
//    separately; a JSON number is always finite.
//  - Text of compliance flags and any presentation text is not modelled.

datatype Out = Out(
  verdict: seq<char>,
  finality_flag: seq<char>,
  finality_pass: bool,
  has_critical: bool,
  has_gaps: bool,
  eligible_reserves_usd: real,
  outstanding_tokens: real,
  reserve_shortfall_usd: real,
  ineligible_classes: seq<seq<char>>,
  genius_fail: bool,
  attestation_available: bool,
  depeg_wide: bool,
  mica_gap: bool
)

// ---- arithmetic helpers (every division is guarded) ----

function DivR(x: real, d: real): real
{
  if d == 0.0 then 0.0 else x / d
}

// JS Math.round(v * 100) / 100 for a non-negative real: the nearest cent,
// ties resolved upward. Exact, no float types.
function RoundCents(x: real): real
{
  DivR((100.0 * x + 0.5).Floor as real, 100.0)
}

function MaxR(a: real, b: real): real
{
  if a >= b then a else b
}

// ---- raw-slot decoders: the kernel's own tests, decided here ----

// num(v): a positive finite JSON number, else 0.
function Amount(isNum: bool, v: real): real
{
  if isNum && v > 0.0 then v else 0.0
}

// days(v): a JSON number in [0, 93], else false.
function Days(isNum: bool, v: real): bool
{
  isNum && v >= 0.0 && v <= 93.0
}

// (depeg_bps / 100) > 1.0; a non-number is NaN in JS and therefore false.
function DepegWide(isNum: bool, v: real): bool
{
  isNum && DivR(v, 100.0) > 1.0
}

// ---- the nine reserve classes: eligibility as the kernel tests it ----

function EDep(fb: bool, b: bool): bool
{
  fb && b
}

function ETreas(dn: bool, d: real): bool
{
  Days(dn, d)
}

function ERepo(rob: bool, r: bool, dn: bool, d: real): bool
{
  (rob && r) && Days(dn, d)
}

function ERev(ro: bool, r: bool, oc: bool, c: bool, ss: bool, s: seq<char>): bool
{
  (ro && r) && (oc && c) && (ss && (s == "tri_party" || s == "centrally_cleared" || s == "bilateral_creditworthy"))
}

function EMMF(fb: bool, b: bool): bool
{
  fb && b
}

function EFed(fb: bool, b: bool): bool
{
  fb && b
}

function ETok(law: bool, ok: bool, cs: bool, c: seq<char>): bool
{
  (law && ok) && (cs && (c == "clause_i" || c == "clause_ii" || c == "clause_iii" || c == "clause_vi" || c == "clause_vii"))
}

// ---- the finality lookup table (default is standard_blockchain) ----

function FinalityFlag(isStr: bool, s: seq<char>): seq<char>
{
  if !isStr then "FINALITY_BLOCKCHAIN"
  else if s == "atomic_dvp_bound" then "FINALITY_ATOMIC"
  else if s == "conditional_irrevocable" then "FINALITY_CONDITIONAL"
  else if s == "standard_blockchain" then "FINALITY_BLOCKCHAIN"
  else if s == "traditional_wire" then "FINALITY_TRADITIONAL_WIRE"
  else "FINALITY_BLOCKCHAIN"
}

function FinalityPass(isStr: bool, s: seq<char>): bool
{
  if !isStr then true
  else if s == "traditional_wire" then false
  else true
}

// ---- the ineligible class list, in the kernel's class order ----

function ConsIf(c: bool, x: seq<char>, rest: seq<seq<char>>): seq<seq<char>>
{
  if c then [x] + rest else rest
}

function Inelig(
  eDep: bool, dep: real,
  eTreas: bool, treas: real,
  eRepo: bool, repo: real,
  eRev: bool, rrev: real,
  eMmf: bool, mmf: real,
  eFed: bool, fed: real,
  eTok: bool, tok: real,
  other: real
): seq<seq<char>>
{
  ConsIf(!eDep && dep > 0.0, "CLAUSE_II_DEPOSITS",
  ConsIf(!eTreas && treas > 0.0, "CLAUSE_III_TREASURIES",
  ConsIf(!eRepo && repo > 0.0, "CLAUSE_IV_REPO",
  ConsIf(!eRev && rrev > 0.0, "CLAUSE_V_REVERSE_REPO",
  ConsIf(!eMmf && mmf > 0.0, "CLAUSE_VI_MMF",
  ConsIf(!eFed && fed > 0.0, "CLAUSE_VII_OTHER_FEDERAL",
  ConsIf(!eTok && tok > 0.0, "CLAUSE_VIII_TOKENIZED",
  ConsIf(other > 0.0, "NOT_A_PERMITTED_CLASS", []))))))))
}

function EligibleTotal(
  cash: real, dep: real, treas: real, repo: real, rrev: real, mmf: real, fed: real, tok: real,
  eDep: bool, eTreas: bool, eRepo: bool, eRev: bool, eMmf: bool, eFed: bool, eTok: bool
): real
{
  cash + (if eDep then dep else 0.0) + (if eTreas then treas else 0.0) + (if eRepo then repo else 0.0) + (if eRev then rrev else 0.0) + (if eMmf then mmf else 0.0) + (if eFed then fed else 0.0) + (if eTok then tok else 0.0)
}

// ---- the published contract ----
// Parameters are the decided sums and flags; TwinComputeFull does the lookups,
// the eligibility tests and the sums. TwinCompute computes the GENIUS
// coverage/ineligibility decisions, the shortfall, the critical/gap flags and
// the verdict.

method TwinCompute(
  eligible_total: real,
  outstanding: real,
  is_us: bool,
  ineligible: seq<seq<char>>,
  finality_flag: seq<char>,
  finality_pass: bool,
  finality_wire: bool,
  depeg_wide: bool,
  mica_gap: bool,
  attestation: bool
) returns (o: Out)
  // SPEC S1
  ensures o.eligible_reserves_usd == RoundCents(eligible_total)
  // SPEC S2
  ensures o.outstanding_tokens == RoundCents(outstanding)
  // SPEC S3
  ensures o.reserve_shortfall_usd == (if is_us then RoundCents(MaxR(0.0, outstanding - eligible_total)) else 0.0)
  // SPEC S4
  ensures o.genius_fail == (is_us && ((!(outstanding > 0.0 && eligible_total >= outstanding)) || |ineligible| > 0))
  // SPEC S5
  ensures o.has_critical == (finality_wire || o.genius_fail)
  // SPEC S6
  ensures o.has_gaps == (depeg_wide || mica_gap)
  // SPEC S7
  ensures o.verdict == (if o.has_critical then "FAIL" else (if o.has_gaps then "CONDITIONAL" else "PASS"))
  // SPEC S8
  ensures o.finality_flag == finality_flag
  // SPEC S9
  ensures o.finality_pass == finality_pass
  // SPEC S10
  ensures o.ineligible_classes == ineligible
  // SPEC S11
  ensures o.attestation_available == attestation
  // SPEC S12
  ensures o.depeg_wide == depeg_wide
  // SPEC S13
  ensures o.mica_gap == mica_gap
  // SPEC S14
  ensures (o.verdict == "FAIL") ==> o.has_critical
  // SPEC S15
  ensures o.genius_fail ==> o.has_critical
{
  var coverage_fail := is_us && !(outstanding > 0.0 && eligible_total >= outstanding);
  var ineligible_fail := is_us && |ineligible| > 0;
  var genius_fail := coverage_fail || ineligible_fail;
  var shortfall := if is_us then RoundCents(MaxR(0.0, outstanding - eligible_total)) else 0.0;
  var has_critical := finality_wire || genius_fail;
  var has_gaps := depeg_wide || mica_gap;
  var verdict := if has_critical then "FAIL" else (if has_gaps then "CONDITIONAL" else "PASS");
  o := Out(verdict, finality_flag, finality_pass, has_critical, has_gaps,
    RoundCents(eligible_total), RoundCents(outstanding), shortfall, ineligible,
    genius_fail, attestation, depeg_wide, mica_gap);
}

// ---- the raw-input entry point: every lookup, test, sum and decision ----
// The thirteen F-ensures restate the body's own results in terms of the raw
// slots, so a caller can reason about the output without re-deriving it.

method TwinComputeFull(
  finality_model_is_str: bool, finality_model: seq<char>,
  jurisdiction_is_str: bool, jurisdiction: seq<char>,
  redemption_is_str: bool, redemption: seq<char>,
  reverse_struct_is_str: bool, reverse_struct: seq<char>,
  tokenized_clause_is_str: bool, tokenized_clause: seq<char>,
  attestation_is_bool: bool, attestation: bool,
  deposits_flag_is_bool: bool, deposits_flag: bool,
  repo_overnight_is_bool: bool, repo_overnight: bool,
  reverse_overnight_is_bool: bool, reverse_overnight: bool,
  reverse_oc_is_bool: bool, reverse_oc: bool,
  mmf_flag_is_bool: bool, mmf_flag: bool,
  fed_flag_is_bool: bool, fed_flag: bool,
  tokenized_law_is_bool: bool, tokenized_law: bool,
  outstanding_is_num: bool, outstanding: real,
  cash_is_num: bool, cash: real,
  deposits_is_num: bool, deposits: real,
  treasuries_is_num: bool, treasuries: real,
  treas_days_is_num: bool, treas_days: real,
  repo_is_num: bool, repo: real,
  repo_days_is_num: bool, repo_days: real,
  reverse_repo_is_num: bool, reverse_repo: real,
  mmf_is_num: bool, mmf: real,
  fed_is_num: bool, fed: real,
  tokenized_is_num: bool, tokenized: real,
  other_is_num: bool, other: real,
  depeg_is_num: bool, depeg: real
) returns (o: Out)
  // SPEC F1
  ensures o.eligible_reserves_usd == RoundCents(EligibleTotal(Amount(cash_is_num, cash), Amount(deposits_is_num, deposits), Amount(treasuries_is_num, treasuries), Amount(repo_is_num, repo), Amount(reverse_repo_is_num, reverse_repo), Amount(mmf_is_num, mmf), Amount(fed_is_num, fed), Amount(tokenized_is_num, tokenized), EDep(deposits_flag_is_bool, deposits_flag), ETreas(treas_days_is_num, treas_days), ERepo(repo_overnight_is_bool, repo_overnight, repo_days_is_num, repo_days), ERev(reverse_overnight_is_bool, reverse_overnight, reverse_oc_is_bool, reverse_oc, reverse_struct_is_str, reverse_struct), EMMF(mmf_flag_is_bool, mmf_flag), EFed(fed_flag_is_bool, fed_flag), ETok(tokenized_law_is_bool, tokenized_law, tokenized_clause_is_str, tokenized_clause)))
  // SPEC F2
  ensures o.outstanding_tokens == RoundCents(Amount(outstanding_is_num, outstanding))
  // SPEC F3
  ensures o.reserve_shortfall_usd == (if (jurisdiction_is_str && jurisdiction == "us") then RoundCents(MaxR(0.0, Amount(outstanding_is_num, outstanding) - EligibleTotal(Amount(cash_is_num, cash), Amount(deposits_is_num, deposits), Amount(treasuries_is_num, treasuries), Amount(repo_is_num, repo), Amount(reverse_repo_is_num, reverse_repo), Amount(mmf_is_num, mmf), Amount(fed_is_num, fed), Amount(tokenized_is_num, tokenized), EDep(deposits_flag_is_bool, deposits_flag), ETreas(treas_days_is_num, treas_days), ERepo(repo_overnight_is_bool, repo_overnight, repo_days_is_num, repo_days), ERev(reverse_overnight_is_bool, reverse_overnight, reverse_oc_is_bool, reverse_oc, reverse_struct_is_str, reverse_struct), EMMF(mmf_flag_is_bool, mmf_flag), EFed(fed_flag_is_bool, fed_flag), ETok(tokenized_law_is_bool, tokenized_law, tokenized_clause_is_str, tokenized_clause)))) else 0.0)
  // SPEC F4
  ensures o.genius_fail == ((jurisdiction_is_str && jurisdiction == "us") && ((!(Amount(outstanding_is_num, outstanding) > 0.0 && EligibleTotal(Amount(cash_is_num, cash), Amount(deposits_is_num, deposits), Amount(treasuries_is_num, treasuries), Amount(repo_is_num, repo), Amount(reverse_repo_is_num, reverse_repo), Amount(mmf_is_num, mmf), Amount(fed_is_num, fed), Amount(tokenized_is_num, tokenized), EDep(deposits_flag_is_bool, deposits_flag), ETreas(treas_days_is_num, treas_days), ERepo(repo_overnight_is_bool, repo_overnight, repo_days_is_num, repo_days), ERev(reverse_overnight_is_bool, reverse_overnight, reverse_oc_is_bool, reverse_oc, reverse_struct_is_str, reverse_struct), EMMF(mmf_flag_is_bool, mmf_flag), EFed(fed_flag_is_bool, fed_flag), ETok(tokenized_law_is_bool, tokenized_law, tokenized_clause_is_str, tokenized_clause)) >= Amount(outstanding_is_num, outstanding))) || |Inelig(EDep(deposits_flag_is_bool, deposits_flag), Amount(deposits_is_num, deposits), ETreas(treas_days_is_num, treas_days), Amount(treasuries_is_num, treasuries), ERepo(repo_overnight_is_bool, repo_overnight, repo_days_is_num, repo_days), Amount(repo_is_num, repo), ERev(reverse_overnight_is_bool, reverse_overnight, reverse_oc_is_bool, reverse_oc, reverse_struct_is_str, reverse_struct), Amount(reverse_repo_is_num, reverse_repo), EMMF(mmf_flag_is_bool, mmf_flag), Amount(mmf_is_num, mmf), EFed(fed_flag_is_bool, fed_flag), Amount(fed_is_num, fed), ETok(tokenized_law_is_bool, tokenized_law, tokenized_clause_is_str, tokenized_clause), Amount(tokenized_is_num, tokenized), Amount(other_is_num, other))| > 0))
  // SPEC F5
  ensures o.has_critical == ((finality_model_is_str && finality_model == "traditional_wire") || o.genius_fail)
  // SPEC F6
  ensures o.has_gaps == (DepegWide(depeg_is_num, depeg) || (redemption_is_str && redemption == "t2_plus"))
  // SPEC F7
  ensures o.verdict == (if o.has_critical then "FAIL" else (if o.has_gaps then "CONDITIONAL" else "PASS"))
  // SPEC F8
  ensures o.finality_flag == FinalityFlag(finality_model_is_str, finality_model)
  // SPEC F9
  ensures o.finality_pass == FinalityPass(finality_model_is_str, finality_model)
  // SPEC F10
  ensures o.ineligible_classes == Inelig(EDep(deposits_flag_is_bool, deposits_flag), Amount(deposits_is_num, deposits), ETreas(treas_days_is_num, treas_days), Amount(treasuries_is_num, treasuries), ERepo(repo_overnight_is_bool, repo_overnight, repo_days_is_num, repo_days), Amount(repo_is_num, repo), ERev(reverse_overnight_is_bool, reverse_overnight, reverse_oc_is_bool, reverse_oc, reverse_struct_is_str, reverse_struct), Amount(reverse_repo_is_num, reverse_repo), EMMF(mmf_flag_is_bool, mmf_flag), Amount(mmf_is_num, mmf), EFed(fed_flag_is_bool, fed_flag), Amount(fed_is_num, fed), ETok(tokenized_law_is_bool, tokenized_law, tokenized_clause_is_str, tokenized_clause), Amount(tokenized_is_num, tokenized), Amount(other_is_num, other))
  // SPEC F11
  ensures o.attestation_available == (attestation_is_bool && attestation)
  // SPEC F12
  ensures o.depeg_wide == DepegWide(depeg_is_num, depeg)
  // SPEC F13
  ensures o.mica_gap == (redemption_is_str && redemption == "t2_plus")
{
  var isUs := jurisdiction_is_str && jurisdiction == "us";
  var finFlag := FinalityFlag(finality_model_is_str, finality_model);
  var finPass := FinalityPass(finality_model_is_str, finality_model);
  var finWire := finality_model_is_str && finality_model == "traditional_wire";
  var depegWide := DepegWide(depeg_is_num, depeg);
  var micaGap := redemption_is_str && redemption == "t2_plus";
  var att := attestation_is_bool && attestation;

  var cashAmt := Amount(cash_is_num, cash);
  var depAmt := Amount(deposits_is_num, deposits);
  var treasAmt := Amount(treasuries_is_num, treasuries);
  var repoAmt := Amount(repo_is_num, repo);
  var revAmt := Amount(reverse_repo_is_num, reverse_repo);
  var mmfAmt := Amount(mmf_is_num, mmf);
  var fedAmt := Amount(fed_is_num, fed);
  var tokAmt := Amount(tokenized_is_num, tokenized);
  var otherAmt := Amount(other_is_num, other);
  var outstandingAmt := Amount(outstanding_is_num, outstanding);

  var eDep := EDep(deposits_flag_is_bool, deposits_flag);
  var eTreas := ETreas(treas_days_is_num, treas_days);
  var eRepo := ERepo(repo_overnight_is_bool, repo_overnight, repo_days_is_num, repo_days);
  var eRev := ERev(reverse_overnight_is_bool, reverse_overnight, reverse_oc_is_bool, reverse_oc, reverse_struct_is_str, reverse_struct);
  var eMmf := EMMF(mmf_flag_is_bool, mmf_flag);
  var eFed := EFed(fed_flag_is_bool, fed_flag);
  var eTok := ETok(tokenized_law_is_bool, tokenized_law, tokenized_clause_is_str, tokenized_clause);

  var eligibleTotal := EligibleTotal(cashAmt, depAmt, treasAmt, repoAmt, revAmt, mmfAmt, fedAmt, tokAmt, eDep, eTreas, eRepo, eRev, eMmf, eFed, eTok);
  var inelig := Inelig(eDep, depAmt, eTreas, treasAmt, eRepo, repoAmt, eRev, revAmt, eMmf, mmfAmt, eFed, fedAmt, eTok, tokAmt, otherAmt);

  o := TwinCompute(eligibleTotal, outstandingAmt, isUs, inelig, finFlag, finPass, finWire, depegWide, micaGap, att);
}

// ---- auxiliary lemmas ----

lemma AmountNonNegative(isNum: bool, v: real)
  ensures Amount(isNum, v) >= 0.0
{}

lemma AmountPosIsNumAndPos(isNum: bool, v: real)
  ensures (Amount(isNum, v) > 0.0) == (isNum && v > 0.0)
{}

lemma GeniusFailExpands(is_us: bool, eligible_total: real, outstanding: real, ineligible: seq<seq<char>>)
  ensures (is_us && ((!(outstanding > 0.0 && eligible_total >= outstanding)) || |ineligible| > 0))
        == ((is_us && !(outstanding > 0.0 && eligible_total >= outstanding)) || (is_us && |ineligible| > 0))
{}

// ---- assertion method: asserts every SPEC clause from the contract alone ----

method AssertSpec(
  eligible_total: real,
  outstanding: real,
  is_us: bool,
  ineligible: seq<seq<char>>,
  finality_flag: seq<char>,
  finality_pass: bool,
  finality_wire: bool,
  depeg_wide: bool,
  mica_gap: bool,
  attestation: bool
)
{
  var o := TwinCompute(eligible_total, outstanding, is_us, ineligible, finality_flag, finality_pass, finality_wire, depeg_wide, mica_gap, attestation);
  assert o.eligible_reserves_usd == RoundCents(eligible_total);
  assert o.outstanding_tokens == RoundCents(outstanding);
  assert o.reserve_shortfall_usd == (if is_us then RoundCents(MaxR(0.0, outstanding - eligible_total)) else 0.0);
  assert o.genius_fail == (is_us && ((!(outstanding > 0.0 && eligible_total >= outstanding)) || |ineligible| > 0));
  assert o.has_critical == (finality_wire || o.genius_fail);
  assert o.has_gaps == (depeg_wide || mica_gap);
  assert o.verdict == (if o.has_critical then "FAIL" else (if o.has_gaps then "CONDITIONAL" else "PASS"));
  assert o.finality_flag == finality_flag;
  assert o.finality_pass == finality_pass;
  assert o.ineligible_classes == ineligible;
  assert o.attestation_available == attestation;
  assert o.depeg_wide == depeg_wide;
  assert o.mica_gap == mica_gap;
  assert (o.verdict == "FAIL") ==> o.has_critical;
  assert o.genius_fail ==> o.has_critical;
}

// ---- witness: the first public vector (clauses i, iii, iv sum to exactly 1:1) ----
// cash 600000 + treasuries 350000 (93 days) + repo 50000 (overnight, 90 days)
// = 1000000, outstanding 1000000, shortfall 0, no ineligible asset, PASS.

method Witness() returns (out: Out)
{
  var o := TwinComputeFull(
    true, "atomic_dvp_bound",
    true, "us",
    true, "t0",
    true, "tri_party",
    true, "clause_iii",
    true, true,
    true, true,
    true, true,
    true, true,
    true, true,
    true, true,
    true, false,
    true, true,
    true, 1000000.0,
    true, 600000.0,
    true, 0.0,
    true, 350000.0,
    true, 93.0,
    true, 50000.0,
    true, 90.0,
    true, 0.0,
    true, 0.0,
    true, 0.0,
    true, 0.0,
    true, 0.0,
    true, 2.0
  );
  out := o;
  assert o.verdict == "PASS";
  assert o.eligible_reserves_usd == 1000000.0;
  assert o.outstanding_tokens == 1000000.0;
  assert o.reserve_shortfall_usd == 0.0;
  assert o.ineligible_classes == [];
  assert o.finality_flag == "FINALITY_ATOMIC";
}
