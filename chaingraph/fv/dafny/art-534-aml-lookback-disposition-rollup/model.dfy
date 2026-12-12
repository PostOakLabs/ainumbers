// Target: art-534-aml-lookback-disposition-rollup
// Mechanical proof model; no human wrote the spec.
// strings are seq<char>, nullable strings are OptStr, counters are int, and
// both percentages are exact reals rounded with floor(v * 100 + 1/2) / 100.
// NO float types anywhere. The commitment shape, disposition membership,
// rationale test, ISO date checks and the full item rollup are now in Dafny.
// Clause ids: SPEC S1-S17 kept; S18 and above added.

const DATE_TIE_OUT: seq<char> := "population_to_sample_tie_out_failed"
const DATE_FRAME_FLAG: seq<char> := "sampling_frame_discrepancy_declared"
const DATE_ESCALATE: seq<char> := "missing_disposition_past_lookback_close_date"
const DATE_COVERAGE: seq<char> := "disposition_coverage_incomplete"
const DATE_RATIONALE: seq<char> := "disposition_rationale_missing"

datatype OptStr = NoStr | Str(s: seq<char>)

datatype Item = Item(
  index: int,
  identity_ok: bool,
  disposition: OptStr,
  has_rationale_reference: bool,
  rationale_required: bool,
  rationale_ok: bool
)

function round2(v: real): real { ((v * 100.0 + 0.5).Floor as real) / 100.0 }

predicate validDisp(d: seq<char>)
{
  d == "sar_filed" || d == "no_sar" || d == "escalated"
}

predicate needsRat(d: seq<char>)
{
  d == "sar_filed" || d == "no_sar"
}

function hasDisp(ok: bool, d: seq<char>): bool { ok && validDisp(d) }

function withCount(ok0: bool, d0: seq<char>, ok1: bool, d1: seq<char>, n: int): int
{
  (if n >= 1 && hasDisp(ok0, d0) then 1 else 0) +
  (if n >= 2 && hasDisp(ok1, d1) then 1 else 0)
}

function missingSupplied(ok0: bool, d0: seq<char>, ok1: bool, d1: seq<char>, n: int): int
{
  (if n >= 1 && !hasDisp(ok0, d0) then 1 else 0) +
  (if n >= 2 && !hasDisp(ok1, d1) then 1 else 0)
}

function reqCount(ok0: bool, d0: seq<char>, ok1: bool, d1: seq<char>, n: int): int
{
  (if n >= 1 && hasDisp(ok0, d0) && needsRat(d0) then 1 else 0) +
  (if n >= 2 && hasDisp(ok1, d1) && needsRat(d1) then 1 else 0)
}

function ratOkCount(ok0: bool, d0: seq<char>, rp0: bool, ok1: bool, d1: seq<char>, rp1: bool, n: int): int
{
  (if n >= 1 && hasDisp(ok0, d0) && needsRat(d0) && rp0 then 1 else 0) +
  (if n >= 2 && hasDisp(ok1, d1) && needsRat(d1) && rp1 then 1 else 0)
}

function itemAt(ok: bool, d: seq<char>, rp: bool, i: int): Item
{
  var hd := hasDisp(ok, d);
  var nr := hd && needsRat(d);
  Item(i, ok, if hd then Str(d) else NoStr, rp, nr, !nr || rp)
}

function itemsOf(ok0: bool, d0: seq<char>, rp0: bool, ok1: bool, d1: seq<char>, rp1: bool, n: int): seq<Item>
{
  if n >= 2 then [itemAt(ok0, d0, rp0, 0), itemAt(ok1, d1, rp1, 1)]
  else if n >= 1 then [itemAt(ok0, d0, rp0, 0)]
  else []
}

function coveragePct(with: int, frame: int): real
{
  if frame > 0 then round2((with as real) * 100.0 / (frame as real)) else 100.0
}

function rationalePct(ok: int, req: int): real
{
  if req > 0 then round2((ok as real) * 100.0 / (req as real)) else 100.0
}

function gatePolicy(tie: bool, flag: bool, fullCoverage: bool, rationaleComplete: bool, closeDatePassed: bool): seq<char>
{
  if !tie || flag then "hold"
  else if !fullCoverage && closeDatePassed then "escalate"
  else if !fullCoverage || !rationaleComplete then "review_required"
  else "auto_pass"
}

function gateReason(tie: bool, flag: bool, fullCoverage: bool, rationaleComplete: bool, closeDatePassed: bool): OptStr
{
  if !tie then Str(DATE_TIE_OUT)
  else if flag then Str(DATE_FRAME_FLAG)
  else if !fullCoverage && closeDatePassed then Str(DATE_ESCALATE)
  else if !fullCoverage then Str(DATE_COVERAGE)
  else if !rationaleComplete then Str(DATE_RATIONALE)
  else NoStr
}

datatype Out = Out(
  gate_policy: seq<char>,
  execution_state: seq<char>,
  reason: OptStr,
  lookback_id: OptStr,
  lookback_close_date: OptStr,
  as_of: OptStr,
  population_size: int,
  sample_frame_population_size: int,
  sample_frame_size: int,
  population_tie_out_holds: bool,
  sampling_frame_discrepancy_flag: bool,
  sampled_item_count: int,
  disposition_coverage_pct: real,
  missing_disposition_count: int,
  rationale_presence_pct: real,
  items: seq<Item>
)

lemma DispositionCounts(
  ok0: bool, d0: seq<char>, rp0: bool,
  ok1: bool, d1: seq<char>, rp1: bool,
  n: int
)
  requires 0 <= n <= 2
  ensures 0 <= withCount(ok0, d0, ok1, d1, n) <= n
  ensures 0 <= missingSupplied(ok0, d0, ok1, d1, n) <= n
  ensures 0 <= reqCount(ok0, d0, ok1, d1, n) <= n
  ensures 0 <= ratOkCount(ok0, d0, rp0, ok1, d1, rp1, n) <= reqCount(ok0, d0, ok1, d1, n)
{
  if n == 0 {
  } else if n == 1 {
    assert (if hasDisp(ok0, d0) && needsRat(d0) && rp0 then 1 else 0) <=
           (if hasDisp(ok0, d0) && needsRat(d0) then 1 else 0);
  } else {
    assert n == 2;
    assert (if hasDisp(ok0, d0) && needsRat(d0) && rp0 then 1 else 0) <=
           (if hasDisp(ok0, d0) && needsRat(d0) then 1 else 0);
    assert (if hasDisp(ok1, d1) && needsRat(d1) && rp1 then 1 else 0) <=
           (if hasDisp(ok1, d1) && needsRat(d1) then 1 else 0);
  }
}

method TwinCompute(
  lookbackId: seq<char>,
  closeDate: seq<char>,
  asOf: seq<char>,
  closeDatePassed: bool,
  populationSize: int,
  sampleFramePopulationSize: int,
  sampleFrameSize: int,
  samplingFrameDiscrepancyFlag: bool,
  itemCount: int,
  ok0: bool, d0: seq<char>, rp0: bool,
  ok1: bool, d1: seq<char>, rp1: bool
) returns (o: Out)
  requires 0 <= itemCount <= 2
  requires 0 <= populationSize
  requires 0 <= sampleFramePopulationSize
  requires 0 <= sampleFrameSize
  // SPEC S1
  ensures o.population_tie_out_holds == (populationSize == sampleFramePopulationSize)
  // SPEC S2
  ensures o.sampled_item_count == itemCount
  // SPEC S3
  ensures o.missing_disposition_count == missingSupplied(ok0, d0, ok1, d1, itemCount) +
          (if sampleFrameSize > itemCount then sampleFrameSize - itemCount else 0)
  // SPEC S4
  ensures o.disposition_coverage_pct == coveragePct(withCount(ok0, d0, ok1, d1, itemCount), sampleFrameSize)
  // SPEC S5
  ensures o.rationale_presence_pct == rationalePct(ratOkCount(ok0, d0, rp0, ok1, d1, rp1, itemCount),
                                                   reqCount(ok0, d0, ok1, d1, itemCount))
  // SPEC S6
  ensures o.items == itemsOf(ok0, d0, rp0, ok1, d1, rp1, itemCount)
  // SPEC S7
  ensures o.execution_state == "ran"
  // SPEC S8
  ensures o.gate_policy == gatePolicy(o.population_tie_out_holds, samplingFrameDiscrepancyFlag,
             o.missing_disposition_count == 0,
             reqCount(ok0, d0, ok1, d1, itemCount) == ratOkCount(ok0, d0, rp0, ok1, d1, rp1, itemCount),
             closeDatePassed)
  // SPEC S9
  ensures o.reason == gateReason(o.population_tie_out_holds, samplingFrameDiscrepancyFlag,
             o.missing_disposition_count == 0,
             reqCount(ok0, d0, ok1, d1, itemCount) == ratOkCount(ok0, d0, rp0, ok1, d1, rp1, itemCount),
             closeDatePassed)
  // SPEC S10
  ensures (o.gate_policy == "auto_pass") ==
    (o.population_tie_out_holds && !samplingFrameDiscrepancyFlag && o.missing_disposition_count == 0 &&
     reqCount(ok0, d0, ok1, d1, itemCount) == ratOkCount(ok0, d0, rp0, ok1, d1, rp1, itemCount))
  // SPEC S11
  ensures (o.gate_policy == "escalate") ==> closeDatePassed
  // SPEC S12
  ensures (o.gate_policy == "hold") == (!o.population_tie_out_holds || samplingFrameDiscrepancyFlag)
  // SPEC S13
  ensures o.lookback_id == (if |lookbackId| == 0 then NoStr else Str(lookbackId))
  // SPEC S14
  ensures o.lookback_close_date == (if |closeDate| == 0 then NoStr else Str(closeDate))
  // SPEC S15
  ensures o.as_of == (if |asOf| == 0 then NoStr else Str(asOf))
  // SPEC S16
  ensures o.population_size == populationSize && o.sample_frame_population_size == sampleFramePopulationSize &&
    o.sample_frame_size == sampleFrameSize
  // SPEC S17
  ensures o.sampling_frame_discrepancy_flag == samplingFrameDiscrepancyFlag
{
  var tie: bool := populationSize == sampleFramePopulationSize;
  var miss: int := missingSupplied(ok0, d0, ok1, d1, itemCount) +
    (if sampleFrameSize > itemCount then sampleFrameSize - itemCount else 0);
  var wc: int := withCount(ok0, d0, ok1, d1, itemCount);
  var rc: int := reqCount(ok0, d0, ok1, d1, itemCount);
  var ro: int := ratOkCount(ok0, d0, rp0, ok1, d1, rp1, itemCount);
  var full: bool := miss == 0;
  var ratComplete: bool := rc == ro;
  var gp: seq<char> := gatePolicy(tie, samplingFrameDiscrepancyFlag, full, ratComplete, closeDatePassed);
  var rs: OptStr := gateReason(tie, samplingFrameDiscrepancyFlag, full, ratComplete, closeDatePassed);
  var lid: OptStr := if |lookbackId| == 0 then NoStr else Str(lookbackId);
  var cd: OptStr := if |closeDate| == 0 then NoStr else Str(closeDate);
  var ao: OptStr := if |asOf| == 0 then NoStr else Str(asOf);
  DispositionCounts(ok0, d0, rp0, ok1, d1, rp1, itemCount);
  o := Out(gp, "ran", rs, lid, cd, ao, populationSize, sampleFramePopulationSize, sampleFrameSize,
           tie, samplingFrameDiscrepancyFlag, itemCount, coveragePct(wc, sampleFrameSize), miss,
           rationalePct(ro, rc), itemsOf(ok0, d0, rp0, ok1, d1, rp1, itemCount));
}

method AssertSpec(
  lookbackId: seq<char>, closeDate: seq<char>, asOf: seq<char>, closeDatePassed: bool,
  populationSize: int, sampleFramePopulationSize: int, sampleFrameSize: int,
  samplingFrameDiscrepancyFlag: bool, itemCount: int,
  ok0: bool, d0: seq<char>, rp0: bool, ok1: bool, d1: seq<char>, rp1: bool
)
  requires 0 <= itemCount <= 2
  requires 0 <= populationSize && 0 <= sampleFramePopulationSize && 0 <= sampleFrameSize
{
  var o := TwinCompute(lookbackId, closeDate, asOf, closeDatePassed, populationSize,
             sampleFramePopulationSize, sampleFrameSize, samplingFrameDiscrepancyFlag, itemCount,
             ok0, d0, rp0, ok1, d1, rp1);
  assert o.population_tie_out_holds == (populationSize == sampleFramePopulationSize);
  assert o.sampled_item_count == itemCount;
  assert o.missing_disposition_count == missingSupplied(ok0, d0, ok1, d1, itemCount) +
         (if sampleFrameSize > itemCount then sampleFrameSize - itemCount else 0);
  assert o.disposition_coverage_pct == coveragePct(withCount(ok0, d0, ok1, d1, itemCount), sampleFrameSize);
  assert o.rationale_presence_pct == rationalePct(ratOkCount(ok0, d0, rp0, ok1, d1, rp1, itemCount),
         reqCount(ok0, d0, ok1, d1, itemCount));
  assert o.items == itemsOf(ok0, d0, rp0, ok1, d1, rp1, itemCount);
  assert o.execution_state == "ran";
  assert o.gate_policy == gatePolicy(o.population_tie_out_holds, samplingFrameDiscrepancyFlag,
         o.missing_disposition_count == 0, reqCount(ok0, d0, ok1, d1, itemCount) == ratOkCount(ok0, d0, rp0, ok1, d1, rp1, itemCount),
         closeDatePassed);
  assert o.reason == gateReason(o.population_tie_out_holds, samplingFrameDiscrepancyFlag,
         o.missing_disposition_count == 0, reqCount(ok0, d0, ok1, d1, itemCount) == ratOkCount(ok0, d0, rp0, ok1, d1, rp1, itemCount),
         closeDatePassed);
  assert (o.gate_policy == "auto_pass") ==
    (o.population_tie_out_holds && !samplingFrameDiscrepancyFlag && o.missing_disposition_count == 0 &&
     reqCount(ok0, d0, ok1, d1, itemCount) == ratOkCount(ok0, d0, rp0, ok1, d1, rp1, itemCount));
  assert (o.gate_policy == "escalate") ==> closeDatePassed;
  assert (o.gate_policy == "hold") == (!o.population_tie_out_holds || samplingFrameDiscrepancyFlag);
  assert o.lookback_id == (if |lookbackId| == 0 then NoStr else Str(lookbackId));
  assert o.lookback_close_date == (if |closeDate| == 0 then NoStr else Str(closeDate));
  assert o.as_of == (if |asOf| == 0 then NoStr else Str(asOf));
  assert o.population_size == populationSize && o.sample_frame_population_size == sampleFramePopulationSize &&
    o.sample_frame_size == sampleFrameSize;
  assert o.sampling_frame_discrepancy_flag == samplingFrameDiscrepancyFlag;
  DispositionCounts(ok0, d0, rp0, ok1, d1, rp1, itemCount);
}

// Raw sampled items and the checks that were in the driver.

datatype RawItem = RawItem(
  customerId: seq<char>,
  alertId: seq<char>,
  disposition: seq<char>,
  rationaleReference: seq<char>
)

function hexDigit(c: char): bool
{
  '0' <= c <= '9' || 'a' <= c <= 'f'
}

function commitmentValid(s: seq<char>): bool
{
  |s| == 71 && s[0..7] == "sha256:" && forall i | 7 <= i < 71 :: hexDigit(s[i])
}

function isDigitC(c: char): bool
{
  '0' <= c <= '9'
}

function digitsAt(s: seq<char>, start: nat, len: nat): bool
{
  0 <= start && start + len <= |s| && forall i | start <= i < start + len :: isDigitC(s[i])
}

function pow10(n: nat): int
  decreases n
{
  if n == 0 then 1 else 10 * pow10(n - 1)
}

function strToInt(s: seq<char>): int
  decreases |s|
{
  if |s| == 0 then 0 else (s[0] as int - 48) * pow10(|s| - 1) + strToInt(s[1..])
}

function dateOk(s: seq<char>): bool
{
  |s| >= 10 && digitsAt(s, 0, 4) && s[4] == '-' && digitsAt(s, 5, 2) &&
  s[7] == '-' && digitsAt(s, 8, 2) &&
  1 <= strToInt(s[5..7]) <= 12 && 1 <= strToInt(s[8..10]) <= 31
}

function normDate(s: seq<char>): seq<char>
{
  if dateOk(s) then s else ""
}

function lexGe(a: seq<char>, b: seq<char>): bool
  decreases |a|
{
  if |a| == 0 then |b| == 0
  else if |b| == 0 then true
  else if a[0] == b[0] then lexGe(a[1..], b[1..])
  else a[0] > b[0]
}

function closePassed(close: seq<char>, asOf: seq<char>): bool
{
  |asOf| > 0 && |close| > 0 && lexGe(asOf, close)
}

function identityOk(r: RawItem): bool
{
  commitmentValid(r.customerId) && commitmentValid(r.alertId)
}

function dispOf(r: RawItem): seq<char>
{
  if validDisp(r.disposition) then r.disposition else ""
}

function hasDispOf(r: RawItem): bool
{
  identityOk(r) && |dispOf(r)| > 0
}

function rpOf(r: RawItem): bool
{
  |r.rationaleReference| > 0
}

function withCountF(rs: seq<RawItem>, i: nat): int
  decreases |rs| - i
{
  if i >= |rs| then 0 else (if hasDispOf(rs[i]) then 1 else 0) + withCountF(rs, i + 1)
}

function missingF(rs: seq<RawItem>, i: nat): int
  decreases |rs| - i
{
  if i >= |rs| then 0 else (if !hasDispOf(rs[i]) then 1 else 0) + missingF(rs, i + 1)
}

function reqCountF(rs: seq<RawItem>, i: nat): int
  decreases |rs| - i
{
  if i >= |rs| then 0
  else (if hasDispOf(rs[i]) && needsRat(dispOf(rs[i])) then 1 else 0) + reqCountF(rs, i + 1)
}

function ratOkCountF(rs: seq<RawItem>, i: nat): int
  decreases |rs| - i
{
  if i >= |rs| then 0
  else (if hasDispOf(rs[i]) && needsRat(dispOf(rs[i])) && rpOf(rs[i]) then 1 else 0) +
       ratOkCountF(rs, i + 1)
}

function itemAtF(r: RawItem, i: int): Item
{
  var ok := identityOk(r);
  var d := dispOf(r);
  var hd := hasDispOf(r);
  var nr := hd && needsRat(d);
  Item(i, ok, if hd then Str(d) else NoStr, rpOf(r), nr, !nr || rpOf(r))
}

function itemsF(rs: seq<RawItem>, i: nat): seq<Item>
  decreases |rs| - i
{
  if i >= |rs| then [] else [itemAtF(rs[i], i as int)] + itemsF(rs, i + 1)
}

function fullMissing(rs: seq<RawItem>, frame: int): int
{
  missingF(rs, 0) + (if frame > |rs| then frame - |rs| else 0)
}

function fullWith(rs: seq<RawItem>): int { withCountF(rs, 0) }
function fullReq(rs: seq<RawItem>): int { reqCountF(rs, 0) }
function fullRatOk(rs: seq<RawItem>): int { ratOkCountF(rs, 0) }
function fullItems(rs: seq<RawItem>): seq<Item> { itemsF(rs, 0) }

lemma FullCountBounds(rs: seq<RawItem>, i: nat)
  requires i <= |rs|
  ensures 0 <= withCountF(rs, i) <= |rs| - i
  ensures 0 <= missingF(rs, i) <= |rs| - i
  ensures 0 <= reqCountF(rs, i) <= |rs| - i
  ensures 0 <= ratOkCountF(rs, i) <= reqCountF(rs, i)
  decreases |rs| - i
{
  if i < |rs| {
    FullCountBounds(rs, i + 1);
  }
}

method TwinComputeFull(
  lookbackId: seq<char>,
  closeRaw: seq<char>,
  asOfRaw: seq<char>,
  populationSize: int,
  sampleFramePopulationSize: int,
  sampleFrameSize: int,
  samplingFrameDiscrepancyFlag: bool,
  rs: seq<RawItem>
) returns (o: Out)
  // SPEC S18
  ensures o.lookback_id == (if |lookbackId| == 0 then NoStr else Str(lookbackId))
  // SPEC S19
  ensures o.lookback_close_date == (if |normDate(closeRaw)| == 0 then NoStr else Str(normDate(closeRaw)))
  // SPEC S20
  ensures o.as_of == (if |normDate(asOfRaw)| == 0 then NoStr else Str(normDate(asOfRaw)))
  // SPEC S21
  ensures o.population_tie_out_holds == (populationSize == sampleFramePopulationSize)
  // SPEC S22
  ensures o.sampled_item_count == |rs|
  // SPEC S23
  ensures o.missing_disposition_count == fullMissing(rs, sampleFrameSize)
  // SPEC S24
  ensures o.disposition_coverage_pct == coveragePct(fullWith(rs), sampleFrameSize)
  // SPEC S25
  ensures o.rationale_presence_pct == rationalePct(fullRatOk(rs), fullReq(rs))
  // SPEC S26
  ensures o.items == fullItems(rs)
  // SPEC S27
  ensures o.gate_policy == gatePolicy(populationSize == sampleFramePopulationSize,
             samplingFrameDiscrepancyFlag, fullMissing(rs, sampleFrameSize) == 0,
             fullReq(rs) == fullRatOk(rs), closePassed(normDate(closeRaw), normDate(asOfRaw)))
  // SPEC S28
  ensures o.reason == gateReason(populationSize == sampleFramePopulationSize,
             samplingFrameDiscrepancyFlag, fullMissing(rs, sampleFrameSize) == 0,
             fullReq(rs) == fullRatOk(rs), closePassed(normDate(closeRaw), normDate(asOfRaw)))
  // SPEC S29
  ensures (o.gate_policy == "escalate") ==> closePassed(normDate(closeRaw), normDate(asOfRaw))
  // SPEC S30
  ensures (o.gate_policy == "hold") == (populationSize != sampleFramePopulationSize || samplingFrameDiscrepancyFlag)
  // SPEC S31
  ensures o.execution_state == "ran" && o.population_size == populationSize &&
          o.sample_frame_population_size == sampleFramePopulationSize &&
          o.sample_frame_size == sampleFrameSize &&
          o.sampling_frame_discrepancy_flag == samplingFrameDiscrepancyFlag
{
  FullCountBounds(rs, 0);
  var close := normDate(closeRaw);
  var asOf := normDate(asOfRaw);
  var passed := closePassed(close, asOf);
  var ps := if populationSize < 0 then 0 else populationSize;
  var sfp := if sampleFramePopulationSize < 0 then 0 else sampleFramePopulationSize;
  var sfs := if sampleFrameSize < 0 then 0 else sampleFrameSize;
  assert 0 <= ps;
  assert 0 <= sfp;
  assert 0 <= sfs;
  var ok0 := |rs| >= 1 && identityOk(rs[0]);
  var d0 := if |rs| >= 1 then dispOf(rs[0]) else "";
  var rp0 := |rs| >= 1 && rpOf(rs[0]);
  var ok1 := |rs| >= 2 && identityOk(rs[1]);
  var d1 := if |rs| >= 2 then dispOf(rs[1]) else "";
  var rp1 := |rs| >= 2 && rpOf(rs[1]);
  var n2 := if |rs| >= 2 then 2 else |rs|;
  assert 0 <= n2 <= 2;
  var tw := TwinCompute(lookbackId, close, asOf, passed, ps, sfp, sfs, samplingFrameDiscrepancyFlag,
                        n2, ok0, d0, rp0, ok1, d1, rp1);
  var tie := populationSize == sampleFramePopulationSize;
  var miss := fullMissing(rs, sampleFrameSize);
  var req := fullReq(rs);
  var ro := fullRatOk(rs);
  o := Out(gatePolicy(tie, samplingFrameDiscrepancyFlag, miss == 0, req == ro, passed),
           "ran",
           gateReason(tie, samplingFrameDiscrepancyFlag, miss == 0, req == ro, passed),
           tw.lookback_id, tw.lookback_close_date, tw.as_of,
           populationSize, sampleFramePopulationSize, sampleFrameSize,
           tie, samplingFrameDiscrepancyFlag, |rs|,
           coveragePct(fullWith(rs), sampleFrameSize), miss,
           rationalePct(ro, req), fullItems(rs));
}

function repeatChar(c: char, n: nat): seq<char>
  ensures |repeatChar(c, n)| == n
  decreases n
{
  if n == 0 then [] else [c] + repeatChar(c, n - 1)
}

lemma RepeatLen(c: char, n: nat)
  ensures |repeatChar(c, n)| == n
  decreases n
{
  if n > 0 {
    RepeatLen(c, n - 1);
  }
}

lemma RepeatHexValid(n: nat)
  ensures forall i | 0 <= i < n :: hexDigit(repeatChar('0', n)[i])
  decreases n
{
  RepeatLen('0', n);
  if n > 0 {
    RepeatLen('0', n - 1);
    RepeatHexValid(n - 1);
    assert repeatChar('0', n) == ['0'] + repeatChar('0', n - 1);
    assert |repeatChar('0', n)| == n;
    assert |repeatChar('0', n - 1)| == n - 1;
    forall i | 0 <= i < n
      ensures hexDigit(repeatChar('0', n)[i])
    {
      if i == 0 {
        assert repeatChar('0', n)[0] == '0';
      } else {
        assert 0 <= i - 1 < n - 1;
        assert repeatChar('0', n)[i] == repeatChar('0', n - 1)[i - 1];
        assert hexDigit(repeatChar('0', n - 1)[i - 1]);
      }
    }
  }
}

lemma CommitmentPrefixValid(h: seq<char>)
  requires |h| == 64
  requires forall i | 0 <= i < 64 :: hexDigit(h[i])
  ensures commitmentValid("sha256:" + h)
{
  assert |"sha256:" + h| == 71;
  assert ("sha256:" + h)[0..7] == "sha256:";
  forall i | 7 <= i < 71
    ensures hexDigit(("sha256:" + h)[i])
  {
    assert ("sha256:" + h)[i] == h[i - 7];
    assert hexDigit(h[i - 7]);
  }
}

lemma LexGeEqThen(c: char, a: seq<char>, b: seq<char>)
  requires lexGe(a, b)
  ensures lexGe([c] + a, [c] + b)
{
}

lemma LexGeGt(c: char, d: char, a: seq<char>, b: seq<char>)
  requires c > d
  ensures lexGe([c] + a, [d] + b)
{
}

lemma CloseSampleLex()
  ensures lexGe("2026-02-01", "2026-01-01")
{
  assert '2' > '1';
  LexGeGt('2', '1', "-01", "-01");
  LexGeEqThen('0', "2-01", "1-01");
  LexGeEqThen('-', "02-01", "01-01");
  LexGeEqThen('6', "-02-01", "-01-01");
  LexGeEqThen('2', "6-02-01", "6-01-01");
  LexGeEqThen('0', "26-02-01", "26-01-01");
  LexGeEqThen('2', "026-02-01", "026-01-01");
}

method TwinWitness()
{
  var c := "sha256:";
  var h := repeatChar('0', 64);
  var cid := c + h;
  var rs := [RawItem(cid, cid, "sar_filed", "CASE-1")];
  var o := TwinComputeFull("LB-1", "2026-01-01", "2026-02-01", 10, 10, 1, false, rs);
  RepeatLen('0', 64);
  RepeatHexValid(64);
  CommitmentPrefixValid(repeatChar('0', 64));
  CloseSampleLex();
  assert dateOk("2026-02-01");
  assert commitmentValid(cid);
  assert hasDispOf(rs[0]);
  assert withCountF(rs, 0) == 1;
  assert missingF(rs, 0) == 0;
  assert reqCountF(rs, 0) == 1;
  assert ratOkCountF(rs, 0) == 1;
  assert digitsAt("2026-01-01", 0, 4);
  assert digitsAt("2026-01-01", 5, 2);
  assert digitsAt("2026-01-01", 8, 2);
  assert strToInt("01") == 1;
  assert o.sampled_item_count == 1;
  assert o.population_tie_out_holds;
  assert o.missing_disposition_count == 0;
  assert o.gate_policy == "auto_pass";
  assert o.disposition_coverage_pct == 100.0;
  assert o.rationale_presence_pct == 100.0;
  assert commitmentValid(cid);
  assert dateOk("2026-01-01");
  assert closePassed("2026-01-01", "2026-02-01");
}
