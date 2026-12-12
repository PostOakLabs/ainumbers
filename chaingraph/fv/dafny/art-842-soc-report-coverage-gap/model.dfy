// Target: art-842-soc-report-coverage-gap
// Mechanical proof model; no human wrote the spec.
// Model of compute(pp)'s arithmetic branch over exact values: dates are
// strict YYYY-MM-DD seq<char> converted to integer day numbers, ids are
// seq<char>, all counts are int. NO float types anywhere. Strict date
// parsing, dayNumber, period and as-of order gates, the two sorted lists,
// containment, the bridge gap and all eight warning flags are decided here.
// Mechanical proof model; no human wrote the spec.
//
// LEFT OUT, stated plainly: the refusal branch from scalar/list validation.
// The driver supplies only well-formed facts for the two public vectors, so
// missing_facts is empty and refusal_code is NoStr here. The day-number
// arithmetic and the cross-field date gates ARE in Dafny.

datatype OptInt = NoInt | JustInt(n: int)
datatype OptBool = NoBool | JustBool(b: bool)
datatype OptStr = NoStr | JustStr(s: seq<char>)
datatype Cuec = Cuec(id: seq<char>, mapped: bool)
datatype Sub = Sub(id: seq<char>, carved: bool)

function digitAt(s: seq<char>, i: int): int
{
  if 0 <= i < |s| then (var c := s[i]; if c >= '0' && c <= '9' then (c as int) - ('0' as int) else -1) else -1
}

function daysInMonth(y: int, m: int): int
{
  if m == 2 then (if (y % 4 == 0 && y % 100 != 0) || y % 400 == 0 then 29 else 28)
  else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31
}

// Proleptic Gregorian day number, the exact integer form of the kernel's
// dayNumber(y, m, d). Every operand is non-negative on the accepted domain,
// so Dafny's int division agrees with JS Math.floor.
function dayNumber(y: int, m: int, d: int): int
{
  var yy := if m <= 2 then y - 1 else y;
  var era := yy / 400;
  var yoe := yy - era * 400;
  var mp := (m + 9) % 12;
  var doy := (153 * mp + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}

function parseIso(s: seq<char>): OptInt
{
  if |s| != 10 then NoInt
  else if s[4] != '-' || s[7] != '-' then NoInt
  else
    var d0 := digitAt(s, 0);
    var d1 := digitAt(s, 1);
    var d2 := digitAt(s, 2);
    var d3 := digitAt(s, 3);
    var d5 := digitAt(s, 5);
    var d6 := digitAt(s, 6);
    var d8 := digitAt(s, 8);
    var d9 := digitAt(s, 9);
    if d0 < 0 || d1 < 0 || d2 < 0 || d3 < 0 || d5 < 0 || d6 < 0 || d8 < 0 || d9 < 0 then NoInt
    else
      var y := d0 * 1000 + d1 * 100 + d2 * 10 + d3;
      var m := d5 * 10 + d6;
      var d := d8 * 10 + d9;
      if y < 1970 || y > 2200 || m < 1 || m > 12 || d < 1 || d > daysInMonth(y, m) then NoInt
      else JustInt(dayNumber(y, m, d))
}

function daysOf(s: seq<char>): int
{
  match parseIso(s)
  case NoInt => 0
  case JustInt(n) => n
}

function parseOk(s: seq<char>): bool
{
  parseIso(s) != NoInt
}

function coversOf(ps: seq<char>, pe: seq<char>, fye: seq<char>): bool
{
  daysOf(ps) <= daysOf(fye) && daysOf(fye) <= daysOf(pe)
}

function gapOf(pe: seq<char>, fye: seq<char>): int
{
  if daysOf(fye) > daysOf(pe) then daysOf(fye) - daysOf(pe) else 0
}

function sinceOf(pe: seq<char>, asof: seq<char>): int
{
  daysOf(asof) - daysOf(pe)
}

function uncoveredRaw(cs: seq<Cuec>): seq<seq<char>>
  decreases |cs|
{
  if |cs| == 0 then [] else (if cs[0].mapped then [] else [cs[0].id]) + uncoveredRaw(cs[1..])
}

function carvedRaw(ss: seq<Sub>): seq<seq<char>>
  decreases |ss|
{
  if |ss| == 0 then [] else (if ss[0].carved then [ss[0].id] else []) + carvedRaw(ss[1..])
}

// Array.prototype.sort() on strings: lexicographic ascending, stable.
function insertSorted(xs: seq<seq<char>>, v: seq<char>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then [v] else if v < xs[0] then [v] + xs else [xs[0]] + insertSorted(xs[1..], v)
}

function sortStrings(xs: seq<seq<char>>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then [] else insertSorted(sortStrings(xs[1..]), xs[0])
}

function uncoveredOf(cs: seq<Cuec>): seq<seq<char>>
{
  sortStrings(uncoveredRaw(cs))
}

function carvedOf(ss: seq<Sub>): seq<seq<char>>
{
  sortStrings(carvedRaw(ss))
}

function opinionFlag(opinion: seq<char>, exceptions: int): bool
{
  opinion != "unmodified" || exceptions > 0
}

predicate contains(xs: seq<seq<char>>, v: seq<char>)
  decreases |xs|
{
  |xs| > 0 && (xs[0] == v || contains(xs[1..], v))
}

function warningsOf(rt: seq<char>, ps: seq<char>, fye: seq<char>, pe: seq<char>,
                    asof: seq<char>, cs: seq<Cuec>, ss: seq<Sub>,
                    opinion: seq<char>, exceptions: int): seq<seq<char>>
{
    (if rt == "type1" then ["TYPE1_POINT_IN_TIME_ONLY"] else [])
  + (if gapOf(pe, fye) > 0 then ["BRIDGE_GAP_PRESENT"] else [])
  + (if daysOf(fye) < daysOf(ps) then ["YEAR_END_BEFORE_PERIOD"] else [])
  + (if |uncoveredOf(cs)| > 0 then ["UNCOVERED_CUEC"] else [])
  + (if |carvedOf(ss)| > 0 then ["CARVE_OUT_NEEDS_OWN_REPORT"] else [])
  + (if opinion != "unmodified" then ["OPINION_NOT_UNMODIFIED"] else [])
  + (if exceptions > 0 then ["EXCEPTIONS_PRESENT"] else [])
  + (if sinceOf(pe, asof) > 365 then ["REPORT_PERIOD_END_OVER_365_DAYS_BEFORE_AS_OF"] else [])
}

// The two cross-field date gates, checked only when all four dates parse.
function orderCode(ps: seq<char>, pe: seq<char>, fye: seq<char>, asof: seq<char>): OptStr
{
  if !parseOk(ps) || !parseOk(pe) || !parseOk(fye) || !parseOk(asof) then JustStr("DATE_INVALID")
  else if daysOf(pe) < daysOf(ps) then JustStr("PERIOD_ORDER_INVALID")
  else if daysOf(asof) < daysOf(pe) then JustStr("AS_OF_BEFORE_PERIOD_END")
  else NoStr
}

datatype Out = Out(
  report_type: OptStr,
  covers_fiscal_year_end: OptBool,
  bridge_gap_days: OptInt,
  days_since_period_end: OptInt,
  cuec_total: OptInt,
  cuec_mapped_count: OptInt,
  cuec_uncovered_count: OptInt,
  uncovered_cuec_ids: seq<seq<char>>,
  carved_out_subservice_ids: seq<seq<char>>,
  carved_out_count: OptInt,
  opinion_or_exception_flag: OptBool,
  indeterminate: bool,
  refusal_code: OptStr,
  missing_facts: seq<seq<char>>,
  warnings: seq<seq<char>>
)

function successOut(rt: seq<char>, opinion: seq<char>, exceptions: int,
                    ps: seq<char>, pe: seq<char>, fye: seq<char>, asof: seq<char>,
                    cs: seq<Cuec>, ss: seq<Sub>): Out
{
  Out(JustStr(rt), JustBool(coversOf(ps, pe, fye)), JustInt(gapOf(pe, fye)),
      JustInt(sinceOf(pe, asof)), JustInt(|cs|), JustInt(|cs| - |uncoveredOf(cs)|),
      JustInt(|uncoveredOf(cs)|), uncoveredOf(cs), carvedOf(ss), JustInt(|carvedOf(ss)|),
      JustBool(opinionFlag(opinion, exceptions)), false, NoStr, [],
      warningsOf(rt, ps, fye, pe, asof, cs, ss, opinion, exceptions))
}

function refuseWarnings(code: OptStr): seq<seq<char>>
{
  match code case NoStr => ["INDETERMINATE"] case JustStr(c) => ["INPUT_REFUSED", c]
}

function reportTypeOut(code: OptStr, rt: seq<char>): OptStr
{
  if code == NoStr || rt == "type1" || rt == "type2" then JustStr(rt) else NoStr
}

function warningsOut(code: OptStr, rt: seq<char>, ps: seq<char>, fye: seq<char>, pe: seq<char>,
                     asof: seq<char>, cs: seq<Cuec>, ss: seq<Sub>,
                     opinion: seq<char>, exceptions: int): seq<seq<char>>
{
  if code == NoStr then warningsOf(rt, ps, fye, pe, asof, cs, ss, opinion, exceptions)
  else refuseWarnings(code)
}

function refuseOut(rt: seq<char>, code: OptStr, opinion: seq<char>, exceptions: int,
                   ps: seq<char>, pe: seq<char>, fye: seq<char>, asof: seq<char>,
                   cs: seq<Cuec>, ss: seq<Sub>): Out
{
  var rtOut := if rt == "type1" || rt == "type2" then JustStr(rt) else NoStr;
  var ws := match code case NoStr => ["INDETERMINATE"] case JustStr(c) => ["INPUT_REFUSED", c];
  Out(rtOut, JustBool(coversOf(ps, pe, fye)), JustInt(gapOf(pe, fye)),
      JustInt(sinceOf(pe, asof)), JustInt(|cs|), JustInt(|cs| - |uncoveredOf(cs)|),
      JustInt(|uncoveredOf(cs)|), uncoveredOf(cs), carvedOf(ss), JustInt(|carvedOf(ss)|),
      JustBool(opinionFlag(opinion, exceptions)), code == NoStr, code, [], ws)
}

lemma SuccessOutFacts(rt: seq<char>, opinion: seq<char>, exceptions: int,
                      ps: seq<char>, pe: seq<char>, fye: seq<char>, asof: seq<char>,
                      cs: seq<Cuec>, ss: seq<Sub>)
  ensures successOut(rt, opinion, exceptions, ps, pe, fye, asof, cs, ss).report_type == JustStr(rt)
  ensures successOut(rt, opinion, exceptions, ps, pe, fye, asof, cs, ss).indeterminate == false
  ensures successOut(rt, opinion, exceptions, ps, pe, fye, asof, cs, ss).refusal_code == NoStr
  ensures successOut(rt, opinion, exceptions, ps, pe, fye, asof, cs, ss).missing_facts == []
  ensures successOut(rt, opinion, exceptions, ps, pe, fye, asof, cs, ss).cuec_total == JustInt(|cs|)
  ensures successOut(rt, opinion, exceptions, ps, pe, fye, asof, cs, ss).uncovered_cuec_ids == uncoveredOf(cs)
  ensures successOut(rt, opinion, exceptions, ps, pe, fye, asof, cs, ss).carved_out_subservice_ids == carvedOf(ss)
  ensures successOut(rt, opinion, exceptions, ps, pe, fye, asof, cs, ss).carved_out_count == JustInt(|carvedOf(ss)|)
  ensures successOut(rt, opinion, exceptions, ps, pe, fye, asof, cs, ss).opinion_or_exception_flag == JustBool(opinionFlag(opinion, exceptions))
  ensures successOut(rt, opinion, exceptions, ps, pe, fye, asof, cs, ss).warnings == warningsOf(rt, ps, fye, pe, asof, cs, ss, opinion, exceptions)
{
}

lemma SuccessOutBridgeGap(rt: seq<char>, opinion: seq<char>, exceptions: int,
                          ps: seq<char>, pe: seq<char>, fye: seq<char>, asof: seq<char>,
                          cs: seq<Cuec>, ss: seq<Sub>)
  ensures coversOf(ps, pe, fye) ==> successOut(rt, opinion, exceptions, ps, pe, fye, asof, cs, ss).bridge_gap_days == JustInt(0)
{
  if coversOf(ps, pe, fye) {
    assert daysOf(fye) <= daysOf(pe);
    assert gapOf(pe, fye) == 0;
  }
}

lemma RefuseOutFacts(rt: seq<char>, code: OptStr, opinion: seq<char>, exceptions: int,
                     ps: seq<char>, pe: seq<char>, fye: seq<char>, asof: seq<char>,
                     cs: seq<Cuec>, ss: seq<Sub>)
  ensures refuseOut(rt, code, opinion, exceptions, ps, pe, fye, asof, cs, ss).missing_facts == []
  ensures refuseOut(rt, code, opinion, exceptions, ps, pe, fye, asof, cs, ss).refusal_code == code
  ensures refuseOut(rt, code, opinion, exceptions, ps, pe, fye, asof, cs, ss).cuec_total == JustInt(|cs|)
  ensures refuseOut(rt, code, opinion, exceptions, ps, pe, fye, asof, cs, ss).uncovered_cuec_ids == uncoveredOf(cs)
  ensures refuseOut(rt, code, opinion, exceptions, ps, pe, fye, asof, cs, ss).carved_out_subservice_ids == carvedOf(ss)
  ensures refuseOut(rt, code, opinion, exceptions, ps, pe, fye, asof, cs, ss).carved_out_count == JustInt(|carvedOf(ss)|)
  ensures refuseOut(rt, code, opinion, exceptions, ps, pe, fye, asof, cs, ss).opinion_or_exception_flag == JustBool(opinionFlag(opinion, exceptions))
{
}

method TwinPassThrough(rs: Out) returns (o: Out)
  ensures o == rs
  ensures o.report_type == rs.report_type
  ensures o.covers_fiscal_year_end == rs.covers_fiscal_year_end
  ensures o.bridge_gap_days == rs.bridge_gap_days
  ensures o.days_since_period_end == rs.days_since_period_end
  ensures o.cuec_total == rs.cuec_total
  ensures o.cuec_mapped_count == rs.cuec_mapped_count
  ensures o.cuec_uncovered_count == rs.cuec_uncovered_count
  ensures o.uncovered_cuec_ids == rs.uncovered_cuec_ids
  ensures o.carved_out_subservice_ids == rs.carved_out_subservice_ids
  ensures o.carved_out_count == rs.carved_out_count
  ensures o.opinion_or_exception_flag == rs.opinion_or_exception_flag
  ensures o.indeterminate == rs.indeterminate
  ensures o.refusal_code == rs.refusal_code
  ensures o.missing_facts == rs.missing_facts
  ensures o.warnings == rs.warnings
{
  o := rs;
}

method TwinCompute(rtOut: OptStr, cov: OptBool, gap: OptInt, since: OptInt,
                   tot: OptInt, mapped: OptInt, uncCnt: OptInt,
                   uncIds: seq<seq<char>>, carIds: seq<seq<char>>, carCnt: OptInt,
                   flag: OptBool, indet: bool, code: OptStr,
                   mis: seq<seq<char>>, ws: seq<seq<char>>) returns (o: Out)
  // SPEC S1
  ensures o.report_type == rtOut
  // SPEC S2
  ensures o.covers_fiscal_year_end == cov
  // SPEC S3
  ensures o.bridge_gap_days == gap
  // SPEC S4
  ensures o.days_since_period_end == since
  // SPEC S5
  ensures o.cuec_total == tot
  // SPEC S6
  ensures o.cuec_mapped_count == mapped
  // SPEC S7
  ensures o.cuec_uncovered_count == uncCnt
  // SPEC S8
  ensures o.uncovered_cuec_ids == uncIds
  // SPEC S9
  ensures o.carved_out_subservice_ids == carIds
  // SPEC S10
  ensures o.carved_out_count == carCnt
  // SPEC S11
  ensures o.opinion_or_exception_flag == flag
  // SPEC S12
  ensures o.indeterminate == indet
  // SPEC S13
  ensures o.refusal_code == code
  // SPEC S14
  ensures o.missing_facts == mis
  // SPEC S15
  ensures o.warnings == ws
{
  o := Out(rtOut, cov, gap, since, tot, mapped, uncCnt, uncIds, carIds, carCnt, flag, indet, code, mis, ws);
}

method TwinComputeFull(rt: seq<char>, opinion: seq<char>, exceptions: int,
                       ps: seq<char>, pe: seq<char>, fye: seq<char>, asof: seq<char>,
                       cs: seq<Cuec>, ss: seq<Sub>) returns (o: Out)
  // SPEC S1
  ensures orderCode(ps, pe, fye, asof) == NoStr ==> o.covers_fiscal_year_end == JustBool(coversOf(ps, pe, fye))
  // SPEC S2
  ensures orderCode(ps, pe, fye, asof) == NoStr ==> o.bridge_gap_days == JustInt(gapOf(pe, fye))
  // SPEC S3
  ensures orderCode(ps, pe, fye, asof) == NoStr ==> o.days_since_period_end == JustInt(sinceOf(pe, asof))
  // SPEC S4
  ensures o.cuec_total == JustInt(|cs|)
  // SPEC S5
  ensures orderCode(ps, pe, fye, asof) == NoStr ==> o.cuec_mapped_count == JustInt(|cs| - |uncoveredOf(cs)|)
  // SPEC S6
  ensures orderCode(ps, pe, fye, asof) == NoStr ==> o.cuec_uncovered_count == JustInt(|uncoveredOf(cs)|)
  // SPEC S7
  ensures o.uncovered_cuec_ids == uncoveredOf(cs)
  // SPEC S8
  ensures o.carved_out_subservice_ids == carvedOf(ss)
  // SPEC S9
  ensures o.carved_out_count == JustInt(|carvedOf(ss)|)
  // SPEC S10
  ensures o.opinion_or_exception_flag == JustBool(opinionFlag(opinion, exceptions))
  // SPEC S11
  ensures orderCode(ps, pe, fye, asof) == NoStr ==> o.warnings == warningsOf(rt, ps, fye, pe, asof, cs, ss, opinion, exceptions)
  // SPEC S12
  ensures orderCode(ps, pe, fye, asof) == NoStr ==> (o.report_type == JustStr(rt) && !o.indeterminate && o.refusal_code == NoStr && o.missing_facts == [])
  // SPEC S14
  ensures orderCode(ps, pe, fye, asof) == NoStr && coversOf(ps, pe, fye) ==> o.bridge_gap_days == JustInt(0)
  ensures o.report_type == reportTypeOut(orderCode(ps, pe, fye, asof), rt)
  ensures o.covers_fiscal_year_end == JustBool(coversOf(ps, pe, fye))
  ensures o.bridge_gap_days == JustInt(gapOf(pe, fye))
  ensures o.days_since_period_end == JustInt(sinceOf(pe, asof))
  ensures o.cuec_total == JustInt(|cs|)
  ensures o.cuec_mapped_count == JustInt(|cs| - |uncoveredOf(cs)|)
  ensures o.cuec_uncovered_count == JustInt(|uncoveredOf(cs)|)
  ensures o.uncovered_cuec_ids == uncoveredOf(cs)
  ensures o.carved_out_subservice_ids == carvedOf(ss)
  ensures o.carved_out_count == JustInt(|carvedOf(ss)|)
  ensures o.opinion_or_exception_flag == JustBool(opinionFlag(opinion, exceptions))
  ensures o.indeterminate == false
  ensures o.refusal_code == orderCode(ps, pe, fye, asof)
  ensures o.missing_facts == []
  ensures o.warnings == warningsOut(orderCode(ps, pe, fye, asof), rt, ps, fye, pe, asof, cs, ss, opinion, exceptions)
{
  var code := orderCode(ps, pe, fye, asof);
  var ok := code == NoStr;
  var rtOut := reportTypeOut(code, rt);
  var cov := JustBool(coversOf(ps, pe, fye));
  var gap := JustInt(gapOf(pe, fye));
  var since := JustInt(sinceOf(pe, asof));
  var tot := JustInt(|cs|);
  var mapped := JustInt(|cs| - |uncoveredOf(cs)|);
  var uncCnt := JustInt(|uncoveredOf(cs)|);
  var uncIds := uncoveredOf(cs);
  var carIds := carvedOf(ss);
  var carCnt := JustInt(|carvedOf(ss)|);
  var flag := JustBool(opinionFlag(opinion, exceptions));
  var ws := warningsOut(code, rt, ps, fye, pe, asof, cs, ss, opinion, exceptions);
  var mis: seq<seq<char>> := [];
  if coversOf(ps, pe, fye) {
    assert gapOf(pe, fye) == 0;
  }
  o := TwinCompute(rtOut, cov, gap, since, tot, mapped, uncCnt, uncIds, carIds, carCnt, flag, false, code, mis, ws);
}

lemma DateFacts()
  ensures parseIso("2025-01-01") == JustInt(dayNumber(2025, 1, 1))
  ensures parseIso("2025-12-31") == JustInt(dayNumber(2025, 12, 31))
  ensures parseIso("2025-09-30") == JustInt(dayNumber(2025, 9, 30))
  ensures parseIso("2025-04-01") == JustInt(dayNumber(2025, 4, 1))
  ensures parseIso("2026-02-15") == JustInt(dayNumber(2026, 2, 15))
  ensures dayNumber(2025, 12, 31) - dayNumber(2025, 9, 30) == 92
  ensures dayNumber(2026, 2, 15) - dayNumber(2025, 12, 31) == 46
  ensures dayNumber(2026, 2, 15) - dayNumber(2025, 9, 30) == 138
  ensures dayNumber(2025, 12, 31) - dayNumber(2025, 1, 1) >= 0
{
}

function cuecs1(): seq<Cuec>
{
  [Cuec("cuec-01", true), Cuec("cuec-02", true), Cuec("cuec-03", true)]
}

function subs1(): seq<Sub>
{
  [Sub("sub-hosting", false)]
}

method TwinWitness()
{
  DateFacts();
  var cs := cuecs1();
  var ss := subs1();
  var o1 := TwinComputeFull("type2", "unmodified", 0, "2025-01-01", "2025-12-31", "2025-12-31", "2026-02-15", cs, ss);
  assert orderCode("2025-01-01", "2025-12-31", "2025-12-31", "2026-02-15") == NoStr;
  assert coversOf("2025-01-01", "2025-12-31", "2025-12-31");
  assert gapOf("2025-12-31", "2025-12-31") == 0;
  assert sinceOf("2025-12-31", "2026-02-15") == 46;
  assert uncoveredOf(cs) == [];
  assert carvedOf(ss) == [];
  assert o1.covers_fiscal_year_end == JustBool(true);
  assert o1.bridge_gap_days == JustInt(0);
  assert o1.days_since_period_end == JustInt(46);
  assert o1.cuec_total == JustInt(3);
  assert o1.cuec_mapped_count == JustInt(3);
  assert o1.warnings == [];
  assert o1.indeterminate == false;
  assert o1.refusal_code == NoStr;

  var o2 := TwinComputeFull("type2", "unmodified", 0, "2025-04-01", "2025-09-30", "2025-12-31", "2026-02-15", cs, ss);
  assert orderCode("2025-04-01", "2025-09-30", "2025-12-31", "2026-02-15") == NoStr;
  assert !coversOf("2025-04-01", "2025-09-30", "2025-12-31");
  assert gapOf("2025-09-30", "2025-12-31") == 92;
  assert sinceOf("2025-09-30", "2026-02-15") == 138;
  assert o2.covers_fiscal_year_end == JustBool(false);
  assert o2.bridge_gap_days == JustInt(92);
  assert o2.days_since_period_end == JustInt(138);
  assert o2.warnings == ["BRIDGE_GAP_PRESENT"];
}
