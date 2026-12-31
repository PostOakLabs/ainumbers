// Target: art-63-agent-service-metering-modeler
// Exact-rational twin. Math.ceil is CeilR(x) = -((-x).Floor); the sensitivity loop is
// a recursive function over the fixed seven-element batch-size sequence.

datatype PricingModel = ModelPerCall | ModelPerToken | ModelSubscription | ModelTiered
datatype OptInt = NoInt | SomeInt(v: int)
datatype SensRow = SensRow(batch_size: real, settlement_cost_day: real,
                           net_margin_day: real, net_margin_pct: real)
datatype Flag = Unmetered | NegativeMargin
datatype Out = Out(
  gross_revenue_day: real, settlement_cost_day: real, take_and_infra_day: real,
  net_margin_day: real, net_margin_pct: real, breakeven_calls_day: OptInt,
  batch_savings_pct: real, sensitivity: seq<SensRow>, rail: seq<char>,
  batch: bool, batch_size: real, currency: seq<char>,
  model: PricingModel, unit_price_minor: real, flags: seq<Flag>)

const BATCH_SIZES: seq<real> := [1.0, 10.0, 100.0, 500.0, 1000.0, 5000.0, 10000.0]

function CeilR(x: real): int
{
  -((-x).Floor)
}

function Units(model: PricingModel, calls: real, avg: real): real
{
  if model == ModelPerToken then calls * avg else calls
}

function Txs(calls: real, bs: real): int
  requires bs != 0.0
{
  CeilR(calls / bs)
}

function SensRowOf(b: real, calls: real, perTx: real, gross: real, takInfra: real): SensRow
  requires b != 0.0
{
  var sc := (Txs(calls, b) as real) * perTx;
  var nm := gross - sc - takInfra;
  SensRow(b, sc, nm, if gross > 0.0 then ((((nm / gross) * 100.0) * 10.0 + 0.5).Floor as real) / 10.0 else 0.0)
}

function SensOf(sizes: seq<real>, i: int, calls: real, perTx: real, gross: real, takInfra: real): seq<SensRow>
  requires forall k :: 0 <= k < |sizes| ==> sizes[k] != 0.0
  decreases |sizes| - i
{
  if i < 0 || i >= |sizes| then []
  else if sizes[i] > calls * 2.0 && sizes[i] > 1000.0 then SensOf(sizes, i + 1, calls, perTx, gross, takInfra)
  else [SensRowOf(sizes[i], calls, perTx, gross, takInfra)] + SensOf(sizes, i + 1, calls, perTx, gross, takInfra)
}

method TwinCompute(
  model: PricingModel, price: real, calls: real, avg: real, batch: bool,
  perTx: real, bs: real, rate: real, infra: real,
  priceMissing: bool, rail: seq<char>
) returns (o: Out)
  requires bs != 0.0
  ensures o.gross_revenue_day == Units(model, calls, avg) * price // R1
  ensures o.settlement_cost_day == (if batch && bs > 1.0 then (Txs(calls, bs) as real) * perTx else calls * perTx) // R2
  ensures o.batch_savings_pct == (if batch && bs > 1.0 && calls * perTx > 0.0 then ((((1.0 - ((Txs(calls, bs) as real) * perTx) / (calls * perTx)) * 100.0) * 10.0 + 0.5).Floor as real) / 10.0 else 0.0) // R2
  ensures o.take_and_infra_day == o.gross_revenue_day * (rate / 100.0) + infra // R3
  ensures o.net_margin_day == o.gross_revenue_day - o.settlement_cost_day - o.take_and_infra_day // R3
  ensures o.net_margin_pct == (if o.gross_revenue_day > 0.0 then ((((o.net_margin_day / o.gross_revenue_day) * 100.0) * 100.0 + 0.5).Floor as real) / 100.0 else 0.0) // R3
  ensures o.breakeven_calls_day == (if price * (1.0 - rate / 100.0) - o.settlement_cost_day / (if calls != 0.0 then calls else 1.0) > 0.0 then SomeInt(CeilR(infra / (price * (1.0 - rate / 100.0) - o.settlement_cost_day / (if calls != 0.0 then calls else 1.0)))) else NoInt) // R4
  ensures o.sensitivity == SensOf(BATCH_SIZES, 0, calls, perTx, o.gross_revenue_day, o.take_and_infra_day) // R5
  ensures o.rail == rail && o.batch == batch && o.batch_size == bs && o.currency == "USDC" && o.model == model && o.unit_price_minor == price // R6
  ensures o.flags == (if priceMissing then [Unmetered] else []) + (if o.net_margin_pct < 0.0 then [NegativeMargin] else []) // R7
{
  var units := Units(model, calls, avg);
  var gross := units * price;
  var cost: real;
  var savings: real := 0.0;
  if batch && bs > 1.0 {
    var batchedTxs := Txs(calls, bs);
    var batchedCost := (batchedTxs as real) * perTx;
    var unbatched := calls * perTx;
    cost := batchedCost;
    savings := if unbatched > 0.0 then ((((1.0 - batchedCost / unbatched) * 100.0) * 10.0 + 0.5).Floor as real) / 10.0 else 0.0;
  } else {
    cost := calls * perTx;
  }
  var takeInfra := gross * (rate / 100.0) + infra;
  var net := gross - cost - takeInfra;
  var netPct := if gross > 0.0 then ((((net / gross) * 100.0) * 100.0 + 0.5).Floor as real) / 100.0 else 0.0;
  var cpp := cost / (if calls != 0.0 then calls else 1.0);
  var margin := price * (1.0 - rate / 100.0) - cpp;
  var be := if margin > 0.0 then SomeInt(CeilR(infra / margin)) else NoInt;
  var sens := SensOf(BATCH_SIZES, 0, calls, perTx, gross, takeInfra);
  var flags := (if priceMissing then [Unmetered] else []) + (if netPct < 0.0 then [NegativeMargin] else []);
  o := Out(gross, cost, takeInfra, net, netPct, be, savings, sens, rail, batch, bs,
           "USDC", model, price, flags);
}

// Consumer: verbatim mirrors of every TwinCompute postcondition.
method TwinPostconditionConsumer(
  model: PricingModel, price: real, calls: real, avg: real, batch: bool,
  perTx: real, bs: real, rate: real, infra: real,
  priceMissing: bool, rail: seq<char>
)
  requires bs != 0.0
{
  var o := TwinCompute(model, price, calls, avg, batch, perTx, bs, rate, infra, priceMissing, rail);
  assert o.gross_revenue_day == Units(model, calls, avg) * price; // R1
  assert o.settlement_cost_day == (if batch && bs > 1.0 then (Txs(calls, bs) as real) * perTx else calls * perTx); // R2
  assert o.batch_savings_pct == (if batch && bs > 1.0 && calls * perTx > 0.0 then ((((1.0 - ((Txs(calls, bs) as real) * perTx) / (calls * perTx)) * 100.0) * 10.0 + 0.5).Floor as real) / 10.0 else 0.0); // R2
  assert o.take_and_infra_day == o.gross_revenue_day * (rate / 100.0) + infra; // R3
  assert o.net_margin_day == o.gross_revenue_day - o.settlement_cost_day - o.take_and_infra_day; // R3
  assert o.net_margin_pct == (if o.gross_revenue_day > 0.0 then ((((o.net_margin_day / o.gross_revenue_day) * 100.0) * 100.0 + 0.5).Floor as real) / 100.0 else 0.0); // R3
  assert o.breakeven_calls_day == (if price * (1.0 - rate / 100.0) - o.settlement_cost_day / (if calls != 0.0 then calls else 1.0) > 0.0 then SomeInt(CeilR(infra / (price * (1.0 - rate / 100.0) - o.settlement_cost_day / (if calls != 0.0 then calls else 1.0)))) else NoInt); // R4
  assert o.sensitivity == SensOf(BATCH_SIZES, 0, calls, perTx, o.gross_revenue_day, o.take_and_infra_day); // R5
  assert o.rail == rail && o.batch == batch && o.batch_size == bs && o.currency == "USDC" && o.model == model && o.unit_price_minor == price; // R6
  assert o.flags == (if priceMissing then [Unmetered] else []) + (if o.net_margin_pct < 0.0 then [NegativeMargin] else []); // R7
}

// Additive raw repair, part 447. Every declaration below is new. The raw input
// is one datatype value carrying the fields compute(pp) actually reads, with a
// presence flag beside every optional number and boolean. All kernel defaults,
// the pricing-model token mapping, the missing-price OR, the batch threshold
// and the zero-call divide guard live in Dafny. The driver only converts types.

datatype RawStr = NoStr | SomeStr(s: seq<char>)
datatype RawPricingInput = RawPricingInput(
  hasPricing: bool,
  hasPrice: bool, price: real,
  model: RawStr, currency: RawStr,
  hasCalls: bool, calls: real,
  hasAvg: bool, avg: real,
  rail: RawStr,
  hasBatch: bool, batch: bool,
  hasPerTx: bool, perTx: real,
  hasBs: bool, bs: real,
  hasRate: bool, rate: real,
  hasInfra: bool, infra: real)

function RawPrice(r: RawPricingInput): real
{
  if r.hasPrice then r.price else 100.0
}

function RawCalls(r: RawPricingInput): real
{
  if r.hasCalls then r.calls else 10000.0
}

function RawAvg(r: RawPricingInput): real
{
  if r.hasAvg then r.avg else 1.0
}

function RawPerTx(r: RawPricingInput): real
{
  if r.hasPerTx then r.perTx else 50.0
}

function RawBs(r: RawPricingInput): real
{
  if r.hasBs then r.bs else 1000.0
}

function RawRate(r: RawPricingInput): real
{
  if r.hasRate then r.rate else 2.5
}

function RawInfra(r: RawPricingInput): real
{
  if r.hasInfra then r.infra else 100000.0
}

function RawBatch(r: RawPricingInput): bool
{
  if r.hasBatch then r.batch else true
}

function RawModel(r: RawPricingInput): PricingModel
{
  var m := r.model;
  if m.NoStr? then ModelPerCall
  else if m.s == "per-token" then ModelPerToken
  else if m.s == "subscription" then ModelSubscription
  else if m.s == "tiered" then ModelTiered
  else ModelPerCall
}

function RawCurrency(r: RawPricingInput): seq<char>
{
  var c := r.currency;
  if c.SomeStr? then c.s else "USDC"
}

function RawRail(r: RawPricingInput): seq<char>
{
  var x := r.rail;
  if x.SomeStr? then x.s else "x402-v2"
}

function RawMissing(r: RawPricingInput): bool
{
  !r.hasPricing || !r.hasPrice || r.price == 0.0
}

lemma RawMissingBridge(r: RawPricingInput)
  requires r.hasPricing && r.hasPrice
  ensures RawMissing(r) == (r.price == 0.0)
  ensures RawPrice(r) == r.price
{
}

method RawMissingBridgeConsumer(r: RawPricingInput)
  requires r.hasPricing && r.hasPrice
{
  RawMissingBridge(r);
  assert RawMissing(r) == (r.price == 0.0);
  assert RawPrice(r) == r.price;
}

method TwinComputeRaw(r: RawPricingInput) returns (o: Out)
  requires RawBs(r) != 0.0
  // SPEC R1
  ensures o.gross_revenue_day == Units(RawModel(r), RawCalls(r), RawAvg(r)) * RawPrice(r)
  // SPEC R2
  ensures o.settlement_cost_day == (if RawBatch(r) && RawBs(r) > 1.0 then (Txs(RawCalls(r), RawBs(r)) as real) * RawPerTx(r) else RawCalls(r) * RawPerTx(r))
  // SPEC R2
  ensures o.batch_savings_pct == (if RawBatch(r) && RawBs(r) > 1.0 && RawCalls(r) * RawPerTx(r) > 0.0 then ((((1.0 - ((Txs(RawCalls(r), RawBs(r)) as real) * RawPerTx(r)) / (RawCalls(r) * RawPerTx(r))) * 100.0) * 10.0 + 0.5).Floor as real) / 10.0 else 0.0)
  // SPEC R3
  ensures o.take_and_infra_day == o.gross_revenue_day * (RawRate(r) / 100.0) + RawInfra(r)
  // SPEC R3
  ensures o.net_margin_day == o.gross_revenue_day - o.settlement_cost_day - o.take_and_infra_day
  // SPEC R3
  ensures o.net_margin_pct == (if o.gross_revenue_day > 0.0 then ((((o.net_margin_day / o.gross_revenue_day) * 100.0) * 100.0 + 0.5).Floor as real) / 100.0 else 0.0)
  // SPEC R4
  ensures o.breakeven_calls_day == (if RawPrice(r) * (1.0 - RawRate(r) / 100.0) - o.settlement_cost_day / (if RawCalls(r) != 0.0 then RawCalls(r) else 1.0) > 0.0 then SomeInt(CeilR(RawInfra(r) / (RawPrice(r) * (1.0 - RawRate(r) / 100.0) - o.settlement_cost_day / (if RawCalls(r) != 0.0 then RawCalls(r) else 1.0)))) else NoInt)
  // SPEC R5
  ensures o.sensitivity == SensOf(BATCH_SIZES, 0, RawCalls(r), RawPerTx(r), o.gross_revenue_day, o.take_and_infra_day)
  // SPEC R6
  ensures o.rail == RawRail(r) && o.batch == RawBatch(r) && o.batch_size == RawBs(r) && o.currency == RawCurrency(r) && o.model == RawModel(r) && o.unit_price_minor == RawPrice(r)
  // SPEC R7
  ensures o.flags == (if RawMissing(r) then [Unmetered] else []) + (if o.net_margin_pct < 0.0 then [NegativeMargin] else [])
{
  var t := TwinCompute(RawModel(r), RawPrice(r), RawCalls(r), RawAvg(r), RawBatch(r),
                       RawPerTx(r), RawBs(r), RawRate(r), RawInfra(r), RawMissing(r), RawRail(r));
  o := Out(t.gross_revenue_day, t.settlement_cost_day, t.take_and_infra_day,
           t.net_margin_day, t.net_margin_pct, t.breakeven_calls_day,
           t.batch_savings_pct, t.sensitivity, t.rail, t.batch, t.batch_size,
           RawCurrency(r), t.model, t.unit_price_minor, t.flags);
}

// Pin every new postcondition so a mutation of any of them is caught.
method RawPostconditionConsumer(r: RawPricingInput)
  requires RawBs(r) != 0.0
{
  var o := TwinComputeRaw(r);
  assert o.gross_revenue_day == Units(RawModel(r), RawCalls(r), RawAvg(r)) * RawPrice(r); // SPEC R1
  assert o.settlement_cost_day == (if RawBatch(r) && RawBs(r) > 1.0 then (Txs(RawCalls(r), RawBs(r)) as real) * RawPerTx(r) else RawCalls(r) * RawPerTx(r)); // SPEC R2
  assert o.batch_savings_pct == (if RawBatch(r) && RawBs(r) > 1.0 && RawCalls(r) * RawPerTx(r) > 0.0 then ((((1.0 - ((Txs(RawCalls(r), RawBs(r)) as real) * RawPerTx(r)) / (RawCalls(r) * RawPerTx(r))) * 100.0) * 10.0 + 0.5).Floor as real) / 10.0 else 0.0); // SPEC R2
  assert o.take_and_infra_day == o.gross_revenue_day * (RawRate(r) / 100.0) + RawInfra(r); // SPEC R3
  assert o.net_margin_day == o.gross_revenue_day - o.settlement_cost_day - o.take_and_infra_day; // SPEC R3
  assert o.net_margin_pct == (if o.gross_revenue_day > 0.0 then ((((o.net_margin_day / o.gross_revenue_day) * 100.0) * 100.0 + 0.5).Floor as real) / 100.0 else 0.0); // SPEC R3
  assert o.breakeven_calls_day == (if RawPrice(r) * (1.0 - RawRate(r) / 100.0) - o.settlement_cost_day / (if RawCalls(r) != 0.0 then RawCalls(r) else 1.0) > 0.0 then SomeInt(CeilR(RawInfra(r) / (RawPrice(r) * (1.0 - RawRate(r) / 100.0) - o.settlement_cost_day / (if RawCalls(r) != 0.0 then RawCalls(r) else 1.0)))) else NoInt); // SPEC R4
  assert o.sensitivity == SensOf(BATCH_SIZES, 0, RawCalls(r), RawPerTx(r), o.gross_revenue_day, o.take_and_infra_day); // SPEC R5
  assert o.rail == RawRail(r) && o.batch == RawBatch(r) && o.batch_size == RawBs(r) && o.currency == RawCurrency(r) && o.model == RawModel(r) && o.unit_price_minor == RawPrice(r); // SPEC R6
  assert o.flags == (if RawMissing(r) then [Unmetered] else []) + (if o.net_margin_pct < 0.0 then [NegativeMargin] else []); // SPEC R7
}

method ConcreteRawConsumer()
{
  // Supplied vector, default currency and rail, batched settlement.
  var a := RawPricingInput(true, true, 100.0, SomeStr("per-call"), NoStr,
                           true, 10000.0, true, 1.0, NoStr,
                           true, true, true, 50.0, true, 1000.0, true, 2.5, true, 100000.0);
  var oa := TwinComputeRaw(a);
  assert oa.gross_revenue_day == 1000000.0 && oa.settlement_cost_day == 500.0;
  assert oa.take_and_infra_day == 125000.0 && oa.net_margin_day == 874500.0;
  assert oa.net_margin_pct == 87.45 && oa.batch_savings_pct == 99.9;
  assert oa.breakeven_calls_day == SomeInt(1027);
  assert oa.currency == "USDC" && oa.rail == "x402-v2" && oa.model == ModelPerCall && oa.flags == [];

  // Per-token vector with an explicit non-USDC currency and no batching.
  var b := RawPricingInput(true, false, 0.0, SomeStr("per-token"), SomeStr("EUR"),
                           true, 100.0, true, 2.0, SomeStr("x402-v1"),
                           true, false, true, 50.0, true, 1000.0, true, 2.5, true, 1000.0);
  var ob := TwinComputeRaw(b);
  assert ob.gross_revenue_day == 20000.0 && ob.settlement_cost_day == 5000.0;
  assert ob.net_margin_day == 13500.0 && ob.net_margin_pct == 67.5;
  assert ob.breakeven_calls_day == SomeInt(22) && ob.batch_savings_pct == 0.0;
  assert ob.currency == "EUR" && ob.rail == "x402-v1" && ob.model == ModelPerToken;
  assert ob.flags == [Unmetered];

  // Empty object, every default comes from Dafny and the pricing OR is true.
  var c := RawPricingInput(false, false, 0.0, NoStr, NoStr,
                           false, 0.0, false, 0.0, NoStr,
                           false, false, false, 0.0, false, 0.0, false, 0.0, false, 0.0);
  var oc := TwinComputeRaw(c);
  assert oc.gross_revenue_day == 1000000.0 && oc.batch_size == 1000.0;
  assert oc.batch && oc.currency == "USDC" && oc.flags == [Unmetered];
}
