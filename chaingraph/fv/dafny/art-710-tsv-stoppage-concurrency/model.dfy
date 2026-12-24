// Model of the tokenized-venue stoppage concurrency check over exact integers,
// booleans and strings. It replays caller-supplied trades, halt records and
// participant notices against caller-declared listing-exchange stoppages, using
// half-open intervals [start, end) and a caller-declared concurrency tolerance.
// TwinCompute receives the raw input as tagged values and makes every decision.

datatype OptInt = NoI | SomeI(i: int)
datatype OptStr = NoStr | Str(s: seq<char>)

const TSMAX: int := 9007199254740991

datatype Stop = Stop(
  symbol: seq<char>,
  start: int,
  end_ts: OptInt,
  kind: seq<char>,
  start_ts_ok: bool,
  end_ts_present: bool,
  end_ts_ok: bool
)
datatype Trade = Trade(
  symbol: seq<char>,
  ts: int,
  trade_id: seq<char>,
  ts_ok: bool
)
datatype Halt = Halt(
  symbol: seq<char>,
  start: int,
  end_ts: OptInt,
  start_ts_ok: bool,
  end_ts_present: bool,
  end_ts_ok: bool
)
datatype Notice = Notice(
  symbol: seq<char>,
  ts: int,
  ts_ok: bool
)

datatype Per = Per(
  symbol: seq<char>,
  kind: seq<char>,
  start: int,
  end_ts: OptInt,
  covered: bool,
  covering_start: OptInt,
  covering_end: OptInt,
  trades_during: int,
  trades_flagged: int,
  trades_tolerated: int,
  notice_latency: OptInt
)

datatype Viol = Viol(
  vtype: seq<char>,
  symbol: seq<char>,
  kind: seq<char>,
  start: int,
  end_ts: OptInt,
  trade_id: OptStr,
  trade_ts: OptInt
)

datatype Counts = Counts(
  stoppages: int,
  trades: int,
  trades_during: int,
  trades_flagged: int,
  halt_records: int,
  notices: int,
  uncovered: int,
  no_notice: int,
  violations: int
)

datatype OptHalt = NoHalt | HaltHit(h: Halt)

datatype Raw = Raw(
  tol_supplied: bool,
  tol_is_int: bool,
  tolerance: int,
  tol_json: seq<char>,
  stops_arr: bool,
  stops_json: seq<char>,
  stops: seq<Stop>,
  stop_json: seq<seq<char>>,
  trades_arr: bool,
  trades_json: seq<char>,
  trades: seq<Trade>,
  trade_json: seq<seq<char>>,
  id_json: seq<seq<char>>,
  halts_arr: bool,
  halts_json: seq<char>,
  halts: seq<Halt>,
  halt_json: seq<seq<char>>,
  notices_arr: bool,
  notices_json: seq<char>,
  notices: seq<Notice>,
  notice_json: seq<seq<char>>
)

datatype Out = Out(
  error: seq<char>,
  detail: seq<char>,
  assumptions: seq<seq<char>>,
  tolerance: int,
  counts: Counts,
  violations: seq<Viol>,
  per_stoppage: seq<Per>,
  refusal: OptStr
)

function emptyCounts(): Counts
{
  Counts(0, 0, 0, 0, 0, 0, 0, 0, 0)
}

function lowerAscii(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else
    var c := s[0];
    var lc := if 'A' <= c && c <= 'Z' then (('a' as int) + ((c as int) - ('A' as int))) as char else c;
    [lc] + lowerAscii(s[1..])
}

function validEnd(e: OptInt, start: int): bool
{
  e == NoI || (e.i >= start && e.i <= TSMAX)
}

function validTs(t: int): bool
{
  0 <= t && t <= TSMAX
}

function validKind(k: seq<char>): bool
{
  k == "halt" || k == "suspension" || k == "mwcb"
}

function validStop(s: Stop): bool
{
  s.start_ts_ok && |s.symbol| > 0 && validTs(s.start) &&
  s.end_ts_present && s.end_ts_ok && validEnd(s.end_ts, s.start) &&
  validKind(s.kind)
}

function validTrade(t: Trade): bool
{
  t.ts_ok && |t.symbol| > 0 && validTs(t.ts) && |t.trade_id| > 0
}

function validHalt(h: Halt): bool
{
  h.start_ts_ok && |h.symbol| > 0 && validTs(h.start) &&
  h.end_ts_present && h.end_ts_ok && validEnd(h.end_ts, h.start)
}

function validNotice(n: Notice): bool
{
  n.ts_ok && |n.symbol| > 0 && validTs(n.ts)
}

function allStops(ss: seq<Stop>, i: int): bool
  requires 0 <= i <= |ss|
  decreases |ss| - i
{
  if i >= |ss| then true else validStop(ss[i]) && allStops(ss, i + 1)
}

function allTrades(ts: seq<Trade>, i: int): bool
  requires 0 <= i <= |ts|
  decreases |ts| - i
{
  if i >= |ts| then true else validTrade(ts[i]) && allTrades(ts, i + 1)
}

function allHalts(hs: seq<Halt>, i: int): bool
  requires 0 <= i <= |hs|
  decreases |hs| - i
{
  if i >= |hs| then true else validHalt(hs[i]) && allHalts(hs, i + 1)
}

function allNotices(ns: seq<Notice>, i: int): bool
  requires 0 <= i <= |ns|
  decreases |ns| - i
{
  if i >= |ns| then true else validNotice(ns[i]) && allNotices(ns, i + 1)
}

function idAppears(ts: seq<Trade>, id: seq<char>, k: int): bool
  requires 0 <= k <= |ts|
  decreases |ts| - k
{
  if k >= |ts| then false else ts[k].trade_id == id || idAppears(ts, id, k + 1)
}

function uniqueIds(ts: seq<Trade>, i: int): bool
  requires 0 <= i <= |ts|
  decreases |ts| - i
{
  if i >= |ts| then true else !idAppears(ts, ts[i].trade_id, i + 1) && uniqueIds(ts, i + 1)
}

function inInterval(ts: int, s: Stop): bool
{
  ts >= s.start && (s.end_ts == NoI || ts < s.end_ts.i)
}

function withinTol(ts: int, s: Stop, tol: int): bool
{
  ts - s.start < tol || (s.end_ts != NoI && s.end_ts.i - ts <= tol)
}

function countDuring(ts: seq<Trade>, s: Stop, i: int): int
  requires 0 <= i <= |ts|
  decreases |ts| - i
{
  if i >= |ts| then 0
  else if ts[i].symbol == s.symbol && inInterval(ts[i].ts, s) then 1 + countDuring(ts, s, i + 1)
  else countDuring(ts, s, i + 1)
}

function countFlagged(ts: seq<Trade>, s: Stop, tol: int, i: int): int
  requires 0 <= i <= |ts|
  decreases |ts| - i
{
  if i >= |ts| then 0
  else if ts[i].symbol == s.symbol && inInterval(ts[i].ts, s) && !withinTol(ts[i].ts, s, tol)
       then 1 + countFlagged(ts, s, tol, i + 1)
  else countFlagged(ts, s, tol, i + 1)
}

function countTolerated(ts: seq<Trade>, s: Stop, tol: int, i: int): int
  requires 0 <= i <= |ts|
  decreases |ts| - i
{
  if i >= |ts| then 0
  else if ts[i].symbol == s.symbol && inInterval(ts[i].ts, s) && withinTol(ts[i].ts, s, tol)
       then 1 + countTolerated(ts, s, tol, i + 1)
  else countTolerated(ts, s, tol, i + 1)
}

function spansEnd(h: OptInt, s: OptInt): bool
{
  (h == NoI && s == NoI) || (h != NoI && s != NoI && h.i >= s.i)
}

function findCover(hs: seq<Halt>, s: Stop, i: int): OptHalt
  requires 0 <= i <= |hs|
  decreases |hs| - i
{
  if i >= |hs| then NoHalt
  else if hs[i].symbol == s.symbol && hs[i].start <= s.start && spansEnd(hs[i].end_ts, s.end_ts)
       then HaltHit(hs[i])
  else findCover(hs, s, i + 1)
}

function minInt(a: int, b: int): int
{
  if a <= b then a else b
}

function firstNotice(ns: seq<Notice>, s: Stop, i: int): OptInt
  requires 0 <= i <= |ns|
  decreases |ns| - i
{
  if i >= |ns| then NoI
  else if ns[i].symbol == s.symbol && ns[i].ts >= s.start then
    var lat := ns[i].ts - s.start;
    var rest := firstNotice(ns, s, i + 1);
    if rest == NoI then SomeI(lat) else SomeI(minInt(lat, rest.i))
  else firstNotice(ns, s, i + 1)
}

function perOne(s: Stop, ts: seq<Trade>, hs: seq<Halt>, ns: seq<Notice>, tol: int): Per
{
  var cov := findCover(hs, s, 0);
  Per(s.symbol, s.kind, s.start, s.end_ts,
      cov != NoHalt,
      if cov == NoHalt then NoI else SomeI(cov.h.start),
      if cov == NoHalt then NoI else cov.h.end_ts,
      countDuring(ts, s, 0),
      countFlagged(ts, s, tol, 0),
      countTolerated(ts, s, tol, 0),
      firstNotice(ns, s, 0))
}

function perAll(ss: seq<Stop>, ts: seq<Trade>, hs: seq<Halt>, ns: seq<Notice>, tol: int): seq<Per>
  decreases |ss|
{
  if |ss| == 0 then [] else [perOne(ss[0], ts, hs, ns, tol)] + perAll(ss[1..], ts, hs, ns, tol)
}

function tradeViols(ts: seq<Trade>, s: Stop, tol: int, i: int): seq<Viol>
  requires 0 <= i <= |ts|
  decreases |ts| - i
{
  if i >= |ts| then []
  else if ts[i].symbol == s.symbol && inInterval(ts[i].ts, s) && !withinTol(ts[i].ts, s, tol)
       then [Viol("TRADE_DURING_STOPPAGE", s.symbol, s.kind, s.start, s.end_ts, Str(ts[i].trade_id), SomeI(ts[i].ts))]
            + tradeViols(ts, s, tol, i + 1)
  else tradeViols(ts, s, tol, i + 1)
}

function violsFor(s: Stop, ts: seq<Trade>, hs: seq<Halt>, ns: seq<Notice>, tol: int): seq<Viol>
{
  var a := tradeViols(ts, s, tol, 0);
  var b := if findCover(hs, s, 0) == NoHalt
           then [Viol("HALT_RECORD_NOT_COVERING", s.symbol, s.kind, s.start, s.end_ts, NoStr, NoI)] else [];
  var c := if firstNotice(ns, s, 0) == NoI
           then [Viol("NO_PARTICIPANT_NOTICE", s.symbol, s.kind, s.start, s.end_ts, NoStr, NoI)] else [];
  a + b + c
}

function violsAll(ss: seq<Stop>, ts: seq<Trade>, hs: seq<Halt>, ns: seq<Notice>, tol: int): seq<Viol>
  decreases |ss|
{
  if |ss| == 0 then [] else violsFor(ss[0], ts, hs, ns, tol) + violsAll(ss[1..], ts, hs, ns, tol)
}

function sumDuring(per: seq<Per>, i: int): int
  requires 0 <= i <= |per|
  decreases |per| - i
{
  if i >= |per| then 0 else per[i].trades_during + sumDuring(per, i + 1)
}

function sumFlagged(per: seq<Per>, i: int): int
  requires 0 <= i <= |per|
  decreases |per| - i
{
  if i >= |per| then 0 else per[i].trades_flagged + sumFlagged(per, i + 1)
}

function countUncovered(per: seq<Per>, i: int): int
  requires 0 <= i <= |per|
  decreases |per| - i
{
  if i >= |per| then 0 else (if per[i].covered then 0 else 1) + countUncovered(per, i + 1)
}

function countNoNotice(per: seq<Per>, i: int): int
  requires 0 <= i <= |per|
  decreases |per| - i
{
  if i >= |per| then 0 else (if per[i].notice_latency == NoI then 1 else 0) + countNoNotice(per, i + 1)
}

lemma PerAllLen(ss: seq<Stop>, ts: seq<Trade>, hs: seq<Halt>, ns: seq<Notice>, tol: int)
  ensures |perAll(ss, ts, hs, ns, tol)| == |ss|
  decreases |ss|
{
  if |ss| > 0 {
    PerAllLen(ss[1..], ts, hs, ns, tol);
  }
}

// The nine count fields the success branch reports, named so the postconditions
// can state them as a function of the raw inputs alone.
function fullCounts(ss: seq<Stop>, ts: seq<Trade>, hs: seq<Halt>, ns: seq<Notice>, tol: int): Counts
{
  var per := perAll(ss, ts, hs, ns, tol);
  Counts(|ss|, |ts|, sumDuring(per, 0), sumFlagged(per, 0),
         |hs|, |ns|, countUncovered(per, 0), countNoNotice(per, 0),
         |violsAll(ss, ts, hs, ns, tol)|)
}

// The kernel's refusal order, decided here rather than in the driver.
// Order: tolerance; stoppages array/empty; stoppage entry; trades array;
// trade entry; duplicate id; halt array; halt entry; notices array; notice entry.
function rawRefusal(tolerance_ok: bool, stops: seq<Stop>, trades: seq<Trade>,
                    halts: seq<Halt>, notices: seq<Notice>,
                    stops_arr: bool, trades_arr: bool, halts_arr: bool, notices_arr: bool): OptStr
{
  if !tolerance_ok then Str("TOLERANCE_INVALID")
  else if !stops_arr || |stops| == 0 then Str("STOPPAGES_INVALID")
  else if !allStops(stops, 0) then Str("STOPPAGE_ENTRY_INVALID")
  else if !trades_arr then Str("TRADES_INVALID")
  else if !allTrades(trades, 0) then Str("TRADE_ENTRY_INVALID")
  else if !uniqueIds(trades, 0) then Str("TRADE_ID_DUPLICATE")
  else if !halts_arr then Str("HALT_RECORDS_INVALID")
  else if !allHalts(halts, 0) then Str("HALT_RECORD_ENTRY_INVALID")
  else if !notices_arr then Str("NOTICES_INVALID")
  else if !allNotices(notices, 0) then Str("NOTICE_ENTRY_INVALID")
  else NoStr
}

lemma BoundaryFacts()
  ensures inInterval(2000, Stop("AAPL", 1000, SomeI(2000), "halt", true, true, true)) == false
  ensures inInterval(1000, Stop("AAPL", 1000, SomeI(2000), "halt", true, true, true)) == true
  ensures withinTol(1001, Stop("AAPL", 1000, SomeI(2000), "halt", true, true, true), 0) == false
  ensures firstNotice([Notice("AAPL", 1000, true)], Stop("AAPL", 1000, SomeI(2000), "halt", true, true, true), 0) == SomeI(0)
{
}

// The witness records, named so the concrete facts can be stated once.
function wStops(): seq<Stop> { [Stop("AAPL", 1000, SomeI(2000), "halt", true, true, true)] }
function wTrades(): seq<Trade> { [Trade("AAPL", 1001, "T-1", true)] }
function wHalts(): seq<Halt> { [Halt("AAPL", 1000, SomeI(2000), true, true, true)] }
function wNotices(): seq<Notice> { [Notice("AAPL", 1000, true)] }

lemma WitnessValues()
  ensures allStops(wStops(), 0)
  ensures allTrades(wTrades(), 0)
  ensures uniqueIds(wTrades(), 0)
  ensures allHalts(wHalts(), 0)
  ensures allNotices(wNotices(), 0)
  ensures |perAll(wStops(), wTrades(), wHalts(), wNotices(), 0)| == 1
  ensures perAll(wStops(), wTrades(), wHalts(), wNotices(), 0)[0].trades_during == 1
  ensures perAll(wStops(), wTrades(), wHalts(), wNotices(), 0)[0].trades_flagged == 1
  ensures perAll(wStops(), wTrades(), wHalts(), wNotices(), 0)[0].covered
  ensures perAll(wStops(), wTrades(), wHalts(), wNotices(), 0)[0].notice_latency == SomeI(0)
  ensures |violsAll(wStops(), wTrades(), wHalts(), wNotices(), 0)| == 1
{
}

function assumptionText(): seq<seq<char>>
{
  ["Condition H of the SEC TSV Exemption (FR 2026-19388, 91 Fed. Reg. 60176, Sept. 22, 2026): a TSV must stop trading in a Tokenized NMS Stock concurrently with any stoppage of trading in the underlying NMS stock on the primary listing exchange, which includes a halt or a suspension, and must immediately notify its TSV Participants of any stoppage.",
    "Stoppage intervals are HALF-OPEN: start-inclusive, end-exclusive, [start_ts, end_ts). A trade at exactly end_ts is outside the stoppage.",
    "concurrency_tolerance_ms (caller-declared, echoed) widens the tolerated window around the interval edges: a trade with ts < start_ts + tolerance or ts >= end_ts - tolerance sits inside the interval but inside the declared tolerance and is counted without being flagged.",
    "The order says \"immediately\" without a number: notice latency is reported as a measured value in milliseconds and is never graded pass/fail.",
    "Notice latency is measured from the stoppage start to the earliest participant notice for the symbol at or after that start; an open-ended stoppage (end_ts null) is covered only by an open-ended TSV halt record.",
    "Evidence only: this node states no opinion on whether any latency, gap or trade is lawful; it reports what the caller-supplied records show.",
    "Zero network: the node never reads a chain and checks only the caller-supplied stoppages, trades, halt records and notices."]
}

// Index of the first entry that fails its check, or the length when all pass.
function firstBadStop(ss: seq<Stop>, i: int): int
  requires 0 <= i <= |ss|
  ensures i <= firstBadStop(ss, i) <= |ss|
  decreases |ss| - i
{
  if i >= |ss| then i else if !validStop(ss[i]) then i else firstBadStop(ss, i + 1)
}

function firstBadTrade(ts: seq<Trade>, i: int): int
  requires 0 <= i <= |ts|
  ensures i <= firstBadTrade(ts, i) <= |ts|
  decreases |ts| - i
{
  if i >= |ts| then i else if !validTrade(ts[i]) then i else firstBadTrade(ts, i + 1)
}

function firstBadHalt(hs: seq<Halt>, i: int): int
  requires 0 <= i <= |hs|
  ensures i <= firstBadHalt(hs, i) <= |hs|
  decreases |hs| - i
{
  if i >= |hs| then i else if !validHalt(hs[i]) then i else firstBadHalt(hs, i + 1)
}

function firstBadNotice(ns: seq<Notice>, i: int): int
  requires 0 <= i <= |ns|
  ensures i <= firstBadNotice(ns, i) <= |ns|
  decreases |ns| - i
{
  if i >= |ns| then i else if !validNotice(ns[i]) then i else firstBadNotice(ns, i + 1)
}

function seenBefore(ts: seq<Trade>, id: seq<char>, n: int): bool
  requires 0 <= n <= |ts|
{
  exists j :: 0 <= j < n && ts[j].trade_id == id
}

// Index of the first trade whose id occurred earlier, or the length when none did.
function firstDup(ts: seq<Trade>, i: int): int
  requires 0 <= i <= |ts|
  ensures i <= firstDup(ts, i) <= |ts|
  decreases |ts| - i
{
  if i >= |ts| then i else if seenBefore(ts, ts[i].trade_id, i) then i else firstDup(ts, i + 1)
}

function at(xs: seq<seq<char>>, i: int): seq<char>
{
  if 0 <= i < |xs| then xs[i] else ""
}

function refusalCode(r: Raw): OptStr
{
  rawRefusal(tolOk(r), r.stops, r.trades, r.halts, r.notices, r.stops_arr, r.trades_arr, r.halts_arr, r.notices_arr)
}

predicate tolOk(r: Raw)
{
  !r.tol_supplied || (r.tol_is_int && r.tolerance >= 0)
}

function effTol(r: Raw): int
{
  if r.tol_supplied && r.tol_is_int && r.tolerance >= 0 then r.tolerance else 0
}

function refusalDetail(r: Raw): seq<char>
{
  var c := refusalCode(r);
  if c == NoStr then ""
  else if c.s == "TOLERANCE_INVALID" then "concurrency_tolerance_ms must be a non-negative integer number of milliseconds; got " + r.tol_json + "."
  else if c.s == "STOPPAGES_INVALID" then "stoppages must be a non-empty array of { symbol, start_ts, end_ts|null, kind } where kind is one of halt | suspension | mwcb; got " + r.stops_json + "."
  else if c.s == "STOPPAGE_ENTRY_INVALID" then "each stoppage must carry a non-empty symbol string, an integer start_ts >= 0, an end_ts that is null (open-ended) or an integer >= start_ts, and a kind of halt | suspension | mwcb; got " + at(r.stop_json, firstBadStop(r.stops, 0)) + "."
  else if c.s == "TRADES_INVALID" then "tsv_trades must be an array of { symbol, ts, trade_id }; got " + r.trades_json + "."
  else if c.s == "TRADE_ENTRY_INVALID" then "each trade must carry a non-empty symbol string, an integer ts >= 0, and a non-empty trade_id string; got " + at(r.trade_json, firstBadTrade(r.trades, 0)) + "."
  else if c.s == "TRADE_ID_DUPLICATE" then "trade_id " + at(r.id_json, firstDup(r.trades, 0)) + " appears more than once."
  else if c.s == "HALT_RECORDS_INVALID" then "tsv_halt_records must be an array of { symbol, start_ts, end_ts|null }; got " + r.halts_json + "."
  else if c.s == "HALT_RECORD_ENTRY_INVALID" then "each halt record must carry a non-empty symbol string, an integer start_ts >= 0, and an end_ts that is null (open-ended) or an integer >= start_ts; got " + at(r.halt_json, firstBadHalt(r.halts, 0)) + "."
  else if c.s == "NOTICES_INVALID" then "participant_notices must be an array of { symbol, ts }; got " + r.notices_json + "."
  else "each participant notice must carry a non-empty symbol string and an integer ts >= 0; got " + at(r.notice_json, firstBadNotice(r.notices, 0)) + "."
}

method {:fuel rawRefusal, 1} TwinCompute(r: Raw) returns (o: Out)
  ensures o.refusal == refusalCode(r)
  ensures o.refusal == NoStr ==> tolOk(r)
  ensures (o.refusal == NoStr) == (tolOk(r) && r.stops_arr && |r.stops| > 0 && allStops(r.stops, 0) && r.trades_arr && allTrades(r.trades, 0) && uniqueIds(r.trades, 0) && r.halts_arr && allHalts(r.halts, 0) && r.notices_arr && allNotices(r.notices, 0))
  ensures o.refusal == NoStr ==> o.tolerance == effTol(r)
  ensures o.per_stoppage == (if o.refusal == NoStr then perAll(r.stops, r.trades, r.halts, r.notices, effTol(r)) else [])
  ensures o.violations == (if o.refusal == NoStr then violsAll(r.stops, r.trades, r.halts, r.notices, effTol(r)) else [])
  ensures o.counts.violations == |o.violations|
  ensures o.counts.stoppages == (if o.refusal == NoStr then |r.stops| else 0)
  ensures o.counts.trades == (if o.refusal == NoStr then |r.trades| else 0)
  ensures o.counts.halt_records == (if o.refusal == NoStr then |r.halts| else 0)
  ensures o.counts.notices == (if o.refusal == NoStr then |r.notices| else 0)
  ensures o.counts.trades_during == sumDuring(o.per_stoppage, 0)
  ensures o.counts.trades_flagged == sumFlagged(o.per_stoppage, 0)
  ensures o.counts.uncovered == countUncovered(o.per_stoppage, 0)
  ensures o.counts.no_notice == countNoNotice(o.per_stoppage, 0)
{
  var ref := refusalCode(r);
  var tol := effTol(r);
  if ref == NoStr {
    var per := perAll(r.stops, r.trades, r.halts, r.notices, tol);
    var viols := violsAll(r.stops, r.trades, r.halts, r.notices, tol);
    var counts := Counts(|r.stops|, |r.trades|, sumDuring(per, 0), sumFlagged(per, 0), |r.halts|, |r.notices|, countUncovered(per, 0), countNoNotice(per, 0), |viols|);
    o := Out("", "", assumptionText(), tol, counts, viols, per, ref);
  } else {
    o := Out(lowerAscii(ref.s), refusalDetail(r), [], 0, emptyCounts(), [], [], ref);
  }
}

method TwinComputeFull(r: Raw) returns (o: Out)
{
  o := TwinCompute(r);
}

method AssertSpec(r: Raw)
{
  var o := TwinCompute(r);
  assert o.refusal == refusalCode(r);
  assert o.refusal == NoStr ==> tolOk(r);
  assert (o.refusal == NoStr) == (tolOk(r) && r.stops_arr && |r.stops| > 0 && allStops(r.stops, 0) && r.trades_arr && allTrades(r.trades, 0) && uniqueIds(r.trades, 0) && r.halts_arr && allHalts(r.halts, 0) && r.notices_arr && allNotices(r.notices, 0));
  assert o.refusal == NoStr ==> o.tolerance == effTol(r);
  assert o.per_stoppage == (if o.refusal == NoStr then perAll(r.stops, r.trades, r.halts, r.notices, effTol(r)) else []);
  assert o.violations == (if o.refusal == NoStr then violsAll(r.stops, r.trades, r.halts, r.notices, effTol(r)) else []);
  assert o.counts.violations == |o.violations|;
  assert o.counts.stoppages == (if o.refusal == NoStr then |r.stops| else 0);
  assert o.counts.trades == (if o.refusal == NoStr then |r.trades| else 0);
  assert o.counts.halt_records == (if o.refusal == NoStr then |r.halts| else 0);
  assert o.counts.notices == (if o.refusal == NoStr then |r.notices| else 0);
  assert o.counts.trades_during == sumDuring(o.per_stoppage, 0);
  assert o.counts.trades_flagged == sumFlagged(o.per_stoppage, 0);
  assert o.counts.uncovered == countUncovered(o.per_stoppage, 0);
  assert o.counts.no_notice == countNoNotice(o.per_stoppage, 0);
}
