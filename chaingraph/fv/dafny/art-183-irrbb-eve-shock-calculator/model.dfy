// Target: art-183-irrbb-eve-shock-calculator
// (Dafny new-kernel batch, 2026-12-12)
//
// Model of compute(pp)'s output_payload over exact real values. Strings are
// seq<char>, money/rates are real, flags are bool, the currency table and the
// bucket list are seq<seq<char>> constants. NO float types anywhere.
//
// SCOPE. The six repricing buckets are a bounded case: the kernel reads exactly
// the six keys of BUCKETS and ignores any other key. The six gaps are passed as
// real values, already carrying the kernel's g() coercion (Number.isFinite(
// Number(v)) ? Number(v) : 0); the public vectors carry JSON numbers. The
// currency is the trimmed, upper-cased string; the model decides the Table 2
// lookup, the caller-declared fallback and the refusal. The exponential is the
// kernel's 60-term Taylor series for e^(t/4), evaluated in exact reals; the
// kernel's double rounding is not modelled, only the exact value and its
// half-up-to-cent rounding.
//
// Left out, and why: compliance_flags lives OUTSIDE output_payload and is not
// twin-compared; buildArtifact/execution_hash/chain metadata are outside
// compute(pp); the refusal branch returns a shorter payload, so the twin compare
// is limited to the field present in every vector (currency).

const X: real := 4.0
const TERMS: nat := 60

const MID0: real := 0.04
const MID1: real := 0.5
const MID2: real := 2.0
const MID3: real := 4.0
const MID4: real := 7.5
const MID5: real := 15.0

const BUCKET_KEYS: seq<seq<char>> := [
  "on_1m", "m1_y1", "y1_y3", "y3_y5", "y5_y10", "y10_plus"
]

const SUPPORTED: seq<seq<char>> := [
  "ARS", "AUD", "BRL", "CAD", "CHF", "CNY", "EUR", "GBP", "HKD", "IDR",
  "INR", "JPY", "KRW", "MXN", "RUB", "SAR", "SEK", "SGD", "TRY", "USD", "ZAR"
]

const REFUSAL_REASON: seq<char> :=
  "currency not in BCBS SRP31.90 Table 2 and no declared_shock_sizes_bps {parallel, short, long} given"

const TABLE_2_SOURCE: seq<char> := "BCBS_SRP31_TABLE_2"
const CALLER_DECLARED_SOURCE: seq<char> := "CALLER_DECLARED"

datatype Sizes = Sizes(par_bps: real, short_bps: real, long_bps: real)

datatype Resolution = Resolution(found: bool, par_bps: real, short_bps: real, long_bps: real)

datatype WorstRes = WorstRes(scenario: seq<char>, delta: real)

datatype Out = Out(
  refused: bool,
  refusal_reason: seq<char>,
  supported_currencies: seq<seq<char>>,
  currency: seq<char>,
  buckets_used: seq<seq<char>>,
  shock_sizes_bps: Sizes,
  shock_size_source: seq<char>,
  reference_parallel_shock_bps: real,
  total_net_gap: real,
  delta_parallel_up: real,
  delta_parallel_down: real,
  delta_short_up: real,
  delta_short_down: real,
  delta_steepener: real,
  delta_flattener: real,
  worst_scenario: seq<char>,
  worst_delta_eve: real
)

// ---- arithmetic helpers (every division is guarded) ----

function DivR(x: real, d: real): real
{
  if d == 0.0 then 0.0 else x / d
}

// JS Math.round(v * 100) / 100 as an exact real: floor(v*100 + 0.5) / 100.
function RoundCents(x: real): real
{
  DivR((100.0 * x + 0.5).Floor as real, 100.0)
}

// ---- BCBS SRP31.90 Table 2, [parallel, short, long] bp ----

function TableSizes(cur: seq<char>): Sizes
{
  if cur == "ARS" then Sizes(400.0, 500.0, 300.0)
  else if cur == "AUD" then Sizes(350.0, 425.0, 300.0)
  else if cur == "BRL" then Sizes(400.0, 500.0, 300.0)
  else if cur == "CAD" then Sizes(200.0, 275.0, 175.0)
  else if cur == "CHF" then Sizes(175.0, 250.0, 200.0)
  else if cur == "CNY" then Sizes(225.0, 300.0, 150.0)
  else if cur == "EUR" then Sizes(225.0, 350.0, 200.0)
  else if cur == "GBP" then Sizes(275.0, 425.0, 250.0)
  else if cur == "HKD" then Sizes(225.0, 375.0, 200.0)
  else if cur == "IDR" then Sizes(400.0, 500.0, 300.0)
  else if cur == "INR" then Sizes(325.0, 475.0, 225.0)
  else if cur == "JPY" then Sizes(100.0, 100.0, 100.0)
  else if cur == "KRW" then Sizes(225.0, 350.0, 225.0)
  else if cur == "MXN" then Sizes(400.0, 500.0, 200.0)
  else if cur == "RUB" then Sizes(400.0, 500.0, 300.0)
  else if cur == "SAR" then Sizes(275.0, 375.0, 250.0)
  else if cur == "SEK" then Sizes(275.0, 425.0, 200.0)
  else if cur == "SGD" then Sizes(175.0, 250.0, 225.0)
  else if cur == "TRY" then Sizes(400.0, 500.0, 300.0)
  else if cur == "USD" then Sizes(200.0, 300.0, 225.0)
  else if cur == "ZAR" then Sizes(325.0, 500.0, 300.0)
  else Sizes(0.0, 0.0, 0.0)
}

function IsTable(cur: seq<char>): bool
{
  TableSizes(cur) != Sizes(0.0, 0.0, 0.0)
}

// The kernel's size resolution: Table 2 wins; otherwise a caller-declared
// triple of finite positive numbers; otherwise refusal.
function Resolve(cur: seq<char>, dpresent: bool, dp: real, ds: real, dl: real): Resolution
{
  if IsTable(cur) then Resolution(true, TableSizes(cur).par_bps, TableSizes(cur).short_bps, TableSizes(cur).long_bps)
  else if dpresent && dp > 0.0 && ds > 0.0 && dl > 0.0 then Resolution(true, dp, ds, dl)
  else Resolution(false, 0.0, 0.0, 0.0)
}

function Resolved(cur: seq<char>, dpresent: bool, dp: real, ds: real, dl: real): bool
{
  Resolve(cur, dpresent, dp, ds, dl).found
}

function ResSz(cur: seq<char>, dpresent: bool, dp: real, ds: real, dl: real): Sizes
{
  Sizes(Resolve(cur, dpresent, dp, ds, dl).par_bps,
        Resolve(cur, dpresent, dp, ds, dl).short_bps,
        Resolve(cur, dpresent, dp, ds, dl).long_bps)
}

function SourceOf(cur: seq<char>, dpresent: bool, dp: real, ds: real, dl: real): seq<char>
{
  if IsTable(cur) then TABLE_2_SOURCE
  else if dpresent && dp > 0.0 && ds > 0.0 && dl > 0.0 then CALLER_DECLARED_SOURCE
  else ""
}

// The resolution decision is exactly Table 2 or a valid caller-declared triple.
lemma ResolvedCases(cur: seq<char>, dpresent: bool, dp: real, ds: real, dl: real)
  ensures Resolved(cur, dpresent, dp, ds, dl) ==>
    (IsTable(cur) || (dpresent && dp > 0.0 && ds > 0.0 && dl > 0.0))
{
  if Resolved(cur, dpresent, dp, ds, dl) {
  } else {
  }
}

// ---- SRP31.91 exponential short/long shapes (x = 4) ----

// e^y as the sum of the first TERMS+1 Taylor terms, exact in real.
function ExpTaylor(y: real, n: nat): real
  decreases n
{
  if n == 0 then 1.0 else ExpTaylor(y, n-1) + DivR(PowT(y, n), FactT(n))
}

function FactT(n: nat): real
  decreases n
{
  if n == 0 then 1.0 else FactT(n-1) * (n as real)
}

function PowT(y: real, n: nat): real
  decreases n
{
  if n == 0 then 1.0 else PowT(y, n-1) * y
}

function ShortScalar(mid: real): real
{
  DivR(1.0, ExpTaylor(mid / X, TERMS))
}

function ShortPart(sz: Sizes, mid: real): real
{
  sz.short_bps * ShortScalar(mid)
}

function LongPart(sz: Sizes, mid: real): real
{
  sz.long_bps * (1.0 - ShortScalar(mid))
}

function ShockBps(scenario: seq<char>, mid: real, sz: Sizes): real
{
  if scenario == "parallel_up" then sz.par_bps
  else if scenario == "parallel_down" then -sz.par_bps
  else if scenario == "short_up" then ShortPart(sz, mid)
  else if scenario == "short_down" then -ShortPart(sz, mid)
  else if scenario == "steepener" then -0.65 * ShortPart(sz, mid) + 0.9 * LongPart(sz, mid)
  else if scenario == "flattener" then 0.8 * ShortPart(sz, mid) - 0.6 * LongPart(sz, mid)
  else 0.0
}

// DeltaEVE_scenario = -sum(net_gap_b * midpoint_b * shock_bps_b / 10000).
function DeltaEve(scenario: seq<char>, sz: Sizes,
  g0: real, g1: real, g2: real, g3: real, g4: real, g5: real): real
{
  DivR(-(g0 * MID0 * ShockBps(scenario, MID0, sz)
       + g1 * MID1 * ShockBps(scenario, MID1, sz)
       + g2 * MID2 * ShockBps(scenario, MID2, sz)
       + g3 * MID3 * ShockBps(scenario, MID3, sz)
       + g4 * MID4 * ShockBps(scenario, MID4, sz)
       + g5 * MID5 * ShockBps(scenario, MID5, sz)), 10000.0)
}

function TotalGap(g0: real, g1: real, g2: real, g3: real, g4: real, g5: real): real
{
  g0 + g1 + g2 + g3 + g4 + g5
}

// Strict first minimum over the fixed scenario order; the first minimum wins.
function Pick(i: nat, d0: real, d1: real, d2: real, d3: real, d4: real, d5: real): real
{
  if i == 0 then d0
  else if i == 1 then d1
  else if i == 2 then d2
  else if i == 3 then d3
  else if i == 4 then d4
  else d5
}

function PickName(i: nat): seq<char>
{
  if i == 0 then "parallel_up"
  else if i == 1 then "parallel_down"
  else if i == 2 then "short_up"
  else if i == 3 then "short_down"
  else if i == 4 then "steepener"
  else "flattener"
}

function FoldWorst(i: nat, cur: nat,
  d0: real, d1: real, d2: real, d3: real, d4: real, d5: real): nat
  decreases 6 - i
{
  if i >= 6 then cur
  else if Pick(i, d0, d1, d2, d3, d4, d5) < Pick(cur, d0, d1, d2, d3, d4, d5)
    then FoldWorst(i+1, i, d0, d1, d2, d3, d4, d5)
  else FoldWorst(i+1, cur, d0, d1, d2, d3, d4, d5)
}

function Worst(d0: real, d1: real, d2: real, d3: real, d4: real, d5: real): WorstRes
{
  WorstRes(PickName(FoldWorst(1, 0, d0, d1, d2, d3, d4, d5)),
    Pick(FoldWorst(1, 0, d0, d1, d2, d3, d4, d5), d0, d1, d2, d3, d4, d5))
}

// Rounded delta for one scenario, with the size resolution folded in.
function RD(scenario: seq<char>, cur: seq<char>, dpresent: bool,
  dpar: real, dshort: real, dlong: real,
  g0: real, g1: real, g2: real, g3: real, g4: real, g5: real): real
{
  RoundCents(DeltaEve(scenario, ResSz(cur, dpresent, dpar, dshort, dlong), g0, g1, g2, g3, g4, g5))
}

// The six rounded deltas and the first-minimum worst case, folded once.
function WorstRD(cur: seq<char>, dpresent: bool,
  dpar: real, dshort: real, dlong: real,
  g0: real, g1: real, g2: real, g3: real, g4: real, g5: real): WorstRes
{
  Worst(
    RD("parallel_up", cur, dpresent, dpar, dshort, dlong, g0, g1, g2, g3, g4, g5),
    RD("parallel_down", cur, dpresent, dpar, dshort, dlong, g0, g1, g2, g3, g4, g5),
    RD("short_up", cur, dpresent, dpar, dshort, dlong, g0, g1, g2, g3, g4, g5),
    RD("short_down", cur, dpresent, dpar, dshort, dlong, g0, g1, g2, g3, g4, g5),
    RD("steepener", cur, dpresent, dpar, dshort, dlong, g0, g1, g2, g3, g4, g5),
    RD("flattener", cur, dpresent, dpar, dshort, dlong, g0, g1, g2, g3, g4, g5)
  )
}

// ---- the published contract ----

// TwinCompute takes the DECISION values already computed by TwinComputeFull and
// returns the output record. Its ensures are exact equalities on those values
// plus the refusal-shape implications; a weakened right-hand side that replaces
// a decision by a constant no longer follows for every input.

method TwinCompute(
  currency: seq<char>,
  buckets_used: seq<seq<char>>,
  sizes: Sizes,
  size_source: seq<char>,
  total_net_gap: real,
  d_parallel_up: real,
  d_parallel_down: real,
  d_short_up: real,
  d_short_down: real,
  d_steepener: real,
  d_flattener: real,
  worst_scenario: seq<char>,
  worst_delta_eve: real,
  refused: bool,
  refusal_reason: seq<char>,
  supported_currencies: seq<seq<char>>
) returns (o: Out)
  // SPEC S1
  ensures o.refused == refused
  // SPEC S2
  ensures o.refusal_reason == (if refused then refusal_reason else "")
  // SPEC S3
  ensures o.supported_currencies == (if refused then supported_currencies else [])
  // SPEC S4
  ensures o.currency == currency
  // SPEC S5
  ensures o.buckets_used == buckets_used
  // SPEC S6
  ensures o.shock_sizes_bps == sizes
  // SPEC S7
  ensures o.shock_size_source == size_source
  // SPEC S8
  ensures o.reference_parallel_shock_bps == sizes.par_bps
  // SPEC S9
  ensures o.total_net_gap == total_net_gap
  // SPEC S10
  ensures o.delta_parallel_up == d_parallel_up
  // SPEC S11
  ensures o.delta_parallel_down == d_parallel_down
  // SPEC S12
  ensures o.delta_short_up == d_short_up
  // SPEC S13
  ensures o.delta_short_down == d_short_down
  // SPEC S14
  ensures o.delta_steepener == d_steepener
  // SPEC S15
  ensures o.delta_flattener == d_flattener
  // SPEC S16
  ensures o.worst_scenario == worst_scenario
  // SPEC S17
  ensures o.worst_delta_eve == worst_delta_eve
  // SPEC S18
  ensures (o.refused == false) ==> (o.refusal_reason == "" && o.supported_currencies == [])
  // SPEC S19
  ensures (o.refused == true) ==> (o.refusal_reason == refusal_reason && o.supported_currencies == supported_currencies)
{
  var rr := if refused then refusal_reason else "";
  var sc := if refused then supported_currencies else [];
  o := Out(refused, rr, sc, currency, buckets_used, sizes, size_source,
    sizes.par_bps, total_net_gap, d_parallel_up, d_parallel_down, d_short_up,
    d_short_down, d_steepener, d_flattener, worst_scenario, worst_delta_eve);
}

// ---- the raw-input entry point: every lookup, test, sum and decision ----

method TwinComputeFull(
  currency: seq<char>,
  g0: real, g1: real, g2: real, g3: real, g4: real, g5: real,
  dpresent: bool,
  dpar: real, dshort: real, dlong: real
) returns (o: Out)
  // SPEC F1
  ensures o.refused == (!Resolved(currency, dpresent, dpar, dshort, dlong))
  // SPEC F2
  ensures o.refusal_reason == (if Resolved(currency, dpresent, dpar, dshort, dlong) then "" else REFUSAL_REASON)
  // SPEC F3
  ensures o.supported_currencies == (if Resolved(currency, dpresent, dpar, dshort, dlong) then [] else SUPPORTED)
  // SPEC F4
  ensures o.currency == currency
  // SPEC F5
  ensures Resolved(currency, dpresent, dpar, dshort, dlong) ==>
    (o.buckets_used == BUCKET_KEYS && o.shock_size_source ==
      SourceOf(currency, dpresent, dpar, dshort, dlong) &&
      o.shock_sizes_bps == ResSz(currency, dpresent, dpar, dshort, dlong) &&
      o.reference_parallel_shock_bps == ResSz(currency, dpresent, dpar, dshort, dlong).par_bps &&
      o.total_net_gap == TotalGap(g0, g1, g2, g3, g4, g5))
  // SPEC F6
  ensures Resolved(currency, dpresent, dpar, dshort, dlong) ==>
    o.delta_parallel_up == RD("parallel_up", currency, dpresent, dpar, dshort, dlong, g0, g1, g2, g3, g4, g5)
  // SPEC F7
  ensures Resolved(currency, dpresent, dpar, dshort, dlong) ==>
    o.delta_parallel_down == RD("parallel_down", currency, dpresent, dpar, dshort, dlong, g0, g1, g2, g3, g4, g5)
  // SPEC F8
  ensures Resolved(currency, dpresent, dpar, dshort, dlong) ==>
    o.delta_short_up == RD("short_up", currency, dpresent, dpar, dshort, dlong, g0, g1, g2, g3, g4, g5)
  // SPEC F9
  ensures Resolved(currency, dpresent, dpar, dshort, dlong) ==>
    o.delta_short_down == RD("short_down", currency, dpresent, dpar, dshort, dlong, g0, g1, g2, g3, g4, g5)
  // SPEC F10
  ensures Resolved(currency, dpresent, dpar, dshort, dlong) ==>
    o.delta_steepener == RD("steepener", currency, dpresent, dpar, dshort, dlong, g0, g1, g2, g3, g4, g5)
  // SPEC F11
  ensures Resolved(currency, dpresent, dpar, dshort, dlong) ==>
    o.delta_flattener == RD("flattener", currency, dpresent, dpar, dshort, dlong, g0, g1, g2, g3, g4, g5)
  // SPEC F12
  ensures Resolved(currency, dpresent, dpar, dshort, dlong) ==>
    (o.worst_scenario == WorstRD(currency, dpresent, dpar, dshort, dlong, g0, g1, g2, g3, g4, g5).scenario &&
     o.worst_delta_eve == WorstRD(currency, dpresent, dpar, dshort, dlong, g0, g1, g2, g3, g4, g5).delta)
  // SPEC F13
  ensures !Resolved(currency, dpresent, dpar, dshort, dlong) ==>
    (o.buckets_used == [] && o.total_net_gap == 0.0 && o.worst_scenario == "" &&
     o.worst_delta_eve == 0.0 && o.shock_sizes_bps == Sizes(0.0, 0.0, 0.0))
{
  var res := Resolve(currency, dpresent, dpar, dshort, dlong);
  if res.found {
    var sz := Sizes(res.par_bps, res.short_bps, res.long_bps);
    var d0 := RoundCents(DeltaEve("parallel_up", sz, g0, g1, g2, g3, g4, g5));
    var d1 := RoundCents(DeltaEve("parallel_down", sz, g0, g1, g2, g3, g4, g5));
    var d2 := RoundCents(DeltaEve("short_up", sz, g0, g1, g2, g3, g4, g5));
    var d3 := RoundCents(DeltaEve("short_down", sz, g0, g1, g2, g3, g4, g5));
    var d4 := RoundCents(DeltaEve("steepener", sz, g0, g1, g2, g3, g4, g5));
    var d5 := RoundCents(DeltaEve("flattener", sz, g0, g1, g2, g3, g4, g5));
    var w := Worst(d0, d1, d2, d3, d4, d5);
    o := TwinCompute(currency, BUCKET_KEYS, sz, SourceOf(currency, dpresent, dpar, dshort, dlong),
      TotalGap(g0, g1, g2, g3, g4, g5), d0, d1, d2, d3, d4, d5,
      w.scenario, w.delta, false, "", []);
  } else {
    o := TwinCompute(currency, [], Sizes(0.0, 0.0, 0.0), "", 0.0,
      0.0, 0.0, 0.0, 0.0, 0.0, 0.0, "", 0.0,
      true, REFUSAL_REASON, SUPPORTED);
  }
}

// ---- assertion method: asserts every TwinCompute clause from the decisions ----

method AssertSpec(
  currency: seq<char>,
  buckets_used: seq<seq<char>>,
  sizes: Sizes,
  size_source: seq<char>,
  total_net_gap: real,
  d_parallel_up: real,
  d_parallel_down: real,
  d_short_up: real,
  d_short_down: real,
  d_steepener: real,
  d_flattener: real,
  worst_scenario: seq<char>,
  worst_delta_eve: real,
  refused: bool,
  refusal_reason: seq<char>,
  supported_currencies: seq<seq<char>>
)
{
  var o := TwinCompute(currency, buckets_used, sizes, size_source, total_net_gap,
    d_parallel_up, d_parallel_down, d_short_up, d_short_down, d_steepener,
    d_flattener, worst_scenario, worst_delta_eve, refused, refusal_reason,
    supported_currencies);
  assert o.refused == refused;
  assert o.refusal_reason == (if refused then refusal_reason else "");
  assert o.supported_currencies == (if refused then supported_currencies else []);
  assert o.currency == currency;
  assert o.buckets_used == buckets_used;
  assert o.shock_sizes_bps == sizes;
  assert o.shock_size_source == size_source;
  assert o.reference_parallel_shock_bps == sizes.par_bps;
  assert o.total_net_gap == total_net_gap;
  assert o.delta_parallel_up == d_parallel_up;
  assert o.delta_parallel_down == d_parallel_down;
  assert o.delta_short_up == d_short_up;
  assert o.delta_short_down == d_short_down;
  assert o.delta_steepener == d_steepener;
  assert o.delta_flattener == d_flattener;
  assert o.worst_scenario == worst_scenario;
  assert o.worst_delta_eve == worst_delta_eve;
  assert (o.refused == false) ==> (o.refusal_reason == "" && o.supported_currencies == []);
  assert (o.refused == true) ==> (o.refusal_reason == refusal_reason && o.supported_currencies == supported_currencies);
}

// ---- witness: the USD public vector and a refusal ----

method Witness()
{
  var o := TwinComputeFull("USD", 500.0, 800.0, -300.0, 1200.0, -400.0, 200.0,
    false, 0.0, 0.0, 0.0);
  assert o.refused == false;
  assert o.currency == "USD";
  assert o.shock_sizes_bps.par_bps == 200.0 && o.shock_sizes_bps.short_bps == 300.0 && o.shock_sizes_bps.long_bps == 225.0;
  assert o.total_net_gap == 2000.0;
  var r := TwinComputeFull("XXX", 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
    false, 0.0, 0.0, 0.0);
  assert r.refused == true;
  assert |r.supported_currencies| == 21;
}


// Additive raw input repair for art-183-irrbb-eve-shock-calculator, part 613.
// Everything below this line is new. The driver passes the raw currency text,
// a string/not-string tag, the six coerced gaps and a repricing_gaps present
// tag. Trimming, ASCII upper-casing, the absent-gaps default, the Table 2
// lookup, the declared fallback, the refusal, every sum, every delta and the
// worst scenario are all decided here in Dafny, not in the driver.

// JS String.prototype.trim white space as UTF-16 code units.
function IsTrimChar(c: char): bool
{
  var u: int := c as int;
  (0x0009 <= u && u <= 0x000D) ||
  u == 0x0020 ||
  u == 0x00A0 ||
  u == 0x1680 ||
  (0x2000 <= u && u <= 0x200A) ||
  u == 0x2028 ||
  u == 0x2029 ||
  u == 0x202F ||
  u == 0x205F ||
  u == 0x3000 ||
  u == 0xFEFF
}

function TrimLeftAux(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else if IsTrimChar(s[0]) then TrimLeftAux(s[1..]) else s
}

function TrimRightAux(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else if IsTrimChar(s[|s| - 1]) then TrimRightAux(s[..(|s| - 1)]) else s
}

function TrimJs(s: seq<char>): seq<char>
{
  TrimRightAux(TrimLeftAux(s))
}

// ASCII a-z only. Every other code unit is passed through unchanged.
function ToUpperChar(c: char): char
{
  if c == 'a' then 'A'
  else if c == 'b' then 'B'
  else if c == 'c' then 'C'
  else if c == 'd' then 'D'
  else if c == 'e' then 'E'
  else if c == 'f' then 'F'
  else if c == 'g' then 'G'
  else if c == 'h' then 'H'
  else if c == 'i' then 'I'
  else if c == 'j' then 'J'
  else if c == 'k' then 'K'
  else if c == 'l' then 'L'
  else if c == 'm' then 'M'
  else if c == 'n' then 'N'
  else if c == 'o' then 'O'
  else if c == 'p' then 'P'
  else if c == 'q' then 'Q'
  else if c == 'r' then 'R'
  else if c == 's' then 'S'
  else if c == 't' then 'T'
  else if c == 'u' then 'U'
  else if c == 'v' then 'V'
  else if c == 'w' then 'W'
  else if c == 'x' then 'X'
  else if c == 'y' then 'Y'
  else if c == 'z' then 'Z'
  else c
}

function ToUpperSeqAux(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then [] else [ToUpperChar(s[0])] + ToUpperSeqAux(s[1..])
}

function NormalizeCurrency(curIsString: bool, rawText: seq<char>): seq<char>
{
  if curIsString then ToUpperSeqAux(TrimJs(rawText)) else ""
}

// The kernel's repricing_gaps = {} default, decided from the driver's tag.
function EffGap(rgpresent: bool, g: real): real
{
  if rgpresent then g else 0.0
}

// ---- extra proved lemmas for the new normalisation functions ----

lemma TrimJsSpacedUsd()
  ensures TrimJs("  usd ") == "usd"
{
}

lemma ToUpperSeqAlreadyUpper()
  ensures ToUpperSeqAux("USD") == "USD"
{
}

lemma NormalizeSpacedUsd()
  ensures NormalizeCurrency(true, " usd ") == "USD"
{
}

// ---- the raw-input entry point called by the driver ----

method TwinComputeRaw(
  rawCurrency: seq<char>,
  curIsString: bool,
  g0: real, g1: real, g2: real, g3: real, g4: real, g5: real,
  rgpresent: bool,
  dpresent: bool,
  dpar: real, dshort: real, dlong: real
) returns (o: Out)
  // SPEC RAW1
  ensures o.refused == (!Resolved(NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong))
  // SPEC RAW2
  ensures o.refusal_reason == (if Resolved(NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong) then "" else REFUSAL_REASON)
  // SPEC RAW3
  ensures o.supported_currencies == (if Resolved(NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong) then [] else SUPPORTED)
  // SPEC RAW4
  ensures o.currency == NormalizeCurrency(curIsString, rawCurrency)
  // SPEC RAW5
  ensures Resolved(NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong) ==>
    (o.buckets_used == BUCKET_KEYS &&
     o.shock_size_source == SourceOf(NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong) &&
     o.shock_sizes_bps == ResSz(NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong) &&
     o.reference_parallel_shock_bps == ResSz(NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong).par_bps &&
     o.total_net_gap == TotalGap(EffGap(rgpresent, g0), EffGap(rgpresent, g1), EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4), EffGap(rgpresent, g5)))
  // SPEC RAW6
  ensures Resolved(NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong) ==>
    o.delta_parallel_up == RD("parallel_up", NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong, EffGap(rgpresent, g0), EffGap(rgpresent, g1), EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4), EffGap(rgpresent, g5))
  // SPEC RAW7
  ensures Resolved(NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong) ==>
    o.delta_parallel_down == RD("parallel_down", NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong, EffGap(rgpresent, g0), EffGap(rgpresent, g1), EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4), EffGap(rgpresent, g5))
  // SPEC RAW8
  ensures Resolved(NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong) ==>
    o.delta_short_up == RD("short_up", NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong, EffGap(rgpresent, g0), EffGap(rgpresent, g1), EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4), EffGap(rgpresent, g5))
  // SPEC RAW9
  ensures Resolved(NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong) ==>
    o.delta_short_down == RD("short_down", NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong, EffGap(rgpresent, g0), EffGap(rgpresent, g1), EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4), EffGap(rgpresent, g5))
  // SPEC RAW10
  ensures Resolved(NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong) ==>
    o.delta_steepener == RD("steepener", NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong, EffGap(rgpresent, g0), EffGap(rgpresent, g1), EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4), EffGap(rgpresent, g5))
  // SPEC RAW11
  ensures Resolved(NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong) ==>
    o.delta_flattener == RD("flattener", NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong, EffGap(rgpresent, g0), EffGap(rgpresent, g1), EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4), EffGap(rgpresent, g5))
  // SPEC RAW12
  ensures Resolved(NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong) ==>
    (o.worst_scenario == WorstRD(NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong, EffGap(rgpresent, g0), EffGap(rgpresent, g1), EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4), EffGap(rgpresent, g5)).scenario &&
     o.worst_delta_eve == WorstRD(NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong, EffGap(rgpresent, g0), EffGap(rgpresent, g1), EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4), EffGap(rgpresent, g5)).delta)
  // SPEC RAW13
  ensures !Resolved(NormalizeCurrency(curIsString, rawCurrency), dpresent, dpar, dshort, dlong) ==>
    (o.buckets_used == [] && o.total_net_gap == 0.0 && o.worst_scenario == "" &&
     o.worst_delta_eve == 0.0 && o.shock_sizes_bps == Sizes(0.0, 0.0, 0.0))
{
  var cur := NormalizeCurrency(curIsString, rawCurrency);
  o := TwinComputeFull(cur, EffGap(rgpresent, g0), EffGap(rgpresent, g1),
    EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4),
    EffGap(rgpresent, g5), dpresent, dpar, dshort, dlong);
}

// ---- concrete consumer of the raw entry point ----

method RawPostconditionConsumer()
{
  var usd := TwinComputeRaw("  usd ", true, 500.0, 800.0, -300.0, 1200.0, -400.0, 200.0,
    true, false, 0.0, 0.0, 0.0);
  assert usd.currency == "USD";
  assert usd.refused == false;
  assert usd.total_net_gap == 2000.0;
  var absent := TwinComputeRaw("  usd ", true, 500.0, 800.0, -300.0, 1200.0, -400.0, 200.0,
    false, false, 0.0, 0.0, 0.0);
  assert absent.currency == "USD";
  assert absent.total_net_gap == 0.0;
}

// Every RAW clause is consumed here, so dropping or weakening any one of them
// breaks a proof obligation at this call site instead of leaving a free rider.

method RawContractConsumer(
  rawCurrency: seq<char>,
  curIsString: bool,
  g0: real, g1: real, g2: real, g3: real, g4: real, g5: real,
  rgpresent: bool,
  dpresent: bool,
  dpar: real, dshort: real, dlong: real
)
{
  var o := TwinComputeRaw(rawCurrency, curIsString, g0, g1, g2, g3, g4, g5,
    rgpresent, dpresent, dpar, dshort, dlong);
  var cur := NormalizeCurrency(curIsString, rawCurrency);
  assert o.refused == (!Resolved(cur, dpresent, dpar, dshort, dlong));
  assert o.refusal_reason == (if Resolved(cur, dpresent, dpar, dshort, dlong) then "" else REFUSAL_REASON);
  assert o.supported_currencies == (if Resolved(cur, dpresent, dpar, dshort, dlong) then [] else SUPPORTED);
  assert o.currency == cur;
  assert Resolved(cur, dpresent, dpar, dshort, dlong) ==>
    (o.buckets_used == BUCKET_KEYS &&
     o.shock_size_source == SourceOf(cur, dpresent, dpar, dshort, dlong) &&
     o.shock_sizes_bps == ResSz(cur, dpresent, dpar, dshort, dlong) &&
     o.reference_parallel_shock_bps == ResSz(cur, dpresent, dpar, dshort, dlong).par_bps &&
     o.total_net_gap == TotalGap(EffGap(rgpresent, g0), EffGap(rgpresent, g1), EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4), EffGap(rgpresent, g5)));
  assert Resolved(cur, dpresent, dpar, dshort, dlong) ==>
    o.delta_parallel_up == RD("parallel_up", cur, dpresent, dpar, dshort, dlong, EffGap(rgpresent, g0), EffGap(rgpresent, g1), EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4), EffGap(rgpresent, g5));
  assert Resolved(cur, dpresent, dpar, dshort, dlong) ==>
    o.delta_parallel_down == RD("parallel_down", cur, dpresent, dpar, dshort, dlong, EffGap(rgpresent, g0), EffGap(rgpresent, g1), EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4), EffGap(rgpresent, g5));
  assert Resolved(cur, dpresent, dpar, dshort, dlong) ==>
    o.delta_short_up == RD("short_up", cur, dpresent, dpar, dshort, dlong, EffGap(rgpresent, g0), EffGap(rgpresent, g1), EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4), EffGap(rgpresent, g5));
  assert Resolved(cur, dpresent, dpar, dshort, dlong) ==>
    o.delta_short_down == RD("short_down", cur, dpresent, dpar, dshort, dlong, EffGap(rgpresent, g0), EffGap(rgpresent, g1), EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4), EffGap(rgpresent, g5));
  assert Resolved(cur, dpresent, dpar, dshort, dlong) ==>
    o.delta_steepener == RD("steepener", cur, dpresent, dpar, dshort, dlong, EffGap(rgpresent, g0), EffGap(rgpresent, g1), EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4), EffGap(rgpresent, g5));
  assert Resolved(cur, dpresent, dpar, dshort, dlong) ==>
    o.delta_flattener == RD("flattener", cur, dpresent, dpar, dshort, dlong, EffGap(rgpresent, g0), EffGap(rgpresent, g1), EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4), EffGap(rgpresent, g5));
  assert Resolved(cur, dpresent, dpar, dshort, dlong) ==>
    (o.worst_scenario == WorstRD(cur, dpresent, dpar, dshort, dlong, EffGap(rgpresent, g0), EffGap(rgpresent, g1), EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4), EffGap(rgpresent, g5)).scenario &&
     o.worst_delta_eve == WorstRD(cur, dpresent, dpar, dshort, dlong, EffGap(rgpresent, g0), EffGap(rgpresent, g1), EffGap(rgpresent, g2), EffGap(rgpresent, g3), EffGap(rgpresent, g4), EffGap(rgpresent, g5)).delta);
  assert !Resolved(cur, dpresent, dpar, dshort, dlong) ==>
    (o.buckets_used == [] && o.total_net_gap == 0.0 && o.worst_scenario == "" &&
     o.worst_delta_eve == 0.0 && o.shock_sizes_bps == Sizes(0.0, 0.0, 0.0));
}
