// Target: art-535-fdic370-output-file-validator
// Exact-integer Dafny model of compute(pp) in
// art-535-fdic370-output-file-validator.kernel.mjs.
//
// Strings are seq<char>; counts and amounts are exact int/nat. No float types.
// The twin driver only converts JS values to these types, calls TwinComputeFull
// once and converts the result back. All trimming, row shape checks, totals,
// art-507 reconciliation, decision and rationale text live in this model.
//
// Modelling note: art507_result is an echo of the supplied object. When a
// supplied art-507 figure is malformed (not a non-negative safe integer) the
// kernel echoes the raw value; this model echoes null (NoInt) for that slot.
// The fixtures only supply well-formed art-507 figures.

datatype MaybeStr = NoStr | JustStr(s: string)
datatype MaybeInt = NoInt | JustInt(n: int)

datatype Row = Row(
  row_ref: string,
  orc: string,
  dep_ok: bool, dep: nat,
  holders_ok: bool, holders: nat,
  fully_ok: bool, fully: nat,
  unins_ok: bool, unins: nat,
  insured_ok: bool, insured: nat,
  uninsured_ok: bool, uninsured: nat
)

datatype Art = Art(
  supplied: bool,
  fully_ok: bool, fully: nat,
  unins_ok: bool, unins: nat,
  insured_ok: bool, insured: nat,
  uninsured_ok: bool, uninsured: nat
)

// ---- kernel field names and fixed text ----

const F_ORC: string := "ownership_right_and_capacity"
const F_DEP: string := "deposit_account_count"
const F_HOLD: string := "distinct_account_holder_count"
const F_FULLY: string := "fully_insured_account_count"
const F_UNINS: string := "accounts_with_uninsured_deposits_count"
const F_INSURED: string := "insured_minor_units"
const F_UNINSURED: string := "uninsured_minor_units"

const GATE_REVIEW: string := "review_required"
const GATE_ESCALATE: string := "escalate"
const GATE_PASS: string := "auto_pass"
const STATE_RAN: string := "ran"
const STATE_DID_NOT_RUN: string := "did_not_run"

const REASON_NO_ART507: string := "no_art507_result_supplied: the file's totals cannot be reconciled without a tied art-507-determine-deposit-insurance-coverage recompute result."
const REASON_UNCONFIRMABLE: string := "The supplied art-507 result is missing or carries a malformed value for this field, so the tie-out cannot be confirmed. An unconfirmable tie-out is reported as a mismatch, never as a pass."
const REASON_TIE_MISMATCH: string := "The file's declared total for this field does not equal the tied art-507 recompute."

const FLAG_NO_ART: string := "FDIC370FILE_NO_ART507_RESULT_SUPPLIED"
const FLAG_STRUCT: string := "FDIC370FILE_STRUCTURE_ERRORS_PRESENT"
const FLAG_MISMATCH: string := "FDIC370FILE_TOTALS_MISMATCH"
const FLAG_PASS: string := "FDIC370FILE_CONFORMS_AND_TOTALS_TIE_OUT"
const FLAG_ALL_ROWS: string := "FDIC370FILE_ALL_ROWS_CONFORM"
const FLAG_NO_ROWS: string := "FDIC370FILE_NO_ROWS_SUPPLIED"

const NO_RULE_TABLE: string := "Ownership right and capacity codes on each file row are opaque strings, used only to detect a code repeated across rows. Nothing in this computation branches on the text of a code, and no table of part 330 ownership categories or allowance rules is held here."
const F8_CAVEAT: string := "Small-buyer caveat carried forward from art-507: the population this reconciliation currently covers is zero institutions in the revenue-kanban sense. This validator is specified and shipped anyway because it is cheap and completes art-507 into the certification evidence pack."
const BOUNDARY: string := "This validates the shape of a supplied 12 CFR part 370 output file against the section 370.10 record layout and ties the file's declared totals to a supplied art-507-determine-deposit-insurance-coverage recompute. It is not a filing, it does not produce the section 370.10 submission format, it carries no claim that the FDIC would accept the file, and it offers no deposit insurance advice. Whether coverage is correct for any particular depositor is decided under 12 CFR part 330 by the institution and its counsel, never here."
const NOTE: string := "Deterministic 12 CFR part 370 output-file shape validator and totals reconciler. Single-run and stateless: it holds no records, runs on no schedule, and retains nothing. It validates the file's own declared rows against the section 370.10 record layout and ties the file's totals to a supplied art-507 recompute, reporting a shape defect and a totals mismatch as two separate, never-merged findings. It holds no part 330 rule table and is not a filing."
const TIE_OUT_OK_TEXT: string := "The file's totals tie out exactly against the supplied art-507 recompute across every tied field."

// ---- JS String.prototype.trim over the ECMAScript whitespace set ----

// Code points: 9-13 (TAB..CR), 32, 160, 5760, 8192-8202, 8232, 8233,
// 8239, 8287, 12288, 65279.
function IsJsWs(c: char): bool {
  var x := c as int;
  x == 32 || (9 <= x <= 13) || x == 160 || x == 5760 || (8192 <= x <= 8202) || x == 8232 || x == 8233 ||
  x == 8239 || x == 8287 || x == 12288 || x == 65279
}

function {:fuel 16} TrimLeft(s: string): string
  decreases |s|
{
  if |s| > 0 && IsJsWs(s[0]) then TrimLeft(s[1..]) else s
}

function {:fuel 16} TrimRight(s: string): string
  decreases |s|
{
  if |s| > 0 && IsJsWs(s[|s| - 1]) then TrimRight(s[..|s| - 1]) else s
}

opaque function Trim(s: string): string {
  TrimRight(TrimLeft(s))
}

// str(v, fallback): trimmed string when non-empty after trim, else fallback.
function Str(v: string, fallback: string): string {
  if |Trim(v)| > 0 then Trim(v) else fallback
}

// ---- exact integer text ----

function DigitChar(d: int): char {
  if d == 0 then '0'
  else if d == 1 then '1'
  else if d == 2 then '2'
  else if d == 3 then '3'
  else if d == 4 then '4'
  else if d == 5 then '5'
  else if d == 6 then '6'
  else if d == 7 then '7'
  else if d == 8 then '8'
  else '9'
}

function {:fuel 16} NatText(n: nat): string
  decreases n
{
  if n < 10 then [DigitChar(n)]
  else NatText(n / 10) + [DigitChar(n % 10)]
}

function IntText(n: int): string {
  if n < 0 then "-" + NatText((-n) as nat) else NatText(n as nat)
}

function PluralS(n: int): string {
  if n == 1 then "" else "s"
}

function {:fuel 12} JoinComma(xs: seq<string>): string
  decreases |xs|
{
  if |xs| == 0 then ""
  else if |xs| == 1 then xs[0]
  else xs[0] + ", " + JoinComma(xs[1..])
}

// ---- as_of_date: /^\d{4}-\d{2}-\d{2}/ on the raw string, sliced to 10 chars ----

function IsDigit(c: char): bool {
  '0' <= c <= '9'
}

predicate HasIsoDatePrefix(s: string) {
  |s| >= 10 && IsDigit(s[0]) && IsDigit(s[1]) && IsDigit(s[2]) && IsDigit(s[3]) && s[4] == '-' &&
  IsDigit(s[5]) && IsDigit(s[6]) && s[7] == '-' && IsDigit(s[8]) && IsDigit(s[9])
}

function AsOfOf(s: string): MaybeStr {
  if HasIsoDatePrefix(s) then JustStr(s[0..10]) else NoStr
}

function AsOfPhrase(asOf: MaybeStr): string {
  match asOf
  case NoStr => " with no as-of date supplied"
  case JustStr(d) => " as of " + d
}

// ---- row shape classification ----

function FirstMissingField(r: Row): MaybeStr {
  if |Trim(r.orc)| == 0 then JustStr(F_ORC)
  else if !r.dep_ok then JustStr(F_DEP)
  else if !r.holders_ok then JustStr(F_HOLD)
  else if !r.fully_ok then JustStr(F_FULLY)
  else if !r.unins_ok then JustStr(F_UNINS)
  else if !r.insured_ok then JustStr(F_INSURED)
  else if !r.uninsured_ok then JustStr(F_UNINSURED)
  else NoStr
}

function MissingReason(field: string): string {
  "The row is missing or carries a malformed value for " + field + ". Section 370.10's coverage summary report requires this field on every row, and a malformed value is reported rather than coerced or dropped."
}

function DuplicateReason(orc: string, prior: string): string {
  "The ownership right and capacity code " + orc + " already appears on a conforming row (" + prior + "). Section 370.10 reports one row per code; a repeated code is a file-shape defect, never merged silently into one total."
}

datatype RowError = RowError(row_ref: string, orc: MaybeStr, missing_field: string, reason: string)
datatype ConfRow = ConfRow(row_ref: string, orc: string, dep: nat, holders: nat, fully: nat, unins: nat, insured: nat, uninsured: nat)
datatype Seen = Seen(code: string, ref: string)
datatype RowClass = Bad(err: RowError) | Good(row: ConfRow, code: string)
datatype Scan = Scan(errs: seq<RowError>, conf: seq<ConfRow>, seen: seq<Seen>)

function {:fuel 16} Lookup(seen: seq<Seen>, code: string): MaybeStr
  decreases |seen|
{
  if |seen| == 0 then NoStr
  else if seen[0].code == code then JustStr(seen[0].ref)
  else Lookup(seen[1..], code)
}

function ClassifyRow(r: Row, i: nat, seen: seq<Seen>): RowClass {
  var orc := Trim(r.orc);
  var ref := Str(r.row_ref, "ROW-" + NatText(i + 1));
  if |orc| == 0 then
    Bad(RowError(ref, NoStr, F_ORC, MissingReason(F_ORC)))
  else
    match FirstMissingField(r)
    case JustStr(f) => Bad(RowError(ref, JustStr(orc), f, MissingReason(f)))
    case NoStr =>
      match Lookup(seen, orc)
      case JustStr(prior) => Bad(RowError(ref, JustStr(orc), F_ORC, DuplicateReason(orc, prior)))
      case NoStr => Good(ConfRow(ref, orc, r.dep, r.holders, r.fully, r.unins, r.insured, r.uninsured), orc)
}

// Left-to-right scan. Every row is either one error or one conforming row;
// the first conforming occurrence of a code is remembered in seen.
opaque function {:fuel 16} ScanRows(rows: seq<Row>, i: nat, seen: seq<Seen>): Scan
  requires i <= |rows|
  decreases |rows| - i
{
  if i >= |rows| then Scan([], [], seen)
  else
    var c := ClassifyRow(rows[i], i, seen);
    if c.Bad? then
      var t := ScanRows(rows, i + 1, seen);
      Scan([c.err] + t.errs, t.conf, t.seen)
    else
      var t := ScanRows(rows, i + 1, seen + [Seen(c.code, c.row.row_ref)]);
      Scan(t.errs, [c.row] + t.conf, t.seen)
}

lemma ScanLengths(rows: seq<Row>, i: nat, seen: seq<Seen>)
  requires i <= |rows|
  ensures |ScanRows(rows, i, seen).conf| + |ScanRows(rows, i, seen).errs| == |rows| - i
  decreases |rows| - i
{
  reveal ScanRows();
  if i < |rows| {
    var c := ClassifyRow(rows[i], i, seen);
    if c.Bad? {
      ScanLengths(rows, i + 1, seen);
      var t := ScanRows(rows, i + 1, seen);
      assert ScanRows(rows, i, seen) == Scan([c.err] + t.errs, t.conf, t.seen);
    } else {
      ScanLengths(rows, i + 1, seen + [Seen(c.code, c.row.row_ref)]);
      var t := ScanRows(rows, i + 1, seen + [Seen(c.code, c.row.row_ref)]);
      assert ScanRows(rows, i, seen) == Scan(t.errs, [c.row] + t.conf, t.seen);
    }
  }
}

// ---- file totals over conforming rows only ----

datatype Totals = Totals(dep: int, holders: int, fully: int, unins: int, insured: int, uninsured: int)

opaque function {:fuel 16} TotalsOf(cs: seq<ConfRow>): Totals
  decreases |cs|
{
  if |cs| == 0 then Totals(0, 0, 0, 0, 0, 0)
  else
    var h := cs[0];
    var t := TotalsOf(cs[1..]);
    Totals(h.dep + t.dep, h.holders + t.holders, h.fully + t.fully, h.unins + t.unins, h.insured + t.insured, h.uninsured + t.uninsured)
}

// ---- reconciliation against the supplied art-507 recompute ----

datatype Mismatch = Mismatch(field: string, file_value: int, art507_value: MaybeInt, reason: string)

function CheckField(field: string, fileVal: int, ok: bool, val: nat): seq<Mismatch> {
  if !ok then [Mismatch(field, fileVal, NoInt, REASON_UNCONFIRMABLE)]
  else if fileVal != val then [Mismatch(field, fileVal, JustInt(val), REASON_TIE_MISMATCH)]
  else []
}

opaque function MismatchesOf(t: Totals, a: Art): seq<Mismatch> {
  if !a.supplied then []
  else
    CheckField(F_FULLY, t.fully, a.fully_ok, a.fully) +
    CheckField(F_UNINS, t.unins, a.unins_ok, a.unins) +
    CheckField(F_INSURED, t.insured, a.insured_ok, a.insured) +
    CheckField(F_UNINSURED, t.uninsured, a.uninsured_ok, a.uninsured)
}

// ---- decision, flags, rationale ----

function GatePolicyOf(supplied: bool, errCount: int, mmCount: int): MaybeStr {
  if !supplied then NoStr
  else if errCount > 0 then JustStr(GATE_REVIEW)
  else if mmCount > 0 then JustStr(GATE_ESCALATE)
  else JustStr(GATE_PASS)
}

function ExecStateOf(supplied: bool): string {
  if supplied then STATE_RAN else STATE_DID_NOT_RUN
}

function DecisionReasonOf(supplied: bool): MaybeStr {
  if supplied then NoStr else JustStr(REASON_NO_ART507)
}

opaque function FlagsOf(supplied: bool, errCount: int, mmCount: int, rowCount: int): seq<string> {
  var main := if !supplied then [FLAG_NO_ART]
    else if errCount > 0 then [FLAG_STRUCT]
    else if mmCount > 0 then [FLAG_MISMATCH]
    else [FLAG_PASS];
  if errCount == 0 && rowCount > 0 then main + [FLAG_ALL_ROWS]
  else if rowCount == 0 then main + [FLAG_NO_ROWS]
  else main
}

function ErrLabel(e: RowError): string {
  e.row_ref + " (" + e.missing_field + ")"
}

function {:fuel 12} ErrLabels(es: seq<RowError>): seq<string>
  decreases |es|
{
  if |es| == 0 then [] else [ErrLabel(es[0])] + ErrLabels(es[1..])
}

function MaybeIntText(v: MaybeInt): string {
  match v
  case NoInt => "null"
  case JustInt(n) => IntText(n)
}

function MismatchLabel(m: Mismatch): string {
  m.field + " (file " + IntText(m.file_value) + ", art-507 " + MaybeIntText(m.art507_value) + ")"
}

function {:fuel 12} MismatchLabels(ms: seq<Mismatch>): seq<string>
  decreases |ms|
{
  if |ms| == 0 then [] else [MismatchLabel(ms[0])] + MismatchLabels(ms[1..])
}

opaque function RationaleOf(inst: string, asOf: MaybeStr, suppliedCount: int, confCount: int, errs: seq<RowError>, supplied: bool, mm: seq<Mismatch>): seq<string> {
  var first := "Part 370 output file validation for institution reference " + inst + AsOfPhrase(asOf) + ", over " + IntText(suppliedCount) + " supplied file row" + PluralS(suppliedCount) + ".";
  var second := if |errs| == 0 then
      "Every supplied row conforms to the section 370.10 coverage summary report layout: " + IntText(confCount) + " row" + PluralS(confCount) + " carried every required field and no ownership right and capacity code repeated."
    else
      IntText(|errs|) + " row" + PluralS(|errs|) + " did not conform and " + (if |errs| == 1 then "is" else "are") + " excluded from the file totals, each with the defect named: " + JoinComma(ErrLabels(errs)) + ".";
  var third := if !supplied then REASON_NO_ART507
    else if |mm| == 0 then TIE_OUT_OK_TEXT
    else IntText(|mm|) + " tied field" + PluralS(|mm|) + " did not reconcile against the supplied art-507 recompute, reported individually rather than netted: " + JoinComma(MismatchLabels(mm)) + ".";
  [first, second, third, NO_RULE_TABLE, F8_CAVEAT, BOUNDARY]
}

datatype ArtOut = ArtOut(fully: MaybeInt, unins: MaybeInt, insured: MaybeInt, uninsured: MaybeInt)

function SlotMaybe(ok: bool, v: nat): MaybeInt {
  if ok then JustInt(v) else NoInt
}

function ArtOutOf(a: Art): ArtOut {
  if !a.supplied then ArtOut(NoInt, NoInt, NoInt, NoInt)
  else ArtOut(SlotMaybe(a.fully_ok, a.fully), SlotMaybe(a.unins_ok, a.unins), SlotMaybe(a.insured_ok, a.insured), SlotMaybe(a.uninsured_ok, a.uninsured))
}

datatype Out = Out(
  as_of_date: MaybeStr,
  institution_ref: string,
  file_totals: Totals,
  file_structure_errors: seq<RowError>,
  conforming_row_count: int,
  supplied_row_count: int,
  art507_supplied: bool,
  art507_result: ArtOut,
  mismatches: seq<Mismatch>,
  totals_mismatch: bool,
  gate_policy: MaybeStr,
  execution_state: string,
  decision_reason: MaybeStr,
  flags: seq<string>,
  rationale: seq<string>,
  ownership_code_handling: string,
  small_buyer_caveat: string,
  boundary: string,
  note: string
)

// Facts about the opaque helpers, so TwinCompute never unfolds them.
lemma TotalsEmpty(cs: seq<ConfRow>)
  ensures |cs| == 0 ==> TotalsOf(cs) == Totals(0, 0, 0, 0, 0, 0)
{
  reveal TotalsOf();
}

lemma MismatchFacts(t: Totals, a: Art)
  ensures |MismatchesOf(t, a)| <= 4
  ensures !a.supplied ==> |MismatchesOf(t, a)| == 0
  ensures a.supplied ==> (|MismatchesOf(t, a)| == 0 <==> a.fully_ok && a.unins_ok && a.insured_ok && a.uninsured_ok && a.fully == t.fully && a.unins == t.unins && a.insured == t.insured && a.uninsured == t.uninsured)
{
  reveal MismatchesOf();
}

lemma FlagsNonEmpty(supplied: bool, errCount: int, mmCount: int, rowCount: int)
  ensures |FlagsOf(supplied, errCount, mmCount, rowCount)| >= 1
{
  reveal FlagsOf();
}

lemma RationaleSix(inst: string, asOf: MaybeStr, suppliedCount: int, confCount: int, errs: seq<RowError>, supplied: bool, mm: seq<Mismatch>)
  ensures |RationaleOf(inst, asOf, suppliedCount, confCount, errs, supplied, mm)| == 6
{
  reveal RationaleOf();
}

method TwinCompute(instRaw: string, asOfRaw: string, rows: seq<Row>, art: Art) returns (o: Out)
  ensures o.supplied_row_count == |rows|
  ensures 0 <= o.conforming_row_count <= |rows|
  ensures o.conforming_row_count + |o.file_structure_errors| == o.supplied_row_count
  ensures o.as_of_date == NoStr <==> !HasIsoDatePrefix(asOfRaw)
  ensures HasIsoDatePrefix(asOfRaw) ==> o.as_of_date == JustStr(asOfRaw[0..10])
  ensures |Trim(instRaw)| == 0 ==> o.institution_ref == "UNSTATED"
  ensures |Trim(instRaw)| > 0 ==> o.institution_ref == Trim(instRaw)
  ensures o.art507_supplied == art.supplied
  ensures !art.supplied ==> o.gate_policy == NoStr && o.execution_state == STATE_DID_NOT_RUN && o.decision_reason == JustStr(REASON_NO_ART507)
  ensures !art.supplied ==> |o.mismatches| == 0 && !o.totals_mismatch
  ensures art.supplied ==> o.execution_state == STATE_RAN && o.decision_reason == NoStr
  ensures art.supplied && |o.file_structure_errors| > 0 ==> o.gate_policy == JustStr(GATE_REVIEW)
  ensures art.supplied && |o.file_structure_errors| == 0 && o.totals_mismatch ==> o.gate_policy == JustStr(GATE_ESCALATE)
  ensures art.supplied && |o.file_structure_errors| == 0 && !o.totals_mismatch ==> o.gate_policy == JustStr(GATE_PASS)
  ensures o.totals_mismatch <==> |o.mismatches| > 0
  ensures |o.mismatches| <= 4
  ensures art.supplied && art.fully_ok && art.fully != o.file_totals.fully ==> o.totals_mismatch
  ensures art.supplied && art.unins_ok && art.unins != o.file_totals.unins ==> o.totals_mismatch
  ensures art.supplied && art.insured_ok && art.insured != o.file_totals.insured ==> o.totals_mismatch
  ensures art.supplied && art.uninsured_ok && art.uninsured != o.file_totals.uninsured ==> o.totals_mismatch
  ensures art.supplied && (!art.fully_ok || !art.unins_ok || !art.insured_ok || !art.uninsured_ok) ==> o.totals_mismatch
  ensures art.supplied && art.fully_ok && art.unins_ok && art.insured_ok && art.uninsured_ok && art.fully == o.file_totals.fully && art.unins == o.file_totals.unins && art.insured == o.file_totals.insured && art.uninsured == o.file_totals.uninsured ==> !o.totals_mismatch
  ensures o.conforming_row_count == 0 ==> o.file_totals == Totals(0, 0, 0, 0, 0, 0)
  ensures |rows| == 0 ==> |o.file_structure_errors| == 0
  ensures |o.flags| >= 1
  ensures |o.rationale| == 6
{
  var inst := Str(instRaw, "UNSTATED");
  var asOf := AsOfOf(asOfRaw);
  var sc := ScanRows(rows, 0, []);
  ScanLengths(rows, 0, []);
  var conf := sc.conf;
  var errs := sc.errs;
  var t := TotalsOf(conf);
  TotalsEmpty(conf);
  var mm := MismatchesOf(t, art);
  MismatchFacts(t, art);
  var supplied := art.supplied;
  var errCount := |errs|;
  var mmCount := |mm|;
  var gate := GatePolicyOf(supplied, errCount, mmCount);
  var state := ExecStateOf(supplied);
  var reason := DecisionReasonOf(supplied);
  var flags := FlagsOf(supplied, errCount, mmCount, |rows|);
  FlagsNonEmpty(supplied, errCount, mmCount, |rows|);
  var ratio := RationaleOf(inst, asOf, |rows|, |conf|, errs, supplied, mm);
  RationaleSix(inst, asOf, |rows|, |conf|, errs, supplied, mm);
  o := Out(asOf, inst, t, errs, |conf|, |rows|, supplied, ArtOutOf(art), mm, mmCount > 0, gate, state, reason, flags, ratio, NO_RULE_TABLE, F8_CAVEAT, BOUNDARY, NOTE);
}

// Single-call wrapper: whole body is one call; no ensures of its own.
method TwinComputeFull(instRaw: string, asOfRaw: string, rows: seq<Row>, art: Art) returns (o: Out)
{
  o := TwinCompute(instRaw, asOfRaw, rows, art);
}

// ---- non-vacuous witness lemmas over concrete fixture rows ----

function CleanRow1(): Row {
  Row("FR-1", "SGL", true, 3, true, 2, true, 1, true, 2, true, 37500000, true, 10000000)
}

function CleanRow2(): Row {
  Row("FR-2", "JNT", true, 1, true, 1, true, 1, true, 0, true, 9000000, true, 0)
}

function MissingInsuredRow(): Row {
  Row("FR-1", "SGL", true, 3, true, 2, true, 1, true, 2, false, 0, true, 10000000)
}

function DuplicateRow(): Row {
  Row("", "SGL", true, 1, true, 1, true, 1, true, 0, true, 9000000, true, 0)
}

function CleanArt(): Art {
  Art(true, true, 2, true, 2, true, 46500000, true, 10000000)
}

lemma WitnessConformingRowsTieOut()
  ensures |ScanRows([CleanRow1(), CleanRow2()], 0, []).errs| == 0
  ensures |ScanRows([CleanRow1(), CleanRow2()], 0, []).conf| == 2
  ensures ScanRows([CleanRow1(), CleanRow2()], 0, []).conf[0].row_ref == "FR-1"
  ensures ScanRows([CleanRow1(), CleanRow2()], 0, []).conf[1].orc == "JNT"
  ensures TotalsOf(ScanRows([CleanRow1(), CleanRow2()], 0, []).conf) == Totals(4, 3, 2, 2, 46500000, 10000000)
  ensures |MismatchesOf(TotalsOf(ScanRows([CleanRow1(), CleanRow2()], 0, []).conf), CleanArt())| == 0
{
  reveal Trim();
  reveal ScanRows();
  reveal TotalsOf();
  reveal MismatchesOf();
}

lemma WitnessMissingFieldRow()
  ensures |ScanRows([MissingInsuredRow()], 0, []).conf| == 0
  ensures |ScanRows([MissingInsuredRow()], 0, []).errs| == 1
  ensures ScanRows([MissingInsuredRow()], 0, []).errs[0].row_ref == "FR-1"
  ensures ScanRows([MissingInsuredRow()], 0, []).errs[0].orc == JustStr("SGL")
  ensures ScanRows([MissingInsuredRow()], 0, []).errs[0].missing_field == "insured_minor_units"
  ensures TotalsOf(ScanRows([MissingInsuredRow()], 0, []).conf) == Totals(0, 0, 0, 0, 0, 0)
{
  reveal Trim();
  reveal ScanRows();
  reveal TotalsOf();
  reveal MismatchesOf();
}

lemma WitnessDuplicateCodeRow()
  ensures |ScanRows([CleanRow1(), DuplicateRow()], 0, []).conf| == 1
  ensures |ScanRows([CleanRow1(), DuplicateRow()], 0, []).errs| == 1
  ensures ScanRows([CleanRow1(), DuplicateRow()], 0, []).errs[0].row_ref == "ROW-2"
  ensures ScanRows([CleanRow1(), DuplicateRow()], 0, []).errs[0].orc == JustStr("SGL")
  ensures ScanRows([CleanRow1(), DuplicateRow()], 0, []).errs[0].missing_field == "ownership_right_and_capacity"
  ensures ScanRows([CleanRow1(), DuplicateRow()], 0, []).errs[0].reason == DuplicateReason("SGL", "FR-1")
  ensures TotalsOf(ScanRows([CleanRow1(), DuplicateRow()], 0, []).conf) == Totals(3, 2, 1, 2, 37500000, 10000000)
{
  reveal Trim();
  reveal ScanRows();
  reveal TotalsOf();
  reveal MismatchesOf();
}

lemma WitnessMalformedArtValueIsMismatch()
  ensures |MismatchesOf(Totals(4, 3, 2, 2, 46500000, 10000000), Art(true, false, 0, true, 2, true, 46500000, true, 10000000))| == 1
  ensures MismatchesOf(Totals(4, 3, 2, 2, 46500000, 10000000), Art(true, false, 0, true, 2, true, 46500000, true, 10000000))[0].art507_value == NoInt
  ensures MismatchesOf(Totals(4, 3, 2, 2, 46500000, 10000000), Art(true, false, 0, true, 2, true, 46500000, true, 10000000))[0].reason == REASON_UNCONFIRMABLE
{
  reveal Trim();
  reveal ScanRows();
  reveal TotalsOf();
  reveal MismatchesOf();
}

lemma WitnessDecisionTable()
  ensures GatePolicyOf(true, 1, 1) == JustStr(GATE_REVIEW)
  ensures GatePolicyOf(true, 0, 1) == JustStr(GATE_ESCALATE)
  ensures GatePolicyOf(true, 0, 0) == JustStr(GATE_PASS)
  ensures GatePolicyOf(false, 0, 0) == NoStr
{
}

// ---- assertion consumer ----

method AssertSpec(instRaw: string, asOfRaw: string, rows: seq<Row>, art: Art) returns (o: Out)
{
  o := TwinCompute(instRaw, asOfRaw, rows, art);
  assert o.supplied_row_count == |rows|;
  assert 0 <= o.conforming_row_count <= |rows|;
  assert o.conforming_row_count + |o.file_structure_errors| == o.supplied_row_count;
  assert o.as_of_date == NoStr <==> !HasIsoDatePrefix(asOfRaw);
  assert HasIsoDatePrefix(asOfRaw) ==> o.as_of_date == JustStr(asOfRaw[0..10]);
  assert |Trim(instRaw)| == 0 ==> o.institution_ref == "UNSTATED";
  assert |Trim(instRaw)| > 0 ==> o.institution_ref == Trim(instRaw);
  assert o.art507_supplied == art.supplied;
  assert !art.supplied ==> (o.gate_policy == NoStr && o.execution_state == STATE_DID_NOT_RUN && o.decision_reason == JustStr(REASON_NO_ART507));
  assert !art.supplied ==> (|o.mismatches| == 0 && !o.totals_mismatch);
  assert art.supplied ==> (o.execution_state == STATE_RAN && o.decision_reason == NoStr);
  assert art.supplied && |o.file_structure_errors| > 0 ==> o.gate_policy == JustStr(GATE_REVIEW);
  assert art.supplied && |o.file_structure_errors| == 0 && o.totals_mismatch ==> o.gate_policy == JustStr(GATE_ESCALATE);
  assert art.supplied && |o.file_structure_errors| == 0 && !o.totals_mismatch ==> o.gate_policy == JustStr(GATE_PASS);
  assert o.totals_mismatch <==> |o.mismatches| > 0;
  assert |o.mismatches| <= 4;
  assert art.supplied && art.fully_ok && art.fully != o.file_totals.fully ==> o.totals_mismatch;
  assert art.supplied && art.unins_ok && art.unins != o.file_totals.unins ==> o.totals_mismatch;
  assert art.supplied && art.insured_ok && art.insured != o.file_totals.insured ==> o.totals_mismatch;
  assert art.supplied && art.uninsured_ok && art.uninsured != o.file_totals.uninsured ==> o.totals_mismatch;
  assert art.supplied && (!art.fully_ok || !art.unins_ok || !art.insured_ok || !art.uninsured_ok) ==> o.totals_mismatch;
  assert art.supplied && art.fully_ok && art.unins_ok && art.insured_ok && art.uninsured_ok && art.fully == o.file_totals.fully && art.unins == o.file_totals.unins && art.insured == o.file_totals.insured && art.uninsured == o.file_totals.uninsured ==> !o.totals_mismatch;
  assert o.conforming_row_count == 0 ==> o.file_totals == Totals(0, 0, 0, 0, 0, 0);
  assert |rows| == 0 ==> |o.file_structure_errors| == 0;
  assert |o.flags| >= 1;
  assert |o.rationale| == 6;
}

method WitnessCleanRun() returns (o: Out)
  ensures o.supplied_row_count == 2
  ensures o.as_of_date == JustStr("2026-06-30")
  ensures o.institution_ref == "IDI-SYNTH-0001"
  ensures o.art507_supplied
  ensures o.execution_state == STATE_RAN
{
  reveal Trim();
  var rows := [CleanRow1(), CleanRow2()];
  o := TwinCompute("IDI-SYNTH-0001", "2026-06-30", rows, CleanArt());
}
