// Target: art-124-content-credential-signature-verifier
// Row: DAFNY-HY4-ART124 (Hy4 Dafny lane, 2026-12-14)
//
// Model of compute(pp)'s output_payload and compliance_flags over exact
// values: every policy input is a tagged slot (isStr/isBool, value) or an
// optional text/boolean, and every decision is boolean, string-equality or
// sequence membership. There is NO numeric type anywhere: no int, no real,
// no float, no bit-vector. The kernel's policy core performs no arithmetic,
// no threshold and no rounding, so the twin has no numeric surface at all.
//
// v1.2.0 policy core: the verdict requires the declared alg to be allowlisted
// as well as the attested signature and a trusted chain; the revocation slot
// is an ALLOWLIST (only the exact string "good" attests good) and every
// not-good value appends its own caveat and compliance flag, between the alg
// and chain entries. cert_not_expired must be the boolean true (no `!== false`
// default). This is fail-closed, not the older denylist/`!== false` core.
//
// SCOPE.
//  - compute(pp) is the pure function under test. buildArtifact, execution_hash
//    and the chain metadata are outside it and are not modelled.
//  - compliance_flags is modelled and twin-compared: art-124 returns it beside
//    output_payload and the fixture oracle pins it (the proptest compares only
//    output_payload, so the flag list is carried here from the kernel text).
//  - The caller-attested key/signature material (signer_public_key_jwk,
//    signed_bytes_b64, signature_b64) is not a declared input of compute(pp)
//    since v1.1.0 and is not modelled; the kernel reads none of it.
//  - `alg` must be a JSON string or null. A non-string, non-null alg is echoed
//    by the kernel in output_payload.alg and rejected by the allowlist; the
//    optional text cannot carry a number/object, so that input is out of scope
//    (the fixtures and the property test use strings only).
//  - Null and absent map to the absent slot at the driver boundary, but the
//    v1.2.0 attestations are strict: absent/null/0/string cert_not_expired is
//    not the boolean true, and absent/null/non-string/exact-string-other-than-
//    "good" revocation_status is not attested good. No default counts as true.
//
// The policy is the flag-mirror doctrine (AUTHORING-STANDARD): the caveat
// channel rides inside the hashed output_payload, so caveats and
// compliance_flags are modelled in full and in kernel order.

datatype OptText = NoText | TextVal(s: seq<char>)

datatype Out = Out(
  signature_verified: bool,
  signature_verification: seq<char>,
  caveats: seq<seq<char>>,
  chain_trusted: bool,
  alg: OptText,
  alg_allowed: bool,
  verdict: seq<char>,
  compliance_flags: seq<seq<char>>
)

// ---- allowlist: the fixed four-entry ALG_ALLOW table ----
// Object.prototype.hasOwnProperty.call(ALG_ALLOW, alg) is exactly string
// membership in these four names; every other string, and NoText, is false.

function AlgAllowed(alg: OptText): bool
{
  match alg {
    case NoText => false
    case TextVal(s) => s == "Ed25519" || s == "ES256" || s == "ES384" || s == "PS256"
  }
}

// ---- trust chain: anchor && strictly-not-expired && revocation-good ----
// cert_not_expired is the strict boolean true (absent/null/0/string are false)
// and revocation_good is the exact string "good" (every other value is false).
// TwinComputeFull performs both conversions; ChainTrusted takes decided bools.

function ChainTrusted(trust_anchor_match: bool, cert_not_expired: bool, revocation_good: bool): bool
{
  trust_anchor_match && cert_not_expired && revocation_good
}

function {:opaque} VerdictOf(signature_verified: bool, alg_allowed: bool, chain_trusted: bool): seq<char>
{
  if signature_verified && alg_allowed && chain_trusted then "ACCEPT" else "REFUSE"
}

// ---- the caveat channel (flag-mirror doctrine), in kernel order ----

function {:opaque} Caveats(alg_allowed: bool, revocation_good: bool, chain_trusted: bool): seq<seq<char>>
{
  ["signature verification is caller-attested"] +
  (if alg_allowed then [] else ["requested alg is outside the declared allowlist"]) +
  (if revocation_good then [] else ["revocation status is not attested good"]) +
  (if chain_trusted then [] else ["trust chain untrusted"])
}

function Contains(flags: seq<seq<char>>, f: seq<char>): bool
  decreases |flags|
{
  if |flags| == 0 then false
  else flags[0] == f || Contains(flags[1..], f)
}

// ---- compliance flags, in kernel order ----
// Length is 2 plus one for each of the three false conditionals; the
// conditional entries never duplicate the base pair.

function {:opaque} Flags(verdict: seq<char>, alg_allowed: bool, revocation_good: bool, chain_trusted: bool): seq<seq<char>>
{
  ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED"] +
  [if verdict == "ACCEPT" then "SIGNATURE_VERIFIED" else "SIGNATURE_REFUSED"] +
  (if alg_allowed then [] else ["ALGORITHM_NOT_ALLOWED"]) +
  (if revocation_good then [] else ["REVOCATION_STATUS_NOT_GOOD"]) +
  (if chain_trusted then [] else ["CHAIN_NOT_TRUSTED"])
}

// ---- the published contract ----
// Parameters are the decided policy values; the fifth is the DECIDED
// revocation attestation (revocation_status == "good"), not the raw text --
// TwinComputeFull performs that conversion. TwinCompute performs every
// decision; TwinComputeFull does the slot conversion and calls it.
// v1.2.0: the verdict consults alg_allowed as well as the attested signature
// and the trusted chain, so a disallowed algorithm is REFUSE (corrected S15).
// A not-good revocation attestation has its own caveat and flag (S16/S17).

method TwinCompute(
  alg: OptText,
  signature_verified: bool,
  trust_anchor_match: bool,
  cert_not_expired: bool,
  revocation_good: bool
) returns (o: Out)
  // SPEC S1
  ensures o.signature_verified == signature_verified
  // SPEC S2
  ensures o.signature_verification == "caller_attested"
  // SPEC S3
  ensures o.alg == alg
  // SPEC S4
  ensures o.alg_allowed == AlgAllowed(alg)
  // SPEC S5
  ensures o.chain_trusted == ChainTrusted(trust_anchor_match, cert_not_expired, revocation_good)
  // SPEC S6
  ensures o.verdict == VerdictOf(signature_verified, o.alg_allowed, o.chain_trusted)
  // SPEC S7
  ensures o.caveats == Caveats(o.alg_allowed, revocation_good, o.chain_trusted)
  // SPEC S8
  ensures o.compliance_flags == Flags(o.verdict, o.alg_allowed, revocation_good, o.chain_trusted)
  // SPEC S9
  ensures (o.verdict == "ACCEPT") == (o.signature_verified && o.alg_allowed && o.chain_trusted)
  // SPEC S10
  ensures ((true == (o.verdict == "ACCEPT")) && true) ==> (o.signature_verified && o.alg_allowed && o.chain_trusted)
  // SPEC S11
  ensures |o.caveats| == 1 + (if o.alg_allowed then 0 else 1) + (if revocation_good then 0 else 1) + (if o.chain_trusted then 0 else 1)
  // SPEC S12
  ensures |o.compliance_flags| == 2 + (if o.alg_allowed then 0 else 1) + (if revocation_good then 0 else 1) + (if o.chain_trusted then 0 else 1)
  // SPEC S13
  ensures Contains(o.compliance_flags, "ALGORITHM_NOT_ALLOWED") == !o.alg_allowed
  // SPEC S14
  ensures Contains(o.compliance_flags, "CHAIN_NOT_TRUSTED") == !o.chain_trusted
  // SPEC S15 (corrected: the allowlist is now a refusal condition)
  ensures (!o.alg_allowed && o.signature_verified && o.chain_trusted) ==> (o.verdict == "REFUSE")
  // SPEC S16 (the revocation allowlist is mirrored into the hashed flag list)
  ensures Contains(o.compliance_flags, "REVOCATION_STATUS_NOT_GOOD") == !revocation_good
  // SPEC S17 (ACCEPT implies every gate passed, including the algorithm gate)
  ensures ((true == (o.verdict == "ACCEPT")) && true) ==> o.alg_allowed
{
  reveal VerdictOf();
  reveal Caveats();
  reveal Flags();
  var chain := ChainTrusted(trust_anchor_match, cert_not_expired, revocation_good);
  var allowed := AlgAllowed(alg);
  var verdict := if signature_verified && allowed && chain then "ACCEPT" else "REFUSE";
  var caveats := Caveats(allowed, revocation_good, chain);
  var flags := Flags(verdict, allowed, revocation_good, chain);
  CaveatsLength(allowed, revocation_good, chain);
  FlagsLength(verdict, allowed, revocation_good, chain);
  FlagsMembership(verdict, allowed, revocation_good, chain, flags);
  o := Out(signature_verified, "caller_attested", caveats, chain, alg, allowed, verdict, flags);
}

// ---- the raw-input entry point: every slot conversion and decision ----
// is_str/isBool are the driver's typeof tests; absent/null is is_str=false
// (text) or isBool=false (boolean). Both attestations are strict now:
// cert_not_expired is the boolean true only (no `!== false` default) and
// revocation_status is the exact string "good" only (an ALLOWLIST, not the
// old denylist `!== "revoked"`).

method TwinComputeFull(
  alg_is_str: bool, alg: seq<char>,
  signature_verified_is_bool: bool, signature_verified: bool,
  trust_anchor_is_bool: bool, trust_anchor: bool,
  cert_not_expired_is_bool: bool, cert_not_expired: bool,
  revocation_is_str: bool, revocation_status: seq<char>
) returns (o: Out)
  // SPEC F1
  ensures o.signature_verified == (signature_verified_is_bool && signature_verified)
  // SPEC F2
  ensures o.alg == (if alg_is_str then TextVal(alg) else NoText)
  // SPEC F3
  ensures o.chain_trusted == (trust_anchor_is_bool && trust_anchor && cert_not_expired_is_bool && cert_not_expired && revocation_is_str && revocation_status == "good")
  // SPEC F4
  ensures o.alg_allowed == AlgAllowed(if alg_is_str then TextVal(alg) else NoText)
  // SPEC F5
  ensures o.verdict == (if (signature_verified_is_bool && signature_verified) && o.alg_allowed && o.chain_trusted then "ACCEPT" else "REFUSE")
  // SPEC F6
  ensures o.signature_verification == "caller_attested"
  // SPEC F7
  ensures o.caveats == Caveats(o.alg_allowed, revocation_is_str && revocation_status == "good", o.chain_trusted)
  // SPEC F8
  ensures o.compliance_flags == Flags(o.verdict, o.alg_allowed, revocation_is_str && revocation_status == "good", o.chain_trusted)
  // SPEC F9
  ensures (o.verdict == "ACCEPT") == (o.signature_verified && o.alg_allowed && o.chain_trusted)
  // SPEC F10
  ensures o.verdict == "ACCEPT" || o.verdict == "REFUSE"
  // SPEC F11 (the raw revocation slot is mirrored into the hashed flag list)
  ensures Contains(o.compliance_flags, "REVOCATION_STATUS_NOT_GOOD") == !(revocation_is_str && revocation_status == "good")
{
  reveal VerdictOf();
  o := TwinCompute(if alg_is_str then TextVal(alg) else NoText, signature_verified_is_bool && signature_verified, trust_anchor_is_bool && trust_anchor, cert_not_expired_is_bool && cert_not_expired, revocation_is_str && revocation_status == "good");
}

// ---- auxiliary lemmas (each with a satisfiable precondition, so the vacuity
// control -- same requires, ensures false -- must fail to verify) ----

lemma AlgAllowedTable(s: seq<char>)
  requires s == "Ed25519" || s == "ES256" || s == "ES384" || s == "PS256"
  ensures AlgAllowed(TextVal(s)) == true
{
}

lemma AlgAllowedRejectsNonTable(s: seq<char>)
  requires !(s == "Ed25519" || s == "ES256" || s == "ES384" || s == "PS256")
  ensures AlgAllowed(TextVal(s)) == false
{
}

lemma AlgAllowedNoText(alg: OptText)
  requires alg == NoText
  ensures AlgAllowed(alg) == false
{
}

lemma ChainTrustedBlocked(trust_anchor_match: bool, cert_not_expired: bool, revocation_good: bool)
  requires !trust_anchor_match || !cert_not_expired || !revocation_good
  ensures !ChainTrusted(trust_anchor_match, cert_not_expired, revocation_good)
{
}

lemma CaveatsClean(alg_allowed: bool, revocation_good: bool, chain_trusted: bool)
  requires alg_allowed && revocation_good && chain_trusted
  ensures |Caveats(alg_allowed, revocation_good, chain_trusted)| == 1
{
  reveal Caveats();
  assert Caveats(alg_allowed, revocation_good, chain_trusted) == ["signature verification is caller-attested"];
}

lemma CaveatsAlgRejected(alg_allowed: bool, revocation_good: bool)
  requires !alg_allowed && revocation_good
  ensures |Caveats(alg_allowed, revocation_good, true)| == 2
{
  reveal Caveats();
  assert Caveats(alg_allowed, revocation_good, true) == ["signature verification is caller-attested",
    "requested alg is outside the declared allowlist"];
}

lemma CaveatsChainBlocked(revocation_good: bool)
  requires revocation_good
  ensures |Caveats(true, revocation_good, false)| == 2
{
  reveal Caveats();
  assert Caveats(true, revocation_good, false) == ["signature verification is caller-attested",
    "trust chain untrusted"];
}

lemma CaveatsBothBlocked(alg_allowed: bool, revocation_good: bool)
  requires !alg_allowed && revocation_good
  ensures |Caveats(alg_allowed, revocation_good, false)| == 3
{
  reveal Caveats();
  assert Caveats(alg_allowed, revocation_good, false) == ["signature verification is caller-attested",
    "requested alg is outside the declared allowlist", "trust chain untrusted"];
}

lemma CaveatsRevocationBlocked(alg_allowed: bool, revocation_good: bool, chain_trusted: bool)
  requires !revocation_good && !chain_trusted
  ensures |Caveats(alg_allowed, revocation_good, chain_trusted)| == 3 + (if alg_allowed then 0 else 1)
{
  reveal Caveats();
  if alg_allowed {
    assert Caveats(alg_allowed, revocation_good, chain_trusted) == ["signature verification is caller-attested",
      "revocation status is not attested good", "trust chain untrusted"];
  } else {
    assert Caveats(alg_allowed, revocation_good, chain_trusted) == ["signature verification is caller-attested",
      "requested alg is outside the declared allowlist", "revocation status is not attested good", "trust chain untrusted"];
  }
}

lemma CaveatsLength(alg_allowed: bool, revocation_good: bool, chain_trusted: bool)
  ensures |Caveats(alg_allowed, revocation_good, chain_trusted)| == 1 + (if alg_allowed then 0 else 1) + (if revocation_good then 0 else 1) + (if chain_trusted then 0 else 1)
{
  reveal Caveats();
}

lemma FlagsLength(verdict: seq<char>, alg_allowed: bool, revocation_good: bool, chain_trusted: bool)
  ensures |Flags(verdict, alg_allowed, revocation_good, chain_trusted)| == 2 + (if alg_allowed then 0 else 1) + (if revocation_good then 0 else 1) + (if chain_trusted then 0 else 1)
{
  reveal Flags();
}

lemma FlagsContainsAlg(verdict: seq<char>, alg_allowed: bool, revocation_good: bool, chain_trusted: bool)
  requires !alg_allowed && revocation_good && chain_trusted
  ensures Contains(Flags(verdict, alg_allowed, revocation_good, chain_trusted), "ALGORITHM_NOT_ALLOWED")
{
  reveal Flags();
  if verdict == "ACCEPT" {
    assert Flags(verdict, alg_allowed, revocation_good, chain_trusted) == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED",
      "SIGNATURE_VERIFIED", "ALGORITHM_NOT_ALLOWED"];
    assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED",
      "ALGORITHM_NOT_ALLOWED"], "ALGORITHM_NOT_ALLOWED");
  } else {
    assert Flags(verdict, alg_allowed, revocation_good, chain_trusted) == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED",
      "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED"];
    assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED",
      "ALGORITHM_NOT_ALLOWED"], "ALGORITHM_NOT_ALLOWED");
  }
}

lemma FlagsLacksAlg(verdict: seq<char>, alg_allowed: bool, revocation_good: bool, chain_trusted: bool)
  requires alg_allowed && revocation_good && chain_trusted
  ensures !Contains(Flags(verdict, alg_allowed, revocation_good, chain_trusted), "ALGORITHM_NOT_ALLOWED")
{
  reveal Flags();
  if verdict == "ACCEPT" {
    assert Flags(verdict, alg_allowed, revocation_good, chain_trusted) == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED",
      "SIGNATURE_VERIFIED"];
    assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED"],
      "ALGORITHM_NOT_ALLOWED");
  } else {
    assert Flags(verdict, alg_allowed, revocation_good, chain_trusted) == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED",
      "SIGNATURE_REFUSED"];
    assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED"],
      "ALGORITHM_NOT_ALLOWED");
  }
}

lemma FlagsContainsChain(verdict: seq<char>, revocation_good: bool, chain_trusted: bool)
  requires !chain_trusted
  ensures Contains(Flags(verdict, true, revocation_good, chain_trusted), "CHAIN_NOT_TRUSTED")
{
  reveal Flags();
  if revocation_good {
    if verdict == "ACCEPT" {
      assert Flags(verdict, true, revocation_good, chain_trusted) == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED",
        "SIGNATURE_VERIFIED", "CHAIN_NOT_TRUSTED"];
      assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED",
        "CHAIN_NOT_TRUSTED"], "CHAIN_NOT_TRUSTED");
    } else {
      assert Flags(verdict, true, revocation_good, chain_trusted) == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED",
        "SIGNATURE_REFUSED", "CHAIN_NOT_TRUSTED"];
      assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED",
        "CHAIN_NOT_TRUSTED"], "CHAIN_NOT_TRUSTED");
    }
  } else {
    if verdict == "ACCEPT" {
      assert Flags(verdict, true, revocation_good, chain_trusted) == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED",
        "SIGNATURE_VERIFIED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"];
      assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED",
        "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"], "CHAIN_NOT_TRUSTED");
    } else {
      assert Flags(verdict, true, revocation_good, chain_trusted) == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED",
        "SIGNATURE_REFUSED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"];
      assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED",
        "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"], "CHAIN_NOT_TRUSTED");
    }
  }
}

lemma FlagsLacksChain(verdict: seq<char>, revocation_good: bool, chain_trusted: bool)
  requires revocation_good && chain_trusted
  ensures !Contains(Flags(verdict, true, revocation_good, chain_trusted), "CHAIN_NOT_TRUSTED")
{
  reveal Flags();
  if verdict == "ACCEPT" {
    assert Flags(verdict, true, revocation_good, chain_trusted) == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED",
      "SIGNATURE_VERIFIED"];
    assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED"],
      "CHAIN_NOT_TRUSTED");
  } else {
    assert Flags(verdict, true, revocation_good, chain_trusted) == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED",
      "SIGNATURE_REFUSED"];
    assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED"],
      "CHAIN_NOT_TRUSTED");
  }
}

// ---- the three membership facts, by case analysis on the eight flag states ----
// Dafny does not reduce Contains through symbolic conditional appends, so each
// leaf pins the concrete flag list and the three concrete Contains answers.

lemma FlagsMembership(verdict: seq<char>, allowed: bool, revocation_good: bool, chain: bool, flags: seq<seq<char>>)
  requires flags == Flags(verdict, allowed, revocation_good, chain)
  ensures Contains(flags, "ALGORITHM_NOT_ALLOWED") == !allowed
  ensures Contains(flags, "REVOCATION_STATUS_NOT_GOOD") == !revocation_good
  ensures Contains(flags, "CHAIN_NOT_TRUSTED") == !chain
{
  reveal Flags();
  if allowed {
    if revocation_good {
      if chain {
        if verdict == "ACCEPT" {
          assert flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED"];
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED"], "ALGORITHM_NOT_ALLOWED");
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED"], "REVOCATION_STATUS_NOT_GOOD");
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED"], "CHAIN_NOT_TRUSTED");
        } else {
          assert flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED"];
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED"], "ALGORITHM_NOT_ALLOWED");
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED"], "REVOCATION_STATUS_NOT_GOOD");
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED"], "CHAIN_NOT_TRUSTED");
        }
      } else {
        if verdict == "ACCEPT" {
          assert flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "CHAIN_NOT_TRUSTED"];
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "CHAIN_NOT_TRUSTED"], "ALGORITHM_NOT_ALLOWED");
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "CHAIN_NOT_TRUSTED"], "REVOCATION_STATUS_NOT_GOOD");
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "CHAIN_NOT_TRUSTED"], "CHAIN_NOT_TRUSTED");
        } else {
          assert flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "CHAIN_NOT_TRUSTED"];
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "CHAIN_NOT_TRUSTED"], "ALGORITHM_NOT_ALLOWED");
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "CHAIN_NOT_TRUSTED"], "REVOCATION_STATUS_NOT_GOOD");
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "CHAIN_NOT_TRUSTED"], "CHAIN_NOT_TRUSTED");
        }
      }
    } else {
      if chain {
        if verdict == "ACCEPT" {
          assert flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "REVOCATION_STATUS_NOT_GOOD"];
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "REVOCATION_STATUS_NOT_GOOD"], "ALGORITHM_NOT_ALLOWED");
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "REVOCATION_STATUS_NOT_GOOD"], "REVOCATION_STATUS_NOT_GOOD");
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "REVOCATION_STATUS_NOT_GOOD"], "CHAIN_NOT_TRUSTED");
        } else {
          assert flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "REVOCATION_STATUS_NOT_GOOD"];
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "REVOCATION_STATUS_NOT_GOOD"], "ALGORITHM_NOT_ALLOWED");
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "REVOCATION_STATUS_NOT_GOOD"], "REVOCATION_STATUS_NOT_GOOD");
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "REVOCATION_STATUS_NOT_GOOD"], "CHAIN_NOT_TRUSTED");
        }
      } else {
        if verdict == "ACCEPT" {
          assert flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"];
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"], "ALGORITHM_NOT_ALLOWED");
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"], "REVOCATION_STATUS_NOT_GOOD");
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"], "CHAIN_NOT_TRUSTED");
        } else {
          assert flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"];
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"], "ALGORITHM_NOT_ALLOWED");
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"], "REVOCATION_STATUS_NOT_GOOD");
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"], "CHAIN_NOT_TRUSTED");
        }
      }
    }
  } else {
    if revocation_good {
      if chain {
        if verdict == "ACCEPT" {
          assert flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "ALGORITHM_NOT_ALLOWED"];
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "ALGORITHM_NOT_ALLOWED"], "ALGORITHM_NOT_ALLOWED");
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "ALGORITHM_NOT_ALLOWED"], "REVOCATION_STATUS_NOT_GOOD");
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "ALGORITHM_NOT_ALLOWED"], "CHAIN_NOT_TRUSTED");
        } else {
          assert flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED"];
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED"], "ALGORITHM_NOT_ALLOWED");
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED"], "REVOCATION_STATUS_NOT_GOOD");
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED"], "CHAIN_NOT_TRUSTED");
        }
      } else {
        if verdict == "ACCEPT" {
          assert flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "ALGORITHM_NOT_ALLOWED", "CHAIN_NOT_TRUSTED"];
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "ALGORITHM_NOT_ALLOWED", "CHAIN_NOT_TRUSTED"], "ALGORITHM_NOT_ALLOWED");
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "ALGORITHM_NOT_ALLOWED", "CHAIN_NOT_TRUSTED"], "REVOCATION_STATUS_NOT_GOOD");
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "ALGORITHM_NOT_ALLOWED", "CHAIN_NOT_TRUSTED"], "CHAIN_NOT_TRUSTED");
        } else {
          assert flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED", "CHAIN_NOT_TRUSTED"];
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED", "CHAIN_NOT_TRUSTED"], "ALGORITHM_NOT_ALLOWED");
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED", "CHAIN_NOT_TRUSTED"], "REVOCATION_STATUS_NOT_GOOD");
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED", "CHAIN_NOT_TRUSTED"], "CHAIN_NOT_TRUSTED");
        }
      }
    } else {
      if chain {
        if verdict == "ACCEPT" {
          assert flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "ALGORITHM_NOT_ALLOWED", "REVOCATION_STATUS_NOT_GOOD"];
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "ALGORITHM_NOT_ALLOWED", "REVOCATION_STATUS_NOT_GOOD"], "ALGORITHM_NOT_ALLOWED");
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "ALGORITHM_NOT_ALLOWED", "REVOCATION_STATUS_NOT_GOOD"], "REVOCATION_STATUS_NOT_GOOD");
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "ALGORITHM_NOT_ALLOWED", "REVOCATION_STATUS_NOT_GOOD"], "CHAIN_NOT_TRUSTED");
        } else {
          assert flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED", "REVOCATION_STATUS_NOT_GOOD"];
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED", "REVOCATION_STATUS_NOT_GOOD"], "ALGORITHM_NOT_ALLOWED");
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED", "REVOCATION_STATUS_NOT_GOOD"], "REVOCATION_STATUS_NOT_GOOD");
          assert !Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED", "REVOCATION_STATUS_NOT_GOOD"], "CHAIN_NOT_TRUSTED");
        }
      } else {
        if verdict == "ACCEPT" {
          assert flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "ALGORITHM_NOT_ALLOWED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"];
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "ALGORITHM_NOT_ALLOWED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"], "ALGORITHM_NOT_ALLOWED");
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "ALGORITHM_NOT_ALLOWED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"], "REVOCATION_STATUS_NOT_GOOD");
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED", "ALGORITHM_NOT_ALLOWED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"], "CHAIN_NOT_TRUSTED");
        } else {
          assert flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"];
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"], "ALGORITHM_NOT_ALLOWED");
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"], "REVOCATION_STATUS_NOT_GOOD");
          assert Contains(["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"], "CHAIN_NOT_TRUSTED");
        }
      }
    }
  }
}

// ---- assertion method: asserts every SPEC clause from the contract alone ----

method AssertSpec(
  alg: OptText,
  signature_verified: bool,
  trust_anchor_match: bool,
  cert_not_expired: bool,
  revocation_good: bool
)
{
  var o := TwinCompute(alg, signature_verified, trust_anchor_match, cert_not_expired, revocation_good);
  assert o.signature_verified == signature_verified;
  assert o.signature_verification == "caller_attested";
  assert o.alg == alg;
  assert o.alg_allowed == AlgAllowed(alg);
  assert o.chain_trusted == ChainTrusted(trust_anchor_match, cert_not_expired, revocation_good);
  assert o.verdict == VerdictOf(signature_verified, o.alg_allowed, o.chain_trusted);
  assert o.caveats == Caveats(o.alg_allowed, revocation_good, o.chain_trusted);
  assert o.compliance_flags == Flags(o.verdict, o.alg_allowed, revocation_good, o.chain_trusted);
  assert (o.verdict == "ACCEPT") == (o.signature_verified && o.alg_allowed && o.chain_trusted);
  assert (o.verdict == "ACCEPT") ==> (o.signature_verified && o.alg_allowed && o.chain_trusted);
  assert |o.caveats| == 1 + (if o.alg_allowed then 0 else 1) + (if revocation_good then 0 else 1) + (if o.chain_trusted then 0 else 1);
  assert |o.compliance_flags| == 2 + (if o.alg_allowed then 0 else 1) + (if revocation_good then 0 else 1) + (if o.chain_trusted then 0 else 1);
  assert Contains(o.compliance_flags, "ALGORITHM_NOT_ALLOWED") == !o.alg_allowed;
  assert Contains(o.compliance_flags, "CHAIN_NOT_TRUSTED") == !o.chain_trusted;
  assert (!o.alg_allowed && o.signature_verified && o.chain_trusted) ==> (o.verdict == "REFUSE");
  assert Contains(o.compliance_flags, "REVOCATION_STATUS_NOT_GOOD") == !revocation_good;
  assert (o.verdict == "ACCEPT") ==> o.alg_allowed;
}

// ---- witness: all eleven current fixture vectors, through the raw entry ----
// 1 accept-valid-signature-trusted-chain
// 2 refuse-revoked-cert
// 3 refuse-bad-signature
// 4 refuse-disallowed-algorithm (RS256 is outside the allowlist)
// 5 refuse-revocation-status-missing          (absent slot)
// 6 refuse-alg-missing                        (absent slot)
// 7 refuse-revocation-status-unknown
// 8 refuse-revocation-status-case-variant
// 9 refuse-revocation-status-empty-string
// 10 refuse-revocation-status-junk-string
// 11 refuse-cert-not-expired-null              (not the boolean true)

method Witness() returns (o1: Out, o2: Out, o3: Out, o4: Out, o5: Out, o6: Out, o7: Out, o8: Out, o9: Out, o10: Out, o11: Out)
{
  reveal VerdictOf();
  reveal Caveats();
  reveal Flags();
  o1 := TwinComputeFull(true, "Ed25519", true, true, true, true, true, true, true, "good");
  o2 := TwinComputeFull(true, "Ed25519", true, true, true, true, true, true, true, "revoked");
  o3 := TwinComputeFull(true, "Ed25519", false, false, true, true, true, true, true, "good");
  o4 := TwinComputeFull(true, "RS256", false, false, true, true, true, true, true, "good");
  o5 := TwinComputeFull(true, "Ed25519", true, true, true, true, true, true, false, "");
  o6 := TwinComputeFull(false, "", true, true, true, true, true, true, true, "good");
  o7 := TwinComputeFull(true, "Ed25519", true, true, true, true, true, true, true, "unknown");
  o8 := TwinComputeFull(true, "Ed25519", true, true, true, true, true, true, true, "REVOKED");
  o9 := TwinComputeFull(true, "Ed25519", true, true, true, true, true, true, true, "");
  o10 := TwinComputeFull(true, "Ed25519", true, true, true, true, true, true, true, "constructor");
  o11 := TwinComputeFull(true, "Ed25519", true, true, true, true, false, false, true, "good");

  assert o1.verdict == "ACCEPT";
  assert o1.caveats == ["signature verification is caller-attested"];
  assert o1.compliance_flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_VERIFIED"];

  assert o2.verdict == "REFUSE";
  assert o2.chain_trusted == false;
  assert o2.caveats == ["signature verification is caller-attested", "revocation status is not attested good", "trust chain untrusted"];
  assert o2.compliance_flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"];

  assert o3.verdict == "REFUSE";
  assert o3.signature_verified == false;
  assert o3.caveats == ["signature verification is caller-attested"];
  assert o3.compliance_flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED"];

  assert o4.verdict == "REFUSE";
  assert o4.alg_allowed == false;
  assert o4.caveats == ["signature verification is caller-attested", "requested alg is outside the declared allowlist"];
  assert o4.compliance_flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED"];

  assert o5.verdict == "REFUSE";
  assert o5.chain_trusted == false;
  assert o5.caveats == ["signature verification is caller-attested", "revocation status is not attested good", "trust chain untrusted"];
  assert o5.compliance_flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "REVOCATION_STATUS_NOT_GOOD", "CHAIN_NOT_TRUSTED"];

  assert o6.verdict == "REFUSE";
  assert o6.alg == NoText;
  assert o6.alg_allowed == false;
  assert o6.chain_trusted == true;
  assert o6.caveats == ["signature verification is caller-attested", "requested alg is outside the declared allowlist"];
  assert o6.compliance_flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "ALGORITHM_NOT_ALLOWED"];

  assert o7.verdict == "REFUSE";
  assert o7.caveats == ["signature verification is caller-attested", "revocation status is not attested good", "trust chain untrusted"];

  assert o8.verdict == "REFUSE";
  assert o8.caveats == ["signature verification is caller-attested", "revocation status is not attested good", "trust chain untrusted"];

  assert o9.verdict == "REFUSE";
  assert o9.caveats == ["signature verification is caller-attested", "revocation status is not attested good", "trust chain untrusted"];

  assert o10.verdict == "REFUSE";
  assert o10.caveats == ["signature verification is caller-attested", "revocation status is not attested good", "trust chain untrusted"];

  assert o11.verdict == "REFUSE";
  assert o11.chain_trusted == false;
  assert o11.caveats == ["signature verification is caller-attested", "trust chain untrusted"];
  assert o11.compliance_flags == ["CONTENT_CREDENTIAL_SIGNATURE_ASSESSED", "SIGNATURE_REFUSED", "CHAIN_NOT_TRUSTED"];
}
