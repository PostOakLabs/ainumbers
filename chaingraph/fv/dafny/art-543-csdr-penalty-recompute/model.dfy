// Target: art-543-csdr-penalty-recompute
// Mechanical proof model; no human wrote the spec.
// exact ints and seq<char>. NO float types anywhere.
// Inputs are post-normalisation fields. The driver resolves trim, the
// plaintext-or-commitment choice and rejection-path shape.
// Mechanical proof model; no human wrote the spec.

datatype OptStr = NoStr | Str(s: seq<char>)

const RATE_TABLE_VERSION: seq<char> := "CSDR-RTS-2025-10"

function rateOf(asset: seq<char>, ptype: seq<char>): real
{
  if asset == "equity" then
    if ptype == "sefp" then 1.0
    else if ptype == "lmfp" then 0.5
    else if ptype == "csdp" then 0.5
    else 0.0
  else if asset == "ssa_bond" || asset == "non_ssa_bond" then
    if ptype == "sefp" then 0.5
    else if ptype == "lmfp" then 0.25
    else if ptype == "csdp" then 0.25
    else 0.0
  else if asset == "other" then
    if ptype == "sefp" then 0.5
    else if ptype == "lmfp" then 0.5
    else if ptype == "csdp" then 0.5
    else 0.0
  else 0.0
}

datatype FailIn = FailIn(
  fail_id: seq<char>,
  isin_ref: OptStr,
  isin_private: bool,
  counterparty_ref: OptStr,
  asset_class: seq<char>,
  penalty_type: seq<char>,
  reference_price: real,
  quantity: real,
  fail_days: int,
  partial: real
)

datatype Determination = Determination(
  fail_id: seq<char>,
  isin: OptStr,
  isin_private: bool,
  counterparty_id: OptStr,
  asset_class: seq<char>,
  penalty_type: seq<char>,
  daily_rate_bps: real,
  reference_price: real,
  quantity: real,
  fail_days: int,
  partial_settled_pct: real,
  gross_penalty: real,
  partial_credit: real,
  penalty_amount: real
)

datatype Out = Out(
  decision_state: seq<char>,
  decision_reason: OptStr,
  recompute_id: seq<char>,
  rate_table_version: seq<char>,
  fail_count: int,
  determinations: seq<Determination>,
  total_penalty_exposure: real
)

function grossOf(f: FailIn): real
{
  rateOf(f.asset_class, f.penalty_type) / 10000.0 * f.reference_price * f.quantity * (f.fail_days as real)
}

function penaltyOf(f: FailIn): real
{
  var g := grossOf(f);
  g - g * f.partial
}

function penaltyFromD(d: Determination): real
{
  d.gross_penalty - d.partial_credit
}

function determOf(f: FailIn): Determination
{
  var g := grossOf(f);
  Determination(f.fail_id, f.isin_ref, f.isin_private, f.counterparty_ref,
    f.asset_class, f.penalty_type, rateOf(f.asset_class, f.penalty_type),
    f.reference_price, f.quantity, f.fail_days, f.partial, g, g * f.partial, penaltyOf(f))
}

function mapDeterminations(fs: seq<FailIn>): seq<Determination>
  decreases |fs|
{
  if |fs| == 0 then [] else [determOf(fs[0])] + mapDeterminations(fs[1..])
}

function sumPenalty(ds: seq<Determination>): real
  decreases |ds|
{
  if |ds| == 0 then 0.0 else ds[0].penalty_amount + sumPenalty(ds[1..])
}

lemma RateTableBasics()
  ensures rateOf("equity", "sefp") == 1.0
  ensures rateOf("equity", "lmfp") == 0.5
  ensures rateOf("equity", "csdp") == 0.5
  ensures rateOf("non_ssa_bond", "sefp") == 0.5
  ensures rateOf("ssa_bond", "lmfp") == 0.25
  ensures rateOf("other", "csdp") == 0.5
{
}

lemma DetermOfProps(f: FailIn)
  ensures determOf(f).daily_rate_bps == rateOf(determOf(f).asset_class, determOf(f).penalty_type)
  ensures determOf(f).penalty_amount == penaltyFromD(determOf(f))
{
}

lemma MapDeterminationsProps(fs: seq<FailIn>)
  decreases |fs|
  ensures forall d :: d in mapDeterminations(fs) ==> d.daily_rate_bps == rateOf(d.asset_class, d.penalty_type)
  ensures forall d :: d in mapDeterminations(fs) ==> d.penalty_amount == penaltyFromD(d)
{
  if |fs| == 0 {
  } else {
    DetermOfProps(fs[0]);
    MapDeterminationsProps(fs[1..]);
  }
}

method TwinCompute(recompute_id_in: seq<char>, fails: seq<FailIn>) returns (o: Out)
  requires forall i :: 0 <= i < |fails| ==> rateOf(fails[i].asset_class, fails[i].penalty_type) > 0.0
  requires forall i :: 0 <= i < |fails| ==> fails[i].reference_price >= 0.0
  requires forall i :: 0 <= i < |fails| ==> fails[i].quantity >= 0.0
  requires forall i :: 0 <= i < |fails| ==> fails[i].fail_days >= 0
  requires forall i :: 0 <= i < |fails| ==> fails[i].partial >= 0.0 && fails[i].partial <= 1.0
  // SPEC S1
  ensures o.decision_state == "ran"
  ensures o.decision_reason == NoStr
  // SPEC S2
  ensures o.recompute_id == recompute_id_in
  // SPEC S3
  ensures o.rate_table_version == RATE_TABLE_VERSION
  // SPEC S4
  ensures o.fail_count == |fails|
  // SPEC S5
  ensures o.determinations == mapDeterminations(fails)
  // SPEC S6
  ensures forall i :: 0 <= i < |o.determinations| ==> o.determinations[i].daily_rate_bps == rateOf(o.determinations[i].asset_class, o.determinations[i].penalty_type)
  // SPEC S7
  ensures forall i :: 0 <= i < |o.determinations| ==> o.determinations[i].penalty_amount == penaltyFromD(o.determinations[i])
  // SPEC S8
  ensures o.total_penalty_exposure == sumPenalty(o.determinations)
{
  var ds := mapDeterminations(fails);
  MapDeterminationsProps(fails);
  assert forall i :: 0 <= i < |ds| ==> ds[i] in ds;
  assert forall i :: 0 <= i < |ds| ==> ds[i].daily_rate_bps == rateOf(ds[i].asset_class, ds[i].penalty_type);
  assert forall i :: 0 <= i < |ds| ==> ds[i].penalty_amount == penaltyFromD(ds[i]);
  o := Out("ran", NoStr, recompute_id_in, RATE_TABLE_VERSION, |fails|, ds, sumPenalty(ds));
}

method AssertSpec(recompute_id_in: seq<char>, fails: seq<FailIn>)
  requires forall i :: 0 <= i < |fails| ==> rateOf(fails[i].asset_class, fails[i].penalty_type) > 0.0
  requires forall i :: 0 <= i < |fails| ==> fails[i].reference_price >= 0.0
  requires forall i :: 0 <= i < |fails| ==> fails[i].quantity >= 0.0
  requires forall i :: 0 <= i < |fails| ==> fails[i].fail_days >= 0
  requires forall i :: 0 <= i < |fails| ==> fails[i].partial >= 0.0 && fails[i].partial <= 1.0
{
  var o := TwinCompute(recompute_id_in, fails);
  assert o.decision_state == "ran";
  assert o.decision_reason == NoStr;
  assert o.recompute_id == recompute_id_in;
  assert o.rate_table_version == RATE_TABLE_VERSION;
  assert o.fail_count == |fails|;
  assert o.determinations == mapDeterminations(fails);
  assert forall i :: 0 <= i < |o.determinations| ==> o.determinations[i].daily_rate_bps == rateOf(o.determinations[i].asset_class, o.determinations[i].penalty_type);
  assert forall i :: 0 <= i < |o.determinations| ==> o.determinations[i].penalty_amount == penaltyFromD(o.determinations[i]);
  assert o.total_penalty_exposure == sumPenalty(o.determinations);
  RateTableBasics();
}
