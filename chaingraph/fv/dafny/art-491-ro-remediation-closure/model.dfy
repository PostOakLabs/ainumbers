// Target: art-491-ro-remediation-closure
// Dafny model. Model of compute(pp) over exact int, bool and seq<char>.
// NO float types anywhere. Classify mirrors the §22.11 attestation-slot shape
// reused from art-428; TwinCompute aggregates over one certification period.
// Dates and identifiers are resolved by the driver and never enter the model.

datatype OptInt = NoInt | IntVal(v: int)

datatype Det = Det(
  closure_status: seq<char>,
  item_state: seq<char>,
  has_exception: bool
)

function closureStatus(closed: bool, overdue: bool): seq<char>
{
  if closed then "closed" else (if overdue then "overdue" else "open")
}

function itemStateOf(closed: bool): seq<char>
{
  if closed then "done" else "pending_human"
}

function exceptionOf(closed: bool, overdue: bool): bool
{
  !closed && overdue
}

function roundHundredths(num: int, den: int): int
  requires 0 < den
{
  (num * 2 + den) / (2 * den)
}

function readinessVerdict(total: int, overdue_count: int): seq<char>
{
  if total == 0 then "NO_OPEN_NOTIFICATIONS"
  else (if overdue_count == 0 then "READY" else "NOT_READY")
}

lemma ClassificationWitnesses()
  ensures closureStatus(true, false) == "closed"
  ensures closureStatus(false, true) == "overdue"
  ensures closureStatus(false, false) == "open"
  ensures closureStatus(true, true) == "closed"
  ensures itemStateOf(true) == "done"
  ensures itemStateOf(false) == "pending_human"
  ensures exceptionOf(false, true) == true
  ensures exceptionOf(false, false) == false
  ensures exceptionOf(true, true) == false
{
}

lemma CoverageWitnesses()
  ensures roundHundredths(20000, 2) == 10000
  ensures roundHundredths(10000, 2) == 5000
  ensures roundHundredths(20000, 3) == 6667
{
}

lemma ReadinessWitnesses()
  ensures readinessVerdict(0, 0) == "NO_OPEN_NOTIFICATIONS"
  ensures readinessVerdict(2, 0) == "READY"
  ensures readinessVerdict(2, 1) == "NOT_READY"
{
}

method Classify(closed: bool, overdue: bool) returns (d: Det)
  // SPEC S1
  ensures d.closure_status == closureStatus(closed, overdue)
  // SPEC S2
  ensures d.item_state == itemStateOf(closed)
  // SPEC S3
  ensures d.has_exception == exceptionOf(closed, overdue)
  // SPEC S4
  ensures d.has_exception == (d.closure_status == "overdue")
{
  var st := closureStatus(closed, overdue);
  var state := itemStateOf(closed);
  var ex := exceptionOf(closed, overdue);
  d := Det(st, state, ex);
}

datatype Out = Out(
  total: int,
  closed_count: int,
  overdue_count: int,
  open_count: int,
  coverage: OptInt,
  readiness: seq<char>
)

method TwinCompute(closed_in: int, overdue_in: int, open_in: int) returns (o: Out)
  requires 0 <= closed_in && 0 <= overdue_in && 0 <= open_in
  // SPEC S5
  ensures o.closed_count == closed_in
  // SPEC S6
  ensures o.overdue_count == overdue_in
  // SPEC S7
  ensures o.open_count == open_in
  // SPEC S8
  ensures o.total == closed_in + overdue_in + open_in
  // SPEC S9
  ensures o.coverage == (if o.total == 0 then NoInt else IntVal(roundHundredths(closed_in * 10000, o.total)))
  // SPEC S10
  ensures o.readiness == readinessVerdict(o.total, o.overdue_count)
  // SPEC S11
  ensures o.readiness == "READY" ==> o.overdue_count == 0
{
  var total := closed_in + overdue_in + open_in;
  var cov: OptInt := if total == 0 then NoInt else IntVal(roundHundredths(closed_in * 10000, total));
  var verdict := readinessVerdict(total, overdue_in);
  o := Out(total, closed_in, overdue_in, open_in, cov, verdict);
}

method AssertSpec(closed: bool, overdue: bool, closed_in: int, overdue_in: int, open_in: int)
  requires 0 <= closed_in && 0 <= overdue_in && 0 <= open_in
{
  var d := Classify(closed, overdue);
  assert d.closure_status == closureStatus(closed, overdue);
  assert d.item_state == itemStateOf(closed);
  assert d.has_exception == exceptionOf(closed, overdue);
  assert d.has_exception == (d.closure_status == "overdue");
  var o := TwinCompute(closed_in, overdue_in, open_in);
  assert o.closed_count == closed_in;
  assert o.overdue_count == overdue_in;
  assert o.open_count == open_in;
  assert o.total == closed_in + overdue_in + open_in;
  assert o.coverage == (if o.total == 0 then NoInt else IntVal(roundHundredths(closed_in * 10000, o.total)));
  assert o.readiness == readinessVerdict(o.total, o.overdue_count);
  assert o.readiness == "READY" ==> o.overdue_count == 0;
  ClassificationWitnesses();
  assert closureStatus(true, false) == "closed";
  assert closureStatus(false, true) == "overdue";
  assert closureStatus(false, false) == "open";
  assert closureStatus(true, true) == "closed";
  assert itemStateOf(true) == "done";
  assert itemStateOf(false) == "pending_human";
  assert exceptionOf(false, true) == true;
  assert exceptionOf(false, false) == false;
  assert exceptionOf(true, true) == false;
  CoverageWitnesses();
  assert roundHundredths(20000, 2) == 10000;
  assert roundHundredths(10000, 2) == 5000;
  assert roundHundredths(20000, 3) == 6667;
  ReadinessWitnesses();
  assert readinessVerdict(0, 0) == "NO_OPEN_NOTIFICATIONS";
  assert readinessVerdict(2, 0) == "READY";
  assert readinessVerdict(2, 1) == "NOT_READY";
  var all := TwinCompute(2, 0, 0);
  assert all.total == 2;
  assert all.coverage == IntVal(10000);
  assert all.readiness == "READY";
  var none := TwinCompute(0, 0, 0);
  assert none.coverage == NoInt;
  assert none.readiness == "NO_OPEN_NOTIFICATIONS";
}
