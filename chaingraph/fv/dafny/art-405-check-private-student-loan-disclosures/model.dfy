// Target: art-405-check-private-student-loan-disclosures
// (Dafny Dafny full run, 2026-12-11)
//
// Model of compute(pp) over exact values. Text is seq<char>; a JSON-null or
// non-string value is the OptStr.NoStr case; counters are int. NO float types.
//
// Scope notes:
//  * The kernel builds its element map last-wins; lookupLast mirrors that.
//  * The kernel's toUtcMidnight accepts any yyyy-mm-dd string and lets the JS
//    Date.UTC normalize out-of-range months/days and map 00-99 to 1900-1999;
//    parseIso mirrors that with proleptic Gregorian day arithmetic.
//  * The kernel trims the date string; trimWs models ASCII whitespace.
//  * The model returns rescission day counts; the driver renders them with the
//    kernel's own civilFromDays/isoFromDayCount.
//  * Element statuses that are not strings are modelled as absent; the public
//    fixtures all use string statuses.

datatype OptStr = NoStr | Str(s: seq<char>)

datatype OptInt = NoInt | IntVal(i: int)

datatype Resc4 = Resc4(
  final_disclosure_date: seq<char>,
  third_business_day: int,
  earliest_permitted_disbursement_date: int,
  note: seq<char>
)

datatype OptResc = NoResc | Resc(r: Resc4)

datatype Elem = Elem(element: seq<char>, status: OptStr)

datatype StageOut = StageOut(element_status: seq<seq<char>>, gaps: seq<seq<char>>)

datatype Out = Out(
  compliant: bool,
  completeness_grade: seq<char>,
  elements_checked: int,
  gap_count: int,
  application_stage: StageOut,
  approval_stage: StageOut,
  final_stage: StageOut,
  self_certification_present: bool,
  rescission: OptResc,
  federal_idr_out_of_scope: bool,
  federal_idr_note: seq<char>,
  disambiguation: seq<char>,
  table_version: seq<char>,
  table_source: seq<char>,
  regulatory_basis: seq<char>,
  has_application_flag: bool,
  has_approval_flag: bool,
  has_final_flag: bool,
  has_self_cert_flag: bool,
  has_unparseable_flag: bool
)

// ---------------------------------------------------------------- constants

function RequireApp(): seq<seq<char>>
{
  ["interest-rate-or-range", "fees-and-default-charges", "repayment-terms",
   "cosigner-rights-disclosure", "estimated-total-cost"]
}

function RequireAppr(): seq<seq<char>>
{
  ["confirmed-interest-rate", "confirmed-fees", "confirmed-repayment-terms",
   "right-to-accept-30-days-disclosure", "rate-lock-period-disclosure"]
}

function RequireFin(): seq<seq<char>>
{
  ["final-interest-rate", "final-fees", "final-repayment-schedule",
   "right-to-cancel-3-day-disclosure"]
}

const FED_IDR_NOTE: seq<char> := "Federal Income-Driven Repayment (IDR) plan calculations are explicitly OUT OF SCOPE for this v1 kernel -- IDR formulas and constants change on an administration/policy cycle, a distinct churn source from the stable 12 CFR 1026.46-48 element/timing requirements checked here. Flagged as a future rider trigger, not built."

const DISAMBIG: seq<char> := "check_private_student_loan_disclosures checks that declared 12 CFR 1026.46-48 disclosure ELEMENTS are present and well-formed across the application/approval/final stages, that a self-certification form is declared present, and computes the 3-business-day cancellation-window math -- it does not verify the truth of any disclosed rate or fee."

const TABLE_VERSION: seq<char> := "REGZ-1026-46-48-PRIVATE-STUDENT-LOAN-CHECKLIST-V1"

const TABLE_SOURCE: seq<char> := "12 CFR 1026.46-48 (Regulation Z private education loans); HEOA self-certification requirement (1026.48(e)); 3-business-day right-to-cancel (1026.48(d))."

const REG_BASIS: seq<char> := "12 CFR 1026.46-48 (Regulation Z private education loan disclosures); HEOA self-certification (1026.48(e)); 3-business-day right-to-cancel (1026.48(d))."

const RESC_NOTE: seq<char> := "Business-day count excludes Saturday/Sunday and any declared holiday_dates. Disbursement may not occur until the day AFTER the 3rd business day of the cancellation period (12 CFR 1026.48(d)(2))."

// ---------------------------------------------------------------- dates

function digitVal(c: char): int
{
  if '0' <= c <= '9' then c as int - 48 else 0
}

predicate allDigits(s: seq<char>)
{
  forall i :: 0 <= i < |s| ==> '0' <= s[i] <= '9'
}

function fourVal(s: seq<char>, o: int): int
  requires 0 <= o && o + 4 <= |s| && allDigits(s[o..o+4])
{
  digitVal(s[o]) * 1000 + digitVal(s[o + 1]) * 100 + digitVal(s[o + 2]) * 10 + digitVal(s[o + 3])
}

function twoVal(s: seq<char>, o: int): int
  requires 0 <= o && o + 2 <= |s| && allDigits(s[o..o+2])
{
  digitVal(s[o]) * 10 + digitVal(s[o + 1])
}

function isWs(c: char): bool
{
  c == ' ' || c == '\t' || c == '\r' || c == '\n'
}

function trimFront(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && isWs(s[0]) then trimFront(s[1..]) else s
}

function trimBack(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| > 0 && isWs(s[|s|-1]) then trimBack(s[0..|s|-1]) else s
}

function trimWs(s: seq<char>): seq<char>
{
  trimBack(trimFront(s))
}

// Howard Hinnant's civil-from-days algorithm, proleptic Gregorian.
function daysFromCivil(y: int, m: int, d: int): int
{
  var yy := if m <= 2 then y - 1 else y;
  var era := (if yy >= 0 then yy else yy - 399) / 400;
  var yoe := yy - era * 400;
  var mp := if m > 2 then m - 3 else m + 9;
  var doy := (153 * mp + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}

// Strict shape yyyy-mm-dd, then JS Date.UTC normalization: month 00/99 and
// day 00/99 roll over, and a two-digit year 00-99 means 1900-1999.
function parseIso(s: seq<char>): OptInt
{
  var t := trimWs(s);
  if |t| != 10 then NoInt
  else if t[4] != '-' || t[7] != '-' then NoInt
  else if !allDigits(t[0..4]) || !allDigits(t[5..7]) || !allDigits(t[8..10]) then NoInt
  else
    var y := fourVal(t, 0);
    var mo := twoVal(t, 5);
    var d := twoVal(t, 8);
    var yy := if y < 100 then y + 1900 else y;
    var tm := yy * 12 + (mo - 1);
    var ny := tm / 12;
    var nm := tm % 12 + 1;
    IntVal(daysFromCivil(ny, nm, 1) + (d - 1))
}

function parseOptStr(o: OptStr): OptInt
{
  match o
  case NoStr => NoInt
  case Str(s) => parseIso(s)
}

function optIsSome(o: OptInt): bool
{
  match o
  case NoInt => false
  case IntVal(_) => true
}

function optDay(o: OptInt): int
{
  match o
  case NoInt => 0
  case IntVal(i) => i
}

function optStrValue(o: OptStr): seq<char>
{
  match o
  case NoStr => ""
  case Str(s) => s
}

// 1970-01-01 was a Thursday; 0 = Sunday .. 6 = Saturday.
function dow(z: int): int
{
  ((z % 7) + 7 + 4) % 7
}

function isWeekend(z: int): bool
{
  var w := dow(z);
  w == 0 || w == 6
}

function inList(x: int, l: seq<int>): bool
  decreases |l|
{
  if |l| == 0 then false else if l[0] == x then true else inList(x, l[1..])
}

function isBusiness(z: int, hol: seq<int>): bool
{
  !isWeekend(z) && !inList(z, hol)
}

// Advance z until k business days have been counted, skipping weekends and
// declared holidays. fuel is a generous bound: the scan needs at most
// 2*|hol| + 10 days by a weekday-density argument, and 4*|hol| + 1000 is
// safely above that for every input.
function step(z: int, hol: seq<int>, k: int, fuel: int): int
  requires k >= 0 && fuel >= 0
  decreases fuel
{
  if k == 0 then z
  else if fuel == 0 then z
  else if isBusiness(z + 1, hol) then step(z + 1, hol, k - 1, fuel - 1)
  else step(z + 1, hol, k, fuel - 1)
}

function thirdDay(start: int, hol: seq<int>): int
{
  step(start, hol, 3, 4 * |hol| + 1000)
}

// ---------------------------------------------------------------- checklist

function statusOfRecord(e: Elem): seq<char>
{
  match e.status
  case NoStr => "absent"
  case Str(s) => if s == "" then "absent" else s
}

// Forward scan carrying the latest hit, so the last matching record wins
// like the kernel's elementMap assignment.
function scanLast(elems: seq<Elem>, el: seq<char>, acc: seq<char>): seq<char>
  decreases |elems|
{
  if |elems| == 0 then acc
  else scanLast(elems[1..], el, if elems[0].element == el then statusOfRecord(elems[0]) else acc)
}

function lookupLast(elems: seq<Elem>, el: seq<char>): seq<char>
{
  scanLast(elems, el, "absent")
}

function gapNames(elems: seq<Elem>, req: seq<seq<char>>): seq<seq<char>>
  decreases |req|
{
  if |req| == 0 then []
  else if lookupLast(elems, req[0]) == "complete" then gapNames(elems, req[1..])
  else [req[0]] + gapNames(elems, req[1..])
}

function statusList(elems: seq<Elem>, req: seq<seq<char>>): seq<seq<char>>
  decreases |req|
{
  if |req| == 0 then []
  else [lookupLast(elems, req[0])] + statusList(elems, req[1..])
}

function stageOut(elems: seq<Elem>, req: seq<seq<char>>): StageOut
{
  StageOut(statusList(elems, req), gapNames(elems, req))
}

function gapCount(app: StageOut, appr: StageOut, fin: StageOut): int
{
  |app.gaps| + |appr.gaps| + |fin.gaps|
}

function gradeOf(g: int): seq<char>
{
  if g == 0 then "A"
  else if g <= 1 then "B"
  else if g <= 3 then "C"
  else if g <= 6 then "D"
  else "F"
}

function holDays(holidays: seq<OptStr>): seq<int>
  decreases |holidays|
{
  if |holidays| == 0 then []
  else
    var rest := holDays(holidays[1..]);
    match holidays[0]
    case NoStr => rest
    case Str(s) =>
      match parseIso(s)
      case NoInt => rest
      case IntVal(d) => [d] + rest
}

// ---------------------------------------------------------------- TwinCompute

method TwinCompute(
  app: StageOut,
  appr: StageOut,
  fin: StageOut,
  self_cert: bool,
  final_date_valid: bool,
  final_date: seq<char>,
  start: int,
  hol: seq<int>
) returns (o: Out)
  // SPEC S1
  ensures o.compliant == (gapCount(app, appr, fin) == 0 && self_cert)
  // SPEC S2
  ensures o.completeness_grade == gradeOf(gapCount(app, appr, fin))
  // SPEC S3
  ensures o.gap_count == gapCount(app, appr, fin)
  // SPEC S4
  ensures o.elements_checked == 14
  // SPEC S5
  ensures o.application_stage == app
  // SPEC S6
  ensures o.approval_stage == appr
  // SPEC S7
  ensures o.final_stage == fin
  // SPEC S8
  ensures o.self_certification_present == self_cert
  // SPEC S9
  ensures final_date_valid == (o.rescission != NoResc)
  // SPEC S10
  ensures final_date_valid ==> o.rescission == Resc(Resc4(final_date, thirdDay(start, hol), thirdDay(start, hol) + 1, RESC_NOTE))
  // SPEC S11
  ensures !final_date_valid == o.has_unparseable_flag
  // SPEC S12
  ensures o.has_application_flag == (|app.gaps| > 0)
  // SPEC S13
  ensures o.has_approval_flag == (|appr.gaps| > 0)
  // SPEC S14
  ensures o.has_final_flag == (|fin.gaps| > 0)
  // SPEC S15
  ensures o.has_self_cert_flag == !self_cert
  // SPEC S16
  ensures o.federal_idr_out_of_scope == true
  // SPEC S17
  ensures o.federal_idr_note == FED_IDR_NOTE
  // SPEC S18
  ensures o.disambiguation == DISAMBIG
  // SPEC S19
  ensures o.table_version == TABLE_VERSION
  // SPEC S20
  ensures o.table_source == TABLE_SOURCE
  // SPEC S21
  ensures o.regulatory_basis == REG_BASIS
{
  var g := gapCount(app, appr, fin);
  var third := thirdDay(start, hol);
  var resc: OptResc := if final_date_valid then
      Resc(Resc4(final_date, third, third + 1, RESC_NOTE))
    else NoResc;
  o := Out(
    g == 0 && self_cert,
    gradeOf(g),
    14,
    g,
    app, appr, fin,
    self_cert,
    resc,
    true,
    FED_IDR_NOTE,
    DISAMBIG,
    TABLE_VERSION,
    TABLE_SOURCE,
    REG_BASIS,
    |app.gaps| > 0,
    |appr.gaps| > 0,
    |fin.gaps| > 0,
    !self_cert,
    !final_date_valid
  );
}

// ---------------------------------------------------------------- TwinComputeFull

method TwinComputeFull(
  app_elems: seq<Elem>,
  appr_elems: seq<Elem>,
  fin_elems: seq<Elem>,
  self_cert: bool,
  final_date: OptStr,
  holidays: seq<OptStr>
) returns (o: Out)
  ensures o.compliant == ((|stageOut(app_elems, RequireApp()).gaps| + |stageOut(appr_elems, RequireAppr()).gaps| + |stageOut(fin_elems, RequireFin()).gaps|) == 0 && self_cert)
  ensures o.gap_count == (|stageOut(app_elems, RequireApp()).gaps| + |stageOut(appr_elems, RequireAppr()).gaps| + |stageOut(fin_elems, RequireFin()).gaps|)
  ensures o.completeness_grade == gradeOf(|stageOut(app_elems, RequireApp()).gaps| + |stageOut(appr_elems, RequireAppr()).gaps| + |stageOut(fin_elems, RequireFin()).gaps|)
  ensures o.elements_checked == 14
  ensures o.application_stage == stageOut(app_elems, RequireApp())
  ensures o.approval_stage == stageOut(appr_elems, RequireAppr())
  ensures o.final_stage == stageOut(fin_elems, RequireFin())
  ensures o.self_certification_present == self_cert
  ensures optIsSome(parseOptStr(final_date)) == (o.rescission != NoResc)
  ensures optIsSome(parseOptStr(final_date)) ==> o.rescission == Resc(Resc4(optStrValue(final_date), thirdDay(optDay(parseOptStr(final_date)), holDays(holidays)), thirdDay(optDay(parseOptStr(final_date)), holDays(holidays)) + 1, RESC_NOTE))
  ensures o.has_unparseable_flag == !optIsSome(parseOptStr(final_date))
  ensures o.has_application_flag == (|stageOut(app_elems, RequireApp()).gaps| > 0)
  ensures o.has_approval_flag == (|stageOut(appr_elems, RequireAppr()).gaps| > 0)
  ensures o.has_final_flag == (|stageOut(fin_elems, RequireFin()).gaps| > 0)
  ensures o.has_self_cert_flag == !self_cert
  ensures o.federal_idr_out_of_scope == true
  ensures o.federal_idr_note == FED_IDR_NOTE
  ensures o.disambiguation == DISAMBIG
  ensures o.table_version == TABLE_VERSION
  ensures o.table_source == TABLE_SOURCE
  ensures o.regulatory_basis == REG_BASIS
{
  var app := stageOut(app_elems, RequireApp());
  var appr := stageOut(appr_elems, RequireAppr());
  var fin := stageOut(fin_elems, RequireFin());
  var fd := parseOptStr(final_date);
  var start := optDay(fd);
  var holDays_ := holDays(holidays);
  o := TwinCompute(app, appr, fin, self_cert, optIsSome(fd), optStrValue(final_date), start, holDays_);
}

// ---------------------------------------------------------------- witness

// Witness: at most six assertions, each on a short literal. TwinCompute takes
// the decision values, so the stages are built directly; the raw-input path is
// exercised by the twin driver and by TwinComputeFull's own ensures.
method AssertSpec405()
{
  var app := StageOut(["complete", "complete", "complete", "complete", "complete"], []);
  var appr := StageOut(["complete", "complete", "complete", "complete", "complete"], []);
  var fin := StageOut(["complete", "complete", "complete", "complete"], []);
  var o := TwinCompute(app, appr, fin, true, true, "2026-07-20", 20654, []);
  assert o.gap_count == 0;
  assert o.completeness_grade == "A";
  assert o.compliant;
  assert o.rescission != NoResc;
  assert step(20657, [], 3, 1000) == 20662;
  assert step(20654, [20655], 3, 1000) == 20658;
}

// ---------------------------------------------------------------- raw entries (part 582)

// A single raw checklist entry as it arrives from JSON. isObject records the
// driver's typeof observation: true exactly for a non-null JSON object.
// elementIsString and elementText record whether entry.element is a string and,
// if so, its text. status is the OptStr tag and text of entry.status. The
// drop-or-keep decision is made here, not in JavaScript.
datatype RawElem = RawElem(
  isObject: bool,
  elementIsString: bool,
  elementText: seq<char>,
  status: OptStr
)

// The kernel keeps an entry only under `entry && entry.element`. A non-null
// object with a non-empty string element is the only represented entry that can
// be kept. A non-object entry has no element property, and a non-string element
// (number, boolean, array, object) cannot equal any required name, so dropping
// either is observationally identical to the kernel's string-keyed map.
function rawKeeps(e: RawElem): bool
{
  e.isObject && e.elementIsString && |e.elementText| > 0
}

// A kept raw entry becomes the Elem shape consumed by lookupLast.
function rawElemOf(e: RawElem): Elem
{
  Elem(e.elementText, e.status)
}

// Apply the kernel's entry filter in list order. lookupLast still gives the
// last-wins assignment performed by elementMap in the kernel.
function filterRawElems(raws: seq<RawElem>): seq<Elem>
  decreases |raws|
{
  if |raws| == 0 then []
  else if rawKeeps(raws[0]) then [rawElemOf(raws[0])] + filterRawElems(raws[1..])
  else filterRawElems(raws[1..])
}

// ---------------------------------------------------------------- lemmas (part 582)

lemma RawKeepsFields(e: RawElem)
  requires rawKeeps(e)
  ensures e.isObject && e.elementIsString && |e.elementText| > 0
{
}

lemma RawElemOfKeepsText(e: RawElem)
  ensures rawElemOf(e).element == e.elementText
  ensures rawElemOf(e).status == e.status
{
}

lemma FilterRawEmpty()
  ensures filterRawElems([]) == []
{
}

lemma FilterRawKeptCons(raws: seq<RawElem>)
  requires |raws| > 0 && rawKeeps(raws[0])
  ensures filterRawElems(raws) == [rawElemOf(raws[0])] + filterRawElems(raws[1..])
{
}

lemma FilterRawDroppedCons(raws: seq<RawElem>)
  requires |raws| > 0 && !rawKeeps(raws[0])
  ensures filterRawElems(raws) == filterRawElems(raws[1..])
{
}

// ---------------------------------------------------------------- TwinComputeRaw (part 582)

method TwinComputeRaw(
  app_raw: seq<RawElem>,
  appr_raw: seq<RawElem>,
  fin_raw: seq<RawElem>,
  self_cert: bool,
  final_date: OptStr,
  holidays: seq<OptStr>
) returns (o: Out)
  // SPEC R1
  ensures o.application_stage == stageOut(filterRawElems(app_raw), RequireApp())
  // SPEC R2
  ensures o.approval_stage == stageOut(filterRawElems(appr_raw), RequireAppr())
  // SPEC R3
  ensures o.final_stage == stageOut(filterRawElems(fin_raw), RequireFin())
  // SPEC R4
  ensures o.gap_count == (|stageOut(filterRawElems(app_raw), RequireApp()).gaps| + |stageOut(filterRawElems(appr_raw), RequireAppr()).gaps| + |stageOut(filterRawElems(fin_raw), RequireFin()).gaps|)
  // SPEC R5
  ensures o.compliant == ((|stageOut(filterRawElems(app_raw), RequireApp()).gaps| + |stageOut(filterRawElems(appr_raw), RequireAppr()).gaps| + |stageOut(filterRawElems(fin_raw), RequireFin()).gaps|) == 0 && self_cert)
  // SPEC R6
  ensures o.completeness_grade == gradeOf(|stageOut(filterRawElems(app_raw), RequireApp()).gaps| + |stageOut(filterRawElems(appr_raw), RequireAppr()).gaps| + |stageOut(filterRawElems(fin_raw), RequireFin()).gaps|)
  // SPEC R7
  ensures o.elements_checked == 14
  // SPEC R8
  ensures optIsSome(parseOptStr(final_date)) == (o.rescission != NoResc)
  // SPEC R9
  ensures optIsSome(parseOptStr(final_date)) ==> o.rescission == Resc(Resc4(optStrValue(final_date), thirdDay(optDay(parseOptStr(final_date)), holDays(holidays)), thirdDay(optDay(parseOptStr(final_date)), holDays(holidays)) + 1, RESC_NOTE))
  // SPEC R10
  ensures o.has_unparseable_flag == !optIsSome(parseOptStr(final_date))
  // SPEC R11
  ensures o.has_application_flag == (|stageOut(filterRawElems(app_raw), RequireApp()).gaps| > 0)
  // SPEC R12
  ensures o.has_approval_flag == (|stageOut(filterRawElems(appr_raw), RequireAppr()).gaps| > 0)
  // SPEC R13
  ensures o.has_final_flag == (|stageOut(filterRawElems(fin_raw), RequireFin()).gaps| > 0)
  // SPEC R14
  ensures o.has_self_cert_flag == !self_cert
  // SPEC R15
  ensures o.federal_idr_out_of_scope == true
  // SPEC R16
  ensures o.federal_idr_note == FED_IDR_NOTE
  // SPEC R17
  ensures o.disambiguation == DISAMBIG
  // SPEC R18
  ensures o.table_version == TABLE_VERSION
  // SPEC R19
  ensures o.table_source == TABLE_SOURCE
  // SPEC R20
  ensures o.regulatory_basis == REG_BASIS
{
  o := TwinComputeFull(filterRawElems(app_raw), filterRawElems(appr_raw), filterRawElems(fin_raw), self_cert, final_date, holidays);
}

// Witness for the raw layer. No string-literal assertion is used here.
method AssertSpec405Raw()
{
  var yes := RawElem(true, true, "interest-rate-or-range", Str("complete"));
  var noObj := RawElem(false, true, "interest-rate-or-range", Str("complete"));
  var noStr := RawElem(true, false, "interest-rate-or-range", Str("complete"));
  var objEmpty := RawElem(true, true, "", Str("complete"));
  assert rawKeeps(yes);
  assert !rawKeeps(noObj);
  assert !rawKeeps(noStr);
  assert !rawKeeps(objEmpty);
  RawKeepsFields(yes);
  RawElemOfKeepsText(yes);
  FilterRawEmpty();
  FilterRawKeptCons([yes]);
  FilterRawDroppedCons([noObj]);
  var app := [noObj, noStr, objEmpty, yes];
  FilterRawDroppedCons([noObj, noStr, objEmpty, yes]);
  FilterRawDroppedCons([noStr, objEmpty, yes]);
  FilterRawDroppedCons([objEmpty, yes]);
  FilterRawKeptCons([yes]);
  assert |filterRawElems([noObj, noStr, objEmpty, yes])| == 1;
  var o := TwinComputeRaw(app, [], [], true, Str("2026-07-20"), []);
  assert o.elements_checked == 14;
}

