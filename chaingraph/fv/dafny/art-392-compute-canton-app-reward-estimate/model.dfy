// Model of the app reward estimate over exact rationals.
// JSON values as the driver tags them. Numbers reach the model already exact.
datatype J = JU | JN | JB(b: bool) | JNum(x: real) | JS(s: seq<char>) | JA | JO

datatype Out = Out(
  out_of_domain: bool,
  protocol_version: seq<char>,
  confirmed_envelope_bytes: real,
  round_total_envelope_bytes: real,
  confirmed_share_of_traffic: real,
  round_total_mint_cc: real,
  app_reward_pool_share: real,
  app_reward_pool_cc: real,
  cc_reward_estimate: real,
  pool_share_source: seq<char>,
  disambiguation: seq<char>
)

const POOL_SOURCE: seq<char> := "CIP-0104 (approved 2026-02-12): featured-app markers removed, app rewards proportional to confirmed envelope bytes against the app-reward pool share of the minting curve. Published schedule: 62% at launch, rising to 69% at year 5 and 75% at year 10 -- this kernel never hard-codes a year-specific share; caller supplies the schedule point being estimated."
const DISAMBIGUATION: seq<char> := "Estimates one app provider's CC reward share for one round from confirmed traffic. For synchronizer traffic COST (the fee side, not the reward side), see compute_canton_traffic_cost (art-391)."

// Math.round(v * 1000000) / 1000000, over exact rationals.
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

function Round8(v: real): real { ((v * 100000000.0 + 0.5).Floor as real) / 100000000.0 }
predicate OutOfDomain(bytes: J, total: J, mint: J, share: J, version: J)
{
  Coerced(bytes) || Coerced(total) || Coerced(mint) || Coerced(share) || (Truthy(version) && !version.JS?)
}
function Version(v: J): seq<char> { if v.JS? then TrimRight(TrimLeft(v.s)) else [] }
function TrafficShare(bytes: J, total: J): real { if SafeNum(total, 0.0) > 0.0 then SafeNum(bytes, 0.0) / SafeNum(total, 0.0) else 0.0 }
function Pool(mint: J, share: J): real { SafeNum(mint, 0.0) * SafeNum(share, 0.62) }

// Rounding stays within half a unit of the exact value.
lemma Round6Bounds(v: real)
  ensures v - 0.0000005 < Round6(v) <= v + 0.0000005
{
  var m := (v * 1000000.0 + 0.5).Floor;
  assert m as real <= v * 1000000.0 + 0.5 < m as real + 1.0;
}

method TwinCompute(bytes: J, total: J, mint: J, share: J, version: J) returns (o: Out)
  ensures o.out_of_domain == OutOfDomain(bytes, total, mint, share, version)
  ensures o.protocol_version == Version(version)
  ensures o.confirmed_envelope_bytes == SafeNum(bytes, 0.0)
  ensures o.round_total_envelope_bytes == SafeNum(total, 0.0)
  ensures o.confirmed_share_of_traffic == Round8(TrafficShare(bytes, total))
  ensures SafeNum(total, 0.0) <= 0.0 ==> o.confirmed_share_of_traffic == 0.0 && o.cc_reward_estimate == 0.0
  ensures o.round_total_mint_cc == SafeNum(mint, 0.0)
  ensures o.app_reward_pool_share == SafeNum(share, 0.62)
  ensures o.app_reward_pool_cc == Round6(Pool(mint, share))
  ensures o.cc_reward_estimate == Round6(TrafficShare(bytes, total) * Pool(mint, share))
  ensures o.pool_share_source == POOL_SOURCE
  ensures o.disambiguation == DISAMBIGUATION
{
  Round6Bounds(Pool(mint, share));
  o := Out(OutOfDomain(bytes, total, mint, share, version), Version(version), SafeNum(bytes, 0.0), SafeNum(total, 0.0),
    Round8(TrafficShare(bytes, total)), SafeNum(mint, 0.0), SafeNum(share, 0.62), Round6(Pool(mint, share)),
    Round6(TrafficShare(bytes, total) * Pool(mint, share)), POOL_SOURCE, DISAMBIGUATION);
}

method TwinComputeFull(bytes: J, total: J, mint: J, share: J, version: J) returns (o: Out)
{
  o := TwinCompute(bytes, total, mint, share, version);
}

method AssertSpec(bytes: J, total: J, mint: J, share: J, version: J)
{
  var o := TwinCompute(bytes, total, mint, share, version);
  assert o.out_of_domain == OutOfDomain(bytes, total, mint, share, version);
  assert o.protocol_version == Version(version);
  assert o.confirmed_envelope_bytes == SafeNum(bytes, 0.0);
  assert o.round_total_envelope_bytes == SafeNum(total, 0.0);
  assert o.confirmed_share_of_traffic == Round8(TrafficShare(bytes, total));
  assert SafeNum(total, 0.0) <= 0.0 ==> o.confirmed_share_of_traffic == 0.0 && o.cc_reward_estimate == 0.0;
  assert o.round_total_mint_cc == SafeNum(mint, 0.0);
  assert o.app_reward_pool_share == SafeNum(share, 0.62);
  assert o.app_reward_pool_cc == Round6(Pool(mint, share));
  assert o.cc_reward_estimate == Round6(TrafficShare(bytes, total) * Pool(mint, share));
  assert o.pool_share_source == POOL_SOURCE;
  assert o.disambiguation == DISAMBIGUATION;
}

method Witness()
{
  var o := TwinCompute(JNum(1.0), JNum(4.0), JNum(100.0), JNum(0.5), JS("3.4"));
  assert o.confirmed_share_of_traffic == 0.25;
  assert o.app_reward_pool_cc == 50.0;
  assert o.cc_reward_estimate == 12.5;
  var z := TwinCompute(JNum(1.0), JU, JNum(100.0), JU, JU);
  assert z.cc_reward_estimate == 0.0 && z.app_reward_pool_cc == 62.0;
}
