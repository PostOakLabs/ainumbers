// Model of the traffic-cost computation over exact rationals.
// JSON values as the driver tags them. Numbers reach the model already exact.
datatype J = JU | JN | JB(b: bool) | JNum(x: real) | JS(s: seq<char>) | JA | JO

datatype Out = Out(
  out_of_domain: bool,
  protocol_version: seq<char>,
  envelope_mb: real,
  rate_usd_per_mb: real,
  cc_usd_price: real,
  is_transfer_preapproval: bool,
  preapproval_age_days: real,
  free_period_applies: bool,
  free_period_days: int,
  effective_rate_usd_per_mb: real,
  usd_traffic_cost: real,
  cc_burned: real,
  rate_source: seq<char>,
  free_period_source: seq<char>,
  disambiguation: seq<char>
)

const RATE_SOURCE: seq<char> := "CIP-0084 (Tokenomics Committee authority): $60/MB, calibrated so a typical Canton Coin transfer costs approximately $1. Supersedes the earlier post-CIP-0042 ~$25/MB rate -- the rate moves under committee authority and is caller-supplied here, never hard-coded."
const FREE_SOURCE: seq<char> := "CIP-0119 (live since June 2026): transfer preapprovals get a free 90-day base duration before standard traffic cost applies."
const DISAMBIGUATION: seq<char> := "Computes synchronizer traffic economics for a single message/envelope. For settlement/counterparty structure validation on Canton, see diagnose_canton_readiness, validate_canton_dvp_atomicity, and validate_canton_party_allowlist -- those validate structure, this computes traffic cost."

// Math.round(v * 100) / 100 and the six-place form, over exact rationals.
function Round2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }
function Round6(v: real): real { ((v * 1000000.0 + 0.5).Floor as real) / 1000000.0 }

// Number(v) with a default for results that are not finite.
function SafeNum(v: J, d: real): real
{
  match v
  case JU => d
  case JN => 0.0
  case JB(b) => if b then 1.0 else 0.0
  case JNum(x) => x
  case JO => d
  case JS(_) => d
  case JA => d
}
// Text and lists are coerced by the tool in ways this model does not carry.
predicate Coerced(v: J) { v.JS? || v.JA? }
predicate Truthy(v: J)
{
  match v
  case JU => false
  case JN => false
  case JB(b) => b
  case JNum(x) => x != 0.0
  case JS(s) => s != []
  case JA => true
  case JO => true
}
predicate IsWs(c: char)
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c as int == 11 || c as int == 12 || c as int == 160 ||
  c as int == 5760 || (8192 <= c as int <= 8202) || c as int == 8232 || c as int == 8233 || c as int == 8239 ||
  c as int == 8287 || c as int == 12288 || c as int == 65279
}
function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWs(s[0]) then TrimLeft(s[1..]) else s
}
function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && IsWs(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}

predicate OutOfDomain(envelope: J, rate: J, price: J, version: J, age: J)
{
  Coerced(envelope) || Coerced(rate) || Coerced(price) || Coerced(age) || (Truthy(version) && !version.JS?)
}
function Version(v: J): seq<char> { if v.JS? then TrimRight(TrimLeft(v.s)) else [] }
predicate Free(preapproval: J, age: J) { Truthy(preapproval) && 0.0 <= SafeNum(age, 0.0) <= 90.0 }
function EffRate(preapproval: J, age: J, rate: J): real { if Free(preapproval, age) then 0.0 else SafeNum(rate, 60.0) }
function RawCost(envelope: J, preapproval: J, age: J, rate: J): real { SafeNum(envelope, 0.0) * EffRate(preapproval, age, rate) }
function RawBurn(raw: real, price: J): real { if SafeNum(price, 0.0) > 0.0 then raw / SafeNum(price, 0.0) else 0.0 }

// Rounding stays within half a unit of the exact value.
lemma Round2Bounds(v: real)
  ensures v - 0.005 < Round2(v) <= v + 0.005
{
  var m := (v * 100.0 + 0.5).Floor;
  assert m as real <= v * 100.0 + 0.5 < m as real + 1.0;
}

method TwinCompute(envelope: J, rate: J, price: J, version: J, preapproval: J, age: J) returns (o: Out)
  ensures o.out_of_domain == OutOfDomain(envelope, rate, price, version, age)
  ensures o.protocol_version == Version(version)
  ensures o.envelope_mb == Round6(SafeNum(envelope, 0.0))
  ensures o.rate_usd_per_mb == SafeNum(rate, 60.0)
  ensures o.cc_usd_price == SafeNum(price, 0.0)
  ensures o.is_transfer_preapproval == Truthy(preapproval)
  ensures o.preapproval_age_days == SafeNum(age, 0.0)
  ensures o.free_period_days == 90
  ensures o.free_period_applies == Free(preapproval, age)
  ensures o.effective_rate_usd_per_mb == (if o.free_period_applies then 0.0 else o.rate_usd_per_mb)
  ensures o.usd_traffic_cost == Round2(RawCost(envelope, preapproval, age, rate))
  ensures RawCost(envelope, preapproval, age, rate) - 0.005 < o.usd_traffic_cost <= RawCost(envelope, preapproval, age, rate) + 0.005
  ensures o.cc_burned == Round6(RawBurn(RawCost(envelope, preapproval, age, rate), price))
  ensures SafeNum(price, 0.0) <= 0.0 ==> o.cc_burned == 0.0
  ensures o.rate_source == RATE_SOURCE
  ensures o.free_period_source == FREE_SOURCE
  ensures o.disambiguation == DISAMBIGUATION
{
  var free := Free(preapproval, age);
  var eff := EffRate(preapproval, age, rate);
  var raw := SafeNum(envelope, 0.0) * eff;
  Round2Bounds(raw);
  o := Out(OutOfDomain(envelope, rate, price, version, age), Version(version), Round6(SafeNum(envelope, 0.0)),
    SafeNum(rate, 60.0), SafeNum(price, 0.0), Truthy(preapproval), SafeNum(age, 0.0), free, 90, eff,
    Round2(raw), Round6(RawBurn(raw, price)), RATE_SOURCE, FREE_SOURCE, DISAMBIGUATION);
}

method TwinComputeFull(envelope: J, rate: J, price: J, version: J, preapproval: J, age: J) returns (o: Out)
{
  o := TwinCompute(envelope, rate, price, version, preapproval, age);
}

method AssertSpec(envelope: J, rate: J, price: J, version: J, preapproval: J, age: J)
{
  var o := TwinCompute(envelope, rate, price, version, preapproval, age);
  assert o.out_of_domain == OutOfDomain(envelope, rate, price, version, age);
  assert o.protocol_version == Version(version);
  assert o.envelope_mb == Round6(SafeNum(envelope, 0.0));
  assert o.rate_usd_per_mb == SafeNum(rate, 60.0);
  assert o.cc_usd_price == SafeNum(price, 0.0);
  assert o.is_transfer_preapproval == Truthy(preapproval);
  assert o.preapproval_age_days == SafeNum(age, 0.0);
  assert o.free_period_days == 90;
  assert o.free_period_applies == Free(preapproval, age);
  assert o.effective_rate_usd_per_mb == (if o.free_period_applies then 0.0 else o.rate_usd_per_mb);
  assert o.usd_traffic_cost == Round2(RawCost(envelope, preapproval, age, rate));
  assert RawCost(envelope, preapproval, age, rate) - 0.005 < o.usd_traffic_cost <= RawCost(envelope, preapproval, age, rate) + 0.005;
  assert o.cc_burned == Round6(RawBurn(RawCost(envelope, preapproval, age, rate), price));
  assert SafeNum(price, 0.0) <= 0.0 ==> o.cc_burned == 0.0;
  assert o.rate_source == RATE_SOURCE;
  assert o.free_period_source == FREE_SOURCE;
  assert o.disambiguation == DISAMBIGUATION;
}

method Witness()
{
  var o := TwinCompute(JNum(2.0), JU, JNum(4.0), JS("3.4"), JB(false), JU);
  assert o.effective_rate_usd_per_mb == 60.0;
  assert o.usd_traffic_cost == 120.0;
  assert o.cc_burned == 30.0;
  var f := TwinCompute(JNum(2.0), JNum(60.0), JNum(0.0), JU, JB(true), JNum(90.0));
  assert f.free_period_applies;
  assert f.usd_traffic_cost == 0.0 && f.cc_burned == 0.0;
}
