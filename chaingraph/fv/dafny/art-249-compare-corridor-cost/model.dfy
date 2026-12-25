// Target: art-249-compare-corridor-cost
// Exact-integer twin of compute(pp).output_payload. Dafny 4.11.0.0.
// No float, no real, no quantifiers, no axioms, no verification escapes.
//
// Scaling convention (all decisions live here, none in twin-driver.js):
//   raw numeric slots cross as (present, value6), value6 = round(Number(v) * 10^6);
//   send_amount is carried in 10^-6 USD units;
//   fee_pct / fx_margin_pct / total_cost_pct / rpw_benchmark_pct /
//   vs_* / sdg_target_pct / smart_global_avg_pct / rpw_*_avg_* are carried in
//   10^-4 percentage-point units (so 3.88 is 38800);
//   cost_at_200_usd / cost_at_500_usd are carried in cents (so 5.98 is 598).
//
// TwinCompute owns the published output_payload contract: exactly one equality
// ensures per output field, with no extra derived postconditions on seq/string
// fields (in particular no "corridor == fromCountry + '-' + toCountry" echo).
// TwinComputeFull resolves RawIn into Decided and calls TwinCompute once.
// AssertSpec calls TwinCompute and re-asserts the whole contract.

datatype OptStr = NoStr | Str(s: seq<char>)
datatype OptInt = NoInt | SomeInt(v: int)
datatype Row = Row(a: seq<char>, b: seq<char>, avg200: int, avg500: int, cnt: int)
datatype OptRow = NoRow | SomeRow(row: Row)

datatype RawIn = RawIn(
  from: OptStr,
  to: OptStr,
  service: OptStr,
  sendPresent: bool, send6: int,
  feePresent: bool, fee6: int,
  usedPresent: bool, used6: int,
  midPresent: bool, mid6: int
)

datatype Decided = Decided(
  fromCountry: seq<char>,
  toCountry: seq<char>,
  serviceName: seq<char>,
  send6: int,
  fee6: int,
  used6: int,
  mid6: int
)

datatype Out = Out(
  corridor: seq<char>,
  fromCountry: seq<char>,
  toCountry: seq<char>,
  serviceName: seq<char>,
  send6: int,
  feePct4: int,
  fxMarginPct4: int,
  totalCostPct4: int,
  rpwBenchmarkPct4: int,
  rpwAvg200: OptInt,
  rpwAvg500: OptInt,
  rpwServiceCount: OptInt,
  smartGlobalAvgPct4: int,
  vsRpwBenchmark4: int,
  vsSmartAvg4: int,
  vsSdgTarget4: int,
  meetsSdgTarget: bool,
  sdgTargetPct4: int,
  costAt200Cents: OptInt,
  costAt500Cents: OptInt,
  disambiguation: seq<char>,
  tableVersion: seq<char>,
  tableSource: seq<char>,
  regulatoryBasis: seq<char>,
  piiNote: seq<char>
)

// ---------------------------------------------------------------------------
// Fixed kernel constants (verbatim output_payload literals)
// ---------------------------------------------------------------------------

const P: int := 1000000
const SEND_DEFAULT6: int := 200000000          // $200
const BENCHMARK_CUTOFF6: int := 350000000      // send_amount <= 350 uses $200 row
const SDG_TARGET4: int := 30000                // 3.0000%
const SMART_GLOBAL4: int := 63600              // 6.3600%

const TABLE_VERSION: seq<char> := "RPW-Q1-2026-SNAPSHOT"
const TABLE_SOURCE: seq<char> := "World Bank Remittance Prices Worldwide (RPW) Database, Q1 2026 quarterly snapshot (remittanceprices.worldbank.org). SDG 10.c target: <=3% total cost by 2030 (UN Sustainable Development Goal 10, Target 10.c). SmaRT = Simple Mean of Remittance Transfers average across sampled corridors."
const REGULATORY_BASIS: seq<char> := "World Bank RPW methodology (fee_pct + fx_margin_pct vs mid-market reference); SDG 10.c <=3% target (UN 2030 Agenda); SmaRT corridor average (RPW Q1 2026 global mean 6.36%)"
const PII_NOTE: seq<char> := "ZERO PII: amounts, rates, corridor codes only. No sender or recipient data enters this kernel."
const DISAMBIGUATION: seq<char> := "compare_corridor_cost uses World Bank RPW cross-corridor cost benchmarking (fee % + FX margin %). For Arc Protocol CPN-specific economics use model_arc_cpn_economics. For Tempo Network protocol economics use model_tempo_payment_economics. For x402 protocol settlement use model_x402_settlement. For stablecoin corridor all-in economics (on-ramp+chain+off-ramp+float) use model_stablecoin_corridor_economics."

// RPW Q1 2026 sample corridors, verbatim from the kernel RPW_CORRIDORS.
const ROWS: seq<Row> := [
  Row("US", "MX", 38800, 29900, 22),
  Row("US", "PH", 32100, 26800, 24),
  Row("US", "IN", 29500, 24400, 28),
  Row("US", "GT", 45200, 37600, 18),
  Row("US", "SV", 43100, 35500, 16),
  Row("US", "DO", 40400, 32800, 20),
  Row("US", "CO", 51500, 42200, 14),
  Row("US", "NG", 54200, 46800, 12),
  Row("GB", "IN", 26100, 21500, 30),
  Row("GB", "NG", 48500, 40200, 14),
  Row("AE", "IN", 31200, 25800, 26),
  Row("AE", "PK", 37600, 30400, 22),
  Row("SA", "IN", 32200, 27100, 24),
  Row("SA", "EG", 45500, 38200, 16),
  Row("DE", "TR", 41800, 34400, 18),
  Row("AU", "PH", 38400, 31200, 20),
  Row("CA", "IN", 28800, 23900, 26),
  Row("CA", "PH", 34500, 28800, 22)
]

// ---------------------------------------------------------------------------
// String primitives: ECMAScript ASCII upper-case fold (country codes are
// ASCII by contract) and typeof-safe string slots.
// ---------------------------------------------------------------------------

function UpperChar(c: char): char {
  if 'a' <= c <= 'z' then ((c as int) - 32) as char else c
}

function UpperAscii(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s else [UpperChar(s[0])] + UpperAscii(s[1..])
}

function CountryOf(o: OptStr, def: seq<char>): seq<char> {
  match o
  case NoStr => def
  case Str(s) => UpperAscii(s)
}

function ServiceOf(o: OptStr): seq<char> {
  match o
  case NoStr => ""
  case Str(s) => s
}

function Decide(r: RawIn): Decided {
  Decided(
    CountryOf(r.from, "US"),
    CountryOf(r.to, "MX"),
    ServiceOf(r.service),
    if r.sendPresent then r.send6 else SEND_DEFAULT6,
    if r.feePresent then r.fee6 else 0,
    if r.usedPresent then r.used6 else 0,
    if r.midPresent then r.mid6 else 0
  )
}

// ---------------------------------------------------------------------------
// Corridor lookup: first exact (from,to) match, else no row.
// ---------------------------------------------------------------------------

function FindRowAt(rows: seq<Row>, i: nat, from: seq<char>, to: seq<char>): OptRow
  requires i <= |rows|
  decreases |rows| - i
{
  if i >= |rows| then NoRow
  else if rows[i].a == from && rows[i].b == to then SomeRow(rows[i])
  else FindRowAt(rows, i + 1, from, to)
}

function FindRow(from: seq<char>, to: seq<char>): OptRow {
  FindRowAt(ROWS, 0, from, to)
}

function Avg200Of(o: OptRow): OptInt {
  match o case NoRow => NoInt case SomeRow(r) => SomeInt(r.avg200)
}

function Avg500Of(o: OptRow): OptInt {
  match o case NoRow => NoInt case SomeRow(r) => SomeInt(r.avg500)
}

function CountOf(o: OptRow): OptInt {
  match o case NoRow => NoInt case SomeRow(r) => SomeInt(r.cnt)
}

function Bench4(d: Decided, o: OptRow): int {
  match o
  case NoRow => SMART_GLOBAL4
  case SomeRow(r) => if d.send6 <= BENCHMARK_CUTOFF6 then r.avg200 else r.avg500
}

// ---------------------------------------------------------------------------
// Exact integer arithmetic matching JS Math.round on decimal-scaled inputs.
// RoundHalfUpDiv(n,d) = floor((2n+d)/(2d)) for d>0 (ties toward +infinity).
// ---------------------------------------------------------------------------

function FloorDiv(a: int, b: int): int
  requires b > 0
{
  if a >= 0 then a / b else -((-a + b - 1) / b)
}

function RoundHalfUpDiv(n: int, d: int): int
  requires d > 0
{
  FloorDiv(2 * n + d, 2 * d)
}

function Fee4(d: Decided): int {
  if d.send6 > 0 then RoundHalfUpDiv(d.fee6 * P, d.send6) else 0
}

function Margin4(d: Decided): int {
  if d.mid6 > 0 && d.used6 > 0 then
    var m := RoundHalfUpDiv((d.mid6 - d.used6) * P, d.mid6);
    if m < 0 then 0 else m
  else 0
}

function Total4(d: Decided): int {
  Fee4(d) + Margin4(d)
}

function VsRpw4(d: Decided, o: OptRow): int {
  Total4(d) - Bench4(d, o)
}

function VsSdg4(d: Decided): int {
  Total4(d) - SDG_TARGET4
}

function VsSmart4(d: Decided): int {
  Total4(d) - SMART_GLOBAL4
}

function Meets(d: Decided): bool {
  Total4(d) <= SDG_TARGET4
}

function Cost200(d: Decided): OptInt {
  if d.send6 > 0 then SomeInt(RoundHalfUpDiv(Total4(d), 50)) else NoInt
}

function Cost500(d: Decided): OptInt {
  if d.send6 > 0 then SomeInt(RoundHalfUpDiv(Total4(d), 20)) else NoInt
}

function ComputeOut(d: Decided): Out {
  var row := FindRow(d.fromCountry, d.toCountry);
  Out(
    d.fromCountry + "-" + d.toCountry,
    d.fromCountry,
    d.toCountry,
    d.serviceName,
    d.send6,
    Fee4(d),
    Margin4(d),
    Total4(d),
    Bench4(d, row),
    Avg200Of(row),
    Avg500Of(row),
    CountOf(row),
    SMART_GLOBAL4,
    VsRpw4(d, row),
    VsSmart4(d),
    VsSdg4(d),
    Meets(d),
    SDG_TARGET4,
    Cost200(d),
    Cost500(d),
    DISAMBIGUATION,
    TABLE_VERSION,
    TABLE_SOURCE,
    REGULATORY_BASIS,
    PII_NOTE
  )
}

// ---------------------------------------------------------------------------
// Published contract. One direct equality per output field; no derived
// seq/string postconditions, no duplicated or implied clauses.
// ---------------------------------------------------------------------------

method TwinCompute(d: Decided) returns (o: Out)
  ensures o.corridor == d.fromCountry + "-" + d.toCountry                     // SPEC S1
  ensures o.fromCountry == d.fromCountry                                     // SPEC S2
  ensures o.toCountry == d.toCountry                                         // SPEC S3
  ensures o.serviceName == d.serviceName                                     // SPEC S4
  ensures o.send6 == d.send6                                                 // SPEC S5
  ensures o.feePct4 == Fee4(d)                                               // SPEC S6
  ensures o.fxMarginPct4 == Margin4(d)                                       // SPEC S7
  ensures o.totalCostPct4 == Total4(d)                                       // SPEC S8
  ensures o.rpwBenchmarkPct4 == Bench4(d, FindRow(d.fromCountry, d.toCountry)) // SPEC S9
  ensures o.rpwAvg200 == Avg200Of(FindRow(d.fromCountry, d.toCountry))       // SPEC S10
  ensures o.rpwAvg500 == Avg500Of(FindRow(d.fromCountry, d.toCountry))       // SPEC S11
  ensures o.rpwServiceCount == CountOf(FindRow(d.fromCountry, d.toCountry))  // SPEC S12
  ensures o.smartGlobalAvgPct4 == SMART_GLOBAL4                              // SPEC S13
  ensures o.vsRpwBenchmark4 == VsRpw4(d, FindRow(d.fromCountry, d.toCountry)) // SPEC S14
  ensures o.vsSmartAvg4 == VsSmart4(d)                                       // SPEC S15
  ensures o.vsSdgTarget4 == VsSdg4(d)                                        // SPEC S16
  ensures o.meetsSdgTarget == Meets(d)                                       // SPEC S17
  ensures o.sdgTargetPct4 == SDG_TARGET4                                     // SPEC S18
  ensures o.costAt200Cents == Cost200(d)                                     // SPEC S19
  ensures o.costAt500Cents == Cost500(d)                                     // SPEC S20
  ensures o.disambiguation == DISAMBIGUATION                                 // SPEC S21
  ensures o.tableVersion == TABLE_VERSION                                    // SPEC S22
  ensures o.tableSource == TABLE_SOURCE                                      // SPEC S23
  ensures o.regulatoryBasis == REGULATORY_BASIS                              // SPEC S24
  ensures o.piiNote == PII_NOTE                                              // SPEC S25
{
  o := ComputeOut(d);
}

method TwinComputeFull(r: RawIn) returns (o: Out)
  ensures o == ComputeOut(Decide(r))
{
  var d := Decide(r);
  var p := TwinCompute(d);
  o := p;
}

method AssertSpec(d: Decided)
{
  var o := TwinCompute(d);
  assert o.corridor == d.fromCountry + "-" + d.toCountry;                     // S1
  assert o.fromCountry == d.fromCountry;                                     // S2
  assert o.toCountry == d.toCountry;                                         // S3
  assert o.serviceName == d.serviceName;                                     // S4
  assert o.send6 == d.send6;                                                 // S5
  assert o.feePct4 == Fee4(d);                                               // S6
  assert o.fxMarginPct4 == Margin4(d);                                       // S7
  assert o.totalCostPct4 == Total4(d);                                       // S8
  assert o.rpwBenchmarkPct4 == Bench4(d, FindRow(d.fromCountry, d.toCountry)); // S9
  assert o.rpwAvg200 == Avg200Of(FindRow(d.fromCountry, d.toCountry));       // S10
  assert o.rpwAvg500 == Avg500Of(FindRow(d.fromCountry, d.toCountry));       // S11
  assert o.rpwServiceCount == CountOf(FindRow(d.fromCountry, d.toCountry));  // S12
  assert o.smartGlobalAvgPct4 == SMART_GLOBAL4;                              // S13
  assert o.vsRpwBenchmark4 == VsRpw4(d, FindRow(d.fromCountry, d.toCountry)); // S14
  assert o.vsSmartAvg4 == VsSmart4(d);                                       // S15
  assert o.vsSdgTarget4 == VsSdg4(d);                                        // S16
  assert o.meetsSdgTarget == Meets(d);                                       // S17
  assert o.sdgTargetPct4 == SDG_TARGET4;                                     // S18
  assert o.costAt200Cents == Cost200(d);                                     // S19
  assert o.costAt500Cents == Cost500(d);                                     // S20
  assert o.disambiguation == DISAMBIGUATION;                                 // S21
  assert o.tableVersion == TABLE_VERSION;                                    // S22
  assert o.tableSource == TABLE_SOURCE;                                      // S23
  assert o.regulatoryBasis == REGULATORY_BASIS;                              // S24
  assert o.piiNote == PII_NOTE;                                              // S25
}

// ---------------------------------------------------------------------------
// Concrete fixture inputs (decided form) and non-vacuous witness lemmas.
// ---------------------------------------------------------------------------

function FixtureSdg(): Decided {
  Decided("US", "MX", "SDG-3pct-exact", 200000000, 4000000, 17030000, 17200000)
}

function FixtureFelix(): Decided {
  Decided("US", "MX", "Felix-USDC-corridor", 1000000000, 2990000, 17150000, 17210000)
}

function FixtureEmpty(): Decided {
  Decided("US", "MX", "", 200000000, 0, 0, 0)
}

// Witness 1: SDG 3% boundary fixture. 2% fee + 0.9884% FX margin = 2.9884%,
// below the 3% line, benchmarked against the US-MX $200 row (3.88%).
lemma WitnessSdgBoundary()
  ensures Fee4(FixtureSdg()) == 20000
  ensures Margin4(FixtureSdg()) == 9884
  ensures Total4(FixtureSdg()) == 29884
  ensures FindRow("US", "MX") == SomeRow(Row("US", "MX", 38800, 29900, 22))
  ensures Bench4(FixtureSdg(), FindRow("US", "MX")) == 38800
  ensures VsRpw4(FixtureSdg(), FindRow("US", "MX")) == -8916
  ensures VsSmart4(FixtureSdg()) == -33716
  ensures VsSdg4(FixtureSdg()) == -116
  ensures Meets(FixtureSdg())
  ensures Cost200(FixtureSdg()) == SomeInt(598)
  ensures Cost500(FixtureSdg()) == SomeInt(1494)
{
}

// Witness 2: Felix USDC corridor, $1000 send uses the $500 row (2.99%).
lemma WitnessFelixBelowRpw()
  ensures Fee4(FixtureFelix()) == 2990
  ensures Margin4(FixtureFelix()) == 3486
  ensures Total4(FixtureFelix()) == 6476
  ensures Bench4(FixtureFelix(), FindRow("US", "MX")) == 29900
  ensures VsRpw4(FixtureFelix(), FindRow("US", "MX")) == -23424
  ensures VsSmart4(FixtureFelix()) == -57124
  ensures VsSdg4(FixtureFelix()) == -23524
  ensures Meets(FixtureFelix())
  ensures Cost200(FixtureFelix()) == SomeInt(130)
  ensures Cost500(FixtureFelix()) == SomeInt(324)
{
}

// Witness 3: empty input. Defaults to US-MX $200, zero fee/FX, no nulls in
// the numeric outputs because send_amount > 0.
lemma WitnessEmptyFinite()
  ensures Decide(RawIn(NoStr, NoStr, NoStr, false, 0, false, 0, false, 0, false, 0)) == FixtureEmpty()
  ensures Fee4(FixtureEmpty()) == 0
  ensures Margin4(FixtureEmpty()) == 0
  ensures Total4(FixtureEmpty()) == 0
  ensures Bench4(FixtureEmpty(), FindRow("US", "MX")) == 38800
  ensures VsRpw4(FixtureEmpty(), FindRow("US", "MX")) == -38800
  ensures VsSmart4(FixtureEmpty()) == -63600
  ensures VsSdg4(FixtureEmpty()) == -30000
  ensures Meets(FixtureEmpty())
  ensures Cost200(FixtureEmpty()) == SomeInt(0)
  ensures Cost500(FixtureEmpty()) == SomeInt(0)
{
}

// Witness 4: an unknown corridor falls back to the SmaRT global average and
// a negative FX margin (provider gave a better rate) is clamped to zero.
lemma WitnessUnknownCorridorAndFxClamp()
  ensures Bench4(Decided("ZZZZ", "ZZZZ", "", 200000000, 0, 17200000, 17030000), NoRow) == SMART_GLOBAL4
  ensures Margin4(Decided("ZZZZ", "ZZZZ", "", 200000000, 0, 17200000, 17030000)) == 0
  ensures Total4(Decided("ZZZZ", "ZZZZ", "", 200000000, 0, 17200000, 17030000)) == 0
{
}
