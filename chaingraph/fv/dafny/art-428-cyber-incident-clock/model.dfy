// Target: art-428-cyber-incident-clock
// Mechanical proof model; no human wrote the spec.
// types anywhere. The driver resolves ISO timestamps and shapes the
// presentation strings; Dafny decides the Eastern business-day walk,
// federal holidays, DST offsets, hash syntax, applicability nulling, item
// state, lateness and the exception code.

const HOUR_MS: int := 3600000
const DAY_MS: int := 86400000

datatype Det = Det(
  applicable: bool,
  deadline_given: bool,
  completed_given: bool,
  completed_late: bool,
  item_state: seq<char>,
  exception_code: seq<char>
)

datatype Out = Out(
  det_parsed: bool,
  hash_wf: bool,
  bank: Det,
  sec: Det,
  nydfs: Det
)

function lateOf(applicable: bool, det_present: bool, completed_present: bool, completed_after: bool): bool
{
  applicable && det_present && completed_present && completed_after
}

function stateOf(applicable: bool, completed_present: bool): seq<char>
{
  if !applicable then "not_applicable"
  else if completed_present then "done"
  else "pending_human"
}

function excCodeOf(
  applicable: bool, det_present: bool, completed_present: bool,
  completed_late: bool, evaluated_after: bool
): seq<char>
{
  if !applicable then ""
  else if completed_late then "NOTIFICATION_FILED_AFTER_DEADLINE"
  else if !completed_present && det_present && evaluated_after then "NOTIFICATION_DEADLINE_MISSED"
  else ""
}

function determOf(
  applicable: bool, det_present: bool, completed_present: bool,
  completed_after: bool, evaluated_after: bool
): Det
{
  var late := lateOf(applicable, det_present, completed_present, completed_after);
  Det(applicable, applicable && det_present, applicable && completed_present,
    late, stateOf(applicable, completed_present),
    excCodeOf(applicable, det_present, completed_present, late, evaluated_after))
}

function DowOfEpochDay(day: int): int
{
  ((day + 4) % 7 + 7) % 7
}

function EpochDayOfCivil(y: int, month0: int, day: int): int
{
  var yy := y - (if month0 <= 1 then 1 else 0);
  var era := yy / 400;
  var yoe := yy - era * 400;
  var mp := month0 + (if month0 > 1 then -2 else 10);
  var doy := (153 * mp + 2) / 5 + day - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}

function CivilOfEpochDay(day: int): (int, int, int)
{
  var z := day + 719468;
  var era := z / 146097;
  var doe := z - era * 146097;
  var yoe := (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365;
  var y := yoe + era * 400;
  var doy := doe - (365 * yoe + yoe / 4 - yoe / 100);
  var mp := (5 * doy + 2) / 153;
  var d := doy - (153 * mp + 2) / 5 + 1;
  var m := mp + (if mp < 10 then 3 else -9);
  (y + (if m <= 2 then 1 else 0), m - 1, d)
}

function NthWeekdayOfMonth(y: int, month0: int, weekday: int, n: int): int
{
  var first := EpochDayOfCivil(y, month0, 1);
  first + ((weekday - DowOfEpochDay(first) + 7) % 7) + 7 * (n - 1)
}

function LastWeekdayOfMonth(y: int, month0: int, weekday: int): int
{
  var last := EpochDayOfCivil(y, month0 + 1, 0);
  last - ((DowOfEpochDay(last) - weekday + 7) % 7)
}

function ObservedDay(day: int): int
{
  var w := DowOfEpochDay(day);
  if w == 6 then day - 1 else if w == 0 then day + 1 else day
}

function FederalHolidaysIn(year: int): set<int>
{
  var base := {
    ObservedDay(EpochDayOfCivil(year, 0, 1)),
    NthWeekdayOfMonth(year, 0, 1, 3),
    NthWeekdayOfMonth(year, 1, 1, 3),
    LastWeekdayOfMonth(year, 4, 1),
    ObservedDay(EpochDayOfCivil(year, 6, 4)),
    NthWeekdayOfMonth(year, 8, 1, 1),
    NthWeekdayOfMonth(year, 9, 1, 2),
    ObservedDay(EpochDayOfCivil(year, 10, 11)),
    NthWeekdayOfMonth(year, 10, 4, 4),
    ObservedDay(EpochDayOfCivil(year, 11, 25))
  };
  var withJune := if year >= 2021 then base + {ObservedDay(EpochDayOfCivil(year, 5, 19))} else base;
  var inaug := EpochDayOfCivil(year, 0, 20);
  var inaugDay := if DowOfEpochDay(inaug) == 0 then inaug + 1 else inaug;
  if year % 4 == 1 then withJune + {inaugDay} else withJune
}

function IsFederalHoliday(day: int): bool
{
  var c := CivilOfEpochDay(day);
  var y := c.0;
  day in FederalHolidaysIn(y) || day in FederalHolidaysIn(y + 1)
}

function IsBusinessDay(day: int): bool
{
  var w := DowOfEpochDay(day);
  w != 0 && w != 6 && !IsFederalHoliday(day)
}

function EasternOffsetHoursAtUtc(ms: int): int
{
  var c := CivilOfEpochDay(ms / DAY_MS);
  var y := c.0;
  var start := NthWeekdayOfMonth(y, 2, 0, 2) * DAY_MS + 7 * HOUR_MS;
  var end := NthWeekdayOfMonth(y, 10, 0, 1) * DAY_MS + 6 * HOUR_MS;
  if ms >= start && ms < end then -4 else -5
}

function EasternOffsetHoursAtWall(wallMs: int): int
{
  var c := CivilOfEpochDay(wallMs / DAY_MS);
  var y := c.0;
  var start := NthWeekdayOfMonth(y, 2, 0, 2) * DAY_MS + 2 * HOUR_MS;
  var end := NthWeekdayOfMonth(y, 10, 0, 1) * DAY_MS + 2 * HOUR_MS;
  if wallMs >= start && wallMs < end then -4 else -5
}

function WalkBusinessDays(day: int, remaining: int, steps: nat): int
  decreases steps
{
  if remaining <= 0 || steps == 0 then day
  else if IsBusinessDay(day + 1) then WalkBusinessDays(day + 1, remaining - 1, steps - 1)
  else WalkBusinessDays(day + 1, remaining, steps - 1)
}

function AddBusinessDaysEastern(ms: int, n: int): int
{
  var wall := ms + EasternOffsetHoursAtUtc(ms) * HOUR_MS;
  var day := wall / DAY_MS;
  var tod := wall - day * DAY_MS;
  var deadlineDay := WalkBusinessDays(day, n, 64);
  var deadlineWall := deadlineDay * DAY_MS + tod;
  deadlineWall - EasternOffsetHoursAtWall(deadlineWall) * HOUR_MS
}

function IsHexDigit(c: char): bool
{
  ('0' <= c && c <= '9') || ('a' <= c && c <= 'f')
}

function AllHexDigits(s: seq<char>): bool
  decreases |s|
{
  |s| == 0 || (IsHexDigit(s[0]) && AllHexDigits(s[1..]))
}

function IsWellFormedHash(s: seq<char>): bool
{
  |s| == 71 && s[0..7] == "sha256:" && AllHexDigits(s[7..])
}

lemma DetermBasics()
  ensures stateOf(false, false) == "not_applicable"
  ensures stateOf(true, false) == "pending_human"
  ensures stateOf(true, true) == "done"
  ensures lateOf(true, true, true, true)
  ensures !lateOf(true, false, true, true)
  ensures excCodeOf(true, true, true, true, false) == "NOTIFICATION_FILED_AFTER_DEADLINE"
  ensures excCodeOf(true, true, false, false, true) == "NOTIFICATION_DEADLINE_MISSED"
  ensures excCodeOf(false, true, false, false, true) == ""
{
}

method TwinCompute(
  det_present: bool, hash_wf: bool,
  bank_app: bool, bank_comp_present: bool, bank_comp_after: bool, bank_eval_after: bool,
  sec_app: bool, sec_comp_present: bool, sec_comp_after: bool, sec_eval_after: bool,
  nydfs_app: bool, nydfs_comp_present: bool, nydfs_comp_after: bool, nydfs_eval_after: bool
) returns (o: Out)
  // SPEC S1
  ensures o.det_parsed == det_present
  // SPEC S2
  ensures o.hash_wf == hash_wf
  // SPEC S3
  ensures o.bank.deadline_given == (bank_app && det_present)
  // SPEC S4
  ensures o.bank.completed_given == (bank_app && bank_comp_present)
  // SPEC S5
  ensures o.bank.completed_late == lateOf(bank_app, det_present, bank_comp_present, bank_comp_after)
  // SPEC S6
  ensures o.bank.item_state == stateOf(bank_app, bank_comp_present)
  // SPEC S7
  ensures o.bank.exception_code == excCodeOf(bank_app, det_present, bank_comp_present, o.bank.completed_late, bank_eval_after)
  // SPEC S8
  ensures o.sec.deadline_given == (sec_app && det_present)
  // SPEC S9
  ensures o.sec.completed_given == (sec_app && sec_comp_present)
  // SPEC S10
  ensures o.sec.completed_late == lateOf(sec_app, det_present, sec_comp_present, sec_comp_after)
  // SPEC S11
  ensures o.sec.item_state == stateOf(sec_app, sec_comp_present)
  // SPEC S12
  ensures o.sec.exception_code == excCodeOf(sec_app, det_present, sec_comp_present, o.sec.completed_late, sec_eval_after)
  // SPEC S13
  ensures o.nydfs.deadline_given == (nydfs_app && det_present)
  // SPEC S14
  ensures o.nydfs.completed_given == (nydfs_app && nydfs_comp_present)
  // SPEC S15
  ensures o.nydfs.completed_late == lateOf(nydfs_app, det_present, nydfs_comp_present, nydfs_comp_after)
  // SPEC S16
  ensures o.nydfs.item_state == stateOf(nydfs_app, nydfs_comp_present)
  // SPEC S17
  ensures o.nydfs.exception_code == excCodeOf(nydfs_app, det_present, nydfs_comp_present, o.nydfs.completed_late, nydfs_eval_after)
{
  var bank_dg := bank_app && det_present;
  var bank_cg := bank_app && bank_comp_present;
  var sec_dg := sec_app && det_present;
  var sec_cg := sec_app && sec_comp_present;
  var nydfs_dg := nydfs_app && det_present;
  var nydfs_cg := nydfs_app && nydfs_comp_present;
  var b := Det(bank_app, bank_dg, bank_cg,
    lateOf(bank_app, det_present, bank_comp_present, bank_comp_after),
    stateOf(bank_app, bank_comp_present),
    excCodeOf(bank_app, det_present, bank_comp_present,
      lateOf(bank_app, det_present, bank_comp_present, bank_comp_after), bank_eval_after));
  var s := Det(sec_app, sec_dg, sec_cg,
    lateOf(sec_app, det_present, sec_comp_present, sec_comp_after),
    stateOf(sec_app, sec_comp_present),
    excCodeOf(sec_app, det_present, sec_comp_present,
      lateOf(sec_app, det_present, sec_comp_present, sec_comp_after), sec_eval_after));
  var n := Det(nydfs_app, nydfs_dg, nydfs_cg,
    lateOf(nydfs_app, det_present, nydfs_comp_present, nydfs_comp_after),
    stateOf(nydfs_app, nydfs_comp_present),
    excCodeOf(nydfs_app, det_present, nydfs_comp_present,
      lateOf(nydfs_app, det_present, nydfs_comp_present, nydfs_comp_after), nydfs_eval_after));
  o := Out(det_present, hash_wf, b, s, n);
}

datatype RawOut = RawOut(
  result: Out,
  bank_deadline_ms: int,
  sec_deadline_ms: int,
  nydfs_deadline_ms: int
)

method TwinComputeRaw(
  detMs: int, det_present: bool,
  evalMs: int, eval_present: bool,
  bankCompMs: int, bank_comp_present: bool,
  secCompMs: int, sec_comp_present: bool,
  nydfsCompMs: int, nydfs_comp_present: bool,
  hashRaw: seq<char>,
  bankScope: bool, secScope: bool, nydfsScope: bool
) returns (raw: RawOut)
{
  var bank_app := bankScope;
  var sec_app := secScope;
  var nydfs_app := nydfsScope;
  var bankDeadlineMs := if det_present && bank_app then detMs + 36 * HOUR_MS else 0;
  var secDeadlineMs := if det_present && sec_app then AddBusinessDaysEastern(detMs, 4) else 0;
  var nydfsDeadlineMs := if det_present && nydfs_app then detMs + 72 * HOUR_MS else 0;
  var bank_after := det_present && bank_app && bank_comp_present && bankCompMs > bankDeadlineMs;
  var sec_after := det_present && sec_app && sec_comp_present && secCompMs > secDeadlineMs;
  var nydfs_after := det_present && nydfs_app && nydfs_comp_present && nydfsCompMs > nydfsDeadlineMs;
  var bank_eval_after := det_present && bank_app && eval_present && evalMs > bankDeadlineMs;
  var sec_eval_after := det_present && sec_app && eval_present && evalMs > secDeadlineMs;
  var nydfs_eval_after := det_present && nydfs_app && eval_present && evalMs > nydfsDeadlineMs;
  var o := TwinCompute(det_present, IsWellFormedHash(hashRaw),
    bank_app, bank_comp_present, bank_after, bank_eval_after,
    sec_app, sec_comp_present, sec_after, sec_eval_after,
    nydfs_app, nydfs_comp_present, nydfs_after, nydfs_eval_after);
  raw := RawOut(o, bankDeadlineMs, secDeadlineMs, nydfsDeadlineMs);
}

method AssertSpec(
  det_present: bool, hash_wf: bool,
  bank_app: bool, bank_comp_present: bool, bank_comp_after: bool, bank_eval_after: bool,
  sec_app: bool, sec_comp_present: bool, sec_comp_after: bool, sec_eval_after: bool,
  nydfs_app: bool, nydfs_comp_present: bool, nydfs_comp_after: bool, nydfs_eval_after: bool
)
{
  var o := TwinCompute(det_present, hash_wf,
    bank_app, bank_comp_present, bank_comp_after, bank_eval_after,
    sec_app, sec_comp_present, sec_comp_after, sec_eval_after,
    nydfs_app, nydfs_comp_present, nydfs_comp_after, nydfs_eval_after);
  assert o.det_parsed == det_present;
  assert o.hash_wf == hash_wf;
  if bank_app && det_present {
    assert o.bank.deadline_given == bank_app && det_present;
  } else {
    assert !o.bank.deadline_given;
  }
  if bank_app && bank_comp_present {
    assert o.bank.completed_given == bank_app && bank_comp_present;
  } else {
    assert !o.bank.completed_given;
  }
  if sec_app && det_present {
    assert o.sec.deadline_given == sec_app && det_present;
  } else {
    assert !o.sec.deadline_given;
  }
  if sec_app && sec_comp_present {
    assert o.sec.completed_given == sec_app && sec_comp_present;
  } else {
    assert !o.sec.completed_given;
  }
  if nydfs_app && det_present {
    assert o.nydfs.deadline_given == nydfs_app && det_present;
  } else {
    assert !o.nydfs.deadline_given;
  }
  if nydfs_app && nydfs_comp_present {
    assert o.nydfs.completed_given == nydfs_app && nydfs_comp_present;
  } else {
    assert !o.nydfs.completed_given;
  }
  if bank_app && det_present {
    assert o.bank.deadline_given == bank_app && det_present;
  }
  if bank_app && bank_comp_present {
    assert o.bank.completed_given == bank_app && bank_comp_present;
  }
  if sec_app && det_present {
    assert o.sec.deadline_given == sec_app && det_present;
  }
  if sec_app && sec_comp_present {
    assert o.sec.completed_given == sec_app && sec_comp_present;
  }
  if nydfs_app && det_present {
    assert o.nydfs.deadline_given == nydfs_app && det_present;
  }
  if nydfs_app && nydfs_comp_present {
    assert o.nydfs.completed_given == nydfs_app && nydfs_comp_present;
  }
  assert o.bank.completed_late == lateOf(bank_app, det_present, bank_comp_present, bank_comp_after);
  assert o.bank.item_state == stateOf(bank_app, bank_comp_present);
  assert o.bank.exception_code == excCodeOf(bank_app, det_present, bank_comp_present, o.bank.completed_late, bank_eval_after);
  assert o.sec.completed_late == lateOf(sec_app, det_present, sec_comp_present, sec_comp_after);
  assert o.sec.item_state == stateOf(sec_app, sec_comp_present);
  assert o.sec.exception_code == excCodeOf(sec_app, det_present, sec_comp_present, o.sec.completed_late, sec_eval_after);
  assert o.nydfs.completed_late == lateOf(nydfs_app, det_present, nydfs_comp_present, nydfs_comp_after);
  assert o.nydfs.item_state == stateOf(nydfs_app, nydfs_comp_present);
  assert o.nydfs.exception_code == excCodeOf(nydfs_app, det_present, nydfs_comp_present, o.nydfs.completed_late, nydfs_eval_after);
  DetermBasics();
}
