// Model of compute(pp) for the blockchain quantum risk classifier: exposure
// tier, address-reuse risk, migration readiness and the echoed inputs.
// Each raw field arrives tagged. A number carries its exact value and its
// shortest decimal text, which is echoed back unchanged. Values for which the
// kernel's coercions or property lookups are not modelled are flagged out of
// domain: a null "chain", a string, array or object used as a percentage, an
// array or object used as scheme or asset type, a scheme naming an
// Object.prototype member, and non-finite numbers.

datatype JV = JUndef | JNull | JBool(b: bool) | JNum(r: real, lit: seq<char>) | JStr(s: seq<char>) | JOther

// Destructuring default: applies to undefined only.
function Dflt(v: JV, d: JV): JV { if v.JUndef? then d else v }

// Value of a percentage in a relational comparison against a number.
function Num(v: JV): real
{
  match v
  case JNum(r, _) => r
  case JBool(b) => if b then 1.0 else 0.0
  case _ => 0.0
}

// A field compared with === against string constants; non-strings match none.
function Text(v: JV): seq<char> { if v.JStr? then v.s else "" }

function Scheme(v: JV): seq<char> { Text(Dflt(v, JStr("ECDSA"))) }
function Roadmap(v: JV): seq<char> { Text(Dflt(v, JStr("none"))) }

predicate ProtoName(s: seq<char>)
{
  s == "constructor" || s == "toString" || s == "toLocaleString" || s == "valueOf" ||
  s == "hasOwnProperty" || s == "isPrototypeOf" || s == "propertyIsEnumerable" ||
  s == "__proto__" || s == "__defineGetter__" || s == "__defineSetter__" ||
  s == "__lookupGetter__" || s == "__lookupSetter__"
}

function OutsideModel(chainIsNull: bool, scheme: JV, exposed: JV, reuse: JV, assetType: JV): bool
{
  chainIsNull || scheme.JOther? || ProtoName(Scheme(scheme)) || exposed.JOther? || exposed.JStr? ||
  reuse.JOther? || reuse.JStr? || assetType.JOther?
}

function Note(pqc: bool): seq<char>
{
  if pqc then "ML-DSA signature scheme is post-quantum — no classical quantum risk. Verify implementation follows NIST FIPS 204 (Aug 2024)."
  else "DECISION-SUPPORT DRAFT. Exposure thresholds derived from Citi Digital Assets Research (May 2026) analysis approach — verify current publication. BIP-360 and chain-specific PQC proposals are evolving; verify current status at BIP tracker and respective chain governance forums."
}

// Canonical flattened roadmap lookup (kernel SCHEME_ROADMAP table verbatim;
// keys sorted alphabetically, key=value pairs joined by '|', unknown scheme -> "").
function RoadmapRef(scheme: seq<char>): seq<char>
{
  if scheme == "ECDSA" then "bitcoin=BIP-360 proposed|ethereum=EIP proposed|xrpl=roadmap discussed"
  else if scheme == "EdDSA" then "solana=no roadmap|xrpl=roadmap discussed"
  else if scheme == "Schnorr" then "bitcoin=BIP-360 proposed"
  else if scheme == "ML-DSA" then "status=already_pqc"
  else ""
}

method TwinCompute(chainIsNull: bool, schemeIn: JV, exposedIn: JV, reuseIn: JV, roadmapIn: JV, assetTypeIn: JV)
returns (tier: seq<char>, exposedPct: JV, reuseRisk: seq<char>, readiness: seq<char>,
         roadmapRefOut: seq<char>, assetTypeOut: JV, schemeOut: JV, reuseOut: JV,
         thrHigh: real, thrMedium: real, bip360: seq<char>, refVersion: seq<char>,
         pqc: bool, note: seq<char>, outOfDomain: bool)
  ensures Scheme(schemeIn) == "ML-DSA" ==> tier == "none" && reuseRisk == "low" && readiness == "complete"
  ensures Scheme(schemeIn) != "ML-DSA" && Num(exposedIn) >= 25.0 && Roadmap(roadmapIn) == "none" ==> tier == "critical"
  ensures Scheme(schemeIn) != "ML-DSA" && Num(exposedIn) >= 25.0 && Roadmap(roadmapIn) != "none" ==> tier == "high"
  ensures Scheme(schemeIn) != "ML-DSA" && Num(exposedIn) >= 10.0 && Num(exposedIn) < 25.0 ==> tier == "medium"
  ensures Scheme(schemeIn) != "ML-DSA" && Num(exposedIn) < 10.0 ==> tier == "low"
  ensures Scheme(schemeIn) != "ML-DSA" && Roadmap(roadmapIn) == "defined" ==> readiness == "roadmap_defined"
  ensures Scheme(schemeIn) != "ML-DSA" && Roadmap(roadmapIn) == "proposed" ==> readiness == "roadmap_proposed"
  ensures Scheme(schemeIn) != "ML-DSA" && Roadmap(roadmapIn) != "defined" && Roadmap(roadmapIn) != "proposed" ==> readiness == "no_roadmap"
  ensures Scheme(schemeIn) != "ML-DSA" && Num(reuseIn) > 30.0 ==> reuseRisk == "high"
  ensures Scheme(schemeIn) != "ML-DSA" && Num(reuseIn) > 10.0 && Num(reuseIn) <= 30.0 ==> reuseRisk == "medium"
  ensures Num(reuseIn) <= 10.0 && Scheme(schemeIn) != "ML-DSA" ==> reuseRisk == "low"
  ensures exposedPct == Dflt(exposedIn, JNum(0.0, "0"))
  ensures reuseOut == Dflt(reuseIn, JNum(0.0, "0"))
  ensures thrHigh == 25.0 && thrMedium == 10.0
  ensures bip360 == "proposed" && refVersion == "2026-06"
  ensures roadmapRefOut == RoadmapRef(Scheme(schemeIn))
{
  var scheme := Scheme(schemeIn);
  var roadmap := Roadmap(roadmapIn);
  var exposedPctIn := Num(exposedIn);
  var reusePctIn := Num(reuseIn);
  if scheme == "ML-DSA" {
    tier := "none";
    reuseRisk := "low";
    readiness := "complete";
  } else {
    tier := "low";
    if exposedPctIn >= 25.0 {
      if roadmap == "none" {
        tier := "critical";
      } else {
        tier := "high";
      }
    } else if exposedPctIn >= 10.0 {
      tier := "medium";
    }
    readiness := if roadmap == "defined" then "roadmap_defined" else if roadmap == "proposed" then "roadmap_proposed" else "no_roadmap";
    reuseRisk := if reusePctIn > 30.0 then "high" else if reusePctIn > 10.0 then "medium" else "low";
  }
  exposedPct := Dflt(exposedIn, JNum(0.0, "0"));
  reuseOut := Dflt(reuseIn, JNum(0.0, "0"));
  roadmapRefOut := RoadmapRef(scheme);
  assetTypeOut := Dflt(assetTypeIn, JStr("L1"));
  schemeOut := Dflt(schemeIn, JStr("ECDSA"));
  thrHigh := 25.0;
  thrMedium := 10.0;
  bip360 := "proposed";
  refVersion := "2026-06";
  pqc := scheme == "ML-DSA";
  note := Note(pqc);
  outOfDomain := OutsideModel(chainIsNull, schemeIn, exposedIn, reuseIn, assetTypeIn);
}

method TwinComputeFull(chainIsNull: bool, schemeIn: JV, exposedIn: JV, reuseIn: JV, roadmapIn: JV, assetTypeIn: JV)
returns (tier: seq<char>, exposedPct: JV, reuseRisk: seq<char>, readiness: seq<char>,
         roadmapRefOut: seq<char>, assetTypeOut: JV, schemeOut: JV, reuseOut: JV,
         thrHigh: real, thrMedium: real, bip360: seq<char>, refVersion: seq<char>,
         pqc: bool, note: seq<char>, outOfDomain: bool)
{
  tier, exposedPct, reuseRisk, readiness, roadmapRefOut, assetTypeOut, schemeOut, reuseOut, thrHigh, thrMedium, bip360, refVersion, pqc, note, outOfDomain := TwinCompute(chainIsNull, schemeIn, exposedIn, reuseIn, roadmapIn, assetTypeIn);
}

// Lemmas: claims from the band coverage.

lemma TierExhaustive(scheme: seq<char>, exposed: real)
requires scheme != "ML-DSA"
ensures exposed >= 25.0 || (exposed >= 10.0 && exposed < 25.0) || exposed < 10.0
{
  // Coverage: the three exposure bands partition the reals for classical schemes.
}

lemma ReuseBandExhaustive(reuse: real)
ensures reuse > 30.0 || (reuse > 10.0 && reuse <= 30.0) || reuse <= 10.0
{
  // Coverage: the three reuse bands partition the reals.
}

method AssertSpec(chainIsNull: bool, schemeIn: JV, exposedIn: JV, reuseIn: JV, roadmapIn: JV, assetTypeIn: JV)
{
  var tier, exposedPct, reuseRisk, readiness, roadmapRefOut, assetTypeOut, schemeOut, reuseOut, thrHigh, thrMedium, bip360, refVersion, pqc, note, outOfDomain
    := TwinCompute(chainIsNull, schemeIn, exposedIn, reuseIn, roadmapIn, assetTypeIn);
  assert Scheme(schemeIn) == "ML-DSA" ==> tier == "none" && reuseRisk == "low" && readiness == "complete";
  assert Scheme(schemeIn) != "ML-DSA" && Num(exposedIn) >= 25.0 && Roadmap(roadmapIn) == "none" ==> tier == "critical";
  assert Scheme(schemeIn) != "ML-DSA" && Num(exposedIn) >= 25.0 && Roadmap(roadmapIn) != "none" ==> tier == "high";
  assert Scheme(schemeIn) != "ML-DSA" && Num(exposedIn) >= 10.0 && Num(exposedIn) < 25.0 ==> tier == "medium";
  assert Scheme(schemeIn) != "ML-DSA" && Num(exposedIn) < 10.0 ==> tier == "low";
  assert Scheme(schemeIn) != "ML-DSA" && Roadmap(roadmapIn) == "defined" ==> readiness == "roadmap_defined";
  assert Scheme(schemeIn) != "ML-DSA" && Roadmap(roadmapIn) == "proposed" ==> readiness == "roadmap_proposed";
  assert Scheme(schemeIn) != "ML-DSA" && Roadmap(roadmapIn) != "defined" && Roadmap(roadmapIn) != "proposed" ==> readiness == "no_roadmap";
  assert Scheme(schemeIn) != "ML-DSA" && Num(reuseIn) > 30.0 ==> reuseRisk == "high";
  assert Scheme(schemeIn) != "ML-DSA" && Num(reuseIn) > 10.0 && Num(reuseIn) <= 30.0 ==> reuseRisk == "medium";
  assert Num(reuseIn) <= 10.0 && Scheme(schemeIn) != "ML-DSA" ==> reuseRisk == "low";
  assert exposedPct == Dflt(exposedIn, JNum(0.0, "0"));
  assert reuseOut == Dflt(reuseIn, JNum(0.0, "0"));
  assert thrHigh == 25.0 && thrMedium == 10.0;
  assert bip360 == "proposed" && refVersion == "2026-06";
  assert roadmapRefOut == RoadmapRef(Scheme(schemeIn));
}
