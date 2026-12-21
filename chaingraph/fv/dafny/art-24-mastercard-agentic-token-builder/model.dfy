// Target: art-24-mastercard-agentic-token-builder
// Exact-rational twin. Driver resolves alias keys / truthiness / array shapes;
// the model decides only the level/kind ladder. See SPEC.md.

datatype Level = LError | LWarn | LInfo | LPass
datatype Kind = KInvalidScope | KNoAgent | KAgentBound | KNoMerchant | KMerchantAny | KMerchantScoped
             | KNoLimit | KPerTxnLimit | KTotalLimit | KNoExpiry | KExpiry | KVelocity | KNoVelocity | KInfoNote
datatype Finding = Finding(level: Level, kind: Kind)

function F(level: Level, kind: Kind): Finding { Finding(level, kind) }

function Findings(invalid: bool, agentTruthy: bool, merPresent: bool, merAny: bool,
                  ptl: bool, tot: bool, exp: bool, vel: bool): seq<Finding>
{
  if invalid then [F(LError, KInvalidScope)]
  else
    (if !agentTruthy then [F(LError, KNoAgent)] else [F(LPass, KAgentBound)]) +
    (if !merPresent then [F(LError, KNoMerchant)] else if merAny then [F(LWarn, KMerchantAny)] else [F(LPass, KMerchantScoped)]) +
    (if !ptl && !tot then [F(LError, KNoLimit)]
     else (if ptl then [F(LPass, KPerTxnLimit)] else []) + (if tot then [F(LPass, KTotalLimit)] else [])) +
    (if !exp then [F(LWarn, KNoExpiry)] else [F(LPass, KExpiry)]) +
    (if !vel then [F(LInfo, KNoVelocity)] else [F(LPass, KVelocity)]) +
    [F(LInfo, KInfoNote)]
}

function CountLevelAt(fs: seq<Finding>, lvl: Level, i: int): int
  requires 0 <= i <= |fs|
  decreases |fs| - i
{
  if i >= |fs| then 0 else (if fs[i].level == lvl then 1 else 0) + CountLevelAt(fs, lvl, i + 1)
}

function CountLevel(fs: seq<Finding>, lvl: Level): int { CountLevelAt(fs, lvl, 0) }

function ScoreOf(errors: int, warnings: int): real
{
  var s := 100 - 15 * errors - 4 * warnings;
  if s < 0 then 0.0 else if s > 100 then 100.0 else s as real
}

function VerdictOf(errors: int, warnings: int): seq<char>
{
  if errors > 0 then "unsafe" else if warnings > 0 then "advisory" else "safe"
}

function HasKindAt(fs: seq<Finding>, k: Kind, i: int): bool
  requires 0 <= i <= |fs|
  decreases |fs| - i
{
  if i >= |fs| then false else fs[i].kind == k || HasKindAt(fs, k, i + 1)
}

function HasKind(fs: seq<Finding>, k: Kind): bool { HasKindAt(fs, k, 0) }

function FlagsOf(fs: seq<Finding>, verdict: seq<char>): seq<seq<char>>
{
  ["AGENTIC_TOKEN_SCOPE_LINTED", "TOKEN_SCOPE_" + verdict] +
  (if HasKind(fs, KAgentBound) then ["HAS_AGENT_BINDING"] else []) +
  (if HasKind(fs, KMerchantScoped) then ["HAS_MERCHANT_SCOPE"] else []) +
  (if HasKind(fs, KPerTxnLimit) || HasKind(fs, KTotalLimit) then ["HAS_SPEND_LIMIT"] else []) +
  (if HasKind(fs, KExpiry) then ["HAS_EXPIRY"] else [])
}

datatype Out = Out(
  verdict: seq<char>, score: real, errors: int, warnings: int, passes: int,
  findings: seq<Finding>, compliance_flags: seq<seq<char>>
)

method TwinCompute(invalid: bool, agentTruthy: bool, merPresent: bool, merAny: bool, ptl: bool, tot: bool, exp: bool, vel: bool) returns (o: Out)
  // R1
  ensures o.findings == Findings(invalid, agentTruthy, merPresent, merAny, ptl, tot, exp, vel)
  // R2
  ensures o.errors == CountLevel(o.findings, LError)
  // R3
  ensures o.warnings == CountLevel(o.findings, LWarn)
  // R4
  ensures o.passes == CountLevel(o.findings, LPass)
  // R5
  ensures o.score == ScoreOf(o.errors, o.warnings)
  // R6
  ensures o.verdict == VerdictOf(o.errors, o.warnings)
  // R7
  ensures o.compliance_flags == FlagsOf(o.findings, o.verdict)
{
  var fs := Findings(invalid, agentTruthy, merPresent, merAny, ptl, tot, exp, vel);
  var e := CountLevel(fs, LError);
  var w := CountLevel(fs, LWarn);
  var p := CountLevel(fs, LPass);
  var sc := ScoreOf(e, w);
  var vd := VerdictOf(e, w);
  o := Out(vd, sc, e, w, p, fs, FlagsOf(fs, vd));
}

method TwinPostconditionConsumer(invalid: bool, agentTruthy: bool, merPresent: bool, merAny: bool, ptl: bool, tot: bool, exp: bool, vel: bool)
{
  var o := TwinCompute(invalid, agentTruthy, merPresent, merAny, ptl, tot, exp, vel);
  assert o.findings == Findings(invalid, agentTruthy, merPresent, merAny, ptl, tot, exp, vel);
  assert o.errors == CountLevel(o.findings, LError);
  assert o.warnings == CountLevel(o.findings, LWarn);
  assert o.passes == CountLevel(o.findings, LPass);
  assert o.score == ScoreOf(o.errors, o.warnings);
  assert o.verdict == VerdictOf(o.errors, o.warnings);
  assert o.compliance_flags == FlagsOf(o.findings, o.verdict);
}

method ConcreteConsumer()
{
  var a := TwinCompute(true, false, false, false, false, false, false, false);
  assert |a.findings| == 1 && a.findings[0] == F(LError, KInvalidScope);
  assert a.verdict == VerdictOf(a.errors, a.warnings) && a.score == ScoreOf(a.errors, a.warnings);

  var b := TwinCompute(false, true, true, false, true, true, true, true);
  assert |b.findings| == 7;
  assert b.verdict == VerdictOf(b.errors, b.warnings) && b.score == ScoreOf(b.errors, b.warnings);
}

// Everything below is additive. JVal is the JSON-like value the kernel reads.
// The driver converts types only; all alias, truthiness, shape and presence
// decisions live in these functions.
datatype JVal = JUndefined | JNull | JBool(b: bool) | JNum(n: real) | JStr(s: seq<char>)
             | JArr(xs: seq<JVal>) | JObj(ks: seq<seq<char>>, vs: seq<JVal>)

function jIndexOf(ks: seq<seq<char>>, k: seq<char>, i: int): int
  requires 0 <= i <= |ks|
  decreases |ks| - i
  ensures -1 <= jIndexOf(ks, k, i) < |ks|
{
  if i == |ks| then -1 else if ks[i] == k then i else jIndexOf(ks, k, i + 1)
}

function jFieldValueIn(ks: seq<seq<char>>, vs: seq<JVal>, k: seq<char>, i: int): JVal
  requires 0 <= i <= |ks|
  decreases |ks| - i
{
  if i == |ks| then JUndefined
  else if ks[i] == k then (if i < |vs| then vs[i] else JUndefined)
  else jFieldValueIn(ks, vs, k, i + 1)
}

function jFieldValue(o: JVal, k: seq<char>): JVal
{
  if o.JObj? then jFieldValueIn(o.ks, o.vs, k, 0) else JUndefined
}

function jLookup(o: JVal, keys: seq<seq<char>>): JVal
  decreases |keys|
{
  if |keys| == 0 then JUndefined
  else (var v := jFieldValue(o, keys[0]); if v.JUndefined? then jLookup(o, keys[1..]) else v)
}

function jsTruthy(v: JVal): bool
{
  if v.JBool? then v.b
  else if v.JNum? then v.n != 0.0
  else if v.JStr? then |v.s| > 0
  else if v.JArr? then true
  else if v.JObj? then true
  else false
}

function merAnyOf(v: JVal): bool
{
  (v.JStr? && (v.s == "any" || v.s == "*")) || (v.JArr? && |v.xs| == 0)
}

function scopeOf(pp: JVal, ts: JVal): JVal
{
  if ts.JUndefined? || ts.JNull? then pp else ts
}

function policyOf(o: JVal): JVal
{
  var cp := jLookup(o, ["consentPolicy", "consent_policy", "policy", "consent"]);
  if cp.JUndefined? then o else cp
}

function rawInvalidOf(scope: JVal): bool
{
  !scope.JObj?
}

function rawAgentTruthyOf(scope: JVal): bool
{
  jsTruthy(jLookup(scope, ["agentId", "agent_id", "agent"]))
}

function rawMerPresentOf(scope: JVal): bool
{
  !jLookup(scope, ["merchantScope", "merchants", "allowed_merchants", "merchant"]).JUndefined?
}

function rawMerAnyOf(scope: JVal): bool
{
  merAnyOf(jLookup(scope, ["merchantScope", "merchants", "allowed_merchants", "merchant"]))
}

function rawPtlOf(scope: JVal): bool
{
  !jLookup(policyOf(scope), ["perTransactionLimit", "txnLimit", "per_transaction_limit", "transactionLimit"]).JUndefined?
}

function rawTotOf(scope: JVal): bool
{
  !jLookup(policyOf(scope), ["totalLimit", "total_limit", "periodLimit", "maxAmount"]).JUndefined?
}

function rawExpOf(scope: JVal): bool
{
  !jLookup(policyOf(scope), ["expiresAt", "expiry", "exp", "valid_until", "expires"]).JUndefined?
}

function rawVelOf(scope: JVal): bool
{
  !jLookup(policyOf(scope), ["velocity", "frequency", "rateLimit"]).JUndefined?
}

function FindingsFromRaw(pp: JVal, ts: JVal): seq<Finding>
{
  var sc := scopeOf(pp, ts);
  Findings(rawInvalidOf(sc), rawAgentTruthyOf(sc), rawMerPresentOf(sc), rawMerAnyOf(sc),
           rawPtlOf(sc), rawTotOf(sc), rawExpOf(sc), rawVelOf(sc))
}

method TwinComputeRaw(rawPP: JVal, rawTokenScope: JVal) returns (o: Out)
  // SPEC R1
  ensures o.findings == FindingsFromRaw(rawPP, rawTokenScope)
  // SPEC R2
  ensures rawInvalidOf(scopeOf(rawPP, rawTokenScope)) ==> |o.findings| == 1
  // SPEC R3
  ensures o.errors == CountLevel(FindingsFromRaw(rawPP, rawTokenScope), LError)
  // SPEC R4
  ensures o.warnings == CountLevel(FindingsFromRaw(rawPP, rawTokenScope), LWarn)
  // SPEC R5
  ensures o.passes == CountLevel(FindingsFromRaw(rawPP, rawTokenScope), LPass)
  // SPEC R6
  ensures o.score == ScoreOf(o.errors, o.warnings)
  // SPEC R7
  ensures o.verdict == VerdictOf(o.errors, o.warnings)
  // SPEC R8
  ensures o.compliance_flags == FlagsOf(o.findings, o.verdict)
{
  var sc := scopeOf(rawPP, rawTokenScope);
  var invalid := rawInvalidOf(sc);
  var agentTruthy := rawAgentTruthyOf(sc);
  var merPresent := rawMerPresentOf(sc);
  var merAny := rawMerAnyOf(sc);
  var ptl := rawPtlOf(sc);
  var tot := rawTotOf(sc);
  var exp := rawExpOf(sc);
  var vel := rawVelOf(sc);
  o := TwinCompute(invalid, agentTruthy, merPresent, merAny, ptl, tot, exp, vel);
}

lemma ScopeFallbackLemma(pp: JVal, ts: JVal)
  ensures (ts.JUndefined? || ts.JNull?) ==> scopeOf(pp, ts) == pp
  ensures !(ts.JUndefined? || ts.JNull?) ==> scopeOf(pp, ts) == ts
{
}

method RawPostconditionConsumer(rawPP: JVal, rawTokenScope: JVal)
{
  var o := TwinComputeRaw(rawPP, rawTokenScope);
  assert o.findings == FindingsFromRaw(rawPP, rawTokenScope);
  assert rawInvalidOf(scopeOf(rawPP, rawTokenScope)) ==> |o.findings| == 1;
  assert o.errors == CountLevel(FindingsFromRaw(rawPP, rawTokenScope), LError);
  assert o.warnings == CountLevel(FindingsFromRaw(rawPP, rawTokenScope), LWarn);
  assert o.passes == CountLevel(FindingsFromRaw(rawPP, rawTokenScope), LPass);
  assert o.score == ScoreOf(o.errors, o.warnings);
  assert o.verdict == VerdictOf(o.errors, o.warnings);
  assert o.compliance_flags == FlagsOf(o.findings, o.verdict);
}

method RawConcreteConsumer()
{
  var ek: seq<seq<char>> := [];
  var ev: seq<JVal> := [];
  var empty := JObj(ek, ev);
  assert !rawInvalidOf(empty);
  assert !rawAgentTruthyOf(empty);
  assert !rawMerPresentOf(empty);
  assert !rawMerAnyOf(empty);
  assert !rawPtlOf(empty) && !rawTotOf(empty);
  assert !rawExpOf(empty) && !rawVelOf(empty);
  var e := TwinComputeRaw(empty, JUndefined);
  assert e.findings == FindingsFromRaw(empty, JUndefined);
  assert |e.findings| == 6;

  var k1: seq<seq<char>> := ["agentId", "merchantScope", "perTransactionLimit", "totalLimit", "expiresAt", "velocity"];
  var v1: seq<JVal> := [JStr("a-1"), JStr("m-1"), JNum(100.0), JNum(500.0), JStr("2027-01-01"), JStr("10/h")];
  var full := JObj(k1, v1);
  assert rawAgentTruthyOf(full);
  assert rawMerPresentOf(full) && !rawMerAnyOf(full);
  assert rawPtlOf(full) && rawTotOf(full);
  assert rawExpOf(full) && rawVelOf(full);
  var f := TwinComputeRaw(full, JUndefined);
  assert f.findings == FindingsFromRaw(full, JUndefined);
  assert |f.findings| == 7;

  var pol := JObj(["perTransactionLimit", "totalLimit", "expiresAt", "velocity"],
                  [JStr("p"), JStr("t"), JStr("e"), JStr("v")]);
  var scoped := JObj(["agentId", "merchantScope", "consentPolicy"], [JStr("a"), JStr("m"), pol]);
  assert policyOf(scoped) == pol;
  assert rawPtlOf(scoped) && rawTotOf(scoped) && rawExpOf(scoped) && rawVelOf(scoped);

  var inner := JObj(["agentId"], [JStr("a-inner")]);
  var wrapper := JObj(["token_scope"], [inner]);
  assert scopeOf(wrapper, inner) == inner;
  var g := TwinComputeRaw(wrapper, inner);
  assert g.findings == FindingsFromRaw(wrapper, inner);

  var star := JObj(["agentId", "merchants"], [JStr("a"), JStr("*")]);
  assert rawMerAnyOf(star);
  var nil: seq<JVal> := [];
  var zeroMer := JObj(["agentId", "merchantScope"], [JStr("a"), JArr(nil)]);
  assert rawMerAnyOf(zeroMer);
}
