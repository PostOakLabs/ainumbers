// Model of the output_payload for the subledger-to-GL tie-out recompute tool.
// Raw inputs arrive as a tagged JSON tree; every default, type test, trim,
// mapping lookup, per-account sum, delta, display string, rejection record,
// verdict and rationale sentence is decided here. Amounts are exact integers
// in minor units. Only output_payload is modelled; the compliance flag list
// is outside it.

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

datatype OptStr = NoStr | SomeStr(s: seq<char>)
datatype ModeK = ModeNone | ModeSingle | ModeDiff
datatype AmtRes = AmtOk(v: int) | AmtBad(r: Rej)
datatype SIRes = SIOk(v: int) | SINo
datatype LookRes = LookNone | LookFound(value: seq<char>)

datatype Rej = Rej(loc: seq<char>, reason: seq<char>, supplied: JVal)
datatype MEntry = MEntry(key: seq<char>, value: seq<char>)
datatype LedgerRow = LedgerRow(idx: int, hasProd: bool, prod: seq<char>, amt: int)
datatype LedgerNorm = LedgerNorm(rows: seq<LedgerRow>, rej: seq<Rej>)
datatype LedgerStepRes = LedgerStepRes(row: LedgerRow, rej: seq<Rej>)
datatype MapNorm = MapNorm(entries: seq<MEntry>, valid: bool, rej: seq<Rej>)
datatype MapStep = MapStep(entries: seq<MEntry>, any: bool, rej: seq<Rej>)
datatype ReportedNorm = ReportedNorm(buckets: seq<Bucket>, present: bool, rej: seq<Rej>)
datatype SumRes = SumRes(buckets: seq<Bucket>, mapped: int, rej: seq<Rej>)
datatype Bucket = Bucket(code: seq<char>, total: int)

datatype SingleTotal = SingleTotal(code: seq<char>, total: int, disp: seq<char>)
datatype RepTotal = RepTotal(code: seq<char>, total: int, disp: seq<char>)
datatype SingleDelta = SingleDelta(code: seq<char>, c: int, cdisp: seq<char>, r: int, rdisp: seq<char>, delta: int, ddisp: seq<char>, agrees: bool)
datatype DiffTotal = DiffTotal(code: seq<char>, total: int, disp: seq<char>)
datatype DiffDelta = DiffDelta(code: seq<char>, a: int, adisp: seq<char>, b: int, bdisp: seq<char>, delta: int, ddisp: seq<char>, agrees: bool)

datatype SourceOut = SourceOut(lbl: seq<char>, mapping: seq<MEntry>, ledgerCount: int, mappedCount: int, totals: seq<DiffTotal>)
datatype SingleOut = SingleOut(mapping: seq<MEntry>, ledgerCount: int, mappedCount: int, computed: seq<SingleTotal>, reportedSupplied: bool, reported: seq<RepTotal>, deltas: seq<SingleDelta>, basis: seq<char>)
datatype DiffOut = DiffOut(srcA: SourceOut, srcB: SourceOut, deltas: seq<DiffDelta>, basis: seq<char>)
datatype OptSingle = NoSingle | SomeSingle(s: SingleOut)
datatype OptDiff = NoDiff | SomeDiff(d: DiffOut)
datatype NotP = NotP(item: seq<char>, detail: seq<char>)
datatype JTask = TVal(j: JVal) | TJoin(items: seq<JVal>, idx: nat, acc: seq<char>)

datatype Out = Out(
  mode: OptStr,
  periodLabel: seq<char>,
  currency: seq<char>,
  minorUnitExponent: int,
  singleSource: OptSingle,
  diffSources: OptDiff,
  verdict: seq<char>,
  indeterminateReason: OptStr,
  rejectedInputs: seq<Rej>,
  citationsEmpty: bool,
  rationale: seq<seq<char>>,
  notProven: seq<NotP>,
  fence: seq<char>,
  note: seq<char>,
  outOfDomain: bool)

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

function IsObjVal(j: JVal): bool {
  match j
  case JObj(_) => true
  case _ => false
}

function IsArrVal(j: JVal): bool {
  match j
  case JArr(_) => true
  case _ => false
}

function StrVal(j: JVal): seq<char> {
  match j
  case JStr(s) => s
  case _ => ""
}

function HasExotic(j: JVal): bool
  decreases j
{
  match j
  case JExotic => true
  case JArr(items) => exists i :: 0 <= i < |items| && HasExotic(items[i])
  case JObj(fs) => exists i :: 0 <= i < |fs| && HasExotic(fs[i].value)
  case _ => false
}

function ProtoNames(): seq<seq<char>> {
  ["__proto__", "constructor", "toString", "valueOf", "hasOwnProperty", "isPrototypeOf",
   "propertyIsEnumerable", "toLocaleString", "__defineGetter__", "__defineSetter__",
   "__lookupGetter__", "__lookupSetter__"]
}

function HasProto(j: JVal): bool
  decreases j
{
  match j
  case JStr(s) => s in ProtoNames()
  case JArr(items) => exists i :: 0 <= i < |items| && HasProto(items[i])
  case JObj(fs) => exists i :: 0 <= i < |fs| && (fs[i].key in ProtoNames() || HasProto(fs[i].value))
  case _ => false
}

function HasNonAscii(s: seq<char>): bool
  decreases |s|
{
  if |s| == 0 then false
  else (s[0] as int) >= 128 || HasNonAscii(s[1..])
}

// ---- JavaScript string primitives ----------------------------------------

function IsDigitC(c: char): bool {
  var u := c as int;
  48 <= u && u <= 57
}

function IsJsSpace(c: char): bool {
  var u := c as int;
  (9 <= u && u <= 13) || u == 32 || u == 160 || u == 5760 ||
  (8192 <= u && u <= 8202) || u == 8232 || u == 8233 || u == 8239 ||
  u == 8287 || u == 12288 || u == 65279
}

function SkipStart(s: seq<char>, i: nat): nat
  requires i <= |s|
  ensures i <= SkipStart(s, i) <= |s|
  decreases |s| - i
{
  if i < |s| && IsJsSpace(s[i]) then SkipStart(s, i + 1) else i
}

function SkipEnd(s: seq<char>, lo: nat, j: nat): nat
  requires lo <= j <= |s|
  ensures lo <= SkipEnd(s, lo, j) <= j
  decreases j - lo
{
  if j > lo && IsJsSpace(s[j - 1]) then SkipEnd(s, lo, j - 1) else j
}

function Trim(s: seq<char>): seq<char> {
  var lo := SkipStart(s, 0);
  s[lo..SkipEnd(s, lo, |s|)]
}

function UpperChar(c: char): char {
  var u := c as int;
  if 97 <= u && u <= 122 then (u - 32) as char else c
}

function ToUpperStr(s: seq<char>): seq<char>
  decreases |s|
{
  if |s| == 0 then ""
  else [UpperChar(s[0])] + ToUpperStr(s[1..])
}

function IsNonEmptyStr(j: JVal): bool {
  match j
  case JStr(s) => |Trim(s)| > 0
  case _ => false
}

function DigitChar(d: int): char
  requires 0 <= d && d < 10
{
  (('0' as int) + d) as char
}

function Digits(n: nat): seq<char>
  decreases n
{
  if n < 10 then [DigitChar(n as int)]
  else Digits(n / 10) + [DigitChar((n % 10) as int)]
}

function IntToStr(i: int): seq<char> {
  if i < 0 then "-" + Digits((-i) as nat) else Digits(i as nat)
}

function Pad2(f: int): seq<char>
  requires 0 <= f && f < 100
{
  if f < 10 then "0" + Digits(f as nat) else Digits(f as nat)
}

function Display(minor: int): seq<char> {
  if minor < 0 then
    var a := (-minor) as nat;
    "-" + Digits(a / 100) + "." + Pad2((a % 100) as int)
  else
    var a := minor as nat;
    Digits(a / 100) + "." + Pad2((a % 100) as int)
}

// ---- JavaScript String(v) for supplied rejection values ------------------

function JsStrT(t: JTask, fuel: nat): seq<char>
  decreases fuel
{
  if fuel == 0 then ""
  else match t
  case TVal(j) =>
    (match j
     case JUndef => "undefined"
     case JNull => "null"
     case JBool(b) => if b then "true" else "false"
     case JNum(x) => x
     case JStr(s) => s
     case JExotic => "[object Object]"
     case JObj(_) => "[object Object]"
     case JArr(items) => JsStrT(TJoin(items, 0, ""), fuel - 1))
  case TJoin(items, i, acc) =>
    if i >= |items| then acc
    else
      var es := (match items[i] case JNull => "" case JUndef => "" case _ => JsStrT(TVal(items[i]), fuel - 1));
      var sep := if i == 0 then "" else ",";
      JsStrT(TJoin(items, i + 1, acc + sep + es), fuel - 1)
}

function JsString(j: JVal): seq<char> {
  JsStrT(TVal(j), 500)
}

// ---- number and date tests ------------------------------------------------

function AllDigits(s: seq<char>, i: nat): bool
  requires i <= |s|
  decreases |s| - i
{
  if i >= |s| then true else IsDigitC(s[i]) && AllDigits(s, i + 1)
}

function ParseDigits(s: seq<char>, i: nat, acc: int): int
  requires i <= |s|
  decreases |s| - i
{
  if i >= |s| then acc else ParseDigits(s, i + 1, acc * 10 + ((s[i] as int) - 48))
}

function ParseSafeInt(t: seq<char>): SIRes {
  if |t| == 0 then SINo
  else if t[0] == '-' then
    if |t| > 1 && AllDigits(t, 1) then
      var v := ParseDigits(t, 1, 0);
      if v > 9007199254740991 then SINo else SIOk(-v)
    else SINo
  else if AllDigits(t, 0) then
    var v := ParseDigits(t, 0, 0);
    if v > 9007199254740991 then SINo else SIOk(v)
  else SINo
}

function IsDateStr(j: JVal): bool {
  match j
  case JStr(s) =>
    |s| == 10 && IsDigitC(s[0]) && IsDigitC(s[1]) && IsDigitC(s[2]) && IsDigitC(s[3]) &&
    s[4] == '-' && IsDigitC(s[5]) && IsDigitC(s[6]) && s[7] == '-' && IsDigitC(s[8]) && IsDigitC(s[9])
  case _ => false
}

function AmountOf(v: JVal, where: seq<char>): AmtRes {
  match v
  case JUndef => AmtBad(Rej(where, "absent", JNull))
  case JNull => AmtBad(Rej(where, "absent", JNull))
  case JNum(t) =>
    (match ParseSafeInt(t)
     case SIOk(x) => AmtOk(x)
     case SINo =>
       if t == "NaN" || t == "Infinity" || t == "-Infinity"
       then AmtBad(Rej(where, "not a safe integer number of minor units", JStr(t)))
       else AmtBad(Rej(where, "not a safe integer number of minor units", JNum(t))))
  case JStr(s) =>
    if |s| == 0 then AmtBad(Rej(where, "absent", JNull))
    else AmtBad(Rej(where, "expected an integer number of minor units, got string", JStr(s)))
  case JBool(b) => AmtBad(Rej(where, "expected an integer number of minor units, got boolean", JStr(if b then "true" else "false")))
  case JArr(_) => AmtBad(Rej(where, "expected an integer number of minor units, got object", JStr(JsString(v))))
  case JObj(_) => AmtBad(Rej(where, "expected an integer number of minor units, got object", JStr("[object Object]")))
  case JExotic => AmtBad(Rej(where, "expected an integer number of minor units, got object", JStr("[object Object]")))
}

// ---- ledger normalization -------------------------------------------------

function LedgerStepOf(raw0: JVal, prefix: seq<char>, i: int): LedgerStepRes {
  var r := if IsObjVal(raw0) then raw0 else JObj([]);
  var idxText := "[" + IntToStr(i) + "]";
  var pdx := Field(r, "post_date");
  var rejPd := if IsDateStr(pdx) then [] else [Rej(prefix + idxText + ".post_date", "absent or not YYYY-MM-DD", if pdx.JUndef? then JNull else JStr(JsString(pdx)))];
  var pcv := Field(r, "product_code");
  var pcOk := IsNonEmptyStr(pcv);
  var rejPc := if pcOk then [] else [Rej(prefix + idxText + ".product_code", "absent; row excluded from tie-out (no GL account-code lookup possible)", if pcv.JUndef? then JNull else JStr(JsString(pcv)))];
  var ar := AmountOf(Field(r, "amount"), prefix + idxText + ".amount");
  var amt := match ar case AmtOk(x) => x case AmtBad(_) => 0;
  var rejAmt := match ar case AmtBad(rj) => [rj] case AmtOk(_) => [];
  var prod := if pcOk then Trim(StrVal(pcv)) else "";
  LedgerStepRes(LedgerRow(i, pcOk, prod, amt), rejPd + rejPc + rejAmt)
}

function LedgerRows(items: seq<JVal>, prefix: seq<char>, i: int): LedgerNorm
  decreases |items|
{
  if |items| == 0 then LedgerNorm([], [])
  else
    var st := LedgerStepOf(items[0], prefix, i);
    var rest := LedgerRows(items[1..], prefix, i + 1);
    LedgerNorm([st.row] + rest.rows, st.rej + rest.rej)
}

function NormalizeLedger(raw: JVal, prefix: seq<char>): LedgerNorm {
  if IsArrVal(raw) then
    var items := match raw case JArr(x) => x case _ => [];
    LedgerRows(items, prefix, 0)
  else
    LedgerNorm([], [Rej(prefix, "absent or not an array; treated as an empty ledger", JNull)])
}

// ---- mapping normalization ------------------------------------------------

function MapFields(fs: seq<JField>, prefix: seq<char>): MapStep
  decreases |fs|
{
  if |fs| == 0 then MapStep([], false, [])
  else
    var f := fs[0];
    var rest := MapFields(fs[1..], prefix);
    if IsNonEmptyStr(f.value) then
      MapStep([MEntry(f.key, Trim(StrVal(f.value)))] + rest.entries, true, rest.rej)
    else
      MapStep(rest.entries, rest.any, [Rej(prefix + "." + f.key, "gl_account_code must be a non-empty string", if f.value.JUndef? then JNull else f.value)] + rest.rej)
}

function NormalizeMapping(raw: JVal, prefix: seq<char>): MapNorm {
  if !IsObjVal(raw) then
    MapNorm([], false, [Rej(prefix, "absent or not an object; no product_code -> gl_account_code mapping usable", JNull)])
  else
    var fs := match raw case JObj(x) => x case _ => [];
    var st := MapFields(fs, prefix);
    var rej := if !st.any && |fs| == 0 then st.rej + [Rej(prefix, "declared but empty; no product_code -> gl_account_code mapping usable", JNull)] else st.rej;
    MapNorm(st.entries, st.any, rej)
}

function MLookup(es: seq<MEntry>, key: seq<char>): LookRes
  decreases |es|
{
  if |es| == 0 then LookNone
  else if es[0].key == key then LookFound(es[0].value)
  else MLookup(es[1..], key)
}

// ---- buckets and summation ------------------------------------------------

function BGet(bs: seq<Bucket>, code: seq<char>): int
  decreases |bs|
{
  if |bs| == 0 then 0
  else if bs[0].code == code then bs[0].total
  else BGet(bs[1..], code)
}

function BAdd(bs: seq<Bucket>, code: seq<char>, amt: int): seq<Bucket>
  decreases |bs|
{
  if |bs| == 0 then [Bucket(code, amt)]
  else if bs[0].code == code then [Bucket(code, bs[0].total + amt)] + bs[1..]
  else [bs[0]] + BAdd(bs[1..], code, amt)
}

function BKeys(bs: seq<Bucket>): seq<seq<char>>
  decreases |bs|
{
  if |bs| == 0 then []
  else [bs[0].code] + BKeys(bs[1..])
}

function {:opaque} SumByAccount(rows: seq<LedgerRow>, mapping: seq<MEntry>, prefix: seq<char>): SumRes
  ensures SumByAccount(rows, mapping, prefix).mapped >= 0
  decreases |rows|
{
  if |rows| == 0 then SumRes([], 0, [])
  else
    var row := rows[0];
    var rest := SumByAccount(rows[1..], mapping, prefix);
    if !row.hasProd then SumRes(rest.buckets, rest.mapped, rest.rej)
    else
      match MLookup(mapping, row.prod)
      case LookNone =>
        SumRes(rest.buckets, rest.mapped,
          [Rej(prefix + "[" + IntToStr(row.idx) + "].product_code", "\"" + row.prod + "\" is not present in the declared gl_account_mapping; row excluded from the tie-out", JStr(row.prod))] + rest.rej)
      case LookFound(gl) =>
        SumRes(BAdd(rest.buckets, gl, row.amt), rest.mapped + 1, rest.rej)
}

// ---- reported trial balance normalization ---------------------------------

function ReportedRows(items: seq<JVal>, prefix: seq<char>, i: int): ReportedNorm
  decreases |items|
{
  if |items| == 0 then ReportedNorm([], true, [])
  else
    var rest := ReportedRows(items[1..], prefix, i + 1);
    var raw0 := items[0];
    var r := if IsObjVal(raw0) then raw0 else JObj([]);
    var cv := Field(r, "gl_account_code");
    var idxText := "[" + IntToStr(i) + "]";
    if !IsNonEmptyStr(cv) then
      ReportedNorm(rest.buckets, true,
        [Rej(prefix + idxText + ".gl_account_code", "absent; row excluded", if cv.JUndef? then JNull else JStr(JsString(cv)))] + rest.rej)
    else
      var code := Trim(StrVal(cv));
      var ar := AmountOf(Field(r, "amount_minor_units"), prefix + idxText + ".amount_minor_units");
      var amt := match ar case AmtOk(x) => x case AmtBad(_) => 0;
      var rj := match ar case AmtBad(x) => [x] case AmtOk(_) => [];
      ReportedNorm(BAdd(rest.buckets, code, amt), true, rj + rest.rej)
}

function NormalizeReported(raw: JVal, prefix: seq<char>): ReportedNorm {
  if !IsArrVal(raw) then
    ReportedNorm([], false, [Rej(prefix, "absent or not an array; treated as no reported figures supplied", JNull)])
  else
    var items := match raw case JArr(x) => x case _ => [];
    var rn := ReportedRows(items, prefix, 0);
    ReportedNorm(rn.buckets, |items| > 0, rn.rej)
}

// ---- sorting and delta construction ---------------------------------------

function JsStrLess(a: seq<char>, b: seq<char>): bool
  decreases |a| + |b|
{
  if |a| == 0 then |b| > 0
  else if |b| == 0 then false
  else if a[0] != b[0] then (a[0] as int) < (b[0] as int)
  else JsStrLess(a[1..], b[1..])
}

function InsertKey(x: seq<char>, ks: seq<seq<char>>): seq<seq<char>>
  decreases |ks|
{
  if |ks| == 0 then [x]
  else if JsStrLess(x, ks[0]) then [x] + ks
  else [ks[0]] + InsertKey(x, ks[1..])
}

function SortKeys(ks: seq<seq<char>>): seq<seq<char>>
  decreases |ks|
{
  if |ks| == 0 then []
  else InsertKey(ks[0], SortKeys(ks[1..]))
}

function UnionKeys(a: seq<seq<char>>, b: seq<seq<char>>): seq<seq<char>>
  decreases |b|
{
  if |b| == 0 then a
  else if b[0] in a then UnionKeys(a, b[1..])
  else UnionKeys(a + [b[0]], b[1..])
}

function SingleTotalsFrom(ks: seq<seq<char>>, bs: seq<Bucket>): seq<SingleTotal>
  decreases |ks|
{
  if |ks| == 0 then []
  else
    var v := BGet(bs, ks[0]);
    [SingleTotal(ks[0], v, Display(v))] + SingleTotalsFrom(ks[1..], bs)
}

function SingleTotals(bs: seq<Bucket>): seq<SingleTotal> {
  SingleTotalsFrom(SortKeys(BKeys(bs)), bs)
}

function ReportedTotalsFrom(ks: seq<seq<char>>, bs: seq<Bucket>): seq<RepTotal>
  decreases |ks|
{
  if |ks| == 0 then []
  else
    var v := BGet(bs, ks[0]);
    [RepTotal(ks[0], v, Display(v))] + ReportedTotalsFrom(ks[1..], bs)
}

function ReportedTotals(bs: seq<Bucket>): seq<RepTotal> {
  ReportedTotalsFrom(SortKeys(BKeys(bs)), bs)
}

function DiffTotalsFrom(ks: seq<seq<char>>, bs: seq<Bucket>): seq<DiffTotal>
  decreases |ks|
{
  if |ks| == 0 then []
  else
    var v := BGet(bs, ks[0]);
    [DiffTotal(ks[0], v, Display(v))] + DiffTotalsFrom(ks[1..], bs)
}

function DiffTotals(bs: seq<Bucket>): seq<DiffTotal> {
  DiffTotalsFrom(SortKeys(BKeys(bs)), bs)
}

function SingleDeltasFrom(ks: seq<seq<char>>, comp: seq<Bucket>, rep: seq<Bucket>): seq<SingleDelta>
  decreases |ks|
{
  if |ks| == 0 then []
  else
    var c := BGet(comp, ks[0]);
    var r := BGet(rep, ks[0]);
    var d := c - r;
    [SingleDelta(ks[0], c, Display(c), r, Display(r), d, Display(d), d == 0)] + SingleDeltasFrom(ks[1..], comp, rep)
}

function SingleDeltas(comp: seq<Bucket>, rep: seq<Bucket>): seq<SingleDelta> {
  SingleDeltasFrom(SortKeys(UnionKeys(BKeys(comp), BKeys(rep))), comp, rep)
}

function DiffDeltasFrom(ks: seq<seq<char>>, ta: seq<Bucket>, tb: seq<Bucket>): seq<DiffDelta>
  decreases |ks|
{
  if |ks| == 0 then []
  else
    var a := BGet(ta, ks[0]);
    var b := BGet(tb, ks[0]);
    var d := a - b;
    [DiffDelta(ks[0], a, Display(a), b, Display(b), d, Display(d), d == 0)] + DiffDeltasFrom(ks[1..], ta, tb)
}

function DiffDeltas(ta: seq<Bucket>, tb: seq<Bucket>): seq<DiffDelta> {
  DiffDeltasFrom(SortKeys(UnionKeys(BKeys(ta), BKeys(tb))), ta, tb)
}

function {:opaque} CountDisagreeSD(ds: seq<SingleDelta>): int
  ensures CountDisagreeSD(ds) >= 0
  decreases |ds|
{
  if |ds| == 0 then 0
  else (if !ds[0].agrees then 1 else 0) + CountDisagreeSD(ds[1..])
}

function {:opaque} CountDisagreeDD(ds: seq<DiffDelta>): int
  ensures CountDisagreeDD(ds) >= 0
  decreases |ds|
{
  if |ds| == 0 then 0
  else (if !ds[0].agrees then 1 else 0) + CountDisagreeDD(ds[1..])
}

// ---- input-derived component functions ------------------------------------

function ModeOf(pp: JVal): ModeK {
  var r := Field(pp, "mode");
  if IsNonEmptyStr(r) then
    var t := Trim(StrVal(r));
    if t == "single" then ModeSingle else if t == "diff" then ModeDiff else ModeNone
  else ModeNone
}

function PeriodLabel(pp: JVal): seq<char> {
  var r := Field(pp, "period_label");
  if IsNonEmptyStr(r) then Trim(StrVal(r)) else "UNSTATED"
}

function CurrencyOf(pp: JVal): seq<char> {
  var r := Field(pp, "currency");
  if IsNonEmptyStr(r) then ToUpperStr(Trim(StrVal(r))) else "USD"
}

function LabelOf(o: JVal, fb: seq<char>): seq<char> {
  var v := Field(o, "label");
  if IsNonEmptyStr(v) then Trim(StrVal(v)) else fb
}

function SLed(pp: JVal): LedgerNorm {
  NormalizeLedger(Field(pp, "ledger"), "ledger")
}

function SMap(pp: JVal): MapNorm {
  NormalizeMapping(Field(pp, "gl_account_mapping"), "gl_account_mapping")
}

function SSum(pp: JVal): SumRes {
  SumByAccount(SLed(pp).rows, SMap(pp).entries, "ledger")
}

function SRep(pp: JVal): ReportedNorm {
  NormalizeReported(Field(pp, "reported_trial_balance"), "reported_trial_balance")
}

function SDel(pp: JVal): seq<SingleDelta> {
  SingleDeltas(SSum(pp).buckets, SRep(pp).buckets)
}

function SRejOf(pp: JVal): seq<Rej> {
  SLed(pp).rej + SMap(pp).rej + SSum(pp).rej + SRep(pp).rej
}

function SVerdict(pp: JVal): seq<char> {
  if |SLed(pp).rows| == 0 || !SMap(pp).valid || SSum(pp).mapped == 0 || !SRep(pp).present then "INDETERMINATE"
  else if CountDisagreeSD(SDel(pp)) == 0 then "MATCHES" else "DIVERGES"
}

function SReason(pp: JVal): OptStr {
  if |SLed(pp).rows| == 0 then SomeStr(IndetLedger())
  else if !SMap(pp).valid then SomeStr(IndetMapping())
  else if SSum(pp).mapped == 0 then SomeStr(IndetUnmapped())
  else if !SRep(pp).present then SomeStr(IndetReported())
  else NoStr
}

function DRawA(pp: JVal): JVal { Field(pp, "source_a") }
function DRawB(pp: JVal): JVal { Field(pp, "source_b") }
function DObjA(pp: JVal): JVal { if IsObjVal(DRawA(pp)) then DRawA(pp) else JObj([]) }
function DObjB(pp: JVal): JVal { if IsObjVal(DRawB(pp)) then DRawB(pp) else JObj([]) }

function DLedA(pp: JVal): LedgerNorm {
  NormalizeLedger(Field(DObjA(pp), "ledger"), "source_a.ledger")
}
function DLedB(pp: JVal): LedgerNorm {
  NormalizeLedger(Field(DObjB(pp), "ledger"), "source_b.ledger")
}
function DMapA(pp: JVal): MapNorm {
  NormalizeMapping(Field(DObjA(pp), "gl_account_mapping"), "source_a.gl_account_mapping")
}
function DMapB(pp: JVal): MapNorm {
  NormalizeMapping(Field(DObjB(pp), "gl_account_mapping"), "source_b.gl_account_mapping")
}
function DSumA(pp: JVal): SumRes {
  SumByAccount(DLedA(pp).rows, DMapA(pp).entries, "source_a.ledger")
}
function DSumB(pp: JVal): SumRes {
  SumByAccount(DLedB(pp).rows, DMapB(pp).entries, "source_b.ledger")
}
function DDel(pp: JVal): seq<DiffDelta> {
  DiffDeltas(DSumA(pp).buckets, DSumB(pp).buckets)
}
function DRejOf(pp: JVal): seq<Rej> {
  (if !IsObjVal(DRawA(pp)) then [Rej("source_a", "absent or not an object", JNull)] else []) +
  (if !IsObjVal(DRawB(pp)) then [Rej("source_b", "absent or not an object", JNull)] else []) +
  DLedA(pp).rej + DLedB(pp).rej + DMapA(pp).rej + DMapB(pp).rej + DSumA(pp).rej + DSumB(pp).rej
}
function DVerdict(pp: JVal): seq<char> {
  if |DLedA(pp).rows| == 0 || |DLedB(pp).rows| == 0 then "INDETERMINATE"
  else if !DMapA(pp).valid || !DMapB(pp).valid then "INDETERMINATE"
  else if DSumA(pp).mapped == 0 || DSumB(pp).mapped == 0 then "INDETERMINATE"
  else if CountDisagreeDD(DDel(pp)) == 0 then "MATCHES" else "DIVERGES"
}
function DReason(pp: JVal): OptStr {
  if |DLedA(pp).rows| == 0 || |DLedB(pp).rows| == 0 then SomeStr(IndetDiffLedger())
  else if !DMapA(pp).valid || !DMapB(pp).valid then SomeStr(IndetDiffMapping())
  else if DSumA(pp).mapped == 0 || DSumB(pp).mapped == 0 then SomeStr(IndetDiffUnmapped())
  else NoStr
}

function ModeRejOf(pp: JVal): seq<Rej> {
  var mraw := Field(pp, "mode");
  [Rej("mode", ModeRejReason(), if IsNonEmptyStr(mraw) then JStr(StrVal(mraw)) else JNull)]
}

function RejectedOf(pp: JVal): seq<Rej> {
  match ModeOf(pp)
  case ModeNone => ModeRejOf(pp)
  case ModeSingle => SRejOf(pp)
  case ModeDiff => DRejOf(pp)
}

function ProtoStrRisk(j: JVal): bool {
  match j
  case JStr(s) => Trim(s) in ProtoNames()
  case _ => false
}

function ProtoLedgerRisk(raw: JVal): bool {
  match raw
  case JArr(items) => exists i :: 0 <= i < |items| && ProtoStrRisk(Field(if IsObjVal(items[i]) then items[i] else JObj([]), "product_code"))
  case _ => false
}

function ProtoMappingRisk(raw: JVal): bool {
  match raw
  case JObj(fs) => exists i :: 0 <= i < |fs| && (fs[i].key == "__proto__" || ProtoStrRisk(fs[i].value))
  case _ => false
}

function ProtoReportedRisk(raw: JVal): bool {
  match raw
  case JArr(items) => exists i :: 0 <= i < |items| && ProtoStrRisk(Field(if IsObjVal(items[i]) then items[i] else JObj([]), "gl_account_code"))
  case _ => false
}

function ProtoRiskOf(pp: JVal): bool {
  match ModeOf(pp)
  case ModeNone => false
  case ModeSingle =>
    ProtoLedgerRisk(Field(pp, "ledger")) || ProtoMappingRisk(Field(pp, "gl_account_mapping")) || ProtoReportedRisk(Field(pp, "reported_trial_balance"))
  case ModeDiff =>
    ProtoLedgerRisk(Field(DObjA(pp), "ledger")) || ProtoMappingRisk(Field(DObjA(pp), "gl_account_mapping")) ||
    ProtoLedgerRisk(Field(DObjB(pp), "ledger")) || ProtoMappingRisk(Field(DObjB(pp), "gl_account_mapping"))
}

function OutOfDomain(pp: JVal): bool {
  var cr := Field(pp, "currency");
  HasExotic(pp) || ProtoRiskOf(pp) || (match cr case JStr(s) => HasNonAscii(s) case _ => false)
}

// ---- constant text --------------------------------------------------------

function ModeNoneReason(): seq<char> {
  "mode was not declared, or was not one of \"single\" or \"diff\"; no recompute is possible without it."
}
function ModeRejReason(): seq<char> {
  "absent or not one of single, diff; no recompute is possible without a declared mode"
}
function IndetLedger(): seq<char> {
  "No usable ledger rows were supplied, so no GL account-code totals could be recomputed."
}
function IndetMapping(): seq<char> {
  "No usable product_code -> gl_account_code mapping was declared, so no ledger row could be attributed to a GL account."
}
function IndetUnmapped(): seq<char> {
  "None of the supplied ledger rows' product_code values matched an entry in the declared gl_account_mapping."
}
function IndetReported(): seq<char> {
  "No reported trial-balance figures were supplied, so the recomputed totals have nothing to tie out against."
}
function IndetDiffLedger(): seq<char> {
  "One or both sources supplied no usable ledger rows, so no conversion-balancing diff could be recomputed."
}
function IndetDiffMapping(): seq<char> {
  "One or both sources declared no usable product_code -> gl_account_code mapping."
}
function IndetDiffUnmapped(): seq<char> {
  "One or both sources had no ledger row whose product_code matched its own declared gl_account_mapping."
}
function BasisSingle(): seq<char> {
  "The computed side of every account-code row is derived here by summing the supplied ledger rows under the declared product_code -> gl_account_code mapping. It is not read from the reported trial-balance figures."
}
function BasisDiff(): seq<char> {
  "Both sides are derived here from their own supplied ledger rows and their own declared product_code -> gl_account_code mapping. Neither side is treated as the correct figure -- a difference is reported symmetrically as a conversion-balancing finding."
}
function FinalRationale(): seq<char> {
  "This tool independently recomputes and receipts GL tie-out arithmetic given the caller's own declared chart-of-accounts mapping. It is not a core alternative, does not audit or find bugs in any vendor's system, and makes no claim of endorsement by or determination of legality or accounting-standard compliance about any core platform, mapping, or figure."
}
function Fence(): seq<char> {
  "This is an independent recompute and receipt, not a core alternative, not a vendor audit, and not an endorsement claim by any core vendor or platform. The chart-of-accounts mapping is a caller-declared input, never chosen or inferred. A divergence is an arithmetic finding, never a determination that a figure is incorrect or that funds are owed -- interpretation belongs to the caller. Diff mode asserts no correct side between the two sources compared."
}
function Note(): seq<char> {
  "Deterministic GL tie-out recomputation for one stated period, in either single-source mode (recompute vs a reported trial balance) or diff mode (two full sources diffed against each other for conversion balancing). Single-run and stateless: it holds no records, runs on no schedule, and retains nothing. It performs no core posting integration of any kind (batch, caller-pasted export only)."
}

function NotProven(): seq<NotP> {
  [NotP("Not an accounting-standard or legality determination", "This kernel recomputes GL tie-out arithmetic given the caller's own declared product_code -> gl_account_code mapping. It makes no claim about whether that mapping, the ledger, or the reported/compared figures comply with any accounting standard, GAAP treatment, or regulation."),
   NotP("Chart-of-accounts mapping is caller-asserted", "The product_code -> gl_account_code mapping is a caller-declared chart-of-accounts mapping, never inferred or independently verified against the bank's own general-ledger system by this kernel."),
   NotP("No per-core export adapter", "This kernel consumes only the Sec0 generic ledger CSV shape (mapped by the caller to the JSON fields below). It does not read any core's native export format (Episys, SilverLake, DNA, Premier, or otherwise) and makes no claim about those formats."),
   NotP("Diff mode asserts no correct side", "In diff mode, a divergence between source_a and source_b is reported symmetrically as a conversion-balancing finding. This kernel does not determine which source, if either, holds the legally or operationally correct figure."),
   NotP("Input accuracy", "The ledger rows, chart-of-accounts mapping, and reported/comparison figures are caller-supplied and asserted, not independently verified against source records.")]
}

// ---- rationale sentences --------------------------------------------------

function PluralS(n: int): seq<char> {
  if n == 1 then "" else "s"
}

function RejSentence(n: int): seq<char> {
  IntToStr(n) + " supplied value" + (if n == 1 then " was" else "s were") + " not usable and " +
  (if n == 1 then "was" else "were") + " excluded or treated as zero. Each one is named in rejected_inputs rather than silently dropped."
}

function OptStrText(o: OptStr): seq<char> {
  match o
  case SomeStr(s) => s
  case NoStr => ""
}

function SingleRationale(period: seq<char>, currency: seq<char>, nLedger: int, mapped: int, nComputed: int, nReported: int, nDeltas: int, disagree: int, verdict: seq<char>, reasonText: seq<char>): seq<seq<char>> {
  var r1 := "GL tie-out recomputed for period " + period + ", currency " + currency + ", single-source mode.";
  var r2 := IntToStr(nLedger) + " ledger row" + PluralS(nLedger) + " were supplied; " + IntToStr(mapped) + " were attributable to a GL account code under the declared product_code -> gl_account_code mapping.";
  var r3 := "Computed totals span " + IntToStr(nComputed) + " GL account code" + PluralS(nComputed) + "; reported trial-balance figures were supplied for " + IntToStr(nReported) + " account code" + PluralS(nReported) + ".";
  var r4 := if verdict == "INDETERMINATE" then "Verdict is INDETERMINATE: " + reasonText
    else if verdict == "MATCHES" then "The independently recomputed GL totals agree with the reported trial-balance figures on every one of the " + IntToStr(nDeltas) + " account code" + PluralS(nDeltas) + " compared."
    else "The independently recomputed GL totals diverge from the reported trial-balance figures on " + IntToStr(disagree) + " of " + IntToStr(nDeltas) + " account code" + PluralS(nDeltas) + ". Each divergence is listed with both figures.";
  [r1, r2, r3, r4]
}

function DiffRationale(period: seq<char>, currency: seq<char>, labelA: seq<char>, labelB: seq<char>, nA: int, mappedA: int, nB: int, mappedB: int, nDeltas: int, disagree: int, verdict: seq<char>, reasonText: seq<char>): seq<seq<char>> {
  var r1 := "GL tie-out recomputed for period " + period + ", currency " + currency + ", diff mode -- " + labelA + " versus " + labelB + ".";
  var r2 := labelA + ": " + IntToStr(nA) + " ledger row" + PluralS(nA) + " supplied, " + IntToStr(mappedA) + " attributable to a GL account code. " + labelB + ": " + IntToStr(nB) + " ledger row" + PluralS(nB) + " supplied, " + IntToStr(mappedB) + " attributable to a GL account code.";
  var r3 := "The diff spans " + IntToStr(nDeltas) + " GL account code" + PluralS(nDeltas) + " across both sources; no side is asserted correct.";
  var r4 := if verdict == "INDETERMINATE" then "Verdict is INDETERMINATE: " + reasonText
    else if verdict == "MATCHES" then labelA + " and " + labelB + " agree on every one of the " + IntToStr(nDeltas) + " account code" + PluralS(nDeltas) + " compared."
    else labelA + " and " + labelB + " diverge on " + IntToStr(disagree) + " of " + IntToStr(nDeltas) + " account code" + PluralS(nDeltas) + ". Each divergence is listed with both figures, symmetrically, with no side asserted correct.";
  [r1, r2, r3, r4]
}

function SingleRat(pp: JVal): seq<seq<char>> {
  var rej := SRejOf(pp);
  var base := SingleRationale(PeriodLabel(pp), CurrencyOf(pp), |SLed(pp).rows|, SSum(pp).mapped,
    |SingleTotals(SSum(pp).buckets)|, |ReportedTotals(SRep(pp).buckets)|, |SDel(pp)|,
    CountDisagreeSD(SDel(pp)), SVerdict(pp), OptStrText(SReason(pp)));
  var withRej := if |rej| > 0 then base + [RejSentence(|rej|)] else base;
  withRej + [FinalRationale()]
}

function DiffRat(pp: JVal): seq<seq<char>> {
  var rej := DRejOf(pp);
  var base := DiffRationale(PeriodLabel(pp), CurrencyOf(pp), LabelOf(DObjA(pp), "SOURCE_A"), LabelOf(DObjB(pp), "SOURCE_B"),
    |DLedA(pp).rows|, DSumA(pp).mapped, |DLedB(pp).rows|, DSumB(pp).mapped, |DDel(pp)|,
    CountDisagreeDD(DDel(pp)), DVerdict(pp), OptStrText(DReason(pp)));
  var withRej := if |rej| > 0 then base + [RejSentence(|rej|)] else base;
  withRej + [FinalRationale()]
}

function RationaleOf(pp: JVal): seq<seq<char>> {
  match ModeOf(pp)
  case ModeNone => ["Verdict is INDETERMINATE: " + ModeNoneReason(), RejSentence(1), FinalRationale()]
  case ModeSingle => SingleRat(pp)
  case ModeDiff => DiffRat(pp)
}

function SingleOutOf(pp: JVal): SingleOut {
  SingleOut(SMap(pp).entries, |SLed(pp).rows|, SSum(pp).mapped, SingleTotals(SSum(pp).buckets),
    SRep(pp).present, ReportedTotals(SRep(pp).buckets), SDel(pp), BasisSingle())
}

function SourceOutA(pp: JVal): SourceOut {
  SourceOut(LabelOf(DObjA(pp), "SOURCE_A"), DMapA(pp).entries, |DLedA(pp).rows|, DSumA(pp).mapped, DiffTotals(DSumA(pp).buckets))
}

function SourceOutB(pp: JVal): SourceOut {
  SourceOut(LabelOf(DObjB(pp), "SOURCE_B"), DMapB(pp).entries, |DLedB(pp).rows|, DSumB(pp).mapped, DiffTotals(DSumB(pp).buckets))
}

// ---- main computation -----------------------------------------------------

method TwinCompute(pp: JVal) returns (o: Out)
  ensures o.mode.NoStr? <==> ModeOf(pp) == ModeNone
  ensures o.mode == SomeStr("single") <==> ModeOf(pp) == ModeSingle
  ensures o.mode == SomeStr("diff") <==> ModeOf(pp) == ModeDiff
  ensures o.periodLabel == (if IsNonEmptyStr(Field(pp, "period_label")) then Trim(StrVal(Field(pp, "period_label"))) else "UNSTATED")
  ensures o.currency == (if IsNonEmptyStr(Field(pp, "currency")) then ToUpperStr(Trim(StrVal(Field(pp, "currency")))) else "USD")
  ensures o.minorUnitExponent == 2
  ensures o.verdict == "INDETERMINATE" <==> (ModeOf(pp) == ModeNone || (ModeOf(pp) == ModeSingle && (|SLed(pp).rows| == 0 || !SMap(pp).valid || SSum(pp).mapped == 0 || !SRep(pp).present)) || (ModeOf(pp) == ModeDiff && (|DLedA(pp).rows| == 0 || |DLedB(pp).rows| == 0 || !DMapA(pp).valid || !DMapB(pp).valid || DSumA(pp).mapped == 0 || DSumB(pp).mapped == 0)))
  ensures o.verdict == "MATCHES" <==> ((ModeOf(pp) == ModeSingle && |SLed(pp).rows| > 0 && SMap(pp).valid && SSum(pp).mapped > 0 && SRep(pp).present && CountDisagreeSD(SDel(pp)) == 0) || (ModeOf(pp) == ModeDiff && |DLedA(pp).rows| > 0 && |DLedB(pp).rows| > 0 && DMapA(pp).valid && DMapB(pp).valid && DSumA(pp).mapped > 0 && DSumB(pp).mapped > 0 && CountDisagreeDD(DDel(pp)) == 0))
  ensures o.verdict == "DIVERGES" <==> ((ModeOf(pp) == ModeSingle && |SLed(pp).rows| > 0 && SMap(pp).valid && SSum(pp).mapped > 0 && SRep(pp).present && CountDisagreeSD(SDel(pp)) > 0) || (ModeOf(pp) == ModeDiff && |DLedA(pp).rows| > 0 && |DLedB(pp).rows| > 0 && DMapA(pp).valid && DMapB(pp).valid && DSumA(pp).mapped > 0 && DSumB(pp).mapped > 0 && CountDisagreeDD(DDel(pp)) > 0))
  ensures o.indeterminateReason == SomeStr(ModeNoneReason()) <==> ModeOf(pp) == ModeNone
  ensures o.indeterminateReason == SomeStr(IndetLedger()) <==> (ModeOf(pp) == ModeSingle && |SLed(pp).rows| == 0)
  ensures o.indeterminateReason == SomeStr(IndetMapping()) <==> (ModeOf(pp) == ModeSingle && |SLed(pp).rows| > 0 && !SMap(pp).valid)
  ensures o.indeterminateReason == SomeStr(IndetUnmapped()) <==> (ModeOf(pp) == ModeSingle && |SLed(pp).rows| > 0 && SMap(pp).valid && SSum(pp).mapped == 0)
  ensures o.indeterminateReason == SomeStr(IndetReported()) <==> (ModeOf(pp) == ModeSingle && |SLed(pp).rows| > 0 && SMap(pp).valid && SSum(pp).mapped > 0 && !SRep(pp).present)
  ensures o.indeterminateReason == SomeStr(IndetDiffLedger()) <==> (ModeOf(pp) == ModeDiff && (|DLedA(pp).rows| == 0 || |DLedB(pp).rows| == 0))
  ensures o.indeterminateReason == SomeStr(IndetDiffMapping()) <==> (ModeOf(pp) == ModeDiff && |DLedA(pp).rows| > 0 && |DLedB(pp).rows| > 0 && (!DMapA(pp).valid || !DMapB(pp).valid))
  ensures o.indeterminateReason == SomeStr(IndetDiffUnmapped()) <==> (ModeOf(pp) == ModeDiff && |DLedA(pp).rows| > 0 && |DLedB(pp).rows| > 0 && DMapA(pp).valid && DMapB(pp).valid && (DSumA(pp).mapped == 0 || DSumB(pp).mapped == 0))
  ensures o.indeterminateReason.NoStr? <==> (o.verdict == "MATCHES" || o.verdict == "DIVERGES")
  ensures o.singleSource.SomeSingle? <==> ModeOf(pp) == ModeSingle
  ensures ModeOf(pp) == ModeSingle ==> o.singleSource.s.mapping == SMap(pp).entries
  ensures ModeOf(pp) == ModeSingle ==> o.singleSource.s.ledgerCount == |SLed(pp).rows|
  ensures ModeOf(pp) == ModeSingle ==> o.singleSource.s.mappedCount == SSum(pp).mapped
  ensures ModeOf(pp) == ModeSingle ==> o.singleSource.s.computed == SingleTotals(SSum(pp).buckets)
  ensures ModeOf(pp) == ModeSingle ==> o.singleSource.s.reportedSupplied == SRep(pp).present
  ensures ModeOf(pp) == ModeSingle ==> o.singleSource.s.reported == ReportedTotals(SRep(pp).buckets)
  ensures ModeOf(pp) == ModeSingle ==> o.singleSource.s.deltas == SDel(pp)
  ensures ModeOf(pp) == ModeSingle ==> o.singleSource.s.basis == BasisSingle()
  ensures o.diffSources.SomeDiff? <==> ModeOf(pp) == ModeDiff
  ensures ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcA.lbl == LabelOf(DObjA(pp), "SOURCE_A")
  ensures ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcA.mapping == DMapA(pp).entries
  ensures ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcA.ledgerCount == |DLedA(pp).rows|
  ensures ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcA.mappedCount == DSumA(pp).mapped
  ensures ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcA.totals == DiffTotals(DSumA(pp).buckets)
  ensures ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcB.lbl == LabelOf(DObjB(pp), "SOURCE_B")
  ensures ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcB.mapping == DMapB(pp).entries
  ensures ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcB.ledgerCount == |DLedB(pp).rows|
  ensures ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcB.mappedCount == DSumB(pp).mapped
  ensures ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcB.totals == DiffTotals(DSumB(pp).buckets)
  ensures ModeOf(pp) == ModeDiff ==> o.diffSources.d.deltas == DDel(pp)
  ensures ModeOf(pp) == ModeDiff ==> o.diffSources.d.basis == BasisDiff()
  ensures o.rejectedInputs == RejectedOf(pp)
  ensures o.citationsEmpty
  ensures o.rationale == RationaleOf(pp)
  ensures o.notProven == NotProven()
  ensures o.fence == Fence()
  ensures o.note == Note()
  ensures o.outOfDomain == OutOfDomain(pp)
{
  var m := ModeOf(pp);
  assert "INDETERMINATE" != "MATCHES" && "INDETERMINATE" != "DIVERGES" && "MATCHES" != "DIVERGES";
  assert ModeNoneReason() != IndetLedger() && ModeNoneReason() != IndetMapping() && ModeNoneReason() != IndetUnmapped() && ModeNoneReason() != IndetReported() && ModeNoneReason() != IndetDiffLedger() && ModeNoneReason() != IndetDiffMapping() && ModeNoneReason() != IndetDiffUnmapped();
  assert IndetLedger() != IndetMapping() && IndetLedger() != IndetUnmapped() && IndetLedger() != IndetReported() && IndetLedger() != IndetDiffLedger() && IndetLedger() != IndetDiffMapping() && IndetLedger() != IndetDiffUnmapped();
  assert IndetMapping() != IndetUnmapped() && IndetMapping() != IndetReported() && IndetMapping() != IndetDiffLedger() && IndetMapping() != IndetDiffMapping() && IndetMapping() != IndetDiffUnmapped();
  assert IndetUnmapped() != IndetReported() && IndetUnmapped() != IndetDiffLedger() && IndetUnmapped() != IndetDiffMapping() && IndetUnmapped() != IndetDiffUnmapped();
  assert IndetReported() != IndetDiffLedger() && IndetReported() != IndetDiffMapping() && IndetReported() != IndetDiffUnmapped();
  assert IndetDiffLedger() != IndetDiffMapping() && IndetDiffLedger() != IndetDiffUnmapped() && IndetDiffMapping() != IndetDiffUnmapped();
  if m == ModeNone {
    o := Out(NoStr, PeriodLabel(pp), CurrencyOf(pp), 2, NoSingle, NoDiff, "INDETERMINATE",
      SomeStr(ModeNoneReason()), ModeRejOf(pp), true, RationaleOf(pp), NotProven(), Fence(), Note(), OutOfDomain(pp));
  } else if m == ModeSingle {
    var led := SLed(pp);
    var mp := SMap(pp);
    var sm := SSum(pp);
    var rp := SRep(pp);
    var del := SDel(pp);
    var dis := CountDisagreeSD(del);
    var verdict: seq<char>;
    var reason: OptStr;
    if |led.rows| == 0 {
      verdict := "INDETERMINATE"; reason := SomeStr(IndetLedger());
    } else if !mp.valid {
      verdict := "INDETERMINATE"; reason := SomeStr(IndetMapping());
    } else if sm.mapped == 0 {
      verdict := "INDETERMINATE"; reason := SomeStr(IndetUnmapped());
    } else if !rp.present {
      verdict := "INDETERMINATE"; reason := SomeStr(IndetReported());
    } else if dis == 0 {
      verdict := "MATCHES"; reason := NoStr;
    } else {
      verdict := "DIVERGES"; reason := NoStr;
    }
    var rej := SRejOf(pp);
    var rat := SingleRat(pp);
    assert rp.present == SRep(pp).present;
    assert dis == CountDisagreeSD(SDel(pp));
    assert sm.mapped == SSum(pp).mapped;
    assert mp.valid == SMap(pp).valid;
    assert |led.rows| == |SLed(pp).rows|;
    assert (ModeOf(pp) == ModeSingle && |SLed(pp).rows| > 0 && SMap(pp).valid && SSum(pp).mapped > 0 && SRep(pp).present && CountDisagreeSD(SDel(pp)) == 0) ==> verdict == "MATCHES";
    assert verdict == "MATCHES" ==> (ModeOf(pp) == ModeSingle && |SLed(pp).rows| > 0 && SMap(pp).valid && SSum(pp).mapped > 0 && SRep(pp).present && CountDisagreeSD(SDel(pp)) == 0);
    assert (ModeOf(pp) == ModeSingle && |SLed(pp).rows| > 0 && SMap(pp).valid && SSum(pp).mapped > 0 && SRep(pp).present && CountDisagreeSD(SDel(pp)) > 0) ==> verdict == "DIVERGES";
    assert verdict == "DIVERGES" ==> (ModeOf(pp) == ModeSingle && |SLed(pp).rows| > 0 && SMap(pp).valid && SSum(pp).mapped > 0 && SRep(pp).present && CountDisagreeSD(SDel(pp)) > 0);
    assert (ModeOf(pp) == ModeSingle && |SLed(pp).rows| > 0 && SMap(pp).valid && SSum(pp).mapped > 0 && !SRep(pp).present) ==> reason == SomeStr(IndetReported());
    assert reason == SomeStr(IndetReported()) ==> (ModeOf(pp) == ModeSingle && |SLed(pp).rows| > 0 && SMap(pp).valid && SSum(pp).mapped > 0 && !SRep(pp).present);
    o := Out(SomeStr("single"), PeriodLabel(pp), CurrencyOf(pp), 2,
      SomeSingle(SingleOut(mp.entries, |led.rows|, sm.mapped, SingleTotals(sm.buckets), rp.present, ReportedTotals(rp.buckets), del, BasisSingle())),
      NoDiff, verdict, reason, rej, true, rat, NotProven(), Fence(), Note(), OutOfDomain(pp));
  } else {
    var ledA := DLedA(pp);
    var ledB := DLedB(pp);
    var mpA := DMapA(pp);
    var mpB := DMapB(pp);
    var smA := DSumA(pp);
    var smB := DSumB(pp);
    var del := DDel(pp);
    var dis := CountDisagreeDD(del);
    var verdict: seq<char>;
    var reason: OptStr;
    if |ledA.rows| == 0 || |ledB.rows| == 0 {
      verdict := "INDETERMINATE"; reason := SomeStr(IndetDiffLedger());
    } else if !mpA.valid || !mpB.valid {
      verdict := "INDETERMINATE"; reason := SomeStr(IndetDiffMapping());
    } else if smA.mapped == 0 || smB.mapped == 0 {
      verdict := "INDETERMINATE"; reason := SomeStr(IndetDiffUnmapped());
    } else if dis == 0 {
      verdict := "MATCHES"; reason := NoStr;
    } else {
      verdict := "DIVERGES"; reason := NoStr;
    }
    var rej := DRejOf(pp);
    var rat := DiffRat(pp);
    o := Out(SomeStr("diff"), PeriodLabel(pp), CurrencyOf(pp), 2, NoSingle,
      SomeDiff(DiffOut(
        SourceOut(LabelOf(DObjA(pp), "SOURCE_A"), mpA.entries, |ledA.rows|, smA.mapped, DiffTotals(smA.buckets)),
        SourceOut(LabelOf(DObjB(pp), "SOURCE_B"), mpB.entries, |ledB.rows|, smB.mapped, DiffTotals(smB.buckets)),
        del, BasisDiff())),
      verdict, reason, rej, true, rat, NotProven(), Fence(), Note(), OutOfDomain(pp));
  }
}

method TwinComputeFull(pp: JVal) returns (o: Out)
{
  o := TwinCompute(pp);
}

method AssertSpec(pp: JVal)
{
  var o := TwinCompute(pp);
  assert o.mode.NoStr? <==> ModeOf(pp) == ModeNone;
  assert o.mode == SomeStr("single") <==> ModeOf(pp) == ModeSingle;
  assert o.mode == SomeStr("diff") <==> ModeOf(pp) == ModeDiff;
  assert o.periodLabel == (if IsNonEmptyStr(Field(pp, "period_label")) then Trim(StrVal(Field(pp, "period_label"))) else "UNSTATED");
  assert o.currency == (if IsNonEmptyStr(Field(pp, "currency")) then ToUpperStr(Trim(StrVal(Field(pp, "currency")))) else "USD");
  assert o.minorUnitExponent == 2;
  assert o.verdict == "INDETERMINATE" <==> (ModeOf(pp) == ModeNone || (ModeOf(pp) == ModeSingle && (|SLed(pp).rows| == 0 || !SMap(pp).valid || SSum(pp).mapped == 0 || !SRep(pp).present)) || (ModeOf(pp) == ModeDiff && (|DLedA(pp).rows| == 0 || |DLedB(pp).rows| == 0 || !DMapA(pp).valid || !DMapB(pp).valid || DSumA(pp).mapped == 0 || DSumB(pp).mapped == 0)));
  assert o.verdict == "MATCHES" <==> ((ModeOf(pp) == ModeSingle && |SLed(pp).rows| > 0 && SMap(pp).valid && SSum(pp).mapped > 0 && SRep(pp).present && CountDisagreeSD(SDel(pp)) == 0) || (ModeOf(pp) == ModeDiff && |DLedA(pp).rows| > 0 && |DLedB(pp).rows| > 0 && DMapA(pp).valid && DMapB(pp).valid && DSumA(pp).mapped > 0 && DSumB(pp).mapped > 0 && CountDisagreeDD(DDel(pp)) == 0));
  assert o.verdict == "DIVERGES" <==> ((ModeOf(pp) == ModeSingle && |SLed(pp).rows| > 0 && SMap(pp).valid && SSum(pp).mapped > 0 && SRep(pp).present && CountDisagreeSD(SDel(pp)) > 0) || (ModeOf(pp) == ModeDiff && |DLedA(pp).rows| > 0 && |DLedB(pp).rows| > 0 && DMapA(pp).valid && DMapB(pp).valid && DSumA(pp).mapped > 0 && DSumB(pp).mapped > 0 && CountDisagreeDD(DDel(pp)) > 0));
  assert o.indeterminateReason == SomeStr(ModeNoneReason()) <==> ModeOf(pp) == ModeNone;
  assert o.indeterminateReason == SomeStr(IndetLedger()) <==> (ModeOf(pp) == ModeSingle && |SLed(pp).rows| == 0);
  assert o.indeterminateReason == SomeStr(IndetMapping()) <==> (ModeOf(pp) == ModeSingle && |SLed(pp).rows| > 0 && !SMap(pp).valid);
  assert o.indeterminateReason == SomeStr(IndetUnmapped()) <==> (ModeOf(pp) == ModeSingle && |SLed(pp).rows| > 0 && SMap(pp).valid && SSum(pp).mapped == 0);
  assert o.indeterminateReason == SomeStr(IndetReported()) <==> (ModeOf(pp) == ModeSingle && |SLed(pp).rows| > 0 && SMap(pp).valid && SSum(pp).mapped > 0 && !SRep(pp).present);
  assert o.indeterminateReason == SomeStr(IndetDiffLedger()) <==> (ModeOf(pp) == ModeDiff && (|DLedA(pp).rows| == 0 || |DLedB(pp).rows| == 0));
  assert o.indeterminateReason == SomeStr(IndetDiffMapping()) <==> (ModeOf(pp) == ModeDiff && |DLedA(pp).rows| > 0 && |DLedB(pp).rows| > 0 && (!DMapA(pp).valid || !DMapB(pp).valid));
  assert o.indeterminateReason == SomeStr(IndetDiffUnmapped()) <==> (ModeOf(pp) == ModeDiff && |DLedA(pp).rows| > 0 && |DLedB(pp).rows| > 0 && DMapA(pp).valid && DMapB(pp).valid && (DSumA(pp).mapped == 0 || DSumB(pp).mapped == 0));
  assert o.indeterminateReason.NoStr? <==> (o.verdict == "MATCHES" || o.verdict == "DIVERGES");
  assert o.singleSource.SomeSingle? <==> ModeOf(pp) == ModeSingle;
  assert ModeOf(pp) == ModeSingle ==> o.singleSource.s.mapping == SMap(pp).entries;
  assert ModeOf(pp) == ModeSingle ==> o.singleSource.s.ledgerCount == |SLed(pp).rows|;
  assert ModeOf(pp) == ModeSingle ==> o.singleSource.s.mappedCount == SSum(pp).mapped;
  assert ModeOf(pp) == ModeSingle ==> o.singleSource.s.computed == SingleTotals(SSum(pp).buckets);
  assert ModeOf(pp) == ModeSingle ==> o.singleSource.s.reportedSupplied == SRep(pp).present;
  assert ModeOf(pp) == ModeSingle ==> o.singleSource.s.reported == ReportedTotals(SRep(pp).buckets);
  assert ModeOf(pp) == ModeSingle ==> o.singleSource.s.deltas == SDel(pp);
  assert ModeOf(pp) == ModeSingle ==> o.singleSource.s.basis == BasisSingle();
  assert o.diffSources.SomeDiff? <==> ModeOf(pp) == ModeDiff;
  assert ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcA.lbl == LabelOf(DObjA(pp), "SOURCE_A");
  assert ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcA.mapping == DMapA(pp).entries;
  assert ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcA.ledgerCount == |DLedA(pp).rows|;
  assert ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcA.mappedCount == DSumA(pp).mapped;
  assert ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcA.totals == DiffTotals(DSumA(pp).buckets);
  assert ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcB.lbl == LabelOf(DObjB(pp), "SOURCE_B");
  assert ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcB.mapping == DMapB(pp).entries;
  assert ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcB.ledgerCount == |DLedB(pp).rows|;
  assert ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcB.mappedCount == DSumB(pp).mapped;
  assert ModeOf(pp) == ModeDiff ==> o.diffSources.d.srcB.totals == DiffTotals(DSumB(pp).buckets);
  assert ModeOf(pp) == ModeDiff ==> o.diffSources.d.deltas == DDel(pp);
  assert ModeOf(pp) == ModeDiff ==> o.diffSources.d.basis == BasisDiff();
  assert o.rejectedInputs == RejectedOf(pp);
  assert o.citationsEmpty;
  assert o.rationale == RationaleOf(pp);
  assert o.notProven == NotProven();
  assert o.fence == Fence();
  assert o.note == Note();
  assert o.outOfDomain == OutOfDomain(pp);
}

// ---- witnesses ------------------------------------------------------------

lemma WitnessArithmetic()
  ensures Display(0) == "0.00"
  ensures Display(5) == "0.05"
  ensures Display(-1500) == "-15.00"
  ensures Display(123456) == "1234.56"
  ensures ParseSafeInt("1500") == SIOk(1500)
  ensures ParseSafeInt("-7") == SIOk(-7)
  ensures ParseSafeInt("1.5") == SINo
{
}

lemma WitnessBuckets()
  ensures BGet(BAdd(BAdd([], "GL-1010", 1500), "GL-1010", 2000), "GL-1010") == 3500
  ensures BGet(BAdd([Bucket("GL-1010", 5)], "GL-1020", 7), "GL-1010") == 5
  ensures BKeys(BAdd([Bucket("b", 1)], "a", 2)) == ["b", "a"]
  ensures JsStrLess("a", "b")
  ensures !JsStrLess("b", "a")
  ensures !JsStrLess("ab", "a")
{
}

lemma WitnessLedgerAndMapping()
  ensures NormalizeLedger(JUndef, "ledger").rows == []
  ensures |NormalizeLedger(JUndef, "ledger").rej| == 1
  ensures NormalizeMapping(JObj([]), "m").rej == [Rej("m", "declared but empty; no product_code -> gl_account_code mapping usable", JNull)]
  ensures AmountOf(JStr("not-a-number"), "w") == AmtBad(Rej("w", "expected an integer number of minor units, got string", JStr("not-a-number")))
  ensures AmountOf(JNum("1.5"), "w") == AmtBad(Rej("w", "not a safe integer number of minor units", JNum("1.5")))
  ensures AmountOf(JNull, "w") == AmtBad(Rej("w", "absent", JNull))
  ensures ModeOf(JObj([JField("mode", JStr("single"))])) == ModeSingle
  ensures ModeOf(JObj([JField("mode", JStr(" "))])) == ModeNone
  ensures CurrencyOf(JObj([JField("currency", JStr("eur"))])) == "EUR"
  ensures PeriodLabel(JObj([])) == "UNSTATED"
{
}

lemma WitnessDeltas()
  ensures CountDisagreeSD([SingleDelta("a", 1, "0.01", 0, "0.00", 1, "0.01", false)]) == 1
  ensures CountDisagreeDD([DiffDelta("a", 1, "0.01", 1, "0.01", 0, "0.00", true)]) == 0
  ensures JsString(JNull) == "null"
  ensures JsString(JBool(true)) == "true"
  ensures JsString(JStr("x")) == "x"
{
  reveal CountDisagreeSD();
  reveal CountDisagreeDD();
}
