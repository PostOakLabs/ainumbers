// HMDA Rate Spread (12 CFR 1003.4(a)(12)(i)) exact-arithmetic model.

const FLAG_REASON: seq<char> := "reportability cannot be decided without it (12 CFR 1003.3(c) / 1003.4(a)(12))"
const SCOPE_ASSUMPTION: seq<char> := "Assumes a covered loan per 12 CFR 1003.3(c); the partial-exemption Exempt value is not modelled."
const ACTION_ASSUMPTION: seq<char> := "action_taken not supplied: assumes an originated loan (HMDA action taken code 1)."
const APOR_NOTE: seq<char> := "APOR must be sourced from FFIEC weekly table at ffiec.gov/ratespread for the date the rate is set and the comparable transaction term."
const REG_BASIS: seq<char> := "12 CFR §1003.4(a)(12)(i); HMDA 12 USC §2801; FFIEC Rate Spread methodology"
const TABLE_VERSION: seq<char> := "HMDA-FFIEC-RATE-SPREAD-2026-12CFR1003"
const TABLE_SOURCE: seq<char> := "12 CFR §1003.4(a)(12)(i) (eCFR as of 2026-12-03); FFIEC HMDA Filing Instructions Guide 2026, entry 4(a)(12) (rate spread); FFIEC Rate Spread Calculator (ffiec.gov/ratespread)"
const PII_NOTE: seq<char> := "All inputs are processed locally in your browser. No data is transmitted."

const INVALID_FLAG_MSG: seq<char> := "must be true or false; reportability cannot be decided without it (12 CFR 1003.3(c) / 1003.4(a)(12))"
const INVALID_ACTION_MSG: seq<char> := "must be an HMDA action taken code from 1 to 8"
const INVALID_RATE_MSG: seq<char> := "must be a finite number of zero or more"
const BOTH_ZERO_MSG: seq<char> := "both zero is not a rate pair; the spread is not computed and NA is not returned"

const REFUSAL_PREFIX: seq<char> := "The tool refuses; it never infers a value. "
const REFUSAL_SUFFIX: seq<char> := ". The four flags (is_assumption, is_purchased_covered_loan, is_reverse_mortgage, subject_to_reg_z) are optional in the schema but each is required to decide reportability: reportability cannot be decided without it (12 CFR 1003.3(c) / 1003.4(a)(12))."

datatype Rat = Rat(num: int, den: int)

datatype RawFlag =
  | FlagMissing
  | FlagNull
  | FlagBool(b: bool)
  | FlagInt(n: int)
  | FlagStr(s: seq<char>)
  | FlagOther

datatype ParsedNum =
  | PNaN
  | PPosInf
  | PNegInf
  | PVal(num: int, den: int)

datatype RawNum =
  | NumMissing
  | NumNull
  | NumWrongType
  | NumNaN
  | NumPosInf
  | NumNegInf
  | NumVal(num: int, den: int)
  | NumStr(raw: seq<char>, parsed: ParsedNum)

datatype RawStr =
  | StrMissing
  | StrNull
  | StrFalsy
  | StrWrongType
  | StrVal(s: seq<char>)

datatype InvalidEntry = InvalidEntry(field: seq<char>, reason: seq<char>)

datatype MaybeRat = NoRat | SomeRat(r: Rat)
datatype MaybeInt = NoInt | SomeInt(v: int)

datatype Out = Out(
  refused: bool,
  error: seq<char>,
  missing: seq<seq<char>>,
  invalid: seq<InvalidEntry>,
  reason: seq<char>,
  has_rates: bool,
  rate_spread_pct: MaybeRat,
  apr_pct: MaybeRat,
  apor_pct: MaybeRat,
  lien_type: seq<char>,
  product_type: seq<char>,
  is_assumption: bool,
  is_purchased_covered_loan: bool,
  is_reverse_mortgage: bool,
  subject_to_reg_z: bool,
  action_taken: MaybeInt,
  is_reportable: bool,
  hmda_report_code: seq<char>,
  lock_date: seq<char>,
  assumptions: seq<seq<char>>,
  apor_source_note: seq<char>,
  regulatory_basis: seq<char>,
  table_version: seq<char>,
  table_source: seq<char>,
  pii_note: seq<char>
)

function IsJsSpace(c: char): bool
{
  var cp := c as int;
  (0x0009 <= cp <= 0x000D) ||
  cp == 0x0020 ||
  cp == 0x00A0 ||
  cp == 0x1680 ||
  (0x2000 <= cp <= 0x200A) ||
  cp == 0x2028 ||
  cp == 0x2029 ||
  cp == 0x202F ||
  cp == 0x205F ||
  cp == 0x3000 ||
  cp == 0xFEFF
}

function TrimLeft(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if IsJsSpace(s[0]) then TrimLeft(s[1..])
  else s
}

function TrimRight(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then s
  else if IsJsSpace(s[|s| - 1]) then TrimRight(s[..|s| - 1])
  else s
}

function JsTrim(s: seq<char>): seq<char>
{
  TrimRight(TrimLeft(s))
}

function FlagAbsent(f: RawFlag): bool
{
  f.FlagMissing? || f.FlagNull? || (f.FlagStr? && JsTrim(f.s) == "")
}

datatype ParsedBool = BadBool | OkBool(b: bool)

function StrictBool(f: RawFlag): ParsedBool
{
  match f
  case FlagBool(b) => OkBool(b)
  case FlagInt(n) => if n == 1 then OkBool(true) else if n == 0 then OkBool(false) else BadBool
  case FlagStr(s) =>
    if s == "true" || s == "1" then OkBool(true)
    else if s == "false" || s == "0" then OkBool(false)
    else BadBool
  case _ => BadBool
}

function NumAbsent(x: RawNum): bool
{
  x.NumMissing? || x.NumNull? || (x.NumStr? && JsTrim(x.raw) == "")
}

function StrictRate(x: RawNum): MaybeRat
{
  match x
  case NumVal(n, d) => if d > 0 && n >= 0 then SomeRat(Rat(n, d)) else NoRat
  case NumStr(_, p) => if p.PVal? && p.den > 0 && p.num >= 0 then SomeRat(Rat(p.num, p.den)) else NoRat
  case _ => NoRat
}

function StrictAction(x: RawNum): MaybeInt
{
  match x
  case NumVal(n, d) =>
    if d > 0 && n % d == 0 && 1 <= n / d <= 8 then SomeInt(n / d) else NoInt
  case NumStr(_, p) =>
    if p.PVal? && p.den > 0 && p.num % p.den == 0 && 1 <= p.num / p.den <= 8 then SomeInt(p.num / p.den) else NoInt
  case _ => NoInt
}

function SafeStrWithDefault(x: RawStr, def: seq<char>): seq<char>
{
  match x
  case StrMissing => def
  case StrNull => def
  case StrFalsy => def
  case StrWrongType => ""
  case StrVal(s) => if s == "" then def else JsTrim(s)
}

function RoundHalfUp(num: int, den: int): int
{
  if den <= 0 then 0
  else (2 * num + den) / (2 * den)
}

function DiffExactE12(apr: Rat, apor: Rat): int
{
  if apr.den <= 0 || apor.den <= 0 then 0
  else RoundHalfUp((apr.num * apor.den - apor.num * apr.den) * 1000000000000, apr.den * apor.den)
}

function DigitChar(d: nat): char
{
  match d
  case 0 => '0'
  case 1 => '1'
  case 2 => '2'
  case 3 => '3'
  case 4 => '4'
  case 5 => '5'
  case 6 => '6'
  case 7 => '7'
  case 8 => '8'
  case _ => '9'
}

function NatToStr(n: nat): seq<char>
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else NatToStr(n / 10) + [DigitChar(n % 10)]
}

function PadDigits3(n: nat): seq<char>
{
  [DigitChar((n / 100) % 10), DigitChar((n / 10) % 10), DigitChar(n % 10)]
}

function PadDigits12(n: nat): seq<char>
{
  [
    DigitChar((n / 100000000000) % 10),
    DigitChar((n / 10000000000) % 10),
    DigitChar((n / 1000000000) % 10),
    DigitChar((n / 100000000) % 10),
    DigitChar((n / 10000000) % 10),
    DigitChar((n / 1000000) % 10),
    DigitChar((n / 100000) % 10),
    DigitChar((n / 10000) % 10),
    DigitChar((n / 1000) % 10),
    DigitChar((n / 100) % 10),
    DigitChar((n / 10) % 10),
    DigitChar(n % 10)
  ]
}

function StripTrailingZeros(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else if s[|s| - 1] == '0' then StripTrailingZeros(s[..|s| - 1])
  else s
}

function FormatFixed3(e3: int): seq<char>
{
  if e3 < 0 then
    var a: nat := -e3;
    "-" + NatToStr(a / 1000) + "." + PadDigits3(a % 1000)
  else
    var a: nat := e3;
    NatToStr(a / 1000) + "." + PadDigits3(a % 1000)
}

function FormatTinyNeg12(e12: int): seq<char>
{
  if e12 < 0 then
    var a: nat := -e12;
    "-0." + StripTrailingZeros(PadDigits12(a))
  else
    "0"
}

function JoinComma(xs: seq<seq<char>>): seq<char>
  decreases |xs|
{
  if |xs| == 0 then ""
  else if |xs| == 1 then xs[0]
  else xs[0] + ", " + JoinComma(xs[1..])
}

function InvalidFields(xs: seq<InvalidEntry>): seq<seq<char>>
  decreases |xs|
{
  if |xs| == 0 then []
  else [xs[0].field] + InvalidFields(xs[1..])
}

function RefusalReason(missing: seq<seq<char>>, invalid: seq<InvalidEntry>): seq<char>
{
  var mPart := if |missing| > 0 then "missing: " + JoinComma(missing) else "";
  var iPart := if |invalid| > 0 then "invalid: " + JoinComma(InvalidFields(invalid)) else "";
  var body :=
    if |missing| > 0 && |invalid| > 0 then mPart + "; " + iPart
    else if |missing| > 0 then mPart
    else iPart;
  REFUSAL_PREFIX + body + REFUSAL_SUFFIX
}

function MissingList(
  fAssump: RawFlag, fPurch: RawFlag, fRev: RawFlag, fRegZ: RawFlag,
  rAction: RawNum, rApr: RawNum, rApor: RawNum
): seq<seq<char>>
{
  var m0: seq<seq<char>> :=
    (if FlagAbsent(fAssump) then ["is_assumption"] else []) +
    (if FlagAbsent(fPurch) then ["is_purchased_covered_loan"] else []) +
    (if FlagAbsent(fRev) then ["is_reverse_mortgage"] else []) +
    (if FlagAbsent(fRegZ) then ["subject_to_reg_z"] else []);
  var invFlags :=
    (!FlagAbsent(fAssump) && StrictBool(fAssump).BadBool?) ||
    (!FlagAbsent(fPurch) && StrictBool(fPurch).BadBool?) ||
    (!FlagAbsent(fRev) && StrictBool(fRev).BadBool?) ||
    (!FlagAbsent(fRegZ) && StrictBool(fRegZ).BadBool?) ||
    (!NumAbsent(rAction) && StrictAction(rAction).NoInt?);
  var flagsOk := |m0| == 0 && !invFlags;
  var actApplies := NumAbsent(rAction) || (StrictAction(rAction).SomeInt? && (StrictAction(rAction).v == 1 || StrictAction(rAction).v == 2 || StrictAction(rAction).v == 8));
  var knownNA := flagsOk && !(actApplies && StrictBool(fRegZ) == OkBool(true) && StrictBool(fAssump) == OkBool(false) && StrictBool(fPurch) == OkBool(false) && StrictBool(fRev) == OkBool(false));
  m0 +
  (if NumAbsent(rApr) && !knownNA then ["apr_pct"] else []) +
  (if NumAbsent(rApor) && !knownNA then ["apor_pct"] else [])
}

function InvalidList(
  fAssump: RawFlag, fPurch: RawFlag, fRev: RawFlag, fRegZ: RawFlag,
  rAction: RawNum, rApr: RawNum, rApor: RawNum
): seq<InvalidEntry>
{
  var rAprOk := !NumAbsent(rApr) && StrictRate(rApr).SomeRat?;
  var rAporOk := !NumAbsent(rApor) && StrictRate(rApor).SomeRat?;
  (if !FlagAbsent(fAssump) && StrictBool(fAssump).BadBool? then [InvalidEntry("is_assumption", INVALID_FLAG_MSG)] else []) +
  (if !FlagAbsent(fPurch) && StrictBool(fPurch).BadBool? then [InvalidEntry("is_purchased_covered_loan", INVALID_FLAG_MSG)] else []) +
  (if !FlagAbsent(fRev) && StrictBool(fRev).BadBool? then [InvalidEntry("is_reverse_mortgage", INVALID_FLAG_MSG)] else []) +
  (if !FlagAbsent(fRegZ) && StrictBool(fRegZ).BadBool? then [InvalidEntry("subject_to_reg_z", INVALID_FLAG_MSG)] else []) +
  (if !NumAbsent(rAction) && StrictAction(rAction).NoInt? then [InvalidEntry("action_taken", INVALID_ACTION_MSG)] else []) +
  (if !NumAbsent(rApr) && StrictRate(rApr).NoRat? then [InvalidEntry("apr_pct", INVALID_RATE_MSG)] else []) +
  (if !NumAbsent(rApor) && StrictRate(rApor).NoRat? then [InvalidEntry("apor_pct", INVALID_RATE_MSG)] else []) +
  (if rAprOk && rAporOk && StrictRate(rApr).r.num == 0 && StrictRate(rApor).r.num == 0 then [InvalidEntry("apr_pct,apor_pct", BOTH_ZERO_MSG)] else [])
}

method TwinCompute(
  fAssump: RawFlag,
  fPurch: RawFlag,
  fRev: RawFlag,
  fRegZ: RawFlag,
  rAction: RawNum,
  rApr: RawNum,
  rApor: RawNum,
  rLien: RawStr,
  rProduct: RawStr,
  rLock: RawStr
) returns (o: Out)
  ensures o.missing == MissingList(fAssump, fPurch, fRev, fRegZ, rAction, rApr, rApor)
  ensures o.invalid == InvalidList(fAssump, fPurch, fRev, fRegZ, rAction, rApr, rApor)
  ensures o.refused == (|o.missing| > 0 || |o.invalid| > 0)
  ensures o.error == (if !o.refused then "" else if |o.missing| > 0 then "missing_required_input" else "invalid_input")
  ensures o.reason == (if o.refused then RefusalReason(o.missing, o.invalid) else "")
  ensures !o.refused ==> o.is_assumption == StrictBool(fAssump).b
  ensures !o.refused ==> o.is_purchased_covered_loan == StrictBool(fPurch).b
  ensures !o.refused ==> o.is_reverse_mortgage == StrictBool(fRev).b
  ensures !o.refused ==> o.subject_to_reg_z == StrictBool(fRegZ).b
  ensures !o.refused ==> o.action_taken == (if NumAbsent(rAction) then NoInt else StrictAction(rAction))
  ensures !o.refused ==> o.has_rates == (!NumAbsent(rApr) && !NumAbsent(rApor))
  ensures !o.refused ==> o.apr_pct == (if o.has_rates then StrictRate(rApr) else NoRat)
  ensures !o.refused ==> o.apor_pct == (if o.has_rates then StrictRate(rApor) else NoRat)
  ensures !o.refused ==> o.is_reportable == ((NumAbsent(rAction) || StrictAction(rAction) == SomeInt(1) || StrictAction(rAction) == SomeInt(2) || StrictAction(rAction) == SomeInt(8)) && o.subject_to_reg_z && !o.is_assumption && !o.is_purchased_covered_loan && !o.is_reverse_mortgage)
  ensures !o.refused ==> (o.has_rates && DiffExactE12(o.apr_pct.r, o.apor_pct.r) < 0 && RoundHalfUp(DiffExactE12(o.apr_pct.r, o.apor_pct.r), 1000000000) == 0) ==> o.rate_spread_pct == SomeRat(Rat(DiffExactE12(o.apr_pct.r, o.apor_pct.r), 1000000000000))
  ensures !o.refused ==> (o.has_rates && !(DiffExactE12(o.apr_pct.r, o.apor_pct.r) < 0 && RoundHalfUp(DiffExactE12(o.apr_pct.r, o.apor_pct.r), 1000000000) == 0)) ==> o.rate_spread_pct == SomeRat(Rat(RoundHalfUp(DiffExactE12(o.apr_pct.r, o.apor_pct.r), 1000000000), 1000))
  ensures !o.refused ==> (!o.has_rates ==> o.rate_spread_pct == NoRat)
  ensures !o.refused ==> o.hmda_report_code == (if !o.is_reportable then "NA" else if DiffExactE12(o.apr_pct.r, o.apor_pct.r) < 0 && RoundHalfUp(DiffExactE12(o.apr_pct.r, o.apor_pct.r), 1000000000) == 0 then FormatTinyNeg12(DiffExactE12(o.apr_pct.r, o.apor_pct.r)) else FormatFixed3(RoundHalfUp(DiffExactE12(o.apr_pct.r, o.apor_pct.r), 1000000000)))
  ensures !o.refused ==> o.lien_type == SafeStrWithDefault(rLien, "first")
  ensures !o.refused ==> o.product_type == SafeStrWithDefault(rProduct, "closed_end")
  ensures !o.refused ==> o.lock_date == SafeStrWithDefault(rLock, "")
  ensures !o.refused ==> o.assumptions == (if o.action_taken.NoInt? then [ACTION_ASSUMPTION, SCOPE_ASSUMPTION] else [SCOPE_ASSUMPTION])
  ensures !o.refused ==> o.apor_source_note == APOR_NOTE
  ensures o.regulatory_basis == REG_BASIS
  ensures o.table_version == TABLE_VERSION
  ensures o.table_source == TABLE_SOURCE
  ensures o.pii_note == PII_NOTE
{
  var m0: seq<seq<char>> :=
    (if FlagAbsent(fAssump) then ["is_assumption"] else []) +
    (if FlagAbsent(fPurch) then ["is_purchased_covered_loan"] else []) +
    (if FlagAbsent(fRev) then ["is_reverse_mortgage"] else []) +
    (if FlagAbsent(fRegZ) then ["subject_to_reg_z"] else []);

  var inv0: seq<InvalidEntry> :=
    (if !FlagAbsent(fAssump) && StrictBool(fAssump).BadBool? then [InvalidEntry("is_assumption", INVALID_FLAG_MSG)] else []) +
    (if !FlagAbsent(fPurch) && StrictBool(fPurch).BadBool? then [InvalidEntry("is_purchased_covered_loan", INVALID_FLAG_MSG)] else []) +
    (if !FlagAbsent(fRev) && StrictBool(fRev).BadBool? then [InvalidEntry("is_reverse_mortgage", INVALID_FLAG_MSG)] else []) +
    (if !FlagAbsent(fRegZ) && StrictBool(fRegZ).BadBool? then [InvalidEntry("subject_to_reg_z", INVALID_FLAG_MSG)] else []) +
    (if !NumAbsent(rAction) && StrictAction(rAction).NoInt? then [InvalidEntry("action_taken", INVALID_ACTION_MSG)] else []);

  var bAssump := if !FlagAbsent(fAssump) && StrictBool(fAssump).OkBool? then StrictBool(fAssump).b else false;
  var bPurch := if !FlagAbsent(fPurch) && StrictBool(fPurch).OkBool? then StrictBool(fPurch).b else false;
  var bRev := if !FlagAbsent(fRev) && StrictBool(fRev).OkBool? then StrictBool(fRev).b else false;
  var bRegZ := if !FlagAbsent(fRegZ) && StrictBool(fRegZ).OkBool? then StrictBool(fRegZ).b else false;
  var actionTaken: MaybeInt := if NumAbsent(rAction) then NoInt else StrictAction(rAction);

  var flagsOk := |m0| == 0 && |inv0| == 0;
  var actionApplies := actionTaken.NoInt? || actionTaken == SomeInt(1) || actionTaken == SomeInt(2) || actionTaken == SomeInt(8);
  var knownNA := flagsOk && !(actionApplies && bRegZ && !bAssump && !bPurch && !bRev);

  var missing :=
    m0 +
    (if NumAbsent(rApr) && !knownNA then ["apr_pct"] else []) +
    (if NumAbsent(rApor) && !knownNA then ["apor_pct"] else []);

  var mApr: MaybeRat := if NumAbsent(rApr) then NoRat else StrictRate(rApr);
  var mApor: MaybeRat := if NumAbsent(rApor) then NoRat else StrictRate(rApor);

  var invalid :=
    inv0 +
    (if !NumAbsent(rApr) && mApr.NoRat? then [InvalidEntry("apr_pct", INVALID_RATE_MSG)] else []) +
    (if !NumAbsent(rApor) && mApor.NoRat? then [InvalidEntry("apor_pct", INVALID_RATE_MSG)] else []) +
    (if mApr.SomeRat? && mApor.SomeRat? && mApr.r.num == 0 && mApor.r.num == 0 then [InvalidEntry("apr_pct,apor_pct", BOTH_ZERO_MSG)] else []);

  if |missing| > 0 || |invalid| > 0 {
    var err := if |missing| > 0 then "missing_required_input" else "invalid_input";
    var rsn := RefusalReason(missing, invalid);
    o := Out(
      true, err, missing, invalid, rsn,
      false, NoRat, NoRat, NoRat,
      "", "", false, false, false, false, NoInt,
      false, "", "", [], "",
      REG_BASIS, TABLE_VERSION, TABLE_SOURCE, PII_NOTE
    );
    return;
  }

  var hasRates := mApr.SomeRat? && mApor.SomeRat?;
  var lienType := SafeStrWithDefault(rLien, "first");
  var productType := SafeStrWithDefault(rProduct, "closed_end");
  var lockDate := SafeStrWithDefault(rLock, "");

  var spreadRat: MaybeRat := NoRat;
  var spreadText: seq<char> := "";
  if hasRates {
    var exactE12 := DiffExactE12(mApr.r, mApor.r);
    var r3E3 := RoundHalfUp(exactE12, 1000000000);
    if exactE12 < 0 && r3E3 == 0 {
      spreadRat := SomeRat(Rat(exactE12, 1000000000000));
      spreadText := FormatTinyNeg12(exactE12);
    } else {
      spreadRat := SomeRat(Rat(r3E3, 1000));
      spreadText := FormatFixed3(r3E3);
    }
  }

  var assumptions: seq<seq<char>> :=
    if actionTaken.NoInt? then [ACTION_ASSUMPTION, SCOPE_ASSUMPTION]
    else [SCOPE_ASSUMPTION];

  var isReportable := !knownNA;
  var reportCode := if isReportable then spreadText else "NA";

  o := Out(
    false, "", [], [], "",
    hasRates,
    spreadRat,
    if hasRates then mApr else NoRat,
    if hasRates then mApor else NoRat,
    lienType, productType,
    bAssump, bPurch, bRev, bRegZ,
    actionTaken,
    isReportable,
    reportCode,
    lockDate,
    assumptions,
    APOR_NOTE, REG_BASIS, TABLE_VERSION, TABLE_SOURCE, PII_NOTE
  );
}

method TwinComputeFull(
  fAssump: RawFlag,
  fPurch: RawFlag,
  fRev: RawFlag,
  fRegZ: RawFlag,
  rAction: RawNum,
  rApr: RawNum,
  rApor: RawNum,
  rLien: RawStr,
  rProduct: RawStr,
  rLock: RawStr
) returns (o: Out)
{
  o := TwinCompute(fAssump, fPurch, fRev, fRegZ, rAction, rApr, rApor, rLien, rProduct, rLock);
}

method AssertSpec(
  fAssump: RawFlag,
  fPurch: RawFlag,
  fRev: RawFlag,
  fRegZ: RawFlag,
  rAction: RawNum,
  rApr: RawNum,
  rApor: RawNum,
  rLien: RawStr,
  rProduct: RawStr,
  rLock: RawStr
)
{
  var o := TwinCompute(fAssump, fPurch, fRev, fRegZ, rAction, rApr, rApor, rLien, rProduct, rLock);
  assert o.missing == MissingList(fAssump, fPurch, fRev, fRegZ, rAction, rApr, rApor);
  assert o.invalid == InvalidList(fAssump, fPurch, fRev, fRegZ, rAction, rApr, rApor);
  assert o.refused == (|o.missing| > 0 || |o.invalid| > 0);
  assert o.error == (if !o.refused then "" else if |o.missing| > 0 then "missing_required_input" else "invalid_input");
  assert o.reason == (if o.refused then RefusalReason(o.missing, o.invalid) else "");
  if !o.refused {
    assert o.is_assumption == StrictBool(fAssump).b;
    assert o.is_purchased_covered_loan == StrictBool(fPurch).b;
    assert o.is_reverse_mortgage == StrictBool(fRev).b;
    assert o.subject_to_reg_z == StrictBool(fRegZ).b;
    assert o.action_taken == (if NumAbsent(rAction) then NoInt else StrictAction(rAction));
    assert o.has_rates == (!NumAbsent(rApr) && !NumAbsent(rApor));
    assert o.apr_pct == (if o.has_rates then StrictRate(rApr) else NoRat);
    assert o.apor_pct == (if o.has_rates then StrictRate(rApor) else NoRat);
    assert o.is_reportable == ((NumAbsent(rAction) || StrictAction(rAction) == SomeInt(1) || StrictAction(rAction) == SomeInt(2) || StrictAction(rAction) == SomeInt(8)) && o.subject_to_reg_z && !o.is_assumption && !o.is_purchased_covered_loan && !o.is_reverse_mortgage);
    if o.has_rates {
      var ex := DiffExactE12(o.apr_pct.r, o.apor_pct.r);
      var r3 := RoundHalfUp(ex, 1000000000);
      if ex < 0 && r3 == 0 {
        assert o.rate_spread_pct == SomeRat(Rat(ex, 1000000000000));
      } else {
        assert o.rate_spread_pct == SomeRat(Rat(r3, 1000));
      }
    } else {
      assert o.rate_spread_pct == NoRat;
    }
    assert o.hmda_report_code == (if !o.is_reportable then "NA" else if DiffExactE12(o.apr_pct.r, o.apor_pct.r) < 0 && RoundHalfUp(DiffExactE12(o.apr_pct.r, o.apor_pct.r), 1000000000) == 0 then FormatTinyNeg12(DiffExactE12(o.apr_pct.r, o.apor_pct.r)) else FormatFixed3(RoundHalfUp(DiffExactE12(o.apr_pct.r, o.apor_pct.r), 1000000000)));
    assert o.lien_type == SafeStrWithDefault(rLien, "first");
    assert o.product_type == SafeStrWithDefault(rProduct, "closed_end");
    assert o.lock_date == SafeStrWithDefault(rLock, "");
    assert o.assumptions == (if o.action_taken.NoInt? then [ACTION_ASSUMPTION, SCOPE_ASSUMPTION] else [SCOPE_ASSUMPTION]);
    assert o.apor_source_note == APOR_NOTE;
  }
  assert o.regulatory_basis == REG_BASIS;
  assert o.table_version == TABLE_VERSION;
  assert o.table_source == TABLE_SOURCE;
  assert o.pii_note == PII_NOTE;
}

lemma WitnessReportableSpread()
  ensures DiffExactE12(Rat(7, 1), Rat(55, 10)) == 1500000000000
  ensures RoundHalfUp(1500000000000, 1000000000) == 1500
  ensures FormatFixed3(1500) == "1.500"
{
}

lemma WitnessTinyNegativeSpread()
  ensures DiffExactE12(Rat(42499, 10000), Rat(425, 100)) == -100000000
  ensures RoundHalfUp(-100000000, 1000000000) == 0
  ensures FormatTinyNeg12(-100000000) == "-0.0001"
{
  var s12 := PadDigits12(100000000);
  assert s12 == "000100000000";
  assert s12[..11] == "00010000000";
  assert "00010000000"[..10] == "0001000000";
  assert "0001000000"[..9] == "000100000";
  assert "000100000"[..8] == "00010000";
  assert "00010000"[..7] == "0001000";
  assert "0001000"[..6] == "000100";
  assert "000100"[..5] == "00010";
  assert "00010"[..4] == "0001";
  assert StripTrailingZeros("0001") == "0001";
}

lemma WitnessRefusedMissingFlag()
  ensures MissingList(FlagMissing, FlagBool(false), FlagBool(false), FlagBool(true), NumMissing, NumVal(65, 10), NumVal(55, 10)) == ["is_assumption"]
  ensures InvalidList(FlagMissing, FlagBool(false), FlagBool(false), FlagBool(true), NumMissing, NumVal(65, 10), NumVal(55, 10)) == []
{
}

lemma WitnessDeniedNoRatesNA()
  ensures MissingList(FlagBool(false), FlagBool(false), FlagBool(false), FlagBool(true), NumVal(3, 1), NumMissing, NumMissing) == []
  ensures InvalidList(FlagBool(false), FlagBool(false), FlagBool(false), FlagBool(true), NumVal(3, 1), NumMissing, NumMissing) == []
{
}
