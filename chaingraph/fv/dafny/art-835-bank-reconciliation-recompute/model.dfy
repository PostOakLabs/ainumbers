// Model of the tool's output_payload for the bank-to-book reconciliation
// recompute. Raw inputs arrive as a tagged JSON tree; every type test, range
// check, identifier/date validation, first-refusal rule, missing-field flag,
// list total, side adjustment, stale-item sort, proof-of-cash footing and
// verdict is decided here. All amounts are exact integers in minor units.
// Only output_payload is modelled; the compliance flag list is outside it.

datatype JVal =
  JUndef
  | JNull
  | JBool(b: bool)
  | JNum(text: seq<char>)
  | JStr(s: seq<char>)
  | JArr(items: seq<JVal>)
  | JObj(fields: seq<JField>)
  | JExotic

datatype JField = JField(key: seq<char>, value: JVal)

datatype OptInt = NoInt | SomeInt(v: int)
datatype OptStr = NoStr | SomeStr(s: seq<char>)

datatype Item = Item(itemId: seq<char>, amount: int, dt: int)
datatype Other = Other(itemId: seq<char>, itemType: seq<char>, side: seq<char>, eff: int, dt: int)
datatype Column = Column(opening: int, receipts: int, disb: int, closing: int)
datatype Poc = NoPoc | SomePoc(bank: Column, book: Column)
datatype Stale = Stale(itemId: seq<char>, list: seq<char>, ageDays: int)

datatype Counts = Counts(dep: int, pay: int, oth: int)
datatype OptCounts = NoCounts | SomeCounts(c: Counts)
datatype ProofColumn = ProofColumn(
  opening: int, receipts: int, disb: int, closing: int,
  footingDiff: int, closingDiff: int)
datatype ProofOut = ProofOut(
  bank: ProofColumn, book: ProofColumn, movementDiff: int,
  foots: bool, closes: bool)
datatype OptProof = NoProof | SomeProof(p: ProofOut)

datatype Parse =
  Refused(code: seq<char>)
  | Indeterminate(flags: seq<seq<char>>)
  | Accepted(
      asOfDay: int, asOfText: seq<char>, threshold: int,
      statement: int, ledger: int,
      deposits: seq<Item>, payments: seq<Item>, others: seq<Other>, poc: Poc)

datatype Out = Out(
  verdict: seq<char>,
  refusalCode: OptStr,
  asOfDate: OptStr,
  staleThresholdDays: OptInt,
  statementBalance: OptInt,
  ledgerBalance: OptInt,
  depositsTotal: OptInt,
  paymentsTotal: OptInt,
  bankAdj: OptInt,
  bookAdj: OptInt,
  adjustedBank: OptInt,
  adjustedBook: OptInt,
  diff: OptInt,
  itemCounts: OptCounts,
  staleItems: seq<Stale>,
  proofOfCash: OptProof,
  warnings: seq<seq<char>>)

datatype NRes = NNo | NYes(n: int)
datatype MRes = MMissing | MRefuse(code: seq<char>) | MOk(v: int)
datatype IdRes = IMissing | IRefuse(code: seq<char>) | IOk(s: seq<char>)
datatype ERes = EMissing | ERefuse | EOk(s: seq<char>)
datatype DRes = DMissing | DInvalid | DOk(day: int, text: seq<char>)
datatype TRes = TMissing | TRefuse(code: seq<char>) | TOk(v: int)
datatype LState = LState(refusal: OptStr, flags: seq<seq<char>>, seen: seq<seq<char>>, items: seq<Item>)
datatype OState = OState(refusal: OptStr, flags: seq<seq<char>>, seen: seq<seq<char>>, items: seq<Other>)
datatype PState = PState(refusal: OptStr, flags: seq<seq<char>>, poc: Poc)
datatype OptCol = NoCol | SomeCol(col: Column)
datatype ColStep = ColStep(ref: OptStr, missing: bool, col: OptCol)

// ---- key lists -----------------------------------------------------------

function TopKeys(): seq<seq<char>> {
  ["statement_ending_balance_minor", "ledger_ending_balance_minor", "as_of_date", "stale_threshold_days",
   "outstanding_deposits", "outstanding_payments", "other_items", "proof_of_cash"]
}
function ItemKeys(): seq<seq<char>> {
  ["item_id", "amount_minor", "item_date"]
}
function OtherKeys(): seq<seq<char>> {
  ["item_id", "item_type", "side", "effect_minor", "item_date"]
}
function PocKeys(): seq<seq<char>> {
  ["bank", "book"]
}
function ColumnKeys(): seq<seq<char>> {
  ["opening_minor", "receipts_minor", "disbursements_minor", "closing_minor"]
}
function ItemTypes(): seq<seq<char>> {
  ["bank_error", "book_error", "bank_fee", "interest", "other"]
}
function Sides(): seq<seq<char>> {
  ["bank", "book"]
}

// ---- tagged JSON access --------------------------------------------------

function FieldIn(fs: seq<JField>, key: seq<char>): JVal
  decreases |fs|
{
  if |fs| == 0 then JUndef
  else if fs[0].key == key then fs[0].value
  else FieldIn(fs[1..], key)
}

function Field(j: JVal, key: seq<char>): JVal {
  match j
  case JObj(fs) => FieldIn(fs, key)
  case _ => JUndef
}

function HasUnknownKey(fs: seq<JField>, allowed: seq<seq<char>>): bool
  decreases |fs|
{
  if |fs| == 0 then false
  else if !(fs[0].key in allowed) then true
  else HasUnknownKey(fs[1..], allowed)
}

function IsNullish(v: JVal): bool {
  match v
  case JUndef => true
  case JNull => true
  case _ => false
}

function IsObjVal(v: JVal): bool {
  match v
  case JObj(_) => true
  case _ => false
}

// ---- JavaScript number text ---------------------------------------------

function IsDigit(c: char): bool {
  var u := c as int;
  48 <= u && u <= 57
}
function IsLower(c: char): bool {
  var u := c as int;
  97 <= u && u <= 122
}
function IsLowerOrDigit(c: char): bool {
  IsLower(c) || IsDigit(c)
}
function IsIdTailChar(c: char): bool {
  IsLowerOrDigit(c) || c == '_' || c == '-'
}
function DigitVal(c: char): int {
  (c as int) - 48
}

function AllDigits(s: seq<char>, i: nat): bool
  requires i <= |s|
  decreases |s| - i
{
  if i >= |s| then true else IsDigit(s[i]) && AllDigits(s, i + 1)
}

function AllIdTail(s: seq<char>, i: nat): bool
  requires i <= |s|
  decreases |s| - i
{
  if i >= |s| then true else IsIdTailChar(s[i]) && AllIdTail(s, i + 1)
}

function ParseDigits(s: seq<char>, i: nat, acc: int): int
  requires i <= |s|
  decreases |s| - i
{
  if i >= |s| then acc else ParseDigits(s, i + 1, acc * 10 + DigitVal(s[i]))
}

function ParseNumText(t: seq<char>): NRes {
  if |t| == 0 then NNo
  else if t[0] == '-' then
    if |t| > 1 then
      if AllDigits(t, 1) then
        var v := ParseDigits(t, 1, 0);
        if v > 9007199254740991 then NNo else NYes(-v)
      else NNo
    else NNo
  else
    if AllDigits(t, 0) then
      var v := ParseDigits(t, 0, 0);
      if v > 9007199254740991 then NNo else NYes(v)
    else NNo
}

function SafeNum(v: JVal): NRes {
  match v
  case JNum(t) => ParseNumText(t)
  case _ => NNo
}

function AbsInt(x: int): int {
  if x < 0 then -x else x
}

function Money(v: JVal, positive: bool, nonNegative: bool): MRes {
  if IsNullish(v) then MMissing
  else
    match SafeNum(v)
    case NNo => MRefuse("WRONG_TYPE_REFUSED")
    case NYes(n) =>
      if AbsInt(n) > 1000000000000 then MRefuse("AMOUNT_OUT_OF_RANGE_REFUSED")
      else if positive && n <= 0 then MRefuse("AMOUNT_NOT_POSITIVE_REFUSED")
      else if nonNegative && n < 0 then MRefuse("AMOUNT_NEGATIVE_REFUSED")
      else MOk(n)
}

function ThresholdOf(v: JVal): TRes {
  if IsNullish(v) then TMissing
  else
    match SafeNum(v)
    case NNo => TRefuse("WRONG_TYPE_REFUSED")
    case NYes(n) =>
      if n < 0 || n > 36500 then TRefuse("THRESHOLD_OUT_OF_RANGE_REFUSED")
      else TOk(n)
}

// ---- identifier validation ----------------------------------------------

function HasDigitRun8From(s: seq<char>, i: nat, run: nat): bool
  requires i <= |s|
  decreases |s| - i
{
  if i >= |s| then false
  else if IsDigit(s[i]) then
    if run + 1 >= 8 then true else HasDigitRun8From(s, i + 1, run + 1)
  else HasDigitRun8From(s, i + 1, 0)
}

function HasDigitRun8(s: seq<char>): bool {
  HasDigitRun8From(s, 0, 0)
}

function IsIdFormat(s: seq<char>): bool {
  if |s| < 1 || |s| > 32 then false
  else IsLowerOrDigit(s[0]) && AllIdTail(s, 1)
}

function IsIbanLike(s: seq<char>): bool {
  if |s| < 14 then false
  else IsLower(s[0]) && IsLower(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) && AllIdTail(s, 4)
}

function IdOf(v: JVal): IdRes {
  if IsNullish(v) then IMissing
  else
    match v
    case JStr(s) =>
      if HasDigitRun8(s) || IsIbanLike(s) then IRefuse("ACCOUNT_NUMBER_LOOKALIKE_REFUSED")
      else if !IsIdFormat(s) then IRefuse("ID_FORMAT_REFUSED")
      else IOk(s)
    case _ => IRefuse("WRONG_TYPE_REFUSED")
}

function EnumOf(v: JVal, allowed: seq<seq<char>>): ERes {
  if IsNullish(v) then EMissing
  else
    match v
    case JStr(s) => if s in allowed then EOk(s) else ERefuse
    case _ => ERefuse
}

// ---- date validation -----------------------------------------------------

function IsLeap(y: int): bool {
  (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
}

function DaysInMonth(y: int, m: int): int {
  if m == 2 then (if IsLeap(y) then 29 else 28)
  else if m == 4 || m == 6 || m == 9 || m == 11 then 30
  else 31
}

function DaysFromCivil(y: int, m: int, d: int): int {
  var yy := if m <= 2 then y - 1 else y;
  var era := yy / 400;
  var yoe := yy - era * 400;
  var doy := (153 * (m + (if m > 2 then -3 else 9)) + 2) / 5 + d - 1;
  var doe := yoe * 365 + yoe / 4 - yoe / 100 + doy;
  era * 146097 + doe - 719468
}

function ParseDateStr(s: seq<char>): DRes {
  if |s| != 10 then DInvalid
  else if !IsDigit(s[0]) || !IsDigit(s[1]) || !IsDigit(s[2]) || !IsDigit(s[3]) || s[4] != '-' then DInvalid
  else if !IsDigit(s[5]) || !IsDigit(s[6]) || s[7] != '-' || !IsDigit(s[8]) || !IsDigit(s[9]) then DInvalid
  else
    var y := 1000 * DigitVal(s[0]) + 100 * DigitVal(s[1]) + 10 * DigitVal(s[2]) + DigitVal(s[3]);
    var m := 10 * DigitVal(s[5]) + DigitVal(s[6]);
    var d := 10 * DigitVal(s[8]) + DigitVal(s[9]);
    if y < 1900 || y > 2999 || m < 1 || m > 12 || d < 1 then DInvalid
    else if d > DaysInMonth(y, m) then DInvalid
    else DOk(DaysFromCivil(y, m, d), s)
}

function DateOf(v: JVal): DRes {
  if IsNullish(v) then DMissing
  else
    match v
    case JStr(s) => ParseDateStr(s)
    case _ => DInvalid
}

// ---- state helpers -------------------------------------------------------

function AddFlag(fs: seq<seq<char>>, f: seq<char>): seq<seq<char>> {
  if f in fs then fs else fs + [f]
}

function Refuse(r: OptStr, c: seq<char>): OptStr {
  if r.NoStr? then SomeStr(c) else r
}

// ---- outstanding deposit / payment lists ---------------------------------

function ReadItem(it: JVal, listName: seq<char>, asOf: OptInt, st: LState): LState {
  if !IsObjVal(it) then
    LState(Refuse(st.refusal, "WRONG_TYPE_REFUSED"), st.flags, st.seen, st.items)
  else
    var fields := match it case JObj(fs) => fs case _ => [];
    var r0 := if HasUnknownKey(fields, ItemKeys()) then Refuse(st.refusal, "FREE_TEXT_FIELD_REFUSED") else st.refusal;
    var idr := IdOf(Field(it, "item_id"));
    var idVal := match idr case IOk(s) => s case _ => "";
    var idOk := match idr case IOk(_) => true case _ => false;
    var r1 := match idr case IRefuse(c) => Refuse(r0, c) case _ => r0;
    var dup := idOk && (idVal in st.seen);
    var r2 := if dup then Refuse(r1, "DUPLICATE_ITEM_ID_REFUSED") else r1;
    var seen1 := if idOk && !(idVal in st.seen) then st.seen + [idVal] else st.seen;
    var amtr := Money(Field(it, "amount_minor"), true, false);
    var amtVal := match amtr case MOk(v) => v case _ => 0;
    var amtOk := match amtr case MOk(_) => true case _ => false;
    var r3 := match amtr case MRefuse(c) => Refuse(r2, c) case _ => r2;
    var dtr := DateOf(Field(it, "item_date"));
    var r4 := match dtr case DInvalid => Refuse(r3, "DATE_INVALID_REFUSED") case _ => r3;
    var dtOk := match dtr case DOk(_, _) => true case _ => false;
    var dtDay := match dtr case DOk(day, _) => day case _ => 0;
    var r5 := if dtOk then
      (match asOf case SomeInt(a) => if dtDay > a then Refuse(r4, "ITEM_DATE_AFTER_AS_OF_REFUSED") else r4 case NoInt => r4)
      else r4;
    var ok := idOk && amtOk && dtOk;
    var flags1 := if ok then st.flags else AddFlag(st.flags, "ITEM_FIELD_MISSING");
    var items1 := if ok then st.items + [Item(idVal, amtVal, dtDay)] else st.items;
    LState(r5, flags1, seen1, items1)
}

function ReadItems(xs: seq<JVal>, listName: seq<char>, asOf: OptInt, st: LState): LState
  decreases |xs|
{
  if |xs| == 0 then st
  else ReadItems(xs[1..], listName, asOf, ReadItem(xs[0], listName, asOf, st))
}

function ReadList(v: JVal, missingFlag: seq<char>, listName: seq<char>, asOf: OptInt,
                  refusal: OptStr, flags: seq<seq<char>>, seen: seq<seq<char>>): LState
{
  if IsNullish(v) then LState(refusal, AddFlag(flags, missingFlag), seen, [])
  else
    match v
    case JArr(xs) =>
      if |xs| > 500 then LState(Refuse(refusal, "MAX_ITEMS_REFUSED"), flags, seen, [])
      else ReadItems(xs, listName, asOf, LState(refusal, flags, seen, []))
    case _ => LState(Refuse(refusal, "WRONG_TYPE_REFUSED"), flags, seen, [])
}

// ---- other items list ----------------------------------------------------

function ReadOther(it: JVal, asOf: OptInt, st: OState): OState {
  if !IsObjVal(it) then
    OState(Refuse(st.refusal, "WRONG_TYPE_REFUSED"), st.flags, st.seen, st.items)
  else
    var fields := match it case JObj(fs) => fs case _ => [];
    var r0 := if HasUnknownKey(fields, OtherKeys()) then Refuse(st.refusal, "FREE_TEXT_FIELD_REFUSED") else st.refusal;
    var idr := IdOf(Field(it, "item_id"));
    var idVal := match idr case IOk(s) => s case _ => "";
    var idOk := match idr case IOk(_) => true case _ => false;
    var r1 := match idr case IRefuse(c) => Refuse(r0, c) case _ => r0;
    var dup := idOk && (idVal in st.seen);
    var r2 := if dup then Refuse(r1, "DUPLICATE_ITEM_ID_REFUSED") else r1;
    var seen1 := if idOk && !(idVal in st.seen) then st.seen + [idVal] else st.seen;
    var typer := EnumOf(Field(it, "item_type"), ItemTypes());
    var typeVal := match typer case EOk(s) => s case _ => "";
    var typeOk := match typer case EOk(_) => true case _ => false;
    var r3 := match typer case ERefuse => Refuse(r2, "ENUM_VALUE_REFUSED") case _ => r2;
    var sider := EnumOf(Field(it, "side"), Sides());
    var sideVal := match sider case EOk(s) => s case _ => "";
    var sideOk := match sider case EOk(_) => true case _ => false;
    var r4 := match sider case ERefuse => Refuse(r3, "ENUM_VALUE_REFUSED") case _ => r3;
    var effr := Money(Field(it, "effect_minor"), false, false);
    var effVal := match effr case MOk(v) => v case _ => 0;
    var effOk := match effr case MOk(_) => true case _ => false;
    var r5 := match effr case MRefuse(c) => Refuse(r4, c) case _ => r4;
    var dtr := DateOf(Field(it, "item_date"));
    var r6 := match dtr case DInvalid => Refuse(r5, "DATE_INVALID_REFUSED") case _ => r5;
    var dtOk := match dtr case DOk(_, _) => true case _ => false;
    var dtDay := match dtr case DOk(day, _) => day case _ => 0;
    var r7 := if dtOk then
      (match asOf case SomeInt(a) => if dtDay > a then Refuse(r6, "ITEM_DATE_AFTER_AS_OF_REFUSED") else r6 case NoInt => r6)
      else r6;
    var ok := idOk && typeOk && sideOk && effOk && dtOk;
    var flags1 := if ok then st.flags else AddFlag(st.flags, "ITEM_FIELD_MISSING");
    var items1 := if ok then st.items + [Other(idVal, typeVal, sideVal, effVal, dtDay)] else st.items;
    OState(r7, flags1, seen1, items1)
}

function ReadOthers(xs: seq<JVal>, asOf: OptInt, st: OState): OState
  decreases |xs|
{
  if |xs| == 0 then st
  else ReadOthers(xs[1..], asOf, ReadOther(xs[0], asOf, st))
}

function ReadOtherList(v: JVal, asOf: OptInt, refusal: OptStr,
                       flags: seq<seq<char>>, seen: seq<seq<char>>): OState
{
  if IsNullish(v) then OState(refusal, AddFlag(flags, "OTHER_ITEMS_MISSING"), seen, [])
  else
    match v
    case JArr(xs) =>
      if |xs| > 500 then OState(Refuse(refusal, "MAX_ITEMS_REFUSED"), flags, seen, [])
      else ReadOthers(xs, asOf, OState(refusal, flags, seen, []))
    case _ => OState(Refuse(refusal, "WRONG_TYPE_REFUSED"), flags, seen, [])
}

// ---- proof-of-cash columns -----------------------------------------------

function ReadCol(c: JVal): ColStep {
  if IsNullish(c) then ColStep(NoStr, true, NoCol)
  else if !IsObjVal(c) then ColStep(SomeStr("WRONG_TYPE_REFUSED"), false, NoCol)
  else
    var fields := match c case JObj(fs) => fs case _ => [];
    var r0 := if HasUnknownKey(fields, ColumnKeys()) then SomeStr("FREE_TEXT_FIELD_REFUSED") else NoStr;
    var opr := Money(Field(c, "opening_minor"), false, false);
    var r1 := match opr case MRefuse(code) => Refuse(r0, code) case _ => r0;
    var recr := Money(Field(c, "receipts_minor"), false, true);
    var r2 := match recr case MRefuse(code) => Refuse(r1, code) case _ => r1;
    var disbr := Money(Field(c, "disbursements_minor"), false, true);
    var r3 := match disbr case MRefuse(code) => Refuse(r2, code) case _ => r2;
    var clsr := Money(Field(c, "closing_minor"), false, false);
    var r4 := match clsr case MRefuse(code) => Refuse(r3, code) case _ => r3;
    var ok := opr.MOk? && recr.MOk? && disbr.MOk? && clsr.MOk?;
    if ok then
      var opv := match opr case MOk(v) => v case _ => 0;
      var recv := match recr case MOk(v) => v case _ => 0;
      var disbv := match disbr case MOk(v) => v case _ => 0;
      var clsv := match clsr case MOk(v) => v case _ => 0;
      ColStep(r4, false, SomeCol(Column(opv, recv, disbv, clsv)))
    else
      ColStep(r4, true, NoCol)
}

function ReadPoc(v: JVal, refusal: OptStr, flags: seq<seq<char>>): PState {
  if IsNullish(v) then PState(refusal, flags, NoPoc)
  else if !IsObjVal(v) then PState(Refuse(refusal, "WRONG_TYPE_REFUSED"), flags, NoPoc)
  else
    var fields := match v case JObj(fs) => fs case _ => [];
    var r0 := if HasUnknownKey(fields, PocKeys()) then Refuse(refusal, "FREE_TEXT_FIELD_REFUSED") else refusal;
    var bankStep := ReadCol(Field(v, "bank"));
    var r1 := match bankStep.ref case SomeStr(code) => Refuse(r0, code) case NoStr => r0;
    var f1 := if bankStep.missing then AddFlag(flags, "PROOF_OF_CASH_COLUMN_MISSING") else flags;
    if bankStep.missing || bankStep.col.NoCol? then
      PState(r1, f1, NoPoc)
    else
      var bankCol := match bankStep.col case SomeCol(c) => c case NoCol => Column(0, 0, 0, 0);
      var bookStep := ReadCol(Field(v, "book"));
      var r2 := match bookStep.ref case SomeStr(code) => Refuse(r1, code) case NoStr => r1;
      var f2 := if bookStep.missing then AddFlag(f1, "PROOF_OF_CASH_COLUMN_MISSING") else f1;
      if bookStep.missing || bookStep.col.NoCol? then
        PState(r2, f2, NoPoc)
      else
        var bookCol := match bookStep.col case SomeCol(c) => c case NoCol => Column(0, 0, 0, 0);
        PState(r2, f2, SomePoc(bankCol, bookCol))
}

// ---- input parse ---------------------------------------------------------

function ParseObj(fields: seq<JField>): Parse {
  var pp := JObj(fields);
  var r0 := if HasUnknownKey(fields, TopKeys()) then SomeStr("FREE_TEXT_FIELD_REFUSED") else NoStr;
  var stRes := Money(Field(pp, "statement_ending_balance_minor"), false, false);
  var r1 := match stRes case MRefuse(c) => Refuse(r0, c) case _ => r0;
  var statement := match stRes case MOk(v) => SomeInt(v) case _ => NoInt;
  var f1 := if statement.SomeInt? then [] else ["STATEMENT_BALANCE_MISSING"];
  var lgRes := Money(Field(pp, "ledger_ending_balance_minor"), false, false);
  var r2 := match lgRes case MRefuse(c) => Refuse(r1, c) case _ => r1;
  var ledger := match lgRes case MOk(v) => SomeInt(v) case _ => NoInt;
  var f2 := if ledger.SomeInt? then f1 else AddFlag(f1, "LEDGER_BALANCE_MISSING");
  var dRes := DateOf(Field(pp, "as_of_date"));
  var r3 := match dRes case DInvalid => Refuse(r2, "DATE_INVALID_REFUSED") case _ => r2;
  var asOfDay := match dRes case DOk(day, _) => SomeInt(day) case _ => NoInt;
  var asOfText := match dRes case DOk(_, txt) => txt case _ => "";
  var f3 := if dRes.DOk? then f2 else AddFlag(f2, "AS_OF_DATE_MISSING");
  var thrRes := ThresholdOf(Field(pp, "stale_threshold_days"));
  var r4 := match thrRes case TRefuse(c) => Refuse(r3, c) case _ => r3;
  var threshold := match thrRes case TOk(v) => SomeInt(v) case _ => NoInt;
  var f4 := match thrRes case TMissing => AddFlag(f3, "STALE_THRESHOLD_MISSING") case _ => f3;
  var depState := ReadList(Field(pp, "outstanding_deposits"), "OUTSTANDING_DEPOSITS_MISSING",
    "outstanding_deposits", asOfDay, r4, f4, []);
  var payState := ReadList(Field(pp, "outstanding_payments"), "OUTSTANDING_PAYMENTS_MISSING",
    "outstanding_payments", asOfDay, depState.refusal, depState.flags, depState.seen);
  var othState := ReadOtherList(Field(pp, "other_items"), asOfDay,
    payState.refusal, payState.flags, payState.seen);
  var pocState := ReadPoc(Field(pp, "proof_of_cash"), othState.refusal, othState.flags);
  if pocState.refusal.SomeStr? then
    Refused(match pocState.refusal case SomeStr(c) => c case NoStr => "")
  else if |pocState.flags| > 0 then
    Indeterminate(pocState.flags)
  else if !(asOfDay.SomeInt? && threshold.SomeInt? && statement.SomeInt? && ledger.SomeInt?) then
    Indeterminate(pocState.flags)
  else
    Accepted(
      match asOfDay case SomeInt(v) => v case _ => 0,
      asOfText,
      match threshold case SomeInt(v) => v case _ => 0,
      match statement case SomeInt(v) => v case _ => 0,
      match ledger case SomeInt(v) => v case _ => 0,
      depState.items, payState.items, othState.items, pocState.poc)
}

function {:opaque} ParseInput(pp: JVal): Parse {
  match pp
  case JObj(fields) => ParseObj(fields)
  case _ => Refused("WRONG_TYPE_REFUSED")
}

// ---- recompute helpers ---------------------------------------------------

function SumItems(xs: seq<Item>): int
  decreases |xs|
{
  if |xs| == 0 then 0 else xs[0].amount + SumItems(xs[1..])
}

function BankAdj(os: seq<Other>): int
  decreases |os|
{
  if |os| == 0 then 0
  else (if os[0].side == "bank" then os[0].eff else 0) + BankAdj(os[1..])
}

function BookAdj(os: seq<Other>): int
  decreases |os|
{
  if |os| == 0 then 0
  else (if os[0].side == "bank" then 0 else os[0].eff) + BookAdj(os[1..])
}

function JsStrLess(a: seq<char>, b: seq<char>): bool
  decreases |a| + |b|
{
  if |a| == 0 then |b| > 0
  else if |b| == 0 then false
  else if a[0] != b[0] then (a[0] as int) < (b[0] as int)
  else JsStrLess(a[1..], b[1..])
}

function InsertStale(x: Stale, xs: seq<Stale>): seq<Stale>
  decreases |xs|
{
  if |xs| == 0 then [x]
  else if JsStrLess(x.itemId, xs[0].itemId) then [x] + xs
  else [xs[0]] + InsertStale(x, xs[1..])
}

function SortStale(xs: seq<Stale>): seq<Stale>
  decreases |xs|
{
  if |xs| == 0 then []
  else InsertStale(xs[0], SortStale(xs[1..]))
}

function StaleFromItems(xs: seq<Item>, listName: seq<char>, asOf: int, thr: int): seq<Stale>
  decreases |xs|
{
  if |xs| == 0 then []
  else
    var rest := StaleFromItems(xs[1..], listName, asOf, thr);
    if asOf - xs[0].dt > thr then [Stale(xs[0].itemId, listName, asOf - xs[0].dt)] + rest else rest
}

function StaleFromOthers(xs: seq<Other>, listName: seq<char>, asOf: int, thr: int): seq<Stale>
  decreases |xs|
{
  if |xs| == 0 then []
  else
    var rest := StaleFromOthers(xs[1..], listName, asOf, thr);
    if asOf - xs[0].dt > thr then [Stale(xs[0].itemId, listName, asOf - xs[0].dt)] + rest else rest
}

function StaleOf(ds: seq<Item>, ps: seq<Item>, os: seq<Other>, asOf: int, thr: int): seq<Stale> {
  SortStale(StaleFromItems(ds, "outstanding_deposits", asOf, thr) +
            StaleFromItems(ps, "outstanding_payments", asOf, thr) +
            StaleFromOthers(os, "other_items", asOf, thr))
}

function AcceptedWarnings(a: int, thr: int, st: int, lg: int,
                          ds: seq<Item>, ps: seq<Item>, os: seq<Other>, poc: Poc): seq<seq<char>> {
  var diff := (st + SumItems(ds) - SumItems(ps) + BankAdj(os)) - (lg + BookAdj(os));
  var staleLen := |StaleOf(ds, ps, os, a, thr)|;
  var footBreak := match poc
    case NoPoc => false
    case SomePoc(b, k) => b.opening + b.receipts - b.disb - b.closing != 0 || k.opening + k.receipts - k.disb - k.closing != 0;
  var closeBreak := match poc
    case NoPoc => false
    case SomePoc(b, k) => b.closing - st != 0 || k.closing - lg != 0;
  (if diff != 0 then ["UNRECONCILED_DIFFERENCE"] else []) +
  (if staleLen > 0 then ["STALE_ITEMS"] else []) +
  (if footBreak then ["PROOF_OF_CASH_FOOTING_BREAK"] else []) +
  (if closeBreak then ["PROOF_OF_CASH_CLOSING_MISMATCH"] else [])
}

// ---- main computation ----------------------------------------------------

method TwinCompute(pp: JVal) returns (o: Out)
  ensures o.verdict == "input_refused" <==> (match ParseInput(pp) case Refused(_) => true case _ => false)
  ensures o.verdict == "indeterminate" <==> (match ParseInput(pp) case Indeterminate(_) => true case _ => false)
  ensures o.verdict == "reconciled" <==> (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => (st + SumItems(ds) - SumItems(ps) + BankAdj(os)) - (lg + BookAdj(os)) == 0 && (match poc case NoPoc => true case SomePoc(b, k) => b.opening + b.receipts - b.disb - b.closing == 0 && k.opening + k.receipts - k.disb - k.closing == 0 && b.closing - st == 0 && k.closing - lg == 0) case _ => false)
  ensures o.verdict == "unreconciled" <==> (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => (st + SumItems(ds) - SumItems(ps) + BankAdj(os)) - (lg + BookAdj(os)) != 0 || (match poc case NoPoc => false case SomePoc(b, k) => b.opening + b.receipts - b.disb - b.closing != 0 || k.opening + k.receipts - k.disb - k.closing != 0 || b.closing - st != 0 || k.closing - lg != 0) case _ => false)
  ensures o.refusalCode == (match ParseInput(pp) case Refused(c) => SomeStr(c) case _ => NoStr)
  ensures o.asOfDate == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeStr(txt) case _ => NoStr)
  ensures o.staleThresholdDays == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt(thr) case _ => NoInt)
  ensures o.statementBalance == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt(st) case _ => NoInt)
  ensures o.ledgerBalance == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt(lg) case _ => NoInt)
  ensures o.depositsTotal == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt(SumItems(ds)) case _ => NoInt)
  ensures o.paymentsTotal == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt(SumItems(ps)) case _ => NoInt)
  ensures o.bankAdj == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt(BankAdj(os)) case _ => NoInt)
  ensures o.bookAdj == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt(BookAdj(os)) case _ => NoInt)
  ensures o.adjustedBank == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt(st + SumItems(ds) - SumItems(ps) + BankAdj(os)) case _ => NoInt)
  ensures o.adjustedBook == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt(lg + BookAdj(os)) case _ => NoInt)
  ensures o.diff == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt((st + SumItems(ds) - SumItems(ps) + BankAdj(os)) - (lg + BookAdj(os))) case _ => NoInt)
  ensures o.itemCounts == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeCounts(Counts(|ds|, |ps|, |os|)) case _ => NoCounts)
  ensures o.staleItems == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => StaleOf(ds, ps, os, a, thr) case _ => [])
  ensures o.proofOfCash == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, NoPoc) => NoProof case Accepted(a, txt, thr, st, lg, ds, ps, os, SomePoc(b, k)) => SomeProof(ProofOut(ProofColumn(b.opening, b.receipts, b.disb, b.closing, b.opening + b.receipts - b.disb - b.closing, b.closing - st), ProofColumn(k.opening, k.receipts, k.disb, k.closing, k.opening + k.receipts - k.disb - k.closing, k.closing - lg), (b.receipts - b.disb) - (k.receipts - k.disb), b.opening + b.receipts - b.disb - b.closing == 0 && k.opening + k.receipts - k.disb - k.closing == 0, b.closing - st == 0 && k.closing - lg == 0)) case _ => NoProof)
  ensures o.warnings == (match ParseInput(pp) case Refused(_) => ["INPUT_REFUSED"] case Indeterminate(fs) => fs + ["INDETERMINATE"] case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => AcceptedWarnings(a, thr, st, lg, ds, ps, os, poc))
{
  var p := ParseInput(pp);
  match p {
    case Refused(c) => {
      o := Out("input_refused", SomeStr(c), NoStr, NoInt, NoInt, NoInt, NoInt, NoInt, NoInt, NoInt, NoInt, NoInt, NoInt, NoCounts, [], NoProof, ["INPUT_REFUSED"]);
    }
    case Indeterminate(fs) => {
      o := Out("indeterminate", NoStr, NoStr, NoInt, NoInt, NoInt, NoInt, NoInt, NoInt, NoInt, NoInt, NoInt, NoInt, NoCounts, [], NoProof, fs + ["INDETERMINATE"]);
    }
    case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => {
      var depTotal := SumItems(ds);
      var payTotal := SumItems(ps);
      var bankAdj := BankAdj(os);
      var bookAdj := BookAdj(os);
      var adjBank := st + depTotal - payTotal + bankAdj;
      var adjBook := lg + bookAdj;
      var diff := adjBank - adjBook;
      var stale := StaleOf(ds, ps, os, a, thr);
      var proofOut: OptProof := NoProof;
      var footBreak := false;
      var closeBreak := false;
      match poc {
        case NoPoc => {
        }
        case SomePoc(b, k) => {
          var fb := b.opening + b.receipts - b.disb - b.closing;
          var kb := k.opening + k.receipts - k.disb - k.closing;
          var cb := b.closing - st;
          var ck := k.closing - lg;
          footBreak := fb != 0 || kb != 0;
          closeBreak := cb != 0 || ck != 0;
          proofOut := SomeProof(ProofOut(
            ProofColumn(b.opening, b.receipts, b.disb, b.closing, fb, cb),
            ProofColumn(k.opening, k.receipts, k.disb, k.closing, kb, ck),
            (b.receipts - b.disb) - (k.receipts - k.disb),
            !footBreak, !closeBreak));
        }
      }
      var ws := AcceptedWarnings(a, thr, st, lg, ds, ps, os, poc);
      var verdict := if diff != 0 || footBreak || closeBreak then "unreconciled" else "reconciled";
      o := Out(verdict, NoStr, SomeStr(txt), SomeInt(thr), SomeInt(st), SomeInt(lg),
        SomeInt(depTotal), SomeInt(payTotal), SomeInt(bankAdj), SomeInt(bookAdj),
        SomeInt(adjBank), SomeInt(adjBook), SomeInt(diff),
        SomeCounts(Counts(|ds|, |ps|, |os|)), stale, proofOut, ws);
    }
  }
}

method TwinComputeFull(pp: JVal) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: JVal)
{
  var o := TwinCompute(pp);
  assert o.verdict == "input_refused" <==> (match ParseInput(pp) case Refused(_) => true case _ => false);
  assert o.verdict == "indeterminate" <==> (match ParseInput(pp) case Indeterminate(_) => true case _ => false);
  assert o.verdict == "reconciled" <==> (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => (st + SumItems(ds) - SumItems(ps) + BankAdj(os)) - (lg + BookAdj(os)) == 0 && (match poc case NoPoc => true case SomePoc(b, k) => b.opening + b.receipts - b.disb - b.closing == 0 && k.opening + k.receipts - k.disb - k.closing == 0 && b.closing - st == 0 && k.closing - lg == 0) case _ => false);
  assert o.verdict == "unreconciled" <==> (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => (st + SumItems(ds) - SumItems(ps) + BankAdj(os)) - (lg + BookAdj(os)) != 0 || (match poc case NoPoc => false case SomePoc(b, k) => b.opening + b.receipts - b.disb - b.closing != 0 || k.opening + k.receipts - k.disb - k.closing != 0 || b.closing - st != 0 || k.closing - lg != 0) case _ => false);
  assert o.refusalCode == (match ParseInput(pp) case Refused(c) => SomeStr(c) case _ => NoStr);
  assert o.asOfDate == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeStr(txt) case _ => NoStr);
  assert o.staleThresholdDays == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt(thr) case _ => NoInt);
  assert o.statementBalance == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt(st) case _ => NoInt);
  assert o.ledgerBalance == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt(lg) case _ => NoInt);
  assert o.depositsTotal == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt(SumItems(ds)) case _ => NoInt);
  assert o.paymentsTotal == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt(SumItems(ps)) case _ => NoInt);
  assert o.bankAdj == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt(BankAdj(os)) case _ => NoInt);
  assert o.bookAdj == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt(BookAdj(os)) case _ => NoInt);
  assert o.adjustedBank == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt(st + SumItems(ds) - SumItems(ps) + BankAdj(os)) case _ => NoInt);
  assert o.adjustedBook == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt(lg + BookAdj(os)) case _ => NoInt);
  assert o.diff == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeInt((st + SumItems(ds) - SumItems(ps) + BankAdj(os)) - (lg + BookAdj(os))) case _ => NoInt);
  assert o.itemCounts == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => SomeCounts(Counts(|ds|, |ps|, |os|)) case _ => NoCounts);
  assert o.staleItems == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => StaleOf(ds, ps, os, a, thr) case _ => []);
  assert o.proofOfCash == (match ParseInput(pp) case Accepted(a, txt, thr, st, lg, ds, ps, os, NoPoc) => NoProof case Accepted(a, txt, thr, st, lg, ds, ps, os, SomePoc(b, k)) => SomeProof(ProofOut(ProofColumn(b.opening, b.receipts, b.disb, b.closing, b.opening + b.receipts - b.disb - b.closing, b.closing - st), ProofColumn(k.opening, k.receipts, k.disb, k.closing, k.opening + k.receipts - k.disb - k.closing, k.closing - lg), (b.receipts - b.disb) - (k.receipts - k.disb), b.opening + b.receipts - b.disb - b.closing == 0 && k.opening + k.receipts - k.disb - k.closing == 0, b.closing - st == 0 && k.closing - lg == 0)) case _ => NoProof);
  assert o.warnings == (match ParseInput(pp) case Refused(_) => ["INPUT_REFUSED"] case Indeterminate(fs) => fs + ["INDETERMINATE"] case Accepted(a, txt, thr, st, lg, ds, ps, os, poc) => AcceptedWarnings(a, thr, st, lg, ds, ps, os, poc));
}

// ---- witnesses -----------------------------------------------------------

lemma WitnessArithmetic()
  ensures SumItems([Item("a", 100, 0), Item("b", 50, 0)]) == 150
  ensures BankAdj([Other("x", "bank_fee", "bank", -20, 0), Other("y", "interest", "book", 5, 0)]) == -20
  ensures BookAdj([Other("x", "bank_fee", "bank", -20, 0), Other("y", "interest", "book", 5, 0)]) == 5
{
}

lemma WitnessSort()
  ensures JsStrLess("a", "b")
  ensures !JsStrLess("b", "a")
  ensures InsertStale(Stale("a", "l", 1), [Stale("b", "l", 2)]) == [Stale("a", "l", 1), Stale("b", "l", 2)]
{
}

lemma WitnessValidation()
  ensures Money(JNum("100"), false, false) == MOk(100)
  ensures Money(JNum("1.5"), false, false) == MRefuse("WRONG_TYPE_REFUSED")
  ensures Money(JNum("0"), true, false) == MRefuse("AMOUNT_NOT_POSITIVE_REFUSED")
  ensures Money(JNum("-1"), true, false) == MRefuse("AMOUNT_NOT_POSITIVE_REFUSED")
  ensures IdOf(JStr("dep1")) == IOk("dep1")
  ensures IdOf(JStr("acct12345678")) == IRefuse("ACCOUNT_NUMBER_LOOKALIKE_REFUSED")
  ensures IdOf(JStr("Jane Smith")) == IRefuse("ID_FORMAT_REFUSED")
  ensures DateOf(JStr("2026-02-31")) == DInvalid
  ensures DateOf(JStr("2026-10-31")).DOk?
{
}
