// Model of the CNSA 2.0 deadline ladder calculator: for each inventory row it
// validates the reference and deployment dates, picks the binding deadline key,
// resolves the deadline string (caller-supplied or default), counts days to the
// deadline, checks FIPS 140-2 historical-list exposure, and lists row flags;
// the summary counts rows by flag. Date strings are parsed exactly like the
// UTC day-count path (four-digit year, two-digit month and day, JavaScript
// trim set, years 0-99 mapped to 1900-1999, month and day rollover), in exact
// integers. The policy_deadlines_used echo of the merged configuration object
// is not modelled here; compliance_flags lives outside output_payload.

datatype OptStr = NoStr | SomeStr(s: string)

datatype OptInt = NoInt | SomeInt(n: int)

datatype RowIn = RowIn(
  idIsStr: bool,
  idText: string,
  clsFalsy: bool,
  clsText: string,
  assetFalsy: bool,
  assetText: string,
  depIsStr: bool,
  depText: string,
  fips: bool
)

datatype RowOut = RowOut(
  row_id: string,
  system_class: string,
  asset_type: string,
  deployment_date: OptStr,
  applicable_deadline: OptStr,
  earliest_binding_constraint: OptStr,
  days_remaining: OptInt,
  fips_140_2_certified: bool,
  fips_140_2_historical_exposure: bool,
  flags: seq<string>
)

datatype Summary = Summary(
  row_count: int,
  past_due_count: int,
  imminent_count: int,
  fips_exposure_count: int,
  invalid_row_count: int
)

datatype Out = Out(
  reference_date: string,
  rows: seq<RowOut>,
  summary: Summary,
  note: string
)

function IsJsSpace(c: char): bool
{
  var x := c as int;
  (9 <= x && x <= 13) || x == 32 || x == 160 || x == 0x1680 || (0x2000 <= x && x <= 0x200A) || x == 0x2028 || x == 0x2029 || x == 0x202F || x == 0x205F || x == 0x3000 || x == 0xFEFF
}

function TrimLeft(s: string): string
  decreases |s|
{
  if |s| > 0 && IsJsSpace(s[0]) then TrimLeft(s[1..]) else s
}

function TrimRight(s: string): string
  decreases |s|
{
  if |s| > 0 && IsJsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}

function Trim(s: string): string
{
  TrimRight(TrimLeft(s))
}

function IsDigit(c: char): bool
{
  '0' <= c && c <= '9'
}

function DigitVal(c: char): int
{
  (c as int) - 48
}

function ValidDate(s: string): bool
{
  var t := Trim(s);
  if |t| != 10 then false
  else IsDigit(t[0]) && IsDigit(t[1]) && IsDigit(t[2]) && IsDigit(t[3]) && t[4] == '-' && IsDigit(t[5]) && IsDigit(t[6]) && t[7] == '-' && IsDigit(t[8]) && IsDigit(t[9])
}

function IntToStr(n: int): string
  decreases if n >= 0 then n else 0
{
  if n < 0 then ""
  else if n < 10 then [('0' as int + n) as char]
  else IntToStr(n / 10) + [('0' as int + (n % 10)) as char]
}

function DaysBeforeYear(y: int): int
{
  365 * (y - 1) + (y - 1) / 4 - (y - 1) / 100 + (y - 1) / 400
}

function IsLeap(y: int): bool
{
  (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
}

function MonthDays(y: int, m: int): int
{
  if m == 2 then (if IsLeap(y) then 29 else 28) else if m == 4 || m == 6 || m == 9 || m == 11 then 30 else 31
}

function DayOfYear(y: int, m: int): int
  decreases if m > 0 then m else 0
{
  if m <= 1 then 0 else MonthDays(y, m - 1) + DayOfYear(y, m - 1)
}

function DaysFromCivil(y: int, m: int, d: int): int
{
  DaysBeforeYear(y) - DaysBeforeYear(1970) + DayOfYear(y, m) + (d - 1)
}

// Days since 1970-01-01 of the UTC midnight for a valid YYYY-MM-DD string.
function DayNum(s: string): int
{
  var t := Trim(s);
  if |t| != 10 then 0
  else
    var y0 := DigitVal(t[0]) * 1000 + DigitVal(t[1]) * 100 + DigitVal(t[2]) * 10 + DigitVal(t[3]);
    var y1 := if y0 < 100 then y0 + 1900 else y0;
    var mo := DigitVal(t[5]) * 10 + DigitVal(t[6]) - 1;
    var d := DigitVal(t[8]) * 10 + DigitVal(t[9]);
    var y2 := if mo >= 0 then y1 + mo / 12 else y1 - 1;
    var m2 := if mo >= 0 then mo % 12 else 11;
    DaysFromCivil(y2, m2 + 1, 1) + (d - 1)
}

function RefOf(refIsStr: bool, refText: string): string
{
  if refIsStr then refText else ""
}

function DepOf(r: RowIn): string
{
  if r.depIsStr then r.depText else ""
}

function ClsOf(r: RowIn): string
{
  Trim(if r.clsFalsy then "" else r.clsText)
}

function AssetOf(r: RowIn): string
{
  Trim(if r.assetFalsy then "" else r.assetText)
}

function InvalidOf(r: RowIn, refIsStr: bool, refText: string): bool
{
  !ValidDate(RefOf(refIsStr, refText)) || (DepOf(r) != "" && !ValidDate(DepOf(r)))
}

function IsNewOf(r: RowIn, refIsStr: bool, refText: string): bool
{
  DepOf(r) != "" && ValidDate(DepOf(r)) && ValidDate(RefOf(refIsStr, refText)) && DayNum(DepOf(r)) >= DayNum(RefOf(refIsStr, refText))
}

function KeyOf(r: RowIn, refIsStr: bool, refText: string): OptStr
{
  if InvalidOf(r, refIsStr, refText) then NoStr
  else if AssetOf(r) == "firmware" then SomeStr("new_deployment_signing_deadline")
  else if ClsOf(r) == "nss" && IsNewOf(r, refIsStr, refText) then SomeStr("new_deployment_signing_deadline")
  else if AssetOf(r) == "key-establishment" then SomeStr("key_establishment_deadline")
  else SomeStr("signature_deadline")
}

function EffNew(dl: OptStr): string
{
  match dl case SomeStr(s) => s case NoStr => "2027-01-01"
}

function EffKey(dl: OptStr): string
{
  match dl case SomeStr(s) => s case NoStr => "2030-12-31"
}

function EffSig(dl: OptStr): string
{
  match dl case SomeStr(s) => s case NoStr => "2031-12-31"
}

function EffFips(dl: OptStr): string
{
  match dl case SomeStr(s) => s case NoStr => "2026-09-21"
}

function DeadlineOf(key: OptStr, dlNew: OptStr, dlKey: OptStr, dlSig: OptStr): OptStr
{
  match key
  case NoStr => NoStr
  case SomeStr(k) =>
    if k == "new_deployment_signing_deadline" then SomeStr(EffNew(dlNew))
    else if k == "key_establishment_deadline" then SomeStr(EffKey(dlKey))
    else SomeStr(EffSig(dlSig))
}

function DaysOf(r: RowIn, refIsStr: bool, refText: string, dlNew: OptStr, dlKey: OptStr, dlSig: OptStr): OptInt
{
  var inv := InvalidOf(r, refIsStr, refText);
  var dl := DeadlineOf(KeyOf(r, refIsStr, refText), dlNew, dlKey, dlSig);
  match dl
  case NoStr => NoInt
  case SomeStr(d) =>
    if inv || d == "" then NoInt
    else if ValidDate(d) then SomeInt(DayNum(d) - DayNum(RefOf(refIsStr, refText)))
    else NoInt
}

function FipsDaysOf(r: RowIn, refIsStr: bool, refText: string, dlFips: OptStr): OptInt
{
  var fd := EffFips(dlFips);
  if InvalidOf(r, refIsStr, refText) then NoInt
  else if ValidDate(fd) then SomeInt(DayNum(fd) - DayNum(RefOf(refIsStr, refText)))
  else NoInt
}

function FipsExpoOf(r: RowIn, refIsStr: bool, refText: string, dlFips: OptStr): bool
{
  r.fips && (match FipsDaysOf(r, refIsStr, refText, dlFips) case SomeInt(n) => n <= 0 case NoInt => false)
}

function FlagsOf(r: RowIn, refIsStr: bool, refText: string, dlNew: OptStr, dlKey: OptStr, dlSig: OptStr, dlFips: OptStr): seq<string>
{
  var days := DaysOf(r, refIsStr, refText, dlNew, dlKey, dlSig);
  (if InvalidOf(r, refIsStr, refText) then ["INVALID_DATE"] else [])
    + (if (match days case SomeInt(n) => n < 0 case NoInt => false) then ["DEADLINE_PAST_DUE"] else if (match days case SomeInt(n) => n <= 180 case NoInt => false) then ["DEADLINE_IMMINENT"] else [])
    + (if FipsExpoOf(r, refIsStr, refText, dlFips) then ["FIPS_140_2_HISTORICAL_EXPOSURE"] else [])
}

function RowAt(r: RowIn, idx: int, refIsStr: bool, refText: string, dlNew: OptStr, dlKey: OptStr, dlSig: OptStr, dlFips: OptStr): RowOut
{
  var dep := DepOf(r);
  var key := KeyOf(r, refIsStr, refText);
  RowOut(
    (if r.idIsStr && r.idText != "" then r.idText else "ROW-" + IntToStr(idx + 1)),
    ClsOf(r),
    AssetOf(r),
    (if dep != "" then SomeStr(dep) else NoStr),
    DeadlineOf(key, dlNew, dlKey, dlSig),
    key,
    DaysOf(r, refIsStr, refText, dlNew, dlKey, dlSig),
    r.fips,
    FipsExpoOf(r, refIsStr, refText, dlFips),
    FlagsOf(r, refIsStr, refText, dlNew, dlKey, dlSig, dlFips)
  )
}

function RowsOf(rows: seq<RowIn>, refIsStr: bool, refText: string, dlNew: OptStr, dlKey: OptStr, dlSig: OptStr, dlFips: OptStr): seq<RowOut>
{
  seq(|rows|, i requires 0 <= i < |rows| => RowAt(rows[i], i, refIsStr, refText, dlNew, dlKey, dlSig, dlFips))
}

function CountFlag(rs: seq<RowOut>, f: string): int
{
  |set j | 0 <= j < |rs| && f in rs[j].flags :: j|
}

function CountFips(rs: seq<RowOut>): int
{
  |set j | 0 <= j < |rs| && rs[j].fips_140_2_historical_exposure :: j|
}

function SummaryOf(rs: seq<RowOut>): Summary
{
  Summary(|rs|, CountFlag(rs, "DEADLINE_PAST_DUE"), CountFlag(rs, "DEADLINE_IMMINENT"), CountFips(rs), CountFlag(rs, "INVALID_DATE"))
}

method TwinCompute(refIsStr: bool, refText: string, dlNew: OptStr, dlKey: OptStr, dlSig: OptStr, dlFips: OptStr, rows: seq<RowIn>) returns (o: Out)
  ensures o.reference_date == RefOf(refIsStr, refText)
  ensures |o.rows| == |rows|
  ensures forall i :: 0 <= i < |rows| ==> o.rows[i].row_id == (if rows[i].idIsStr && rows[i].idText != "" then rows[i].idText else "ROW-" + IntToStr(i + 1))
  ensures forall i :: 0 <= i < |rows| ==> o.rows[i].system_class == Trim(if rows[i].clsFalsy then "" else rows[i].clsText)
  ensures forall i :: 0 <= i < |rows| ==> o.rows[i].asset_type == Trim(if rows[i].assetFalsy then "" else rows[i].assetText)
  ensures forall i :: 0 <= i < |rows| ==> o.rows[i].deployment_date == (if rows[i].depIsStr && rows[i].depText != "" then SomeStr(rows[i].depText) else NoStr)
  ensures forall i :: 0 <= i < |rows| ==> o.rows[i].earliest_binding_constraint == (if !ValidDate(RefOf(refIsStr, refText)) || (DepOf(rows[i]) != "" && !ValidDate(DepOf(rows[i]))) then NoStr else if AssetOf(rows[i]) == "firmware" then SomeStr("new_deployment_signing_deadline") else if ClsOf(rows[i]) == "nss" && DepOf(rows[i]) != "" && ValidDate(DepOf(rows[i])) && ValidDate(RefOf(refIsStr, refText)) && DayNum(DepOf(rows[i])) >= DayNum(RefOf(refIsStr, refText)) then SomeStr("new_deployment_signing_deadline") else if AssetOf(rows[i]) == "key-establishment" then SomeStr("key_establishment_deadline") else SomeStr("signature_deadline"))
  ensures forall i :: 0 <= i < |rows| ==> o.rows[i].applicable_deadline == (if o.rows[i].earliest_binding_constraint == NoStr then NoStr else if o.rows[i].earliest_binding_constraint == SomeStr("new_deployment_signing_deadline") then SomeStr(match dlNew case SomeStr(s) => s case NoStr => "2027-01-01") else if o.rows[i].earliest_binding_constraint == SomeStr("key_establishment_deadline") then SomeStr(match dlKey case SomeStr(s) => s case NoStr => "2030-12-31") else SomeStr(match dlSig case SomeStr(s) => s case NoStr => "2031-12-31"))
  ensures forall i :: 0 <= i < |rows| ==> o.rows[i].days_remaining == (match o.rows[i].applicable_deadline case NoStr => NoInt case SomeStr(d) => if d == "" || !ValidDate(d) then NoInt else SomeInt(DayNum(d) - DayNum(RefOf(refIsStr, refText))))
  ensures forall i :: 0 <= i < |rows| ==> o.rows[i].fips_140_2_certified == rows[i].fips
  ensures forall i :: 0 <= i < |rows| ==> o.rows[i].fips_140_2_historical_exposure == (o.rows[i].fips_140_2_certified && o.rows[i].earliest_binding_constraint != NoStr && ValidDate(match dlFips case SomeStr(s) => s case NoStr => "2026-09-21") && DayNum(match dlFips case SomeStr(s) => s case NoStr => "2026-09-21") - DayNum(RefOf(refIsStr, refText)) <= 0)
  ensures forall i :: 0 <= i < |rows| ==> o.rows[i].flags == (if o.rows[i].earliest_binding_constraint == NoStr then ["INVALID_DATE"] else []) + (if (match o.rows[i].days_remaining case SomeInt(n) => n < 0 case NoInt => false) then ["DEADLINE_PAST_DUE"] else if (match o.rows[i].days_remaining case SomeInt(n) => n <= 180 case NoInt => false) then ["DEADLINE_IMMINENT"] else []) + (if o.rows[i].fips_140_2_historical_exposure then ["FIPS_140_2_HISTORICAL_EXPOSURE"] else [])
  ensures o.summary.row_count == |o.rows|
  ensures o.summary.past_due_count == |set j | 0 <= j < |o.rows| && "DEADLINE_PAST_DUE" in o.rows[j].flags :: j|
  ensures o.summary.imminent_count == |set j | 0 <= j < |o.rows| && "DEADLINE_IMMINENT" in o.rows[j].flags :: j|
  ensures o.summary.fips_exposure_count == |set j | 0 <= j < |o.rows| && o.rows[j].fips_140_2_historical_exposure :: j|
  ensures o.summary.invalid_row_count == |set j | 0 <= j < |o.rows| && "INVALID_DATE" in o.rows[j].flags :: j|
  ensures o.note == "DECISION-SUPPORT DRAFT, findings asserted. Not legal advice, not a compliance determination, not an audit. Computes what the declared deadlines imply for the supplied inventory only."
{
  var rs := RowsOf(rows, refIsStr, refText, dlNew, dlKey, dlSig, dlFips);
  o := Out(RefOf(refIsStr, refText), rs, SummaryOf(rs), "DECISION-SUPPORT DRAFT, findings asserted. Not legal advice, not a compliance determination, not an audit. Computes what the declared deadlines imply for the supplied inventory only.");
}

method TwinComputeFull(refIsStr: bool, refText: string, dlNew: OptStr, dlKey: OptStr, dlSig: OptStr, dlFips: OptStr, rows: seq<RowIn>) returns (o: Out)
{
  o := TwinCompute(refIsStr, refText, dlNew, dlKey, dlSig, dlFips, rows);
}

method AssertSpec(refIsStr: bool, refText: string, dlNew: OptStr, dlKey: OptStr, dlSig: OptStr, dlFips: OptStr, rows: seq<RowIn>)
{
  hide *;
  var o := TwinCompute(refIsStr, refText, dlNew, dlKey, dlSig, dlFips, rows);
  assert o.reference_date == RefOf(refIsStr, refText);
  assert |o.rows| == |rows|;
  assert forall i :: 0 <= i < |rows| ==> o.rows[i].row_id == (if rows[i].idIsStr && rows[i].idText != "" then rows[i].idText else "ROW-" + IntToStr(i + 1));
  assert forall i :: 0 <= i < |rows| ==> o.rows[i].system_class == Trim(if rows[i].clsFalsy then "" else rows[i].clsText);
  assert forall i :: 0 <= i < |rows| ==> o.rows[i].asset_type == Trim(if rows[i].assetFalsy then "" else rows[i].assetText);
  assert forall i :: 0 <= i < |rows| ==> o.rows[i].deployment_date == (if rows[i].depIsStr && rows[i].depText != "" then SomeStr(rows[i].depText) else NoStr);
  assert forall i :: 0 <= i < |rows| ==> o.rows[i].earliest_binding_constraint == (if !ValidDate(RefOf(refIsStr, refText)) || (DepOf(rows[i]) != "" && !ValidDate(DepOf(rows[i]))) then NoStr else if AssetOf(rows[i]) == "firmware" then SomeStr("new_deployment_signing_deadline") else if ClsOf(rows[i]) == "nss" && DepOf(rows[i]) != "" && ValidDate(DepOf(rows[i])) && ValidDate(RefOf(refIsStr, refText)) && DayNum(DepOf(rows[i])) >= DayNum(RefOf(refIsStr, refText)) then SomeStr("new_deployment_signing_deadline") else if AssetOf(rows[i]) == "key-establishment" then SomeStr("key_establishment_deadline") else SomeStr("signature_deadline"));
  assert forall i :: 0 <= i < |rows| ==> o.rows[i].applicable_deadline == (if o.rows[i].earliest_binding_constraint == NoStr then NoStr else if o.rows[i].earliest_binding_constraint == SomeStr("new_deployment_signing_deadline") then SomeStr(match dlNew case SomeStr(s) => s case NoStr => "2027-01-01") else if o.rows[i].earliest_binding_constraint == SomeStr("key_establishment_deadline") then SomeStr(match dlKey case SomeStr(s) => s case NoStr => "2030-12-31") else SomeStr(match dlSig case SomeStr(s) => s case NoStr => "2031-12-31"));
  assert forall i :: 0 <= i < |rows| ==> o.rows[i].days_remaining == (match o.rows[i].applicable_deadline case NoStr => NoInt case SomeStr(d) => if d == "" || !ValidDate(d) then NoInt else SomeInt(DayNum(d) - DayNum(RefOf(refIsStr, refText))));
  assert forall i :: 0 <= i < |rows| ==> o.rows[i].fips_140_2_certified == rows[i].fips;
  assert forall i :: 0 <= i < |rows| ==> o.rows[i].fips_140_2_historical_exposure == (o.rows[i].fips_140_2_certified && o.rows[i].earliest_binding_constraint != NoStr && ValidDate(match dlFips case SomeStr(s) => s case NoStr => "2026-09-21") && DayNum(match dlFips case SomeStr(s) => s case NoStr => "2026-09-21") - DayNum(RefOf(refIsStr, refText)) <= 0);
  assert forall i :: 0 <= i < |rows| ==> o.rows[i].flags == (if o.rows[i].earliest_binding_constraint == NoStr then ["INVALID_DATE"] else []) + (if (match o.rows[i].days_remaining case SomeInt(n) => n < 0 case NoInt => false) then ["DEADLINE_PAST_DUE"] else if (match o.rows[i].days_remaining case SomeInt(n) => n <= 180 case NoInt => false) then ["DEADLINE_IMMINENT"] else []) + (if o.rows[i].fips_140_2_historical_exposure then ["FIPS_140_2_HISTORICAL_EXPOSURE"] else []);
  assert o.summary.row_count == |o.rows|;
  assert o.summary.past_due_count == |set j | 0 <= j < |o.rows| && "DEADLINE_PAST_DUE" in o.rows[j].flags :: j|;
  assert o.summary.imminent_count == |set j | 0 <= j < |o.rows| && "DEADLINE_IMMINENT" in o.rows[j].flags :: j|;
  assert o.summary.fips_exposure_count == |set j | 0 <= j < |o.rows| && o.rows[j].fips_140_2_historical_exposure :: j|;
  assert o.summary.invalid_row_count == |set j | 0 <= j < |o.rows| && "INVALID_DATE" in o.rows[j].flags :: j|;
  assert o.note == "DECISION-SUPPORT DRAFT, findings asserted. Not legal advice, not a compliance determination, not an audit. Computes what the declared deadlines imply for the supplied inventory only.";
}

lemma WitnessKeyEstablishmentBoundary()
  ensures DayNum("2030-12-31") - DayNum("2030-12-30") == 1
  ensures DayNum("2030-12-31") - DayNum("2030-12-31") == 0
  ensures DayNum("2030-12-31") - DayNum("2031-01-01") == -1
  ensures ValidDate("2030-12-31") && !ValidDate("not-a-date")
{
}

lemma WitnessFirmwareRow()
  ensures DayNum("2027-01-01") - DayNum("2026-10-01") == 92
  ensures DayNum("2030-12-31") - DayNum("2026-10-01") == 1552
  ensures DayNum("2026-09-21") - DayNum("2026-10-01") <= 0
{
}

lemma WitnessRolloverAndTrim()
  ensures DayNum(" 2027-01-01 ") == DayNum("2027-01-01")
  ensures DayNum("2026-02-30") == DayNum("2026-03-02")
  ensures DayNum("0099-12-31") == DayNum("1999-12-31")
  ensures DayNum("2026-13-01") == DayNum("2027-01-01")
  ensures IntToStr(12) == "12" && IntToStr(4) == "4"
{
}
