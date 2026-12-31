// Target: art-467-dora-incident-classifier
// integers, booleans and strings. NO float types anywhere.
// The driver only converts ISO strings to epoch milliseconds and formats the
// resulting instants back to ISO. Every clock decision is made here: the
// initial-limb choice, the four order-contradiction pairs, the extension
// rule, the weekend/bank-holiday roll, the calendar-month clamp and the
// per-stage due-ness state.

const HOUR_MS: int := 3600000
const DAY_MS: int := 86400000
const MIN_MS: int := 60000

function knownClass(ec: seq<char>): bool
{
  ec == "credit_institution" || ec == "ccp" || ec == "trading_venue" ||
  ec == "nis2_essential_important" || ec == "nca_notified" || ec == "other"
}

function deniedClass(ec: seq<char>): bool
{
  ec == "credit_institution" || ec == "ccp" || ec == "trading_venue" ||
  ec == "nis2_essential_important" || ec == "nca_notified"
}

function scheduleOf(malformed: bool, awarePresent: bool, classPresent: bool, ec: seq<char>): seq<char>
{
  if malformed then "malformed"
  else if !awarePresent || !classPresent || ec == "" || !knownClass(ec) then "not_evaluable"
  else "evaluable"
}

function contradictory(
  awarePresent: bool, classPresent: bool, initPresent: bool,
  interPresent: bool, latestPresent: bool,
  awareMs: int, classMs: int, initMs: int, interMs: int, latestMs: int
): bool
{
  (awarePresent && classPresent && classMs < awareMs) ||
  (classPresent && initPresent && initMs < classMs) ||
  (initPresent && interPresent && interMs < initMs) ||
  (interPresent && latestPresent && latestMs < interMs)
}

function initLimbFromAware(awareMs: int, classMs: int): bool
{
  if classMs - awareMs > 24 * HOUR_MS then false
  else if classMs + 4 * HOUR_MS < awareMs + 24 * HOUR_MS then false
  else if awareMs + 24 * HOUR_MS < classMs + 4 * HOUR_MS then true
  else false
}

function initRawMs(awareMs: int, classMs: int): int
{
  if classMs - awareMs > 24 * HOUR_MS then classMs + 4 * HOUR_MS
  else if classMs + 4 * HOUR_MS < awareMs + 24 * HOUR_MS then classMs + 4 * HOUR_MS
  else awareMs + 24 * HOUR_MS
}

function initReasonOf(awareMs: int, classMs: int): seq<char>
{
  if classMs - awareMs > 24 * HOUR_MS then "INITIAL_DEADLINE_LATE_CLASSIFICATION_ART5_2"
  else if classMs + 4 * HOUR_MS < awareMs + 24 * HOUR_MS then "INITIAL_DEADLINE_CLASSIFICATION_4H"
  else if awareMs + 24 * HOUR_MS < classMs + 4 * HOUR_MS then "INITIAL_DEADLINE_AWARENESS_24H"
  else "INITIAL_DEADLINE_LIMBS_EQUAL"
}

function extReasonOf(isFinal: bool, ec: seq<char>, withdrawn: bool, holidaySeen: bool): seq<char>
{
  if isFinal then "EXTENSION_KEEP_FINAL_REPORT"
  else if withdrawn then "EXTENSION_DENIED_NCA_WITHDRAWN"
  else if deniedClass(ec) then "EXTENSION_DENIED_ENTITY_CLASS"
  else if holidaySeen then "EXTENSION_ALLOWED_WEEKEND_BANK_HOLIDAY"
  else "EXTENSION_ALLOWED_WEEKEND"
}

function extAllows(reason: seq<char>): bool
{
  reason == "EXTENSION_KEEP_FINAL_REPORT" ||
  reason == "EXTENSION_ALLOWED_WEEKEND" ||
  reason == "EXTENSION_ALLOWED_WEEKEND_BANK_HOLIDAY"
}

function epochDayLocal(ms: int, offMin: int): int
{
  (ms + offMin * MIN_MS) / DAY_MS
}

function dow(day: int): int
{
  ((day + 4) % 7 + 7) % 7
}

function inHolidays(day: int, hs: seq<int>): bool
  decreases |hs|
{
  if |hs| == 0 then false else (hs[0] == day || inHolidays(day, hs[1..]))
}

function nonWorking(ms: int, offMin: int, hs: seq<int>): bool
{
  var d := epochDayLocal(ms, offMin);
  var w := dow(d);
  w == 0 || w == 6 || inHolidays(d, hs)
}

function noonMs(day: int, offMin: int): int
{
  day * DAY_MS + 12 * HOUR_MS - offMin * MIN_MS
}

function rollFrom(day: int, guard: nat, offMin: int, hs: seq<int>): int
  decreases guard
{
  var w := dow(day);
  if w != 0 && w != 6 && !inHolidays(day, hs) then noonMs(day, offMin)
  else if guard == 0 then noonMs(day, offMin)
  else rollFrom(day + 1, guard - 1, offMin, hs)
}

function rolledDeadline(ms: int, offMin: int, hs: seq<int>): int
{
  rollFrom(epochDayLocal(ms, offMin) + 1, 60, offMin, hs)
}

function clampedDay(day: int, lastDay: int): int
{
  if day < lastDay then day else lastDay
}

function addMonthMs(baseMs: int, baseDay: int, monthLen: int, lastDay: int): int
{
  baseMs + (monthLen + clampedDay(baseDay, lastDay) - baseDay) * DAY_MS
}

function stateOf(given: bool, logicalPresent: bool, logicalMs: int, deadlineMs: int): seq<char>
{
  if !given then "not_evaluable"
  else if !logicalPresent then "not_evaluable"
  else if logicalMs < deadlineMs then "not_yet_due"
  else if logicalMs == deadlineMs then "due"
  else "overdue"
}

function absentReason(malformed: bool, contra: bool, fallback: seq<char>): seq<char>
{
  if malformed then "TIMESTAMP_UNPARSEABLE_OR_NO_OFFSET"
  else if contra then "TIMESTAMP_ORDER_CONTRADICTION"
  else fallback
}

function interReasonOf(ev: bool, malformed: bool, contra: bool, initPresent: bool): seq<char>
{
  if !ev then (if malformed then "TIMESTAMP_UNPARSEABLE_OR_NO_OFFSET" else "STAGE_TIMESTAMP_MISSING")
  else if contra then "TIMESTAMP_ORDER_CONTRADICTION"
  else if !initPresent then "INTERMEDIATE_INITIAL_NOT_SUBMITTED"
  else "INTERMEDIATE_FROM_INITIAL_SUBMISSION_72H"
}

function finalUsesUpdate(interPresent: bool, latestPresent: bool, interMs: int, latestMs: int): bool
{
  interPresent && latestPresent && latestMs > interMs
}

function finalReasonOf(useUpdate: bool): seq<char>
{
  if useUpdate then "FINAL_FROM_LATEST_UPDATE_1M" else "FINAL_FROM_INTERMEDIATE_SUBMISSION_1M"
}

datatype Out = Out(
  schedule_state: seq<char>,
  contra: bool,
  init_given: bool,
  init_reason: seq<char>,
  init_from_aware: bool,
  init_deadline: int,
  init_state: seq<char>,
  init_ext_rule: seq<char>,
  init_ext_applied: bool,
  inter_given: bool,
  inter_reason: seq<char>,
  inter_deadline: int,
  inter_state: seq<char>,
  inter_ext_rule: seq<char>,
  inter_ext_applied: bool,
  final_given: bool,
  final_reason: seq<char>,
  final_deadline: int,
  final_state: seq<char>,
  final_from_update: bool,
  final_ext_applied: bool,
  tpp: bool
)

lemma ClockBasics()
  ensures initRawMs(0, 0) == 4 * HOUR_MS
  ensures initLimbFromAware(0, 0) == false
  ensures initReasonOf(0, 20 * HOUR_MS) == "INITIAL_DEADLINE_LIMBS_EQUAL"
  ensures initReasonOf(0, 25 * HOUR_MS) == "INITIAL_DEADLINE_LATE_CLASSIFICATION_ART5_2"
  ensures initRawMs(0, 25 * HOUR_MS) == 29 * HOUR_MS
  ensures extReasonOf(false, "other", false, false) == "EXTENSION_ALLOWED_WEEKEND"
  ensures extReasonOf(false, "ccp", false, false) == "EXTENSION_DENIED_ENTITY_CLASS"
  ensures extReasonOf(true, "ccp", true, false) == "EXTENSION_KEEP_FINAL_REPORT"
  ensures stateOf(true, true, 10, 20) == "not_yet_due"
  ensures stateOf(true, true, 20, 20) == "due"
  ensures stateOf(true, true, 21, 20) == "overdue"
  ensures stateOf(false, true, 21, 20) == "not_evaluable"
  ensures nonWorking(2 * DAY_MS, 0, []) == true
  ensures addMonthMs(0, 31, 31, 28) == 28 * DAY_MS
{
}

method TwinCompute(
  malformed: bool, awarePresent: bool, classPresent: bool, ec: seq<char>,
  withdrawn: bool, tpp: bool,
  awareMs: int, classMs: int, initPresent: bool, initMs: int,
  interPresent: bool, interMs: int, latestPresent: bool, latestMs: int,
  logicalPresent: bool, logicalMs: int,
  offMin: int, holidays: seq<int>,
  baseDay: int, monthLen: int, targetLastDay: int
) returns (o: Out)
  // SPEC S1
  ensures o.schedule_state == scheduleOf(malformed, awarePresent, classPresent, ec)
  // SPEC S2
  ensures o.contra == contradictory(awarePresent, classPresent, initPresent, interPresent, latestPresent, awareMs, classMs, initMs, interMs, latestMs)
  // SPEC S3
  ensures o.init_given == (scheduleOf(malformed, awarePresent, classPresent, ec) == "evaluable" && !contradictory(awarePresent, classPresent, initPresent, interPresent, latestPresent, awareMs, classMs, initMs, interMs, latestMs))
  // SPEC S4
  ensures o.init_reason == (if o.init_given then initReasonOf(awareMs, classMs) else absentReason(malformed, o.contra, "STAGE_TIMESTAMP_MISSING"))
  // SPEC S5
  ensures o.init_from_aware == initLimbFromAware(awareMs, classMs)
  // SPEC S6
  ensures o.init_ext_rule == extReasonOf(false, ec, withdrawn, |holidays| > 0)
  // SPEC S7
  ensures o.init_ext_applied == (o.init_given && nonWorking(initRawMs(awareMs, classMs), offMin, holidays) && extAllows(o.init_ext_rule))
  // SPEC S8
  ensures o.init_deadline == (if o.init_ext_applied then rolledDeadline(initRawMs(awareMs, classMs), offMin, holidays) else initRawMs(awareMs, classMs))
  // SPEC S9
  ensures o.init_state == stateOf(o.init_given, logicalPresent, logicalMs, o.init_deadline)
  // SPEC S10
  ensures o.inter_given == (scheduleOf(malformed, awarePresent, classPresent, ec) == "evaluable" && initPresent && !contradictory(awarePresent, classPresent, initPresent, interPresent, latestPresent, awareMs, classMs, initMs, interMs, latestMs))
  // SPEC S11
  ensures o.inter_reason == interReasonOf(scheduleOf(malformed, awarePresent, classPresent, ec) == "evaluable", malformed, o.contra, initPresent)
  // SPEC S12
  ensures o.inter_ext_rule == extReasonOf(false, ec, withdrawn, |holidays| > 0)
  // SPEC S13
  ensures o.inter_ext_applied == (o.inter_given && nonWorking(initMs + 72 * HOUR_MS, offMin, holidays) && extAllows(o.inter_ext_rule))
  // SPEC S14
  ensures o.inter_deadline == (if o.inter_ext_applied then rolledDeadline(initMs + 72 * HOUR_MS, offMin, holidays) else initMs + 72 * HOUR_MS)
  // SPEC S15
  ensures o.inter_state == stateOf(o.inter_given, logicalPresent, logicalMs, o.inter_deadline)
  // SPEC S16
  ensures o.final_given == (scheduleOf(malformed, awarePresent, classPresent, ec) == "evaluable" && interPresent)
  // SPEC S17
  ensures o.final_from_update == finalUsesUpdate(interPresent, latestPresent, interMs, latestMs)
  // SPEC S18
  ensures o.final_reason == (if !o.final_given then (if malformed then "TIMESTAMP_UNPARSEABLE_OR_NO_OFFSET" else "FINAL_NO_INTERMEDIATE_SUBMITTED") else finalReasonOf(o.final_from_update))
  // SPEC S19
  ensures o.final_ext_applied == (o.final_given && nonWorking(addMonthMs((if o.final_from_update then latestMs else interMs), baseDay, monthLen, targetLastDay), offMin, holidays))
  // SPEC S20
  ensures o.final_deadline == (if o.final_ext_applied then rolledDeadline(addMonthMs((if o.final_from_update then latestMs else interMs), baseDay, monthLen, targetLastDay), offMin, holidays) else addMonthMs((if o.final_from_update then latestMs else interMs), baseDay, monthLen, targetLastDay))
  // SPEC S21
  ensures o.final_state == (if !o.final_given then (if malformed then "not_evaluable" else "no_final_report_yet") else stateOf(true, logicalPresent, logicalMs, o.final_deadline))
  // SPEC S22
  ensures o.tpp == tpp
{
  var sched := scheduleOf(malformed, awarePresent, classPresent, ec);
  var ev := sched == "evaluable";
  var c := contradictory(awarePresent, classPresent, initPresent, interPresent, latestPresent, awareMs, classMs, initMs, interMs, latestMs);

  var iGiven := ev && !c;
  var iRaw := initRawMs(awareMs, classMs);
  var iExt := extReasonOf(false, ec, withdrawn, |holidays| > 0);
  var iNW := nonWorking(iRaw, offMin, holidays);
  var iApplied := iGiven && iNW && extAllows(iExt);
  var iDeadline := if iApplied then rolledDeadline(iRaw, offMin, holidays) else iRaw;
  var iState := stateOf(iGiven, logicalPresent, logicalMs, iDeadline);
  var iReason := if iGiven then initReasonOf(awareMs, classMs) else absentReason(malformed, c, "STAGE_TIMESTAMP_MISSING");
  var iFromAware := initLimbFromAware(awareMs, classMs);

  var gInter := ev && initPresent && !c;
  var interRaw := initMs + 72 * HOUR_MS;
  var interExt := extReasonOf(false, ec, withdrawn, |holidays| > 0);
  var interNW := nonWorking(interRaw, offMin, holidays);
  var interApplied := gInter && interNW && extAllows(interExt);
  var interDeadline := if interApplied then rolledDeadline(interRaw, offMin, holidays) else interRaw;
  var interState := stateOf(gInter, logicalPresent, logicalMs, interDeadline);
  var interReason := interReasonOf(ev, malformed, c, initPresent);

  var useUpdate := finalUsesUpdate(interPresent, latestPresent, interMs, latestMs);
  var gFinal := ev && interPresent;
  var baseMs := if useUpdate then latestMs else interMs;
  var finalRaw := addMonthMs(baseMs, baseDay, monthLen, targetLastDay);
  var finalExt := extReasonOf(true, ec, withdrawn, |holidays| > 0);
  var finalNW := nonWorking(finalRaw, offMin, holidays);
  var finalApplied := gFinal && finalNW && extAllows(finalExt);
  var finalDeadline := if finalApplied then rolledDeadline(finalRaw, offMin, holidays) else finalRaw;
  var finalState := if !gFinal then (if malformed then "not_evaluable" else "no_final_report_yet") else stateOf(true, logicalPresent, logicalMs, finalDeadline);
  var finalReasonV := if !gFinal then (if malformed then "TIMESTAMP_UNPARSEABLE_OR_NO_OFFSET" else "FINAL_NO_INTERMEDIATE_SUBMITTED") else finalReasonOf(useUpdate);

  o := Out(sched, c, iGiven, iReason, iFromAware, iDeadline, iState, iExt, iApplied,
    gInter, interReason, interDeadline, interState, interExt, interApplied,
    gFinal, finalReasonV, finalDeadline, finalState, useUpdate, finalApplied, tpp);
}

method TwinConsumer(
  malformed: bool, awarePresent: bool, classPresent: bool, ec: seq<char>,
  withdrawn: bool, tpp: bool,
  awareMs: int, classMs: int, initPresent: bool, initMs: int,
  interPresent: bool, interMs: int, latestPresent: bool, latestMs: int,
  logicalPresent: bool, logicalMs: int,
  offMin: int, holidays: seq<int>,
  baseDay: int, monthLen: int, targetLastDay: int
)
{
  var o := TwinCompute(malformed, awarePresent, classPresent, ec, withdrawn, tpp,
    awareMs, classMs, initPresent, initMs, interPresent, interMs, latestPresent, latestMs,
    logicalPresent, logicalMs, offMin, holidays, baseDay, monthLen, targetLastDay);
  assert o.schedule_state == scheduleOf(malformed, awarePresent, classPresent, ec);
  assert o.contra == contradictory(awarePresent, classPresent, initPresent, interPresent, latestPresent, awareMs, classMs, initMs, interMs, latestMs);
  assert o.init_given == (scheduleOf(malformed, awarePresent, classPresent, ec) == "evaluable" && !contradictory(awarePresent, classPresent, initPresent, interPresent, latestPresent, awareMs, classMs, initMs, interMs, latestMs));
  assert o.init_reason == (if o.init_given then initReasonOf(awareMs, classMs) else absentReason(malformed, o.contra, "STAGE_TIMESTAMP_MISSING"));
  assert o.init_from_aware == initLimbFromAware(awareMs, classMs);
  assert o.init_ext_rule == extReasonOf(false, ec, withdrawn, |holidays| > 0);
  assert o.init_ext_applied == (o.init_given && nonWorking(initRawMs(awareMs, classMs), offMin, holidays) && extAllows(o.init_ext_rule));
  assert o.init_deadline == (if o.init_ext_applied then rolledDeadline(initRawMs(awareMs, classMs), offMin, holidays) else initRawMs(awareMs, classMs));
  assert o.init_state == stateOf(o.init_given, logicalPresent, logicalMs, o.init_deadline);
  assert o.inter_given == (scheduleOf(malformed, awarePresent, classPresent, ec) == "evaluable" && initPresent && !contradictory(awarePresent, classPresent, initPresent, interPresent, latestPresent, awareMs, classMs, initMs, interMs, latestMs));
  assert o.inter_reason == interReasonOf(scheduleOf(malformed, awarePresent, classPresent, ec) == "evaluable", malformed, o.contra, initPresent);
  assert o.inter_ext_rule == extReasonOf(false, ec, withdrawn, |holidays| > 0);
  assert o.inter_ext_applied == (o.inter_given && nonWorking(initMs + 72 * HOUR_MS, offMin, holidays) && extAllows(o.inter_ext_rule));
  assert o.inter_deadline == (if o.inter_ext_applied then rolledDeadline(initMs + 72 * HOUR_MS, offMin, holidays) else initMs + 72 * HOUR_MS);
  assert o.inter_state == stateOf(o.inter_given, logicalPresent, logicalMs, o.inter_deadline);
  assert o.final_given == (scheduleOf(malformed, awarePresent, classPresent, ec) == "evaluable" && interPresent);
  assert o.final_from_update == finalUsesUpdate(interPresent, latestPresent, interMs, latestMs);
  assert o.final_reason == (if !o.final_given then (if malformed then "TIMESTAMP_UNPARSEABLE_OR_NO_OFFSET" else "FINAL_NO_INTERMEDIATE_SUBMITTED") else finalReasonOf(o.final_from_update));
  assert o.final_ext_applied == (o.final_given && nonWorking(addMonthMs((if o.final_from_update then latestMs else interMs), baseDay, monthLen, targetLastDay), offMin, holidays));
  assert o.final_deadline == (if o.final_ext_applied then rolledDeadline(addMonthMs((if o.final_from_update then latestMs else interMs), baseDay, monthLen, targetLastDay), offMin, holidays) else addMonthMs((if o.final_from_update then latestMs else interMs), baseDay, monthLen, targetLastDay));
  assert o.final_state == (if !o.final_given then (if malformed then "not_evaluable" else "no_final_report_yet") else stateOf(true, logicalPresent, logicalMs, o.final_deadline));
  assert o.tpp == tpp;
}

method AssertSpec(
  malformed: bool, awarePresent: bool, classPresent: bool, ec: seq<char>,
  withdrawn: bool, tpp: bool,
  awareMs: int, classMs: int, initPresent: bool, initMs: int,
  interPresent: bool, interMs: int, latestPresent: bool, latestMs: int,
  logicalPresent: bool, logicalMs: int,
  offMin: int, holidays: seq<int>,
  baseDay: int, monthLen: int, targetLastDay: int
)
{
  var o := TwinCompute(malformed, awarePresent, classPresent, ec, withdrawn, tpp,
    awareMs, classMs, initPresent, initMs, interPresent, interMs, latestPresent, latestMs,
    logicalPresent, logicalMs, offMin, holidays, baseDay, monthLen, targetLastDay);
  assert o.schedule_state == scheduleOf(malformed, awarePresent, classPresent, ec);
  assert o.contra == contradictory(awarePresent, classPresent, initPresent, interPresent, latestPresent, awareMs, classMs, initMs, interMs, latestMs);
  assert o.init_given == (scheduleOf(malformed, awarePresent, classPresent, ec) == "evaluable" && !contradictory(awarePresent, classPresent, initPresent, interPresent, latestPresent, awareMs, classMs, initMs, interMs, latestMs));
  assert o.inter_given == (scheduleOf(malformed, awarePresent, classPresent, ec) == "evaluable" && initPresent && !contradictory(awarePresent, classPresent, initPresent, interPresent, latestPresent, awareMs, classMs, initMs, interMs, latestMs));
  assert o.final_given == (scheduleOf(malformed, awarePresent, classPresent, ec) == "evaluable" && interPresent);
  assert o.tpp == tpp;
  ClockBasics();
}
