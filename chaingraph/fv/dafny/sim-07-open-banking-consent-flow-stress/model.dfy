// Target: sim-07-open-banking-consent-flow-stress
// Model of compute(pp) over exact ints and reals. NO float types anywhere.
// Raw inputs arrive as (kind, decimal text): kind 0 is a JS number rendered by
// String(v), kind 1 is any other JS value. Dafny decides the defaults, the
// greater than 1 percent normalisation, the 10000 cap and every FSM branch.
// The LCG is the kernel's (Math.imul(1664525,s)+1013904223)>>>0 written as
// modular integer arithmetic; s / 2^32 is an exact real, so the comparisons
// against the probability rationals are exact.
// Verdict display strings use U+2014 and are presentation, so the verdict is a
// three value enum here and the driver shapes the display text. The toFixed(4)
// and toFixed(2) rounding of the two rates is not modeled; fixture ratios
// terminate exactly.

const MOD: int := 4294967296
const MULT: int := 1664525
const ADD: int := 1013904223
const CAP: int := 10000
const DEF_N: int := 2000
const DEF_SEED: int := 42

datatype Verdict = Critical | Warning | Compliant

datatype Out = Out(
  verdict: Verdict,
  success_rate: real,
  consents_active: int,
  consents_failed: int,
  consents_expired: int,
  consents_revoked: int,
  stage_redirect: int,
  stage_auth: int,
  stage_token: int,
  mean_fsm_steps: real,
  total_flows: int,
  regulatory_regime: seq<char>,
  sca_band: int,
  regime_band: int,
  auth_elevated: bool
)

function divR(x: real, d: real): real
{
  if d == 0.0 then 0.0 else x / d
}

function nextState(s: int): int
{
  (MULT * s + ADD) % MOD
}

function allDigits(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then true
  else if s[0] >= '0' && s[0] <= '9' then allDigits(s[1..])
  else false
}

function natOfDigitsAcc(s: seq<char>, acc: int): int
  requires allDigits(s)
  decreases |s|
{
  if |s| == 0 then acc
  else natOfDigitsAcc(s[1..], acc * 10 + ((s[0] as int) - ('0' as int)))
}

function natOfDigits(s: seq<char>): int
  requires allDigits(s)
{
  natOfDigitsAcc(s, 0)
}

function intVal(kind: int, txt: seq<char>, dflt: int): int
{
  if kind == 0 && |txt| > 0 && allDigits(txt) then
    var v := natOfDigits(txt);
    if v == 0 then dflt else v
  else dflt
}

function decAcc(s: seq<char>, whole: int, frac: int, scale: int, inFrac: bool, ok: bool): (int, int, int, bool)
  decreases |s|
{
  if |s| == 0 then (whole, frac, scale, ok)
  else
    var c := s[0];
    if c == '.' then
      if inFrac then (whole, frac, scale, false) else decAcc(s[1..], whole, frac, scale, true, ok)
    else if c >= '0' && c <= '9' then
      var d := (c as int) - ('0' as int);
      if inFrac then decAcc(s[1..], whole, frac * 10 + d, scale * 10, true, ok)
      else decAcc(s[1..], whole * 10 + d, frac, scale, false, ok)
    else (whole, frac, scale, false)
}

function decVal(kind: int, txt: seq<char>, dflt: real): real
{
  var p := decAcc(txt, 0, 0, 1, false, kind == 0);
  var v := (p.0 as real) + divR(p.1 as real, p.2 as real);
  if !p.3 || v == 0.0 then dflt else v
}

function clampedN(kind: int, txt: seq<char>): int
{
  var v := intVal(kind, txt, DEF_N);
  if v < 0 then 0 else (if v > CAP then CAP else v)
}

function startState(kind: int, txt: seq<char>): int
{
  var v := intVal(kind, txt, DEF_SEED);
  if v < 0 then 0 else v % MOD
}

function regimeRaw(kind: int, txt: seq<char>): seq<char>
{
  if kind == 0 then txt else ""
}

function regimeOf(regime: seq<char>): seq<char>
{
  if |regime| == 0 then "psd2" else regime
}

function verdictFor(sr: real): Verdict
{
  if sr < 0.90 then Critical else (if sr < 0.95 then Warning else Compliant)
}

function scaBandFor(sr: real): int
{
  if sr >= 0.95 then 2 else (if sr >= 0.90 then 1 else 0)
}

function regimeBandFor(regime: seq<char>): int
{
  if regime == "fapi2" then 0 else (if regime == "cdr" then 1 else 2)
}

lemma NextStateRange(s: int)
  requires 0 <= s < MOD
  ensures 0 <= nextState(s) < MOD
{
}

lemma RegimeBandStable(regime: seq<char>)
  ensures regimeBandFor(regime) == regimeBandFor(regimeOf(regime))
{
  if |regime| == 0 {
  } else {
  }
}

lemma NatStrOne(dflt: int)
  ensures intVal(0, "1", dflt) == 1
{
  assert allDigits("");
  assert "1"[1..] == "";
  assert allDigits("1");
  assert natOfDigits("1") == 1;
}

method TwinCompute(
  n: int, regime: seq<char>,
  cActive: int, cFailed: int, cExpired: int, cRevoked: int,
  fRedir: int, fAuth: int, fToken: int, totalSteps: int
) returns (o: Out)
  // SPEC S1
  ensures o.total_flows == n
  // SPEC S2
  ensures o.consents_active == cActive
  // SPEC S3
  ensures o.consents_failed == cFailed
  // SPEC S4
  ensures o.consents_expired == cExpired
  // SPEC S5
  ensures o.consents_revoked == cRevoked
  // SPEC S6
  ensures o.stage_redirect == fRedir
  // SPEC S7
  ensures o.stage_auth == fAuth
  // SPEC S8
  ensures o.stage_token == fToken
  // SPEC S9
  ensures o.success_rate == divR(cActive as real, n as real)
  // SPEC S10
  ensures o.mean_fsm_steps == divR(totalSteps as real, n as real)
  // SPEC S11
  ensures o.verdict == verdictFor(divR(cActive as real, n as real))
  // SPEC S12
  ensures o.regulatory_regime == regimeOf(regime)
  // SPEC S13
  ensures o.sca_band == scaBandFor(divR(cActive as real, n as real))
  // SPEC S14
  ensures o.regime_band == regimeBandFor(regime)
  // SPEC S15
  ensures o.auth_elevated == (divR(fAuth as real, n as real) > 0.10)
{
  var sr := divR(cActive as real, n as real);
  var ms := divR(totalSteps as real, n as real);
  o := Out(verdictFor(sr), sr, cActive, cFailed, cExpired, cRevoked,
    fRedir, fAuth, fToken, ms, n, regimeOf(regime),
    scaBandFor(sr), regimeBandFor(regime), divR(fAuth as real, n as real) > 0.10);
}

method TwinComputeFull(
  nKind: int, nTxt: seq<char>, seedKind: int, seedTxt: seq<char>,
  regimeKind: int, regimeTxt: seq<char>,
  rKind: int, rTxt: seq<char>, aKind: int, aTxt: seq<char>,
  tKind: int, tTxt: seq<char>, eKind: int, eTxt: seq<char>,
  vKind: int, vTxt: seq<char>
) returns (o: Out)
  ensures o.total_flows == clampedN(nKind, nTxt)
  ensures o.regulatory_regime == regimeOf(regimeRaw(regimeKind, regimeTxt))
  ensures o.consents_active + o.consents_failed + o.consents_expired + o.consents_revoked == o.total_flows
  ensures o.stage_redirect + o.stage_auth + o.stage_token == o.consents_failed
  ensures o.success_rate == divR(o.consents_active as real, o.total_flows as real)
  ensures o.verdict == verdictFor(o.success_rate)
  ensures o.sca_band == scaBandFor(o.success_rate)
  ensures o.regime_band == regimeBandFor(o.regulatory_regime)
{
  var n: int := clampedN(nKind, nTxt);
  var s: int := startState(seedKind, seedTxt);
  var regime: seq<char> := regimeRaw(regimeKind, regimeTxt);

  var rawR := decVal(rKind, rTxt, 0.03);
  var rawA := decVal(aKind, aTxt, 0.08);
  var rawT := decVal(tKind, tTxt, 0.02);
  var rawE := decVal(eKind, eTxt, 0.05);
  var rawV := decVal(vKind, vTxt, 0.04);
  var rFail := if rawR > 1.0 then divR(rawR, 100.0) else rawR;
  var aFail := if rawA > 1.0 then divR(rawA, 100.0) else rawA;
  var tFail := if rawT > 1.0 then divR(rawT, 100.0) else rawT;
  var expP := if rawE > 1.0 then divR(rawE, 100.0) else rawE;
  var revP := if rawV > 1.0 then divR(rawV, 100.0) else rawV;

  var i: int := 0;
  var cActive: int := 0;
  var cFailed: int := 0;
  var cExpired: int := 0;
  var cRevoked: int := 0;
  var fRedir: int := 0;
  var fAuth: int := 0;
  var fToken: int := 0;
  var totalSteps: int := 0;

  while i < n
    invariant 0 <= i <= n
    invariant 0 <= s < MOD
    invariant cActive >= 0 && cFailed >= 0 && cExpired >= 0 && cRevoked >= 0
    invariant fRedir >= 0 && fAuth >= 0 && fToken >= 0 && totalSteps >= 0
    invariant cActive + cFailed + cExpired + cRevoked == i
    invariant fRedir + fAuth + fToken == cFailed
    invariant totalSteps == 5 * (cActive + cExpired + cRevoked)
    decreases n - i
  {
    NextStateRange(s);
    var ns := nextState(s);
    s := ns;
    if divR(ns as real, 4294967296.0) < rFail {
      fRedir := fRedir + 1;
      cFailed := cFailed + 1;
    } else {
      var ns2 := nextState(s);
      s := ns2;
      if divR(ns2 as real, 4294967296.0) < aFail {
        fAuth := fAuth + 1;
        cFailed := cFailed + 1;
      } else {
        var ns3 := nextState(s);
        s := ns3;
        if divR(ns3 as real, 4294967296.0) < tFail {
          fToken := fToken + 1;
          cFailed := cFailed + 1;
        } else {
          var ns4 := nextState(s);
          s := ns4;
          if divR(ns4 as real, 4294967296.0) < expP {
            cExpired := cExpired + 1;
            totalSteps := totalSteps + 5;
          } else {
            var ns5 := nextState(s);
            s := ns5;
            if divR(ns5 as real, 4294967296.0) < revP {
              cRevoked := cRevoked + 1;
              totalSteps := totalSteps + 5;
            } else {
              cActive := cActive + 1;
              totalSteps := totalSteps + 5;
            }
          }
        }
      }
    }
    i := i + 1;
  }

  RegimeBandStable(regime);
  o := TwinCompute(n, regime, cActive, cFailed, cExpired, cRevoked,
    fRedir, fAuth, fToken, totalSteps);
}

method AssertSpec(
  n: int, regime: seq<char>,
  cActive: int, cFailed: int, cExpired: int, cRevoked: int,
  fRedir: int, fAuth: int, fToken: int, totalSteps: int
)
{
  var o := TwinCompute(n, regime, cActive, cFailed, cExpired, cRevoked,
    fRedir, fAuth, fToken, totalSteps);
  assert o.total_flows == n;
  assert o.consents_active == cActive;
  assert o.consents_failed == cFailed;
  assert o.consents_expired == cExpired;
  assert o.consents_revoked == cRevoked;
  assert o.stage_redirect == fRedir;
  assert o.stage_auth == fAuth;
  assert o.stage_token == fToken;
  assert o.success_rate == divR(cActive as real, n as real);
  assert o.mean_fsm_steps == divR(totalSteps as real, n as real);
  assert o.verdict == verdictFor(divR(cActive as real, n as real));
  assert o.regulatory_regime == regimeOf(regime);
  assert o.sca_band == scaBandFor(divR(cActive as real, n as real));
  assert o.regime_band == regimeBandFor(regime);
  assert o.auth_elevated == (divR(fAuth as real, n as real) > 0.10);
}

method Witness()
{
  NatStrOne(DEF_N);
  NatStrOne(DEF_SEED);
  var o := TwinComputeFull(
    0, "1", 0, "1", 0, "psd2",
    0, "100", 0, "0", 0, "0", 0, "0", 0, "0"
  );
  assert o.total_flows == 1;
  assert o.regulatory_regime == "psd2";
  assert o.consents_active + o.consents_failed + o.consents_expired + o.consents_revoked == 1;
  assert o.stage_redirect + o.stage_auth + o.stage_token == o.consents_failed;
  assert o.verdict == verdictFor(o.success_rate);
  assert o.regime_band == 2;
}
