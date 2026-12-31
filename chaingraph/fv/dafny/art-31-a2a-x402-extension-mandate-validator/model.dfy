// Target: art-31-a2a-x402-extension-mandate-validator
// (Dafny repair round, 2026-12-12)
//
// Model of compute(pp)'s output_payload over exact values. Money amounts are
// real (exact rationals), counters are int, text is seq<char>, flags are bool.
// NO float types anywhere.
//
// SCOPE. TwinComputeFull takes the raw inputs of compute(pp) after safeJson
// conversion and performs every check, lookup, sum and decision itself, then
// calls TwinCompute with the decided values. The driver only converts JSON
// into these values and shapes the flat output record. Every case change and
// every whitespace trim is a decision and is made here in Dafny.
//
// Left out, and why:
//  - compliance_flags lives OUTSIDE output_payload, so it is not modelled.
//  - buildArtifact and execution_hash are outside compute(pp).
//  - Check notes are presentation text with interpolated values. The model
//    pins the check codes and statuses, which are the decided values.
//  - A JSON string for agent_card or payment_payload is parsed by the driver's
//    safeJson conversion, exactly as the kernel does; a bad string becomes
//    null and every check then decides from the null object in Dafny.
//  - parseFloat results that are NaN are passed as a tag plus 0.0; the
//    kernel's NaN comparisons become explicit tags decided here.
//
// lower(s) maps ASCII A-Z only. That is the complete case change the kernel
// can see on the public inputs for x402 URIs, networks and asset identifiers.
// trimJs(s) removes the JavaScript String.prototype.trim set at both ends.

const PASS: seq<char> := "pass"
const WARN: seq<char> := "warn"
const FAIL: seq<char> := "fail"
const EPS: real := 0.000000001
const USDC_LOW: seq<char> := "0x833589fcd6edb6e08f4c7c32d4f71b54bda02913"

function lowerChar(c: char): char
{
  if 'A' <= c && c <= 'Z' then (c as int + 32) as char else c
}

function lower(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else [lowerChar(s[0])] + lower(s[1..])
}

function jsSpace(c: char): bool
{
  var n := c as int;
  n == 9 || n == 10 || n == 11 || n == 12 || n == 13 || n == 32 ||
  n == 160 || n == 5760 || (n >= 8192 && n <= 8202) ||
  n == 8232 || n == 8233 || n == 8239 || n == 8287 ||
  n == 12288 || n == 65279
}

function {:fuel 8} trimJs(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if jsSpace(s[0]) then trimJs(s[1..])
  else if jsSpace(s[|s| - 1]) then trimJs(s[..(|s| - 1)])
  else s
}

datatype Check = Check(code: seq<char>, status: seq<char>)

datatype ExtRaw = ExtRaw(
  uri: seq<char>,
  uri_is_str: bool,
  params_is_obj: bool,
  pa_is_obj: bool,
  scope_kind: int,
  scope_len: int,
  pa_max_is_num: bool,
  pa_max: real,
  rail_is_obj: bool,
  rail_scheme: seq<char>,
  rail_scheme_truthy: bool,
  rail_network: seq<char>,
  rail_network_truthy: bool,
  rail_asset: seq<char>,
  rail_asset_truthy: bool
)

const DefaultExt: ExtRaw := ExtRaw("", false, false, false, 0, 0, false, 0.0,
  false, "", false, "", false, "", false)

datatype OptExt = NoExt | SomeExt(e: ExtRaw)

function extOf(o: OptExt): ExtRaw
{
  match o
  case NoExt => DefaultExt
  case SomeExt(e) => e
}

datatype PayRaw = PayRaw(
  present: bool,
  scheme: seq<char>,
  scheme_present: bool,
  network: seq<char>,
  network_present: bool,
  max_req_present: bool,
  resource_present: bool,
  payto_present: bool,
  asset: seq<char>,
  asset_present: bool,
  amt_is_num: bool,
  amt: real,
  mts_present: bool,
  mts_is_num: bool,
  mts: real
)

datatype CapRaw = CapRaw(
  amt_nan: bool,
  amt: real,
  asset_present: bool,
  asset: seq<char>
)

datatype Out = Out(
  verdict: seq<char>,
  pass_count: int,
  fail_count: int,
  warn_count: int,
  extension_declared: bool,
  scope_present: bool,
  rail_bound: bool,
  checks: seq<Check>
)

function {:fuel 8} containsX402(s: seq<char>): bool
  decreases |s|
{
  if |s| < 4 then false
  else if s[0..4] == "x402" then true
  else containsX402(s[1..])
}

function hasX402(e: ExtRaw): bool
{
  e.uri_is_str && containsX402(lower(e.uri))
}

function {:fuel 8} firstX402(exts: seq<ExtRaw>): OptExt
  decreases |exts|
{
  if |exts| == 0 then NoExt
  else if hasX402(exts[0]) then SomeExt(exts[0])
  else firstX402(exts[1..])
}

function foundOf(exts_array: bool, exts: seq<ExtRaw>): OptExt
{
  if exts_array then firstX402(exts) else NoExt
}

function scopeOk(kind: int, len: int): bool
{
  (kind == 1 || kind == 2) && len > 0
}

function scopeTruthy(kind: int, len: int): bool
{
  kind == 1 || (kind == 2 && len > 0)
}

function normAsset(a: seq<char>): seq<char>
{
  var t := trimJs(lower(a));
  if t == "usdc" then USDC_LOW else t
}

predicate assetEq(a: seq<char>, b: seq<char>)
{
  normAsset(a) == normAsset(b)
}

function st(b: bool): seq<char>
{
  if b then PASS else FAIL
}

function wt(b: bool): seq<char>
{
  if b then PASS else WARN
}

function schemeSt(exact: bool, truthy: bool): seq<char>
{
  if exact then PASS else (if truthy then WARN else FAIL)
}

function extChecks(exts_array: bool, exts: seq<ExtRaw>): seq<Check>
{
  if !exts_array then [Check("EXT-01", FAIL)]
  else if foundOf(true, exts) == NoExt then
    [Check("EXT-01", PASS), Check("EXT-02", FAIL)]
  else
    [Check("EXT-01", PASS), Check("EXT-02", PASS),
     Check("EXT-03", wt(extOf(foundOf(true, exts)).params_is_obj))]
}

function scopeChecks(exts_array: bool, exts: seq<ExtRaw>): seq<Check>
{
  if foundOf(exts_array, exts) == NoExt then [Check("SCOPE-00", FAIL)]
  else
    [Check("SCOPE-01", st(extOf(foundOf(exts_array, exts)).pa_is_obj)),
     Check("SCOPE-02", st(scopeOk(extOf(foundOf(exts_array, exts)).scope_kind, extOf(foundOf(exts_array, exts)).scope_len))),
     Check("SCOPE-03", wt(extOf(foundOf(exts_array, exts)).pa_max_is_num && extOf(foundOf(exts_array, exts)).pa_max > 0.0))]
}

function railChecks(exts_array: bool, exts: seq<ExtRaw>): seq<Check>
{
  if foundOf(exts_array, exts) == NoExt then [Check("RAIL-00", FAIL)]
  else if !extOf(foundOf(exts_array, exts)).rail_is_obj then [Check("RAIL-01", FAIL)]
  else
    [Check("RAIL-01", PASS),
     Check("RAIL-02", schemeSt(extOf(foundOf(exts_array, exts)).rail_scheme == "exact", extOf(foundOf(exts_array, exts)).rail_scheme_truthy)),
     Check("RAIL-03", st(extOf(foundOf(exts_array, exts)).rail_network_truthy)),
     Check("RAIL-04", st(extOf(foundOf(exts_array, exts)).rail_asset_truthy))]
}

function payChecks(pay: PayRaw): seq<Check>
{
  if !pay.present then [Check("PAY-F01", FAIL)]
  else
    [Check("PAY-F01", st(pay.scheme_present)),
     Check("PAY-F02", st(pay.network_present)),
     Check("PAY-F03", st(pay.max_req_present)),
     Check("PAY-F04", st(pay.resource_present)),
     Check("PAY-F05", st(pay.payto_present)),
     Check("PAY-F06", st(pay.asset_present)),
     Check("PAY-F07", wt(pay.scheme == "exact")),
     Check("PAY-F08", st(pay.amt_is_num && pay.amt > 0.0))]
    + (if pay.mts_present then [Check("PAY-F09", wt(pay.mts_is_num && pay.mts > 0.0))] else [])
}

function conChecks(exts_array: bool, exts: seq<ExtRaw>, pay: PayRaw, cap: CapRaw): seq<Check>
{
  [Check("CON-01", if !pay.amt_is_num then WARN
                   else if !cap.amt_nan && pay.amt <= cap.amt + EPS then PASS else FAIL),
   Check("CON-02", if !(cap.asset_present && pay.asset_present) then WARN
                   else if assetEq(pay.asset, cap.asset) then PASS else FAIL)]
  + (if foundOf(exts_array, exts) == NoExt || !extOf(foundOf(exts_array, exts)).rail_is_obj then []
     else if extOf(foundOf(exts_array, exts)).rail_asset_truthy && pay.asset_present then
       [Check("CON-03", if assetEq(pay.asset, extOf(foundOf(exts_array, exts)).rail_asset) then PASS else WARN)]
     else [])
  + (if foundOf(exts_array, exts) == NoExt || !extOf(foundOf(exts_array, exts)).rail_is_obj then []
     else if extOf(foundOf(exts_array, exts)).rail_network_truthy && pay.network_present then
       [Check("CON-04", if lower(extOf(foundOf(exts_array, exts)).rail_network) == lower(pay.network) then PASS else WARN)]
     else [])
}

function checksOf(exts_array: bool, exts: seq<ExtRaw>, pay: PayRaw, cap: CapRaw): seq<Check>
{
  extChecks(exts_array, exts) + scopeChecks(exts_array, exts) +
  railChecks(exts_array, exts) + payChecks(pay) + conChecks(exts_array, exts, pay, cap)
}

function {:fuel 8} countStatus(cs: seq<Check>, s: seq<char>): int
  decreases |cs|
{
  if |cs| == 0 then 0
  else (if cs[0].status == s then 1 else 0) + countStatus(cs[1..], s)
}

function {:fuel 8} passCount(cs: seq<Check>): int { countStatus(cs, PASS) }
function {:fuel 8} failCount(cs: seq<Check>): int { countStatus(cs, FAIL) }
function {:fuel 8} warnCount(cs: seq<Check>): int { countStatus(cs, WARN) }

lemma CountStatusNonneg(cs: seq<Check>, s: seq<char>)
  decreases |cs|
  ensures countStatus(cs, s) >= 0
{
  if |cs| != 0 {
    CountStatusNonneg(cs[1..], s);
  }
}

lemma LowerBasic()
  ensures lower("ABC") == "abc"
  ensures lower("aZ9") == "az9"
{
}

lemma TrimJsBasic()
  ensures trimJs("  usd ") == "usd"
  ensures trimJs("ABC") == "ABC"
{
  assert trimJs("  usd ") == "usd";
}

lemma JsSpaceSamples()
  ensures jsSpace((9 as char)) && jsSpace((32 as char)) && jsSpace((160 as char))
  ensures jsSpace((12288 as char)) && jsSpace((65279 as char)) && !jsSpace('x')
{
}

function extensionDeclared(exts_array: bool, exts: seq<ExtRaw>): bool
{
  foundOf(exts_array, exts) != NoExt
}

function scopePresent(exts_array: bool, exts: seq<ExtRaw>): bool
{
  if foundOf(exts_array, exts) == NoExt then false
  else extOf(foundOf(exts_array, exts)).pa_is_obj &&
       scopeTruthy(extOf(foundOf(exts_array, exts)).scope_kind, extOf(foundOf(exts_array, exts)).scope_len)
}

function railBound(exts_array: bool, exts: seq<ExtRaw>): bool
{
  foundOf(exts_array, exts) != NoExt && extOf(foundOf(exts_array, exts)).rail_is_obj
}

function verdictOf(f: int, w: int): seq<char>
{
  if f > 0 then FAIL else (if w > 0 then WARN else PASS)
}

// ---- the published contract ----

method TwinCompute(
  checks: seq<Check>,
  pass_count: int,
  fail_count: int,
  warn_count: int,
  extension_declared: bool,
  scope_present: bool,
  rail_bound: bool
) returns (o: Out)
  requires pass_count >= 0 && fail_count >= 0 && warn_count >= 0
  // SPEC S1
  ensures o.verdict == (if fail_count > 0 then "fail" else (if warn_count > 0 then "warn" else "pass"))
  // SPEC S2
  ensures o.pass_count == pass_count
  // SPEC S3
  ensures o.fail_count == fail_count
  // SPEC S4
  ensures o.warn_count == warn_count
  // SPEC S5
  ensures o.extension_declared == extension_declared
  // SPEC S6
  ensures o.scope_present == scope_present
  // SPEC S7
  ensures o.rail_bound == rail_bound
  // SPEC S8
  ensures o.checks == checks
  // SPEC S9
  ensures (o.verdict == "fail") == (fail_count > 0)
  // SPEC S10
  ensures (o.verdict == "warn") == (fail_count == 0 && warn_count > 0)
  // SPEC S11
  ensures (o.verdict == "pass") == (fail_count == 0 && warn_count == 0)
{
  var v: seq<char>;
  if fail_count > 0 {
    v := "fail";
  } else if warn_count > 0 {
    v := "warn";
  } else {
    v := "pass";
  }
  o := Out(v, pass_count, fail_count, warn_count, extension_declared, scope_present, rail_bound, checks);
}

// ---- raw-input entry point: every check, lookup, sum and decision ----

method TwinComputeFull(
  exts_array: bool,
  exts: seq<ExtRaw>,
  pay: PayRaw,
  cap: CapRaw
) returns (o: Out)
  // SPEC F1
  ensures o.checks == checksOf(exts_array, exts, pay, cap)
  // SPEC F2
  ensures o.pass_count == passCount(checksOf(exts_array, exts, pay, cap))
  // SPEC F3
  ensures o.fail_count == failCount(checksOf(exts_array, exts, pay, cap))
  // SPEC F4
  ensures o.warn_count == warnCount(checksOf(exts_array, exts, pay, cap))
  // SPEC F5
  ensures o.verdict == verdictOf(failCount(checksOf(exts_array, exts, pay, cap)), warnCount(checksOf(exts_array, exts, pay, cap)))
  // SPEC F6
  ensures o.extension_declared == extensionDeclared(exts_array, exts)
  // SPEC F7
  ensures o.scope_present == scopePresent(exts_array, exts)
  // SPEC F8
  ensures o.rail_bound == railBound(exts_array, exts)
{
  var cs := checksOf(exts_array, exts, pay, cap);
  var p := passCount(cs);
  var f := failCount(cs);
  var w := warnCount(cs);
  CountStatusNonneg(cs, PASS);
  CountStatusNonneg(cs, FAIL);
  CountStatusNonneg(cs, WARN);
  o := TwinCompute(cs, p, f, w, extensionDeclared(exts_array, exts), scopePresent(exts_array, exts), railBound(exts_array, exts));
}

// ---- assertion method ----

method AssertSpec(
  checks: seq<Check>,
  pass_count: int,
  fail_count: int,
  warn_count: int,
  extension_declared: bool,
  scope_present: bool,
  rail_bound: bool
)
  requires pass_count >= 0 && fail_count >= 0 && warn_count >= 0
{
  var o := TwinCompute(checks, pass_count, fail_count, warn_count, extension_declared, scope_present, rail_bound);
  assert o.verdict == (if fail_count > 0 then "fail" else (if warn_count > 0 then "warn" else "pass"));
  assert o.pass_count == pass_count;
  assert o.fail_count == fail_count;
  assert o.warn_count == warn_count;
  assert o.extension_declared == extension_declared;
  assert o.scope_present == scope_present;
  assert o.rail_bound == rail_bound;
  assert o.checks == checks;
  assert (o.verdict == "fail") == (fail_count > 0);
  assert (o.verdict == "warn") == (fail_count == 0 && warn_count > 0);
  assert (o.verdict == "pass") == (fail_count == 0 && warn_count == 0);
}

lemma ChecksOfAbsent()
  ensures checksOf(false, [],
    PayRaw(false, "", false, "", false, false, false, false, "", false,
      false, 0.0, false, false, 0.0),
    CapRaw(true, 0.0, false, "")) ==
    [Check("EXT-01", FAIL), Check("SCOPE-00", FAIL), Check("RAIL-00", FAIL),
     Check("PAY-F01", FAIL), Check("CON-01", WARN), Check("CON-02", WARN)]
{
}

// ---- witness: an absent-extension vector ----

method Witness()
{
  var p := PayRaw(false, "", false, "", false, false, false, false, "", false,
    false, 0.0, false, false, 0.0);
  var c := CapRaw(true, 0.0, false, "");
  ChecksOfAbsent();
  var o := TwinComputeFull(false, [], p, c);
  assert o.verdict == "fail";
  assert o.fail_count == 4;
  assert o.warn_count == 2;
  assert o.pass_count == 0;
  assert !o.extension_declared;
  assert !o.rail_bound && !o.scope_present;
}

