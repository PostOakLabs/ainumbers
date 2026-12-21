// Target: art-263-score-cash-forecast-accuracy
// Exact-rational twin. Driver normalises finite values and groups records; zero-actual
// skipping remains inside ScoreGroup, as in the kernel.

datatype Obs = Obs(actual: real, forecast: real, horizon: real)
datatype Tier = TExcellent | TGood | TAcceptable | TPoor
datatype Score = Score(n: int, mape_pct: real, bias_pct: real, tier: Tier)
datatype MaybeScore = SNone | SSome(s: Score)
datatype Horizon = H1 | H7 | H30 | H90
datatype HScore = HScore(key: seq<char>, score: Score)
datatype MR = MNone | MSome(v: real)
datatype TierOut = TOInsufficient | TOKnown(t: Tier)
datatype SignCounts = SignCounts(pos: int, neg: int)
datatype TimingRes = TimingRes(detected: bool, periods: int)
datatype Out = Out(
  total_observations: int, skipped_zero_actual: int,
  overall_mape_pct: MR, overall_bias_pct: MR, overall_accuracy_tier: TierOut,
  by_horizon: seq<HScore>, timing_bias_detected: bool, persistent_sign_periods: int,
  afp_benchmark_tiers: seq<char>, table_version: seq<char>, table_source: seq<char>,
  regulatory_basis: seq<char>, pii_note: seq<char>, not_legal_advice: seq<char>
)

function Round2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }
function Abs(v: real): real { if v < 0.0 then -v else v }

function TierOf(m: real): Tier
{
  if m < 5.0 then TExcellent else if m < 10.0 then TGood else if m < 20.0 then TAcceptable else TPoor
}

function ScoreGroupAt(xs: seq<Obs>, i: int, sumApe: real, sumBias: real, valid: int): MaybeScore
  requires 0 <= i <= |xs|
  decreases |xs| - i
{
  if i >= |xs| then
    if valid == 0 then SNone
    else
      var m := Round2((sumApe / (valid as real)) * 100.0);
      SSome(Score(valid, m, Round2((sumBias / (valid as real)) * 100.0), TierOf(m)))
  else
    var o := xs[i];
    if o.actual == 0.0 then ScoreGroupAt(xs, i + 1, sumApe, sumBias, valid)
    else ScoreGroupAt(xs, i + 1,
           sumApe + Abs(o.actual - o.forecast) / Abs(o.actual),
           sumBias + (o.forecast - o.actual) / Abs(o.actual), valid + 1)
}
function ScoreGroup(xs: seq<Obs>): MaybeScore { ScoreGroupAt(xs, 0, 0.0, 0.0, 0) }

function HorizonOf(o: Obs): Horizon
{
  if o.horizon <= 1.0 then H1
  else if o.horizon <= 7.0 then H7
  else if o.horizon <= 30.0 then H30
  else H90
}
function HorizonAt(i: int): Horizon
{
  if i == 0 then H1 else if i == 1 then H7 else if i == 2 then H30 else H90
}
function HorizonName(h: Horizon): seq<char>
{
  if h == H1 then "T+1" else if h == H7 then "T+7" else if h == H30 then "T+30" else "T+90+"
}
function FilterHorizonAt(xs: seq<Obs>, h: Horizon, i: int): seq<Obs>
  requires 0 <= i <= |xs|
  decreases |xs| - i
{
  if i >= |xs| then [] else (if HorizonOf(xs[i]) == h then [xs[i]] else []) + FilterHorizonAt(xs, h, i + 1)
}
function FilterHorizon(xs: seq<Obs>, h: Horizon): seq<Obs> { FilterHorizonAt(xs, h, 0) }
function ByHorizonAt(xs: seq<Obs>, i: int): seq<HScore>
  requires 0 <= i <= 4
  decreases 4 - i
{
  if i >= 4 then []
  else
    var h := HorizonAt(i);
    var s := ScoreGroup(FilterHorizon(xs, h));
    match s
    case SNone => ByHorizonAt(xs, i + 1)
    case SSome(sc) => [HScore(HorizonName(h), sc)] + ByHorizonAt(xs, i + 1)
}
function ByHorizon(xs: seq<Obs>): seq<HScore> { ByHorizonAt(xs, 0) }

function SignCountsAt(xs: seq<Obs>, i: int, pos: int, neg: int): SignCounts
  requires 0 <= i <= |xs|
  decreases |xs| - i
{
  if i >= |xs| then SignCounts(pos, neg)
  else
    var d := xs[i].forecast - xs[i].actual;
    if d > 0.0 then SignCountsAt(xs, i + 1, pos + 1, neg)
    else if d < 0.0 then SignCountsAt(xs, i + 1, pos, neg + 1)
    else SignCountsAt(xs, i + 1, pos, neg)
}
function Timing(xs: seq<Obs>): TimingRes
{
  var c := SignCountsAt(xs, 0, 0, 0);
  var dom := if c.pos >= c.neg then c.pos else c.neg;
  if |xs| >= 3 && dom * 4 >= |xs| * 3 then TimingRes(true, dom) else TimingRes(false, 0)
}

function MRFromScore(ms: MaybeScore): MR
{
  match ms
  case SNone => MNone
  case SSome(s) => MSome(s.mape_pct)
}
function BiasFromScore(ms: MaybeScore): MR
{
  match ms
  case SNone => MNone
  case SSome(s) => MSome(s.bias_pct)
}
function TierFromScore(ms: MaybeScore): TierOut
{
  match ms
  case SNone => TOInsufficient
  case SSome(s) => TOKnown(s.tier)
}

function AfpTiers(): seq<char> { "EXCELLENT < 5% / GOOD 5-10% / ACCEPTABLE 10-20% / POOR >= 20% (AFP Cash Forecasting Survey 2024)" }
function TableVersion(): seq<char> { "AFP-CASH-FORECAST-KPI-2024" }
function TableSource(): seq<char> { "AFP Cash Forecasting Survey 2024; Gartner Treasury Analytics 2023; GTreasury TMS Benchmark 2024" }
function Basis(): seq<char> { "AFP Cash Forecasting Survey 2024 MAPE benchmarks; Gartner Treasury Analytics 2023 T+1/T+7/T+30 horizon tiers. MAPE = mean(|actual-forecast|/|actual|)*100; bias = mean((forecast-actual)/|actual|)*100; persistent directional bias (>75% same-sign) flagged as systematic timing issue." }
function PiiNote(): seq<char> { "ZERO PII: forecast amounts, actual amounts, and horizon metadata only. No account holder, cash-pool owner, or personal data enters this kernel." }
function AdviceNote(): seq<char> { "Not financial or investment advice. Cash forecast accuracy scoring is for internal TMS benchmarking only." }

method TwinCompute(obs: seq<Obs>, rawCount: int) returns (o: Out)
  requires 0 <= |obs| <= rawCount
  ensures o.total_observations == |obs|                                          // R1
  ensures o.skipped_zero_actual == rawCount - |obs|                              // R1
  ensures o.overall_mape_pct == MRFromScore(ScoreGroup(obs))                     // R2
  ensures o.overall_bias_pct == BiasFromScore(ScoreGroup(obs))                   // R2
  ensures o.overall_accuracy_tier == TierFromScore(ScoreGroup(obs))              // R3
  ensures o.by_horizon == ByHorizon(obs)                                         // R4
  ensures o.timing_bias_detected == Timing(obs).detected                        // R5
  ensures o.persistent_sign_periods == Timing(obs).periods                      // R5
  ensures o.afp_benchmark_tiers == AfpTiers()                                    // R7
  ensures o.table_version == TableVersion()                                     // R7
  ensures o.table_source == TableSource()                                       // R7
  ensures o.regulatory_basis == Basis()                                         // R7
  ensures o.pii_note == PiiNote()                                               // R8
  ensures o.not_legal_advice == AdviceNote()                                    // R8
{
  var s := ScoreGroup(obs);
  var t := Timing(obs);
  o := Out(|obs|, rawCount - |obs|, MRFromScore(s), BiasFromScore(s), TierFromScore(s),
           ByHorizon(obs), t.detected, t.periods,
           AfpTiers(), TableVersion(), TableSource(), Basis(), PiiNote(), AdviceNote());
}

method TwinConsumer(obs: seq<Obs>, rawCount: int)
  requires 0 <= |obs| <= rawCount
{
  var o := TwinCompute(obs, rawCount);
  var s := ScoreGroup(obs);
  var t := Timing(obs);
  assert o.total_observations == |obs| && o.skipped_zero_actual == rawCount - |obs|; // R1
  assert o.overall_mape_pct == MRFromScore(s);                                  // R2
  assert o.overall_bias_pct == BiasFromScore(s);                                // R2
  assert o.overall_accuracy_tier == TierFromScore(s);                           // R3
  assert o.by_horizon == ByHorizon(obs);                                        // R4
  assert o.timing_bias_detected == t.detected && o.persistent_sign_periods == t.periods; // R5
  assert o.afp_benchmark_tiers == AfpTiers();                                   // R7
  assert o.table_version == TableVersion();                                    // R7
  assert o.table_source == TableSource();                                      // R7
  assert o.regulatory_basis == Basis();                                        // R7
  assert o.pii_note == PiiNote();                                              // R8
  assert o.not_legal_advice == AdviceNote();                                   // R8
}

method ConcreteConsumer()
{
  var z := TwinCompute([Obs(100.0, 103.0, 1.0)], 1);
  assert z.total_observations == 1 && z.skipped_zero_actual == 0;
  assert z.overall_mape_pct == MSome(3.0) && z.overall_accuracy_tier == TOKnown(TExcellent);
  assert z.by_horizon == [HScore("T+1", Score(1, 3.0, 3.0, TExcellent))];
}

// Additive raw input repair for art-263-score-cash-forecast-accuracy, part 478.
// Everything below this line is new. Raw carries the JSON type tag and the
// String() rendering of one raw field. RawForecast carries the three raw fields
// of one forecasts entry. The driver only builds these values and reads Out
// back. Every array test, finiteness test, decimal parse, null skip, horizon
// default and grouping decision lives in these Dafny declarations.

datatype Raw = Raw(tag: seq<char>, text: seq<char>)
datatype RawForecast = RawForecast(actual: Raw, forecast: Raw, horizon: Raw)

function IsWs(c: char): bool
{
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == (12 as char) || c == (11 as char)
}

function TrimWs(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if IsWs(s[0]) then TrimWs(s[1..])
  else if IsWs(s[|s| - 1]) then TrimWs(s[..|s| - 1])
  else s
}

function IsDigit(c: char): bool
{
  '0' <= c <= '9'
}

function DigitVal(c: char): int
{
  if IsDigit(c) then (c as int) - ('0' as int) else 0
}

function AllDigits(t: seq<char>, i: int): bool
  requires 0 <= i <= |t|
  decreases |t| - i
{
  if i == |t| then true else IsDigit(t[i]) && AllDigits(t, i + 1)
}

function FindChar(t: seq<char>, ch: char, i: int): int
  requires 0 <= i <= |t|
  decreases |t| - i
  ensures 0 <= FindChar(t, ch, i) < |t| || FindChar(t, ch, i) == -1
{
  if i == |t| then -1 else if t[i] == ch then i else FindChar(t, ch, i + 1)
}

function MantDigits(m: seq<char>, i: int, seenDot: bool, seenDigit: bool): bool
  requires 0 <= i <= |m|
  decreases |m| - i
{
  if i == |m| then seenDigit
  else if IsDigit(m[i]) then MantDigits(m, i + 1, seenDot, true)
  else if m[i] == '.' && !seenDot then MantDigits(m, i + 1, true, seenDigit)
  else false
}

function ValidMantissa(m: seq<char>): bool
{
  if |m| == 0 then false
  else if m[0] == '+' || m[0] == '-' then MantDigits(m, 1, false, false)
  else MantDigits(m, 0, false, false)
}

function ValidExponent(e: seq<char>): bool
{
  if |e| == 0 then false
  else if e[0] == '+' || e[0] == '-' then |e| > 1 && AllDigits(e, 1)
  else AllDigits(e, 0)
}

function FiniteDecimal(t: seq<char>): bool
{
  var e := FindChar(t, 'e', 0);
  var eUp := FindChar(t, 'E', 0);
  var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
  if mark < 0 then ValidMantissa(t)
  else ValidMantissa(t[..mark]) && mark + 1 < |t| && ValidExponent(t[mark + 1..])
}

function TextFinite(t: seq<char>): bool
{
  var s := TrimWs(t);
  if |s| == 0 then true
  else if s == "NaN" || s == "Infinity" || s == "-Infinity" || s == "+Infinity" then false
  else FiniteDecimal(s)
}

function DigitsReal(t: seq<char>, i: int, end: int, acc: real): real
  requires 0 <= i <= end <= |t|
  decreases end - i
{
  if i == end then acc else DigitsReal(t, i + 1, end, acc * 10.0 + (DigitVal(t[i]) as real))
}

function DigitsInt(t: seq<char>, i: int, end: int, acc: int): int
  requires 0 <= i <= end <= |t|
  decreases end - i
{
  if i == end then acc else DigitsInt(t, i + 1, end, acc * 10 + DigitVal(t[i]))
}

function Pow10(n: nat): real
  decreases n
  ensures 1.0 <= Pow10(n)
{
  if n == 0 then 1.0 else Pow10(n - 1) * 10.0
}

function Scale10(k: int): real
{
  if k >= 0 then Pow10(k as nat) else 1.0 / Pow10((-k) as nat)
}

function MantissaValue(m: seq<char>): real
{
  var neg := |m| > 0 && m[0] == '-';
  var body := if |m| > 0 && (m[0] == '+' || m[0] == '-') then m[1..] else m;
  var dot := FindChar(body, '.', 0);
  var ip := if dot < 0 then body else body[..dot];
  var fp: seq<char> := if dot < 0 then [] else body[dot + 1..];
  var v := DigitsReal(ip, 0, |ip|, 0.0) + DigitsReal(fp, 0, |fp|, 0.0) / Pow10(|fp|);
  if neg then -v else v
}

function ExpValue(e: seq<char>): int
{
  var start := if |e| > 0 && (e[0] == '+' || e[0] == '-') then 1 else 0;
  var mag := DigitsInt(e, start, |e|, 0);
  if |e| > 0 && e[0] == '-' then -mag else mag
}

function DecimalValue(s: seq<char>): real
{
  var e := FindChar(s, 'e', 0);
  var eUp := FindChar(s, 'E', 0);
  var mark := if e < 0 then eUp else if eUp < 0 then e else if e < eUp then e else eUp;
  if mark < 0 then MantissaValue(s)
  else MantissaValue(s[..mark]) * Scale10(ExpValue(s[mark + 1..]))
}

function TextValue(t: seq<char>): real
{
  var s := TrimWs(t);
  if |s| == 0 then 0.0
  else if s == "NaN" || s == "Infinity" || s == "-Infinity" || s == "+Infinity" then 0.0
  else DecimalValue(s)
}

function FiniteSupplied(r: Raw): bool
{
  if r.tag == "null" then false
  else if r.tag == "undefined" then false
  else if r.tag == "string" && r.text == "" then false
  else if r.tag == "boolean" then true
  else if r.tag == "number" then TextFinite(r.text)
  else if r.tag == "string" then TextFinite(r.text)
  else if r.tag == "array" then TextFinite(r.text)
  else if r.tag == "object" then TextFinite(r.text)
  else true
}

function NumericValue(r: Raw): real
{
  if r.tag == "null" then 0.0
  else if r.tag == "undefined" then 0.0
  else if r.tag == "boolean" then (if r.text == "true" then 1.0 else 0.0)
  else TextValue(r.text)
}

function Keeps(f: RawForecast): bool
{
  FiniteSupplied(f.actual) && FiniteSupplied(f.forecast)
}

function RawActual(f: RawForecast): real
{
  if FiniteSupplied(f.actual) then NumericValue(f.actual) else 0.0
}

function RawForecastAmount(f: RawForecast): real
{
  if FiniteSupplied(f.forecast) then NumericValue(f.forecast) else 0.0
}

function RawHorizon(f: RawForecast): real
{
  if FiniteSupplied(f.horizon) then NumericValue(f.horizon) else 1.0
}

function RawObsAt(xs: seq<RawForecast>, i: int): seq<Obs>
  requires 0 <= i <= |xs|
  decreases |xs| - i
{
  if i >= |xs| then []
  else if Keeps(xs[i]) then
    [Obs(RawActual(xs[i]), RawForecastAmount(xs[i]), RawHorizon(xs[i]))] + RawObsAt(xs, i + 1)
  else RawObsAt(xs, i + 1)
}

function RawObs(xs: seq<RawForecast>): seq<Obs> { RawObsAt(xs, 0) }

function RawList(xs: seq<RawForecast>, tag: seq<char>): seq<RawForecast>
{
  if tag == "array" then xs else []
}

function RawKept(xs: seq<RawForecast>, tag: seq<char>): seq<Obs> { RawObs(RawList(xs, tag)) }
function RawCount(xs: seq<RawForecast>, tag: seq<char>): int { |RawList(xs, tag)| }

lemma RawObsLenAt(xs: seq<RawForecast>, i: int)
  requires 0 <= i <= |xs|
  decreases |xs| - i
  ensures |RawObsAt(xs, i)| <= |xs| - i
{
  if i < |xs| {
    RawObsLenAt(xs, i + 1);
  }
}

lemma RawObsLenBound(xs: seq<RawForecast>, tag: seq<char>)
  ensures 0 <= |RawKept(xs, tag)| <= RawCount(xs, tag)
{
  RawObsLenAt(RawList(xs, tag), 0);
}

method TwinComputeRaw(rawForecasts: seq<RawForecast>, rawTag: seq<char>) returns (o: Out)
  // SPEC R1
  ensures o.total_observations == |RawKept(rawForecasts, rawTag)|
  // SPEC R2
  ensures o.skipped_zero_actual == RawCount(rawForecasts, rawTag) - |RawKept(rawForecasts, rawTag)|
  // SPEC R3
  ensures o.overall_mape_pct == MRFromScore(ScoreGroup(RawKept(rawForecasts, rawTag)))
  // SPEC R4
  ensures o.overall_bias_pct == BiasFromScore(ScoreGroup(RawKept(rawForecasts, rawTag)))
  // SPEC R5
  ensures o.overall_accuracy_tier == TierFromScore(ScoreGroup(RawKept(rawForecasts, rawTag)))
  // SPEC R6
  ensures o.by_horizon == ByHorizon(RawKept(rawForecasts, rawTag))
  // SPEC R7
  ensures o.timing_bias_detected == Timing(RawKept(rawForecasts, rawTag)).detected
  // SPEC R8
  ensures o.persistent_sign_periods == Timing(RawKept(rawForecasts, rawTag)).periods
  // SPEC R9
  ensures o.afp_benchmark_tiers == AfpTiers() && o.table_version == TableVersion() && o.table_source == TableSource()
  // SPEC R10
  ensures o.regulatory_basis == Basis() && o.pii_note == PiiNote() && o.not_legal_advice == AdviceNote()
{
  RawObsLenBound(rawForecasts, rawTag);
  var obs := RawKept(rawForecasts, rawTag);
  var rawCount := RawCount(rawForecasts, rawTag);
  o := TwinCompute(obs, rawCount);
}

method RawPostconditionConsumer(rawForecasts: seq<RawForecast>, rawTag: seq<char>)
{
  var o := TwinComputeRaw(rawForecasts, rawTag);
  var xs := RawKept(rawForecasts, rawTag);
  var rawCount := RawCount(rawForecasts, rawTag);
  var s := ScoreGroup(xs);
  var t := Timing(xs);
  assert o.total_observations == |xs|;                                          // SPEC R1
  assert o.skipped_zero_actual == rawCount - |xs|;                               // SPEC R2
  assert o.overall_mape_pct == MRFromScore(s);                                   // SPEC R3
  assert o.overall_bias_pct == BiasFromScore(s);                                 // SPEC R4
  assert o.overall_accuracy_tier == TierFromScore(s);                            // SPEC R5
  assert o.by_horizon == ByHorizon(xs);                                          // SPEC R6
  assert o.timing_bias_detected == t.detected;                                   // SPEC R7
  assert o.persistent_sign_periods == t.periods;                                 // SPEC R8
  assert o.afp_benchmark_tiers == AfpTiers();                                    // SPEC R9
  assert o.table_version == TableVersion();                                     // SPEC R9
  assert o.table_source == TableSource();                                       // SPEC R9
  assert o.regulatory_basis == Basis();                                         // SPEC R10
  assert o.pii_note == PiiNote();                                               // SPEC R10
  assert o.not_legal_advice == AdviceNote();                                    // SPEC R10
}

lemma Num_100()
  ensures NumericValue(Raw("number", "100")) == 100.0
{
  assert DigitsReal("100", 0, 3, 0.0) == 100.0;
  assert MantissaValue("100") == 100.0;
  assert TextValue("100") == 100.0;
}

lemma Num_103()
  ensures NumericValue(Raw("number", "103")) == 103.0
{
  assert DigitsReal("103", 0, 3, 0.0) == 103.0;
  assert MantissaValue("103") == 103.0;
  assert TextValue("103") == 103.0;
}

lemma Num_1()
  ensures NumericValue(Raw("number", "1")) == 1.0
{
  assert DigitsReal("1", 0, 1, 0.0) == 1.0;
  assert MantissaValue("1") == 1.0;
  assert TextValue("1") == 1.0;
}

lemma Num_50()
  ensures NumericValue(Raw("number", "50")) == 50.0
{
  assert DigitsReal("50", 0, 2, 0.0) == 50.0;
  assert MantissaValue("50") == 50.0;
  assert TextValue("50") == 50.0;
}

lemma Num_55()
  ensures NumericValue(Raw("number", "55")) == 55.0
{
  assert DigitsReal("55", 0, 2, 0.0) == 55.0;
  assert MantissaValue("55") == 55.0;
  assert TextValue("55") == 55.0;
}

method ConcreteRawConsumer()
{
  var z := TwinComputeRaw(
    [RawForecast(Raw("number", "100"), Raw("number", "103"), Raw("number", "1"))],
    "array");
  assert z.total_observations == 1 && z.skipped_zero_actual == 0;
  assert z.overall_mape_pct == MSome(3.0) && z.overall_bias_pct == MSome(3.0);
  assert z.overall_accuracy_tier == TOKnown(TExcellent);
  assert z.by_horizon == [HScore("T+1", Score(1, 3.0, 3.0, TExcellent))];
  assert z.timing_bias_detected == false && z.persistent_sign_periods == 0;
}

method ConcreteRawSkipConsumer()
{
  var z := TwinComputeRaw(
    [
      RawForecast(Raw("null", "null"), Raw("number", "5"), Raw("number", "7")),
      RawForecast(Raw("number", "50"), Raw("number", "55"), Raw("undefined", "undefined")),
      RawForecast(Raw("string", ""), Raw("number", "10"), Raw("number", "30"))
    ],
    "array");
  assert z.total_observations == 1 && z.skipped_zero_actual == 2;
  assert z.overall_mape_pct == MSome(10.0) && z.overall_bias_pct == MSome(10.0);
  assert z.overall_accuracy_tier == TOKnown(TAcceptable);
  assert z.by_horizon == [HScore("T+1", Score(1, 10.0, 10.0, TAcceptable))];
}

method ConcreteRawNonArrayConsumer()
{
  var z := TwinComputeRaw(
    [RawForecast(Raw("number", "100"), Raw("number", "103"), Raw("number", "1"))],
    "object");
  assert z.total_observations == 0 && z.skipped_zero_actual == 0;
  assert z.overall_mape_pct == MNone && z.overall_accuracy_tier == TOInsufficient;
  assert z.by_horizon == [];
}
